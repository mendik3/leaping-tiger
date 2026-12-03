#!/usr/bin/env bash
# End-to-end check: a real dedicated server and two bot clients play a whole
# match over the network, sped up. Passes if the server reports a match winner.
#   tests/smoke.sh            (needs `godot` on PATH, or GODOT=/path/to/godot)
set -uo pipefail

GODOT=${GODOT:-godot}
DIR="$(cd "$(dirname "$0")/.." && pwd)"
PORT=${PORT:-7799}
SPEED=${SPEED:-4}
TIMEOUT=${TIMEOUT:-240}
LOGS="$(mktemp -d)"

cleanup() { kill $(jobs -p) 2>/dev/null; wait 2>/dev/null; }
trap cleanup EXIT

# exec, so each background job *is* the Godot process and cleanup kills it.
run() { exec "$GODOT" --headless --path "$DIR" -- --speed "$SPEED" --port "$PORT" "$@"; }

run --server --playtest-log "$LOGS/playtest.jsonl" >"$LOGS/server.log" 2>&1 &
for _ in $(seq 20); do grep -q "listening" "$LOGS/server.log" 2>/dev/null && break; sleep 0.5; done
if ! grep -q "listening" "$LOGS/server.log"; then
  echo "FAIL: server did not start"; cat "$LOGS/server.log"; exit 1
fi
run --bot --connect 127.0.0.1 --create --wait 2 --name BotA --animal panda --quit-after-match >"$LOGS/a.log" 2>&1 &

CODE=""
for _ in $(seq 40); do
  CODE=$(grep -o 'joined room [A-Z]\{4\}' "$LOGS/a.log" 2>/dev/null | head -1 | awk '{print $3}')
  [ -n "$CODE" ] && break
  sleep 0.5
done
if [ -z "$CODE" ]; then
  echo "FAIL: first bot never got a room code"; cat "$LOGS/server.log" "$LOGS/a.log"; exit 1
fi
echo "room $CODE created, second bot joining"
run --bot --connect 127.0.0.1 --join "$CODE" --name BotB --animal rabbit --quit-after-match >"$LOGS/b.log" 2>&1 &

for _ in $(seq "$TIMEOUT"); do
  if grep -q "match over" "$LOGS/server.log"; then
    grep "^\[room" "$LOGS/server.log"
    if grep -q "SCRIPT ERROR" "$LOGS"/*.log; then
      echo "FAIL: script errors during the match:"; grep -h -A2 "SCRIPT ERROR" "$LOGS"/*.log | head -40; exit 1
    fi
    ROUNDS=$(grep -c '"arena"' "$LOGS/playtest.jsonl" 2>/dev/null || echo 0)
    if [ "$ROUNDS" -lt "$(grep -c "round [0-9]* \(won\|: draw\)" "$LOGS/server.log")" ]; then
      echo "FAIL: playtest log has $ROUNDS rounds, fewer than the server played"; exit 1
    fi
    echo "playtest log: $ROUNDS rounds"
    echo "PASS (logs in $LOGS)"
    exit 0
  fi
  sleep 1
done
echo "FAIL: no match result within ${TIMEOUT}s (logs in $LOGS)"
tail -20 "$LOGS/server.log" "$LOGS/a.log" "$LOGS/b.log"
exit 1
