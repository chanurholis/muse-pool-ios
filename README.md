# MusePool iOS

A native iOS app (Swift, SwiftUI) for any iPhone or iPad on iOS 17 or later. It holds several muse.ai accounts
at once and switches between them in one or two taps. The full specification is in [PRD.md](PRD.md). Personal
use: installed straight from Xcode onto the device, not through the App Store.

All three PRD phases are written:

| Phase | Scope | Status |
|---|---|---|
| 1 | Native shell + one isolated muse.ai web session per account, switcher, Keychain, Face ID, demo mode. | Code complete; UI not compiled yet (Xcode is not installed on this Mac). |
| 2 | Native gateway client (port of muse-cli: Noise XX, protobuf, routes), native chat, transcript hand-over when switching accounts, cross-account approvals. | Core logic passes automated checks including interop with muse-cli's Python libraries; UI not compiled; never tested against the real muse.ai. |
| 3 | Merge mode (priority / round robin) with failover and cooldowns, encrypted account export–import from Muara, Shortcuts / App Intents, Home Screen widget. | Core logic and export tool tested; UI, widget and intents not compiled. |

The app, its documentation and the context it sends to Muse are all in English.

## Demo video

[![MusePool demo video](docs/media/musepool-demo-poster.jpg)](docs/media/MusePool-demo-VO-best-quality.mp4)

A 68-second walkthrough on an animated phone with an English voice-over: accounts, the switcher, mid-chat
hand-over, Merge-mode failover, cross-account approvals, the widget and the Face ID lock.
**Watch with narration:** [docs/media/MusePool-demo-VO-best-quality.mp4](docs/media/MusePool-demo-VO-best-quality.mp4)
(best-quality voice-over; GitHub plays it in the file view). The raw Remotion render with the macOS voice is
[docs/media/musepool-demo.mp4](docs/media/musepool-demo.mp4). Silent preview:

![MusePool demo (GIF, no audio)](docs/media/musepool-demo.gif)

The screens are mock-ups rebuilt from the app's real strings and layout, not recordings: the SwiftUI code has
not been compiled yet (see *Not yet verified*). The video source is in [`video/`](video/) (Remotion, React);
`cd video && npm install && npm run vo && npm run render` regenerates it on a Mac (the narration uses the
built-in "Samantha" voice via `say`).

## Repository layout

| Path | Contents |
|---|---|
| `project.yml` | XcodeGen spec (app + widget targets). `xcodegen generate` produces `MusePool.xcodeproj`. |
| `MusePool/App` | `AppModel` (accounts, switching, sessions, lock), `ChatModel` (threads, turns, approvals), URLSession adapters for the gateway, theme, logger. |
| `MusePool/UI` | SwiftUI: header + switcher, Chat tab (web or native), Accounts, Settings, login, cookie paste, approvals, bundle import. |
| `MusePool/Web` | `WKWebsiteDataStore(forIdentifier:)` per account, LRU web views, navigation allowlist, cookie reader. |
| `MusePool/Security` | Per-account Keychain items, Face ID. |
| `MusePool/Intents` | App Intents "Switch MusePool account" and "Next MusePool account", shared store for the widget. |
| `MusePool/Resources` | `demo.html` (offline demo account), `routes.json` (gateway route table from muse-cli, MIT), asset catalog. |
| `MusePoolWidget` | WidgetKit extension: active account + pool status, `musepool://switch/<id>` links. |
| `Packages/MusePoolCore` | Pure logic, no UIKit: account model, JSON store, cookie parser, session check, redaction, **Noise XX**, **protobuf wire codec**, **gateway routes + auth + session**, gateway client, chat/approval models, hand-over, router + cooldowns, thread store, turn engine, export bundle, widget snapshot. |
| `Packages/MusePoolCore/Sources/CoreCheck` | 241 automated checks (no XCTest), including a protocol-complete fake gateway and Python interop. |
| `scripts/check-core.sh` | Builds `MusePoolCore` with `swiftc` and runs CoreCheck. Works without Xcode. |
| `scripts/interop/` | `noise_peer.py` and `proto_check.py`: used by CoreCheck to compare the Swift implementation with muse-cli's real `noise` library and protobuf descriptors. |
| `scripts/export-from-muara.sh` | Mac tool: exports Muara accounts into an encrypted `.mpx` bundle for import on the device. `scripts/check-export.sh` tests it with fixtures. |
| `video/` | Remotion source of the demo video: CSS-3D phone, mock screens, scene timing driven by the narration. Outputs live in `docs/media/`. |
| `docs/media/` | Demo video: `MusePool-demo-VO-best-quality.mp4` (final, best-quality voice-over), `musepool-demo.mp4` (raw Remotion render, macOS voice), `musepool-demo.gif` (silent preview), poster. |
| `CONTRIBUTING.md` | How to work on the code: setup, checks, conventions, security rules. |

