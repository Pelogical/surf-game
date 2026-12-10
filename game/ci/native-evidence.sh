#!/usr/bin/env bash
# Is there complete native evidence for the app code at a commit? Used by testflight.yml (before an upload) and by
# release-readiness.yml (a dry run that uploads nothing).
#
# Walks the first-parent history of REV (default HEAD, at most 30 commits). A commit counts only if its app files
# (game/, data/, art/, minus *.md and game/ci/) are identical to REV's AND it has an ios-native run that:
#   - ran on integration/rc or production, from a push or a manual dispatch (pull_request runs skip the Release
#     device build, and other branches are not the release candidate);
#   - concluded success on its latest attempt, with job "ios" concluding success;
#   - has each step in REQUIRED_STEPS reported "success". A skipped step (UI tests off, Release build off) is
#     "skipped", and a missing step (renamed or removed) is missing: neither counts.
# Note from real run metadata (2026-12-10, runs 48461168107 / 48429861713): the jobs API reports a
# continue-on-error step that failed as "success". Failures are caught by "Fail if any tests failed" and by the job
# conclusion, which is why both are required here. Do not drop either.
#
# Usage: game/ci/native-evidence.sh [REV]
# Env:   GITHUB_REPOSITORY (owner/repo), GH_TOKEN; EVIDENCE_JSON=path writes a machine-readable verdict.
# Exit:  0 proven, 1 not proven, 2 could not check (API or git error). Callers must treat 2 as not proven.
set -uo pipefail

rev=${1:-HEAD}
repo=${GITHUB_REPOSITORY:?set GITHUB_REPOSITORY=owner/repo}
out_json=${EVIDENCE_JSON:-}
# Step names in .github/workflows/ios-native.yml. Renaming one there without changing it here blocks uploads
# (fails closed), so change both together.
REQUIRED_STEPS='["Compile (app, unit tests, UI tests)",
 "Release build for a device (unsigned; what an archive compiles)",
 "Unit tests",
 "Simulator UI tests (recorded)",
 "Fail if any tests failed"]'

head=$(git rev-parse --verify "$rev^{commit}") || { echo "::error::Unknown revision $rev"; exit 2; }
checked='[]'
api_error=0

finish() { # verdict app_commit run attempt
  if [ -n "$out_json" ]; then
    jq -n --arg verdict "$1" --arg head "$head" --arg app "$2" --arg run "$3" --arg attempt "$4" \
      --arg repo "$repo" --argjson checked "$checked" --argjson required "$REQUIRED_STEPS" '{
        schema: "surf.native-evidence/1", verdict: $verdict, head: $head,
        app_commit: (if $app == "" then null else $app end),
        run_id: (if $run == "" then null else ($run | tonumber) end),
        run_attempt: (if $attempt == "" then null else ($attempt | tonumber) end),
        run_url: (if $run == "" then null else "https://github.com/\($repo)/actions/runs/\($run)/attempts/\($attempt)" end),
        required_steps: $required, candidates: $checked }' > "$out_json"
  fi
}

for c in $(git rev-list --first-parent -n 30 "$head"); do
  git diff --quiet "$c" "$head" -- game data art ':(exclude)*.md' ':(exclude)game/ci/**' || continue
  runs=$(gh api --paginate "repos/$repo/actions/runs?head_sha=$c&per_page=100" \
    --jq '.workflow_runs[] | select(.name == "ios-native") |
          [.id, .run_attempt, .event, .head_branch, .status, (.conclusion // "none")] | @tsv') || { api_error=1; continue; }
  while IFS=$'\t' read -r run attempt event branch status conclusion; do
    [ -n "$run" ] || continue
    reason=""
    case "$branch" in integration/rc|production) ;; *) reason="branch $branch is not integration/rc or production";; esac
    case "$event" in push|workflow_dispatch) ;; *) reason="${reason:+$reason; }event $event (PR runs skip the Release device build)";; esac
    [ "$status" = completed ] || reason="${reason:+$reason; }status $status"
    [ "$conclusion" = success ] || reason="${reason:+$reason; }conclusion $conclusion"
    if [ -z "$reason" ]; then
      reason=$(gh api "repos/$repo/actions/runs/$run/attempts/$attempt/jobs?per_page=100" | jq -r --argjson req "$REQUIRED_STEPS" '
        [.jobs[] | select(.name == "ios")] as $ios
        | if ($ios | length) == 0 then "no ios job"
          elif $ios[0].conclusion != "success" then "ios job \($ios[0].conclusion)"
          else [$req[] as $s | ($ios[0].steps | map(select(.name == $s)) | first) as $m
                | if $m == null then "missing step: \($s)" elif $m.conclusion != "success" then "\($m.conclusion): \($s)" else empty end]
               | join("; ") end') || { api_error=1; reason="could not read jobs"; }
    fi
    checked=$(jq -c --arg c "$c" --arg run "$run" --arg a "$attempt" --arg e "$event" --arg b "$branch" --arg r "$reason" \
      '. + [{commit: $c, run_id: ($run | tonumber), run_attempt: ($a | tonumber), event: $e, branch: $b,
             accepted: ($r == ""), reason: (if $r == "" then null else $r end)}]' <<< "$checked")
    if [ -z "$reason" ]; then
      echo "Full native evidence for ${head:0:7}: app code matches ${c:0:7}, ios-native run $run attempt $attempt."
      finish proven "$c" "$run" "$attempt"
      exit 0
    fi
    echo "  ${c:0:7} run $run (attempt $attempt, $event on $branch): $reason"
  done <<< "$runs"
done

if [ "$api_error" = 1 ]; then
  echo "::error::Could not read some GitHub run metadata; native evidence is unproven."
  finish error "" "" ""
  exit 2
fi
echo "::error::No commit with the same app code as ${head:0:7} has full native evidence (compile, Release device build, unit tests, simulator UI tests) from an ios-native push or dispatch on integration/rc or production."
finish not_proven "" "" ""
exit 1
