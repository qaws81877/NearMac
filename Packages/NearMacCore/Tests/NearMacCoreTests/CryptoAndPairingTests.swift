import Foundation
import Testing
@testable import NearMacCore

@Suite("Crypto and pairing")
struct CryptoAndPairingTests {
    @Test func sha256KnownVectors() {
        #expect(hexEncode(SHA256.hash([])) == "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855")
        #expect(hexEncode(SHA256.hash(Array("abc".utf8))) == "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad")
    }

    @Test func hmacKnownVector() {
        let mac = HMACSHA256.authenticate(
            key: Array("key".utf8),
            message: Array("The quick brown fox jumps over the lazy dog".utf8)
        )
        #expect(hexEncode(mac) == "f7bc83f430538424b13298e6aa6fb143ef4d59a14946175997479dbc2d1a3cd8")
    }

    @Test func pairingRoundTripAndExpiry() throws {
        let clock = ManualClock()
        let random = FixedRandomBytes(Array(1...32))
        let payload = try PairingPayload.make(clock: clock, random: random, ttl: 120)
        let uri = payload.encodeURI()
        let decoded = try PairingPayload.decodeURI(uri, now: clock.now())
        #expect(decoded.sessionID == payload.sessionID)
        #expect(decoded.secret == payload.secret)
        #expect(decoded.serviceUUID == payload.serviceUUID)
        #expect(decoded.macDeviceID == payload.macDeviceID)

        clock.advance(121)
        #expect(throws: NearMacError.payloadExpired) {
            try PairingPayload.decodeURI(uri, now: clock.now())
        }
    }

    @Test func pairingRejectsTamperedURI() throws {
        let clock = ManualClock()
        let payload = try PairingPayload.make(clock: clock, random: FixedRandomBytes(Array(3...40)))
        #expect(throws: NearMacError.invalidPayload) {
            try PairingPayload.decodeURI("nearmac://pair?p=@@@@", now: clock.now())
        }
        _ = payload
    }
}
