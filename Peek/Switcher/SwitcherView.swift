import AppKit
import SwiftUI
import UniformTypeIdentifiers

struct SwitcherView: View {
    static let itemWidth: CGFloat = 176
    static let thumbnailHeight: CGFloat = 110
    static let maxColumns = 6
    /// A tile: padding, picture, gap, title row, padding.
    static let itemHeight: CGFloat = 8 + thumbnailHeight + 6 + titleHeight + 8
    static let titleHeight: CGFloat = 16
    static let spacing: CGFloat = 8
    /// The panel's tab bar, gaps, padding, and a margin from the screen's edges.
    static let chromeHeight: CGFloat = 100

    let model: SwitcherModel
    let thumbnails: ThumbnailStore
    /// The screen's usable height: with more rows than fit, the windows scroll.
    var availableHeight: CGFloat
    let onSelectTab: (DesktopTab) -> Void
    /// The window scrolled into view; follows the highlight, and the mouse wheel can move it.
    @State private var scrolledTo: CGWindowID?

    /// How many rows of tiles fit on a screen this tall (at least one).
    static func maxRows(availableHeight: CGFloat) -> Int {
        max(1, Int((availableHeight - chromeHeight + spacing) / (itemHeight + spacing)))
    }

    static func gridHeight(rows: Int) -> CGFloat {
        CGFloat(rows) * itemHeight + CGFloat(max(0, rows - 1)) * spacing
    }

    var body: some View {
        let columnCount = max(1, min(model.windows.count, Self.maxColumns))
        let columns = Array(repeating: GridItem(.fixed(Self.itemWidth), spacing: Self.spacing), count: columnCount)
        let rows = (model.windows.count + columnCount - 1) / columnCount
        let maxRows = Self.maxRows(availableHeight: availableHeight)
        VStack(spacing: 10) {
            DesktopTabBar(selected: model.tab, onSelect: onSelectTab)
            if model.windows.isEmpty {
                Text(model.tab == .thisDesktop ? "No windows on this desktop" : "No windows")
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 24)
                    .padding(.bottom, 12)
            } else {
                let grid = LazyVGrid(columns: columns, spacing: Self.spacing) {
                    ForEach(Array(model.windows.enumerated()), id: \.element.id) { index, window in
                        SwitcherItem(
                            window: window,
                            image: thumbnails.images[window.id],
                            isSelected: index == model.selectedIndex
                        )
                    }
                }
                if rows > maxRows {
                    // Too many windows for the screen: scroll, keeping the highlighted one in view.
                    ScrollView(.vertical) { grid.scrollTargetLayout() }
                        .scrollPosition(id: $scrolledTo, anchor: .center)
                        .onChange(of: model.selectedWindow?.id, initial: true) { _, id in scrolledTo = id }
                        .frame(height: Self.gridHeight(rows: maxRows))
                        .accessibilityIdentifier("switcher.scroll")
                } else {
                    grid
                }
            }
        }
        .padding(12)
        .fixedSize()
        .glassEffect(.regular, in: .rect(cornerRadius: 18))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("switcher")
    }
}

/// "This Desktop | All Desktops". Press ` to flip, or click one.
private struct DesktopTabBar: View {
    let selected: DesktopTab
    let onSelect: (DesktopTab) -> Void

    var body: some View {
        HStack(spacing: 2) {
            ForEach(DesktopTab.allCases, id: \.self) { tab in
                let isSelected = tab == selected
                Button {
                    onSelect(tab)
                } label: {
                    Text(tab.title)
                        .font(.callout.weight(isSelected ? .semibold : .regular))
                        .foregroundStyle(isSelected ? .primary : .secondary)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 4)
                        .background {
                            if isSelected {
                                Capsule().fill(.tint.opacity(0.35))
                            }
                        }
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("switcher.tab.\(tab)")
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
        }
        .padding(2)
        .background(Capsule().fill(.quaternary.opacity(0.5)))
    }
}

struct SwitcherItem: View {
    let window: WindowInfo
    let image: CGImage?
    let isSelected: Bool

    var body: some View {
        VStack(spacing: 6) {
            Group {
                if let image {
                    Image(decorative: image, scale: 1)
                        .resizable()
                        .aspectRatio(contentMode: .fit)
                        .clipShape(.rect(cornerRadius: 6))
                } else {
                    Image(nsImage: AppIcons.icon(for: window.pid))
                        .resizable()
                        .frame(width: 48, height: 48)
                }
            }
            .frame(width: SwitcherView.itemWidth - 16, height: SwitcherView.thumbnailHeight)

            HStack(spacing: 5) {
                Image(nsImage: AppIcons.icon(for: window.pid))
                    .resizable()
                    .frame(width: 16, height: 16)
                Text(window.title.isEmpty ? window.appName : window.title)
                    .font(.caption)
                    .lineLimit(1)
                    .truncationMode(.tail)
            }
            .frame(width: SwitcherView.itemWidth - 16, height: SwitcherView.titleHeight)
        }
        .padding(8)
        .background {
            if isSelected {
                RoundedRectangle(cornerRadius: 10).fill(.tint.opacity(0.35))
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(window.title.isEmpty ? window.appName : window.title)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityIdentifier("switcher.item.\(window.id)")
    }
}

/// App icons by process, cached because the switcher asks for each one on every redraw.
/// Entries are dropped when the app quits, since macOS can reuse its process number.
@MainActor
enum AppIcons {
    private static var cache: [pid_t: NSImage] = [:]
    private static let generic = NSWorkspace.shared.icon(for: .application)

    static func icon(for pid: pid_t) -> NSImage {
        if let icon = cache[pid] { return icon }
        let icon = NSRunningApplication(processIdentifier: pid)?.icon ?? generic
        cache[pid] = icon
        return icon
    }

    static func forget(_ pid: pid_t) {
        cache[pid] = nil
    }

    #if DEBUG
    /// Sets the icon for a made-up process (README screenshot).
    static func use(_ icon: NSImage, for pid: pid_t) {
        cache[pid] = icon
    }
    #endif
}
