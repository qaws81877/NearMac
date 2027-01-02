import Foundation
import NearMacCore

enum ScenarioCatalog {
    static let names: [String] = [
        "pairing-qr-ttl",
        "proximity-seated",
        "proximity-leave-5m",
        "proximity-signal-loss",
        "proximity-sleep-wake",
        "unlock-near-and-input",
        "unlock-immediate",
        "unlock-reject-reuse",
        "unlock-reject-expired",
        "unlock-reject-tamper",
        "manual-lock",
        "pause-resume",
        "remote-lock",
        "calibration",
    ]

    static func run(_ name: String) async throws -> ScenarioReport {
        switch name {
        case "pairing-qr-ttl":
            return try await pairingQRTTL()
        case "proximity-seated":
            return try await proximitySeated()
        case "proximity-leave-5m":
            return try await proximityLeaveFiveMeters()
        case "proximity-signal-loss":
            return try await proximitySignalLoss()
        case "proximity-sleep-wake":
            return try await proximitySleepWake()
        case "unlock-near-and-input":
            return try await unlockNearAndInput()
        case "unlock-immediate":
            return try await unlockImmediate()
        case "unlock-reject-reuse":
            return try await unlockRejectReuse()
        case "unlock-reject-expired":
            return try await unlockRejectExpired()
        case "unlock-reject-tamper":
            return try await unlockRejectTamper()
        case "manual-lock":
            return try await manualLock()
        case "pause-resume":
            return try await pauseResume()
        case "remote-lock":
            return try await remoteLock()
        case "calibration":
            return try await calibration()
        default:
            throw ScenarioError.unknownScenario(name)
        }
    }

    private static func pairingQRTTL() async throws -> ScenarioReport {
        let harness = ScenarioHarness()
        await harness.controller.beginPairing()
        await harness.record("beginPairing")
        let payload = try await harness.controller.startPairing()
        await harness.record("startPairing")
        let uri = payload.encodeURI()
        let decoded = try PairingPayload.decodeURI(uri, now: harness.clock.now())
        harness.expect(decoded.sessionID == payload.sessionID, "decoded sessionID should match")
        harness.expect(decoded.secret == payload.secret, "decoded secret should match")
        harness.expect(uri.hasPrefix("nearmac://pair?p="), "URI should use nearmac://pair?p=")
        await harness.record("decodeURI", detail: "fresh")

        harness.clock.advance(121)
        do {
            _ = try PairingPayload.decodeURI(uri, now: harness.clock.now())
            harness.expect(false, "expired QR should throw payloadExpired")
        } catch NearMacError.payloadExpired {
            await harness.record("decodeURI", detail: "expired")
        }

        harness.clock.set(payload.issuedAt)
        let phone = DeviceID()
        let pairing = try await harness.controller.completePairing(
            confirm: PairingConfirm(phoneDeviceID: phone, sessionID: payload.sessionID)
        )
        await harness.record("completePairing")
        harness.expect(pairing.sessionID == payload.sessionID, "pairing confirm should keep sessionID")
        harness.expect(await harness.controller.state == .monitoring, "state should be monitoring")
        harness.expect(await harness.keychain.passwordLoadCount == 0, "pairing must not load unlock password")
        return await harness.report(scenario: "pairing-qr-ttl")
    }

    private static func proximitySeated() async throws -> ScenarioReport {
        let harness = ScenarioHarness()
        try await harness.pair()
        await harness.feedTrace(RSSIExperiment.seatedOcclusion(), action: "ingestRSSI.seatedOcclusion")
        await harness.feedTrace(RSSIExperiment.hallwayPass(), action: "ingestRSSI.hallwayPass")
        harness.expect(await harness.screen.locked == false, "seated occlusion and hallway must not lock")
        harness.expect(await harness.screen.lockAttempts == 0, "lockAttempts should stay 0")
        harness.expect(await harness.keychain.passwordLoadCount == 0, "passwordLoadCount should stay 0")
        let state = await harness.controller.state
        harness.expect(state == .monitoring || state == .awayGrace, "state should stay near monitoring, got \(state)")
        if state == .awayGrace {
            harness.expect(false, "hallway/occlusion should not enter awayGrace")
        }
        return await harness.report(scenario: "proximity-seated")
    }

