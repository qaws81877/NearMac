import Foundation
import NearMacCore

enum MacDefaults {
    private static let pairingKey = "nearmac.mac.pairing"
    private static let settingsKey = "nearmac.mac.settings"
    private static let deviceKey = "nearmac.mac.deviceID"
    private static let calibratedKey = "nearmac.mac.calibrated"

    static var macDeviceID: DeviceID {
        if let raw = UserDefaults.standard.string(forKey: deviceKey), let uuid = UUID(uuidString: raw) {
            return DeviceID(uuid)
        }
        let id = DeviceID()
        UserDefaults.standard.set(id.rawValue.uuidString, forKey: deviceKey)
        return id
    }

    static func savePairing(_ metadata: PairingMetadata) {
        if let data = try? JSONEncoder().encode(metadata) {
            UserDefaults.standard.set(data, forKey: pairingKey)
        }
    }

    static func loadPairing() -> PairingMetadata? {
        guard let data = UserDefaults.standard.data(forKey: pairingKey) else { return nil }
        return try? JSONDecoder().decode(PairingMetadata.self, from: data)
    }

    static func clearPairing() {
        UserDefaults.standard.removeObject(forKey: pairingKey)
        UserDefaults.standard.removeObject(forKey: calibratedKey)
    }

    static func saveSettings(_ settings: SessionSettings) {
        if let data = try? JSONEncoder().encode(settings) {
            UserDefaults.standard.set(data, forKey: settingsKey)
        }
    }

    static func loadSettings() -> SessionSettings {
        guard let data = UserDefaults.standard.data(forKey: settingsKey),
              let settings = try? JSONDecoder().decode(SessionSettings.self, from: data)
        else {
            return SessionSettings()
        }
        return settings
    }

    static var didCalibrate: Bool {
        get { UserDefaults.standard.bool(forKey: calibratedKey) }
        set { UserDefaults.standard.set(newValue, forKey: calibratedKey) }
    }
}
