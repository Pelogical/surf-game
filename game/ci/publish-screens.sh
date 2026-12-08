#!/usr/bin/env bash
# Publishes a folder of review images and short clips as one orphan commit on BRANCH (force-pushed, so the branch
# always holds only the latest run). Lets reviewers read CI screenshots with plain git where artifact downloads are
# blocked.   game/ci/publish-screens.sh DIR BRANCH      (needs GITHUB_TOKEN and GITHUB_REPOSITORY; CI only)
# Keeps *.png, *.jpg, *.json, *.md and *.mp4 up to 10 MB (larger clips are listed in SKIPPED.txt, still in the artifact).
set -euo pipefail
DIR=$1; BRANCH=$2
: "${GITHUB_TOKEN:?}" "${GITHUB_REPOSITORY:?}"
pub=$(mktemp -d)
cd "$DIR"
find . -type f \( -name '*.png' -o -name '*.jpg' -o -name '*.json' -o -name '*.md' -o -name '*.mp4' \) | while read -r f; do
  if [[ "$f" == *.mp4 ]] && [ "$(wc -c < "$f")" -gt 10485760 ]; then echo "$f" >> "$pub/SKIPPED.txt"; continue; fi
  mkdir -p "$pub/$(dirname "$f")"
  cp "$f" "$pub/$f"
done
{
  echo "# ${BRANCH}"
  echo "Published by ${GITHUB_WORKFLOW:-ci} run ${GITHUB_RUN_ID:-?} from ${GITHUB_REF_NAME:-?} @ ${GITHUB_SHA:-?}."
  echo "Overwritten by every run. Full-quality files are in the run's artifacts."
} > "$pub/README.md"
cd "$pub"
git init -q
git checkout -q --orphan out
git add -A
git -c user.name=ci -c user.email=ci@users.noreply.github.com commit -qm "screens: ${GITHUB_REF_NAME:-?} @ ${GITHUB_SHA:-?}"
git push -qf "https://x-access-token:${GITHUB_TOKEN}@github.com/${GITHUB_REPOSITORY}.git" "HEAD:refs/heads/${BRANCH}"
echo "Published $(git ls-files | wc -l | tr -d ' ') files to ${BRANCH}"
