import WebKit

/// Fires `onChange` whenever the cookie jar of one data store changes (used by the login screen).
/// Call `stop()` from the view's onDisappear; observers cannot be removed from deinit on the main actor.
@MainActor
final class CookieMonitor: NSObject, WKHTTPCookieStoreObserver {
    private let cookieStore: WKHTTPCookieStore
    private let onChange: () -> Void
    private var active = true

    init(store: WKWebsiteDataStore, onChange: @escaping () -> Void) {
        self.cookieStore = store.httpCookieStore
        self.onChange = onChange
        super.init()
        cookieStore.add(self)
    }

    func stop() {
        guard active else { return }
        active = false
        cookieStore.remove(self)
    }

    nonisolated func cookiesDidChange(in cookieStore: WKHTTPCookieStore) {
        Task { @MainActor in
            guard self.active else { return }
            self.onChange()
        }
    }
}
