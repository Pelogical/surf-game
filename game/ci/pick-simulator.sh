#!/usr/bin/env bash
# Prints the UDID of an available iPhone simulator, preferring the 390 x 844 point screen the screenshot tests
# are written for (iPhone 16e), then any iPhone 17 / 16 model. Creates one if none exists.
# Usage: game/ci/pick-simulator.sh  -> UDID on stdout, device name on stderr.
set -euo pipefail
json=$(xcrun simctl list devices available -j)
# SIM_DEVICE (e.g. "iPhone 16 Pro Max", the 6.9" App Store screenshot size) is tried first, and created if missing.
for want in ${SIM_DEVICE:+"$SIM_DEVICE"} "iPhone 16e" "iPhone 17" "iPhone 17 Pro" "iPhone 16" "iPhone 16 Pro"; do
  udid=$(echo "$json" | /usr/bin/python3 -c '
import json, sys
want = sys.argv[1]
d = json.load(sys.stdin)["devices"]
ios = sorted([k for k in d if "iOS" in k], reverse=True)
for rt in ios:
    for dev in d[rt]:
        if dev["name"] == want and dev.get("isAvailable", True):
            print(dev["udid"]); sys.exit(0)
' "$want" || true)
  if [ -n "$udid" ]; then echo "simulator: $want ($udid)" >&2; echo "$udid"; exit 0; fi
  if [ -n "${SIM_DEVICE:-}" ] && [ "$want" = "$SIM_DEVICE" ]; then
    rt=$(xcrun simctl list runtimes -j | /usr/bin/python3 -c '
import json, sys
r = [x for x in json.load(sys.stdin)["runtimes"] if x["platform"] == "iOS" and x["isAvailable"]]
print(sorted(r, key=lambda x: x["version"])[-1]["identifier"])')
    if udid=$(xcrun simctl create "$SIM_DEVICE" "com.apple.CoreSimulator.SimDeviceType.$(echo "$SIM_DEVICE" | tr ' ' '-')" "$rt" 2>/dev/null); then
      echo "simulator: created $SIM_DEVICE ($udid) on $rt" >&2; echo "$udid"; exit 0
    fi
    echo "::warning::could not find or create $SIM_DEVICE; falling back" >&2
  fi
done
# Nothing matched: create an iPhone 16e on the newest iOS runtime.
rt=$(xcrun simctl list runtimes -j | /usr/bin/python3 -c '
import json, sys
r = [x for x in json.load(sys.stdin)["runtimes"] if x["platform"] == "iOS" and x["isAvailable"]]
print(sorted(r, key=lambda x: x["version"])[-1]["identifier"])')
udid=$(xcrun simctl create "CI iPhone" "com.apple.CoreSimulator.SimDeviceType.iPhone-16e" "$rt")
echo "simulator: created CI iPhone ($udid) on $rt" >&2
echo "$udid"
