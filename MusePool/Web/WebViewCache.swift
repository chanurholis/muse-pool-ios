import Foundation
import WebKit
import MusePoolCore

/// Keeps up to `warmLimit` account web views alive (LRU) so switching is instant (FR-22, FR-23).
/// Data stores are kept separately so cookies can be read even when the web view was evicted.
@MainActor
final class WebViewCache {
    private struct Entry {
        let webView: WKWebView
        let delegate: WebNavigationDelegate
        var lastUsed: Date
    }

    var warmLimit = 3 {
        didSet { warmLimit = max(1, warmLimit) }
    }
    var onNavigationFailure: ((UUID, Error) -> Void)?

    private var entries: [UUID: Entry] = [:]
    private var stores: [UUID: WKWebsiteDataStore] = [:]

    var warmIds: [UUID] { Array(entries.keys) }

    func dataStore(for account: Account) -> WKWebsiteDataStore {
        if let s = stores[account.id] { return s }
        let s = WebViewFactory.dataStore(for: account)
        stores[account.id] = s
        return s
    }

    func peek(_ id: UUID) -> WKWebView? {
        entries[id]?.webView
    }

    /// Returns the account's web view, creating and loading it when it is cold.
    func webView(for account: Account) -> WKWebView {
        if var entry = entries[account.id] {
            entry.lastUsed = Date()
            entries[account.id] = entry
            return entry.webView
        }
        let delegate = WebNavigationDelegate(accountId: account.id)
        delegate.onFailure = { [weak self] id, error in self?.onNavigationFailure?(id, error) }
        let webView = WebViewFactory.makeWebView(for: account, dataStore: dataStore(for: account), delegate: delegate)
        entries[account.id] = Entry(webView: webView, delegate: delegate, lastUsed: Date())
        WebViewFactory.load(webView, account: account)
        enforceLimit(keeping: account.id)
        Log.web.info("web view created for \(account.id.uuidString.prefix(8), privacy: .public); warm=\(self.entries.count, privacy: .public)")
        return webView
    }

    func touch(_ id: UUID) {
        guard var entry = entries[id] else { return }
        entry.lastUsed = Date()
        entries[id] = entry
    }

    func evict(_ id: UUID) {
        guard let entry = entries.removeValue(forKey: id) else { return }
        entry.webView.stopLoading()
        entry.webView.navigationDelegate = nil
        entry.webView.uiDelegate = nil
        entry.webView.removeFromSuperview()
        Log.web.info("web view evicted for \(id.uuidString.prefix(8), privacy: .public)")
    }

    func evictAll(except keep: UUID?) {
        for id in Array(entries.keys) where id != keep { evict(id) }
    }

    func enforceLimit(keeping keep: UUID) {
        while entries.count > warmLimit {
            let victim = entries.filter { $0.key != keep }.min { $0.value.lastUsed < $1.value.lastUsed }
            guard let v = victim else { return }
            evict(v.key)
        }
    }

    /// Forget the data store reference (before `WKWebsiteDataStore.remove(forIdentifier:)`).
    func dropStore(_ id: UUID) {
        stores[id] = nil
    }
}
