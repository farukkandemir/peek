import AppKit

/// Keeps an auto-hiding Dock up while the preview is open. `DockRevealHold` in the app; a fake in tests.
protocol DockHolding: AnyObject {
    func hold(dockPID: pid_t, dock: CGRect)
    func release()
}

extension DockRevealHold: DockHolding {}

/// Shows an app's windows above its Dock icon once the mouse rests there, and switches to the one clicked.
/// The preview stays open while the mouse is on the icon, on the preview, or in the gap between them.
final class DockPreviewController {
    static let showDelay: Duration = .milliseconds(200)
    /// How long the mouse rests on an icon before its windows are read and their pictures started.
    static let prepareDelay: Duration = .milliseconds(50)
    /// How often to check whether the mouse has left the icon and the preview.
    static let mouseCheckInterval: Duration = .milliseconds(100)

    let model = DockPreviewModel()
    private let source: WindowSource
    private let thumbnails: ThumbnailStore
    private let focuser: WindowFocusing
    private let mouseLocation: () -> CGPoint
    private let order: ([WindowInfo]) -> [WindowInfo]
    private let fallbackImage: (CGWindowID) -> CGImage?
    /// The Dock's process and icon list (Accessibility coordinates), when connected.
    private let dockList: () -> (pid: pid_t, frame: CGRect)?
    private let dockHold: DockHolding
    private lazy var panel = DockPreviewPanel(model: model, thumbnails: thumbnails, fallbackImage: fallbackImage) {
        [weak self] window in self?.select(window)
    }
    private var hover: DockHover?
    /// The hovered icon, in AppKit coordinates, as the Dock reported it (mid-slide for an auto-hiding Dock).
    private var iconFrame: CGRect?
    /// The icon the open preview belongs to, where it sits once the Dock is fully shown.
    private(set) var shownIconFrame: CGRect?
    /// The hovered app's windows, read (and their pictures started) as soon as the mouse lands on the
    /// icon, so the pictures are ready by the time the preview opens.
    private var prepared: (pid: pid_t, windows: [WindowInfo])?
    private var showTask: Task<Void, Never>?
    private var mouseTask: Task<Void, Never>?

    private(set) var isPanelVisible = false

    /// `thumbnails` should be the preview's own store: sharing the switcher's would make each cancel
    /// the other's picture updates. `order` sorts windows like the switcher (most recently used first).
    /// `fallbackImage` gives a picture taken elsewhere (the switcher's) until the preview's own arrives.
    init(
        source: WindowSource, thumbnails: ThumbnailStore, focuser: WindowFocusing,
        order: @escaping ([WindowInfo]) -> [WindowInfo] = { $0 },
        fallbackImage: @escaping (CGWindowID) -> CGImage? = { _ in nil },
        dockList: @escaping () -> (pid: pid_t, frame: CGRect)? = { nil },
        dockHold: DockHolding = DockRevealHold(),
        mouseLocation: @escaping () -> CGPoint = { NSEvent.mouseLocation }
    ) {
        self.source = source
        self.thumbnails = thumbnails
        self.focuser = focuser
        self.order = order
        self.fallbackImage = fallbackImage
        self.dockList = dockList
        self.dockHold = dockHold
        self.mouseLocation = mouseLocation
    }

    /// `accessibilityFrame` is the hovered icon in Accessibility coordinates, as the Dock reports it.
    func hoverChanged(_ hover: DockHover?, accessibilityFrame: CGRect?) {
        self.hover = hover
        iconFrame = accessibilityFrame.map {
            DockPreviewPlacement.appKitFrame(fromAccessibility: $0, mainScreenHeight: Self.mainScreenHeight)
        }
        showTask?.cancel()

        guard case .app(_, let pid?) = hover else {
            // Nothing under the mouse: it may be on its way into the preview, so the mouse check decides.
            // Another kind of Dock item (folder, Trash, an app that isn't running): close at once.
            if hover != nil { hide() }
            return
        }
        if isPanelVisible {
            // A held-up Dock can report the icon below the mouse while it is in the preview: ignore that.
            if panel.frame.contains(mouseLocation()) { return }
            // Moving along the Dock with a preview open switches it right away (or refreshes it, for the same app).
            prepare(pid)
            show(pid)
            return
        }
        showTask = Task { [weak self] in
            // Read the windows only once the mouse has paused briefly, not for every icon crossed in a quick
            // slide; their pictures then have the rest of the delay to arrive.
            try? await Task.sleep(for: Self.prepareDelay)
            guard !Task.isCancelled else { return }
            self?.prepare(pid)
            try? await Task.sleep(for: Self.showDelay - Self.prepareDelay)
            guard !Task.isCancelled else { return }
            self?.show(pid)
        }
    }

    func select(_ window: WindowInfo) {
        hide()
        focuser.focus(window)
    }

    /// Closes the preview if the mouse has left both the icon and the preview. Goes by where the mouse
    /// really is, not by what the Dock last reported, in case the Dock never reports leaving the icon.
    func checkMouse() {
        guard isPanelVisible, let icon = shownIconFrame else { return }
        let zone = DockPreviewPlacement.hoverZone(panel: panel.frame, icon: icon)
        if !zone.contains(mouseLocation()) { hide() }
    }

    private static var mainScreenHeight: CGFloat { NSScreen.screens.first?.frame.height ?? 0 }

    private func prepare(_ pid: pid_t) {
        let all = source.snapshot().windows
        let windows = order(all.filter { $0.pid == pid })
        prepared = (pid, windows)
        guard !windows.isEmpty else { return }
        thumbnails.refresh(WindowListSnapshot(windows: windows), keeping: Set(all.map(\.id)))
    }

    private func show(_ pid: pid_t) {
        guard let prepared, prepared.pid == pid, !prepared.windows.isEmpty, let icon = iconFrame else {
            hide()
            return
        }
        let screen = NSScreen.screens.first?.frame ?? .zero
        let dock = dockList()
        let dockFrame = dock.map {
            DockPreviewPlacement.appKitFrame(fromAccessibility: $0.frame, mainScreenHeight: Self.mainScreenHeight)
        }
        let settled = dockFrame.map { DockPreviewPlacement.settledIcon(icon, dock: $0, on: screen) } ?? icon
        let edge = dockFrame.map { DockPreviewPlacement.edge(ofDock: $0, on: screen) }
            ?? DockPreviewPlacement.edge(of: settled, on: screen)
        model.show(prepared.windows, of: pid)
        shownIconFrame = settled
        let away: CGVector = switch edge {
        case .bottom: CGVector(dx: 0, dy: 1)
        case .left: CGVector(dx: 1, dy: 0)
        case .right: CGVector(dx: -1, dy: 0)
        }
        panel.appear(place: { size in DockPreviewPlacement.origin(for: size, icon: settled, screen: screen, edge: edge) }, away: away)
        isPanelVisible = true
        if let dock { dockHold.hold(dockPID: dock.pid, dock: dock.frame) }
        watchMouse()
    }

    private func hide() {
        showTask?.cancel()
        mouseTask?.cancel()
        mouseTask = nil
        guard isPanelVisible else { return }
        // The content stays as it is while the preview fades out.
        panel.disappear()
        isPanelVisible = false
        shownIconFrame = nil
        dockHold.release()
    }

    private func watchMouse() {
        guard mouseTask == nil else { return }
        mouseTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: Self.mouseCheckInterval)
                guard !Task.isCancelled else { return }
                self?.checkMouse()
            }
        }
    }
}
