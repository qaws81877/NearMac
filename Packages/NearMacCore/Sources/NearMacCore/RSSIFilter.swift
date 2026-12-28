import Foundation

public struct RSSISample: Sendable, Equatable {
    public var rssi: Double
    public var timestamp: Date

    public init(rssi: Double, timestamp: Date) {
        self.rssi = rssi
        self.timestamp = timestamp
    }
}

public enum FilterKind: String, Sendable, Codable, CaseIterable {
    case ewma
    case medianThenEWMA
}

public struct RSSIFilterConfig: Sendable, Equatable {
    public var kind: FilterKind
    public var medianWindow: Int
    public var ewmaAlpha: Double
    public var enterNearRSSI: Double
    public var exitNearRSSI: Double
    public var consecutiveSamples: Int
    public var signalLossTimeout: TimeInterval
    public var sleepGapThreshold: TimeInterval

    public init(
        kind: FilterKind = .ewma,
        medianWindow: Int = 1,
        ewmaAlpha: Double = 0.30,
        enterNearRSSI: Double = -68,
        exitNearRSSI: Double = -74,
        consecutiveSamples: Int = 2,
        signalLossTimeout: TimeInterval = 15,
        sleepGapThreshold: TimeInterval = 30
    ) {
        self.kind = kind
        self.medianWindow = max(1, medianWindow)
        self.ewmaAlpha = min(1, max(0.01, ewmaAlpha))
        self.enterNearRSSI = enterNearRSSI
        self.exitNearRSSI = min(exitNearRSSI, enterNearRSSI)
        self.consecutiveSamples = max(1, consecutiveSamples)
        self.signalLossTimeout = signalLossTimeout
        self.sleepGapThreshold = sleepGapThreshold
    }

    public var hysteresisWidth: Double { enterNearRSSI - exitNearRSSI }

    /// Prototype defaults chosen from synthetic traces in `RSSIExperiment`.
    public static let recommended = RSSIFilterConfig()

    public static func preset(_ preset: DistancePreset, fineTuneRSSI: Double = 0) -> RSSIFilterConfig {
        var config = RSSIFilterConfig.recommended
        switch preset {
        case .oneMeter:
            config.enterNearRSSI = -60 + fineTuneRSSI
            config.exitNearRSSI = -66 + fineTuneRSSI
        case .threeMeters:
            config.enterNearRSSI = -68 + fineTuneRSSI
            config.exitNearRSSI = -74 + fineTuneRSSI
        case .fiveMeters:
            config.enterNearRSSI = -74 + fineTuneRSSI
            config.exitNearRSSI = -80 + fineTuneRSSI
        }
        return config
    }
}

public enum DistancePreset: String, Sendable, Codable, CaseIterable {
    case oneMeter
    case threeMeters
    case fiveMeters
}

public enum ProximityBand: String, Sendable, Equatable {
    case unknown
    case near
    case far
    case signalLost
}

public struct FilteredRSSI: Sendable, Equatable {
    public var raw: Double
    public var filtered: Double
    public var band: ProximityBand
    public var timestamp: Date
    public var timestampGap: Bool
}

public struct RSSIFilter: Sendable {
    public private(set) var config: RSSIFilterConfig
    private var window: [Double] = []
    private var ewma: Double?
    private var band: ProximityBand = .unknown
    private var consecutiveNear = 0
    private var consecutiveFar = 0
    private var lastTimestamp: Date?

    public init(config: RSSIFilterConfig = .recommended) {
        self.config = config
    }

    public mutating func reset() {
        window.removeAll()
        ewma = nil
        band = .unknown
        consecutiveNear = 0
        consecutiveFar = 0
        lastTimestamp = nil
    }

    public mutating func markSignalLost() {
        band = .signalLost
        consecutiveNear = 0
        consecutiveFar = 0
    }

    public mutating func ingest(_ sample: RSSISample) -> FilteredRSSI {
        var gap = false
        if let last = lastTimestamp {
            let delta = sample.timestamp.timeIntervalSince(last)
            if delta >= config.sleepGapThreshold {
                gap = true
                window.removeAll()
                ewma = nil
                band = .unknown
                consecutiveNear = 0
                consecutiveFar = 0
            }
        }
        lastTimestamp = sample.timestamp

        window.append(sample.rssi)
        let maxWindow = config.kind == .ewma ? 1 : config.medianWindow
        if window.count > maxWindow {
            window.removeFirst(window.count - maxWindow)
        }

        let staged: Double
        switch config.kind {
        case .ewma:
            staged = sample.rssi
        case .medianThenEWMA:
            staged = median(window)
        }

        if let current = ewma {
            ewma = config.ewmaAlpha * staged + (1 - config.ewmaAlpha) * current
        } else {
            ewma = staged
        }
        let filtered = ewma ?? staged
        updateBand(filtered: filtered)
        return FilteredRSSI(
            raw: sample.rssi,
            filtered: filtered,
            band: band,
            timestamp: sample.timestamp,
            timestampGap: gap
        )
    }

    public func currentBand() -> ProximityBand { band }
    public func lastSampleAt() -> Date? { lastTimestamp }

    public func signalLost(at now: Date) -> Bool {
        guard let last = lastTimestamp else { return band == .signalLost }
        return now.timeIntervalSince(last) >= config.signalLossTimeout
    }

    private mutating func updateBand(filtered: Double) {
        if filtered >= config.enterNearRSSI {
            consecutiveNear += 1
            consecutiveFar = 0
            if consecutiveNear >= config.consecutiveSamples {
                band = .near
            }
        } else if filtered <= config.exitNearRSSI {
            consecutiveFar += 1
            consecutiveNear = 0
            if consecutiveFar >= config.consecutiveSamples {
                band = .far
            }
        } else {
            consecutiveNear = 0
            consecutiveFar = 0
        }
    }

    private func median(_ values: [Double]) -> Double {
        let sorted = values.sorted()
        let mid = sorted.count / 2
        if sorted.count % 2 == 0 {
            return (sorted[mid - 1] + sorted[mid]) / 2
        }
        return sorted[mid]
    }
}
