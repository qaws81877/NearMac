import Foundation
import Testing
@testable import NearMacCore

@Suite("Session security and lock invariants")
struct SessionInvariantTests {
    @Test func unlockedScreenNeverLoadsPassword() async throws {
        let env = try await makePairedSession(locked: false)
        try await feedNear(env)
        await env.controller.noteUserInput()
        await env.controller.tick()
        let loads = await env.keychain.passwordLoadCount
        #expect(loads == 0)
        let unlocks = await env.screen.unlockAttempts
        #expect(unlocks == 0)
    }

    @Test func manualLockDoesNotUnlockUntilDepartureAndReturn() async throws {
        let env = try await makePairedSession(locked: false)
        try await feedNear(env)
        await env.controller.handleManualLock()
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

    @Test func disablingAutoUnlockDeletesPassword() async throws {
        let env = try await makePairedSession(locked: false)
        #expect(await env.keychain.peekPassword() != nil)
        var settings = await env.controller.settings
        settings.autoUnlockEnabled = false
        try await env.controller.updateSettings(settings)
        #expect(await env.keychain.peekPassword() == nil)
        #expect(await env.keychain.passwordDeleteCount >= 1)
    }

    @Test func unpairDeletesPasswordAndSecret() async throws {
        let env = try await makePairedSession(locked: false)
        try await env.controller.unpair()
        #expect(await env.keychain.peekPassword() == nil)
        #expect(try await env.keychain.loadPairingSecret() == nil)
        #expect(await env.controller.state == .unpaired)
    }

    @Test func unlockRequiresValidChallenge() async throws {
        let env = try await makePairedSession(locked: true, startLocked: true)
        try await feedFar(env)
        env.clock.advance(6)
        await env.controller.tick()
        try await feedNear(env)
        await env.controller.noteUserInput()
        let challenge = try #require(await env.controller.currentChallenge())
        var response = try await env.controller.respond(to: challenge)
        response.mac[1] ^= 0x11
        await #expect(throws: NearMacError.hmacMismatch) {
            try await env.controller.verifyUnlockResponse(response)
        }
        #expect(await env.screen.locked == true)
        #expect(await env.keychain.passwordLoadCount == 0)
    }

    private struct Env {
        var clock: ManualClock
        var keychain: InMemoryKeychain
        var screen: InMemoryScreen
        var controller: SessionController
    }

    private func makePairedSession(locked: Bool, startLocked: Bool = false) async throws -> Env {
        let clock = ManualClock()
        let keychain = InMemoryKeychain()
        let screen = InMemoryScreen(locked: locked || startLocked, password: "mac-pass")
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
        if startLocked {
            try await feedFar(Env(clock: clock, keychain: keychain, screen: screen, controller: controller))
            clock.advance(6)
            await controller.tick()
        }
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
