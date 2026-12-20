#!/usr/bin/env bash
# Films capture tapes in a booted simulator and cuts each into a full-frame clip and a 9:16 (1080x1920) clip.
#   game/ci/capture.sh UDID OUT_DIR [TAPE ...]      (no tapes: every tape in game/capture/tapes)
# The app must already be installed on UDID. Each tape: launch with -captureTape NAME, record the screen, wait for the
# app's Documents/captures/NAME.marks.json (wall-clock start/end of the ride), stop, then cut with ffmpeg.
# CAPTURE_LIFE=both films each tape twice, on the reference rules (NAME) and with wave life on (NAME-life): same inputs.
# The portrait behind view is filmed (CAPTURE_VIEW=behind, the default here; the game's own default is the side-on
# landscape ride since 2026-12-20, which the 9:16 cut below does not fit).
# Simulator footage: no haptics, and frame pacing is the Mac's, not a phone's. The ride itself is exact (fixed step).
set -euo pipefail
UDID=$1; OUT=$2; shift 2
BUNDLE=com.pelogical.surfexe
HERE=$(cd "$(dirname "$0")/../.." && pwd)
TAPES=("$@")
if [ ${#TAPES[@]} -eq 0 ]; then
  TAPES=($(ls "$HERE/game/capture/tapes" | grep -v '^index.json$' | sed 's/\.json$//'))
fi
mkdir -p "$OUT/raw" "$OUT/full" "$OUT/9x16"
RUNS=()
for t in "${TAPES[@]}"; do
  [ "${CAPTURE_LIFE:-off}" = "on" ] || RUNS+=("$t")
  [ "${CAPTURE_LIFE:-off}" = "off" ] || RUNS+=("$t-life")
done
now() { python3 -c 'import time; print(f"{time.time():.3f}")'; }
data=$(xcrun simctl get_app_container "$UDID" "$BUNDLE" data)
ok=0; failed=()
for run in "${RUNS[@]}"; do
  t=${run%-life}; life=NO; [ "$t" = "$run" ] || life=YES
  marks="$data/Documents/captures/$t.marks.json"
  rm -f "$marks"
  xcrun simctl terminate "$UDID" "$BUNDLE" >/dev/null 2>&1 || true
  xcrun simctl io "$UDID" recordVideo --codec=h264 --force "$OUT/raw/$run.mp4" >/dev/null 2>&1 &
  rec=$!
  sleep 1.5
  t0=$(now)
  xcrun simctl launch "$UDID" "$BUNDLE" -view "${CAPTURE_VIEW:-behind}" -skipIntro YES -freshProfile YES -captureTape "$t" -captureWaveLife "$life" >/dev/null
  # Wait for the ride to end (at most 4 minutes: a 2,300-tick ride at a slow 20 fps is 2 minutes).
  for _ in $(seq 1 480); do [ -f "$marks" ] && break; sleep 0.5; done
  sleep 0.5
  kill -INT "$rec" || true; wait "$rec" || true
  if [ ! -f "$marks" ]; then echo "::warning::$run did not finish"; failed+=("$run"); continue; fi
  cp "$marks" "$OUT/raw/$run.marks.json"
  read -r start end warn <<<"$(python3 -c "import json,sys; m=json.load(open('$marks')); print(m['start'], m['end'], len(m['warnings']))")"
  ss=$(python3 -c "print(max(0, $start - $t0 + 1.5 - 0.4))")      # recording began ~1.5 s before t0; keep 0.4 s pre-roll
  dur=$(python3 -c "print($end - $start + 0.4)")
  ffmpeg -loglevel error -y -ss "$ss" -i "$OUT/raw/$run.mp4" -t "$dur" -c:v libx264 -pix_fmt yuv420p -crf 18 "$OUT/full/$run.mp4"
  # 9:16 from the portrait frame: full width, then 1080x1920. A phone is taller than 9:16, so rows must go; they come
  # off the bottom (CROP_TOP=0, default) so the ride score under the status bar stays in frame. CROP_TOP=0.5 centres.
  ffmpeg -loglevel error -y -i "$OUT/full/$run.mp4" \
    -vf "crop=iw:min(ih\,iw*16/9):0:(ih-min(ih\,iw*16/9))*${CROP_TOP:-0},scale=1080:1920:flags=neighbor,setsar=1" \
    -c:v libx264 -pix_fmt yuv420p -crf 18 "$OUT/9x16/$run.mp4"
  [ "$warn" = "0" ] || echo "::warning::$run rode differently from its tape ($marks)"
  ok=$((ok + 1))
done
# Menu screens (SCREENS="menu shop ..."): a returning player with 30 waves of progress, one screenshot each.
# "freeSurf" films FREESURF_SECONDS (20) from the menu's Free Surf button with no touches: the takeoff cutscene, the
# hands-off ride and, if long enough, the next waves.
if [ -n "${SCREENS:-}" ]; then
  mkdir -p "$OUT/stills/screens" "$OUT/full"
  for s in $SCREENS; do
    xcrun simctl terminate "$UDID" "$BUNDLE" >/dev/null 2>&1 || true
    # "journey:PERSONA" (first five minutes): a brand-new profile, studio intro included, played by the DEBUG persona
    # driver (App/FrontEnd/PersonaDriver.swift) for JOURNEY_RIDES waves, then Pause > End Session > Menu. Films the
    # whole thing and keeps a still every 10 s plus the session's local metrics (journey-PERSONA.json).
    # "journey:relaunch" plays two waves, kills the app, opens it again on the same save and plays on.
    if [[ "$s" == journey:* ]]; then
      p=${s#journey:}; rides=${JOURNEY_RIDES:-6}
      mkdir -p "$OUT/journeys"
      done_file="$data/Documents/captures/journey-${p/relaunch/newPlayer}.json"
      rm -f "$done_file"
      xcrun simctl io "$UDID" recordVideo --codec=h264 --force "$OUT/full/journey-$p.mp4" >/dev/null 2>&1 &
      rec=$!
      sleep 1.5
      if [ "$p" = relaunch ]; then
        xcrun simctl launch "$UDID" "$BUNDLE" -view "${CAPTURE_VIEW:-behind}" -qaProfile "journey-$p" -qaReset YES -persona newPlayer -personaRides 2 >/dev/null || true
        for _ in $(seq 1 240); do [ -f "$done_file" ] && break; sleep 0.5; done
        rm -f "$done_file"
        xcrun simctl terminate "$UDID" "$BUNDLE" >/dev/null 2>&1 || true
        sleep 1
        xcrun simctl launch "$UDID" "$BUNDLE" -view "${CAPTURE_VIEW:-behind}" -qaProfile "journey-$p" -persona newPlayer -personaRides "$rides" >/dev/null || true
      else
        xcrun simctl launch "$UDID" "$BUNDLE" -view "${CAPTURE_VIEW:-behind}" -qaProfile "journey-$p" -qaReset YES -persona "$p" -personaRides "$rides" >/dev/null || true
      fi
      n=0
      for i in $(seq 1 720); do                   # at most 6 minutes
        [ -f "$done_file" ] && break
        sleep 0.5
        if [ $((i % 20)) -eq 0 ]; then n=$((n + 10)); xcrun simctl io "$UDID" screenshot "$OUT/stills/screens/journey-$p-$(printf %03d $n)s.png" >/dev/null 2>&1 || true; fi
      done
      sleep 1
      kill -INT "$rec" 2>/dev/null || true; wait "$rec" 2>/dev/null || true
      if [ -f "$done_file" ]; then cp "$done_file" "$OUT/journeys/journey-$p.json"; echo "journey $p: $(cat "$done_file" | tr -d '\n')"
      else echo "::warning::journey $p did not finish"; fi
      continue
    fi
    # The first screen seeds the save with 30 waves; the rest reuse it, so every screen shows the same player (D030).
    seed=(); if [ "$s" = "${SCREENS%% *}" ]; then seed=(-qaReset YES -qaRides 30); fi
    xcrun simctl launch "$UDID" "$BUNDLE" -view "${CAPTURE_VIEW:-behind}" -skipIntro YES -returningPlayer YES -qaProfile preview ${seed[@]+"${seed[@]}"} \
      -frontEndScreen "$s" >/dev/null || true
    if [ "$s" = "freeSurf" ]; then
      xcrun simctl io "$UDID" recordVideo --codec=h264 --force "$OUT/full/lineup-freesurf.mp4" >/dev/null 2>&1 &
      rec=$!
      # FREESURF_SECONDS (default 20) sets the film's length: longer shows consecutive waves (takeoff cutscene each time).
      # Stills at 1 s steps for the first 4 s (the takeoff), then every 5 s.
      for t in 1 2 3 4; do sleep 1; xcrun simctl io "$UDID" screenshot "$OUT/stills/screens/freeSurf-${t}s.png" >/dev/null 2>&1 || true; done
      t=4; while [ $t -lt "${FREESURF_SECONDS:-20}" ]; do sleep 5; t=$((t + 5)); xcrun simctl io "$UDID" screenshot "$OUT/stills/screens/freeSurf-${t}s.png" >/dev/null 2>&1 || true; done
      kill -INT "$rec" 2>/dev/null || true; wait "$rec" 2>/dev/null || true
      continue
    fi
    sleep 6
    xcrun simctl io "$UDID" screenshot "$OUT/stills/screens/$s.png" >/dev/null 2>&1 || echo "::warning::no screenshot for $s"
  done
fi
{
  echo "## Capture"
  echo "Clips: $ok of ${#RUNS[@]}. Full frame in full/, 9:16 1080x1920 in 9x16/, raw recordings and marks in raw/."
  [ ${#failed[@]} -eq 0 ] || echo "Did not finish: ${failed[*]}"
} | tee -a "${GITHUB_STEP_SUMMARY:-/dev/null}"
[ ${#failed[@]} -eq 0 ]
