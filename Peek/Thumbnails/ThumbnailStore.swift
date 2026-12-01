import CoreGraphics
import Foundation
import Observation

/// Keeps the last picture of every window so the UI never waits for a capture.
/// A refresh replaces pictures as new ones arrive; until then the old one stays on screen.
@Observable
final class ThumbnailStore {
    private(set) var images: [CGWindowID: CGImage] = [:]
    private(set) var isRefreshing = false
    private(set) var lastRefreshDuration: Duration?

    private let capturer: ThumbnailCapturer
    private var refreshTask: Task<Void, Never>?

    init(capturer: ThumbnailCapturer) {
        self.capturer = capturer
    }

    /// Captures the snapshot's windows again. Only one refresh runs at a time: a new one cancels the previous.
    /// Windows with no picture yet go first, so a refresh that keeps getting restarted still reaches them.
    /// Pictures of windows not in the snapshot are dropped, except those in `keeping` (windows that
    /// still exist but aren't being refreshed this time).
    func refresh(_ snapshot: WindowListSnapshot, keeping: Set<CGWindowID> = []) {
        let ids = snapshot.windows.map(\.id)
        let current = Set(ids).union(keeping)
        images = images.filter { current.contains($0.key) }

        let missing = ids.filter { images[$0] == nil }
        let requests = missing + ids.filter { images[$0] != nil }
        refreshTask?.cancel()
        isRefreshing = true
        refreshTask = Task { [capturer] in
            let start = ContinuousClock.now
            for await result in capturer.capture(requests) {
                guard !Task.isCancelled else { return }
                images[result.windowID] = result.image
            }
            guard !Task.isCancelled else { return }
            lastRefreshDuration = ContinuousClock.now - start
            isRefreshing = false
        }
    }

    /// Waits for the current refresh; used by tests.
    func waitForRefresh() async {
        await refreshTask?.value
    }
}

enum ThumbnailCapturerFactory {
    static func make(defaults: UserDefaults = .standard) -> ThumbnailCapturer {
        #if DEBUG
        if defaults.bool(forKey: "PeekFakeWindowList") {
            return FakeThumbnailCapturer(skipped: [103])
        }
        #endif
        return SystemThumbnailCapturer()
    }
}
