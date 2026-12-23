import Foundation

/// A conversation on muse.ai as the gateway lists it (`sessions.list`). `sessionId == nil` is the main chat.
public struct ChatSession: Codable, Equatable, Identifiable, Sendable {
    public var sessionId: String?
    public var title: String
    public var isThread: Bool
    public var pinned: Bool
    public var archived: Bool
    public var updatedAtMs: Int64
    public var unread: Int

    public var id: String { sessionId ?? "main" }

    public init(sessionId: String?, title: String, isThread: Bool = true, pinned: Bool = false,
                archived: Bool = false, updatedAtMs: Int64 = 0, unread: Int = 0) {
        self.sessionId = sessionId
        self.title = title
        self.isThread = isThread
        self.pinned = pinned
        self.archived = archived
        self.updatedAtMs = updatedAtMs
        self.unread = unread
    }

    /// muse-cli `to_session`.
    public init?(raw: [String: Any]) {
        let main: Bool
        if let p = raw["is_primary"] as? Bool { main = p } else { main = !((raw["is_thread"] as? Bool) ?? false) }
        sessionId = main ? nil : (raw["session_id"] as? String)
        if !main && sessionId == nil { return nil }
        title = (raw["title"] as? String).flatMap { $0.isEmpty ? nil : $0 } ?? (main ? "main chat" : "untitled")
        isThread = (raw["is_thread"] as? Bool) ?? false
        pinned = (raw["pinned"] as? Bool) ?? false
        archived = (raw["archived"] as? Bool) ?? false
        updatedAtMs = (raw["updated_at_ms"] as? NSNumber)?.int64Value ?? 0
        unread = (raw["unread_count"] as? NSNumber)?.intValue ?? 0
    }

    /// muse-cli `sort_sessions`: main chat first, then pinned, then newest.
    public static func sorted(_ rows: [ChatSession]) -> [ChatSession] {
        rows.sorted { a, b in
            if (a.sessionId == nil) != (b.sessionId == nil) { return a.sessionId == nil }
            if a.pinned != b.pinned { return a.pinned }
            return a.updatedAtMs > b.updatedAtMs
        }
    }
}

/// One line of a thread, normalised from a `chat.history` event (muse-cli `to_message`), tagged with the
/// account that produced it so a hand-over can quote the right speaker.
public struct ChatMessage: Codable, Equatable, Identifiable, Sendable {
    public var seq: Int64
    public var messageId: String?
    public var role: String          // "user" | "assistant"
    public var text: String
    public var atMs: Int64?
    public var final: Bool
    public var push: Bool
    public var accountId: UUID?
    public var accountLabel: String?
    /// Local-only lines (the hand-over note, failover notes) carry a kind.
    public var kind: String?

    public var id: String { messageId ?? "seq-\(seq)" }

    public init(seq: Int64, messageId: String? = nil, role: String, text: String, atMs: Int64? = nil,
                final: Bool = true, push: Bool = false, accountId: UUID? = nil, accountLabel: String? = nil,
                kind: String? = nil) {
        self.seq = seq
        self.messageId = messageId
        self.role = role
        self.text = text
        self.atMs = atMs
        self.final = final
        self.push = push
        self.accountId = accountId
        self.accountLabel = accountLabel
        self.kind = kind
    }

