# PRD: MusePool iOS — Multi-Account muse.ai for iPhone and iPad (Native Swift)

| | |
|---|---|
| Version | 0.3 (translated to English, device scope generalized) |
| Date | 23 December 2026 |
| Platform | Native iOS/iPadOS (Swift 5.9, SwiftUI). Universal app: any iPhone or iPad running iOS 17.0 or later |
| Related projects | Muara (`~/Workdspaces/AI/muara`, modules `muse.rs`, `muse_chat.rs`, `muse_login.rs`), muse-cli 0.3.33 |
| Status | All three phases written; UI awaiting its first compile (see §16) |

---

## 1. Summary

MusePool is a native iOS app that holds several muse.ai accounts in one **account pool** and lets the user
**switch accounts in one or two taps**, without logging out and back in. Each account has fully **isolated**
cookies, tokens, cache and history. The app is the mobile counterpart of the muse.ai Account Pool feature that
already exists in Muara (desktop).

Recommended phased architecture:

- **Phase 1 (MVP):** native shell + one isolated muse.ai web session per account (`WKWebsiteDataStore(forIdentifier:)`).
  Login inside the app, instant switching, account status, Face ID. Zero protocol risk because the official
  muse.ai web app is used as is.
- **Phase 2:** native gateway client (port of muse-cli: HTTPS auth → WebSocket + Noise-XX → protobuf) for a
  native chat UI, **transcript hand-over on switch** (parity with Muara's Switch mode), and cross-account approvals.
- **Phase 3:** **Merge** mode (automatic account choice + failover before the message is sent), widget, Shortcuts,
  import from Muara.

The main goal that Phase 1 must reach: **one app, many accounts, switching accounts as easily as switching tabs.**

---

## 2. Background and problem

**muse.ai is Meta Muse**, the personal AI agent Meta announced in September 2026 (staged rollout, United States
first), available on iOS, Android, the web (`muse.ai`) and WhatsApp. Every user gets a dedicated cloud VM
("Muse Secure VM") that runs their agent. The official iOS app requires iOS 18 or later and is free with a paid
subscription tier. Sources: [about.fb.com](https://about.fb.com/news/2026/09/introducing-muse-personal-ai-agent/),
[App Store](https://apps.apple.com/app/6760173601), [Axios](https://axios.com/2026/09/08/meta-debuts-muse-personal-ai-agent).

**What Muara (desktop) already has:**

- A pool of muse.ai accounts with two modes. *Switch*: one active account; on switching, the new account receives
  the part of the transcript it has not seen so the conversation continues smoothly. *Merge*: the account is chosen
  automatically (priority or round robin); if an account fails **before** the message is sent, Muara moves on to
  the next one.
- One muse-cli bridge process per account with its own `HOME`, so logins, tokens and `node_id` never mix. Logins
  are imported from a browser profile (one profile per account) or pasted as cookies (`hatch_sess` required).
- Cooldown rules on failure: `auth` 600 s, HTTP 429 120 s, 5xx 30 s, timeout/closed 30 s.

**The problem on iPhone today:**

1. The official Muse app holds one account. Switching means logging out and in, losing context and repeating 2FA.
2. The alternative is several browsers or profiles, which is impractical on iOS and shows no account status
   (expired session, cooldown, pending approval).
3. Muara users who are used to the pool on the desktop have no counterpart on mobile.

**Technical opportunity:** iOS 17+ provides `WKWebsiteDataStore(forIdentifier:)`, a persistent WebKit data store
isolated per UUID. That gives "one separate browser per account" natively, with no cookie export from the desktop.

---

## 3. Goals and success metrics

| ID | Goal | Metric | Target |
|---|---|---|---|
| G1 | Fast account switch | Taps from any screen until the target account is active | ≤ 2 taps |
| G2 | Switch feels instant | Time from tap until the target account's UI is interactive | < 300 ms (warm account), < 2 s (cold) |
| G3 | Session isolation | Cookie/token/cache leaks between accounts in the isolation test | 0 cases |
| G4 | Self-contained login | Accounts can be added without a desktop or cookie export | 100 % of the official web login flow |
| G5 | Visible account status | An account whose session expired is detected and badged | ≤ 1 app launch after expiry |
| G6 | Stable | Crash-free sessions | ≥ 99.5 % |
| G7 | Muara parity | Transcript hand-over on switch (Phase 2), Merge + failover (Phase 3) | Passes the §13 test scenarios |

---

## 4. Non-goals

- Not a full replacement for the official Muse app. Voice calls, dictation, rich media, glasses integration: out of scope.
- Does not create or register muse.ai accounts. The user brings accounts they already own and is responsible for
  complying with Meta's terms of service.
- Does not store muse.ai or Meta passwords. Only the session cookie and short-lived tokens are stored.
- No device fingerprint engineering or anti-detection. Session isolation exists so accounts do not overwrite one
  another, not to disguise the client. If the gateway rejects the native client (Phase 2), the WKWebView path remains.
- No backend of its own. Traffic goes only to the muse.ai and metaaivm.com domains. The "remote Muara client"
  option is discussed as P2 (§14).
- Android, watchOS and cross-device sync: not in v1. iPad is supported as a universal app with the iPhone layout;
  an iPad-specific layout is not in v1.

---

## 5. Target users and user stories

**Primary persona: the "pool operator".** Has 2–5 muse.ai accounts (personal, work, trial, team), already uses the
Account Pool in Muara and wants the same thing in their pocket. Understands cookies and sessions but does not want
to log in again on every switch.

**Secondary persona: the "two-account user".** One personal and one work account. Does not use Muara. Wants
something simple: two avatars, tap to switch.

| ID | User story | Priority |
|---|---|---|
| US-1 | As a user, I add an account by logging in inside the app, then give it a label and a colour. | P0 |
| US-2 | I switch accounts by long-pressing the avatar in the header and tapping the target account. | P0 |
| US-3 | When I switch, the target account appears with its login session still alive; no re-login. | P0 |
| US-4 | I can see which account's session has expired and log in again for that account only. | P0 |
| US-5 | I delete one account and can be sure all of its data left the device with it. | P0 |
| US-6 | I lock the app with Face ID so whoever holds my device cannot open my accounts. | P1 |
| US-7 | I paste cookies exported from Muara or a desktop browser as an alternative login. | P1 |
| US-8 | When I switch accounts mid-conversation, the new account continues without me repeating the context. | P1 (Phase 2) |
| US-9 | I see all pending approvals from all accounts in one place and decide them. | P1 (Phase 2) |
| US-10 | In Merge mode, the app picks a healthy account itself and moves on automatically if one fails before the message is sent. | P2 (Phase 3) |
| US-11 | I say "Hey Siri, use the Work account in MusePool" or tap a widget to switch accounts. | P2 |
| US-12 | I try the app without a real account through demo mode. | P0 (testing and review) |

---

## 6. Design principles

1. **The active account is always visible.** A coloured avatar + the active account's label sit in the header of
   every screen. Account colours are consistent across the app (header, sheet, badges, widget).
2. **Switching is a first-class action.** One gesture (long-press the avatar) from any screen. Never buried in Settings.
3. **Never mix.** One account, one data store, one Keychain item. Deleting an account deletes everything.
4. **Honest status.** Badges say what is true: online, login needed, cooldown until when, offline.
5. **Follow Muara's patterns.** Terms (Switch, Merge, priority, round robin, cooldown), the hand-over format and
   the failover rules match, so cross-device users do not learn two systems.
6. **Native where the user touches, web where the risk is high.** Shell, switcher, status, security: native.
   Conversation content: the official web app in Phase 1, native in Phase 2 once the spike passes.

---

## 7. Functional requirements

Priority: P0 required for that phase's release, P1 important, P2 nice to have.

### 7.1 Account pool

| ID | Phase | Prio | Requirement | Acceptance criteria |
|---|---|---|---|---|
| FR-01 | 1 | P0 | Add account: label (required, unique), colour from an 8-colour palette, optional note. | The new account appears in the list with state `new` until login completes. |
| FR-02 | 1 | P0 | Account list with manual order (drag), label, colour, status, last used. | The order is persisted and used by the switcher sheet and Merge mode. |
| FR-03 | 1 | P0 | Delete account with a named confirmation ("Delete account *Work* with its login and data?"). | After deletion: the WebKit data store, the Keychain item, the account record and its cache files are gone. |
| FR-04 | 1 | P1 | Log out of one account without deleting it. | Cookies removed, state `auth_needed`, label and order kept. |
| FR-05 | 1 | P1 | Disable an account (`enabled = false`) without logging out. | The account is hidden from the quick switcher and skipped by Merge mode. |
| FR-06 | 1 | P0 | Account limit: 10. | The add button is disabled with an explanation when the limit is reached. |

### 7.2 Login per account

| ID | Phase | Prio | Requirement | Acceptance criteria |
|---|---|---|---|---|
| FR-10 | 1 | P0 | In-app web login: a `WKWebView` with that account's data store opens `https://muse.ai/`. The user logs in through the official flow (including 2FA). | Success detection: a non-empty, unexpired `hatch_sess` cookie appears in that account's `WKHTTPCookieStore`. State becomes `online`. |
| FR-11 | 1 | P0 | Navigation in the login web view is limited to muse.ai, meta.com, facebook.com, instagram.com and the login-provider domains the official flow needs. Other links open in Safari. | Test: external links do not load inside the web view. |
| FR-12 | 1 | P1 | Paste cookies. Accept the three formats Muara and muse-cli accept: an `a=b; c=d` line, a JSON object, a Netscape jar. A non-empty `hatch_sess` is required. Limit 64 KB. | Cookies are injected into the account's data store (domain `.muse.ai`, `Secure`), then the session check runs. Cookie values are never logged. |
| FR-13 | 1 | P0 | Save `hatch_sess` (and the other muse.ai cookies needed) to the Keychain per account as a backup; the WebKit data store stays the primary source. | After a reinstall without restore nothing remains. After the app is killed and reopened the login is still alive. |
| FR-14 | 3 | P2 | Import accounts from Muara: a passphrase-encrypted export file sent via AirDrop or Files. | Labels, priorities, enabled flags and cookies come across; Muara is unchanged. |

### 7.3 Fast switching

| ID | Phase | Prio | Requirement | Acceptance criteria |
|---|---|---|---|---|
| FR-20 | 1 | P0 | Primary gesture: **long-press the active account's avatar in the header** → switcher sheet (account list: avatar, label, status, badge). Tap to switch. | From any screen, ≤ 2 taps (long-press + tap). |
| FR-21 | 1 | P0 | Secondary gesture: **horizontal swipe on the header** moves to the next/previous account in order. | Light haptic on switch; account page dots. |
| FR-22 | 1 | P0 | Instant switch: the target account's already *warm* web view is shown at once; the session check runs in the background. | < 300 ms for a warm account, measured with signposts. |
| FR-23 | 1 | P0 | Warm policy: at most 3 live web views (active account + 2 most recently used, LRU). Others are created on demand and destroyed when evicted or on a memory warning. | Test with 10 accounts: app memory stays under the §9 budget. |
| FR-24 | 1 | P0 | After a switch: a small toast "Now: *Work*", the header changes colour, haptic. | Visible ≤ 1.5 s, then dismisses itself. |
| FR-25 | 1 | P1 | Account on launch: "last used account" (default) or a specific account. | Configurable in Settings. |
| FR-26 | 3 | P2 | App Intents: "Switch to account {label}" for Siri and Shortcuts; Home/Lock Screen widget shows the active account and the number of pending approvals; Live Activity optional. | The intent respects the Face ID lock: when the app is locked, the active account changes only after authentication succeeds. |

### 7.4 Session isolation

| ID | Phase | Prio | Requirement | Acceptance criteria |
|---|---|---|---|---|
| FR-30 | 1 | P0 | One `WKWebsiteDataStore(forIdentifier: account.id)` per account. Never `.default()` or `.nonPersistent()` for a real account. | Test: logging in on account A does not log in account B; B's `getAllCookies` does not contain A's `hatch_sess`. |
| FR-31 | 1 | P0 | One `WKProcessPool`/configuration per account; `WKWebViewConfiguration` is not shared across accounts. | Code review + isolation test. |
| FR-32 | 1 | P0 | Deleting an account calls `WKWebsiteDataStore.remove(forIdentifier:)`, then removes the Keychain item and the account record. Order: data store, Keychain, record. | After deletion, `WKWebsiteDataStore.allDataStoreIdentifiers` no longer contains that account's UUID. |
| FR-33 | 2 | P0 | The native gateway client uses one `URLSession` per account with an `ephemeral` configuration, cookies injected per request, cache disabled. | No other account's cookies in request headers (tested with a local proxy in demo mode). |

### 7.5 Account status and health

| ID | Phase | Prio | Requirement | Acceptance criteria |
|---|---|---|---|---|
| FR-40 | 1 | P0 | Account states: `new`, `online`, `auth_needed`, `offline`, `cooldown`, `error` (Muara's names). Shown as a coloured badge + short text. | Every state transition is logged in the diagnostics log (without cookie values). |
| FR-41 | 1 | P0 | Session check when: the app comes to the foreground, after a switch, and every 15 minutes while active. Phase 1: read `hatch_sess` (present, non-empty, unexpired) from the data store. Phase 2: a light `GET https://muse.ai/api/session` with the account's cookies. | An expired session is detected within ≤ 1 app launch. |
| FR-42 | 1 | P0 | `auth_needed` account: tap the badge → re-login screen using the same data store, then back to where the user was. | Re-login does not clear that account's web view history. |
| FR-43 | 1 | P1 | Show the `hatch_sess` cookie's expiry (when it is not a session cookie) in the account detail. | Relative format ("expires in 6 days"). |
| FR-44 | 2 | P1 | Account identity from the gateway (`identity`) and `vm_id` shown in the account detail to tell similarly labelled accounts apart. | `vm_id` partially masked in the UI. |

### 7.6 Conversation and hand-over (Phase 2)

| ID | Phase | Prio | Requirement | Acceptance criteria |
|---|---|---|---|---|
| FR-50 | 2 | P0 | Native chat UI per account: session list (`sessions.list`), history (`chat.history`), send (`chat.stream`), streaming drafts, final messages, `idle`. | Basic feature parity with the muse-cli bridge: `connect`, `new_chat`, `open`, `send`. |
| FR-51 | 2 | P0 | **Hand-over on switch** mid-chat. Before the first message to the new account, the app composes context with Muara's structure (`handoff()`): a header "[Context from MusePool: …]", `User:` and `Muse (Account A):` lines, each message cut to 1,500 characters, 6,000 characters in total, the newest kept. The wording is English; Muara's is Indonesian. | The new account answers from the context; a note line "Redirected from Account A" is stored in the local thread. |
| FR-52 | 2 | P0 | Mapping local thread ↔ `session_id` per account (`muse_threads` in Muara: `chat_id, account_id, session_id, synced_msg_id`). | Switching back and forth A→B→A does not resend context A has already seen. |
| FR-53 | 2 | P1 | Approvals: read `egress.approvals` from every online account, show one combined list with account labels, decide through `egress.approval.decide`. Pending count badge on the avatar. | The decision reaches the right account; the list refreshes. |
| FR-54 | 2 | P2 | Updates while active: gateway event subscription per online account; in the background, `BGAppRefreshTask` calls `chat.unread_count` per account for badges. No push server of our own. | Unread badge per account in the switcher. |

### 7.7 Merge mode and failover (Phase 3)

| ID | Phase | Prio | Requirement | Acceptance criteria |
|---|---|---|---|---|
| FR-60 | 3 | P0 | Settings `mode` (`switch` default, `merge`) and `strategy` (`priority` default, `round_robin`), same names and values as Muara. | Persisted in Settings; visible in the header when Merge is on ("Merge · priority"). |
| FR-61 | 3 | P0 | Candidate order: only `enabled` accounts with `cooldown_until <= now`; `priority` → sort by priority then `last_used`; `round_robin` → rotate. | Pure function with unit checks; same as Muara's `order()`. |
| FR-62 | 3 | P0 | Failover only when the failure happened **before** the message was sent. After a send, never switch (avoids double agent actions). | Demo test: first account fails with `auth` → the message goes through the second account, note "Redirected from Account A: login expired". |
| FR-63 | 3 | P0 | Cooldowns: `auth` 600 s (state `auth_needed`), 429 → 120 s, 5xx → 30 s, timeout/closed/internal → 30 s, otherwise 0. `errors` and `last_error` updated. | Same as Muara's rules; visible in the account detail. |

### 7.8 Security, settings and diagnostics

| ID | Phase | Prio | Requirement | Acceptance criteria |
|---|---|---|---|---|
| FR-70 | 1 | P1 | App lock with Face ID/passcode (`LocalAuthentication`): on launch and after > N minutes in the background (0, 1, 5, 15; default 1). | Content is covered by a blurred overlay while the app is in the App Switcher. |
| FR-71 | 1 | P0 | Demo mode: fake offline accounts with a local web page and (Phase 2) a fake backend that mimics `thinking`, `draft`, `message`, `idle` and scripted failures (`auth`, 429, 5xx). | The whole switch, hand-over and failover flow can be tested without a real account. |
| FR-72 | 1 | P1 | Local diagnostics log (OSLog, one category per module). Cookie values, tokens and message text are never logged. A "Copy diagnostics" button copies a redacted summary. | A grep audit of the log finds no `hatch_sess=` or token. |
| FR-73 | 1 | P1 | Settings: account on launch, warm limit, auto-lock, switch confirmation in chat (Phase 2), mode/strategy (Phase 3). | All persisted in `PoolSettings`. |

---

## 8. User flows

Navigation structure: tab bar **Chat · Accounts · Settings**. The header of every tab holds the coloured avatar +
label of the active account; the avatar is the switcher trigger.

### 8.1 First launch

1. Welcome screen: "Add a muse.ai account" or "Try demo mode".
2. Add account → enter label and colour → **Log in** opens an isolated web view at `https://muse.ai/`.
3. The user logs in through the official flow. When `hatch_sess` is detected the web view closes itself, state `online`.
4. The Chat tab opens with that account active. One-time tip: "Long-press the avatar to switch accounts."

### 8.2 Switching accounts (primary gesture)

1. Long-press the avatar in the header (≥ 0.4 s) → haptic → the switcher sheet rises from the bottom.
2. Sheet: accounts in order; each row: avatar, label, status badge, unread (Phase 2). The active account has a
   checkmark. Last rows: "Add account…" and "Manage accounts".
3. Tap the target account → the sheet drops, the header changes colour with a 200 ms animation, the target
   account's content appears, toast "Now: *Work*".
4. In the background: session check of the target account. If `auth_needed`, a banner "*Work*'s session expired.
   Log in again" appears above the content without blocking it.

### 8.3 Expired session

1. The account badge turns red "Login needed" in the header and the switcher.
2. Tap the badge or banner → login web view with the same account data store.
3. After the new `hatch_sess` is detected → back to the previous screen, state `online`, toast "*Work* login refreshed".

### 8.4 Deleting an account

1. Accounts tab → swipe left on the account → Delete, or account detail → Delete account.
2. Dialog: "Delete account *Work*? This account's login, cookies and local data are removed from this device. The
   muse.ai account itself is unchanged." The destructive button reads "Delete *Work*".
3. If the deleted account was active, the app switches to the next account in order; if none is left, to the welcome screen.

### 8.5 Switching mid-conversation with hand-over (Phase 2)

1. The user is chatting on account A, long-presses the avatar, taps account B.
2. If "confirm before handing over context" is on: a small sheet "Continue this conversation on *B*? B will receive
   a summary of the conversation it has not seen." Buttons: Send with context · Cancel.
3. "Send with context": same local thread, active account B. The next message goes to B with the hand-over context.
   A note line "Redirected from Account A" appears in the thread.

### 8.6 Text wireframe (switcher sheet)

```
┌──────────────────────────────────────┐
│  Switch account                      │
│                                      │
│  ● Personal          online       ✓  │
│  ● Work              login needed    │
│  ● Trial             cooldown 1m     │
│  ● Editorial team    online  (2)     │
│                                      │
│  + Add account…                      │
│  ⚙ Manage accounts                   │
└──────────────────────────────────────┘
```

---

## 9. Non-functional requirements

| Area | Requirement |
|---|---|
| Target OS | Minimum iOS/iPadOS 17.0. The development Mac (MacBook Pro 2017, macOS 13.7) runs at most Xcode 15.2 with the iOS 17.2 SDK, so iOS 18 cannot be the minimum. Universal app (iPhone and iPad), all orientations on iPad, portrait and landscape on iPhone. |
| Reference devices | Memory budget sized for a 6 GB iPhone (iPhone 15 class, A16): with 3 warm web views ≤ 350 MB; with none ≤ 80 MB. On devices with 4 GB (iPhone 11–13 class) the default warm limit is lowered to 2 and the LRU evicts earlier; on iPad the iPhone layout is used in a resizable window. Figures to be verified in spike S3 on at least one 4 GB and one 6 GB device. |
| Performance | Cold launch to an interactive screen < 1.5 s. Warm switch < 300 ms, cold < 2 s. Animations at the display's native rate (60 Hz, or 120 Hz on ProMotion devices). |
| Battery | Phase 1 has no background connections. Phase 2: event subscription only for the active account in the foreground; other accounts use light polling. |
| Reliability | Crash-free ≥ 99.5 %. Memory warning → destroy inactive web views, never delete data. |
| Offline | Show the last status and a "No connection" message. Switching still works (content from the web view cache). |
| Accessibility | Dynamic Type up to the accessibility sizes, VoiceOver for the switcher ("Account Work, login needed, double-tap to switch"), badge contrast ≥ 4.5:1, never colour alone (status text is always present). |
| Localization | English. Strings are plain literals in v1; a String Catalog can be introduced when a second language is wanted. |
| Privacy | No tracking, no third-party SDKs, data never leaves the device except to muse.ai. |
| Code | Swift 5.9 (Xcode 15.2), SwiftUI, no third-party dependencies in any phase (CryptoKit and CommonCrypto for crypto, a hand-written protobuf wire codec). Core logic in the `MusePoolCore` package with automated checks (`scripts/check-core.sh`) that run without Xcode; UI tests for the switch and delete flows follow once Xcode is available. |

---

## 10. Technical architecture

### 10.1 Architecture options

| Option | How it works | Pros | Cons | Decision |
|---|---|---|---|---|
| **C. Native shell + isolated web view per account** | Each account = a `WKWebView` with `WKWebsiteDataStore(forIdentifier:)` loading the official muse.ai web app. Switcher, status and security are native. | Zero dependence on the unofficial protocol; the official login including 2FA works as is; real WebKit, so no TLS fingerprint issue; quick to build. | No transcript hand-over or Merge; chat content UX is the web; limited control over events. | **Phase 1 (MVP)** |
| **A. Native gateway client (muse-cli port)** | Swift implements the HTTPS auth chain, the WebSocket to the VM gateway, Noise-XX, protobuf and muse-cli's route table. | Native chat UI, hand-over, Merge/failover, combined approvals, unread badges. Full parity with Muara. | Protocol derived from the muse.ai web bundle (unofficial, may change); muse-cli impersonates Chrome TLS, so `URLSession` may be rejected; Noise + protobuf take effort. | **Phase 2**, after spike S1 passes |
| **B. Thin client to Muara** | The iPhone calls Muara's HTTP API + SSE (`/api/muse`, `/api/chats/...`) on a Mac/home server. The pool is managed by Muara. | All pool logic exists already; iOS is UI only. | Needs Muara running and reachable from outside (Tailscale/VPN); Muara currently listens on `127.0.0.1` only; not a "standalone app". | **Optional P2** ("remote Muara"), see §14 |

### 10.2 Technology stack

- **Language and UI:** Swift 5.9 (Xcode 15.2 limit on the development Mac), SwiftUI, Observation (`@Observable`), `NavigationStack`, `TabView`. Move to Swift 6 when the toolchain allows.
- **Persistence:** JSON files (`pool.json` for `Account` and `PoolSettings`, `threads.json` for threads; Codable, atomic writes + file protection). Enough for ≤ 10 accounts, testable on macOS without Xcode, no SwiftData dependency. Keychain Services for secrets.
- **Web:** WebKit (`WKWebView`, `WKWebsiteDataStore(forIdentifier:)`, `WKHTTPCookieStore`, `WKNavigationDelegate`).
- **Security:** LocalAuthentication (Face ID), CryptoKit (Curve25519, AES-GCM, SHA-256/HMAC for Noise; AES-GCM for the export bundle), CommonCrypto (PBKDF2).
- **Networking (Phase 2):** `URLSession` per account, `URLSessionWebSocketTask`, a hand-written protobuf wire codec (no swift-protobuf dependency).
- **System:** BackgroundTasks (`BGAppRefreshTask`, planned), App Intents, WidgetKit, OSLog + signposts.
- **Testing:** assertion-based `CoreCheck` executable (runs with Command Line Tools only), demo mode offline, Python interop checks against muse-cli's own libraries.

### 10.3 Modules

| Module | Responsibility | Phase |
|---|---|---|
| `MusePool` (app target) | Entry point, tabs, header, switcher, settings, Face ID lock, `AppModel`, `ChatModel`, URLSession adapters. | 1–3 |
| `MusePoolCore` (package) | Account model, `PoolStore`, cookie parser, session check, redaction, diagnostics; Noise, protobuf wire codec, envelopes, routes, auth, gateway session and client; chat/approval models, hand-over, router + cooldowns, thread store, turn engine; export bundle; widget snapshot. All mutations of the pool go through `PoolStore`. | 1–3 |
| `MusePool/Web` | `WKWebView` factory per account, cookie observer, `hatch_sess` detection, navigation allowlist, cookie injection for paste, data store removal. | 1 |
| `MusePool/Security` | Keychain wrapper per account (`service = "id.musepool.cookie"`, `account = <UUID>`), `kSecAttrAccessibleWhenUnlockedThisDeviceOnly`, no iCloud sync; Face ID. | 1 |
| `DemoBackend` (in core) | Offline fake Muse for demo accounts and checks. | 1–2 |
| `MusePool/Intents`, `MusePoolWidget` | App Intents and the widget extension. | 3 |

### 10.4 Data model

Field names follow Muara's `muse_accounts`, `muse_threads` and `settings` tables so import/export stays straight.
Implementation: Codable `struct`s in `MusePoolCore`, stored as `PoolSnapshot {version, accounts, settings}` in
`pool.json`; tolerant decoding (missing fields take defaults).

```swift
struct Account: Codable, Identifiable {
    var id: UUID
    var label: String
    var colorIndex: Int            // 0...7
    var order: Int
    var enabled: Bool              // shown in the switcher
    var priority: Int
    var source: AccountSource      // web | paste | demo | muara
    var demo: Bool
    var state: AccountState        // new | online | auth_needed | offline | cooldown | error
    var lastError: String
    var cooldownUntil: Date?
    var turns: Int
    var errors: Int
    var lastUsedAt: Date?
    var createdAt: Date
    var sessionExpiresAt: Date?    // from the hatch_sess cookie
    var vmId: String               // Phase 2
}

struct PoolSettings: Codable {
    var mode: PoolMode = .switchMode      // "switch" | "merge"
    var strategy: PoolStrategy = .priority // "priority" | "round_robin"
    var activeAccountId: UUID?
    var openWithAccountId: UUID?          // nil = last used account
    var warmLimit: Int = 3                // 1...3
    var appLockEnabled: Bool = false
    var autoLockMinutes: Int = 1          // 0, 1, 5, 15
    var confirmSwitchInChat: Bool = true  // Phase 2
    var nativeChat: Bool = false          // Phase 2 feature flag
    var confirmHandoff: Bool = true       // Phase 2
    var nodeId: String                    // muse-cli node_id, random, generated once
}

struct PoolThread: Codable, Identifiable {  // threads.json, Phase 2
    var id: UUID
    var title: String
    var sessions: [UUID: String]          // muse.ai session_id per account
    var synced: [UUID: Int]               // transcript index each account has seen
    var messages: [ChatMessage]
    var lastAccountId: UUID?
}
```

Secrets are **not** in `pool.json`. The Keychain holds the cookie string per account; access and gateway tokens
(Phase 2) live in memory only with a 15-minute lifetime, following muse-cli.

### 10.5 Session isolation

1. `WKWebsiteDataStore(forIdentifier: account.id)` for every real account; `.nonPersistent()` only for demo accounts.
2. `WKWebViewConfiguration` is created per account and never cached across accounts; `websiteDataStore` is set
   before the web view is created.
3. Login detection: `WKHTTPCookieStoreObserver.cookiesDidChange` → `getAllCookies` → look for `hatch_sess` on the
   `muse.ai`/`.muse.ai` domain with a non-empty value and an `expiresDate` in the future (or nil for a session cookie).
4. Paste cookies: parse (three formats) → `HTTPCookie(properties:)` with `.domain = ".muse.ai"`, `.path = "/"`,
   `.secure = true` → `setCookie` into the account's data store → session check.
5. Delete account: `WKWebsiteDataStore.remove(forIdentifier:)` → delete the Keychain item → close the gateway
   client → delete the account record and its thread mappings.
6. Phase 2: `URLSessionConfiguration.ephemeral` per client, cookies disabled in URLSession, the `Cookie` header set
   manually per request from the Keychain.

### 10.6 Switch mechanism

- `PoolStore` holds `activeAccountId`; `AppModel` (`@Observable`) publishes it to the UI.
- Native parts (header, tabs) change through state; the web part through `WebViewCache`, which keeps
  `[UUID: WKWebView]` with LRU and `warmLimit`. Switching to a warm account = changing the visible subview (no
  load). Switching to a cold account = create the web view, show a skeleton ≤ 2 s, load `https://muse.ai/`.
- After a switch: `lastUsedAt` updated, a session check scheduled in the background, signposts `switch.begin/end`.
- Memory warning: destroy inactive web views starting with the least recently used. Data stores are never touched.

### 10.7 muse.ai protocol (Phase 2, from muse-cli 0.3.33)

The connection chain muse-cli uses, replicated by the native client:

| Step | Call | Notes |
|---|---|---|
| 1 | `POST https://muse.ai/api/auth/check` with the `Cookie` header | → `access_token`. Other headers muse-cli sends: `Origin: https://muse.ai`, `Referer: https://muse.ai/`, `Accept: application/json`. |
| 2 | `GET https://muse.ai/api/session` | → `vm_id`. No `vm_id` means the VM is unavailable (not an auth problem); retry or wake. |
| 3 | `POST https://muse.ai/api/hatch/token` with `Authorization: Bearer <access_token>`, body `{"vmAddress": "wss://<vm_id>.metaaivm.com/", "vmName": "<vm_id>"}` | → gateway `token`. |
| 4 | WebSocket `wss://hatch.metaaivm.com/v1/noise?vm_id=<vm_id>&auth_token=<token>&app_id=hatch-web` | If the upgrade fails with 502/503/504: `POST https://muse.ai/api/hatch/vm/wake` body `{"vm_id", "retry_count"}`, then retry after 2 s and 3 s, 20 s total. |
| 5 | `Noise_XX_25519_AESGCM_SHA256` handshake as initiator, random static key per connection | With CryptoKit: `Curve25519.KeyAgreement`, `AES.GCM`, `SHA256`, HMAC for Noise's HKDF. Three handshake messages (send empty, receive, send empty). |
| 6 | Framing: `NoiseTransportFrame{chunk_id, chunk_index, total_chunks, payload}` wraps `ServiceRequest{service, payload}`; payload = `ServiceFrame`/`ApplicationRequest` | Protobuf schemas are in muse-cli's `desc0.bin` and `desc1.bin`; implemented as a hand-written wire codec (`ProtoWire.swift`, `HatchEnvelope.swift`) and cross-checked against the descriptors in CoreCheck. `service` ids: daemon 0, sentinel 1, vault 2, authd 3, ssh_access 4, yolk 5. |
| 7 | Route table `routes.json` (method → `http`, `path`, `service`, `channel`, `maxResponseBytes`) | Copied as a bundled resource; version noted. Methods used: `identity`, `sessions.list`, `session.start`, `session.rename`, `chat.history`, `chat.stream`, `chat.unread_count`, `egress.approvals`, `egress.approval.decide`. |
| 8 | Access and gateway tokens cached 15 minutes; refetched when refused | Same as muse-cli's `tokens.json`, but in memory only. |

**The risk that decides feasibility:** muse-cli uses `curl_cffi` with `impersonate="chrome"` and a Chrome
User-Agent, which suggests the gateway or Meta's edge may check TLS fingerprints. Spike S1 tests whether
`URLSession` from an iPhone is accepted at steps 1–4. If not, mitigations in order: (a) run steps 1–3 via
`callAsyncJavaScript` inside the account's web view (fetch from the logged-in muse.ai page context) and keep only
the WebSocket native; (b) postpone all of Phase 2 and let Phase 1 remain the product.

### 10.8 Turn engine, hand-over and failover (Phases 2–3)

Following Muara's `muse_chat.rs`:

1. For each candidate account per `order()`: status "connecting to *A*…"; `connect` if not online; keep `vmId`, `identity`.
2. Find the thread's session for this account. None → `session.start` titled "MusePool · <title>" and `synced = 0`.
   Exists → verify with `chat.history`; `not_found` → create a new one.
3. `prior` = local thread messages after this account's `synced` index, roles `user`/`assistant`, excluding this
   account's own replies. Send `Handoff.compose(prior, text)`.
4. Read the history baseline **before** `send`. Failure before the send → failover (Phase 3) with the §7.7 cooldowns.
   Once sent → never fail over; poll `chat.history` until the reply settles (first reply within 5 minutes, then
   10 s of quiet): drafts stream, final messages are stored as `assistant {text, account}`.
5. Afterwards: `synced` = transcript length, `turns + 1`, `lastUsedAt`.

### 10.9 Demo mode and testing

- `DemoBackend` provides offline demo accounts (a local HTML page in web chat; an echo backend in native chat) and
  scripted failures for checks (`failNext("connect", .auth)` and so on), like muse-cli's `--demo` and Muara's demo accounts.
- Required test scenarios: isolation (login on A does not affect B), warm/cold switch, clean delete, expired
  session → re-login, hand-over A→B→A, failover A fails → B, no failover after send, memory warning.
- No check touches a real muse.ai account.

---

## 11. Security and privacy

| Threat | Mitigation |
|---|---|
| Lost or borrowed device | Face ID/passcode lock (FR-70), blurred overlay in the App Switcher, Keychain `WhenUnlockedThisDeviceOnly`. |
| Cookies leaking to logs, crash reports or the clipboard | Absolute ban on logging cookie/token values (FR-72); paste reads the clipboard once and does not keep it; grep audit in the checks. |
| Cookies in iCloud or computer backups | Keychain items `ThisDeviceOnly`; the WebKit data store stays in the app sandbox (standard iOS backup). Export is manual and encrypted only (Phase 3). |
| Malicious pages inside the web view | Navigation allowlist (FR-11); external links to Safari; no `WKScriptMessageHandler` that takes commands from pages. |
| Accounts mixing | One data store, one configuration, one gateway client, one Keychain item per account; automated isolation checks. |
| Unofficial protocol abused or changed | The native client sits behind a feature flag (`nativeChat`) that can be turned off in Settings; Phase 1 works without it. |
| Double agent actions on failover | No failover after the message is sent (FR-62), exactly Muara's rule. |
| User data to third parties | No analytics or third-party crash SDKs; only Apple's MetricKit. Traffic only to `muse.ai`, `*.metaaivm.com` and the official login domains. |

---

## 12. Risks and mitigations

| ID | Risk | Impact | Likelihood | Mitigation |
|---|---|---|---|---|
| R1 | The gateway rejects `URLSession` because the TLS fingerprint is not Chrome's (muse-cli impersonates Chrome). | Phase 2 does not work | Medium | Spike S1 before committing to Phase 2; auth fallback through the web view context (§10.7); Phase 1 unaffected. |
| R2 | The muse.ai protocol changes (derived from the web bundle, not a public API). | Native chat breaks | Medium–high | Pin to a muse-cli version, route table as an updatable resource, kill switch back to the web view. |
| R3 | The login flow inside `WKWebView` is blocked for some providers (e.g. Google refusing OAuth in embedded web views). | Some accounts cannot log in in-app | Medium | Spike S2 tests Meta/Facebook/Instagram/email logins; cookie paste (FR-12) as the universal path, like Muara. |
| R4 | ~~App Store review (4.2 web wrapper, third-party service dependence).~~ | — | — | Dropped: personal use, sideloaded (§14). |
| R5 | Memory of 3 warm web views exceeds the budget on 4 GB devices. | Termination by jetsam | Medium | Spike S3 measures on 4 GB and 6 GB devices; adaptive `warmLimit` (1–3) from `os_proc_available_memory`; destroy on warnings. |
| R6 | `hatch_sess` lifetime is unknown and may be short. | Frequent re-logins | Medium | Show the expiry (FR-43), re-login without losing data (FR-42), checks on foreground. |
| R7 | Meta's terms regarding multiple accounts or access outside the launch regions. | Accounts restricted by Meta | Out of our control | Non-goals §4: the app creates no accounts and does not disguise the client; the welcome screen states that accounts are the user's responsibility. |
| R8 | Double hand-over or context leaking to the wrong account. | Cross-account privacy | Low | Hand-over confirmation (FR-73), `synced` per account, context cut at 6,000 characters. |

---

## 13. Release plan and milestones

Estimates for one full-time iOS engineer; numbers are estimates, not commitments.

| Phase | Duration | Scope | Exit gate |
|---|---|---|---|
| **0. Spikes** | 1–2 weeks | S1: `URLSession` against auth steps 1–4 from an iPhone. S2: muse.ai login flow in an isolated `WKWebView` (Meta, email, 2FA). S3: memory of 1/2/3 warm web views on 4 GB and 6 GB devices. S4: protobuf codec against `desc0.bin`/`desc1.bin` (done: hand-written codec cross-checked in CoreCheck). | Short report per spike with numbers; Go/No-Go for Phase 2. |
| **1. MVP** | 4–6 weeks | FR-01…06, FR-10…13, FR-20…25, FR-30…32, FR-40…43, FR-70…73. Demo mode. | All Phase 1 P0s pass; automated isolation checks green; 2 weeks of stable personal use. |
| **2. Native chat + hand-over** | 6–8 weeks | Gateway client, FR-33, FR-44, FR-50…54. "Native chat" feature flag off by default, enabled per user. | Hand-over A→B→A passes in demo and with one pair of real accounts; no Phase 1 regression. |
| **3. Merge, widget, import** | 3–4 weeks | FR-60…63, FR-26, FR-14. | Failover scenarios pass; Muara import round trip without losing fields. |

Definition of Done per phase: code reviewed, checks green, no secret values in logs, release notes written, and
this PRD updated when the implementation deviates.

---

## 14. Open questions

- [x] **Distribution:** decided 23 Dec 2026: personal use only, installed from Xcode onto the device (personal Apple ID). Risk R4 (App Store) dropped. See the README for the install path per iOS version.
- [x] **Device scope:** decided 23 Dec 2026: universal app for any iPhone or iPad on iOS 17+, not tied to the iPhone 15. Memory budgets are stated per RAM class (§9).
- [ ] **Go/No-Go Phase 2** awaits spike S1. If rejected, is the web-view auth fallback (§10.7 a) acceptable, or does Phase 1 become the final product?
- [ ] **Hand-over in Phase 1:** is an interim version worth it, injecting context text into the muse.ai web composer via JavaScript, or wait for Phase 2?
- [ ] **"Remote Muara":** is an iOS mode as a Muara client (option B) wanted in addition? It needs Muara to listen beyond `127.0.0.1` and authentication.
- [ ] **Realistic account count** (2–3 or up to 10)? Decides the default `warmLimit` and the sheet design (list vs grid).
- [ ] **Account list sync across devices** via iCloud Keychain: off by default. Option wanted?
- [ ] **Product name:** "MusePool" is the working name in this document.

---

## 15. Appendix

### A. Local references

| Source | Location | Used for |
|---|---|---|
| muse.ai pool contract in Muara | `~/Workdspaces/AI/muara/docs/tasks/KONTRAK.md` | State names, `muse_accounts`/`muse_threads` schema, bridge protocol, security rules |
| Router brief (hand-over, order, cooldown) | `~/Workdspaces/AI/muara/docs/tasks/muse-router.md` | §7.6, §7.7, §10.8 |
| Login brief (cookie paste formats) | `~/Workdspaces/AI/muara/docs/tasks/muse-login.md` | FR-12 |
| muse-cli gateway (auth, WebSocket, Noise, protobuf) | `~/.local/share/uv/tools/muse-cli/lib/python3.11/site-packages/muse_cli/gateway.py` | §10.7 |
| muse-cli bridge (methods, events) | `.../muse_cli/bridge.py` | FR-50, FR-53 |
| Protobuf schemas and route table | `.../muse_cli/desc0.bin`, `desc1.bin`, `routes.json` | §10.7 steps 6–7 |

### B. External sources

- Meta, "Introducing Muse": <https://about.fb.com/news/2026/09/introducing-muse-personal-ai-agent/>
- App Store, "Muse from Meta" (iOS 18+): <https://apps.apple.com/app/6760173601>
- Axios, "Meta debuts Muse": <https://axios.com/2026/09/08/meta-debuts-muse-personal-ai-agent>
- muse-cli (MIT): <https://github.com/nikships/muse-cli>
- Apple, `WKWebsiteDataStore(forIdentifier:)` (iOS 17+): WebKit documentation at developer.apple.com

### C. Glossary

| Term | Meaning |
|---|---|
| Account pool | The set of muse.ai accounts managed by one app. |
| Switch | Mode with one active account; manual switching, with transcript hand-over in Phase 2. |
| Merge | Mode where the account is chosen automatically (priority/round robin) with failover before the message is sent. |
| Hand-over | The part of the transcript the target account has not seen, sent as context with the first message to that account. |
| Cooldown | A pause during which an account is not used after a failure; its length depends on the failure kind. |
| `hatch_sess` | The muse.ai session cookie on which all authentication rests. |
| Warm / cold | An account web view already alive in memory / one that must be created and loaded on demand. |
| Data store | WebKit's `WKWebsiteDataStore`: cookies, cache, storage, one per account. |

---

## 16. Implementation status

| Date | Status |
|---|---|
| 23 Dec 2026 (late) | **Document and app translated to English; device scope generalized** to any iPhone or iPad on iOS 17+ (universal target, orientations per device, memory budget per RAM class). The hand-over text sent to Muse is now English (Muara's is Indonesian; structure and limits are identical). |
| 23 Dec 2026 (evening) | **Phases 2 and 3 written in full.** `MusePoolCore` holds the port of the muse-cli 0.3.33 gateway protocol (Noise_XX_25519_AESGCM_SHA256 via CryptoKit, a hand-written protobuf wire codec for the 9 `hatch.noise`/`ingress_rev_proxy` messages, the `routes.json` route table, the HTTPS token chain, a gateway session with chunk reassembly and stream correlation, a gateway client with 502/503/504 retry + VM wake), chat/approval models, hand-over with Muara's structure, Switch/Merge router + cooldowns, thread store, turn engine with failover only before send, encrypted export bundle (PBKDF2-HMAC-SHA256 310k iterations + AES-GCM), widget snapshot. 241 automated checks pass on macOS, including handshake/transport interop with muse-cli's Python `noise` library (both directions), protobuf interop with the real descriptors, and end to end from the turn engine to a fake VM. App: `ChatModel`, native chat, combined approvals, bundle import, mode/strategy/native-chat settings, App Intents + App Shortcuts, WidgetKit widget (App Group), `musepool://` URL scheme. Mac tool `scripts/export-from-muara.sh` tested with fixtures. **Not yet:** UI compile (no Xcode), connection to the real muse.ai (risk R1 TLS fingerprint still open), FR-54 background unread badge. |
| 23 Dec 2026 | Phase 1 written in full in `~/Workdspaces/AI/muse-ios` (see README). The `MusePoolCore` package passes 78 automated checks on macOS. App code (SwiftUI/WebKit) not compiled because Xcode is not installed on the development Mac; Xcode 15.2 install steps are in the README. Decisions: minimum iOS 17.0, Swift 5.9, JSON persistence. |
