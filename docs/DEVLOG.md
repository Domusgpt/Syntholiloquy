# Syntholiloquy dev log

Newest entries at the bottom. All times are UTC.

| Field | Value |
| --- | --- |
| Branch | `claude/funny-goldberg-wize6z` |
| Session | `session_01Uqrwab8w4dockVnf6sfhsS` (Claude Code, cloud) |
| App version | 1.2.2 (Android versionCode 5) |
| Engine | Godot 4.5.2-stable, GL Compatibility renderer |

## Track

| Item | Status | Where |
| --- | --- | --- |
| Unpack upload zip, import source unmodified | done | `d5a8607` |
| Rebrand to Syntholiloquy (name, title, icons, splash, file names) | done | `a7a933a` |
| Run standalone on web without the Pillowfort host | done | `platform/web/shell.html` |
| Run standalone on Android (storage, exports, lifecycle) | done | `pillowfort/storage.gd`, `scripts/export_sink.gd` |
| Telemetry: on-device, no network unless an endpoint is configured | done | `app/telemetry.gd`, [PRIVACY.md](PRIVACY.md) |
| Headless test suite | done, 112/112 | `tests/run_tests.gd` |
| Chromium end-to-end verifier | done, 37/37 (AIR CAM on a fake camera, MIC, ASK AI end to end, typing on a phone) | `tools/verify/verify_web.mjs` |
| CI: test, build, verify, release, Space deploy | green on GitHub (`df27e0e`, run 49042788045) | `.github/workflows/build.yml` |
| Web app live on a Hugging Face Space | **live 1.2.2** (`df27e0e`), 37/37 against the live URL | https://gen-rl-millz-syntholiloquy.static.hf.space |
| Signed APK hosted | **live** on the Space (`download/`) | [DEPLOYMENT.md](DEPLOYMENT.md) |
| GitHub Release | **blocked**: cloud sessions cannot create Releases | owner or a tag run with secrets |
| AIR CAM in the Android app | done (1.1.0); needs on-device check | `scripts/air_theremin_tracker.gd` |
| Upstream v2 merged (MIC, MIDI in, chord memory, tuner, AI bridge) | done (1.2.0) | `46bfc97`, `406b0bc` |
| MIC sync in the Android app | done (1.2.0); needs on-device check | `scripts/mic_audio_analyzer.gd` |
| MIC tempo + key accuracy (comb tempo, fps guard, key from note sets, sticky lock) | done, **live** (1.2.1) | `scripts/mic_audio_analyzer.gd` |
| Typing into text fields on phones (text sheet above the keyboard) | done, **live** (1.2.2); needs a real-phone keyboard check | `app/touch_text_entry.gd`, `platform/web/shell.html` |
| ASK AI: in-app prompt → open model → validated commands | done (1.2.0) | `scripts/ai_patch_client.gd`, `deploy/ai-proxy/` |
| ASK AI service live with its own inference token | see 1.2.0 entry | https://huggingface.co/spaces/gen-rl-millz/syntholiloquy-ai |
| APK run on a real device or emulator | **not done** (no emulator here) | open |
| CI signing and Space secrets | **needs the repo owner** | [DEPLOYMENT.md](DEPLOYMENT.md#signing) |

---

### 2026-12-11 19:25 — Session start

- The repo held only `neon-wave-synth-…zip`: a Godot 4.5 project exported
  from Pillowfort, called "Neon Wave Synth". The request was to ship it as
  **Syntholiloquy**, both as a web app and as an Android APK.
- Set up the toolchain in the container:
  - Godot 4.5.2-stable editor and export templates, with SHA-512 checked
    against the official `SHA512-SUMS.txt`
  - Android SDK: build-tools 35.0.1 and platform android-35
  - JDK 21
- Baseline check: the original project runs 600 headless frames with no
  errors.

### 2026-12-11 19:30 — Baseline import (`d5a8607`)

- Committed the zip contents unmodified, so later diffs show exactly what
  changed.
- Dropped the editor cache (`.godot/`) and the zip from the tree. The zip is
  still in `main`'s history.

### 2026-12-11 19:56 — Platform work (`a7a933a`)

What the Pillowfort export assumed, and what replaced it:

| Area | Before | After |
| --- | --- | --- |
| Storage | `window.pillowfortGodotBridge` from the Pillowfort host page; silently no-op elsewhere | Web: the shell page provides the same bridge on `localStorage` (prefix `syntholiloquy:v1:`). Native: a local backend in `user://pillowfort_storage.json` with the same limits (64 KB/key, 64 keys, 256 KB), atomic writes, and auto-save on pause/back/close/blur |
| MIDI/WAV export | browser download only; native wrote to `user://` with no feedback | `ExportSink`: web download; Android writes to `Download/Syntholiloquy/…` with app-dir and `user://` fallbacks, and the status line says where |
| Audio | generator streams played as web "samples" (console warnings, inherited bug) | `PLAYBACK_TYPE_STREAM` on both engines, plus an underrun counter |
| Sensors | Godot 4.5 disables them by default, so tilt control was dead | accelerometer, gravity and gyroscope enabled |
| Page shell | none | branded boot screen, tap-to-start audio unlock, fullscreen and landscape lock on phones, a rotate hint, an error card, CSP, a PWA, and `window.syntholiloquy.diagnostics()` |
| Telemetry | none | `AppTelemetry`, covering session, health, errors (via the Godot 4.5 `Logger`), exports and lifecycle. Web events go to the page and native events to rotated JSONL. Nothing leaves the device by default |
| Branding | Pillowfort defaults | the mark (bubble ring + swelling sine), with all icon sizes rendered from SVG: web, PWA, Android adaptive and monochrome, and an OG card |

Export presets:

- **Web:** single-threaded build, so no COOP/COEP headers are needed and any
  static host works.
- **Android:**
  - prebuilt template (no Gradle), arm64-v8a and armeabi-v7a
  - minSdk 24, target 35, landscape
  - no permissions, audio app category
  - v2 and v3 signing

### 2026-12-11 20:00 — Docs, CI, red-team fixes

Docs:

- README
- THIRD_PARTY_NOTICES
- PRIVACY
- DEPLOYMENT
- VISUAL_CODEX_ENTRY: a proposed entry for the visual codex, since that skill
  is not available in this session
- this log

Screenshots in `docs/screenshots/`, captured by the verifier with `--shots`.

CI (`build.yml`):

- Every run: Godot toolchain (cached and SHA-512 checked) → headless tests →
  web build and Chromium verify → Android build.
- On `v*` tags only:
  - GitHub Release assets
  - Hugging Face Space deploy, if the `HF_TOKEN` secret exists
  - the APK is published only when its certificate SHA-256 matches the
    release key

Fixes found while checking the work:

- Build output under `build/` was being imported into the APK. Fixed with
  `.gdignore` files for `build/`, `platform/`, `docs/` and `deploy/`, plus
  export filters. The APK went from 56.3 to 55.2 MB with no stray files.
- Dropped the x86_64 ABI. The APK went from 81.7 to 55.2 MB, and phones and
  ARM Chromebooks are unaffected.
- The waveform on the start screen was cut off by its dash length. Fixed with
  `pathLength="1"`.
- The OG card's fonts did not load, and its title overflowed.
- The verifier used zero-length taps on phones, which play no sound. It now
  holds touches through the DevTools protocol.
- README key map corrected against the code:
  - `A`–`K` play notes on Synth
  - launch pads are `1–4 / Q–R / A–F / Z–V`
- Release job: if the APK is debug-signed (no keystore secret), it warns and
  publishes nothing instead of failing. A wrong key fails the job.

Checks on the final tree:

- `godot -s res://tests/run_tests.gd`: **27 passed, 0 failed**.
- `node tools/verify/verify_web.mjs` (Chromium, 1x): **20 passed, 0 failed**.
  - Desktop:
    - engine at the start gate in 3.5 s
    - synth peak 0.111
    - drums 0.358
    - launch pads 0.113
    - MIDI download `syntholiloquy_live_118bpm_01.mid` (741 bytes, valid
      `MThd`)
    - patch persisted across reload (4750 bytes)
    - no CSP violations, no console errors, service worker registered
  - Phone landscape: held-touch peak 0.122.
  - Phone portrait: rotate hint shown, held-touch peak 0.147.
- APK checks:
  - `apksigner` v2+v3 verified; cert `CN=Syntholiloquy, OU=Android,
    O=Domusgpt`, SHA-256 `7f795abb…d336d980`
  - `aapt2` reports:
    - package `com.domusgpt.syntholiloquy`, versionCode 1, versionName 1.0.0
    - minSdk 24, target 35, label Syntholiloquy
    - native code arm64-v8a and armeabi-v7a
    - no `uses-permission`, `allowBackup=false`

### 2026-12-11 20:12 — CI on GitHub: all green (`5467c93`)

- Run 48865821354:
  - Godot toolchain, headless tests and Android build: passed
  - web build plus Chromium verify: 20/20 on the GitHub runner
  - release and deploy-space: skipped (not a tag)

### 2026-12-11 20:13 — GitHub Release refused; the Space hosts the APK (`b505b98`)

- `POST /releases` returned 403: "Creating, editing, or deleting releases is
  not permitted for this session type."
- So the Hugging Face Space became the primary APK host:
  `download/Syntholiloquy.apk`, linked through `resolve/main`.
- Changes for this:
  - the start screen, README, Space card and DEPLOYMENT now point there
  - the CI `deploy-space` job ships the APK when it carries the pinned
    release certificate
  - the `.sha256` file names the bare file, so `sha256sum -c` works

### 2026-12-11 20:14–20:37 — Deploy 1.0.0 to the Space

Builds ran in an HF sandbox on the owner's account, because this container
holds no HF token.

- **Toolchain:** Godot 4.5.2 checked against SHA-512; JDK 21; Android
  build-tools 35.0.1.
- **Signing key transfer:** the keystore was encrypted to a one-time
  RSA-4096 key generated inside the sandbox (RSA-OAEP-SHA256 wrapping
  AES-256). Hashes matched after decryption. The key was shredded right
  after signing, and the sandbox was terminated.
- **Builds at `b505b98`:** tests 27/27, then web and APK. The APK's
  certificate matches the pinned release key.
- **Upload:** the first attempt was refused because the Space card's
  `short_description` was over 60 characters. After shortening it, the
  upload became Space commit `0861a6c`.
- **Live checks:**
  - The root URL redirected to huggingface.co for about a minute after the
    upload, then served the app.
  - `verify_web.mjs --url` against the live Space: **20/20**.
  - The app boots inside the huggingface.co Space page (iframe), and its
    APK link is present.
  - The APK downloaded from the live URL passes `sha256sum -c`, and its
    certificate matches.

### 2026-12-11 20:40–21:05 — AIR CAM in the APK; verifier made deterministic (`50fce8d`, 1.1.0)

**Why AIR CAM did nothing in the APK.** The original code used only the
browser camera API (`getUserMedia`), so native builds fell straight back to
touch, and the APK declared no camera permission.

The fix uses Godot 4.5's `CameraServer`, which on Android is Camera2 through
the NDK. I checked this against the 4.5.2 source and the export template:

- **Permission:** `CAMERA` is requested only when AIR CAM is turned on.
  Denial, no camera, no frames and disconnects each fall back to touch with
  a clear status message.
- **Camera mode:**
  - front camera preferred
  - smallest YUV mode whose width is a multiple of 64, because 4.5 copies
    the Y plane without row padding
  - the feed's sensor rotation is applied
- **Frames:**
  - read back through `CameraTexture.get_image()` (GLES path:
    framebuffer + `glReadPixels`)
  - reduced to the same 24×18 brightness grid
  - one motion analysis now serves both web and native
- **Lifecycle:** the camera is released on app pause and reopened on resume.
- **Telemetry:** a new `air_cam` event (state, source, camera mode).

Verifier flakiness, measured rather than guessed:

- **Launch pads:** they are bar-quantized, so the check now listens across
  two bars.
- **Drums:** an instrumented run showed hits reaching the output 1.0–1.75 s
  after the key press under SwiftShader (about 10 fps). The old 1.6 s
  window could end before any sound. The window is now 3.6 s. On real
  hardware the latency is about the 0.2 s buffer lead.
- **Tabs:** a new `view_changed` telemetry event lets the verifier confirm
  which tab is active before each audio check.
- **AIR CAM:** a new check on Chromium's fake camera (live + theremin peak).
- **URLs:** an explicit `…/index.html` URL is no longer mangled.

Version 1.1.0 (versionCode 2). The APK now declares `CAMERA` only.

Checks:

- headless **42/42**
- Chromium **25/25**, twice in a row
- web AIR CAM on the fake camera locks on and plays (peak 0.36–0.38)

Not verifiable here, so it needs a phone:

- native AIR CAM on a real camera
- whether the image is upright (0° and 180° are covered by tests, and are
  the cases for this landscape-locked app)
- `aapt2` warns about `mipmap/themed_icon`, an unused entry in Godot's
  prebuilt template. The launcher uses `mipmap-anydpi-v26/icon.xml`, which
  is present.

### 2026-12-11 21:25–21:50 — Deploy 1.1.0 to the Space (`50fce8d`)

Same sandbox route as 1.0.0: a fresh one-time transfer key, and the keystore
shredded after signing.

- **Sandbox:**
  - tests 42/42
  - APK release-signed (certificate matches), versionCode 2 / 1.1.0
  - the only permission is `CAMERA`
- **Upload:** Space commit `4ea147d`. The sandbox was terminated.
- **Live checks:**
  - `version.json` reports 1.1.0 / `50fce8d`.
  - The APK downloaded from the live URL passes `sha256sum -c` (`83a1e282…`)
    and its certificate matches.
  - `verify_web.mjs --url https://gen-rl-millz-syntholiloquy.static.hf.space/`:
    **25/25**, including AIR CAM on the fake camera (theremin peak 0.397).
- **GitHub CI** on `50fce8d` (run 48875067998): **success**.

The 1.0.0 → 1.1.0 update installs over 1.0.0 because both are signed with
the same key and versionCode increased.

## 2026-12-12 20:30 UTC · 1.2.0: upstream v2, MIC on Android, ASK AI

Request: deploy the new upstream zip as Syntholiloquy (web + APK); then "give
this the LLM, don't facade". Backend chosen by the owner: HF Inference.

- **Upstream v2** imported unmodified on `vendor/upstream-v2` (`46bfc97`,
  zip sha256 `4f8ed013…ca1ae`) and merged (`406b0bc`). All platform work
  merged cleanly: branding, storage, telemetry, AIR CAM, audio health.
- **MIC sync on Android.** Upstream only had a browser path
  (`getUserMedia`). Added native capture: `AudioStreamMicrophone` on a
  muted analysis bus, `RECORD_AUDIO` flow, release on pause. Godot's
  analyser reads 0.5·A for a sine and the browser's 0.21·A, so native dB get
  −7.535 dB to share the web thresholds; verified through the real audio
  pipeline (0.935 vs 0.935). Input enabled for Android only.
- **AI bridge.** `window.SyntholiloquyLLM` + alias `NeonWaveLLM`. Godot 4.5
  discards JavaScriptBridge callback return values (engine bug), so results
  are also left in `.lastResult`. No JS facade. postMessage replies go to the
  sender's origin. Fixed upstream's `"UP_DOWN"` examples (the app resolves
  them to UP).
- **ASK AI (new).** Prompt box + idea chips in AI BRIDGE.
  `AiPatchClient` posts {prompt, state} to Syntholiloquy AI
  (`deploy/ai-proxy`, FastAPI on an HF Docker Space). The service builds its
  prompt from `schema.json` (exported from the app, drift-checked by the
  test suite), calls HF Inference Providers, and validates every command
  (exact enum names, ranges, nested-group flattening, 12-command cap).
  Rate limits per client and per day, origin allow-list, no request text in
  logs or telemetry (`ai_request`). Android gains `INTERNET`.
- **Model choice, measured live through the real proxy code**:
  reasoning models spent the old 700-token cap on thinking
  (`finish_reason: length`, no JSON). With `reasoning_effort: low` and a
  2000-token cap: gpt-oss-120b 1.2 s, GLM-5.3-Flash 3.5 s, Llama-3.3-70B
  1.1 s (weaker patches), Qwen3.8-27B 4.1 s. Chain: gpt-oss-120b →
  GLM-5.3-Flash → Llama-3.3-70B.
- Tests: headless 74/74 (adds a local fake HTTP service for the real
  HTTPRequest path with the wake-up retry, the modal apply path and schema
  drift); proxy pytest 31/31, now a CI job.

### 1.2.0 deployed (2026-12-12, before 21:00 UTC)

- Signed in the HF sandbox at `82cf91a`: APK sha256 `6cd84f76…6e894e67`,
  release certificate SHA-256 `7f795abb…ad336d980`, versionCode 3,
  targetSdk 35, permissions CAMERA, INTERNET, RECORD_AUDIO.
- Uploaded to `gen-rl-millz/Syntholiloquy` (Space commit `c4e48072`).
  `version.json` reads 1.2.0 / `82cf91a`; the hosted APK matches.
- AI service `gen-rl-millz/syntholiloquy-ai` running; `/health`
  configured. From the app origin: 200 in 1.9 s with a valid patch; a
  foreign origin gets 403; rate limit holds against forged
  `X-Forwarded-For` (7 × 200, then 429).
- `verify_web.mjs --url https://gen-rl-millz-syntholiloquy.static.hf.space/`:
  **33/33**, including ASK AI end to end (4.9 s, 2 commands applied, state
  changed).
- The AI Space secret is a forwarded token that expires
  2026-12-13 03:09 UTC. The owner must replace it with their own
  fine-grained token ("Make calls to Inference Providers").

## 2026-12-12 21:17 UTC · 1.2.1: MIC follows tempo and key correctly

Question from the owner: where is the mic function that changes key and BPM
to the music? (The MIC button, top right; its pill has TRACK / APPLY /
RE-CAL.) Checking it against generated music found it wrong:

| Track | 1.2.0 at 60 fps | 1.2.0 at 20 fps | 1.2.0 at 9 fps | 1.2.1 |
| --- | --- | --- | --- | --- |
| 124 BPM | 122–130 | 104–113 | 180 | 123–124 (60, 22–29 fps web) |
| 140 BPM | 70 (half) | 70 | 120–172 | 138–139 |
| 97 BPM | 90–100 | 90–96 | 93 | 96–97 |
| Key, A minor song | A min ↔ E Phrygian | – | E minor | A minor, one lock |

Causes and fixes (`scripts/mic_audio_analyzer.gd`):

- **Frame-rate-bound onset clock.** Onsets were written once per frame but
  read as 30 Hz, so tempo scaled with frame rate (9 fps → 180 BPM). They now
  sit on a 30 Hz time grid whatever the frame rate.
- **Tempo from one integer lag.** At 30 Hz one lag step is ~8 BPM near 120.
  Replaced with a comb over the onset autocorrelation: each candidate tempo
  (60–190 BPM, 0.5 steps) scores the mean autocorrelation at 1–8 beat
  periods (fractional lags), window 8 s, onsets smoothed (σ 66 ms).
  Octave choice: comb strength × log-normal prior at 120 BPM (½ octave).
- **No rhythm test.** A tempo counts only when the two halves of the window
  agree with each other and the whole (random onsets: ~4%, music: ~60%)
  and the comb peak stands out; the last three accepted estimates must
  agree within 4%.
- **Low frame rates alias.** Below ~13 analysed frames a second the beat's
  harmonics alias into the tempo range (110 BPM read as 116). Tempo is
  then held and the pill says "TEMPO NEEDS 15+ FPS"; key still works.
- **Key followed the current note or chord** (owner: "it's changing key to
  the current note; read the sets of notes and decide the key"; "songs
  don't usually change key much"). The chroma window was ~2.4 s and window
  leakage smeared each note into its neighbours; one held D note locked
  D MAJ, because its own harmonics (A, F#) look like a D major chord. Now:
  - the key comes from the notes heard over ~15 s (spectral peaks only),
    scored against every key's scale, not from the latest sound;
  - **pitch variety gate**: the chroma must spread over at least 6
    effective pitch classes (exp of its entropy). A held note reads 3.9, a
    song 9–11, so a note or drone never sets a key;
  - **sticky lock**: moving to a different set of notes needs the best
    major/minor reading to beat the locked key by 0.05, net over 16
    evaluations (~8 s or more), while the last ~3 s also pass the variety
    gate. Evidence is counted per set of notes (D MIN and A PHRYG are one
    set) and leaks rather than resets;
  - within the same notes, the tonic may move (A PHRYG → D MIN after a key
    change) only after holding ~5 s of varied music; a mode name must beat
    the plain major/minor reading by 0.10;
  - RE-CAL clears everything at once for a new song.
- Whole-BPM changes reach the synth (the 1.2 BPM threshold left it 1 BPM
  off). Tempo work alternates halves / whole between frames: ~1.1 ms a
  tick here.

Method: recorded the analyzer's own onset stream from the app (5 tempos ×
6 frame rates, 22 s each), prototyped offline, chose the lock gate by a
sweep (median first lock 6.9 s, 96% of readings within ±1.5 BPM at
≥15 fps; fewest false locks on random onsets), then ported.

Checks:

- Headless **89/89**: tempo within 2 BPM of the tempo as played (the
  headless audio clock runs x0.986–0.995 depending on the machine, now
  measured) for 124 @ 60 fps, 97 @ 20 fps, 140 @ 60 fps; 9 fps withholds
  tempo and says so; an A minor song locks **A MIN** exactly, once, at
  every frame rate; one held D sets no key; A minor song then a held D for
  10 s stays A MIN; a song that moves A minor → D minor is followed to
  **D MIN** (the hardest case: the keys share 6 of 7 notes).
- Web build in Chromium with a fake microphone playing seamless loops:
  124 BPM → 124, A MIN, steady for 45 s; 97 BPM → 97 (synth BPM 97) at
  15 fps; 1280×720 under software rendering (10 fps) → key A MIN, "TEMPO
  NEEDS 15+ FPS"; a held D note → no key, no tempo, synth untouched.
- Not checked: a real room through a phone microphone.


### 2026-12-12 22:05–22:25 UTC · 1.2.1 deployed (`1f13110`)

- CI on GitHub green for `b20ffa0`, `0ac362e` and `1f13110`
  (run 49030965715).
- Signed in the HF sandbox at `1f13110` (keystore sent as a one-time
  RSA-OAEP-wrapped ciphertext, shredded on both sides after use; sandbox
  terminated): headless **89/89** on that machine, proxy pytest 31/31,
  APK sha256 `5d935c85…ed994376c1`, release certificate SHA-256
  `7f795abb…ad336d980`, versionCode 4 / 1.2.1, targetSdk 35, permissions
  CAMERA, INTERNET, RECORD_AUDIO, arm64-v8a + armeabi-v7a.
- Uploaded to `gen-rl-millz/Syntholiloquy` (Space commit `9c805cc8`).
  Live `version.json` reads 1.2.1 / `1f13110`; the hosted APK's sha256
  matches the build.
- `verify_web.mjs --url https://gen-rl-millz-syntholiloquy.static.hf.space/`:
  **33/33** (ASK AI end to end: 1 command applied, 3.3 s).
- Live MIC check (Chromium, fake microphone, the live URL):
  - A minor loop at 124 BPM, 19–23 fps: **124 BPM, A MIN** from 6 s,
    steady to 36 s; the synth's BPM and KEY follow (124, A / MIN).
  - Same loop at 11–12 fps: A MIN from 6 s; tempo held with "TEMPO NEEDS
    15+ FPS".
  - One held D note for 24 s: no key, no tempo, synth untouched.
- AI service `/health`: configured, three-model chain. Its token still
  expires 2026-12-13 03:09 UTC (see the 1.2.0 entry).

## 2026-12-12 23:51 UTC · 1.2.2: typing into text fields on phones

Owner report: "When I type nothing goes into the input bar."

What was wrong:

- With a mouse and keyboard (desktop browser) typing works; checked first.
- On a phone it does not. The app's text fields (MOOD, ASK AI, preset
  search and name, pad label, the AI JSON editor) are drawn by the engine
  inside its canvas. In a mobile browser the engine routes text through a
  hidden 1 px editable element that it re-focuses every 100 ms. Phone
  keyboards type through composition and autocorrect, which that path
  loses, and iOS opens no keyboard for it at all. (The engine's optional
  "virtual keyboard" mode focuses a hidden input from its frame loop,
  outside the tap, which iOS also ignores.)
- On a phone held in landscape the keyboard also covers the lower half of
  the screen, where the MOOD bar is, so you cannot see what you type.

Fix (`app/touch_text_entry.gd`, new autoload, plus `#text-entry` in
`platform/web/shell.html`):

- A touch on any text field opens a text sheet pinned to the top of the
  screen, above the keyboard: the field's name, ✕, the input, and an action
  button named for what Enter does (MORPH, ASK, SAVE, SET, DONE).
- Web: the input is a real HTML `<input>` / `<textarea>`, so the phone's
  own keyboard, autocorrect, composition, paste and selection work.
  Android app: the engine's own field in the same layout, sized in dp.
- Typed text goes into the field live (`text_changed`, so preset search
  filters as you type). Enter / the action button commits and submits the
  field (`text_submitted`: MOOD morphs, ASK AI asks, a preset name saves);
  a tap outside keeps the text without submitting; ✕ / Escape restores the
  original.
- Mouse and hardware keyboard: unchanged, no sheet. While input is touch,
  canvas text fields do not take keyboard focus, so the engine never
  starts its hidden keyboard path behind the sheet. A field's own × still
  clears it on touch. ASK AI's "describe a sound first" now opens the sheet
  on touch instead of focusing the canvas field.
- Found while testing: Chromium culled the canvas behind an opaque,
  scrolling textarea at the wrong position (a see-through hole under the
  JSON sheet). The sheet's inputs use a 96% background, which avoids it.
- Telemetry: `text_entry` (open / commit / close / cancel, field, web or
  native, character count; never the text). Documented in PRIVACY.md.
- Reusable pattern recorded in docs/VISUAL_CODEX_ENTRY.md ("Text entry
  sheet").

Checks:

- Headless **112/112** (23 new): a finger tap opens the sheet and the
  canvas field gets no focus; the sheet spans the top; typing mirrors per
  keystroke; Enter submits MOOD and the morph runs; Escape restores; a tap
  outside keeps without submitting; the field's × clears; `focus_field()`
  opens the sheet on touch; a drag across a field does not open it; a
  TextEdit gets a multi-line sheet; a real
  mouse restores normal focus and hardware typing; telemetry has a length
  and never the text; no engine errors.
- Local web build in Chromium as a Pixel 7 in landscape (touch):
  - MOOD: "dreamy " typed plus "rain" composed the way Gboard does it
    reaches the field (11 characters), Enter → MORPH changes the patch;
    ✕ restores the previous text.
  - ASK AI: prompt typed in the sheet → ASK → the live AI service answered
    and 2 commands were applied.
  - JSON editor: multi-line sheet; the read-only state view opens nothing.
  - Preset search filters as you type ("acid" → 6 presets); a preset named
    on the phone saved ("My Phone Patch").
  - Desktop: mouse click + keyboard into MOOD morphs, no sheet.
- `verify_web.mjs` (local build) **37/37**, 4 of them new typing checks.
- Not checked: a real phone keyboard (Gboard, Samsung, iOS) and the Android
  app's sheet on a device.

## 2026-12-13 02:15 UTC · 1.2.2 deployed (`df27e0e`)

Built in a fresh Hugging Face sandbox from commit `df27e0e`, the same path
as 1.2.1: Godot 4.5.2 and its export templates checked against the
release SHA-512 sums, JDK 21, Android build-tools 35.0.1.

- Headless tests in the sandbox: **112 passed, 0 failed** (they gate the build).
- APK: release-signed (cert SHA-256 `7f795abb…d980`, v2 + v3 schemes),
  `com.domusgpt.syntholiloquy` versionCode 5 / 1.2.2, targetSdk 35,
  CAMERA / INTERNET / RECORD_AUDIO, arm64-v8a + armeabi-v7a,
  sha256 `25d0fc14…651b`.
- The signing keys went to the sandbox the same way as before (a one-time
  key wrapped to the sandbox's RSA key) and were shredded there after
  signing; the transfer files were shredded on both sides. The sandbox is
  terminated.
- Space commit `fa01f466`. Live `version.json`: 1.2.2, build `df27e0e`.
  The APK downloaded from the live URL hashes to `25d0fc14…651b`.
- `verify_web.mjs` against the live URL: **37/37** (typing on a phone,
  ASK AI end to end in 3.0 s, MIC, AIR CAM, MIDI export, no CSP or console
  errors).
- Phone typing check against the live URL (Pixel 7 landscape, touch):
  **13/13**. A tap on MOOD opens the sheet with the keyboard on its input;
  typed plus composed "dreamy rain" reaches the engine (11 characters);
  Enter runs MORPH; ✕ restores; desktop mouse and keyboard are unchanged.
- GitHub CI green for `df27e0e` (run 49042788045).
- Still open: a real phone keyboard (Gboard, Samsung, iOS) and the Android
  app's native sheet on a device.
- The ASK AI service runs on a forwarded token that expires
  2026-12-13 03:09 UTC. After that the owner must set a fine-grained token
  ("Make calls to Inference Providers") as the Space secret `HF_TOKEN` on
  `gen-rl-millz/syntholiloquy-ai`.
