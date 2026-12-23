import Foundation
import CryptoKit

/// Noise_XX_25519_AESGCM_SHA256 (Noise revision 34), the handshake the muse.ai gateway speaks.
/// Only what the gateway needs: XX pattern, empty prologue, no PSK, no rekey.
public enum NoiseError: Error, Equatable {
    case decryptFailed
    case handshakeNotFinished
    case handshakeAlreadyFinished
    case badMessage(String)
    case messageTooLarge(Int)
    case nonceExhausted
}

/// One direction of an established Noise session (CipherState in the spec).
struct NoiseCipherState {
    private var key: SymmetricKey?
    private(set) var nonce: UInt64 = 0

    var hasKey: Bool { key != nil }

    mutating func initializeKey(_ k: Data?) {
        key = k.map { SymmetricKey(data: $0) }
        nonce = 0
    }

    /// AESGCM nonce: 32 zero bits then the 64-bit counter, big-endian.
    private static func nonceData(_ n: UInt64) -> Data {
        var d = Data(count: 4)
        var be = n.bigEndian
        withUnsafeBytes(of: &be) { d.append(contentsOf: $0) }
        return d
    }

    mutating func encrypt(ad: Data, plaintext: Data) throws -> Data {
        guard let key = key else { return plaintext }
        guard nonce != UInt64.max else { throw NoiseError.nonceExhausted }
        let box = try AES.GCM.seal(plaintext, using: key,
                                   nonce: AES.GCM.Nonce(data: NoiseCipherState.nonceData(nonce)),
                                   authenticating: ad)
        nonce += 1
        var out = Data(box.ciphertext)
        out.append(box.tag)
        return out
    }

    mutating func decrypt(ad: Data, ciphertext: Data) throws -> Data {
        guard let key = key else { return ciphertext }
        guard ciphertext.count >= 16 else { throw NoiseError.decryptFailed }
        let ct = ciphertext.prefix(ciphertext.count - 16)
        let tag = ciphertext.suffix(16)
        do {
            let box = try AES.GCM.SealedBox(nonce: AES.GCM.Nonce(data: NoiseCipherState.nonceData(nonce)),
                                            ciphertext: ct, tag: tag)
            let pt = try AES.GCM.open(box, using: key, authenticating: ad)
            nonce += 1
            return Data(pt)
        } catch {
            throw NoiseError.decryptFailed
        }
    }
}

/// SymmetricState: chaining key + handshake hash.
struct NoiseSymmetricState {
    var cipher = NoiseCipherState()
    private(set) var ck: Data
    private(set) var h: Data

    init(protocolName: String) {
        let name = Data(protocolName.utf8)
        if name.count <= 32 {
            h = name + Data(count: 32 - name.count)
        } else {
            h = Data(SHA256.hash(data: name))
        }
        ck = h
    }

    static func hmac(_ key: Data, _ data: Data) -> Data {
        Data(HMAC<SHA256>.authenticationCode(for: data, using: SymmetricKey(data: key)))
    }

    /// HKDF as the Noise spec defines it (two outputs).
    static func hkdf(_ ck: Data, _ ikm: Data) -> (Data, Data) {
        let temp = hmac(ck, ikm)
        let o1 = hmac(temp, Data([1]))
        let o2 = hmac(temp, o1 + Data([2]))
        return (o1, o2)
    }

    mutating func mixKey(_ ikm: Data) {
        let (c, k) = NoiseSymmetricState.hkdf(ck, ikm)
        ck = c
        cipher.initializeKey(k)
    }

    mutating func mixHash(_ data: Data) {
        h = Data(SHA256.hash(data: h + data))
    }

    mutating func encryptAndHash(_ plaintext: Data) throws -> Data {
        let ct = try cipher.encrypt(ad: h, plaintext: plaintext)
        mixHash(ct)
        return ct
    }

    mutating func decryptAndHash(_ ciphertext: Data) throws -> Data {
        let pt = try cipher.decrypt(ad: h, ciphertext: ciphertext)
        mixHash(ciphertext)
        return pt
    }

    func split() -> (NoiseCipherState, NoiseCipherState) {
        let (k1, k2) = NoiseSymmetricState.hkdf(ck, Data())
        var c1 = NoiseCipherState()
        c1.initializeKey(k1)
        var c2 = NoiseCipherState()
        c2.initializeKey(k2)
        return (c1, c2)
    }
}

/// Established session: encrypt outgoing, decrypt incoming transport messages (empty AD, as muse-cli does).
public struct NoiseTransport {
    public static let maxMessage = 65_535
    public static let maxPlaintext = maxMessage - 16

    var send: NoiseCipherState
    var recv: NoiseCipherState
    /// Handshake hash, for channel binding or diagnostics.
    public let handshakeHash: Data

    public mutating func encrypt(_ plaintext: Data) throws -> Data {
        guard plaintext.count <= NoiseTransport.maxPlaintext else { throw NoiseError.messageTooLarge(plaintext.count) }
        return try send.encrypt(ad: Data(), plaintext: plaintext)
    }

    public mutating func decrypt(_ ciphertext: Data) throws -> Data {
        guard ciphertext.count <= NoiseTransport.maxMessage else { throw NoiseError.messageTooLarge(ciphertext.count) }
        return try recv.decrypt(ad: Data(), ciphertext: ciphertext)
    }
}

