import Foundation
import MusePoolCore

var passed = 0
var failed = 0

func check(_ condition: @autoclosure () -> Bool, _ message: String, line: Int = #line) {
    if condition() { passed += 1 } else { failed += 1; print("FAIL line \(line): \(message)") }
}

func expectError<E: Error & Equatable>(_ expected: E, _ message: String, line: Int = #line, _ body: () throws -> Void) {
    do {
        try body()
        failed += 1
        print("FAIL line \(line): \(message) — no error thrown")
    } catch let e as E {
        if e == expected { passed += 1 } else { failed += 1; print("FAIL line \(line): \(message) — got \(e)") }
    } catch {
        failed += 1
        print("FAIL line \(line): \(message) — wrong error type \(error)")
    }
}

let now = Date(timeIntervalSince1970: 1_766_500_000) // 2025-12-23-ish fixed clock

// MARK: CookieParser — header form
do {
    let r = try CookieParser.parse("hatch_sess=abc123; datr=zz9")
    check(r.count == 2, "header: two cookies")
    check(r.first?.name == "hatch_sess" && r.first?.value == "abc123", "header: hatch_sess first")
    check(CookieParser.headerValue(r) == "hatch_sess=abc123; datr=zz9", "header: round trip")
    let withPrefix = try CookieParser.parse("Cookie: hatch_sess=abc; x=1")
    check(withPrefix.count == 2 && withPrefix[0].value == "abc", "header: leading Cookie: stripped")
    let multiline = try CookieParser.parse("datr=1\nhatch_sess=v2\n")
    check(multiline.count == 2 && multiline[1].name == "hatch_sess", "header: newline separated")
    let dup = try CookieParser.parse("hatch_sess=old; hatch_sess=new")
    check(dup.count == 1 && dup[0].value == "new", "header: last duplicate wins")
    let eqInValue = try CookieParser.parse("hatch_sess=a=b==; q=1")
    check(eqInValue[0].value == "a=b==", "header: '=' inside value kept")
} catch { failed += 1; print("FAIL header parsing threw \(error)") }

