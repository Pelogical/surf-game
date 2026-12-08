#!/usr/bin/env bash
# Prints app size, the largest bundled resources, and the XCTest performance measurements (if any) as Markdown.
# Usage: game/ci/perf-report.sh <DerivedData> <ui.xcresult or ''> <budget MB>
set -uo pipefail
dd=$1; bundle=${2:-}; budget=${3:-200}
app=$(find "$dd/Build/Products" -maxdepth 2 -name 'SURF.EXE.app' -type d | head -1)
echo "### App size and performance (simulator build)"
if [ -n "$app" ]; then
  kb=$(du -sk "$app" | cut -f1); mb=$((kb / 1024))
  echo "Simulator .app: **${mb} MB** (budget ${budget} MB; an App Store build is thinned and compressed, so this is an upper bound)."
  echo; echo "Largest resources:"; echo '```'
  find "$app" -type f -print0 | xargs -0 du -k | sort -rn | head -12 | awk '{printf "%7.1f MB  %s\n", $1/1024, $2}' | sed "s|$app/||"
  echo '```'
  if [ "$mb" -gt "$budget" ]; then echo "::warning::App bundle is ${mb} MB, over the ${budget} MB budget"; fi
fi
if [ -n "$bundle" ] && [ -d "$bundle" ]; then
  json=$(xcrun xcresulttool get test-results metrics --path "$bundle" 2>/dev/null) || json=""
  if [ -n "$json" ]; then
    echo "$json" > "$(dirname "$bundle")/../logs/perf-metrics.json" 2>/dev/null || true
    echo "$json" | /usr/bin/python3 -c '
import json, sys
rows = []
def walk(o, test=""):
    if isinstance(o, dict):
        t = o.get("testIdentifier") or o.get("testIdentifierString") or test
        if "displayName" in o and "measurements" in o:
            m = [x for x in o["measurements"] if isinstance(x, (int, float))]
            if m:
                rows.append((t, o["displayName"], sum(m) / len(m), o.get("unitOfMeasurement", "")))
        for v in o.values(): walk(v, t)
    elif isinstance(o, list):
        for v in o: walk(v, test)
walk(json.load(sys.stdin))
if rows:
    print(); print("| Test | Metric | Average | Unit |"); print("| --- | --- | --- | --- |")
    for t, n, a, u in rows[:30]: print(f"| {t} | {n} | {a:.3f} | {u} |")
'
  fi
fi
