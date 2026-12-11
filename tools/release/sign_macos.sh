#!/usr/bin/env bash
# Signs the exported macOS app with a Developer ID, notarizes it with Apple and
# staples the ticket, so a Mac that downloads it opens it without a warning.
#   tools/release/sign_macos.sh "build/release/VERSION/macos/Leaping Tiger.app"
# build.sh runs it for the macos build when MACOS_SIGN_IDENTITY is set.
#
# Signing (needs the identity's certificate and private key in a keychain):
#   MACOS_SIGN_IDENTITY   "Developer ID Application: Name (TEAMID)" or its SHA-1 hash
#   MACOS_KEYCHAIN        optional keychain to look in (CI uses a temporary one)
# Notarizing (skipped, with a warning, when none of these is set):
#   NOTARY_PROFILE        a profile saved with `xcrun notarytool store-credentials`, or
#   NOTARY_KEY_ID, NOTARY_ISSUER_ID, NOTARY_KEY_FILE
#                         an App Store Connect API key (.p8 file) and its IDs
#   NOTARIZE=0            sign only; NOTARIZE=1 fails if the credentials are missing
# See docs/release.md.
set -euo pipefail

APP=${1:?usage: sign_macos.sh path/to/App.app}
IDENTITY=${MACOS_SIGN_IDENTITY:?sign_macos: set MACOS_SIGN_IDENTITY}
[ -d "$APP" ] || { echo "sign_macos: no app at $APP" >&2; exit 1; }

KEYCHAIN_ARGS=()
[ -n "${MACOS_KEYCHAIN:-}" ] && KEYCHAIN_ARGS=(--keychain "$MACOS_KEYCHAIN")

# Hardened runtime (required for notarization). The game needs no entitlements:
# no microphone, camera or GDExtension libraries, and the app is not sandboxed.
sign() {
  codesign --force --timestamp --options runtime ${KEYCHAIN_ARGS[@]+"${KEYCHAIN_ARGS[@]}"} --sign "$IDENTITY" "$1"
}

echo "-- signing $(basename "$APP")"
# Anything nested first (Godot's export has none today, but a GDExtension would).
if [ -d "$APP/Contents/Frameworks" ]; then
  while IFS= read -r -d '' f; do
    if file -b "$f" | grep -q "Mach-O"; then sign "$f"; fi
  done < <(find "$APP/Contents/Frameworks" -type f -print0)
fi
sign "$APP"
codesign --verify --strict --deep --verbose=2 "$APP"

if [ "${NOTARIZE:-1}" = 0 ]; then
  echo "   signed, not notarized (NOTARIZE=0)"; exit 0
fi
if [ -n "${NOTARY_PROFILE:-}" ]; then
  AUTH=(--keychain-profile "$NOTARY_PROFILE")
elif [ -n "${NOTARY_KEY_ID:-}" ] && [ -n "${NOTARY_ISSUER_ID:-}" ] && [ -n "${NOTARY_KEY_FILE:-}" ]; then
  AUTH=(--key "$NOTARY_KEY_FILE" --key-id "$NOTARY_KEY_ID" --issuer "$NOTARY_ISSUER_ID")
else
  if [ "${NOTARIZE:-}" = 1 ]; then  # asked for explicitly (CI): missing credentials are an error
    echo "sign_macos: NOTARIZE=1 but no notary credentials (NOTARY_PROFILE or all of NOTARY_KEY_ID, NOTARY_ISSUER_ID, NOTARY_KEY_FILE)" >&2
    exit 1
  fi
  echo "sign_macos: warning: no notary credentials (NOTARY_PROFILE or NOTARY_KEY_*), signed but not notarized" >&2
  exit 0
fi

echo "-- notarizing (usually a few minutes)"
WORK=$(mktemp -d)
trap 'rm -rf "$WORK"' EXIT
ditto -c -k --keepParent "$APP" "$WORK/submit.zip"
xcrun notarytool submit "$WORK/submit.zip" "${AUTH[@]}" --wait --timeout 30m \
  --output-format plist >"$WORK/result.plist" || true
STATUS=$(/usr/libexec/PlistBuddy -c "Print :status" "$WORK/result.plist" 2>/dev/null || echo "unknown")
ID=$(/usr/libexec/PlistBuddy -c "Print :id" "$WORK/result.plist" 2>/dev/null || echo "")
if [ "$STATUS" != "Accepted" ]; then
  echo "sign_macos: notarization $STATUS" >&2
  cat "$WORK/result.plist" >&2
  [ -n "$ID" ] && xcrun notarytool log "$ID" "${AUTH[@]}" >&2 || true
  exit 1
fi
xcrun stapler staple "$APP"
xcrun stapler validate "$APP"
spctl --assess --type execute --verbose=2 "$APP"
echo "   signed, notarized and stapled"
