import SwiftUI
import WebKit
import MusePoolCore

/// The active account's muse.ai web view, with a banner when its session needs attention.
struct ChatTab: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        if model.settings.nativeChat {
            NativeChatView()
        } else if let account = model.activeAccount {
            VStack(spacing: 0) {
                if !account.demo, account.displayState().needsLogin {
                    SessionBanner(account: account)
                } else if account.displayState() == .offline {
                    OfflineBanner(account: account)
                }
                WebContainerView(account: account, cache: model.web)
            }
        } else {
            ContentUnavailableView("No active account",
                                   systemImage: "person.crop.circle.badge.questionmark",
                                   description: Text("Pick an account with the button in the header."))
        }
    }
}

struct SessionBanner: View {
    @Environment(AppModel.self) private var model
    let account: Account

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: account.displayState().symbol).foregroundStyle(.red)
            Text(account.state == .new ? "\(account.label) is not logged in." : "\(account.label)'s session has expired.")
                .font(.subheadline)
                .lineLimit(2)
            Spacer()
            Button(account.state == .new ? "Log in" : "Log in again") {
                model.present(.login(account))
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.small)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
        .background(Color.red.opacity(0.08))
    }
}

struct OfflineBanner: View {
    @Environment(AppModel.self) private var model
    let account: Account

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "wifi.slash").foregroundStyle(.orange)
            Text("No connection. Showing the last loaded content.")
                .font(.subheadline)
                .lineLimit(2)
            Spacer()
            Button("Try again") {
                model.web.peek(account.id)?.reload()
                Task { await model.checkSession(account.id) }
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
        .background(Color.orange.opacity(0.08))
    }
}

/// Hosts the cached WKWebView of the given account. Switching accounts re-parents the
/// already-loaded web view, so a warm switch does no loading at all (FR-22).
struct WebContainerView: UIViewRepresentable {
    let account: Account
    let cache: WebViewCache

    func makeUIView(context: Context) -> UIView {
        let container = UIView()
        container.backgroundColor = .systemBackground
        return container
    }

    func updateUIView(_ container: UIView, context: Context) {
        MainActor.assumeIsolated {
            let webView = cache.webView(for: account)
            guard webView.superview !== container else { return }
            for sub in container.subviews { sub.removeFromSuperview() }
            webView.translatesAutoresizingMaskIntoConstraints = false
            container.addSubview(webView)
            NSLayoutConstraint.activate([
                webView.topAnchor.constraint(equalTo: container.topAnchor),
                webView.bottomAnchor.constraint(equalTo: container.bottomAnchor),
                webView.leadingAnchor.constraint(equalTo: container.leadingAnchor),
                webView.trailingAnchor.constraint(equalTo: container.trailingAnchor),
            ])
        }
    }
}
