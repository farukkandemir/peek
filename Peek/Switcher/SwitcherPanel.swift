import AppKit
import SwiftUI

/// The switcher's panel, centered on the screen with the mouse (single monitor for now).
final class SwitcherPanel: FloatingPanel<SwitcherView> {
    init(model: SwitcherModel, thumbnails: ThumbnailStore, onSelectTab: @escaping (DesktopTab) -> Void) {
        super.init(
            rootView: SwitcherView(model: model, thumbnails: thumbnails, onSelectTab: onSelectTab),
            title: "Peek Switcher", identifier: "switcherPanel"
        )
    }

    func present() {
        let screen = NSScreen.screens.first { $0.frame.contains(NSEvent.mouseLocation) } ?? NSScreen.main
        let visible = screen?.visibleFrame ?? .zero
        present { size in
            CGPoint(x: visible.midX - size.width / 2, y: visible.midY - size.height / 2)
        }
    }
}
