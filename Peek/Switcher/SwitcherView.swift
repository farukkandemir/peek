import AppKit
import SwiftUI

struct SwitcherView: View {
    static let maxColumns = 6

    let model: SwitcherModel
    let thumbnails: ThumbnailStore
    let onSelectTab: (DesktopTab) -> Void

    var body: some View {
        let columns = Array(
            repeating: GridItem(.fixed(WindowTile.width), spacing: 8),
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
                        WindowTile(
                            window: window,
                            image: thumbnails.images[window.id],
                            isSelected: index == model.selectedIndex,
                            accessibilityID: "switcher.item.\(window.id)"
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
