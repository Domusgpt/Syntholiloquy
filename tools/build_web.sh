#!/usr/bin/env bash
# Builds the Syntholiloquy web app into build/web (static files, any host).
#
# Env (all optional):
#   GODOT               Godot 4.5.x editor binary            (default: godot)
#   APK_URL             link shown on the start screen       (default: APK hosted on the HF Space)
#   SOURCE_URL          source link on the start screen      (default: GitHub repo)
#   SITE_URL            public URL ending in "/", for og:url/og:image (default: Hugging Face Space)
#   TELEMETRY_ENDPOINT  HTTPS endpoint for sendBeacon; empty keeps telemetry on-device (default: empty)
#   BUILD_ID            build identifier                     (default: git short SHA)
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"
GODOT="${GODOT:-godot}"
REPO_URL="https://github.com/Domusgpt/Syntholiloquy"
APK_URL="${APK_URL:-https://huggingface.co/spaces/gen-rl-millz/Syntholiloquy/resolve/main/download/Syntholiloquy.apk}"
SOURCE_URL="${SOURCE_URL:-$REPO_URL}"
SITE_URL="${SITE_URL:-https://gen-rl-millz-syntholiloquy.static.hf.space/}"
TELEMETRY_ENDPOINT="${TELEMETRY_ENDPOINT:-}"
BUILD_ID="${BUILD_ID:-$(git rev-parse --short HEAD 2>/dev/null || echo local)}"
VERSION="$(sed -n 's/^config\/version="\(.*\)"/\1/p' project.godot)"
OUT="build/web"

echo "==> Syntholiloquy web ${VERSION} (${BUILD_ID})"
mkdir -p build && touch build/.gdignore  # keep outputs out of Godot's import/export
rm -rf "$OUT" && mkdir -p "$OUT"

# Import twice: the first pass can load the theme font before the font files
# themselves are imported (harmless, but the second pass must be clean).
"$GODOT" --headless --path . --import >/dev/null 2>&1 || true
"$GODOT" --headless --path . --import 2>&1 | { grep -E "ERROR|SCRIPT ERROR" && exit 1 || true; }

"$GODOT" --headless --path . --export-release "Web" "$OUT/index.html" 2>&1 | tee "$OUT/.export.log" | grep -E "ERROR|WARNING" || true
test -s "$OUT/index.wasm" && test -s "$OUT/index.pck" || { echo "export failed (see $OUT/.export.log)"; exit 1; }
rm -f "$OUT/.export.log"

# Fill host placeholders in the page (values are URLs/ids: no sed metacharacters expected,
# but escape "|" and "&" defensively).
esc() { printf '%s' "$1" | sed -e 's/[|&]/\\&/g'; }
sed -i \
  -e "s|__APP_VERSION__|$(esc "$VERSION")|g" \
  -e "s|__BUILD_ID__|$(esc "$BUILD_ID")|g" \
  -e "s|__APK_URL__|$(esc "$APK_URL")|g" \
  -e "s|__SOURCE_URL__|$(esc "$SOURCE_URL")|g" \
  -e "s|__SITE_URL__|$(esc "$SITE_URL")|g" \
  -e "s|__TELEMETRY_ENDPOINT__|$(esc "$TELEMETRY_ENDPOINT")|g" \
  "$OUT/index.html"
if grep -q "__[A-Z_]*__" "$OUT/index.html"; then
  echo "unfilled placeholder in index.html:"; grep -o "__[A-Z_]*__" "$OUT/index.html" | sort -u; exit 1
fi

# Static extras: loader fonts (OFL), social card, notices.
mkdir -p "$OUT/fonts"
cp assets/fonts/ChakraPetch-Bold.ttf assets/fonts/SpaceMono-Bold.ttf assets/fonts/OFL.txt "$OUT/fonts/"
cp platform/web/static/og-card.png "$OUT/"
cp THIRD_PARTY_NOTICES.md "$OUT/" 2>/dev/null || true
cat > "$OUT/version.json" <<JSON
{"app":"syntholiloquy","version":"$VERSION","build":"$BUILD_ID","engine":"$("$GODOT" --version 2>/dev/null | head -1)","built_at":"$(date -u +%Y-%m-%dT%H:%M:%SZ)"}
JSON

echo "==> $OUT"
ls -la "$OUT"
