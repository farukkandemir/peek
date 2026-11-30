import AppKit
import SwiftUI
import UniformTypeIdentifiers

struct SwitcherView: View {
    static let itemWidth: CGFloat = 176
    static let thumbnailHeight: CGFloat = 110
    static let maxColumns = 6

    let model: SwitcherModel
    let thumbnails: ThumbnailStore
    let onSelectTab: (DesktopTab) -> Void

    var body: some View {
        let columns = Array(
            repeating: GridItem(.fixed(Self.itemWidth), spacing: 8),
            count: max(1, min(model.windows.count, Self.maxColumns))
        )
        VStack(spacing: 10) {
            DesktopTabBar(selected: model.tab, onSelect: onSelectTab)
            if model.windows.isEmpty {
                Text(model.tab == .thisDesktop ? "No windows on this desktop" : "No windows")
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 24)
                    .padding(.bottom, 12)
            } else {
                LazyVGrid(columns: columns, spacing: 8) {
                    ForEach(Array(model.windows.enumerated()), id: \.element.id) { index, window in
                        SwitcherItem(
                            window: window,
                            image: thumbnails.images[window.id],
                            isSelected: index == model.selectedIndex
                        )
                    }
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

private struct SwitcherItem: View {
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
            .frame(width: SwitcherView.itemWidth - 16)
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
}
