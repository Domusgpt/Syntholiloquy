#!/usr/bin/env bash
# Builds the Syntholiloquy Android APK into build/android/Syntholiloquy.apk.
#
# Release signing (recommended): provide the upload/release keystore via
#   SYNTHOLILOQUY_KEYSTORE           path to the .keystore (PKCS12 or JKS)
#   SYNTHOLILOQUY_KEYSTORE_ALIAS     key alias            (default: syntholiloquy)
#   SYNTHOLILOQUY_KEYSTORE_PASSWORD  store/key password
# Without them, a debug-signed APK is produced (installable, but it cannot
# update an installed release build).
#
# Env: GODOT (default godot), ANDROID_HOME (Android SDK with build-tools + platform-tools)
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"
GODOT="${GODOT:-godot}"
OUT="build/android"
APK="$OUT/Syntholiloquy.apk"
VERSION="$(sed -n 's/^config\/version="\(.*\)"/\1/p' project.godot)"
mkdir -p build && touch build/.gdignore  # keep outputs out of Godot's import/export
mkdir -p "$OUT"
rm -f "$APK" "$APK.idsig"

"$GODOT" --headless --path . --import >/dev/null 2>&1 || true
"$GODOT" --headless --path . --import 2>&1 | { grep -E "ERROR|SCRIPT ERROR" && exit 1 || true; }

if [[ -n "${SYNTHOLILOQUY_KEYSTORE:-}" ]]; then
  echo "==> Syntholiloquy Android ${VERSION}: release build, release-signed"
  export GODOT_ANDROID_KEYSTORE_RELEASE_PATH="$(realpath "$SYNTHOLILOQUY_KEYSTORE")"
  export GODOT_ANDROID_KEYSTORE_RELEASE_USER="${SYNTHOLILOQUY_KEYSTORE_ALIAS:-syntholiloquy}"
  export GODOT_ANDROID_KEYSTORE_RELEASE_PASSWORD="${SYNTHOLILOQUY_KEYSTORE_PASSWORD:?set SYNTHOLILOQUY_KEYSTORE_PASSWORD}"
  MODE="--export-release"
else
  echo "==> Syntholiloquy Android ${VERSION}: debug build (no release keystore given)"
  MODE="--export-debug"
fi

"$GODOT" --headless --path . "$MODE" "Android" "$APK" 2>&1 | tee "$OUT/.export.log" | grep -E "ERROR|WARNING|error" || true
test -s "$APK" || { echo "export failed (see $OUT/.export.log)"; exit 1; }
rm -f "$OUT/.export.log"

BT="$(ls -d "${ANDROID_HOME:-/opt/android-sdk}"/build-tools/* | sort -V | tail -1)"
"$BT/apksigner" verify --verbose --print-certs "$APK" | grep -E "Verified using|Signer #1 certificate (DN|SHA-256)" || true
(cd "$OUT" && sha256sum "$(basename "$APK")") | tee "$APK.sha256"   # "<hash>  Syntholiloquy.apk": works with sha256sum -c next to the APK
