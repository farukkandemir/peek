import AppKit

/// Runs one switcher session: open on the first Tab, move on each Tab, switch on release.
final class SwitcherController {
    /// A quick tap-and-release switches without the panel flashing on screen.
    static let showDelay: Duration = .milliseconds(100)
    /// How long a switch Peek just made counts as the front window, while macOS is still catching up
    /// (switching runs in the background and can take ~0.4 s for a minimized window).
    static let pendingSwitchWindow: Duration = .seconds(1)
    /// How often the open panel checks for windows that closed (only while it is on screen).
    static let closedWindowCheckInterval: Duration = .milliseconds(500)

    let model = SwitcherModel()
    private let source: WindowSource
    private let thumbnails: ThumbnailStore
    private let focuser: WindowFocusing
    private let desktopsOfWindow: (CGWindowID) -> [CGSSpaceID]
    private var closedWindowTask: Task<Void, Never>?
    private lazy var panel = SwitcherPanel(model: model, thumbnails: thumbnails) { [weak self] tab in
        self?.show(tab)
    }
    private var recent = RecentWindows()
    private var desktopMemory = DesktopMemory()
    private var isOpen = false
    private var showTask: Task<Void, Never>?
    private var pendingSwitch: (windowID: CGWindowID, until: ContinuousClock.Instant)?

    private(set) var isPanelVisible = false

    init(
        source: WindowSource, thumbnails: ThumbnailStore, focuser: WindowFocusing,
        desktopsOfWindow: @escaping (CGWindowID) -> [CGSSpaceID] = SkyLight.spaceIDs(for:)
    ) {
        self.source = source
        self.thumbnails = thumbnails
        self.focuser = focuser
        self.desktopsOfWindow = desktopsOfWindow
        // Until Peek sees windows get focus, macOS's front-to-back order is the best guess.
        let windows = source.snapshot().windows
        for window in windows.reversed() {
            recent.noteFocused(window.id)
        }
        desktopMemory.note(windows)
    }

    /// Called by the focus tracker whenever any window gets focus. Also remembers its desktop,
    /// so it lands on the right tab if it gets minimized later.
    func noteFocused(_ id: CGWindowID) {
        recent.noteFocused(id)
        desktopMemory.note(id, on: desktopsOfWindow(id))
    }

    func handle(_ action: SwitcherKeys.Action) {
        switch action {
        case .open(let backwards):
            open(backwards: backwards)
        case .next:
            model.moveNext()
            showPanel()
        case .previous:
            model.movePrevious()
            showPanel()
        case .toggleTab:
            show(model.tab.other)
        case .commit:
            let target = isPanelVisible ? model.selectedWindow : model.quickSwitchWindow
            close()
            guard let target else { return }
            // The window may have closed since the last check: then go to its app, if it's still running.
            guard source.existingWindowIDs().contains(target.id) else {
                focuser.focusApp(target.pid)
                return
            }
            focuser.focus(target)
            recent.noteFocused(target.id)
            pendingSwitch = (target.id, ContinuousClock.now + Self.pendingSwitchWindow)
        case .cancel:
            close()
        }
    }

    private func open(backwards: Bool) {
        let current = currentWindowID()
        if let current { recent.noteFocused(current) }
        var snapshot = source.snapshot()
        snapshot.windows = recent.order(snapshot.windows)
        desktopMemory.note(snapshot.windows)
        let thisDesktop = desktopMemory.onThisDesktop(snapshot.windows, current: Set(snapshot.currentDesktops.map(\.id)))
        model.start(with: snapshot.windows, thisDesktop: thisDesktop, backwards: backwards, currentWindowID: current)
        thumbnails.refresh(snapshot)
        isOpen = true

        showTask?.cancel()
        showTask = Task { [weak self] in
            try? await Task.sleep(for: Self.showDelay)
            guard !Task.isCancelled else { return }
            self?.showPanel()
        }
    }

    /// Flipping tabs also shows the panel at once, resized and re-centered for the new tab.
    private func show(_ tab: DesktopTab) {
        guard isOpen else { return }
        model.show(tab)
        if isPanelVisible {
            panel.present()
        } else {
            showPanel()
        }
    }

    /// The window in front: the one Peek just switched to if macOS may not have caught up yet.
    private func currentWindowID() -> CGWindowID? {
        if let pendingSwitch, ContinuousClock.now < pendingSwitch.until {
            return pendingSwitch.windowID
        }
        pendingSwitch = nil
        return focuser.frontmostWindowID()
    }

    private func showPanel() {
        guard isOpen, !isPanelVisible else { return }
        showTask?.cancel()
        // Windows may have closed in the moment before the panel shows.
        model.remove(model.allWindowIDs.subtracting(source.existingWindowIDs()))
        panel.present()
        isPanelVisible = true
        watchForClosedWindows()
    }

    /// While the panel is up, drops tiles of windows that close (or whose app quits).
    private func watchForClosedWindows() {
        closedWindowTask?.cancel()
        closedWindowTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: Self.closedWindowCheckInterval)
                guard !Task.isCancelled, let self, self.isPanelVisible else { return }
                self.removeClosedWindows()
            }
        }
    }

    func removeClosedWindows() {
        let closed = model.allWindowIDs.subtracting(source.existingWindowIDs())
        guard !closed.isEmpty else { return }
        model.remove(closed)
        panel.present()
    }

    private func close() {
        showTask?.cancel()
        closedWindowTask?.cancel()
        // A quick tap-and-release never showed the pictures: don't keep taking them.
        if !isPanelVisible { thumbnails.cancel() }
        isOpen = false
        if isPanelVisible {
            panel.orderOut(nil)
            isPanelVisible = false
        }
        model.clear()
    }
}
