import AppKit

/// Runs one switcher session: open on the first Tab, move on each Tab, switch on release.
final class SwitcherController {
    /// A quick tap-and-release switches without the panel flashing on screen.
    static let showDelay: Duration = .milliseconds(100)
    /// How long a switch Peek just made counts as the front window, while macOS is still catching up
    /// (switching runs in the background and can take ~0.4 s for a minimized window).
    static let pendingSwitchWindow: Duration = .seconds(1)

    let model = SwitcherModel()
    private let source: WindowSource
    private let thumbnails: ThumbnailStore
    private let focuser: WindowFocusing
    private let desktopsOfWindow: (CGWindowID) -> [CGSSpaceID]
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

    /// Sorts windows most recently used first, the order the switcher shows (used by the Dock preview).
    func recentOrder(_ windows: [WindowInfo]) -> [WindowInfo] {
        recent.order(windows)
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
            if let target {
                focuser.focus(target)
                recent.noteFocused(target.id)
                pendingSwitch = (target.id, ContinuousClock.now + Self.pendingSwitchWindow)
            }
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

    /// Flipping tabs also shows the panel at once. The panel is sized on the next turn of the run loop,
    /// once SwiftUI has laid out the new tab's windows.
    private func show(_ tab: DesktopTab) {
        guard isOpen else { return }
        model.show(tab)
        let wasVisible = isPanelVisible
        showPanel()
        if wasVisible {
            DispatchQueue.main.async { [weak self] in
                guard let self, self.isPanelVisible else { return }
                self.panel.present()
            }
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
        panel.present()
        isPanelVisible = true
    }

    private func close() {
        showTask?.cancel()
        isOpen = false
        if isPanelVisible {
            panel.orderOut(nil)
            isPanelVisible = false
        }
        model.clear()
    }
}
