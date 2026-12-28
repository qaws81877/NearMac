import Foundation

public struct CalibrationResult: Sendable, Equatable {
    public var seatedMedianRSSI: Double
    public var sampleCount: Int
    public var suggestedEnterNearRSSI: Double
    public var suggestedExitNearRSSI: Double
    public var fineTuneRSSI: Double

    public init(
        seatedMedianRSSI: Double,
        sampleCount: Int,
        suggestedEnterNearRSSI: Double,
        suggestedExitNearRSSI: Double,
        fineTuneRSSI: Double
    ) {
        self.seatedMedianRSSI = seatedMedianRSSI
        self.sampleCount = sampleCount
        self.suggestedEnterNearRSSI = suggestedEnterNearRSSI
        self.suggestedExitNearRSSI = suggestedExitNearRSSI
        self.fineTuneRSSI = fineTuneRSSI
    }
}

/// Collects seated RSSI for the first-run "책상 앞에 앉으세요" flow.
public struct CalibrationSession: Sendable {
    public static let duration: TimeInterval = 10
    public static let minimumSamples = 5
    public static let seatedMarginDB = 10.0
    public static let hysteresisDB = 6.0

    public private(set) var startedAt: Date?
    public private(set) var samples: [Double] = []

    public init() {}

    public mutating func start(at now: Date) {
        startedAt = now
        samples.removeAll()
    }

    public mutating func ingest(_ sample: RSSISample) {
        guard startedAt != nil else { return }
        samples.append(sample.rssi)
    }

    public func remaining(at now: Date) -> TimeInterval {
        guard let startedAt else { return Self.duration }
        return max(0, Self.duration - now.timeIntervalSince(startedAt))
    }

    public func isComplete(at now: Date) -> Bool {
        guard let startedAt else { return false }
        return now.timeIntervalSince(startedAt) >= Self.duration
    }

    public func result(preset: DistancePreset) throws -> CalibrationResult {
        guard samples.count >= Self.minimumSamples else {
            throw NearMacError.calibrationInsufficient
        }
        let median = Self.median(samples)
        let enter = median - Self.seatedMarginDB
        let exit = enter - Self.hysteresisDB
        let presetEnter = RSSIFilterConfig.preset(preset).enterNearRSSI
        return CalibrationResult(
            seatedMedianRSSI: median,
            sampleCount: samples.count,
            suggestedEnterNearRSSI: enter,
            suggestedExitNearRSSI: exit,
            fineTuneRSSI: enter - presetEnter
        )
    }

    static func median(_ values: [Double]) -> Double {
        let sorted = values.sorted()
        let mid = sorted.count / 2
        if sorted.count % 2 == 0 {
            return (sorted[mid - 1] + sorted[mid]) / 2
        }
        return sorted[mid]
    }
}

public struct PairingMetadata: Sendable, Equatable, Codable {
    public var macDeviceID: UUID
    public var phoneDeviceID: UUID
    public var sessionID: UUID
    public var serviceUUID: UUID
    public var pairedAt: Date

    public init(
        macDeviceID: UUID,
        phoneDeviceID: UUID,
        sessionID: UUID,
        serviceUUID: UUID,
        pairedAt: Date
    ) {
        self.macDeviceID = macDeviceID
        self.phoneDeviceID = phoneDeviceID
        self.sessionID = sessionID
        self.serviceUUID = serviceUUID
        self.pairedAt = pairedAt
    }

    public init(record: PairingRecord) {
        self.init(
            macDeviceID: record.macDeviceID.rawValue,
            phoneDeviceID: record.phoneDeviceID.rawValue,
            sessionID: record.sessionID.rawValue,
            serviceUUID: record.serviceUUID,
            pairedAt: record.pairedAt
        )
    }

    public func record(secret: SharedSecret) -> PairingRecord {
        PairingRecord(
            macDeviceID: DeviceID(macDeviceID),
            phoneDeviceID: DeviceID(phoneDeviceID),
            sessionID: SessionID(sessionID),
            secret: secret,
            serviceUUID: serviceUUID,
            pairedAt: pairedAt
        )
    }
}

public enum MenuBarPresence: String, Sendable, Equatable {
    case unpaired
    case pairing
    case nearby
    case away
    case locked
    case paused

    public var koreanLabel: String {
        switch self {
        case .unpaired: "페어링 필요"
        case .pairing: "페어링 중"
        case .nearby: "근처에 있음"
        case .away: "자리 비움"
        case .locked: "잠김"
        case .paused: "일시정지"
        }
    }

    public static func from(snapshot: SessionSnapshot, screenLocked: Bool) -> MenuBarPresence {
        switch snapshot.state {
        case .unpaired: return .unpaired
        case .pairing: return .pairing
        case .paused: return .paused
        case .locked, .manualHold, .unlockChallenge: return .locked
        case .awayGrace: return .away
        case .monitoring:
            if screenLocked { return .locked }
            switch snapshot.band {
            case .near: return .nearby
            case .far, .signalLost: return .away
            case .unknown: return .nearby
            }
        }
    }
}
