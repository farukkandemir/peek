import Foundation

/// Turns the raw key stream into switcher actions: hold the trigger modifier and tap Tab to open
/// and move, ` to flip between This Desktop and All Desktops, release the modifier to switch, Escape to cancel.
/// macOS sometimes drops events, so it recovers when a release goes missing.
nonisolated struct SwitcherKeys: Sendable {
    struct Modifiers: OptionSet, Sendable, Hashable {
        let rawValue: Int
        static let option = Modifiers(rawValue: 1 << 0)
        static let shift = Modifiers(rawValue: 1 << 1)
        static let command = Modifiers(rawValue: 1 << 2)
        static let control = Modifiers(rawValue: 1 << 3)
    }

    enum Event: Equatable, Sendable {
        case tab(Modifiers)
        case escape
        /// The ` key, above Tab.
        case grave
        case modifiersChanged(Modifiers)
    }

    enum Action: Equatable, Sendable {
        case open(backwards: Bool)
        case next
        case previous
        case toggleTab
        case commit
        case cancel
    }

    /// The modifier held while tapping Tab (Option while testing; Command once Peek replaces Cmd+Tab).
    let trigger: Modifiers
    private(set) var isActive = false

    init(trigger: Modifiers) {
        self.trigger = trigger
    }

    /// Returns the action to take, and whether to hide the key from the app in front.
    mutating func handle(_ event: Event) -> (action: Action?, swallow: Bool) {
        switch event {
        case .tab(let modifiers):
            let isSwitcherChord = modifiers.contains(trigger) && modifiers.subtracting([trigger, .shift]).isEmpty
            let backwards = modifiers.contains(.shift)
            if isSwitcherChord {
                if isActive { return (backwards ? .previous : .next, true) }
                isActive = true
                return (.open(backwards: backwards), true)
            }
            if isActive {
                // The modifier is up but we never saw it released: finish the switch, let Tab through.
                isActive = false
                return (.commit, false)
            }
            return (nil, false)

        case .escape:
            guard isActive else { return (nil, false) }
            isActive = false
            return (.cancel, true)

        case .grave:
            guard isActive else { return (nil, false) }
            return (.toggleTab, true)

        case .modifiersChanged(let modifiers):
            guard isActive, !modifiers.contains(trigger) else { return (nil, false) }
            isActive = false
            return (.commit, false)
        }
    }
}
