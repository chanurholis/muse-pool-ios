import Foundation

/// One cookie as pasted or exported; defaults target the muse.ai site.
public struct CookieRecord: Equatable, Sendable {
    public var name: String
    public var value: String
    public var domain: String
    public var path: String
    public var secure: Bool
    public var httpOnly: Bool
    public var expires: Date?

    public init(name: String, value: String, domain: String = ".muse.ai", path: String = "/",
                secure: Bool = true, httpOnly: Bool = false, expires: Date? = nil) {
        self.name = name
        self.value = value
        self.domain = domain
        self.path = path
        self.secure = secure
        self.httpOnly = httpOnly
        self.expires = expires
    }
}

public enum CookieParseError: LocalizedError, Equatable {
    case tooLarge(Int)
    case unrecognized
    case missingRequired(String)

    public var errorDescription: String? {
        switch self {
        case .tooLarge(let n):
            return "Text too large (\(n / 1024) KB). The limit is \(CookieParser.maxBytes / 1024) KB."
        case .unrecognized:
            return "Unrecognized format. Paste an \"a=b; c=d\" line, a JSON object, or a Netscape cookie jar."
        case .missingRequired(let name):
            return "The \"\(name)\" cookie is required and cannot be empty."
        }
    }
}

/// Accepts the same three shapes as muse-cli `load_cookies` and Muara `import_paste`:
/// a `Cookie:` header line (`a=b; c=d`), a JSON object (flat or under `"cookies"`), or a Netscape jar.
public enum CookieParser {
    public static let maxBytes = 64 * 1024
    public static let requiredName = "hatch_sess"

    public static func parse(_ text: String) throws -> [CookieRecord] {
        let size = text.utf8.count
        guard size <= maxBytes else { throw CookieParseError.tooLarge(size) }
        let raw = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !raw.isEmpty else { throw CookieParseError.unrecognized }

        var records: [CookieRecord]
        if raw.hasPrefix("{"), let fromJSON = parseJSON(raw) {
            records = fromJSON
        } else if let jar = parseNetscape(text) {
            records = jar
        } else if let header = parseHeader(raw) {
            records = header
        } else {
            throw CookieParseError.unrecognized
        }
        records = dedupe(records)
        guard let sess = records.first(where: { $0.name == requiredName }),
              !sess.value.trimmingCharacters(in: .whitespaces).isEmpty else {
            throw CookieParseError.missingRequired(requiredName)
        }
        return records
    }

    /// `a=b; c=d`, the form stored as a backup and sent in a `Cookie:` header.
    public static func headerValue(_ records: [CookieRecord]) -> String {
        records.map { "\($0.name)=\($0.value)" }.joined(separator: "; ")
    }

    public static func isMuseDomain(_ domain: String) -> Bool {
        var d = domain.lowercased()
        if d.hasPrefix(".") { d.removeFirst() }
        return d == "muse.ai" || d.hasSuffix(".muse.ai")
    }

    // MARK: Formats

    private static func parseJSON(_ raw: String) -> [CookieRecord]? {
        guard let data = raw.data(using: .utf8),
              let any = try? JSONSerialization.jsonObject(with: data),
              var dict = any as? [String: Any] else { return nil }
        if let inner = dict["cookies"] as? [String: Any] { dict = inner }
        var out: [CookieRecord] = []
        for key in dict.keys.sorted() {
            guard let v = dict[key] else { continue }
            let value: String
            if let s = v as? String { value = s }
            else if let n = v as? NSNumber { value = n.stringValue }
            else { continue }
            out.append(CookieRecord(name: key, value: value))
        }
        return out
    }

    /// Netscape jar: 7 tab-separated columns. Only muse.ai rows are kept, like muse-cli.
    /// Returns nil when the text has no jar rows at all.
    private static func parseNetscape(_ text: String) -> [CookieRecord]? {
        var sawRows = false
        var out: [CookieRecord] = []
        for var line in text.split(whereSeparator: { $0 == "\n" || $0 == "\r\n" }).map(String.init) {
            var httpOnly = false
            if line.hasPrefix("#HttpOnly_") {
                line.removeFirst("#HttpOnly_".count)
                httpOnly = true
            }
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if trimmed.isEmpty || trimmed.hasPrefix("#") { continue }
            let cols = line.components(separatedBy: "\t")
            guard cols.count >= 7 else { continue }
            sawRows = true
            let domain = cols[0]
            guard isMuseDomain(domain) else { continue }
            let seconds = Double(cols[4].trimmingCharacters(in: .whitespaces)) ?? 0
            out.append(CookieRecord(name: cols[5],
                                    value: cols[6].trimmingCharacters(in: .whitespacesAndNewlines),
                                    domain: domain,
                                    path: cols[2].isEmpty ? "/" : cols[2],
                                    secure: cols[3].uppercased() == "TRUE",
                                    httpOnly: httpOnly,
                                    expires: seconds > 0 ? Date(timeIntervalSince1970: seconds) : nil))
        }
        return sawRows ? out : nil
    }

    /// `a=b; c=d` possibly spread over several lines, with or without a leading `Cookie:`.
    private static func parseHeader(_ raw: String) -> [CookieRecord]? {
        var body = raw
        if let r = body.range(of: #"^\s*cookie\s*:\s*"#, options: [.regularExpression, .caseInsensitive]) {
            body.removeSubrange(r)
        }
        var out: [CookieRecord] = []
        for piece in body.split(whereSeparator: { $0 == ";" || $0 == "\n" || $0 == "\r\n" }) {
            let pair = piece.trimmingCharacters(in: .whitespaces)
            guard let eq = pair.firstIndex(of: "=") else { continue }
            let name = pair[..<eq].trimmingCharacters(in: .whitespaces)
            let value = pair[pair.index(after: eq)...].trimmingCharacters(in: .whitespaces)
            guard !name.isEmpty, !name.contains(" ") else { continue }
            out.append(CookieRecord(name: name, value: value))
        }
        return out.isEmpty ? nil : out
    }

    /// Last value wins; first-seen order is kept.
    private static func dedupe(_ records: [CookieRecord]) -> [CookieRecord] {
        var index: [String: Int] = [:]
        var out: [CookieRecord] = []
        for r in records {
            if let i = index[r.name] { out[i] = r } else { index[r.name] = out.count; out.append(r) }
        }
        return out
    }
}
