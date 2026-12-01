#if DEBUG
import SwiftUI

/// Developer-only view of what Peek's window list sees, used to check it against the real desktop.
struct WindowListDebugView: View {
    static let windowID = "windowListDebug"

    let source: WindowSource
    let thumbnails: ThumbnailStore

    @State private var snapshot = WindowListSnapshot()
    @State private var showExcluded = false

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(summary)
                        .accessibilityIdentifier("windowList.summary")
                    Text(thumbnailSummary)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .accessibilityIdentifier("windowList.thumbnailSummary")
                }
                Spacer()
                Toggle("Show filtered out", isOn: $showExcluded)
                    .accessibilityIdentifier("windowList.showExcluded")
                Button("Refresh", action: reload)
                    .keyboardShortcut("r")
            }
            if showExcluded {
                excludedTable
            } else {
                windowsTable
            }
        }
        .padding()
        .frame(minWidth: 760, minHeight: 420)
        .onAppear(perform: reload)
    }

    private var summary: String {
        let current = snapshot.currentDesktops.map(\.label).joined(separator: ", ")
        return "Current: \(current.isEmpty ? "unknown" : current) · \(snapshot.windows.count) windows · \(snapshot.excluded.count) filtered out"
    }

    private var thumbnailSummary: String {
        let count = snapshot.windows.filter { thumbnails.images[$0.id] != nil }.count
        let timing = if thumbnails.isRefreshing {
            "capturing…"
        } else if let duration = thumbnails.lastRefreshDuration {
            "last refresh \(duration.formatted(.units(allowed: [.seconds, .milliseconds], width: .narrow)))"
        } else {
            "not captured yet"
        }
        return "Thumbnails: \(count) of \(snapshot.windows.count) · \(timing)"
    }

    private var windowsTable: some View {
        Table(snapshot.windows) {
            TableColumn("Thumbnail") { window in
                ThumbnailCell(image: thumbnails.images[window.id], windowID: window.id)
            }
            .width(96)
            TableColumn("App") { window in
                Text(window.appName).accessibilityIdentifier("window.\(window.id).app")
            }
            TableColumn("Title") { window in
                Text(window.title).accessibilityIdentifier("window.\(window.id).title")
            }
            TableColumn("Desktop") { window in
                Text(snapshot.label(for: window.location)).accessibilityIdentifier("window.\(window.id).desktop")
            }
            .width(110)
            TableColumn("ID") { window in
                Text(String(window.id)).monospacedDigit()
            }
            .width(60)
        }
    }

    private var excludedTable: some View {
        Table(snapshot.excluded) {
            TableColumn("App") { window in Text(window.appName) }
            TableColumn("Title") { window in Text(window.title) }
            TableColumn("Why filtered out") { window in
                Text(window.reason).accessibilityIdentifier("excluded.\(window.id).reason")
            }
            TableColumn("ID") { window in
                Text(String(window.id)).monospacedDigit()
            }
            .width(60)
        }
    }

    private func reload() {
        snapshot = source.snapshot()
        thumbnails.refresh(snapshot, force: true)
    }
}

private struct ThumbnailCell: View {
    let image: CGImage?
    let windowID: CGWindowID

    var body: some View {
        Group {
            if let image {
                Image(decorative: image, scale: 1)
                    .resizable()
                    .aspectRatio(contentMode: .fit)
                    .accessibilityElement()
                    .accessibilityLabel("Thumbnail")
                    .accessibilityIdentifier("window.\(windowID).thumbnail")
            } else {
                RoundedRectangle(cornerRadius: 4)
                    .fill(.quaternary)
                    .accessibilityElement()
                    .accessibilityLabel("No thumbnail")
                    .accessibilityIdentifier("window.\(windowID).noThumbnail")
            }
        }
        .frame(width: 80, height: 50)
    }
}
#endif
