#!/usr/bin/env bash
# Builds the release: macOS (universal), Windows and Linux games, and a headless
# Linux dedicated server, from the presets in export_presets.cfg.
#   tools/release/build.sh            all four
#   tools/release/build.sh macos      only the named ones (macos windows linux server)
# Output, with VERSION from application/config/version in project.godot:
#   build/release/VERSION/{macos,windows,linux,server}/   what itch_push.sh uploads
#   build/release/VERSION/LeapingTiger-VERSION-<target>.zip   the same, zipped
# Needs `godot` 4.7.2 on PATH (or GODOT=/path/to/godot) and its export templates.
# With MACOS_SIGN_IDENTITY set, the macOS app is signed with that Developer ID and
# notarized (tools/release/sign_macos.sh); without it, it stays ad-hoc signed.
# See docs/release.md.
set -euo pipefail

GODOT=${GODOT:-godot}
DIR="$(cd "$(dirname "$0")/../.." && pwd)"
NAME=LeapingTiger
VERSION=$(sed -n 's/^config\/version="\(.*\)"$/\1/p' "$DIR/project.godot")
if [ -z "$VERSION" ]; then
  echo "build: no application/config/version in project.godot" >&2; exit 1
fi
OUT="$DIR/build/release/$VERSION"
TARGETS=("$@")
[ ${#TARGETS[@]} -eq 0 ] && TARGETS=(macos windows linux server)

# The export templates must match the editor exactly (e.g. 4.7.2.stable).
ENGINE=$("$GODOT" --version | cut -d. -f1-4)  # 4.7.2.stable.official.hash -> 4.7.2.stable
case "$(uname -s)" in
  Darwin) TEMPLATES="$HOME/Library/Application Support/Godot/export_templates/$ENGINE" ;;
  MINGW*|MSYS*|CYGWIN*) TEMPLATES="$APPDATA/Godot/export_templates/$ENGINE" ;;  # Git Bash on Windows
  *) TEMPLATES="${XDG_DATA_HOME:-$HOME/.local/share}/godot/export_templates/$ENGINE" ;;
esac
if [ ! -d "$TEMPLATES" ]; then
  echo "build: export templates for $ENGINE are not installed (looked in $TEMPLATES)." >&2
  echo "       Install them: see 'Export templates' in docs/release.md." >&2
  exit 1
fi

echo "== Leaping Tiger $VERSION, Godot $ENGINE -> $OUT"
"$GODOT" --headless --path "$DIR" --import >/dev/null 2>&1 || true  # class cache and imports

# export PRESET FILE: runs the export and fails if FILE did not appear.
export_preset() {
  local preset=$1 file=$2 log
  log="$OUT/$(basename "$file").log"
  mkdir -p "$(dirname "$file")"
  rm -f "$file"
  if ! "$GODOT" --headless --path "$DIR" --export-release "$preset" "$file" >"$log" 2>&1 || [ ! -s "$file" ]; then
    echo "build: exporting '$preset' failed; last lines of $log:" >&2
    tail -20 "$log" >&2
    exit 1
  fi
  if grep -q "SCRIPT ERROR\|Parse Error" "$log"; then
    echo "build: script errors while exporting '$preset' (see $log)" >&2; exit 1
  fi
}

# zip_dir TARGET: build/release/VERSION/TARGET -> NAME-VERSION-TARGET.zip
zip_dir() {
  local target=$1 zip="$OUT/$NAME-$VERSION-$1.zip"
  rm -f "$zip"
  if ! command -v zip >/dev/null && ! command -v ditto >/dev/null; then
    echo "   (no zip tool: skipped $zip; itch_push.sh uploads the folder)"; return
  fi
  if [ "$target" = macos ] && command -v ditto >/dev/null; then
    ditto -c -k --norsrc --noextattr "$OUT/macos" "$zip"  # keeps the links inside the app
  else
    (cd "$OUT/$target" && zip -q -r -y "$zip" .)
  fi
  echo "   $(du -h "$zip" | cut -f1)  $zip"
}

for target in "${TARGETS[@]}"; do
  rm -rf "${OUT:?}/$target"
  mkdir -p "$OUT/$target"
  case "$target" in
    macos)
      echo "-- macOS (universal)"
      export_preset "macOS" "$OUT/macos-export.zip"
      if command -v ditto >/dev/null; then ditto -x -k "$OUT/macos-export.zip" "$OUT/macos"
      else unzip -q "$OUT/macos-export.zip" -d "$OUT/macos"; fi
      rm -f "$OUT/macos-export.zip"
      if [ -n "${MACOS_SIGN_IDENTITY:-}" ]; then  # Developer ID instead of ad-hoc
        "$DIR/tools/release/sign_macos.sh" "$OUT/macos/Leaping Tiger.app"
      fi
      ;;
    windows)
      echo "-- Windows (x86_64)"
      export_preset "Windows" "$OUT/windows/$NAME.exe"
      ;;
    linux)
      echo "-- Linux (x86_64)"
      export_preset "Linux" "$OUT/linux/$NAME.x86_64"
      chmod +x "$OUT/linux/$NAME.x86_64"
      ;;
    server)
      echo "-- Linux dedicated server (x86_64, headless)"
      export_preset "Linux Server" "$OUT/server/${NAME}Server.x86_64"
      chmod +x "$OUT/server/${NAME}Server.x86_64"
      cat >"$OUT/server/start_server.sh" <<'SH'
#!/bin/sh
# Leaping Tiger dedicated server. Hosts any number of Rooms on UDP port 7777
# (PORT=N ./start_server.sh for another). Open that UDP port in the firewall.
# Players join with the server's address and the Room's 4-letter code.
cd "$(dirname "$0")"
exec ./LeapingTigerServer.x86_64 --headless -- --server --port "${PORT:-7777}" "$@"
SH
      chmod +x "$OUT/server/start_server.sh"
      ;;
    *) echo "build: unknown target '$target' (macos windows linux server)" >&2; exit 1 ;;
  esac
  echo "$VERSION" >"$OUT/$target/VERSION.txt"
  zip_dir "$target"
done
echo "== done: $OUT"