/// XX handshake: `-> e`, `<- e, ee, s, es`, `-> s, se`. The app is always the initiator;
/// the responder side exists for tests.
public struct NoiseXXHandshake {
    public enum Role { case initiator, responder }
    public static let protocolName = "Noise_XX_25519_AESGCM_SHA256"

    public let role: Role
    private var ss: NoiseSymmetricState
    private let s: Curve25519.KeyAgreement.PrivateKey
    private var e: Curve25519.KeyAgreement.PrivateKey?
    private var re: Data?
    private var rs: Data?
    private var step = 0

    public init(role: Role, staticKey: Curve25519.KeyAgreement.PrivateKey = Curve25519.KeyAgreement.PrivateKey(),
                prologue: Data = Data()) {
        self.role = role
        self.s = staticKey
        self.ss = NoiseSymmetricState(protocolName: NoiseXXHandshake.protocolName)
        self.ss.mixHash(prologue)
    }

    public var isFinished: Bool { step >= 3 }
    public var remoteStaticKey: Data? { rs }

    private static func dh(_ priv: Curve25519.KeyAgreement.PrivateKey, _ pubRaw: Data) throws -> Data {
        let pub: Curve25519.KeyAgreement.PublicKey
        do { pub = try Curve25519.KeyAgreement.PublicKey(rawRepresentation: pubRaw) } catch {
            throw NoiseError.badMessage("invalid remote public key")
        }
        let secret = try priv.sharedSecretFromKeyAgreement(with: pub)
        return secret.withUnsafeBytes { Data($0) }
    }

    private var tokensForCurrentMessage: [String] {
        switch step {
        case 0: return ["e"]
        case 1: return ["e", "ee", "s", "es"]
        case 2: return ["s", "se"]
        default: return []
        }
    }

    private var isWriter: Bool {
        (role == .initiator) == (step % 2 == 0)
    }

    public mutating func writeMessage(payload: Data = Data()) throws -> Data {
        guard !isFinished else { throw NoiseError.handshakeAlreadyFinished }
        guard isWriter else { throw NoiseError.badMessage("not our turn to write") }
        var out = Data()
        for token in tokensForCurrentMessage {
            switch token {
            case "e":
                let key = Curve25519.KeyAgreement.PrivateKey()
                e = key
                let pub = key.publicKey.rawRepresentation
                out.append(pub)
                ss.mixHash(pub)
            case "s":
                out.append(try ss.encryptAndHash(s.publicKey.rawRepresentation))
            default:
                ss.mixKey(try dhToken(token))
            }
        }
        out.append(try ss.encryptAndHash(payload))
        step += 1
        return out
    }

    public mutating func readMessage(_ message: Data) throws -> Data {
        guard !isFinished else { throw NoiseError.handshakeAlreadyFinished }
        guard !isWriter else { throw NoiseError.badMessage("not our turn to read") }
        var bytes = Data(message)
        func take(_ n: Int) throws -> Data {
            guard bytes.count >= n else { throw NoiseError.badMessage("message too short") }
            let chunk = Data(bytes.prefix(n))
            bytes = Data(bytes.dropFirst(n))
            return chunk
        }
        for token in tokensForCurrentMessage {
            switch token {
            case "e":
                let pub = try take(32)
                re = pub
                ss.mixHash(pub)
            case "s":
                let chunk = try take(ss.cipher.hasKey ? 48 : 32)
                rs = try ss.decryptAndHash(chunk)
            default:
                ss.mixKey(try dhToken(token))
            }
        }
        let payload = try ss.decryptAndHash(bytes)
        step += 1
        return payload
    }

    private func dhToken(_ token: String) throws -> Data {
        guard let e = e else { throw NoiseError.badMessage("ephemeral key missing") }
        switch token {
        case "ee":
            guard let re = re else { throw NoiseError.badMessage("remote ephemeral missing") }
            return try NoiseXXHandshake.dh(e, re)
        case "es":
            if role == .initiator {
                guard let rs = rs else { throw NoiseError.badMessage("remote static missing") }
                return try NoiseXXHandshake.dh(e, rs)
            } else {
                guard let re = re else { throw NoiseError.badMessage("remote ephemeral missing") }
                return try NoiseXXHandshake.dh(s, re)
            }
        case "se":
            if role == .initiator {
                guard let re = re else { throw NoiseError.badMessage("remote ephemeral missing") }
                return try NoiseXXHandshake.dh(s, re)
            } else {
                guard let rs = rs else { throw NoiseError.badMessage("remote static missing") }
                return try NoiseXXHandshake.dh(e, rs)
            }
        default:
            throw NoiseError.badMessage("unknown token \(token)")
        }
    }

    /// Transport keys once all three messages were exchanged.
    public func split() throws -> NoiseTransport {
        guard isFinished else { throw NoiseError.handshakeNotFinished }
        let (c1, c2) = ss.split()
        switch role {
        case .initiator: return NoiseTransport(send: c1, recv: c2, handshakeHash: ss.h)
        case .responder: return NoiseTransport(send: c2, recv: c1, handshakeHash: ss.h)
        }
    }
}
