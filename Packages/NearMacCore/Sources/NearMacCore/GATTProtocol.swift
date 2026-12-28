import Foundation

/// Well-known GATT identifiers and binary codecs shared by the Mac peripheral and iPhone central.
public enum GATTProtocol {
    public static let rssiSampleCharacteristic = uuid("A7C4E8F0-1B2D-4E5A-9C3D-7F8E9A0B1C2D")
    public static let authChallengeCharacteristic = uuid("A7C4E8F0-1B2D-4E5A-9C3D-7F8E9A0B1C2E")
    public static let authResponseCharacteristic = uuid("A7C4E8F0-1B2D-4E5A-9C3D-7F8E9A0B1C2F")
    public static let remoteLockCharacteristic = uuid("A7C4E8F0-1B2D-4E5A-9C3D-7F8E9A0B1C30")
    public static let pairingConfirmCharacteristic = uuid("A7C4E8F0-1B2D-4E5A-9C3D-7F8E9A0B1C31")
    public static let sessionStatusCharacteristic = uuid("A7C4E8F0-1B2D-4E5A-9C3D-7F8E9A0B1C32")

    public static let allCharacteristicUUIDs: [UUID] = [
        rssiSampleCharacteristic,
        authChallengeCharacteristic,
        authResponseCharacteristic,
        remoteLockCharacteristic,
        pairingConfirmCharacteristic,
        sessionStatusCharacteristic,
    ]

    private static func uuid(_ string: String) -> UUID {
        UUID(uuidString: string)!
    }
}

public struct PairingConfirm: Sendable, Equatable {
    public static let encodedByteCount = 32

    public var phoneDeviceID: DeviceID
    public var sessionID: SessionID

    public init(phoneDeviceID: DeviceID, sessionID: SessionID) {
        self.phoneDeviceID = phoneDeviceID
        self.sessionID = sessionID
    }

    public func encode() -> [UInt8] {
        ByteCoding.uuidBytes(phoneDeviceID.rawValue) + ByteCoding.uuidBytes(sessionID.rawValue)
    }

    public static func decode(_ bytes: [UInt8]) throws -> PairingConfirm {
        guard bytes.count == encodedByteCount,
              let phone = ByteCoding.uuid(from: bytes[0..<16]),
              let session = ByteCoding.uuid(from: bytes[16..<32])
        else {
            throw NearMacError.invalidPayload
        }
        return PairingConfirm(phoneDeviceID: DeviceID(phone), sessionID: SessionID(session))
    }
}

public struct SessionStatusMessage: Sendable, Equatable {
    public static let encodedByteCount = 6

    public var state: SessionState
    public var band: ProximityBand
    public var filteredRSSI: Double?
    public var connected: Bool

    public init(state: SessionState, band: ProximityBand, filteredRSSI: Double?, connected: Bool) {
        self.state = state
        self.band = band
        self.filteredRSSI = filteredRSSI
        self.connected = connected
    }

    public func encode() -> [UInt8] {
        var bytes: [UInt8] = [
            Self.stateCode(state),
            Self.bandCode(band),
        ]
        let rssi = Int16(clamping: Int(((filteredRSSI ?? 0) * 10).rounded()))
        bytes.append(UInt8((UInt16(bitPattern: rssi) >> 8) & 0xff))
        bytes.append(UInt8(UInt16(bitPattern: rssi) & 0xff))
        bytes.append(filteredRSSI == nil ? 0 : 1)
        bytes.append(connected ? 1 : 0)
        return bytes
    }

    public static func decode(_ bytes: [UInt8]) throws -> SessionStatusMessage {
        guard bytes.count == encodedByteCount else { throw NearMacError.invalidPayload }
        let raw = (UInt16(bytes[2]) << 8) | UInt16(bytes[3])
        let rssi = Double(Int16(bitPattern: raw)) / 10
        return SessionStatusMessage(
            state: state(from: bytes[0]),
            band: band(from: bytes[1]),
            filteredRSSI: bytes[4] == 0 ? nil : rssi,
            connected: bytes[5] != 0
        )
    }

