import CoreGraphics
import ScreenCaptureKit

nonisolated struct ThumbnailResult: Sendable {
    let windowID: CGWindowID
    let image: CGImage
}

protocol ThumbnailCapturer: Sendable {
    /// Captures in the given order and yields each picture as soon as it is ready;
    /// stops early when the caller stops listening. Windows that fail are skipped.
    nonisolated func capture(_ windowIDs: [CGWindowID]) -> AsyncStream<ThumbnailResult>
}

nonisolated enum ThumbnailSize {
    /// Largest picture we keep, in pixels: the tile's picture area (160×110 pt) on a Retina screen.
    /// Bigger only costs memory (~1 MB per window at 640×400 vs ~0.3 MB).
    static let maxPixels = CGSize(width: 320, height: 220)

    /// Fits a window of `points` (at `scale` pixels per point) inside `maxPixels`, keeping its shape.
    static func pixels(forPoints points: CGSize, scale: CGFloat, max: CGSize = maxPixels) -> (width: Int, height: Int) {
        guard points.width > 0, points.height > 0 else { return (0, 0) }
        let full = CGSize(width: points.width * scale, height: points.height * scale)
        let factor = min(1, max.width / full.width, max.height / full.height)
        return (Swift.max(1, Int((full.width * factor).rounded())), Swift.max(1, Int((full.height * factor).rounded())))
    }
}

/// Captures with ScreenCaptureKit, one window at a time: macOS serves screenshot requests one by one
/// anyway (AltTab measured only ~20% gain from two in flight), and SCWindow can't be shared across tasks.
nonisolated struct SystemThumbnailCapturer: ThumbnailCapturer {
    func capture(_ windowIDs: [CGWindowID]) -> AsyncStream<ThumbnailResult> {
        AsyncStream { continuation in
            let work = Task {
                await Self.run(windowIDs, into: continuation)
                continuation.finish()
            }
            continuation.onTermination = { _ in work.cancel() }
        }
    }

    private static func run(_ windowIDs: [CGWindowID], into continuation: AsyncStream<ThumbnailResult>.Continuation) async {
        guard !windowIDs.isEmpty,
              let content = try? await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: false)
        else { return }
        var windows: [CGWindowID: SCWindow] = [:]
        for window in content.windows { windows[window.windowID] = window }

        for id in windowIDs {
            guard !Task.isCancelled else { return }
            guard let window = windows[id], let image = await image(of: window) else { continue }
            continuation.yield(ThumbnailResult(windowID: id, image: image))
        }
    }

    private static func image(of window: SCWindow) async -> CGImage? {
        let filter = SCContentFilter(desktopIndependentWindow: window)
        let size = ThumbnailSize.pixels(forPoints: window.frame.size, scale: CGFloat(filter.pointPixelScale))
        guard size.width > 0 else { return nil }

        let config = SCScreenshotConfiguration()
        config.width = size.width
        config.height = size.height
        config.showsCursor = false
        config.ignoreShadows = true
        config.dynamicRange = .sdr
        if let image = try? await SCScreenshotManager.captureScreenshot(contentFilter: filter, configuration: config).sdrImage {
            return image
        }

        // captureScreenshot fails (-3811) for a full-screen window whose desktop isn't showing.
        // captureImage works there, but it creates a capture stream per call (AltTab tied that to a
        // WindowServer memory leak), so it is only the fallback.
        let fallback = SCStreamConfiguration()
        fallback.width = size.width
        fallback.height = size.height
        fallback.showsCursor = false
        fallback.ignoreShadowsSingleWindow = true
        return try? await SCScreenshotManager.captureImage(contentFilter: filter, configuration: fallback)
    }
}

#if DEBUG
/// Instant solid-color pictures for UI tests. Skips minimized windows so tests also see the empty state.
nonisolated struct FakeThumbnailCapturer: ThumbnailCapturer {
    let skipped: Set<CGWindowID>

    func capture(_ windowIDs: [CGWindowID]) -> AsyncStream<ThumbnailResult> {
        AsyncStream { continuation in
            for id in windowIDs where !skipped.contains(id) {
                if let image = Self.solidImage() {
                    continuation.yield(ThumbnailResult(windowID: id, image: image))
                }
            }
            continuation.finish()
        }
    }

    private static func solidImage() -> CGImage? {
        let context = CGContext(
            data: nil, width: 64, height: 40, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        )
        context?.setFillColor(CGColor(red: 0.3, green: 0.5, blue: 0.9, alpha: 1))
        context?.fill(CGRect(x: 0, y: 0, width: 64, height: 40))
        return context?.makeImage()
    }
}
#endif
