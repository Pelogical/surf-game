#!/usr/bin/env bash
# Turn a video into one contact-sheet PNG you can look at with the Read tool.
# Usage: contact-sheet.sh VIDEO OUT.png [fps=4] [cols=6] [rows=2] [width=180] [start=0]
set -euo pipefail
in=$1; out=$2; fps=${3:-4}; cols=${4:-6}; rows=${5:-2}; w=${6:-180}; ss=${7:-0}
ffprobe -v error -show_entries format=duration:stream=width,height,r_frame_rate -of compact "$in" | head -2
ffmpeg -v error -y -ss "$ss" -i "$in" -vf "fps=${fps},scale=${w}:-1:flags=neighbor,tile=${cols}x${rows}" -frames:v 1 "$out"
echo "wrote $out (${cols}x${rows} frames at ${fps}/s from ${ss}s)"
