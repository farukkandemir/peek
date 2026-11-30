#if DEBUG
import SwiftUI

/// Developer-only view of what Peek's window list sees, used to check it against the real desktop.
struct WindowListDebugView: View {
    static let windowID = "windowListDebug"

    let source: WindowSource

    @State private var snapshot = WindowListSnapshot()
    @State private var showExcluded = false

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(summary)
                    .accessibilityIdentifier("windowList.summary")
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

    private var windowsTable: some View {
        Table(snapshot.windows) {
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
    }
}
#endif
