import Foundation

/// The protobuf envelopes of the muse.ai gateway, from muse-cli's `desc0.bin` (ingress_rev_proxy)
/// and `desc1.bin` (hatch.noise). Field numbers are the contract; names are for readability.
public enum HatchService: Int, Codable, Sendable {
    case daemon = 0, sentinel = 1, vault = 2, authd = 3, sshAccess = 4, yolk = 5

    public init(name: String?) {
        switch name {
        case "sentinel": self = .sentinel
        case "vault": self = .vault
        case "authd": self = .authd
        case "ssh_access": self = .sshAccess
        case "yolk": self = .yolk
        default: self = .daemon
        }
    }
}

/// ingress_rev_proxy.NoiseTransportFrame — all four fields are `optional` and muse-cli always sets them.
public struct NoiseTransportFrame: Equatable {
    public var chunkId: Int64?
    public var chunkIndex: UInt32?
    public var totalChunks: UInt32?
    public var payload: Data?

    public init(chunkId: Int64?, chunkIndex: UInt32?, totalChunks: UInt32?, payload: Data?) {
        self.chunkId = chunkId
        self.chunkIndex = chunkIndex
        self.totalChunks = totalChunks
        self.payload = payload
    }

    public func encode() -> Data {
        var w = ProtoWriter()
        if let v = chunkId { w.int64(1, v) }
        if let v = chunkIndex { w.uint32(2, v) }
        if let v = totalChunks { w.uint32(3, v) }
        if let v = payload { w.bytes(4, v) }
        return w.data
    }

    public init(decoding data: Data) throws {
        let r = try ProtoReader(data)
        chunkId = r.int64(1)
        chunkIndex = r.varint(2).map { UInt32(truncatingIfNeeded: $0) }
        totalChunks = r.varint(3).map { UInt32(truncatingIfNeeded: $0) }
        payload = r.bytes(4)
    }
}

/// hatch.noise.ServiceRequest
public struct ServiceRequest: Equatable {
    public var service: HatchService
    public var payload: Data

    public init(service: HatchService, payload: Data) {
        self.service = service
        self.payload = payload
    }

    public func encode() -> Data {
        var w = ProtoWriter()
        if service != .daemon { w.int32(1, Int32(service.rawValue)) }
        if !payload.isEmpty { w.bytes(2, payload) }
        return w.data
    }

    public init(decoding data: Data) throws {
        let r = try ProtoReader(data)
        service = HatchService(rawValue: Int(r.varint(1) ?? 0)) ?? .daemon
        payload = r.bytes(2) ?? Data()
    }
}

/// hatch.noise.ServiceResponse
public struct ServiceResponse: Equatable {
    public var payload: Data

    public init(payload: Data) { self.payload = payload }

    public func encode() -> Data {
        var w = ProtoWriter()
        if !payload.isEmpty { w.bytes(1, payload) }
        return w.data
    }

    public init(decoding data: Data) throws {
        payload = try ProtoReader(data).bytes(1) ?? Data()
    }
}

public struct HatchHeader: Equatable {
    public var key: String
    public var value: String

    public init(key: String, value: String) {
        self.key = key
        self.value = value
    }

    func encode() -> Data {
        var w = ProtoWriter()
        if !key.isEmpty { w.string(1, key) }
        if !value.isEmpty { w.string(2, value) }
        return w.data
    }

    init(decoding data: Data) throws {
        let r = try ProtoReader(data)
        key = r.string(1) ?? ""
        value = r.string(2) ?? ""
    }
}

/// hatch.noise.ApplicationRequest
public struct ApplicationRequest: Equatable {
    public var verb: String
    public var path: String
    public var headers: [HatchHeader]
    public var body: Data
    public var endBody: Bool

    public init(verb: String, path: String, headers: [HatchHeader] = [], body: Data = Data(), endBody: Bool = true) {
        self.verb = verb
        self.path = path
        self.headers = headers
        self.body = body
        self.endBody = endBody
    }

    public func encode() -> Data {
        var w = ProtoWriter()
        if !verb.isEmpty { w.string(1, verb) }
        if !path.isEmpty { w.string(2, path) }
        for h in headers { w.message(3, h.encode()) }
        if !body.isEmpty { w.bytes(4, body) }
        if endBody { w.bool(5, true) }
        return w.data
    }

