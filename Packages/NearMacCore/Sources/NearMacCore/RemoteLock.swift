import Foundation

/// Authenticated remote lock request from the paired iPhone.
public struct RemoteLockRequest: Sendable, Equatable {
    public static let encodedByteCount = 56
    public static let defaultTTL: TimeInterval = 15

    public var sessionID: SessionID
    public var issuedAt: Date
    public var mac: [UInt8]

    public init(sessionID: SessionID, issuedAt: Date, mac: [UInt8]) {
        self.sessionID = sessionID
        self.issuedAt = issuedAt
        self.mac = mac
    }

    public static func sign(
        sessionID: SessionID,
        secret: SharedSecret,
        clock: Clock
    ) -> RemoteLockRequest {
        let issuedAt = clock.now()
        return RemoteLockRequest(
            sessionID: sessionID,
            issuedAt: issuedAt,
            mac: hmac(sessionID: sessionID, issuedAt: issuedAt, secret: secret)
        )
    }

    public func verify(secret: SharedSecret, expectedSession: SessionID, clock: Clock, ttl: TimeInterval = defaultTTL) throws {
        guard sessionID == expectedSession else { throw NearMacError.hmacMismatch }
        let age = clock.now().timeIntervalSince(issuedAt)
        if age < -2 || age >= ttl {
            throw NearMacError.nonceExpired
        }
        let expected = Self.hmac(sessionID: sessionID, issuedAt: issuedAt, secret: secret)
        guard constantTimeEqual(expected, mac) else { throw NearMacError.hmacMismatch }
    }

    public func encode() throws -> [UInt8] {
        guard mac.count == 32 else { throw NearMacError.invalidPayload }
        var bytes = ByteCoding.uuidBytes(sessionID.rawValue)
        ByteCoding.appendUInt64(UInt64(issuedAt.timeIntervalSince1970.rounded()), to: &bytes)
        bytes.append(contentsOf: mac)
        return bytes
    }

    public static func decode(_ bytes: [UInt8]) throws -> RemoteLockRequest {
        guard bytes.count == encodedByteCount,
              let session = ByteCoding.uuid(from: bytes[0..<16]),
              let issued = ByteCoding.readUInt64(bytes[16..<24])
        else {
            throw NearMacError.invalidPayload
        }
        return RemoteLockRequest(
            sessionID: SessionID(session),
            issuedAt: Date(timeIntervalSince1970: TimeInterval(issued)),
            mac: Array(bytes[24..<56])
        )
    }

    static func hmac(sessionID: SessionID, issuedAt: Date, secret: SharedSecret) -> [UInt8] {
        var message = Array("lock-v1".utf8)
        message.append(contentsOf: ByteCoding.uuidBytes(sessionID.rawValue))
        ByteCoding.appendUInt64(UInt64(issuedAt.timeIntervalSince1970.rounded()), to: &message)
        return HMACSHA256.authenticate(key: secret.bytes, message: message)
    }
}
