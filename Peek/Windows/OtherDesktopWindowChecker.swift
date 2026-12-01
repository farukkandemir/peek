import ApplicationServices

/// Looks up windows on other desktops through Accessibility, one at a time in the background, and
/// remembers each answer until the window closes. A helper window costs the whole lookup budget
/// (there is nothing to find), so this never runs while the switcher is opening.
/// Only a clear answer is remembered: a window is never hidden because its app was too slow to answer.
final class OtherDesktopWindowChecker {
    /// What one lookup found.
    nonisolated enum LookupResult: Equatable, Sendable {
        case found(subrole: String?)
        /// The app answered for every element tried, and none was the window.
        case notFound
        /// The app was too slow, or the subrole couldn't be read: try again another time.
        case unsure
    }

    struct Candidate: Equatable {
        let pid: pid_t
        let id: CGWindowID
        /// The window server's title. Helpers have none; a titled window is never dropped on "not found",
        /// in case the search just didn't reach it.
        let hasTitle: Bool
    }

    typealias Lookup = @Sendable (pid_t, CGWindowID) -> LookupResult

    /// An unclear answer is tried again only after this, so a window the search can't reach doesn't
    /// keep an app busy for a second on every window list read.
    static let retryAfter: Duration = .seconds(60)

    private var results: [CGWindowID: OtherDesktopCheck] = [:]
    private var retryAt: [CGWindowID: ContinuousClock.Instant] = [:]
    private let now: () -> ContinuousClock.Instant
    /// Which app each existing window belongs to, so an answer for a closed window whose number has
    /// been reused by another app isn't kept.
    private var alive: [CGWindowID: pid_t] = [:]
    private var queue: [Candidate] = []
    private var inFlight: Candidate?
    private var task: Task<Void, Never>?
    private let lookup: Lookup

    init(
        lookup: @escaping Lookup = OtherDesktopWindowChecker.systemLookup,
        now: @escaping () -> ContinuousClock.Instant = { .now }
    ) {
        self.lookup = lookup
        self.now = now
    }

    func result(for id: CGWindowID) -> OtherDesktopCheck {
        results[id] ?? .unchecked
    }

    /// `alive` is every existing window and its app. `seen` holds the subroles of windows Accessibility
    /// lists right now (on this desktop): those answers replace any earlier lookup. `toCheck` are the
    /// windows still to look up.
    func update(alive: [CGWindowID: pid_t], seen: [CGWindowID: String?] = [:], toCheck: [Candidate]) {
        self.alive = alive
        results = results.filter { alive[$0.key] != nil }
        retryAt = retryAt.filter { alive[$0.key] != nil }
        for (id, subrole) in seen { results[id] = .found(subrole: subrole) }
        queue.removeAll { alive[$0.id] != $0.pid }
        for window in toCheck
        where results[window.id] == nil && window != inFlight && !queue.contains(window)
            && retryAt[window.id].map({ now() >= $0 }) ?? true {
            queue.append(window)
        }
        checkNext()
    }

    /// Waits until every queued window is checked; used by tests.
    func waitUntilIdle() async {
        while let task { await task.value }
    }

    private func checkNext() {
        guard task == nil, !queue.isEmpty else { return }
        let window = queue.removeFirst()
        inFlight = window
        task = Task { [lookup] in
            let result = await Task.detached { lookup(window.pid, window.id) }.value
            if alive[window.id] == window.pid, results[window.id] == nil {
                switch result {
                case .found(let subrole): results[window.id] = .found(subrole: subrole)
                case .notFound where !window.hasTitle: results[window.id] = .notAWindow
                case .notFound, .unsure: retryAt[window.id] = now() + Self.retryAfter
                }
            }
            inFlight = nil
            task = nil
            checkNext()
        }
    }

    /// A real window was found in 0.26 s on this Mac (2026-11-30); the generous budget keeps a slow app's
    /// real window from being missed. It only costs time in the background.
    nonisolated static func systemLookup(pid: pid_t, id: CGWindowID) -> LookupResult {
        switch SkyLight.searchWindow(pid: pid, windowID: id, budget: .seconds(1)) {
        case .notFound: return .notFound
        case .appTooSlow: return .unsure
        case .found(let element):
            AXUIElementSetMessagingTimeout(element, 0.25)
            var subrole: CFTypeRef?
            switch AXUIElementCopyAttributeValue(element, kAXSubroleAttribute as CFString, &subrole) {
            case .success: return .found(subrole: subrole as? String)
            case .noValue, .attributeUnsupported: return .found(subrole: nil)
            default: return .unsure
            }
        }
    }
}
