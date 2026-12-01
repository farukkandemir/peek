import CoreGraphics

/// Where the Dock preview goes: next to the hovered icon, on the side away from the Dock's screen edge,
/// kept inside the screen. All frames are in AppKit coordinates (origin bottom-left of the main screen).
nonisolated enum DockPreviewPlacement {
    static let gap: CGFloat = 8
    static let screenMargin: CGFloat = 8

    enum Edge: Equatable { case bottom, left, right }

    /// Turns an Accessibility frame (origin top-left of the main screen) into AppKit coordinates.
    static func appKitFrame(fromAccessibility frame: CGRect, mainScreenHeight: CGFloat) -> CGRect {
        CGRect(x: frame.minX, y: mainScreenHeight - frame.maxY, width: frame.width, height: frame.height)
    }

    /// Where the icon is once the Dock is fully shown. An auto-hiding Dock reports its icons wherever they
    /// are mid-slide (below the screen when hidden), so only the position along the Dock is kept, and the
    /// rest comes from the Dock's size against its screen edge. `dock` is the Dock's icon list.
    /// A magnified icon sticks out past the list, so the bigger of the two counts.
    static func settledIcon(_ icon: CGRect, dock: CGRect, on screen: CGRect) -> CGRect {
        switch edge(ofDock: dock, on: screen) {
        case .bottom:
            CGRect(x: icon.minX, y: screen.minY, width: icon.width, height: max(icon.height, dock.height))
        case .left:
            CGRect(x: screen.minX, y: icon.minY, width: max(icon.width, dock.width), height: icon.height)
        case .right:
            CGRect(x: screen.maxX - max(icon.width, dock.width), y: icon.minY, width: max(icon.width, dock.width), height: icon.height)
        }
    }

    /// The screen edge the Dock is on, from the shape of its icon list: a wide Dock is at the bottom.
    static func edge(ofDock dock: CGRect, on screen: CGRect) -> Edge {
        if dock.width >= dock.height { return .bottom }
        return dock.midX < screen.midX ? .left : .right
    }

    /// The screen edge the Dock is on, guessed from the icon alone: whichever edge it is closest to.
    /// Only for when the Dock's list can't be read; an end icon of a screen-wide Dock can fool it.
    static func edge(of icon: CGRect, on screen: CGRect) -> Edge {
        let bottom = icon.midY - screen.minY
        let left = icon.midX - screen.minX
        let right = screen.maxX - icon.midX
        if bottom <= left && bottom <= right { return .bottom }
        return left <= right ? .left : .right
    }

    static func origin(for size: CGSize, icon: CGRect, screen: CGRect, edge: Edge? = nil) -> CGPoint {
        var origin: CGPoint
        switch edge ?? self.edge(of: icon, on: screen) {
        case .bottom: origin = CGPoint(x: icon.midX - size.width / 2, y: icon.maxY + gap)
        case .left: origin = CGPoint(x: icon.maxX + gap, y: icon.midY - size.height / 2)
        case .right: origin = CGPoint(x: icon.minX - gap - size.width, y: icon.midY - size.height / 2)
        }
        let area = screen.insetBy(dx: screenMargin, dy: screenMargin)
        origin.x = min(max(origin.x, area.minX), max(area.minX, area.maxX - size.width))
        origin.y = min(max(origin.y, area.minY), max(area.minY, area.maxY - size.height))
        return origin
    }

    /// Where the mouse may be while the preview stays open: the icon, the panel, and the gap between them.
    /// The icon gets some slack, since Dock magnification makes it bigger than when it was measured.
    static let iconSlack: CGFloat = 12

    static func hoverZone(panel: CGRect, icon: CGRect) -> CGRect {
        panel.union(icon.insetBy(dx: -iconSlack, dy: -iconSlack))
    }
}
