import Foundation

/// Compact QR payload exchanged once during 1:1 pairing.
/// Layout (v1, 90 bytes):
/// magic(4) | version(1) | macDeviceID(16) | sessionID(16) | secret(32) | serviceUUID(16) | issuedAt(8) | ttlSeconds(2)
public struct PairingPayload: Sendable, Equatable {
    public static let magic: [UInt8] = Array("NM1\0".utf8)
    public static let version: UInt8 = 1
    public static let defaultTTL: TimeInterval = 120
    public static let encodedByteCount = 95

    public var macDeviceID: DeviceID
    public var sessionID: SessionID
    public var secret: SharedSecret
    public var serviceUUID: UUID
    public var issuedAt: Date
    public var ttl: TimeInterval

    public init(
        macDeviceID: DeviceID,
        sessionID: SessionID,
        secret: SharedSecret,
        serviceUUID: UUID,
        issuedAt: Date,
        ttl: TimeInterval = defaultTTL
    ) {
        self.macDeviceID = macDeviceID
        self.sessionID = sessionID
        self.secret = secret
        self.serviceUUID = serviceUUID
        self.issuedAt = issuedAt
        self.ttl = ttl
    }

    public var expiresAt: Date { issuedAt.addingTimeInterval(ttl) }

    public func isExpired(at now: Date) -> Bool {
        now >= expiresAt
    }

    public static func make(
        macDeviceID: DeviceID = DeviceID(),
        clock: Clock,
        random: RandomBytes,
        ttl: TimeInterval = defaultTTL
    ) throws -> PairingPayload {
        let session = SessionID()
        let secret = try SharedSecret.generate(using: random)
        let serviceBytes = try random.bytes(count: 16)
        guard let serviceUUID = ByteCoding.uuid(from: serviceBytes[...]) else {
            throw NearMacError.randomUnavailable
        }
        return PairingPayload(
            macDeviceID: macDeviceID,
            sessionID: session,
            secret: secret,
            serviceUUID: serviceUUID,
            issuedAt: clock.now(),
            ttl: ttl
        )
    }

    public func encodeURI() -> String {
        "nearmac://pair?p=\(ByteCoding.base64URLEncode(encodeBinary()))"
    }

    public func encodeBinary() -> [UInt8] {
        var bytes: [UInt8] = []
        bytes.append(contentsOf: Self.magic)
        bytes.append(Self.version)
        bytes.append(contentsOf: ByteCoding.uuidBytes(macDeviceID.rawValue))
        bytes.append(contentsOf: ByteCoding.uuidBytes(sessionID.rawValue))
        bytes.append(contentsOf: secret.bytes)
        bytes.append(contentsOf: ByteCoding.uuidBytes(serviceUUID))
        ByteCoding.appendUInt64(UInt64(issuedAt.timeIntervalSince1970.rounded()), to: &bytes)
        let ttlSeconds = UInt16(clamping: Int(ttl.rounded()))
        bytes.append(UInt8(ttlSeconds >> 8))
        bytes.append(UInt8(ttlSeconds & 0xff))
        return bytes
    }

    public static func decodeURI(_ uri: String, now: Date) throws -> PairingPayload {
        let trimmed = uri.trimmingCharacters(in: .whitespacesAndNewlines)
        let prefix = "nearmac://pair?p="
        guard trimmed.lowercased().hasPrefix(prefix) else { throw NearMacError.invalidPayload }
        let encoded = String(trimmed.dropFirst(prefix.count))
        guard let binary = ByteCoding.base64URLDecode(encoded) else { throw NearMacError.invalidPayload }
        return try decodeBinary(binary, now: now)
    }

    public static func decodeBinary(_ bytes: [UInt8], now: Date) throws -> PairingPayload {
        guard bytes.count == encodedByteCount else { throw NearMacError.invalidPayload }
        guard Array(bytes[0..<4]) == magic else { throw NearMacError.invalidPayload }
        guard bytes[4] == version else { throw NearMacError.unsupportedPayloadVersion }
        guard
            let mac = ByteCoding.uuid(from: bytes[5..<21]),
            let session = ByteCoding.uuid(from: bytes[21..<37]),
            let service = ByteCoding.uuid(from: bytes[69..<85]),
            let issued = ByteCoding.readUInt64(bytes[85..<93])
        else {
            throw NearMacError.invalidPayload
        }
        let secret = try SharedSecret(bytes: Array(bytes[37..<69]))
        let ttl = TimeInterval((UInt16(bytes[93]) << 8) | UInt16(bytes[94]))
        let payload = PairingPayload(
            macDeviceID: DeviceID(mac),
            sessionID: SessionID(session),
            secret: secret,
            serviceUUID: service,
            issuedAt: Date(timeIntervalSince1970: TimeInterval(issued)),
            ttl: ttl
        )
        if payload.isExpired(at: now) {
            throw NearMacError.payloadExpired
        }
        return payload
    }
}

public struct PairingRecord: Sendable, Equatable {
    public var macDeviceID: DeviceID
    public var phoneDeviceID: DeviceID
    public var sessionID: SessionID
    public var secret: SharedSecret
    public var serviceUUID: UUID
    public var pairedAt: Date

    public init(
        macDeviceID: DeviceID,
        phoneDeviceID: DeviceID,
        sessionID: SessionID,
        secret: SharedSecret,
        serviceUUID: UUID,
        pairedAt: Date
    ) {
        self.macDeviceID = macDeviceID
        self.phoneDeviceID = phoneDeviceID
        self.sessionID = sessionID
        self.secret = secret
        self.serviceUUID = serviceUUID
        self.pairedAt = pairedAt
    }
}
