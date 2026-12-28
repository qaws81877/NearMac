import Foundation

public struct AuthNonce: Hashable, Sendable {
    public static let length = 16
    public let bytes: [UInt8]

    public init(bytes: [UInt8]) throws {
        guard bytes.count == Self.length else { throw NearMacError.invalidPayload }
        self.bytes = bytes
    }
}

public struct AuthChallenge: Sendable, Equatable {
    public var nonce: AuthNonce
    public var sessionID: SessionID
    public var issuedAt: Date
    public var ttl: TimeInterval

    public init(nonce: AuthNonce, sessionID: SessionID, issuedAt: Date, ttl: TimeInterval) {
        self.nonce = nonce
        self.sessionID = sessionID
        self.issuedAt = issuedAt
        self.ttl = ttl
    }

    public var expiresAt: Date { issuedAt.addingTimeInterval(ttl) }
}

public struct AuthResponse: Sendable, Equatable {
    public var nonce: AuthNonce
    public var sessionID: SessionID
    public var mac: [UInt8]

    public init(nonce: AuthNonce, sessionID: SessionID, mac: [UInt8]) {
        self.nonce = nonce
        self.sessionID = sessionID
        self.mac = mac
    }
}

public enum ChallengePurpose: String, Sendable {
    case unlock = "unlock-v1"
}

/// Issues one-time nonces and verifies HMAC-SHA256 responses.
/// A nonce is consumed on the first verification attempt, success or failure.
public struct ChallengeAuthenticator: Sendable {
    public var ttl: TimeInterval
    private var pending: [AuthNonce: AuthChallenge] = [:]
    private var consumed: Set<AuthNonce> = []

    public init(ttl: TimeInterval = 8) {
        self.ttl = ttl
    }

    public mutating func issue(
        sessionID: SessionID,
        clock: Clock,
        random: RandomBytes
    ) throws -> AuthChallenge {
        prune(now: clock.now())
        let nonce = try AuthNonce(bytes: random.bytes(count: AuthNonce.length))
        let challenge = AuthChallenge(
            nonce: nonce,
            sessionID: sessionID,
            issuedAt: clock.now(),
            ttl: ttl
        )
        pending[nonce] = challenge
        return challenge
    }

    public static func sign(
        challenge: AuthChallenge,
        secret: SharedSecret,
        purpose: ChallengePurpose = .unlock
    ) -> AuthResponse {
        let mac = HMACSHA256.authenticate(
            key: secret.bytes,
            message: message(challenge: challenge, purpose: purpose)
        )
        return AuthResponse(nonce: challenge.nonce, sessionID: challenge.sessionID, mac: mac)
    }

    public mutating func verify(
        _ response: AuthResponse,
        secret: SharedSecret,
        clock: Clock,
        purpose: ChallengePurpose = .unlock
    ) throws {
        let now = clock.now()
        prune(now: now)

        if consumed.contains(response.nonce) {
            throw NearMacError.nonceReused
        }
        guard let challenge = pending[response.nonce] else {
            throw NearMacError.nonceUnknown
        }

        pending.removeValue(forKey: response.nonce)
        consumed.insert(response.nonce)

        if now >= challenge.expiresAt {
            throw NearMacError.nonceExpired
        }
        guard challenge.sessionID == response.sessionID else {
            throw NearMacError.hmacMismatch
        }

        let expected = HMACSHA256.authenticate(
            key: secret.bytes,
            message: Self.message(challenge: challenge, purpose: purpose)
        )
        guard constantTimeEqual(expected, response.mac) else {
            throw NearMacError.hmacMismatch
        }
    }

    public var pendingCount: Int { pending.count }
    public var consumedCount: Int { consumed.count }

    private mutating func prune(now: Date) {
        let expired = pending.filter { now >= $0.value.expiresAt.addingTimeInterval(ttl) }
        for (nonce, _) in expired {
            pending.removeValue(forKey: nonce)
            consumed.insert(nonce)
        }
        if consumed.count > 256 {
            consumed = Set(consumed.suffix(128))
        }
    }

    static func message(challenge: AuthChallenge, purpose: ChallengePurpose) -> [UInt8] {
        var bytes = Array(purpose.rawValue.utf8)
        bytes.append(contentsOf: ByteCoding.uuidBytes(challenge.sessionID.rawValue))
        bytes.append(contentsOf: challenge.nonce.bytes)
        ByteCoding.appendUInt64(UInt64(challenge.issuedAt.timeIntervalSince1970.rounded()), to: &bytes)
        return bytes
    }
}
