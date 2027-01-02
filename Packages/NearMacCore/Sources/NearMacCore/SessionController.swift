import Foundation

public enum SessionState: String, Sendable, Equatable, CaseIterable {
    case unpaired
    case pairing
    case monitoring
    case awayGrace
    case locked
    case unlockChallenge
    case manualHold
    case paused
}

public enum SessionEvent: Sendable, Equatable {
    case beginPairing
    case pairingSucceeded
    case pairingFailed
    case unpair
    case proximityNear
    case proximityFar
    case signalLost
    case graceExpired
    case userInput
    case challengeSucceeded
    case challengeFailed
    case manualLock
    case pause
    case resume
    case disableAutoUnlock
}

public struct SessionSnapshot: Sendable, Equatable {
    public var state: SessionState
    public var band: ProximityBand
    public var pairing: PairingRecord?
    public var settings: SessionSettings
    public var lastFilteredRSSI: Double?
    public var passwordLoadCountHint: Int

    public init(
        state: SessionState,
        band: ProximityBand,
        pairing: PairingRecord?,
        settings: SessionSettings,
        lastFilteredRSSI: Double?,
        passwordLoadCountHint: Int
    ) {
        self.state = state
        self.band = band
        self.pairing = pairing
        self.settings = settings
        self.lastFilteredRSSI = lastFilteredRSSI
        self.passwordLoadCountHint = passwordLoadCountHint
    }
}

