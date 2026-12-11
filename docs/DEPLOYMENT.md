# Deployment runbook

## Hosts

| Target | Host | What runs there | Updated by |
|---|---|---|---|
| Web app | Hugging Face static Space [`gen-rl-millz/Syntholiloquy`](https://huggingface.co/spaces/gen-rl-millz/Syntholiloquy). Full-screen URL: <https://gen-rl-millz-syntholiloquy.static.hf.space> | `build/web` (Godot 4.5.2 web export, no-threads, PWA) plus `deploy/huggingface/README.md` as the Space card | tag workflow (`deploy-space` job, needs `HF_TOKEN`) or the manual steps below |
| Android app | GitHub Releases of `Domusgpt/Syntholiloquy`. Stable link: `https://github.com/Domusgpt/Syntholiloquy/releases/latest/download/Syntholiloquy.apk` | `Syntholiloquy.apk` (release-signed), `.sha256`, `syntholiloquy-web-<version>.zip` | tag workflow (`release` job) or `gh`/API upload |

The web start screen links to the "latest" APK URL, so publishing a new
release updates the web app's download link without a web redeploy.

There is no backend: the app is fully client-side. Patches persist in the
browser (localStorage) or on the device (`user://`). Telemetry stays on the
device unless a `TELEMETRY_ENDPOINT` is configured (see `docs/PRIVACY.md`).

## Toolchain

- Godot **4.5.2-stable** editor and export templates. CI verifies both
  against Godot's published SHA-512 list.
- Android: SDK build-tools 35.0.1, platform 35, JDK 17 or newer.
  No Gradle build is needed; the preset uses Godot's prebuilt APK template.
- Node 20+ with Playwright for `tools/verify` and `tools/branding`.

## Build locally

```bash
./tools/build_web.sh                      # -> build/web
godot --headless --path . -s res://tests/run_tests.gd
node tools/verify/verify_web.mjs          # Chromium E2E against build/web
SYNTHOLILOQUY_KEYSTORE=path/to/release.keystore \
SYNTHOLILOQUY_KEYSTORE_PASSWORD=... ./tools/build_android.sh   # -> build/android/Syntholiloquy.apk
```

Without the keystore variables, `build_android.sh` makes a debug-signed APK.

## Signing

- Release key: alias `syntholiloquy`, RSA 4096, PKCS12, valid until 2054.
  Certificate SHA-256:
  `7F:79:5A:BB:04:2E:1D:71:A4:E6:0C:5A:11:0B:79:97:B7:DF:F6:78:03:11:CC:AD:7D:2D:3D:EA:D3:36:D9:80`
- The keystore is **never committed** (`.gitignore` covers `*.keystore`,
  `*.jks`, `.secrets/`). Android only installs an update over an existing
  install when it is signed with the **same key**, so keep the keystore
  backed up somewhere private.
- CI signs releases when these repository secrets exist:
  `ANDROID_KEYSTORE_BASE64` (`base64 -w0 syntholiloquy-release.keystore`),
  `ANDROID_KEYSTORE_PASSWORD`, optional `ANDROID_KEY_ALIAS`. On a `v*` tag the
  release job publishes only an APK whose certificate matches
  `RELEASE_CERT_SHA256` in the workflow. A debug-signed APK leaves the Release
  untouched (warning). Any other key fails the job.
- For Google Play later: enrol in Play App Signing and use this key as the
  upload key, and switch the preset to an AAB (`gradle_build/use_gradle_build`
  plus `gradle_build/export_format=1`).

## Release a new version

1. Bump `config/version` in `project.godot`. Bump `version/name` and
   `version/code` (an integer that must increase) in `export_presets.cfg`.
2. Add a `docs/DEVLOG.md` entry.
3. Push, then tag: `git tag v1.0.1 && git push origin v1.0.1`.
4. CI runs tests, builds and verifies web and Android, publishes the GitHub
   Release assets, and deploys the Space if `HF_TOKEN` is set.

## Manual Space deploy (no HF_TOKEN in CI)

With the `huggingface_hub` CLI logged in as the Space owner:

```bash
./tools/build_web.sh
cp deploy/huggingface/README.md build/web/README.md
hf upload gen-rl-millz/Syntholiloquy build/web . --repo-type space
```

Then verify the live copy:
`node tools/verify/verify_web.mjs --url https://gen-rl-millz-syntholiloquy.static.hf.space/`.

## Hosting notes

- The web build is **single-threaded**, so it needs no COOP/COEP headers
  and works on any static host and inside iframes (the Space page embeds
  it). Serve `.wasm` as `application/wasm`.
- The PWA service worker caches the build for offline play. A new export
  gets a new cache version, so returning visitors update automatically on
  their next load.
- The page sets a CSP. It allows `unsafe-eval` because Godot's
  `JavaScriptBridge.eval` (used by the web gyro bridge) needs it;
  `connect-src https:` allows an optional telemetry endpoint.
