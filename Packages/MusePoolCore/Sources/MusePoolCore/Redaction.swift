import Foundation

/// Strips secret values before anything reaches a log or the clipboard.
public enum Redaction {
    private static let pairPattern = try! NSRegularExpression(
        pattern: #"(?i)([A-Za-z0-9_-]*(?:hatch_sess|datr|token|sess|secret|password|cookie)[A-Za-z0-9_-]*)"?\s*[=:]\s*("?)([^;&\s"]+)"#)
    private static let bearerPattern = try! NSRegularExpression(pattern: #"(?i)\bBearer\s+[A-Za-z0-9._~+/=-]+"#)

    public static let mask = "<redacted>"

    public static func redact(_ text: String) -> String {
        var out = text
        out = pairPattern.stringByReplacingMatches(in: out, range: NSRange(out.startIndex..., in: out),
                                                   withTemplate: "$1=$2\(mask)")
        out = bearerPattern.stringByReplacingMatches(in: out, range: NSRange(out.startIndex..., in: out),
                                                     withTemplate: "Bearer \(mask)")
        return out
    }
}