    public init(decoding data: Data) throws {
        let r = try ProtoReader(data)
        verb = r.string(1) ?? ""
        path = r.string(2) ?? ""
        headers = try r.allBytes(3).map { try HatchHeader(decoding: $0) }
        body = r.bytes(4) ?? Data()
        endBody = r.bool(5) ?? false
    }
}

/// hatch.noise.ApplicationResponse
public struct ApplicationResponse: Equatable {
    public var status: Int32
    public var headers: [HatchHeader]
    public var body: Data
    public var endBody: Bool

    public init(status: Int32, headers: [HatchHeader] = [], body: Data = Data(), endBody: Bool = true) {
        self.status = status
        self.headers = headers
        self.body = body
        self.endBody = endBody
    }

    public func encode() -> Data {
        var w = ProtoWriter()
        if status != 0 { w.int32(1, status) }
        for h in headers { w.message(2, h.encode()) }
        if !body.isEmpty { w.bytes(3, body) }
        if endBody { w.bool(4, true) }
        return w.data
    }

    public init(decoding data: Data) throws {
        let r = try ProtoReader(data)
        status = Int32(truncatingIfNeeded: r.int64(1) ?? 0)
        headers = try r.allBytes(2).map { try HatchHeader(decoding: $0) }
        body = r.bytes(3) ?? Data()
        endBody = r.bool(4) ?? false
    }
}

/// hatch.noise.BodyChunk
public struct BodyChunk: Equatable {
    public var data: Data
    public var endBody: Bool

    public init(data: Data, endBody: Bool) {
        self.data = data
        self.endBody = endBody
    }

    public func encode() -> Data {
        var w = ProtoWriter()
        if !data.isEmpty { w.bytes(1, data) }
        if endBody { w.bool(2, true) }
        return w.data
    }

    public init(decoding data: Data) throws {
        let r = try ProtoReader(data)
        self.data = r.bytes(1) ?? Data()
        endBody = r.bool(2) ?? false
    }
}

/// hatch.noise.Reset
public struct StreamReset: Equatable {
    public enum Code: Int32 { case unspecified = 0, cancelled, timeout, protocolError, refusedStream, internalError, serviceUnavailable }
    public var code: Code
    public var reason: String

    public init(code: Code, reason: String) {
        self.code = code
        self.reason = reason
    }

    public func encode() -> Data {
        var w = ProtoWriter()
        if code != .unspecified { w.int32(1, code.rawValue) }
        if !reason.isEmpty { w.string(2, reason) }
        return w.data
    }

    public init(decoding data: Data) throws {
        let r = try ProtoReader(data)
        code = Code(rawValue: Int32(truncatingIfNeeded: r.int64(1) ?? 0)) ?? .unspecified
        reason = r.string(2) ?? ""
    }
}

/// hatch.noise.ServiceFrame: one stream id plus exactly one of request / response / body_chunk / reset.
public struct ServiceFrame: Equatable {
    public enum Kind: Equatable {
        case request(ApplicationRequest)
        case response(ApplicationResponse)
        case bodyChunk(BodyChunk)
        case reset(StreamReset)
    }

    public var streamId: Int64
    public var kind: Kind?

    public init(streamId: Int64, kind: Kind?) {
        self.streamId = streamId
        self.kind = kind
    }

    public func encode() -> Data {
        var w = ProtoWriter()
        if streamId != 0 { w.int64(1, streamId) }
        switch kind {
        case .request(let r)?: w.message(2, r.encode())
        case .response(let r)?: w.message(3, r.encode())
        case .bodyChunk(let c)?: w.message(4, c.encode())
        case .reset(let r)?: w.message(5, r.encode())
        case nil: break
        }
        return w.data
    }

    public init(decoding data: Data) throws {
        let r = try ProtoReader(data)
        streamId = r.int64(1) ?? 0
        if let d = r.bytes(2) { kind = .request(try ApplicationRequest(decoding: d)) }
        else if let d = r.bytes(3) { kind = .response(try ApplicationResponse(decoding: d)) }
        else if let d = r.bytes(4) { kind = .bodyChunk(try BodyChunk(decoding: d)) }
        else if let d = r.bytes(5) { kind = .reset(try StreamReset(decoding: d)) }
        else { kind = nil }
    }
}
