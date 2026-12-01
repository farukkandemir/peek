import CoreGraphics
import Foundation
import Synchronization
import Testing
@testable import Peek

private func image() -> CGImage {
    let context = CGContext(
        data: nil, width: 4, height: 4, bitsPerComponent: 8, bytesPerRow: 0,
        space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    )!
    return context.makeImage()!
}

/// Records what it was asked for and answers each request after a delay.
/// Per-refresh settings: `delays` and `skipped`; the last entry repeats.
private final class RecordingCapturer: ThumbnailCapturer {
    let requests = Mutex<[[CGWindowID]]>([])
    let terminated = Mutex<[Int]>([])
    let delays: [Duration]
    let skipped: [Set<CGWindowID>]

    init(delays: [Duration] = [.zero], skipped: [Set<CGWindowID>] = [[]]) {
        self.delays = delays
        self.skipped = skipped
    }

    func capture(_ windowIDs: [CGWindowID]) -> AsyncStream<ThumbnailResult> {
        let call = requests.withLock { $0.append(windowIDs); return $0.count - 1 }
        let delay = delays[min(call, delays.count - 1)]
        let skip = skipped[min(call, skipped.count - 1)]
        return AsyncStream { continuation in
            let work = Task {
                for id in windowIDs where !skip.contains(id) {
                    try? await Task.sleep(for: delay)
                    continuation.yield(ThumbnailResult(windowID: id, image: image()))
                }
                continuation.finish()
            }
            continuation.onTermination = { [self] termination in
                if case .cancelled = termination { self.terminated.withLock { $0.append(call) } }
                work.cancel()
            }
        }
    }
}

private func window(_ id: CGWindowID) -> WindowInfo {
    WindowInfo(id: id, pid: 1, appName: "App", title: "", location: .desktops([1]))
}

/// A clock the test moves by hand, to make pictures old.
@MainActor
private final class TestClock {
    var now = ContinuousClock.now
    func age() { now += ThumbnailStore.freshFor }
}

private let desktops = [
    Desktop(id: 1, label: "Desktop 1", isCurrent: true),
    Desktop(id: 9, label: "Full Screen", isCurrent: false, isFullscreen: true),
]

@MainActor
struct ThumbnailStoreTests {
    @Test func storesAPictureForEveryWindow() async {
        let store = ThumbnailStore(capturer: RecordingCapturer())
        store.refresh(WindowListSnapshot(desktops: desktops, windows: [window(1), window(2)]))
        #expect(store.isRefreshing)

        await store.waitForRefresh()

        #expect(Set(store.images.keys) == [1, 2])
        #expect(!store.isRefreshing)
        #expect(store.lastRefreshDuration != nil)
    }

    @Test func forgetsPicturesOfClosedWindows() async {
        let store = ThumbnailStore(capturer: RecordingCapturer())
        store.refresh(WindowListSnapshot(desktops: desktops, windows: [window(1), window(2)]))
        await store.waitForRefresh()

        store.refresh(WindowListSnapshot(desktops: desktops, windows: [window(2)]))
        #expect(Set(store.images.keys) == [2])
    }

    @Test func keepsTheOldPictureUntilTheNewOneArrives() async {
        let clock = TestClock()
        let store = ThumbnailStore(capturer: RecordingCapturer(delays: [.zero, .seconds(5)]), now: { clock.now })
        let snapshot = WindowListSnapshot(desktops: desktops, windows: [window(1)])
        store.refresh(snapshot)
        await store.waitForRefresh()
        clock.age()

        store.refresh(snapshot)

        #expect(store.isRefreshing)
        #expect(store.images[1] != nil)
    }

    @Test func aNewRefreshCancelsTheOneStillRunning() async {
        let capturer = RecordingCapturer(delays: [.seconds(5), .zero])
        let store = ThumbnailStore(capturer: capturer)

        store.refresh(WindowListSnapshot(desktops: desktops, windows: [window(1)]))
        await Task.yield()
        store.refresh(WindowListSnapshot(desktops: desktops, windows: [window(2)]))
        await store.waitForRefresh()

        #expect(Set(store.images.keys) == [2])
        #expect(!store.isRefreshing)
        #expect(capturer.terminated.withLock { $0 } == [0])
    }

    @Test func aWindowWhoseCaptureFailsKeepsItsOldPicture() async {
        let clock = TestClock()
        let store = ThumbnailStore(capturer: RecordingCapturer(skipped: [[], [1]]), now: { clock.now })
        let snapshot = WindowListSnapshot(desktops: desktops, windows: [window(1), window(2)])
        store.refresh(snapshot)
        await store.waitForRefresh()
        let first = store.images[1]
        clock.age()

        store.refresh(snapshot)
        await store.waitForRefresh()

        #expect(first != nil)
        #expect(store.images[1] === first)
    }

    @Test func capturesWindowsWithoutAPictureFirstThenTheRestInListOrder() async {
        let clock = TestClock()
        let capturer = RecordingCapturer()
        let store = ThumbnailStore(capturer: capturer, now: { clock.now })
        store.refresh(WindowListSnapshot(desktops: desktops, windows: [window(1), window(2)]))
        await store.waitForRefresh()
        clock.age()

        store.refresh(WindowListSnapshot(desktops: desktops, windows: [window(1), window(3), window(2), window(4)]))
        await store.waitForRefresh()

        #expect(capturer.requests.withLock { $0 } == [[1, 2], [3, 4, 1, 2]])
    }

