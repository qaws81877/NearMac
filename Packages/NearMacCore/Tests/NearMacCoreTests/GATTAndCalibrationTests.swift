import Foundation
import Testing
@testable import NearMacCore

@Suite("GATT codec, remote lock, and calibration")
struct GATTAndCalibrationTests {
    @Test func rssiRoundTrip() throws {
        let sample = RSSISample(rssi: -67.4, timestamp: Date(timeIntervalSince1970: 1_700_000_100))
        let decoded = try GATTCodec.decodeRSSI(GATTCodec.encodeRSSI(sample))
        #expect(decoded.rssi == -67.4)
        #expect(decoded.timestamp == sample.timestamp)
    }

    @Test func challengeAndResponseRoundTrip() throws {
        let nonce = try AuthNonce(bytes: Array(repeating: 3, count: 16))
        let challenge = AuthChallenge(
            nonce: nonce,
            sessionID: SessionID(),
            issuedAt: Date(timeIntervalSince1970: 1_700_000_200),
            ttl: 8
        )
        let decodedChallenge = try GATTCodec.decodeChallenge(GATTCodec.encodeChallenge(challenge))
        #expect(decodedChallenge == challenge)

        let secret = try SharedSecret(bytes: Array(repeating: 4, count: 32))
        let response = ChallengeAuthenticator.sign(challenge: challenge, secret: secret)
        let decodedResponse = try GATTCodec.decodeResponse(try GATTCodec.encodeResponse(response))
        #expect(decodedResponse == response)
    }

    @Test func pairingConfirmAndStatusRoundTrip() throws {
        let confirm = PairingConfirm(phoneDeviceID: DeviceID(), sessionID: SessionID())
        #expect(try PairingConfirm.decode(confirm.encode()) == confirm)

        let status = SessionStatusMessage(
            state: .manualHold,
            band: .near,
            filteredRSSI: -61.5,
            connected: true
        )
        #expect(try SessionStatusMessage.decode(status.encode()) == status)
    }

    @Test func remoteLockAcceptsFreshSignatureAndRejectsTamper() throws {
        let clock = ManualClock()
        let secret = try SharedSecret(bytes: Array(repeating: 8, count: 32))
        let session = SessionID()
        let request = RemoteLockRequest.sign(sessionID: session, secret: secret, clock: clock)
        try request.verify(secret: secret, expectedSession: session, clock: clock)

        var tampered = try RemoteLockRequest.decode(try request.encode())
        tampered.mac[0] ^= 0xff
        #expect(throws: NearMacError.hmacMismatch) {
            try tampered.verify(secret: secret, expectedSession: session, clock: clock)
        }

        clock.advance(16)
        #expect(throws: NearMacError.nonceExpired) {
            try request.verify(secret: secret, expectedSession: session, clock: clock)
        }
    }

    @Test func calibrationNeedsEnoughSamplesAndShiftsFineTune() throws {
        var session = CalibrationSession()
        let origin = Date(timeIntervalSince1970: 1_700_000_000)
        session.start(at: origin)
        #expect(throws: NearMacError.calibrationInsufficient) {
            try session.result(preset: .threeMeters)
        }
        for i in 0..<10 {
            session.ingest(RSSISample(rssi: -56, timestamp: origin.addingTimeInterval(TimeInterval(i))))
        }
        #expect(session.isComplete(at: origin.addingTimeInterval(10)))
        let result = try session.result(preset: .threeMeters)
        #expect(result.sampleCount == 10)
        #expect(result.seatedMedianRSSI == -56)
        #expect(result.suggestedEnterNearRSSI == -66)
        #expect(result.suggestedExitNearRSSI == -72)
        #expect(result.fineTuneRSSI == 2)
    }

    @Test func menuBarPresenceUsesLockedCopy() {
        let snapshot = SessionSnapshot(
            state: .locked,
            band: .near,
            pairing: nil,
            settings: SessionSettings(),
            lastFilteredRSSI: -60,
            passwordLoadCountHint: 0
        )
        #expect(MenuBarPresence.from(snapshot: snapshot, screenLocked: true) == .locked)
        #expect(MenuBarPresence.locked.koreanLabel == "잠김")
        #expect(MenuBarPresence.nearby.koreanLabel == "근처에 있음")
        #expect(MenuBarPresence.away.koreanLabel == "자리 비움")
    }
}

@Suite("Session pairing handshake and remote lock")
struct SessionHandshakeTests {
    @Test func pairingConfirmCompletesSession() async throws {
        let clock = ManualClock()
        let keychain = InMemoryKeychain()
        let screen = InMemoryScreen()
        let controller = SessionController(
            clock: clock,
            random: FixedRandomBytes(Array(1...32)),
            keychain: keychain,
            screen: screen
        )
        let payload = try await controller.startPairing()
        #expect(await controller.state == .pairing)
        let phone = DeviceID()
        let record = try await controller.completePairing(
            confirm: PairingConfirm(phoneDeviceID: phone, sessionID: payload.sessionID)
        )
        #expect(record.phoneDeviceID == phone)
        #expect(await controller.state == .monitoring)
        #expect(try await keychain.loadPairingSecret() == payload.secret)
    }

    @Test func remoteLockRequiresValidHMAC() async throws {
        let clock = ManualClock()
        let keychain = InMemoryKeychain()
        let screen = InMemoryScreen()
        let controller = SessionController(
            clock: clock,
            random: FixedRandomBytes(Array(1...32)),
            keychain: keychain,
            screen: screen
        )
        await controller.beginPairing()
        let secret = try SharedSecret(bytes: Array(repeating: 5, count: 32))
        let session = SessionID()
        try await controller.completePairing(
            PairingRecord(
                macDeviceID: DeviceID(),
                phoneDeviceID: DeviceID(),
                sessionID: session,
                secret: secret,
                serviceUUID: UUID(),
                pairedAt: clock.now()
            )
        )
        var bad = RemoteLockRequest.sign(sessionID: session, secret: secret, clock: clock)
        bad.mac[2] ^= 0x01
        await #expect(throws: NearMacError.hmacMismatch) {
            try await controller.handleRemoteLock(bad)
        }
        #expect(await screen.locked == false)

        let good = RemoteLockRequest.sign(sessionID: session, secret: secret, clock: clock)
        try await controller.handleRemoteLock(good)
        #expect(await controller.state == .manualHold)
        #expect(await screen.locked == true)
    }

    @Test func unlockHardwareGateBlocksPasswordRead() async throws {
        let clock = ManualClock()
        let keychain = InMemoryKeychain()
        let screen = InMemoryScreen(locked: true, password: "mac-pass")
        var settings = SessionSettings()
        settings.unlockMode = .immediateOnNear
        let controller = SessionController(
            clock: clock,
            random: FixedRandomBytes(Array(1...32)),
            keychain: keychain,
            screen: screen,
            settings: settings
        )
        await controller.beginPairing()
        try await controller.completePairing(
            PairingRecord(
                macDeviceID: DeviceID(),
                phoneDeviceID: DeviceID(),
                sessionID: SessionID(),
                secret: try SharedSecret(bytes: Array(repeating: 5, count: 32)),
                serviceUUID: UUID(),
                pairedAt: clock.now()
            )
        )
        try await controller.storeUnlockPassword("mac-pass")
        await controller.setUnlockHardwareReady(false)
        for _ in 0..<8 {
            await controller.ingestRSSI(RSSISample(rssi: -55, timestamp: clock.now()))
            clock.advance(1)
        }
        await controller.tick()
        #expect(await keychain.passwordLoadCount == 0)
        #expect(await controller.currentChallenge() == nil)
    }
}
