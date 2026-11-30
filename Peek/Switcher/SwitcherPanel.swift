import AppKit
import SwiftUI

/// A floating panel that never takes focus, so the app in front keeps its keyboard and menus.
final class SwitcherPanel: NSPanel {
    private let hostingView: NSHostingView<SwitcherView>

    init(model: SwitcherModel, thumbnails: ThumbnailStore, onSelectTab: @escaping (DesktopTab) -> Void) {
        hostingView = NSHostingView(rootView: SwitcherView(model: model, thumbnails: thumbnails, onSelectTab: onSelectTab))
        super.init(
            contentRect: .zero,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: true
        )
        title = "Peek Switcher"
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
    func present() {
        hostingView.layoutSubtreeIfNeeded()
        let size = hostingView.fittingSize
        let screen = NSScreen.screens.first { $0.frame.contains(NSEvent.mouseLocation) } ?? NSScreen.main
        let visible = screen?.visibleFrame ?? .zero
        let origin = CGPoint(x: visible.midX - size.width / 2, y: visible.midY - size.height / 2)
        setFrame(CGRect(origin: origin, size: size), display: true)
        orderFrontRegardless()
    }
}
