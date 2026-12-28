import Foundation
import Testing
@testable import NearMacCore

@Suite("Challenge-response invariants")
struct ChallengeResponseTests {
    @Test func acceptsFreshValidResponse() throws {
        let clock = ManualClock()
        var auth = ChallengeAuthenticator(ttl: 8)
        let secret = try SharedSecret(bytes: Array(repeating: 7, count: 32))
        let session = SessionID()
        let challenge = try auth.issue(sessionID: session, clock: clock, random: FixedRandomBytes(Array(repeating: 9, count: 16)))
        let response = ChallengeAuthenticator.sign(challenge: challenge, secret: secret)
        try auth.verify(response, secret: secret, clock: clock)
    }

    @Test func rejectsNonceReuse() throws {
        let clock = ManualClock()
        var auth = ChallengeAuthenticator(ttl: 8)
        let secret = try SharedSecret(bytes: Array(repeating: 7, count: 32))
        let session = SessionID()
        let challenge = try auth.issue(sessionID: session, clock: clock, random: FixedRandomBytes(Array(repeating: 9, count: 16)))
        let response = ChallengeAuthenticator.sign(challenge: challenge, secret: secret)
        try auth.verify(response, secret: secret, clock: clock)
        #expect(throws: NearMacError.nonceReused) {
            try auth.verify(response, secret: secret, clock: clock)
        }
    }

    @Test func rejectsExpiredNonce() throws {
        let clock = ManualClock()
        var auth = ChallengeAuthenticator(ttl: 8)
        let secret = try SharedSecret(bytes: Array(repeating: 7, count: 32))
        let session = SessionID()
        let challenge = try auth.issue(sessionID: session, clock: clock, random: FixedRandomBytes(Array(repeating: 9, count: 16)))
        let response = ChallengeAuthenticator.sign(challenge: challenge, secret: secret)
        clock.advance(9)
        #expect(throws: NearMacError.nonceExpired) {
            try auth.verify(response, secret: secret, clock: clock)
        }
    }

    @Test func rejectsTamperedHMAC() throws {
        let clock = ManualClock()
        var auth = ChallengeAuthenticator(ttl: 8)
        let secret = try SharedSecret(bytes: Array(repeating: 7, count: 32))
        let session = SessionID()
        let challenge = try auth.issue(sessionID: session, clock: clock, random: FixedRandomBytes(Array(repeating: 9, count: 16)))
        var response = ChallengeAuthenticator.sign(challenge: challenge, secret: secret)
        response.mac[0] ^= 0xff
        #expect(throws: NearMacError.hmacMismatch) {
            try auth.verify(response, secret: secret, clock: clock)
        }
        #expect(throws: NearMacError.nonceReused) {
            try auth.verify(ChallengeAuthenticator.sign(challenge: challenge, secret: secret), secret: secret, clock: clock)
        }
    }
}
