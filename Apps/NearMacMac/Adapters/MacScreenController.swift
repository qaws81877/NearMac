import AppKit
import CoreGraphics
import Foundation
import IOKit.pwr_mgt
import NearMacCore

/// Isolated screen lock/unlock adapter. Public lock APIs are incomplete, so lock uses the session locker
/// and unlock injects keystrokes only after permission checks.
actor MacScreenController: ScreenControlling {
    func isLocked() async -> Bool {
        Self.sessionIsLocked()
    }

    func lock() async throws {
        if Self.sessionIsLocked() { return }
        let locked = Self.lockSession()
        if !locked {
            MacLog.screen.error("Screen lock adapter failed")
            throw NearMacError.keychainFailure
        }
    }

    func unlock(password: String) async throws {
        guard Self.sessionIsLocked() else { return }
        guard MacPermissionChecker.canInjectUnlockInput() else {
            throw NearMacError.unlockPermissionDenied
        }
        Self.wakeDisplay()
        try await Task.sleep(nanoseconds: 350_000_000)
        Self.typePassword(password)
        Self.pressReturn()
    }

    nonisolated static func sessionIsLocked() -> Bool {
        guard let info = CGSessionCopyCurrentDictionary() as? [String: Any] else { return false }
        if let locked = info["CGSSessionScreenIsLocked"] as? Bool {
            return locked
        }
        if let locked = info["CGSSessionScreenIsLocked"] as? Int {
            return locked != 0
        }
        return false
    }

    private static func lockSession() -> Bool {
        let path = "/System/Library/PrivateFrameworks/login.framework/Versions/Current/login"
        guard let handle = dlopen(path, RTLD_LAZY) else { return false }
        typealias LockFn = @convention(c) () -> Int32
        guard let symbol = dlsym(handle, "SACLockScreenImmediate") else { return false }
        let lock = unsafeBitCast(symbol, to: LockFn.self)
        return lock() == 0
    }

    private static func wakeDisplay() {
        var assertion: IOPMAssertionID = 0
        IOPMAssertionDeclareUserActivity(
            "NearMac unlock" as CFString,
            kIOPMUserActiveLocal,
            &assertion
        )
    }

    private static func typePassword(_ password: String) {
        for scalar in password.utf16 {
            var chars = [UniChar(scalar)]
            if let down = CGEvent(keyboardEventSource: nil, virtualKey: 0, keyDown: true) {
                down.keyboardSetUnicodeString(stringLength: 1, unicodeString: &chars)
                down.post(tap: .cghidEventTap)
            }
            if let up = CGEvent(keyboardEventSource: nil, virtualKey: 0, keyDown: false) {
                up.keyboardSetUnicodeString(stringLength: 1, unicodeString: &chars)
                up.post(tap: .cghidEventTap)
            }
        }
    }

    private static func pressReturn() {
        let key: CGKeyCode = 36
        CGEvent(keyboardEventSource: nil, virtualKey: key, keyDown: true)?.post(tap: .cghidEventTap)
        CGEvent(keyboardEventSource: nil, virtualKey: key, keyDown: false)?.post(tap: .cghidEventTap)
    }
}
