#!/usr/bin/env bash
# Integrated loudness (LUFS), true peak and duration for each audio file given (wav, caf, mp3, m4a).
# Usage: loudness.sh FILE...
set -uo pipefail
for f in "$@"; do
  d=$(ffprobe -v error -show_entries format=duration -of default=nw=1:nk=1 "$f")
  r=$(ffmpeg -hide_banner -nostats -i "$f" -af ebur128=peak=true -f null - 2>&1 | awk '/Integrated loudness/{f=1} f&&/I:/{i=$2} /True peak/{p=1} p&&/Peak:/{k=$2} END{print i" LUFS, true peak "k" dBFS"}')
  printf '%-50s %6.2fs  %s\n' "$(basename "$f")" "$d" "$r"
done