/// Owns pairing, proximity classification, lock policy, and Keychain password use.
/// Callers feed RSSI samples and user events; they never read the unlock password.
public actor SessionController {
    public private(set) var state: SessionState = .unpaired
    public private(set) var settings: SessionSettings
    public private(set) var pairing: PairingRecord?
    public private(set) var lastFiltered: FilteredRSSI?

    private var filter: RSSIFilter
    private var authenticator: ChallengeAuthenticator
    private var pendingChallenge: AuthChallenge?
    private var graceDeadline: Date?
    private var departedSinceManualLock = false
    private var stateBeforePause: SessionState = .monitoring
    private var pendingPairing: PairingPayload?
    private var unlockHardwareReady = true
    private var calibration: CalibrationSession?

    private let clock: Clock
    private let random: RandomBytes
    private let keychain: KeychainStore
    private let screen: ScreenControlling

    public init(
        clock: Clock,
        random: RandomBytes,
        keychain: KeychainStore,
        screen: ScreenControlling,
        settings: SessionSettings = SessionSettings()
    ) {
        self.clock = clock
        self.random = random
        self.keychain = keychain
        self.screen = screen
        self.settings = settings
        self.filter = RSSIFilter(config: settings.filterConfig)
        self.authenticator = ChallengeAuthenticator()
    }

    public func snapshot(passwordLoadCountHint: Int = 0) -> SessionSnapshot {
        SessionSnapshot(
            state: state,
            band: filter.currentBand(),
            pairing: pairing,
            settings: settings,
            lastFilteredRSSI: lastFiltered?.filtered,
            passwordLoadCountHint: passwordLoadCountHint
        )
    }

    public func beginPairing() {
        guard state == .unpaired else { return }
        state = .pairing
    }

    public func startPairing(macDeviceID: DeviceID = DeviceID()) throws -> PairingPayload {
        guard pairing == nil else { throw NearMacError.alreadyPaired }
        let payload = try PairingPayload.make(macDeviceID: macDeviceID, clock: clock, random: random)
        pendingPairing = payload
        state = .pairing
        return payload
    }

    public func pendingPairingPayload() -> PairingPayload? { pendingPairing }

    public func failPairing() {
        pendingPairing = nil
        if pairing == nil {
            state = .unpaired
        }
    }

    public func completePairing(_ record: PairingRecord) async throws {
        pairing = record
        pendingPairing = nil
        try await keychain.savePairingSecret(record.secret)
        filter = RSSIFilter(config: settings.filterConfig)
        departedSinceManualLock = false
        state = settings.paused ? .paused : .monitoring
    }

    public func completePairing(confirm: PairingConfirm) async throws -> PairingRecord {
        guard let payload = pendingPairing else { throw NearMacError.notPaired }
        if payload.isExpired(at: clock.now()) {
            pendingPairing = nil
            state = .unpaired
            throw NearMacError.payloadExpired
        }
        guard confirm.sessionID == payload.sessionID else { throw NearMacError.invalidPayload }
        let record = PairingRecord(
            macDeviceID: payload.macDeviceID,
            phoneDeviceID: confirm.phoneDeviceID,
            sessionID: payload.sessionID,
            secret: payload.secret,
            serviceUUID: payload.serviceUUID,
            pairedAt: clock.now()
        )
        try await completePairing(record)
        return record
    }

    public func restorePairing(_ record: PairingRecord) async throws {
        pairing = record
        pendingPairing = nil
        try await keychain.savePairingSecret(record.secret)
        filter = RSSIFilter(config: settings.filterConfig)
        departedSinceManualLock = false
        state = settings.paused ? .paused : .monitoring
    }

    public func setUnlockHardwareReady(_ ready: Bool) {
        unlockHardwareReady = ready
    }

    public func startCalibration() {
        var session = CalibrationSession()
        session.start(at: clock.now())
        calibration = session
    }

    public func calibrationSnapshot() -> CalibrationSession? { calibration }

    public func finishCalibration() throws -> CalibrationResult {
        guard let session = calibration else { throw NearMacError.calibrationInsufficient }
        guard session.isComplete(at: clock.now()) else { throw NearMacError.calibrationInsufficient }
        let result = try session.result(preset: settings.distancePreset)
        calibration = nil
        return result
    }

    public func applyCalibration(_ result: CalibrationResult) async throws {
        var next = settings
        next.fineTuneRSSI = result.fineTuneRSSI
        try await updateSettings(next)
    }

    public func cancelCalibration() {
        calibration = nil
    }

    public func storeUnlockPassword(_ password: String) async throws {
        guard pairing != nil else { throw NearMacError.notPaired }
        try await keychain.saveUnlockPassword(password)
    }

    public func unpair() async throws {
        pairing = nil
        pendingPairing = nil
        pendingChallenge = nil
        graceDeadline = nil
        calibration = nil
        filter.reset()
        lastFiltered = nil
        state = .unpaired
        try await keychain.deleteUnlockPassword()
        try await keychain.deletePairingSecret()
    }

    public func updateSettings(_ newSettings: SessionSettings) async throws {
        let disablingUnlock = settings.autoUnlockEnabled && !newSettings.autoUnlockEnabled
        settings = newSettings
        filter = RSSIFilter(config: newSettings.filterConfig)
        if disablingUnlock {
            try await keychain.deleteUnlockPassword()
        }
        if newSettings.paused, state != .unpaired, state != .pairing {
            stateBeforePause = state == .paused ? stateBeforePause : state
            state = .paused
        } else if !newSettings.paused, state == .paused {
            state = pairing == nil ? .unpaired : .monitoring
        }
    }

    public func handleManualLock() async {
        guard pairing != nil, !settings.paused else { return }
        departedSinceManualLock = false
        pendingChallenge = nil
        if await screen.isLocked() == false {
            try? await screen.lock()
        }
        state = .manualHold
    }

    public func handleRemoteLock(_ request: RemoteLockRequest) async throws {
        guard let pairing else { throw NearMacError.notPaired }
        try request.verify(secret: pairing.secret, expectedSession: pairing.sessionID, clock: clock)
        await handleManualLock()
    }

    public func noteExternalLock() async {
        guard pairing != nil, !settings.paused else { return }
        guard await screen.isLocked() else { return }
        if state == .monitoring || state == .awayGrace {
            departedSinceManualLock = false
            pendingChallenge = nil
            graceDeadline = nil
            state = .manualHold
        }
    }

    public func handleSleep() async {
        guard pairing != nil else { return }
        pendingChallenge = nil
        graceDeadline = nil
        if !settings.paused {
            if await screen.isLocked() == false {
                try? await screen.lock()
            }
            if state != .unpaired, state != .pairing {
                state = .locked
                departedSinceManualLock = true
            }
        }
        filter.reset()
        lastFiltered = nil
    }

    public func handleWake() async {
        filter.reset()
        lastFiltered = nil
        await tick()
    }

    public func ingestRSSI(_ sample: RSSISample) async {
        if calibration != nil {
            calibration?.ingest(sample)
        }
        guard pairing != nil, state != .unpaired, state != .pairing, state != .paused else { return }
        let filtered = filter.ingest(sample)
        lastFiltered = filtered
        await applyBand(filtered.band)
        await tick()
    }

    public func noteSignalIfNeeded() async {
        guard pairing != nil, state != .paused else { return }
        if filter.signalLost(at: clock.now()) {
            filter.markSignalLost()
            await applyBand(.signalLost)
        }
        await tick()
    }

    public func noteUserInput() async {
        guard settings.autoUnlockEnabled, settings.unlockMode == .nearAndInput else { return }
        await attemptUnlockIfEligible()
    }

    public func tick() async {
        guard pairing != nil, state != .paused else { return }
        if filter.signalLost(at: clock.now()), filter.currentBand() != .signalLost {
            filter.markSignalLost()
            await applyBand(.signalLost)
        }
        if state == .awayGrace, let deadline = graceDeadline, clock.now() >= deadline {
            await lockForDeparture()
        }
        if settings.autoUnlockEnabled, settings.unlockMode == .immediateOnNear {
            await attemptUnlockIfEligible()
        }
    }

    public func currentChallenge() -> AuthChallenge? { pendingChallenge }

    public func respond(to challenge: AuthChallenge) throws -> AuthResponse {
        guard let secret = pairing?.secret else { throw NearMacError.notPaired }
        return ChallengeAuthenticator.sign(challenge: challenge, secret: secret)
    }

    public func verifyUnlockResponse(_ response: AuthResponse) async throws {
        guard state == .unlockChallenge, let secret = pairing?.secret else {
            throw NearMacError.notPaired
        }
        do {
            try authenticator.verify(response, secret: secret, clock: clock)
        } catch {
            pendingChallenge = nil
            state = await screen.isLocked() ? .locked : .monitoring
            throw error
        }
        pendingChallenge = nil
        try await performUnlock()
    }

    public func issueUnlockChallenge() throws -> AuthChallenge {
        guard let session = pairing?.sessionID else { throw NearMacError.notPaired }
        let challenge = try authenticator.issue(sessionID: session, clock: clock, random: random)
        pendingChallenge = challenge
        state = .unlockChallenge
        return challenge
    }

    private func applyBand(_ band: ProximityBand) async {
        switch band {
        case .near:
            graceDeadline = nil
            if state == .awayGrace {
                state = .monitoring
            }
            if state == .manualHold, departedSinceManualLock {
                state = .locked
            }
            if settings.autoUnlockEnabled, settings.unlockMode == .immediateOnNear {
                await attemptUnlockIfEligible()
            }
        case .far, .signalLost:
            if state == .manualHold {
                departedSinceManualLock = true
            }
            if state == .monitoring || state == .manualHold {
                if settings.gracePeriod <= 0 {
                    await lockForDeparture()
                } else if state != .locked {
                    state = .awayGrace
                    graceDeadline = clock.now().addingTimeInterval(settings.gracePeriod)
                }
            }
        case .unknown:
            break
        }
    }

    private func lockForDeparture() async {
        graceDeadline = nil
        pendingChallenge = nil
        if await screen.isLocked() == false {
            try? await screen.lock()
        }
        state = .locked
        departedSinceManualLock = true
    }

    private func attemptUnlockIfEligible() async {
        guard settings.autoUnlockEnabled else { return }
        guard unlockHardwareReady else { return }
        guard pairing != nil else { return }
        guard await screen.isLocked() else { return }
        guard filter.currentBand() == .near else { return }
        if state == .manualHold, !departedSinceManualLock { return }
        guard state == .locked || state == .manualHold || state == .unlockChallenge else { return }
        if pendingChallenge == nil {
            _ = try? issueUnlockChallenge()
        }
    }

    /// Password is loaded only after the screen is confirmed locked and a challenge succeeded.
    private func performUnlock() async throws {
        guard await screen.isLocked() else {
            state = .monitoring
            return
        }
        guard let password = try await keychain.loadUnlockPassword() else {
            state = .locked
            throw NearMacError.keychainFailure
        }
        do {
            try await screen.unlock(password: password)
        } catch {
            state = .locked
            throw error
        }
        departedSinceManualLock = false
        state = .monitoring
    }
}
