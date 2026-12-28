import Foundation

public protocol Clock: Sendable {
    func now() -> Date
}

public struct SystemClock: Clock {
    public init() {}
    public func now() -> Date { Date() }
}

public final class ManualClock: Clock, @unchecked Sendable {
    private let lock = NSLock()
    private var instant: Date

    public init(_ instant: Date = Date(timeIntervalSince1970: 1_700_000_000)) {
        self.instant = instant
    }

    public func now() -> Date {
        lock.lock()
        defer { lock.unlock() }
        return instant
    }

    public func advance(_ interval: TimeInterval) {
        lock.lock()
        instant = instant.addingTimeInterval(interval)
        lock.unlock()
    }

    public func set(_ date: Date) {
        lock.lock()
        instant = date
        lock.unlock()
    }
}

public protocol RandomBytes: Sendable {
    func bytes(count: Int) throws -> [UInt8]
}

public struct SystemRandomBytes: RandomBytes {
    public init() {}

    public func bytes(count: Int) throws -> [UInt8] {
        var buffer = [UInt8](repeating: 0, count: count)
        let handle = try FileHandle(forReadingFrom: URL(fileURLWithPath: "/dev/urandom"))
        defer { try? handle.close() }
        let data = handle.readData(ofLength: count)
        guard data.count == count else {
            throw NearMacError.randomUnavailable
        }
        buffer = Array(data)
        return buffer
    }
}

public struct FixedRandomBytes: RandomBytes {
    private let seed: [UInt8]

    public init(_ seed: [UInt8]) {
        self.seed = seed
    }

    public func bytes(count: Int) throws -> [UInt8] {
        guard !seed.isEmpty else { throw NearMacError.randomUnavailable }
        return (0..<count).map { seed[$0 % seed.count] }
    }
}

public enum NearMacError: Error, Equatable, Sendable {
    case randomUnavailable
    case invalidPayload
    case payloadExpired
    case unsupportedPayloadVersion
    case secretWrongLength
    case nonceReused
    case nonceExpired
    case nonceUnknown
    case hmacMismatch
    case notPaired
    case alreadyPaired
    case keychainFailure
    case calibrationInsufficient
    case unlockPermissionDenied
}

public struct DeviceID: Hashable, Sendable, Codable {
    public let rawValue: UUID
    public init(_ rawValue: UUID = UUID()) { self.rawValue = rawValue }
}

public struct SessionID: Hashable, Sendable, Codable {
    public let rawValue: UUID
    public init(_ rawValue: UUID = UUID()) { self.rawValue = rawValue }
}

public struct SharedSecret: Sendable, Equatable {
    public static let length = 32
    public let bytes: [UInt8]

    public init(bytes: [UInt8]) throws {
        guard bytes.count == Self.length else { throw NearMacError.secretWrongLength }
        self.bytes = bytes
    }

    public static func generate(using random: RandomBytes) throws -> SharedSecret {
        try SharedSecret(bytes: random.bytes(count: length))
    }
}

enum ByteCoding {
    static func uuidBytes(_ uuid: UUID) -> [UInt8] {
        withUnsafeBytes(of: uuid.uuid) { Array($0) }
    }

    static func uuid(from bytes: ArraySlice<UInt8>) -> UUID? {
        guard bytes.count == 16 else { return nil }
        let b = Array(bytes)
        return UUID(uuid: (
            b[0], b[1], b[2], b[3], b[4], b[5], b[6], b[7],
            b[8], b[9], b[10], b[11], b[12], b[13], b[14], b[15]
        ))
    }

    static func appendUInt64(_ value: UInt64, to buffer: inout [UInt8]) {
        var be = value.bigEndian
        withUnsafeBytes(of: &be) { buffer.append(contentsOf: $0) }
    }

    static func readUInt64(_ bytes: ArraySlice<UInt8>) -> UInt64? {
        guard bytes.count == 8 else { return nil }
        return bytes.reduce(UInt64(0)) { ($0 << 8) | UInt64($1) }
    }

    static func base64URLEncode(_ bytes: [UInt8]) -> String {
        Data(bytes).base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }

    static func base64URLDecode(_ string: String) -> [UInt8]? {
        var base64 = string
            .replacingOccurrences(of: "-", with: "+")
            .replacingOccurrences(of: "_", with: "/")
        let pad = (4 - base64.count % 4) % 4
        base64.append(String(repeating: "=", count: pad))
        guard let data = Data(base64Encoded: base64) else { return nil }
        return Array(data)
    }
}
