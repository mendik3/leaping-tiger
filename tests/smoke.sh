#!/usr/bin/env bash
# End-to-end check over real ENet, sped up, in two parts (ADR 0011):
#  1. a dedicated server and two bot clients play a whole match;
#  2. a bot hosts a match in its own game (Net.host_match) and a second bot
#     joins it by address. The hosting bot plays through a pretend gamepad
#     (--pad-bot): sticks, triggers and buttons read back into its input.
# Passes if both report a match winner with no script errors, and every game
# then quits cleanly (exit code 0: a crash at quit is a failure).
#   tests/smoke.sh            (needs `godot` on PATH, or GODOT=/path/to/godot)
#   PORT=N tests/smoke.sh     part 1 uses port N, part 2 port N+1
#   GAME_BIN=path tests/smoke.sh   plays with an exported game instead of the source
set -uo pipefail

GODOT=${GODOT:-godot}
DIR="$(cd "$(dirname "$0")/.." && pwd)"
PORT=${PORT:-7799}
HOST_PORT=$((PORT + 1))
SPEED=${SPEED:-4}
TIMEOUT=${TIMEOUT:-240}
LOGS="$(mktemp -d)"

cleanup() { kill $(jobs -p) 2>/dev/null; wait 2>/dev/null; }
trap cleanup EXIT

# exec, so each background job *is* the Godot process and cleanup kills it.
# GAME_BIN=/path/to/exported/game runs an exported build (its own .pck) instead.
run() {
  if [ -n "${GAME_BIN:-}" ]; then exec "$GAME_BIN" --headless -- --speed "$SPEED" "$@"; fi
  exec "$GODOT" --headless --path "$DIR" -- --speed "$SPEED" "$@"
}

# clean_exit NAME PID: the game must quit by itself within 60 s with exit code 0
# (134 is an abort inside Godot's shutdown: "quit unexpectedly" on a Mac).
clean_exit() {
  local name=$1 pid=$2 code
  for _ in $(seq 120); do kill -0 "$pid" 2>/dev/null || break; sleep 0.5; done
  if kill -0 "$pid" 2>/dev/null; then
    echo "FAIL: $name did not quit after the match (logs in $LOGS)"; tail -5 "$LOGS/$name.log"; exit 1
  fi
  wait "$pid"; code=$?
  if [ "$code" -ne 0 ]; then
    echo "FAIL: $name exited with code $code, not 0 (logs in $LOGS)"; tail -5 "$LOGS/$name.log"; exit 1
  fi
}

no_script_errors() {
  if grep -q "SCRIPT ERROR" "$LOGS"/*.log; then
    echo "FAIL: script errors during the match:"; grep -h -A2 "SCRIPT ERROR" "$LOGS"/*.log | head -40; exit 1
  fi
}

# --- 1. Dedicated server ---------------------------------------------------------
# --quit-when-empty: the server quits once both bots have left, so its exit code can be checked.
run --port "$PORT" --server --quit-when-empty --playtest-log "$LOGS/playtest.jsonl" >"$LOGS/server.log" 2>&1 &
SERVER_PID=$!
for _ in $(seq 20); do grep -q "listening" "$LOGS/server.log" 2>/dev/null && break; sleep 0.5; done
if ! grep -q "listening" "$LOGS/server.log"; then
  echo "FAIL: server did not start"; cat "$LOGS/server.log"; exit 1
fi
run --port "$PORT" --bot --connect 127.0.0.1 --create --wait 2 --name BotA --animal panda --quit-after-match >"$LOGS/a.log" 2>&1 &
A_PID=$!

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
run --port "$PORT" --bot --connect 127.0.0.1 --join "$CODE" --name BotB --animal rabbit --quit-after-match >"$LOGS/b.log" 2>&1 &
B_PID=$!

DONE=""
for _ in $(seq "$TIMEOUT"); do
  if grep -q "match over" "$LOGS/server.log"; then DONE=1; break; fi
  sleep 1
done
if [ -z "$DONE" ]; then
  echo "FAIL: no match result on the dedicated server within ${TIMEOUT}s (logs in $LOGS)"
  tail -20 "$LOGS/server.log" "$LOGS/a.log" "$LOGS/b.log"; exit 1
fi
grep "^\[room" "$LOGS/server.log"
no_script_errors
ROUNDS=$(grep -c '"arena"' "$LOGS/playtest.jsonl" 2>/dev/null || echo 0)
if [ "$ROUNDS" -lt "$(grep -c "round [0-9]* \(won\|: draw\)" "$LOGS/server.log")" ]; then
  echo "FAIL: playtest log has $ROUNDS rounds, fewer than the server played"; exit 1
fi
echo "playtest log: $ROUNDS rounds"
clean_exit a "$A_PID"
clean_exit b "$B_PID"
clean_exit server "$SERVER_PID"
echo "server and both bots quit cleanly"

# --- 2. A player-hosted match --------------------------------------------------------
run --port "$HOST_PORT" --bot --pad-bot --pad-bot-log --host --wait 2 --name HostBot --animal monkey \
  --quit-after-match --playtest-log off >"$LOGS/host.log" 2>&1 &
HOST_PID=$!
for _ in $(seq 40); do grep -q "joined room" "$LOGS/host.log" 2>/dev/null && break; sleep 0.5; done
if ! grep -q "joined room" "$LOGS/host.log"; then
  echo "FAIL: the hosting bot never made its room"; cat "$LOGS/host.log"; exit 1
fi
echo "hosted room up, a bot joining by address"
run --port "$HOST_PORT" --bot --connect 127.0.0.1 --join-host --name JoinBot --animal duck --quit-after-match \
  >"$LOGS/join.log" 2>&1 &
JOIN_PID=$!

DONE=""
for _ in $(seq "$TIMEOUT"); do
  if grep -q "match over" "$LOGS/host.log" && grep -q "match finished" "$LOGS/join.log"; then DONE=1; break; fi
  sleep 1
done
if [ -z "$DONE" ]; then
  echo "FAIL: no hosted match result within ${TIMEOUT}s (logs in $LOGS)"
  tail -20 "$LOGS/host.log" "$LOGS/join.log"; exit 1
fi
grep "^\[room" "$LOGS/host.log"
no_script_errors
if grep -q "pad-bot mismatch" "$LOGS/host.log"; then
  echo "FAIL: the gamepad path changed the bot's input:"; grep -m5 "pad-bot mismatch" "$LOGS/host.log"; exit 1
fi
clean_exit host "$HOST_PID"
clean_exit join "$JOIN_PID"
echo "hosting and joining bots quit cleanly"
if grep -q "resynced" "$LOGS"/*.log; then
  echo "note: a peer was resynced (see logs in $LOGS)"
fi
echo "PASS (logs in $LOGS)"
exit 0