    private static func proximityLeaveFiveMeters() async throws -> ScenarioReport {
        let harness = ScenarioHarness()
        try await harness.pair()
        await harness.feed(rssi: -55, seconds: 8, action: "ingestRSSI.near")
        await harness.feedTrace(RSSIExperiment.leaveFiveMeters(), action: "ingestRSSI.leaveFiveMeters")
        harness.clock.advance(6)
        await harness.controller.tick()
        await harness.record("tick.graceExpired")
        harness.expect(await harness.controller.state == .locked, "5 m leave should lock after grace")
        harness.expect(await harness.screen.locked == true, "screen should be locked")
        harness.expect(await harness.screen.lockAttempts >= 1, "lockAttempts should be >= 1")
        harness.expect(await harness.keychain.passwordLoadCount == 0, "lock path must not load password")
        return await harness.report(scenario: "proximity-leave-5m")
    }

    private static func proximitySignalLoss() async throws -> ScenarioReport {
        let harness = ScenarioHarness()
        try await harness.pair()
        await harness.feedTrace(RSSIExperiment.signalLoss(), action: "ingestRSSI.signalLoss")
        harness.clock.advance(6)
        await harness.controller.tick()
        await harness.record("tick.afterSignalLoss")
        harness.expect(await harness.controller.snapshot().band == .signalLost, "band should be signalLost")
        harness.expect(await harness.controller.state == .locked, "signal loss should lock after grace")
        harness.expect(await harness.screen.locked == true, "screen should be locked")
        harness.expect(await harness.keychain.passwordLoadCount == 0, "passwordLoadCount should stay 0")
        return await harness.report(scenario: "proximity-signal-loss")
    }

    private static func proximitySleepWake() async throws -> ScenarioReport {
        let harness = ScenarioHarness()
        try await harness.pair()
        await harness.feed(rssi: -55, seconds: 8, action: "ingestRSSI.near")
        await harness.controller.handleSleep()
        await harness.record("handleSleep")
        harness.expect(await harness.controller.state == .locked, "sleep should lock")
        harness.expect(await harness.controller.snapshot().band == .unknown, "sleep should reset band")

        await harness.controller.handleWake()
        await harness.record("handleWake")
        harness.clock.advance(30)
        await harness.ingest(-86, action: "ingestRSSI.afterSleepGap")
        harness.expect(await harness.controller.snapshot().band != .near, "far resume after 30s gap must not be near")
        harness.clock.advance(6)
        await harness.controller.tick()
        await harness.record("tick.afterWake")
        harness.expect(await harness.screen.locked == true, "screen should stay locked")
        harness.expect(await harness.keychain.passwordLoadCount == 0, "passwordLoadCount should stay 0")
        return await harness.report(scenario: "proximity-sleep-wake")
    }

    private static func lockByLeaving(_ harness: ScenarioHarness) async {
        await harness.feed(rssi: -55, seconds: 8, action: "ingestRSSI.near")
        await harness.feed(rssi: -88, seconds: 8, action: "ingestRSSI.far")
        harness.clock.advance(6)
        await harness.controller.tick()
        await harness.record("tick.locked")
    }

    private static func completeUnlock(_ harness: ScenarioHarness) async throws {
        let challenge = try requireChallenge(await harness.controller.currentChallenge())
        await harness.record("issueUnlockChallenge")
        let response = try await harness.controller.respond(to: challenge)
        try await harness.controller.verifyUnlockResponse(response)
        await harness.record("verifyUnlockResponse")
    }

    private static func unlockNearAndInput() async throws -> ScenarioReport {
        var settings = SessionSettings()
        settings.unlockMode = .nearAndInput
        let harness = ScenarioHarness(settings: settings)
        try await harness.pair(unlockMode: .nearAndInput)
        await lockByLeaving(harness)
        await harness.feed(rssi: -55, seconds: 8, action: "ingestRSSI.returnNear")
        await harness.controller.tick()
        await harness.record("tick.withoutInput")
        harness.expect(await harness.controller.currentChallenge() == nil, "nearAndInput must wait for input")
        harness.expect(await harness.keychain.passwordLoadCount == 0, "no password read before input")

        await harness.controller.noteUserInput()
        await harness.record("noteUserInput")
        try await completeUnlock(harness)
        harness.expect(await harness.screen.locked == false, "valid HMAC after input should unlock")
        harness.expect(await harness.keychain.passwordLoadCount == 1, "passwordLoadCount should be 1")
        harness.expect(await harness.controller.state == .monitoring, "state should return to monitoring")
        return await harness.report(scenario: "unlock-near-and-input")
    }

