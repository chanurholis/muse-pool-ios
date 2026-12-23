import UIKit
import WebKit
import MusePoolCore

/// Builds one isolated WKWebView per account (FR-30, FR-31).
@MainActor
enum WebViewFactory {
    static let museHome = URL(string: "https://muse.ai/")!

    /// Real accounts get a persistent, identifier-scoped store; demo accounts an ephemeral one.
    static func dataStore(for account: Account) -> WKWebsiteDataStore {
        account.demo ? .nonPersistent() : WKWebsiteDataStore(forIdentifier: account.id)
    }

    static func makeWebView(for account: Account, dataStore: WKWebsiteDataStore, delegate: WebNavigationDelegate) -> WKWebView {
        let config = WKWebViewConfiguration()
        config.websiteDataStore = dataStore
        config.allowsInlineMediaPlayback = true
        config.defaultWebpagePreferences.allowsContentJavaScript = true
        let webView = WKWebView(frame: .zero, configuration: config)
        webView.navigationDelegate = delegate
        webView.uiDelegate = delegate
        webView.allowsBackForwardNavigationGestures = true
        webView.scrollView.contentInsetAdjustmentBehavior = .automatic
        webView.backgroundColor = .systemBackground
        webView.isOpaque = false
        #if DEBUG
        webView.isInspectable = true
        #endif
        return webView
    }

    static func load(_ webView: WKWebView, account: Account) {
        if account.demo, let url = Bundle.main.url(forResource: "demo", withExtension: "html") {
            webView.loadFileURL(url, allowingReadAccessTo: url.deletingLastPathComponent())
        } else {
            webView.load(URLRequest(url: museHome))
        }
    }
}

/// Navigation + UI delegate shared by the chat web view and the login web view of one account.
@MainActor
final class WebNavigationDelegate: NSObject, WKNavigationDelegate, WKUIDelegate {
    let accountId: UUID
    var onFailure: ((UUID, Error) -> Void)?
    var onFinish: ((UUID) -> Void)?

    init(accountId: UUID) {
        self.accountId = accountId
    }

    func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction,
                 decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        guard let url = navigationAction.request.url else { decisionHandler(.cancel); return }
        if let frame = navigationAction.targetFrame, !frame.isMainFrame {
            decisionHandler(.allow)
            return
        }
        if NavigationPolicy.isAllowed(url) {
            decisionHandler(.allow)
            return
        }
        if navigationAction.navigationType == .linkActivated || navigationAction.targetFrame == nil {
            UIApplication.shared.open(url)
        }
        Log.web.notice("blocked main-frame navigation to \(url.host ?? "?", privacy: .public)")
        decisionHandler(.cancel)
    }

    func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration,
                 for navigationAction: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
        if let url = navigationAction.request.url {
            if NavigationPolicy.isAllowed(url) {
                webView.load(navigationAction.request)
            } else {
                UIApplication.shared.open(url)
            }
        }
        return nil
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        onFinish?(accountId)
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        report(error)
    }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        report(error)
    }

    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        Log.web.notice("content process terminated, reloading")
        webView.reload()
    }

    private func report(_ error: Error) {
        let ns = error as NSError
        if ns.domain == NSURLErrorDomain && ns.code == NSURLErrorCancelled { return }
        if ns.domain == "WebKitErrorDomain" && ns.code == 102 { return } // frame load interrupted (policy cancel)
        Log.web.error("navigation failed: \(ns.domain, privacy: .public) \(ns.code, privacy: .public)")
        onFailure?(accountId, error)
    }
}
