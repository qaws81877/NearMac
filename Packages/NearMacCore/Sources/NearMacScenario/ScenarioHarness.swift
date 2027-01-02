import Foundation
import NearMacCore

/// Drives `SessionController` through public APIs and records observable side effects.
final class ScenarioHarness: @unchecked Sendable {
    let clock: ManualClock
    let keychain: InMemoryKeychain
    let screen: InMemoryScreen
    let controller: SessionController
    private(set) var events: [ScenarioEvent] = []
    private(set) var failures: [String] = []
    private var index = 0

    init(
        locked: Bool = false,
        settings: SessionSettings = SessionSettings()
    ) {
        let clock = ManualClock()
        self.clock = clock
        self.keychain = InMemoryKeychain()
        self.screen = InMemoryScreen(locked: locked, password: "mac-pass")
        self.controller = SessionController(
            clock: clock,
            random: FixedRandomBytes((0..<32).map { UInt8($0 + 1) }),
            keychain: keychain,
            screen: screen,
            settings: settings
        )
    }

    func pair(unlockMode: UnlockMode = .nearAndInput) async throws {
        await controller.beginPairing()
        await record("beginPairing")
        let secret = try SharedSecret(bytes: Array(repeating: 5, count: 32))
        let pairing = PairingRecord(
            macDeviceID: DeviceID(),
            phoneDeviceID: DeviceID(),
            sessionID: SessionID(),
            secret: secret,
            serviceUUID: UUID(),
            pairedAt: clock.now()
        )
        try await controller.completePairing(pairing)
        try await controller.storeUnlockPassword("mac-pass")
        var settings = await controller.settings
        settings.unlockMode = unlockMode
        try await controller.updateSettings(settings)
        await record("completePairing")
    }

    func ingest(_ rssi: Double, action: String = "ingestRSSI") async {
        await controller.ingestRSSI(RSSISample(rssi: rssi, timestamp: clock.now()))
        await record(action, detail: String(format: "rssi=%.1f", rssi))
    }

    func feed(rssi: Double, seconds: Int, action: String) async {
        for _ in 0..<seconds {
            await ingest(rssi, action: action)
            clock.advance(1)
        }
    }

    func feedTrace(_ trace: [TracePoint], action: String) async {
        let origin = clock.now()
        for point in trace {
            clock.set(origin.addingTimeInterval(point.t))
            if let rssi = point.rssi {
                await controller.ingestRSSI(RSSISample(rssi: rssi, timestamp: clock.now()))
                await record(action, detail: String(format: "t=%.0f rssi=%.1f", point.t, rssi))
            } else {
                await controller.noteSignalIfNeeded()
                await controller.tick()
                await record("noteSignalIfNeeded", detail: String(format: "t=%.0f gap", point.t))
            }
        }
    }

    func expect(_ condition: Bool, _ message: String) {
        if !condition {
            failures.append(message)
        }
    }

    func record(_ action: String, detail: String? = nil) async {
        let snapshot = await controller.snapshot()
        let event = ScenarioEvent(
            index: index,
            action: action,
            state: snapshot.state.rawValue,
            band: snapshot.band.rawValue,
            screenLocked: await screen.isLocked(),
            passwordLoadCount: await keychain.passwordLoadCount,
            passwordDeleteCount: await keychain.passwordDeleteCount,
            lockAttempts: await screen.lockAttempts,
            unlockAttempts: await screen.unlockAttempts,
            lastFilteredRSSI: snapshot.lastFilteredRSSI,
            challengeIssued: await controller.currentChallenge() != nil,
            paused: snapshot.settings.paused,
            fineTuneRSSI: snapshot.settings.fineTuneRSSI,
            detail: detail
        )
        events.append(event)
        index += 1
    }

    func report(scenario: String) async -> ScenarioReport {
        if events.isEmpty {
            await record("final")
        }
        let final = events.last!
        return ScenarioReport(
            scenario: scenario,
            ok: failures.isEmpty,
            events: events,
            failures: failures,
            final: final
        )
    }
}