    private static func unlockImmediate() async throws -> ScenarioReport {
        var settings = SessionSettings()
        settings.unlockMode = .immediateOnNear
        let harness = ScenarioHarness(settings: settings)
        try await harness.pair(unlockMode: .immediateOnNear)
        await lockByLeaving(harness)
        await harness.feed(rssi: -55, seconds: 8, action: "ingestRSSI.returnNear")
        await harness.controller.tick()
        await harness.record("tick.immediateOnNear")
        harness.expect(await harness.controller.currentChallenge() != nil, "immediateOnNear should issue a challenge")
        try await completeUnlock(harness)
        harness.expect(await harness.screen.locked == false, "immediateOnNear should unlock")
        harness.expect(await harness.keychain.passwordLoadCount == 1, "passwordLoadCount should be 1")
        return await harness.report(scenario: "unlock-immediate")
    }

    private static func unlockRejectReuse() async throws -> ScenarioReport {
        let harness = ScenarioHarness()
        try await harness.pair()
        await lockByLeaving(harness)
        await harness.feed(rssi: -55, seconds: 8, action: "ingestRSSI.returnNear")
        await harness.controller.noteUserInput()
        await harness.record("noteUserInput")
        let challenge = try requireChallenge(await harness.controller.currentChallenge())
        let response = try await harness.controller.respond(to: challenge)
        try await harness.controller.verifyUnlockResponse(response)
        await harness.record("verifyUnlockResponse.first")
        harness.expect(await harness.keychain.passwordLoadCount == 1, "first unlock loads password once")

        await harness.screen.simulateManualLock()
        await harness.controller.noteExternalLock()
        await harness.record("noteExternalLock")
        do {
            try await harness.controller.verifyUnlockResponse(response)
            harness.expect(false, "nonce reuse should fail")
        } catch {
            await harness.record("verifyUnlockResponse.reuse", detail: String(describing: error))
        }
        harness.expect(await harness.screen.locked == true, "reuse must leave screen locked")
        harness.expect(await harness.keychain.passwordLoadCount == 1, "reuse must not load password again")
        return await harness.report(scenario: "unlock-reject-reuse")
    }

    private static func unlockRejectExpired() async throws -> ScenarioReport {
        let harness = ScenarioHarness()
        try await harness.pair()
        await lockByLeaving(harness)
        await harness.feed(rssi: -55, seconds: 8, action: "ingestRSSI.returnNear")
        await harness.controller.noteUserInput()
        await harness.record("noteUserInput")
        let challenge = try requireChallenge(await harness.controller.currentChallenge())
        let response = try await harness.controller.respond(to: challenge)
        harness.clock.advance(9)
        do {
            try await harness.controller.verifyUnlockResponse(response)
            harness.expect(false, "expired nonce should fail")
        } catch {
            await harness.record("verifyUnlockResponse.expired", detail: String(describing: error))
        }
        harness.expect(await harness.screen.locked == true, "expired challenge must leave screen locked")
        harness.expect(await harness.keychain.passwordLoadCount == 0, "expired challenge must not load password")
        return await harness.report(scenario: "unlock-reject-expired")
    }

    private static func unlockRejectTamper() async throws -> ScenarioReport {
        let harness = ScenarioHarness()
        try await harness.pair()
        await lockByLeaving(harness)
        await harness.feed(rssi: -55, seconds: 8, action: "ingestRSSI.returnNear")
        await harness.controller.noteUserInput()
        await harness.record("noteUserInput")
        let challenge = try requireChallenge(await harness.controller.currentChallenge())
        var response = try await harness.controller.respond(to: challenge)
        response.mac[0] ^= 0xff
        do {
            try await harness.controller.verifyUnlockResponse(response)
            harness.expect(false, "tampered HMAC should fail")
        } catch {
            await harness.record("verifyUnlockResponse.tamper", detail: String(describing: error))
        }
        harness.expect(await harness.screen.locked == true, "tamper must leave screen locked")
        harness.expect(await harness.keychain.passwordLoadCount == 0, "tamper must not load password")
        return await harness.report(scenario: "unlock-reject-tamper")
    }

    private static func manualLock() async throws -> ScenarioReport {
        let harness = ScenarioHarness()
        try await harness.pair()
        await harness.feed(rssi: -55, seconds: 8, action: "ingestRSSI.near")
        await harness.controller.handleManualLock()
        await harness.record("handleManualLock")
        harness.expect(await harness.controller.state == .manualHold, "manual lock should enter manualHold")
        harness.expect(await harness.screen.locked == true, "screen should lock")

        await harness.feed(rssi: -55, seconds: 4, action: "ingestRSSI.stillNear")
        await harness.controller.noteUserInput()
        await harness.record("noteUserInput.beforeDeparture")
        harness.expect(await harness.controller.currentChallenge() == nil, "must not unlock before departure")
        harness.expect(await harness.keychain.passwordLoadCount == 0, "passwordLoadCount should stay 0")

        await harness.screen.simulateManualLock()
        await harness.controller.noteExternalLock()
        await harness.record("noteExternalLock")
        return await harness.report(scenario: "manual-lock")
    }

