import Foundation

/// One earlier line of a thread that another account answered.
public struct HandoffLine: Equatable, Sendable {
    public var role: String       // "user" | "assistant"
    public var accountLabel: String
    public var text: String

    public init(role: String, accountLabel: String, text: String) {
        self.role = role
        self.accountLabel = accountLabel
        self.text = text
    }
}

/// The transcript hand-over Muara sends when a chat continues on another account (`muse_chat::handoff`).
public enum Handoff {
    public static let perMessageLimit = 1_500
    public static let totalLimit = 6_000

    public static func compose(prior: [HandoffLine], text: String, appName: String = "MusePool") -> String {
        guard !prior.isEmpty else { return text }
        var lines: [String] = []
        var total = 0
        // Newest first so the budget keeps the most recent context, then restore order.
        for line in prior.reversed() {
            let body = truncate(line.text.trimmingCharacters(in: .whitespacesAndNewlines), perMessageLimit)
            guard !body.isEmpty else { continue }
            let speaker = line.role == "assistant" ? "Muse (\(line.accountLabel))" : "User"
            let rendered = "\(speaker): \(body)"
            if total + rendered.count > totalLimit { break }
            total += rendered.count
            lines.append(rendered)
        }
        guard !lines.isEmpty else { return text }
        lines.reverse()
        return """
        [Context from \(appName): this part of the conversation was previously answered by another muse.ai account. Continue from this transcript.]
        \(lines.joined(separator: "\n"))
        [End of context]

        \(text)
        """
    }

    static func truncate(_ s: String, _ limit: Int) -> String {
        if s.count <= limit { return s }
        return String(s.prefix(limit - 1)) + "…"
    }
}
