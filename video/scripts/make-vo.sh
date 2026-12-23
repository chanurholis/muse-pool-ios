#!/bin/sh
# Synthesizes the English voice-over with the macOS "Samantha" voice (offline), converts each line to AAC,
# measures its length and writes src/vo.json, which the composition uses to time the scenes.
set -eu
cd "$(dirname "$0")/.."
VOICE="${VO_VOICE:-Samantha}"
RATE="${VO_RATE:-168}"
OUT=public/vo
mkdir -p "$OUT"
TMP="$(mktemp -d)"
JSON="src/vo.json"
printf '{\n  "voice": "%s",\n  "scenes": [\n' "$VOICE" > "$JSON"
first=1
# id | minimum scene length in seconds | narration
while IFS='|' read -r id min text; do
  [ -z "$id" ] && continue
  say -v "$VOICE" -r "$RATE" -o "$TMP/$id.aiff" "$text"
  ffmpeg -nostdin -loglevel error -y -i "$TMP/$id.aiff" -ac 1 -ar 48000 -c:a aac -b:a 112k "$OUT/$id.m4a"
  secs="$(ffprobe -v error -show_entries format=duration -of default=noprint_wrappers=1:nokey=1 "$OUT/$id.m4a")"
  [ $first -eq 1 ] || printf ',\n' >> "$JSON"
  first=0
  printf '    {"id": "%s", "file": "vo/%s.m4a", "seconds": %s, "min": %s}' "$id" "$id" "$secs" "$min" >> "$JSON"
  echo "$id: ${secs}s"
done <<'LINES'
intro|7|Meet MusePool: one native app for all of your Muse A I accounts, on iPhone and iPad.
accounts|7.5|Add each account by signing in once. Every account keeps its own cookies, session and history, fully isolated from the others.
switch|7.5|Long-press the avatar to open the switcher, then tap an account. The switch is instant, with no login dance.
handoff|10|Switching in the middle of a conversation? MusePool hands the unseen part of the transcript to the new account, so the reply stays coherent.
merge|9.5|In Merge mode the app picks a healthy account for you. If one fails before the message is sent, it quietly moves on to the next.
approvals|8.5|Pending approvals from every account land in one list, and an expired session is flagged the moment it happens.
widget|8.5|A Home Screen widget, Siri Shortcuts and a Face ID lock round it out.
outro|6.5|MusePool. Open source, written in Swift, built for personal use.
LINES
printf '\n  ]\n}\n' >> "$JSON"
rm -rf "$TMP"
echo "wrote $JSON"