    private static func pauseResume() async throws -> ScenarioReport {
        let harness = ScenarioHarness()
        try await harness.pair()
        await harness.feed(rssi: -55, seconds: 8, action: "ingestRSSI.near")
        var settings = await harness.controller.settings
        settings.paused = true
        try await harness.controller.updateSettings(settings)
        await harness.record("pause")
        harness.expect(await harness.controller.state == .paused, "state should be paused")

        await harness.feed(rssi: -88, seconds: 8, action: "ingestRSSI.farWhilePaused")
        harness.clock.advance(6)
        await harness.controller.tick()
        await harness.controller.handleSleep()
        await harness.record("sleepWhilePaused")
        harness.expect(await harness.controller.state == .paused, "pause should ignore auto lock")
        harness.expect(await harness.screen.locked == false, "pause should not lock the screen")
        harness.expect(await harness.screen.lockAttempts == 0, "lockAttempts should stay 0 while paused")

        settings.paused = false
        try await harness.controller.updateSettings(settings)
        await harness.record("resume")
        harness.expect(await harness.controller.state == .monitoring, "resume should return to monitoring")
        await harness.feed(rssi: -88, seconds: 8, action: "ingestRSSI.farAfterResume")
        harness.clock.advance(6)
        await harness.controller.tick()
        await harness.record("tick.afterResume")
        harness.expect(await harness.controller.state == .locked, "after resume, far RSSI should lock")
        harness.expect(await harness.keychain.passwordLoadCount == 0, "passwordLoadCount should stay 0")
        return await harness.report(scenario: "pause-resume")
    }

    private static func remoteLock() async throws -> ScenarioReport {
        let harness = ScenarioHarness()
        try await harness.pair()
        await harness.feed(rssi: -55, seconds: 8, action: "ingestRSSI.near")
        guard let pairing = await harness.controller.pairing else {
            harness.expect(false, "pairing required")
            return await harness.report(scenario: "remote-lock")
        }
        var bad = RemoteLockRequest.sign(sessionID: pairing.sessionID, secret: pairing.secret, clock: harness.clock)
        bad.mac[0] ^= 0x01
        do {
            try await harness.controller.handleRemoteLock(bad)
            harness.expect(false, "tampered remote lock should fail")
        } catch {
            await harness.record("handleRemoteLock.tamper", detail: String(describing: error))
        }
        harness.expect(await harness.screen.locked == false, "tampered remote lock must not lock")

        let good = RemoteLockRequest.sign(sessionID: pairing.sessionID, secret: pairing.secret, clock: harness.clock)
        try await harness.controller.handleRemoteLock(good)
        await harness.record("handleRemoteLock")
        harness.expect(await harness.controller.state == .manualHold, "remote lock should enter manualHold")
        harness.expect(await harness.screen.locked == true, "remote lock should lock the screen")
        harness.expect(await harness.keychain.passwordLoadCount == 0, "remote lock must not load password")
        return await harness.report(scenario: "remote-lock")
    }

    private static func calibration() async throws -> ScenarioReport {
        let harness = ScenarioHarness()
        try await harness.pair()
        await harness.controller.startCalibration()
        await harness.record("startCalibration")
        for _ in 0..<5 {
            await harness.ingest(-56, action: "ingestRSSI.calibration")
            harness.clock.advance(1)
        }
        do {
            _ = try await harness.controller.finishCalibration()
            harness.expect(false, "finish before 10s should fail")
        } catch {
            await harness.record("finishCalibration.tooEarly", detail: String(describing: error))
        }
        for _ in 0..<5 {
            await harness.ingest(-56, action: "ingestRSSI.calibration")
            harness.clock.advance(1)
        }
        let result = try await harness.controller.finishCalibration()
        try await harness.controller.applyCalibration(result)
        await harness.record("applyCalibration", detail: "fineTune=\(result.fineTuneRSSI)")
        harness.expect(result.sampleCount == 10, "calibration should keep 10 samples")
        harness.expect(result.seatedMedianRSSI == -56, "seated median should be -56")
        harness.expect(await harness.controller.settings.fineTuneRSSI == 2, "fineTuneRSSI should become 2")
        harness.expect(await harness.keychain.passwordLoadCount == 0, "calibration must not load password")
        return await harness.report(scenario: "calibration")
    }
}

private func requireChallenge(_ challenge: AuthChallenge?) throws -> AuthChallenge {
    guard let challenge else {
        throw NearMacError.nonceUnknown
    }
    return challenge
}
