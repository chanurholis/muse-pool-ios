import Foundation
import SQLite3
import MusePoolCore

// Exports Muara's muse.ai accounts (labels, priorities, cookies) into a passphrase-encrypted
// MusePool bundle (.mpx). Runs on the Mac that hosts Muara. Nothing leaves the machine; the
// bundle is written where you say, mode 0600. Cookie values are never printed.
//
//   scripts/export-from-muara.sh --out ~/Desktop/musepool-export.mpx [--muara-dir ~/.muara] [--include-disabled]
//   scripts/export-from-muara.sh --verify ~/Desktop/musepool-export.mpx      (prints labels only)
//
// The passphrase is read from the terminal (or MUSEPOOL_PASSPHRASE for scripted use).

func fail(_ msg: String) -> Never {
    FileHandle.standardError.write(Data((msg + "\n").utf8))
    exit(1)
}

func readPassphrase(prompt: String) -> String {
    if let env = ProcessInfo.processInfo.environment["MUSEPOOL_PASSPHRASE"], !env.isEmpty { return env }
    guard let raw = getpass(prompt) else { fail("no passphrase") }
    return String(cString: raw)
}

var args = Array(CommandLine.arguments.dropFirst())
var out: String? = nil
var muaraDir = NSString(string: "~/.muara").expandingTildeInPath
var includeDisabled = false
var verify: String? = nil
while !args.isEmpty {
    let a = args.removeFirst()
    switch a {
    case "--out": out = args.isEmpty ? nil : NSString(string: args.removeFirst()).expandingTildeInPath
    case "--muara-dir": muaraDir = args.isEmpty ? muaraDir : NSString(string: args.removeFirst()).expandingTildeInPath
    case "--include-disabled": includeDisabled = true
    case "--verify": verify = args.isEmpty ? nil : NSString(string: args.removeFirst()).expandingTildeInPath
    default: fail("unknown argument \(a)")
    }
}

if let path = verify {
    guard let text = try? String(contentsOfFile: path, encoding: .utf8) else { fail("cannot read \(path)") }
    let pass = readPassphrase(prompt: "Bundle passphrase: ")
    do {
        let payload = try ExportBundle.open(try ExportBundle.decodeText(text), passphrase: pass)
        print("bundle ok: \(payload.accounts.count) accounts, created \(payload.createdAt), source \(payload.source)")
        for a in payload.accounts {
            print("  - \(a.label) (priority \(a.priority), \(a.enabled ? "enabled" : "disabled"), cookie header \(a.cookieHeader.count) characters)")
        }
    } catch { fail("verify failed: \(error.localizedDescription)") }
    exit(0)
}

guard let outPath = out else { fail("usage: --out <file.mpx> [--muara-dir DIR] [--include-disabled] | --verify <file.mpx>") }
let dbPath = "\(muaraDir)/app.db"
guard FileManager.default.fileExists(atPath: dbPath) else { fail("Muara database not found at \(dbPath)") }

var db: OpaquePointer? = nil
guard sqlite3_open_v2(dbPath, &db, SQLITE_OPEN_READONLY, nil) == SQLITE_OK else { fail("cannot open \(dbPath)") }
defer { sqlite3_close(db) }
var stmt: OpaquePointer? = nil
let sql = "SELECT id, label, demo, enabled, priority, vm_id FROM muse_accounts ORDER BY priority, created_at"
guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK else { fail("query failed: \(String(cString: sqlite3_errmsg(db)))") }
defer { sqlite3_finalize(stmt) }

var accounts: [ExportAccount] = []
var skipped: [String] = []
while sqlite3_step(stmt) == SQLITE_ROW {
    let id = String(cString: sqlite3_column_text(stmt, 0))
    let label = String(cString: sqlite3_column_text(stmt, 1))
    let demo = sqlite3_column_int(stmt, 2) != 0
    let enabled = sqlite3_column_int(stmt, 3) != 0
    let priority = Int(sqlite3_column_int(stmt, 4))
    let vmId = sqlite3_column_text(stmt, 5).map { String(cString: $0) } ?? ""
    if demo { skipped.append("\(label): demo"); continue }
    if !enabled && !includeDisabled { skipped.append("\(label): disabled (use --include-disabled)"); continue }
    let cookiePath = "\(muaraDir)/muse/\(id)/.config/muse-cli/cookies.txt"
    guard let raw = try? String(contentsOfFile: cookiePath, encoding: .utf8) else { skipped.append("\(label): no cookies.txt"); continue }
    do {
        let records = try CookieParser.parse(raw)
        accounts.append(ExportAccount(label: label, priority: priority, enabled: enabled,
                                      vmId: vmId.isEmpty ? nil : vmId, cookieHeader: CookieParser.headerValue(records)))
    } catch {
        skipped.append("\(label): invalid cookies (\(error.localizedDescription))")
    }
}
guard !accounts.isEmpty else { fail("no exportable account. skipped: \(skipped.joined(separator: "; "))") }

let pass = readPassphrase(prompt: "New passphrase for the bundle (min. 8 characters): ")
if ProcessInfo.processInfo.environment["MUSEPOOL_PASSPHRASE"] == nil {
    let again = readPassphrase(prompt: "Repeat passphrase: ")
    guard again == pass else { fail("passphrases do not match") }
}
do {
    let sealed = try ExportBundle.seal(ExportPayload(accounts: accounts), passphrase: pass)
    let text = ExportBundle.encodeText(sealed) + "\n"
    let url = URL(fileURLWithPath: outPath)
    try Data(text.utf8).write(to: url, options: [.atomic])
    try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: outPath)
    print("wrote \(outPath): \(accounts.count) account\(accounts.count == 1 ? "" : "s") (\(accounts.map { $0.label }.joined(separator: ", ")))")
    for s in skipped { print("  skipped: \(s)") }
    print("Move this file to the device (AirDrop/Files), then MusePool > Settings > Import from Muara.")
} catch { fail("export failed: \(error.localizedDescription)") }
