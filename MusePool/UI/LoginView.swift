import SwiftUI
import WebKit
import MusePoolCore

/// FR-10: the official muse.ai sign-in inside a web view bound to this account's data store.
/// Closes itself as soon as a live `hatch_sess` cookie appears.
struct LoginView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let account: Account

    @State private var monitor: CookieMonitor?
    @State private var reloadToken = 0
    @State private var checking = false
    @State private var done = false

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                LoginWebView(account: account, dataStore: model.web.dataStore(for: account), reloadToken: reloadToken)
                HStack(spacing: 8) {
                    Image(systemName: "lock.shield")
                    Text("Log in through the official muse.ai flow. This screen closes itself once you are signed in.")
                        .font(.footnote)
                }
                .foregroundStyle(.secondary)
                .padding(10)
            }
            .navigationTitle("Log in: \(account.label)")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { dismiss() }
                }
                ToolbarItemGroup(placement: .primaryAction) {
                    Button {
                        reloadToken += 1
                    } label: {
                        Image(systemName: "arrow.clockwise")
                    }
                    .accessibilityLabel("Reload")
                    Button {
                        Task { await check() }
                    } label: {
                        if checking { ProgressView() } else { Text("Check") }
                    }
                }
            }
            .onAppear {
                let store = model.web.dataStore(for: account)
                monitor = CookieMonitor(store: store) {
                    Task { await check() }
                }
                Task { await check() }
            }
            .onDisappear {
                monitor?.stop()
                monitor = nil
            }
        }
    }

    private func check() async {
        guard !done, !checking else { return }
        checking = true
        defer { checking = false }
        let store = model.web.dataStore(for: account)
        guard let cookie = await HatchCookies.hatchSess(in: store) else { return }
        let verdict = SessionCheck.evaluate(hatchSessValue: cookie.value, expires: cookie.expiresDate)
        guard verdict.state == .online else { return }
        done = true
        await model.loginSucceeded(account.id)
        dismiss()
    }
}

struct LoginWebView: UIViewRepresentable {
    let account: Account
    let dataStore: WKWebsiteDataStore
    let reloadToken: Int

    final class Coordinator {
        var delegate: WebNavigationDelegate?
        var lastReload = 0
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> WKWebView {
        var webView: WKWebView!
        MainActor.assumeIsolated {
            let delegate = WebNavigationDelegate(accountId: account.id)
            context.coordinator.delegate = delegate
            webView = WebViewFactory.makeWebView(for: account, dataStore: dataStore, delegate: delegate)
            webView.load(URLRequest(url: WebViewFactory.museHome))
        }
        return webView
    }

    func updateUIView(_ webView: WKWebView, context: Context) {
        guard context.coordinator.lastReload != reloadToken else { return }
        context.coordinator.lastReload = reloadToken
        MainActor.assumeIsolated { webView.reload() }
    }
}
