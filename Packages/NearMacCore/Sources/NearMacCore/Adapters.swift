import Foundation

public protocol KeychainStore: Sendable {
    func saveUnlockPassword(_ password: String) async throws
    func loadUnlockPassword() async throws -> String?
    func deleteUnlockPassword() async throws
    func savePairingSecret(_ secret: SharedSecret) async throws
    func loadPairingSecret() async throws -> SharedSecret?
    func deletePairingSecret() async throws
}

public protocol ScreenControlling: Sendable {
    func isLocked() async -> Bool
    func lock() async throws
    func unlock(password: String) async throws
}

public protocol BLETransport: Sendable {
    func start() async throws
    func stop() async
    func send(_ payload: [UInt8]) async throws
}

public enum UnlockMode: String, Sendable, Codable, CaseIterable {
    /// Default: unlock only after keyboard or trackpad input while the phone is near.
    case nearAndInput
    /// Unlock as soon as authenticated proximity is restored.
    case immediateOnNear
}

public struct SessionSettings: Sendable, Equatable, Codable {
    public var autoUnlockEnabled: Bool
    public var unlockMode: UnlockMode
    public var distancePreset: DistancePreset
    public var fineTuneRSSI: Double
    public var gracePeriod: TimeInterval
    public var signalLossTimeout: TimeInterval
    public var paused: Bool

    public init(
        autoUnlockEnabled: Bool = true,
        unlockMode: UnlockMode = .nearAndInput,
        distancePreset: DistancePreset = .threeMeters,
        fineTuneRSSI: Double = 0,
        gracePeriod: TimeInterval = 5,
        signalLossTimeout: TimeInterval = 15,
        paused: Bool = false
    ) {
        self.autoUnlockEnabled = autoUnlockEnabled
        self.unlockMode = unlockMode
        self.distancePreset = distancePreset
        self.fineTuneRSSI = fineTuneRSSI
        self.gracePeriod = gracePeriod
        self.signalLossTimeout = signalLossTimeout
        self.paused = paused
    }

    public var filterConfig: RSSIFilterConfig {
        var config = RSSIFilterConfig.preset(distancePreset, fineTuneRSSI: fineTuneRSSI)
        config.signalLossTimeout = signalLossTimeout
        return config
    }
}

public actor InMemoryKeychain: KeychainStore {
    public private(set) var passwordLoadCount = 0
    public private(set) var passwordDeleteCount = 0
    private var password: String?
    private var secret: SharedSecret?

    public init(password: String? = nil, secret: SharedSecret? = nil) {
        self.password = password
        self.secret = secret
    }

    public func saveUnlockPassword(_ password: String) async throws {
        self.password = password
    }

    public func loadUnlockPassword() async throws -> String? {
        passwordLoadCount += 1
        return password
    }

    public func deleteUnlockPassword() async throws {
        passwordDeleteCount += 1
        password = nil
    }

    public func savePairingSecret(_ secret: SharedSecret) async throws {
        self.secret = secret
    }

    public func loadPairingSecret() async throws -> SharedSecret? {
        secret
    }

    public func deletePairingSecret() async throws {
        secret = nil
    }

    public func peekPassword() -> String? { password }
}

public actor InMemoryScreen: ScreenControlling {
    public private(set) var locked: Bool
    public private(set) var unlockAttempts = 0
    public private(set) var lockAttempts = 0
    private let password: String

    public init(locked: Bool = false, password: String = "secret") {
        self.locked = locked
        self.password = password
    }

    public func isLocked() async -> Bool { locked }

    public func lock() async throws {
        lockAttempts += 1
        locked = true
    }

    public func unlock(password: String) async throws {
        unlockAttempts += 1
        guard password == self.password else { throw NearMacError.keychainFailure }
        locked = false
    }

    public func simulateManualLock() {
        locked = true
    }
}