    static let widgetRegex = try! NSRegularExpression(pattern: #"[ \t]*\[\[?hatch_widget:[^\]\s]+\]\]?"#)
    static let uploadRegex = try! NSRegularExpression(pattern: #"[ \t]*\[(?:image|video|audio|file|document):[^\]\s]+ [^\]]+\]"#)

    static func strip(_ regex: NSRegularExpression, _ s: String) -> String {
        regex.stringByReplacingMatches(in: s, range: NSRange(s.startIndex..., in: s), withTemplate: "")
    }

    /// Display text wraps names in Unicode isolates (U+2068 ... U+2069).
    public static func plain(_ s: String) -> String {
        s.replacingOccurrences(of: "\u{2068}", with: "").replacingOccurrences(of: "\u{2069}", with: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Maps one chat.history event to a message, or nil for events the chat does not show.
    public init?(event: [String: Any]) {
        guard let name = event["event_name"] as? String, name == "message.user" || name == "message.assistant" else { return nil }
        let p = (event["payload"] as? [String: Any]) ?? [:]
        var text = (p["display_text"] as? String).flatMap { $0.isEmpty ? nil : $0 } ?? (p["content"] as? String) ?? ""
        text = ChatMessage.strip(ChatMessage.widgetRegex, text)
        text = ChatMessage.strip(ChatMessage.uploadRegex, text)
        text = ChatMessage.plain(text)
        let meta = (p["metadata"] as? [String: Any]) ?? [:]
        let attachments = (meta["attachments"] as? [[String: Any]]) ?? []
        if text.isEmpty {
            if attachments.isEmpty { return nil }
            text = "[\(attachments.count) attachment\(attachments.count == 1 ? "" : "s")]"
        }
        let assistant = name == "message.assistant"
        let mid = (p["message_id"] as? String) ?? (event["message_id"] as? String)
        let target = (event["reply_to_message_id"] as? String) ?? (p["reply_to_message_id"] as? String)
        let selfRef = target != nil && target == mid
        seq = (event["seq"] as? NSNumber)?.int64Value ?? 0
        messageId = mid
        role = assistant ? "assistant" : "user"
        self.text = text
        atMs = ((event["occurred_at_ms"] ?? event["display_text_updated_at_ms"] ?? p["display_text_updated_at_ms"]) as? NSNumber)?.int64Value
        let status = p["status"]
        let hasStatus: Bool
        if let s = status as? String { hasStatus = !s.isEmpty } else { hasStatus = status != nil && !(status is NSNull) }
        final = !assistant || hasStatus
        push = assistant && selfRef
        accountId = nil
        accountLabel = nil
        kind = nil
    }

    /// muse-cli `is_reply`: a genuine, finished assistant reply newer than the baseline.
    public func isReply(after baseline: Int64) -> Bool {
        role == "assistant" && seq > baseline && !push && final && !text.isEmpty
    }
}

/// A sentinel approval (`egress.approvals`), reduced to what the app draws (muse-cli `approval_row`).
public struct ApprovalOption: Codable, Equatable, Sendable {
    public var kind: String
    public var label: String
    public var scope: String?

    public init(kind: String, label: String, scope: String? = nil) {
        self.kind = kind
        self.label = label
        self.scope = scope
    }
}

public struct Approval: Codable, Equatable, Identifiable, Sendable {
    public var id: String
    public var sessionId: String?
    public var title: String
    public var action: String?
    public var summary: String?
    public var details: [(String, String)] { detailRows.map { ($0.label, $0.value) } }
    public var detailRows: [DetailRow]
    public var expiresAtMs: Int64?
    public var revision: Int64?
    public var options: [ApprovalOption]
    public var accountId: UUID?

    public struct DetailRow: Codable, Equatable, Sendable {
        public var label: String
        public var value: String
        public init(label: String, value: String) { self.label = label; self.value = value }
    }

    public init(id: String, sessionId: String? = nil, title: String, action: String? = nil, summary: String? = nil,
                detailRows: [DetailRow] = [], expiresAtMs: Int64? = nil, revision: Int64? = nil,
                options: [ApprovalOption], accountId: UUID? = nil) {
        self.id = id
        self.sessionId = sessionId
        self.title = title
        self.action = action
        self.summary = summary
        self.detailRows = detailRows
        self.expiresAtMs = expiresAtMs
        self.revision = revision
        self.options = options
        self.accountId = accountId
    }

    static func text(_ v: Any?) -> String? {
        guard let s = v as? String else { return nil }
        let p = ChatMessage.plain(s)
        return p.isEmpty ? nil : p
    }

    static func preview(_ v: Any?) -> String? {
        if let s = v as? String { return text(s) }
        if let d = v as? [String: Any] {
            for k in ["action_label", "action_description", "title", "summary", "description", "display_name", "action", "name"] {
                if let s = text(d[k]) { return s }
            }
        }
        return nil
    }

    static func option(_ x: Any) -> ApprovalOption? {
        if let s = x as? String {
            return s.isEmpty ? nil : ApprovalOption(kind: s, label: s.replacingOccurrences(of: "_", with: " "), scope: nil)
        }
        guard let d = x as? [String: Any], let kind = text(d["kind"]) else { return nil }
        let lab = (d["label"] as? [String: Any]) ?? [:]
        let scope = text(d["scope"]) ?? text(lab["scope"])
        let label = text(d["label_text"]) ?? text(lab["kind"]) ?? kind.replacingOccurrences(of: "_", with: " ")
        return ApprovalOption(kind: kind, label: label, scope: scope)
    }

    static func rows(_ items: Any?) -> [DetailRow] {
        ((items as? [Any]) ?? []).compactMap { row in
            guard let d = row as? [String: Any], let l = text(d["label"]), let v = text(d["value"]) else { return nil }
            return DetailRow(label: l, value: v)
        }
    }

    /// muse-cli `approval_row`. Returns nil for non-pending or expired rows.
    public init?(raw a: [String: Any], nowMs: Int64) {
        if let status = a["status"] as? String, status != "pending" { return nil }
        guard let aid = Approval.text(a["approval_id"]) else { return nil }
        let exp = (a["expires_at_ms"] as? NSNumber)?.int64Value
        if let e = exp, e > 0, e <= nowMs { return nil }
        let display = (a["display"] as? [String: Any]) ?? [:]
        let scope = (a["scope"] as? [String: Any]) ?? [:]
        let action = Approval.preview(a["action"]) ?? Approval.preview(a["request_preview"]) ?? Approval.text(a["action_type"])
        var title = Approval.text(display["title"]) ?? Approval.text(display["summary_title"]) ?? action ?? "Approval"
        title = title.replacingOccurrences(of: "{assistant}", with: "Muse")
        let summary = Approval.text(display["summary"]) ?? Approval.preview(a["request_preview"]) ?? Approval.text(a["summary"])
        var opts: [ApprovalOption] = []
        if let raw = a["decision_options"] as? [Any] {
            var seen = Set<String>()
            for x in raw {
                guard let o = Approval.option(x) else { continue }
                let key = "\(o.kind)|\(o.scope ?? "")"
                if seen.insert(key).inserted { opts.append(o) }
            }
        } else if a["decision_options"] == nil {
            opts = [ApprovalOption(kind: "allow_once", label: "Allow"), ApprovalOption(kind: "deny", label: "Deny")]
        }
        var rev = (a["message_revision"] as? NSNumber)?.int64Value
        if let r = rev, r < 0 { rev = nil }
        let doc = display["request_preview_document"] as? [String: Any]
        var details: [DetailRow] = []
        for block in (doc?["blocks"] as? [Any]) ?? [] {
            if let b = block as? [String: Any] { details.append(contentsOf: Approval.rows(b["rows"])) }
        }
        if details.isEmpty { details = Approval.rows(display["detail_rows"]) }
        id = aid
        sessionId = Approval.text(a["session_scope_id"]) ?? Approval.text(a["session_id"])
            ?? Approval.text(scope["session_scope_id"]) ?? Approval.text(scope["session_id"])
        self.title = title
        self.action = action
        self.summary = summary
        detailRows = details
        expiresAtMs = exp
        revision = rev
        options = opts
        accountId = nil
    }

    /// muse-cli `normalize_approvals`: pending, unexpired, newest row wins per id, oldest first.
    public static func normalize(_ d: Any, nowMs: Int64) -> [Approval] {
        guard let dict = d as? [String: Any] else { return [] }
        let rows = (dict["pending_approvals"] as? [Any]) ?? (dict["pending"] as? [Any]) ?? []
        var newest: [String: (Int64, [String: Any])] = [:]
        for case let a as [String: Any] in rows {
            guard let aid = text(a["approval_id"]) else { continue }
            let at = (a["requested_at_ms"] as? NSNumber)?.int64Value ?? 0
            if let cur = newest[aid], at < cur.0 { continue }
            newest[aid] = (at, a)
        }
        return newest.values.sorted { $0.0 < $1.0 }.compactMap { Approval(raw: $0.1, nowMs: nowMs) }
    }

    /// Body of `egress.approval.decide` as the bridge builds it.
    public func decisionBody(option: ApprovalOption) -> [String: Any] {
        var body: [String: Any] = ["approval_id": id, "decision": option.kind, "notification_channel": "ui"]
        if let r = revision, r >= 0 { body["expected_message_revision"] = r }
        if let s = option.scope {
            body["always_scope"] = s
            if option.kind == "allow_always" { body["allow_always_scope"] = s }
        }
        return body
    }

    enum CodingKeys: String, CodingKey {
        case id, sessionId, title, action, summary, detailRows, expiresAtMs, revision, options, accountId
    }
}
