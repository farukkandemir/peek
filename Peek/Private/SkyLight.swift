import ApplicationServices
import CoreGraphics

// Private Apple APIs: undocumented, used by AltTab and DockDoor, and may change with any macOS update.
// Every private call in Peek lives in this folder so an update breaks one place.

typealias CGSConnectionID = Int32
typealias CGSSpaceID = UInt64

@_silgen_name("CGSMainConnectionID")
nonisolated private func CGSMainConnectionID() -> CGSConnectionID

@_silgen_name("CGSCopyManagedDisplaySpaces")
nonisolated private func CGSCopyManagedDisplaySpaces(_ cid: CGSConnectionID) -> Unmanaged<CFArray>?

@_silgen_name("CGSCopySpacesForWindows")
nonisolated private func CGSCopySpacesForWindows(_ cid: CGSConnectionID, _ mask: Int32, _ windowIDs: CFArray) -> Unmanaged<CFArray>?

@_silgen_name("_AXUIElementGetWindow")
nonisolated private func _AXUIElementGetWindow(_ element: AXUIElement, _ windowID: UnsafeMutablePointer<CGWindowID>) -> AXError

@_silgen_name("_AXUIElementCreateWithRemoteToken")
nonisolated private func _AXUIElementCreateWithRemoteToken(_ token: CFData) -> Unmanaged<AXUIElement>?

nonisolated enum SkyLight {
    private static let allSpacesMask: Int32 = 0x7

    /// One entry per display: its desktops ("Spaces") and which one is current.
    static func managedDisplaySpaces() -> [[String: Any]] {
        guard let spaces = CGSCopyManagedDisplaySpaces(CGSMainConnectionID())?.takeRetainedValue() else { return [] }
        return spaces as? [[String: Any]] ?? []
    }

    /// The desktops a window is on. Empty for minimized windows and for most invisible helper windows.
    static func spaceIDs(for windowID: CGWindowID) -> [CGSSpaceID] {
        let ids = [NSNumber(value: windowID)] as CFArray
        guard let spaces = CGSCopySpacesForWindows(CGSMainConnectionID(), allSpacesMask, ids)?.takeRetainedValue() else { return [] }
        return (spaces as? [NSNumber])?.map(\.uint64Value) ?? []
    }

    /// Links an Accessibility window to the window server's ID for the same window.
    static func windowID(of element: AXUIElement) -> CGWindowID? {
        var id: CGWindowID = 0
        return _AXUIElementGetWindow(element, &id) == .success && id != 0 ? id : nil
    }

    /// Finds the Accessibility element of a window on another desktop, which an app's window list leaves out.
    /// Tries the app's element numbers one by one (AltTab's technique), within a time budget.
    /// Token layout: pid (4 bytes), 0 (4), 0x636f636f (4), element number (8).
    static func accessibilityElement(pid: pid_t, windowID target: CGWindowID, budget: Duration = .milliseconds(250)) -> AXUIElement? {
        var token = Data(count: 20)
        token.withUnsafeMutableBytes { bytes in
            bytes.storeBytes(of: pid, toByteOffset: 0, as: pid_t.self)
            bytes.storeBytes(of: UInt32(0x636f_636f), toByteOffset: 8, as: UInt32.self)
        }
        return firstElement(within: budget) { elementNumber in
            token.withUnsafeMutableBytes { $0.storeBytes(of: elementNumber, toByteOffset: 12, as: UInt64.self) }
            guard let element = _AXUIElementCreateWithRemoteToken(token as CFData)?.takeRetainedValue() else { return nil }
            // Every check below is a call into the app; keep each short so a frozen app can't hold us.
            AXUIElementSetMessagingTimeout(element, 0.05)
            guard windowID(of: element) == target else { return nil }
            // Elements inside a window report that window's ID too; keep going until the window itself.
            var role: CFTypeRef?
            guard AXUIElementCopyAttributeValue(element, kAXRoleAttribute as CFString, &role) == .success,
                  role as? String == kAXWindowRole
            else { return nil }
            return element
        }
    }

    /// Tries element numbers 0, 1, 2, … until `probe` finds one or the budget runs out.
    static func firstElement(within budget: Duration, probe: (UInt64) -> AXUIElement?) -> AXUIElement? {
        let deadline = ContinuousClock.now + budget
        var elementNumber: UInt64 = 0
        while ContinuousClock.now < deadline {
            if let element = probe(elementNumber) { return element }
            elementNumber += 1
        }
        return nil
    }
}