## Prerequisites on this Mac

Development Mac: MacBook Pro 2017, macOS 13.7. That is the highest macOS this hardware runs, so the highest
Xcode that installs is **Xcode 15.2** (iOS 17.2 SDK, Swift 5.9). The app therefore targets iOS 17.0 and Swift 5.9.

1. **Install Xcode 15.2.** Not from the App Store (that version needs macOS 14). Download `Xcode_15.2.xip` from
   <https://developer.apple.com/download/all/?q=Xcode%2015.2> (Apple ID login), expand the xip, move
   `Xcode.app` to `/Applications`, then:
   ```sh
   sudo xcode-select -s /Applications/Xcode.app
   sudo xcodebuild -license accept
   xcodebuild -runFirstLaunch
   ```
   Needs about 3.5 GB for the xip plus 12 GB for Xcode. The disk currently has about 16 GB free: free up space
   first (delete the xip after expanding).
2. **XcodeGen** is installed at `~/.local/bin/xcodegen` (version 2.42.0, the last binary that runs on macOS 13).

## Building and installing on an iPhone or iPad

```sh
cd ~/Workdspaces/AI/muse-ios
xcodegen generate          # repeat whenever source files are added or removed
open MusePool.xcodeproj
```

In Xcode:

1. Targets **MusePool** and **MusePoolWidget** → **Signing & Capabilities** → choose a **Team** (a free personal
   Apple ID is enough; Xcode creates a "Personal Team"). If the bundle id `id.musepool.app` collides, change it in
   `project.yml` and regenerate. Both targets use the App Group `group.id.musepool`; if the Personal Team refuses
   App Groups, remove the `MusePoolWidget` dependency and target from `project.yml` (the app works without the widget).
2. Connect the iPhone or iPad over USB, unlock it, tap **Trust**. On the device: Settings → Privacy & Security →
   **Developer Mode** → on (the device restarts).
3. Select the device as destination and press **Run**. First time: Settings → General → VPN & Device Management →
   trust the developer certificate.

Free certificate note: the app must be reinstalled from Xcode every 7 days. With a paid Apple Developer Program
membership it lasts one year.

The first compile will likely surface small errors in the UI code, which has never been compiled; the logic in
`MusePoolCore` has been compiled and tested on macOS.

### The device's iOS version decides the install path

Check Settings → General → About → **iOS Version** (or **iPadOS Version**) on the device. Any iPhone or iPad that
runs iOS 17 or later is supported; the app is universal (`TARGETED_DEVICE_FAMILY = 1,2`) and uses the iPhone
layout in a resizable window on iPad.

| iOS / iPadOS on the device | With Xcode 15.2 | Path |
|---|---|---|
| 17.x | Supported directly. | Run from Xcode as above. |
| 18.x or 26.x | Xcode 15.2 cannot debug/run on the device (needs iOS 18+ DeviceSupport). Building still works. | (a) Archive → Export (Development) → install the IPA with **Sideloadly** or **AltStore** (both run on macOS 13 with a free Apple ID); or (b) copy the matching iOS DeviceSupport folder from Xcode 16/26 into `Xcode.app/Contents/Developer/Platforms/iPhoneOS.platform/DeviceSupport/` (unofficial, usually works). |

Device build from the terminal (unsigned, to check that it compiles):

```sh
xcodebuild -project MusePool.xcodeproj -scheme MusePool -sdk iphoneos -configuration Debug \
  CODE_SIGNING_ALLOWED=NO build
```

## Checking the core logic without Xcode

```sh
scripts/check-core.sh      # must end with: OK: 241 checks passed
scripts/check-export.sh    # Muara export tool against fixtures; must end with: OK: export tool checks passed
```

`check-core.sh` compiles `Packages/MusePoolCore` with the Command Line Tools `swiftc` and runs:

