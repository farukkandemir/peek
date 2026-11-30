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
    private lazy var panel = SwitcherPanel(model: model, thumbnails: thumbnails)
    private var recent = RecentWindows()
    private var isOpen = false
    private var showTask: Task<Void, Never>?
    private var pendingSwitch: (windowID: CGWindowID, until: ContinuousClock.Instant)?

    private(set) var isPanelVisible = false

    init(source: WindowSource, thumbnails: ThumbnailStore, focuser: WindowFocusing) {
        self.source = source
        self.thumbnails = thumbnails
        self.focuser = focuser
        // Until Peek sees windows get focus, macOS's front-to-back order is the best guess.
        for window in source.snapshot().windows.reversed() {
            recent.noteFocused(window.id)
        }
    }

    /// Called by the focus tracker whenever any window gets focus.
    func noteFocused(_ id: CGWindowID) {
        recent.noteFocused(id)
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
        case .commit:
            let target = model.selectedWindow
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
        model.start(with: snapshot.windows, backwards: backwards, currentWindowID: current)
        thumbnails.refresh(snapshot)
        isOpen = true

        showTask?.cancel()
        showTask = Task { [weak self] in
            try? await Task.sleep(for: Self.showDelay)
            guard !Task.isCancelled else { return }
            self?.showPanel()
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
