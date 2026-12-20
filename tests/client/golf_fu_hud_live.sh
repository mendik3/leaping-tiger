#!/usr/bin/env bash
# Golf-Fu's course HUD in a real hosted match (client only, look only;
# docs/golf-fu-course.md, Engine changes item 8). A bot hosts Proving Ground
# with --golf-hud-test (debug builds): its own golfer putts off the rail-less
# stretch (a real Dunk, put back by the sim's confirmed events: the "your ball
# went HERE" moment), then putts full down the first Leg and stands still while
# the ball rolls off screen (the off-screen arrow). Passes if the log shows the
# HERE moment and the arrow, with no script errors. Also runs the HUD's look
# test (tests/client/test_golf_fu_hud_look.gd, frame-counted: --fixed-fps 60).
#   tests/client/golf_fu_hud_live.sh               (headless)
#   SHOTS=DIR tests/client/golf_fu_hud_live.sh     (one off-screen 640x360 window, screenshots in DIR)
#   PORT=N ...                                      (default 7871)
set -uo pipefail
GODOT=${GODOT:-godot}
DIR="$(cd "$(dirname "$0")/../.." && pwd)"
PORT=${PORT:-7871}
LOG="$(mktemp -d)/hud.log"

"$GODOT" --headless --fixed-fps 60 --path "$DIR" --script res://tests/client/test_golf_fu_hud_look.gd >"$LOG.look" 2>&1
if ! grep -q "golf-fu hud: passed" "$LOG.look" || grep -q "SCRIPT ERROR" "$LOG.look"; then
  echo "FAIL: the HUD look test"; grep -E "FAIL|SCRIPT ERROR" -A2 "$LOG.look" | head -20; exit 1
fi

WINDOW=(--headless)
SHOT_ARGS=()
if [ -n "${SHOTS:-}" ]; then
  mkdir -p "$SHOTS"
  WINDOW=(--audio-driver Dummy --windowed --position 4000,4000 --resolution 640x360)
  SHOT_ARGS=(--window-size 640x360 --settings "$(dirname "$LOG")/settings.cfg" --screenshot "$SHOTS" --shot-times 4)
fi
"$GODOT" "${WINDOW[@]}" --path "$DIR" -- --port "$PORT" ${SHOT_ARGS[@]+"${SHOT_ARGS[@]}"} --bot --host --wait 2 --name Tig \
  --animal tiger --mode golf_fu --test-holes --hole proving_ground --add-bots 1 --golf-hud-test \
  --playtest-log off >"$LOG" 2>&1 &
PID=$!
OK=""
for _ in $(seq 90); do
  if grep -q "\[golf-hud\] HERE" "$LOG" && grep -q "\[golf-hud\] arrow shown" "$LOG"; then OK=1; sleep 2; break; fi
  kill -0 "$PID" 2>/dev/null || break
  sleep 1
done
kill "$PID" 2>/dev/null; wait "$PID" 2>/dev/null
grep "\[golf-hud\]" "$LOG"
if grep -q "SCRIPT ERROR" "$LOG"; then echo "FAIL: script errors"; grep -A2 "SCRIPT ERROR" "$LOG" | head -20; exit 1; fi
if [ -z "$OK" ]; then echo "FAIL: no HERE moment and arrow within 90 s (log: $LOG)"; exit 1; fi
echo "PASS"