    private static func stateCode(_ state: SessionState) -> UInt8 {
        switch state {
        case .unpaired: 0
        case .pairing: 1
        case .monitoring: 2
        case .awayGrace: 3
        case .locked: 4
        case .unlockChallenge: 5
        case .manualHold: 6
        case .paused: 7
        }
    }

    private static func state(from code: UInt8) -> SessionState {
        switch code {
        case 1: .pairing
        case 2: .monitoring
        case 3: .awayGrace
        case 4: .locked
        case 5: .unlockChallenge
        case 6: .manualHold
        case 7: .paused
        default: .unpaired
        }
    }

    private static func bandCode(_ band: ProximityBand) -> UInt8 {
        switch band {
        case .unknown: 0
        case .near: 1
        case .far: 2
        case .signalLost: 3
        }
    }

    private static func band(from code: UInt8) -> ProximityBand {
        switch code {
        case 1: .near
        case 2: .far
        case 3: .signalLost
        default: .unknown
        }
    }
}

public enum GATTCodec {
    public static func encodeRSSI(_ sample: RSSISample) -> [UInt8] {
        var bytes: [UInt8] = []
        let scaled = Int16(clamping: Int((sample.rssi * 10).rounded()))
        let raw = UInt16(bitPattern: scaled)
        bytes.append(UInt8(raw >> 8))
        bytes.append(UInt8(raw & 0xff))
        ByteCoding.appendUInt64(UInt64(sample.timestamp.timeIntervalSince1970.rounded()), to: &bytes)
        return bytes
    }

    public static func decodeRSSI(_ bytes: [UInt8]) throws -> RSSISample {
        guard bytes.count == 10, let stamp = ByteCoding.readUInt64(bytes[2..<10]) else {
            throw NearMacError.invalidPayload
        }
        let raw = (UInt16(bytes[0]) << 8) | UInt16(bytes[1])
        let rssi = Double(Int16(bitPattern: raw)) / 10
        return RSSISample(rssi: rssi, timestamp: Date(timeIntervalSince1970: TimeInterval(stamp)))
    }

    public static func encodeChallenge(_ challenge: AuthChallenge) -> [UInt8] {
        var bytes = challenge.nonce.bytes
        bytes.append(contentsOf: ByteCoding.uuidBytes(challenge.sessionID.rawValue))
        ByteCoding.appendUInt64(UInt64(challenge.issuedAt.timeIntervalSince1970.rounded()), to: &bytes)
        let ttl = UInt16(clamping: Int(challenge.ttl.rounded()))
        bytes.append(UInt8(ttl >> 8))
        bytes.append(UInt8(ttl & 0xff))
        return bytes
    }

    public static func decodeChallenge(_ bytes: [UInt8]) throws -> AuthChallenge {
        guard bytes.count == 42,
              let nonce = try? AuthNonce(bytes: Array(bytes[0..<16])),
              let session = ByteCoding.uuid(from: bytes[16..<32]),
              let issued = ByteCoding.readUInt64(bytes[32..<40])
        else {
            throw NearMacError.invalidPayload
        }
        let ttl = TimeInterval((UInt16(bytes[40]) << 8) | UInt16(bytes[41]))
        return AuthChallenge(
            nonce: nonce,
            sessionID: SessionID(session),
            issuedAt: Date(timeIntervalSince1970: TimeInterval(issued)),
            ttl: ttl
        )
    }

    public static func encodeResponse(_ response: AuthResponse) throws -> [UInt8] {
        guard response.mac.count == 32 else { throw NearMacError.invalidPayload }
        var bytes = response.nonce.bytes
        bytes.append(contentsOf: ByteCoding.uuidBytes(response.sessionID.rawValue))
        bytes.append(contentsOf: response.mac)
        return bytes
    }

    public static func decodeResponse(_ bytes: [UInt8]) throws -> AuthResponse {
        guard bytes.count == 64,
              let nonce = try? AuthNonce(bytes: Array(bytes[0..<16])),
              let session = ByteCoding.uuid(from: bytes[16..<32])
        else {
            throw NearMacError.invalidPayload
        }
        return AuthResponse(
            nonce: nonce,
            sessionID: SessionID(session),
            mac: Array(bytes[32..<64])
        )
    }
}
