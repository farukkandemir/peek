import CoreGraphics
import Foundation
import Synchronization

/// Watches the keyboard system-wide with a CGEvent tap (needs Accessibility) on its own thread,
/// so a busy main thread never delays anyone's typing. Actions are delivered on the main queue, in order.
nonisolated final class KeyboardTap: Sendable {
    static let tabKeyCode: Int64 = 48
    static let escapeKeyCode: Int64 = 53
    /// The key above Tab: ` on ANSI keyboards; on ISO keyboards (e.g. Turkish) it sends the "section" code.
    static let aboveTabKeyCodes: Set<Int64> = [50, 10]

    private struct State {
        var keys: SwitcherKeys
        /// Keys whose key-down was hidden; their key-up is hidden too.
        var swallowedKeyCodes: Set<Int64> = []
    }

    private let state: Mutex<State>
    /// CFMachPort isn't marked Sendable, but enabling a tap from another thread is safe.
    private struct TapPort: @unchecked Sendable { let port: CFMachPort }
    private let port = Mutex<TapPort?>(nil)
    private let onAction: @MainActor @Sendable (SwitcherKeys.Action) -> Void

    init(trigger: SwitcherKeys.Modifiers, onAction: @escaping @MainActor @Sendable (SwitcherKeys.Action) -> Void) {
        state = Mutex(State(keys: SwitcherKeys(trigger: trigger)))
        self.onAction = onAction
    }

    var isRunning: Bool {
        port.withLock { $0 != nil }
    }

    /// Returns false when macOS refuses the tap, which happens until Accessibility is granted.
    func start() -> Bool {
        guard !isRunning else { return true }
        let mask = (1 << CGEventType.keyDown.rawValue) | (1 << CGEventType.keyUp.rawValue)
            | (1 << CGEventType.flagsChanged.rawValue)
        guard let tap = CGEvent.tapCreate(
            tap: .cgSessionEventTap,
            place: .headInsertEventTap,
            options: .defaultTap,
            eventsOfInterest: CGEventMask(mask),
            callback: keyboardTapCallback,
            userInfo: Unmanaged.passUnretained(self).toOpaque()
        ) else { return false }
        port.withLock { $0 = TapPort(port: tap) }

        let tapPort = TapPort(port: tap)
        let thread = Thread {
            let tap = tapPort.port
            let source = CFMachPortCreateRunLoopSource(nil, tap, 0)
            CFRunLoopAddSource(CFRunLoopGetCurrent(), source, .commonModes)
            CGEvent.tapEnable(tap: tap, enable: true)
            CFRunLoopRun()
        }
        thread.name = "Peek keyboard"
        thread.qualityOfService = .userInteractive
        thread.start()
        return true
    }

    fileprivate func handle(type: CGEventType, event: CGEvent) -> Unmanaged<CGEvent>? {
        let passThrough = Unmanaged.passUnretained(event)
        let keyCode = event.getIntegerValueField(.keyboardEventKeycode)

        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            // macOS turns a tap off if it was ever too slow. Turn it back on, and catch up on a
            // modifier release that may have happened while it was off.
            if let tap = port.withLock({ $0 }) { CGEvent.tapEnable(tap: tap.port, enable: true) }
            let flags = CGEventSource.flagsState(.combinedSessionState)
            deliver(state.withLock { $0.keys.handle(.modifiersChanged(Self.modifiers(flags))).action })
            return passThrough
        }

        if type == .keyUp {
            let swallow = state.withLock { $0.swallowedKeyCodes.remove(keyCode) != nil }
            return swallow ? nil : passThrough
        }

        guard let keyEvent = Self.event(type: type, keyCode: keyCode, flags: event.flags) else { return passThrough }
        let (action, swallow) = state.withLock { state in
            let result = state.keys.handle(keyEvent)
            if result.swallow { state.swallowedKeyCodes.insert(keyCode) }
            return result
        }
        deliver(action)
        return swallow ? nil : passThrough
    }

    private func deliver(_ action: SwitcherKeys.Action?) {
        guard let action else { return }
        let onAction = onAction
        DispatchQueue.main.async { onAction(action) }
    }

    /// Maps a raw keyboard event to what the switcher cares about; nil for every other key.
    static func event(type: CGEventType, keyCode: Int64, flags: CGEventFlags) -> SwitcherKeys.Event? {
        switch type {
        case .keyDown where keyCode == tabKeyCode: .tab(modifiers(flags))
        case .keyDown where keyCode == escapeKeyCode: .escape
        case .keyDown where aboveTabKeyCodes.contains(keyCode): .grave
        case .flagsChanged: .modifiersChanged(modifiers(flags))
        default: nil
        }
    }

    static func modifiers(_ flags: CGEventFlags) -> SwitcherKeys.Modifiers {
        var modifiers: SwitcherKeys.Modifiers = []
        if flags.contains(.maskAlternate) { modifiers.insert(.option) }
        if flags.contains(.maskShift) { modifiers.insert(.shift) }
        if flags.contains(.maskCommand) { modifiers.insert(.command) }
        if flags.contains(.maskControl) { modifiers.insert(.control) }
        return modifiers
    }
}

nonisolated private func keyboardTapCallback(
    proxy: CGEventTapProxy, type: CGEventType, event: CGEvent, refcon: UnsafeMutableRawPointer?
) -> Unmanaged<CGEvent>? {
    guard let refcon else { return Unmanaged.passUnretained(event) }
    return Unmanaged<KeyboardTap>.fromOpaque(refcon).takeUnretainedValue().handle(type: type, event: event)
}
