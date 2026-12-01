import AppKit
import SwiftUI
import UniformTypeIdentifiers

/// One window: its picture (or the app icon until there is one), app icon and title.
struct WindowTile: View {
    static let width: CGFloat = 176
    static let thumbnailHeight: CGFloat = 110

    let window: WindowInfo
    let image: CGImage?
    let isSelected: Bool
    let accessibilityID: String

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
            .frame(width: Self.width - 16, height: Self.thumbnailHeight)

            HStack(spacing: 5) {
                Image(nsImage: AppIcons.icon(for: window.pid))
                    .resizable()
                    .frame(width: 16, height: 16)
                Text(window.title.isEmpty ? window.appName : window.title)
                    .font(.caption)
                    .lineLimit(1)
                    .truncationMode(.tail)
            }
            .frame(width: Self.width - 16)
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
        .accessibilityIdentifier(accessibilityID)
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
