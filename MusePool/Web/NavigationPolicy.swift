import Foundation

/// Main-frame navigations are limited to muse.ai and the login providers its sign-in flow uses.
/// Everything else opens in Safari. Sub-frame loads are not restricted (FR-11).
enum NavigationPolicy {
    static let allowedSuffixes: [String] = [
        "muse.ai", "metaaivm.com",
        "meta.com", "facebook.com", "fb.com", "fbcdn.net", "instagram.com", "cdninstagram.com",
        "apple.com", "google.com", "gstatic.com", "googleusercontent.com", "googleapis.com",
    ]

    static func isAllowed(_ url: URL) -> Bool {
        guard let scheme = url.scheme?.lowercased() else { return false }
        if scheme == "file" || scheme == "about" || scheme == "blob" || scheme == "data" { return true }
        guard scheme == "https" || scheme == "http", let host = url.host?.lowercased() else { return false }
        return allowedSuffixes.contains { host == $0 || host.hasSuffix("." + $0) }
    }
}
