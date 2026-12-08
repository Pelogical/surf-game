#!/usr/bin/env bash
# Copies every screenshot/attachment out of an .xcresult bundle into a folder of plain files.
# Usage: game/ci/export-attachments.sh <bundle.xcresult> <out-dir>
set -uo pipefail
bundle=$1; out=$2
mkdir -p "$out"
# Xcode 16+ has a first-class exporter; older ones do not, and then the zipped bundle is still uploaded.
if xcrun xcresulttool export attachments --path "$bundle" --output-path "$out" >/dev/null 2>&1; then
  echo "exported $(find "$out" -type f | wc -l | tr -d ' ') attachment files to $out"
else
  echo "xcresulttool export attachments not available; open the .xcresult in Xcode instead" | tee "$out/README.txt"
fi
