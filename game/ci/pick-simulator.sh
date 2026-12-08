#!/usr/bin/env bash
# Prints the UDID of an available iPhone simulator, preferring the 390 x 844 point screen the screenshot tests
# are written for (iPhone 16e), then any iPhone 17 / 16 model. Creates one if none exists.
# Usage: game/ci/pick-simulator.sh  -> UDID on stdout, device name on stderr.
set -euo pipefail
json=$(xcrun simctl list devices available -j)
for want in "iPhone 16e" "iPhone 17" "iPhone 17 Pro" "iPhone 16" "iPhone 16 Pro"; do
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
done
# Nothing matched: create an iPhone 16e on the newest iOS runtime.
rt=$(xcrun simctl list runtimes -j | /usr/bin/python3 -c '
import json, sys
r = [x for x in json.load(sys.stdin)["runtimes"] if x["platform"] == "iOS" and x["isAvailable"]]
print(sorted(r, key=lambda x: x["version"])[-1]["identifier"])')
udid=$(xcrun simctl create "CI iPhone" "com.apple.CoreSimulator.SimDeviceType.iPhone-16e" "$rt")
echo "simulator: created CI iPhone ($udid) on $rt" >&2
echo "$udid"
