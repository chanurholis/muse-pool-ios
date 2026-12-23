import Foundation

/// Redacted summary for the "Salin diagnostik" button. Never includes cookie or token values.
public enum Diagnostics {
    public static func report(accounts: [Account], settings: PoolSettings, appVersion: String, system: String,
                              warmAccountIds: [UUID] = [], now: Date = Date()) -> String {
        let f = ISO8601DateFormatter()
        var lines: [String] = []
        lines.append("MusePool \(appVersion) · \(system) · \(f.string(from: now))")
        lines.append("mode=\(settings.mode.rawValue) strategy=\(settings.strategy.rawValue) warmLimit=\(settings.warmLimit) appLock=\(settings.appLockEnabled) autoLock=\(settings.autoLockMinutes)m")
        lines.append("active=\(short(settings.activeAccountId)) openWith=\(settings.openWithAccountId.map(short) ?? "last") warm=\(warmAccountIds.map(short).joined(separator: ","))")
        lines.append("accounts=\(accounts.count)")
        for a in accounts.sorted(by: { $0.order < $1.order }) {
            var parts = ["[\(a.order)] \(short(a.id)) \"\(a.label)\" state=\(a.displayState(now: now).rawValue) source=\(a.source.rawValue)"]
            if !a.enabled { parts.append("disabled") }
            if a.demo { parts.append("demo") }
            parts.append("expiry=\(SessionCheck.expiryText(a.sessionExpiresAt, now: now))")
            if let used = a.lastUsedAt { parts.append("lastUsed=\(f.string(from: used))") }
            if a.errors > 0 { parts.append("errors=\(a.errors)") }
            if !a.lastError.isEmpty { parts.append("lastError=\(Redaction.redact(a.lastError))") }
            if !a.vmId.isEmpty { parts.append("vm=\(a.vmId.prefix(4))…") }
            lines.append(parts.joined(separator: " "))
        }
        return Redaction.redact(lines.joined(separator: "\n"))
    }

    private static func short(_ id: UUID?) -> String {
        guard let id = id else { return "-" }
        return String(id.uuidString.prefix(8))
    }
}
