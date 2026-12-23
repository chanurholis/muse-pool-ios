# Contributing to MusePool iOS

Thanks for helping. This is a small personal-use project, so the process is light, but the security rules below
are strict: the app handles login cookies for real accounts.

## Before you start

- Read [README.md](README.md) for the layout and the Mac/Xcode constraints, and [PRD.md](PRD.md) for the
  requirements (FR-xx ids are referenced in code comments and commit messages).
- The gateway protocol is an unofficial port of [muse-cli](https://github.com/nikships/muse-cli) 0.3.33. When
  muse-cli changes, the reference lives in `gateway.py`, `bridge.py`, `routes.json`, `desc0.bin`, `desc1.bin` of
  that package; `MusePoolCore` mirrors them file by file (see the table below).

| MusePoolCore file | muse-cli counterpart |
|---|---|
| `Noise.swift` | `noise` library usage in `gateway.py` (`Noise_XX_25519_AESGCM_SHA256`) |
| `ProtoWire.swift`, `HatchEnvelope.swift` | `desc0.bin` (`ingress_rev_proxy`), `desc1.bin` (`hatch.noise`) |
| `GatewayRoutes.swift` + `MusePool/Resources/routes.json` | `routes.json`, `Gateway._open` |
| `HatchAuth.swift` | `_hatch_headers`, `fetch_access_token`, `fetch_session_info`, `fetch_hatch_token`, `wake_vm` |
| `GatewaySession.swift` | `Gateway._send_envelope`, `_read_frame`, `_exchange`, `call_json` |
| `MuseGatewayClient.swift` | `cli.connect`, `_open_websocket`, bridge `m_connect/m_sessions/m_open/m_history/m_send/m_new_chat/m_approvals/m_approval_decide` |
| `ChatModels.swift` | bridge `to_message`, `to_session`, `sort_sessions`, `approval_row`, `normalize_approvals`; `cli.is_reply` |
| `Handoff.swift`, `PoolRouter.swift`, `TurnEngine.swift` | Muara `muse_chat.rs` (`handoff`, `order`, cooldown rules, turn flow) |

## Setup

Two levels, depending on what you change:

1. **Core logic only** (`Packages/MusePoolCore`, `scripts/`): Command Line Tools are enough.
   ```sh
   xcode-select --install          # if not present
   scripts/check-core.sh           # OK: 241 checks passed
   scripts/check-export.sh         # OK: export tool checks passed
   ```
   The Python interop checks need muse-cli's environment (`uv tool install muse-cli`), otherwise they print
   `skip:` and the rest still runs.
2. **App, widget, intents** (`MusePool/`, `MusePoolWidget/`): Xcode 15.2 or newer plus XcodeGen.
   ```sh
   xcodegen generate
   xcodebuild -project MusePool.xcodeproj -scheme MusePool -sdk iphoneos -configuration Debug CODE_SIGNING_ALLOWED=NO build
   ```
   `MusePool.xcodeproj` and the generated `Info.plist` files are not committed; `project.yml` is the source of truth.

## Making a change

1. Branch from `main`.
2. For core changes, add or adjust checks in `Packages/MusePoolCore/Sources/CoreCheck/` (`main.swift` for
   Phase 1, `Phase2Checks.swift` for Phases 2–3, fakes in `Fakes.swift`). Checks are plain assertions through
   `check(_:_:)`; there is no XCTest because the development Mac has no Xcode. Every check must be deterministic and
   offline: the fake gateway in `Fakes.swift` speaks the full Noise + protobuf protocol for that purpose.
3. Run `scripts/check-core.sh` (and `scripts/check-export.sh` if you touched the export tool). Both must pass.
4. If you changed `project.yml` or added source files, run `xcodegen generate` and, when Xcode is available, build.
5. Update `PRD.md` §16 (status) when a phase's scope or status changes, and `README.md` when usage changes.
   If a screen or flow shown in the demo video changes, update the matching mock in `video/src/screens/` and
   re-render (`cd video && npm run vo && npm run render && npm run poster && npm run gif`), then copy the
   outputs to `docs/media/`.
6. Open a pull request with a short description of what changed and which FR ids it affects.

## Code conventions

- Swift 5.9, iOS 17.0 minimum. `SWIFT_STRICT_CONCURRENCY = targeted`: actors for shared mutable state
  (`GatewaySession`, `MuseGatewayClient`, `TurnEngine`, `DemoBackend`), `@MainActor @Observable` for UI models.
- `MusePoolCore` must stay free of UIKit/SwiftUI/WebKit so it compiles and runs on macOS with plain `swiftc`.
  Platform-specific behaviour goes behind `#if os(iOS)` (file protection) or into the app target (adapters).
- Dependencies: none. Crypto comes from CryptoKit and CommonCrypto; protobuf is the hand-written wire codec.
  Keep it that way unless a dependency removes a real risk.
- Everything is English: user-facing strings, code, comments, docs and commit messages. The hand-over context
  sent to Muse is English too (Muara's is Indonesian; only the structure and limits are shared).
- The app is universal (iPhone and iPad, iOS 17+). Do not hard-code device-specific sizes or assume a
  particular model; layouts must work in portrait and landscape and in a resizable iPad window.
- Names and values that also exist in Muara keep Muara's spelling: `switch`/`merge`, `priority`/`round_robin`,
  account states `new|online|auth_needed|offline|cooldown|error`, the hand-over structure, the cooldown table.
- Commit messages: imperative summary line, body explaining why. No generated-by or co-author trailers.

## Security rules (non-negotiable)

- **Never log, print, persist in plain text, or send to any service** cookie values, `access_token`,
  `hatch_token`, or message text. Pass anything that might contain them through `Redaction.redact` before it
  reaches a log, a toast or diagnostics. OSLog calls use `privacy: .public` only for ids and states.
- Cookies live in the per-account `WKWebsiteDataStore` and in the Keychain with
  `kSecAttrAccessibleWhenUnlockedThisDeviceOnly`, never synced. JSON files under Application Support use
  `.completeFileProtection`.
- Checks and scripts must never contact muse.ai, read a real browser's cookie database, or read
  `~/.config/muse-cli` / `~/.muara`. Use fixtures (`scripts/check-export.sh` shows the pattern). The only code
  allowed to read `~/.muara` is `scripts/export-from-muara/main.swift`, which the user runs deliberately.
- No fingerprint spoofing or anti-detection work. If muse.ai refuses URLSession, document it and keep the web
  chat path working; do not add Chrome impersonation.
- Failover only before a message is sent (FR-62). A change that could make the agent act twice is a bug.
- Test fixtures must use obviously fake secrets (`hatch_sess=abc`, `FIXTURE1`), and a grep for `hatch_sess=`
  across the repo must only hit tests and docs.

## Reporting problems

Open an issue with: iOS version, Xcode version, whether the account is demo or real (never paste cookies or
tokens), the redacted diagnostics text from Settings → Copy diagnostics, and the steps to reproduce.