    @Test func doesNotRetakeAPictureTakenInTheLastFewSeconds() async {
        let clock = TestClock()
        let capturer = RecordingCapturer()
        let store = ThumbnailStore(capturer: capturer, now: { clock.now })
        store.refresh(WindowListSnapshot(desktops: desktops, windows: [window(1)]))
        await store.waitForRefresh()

        clock.now += .seconds(4)
        store.refresh(WindowListSnapshot(desktops: desktops, windows: [window(1), window(2)]))
        await store.waitForRefresh()
        #expect(capturer.requests.withLock { $0 } == [[1], [2]], "1 is fresh; only the new window is taken")

        store.refresh(WindowListSnapshot(desktops: desktops, windows: [window(1), window(2)]))
        #expect(!store.isRefreshing, "nothing to take")

        clock.now += .seconds(1)
        store.refresh(WindowListSnapshot(desktops: desktops, windows: [window(1), window(2)]))
        await store.waitForRefresh()
        #expect(capturer.requests.withLock { $0 }.last == [1], "1 is now 5 s old")
    }

    @Test func aWindowWhoseCaptureFailedIsNotRetriedForAFewSeconds() async {
        let clock = TestClock()
        let capturer = RecordingCapturer(skipped: [[2]])
        let store = ThumbnailStore(capturer: capturer, now: { clock.now })
        let snapshot = WindowListSnapshot(desktops: desktops, windows: [window(1), window(2)])
        store.refresh(snapshot)
        await store.waitForRefresh()
        store.refresh(snapshot)
        await store.waitForRefresh()
        #expect(capturer.requests.withLock { $0 } == [[1, 2]], "2 failed a moment ago")
        clock.age()
        store.refresh(snapshot)
        await store.waitForRefresh()
        #expect(capturer.requests.withLock { $0 }.last == [2, 1], "tried again later, first as it has no picture")
    }

    @Test func aCancelledRefreshTakesWhatItMissedNextTime() async {
        let capturer = RecordingCapturer(delays: [.seconds(5), .zero])
        let store = ThumbnailStore(capturer: capturer)
        let snapshot = WindowListSnapshot(desktops: desktops, windows: [window(1)])
        store.refresh(snapshot)
        await Task.yield()
        store.cancel()
        #expect(!store.isRefreshing)
        store.refresh(snapshot)
        await store.waitForRefresh()
        #expect(store.images[1] != nil)
    }

    @Test func aClosedWindowWhoseNumberComesBackGetsANewPicture() async {
        let capturer = RecordingCapturer()
        let store = ThumbnailStore(capturer: capturer)
        store.refresh(WindowListSnapshot(desktops: desktops, windows: [window(1)]))
        await store.waitForRefresh()
        store.refresh(WindowListSnapshot(desktops: desktops, windows: []))
        store.refresh(WindowListSnapshot(desktops: desktops, windows: [window(1)]))
        await store.waitForRefresh()
        #expect(capturer.requests.withLock { $0 } == [[1], [1]])
    }

    @Test func forceRetakesFreshPictures() async {
        let capturer = RecordingCapturer()
        let store = ThumbnailStore(capturer: capturer)
        let snapshot = WindowListSnapshot(desktops: desktops, windows: [window(1)])
        store.refresh(snapshot)
        await store.waitForRefresh()
        store.refresh(snapshot, force: true)
        await store.waitForRefresh()
        #expect(capturer.requests.withLock { $0 } == [[1], [1]])
    }
}

@MainActor
struct ThumbnailSizeTests {
    @Test func shrinksABigWindowToFitAndKeepsItsShape() {
        let size = ThumbnailSize.pixels(forPoints: CGSize(width: 1600, height: 1000), scale: 2)
        #expect(size.width == 320)
        #expect(size.height == 200)
    }

    @Test func limitsByWhicheverSideIsTooLong() {
        let tall = ThumbnailSize.pixels(forPoints: CGSize(width: 400, height: 1600), scale: 2)
        #expect(tall.width == 55)
        #expect(tall.height == 220)
    }

    @Test func neverEnlargesASmallWindow() {
        let size = ThumbnailSize.pixels(forPoints: CGSize(width: 100, height: 60), scale: 2)
        #expect(size.width == 200)
        #expect(size.height == 120)
    }

    @Test func returnsZeroForAnEmptyWindow() {
        let size = ThumbnailSize.pixels(forPoints: .zero, scale: 2)
        #expect(size.width == 0)
        #expect(size.height == 0)
    }
}

@MainActor
struct ThumbnailCapturerFactoryTests {
    @Test func usesTheFakeOnlyWithTheFakeWindowList() throws {
        let suite = "PeekTests.thumbnailFactory"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }

        #expect(ThumbnailCapturerFactory.make(defaults: defaults) is SystemThumbnailCapturer)
        defaults.set(true, forKey: "PeekFakeWindowList")
        #expect(ThumbnailCapturerFactory.make(defaults: defaults) is FakeThumbnailCapturer)
    }
}
