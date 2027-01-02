import Foundation
import NearMacCore

struct ScenarioEvent: Codable, Sendable {
    var index: Int
    var action: String
    var state: String
    var band: String
    var screenLocked: Bool
    var passwordLoadCount: Int
    var passwordDeleteCount: Int
    var lockAttempts: Int
    var unlockAttempts: Int
    var lastFilteredRSSI: Double?
    var challengeIssued: Bool
    var paused: Bool
    var fineTuneRSSI: Double
    var detail: String?
}

struct ScenarioReport: Codable, Sendable {
    var scenario: String
    var ok: Bool
    var events: [ScenarioEvent]
    var failures: [String]
    var final: ScenarioEvent
}

struct ScenarioSummary: Codable, Sendable {
    var ok: Bool
    var ran: [String]
    var failed: [String]
}

enum ScenarioError: Error, CustomStringConvertible {
    case unknownScenario(String)
    case usage

    var description: String {
        switch self {
        case .unknownScenario(let name):
            return "unknown scenario: \(name)"
        case .usage:
            return """
            usage:
              nearmac-scenario list
              nearmac-scenario run <name> [--evidence PATH]
              nearmac-scenario run-all [--evidence-dir DIR]
            """
        }
    }
}

enum JSONOutput {
    static func encode<T: Encodable>(_ value: T) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return try encoder.encode(value)
    }

    static func printJSON<T: Encodable>(_ value: T) throws {
        let data = try encode(value)
        if let text = String(data: data, encoding: .utf8) {
            print(text)
        }
    }

    static func write<T: Encodable>(_ value: T, to path: String) throws {
        let url = URL(fileURLWithPath: path)
        try FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        try encode(value).write(to: url)
    }
}
