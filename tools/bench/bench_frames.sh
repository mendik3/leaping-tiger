#!/usr/bin/env bash
# Windowed frame-time benchmark (PerfProbe, --perf-log): the title screen for
# 20 s, then a bot hosting a Match against three bots on one arena for 100 s.
# Prints each run's summary and its hitches.
#   tools/bench/bench_frames.sh OUTDIR [ARENA]     (PORT=N to change the port)
set -uo pipefail
GODOT=${GODOT:-godot}
DIR="$(cd "$(dirname "$0")/../.." && pwd)"
OUT=${1:?usage: bench_frames.sh OUTDIR [ARENA]}
ARENA=${2:-hot_spring}
PORT=${PORT:-7941}
VSYNC=${VSYNC:---perf-no-vsync}
mkdir -p "$OUT"
"$GODOT" --path "$DIR" -- --settings "$OUT/settings.cfg" --perf-log "$OUT/title.json" --perf-quit 20 $VSYNC \
  >"$OUT/title.log" 2>&1
"$GODOT" --path "$DIR" -- --settings "$OUT/settings.cfg" --perf-log "$OUT/match.json" --perf-quit 100 $VSYNC \
  --bot --host --port "$PORT" --local-port "$PORT" --add-bots 3 --wait 4 --arena "$ARENA" >"$OUT/match.log" 2>&1
for k in title match; do
  echo "== $k"; cat "$OUT/$k.json"; echo
  grep -h "\[perf\] hitch\|round [0-9]* on\|SCRIPT ERROR" "$OUT/$k.log" | head -40
done
