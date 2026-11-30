import ApplicationServices
import Foundation
import OSLog

// Private Apple calls for bringing one exact window to the front, switching desktops if needed.
// Same technique as AltTab and yabai. Looked up at runtime: if a macOS update removes them,
// `isAvailable` turns false and Peek falls back to public Accessibility calls instead of crashing.

nonisolated enum WindowServerFocus {
    private typealias GetProcessForPID = @convention(c) (pid_t, UnsafeMutablePointer<ProcessSerialNumber>) -> OSStatus
    private typealias SetFrontProcessWithOptions = @convention(c) (UnsafeMutablePointer<ProcessSerialNumber>, CGWindowID, UInt32) -> CGError
    private typealias PostEventRecordTo = @convention(c) (UnsafeMutablePointer<ProcessSerialNumber>, UnsafeMutablePointer<UInt8>) -> CGError

    private struct Functions {
        let getProcess: GetProcessForPID
        let setFront: SetFrontProcessWithOptions
        let postEvent: PostEventRecordTo
    }

    /// "As if the user did it", so macOS switches to the window's desktop.
    private static let userGeneratedMode: UInt32 = 0x200

    private static let functions: Functions? = {
        guard let skyLight = dlopen("/System/Library/PrivateFrameworks/SkyLight.framework/SkyLight", RTLD_LAZY),
              let hiServices = dlopen("/System/Library/Frameworks/ApplicationServices.framework/Frameworks/HIServices.framework/HIServices", RTLD_LAZY),
              let getProcess = dlsym(hiServices, "GetProcessForPID"),
              let setFront = dlsym(skyLight, "_SLPSSetFrontProcessWithOptions"),
              let postEvent = dlsym(skyLight, "SLPSPostEventRecordTo")
        else { return nil }
        return Functions(
            getProcess: unsafeBitCast(getProcess, to: GetProcessForPID.self),
            setFront: unsafeBitCast(setFront, to: SetFrontProcessWithOptions.self),
            postEvent: unsafeBitCast(postEvent, to: PostEventRecordTo.self)
        )
    }()

    private static let log = Logger(subsystem: "com.farukkandemir.Peek", category: "focus")

    static var isAvailable: Bool {
        functions != nil
    }

    /// Makes `windowID` the front window of its app and that app the front app. Returns false on failure.
    static func bringToFront(pid: pid_t, windowID: CGWindowID) -> Bool {
        guard let functions else {
            log.error("bringToFront: private functions unavailable")
            return false
        }
        var psn = ProcessSerialNumber()
        let processStatus = functions.getProcess(pid, &psn)
        guard processStatus == noErr else {
            log.error("bringToFront: GetProcessForPID(\(pid)) failed \(processStatus)")
            return false
        }
        let frontStatus = functions.setFront(&psn, windowID, userGeneratedMode)
        guard frontStatus == .success else {
            log.error("bringToFront: SetFrontProcess for window \(windowID) failed \(frontStatus.rawValue)")
            return false
        }
        makeKeyWindow(&psn, windowID, post: functions.postEvent)
        return true
    }

    /// Tells the app which of its windows should take the keyboard, with the pair of synthetic
    /// mouse-down/up records the window server sends on a click (AltTab's current layout).
    /// The click point is far outside any window so it never lands on content; the buffer is padded
    /// because the window server can read past the declared 0xf8 bytes.
    private static func makeKeyWindow(_ psn: inout ProcessSerialNumber, _ windowID: CGWindowID, post: PostEventRecordTo) {
        var bytes = [UInt8](repeating: 0, count: 0x100)
        let point = CGPoint(x: 300_000, y: 300_000)
        bytes[0x04] = 0xf8
        bytes[0x3a] = 0x10
        bytes.withUnsafeMutableBytes { raw in
            raw.storeBytes(of: point, toByteOffset: 0x10, as: CGPoint.self)
            raw.storeBytes(of: point, toByteOffset: 0x20, as: CGPoint.self)
            raw.storeBytes(of: windowID, toByteOffset: 0x3c, as: CGWindowID.self)
        }
        bytes[0x08] = 0x01
        _ = post(&psn, &bytes)
        bytes[0x08] = 0x02
        _ = post(&psn, &bytes)
    }
}
