import AppKit
import OSLog

/// Keeps an auto-hiding Dock up while the Dock preview is open (DockDoor's technique), so moving the
/// mouse up into the preview doesn't make the Dock slide away under it.
/// Each time the Dock is told the mouse left it, Peek sends the Dock a pretend mouse move at the
/// screen edge, which the Dock takes as the mouse still being there. On release, Peek sends a pretend
/// "mouse left" so the Dock hides as usual.
final class DockRevealHold {
    private var tap: (port: CFMachPort, source: CFRunLoopSource, context: Unmanaged<DockRevealContext>)?

    var isHolding: Bool { tap != nil }

    /// `dock` is the Dock's icon list in Accessibility coordinates (origin top-left of the main screen).
    func hold(dockPID: pid_t, dock: CGRect) {
        guard tap == nil, CoreDock.autoHides else { return }
        let screen = CGDisplayBounds(CGMainDisplayID())
        let target = DockRevealTarget(dock: dock, screen: screen)
        let context = Unmanaged.passRetained(DockRevealContext(pid: dockPID, target: target))
        guard let port = CGEvent.tapCreateForPid(
            pid: dockPID,
            place: .tailAppendEventTap,
            options: .listenOnly,
            eventsOfInterest: CGEventMask(1) << DockRevealTarget.mouseExited.rawValue,
            callback: dockRevealCallback,
            userInfo: context.toOpaque()
        ), let source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, port, 0) else {
            context.release()
            Logger.dock.error("Couldn't watch the Dock to keep it up")
            return
        }
        context.takeUnretainedValue().port = port
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        tap = (port, source, context)
        // The mouse may already be off the Dock (e.g. the preview opened as the Dock was sliding away).
        if !target.region.contains(Self.mouseLocation) {
            DockRevealTarget.post(.mouseMoved, at: target.point(alignedTo: Self.mouseLocation), to: dockPID)
        }
    }

    func release() {
        guard let tap else { return }
        self.tap = nil
        CFMachPortInvalidate(tap.port)
        CFRunLoopRemoveSource(CFRunLoopGetMain(), tap.source, .commonModes)
        let context = tap.context.takeRetainedValue()
        let mouse = Self.mouseLocation
        if !context.target.region.contains(mouse) {
            DockRevealTarget.post(DockRevealTarget.mouseExited, at: context.lastPosted ?? mouse, to: context.pid)
        }
    }

    /// The mouse in Accessibility/CoreGraphics coordinates.
    private static var mouseLocation: CGPoint { CGEvent(source: nil)?.location ?? .zero }
}

/// Where to send the pretend mouse moves: on the Dock's screen edge, and which area counts as "on the Dock".
/// All in Accessibility/CoreGraphics coordinates (origin top-left of the main screen).
nonisolated struct DockRevealTarget: Equatable {
    static let mouseExited = CGEventType(rawValue: UInt32(NSEvent.EventType.mouseExited.rawValue))!
    /// Pretend moves stay this far from the screen's corners (hot corners).
    static let cornerMargin: CGFloat = 32

    /// The point on the edge; only its position along the edge changes, to follow the real mouse.
    let edgePoint: CGPoint
    let alongX: Bool
    let range: ClosedRange<CGFloat>
    /// The Dock and the screen edge behind it.
    let region: CGRect

    init(dock: CGRect, screen: CGRect) {
        let horizontal = (screen.minX + Self.cornerMargin)...max(screen.minX + Self.cornerMargin, screen.maxX - Self.cornerMargin)
        let vertical = (screen.minY + Self.cornerMargin)...max(screen.minY + Self.cornerMargin, screen.maxY - Self.cornerMargin)
        if dock.width >= dock.height {
            edgePoint = CGPoint(x: dock.midX, y: screen.maxY - 1)
            alongX = true
            range = horizontal
            region = CGRect(x: dock.minX, y: screen.maxY - dock.height, width: dock.width, height: dock.height)
        } else if dock.midX < screen.midX {
            edgePoint = CGPoint(x: screen.minX, y: dock.midY)
            alongX = false
            range = vertical
            region = CGRect(x: screen.minX, y: dock.minY, width: dock.width, height: dock.height)
        } else {
            edgePoint = CGPoint(x: screen.maxX - 1, y: dock.midY)
            alongX = false
            range = vertical
            region = CGRect(x: screen.maxX - dock.width, y: dock.minY, width: dock.width, height: dock.height)
        }
    }

    /// A point on the Dock's edge in line with `mouse`, so the Dock's magnification doesn't jump around.
    func point(alignedTo mouse: CGPoint) -> CGPoint {
        var point = edgePoint
        if alongX {
            point.x = min(max(mouse.x, range.lowerBound), range.upperBound)
        } else {
            point.y = min(max(mouse.y, range.lowerBound), range.upperBound)
        }
        return point
    }

    static func post(_ type: CGEventType, at point: CGPoint, to pid: pid_t) {
        guard let event = CGEvent(mouseEventSource: nil, mouseType: .mouseMoved, mouseCursorPosition: point, mouseButton: .left)
        else { return }
        event.type = type
        event.postToPid(pid)
    }
}

nonisolated private final class DockRevealContext {
    let pid: pid_t
    let target: DockRevealTarget
    var port: CFMachPort?
    var lastPosted: CGPoint?

    init(pid: pid_t, target: DockRevealTarget) {
        self.pid = pid
        self.target = target
    }
}

/// Runs on the main run loop for each "mouse left" the Dock receives.
nonisolated private func dockRevealCallback(
    proxy: CGEventTapProxy, type: CGEventType, event: CGEvent, userInfo: UnsafeMutableRawPointer?
) -> Unmanaged<CGEvent>? {
    guard let userInfo else { return Unmanaged.passUnretained(event) }
    let context = Unmanaged<DockRevealContext>.fromOpaque(userInfo).takeUnretainedValue()
    switch type {
    case .tapDisabledByTimeout, .tapDisabledByUserInput:
        if let port = context.port { CGEvent.tapEnable(tap: port, enable: true) }
    case DockRevealTarget.mouseExited:
        let point = context.target.point(alignedTo: event.location)
        context.lastPosted = point
        DockRevealTarget.post(.mouseMoved, at: point, to: context.pid)
    default:
        break
    }
    return Unmanaged.passUnretained(event)
}
