import AppKit
import ApplicationServices
import CoreGraphics
import Foundation

enum ControlPermissionStatus: String, Sendable {
    case granted
    case limited
    case denied
}

enum MacPermissionChecker {
    static var bluetoothReady: Bool = true

    static func controlPermissionName() -> String {
        let version = ProcessInfo.processInfo.operatingSystemVersion
        if version.majorVersion > 27 || (version.majorVersion == 27 && version.minorVersion >= 3) {
            return "System & App Protection Override"
        }
        if version.majorVersion == 27 {
            return "Device Control and Data Access"
        }
        return "손쉬운 사용"
    }

    static func controlStatus() -> ControlPermissionStatus {
        if isTrustedForAllApplications() {
            return .granted
        }
        if AXIsProcessTrusted() {
            return .limited
        }
        return .denied
    }

    static func canInjectUnlockInput() -> Bool {
        controlStatus() == .granted && CGPreflightPostEventAccess()
    }

    static func requestControlAccess() {
        let promptKey = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
        _ = AXIsProcessTrustedWithOptions([promptKey: true] as CFDictionary)
        _ = CGRequestPostEventAccess()
    }

    static func openControlSettings() {
        let url = URL(string: "x-apple.systempreferences:com.apple.settings.PrivacySecurity.extension?Privacy_Accessibility")
        if let url {
            NSWorkspace.shared.open(url)
        }
    }

    static func openBluetoothSettings() {
        let url = URL(string: "x-apple.systempreferences:com.apple.BluetoothSettings")
            ?? URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Bluetooth")
        if let url {
            NSWorkspace.shared.open(url)
        }
    }

    /// On macOS 27.3+, `AXIsProcessTrusted()` is true after a single-app grant.
    /// Unlock needs the all-applications target check when the symbols exist.
    private static func isTrustedForAllApplications() -> Bool {
        let version = ProcessInfo.processInfo.operatingSystemVersion
        let needsAllApps = version.majorVersion > 27 || (version.majorVersion == 27 && version.minorVersion >= 3)
        guard needsAllApps else { return AXIsProcessTrusted() }

        guard
            let option = loadCFString("kAXTrustedCheckOptionTargetBundleIdentifier"),
            let allApps = loadCFString("kAXTrustedCheckTargetAllApplications")
        else {
            return AXIsProcessTrusted() && CGPreflightPostEventAccess()
        }
        let promptKey = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
        let options: [String: Any] = [
            option: allApps,
            promptKey: false,
        ]
        return AXIsProcessTrustedWithOptions(options as CFDictionary)
    }

    private static func loadCFString(_ name: String) -> String? {
        guard let handle = dlopen("/System/Library/Frameworks/ApplicationServices.framework/ApplicationServices", RTLD_LAZY) else {
            return nil
        }
        guard let symbol = dlsym(handle, name) else { return nil }
        let pointer = symbol.assumingMemoryBound(to: CFString?.self)
        return pointer.pointee as String?
    }
}