// MARK: CookieParser — JSON forms
do {
    let nested = try CookieParser.parse(#"{"cookies": {"hatch_sess": "abc", "datr": "d"}}"#)
    check(nested.count == 2 && nested.contains { $0.name == "hatch_sess" && $0.value == "abc" }, "json: nested cookies object")
    let flat = try CookieParser.parse(#"{"hatch_sess":"abc","n":42}"#)
    check(flat.count == 2 && flat.contains { $0.name == "n" && $0.value == "42" }, "json: flat object, number value")
} catch { failed += 1; print("FAIL json parsing threw \(error)") }
expectError(CookieParseError.missingRequired("hatch_sess"), "json: without hatch_sess") {
    _ = try CookieParser.parse(#"{"datr":"x"}"#)
}

// MARK: CookieParser — Netscape jar
do {
    let jar = """
    # Netscape HTTP Cookie File
    .muse.ai\tTRUE\t/\tTRUE\t1800000000\tdatr\tDVAL
    #HttpOnly_.muse.ai\tTRUE\t/\tTRUE\t0\thatch_sess\tSESSVAL
    .example.com\tTRUE\t/\tFALSE\t1800000000\tother\tNOPE
    muse.ai\tFALSE\t/api\tTRUE\t1700000000\told\tOLD
    """
    let r = try CookieParser.parse(jar)
    check(r.count == 3, "jar: only muse.ai rows kept (\(r.count))")
    let sess = r.first { $0.name == "hatch_sess" }
    check(sess?.value == "SESSVAL", "jar: hatch_sess value")
    check(sess?.httpOnly == true, "jar: #HttpOnly_ prefix handled")
    check(sess?.expires == nil, "jar: expiry 0 -> session cookie")
    let datr = r.first { $0.name == "datr" }
    check(datr?.expires == Date(timeIntervalSince1970: 1_800_000_000), "jar: expiry parsed")
    check(datr?.secure == true && datr?.domain == ".muse.ai", "jar: secure + domain kept")
    check(r.first { $0.name == "old" }?.path == "/api", "jar: path kept")
} catch { failed += 1; print("FAIL jar parsing threw \(error)") }
expectError(CookieParseError.missingRequired("hatch_sess"), "jar: rows but no muse.ai hatch_sess") {
    _ = try CookieParser.parse(".example.com\tTRUE\t/\tFALSE\t0\ta\tb")
}

// MARK: CookieParser — errors
expectError(CookieParseError.missingRequired("hatch_sess"), "header: hatch_sess empty") {
    _ = try CookieParser.parse("hatch_sess=; datr=1")
}
expectError(CookieParseError.missingRequired("hatch_sess"), "header: hatch_sess absent") {
    _ = try CookieParser.parse("datr=1; foo=bar")
}
expectError(CookieParseError.unrecognized, "garbage text") {
    _ = try CookieParser.parse("just some words without pairs")
}
expectError(CookieParseError.unrecognized, "empty text") {
    _ = try CookieParser.parse("   \n ")
}
let big = String(repeating: "a", count: CookieParser.maxBytes + 1)
expectError(CookieParseError.tooLarge(CookieParser.maxBytes + 1), "too large") {
    _ = try CookieParser.parse(big)
}
check(CookieParser.isMuseDomain(".muse.ai") && CookieParser.isMuseDomain("MUSE.AI") && CookieParser.isMuseDomain("api.muse.ai"), "domain match")
check(!CookieParser.isMuseDomain("notmuse.ai") && !CookieParser.isMuseDomain("muse.ai.evil.com"), "domain non-match")

// MARK: SessionCheck
check(SessionCheck.evaluate(hatchSessValue: nil, expires: nil, now: now).state == .authNeeded, "session: no cookie")
check(SessionCheck.evaluate(hatchSessValue: "  ", expires: nil, now: now).state == .authNeeded, "session: blank cookie")
let expired = SessionCheck.evaluate(hatchSessValue: "v", expires: now.addingTimeInterval(-1), now: now)
check(expired.state == .authNeeded && expired.expiresAt != nil, "session: expired cookie")
let live = SessionCheck.evaluate(hatchSessValue: "v", expires: now.addingTimeInterval(86_400 * 6), now: now)
check(live.state == .online, "session: live cookie")
check(SessionCheck.evaluate(hatchSessValue: "v", expires: nil, now: now) == SessionVerdict(state: .online, expiresAt: nil), "session: session cookie online")
check(SessionCheck.expiryText(now.addingTimeInterval(86_400 * 6), now: now) == "expires in 6 days", "expiry text days")
check(SessionCheck.expiryText(now.addingTimeInterval(-7200), now: now) == "expired 2 hours ago", "expiry text past hours")
check(SessionCheck.expiryText(now.addingTimeInterval(90), now: now) == "expires in 1 minute", "expiry text minutes")
check(SessionCheck.expiryText(nil, now: now).hasPrefix("session cookie"), "expiry text session cookie")

// MARK: Redaction
let red = Redaction.redact("Cookie: hatch_sess=abc123; datr=zz9; plain=ok Authorization: Bearer eyJ.abc.def")
check(!red.contains("abc123") && !red.contains("zz9") && !red.contains("eyJ.abc.def"), "redact header + bearer: \(red)")
check(red.contains("plain=ok"), "redact keeps harmless pairs")
let redJSON = Redaction.redact(#"{"hatch_sess": "S3CR3T", "access_token":"T0K"}"#)
check(!redJSON.contains("S3CR3T") && !redJSON.contains("T0K"), "redact json: \(redJSON)")

// MARK: Account
check(Account(label: "Tim redaksi").initials == "TR", "initials two words")
check(Account(label: "kerja").initials == "K", "initials one word")
check(Account(label: "").initials == "?", "initials empty")
var cool = Account(label: "c", state: .cooldown, cooldownUntil: now.addingTimeInterval(-1))
check(cool.displayState(now: now) == .online && cool.isAvailable(now: now), "expired cooldown reads online")
cool.cooldownUntil = now.addingTimeInterval(60)
check(cool.displayState(now: now) == .cooldown && !cool.isAvailable(now: now), "active cooldown blocks")
cool.enabled = false
cool.cooldownUntil = nil
check(!cool.isAvailable(now: now), "disabled is unavailable")

// MARK: PoolStore basics
let store = PoolStore(fileURL: nil)
check(store.accounts.isEmpty && store.activeAccount == nil, "store: empty")
let a = try! store.add(label: " Pribadi ", now: now)
check(a.label == "Pribadi" && a.order == 0 && a.state == .new, "store: add trims + numbers")
check(store.settings.activeAccountId == a.id, "store: first account becomes active")
let b = try! store.add(label: "Kerja", now: now)
let c = try! store.add(label: "Uji", demo: true, now: now)
check(c.state == .online && c.demo, "store: demo account online")
check(b.colorIndex != a.colorIndex && c.colorIndex != b.colorIndex, "store: distinct colours")
expectError(PoolError.duplicateLabel("kerja"), "store: duplicate label case-insensitive") {
    _ = try store.add(label: "kerja", now: now)
}
expectError(PoolError.emptyLabel, "store: empty label") { _ = try store.add(label: "  ", now: now) }
check(store.account(id: b.id)?.label == "Kerja", "store: lookup")
check(store.modify(id: b.id) { $0.state = .online } && store.account(id: b.id)?.state == .online, "store: modify")
check(!store.modify(id: UUID()) { $0.state = .online }, "store: modify unknown")

// neighbours and switching
check(store.neighbor(of: a.id, direction: 1)?.id == b.id, "neighbor next")
check(store.neighbor(of: a.id, direction: -1)?.id == c.id, "neighbor wraps backwards")
check(store.neighbor(of: c.id, direction: 1)?.id == a.id, "neighbor wraps forwards")
store.modify(id: b.id) { $0.enabled = false }
check(store.neighbor(of: a.id, direction: 1)?.id == c.id, "neighbor skips disabled")
check(store.switchable.count == 2, "switchable excludes disabled")
store.modify(id: b.id) { $0.enabled = true }
store.setActive(b.id, now: now)
check(store.activeAccount?.id == b.id && store.account(id: b.id)?.lastUsedAt == now, "setActive marks lastUsed")

// launch account precedence
check(store.accountOnLaunch()?.id == b.id, "launch: active")
store.settings.openWithAccountId = c.id
check(store.accountOnLaunch()?.id == c.id, "launch: openWith wins")
store.settings.openWithAccountId = nil
store.settings.activeAccountId = nil
check(store.accountOnLaunch()?.id == b.id, "launch: most recently used")
store.setActive(b.id, now: now)

// move
store.move(fromOffsets: IndexSet(integer: 2), toOffset: 0)
check(store.accounts.map(\.label) == ["Uji", "Pribadi", "Kerja"], "move reorders: \(store.accounts.map(\.label))")
check(store.accounts.map(\.order) == [0, 1, 2], "move renumbers")

// remove
store.settings.openWithAccountId = a.id
let after = store.remove(id: b.id) // active, last position
check(after?.id == a.id && store.settings.activeAccountId == a.id, "remove active last -> previous becomes active")
check(store.remove(id: a.id)?.id == c.id, "remove active middle -> the one that took its slot")
check(store.settings.openWithAccountId == nil, "remove clears openWith")
check(store.remove(id: UUID()) == nil, "remove unknown is nil")
check(store.accounts.count == 1 && store.accounts[0].order == 0, "remove renumbers")

// limit
let full = PoolStore(fileURL: nil)
for i in 0..<PoolStore.maxAccounts { _ = try! full.add(label: "A\(i)", now: now) }
expectError(PoolError.limitReached(PoolStore.maxAccounts), "store: limit") { _ = try full.add(label: "extra", now: now) }
check(full.nextColorIndex() == 2, "colour least-used after wrap (10 accounts, 8 colours)")

// MARK: Persistence round trip + tolerant decoding
let tmp = FileManager.default.temporaryDirectory.appendingPathComponent("musepool-check-\(UUID().uuidString)/pool.json")
let disk = PoolStore(fileURL: tmp)
let d1 = try! disk.add(label: "Disk", now: now)
disk.modify(id: d1.id) { $0.sessionExpiresAt = now.addingTimeInterval(3600); $0.state = .online }
disk.settings.warmLimit = 2
try! disk.save()
let reloaded = PoolStore.load(from: tmp)
check(reloaded.accounts.count == 1 && reloaded.accounts[0].label == "Disk", "persist: account survives")
check(reloaded.accounts[0].sessionExpiresAt?.timeIntervalSince1970.rounded() == (now.addingTimeInterval(3600)).timeIntervalSince1970.rounded(), "persist: dates ISO8601")
check(reloaded.settings.warmLimit == 2 && reloaded.settings.activeAccountId == d1.id, "persist: settings")
check(PoolStore.load(from: tmp.appendingPathExtension("missing")).accounts.isEmpty, "persist: missing file -> empty")
try! FileManager.default.removeItem(at: tmp.deletingLastPathComponent())

let legacy = """
{"version":1,"accounts":[{"id":"6BA7B810-9DAD-11D1-80B4-00C04FD430C8","label":"Lama"}],"settings":{"warmLimit":99}}
""".data(using: .utf8)!
let dec = JSONDecoder()
dec.dateDecodingStrategy = .iso8601
let snap = try! dec.decode(PoolSnapshot.self, from: legacy)
check(snap.accounts[0].state == .new && snap.accounts[0].enabled && snap.accounts[0].source == .web, "tolerant: account defaults")
check(snap.settings.warmLimit == 3 && snap.settings.mode == .switchMode, "tolerant: settings clamp + defaults")

// MARK: Diagnostics
let diag = Diagnostics.report(accounts: full.accounts, settings: full.settings, appVersion: "0.1", system: "iOS 17", now: now)
check(diag.contains("accounts=10") && diag.contains("\"A0\""), "diagnostics lists accounts")

runPhase2Checks()

if failed == 0 {
    print("OK: \(passed) checks passed")
} else {
    print("\(failed) FAILED, \(passed) passed")
    exit(1)
}
