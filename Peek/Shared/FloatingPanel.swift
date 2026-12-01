import AppKit
import SwiftUI

/// A floating panel that never takes focus, so the app in front keeps its keyboard and menus.
/// Clicks still reach its content. Used by the switcher and the Dock preview.
class FloatingPanel<Content: View>: NSPanel {
    private let hostingView: NSHostingView<Content>

    init(rootView: Content, title: String, identifier: String) {
        hostingView = NSHostingView(rootView: rootView)
        // Peek sizes the panel itself (and the Dock preview animates its size), so the content
        // sets only its natural size, not hard window size limits.
        hostingView.sizingOptions = [.intrinsicContentSize]
        super.init(
            contentRect: .zero,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: true
        )
        self.title = title
        setAccessibilityIdentifier(identifier)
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

    /// The size the content wants.
    var contentFittingSize: CGSize {
        hostingView.layoutSubtreeIfNeeded()
        return hostingView.fittingSize
    }

    /// Sizes to the content and shows it at the origin `place` picks for that size.
    func present(place: (CGSize) -> CGPoint) {
        let size = contentFittingSize
        setFrame(CGRect(origin: place(size), size: size), display: true)
        orderFrontRegardless()
    }
}
