import AppKit
import SwiftUI

/// A floating panel that never takes focus, so the app in front keeps its keyboard and menus.
final class SwitcherPanel: NSPanel {
    private let hostingView: NSHostingView<SwitcherView>

    init(model: SwitcherModel, thumbnails: ThumbnailStore, onSelectTab: @escaping (DesktopTab) -> Void) {
        hostingView = NSHostingView(rootView: SwitcherView(
            model: model, thumbnails: thumbnails,
            availableHeight: NSScreen.screens.first?.visibleFrame.height ?? 800, onSelectTab: onSelectTab
        ))
        // Only `present` sizes the panel. Left to itself, the content resizes the window from its corner as
        // soon as a tab flip changes it, and the re-centering a moment later shows as a flash.
        hostingView.sizingOptions = []
        super.init(
            contentRect: .zero,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: true
        )
        title = "peek Switcher"
        setAccessibilityIdentifier("switcherPanel")
        level = .popUpMenu
        isFloatingPanel = true
        hidesOnDeactivate = false
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        animationBehavior = .none
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient, .ignoresCycle]
        contentView = hostingView
    }

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }

    /// Sizes to the content and centers on the screen with the mouse (single monitor for now).
    /// The size is measured straight from the current state, so a tab flip can resize the panel in the
    /// same screen update that shows the new tab.
    func present() {
        let screen = NSScreen.screens.first { $0.frame.contains(NSEvent.mouseLocation) } ?? NSScreen.main
        let visible = screen?.visibleFrame ?? .zero
        // The usable height changes with the resolution or the Dock; keep the scroll limit current.
        if visible.height > 0, hostingView.rootView.availableHeight != visible.height {
            hostingView.rootView.availableHeight = visible.height
        }
        let size = contentSize
        let origin = CGPoint(x: visible.midX - size.width / 2, y: visible.midY - size.height / 2)
        // No immediate redraw: the new size and the new content reach the screen together.
        setFrame(CGRect(origin: origin, size: size), display: false)
        orderFrontRegardless()
    }

    /// What the content wants to be, laid out from the model as it is right now.
    var contentSize: CGSize {
        NSHostingController(rootView: hostingView.rootView)
            .sizeThatFits(in: CGSize(width: CGFloat.greatestFiniteMagnitude, height: .greatestFiniteMagnitude))
    }
}
