import CoreGraphics

struct Desktop: Identifiable, Equatable {
    let id: CGSSpaceID
    let label: String
    let isCurrent: Bool
    var isFullscreen = false
}

nonisolated struct WindowInfo: Identifiable, Equatable, Sendable {
    enum Location: Equatable {
        /// Usually one desktop; several when the window is set to appear on all desktops.
        case desktops([CGSSpaceID])
        case minimized
        case unknown
    }

    let id: CGWindowID
    let pid: pid_t
    let appName: String
    let title: String
    let location: Location
}

struct ExcludedWindow: Identifiable, Equatable {
    let id: CGWindowID
    let appName: String
    let title: String
    let reason: String
}

struct WindowListSnapshot: Equatable {
    var desktops: [Desktop] = []
    var windows: [WindowInfo] = []
    var excluded: [ExcludedWindow] = []

    var currentDesktops: [Desktop] {
        desktops.filter(\.isCurrent)
    }

    func label(for location: WindowInfo.Location) -> String {
        switch location {
        case .desktops(let ids):
            let regularDesktops = Set(desktops.filter { !$0.isFullscreen }.map(\.id))
            if ids.count > 1, Set(ids).isSuperset(of: regularDesktops) { return "All Desktops" }
            return ids.map { id in desktops.first { $0.id == id }?.label ?? "Desktop \(id)" }
                .joined(separator: ", ")
        case .minimized: return "Minimized"
        case .unknown: return "Unknown"
        }
    }
}
