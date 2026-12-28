import Foundation
import os

enum MacLog {
    static let app = Logger(subsystem: "app.nearmac.mac", category: "app")
    static let ble = Logger(subsystem: "app.nearmac.mac", category: "ble")
    static let screen = Logger(subsystem: "app.nearmac.mac", category: "screen")
    static let keychain = Logger(subsystem: "app.nearmac.mac", category: "keychain")
}
