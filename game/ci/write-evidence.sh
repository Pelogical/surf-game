#!/usr/bin/env bash
# Writes the machine-readable evidence of one ios-native run (schema surf.quality-evidence/1) to stdout.
# Called by ios-native.yml after the test steps; the file goes into the ios-logs artifact and, through the screens
# artifact, to qa/screens/<branch>/quality-evidence.json so cloud threads can read it with git.
#
# Gate status comes from the steps' real outcomes (steps.<id>.outcome), not from the jobs API, which reports a failed
# continue-on-error step as "success". A gate passes only if its step succeeded AND its result bundle shows at least
# one test, zero failures and zero skipped tests. A skipped step, a missing bundle or a skipped test is not a pass.
#
# Usage: game/ci/write-evidence.sh  (env: OUTCOME_BUILD OUTCOME_RELEASE OUTCOME_UNIT OUTCOME_UI RUN_UI OUT UDID
#        plus the standard GITHUB_* variables)
set -uo pipefail

counts() { # bundle -> JSON with result and counts, or null
  local b=$1
  [ -d "$b" ] || { echo null; return; }
  xcrun xcresulttool get test-results summary --path "$b" 2>/dev/null \
    | jq -c '{result, passed: .passedTests, failed: .failedTests, skipped: .skippedTests, total: .totalTestCount,
              expected_failures: .expectedFailures}' 2>/dev/null || echo null
}

xcode=$(xcodebuild -version 2>/dev/null | tr '\n' ' ' | sed 's/ *$//')
sim=$(xcrun simctl list devices 2>/dev/null | grep "${UDID:-none}" | head -1 | sed 's/^ *//')
unit=$(counts "$OUT/results/unit.xcresult")
ui=$(counts "$OUT/results/ui.xcresult")

jq -n \
  --arg sha "$GITHUB_SHA" --arg ref "$GITHUB_REF_NAME" --arg event "$GITHUB_EVENT_NAME" \
  --arg repo "$GITHUB_REPOSITORY" --arg run "$GITHUB_RUN_ID" --arg attempt "$GITHUB_RUN_ATTEMPT" \
  --arg runner_os "${RUNNER_OS:-}" --arg runner_arch "${RUNNER_ARCH:-}" --arg runner_name "${RUNNER_NAME:-}" \
  --arg image "${ImageOS:-} ${ImageVersion:-}" --arg xcode "$xcode" --arg sim "$sim" --arg run_ui "${RUN_UI:-}" \
  --arg build "${OUTCOME_BUILD:-}" --arg release "${OUTCOME_RELEASE:-}" \
  --arg unit_o "${OUTCOME_UNIT:-}" --arg ui_o "${OUTCOME_UI:-}" \
  --argjson unit "$unit" --argjson ui "$ui" '
  def step($o): if $o == "success" then "pass" elif $o == "skipped" or $o == "" then "not_run" else "fail" end;
  def tests($o; $c):
    if $o == "skipped" or $o == "" then {status: "not_run", reason: "step skipped"}
    elif $o != "success" then {status: "fail", reason: "step \($o)"}
    elif $c == null then {status: "fail", reason: "no result bundle"}
    elif ($c.failed // 0) > 0 then {status: "fail", reason: "\($c.failed) failed"}
    elif ($c.total // 0) == 0 then {status: "not_run", reason: "zero tests executed"}
    elif ($c.skipped // 0) > 0 then {status: "incomplete", reason: "\($c.skipped) tests skipped"}
    else {status: "pass", reason: null} end + {counts: $c};
  {
    schema: "surf.quality-evidence/1",
    source: {repository: $repo, commit: $sha, ref: $ref, event: $event,
             run_id: ($run | tonumber), run_attempt: ($attempt | tonumber),
             run_url: "https://github.com/\($repo)/actions/runs/\($run)/attempts/\($attempt)"},
    environment: {runner_os: $runner_os, runner_arch: $runner_arch, runner_name: $runner_name,
                  image: $image, xcode: $xcode, simulator: $sim, configuration: "Debug simulator + Release device (unsigned)",
                  ui_tests_requested: ($run_ui == "true")},
    gates: {
      compile: {status: step($build)},
      release_device_build: {status: step($release)},
      unit_tests: tests($unit_o; $unit),
      simulator_ui_tests: tests($ui_o; $ui)
    }
  }
  | .full_native = ([.gates[].status] | all(. == "pass"))'
