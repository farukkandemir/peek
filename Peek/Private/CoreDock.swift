import ApplicationServices

@_silgen_name("CoreDockGetAutoHideEnabled")
nonisolated private func CoreDockGetAutoHideEnabled() -> UInt8  // C `Boolean`

nonisolated enum CoreDock {
    /// Whether the Dock is set to hide itself (System Settings → Desktop & Dock → Automatically hide).
    static var autoHides: Bool { CoreDockGetAutoHideEnabled() != 0 }
}
