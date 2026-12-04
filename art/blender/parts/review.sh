#!/bin/sh
# Builds the accessory sets and Clubs of the given fighters and their review sheets.
#   art/blender/parts/review.sh <review dir> tiger,monkey,crane,kangaroo
# Exports the current code models first (headless Godot) to put the parts on.
set -e
cd "$(dirname "$0")/../../.."
OUT=$1
ANIMALS=${2:-tiger,monkey,crane,kangaroo}
mkdir -p "$OUT/proxies"
godot --headless --path . --script res://art/blender/parts/export_code_model.gd -- "$OUT/proxies" "$ANIMALS"
for a in $(echo "$ANIMALS" | tr , ' '); do
	blender -b --python "art/blender/parts/$a/build_parts.py" -- --render "$OUT" --proxies "$OUT/proxies"
done
blender -b --python art/blender/parts/compose_index.py -- "$OUT" "$ANIMALS"
