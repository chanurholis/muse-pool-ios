import Foundation
import WebKit
import MusePoolCore

/// Reads, writes and clears muse.ai cookies in one account's WebKit data store.
@MainActor
enum HatchCookies {
    static let requiredName = CookieParser.requiredName

    static func allCookies(in store: WKWebsiteDataStore) async -> [HTTPCookie] {
        await withCheckedContinuation { continuation in
            store.httpCookieStore.getAllCookies { continuation.resume(returning: $0) }
        }
    }

    static func museCookies(in store: WKWebsiteDataStore) async -> [HTTPCookie] {
        await allCookies(in: store).filter { CookieParser.isMuseDomain($0.domain) }
    }

    /// The live `hatch_sess` cookie, or nil when absent or empty.
    static func hatchSess(in store: WKWebsiteDataStore) async -> HTTPCookie? {
        await museCookies(in: store).first { $0.name == requiredName && !$0.value.isEmpty }
    }

    static func set(_ records: [CookieRecord], in store: WKWebsiteDataStore) async {
        for record in records {
            var props: [HTTPCookiePropertyKey: Any] = [
                .name: record.name,
                .value: record.value,
                .domain: record.domain,
                .path: record.path,
            ]
            if record.secure { props[.secure] = "TRUE" }
            if let e = record.expires { props[.expires] = e }
            guard let cookie = HTTPCookie(properties: props) else { continue }
            await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
                store.httpCookieStore.setCookie(cookie) { continuation.resume() }
            }
        }
    }

    static func removeMuseCookies(in store: WKWebsiteDataStore) async {
        for cookie in await museCookies(in: store) {
            await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
                store.httpCookieStore.delete(cookie) { continuation.resume() }
            }
        }
    }

    static func headerValue(_ cookies: [HTTPCookie]) -> String {
        cookies.map { "\($0.name)=\($0.value)" }.joined(separator: "; ")
    }
}
