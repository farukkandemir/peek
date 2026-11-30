import ApplicationServices
import CoreGraphics

// Private Apple APIs: undocumented, used by AltTab and DockDoor, and may change with any macOS update.
// Every private call in Peek lives in this folder so an update breaks one place.

typealias CGSConnectionID = Int32
typealias CGSSpaceID = UInt64

@_silgen_name("CGSMainConnectionID")
private func CGSMainConnectionID() -> CGSConnectionID

@_silgen_name("CGSCopyManagedDisplaySpaces")
private func CGSCopyManagedDisplaySpaces(_ cid: CGSConnectionID) -> Unmanaged<CFArray>?

@_silgen_name("CGSCopySpacesForWindows")
private func CGSCopySpacesForWindows(_ cid: CGSConnectionID, _ mask: Int32, _ windowIDs: CFArray) -> Unmanaged<CFArray>?

@_silgen_name("_AXUIElementGetWindow")
private func _AXUIElementGetWindow(_ element: AXUIElement, _ windowID: UnsafeMutablePointer<CGWindowID>) -> AXError

enum SkyLight {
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
}
