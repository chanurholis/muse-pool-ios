import Foundation
import CryptoKit
import CommonCrypto

/// One account as it travels between devices (Muara on the Mac -> MusePool on the iPhone).
public struct ExportAccount: Codable, Equatable, Sendable {
    public var label: String
    public var priority: Int
    public var enabled: Bool
    public var vmId: String?
    /// Cookie header line (`a=b; c=d`), already validated to contain `hatch_sess`.
    public var cookieHeader: String

    public init(label: String, priority: Int = 0, enabled: Bool = true, vmId: String? = nil, cookieHeader: String) {
        self.label = label
        self.priority = priority
        self.enabled = enabled
        self.vmId = vmId
        self.cookieHeader = cookieHeader
    }
}

public struct ExportPayload: Codable, Equatable, Sendable {
    public var version: Int
    public var createdAt: Date
    public var source: String
    public var accounts: [ExportAccount]

    public init(accounts: [ExportAccount], source: String = "muara", createdAt: Date = Date()) {
        self.version = 1
        self.createdAt = createdAt
        self.source = source
        self.accounts = accounts
    }
}

public enum ExportError: Error, Equatable, LocalizedError {
    case badFormat
    case badPassphrase
    case tooLarge
    case weakPassphrase

    public var errorDescription: String? {
        switch self {
        case .badFormat: return "Unrecognized export file."
        case .badPassphrase: return "Wrong passphrase or corrupted file."
        case .tooLarge: return "Export file too large."
        case .weakPassphrase: return "The passphrase must be at least 8 characters."
        }
    }
}

/// Passphrase-encrypted bundle: `MPX1` || salt(16) || nonce(12) || AES-GCM(ciphertext || tag).
/// Key = PBKDF2-HMAC-SHA256(passphrase, salt, 310 000 iterations, 32 bytes). Text form is base64.
public enum ExportBundle {
    public static let magic = Data("MPX1".utf8)
    public static let iterations: UInt32 = 310_000
    public static let maxBytes = 2 * 1024 * 1024
    public static let minPassphrase = 8

    static func deriveKey(passphrase: String, salt: Data, iterations: UInt32 = iterations) -> SymmetricKey {
        var out = [UInt8](repeating: 0, count: 32)
        let pw = Array(passphrase.utf8)
        let saltBytes = [UInt8](salt)
        let status = out.withUnsafeMutableBufferPointer { outPtr in
            pw.withUnsafeBufferPointer { pwPtr in
                saltBytes.withUnsafeBufferPointer { saltPtr in
                    CCKeyDerivationPBKDF(CCPBKDFAlgorithm(kCCPBKDF2),
                                         pwPtr.baseAddress.map { UnsafeRawPointer($0).assumingMemoryBound(to: Int8.self) }, pw.count,
                                         saltPtr.baseAddress, saltBytes.count,
                                         CCPseudoRandomAlgorithm(kCCPRFHmacAlgSHA256), iterations,
                                         outPtr.baseAddress, 32)
                }
            }
        }
        precondition(status == kCCSuccess, "PBKDF2 failed")
        return SymmetricKey(data: Data(out))
    }

    public static func seal(_ payload: ExportPayload, passphrase: String, iterations: UInt32 = iterations) throws -> Data {
        guard passphrase.count >= minPassphrase else { throw ExportError.weakPassphrase }
        let enc = JSONEncoder()
        enc.dateEncodingStrategy = .iso8601
        enc.outputFormatting = [.sortedKeys]
        let plain = try enc.encode(payload)
        var salt = Data(count: 16)
        salt.withUnsafeMutableBytes { _ = SecRandomCopyBytes(kSecRandomDefault, 16, $0.baseAddress!) }
        let key = deriveKey(passphrase: passphrase, salt: salt, iterations: iterations)
        let nonce = AES.GCM.Nonce()
        let box = try AES.GCM.seal(plain, using: key, nonce: nonce, authenticating: magic)
        var out = Data()
        out.append(magic)
        out.append(salt)
        out.append(contentsOf: nonce)
        out.append(box.ciphertext)
        out.append(box.tag)
        return out
    }

    public static func open(_ data: Data, passphrase: String, iterations: UInt32 = iterations) throws -> ExportPayload {
        guard data.count <= maxBytes else { throw ExportError.tooLarge }
        let d = Data(data)
        guard d.count > 4 + 16 + 12 + 16, d.prefix(4) == magic else { throw ExportError.badFormat }
        let salt = d.subdata(in: 4..<20)
        let nonce = d.subdata(in: 20..<32)
        let ct = d.subdata(in: 32..<(d.count - 16))
        let tag = d.suffix(16)
        let key = deriveKey(passphrase: passphrase, salt: salt, iterations: iterations)
        let plain: Data
        do {
            let box = try AES.GCM.SealedBox(nonce: AES.GCM.Nonce(data: nonce), ciphertext: ct, tag: tag)
            plain = try AES.GCM.open(box, using: key, authenticating: magic)
        } catch {
            throw ExportError.badPassphrase
        }
        let dec = JSONDecoder()
        dec.dateDecodingStrategy = .iso8601
        do { return try dec.decode(ExportPayload.self, from: plain) } catch { throw ExportError.badFormat }
    }

    /// Text forms for pasting or saving as `.mpx`.
    public static func encodeText(_ sealed: Data) -> String { sealed.base64EncodedString(options: [.lineLength64Characters]) }

    public static func decodeText(_ text: String) throws -> Data {
        let cleaned = text.filter { !$0.isWhitespace }
        guard let d = Data(base64Encoded: cleaned) else { throw ExportError.badFormat }
        return d
    }
}
