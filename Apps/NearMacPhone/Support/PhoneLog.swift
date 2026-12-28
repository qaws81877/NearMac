import Foundation
import os

enum PhoneLog {
    static let app = Logger(subsystem: "app.nearmac.phone", category: "app")
    static let ble = Logger(subsystem: "app.nearmac.phone", category: "ble")
    static let keychain = Logger(subsystem: "app.nearmac.phone", category: "keychain")
}