- Phase 1: cookie parser (3 formats), store, account ordering, session check, redaction, tolerant decoding.
- Phase 2: Noise XX handshake and AES-GCM transport (self-test plus **interop with muse-cli's Python `noise`
  library**, both directions), protobuf codec (interop with the real `desc0.bin`/`desc1.bin` descriptors, including
  3-chunk reassembly), route path/query building, the HTTPS token chain with a fake transport, the gateway session
  (stream correlation, split bodies, 404, timeout, concurrent calls), the gateway client (503 retry + VM wake,
  403 → auth, identity, sessions, history, send, approvals, decide), message/session/approval parsing.
- Phase 3: hand-over (Muara format, 1,500/6,000 character limits), Switch/Merge router (priority, round robin,
  cooldown), cooldown table, thread store, turn engine (A→B→A, failover before send, no failover after send, auth
  failure, missing remote session recreated), end to end from the turn engine to a fake VM over Noise + protobuf,
  export bundle (PBKDF2 + AES-GCM), widget snapshot and deep links.

The Python interop checks are skipped (printing `skip:`) when `~/.local/share/uv/tools/muse-cli` is absent; set
`MUSEPOOL_PYTHON` and `MUSE_CLI_PKG` for another location. No check ever contacts muse.ai.

## Quick usage

- **Add an account:** Accounts tab → **+** → label and colour → **Continue to muse.ai login** → log in as usual.
  The login screen closes itself once the `hatch_sess` cookie appears. Alternative: **Paste cookies** (`a=b; c=d`,
  JSON, or a Netscape jar from `muse-cli auth export` / Muara).
- **Switch account:** long-press the avatar in the header, swipe the header left/right, or tap the arrow icon.
  From outside the app: the Home Screen widget (tap = next account, an avatar = that account), the Shortcut
  "Switch MusePool account", or `musepool://switch/<uuid>`.
- **Web chat (default):** the Chat tab shows the real muse.ai web app of the active account.
- **Native chat:** Settings → **Native chat**. The Chat tab becomes the pool's own thread list. Messages are
  answered by the active account (Switch mode). If the thread was last answered by another account, the app asks
  first and then sends a short transcript as context to the new account (hand-over), keeping one muse.ai
  `session_id` per account.
- **Merge mode:** Settings → Mode **Merge** + strategy. Each message goes to the first available account; a failure
  before the message is sent (expired login, 429, 5xx, timeout) puts that account into cooldown and moves the
  message to the next account with a "Redirected from …" note. After a send, nothing is ever redirected.
  Priorities are set in the account detail screen.
- **Approvals:** sentinel approvals from every online account in one screen, labelled per account.
- **Import from Muara:** on the Mac run `scripts/export-from-muara.sh --out ~/Desktop/musepool-export.mpx`
  (reads `~/.muara`, asks for a passphrase, writes an encrypted file with mode 0600), move the file to the device,
  then Settings → **Import from Muara…** → choose file / paste → passphrase → pick accounts. Cookies go into this
  device's Keychain only.
- **Expired session:** red "Login needed" badge + banner above the chat → **Log in again** for that account only.
- **Delete an account:** swipe left in the account list → Delete → named confirmation. The WebKit data store,
  Keychain item, gateway connection and the record are removed from the device; the muse.ai account is untouched.
- **Lock:** Settings → Lock with Face ID.
- **Demo:** welcome screen → **Try demo mode**; demo accounts also work in native chat (offline echo replies).

## Not yet verified

- All UI code (SwiftUI, WebKit, WidgetKit, App Intents) has never been compiled: it needs Xcode 15.2.
- The gateway client has never connected to the real muse.ai. The protocol is ported from muse-cli 0.3.33 and
  tested against the same libraries, but two risks remain: muse.ai may reject URLSession's TLS/HTTP fingerprint
  (muse-cli impersonates Chrome), and the unofficial protocol may change at any time. If it fails, web chat keeps
  working.
- The App Group for the widget depends on what the Apple ID team allows.
- FR-54 (unread badge via `BGAppRefreshTask`) is not built; `unreadCount()` exists in the client.

## Contributing

See [CONTRIBUTING.md](CONTRIBUTING.md) for setup, the check scripts, code conventions and the security rules that
apply to anything touching cookies or the gateway.
