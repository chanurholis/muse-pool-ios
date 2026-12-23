import SwiftUI
import MusePoolCore

struct RootView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.scenePhase) private var scenePhase
    @State private var tab: Tab = .chat

    enum Tab: Hashable { case chat, accounts, settings }

    var body: some View {
        @Bindable var model = model
        ZStack {
            if model.accounts.isEmpty {
                WelcomeView()
            } else {
                VStack(spacing: 0) {
                    AccountHeader()
                    TabView(selection: $tab) {
                        ChatTab()
                            .tabItem { Label("Chat", systemImage: "bubble.left.and.bubble.right") }
                            .tag(Tab.chat)
                        NavigationStack { AccountsView() }
                            .tabItem { Label("Accounts", systemImage: "person.2") }
                            .tag(Tab.accounts)
                        NavigationStack { SettingsView() }
                            .tabItem { Label("Settings", systemImage: "gearshape") }
                            .tag(Tab.settings)
                    }
                }
            }
            ToastOverlay()
            if scenePhase != .active && !model.isLocked {
                PrivacyShield()
            }
            if model.isLocked {
                LockScreen()
            }
        }
        .sheet(item: $model.presented) { item in
            switch item {
            case .switcher: SwitcherSheet()
            case .add: AddAccountView()
            case .login(let account): LoginView(account: account)
            case .paste(let account): PasteCookieView(account: account)
            case .approvals: ApprovalsView()
            case .importBundle: ImportBundleView()
            }
        }
        .onOpenURL { url in model.handle(url: url) }
        .onReceive(NotificationCenter.default.publisher(for: .musePoolPendingAction)) { _ in
            model.applyPendingAction()
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.didReceiveMemoryWarningNotification)) { _ in
            model.didReceiveMemoryWarning()
        }
        .task { await model.checkAllSessions() }
        .task { await model.periodicSessionChecks() }
    }
}

struct PrivacyShield: View {
    var body: some View {
        Rectangle()
            .fill(.ultraThinMaterial)
            .ignoresSafeArea()
            .overlay {
                Image(systemName: "eye.slash")
                    .font(.largeTitle)
                    .foregroundStyle(.secondary)
            }
    }
}

struct LockScreen: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        ZStack {
            Rectangle().fill(.thickMaterial).ignoresSafeArea()
            VStack(spacing: 20) {
                Image(systemName: "lock.fill").font(.system(size: 44))
                Text("MusePool is locked").font(.title2.weight(.semibold))
                Button {
                    Task { await model.unlock() }
                } label: {
                    Label("Unlock", systemImage: "faceid")
                }
                .buttonStyle(.borderedProminent)
            }
        }
        .task { await model.unlock() }
    }
}

struct ToastOverlay: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        VStack {
            Spacer()
            if let toast = model.toast {
                HStack(spacing: 8) {
                    if let c = toast.colorIndex {
                        Circle().fill(AccountPalette.color(c)).frame(width: 10, height: 10)
                    }
                    Text(toast.text).font(.subheadline.weight(.medium))
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
                .background(.regularMaterial, in: Capsule())
                .shadow(radius: 4, y: 2)
                .padding(.bottom, 64)
                .transition(.move(edge: .bottom).combined(with: .opacity))
                .task(id: toast.id) {
                    try? await Task.sleep(for: .milliseconds(1500))
                    await MainActor.run {
                        if model.toast?.id == toast.id { model.toast = nil }
                    }
                }
            }
        }
        .animation(.spring(duration: 0.3), value: model.toast)
        .allowsHitTesting(false)
    }
}
