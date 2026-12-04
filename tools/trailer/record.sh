#!/bin/sh
# Records one trailer shot or card with Godot's Movie Maker.
#   tools/trailer/record.sh shot <name> <out_dir>     a TrailerShots gameplay shot
#   tools/trailer/record.sh card <name> <out_dir>     a TrailerCard (an animal, or "title")
# Writes <out_dir>/<kind>_<name>.avi (MJPEG + the game's own sounds) and, for
# shots, <out_dir>/<kind>_<name>.log (each event with its frame number).
# FPS (default 60) sets the frame rate. Needs a window (not --headless).
set -e
KIND=$1; NAME=$2; OUT=$3
FPS=${FPS:-60}
ROOT=$(cd "$(dirname "$0")/../.." && pwd)
mkdir -p "$OUT"
# Movie Maker records at the project's viewport size: 1080p for the trailer,
# the UI keeps its 1280x720 proportions (client.gd _start_trailer).
CFG="$ROOT/override.cfg"
trap 'rm -f "$CFG"' EXIT INT TERM
printf '[display]\nwindow/size/viewport_width=1920\nwindow/size/viewport_height=1080\nwindow/size/mode=0\n[editor]\nmovie_writer/mjpeg_quality=0.95\n' > "$CFG"
godot --path "$ROOT" --write-movie "$OUT/${KIND}_${NAME}.avi" --fixed-fps "$FPS" -- \
	--trailer-$KIND "$NAME" --trailer-log "$OUT/${KIND}_${NAME}.log" > "$OUT/${KIND}_${NAME}.out" 2>&1
grep -E "SCRIPT ERROR|ERROR" "$OUT/${KIND}_${NAME}.out" | head -5 || true
