import Foundation
import Testing
@testable import NearMacCore

@Suite("Session sleep, pause, external lock, and calibration")
struct SessionLifecycleTests {
    @Test func sleepLocksAndResetsFilter() async throws {
        let env = try await makePairedSession()
        try await feedNear(env)
        #expect(await env.controller.snapshot().band == .near)

        await env.controller.handleSleep()
        #expect(await env.controller.state == .locked)
        #expect(await env.screen.locked == true)
        #expect(await env.controller.snapshot().band == .unknown)
        #expect(await env.controller.snapshot().lastFilteredRSSI == nil)
        #expect(await env.keychain.passwordLoadCount == 0)
    }

    @Test func wakeResetsFilterAndFarResumeIsNotNear() async throws {
        let env = try await makePairedSession()
        try await feedNear(env)
        await env.controller.handleSleep()
        await env.controller.handleWake()
        #expect(await env.controller.snapshot().band == .unknown)

        env.clock.advance(7200)
        for _ in 0..<4 {
            await env.controller.ingestRSSI(RSSISample(rssi: -86, timestamp: env.clock.now()))
            env.clock.advance(1)
        }
        #expect(await env.controller.snapshot().band != .near)
        #expect(await env.screen.locked == true)
        #expect(await env.keychain.passwordLoadCount == 0)
    }

    @Test func thirtySecondSampleGapResetsBandToUnknown() async throws {
        let env = try await makePairedSession()
        try await feedNear(env)
        #expect(await env.controller.snapshot().band == .near)

        env.clock.advance(30)
        await env.controller.ingestRSSI(RSSISample(rssi: -86, timestamp: env.clock.now()))
        #expect(await env.controller.snapshot().band == .unknown)
        #expect(await env.screen.locked == false)
    }

    @Test func externalLockEntersManualHoldUntilDeparture() async throws {
        let env = try await makePairedSession()
        try await feedNear(env)
        await env.screen.simulateManualLock()
        await env.controller.noteExternalLock()
        #expect(await env.controller.state == .manualHold)

        try await feedNear(env)
        await env.controller.noteUserInput()
        #expect(await env.controller.currentChallenge() == nil)
        #expect(await env.keychain.passwordLoadCount == 0)
        #expect(await env.screen.locked == true)

        try await feedFar(env)
        env.clock.advance(6)
        await env.controller.tick()
        #expect(await env.controller.state == .locked)

        try await feedNear(env)
        await env.controller.noteUserInput()
        let challenge = try #require(await env.controller.currentChallenge())
        let response = try await env.controller.respond(to: challenge)
        try await env.controller.verifyUnlockResponse(response)
        #expect(await env.screen.locked == false)
        #expect(await env.keychain.passwordLoadCount == 1)
    }

    @Test func calibrationRequiresTenSecondsThenAppliesFineTune() async throws {
        let env = try await makePairedSession()
        await env.controller.startCalibration()
        #expect(await env.controller.calibrationSnapshot() != nil)

        for _ in 0..<5 {
            await env.controller.ingestRSSI(RSSISample(rssi: -56, timestamp: env.clock.now()))
            env.clock.advance(1)
        }
        await #expect(throws: NearMacError.calibrationInsufficient) {
            try await env.controller.finishCalibration()
        }

        for _ in 0..<5 {
            await env.controller.ingestRSSI(RSSISample(rssi: -56, timestamp: env.clock.now()))
            env.clock.advance(1)
        }
        let result = try await env.controller.finishCalibration()
        #expect(result.sampleCount == 10)
        #expect(result.seatedMedianRSSI == -56)
        #expect(result.fineTuneRSSI == 2)
        try await env.controller.applyCalibration(result)
        #expect(await env.controller.settings.fineTuneRSSI == 2)
        #expect(await env.controller.calibrationSnapshot() == nil)
    }

    @Test func pausedSessionDoesNotAutoLockOrUnlockThenResumes() async throws {
        let env = try await makePairedSession()
        try await feedNear(env)

        var settings = await env.controller.settings
        settings.paused = true
        try await env.controller.updateSettings(settings)
        #expect(await env.controller.state == .paused)

        try await feedFar(env)
        env.clock.advance(6)
        await env.controller.tick()
        await env.controller.noteSignalIfNeeded()
        #expect(await env.controller.state == .paused)
        #expect(await env.screen.locked == false)
        #expect(await env.screen.lockAttempts == 0)

        await env.screen.simulateManualLock()
        try await feedNear(env)
        await env.controller.noteUserInput()
        await env.controller.tick()
        #expect(await env.controller.currentChallenge() == nil)
        #expect(await env.keychain.passwordLoadCount == 0)
        #expect(await env.screen.unlockAttempts == 0)
        #expect(await env.screen.locked == true)

        settings.paused = false
        try await env.controller.updateSettings(settings)
        #expect(await env.controller.state == .monitoring)

        try await feedFar(env)
        env.clock.advance(6)
        await env.controller.tick()
        #expect(await env.controller.state == .locked)
        #expect(await env.screen.locked == true)
    }

    @Test func pausedSleepDoesNotAutoLock() async throws {
        let env = try await makePairedSession()
        try await feedNear(env)
        var settings = await env.controller.settings
        settings.paused = true
        try await env.controller.updateSettings(settings)

        await env.controller.handleSleep()
        #expect(await env.controller.state == .paused)
        #expect(await env.screen.locked == false)
        #expect(await env.screen.lockAttempts == 0)
    }

    private struct Env {
        var clock: ManualClock
        var keychain: InMemoryKeychain
        var screen: InMemoryScreen
        var controller: SessionController
    }

    private func makePairedSession() async throws -> Env {
        let clock = ManualClock()
        let keychain = InMemoryKeychain()
        let screen = InMemoryScreen(locked: false, password: "mac-pass")
        var settings = SessionSettings()
        settings.unlockMode = .nearAndInput
        settings.gracePeriod = 5
        let controller = SessionController(
            clock: clock,
            random: FixedRandomBytes((0..<32).map { UInt8($0 + 1) }),
            keychain: keychain,
            screen: screen,
            settings: settings
        )
        await controller.beginPairing()
        let secret = try SharedSecret(bytes: Array(repeating: 5, count: 32))
        let record = PairingRecord(
            macDeviceID: DeviceID(),
            phoneDeviceID: DeviceID(),
            sessionID: SessionID(),
            secret: secret,
            serviceUUID: UUID(),
            pairedAt: clock.now()
        )
        try await controller.completePairing(record)
        try await controller.storeUnlockPassword("mac-pass")
        return Env(clock: clock, keychain: keychain, screen: screen, controller: controller)
    }

    private func feedNear(_ env: Env) async throws {
        for _ in 0..<8 {
            await env.controller.ingestRSSI(RSSISample(rssi: -55, timestamp: env.clock.now()))
            env.clock.advance(1)
        }
    }

    private func feedFar(_ env: Env) async throws {
        for _ in 0..<8 {
            await env.controller.ingestRSSI(RSSISample(rssi: -88, timestamp: env.clock.now()))
            env.clock.advance(1)
        }
    }
}
