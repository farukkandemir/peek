import AppKit
import Observation
import SwiftUI

/// What the Dock preview shows: one app's windows.
@Observable
final class DockPreviewModel {
    private(set) var pid: pid_t?
    private(set) var windows: [WindowInfo] = []

    func show(_ windows: [WindowInfo], of pid: pid_t) {
        self.pid = pid
        self.windows = windows
    }
}

struct DockPreviewView: View {
    /// Many windows wrap into rows instead of running off the screen.
    static let maxColumns = 6

    let model: DockPreviewModel
    let thumbnails: ThumbnailStore
    /// A picture taken elsewhere (the switcher's), shown until the preview's own arrives.
    let fallbackImage: (CGWindowID) -> CGImage?
    let onSelect: (WindowInfo) -> Void

    var body: some View {
        let columns = Array(
            repeating: GridItem(.fixed(WindowTile.width), spacing: 6),
            count: max(1, min(model.windows.count, Self.maxColumns))
        )
        LazyVGrid(columns: columns, spacing: 6) {
            ForEach(model.windows) { window in
                DockPreviewItem(window: window, image: thumbnails.images[window.id] ?? fallbackImage(window.id), onSelect: onSelect)
            }
        }
        .padding(8)
        .fixedSize()
        .glassEffect(.regular, in: .rect(cornerRadius: 16))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("dockPreview")
    }
}

/// A window tile that highlights under the mouse and switches on click.
private struct DockPreviewItem: View {
    let window: WindowInfo
    let image: CGImage?
    let onSelect: (WindowInfo) -> Void
    @State private var isHovered = false

    var body: some View {
        Button {
            onSelect(window)
        } label: {
            WindowTile(window: window, image: image, isSelected: isHovered, accessibilityID: "dockPreview.item.\(window.id)")
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
        .accessibilityIdentifier("dockPreview.item.\(window.id)")
    }
}

final class DockPreviewPanel: FloatingPanel<DockPreviewView> {
    static let appearDuration: TimeInterval = 0.18
    static let glideDuration: TimeInterval = 0.2
    static let fadeOutDuration: TimeInterval = 0.2
    /// How far the preview rises as it fades in.
    static let rise: CGFloat = 8

    /// Bumped on every appear and disappear, so a fade-out that finishes late can't close a preview
    /// that has opened again meanwhile.
    private var generation = 0

    init(
        model: DockPreviewModel, thumbnails: ThumbnailStore,
        fallbackImage: @escaping (CGWindowID) -> CGImage?, onSelect: @escaping (WindowInfo) -> Void
    ) {
        super.init(
            rootView: DockPreviewView(model: model, thumbnails: thumbnails, fallbackImage: fallbackImage, onSelect: onSelect),
            title: "Peek Dock Preview", identifier: "dockPreviewPanel"
        )
    }

    /// Fades in while rising `rise` points from the Dock (`away` points from the Dock toward the preview).
    /// If it is already on screen (or still fading out), it glides from where it is to the new place instead.
    func appear(place: (CGSize) -> CGPoint, away: CGVector) {
        generation += 1
        let frame = CGRect(origin: place(contentFittingSize), size: contentFittingSize)
        let duration: TimeInterval
        if isVisible {
            duration = Self.glideDuration
        } else {
            duration = Self.appearDuration
            alphaValue = 0
            setFrame(frame.offsetBy(dx: -away.dx * Self.rise, dy: -away.dy * Self.rise), display: true)
            orderFrontRegardless()
        }
        NSAnimationContext.runAnimationGroup { context in
            context.duration = duration
            context.timingFunction = CAMediaTimingFunction(name: .easeOut)
            animator().setFrame(frame, display: true)
            animator().alphaValue = 1
        }
    }

    func disappear() {
        generation += 1
        let generation = generation
        NSAnimationContext.runAnimationGroup { context in
            context.duration = Self.fadeOutDuration
            context.timingFunction = CAMediaTimingFunction(name: .easeIn)
            animator().alphaValue = 0
        } completionHandler: { [weak self] in
            MainActor.assumeIsolated {
                guard let self, self.generation == generation else { return }
                self.orderOut(nil)
            }
        }
    }
}
