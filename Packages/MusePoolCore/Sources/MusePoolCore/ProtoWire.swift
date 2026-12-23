import Foundation

/// Minimal protobuf wire format: enough for the handful of gateway envelope messages,
/// without a code generator or a dependency.
public struct ProtoWriter {
    public private(set) var data = Data()

    public init() {}

    public static func varintBytes(_ value: UInt64) -> Data {
        var v = value
        var out = Data()
        repeat {
            var byte = UInt8(v & 0x7f)
            v >>= 7
            if v != 0 { byte |= 0x80 }
            out.append(byte)
        } while v != 0
        return out
    }

    private mutating func tag(_ field: Int, wire: Int) {
        data.append(ProtoWriter.varintBytes(UInt64(field << 3 | wire)))
    }

    public mutating func uint64(_ field: Int, _ value: UInt64) {
        tag(field, wire: 0)
        data.append(ProtoWriter.varintBytes(value))
    }

    public mutating func int64(_ field: Int, _ value: Int64) {
        uint64(field, UInt64(bitPattern: value))
    }

    public mutating func uint32(_ field: Int, _ value: UInt32) {
        uint64(field, UInt64(value))
    }

    public mutating func int32(_ field: Int, _ value: Int32) {
        int64(field, Int64(value))
    }

    public mutating func bool(_ field: Int, _ value: Bool) {
        uint64(field, value ? 1 : 0)
    }

    public mutating func bytes(_ field: Int, _ value: Data) {
        tag(field, wire: 2)
        data.append(ProtoWriter.varintBytes(UInt64(value.count)))
        data.append(value)
    }

    public mutating func string(_ field: Int, _ value: String) {
        bytes(field, Data(value.utf8))
    }

    public mutating func message(_ field: Int, _ body: Data) {
        bytes(field, body)
    }
}

public enum ProtoError: Error, Equatable {
    case truncated
    case badWireType(Int)
    case varintTooLong
}

public struct ProtoField: Equatable {
    public enum Value: Equatable {
        case varint(UInt64)
        case fixed64(UInt64)
        case bytes(Data)
        case fixed32(UInt32)
    }
    public let number: Int
    public let value: Value
}

public struct ProtoReader {
    public let fields: [ProtoField]

    public init(_ data: Data) throws {
        var fields: [ProtoField] = []
        let bytes = [UInt8](data)
        var i = 0

        func readVarint() throws -> UInt64 {
            var result: UInt64 = 0
            var shift: UInt64 = 0
            while true {
                guard i < bytes.count else { throw ProtoError.truncated }
                let b = bytes[i]
                i += 1
                guard shift < 64 else { throw ProtoError.varintTooLong }
                result |= UInt64(b & 0x7f) << shift
                if b & 0x80 == 0 { return result }
                shift += 7
            }
        }

        while i < bytes.count {
            let key = try readVarint()
            let number = Int(key >> 3)
            let wire = Int(key & 0x7)
            switch wire {
            case 0:
                fields.append(ProtoField(number: number, value: .varint(try readVarint())))
            case 1:
                guard i + 8 <= bytes.count else { throw ProtoError.truncated }
                var v: UInt64 = 0
                for k in 0..<8 { v |= UInt64(bytes[i + k]) << (8 * UInt64(k)) }
                i += 8
                fields.append(ProtoField(number: number, value: .fixed64(v)))
            case 2:
                let len = Int(try readVarint())
                guard i + len <= bytes.count else { throw ProtoError.truncated }
                fields.append(ProtoField(number: number, value: .bytes(Data(bytes[i..<(i + len)]))))
                i += len
            case 5:
                guard i + 4 <= bytes.count else { throw ProtoError.truncated }
                var v: UInt32 = 0
                for k in 0..<4 { v |= UInt32(bytes[i + k]) << (8 * UInt32(k)) }
                i += 4
                fields.append(ProtoField(number: number, value: .fixed32(v)))
            default:
                throw ProtoError.badWireType(wire)
            }
        }
        self.fields = fields
    }

    public func varint(_ number: Int) -> UInt64? {
        for f in fields.reversed() { if f.number == number, case .varint(let v) = f.value { return v } }
        return nil
    }

    public func int64(_ number: Int) -> Int64? {
        varint(number).map { Int64(bitPattern: $0) }
    }

    public func bool(_ number: Int) -> Bool? {
        varint(number).map { $0 != 0 }
    }

    public func bytes(_ number: Int) -> Data? {
        for f in fields.reversed() { if f.number == number, case .bytes(let d) = f.value { return d } }
        return nil
    }

    public func string(_ number: Int) -> String? {
        bytes(number).flatMap { String(data: $0, encoding: .utf8) }
    }

    public func allBytes(_ number: Int) -> [Data] {
        fields.compactMap { f in
            if f.number == number, case .bytes(let d) = f.value { return d }
            return nil
        }
    }

    public func has(_ number: Int) -> Bool {
        fields.contains { $0.number == number }
    }
}
