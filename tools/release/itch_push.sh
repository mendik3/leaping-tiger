#!/usr/bin/env bash
# Uploads the builds made by tools/release/build.sh to itch.io with butler,
# one channel per platform. Run it yourself, from a terminal, after
# `butler login`: it uploads to your itch.io account.
#   ITCH_TARGET=yourname/leaping-tiger tools/release/itch_push.sh           all channels
#   ITCH_TARGET=yourname/leaping-tiger tools/release/itch_push.sh macos     only these
#   DRY_RUN=1 ITCH_TARGET=... tools/release/itch_push.sh                    print, upload nothing
# Channels: mac, windows, linux, linux-server (itch.io reads the platform from
# the channel name). See docs/release.md.
set -euo pipefail

DIR="$(cd "$(dirname "$0")/../.." && pwd)"
VERSION=$(sed -n 's/^config\/version="\(.*\)"$/\1/p' "$DIR/project.godot")
OUT="$DIR/build/release/$VERSION"
TARGETS=("$@")
[ ${#TARGETS[@]} -eq 0 ] && TARGETS=(macos windows linux server)

if [ -z "${ITCH_TARGET:-}" ]; then
  echo "itch_push: set ITCH_TARGET to your itch.io user and game, e.g. ITCH_TARGET=yourname/leaping-tiger" >&2
  exit 1
fi
if [ -z "${DRY_RUN:-}" ] && ! command -v butler >/dev/null; then
  echo "itch_push: butler is not installed. Get it from https://itch.io/docs/butler/ and run 'butler login'." >&2
  exit 1
fi
if [ -z "${DRY_RUN:-}" ] && [ ! -t 0 ]; then
  echo "itch_push: run this from your own terminal (it asks before uploading)." >&2
  exit 1
fi

channel_of() {
  case "$1" in
    macos) echo mac ;;
    windows) echo windows ;;
    linux) echo linux ;;
    server) echo linux-server ;;
    *) echo "itch_push: unknown target '$1' (macos windows linux server)" >&2; exit 1 ;;
  esac
}

for target in "${TARGETS[@]}"; do
  channel_of "$target" >/dev/null
  if [ ! -d "$OUT/$target" ] || [ -z "$(ls -A "$OUT/$target")" ]; then
    echo "itch_push: no build in $OUT/$target; run tools/release/build.sh first" >&2; exit 1
  fi
done

echo "Leaping Tiger $VERSION -> $ITCH_TARGET"
for target in "${TARGETS[@]}"; do
  echo "  $OUT/$target -> $ITCH_TARGET:$(channel_of "$target")"
done
if [ -n "${DRY_RUN:-}" ]; then
  echo "(dry run: nothing uploaded)"; exit 0
fi
read -r -p "Upload these to itch.io? [y/N] " answer
case "$answer" in y|Y|yes) ;; *) echo "Nothing uploaded."; exit 0 ;; esac

for target in "${TARGETS[@]}"; do
  butler push "$OUT/$target" "$ITCH_TARGET:$(channel_of "$target")" --userversion "$VERSION"
done
butler status "$ITCH_TARGET"
