import CoreGraphics
import Foundation
import Observation

/// Keeps the last picture of every window so the UI never waits for a capture.
/// A refresh replaces pictures as new ones arrive; until then the old one stays on screen.
@Observable
final class ThumbnailStore {
    private(set) var images: [CGWindowID: CGImage] = [:]
    private(set) var isRefreshing = false
    private(set) var lastRefreshDuration: Duration?

    /// A picture younger than this isn't taken again: a quick second Option+Tab reuses it. Saves work, and
    /// Apple's screenshot call leaks ~112 bytes per picture (found 2026-11-30 on macOS 26.6).
    static let freshFor: Duration = .seconds(5)

    private let capturer: ThumbnailCapturer
    private let now: () -> ContinuousClock.Instant
    /// When each window was last tried, whether or not a picture came back: a window whose capture fails
    /// (e.g. full screen on a hidden desktop) isn't retried on every open either.
    private var triedAt: [CGWindowID: ContinuousClock.Instant] = [:]
    private var refreshTask: Task<Void, Never>?

    init(capturer: ThumbnailCapturer, now: @escaping () -> ContinuousClock.Instant = { .now }) {
        self.capturer = capturer
        self.now = now
    }

    /// Captures the snapshot's windows again, except those with a fresh picture (unless `force`).
    /// Only one refresh runs at a time: a new one cancels the previous.
    /// Windows with no picture yet go first, so a refresh that keeps getting restarted still reaches them.
    func refresh(_ snapshot: WindowListSnapshot, force: Bool = false) {
        let ids = snapshot.windows.map(\.id)
        let current = Set(ids)
        images = images.filter { current.contains($0.key) }
        triedAt = triedAt.filter { current.contains($0.key) }

        let due = ids.filter { id in force || triedAt[id].map { now() - $0 >= Self.freshFor } ?? true }
        let missing = due.filter { images[$0] == nil }
        let stale = due.filter { images[$0] != nil }
        let requests = missing + stale
        refreshTask?.cancel()
        refreshTask = nil
        guard !requests.isEmpty else {
            isRefreshing = false
            return
        }
        isRefreshing = true
        refreshTask = Task { [capturer] in
            let start = ContinuousClock.now
            for await result in capturer.capture(requests) {
                guard !Task.isCancelled else { return }
                images[result.windowID] = result.image
                triedAt[result.windowID] = now()
            }
            guard !Task.isCancelled else { return }
            // Windows the capturer skipped failed; they count as tried too. (A cancelled refresh marks
            // nothing, so what it didn't reach is taken next time.)
            let tried = now()
            for id in requests where triedAt[id].map({ tried - $0 >= Self.freshFor }) ?? true { triedAt[id] = tried }
            lastRefreshDuration = ContinuousClock.now - start
            isRefreshing = false
        }
    }

    /// Stops the refresh in progress; pictures already taken stay.
    func cancel() {
        refreshTask?.cancel()
        refreshTask = nil
        isRefreshing = false
    }

    /// Waits for the current refresh; used by tests.
    func waitForRefresh() async {
        await refreshTask?.value
    }
}

enum ThumbnailCapturerFactory {
    static func make(defaults: UserDefaults = .standard) -> ThumbnailCapturer {
        #if DEBUG
        if Showcase.isOn(defaults) {
            return ShowcaseThumbnailCapturer(images: Showcase.pictures())
        }
        if defaults.bool(forKey: "PeekFakeWindowList") {
            return FakeThumbnailCapturer(skipped: [103])
        }
        #endif
        return SystemThumbnailCapturer()
    }
}
