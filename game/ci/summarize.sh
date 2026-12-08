#!/usr/bin/env bash
# Writes a Markdown test summary for one .xcresult bundle (counts and failing tests) to stdout.
# Usage: game/ci/summarize.sh <bundle.xcresult> <title>
set -uo pipefail
bundle=$1; title=$2
echo "### $title"
if [ ! -d "$bundle" ]; then echo "No result bundle: the step did not get as far as running tests."; exit 0; fi
summary=$(xcrun xcresulttool get test-results summary --path "$bundle" 2>/dev/null) || { echo "(could not read $bundle)"; exit 0; }
echo "$summary" | /usr/bin/python3 -c '
import json, sys
s = json.load(sys.stdin)
print("| Result | Passed | Failed | Skipped | Total |")
print("| --- | --- | --- | --- | --- |")
print(f"| {s.get(\"result\")} | {s.get(\"passedTests\")} | {s.get(\"failedTests\")} | {s.get(\"skippedTests\")} | {s.get(\"totalTestCount\")} |")
fails = s.get("testFailures") or []
if fails:
    print()
    print("Failing tests:")
    for f in fails[:40]:
        print(f"- `{f.get(\"testIdentifierString\", f.get(\"testName\"))}`: {(f.get(\"failureText\") or \"\").splitlines()[0][:200] if f.get(\"failureText\") else \"\"}")
'
