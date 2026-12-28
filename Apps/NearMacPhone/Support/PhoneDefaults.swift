import Foundation
import NearMacCore

enum PhoneDefaults {
    private static let pairingKey = "nearmac.phone.pairing"
    private static let deviceKey = "nearmac.phone.deviceID"
    private static let showRSSIKey = "nearmac.phone.showRSSI"

    static var phoneDeviceID: DeviceID {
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
    }

    static var showRSSI: Bool {
        get {
            if UserDefaults.standard.object(forKey: showRSSIKey) == nil { return true }
            return UserDefaults.standard.bool(forKey: showRSSIKey)
        }
        set { UserDefaults.standard.set(newValue, forKey: showRSSIKey) }
    }
}
