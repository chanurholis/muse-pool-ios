#!/bin/sh
# Exercises the Muara export tool against a fixture directory (never the real ~/.muara).
set -e
ROOT=$(cd "$(dirname "$0")/.." && pwd)
FIX="${TMPDIR:-/tmp}/musepool-export-fixture"
rm -rf "$FIX" && mkdir -p "$FIX/muse/acc1/.config/muse-cli" "$FIX/muse/acc2/.config/muse-cli" "$FIX/muse/acc3/.config/muse-cli"
sqlite3 "$FIX/app.db" <<'SQL'
CREATE TABLE muse_accounts(id TEXT PRIMARY KEY, label TEXT NOT NULL, demo INTEGER NOT NULL DEFAULT 0, enabled INTEGER NOT NULL DEFAULT 1,
  priority INTEGER NOT NULL DEFAULT 0, source TEXT NOT NULL DEFAULT '', vm_id TEXT NOT NULL DEFAULT '', created_at INTEGER NOT NULL);
INSERT INTO muse_accounts(id,label,demo,enabled,priority,vm_id,created_at) VALUES('acc1','Primary',0,1,0,'vm-1',1);
INSERT INTO muse_accounts(id,label,demo,enabled,priority,vm_id,created_at) VALUES('acc2','Backup',0,0,1,'',2);
INSERT INTO muse_accounts(id,label,demo,enabled,priority,vm_id,created_at) VALUES('acc3','Broken',0,1,2,'',3);
INSERT INTO muse_accounts(id,label,demo,enabled,priority,vm_id,created_at) VALUES('demo','Demo',1,1,3,'',4);
SQL
printf 'hatch_sess=FIXTURE1; datr=abc\n' > "$FIX/muse/acc1/.config/muse-cli/cookies.txt"
printf '{"cookies":{"hatch_sess":"FIXTURE2"}}\n' > "$FIX/muse/acc2/.config/muse-cli/cookies.txt"
printf 'datr=only\n' > "$FIX/muse/acc3/.config/muse-cli/cookies.txt"
export MUSEPOOL_PASSPHRASE="fixture-passphrase"
"$ROOT/scripts/export-from-muara.sh" --out "$FIX/out.mpx" --muara-dir "$FIX" > "$FIX/log.txt"
cat "$FIX/log.txt"
grep -q "1 account (Primary)" "$FIX/log.txt"
grep -q "Backup: disabled" "$FIX/log.txt"
grep -q "Broken: invalid cookies" "$FIX/log.txt"
grep -q "Demo: demo" "$FIX/log.txt"
! grep -q "FIXTURE" "$FIX/out.mpx"
[ "$(stat -f '%Lp' "$FIX/out.mpx")" = "600" ]
"$ROOT/scripts/export-from-muara.sh" --out "$FIX/out2.mpx" --muara-dir "$FIX" --include-disabled | grep -q "2 accounts (Primary, Backup)"
"$ROOT/scripts/export-from-muara.sh" --verify "$FIX/out2.mpx" | tee "$FIX/verify.txt" | grep -q "bundle ok: 2 accounts"
grep -q "Backup (priority 1, disabled" "$FIX/verify.txt"
! grep -q "FIXTURE" "$FIX/verify.txt"
MUSEPOOL_PASSPHRASE="salah" "$ROOT/scripts/export-from-muara.sh" --verify "$FIX/out2.mpx" 2>&1 | grep -q "verify failed"
echo "OK: export tool checks passed"
