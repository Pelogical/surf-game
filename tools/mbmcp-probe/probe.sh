#!/usr/bin/env bash
# MobileBuildMCP capability probe. Usage: probe.sh UDID OUTDIR (CI, macOS). Never fails the job on a tool error:
# every command and its output goes to OUTDIR/log.md; verdicts come from simctl screenshots, not exit codes.
set -uo pipefail
UDID=$1; OUT=$2; mkdir -p "$OUT/shots"
LOG="$OUT/log.md"; : > "$LOG"
MB=$(command -v mobilebuildmcp || command -v xcodebuildmcp || echo mobilebuildmcp)
BUNDLE=com.pelogical.surfexe
run() { # run LABEL cmd...
  local label=$1; shift
  { echo; echo "### $label"; echo '```'; echo "\$ $*"; } >> "$LOG"
  local t0=$SECONDS; timeout 600 "$@" >> "$LOG" 2>&1; local rc=$?
  { echo "[exit $rc, $((SECONDS-t0)) s]"; echo '```'; } >> "$LOG"; return $rc
}
shot() { xcrun simctl io "$UDID" screenshot "$OUT/shots/$1.png" >/dev/null 2>&1; }
psnr() { # psnr A B -> prints PSNR (inf = identical)
  ffmpeg -loglevel error -i "$OUT/shots/$1.png" -i "$OUT/shots/$2.png" -lavfi psnr -f null - 2>&1 | grep -o 'average:[^ ]*' | head -1
}
verdict() { echo "| $1 | $2 | $3 |" >> "$OUT/verdicts.md"; }
echo "| capability | evidence | verdict |" > "$OUT/verdicts.md"; echo "|---|---|---|" >> "$OUT/verdicts.md"

run version "$MB" --version
run tools "$MB" tools
run help-root "$MB" --help
run help-sim "$MB" simulator --help
run help-ui "$MB" ui-automation --help
for c in screenshot snapshot-ui describe-ui tap swipe gesture type-text long-press button key-press touch; do
  run "help-ui-$c" "$MB" ui-automation "$c" --help
done
for c in build build-and-run install-app launch-app stop-app record-video list boot; do
  run "help-sim-$c" "$MB" simulator "$c" --help
done

# 1. build + install + launch through the tool
shot 00-before-build
if run build-and-run "$MB" simulator build-and-run --scheme SURF.EXE --project-path game/SurfExe.xcodeproj --simulator-id "$UDID"; then :; fi
sleep 20; shot 01-after-build-and-run
if xcrun simctl listapps "$UDID" 2>/dev/null | grep -q "$BUNDLE"; then
  verdict "build + install" "simctl listapps shows $BUNDLE" "PASS"
else
  verdict "build + install" "app not installed after build-and-run; falling back to xcodebuild" "FAIL"
  DD=$PWD/build/DD
  xcodebuild build -project game/SurfExe.xcodeproj -scheme SURF.EXE -configuration Debug -destination "id=$UDID" \
    -derivedDataPath "$DD" CODE_SIGNING_ALLOWED=NO COMPILER_INDEX_STORE_ENABLE=NO -quiet >> "$OUT/xcodebuild.txt" 2>&1
  xcrun simctl install "$UDID" "$(find "$DD/Build/Products" -maxdepth 2 -name '*.app' -path '*iphonesimulator*' | head -1)"
fi

# 2. launch through the tool, straight to the menu
xcrun simctl terminate "$UDID" "$BUNDLE" 2>/dev/null
run launch-app "$MB" simulator launch-app --json "{\"simulatorId\":\"$UDID\",\"bundleId\":\"$BUNDLE\",\"launchArgs\":[\"-frontEndScreen\",\"menu\",\"-skipIntro\",\"YES\"]}"
sleep 12
if xcrun simctl spawn "$UDID" launchctl list 2>/dev/null | grep -q "$BUNDLE"; then verdict "launch-app" "app process running (launchctl)" "PASS"; else verdict "launch-app" "no app process" "FAIL"; fi
shot 10-menu

# 3. screenshot through the tool vs simctl
run screenshot "$MB" ui-automation screenshot --simulator-id "$UDID"
f=$(ls -t "$OUT"/*.png /tmp/*.png 2>/dev/null | head -1); [ -n "$f" ] && cp "$f" "$OUT/shots/11-tool-screenshot.png"
grep -q 'image\|png\|base64' "$LOG" && verdict "screenshot" "see log + shots/11" "CHECK" || verdict "screenshot" "no image reported" "FAIL"

# 4. UI hierarchy
run snapshot-ui "$MB" ui-automation snapshot-ui --simulator-id "$UDID" || run describe-ui "$MB" ui-automation describe-ui --simulator-id "$UDID"
sed -n '/### snapshot-ui/,/^\[exit/p;/### describe-ui/,/^\[exit/p' "$LOG" > "$OUT/hierarchy.txt"
n=$(grep -c -i 'button\|statictext\|label\|AXFrame\|frame' "$OUT/hierarchy.txt"); verdict "UI hierarchy" "$n element-like lines in hierarchy.txt" "$([ "$n" -gt 3 ] && echo PASS || echo FAIL)"

# 5. tap: centre-bottom of the menu (390x844 points), then compare
shot 20-before-tap
run tap "$MB" ui-automation tap --simulator-id "$UDID" --x 195 --y 600
sleep 3; shot 21-after-tap
verdict "tap" "PSNR before/after: $(psnr 20-before-tap 21-after-tap)" "CHECK"

# 6. swipe in the ride: launch Free Surf ride, swipe left->right, compare
xcrun simctl terminate "$UDID" "$BUNDLE" 2>/dev/null
xcrun simctl launch "$UDID" "$BUNDLE" -frontEndScreen freeSurf -skipIntro YES >/dev/null 2>&1; sleep 15
shot 30-before-swipe
run swipe "$MB" ui-automation swipe --simulator-id "$UDID" --x1 120 --y1 600 --x2 300 --y2 560 --duration 0.6
sleep 1; shot 31-after-swipe
verdict "swipe" "PSNR before/after: $(psnr 30-before-swipe 31-after-swipe) (ride moves anyway; compare with idle pair)" "CHECK"
sleep 1; shot 32-idle-a; sleep 1; shot 33-idle-b
verdict "idle control" "PSNR idle 1 s apart: $(psnr 32-idle-a 33-idle-b)" "INFO"

# 7. gesture / type text
run gesture "$MB" ui-automation gesture --simulator-id "$UDID" --preset scroll-up
run type-text "$MB" ui-automation type-text --simulator-id "$UDID" --text probe

# 8. video
run record-video-start "$MB" simulator record-video --simulator-id "$UDID" --output-path "$OUT/session.mp4" &
sleep 15; kill %1 2>/dev/null; sleep 3
[ -s "$OUT/session.mp4" ] && verdict "record-video" "$(wc -c < "$OUT/session.mp4") bytes" "PASS" || verdict "record-video" "no file" "FAIL"
ls -la "$OUT" "$OUT/shots" >> "$LOG"
exit 0
