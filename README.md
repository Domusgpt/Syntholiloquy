<p align="center">
  <img src="assets/branding/icon_192.png" width="96" height="96" alt="Syntholiloquy icon">
</p>

<h1 align="center">Syntholiloquy</h1>

<p align="center">
  A gesture-driven neon synthesizer workstation: an expressive synth surface, drum machine, step sequencer and launch pads, with ASK AI patch design, MIC sync, MIDI input, live MIDI recording and WAV stem export.
</p>

<p align="center">
  <a href="https://gen-rl-millz-syntholiloquy.static.hf.space"><b>▶ Play in the browser</b></a> ·
  <a href="https://huggingface.co/spaces/gen-rl-millz/Syntholiloquy/resolve/main/download/Syntholiloquy.apk"><b>⬇ Android APK</b></a> ·
  <a href="https://huggingface.co/spaces/gen-rl-millz/Syntholiloquy">Hugging Face Space</a>
</p>

![Synth surface](docs/screenshots/synth.webp)

| Beat pad | Sequencer | Launch pads |
|---|---|---|
| ![Beat pad](docs/screenshots/beat-pad.webp) | ![Sequencer](docs/screenshots/sequencer.webp) | ![Launch pads](docs/screenshots/launch-pads.webp) |

## Features

- **Synth surface**: touch or mouse anywhere to play. Pitch runs across the
  surface and expression vertically, with multi-touch. Modes: theremin, laser
  harp, XY performance pad, drone, arpeggiator and chord modes, scale lock
  (free / pentatonic / minor / major / phrygian).
- **Sound design**: 164-patch browsable bank plus user presets and favourites;
  oscillators (sine, triangle, saw, square, FM), filter with envelope, two
  LFOs, chorus, reverb presets, tempo-synced ping-pong delay, sidechain,
  master tube drive and limiter. MORPH turns a typed mood into a patch.
- **Beat pad**: pattern drum machine (wave, house, break, trap, electro,
  ambient, techno, DnB), kits, swing, humanize, XY filter, tap tempo.
- **Sequencer and launch pads**: step sequencer with export, and a 16-pad
  launch matrix of chords, progressions and loops with bar quantize.
- **Capture**: live multi-track MIDI recording (synth, drums, pitch bend,
  CC) and stem export (lead / bass / drums / pads WAV + MIDI).
- **Motion**: tilt control on phones (gyro). AIR CAM (in THEREMIN mode) tracks
  your hand with the front camera, on the web and in the Android app: X sets
  pitch and Y sets volume.
- **ASK AI**: in AI BRIDGE, describe a sound in plain words and the synth
  patches itself. Requests go to Syntholiloquy AI (`deploy/ai-proxy/`, a
  Hugging Face Space), which asks an open model through HF Inference
  Providers and validates every command against the app's own schema. The
  bridge is also scriptable: `window.SyntholiloquyLLM` (alias
  `window.NeonWaveLLM`) and `postMessage` on the web.
- **Listening and MIDI**: MIC sync (the MIC button, top right) listens to the
  music around you and follows its key and tempo: TRACK keeps the synth's
  key/scale and BPM on the music, APPLY snaps them once, RE-CAL starts over
  (web and Android; tempo needs about 15+ fps). Chord memory (8 slots, voice
  leading, quantized triggering), Web MIDI / native MIDI input, chromatic
  tuner.

Typing on a phone or tablet: touch any text field (MOOD, ASK AI, preset
search and name, pad label) and a text box opens at the top of the screen,
above the keyboard; what you type goes into the field as you type, and the
keyboard's Enter runs it (MORPH, ASK, SAVE).

Keyboard: `A`–`K` play notes on Synth · `Tab` cycles Synth / Beat / Seq / Launch ·
`1`–`6` drums on Beat · `1–4 / Q–R / A–F / Z–V` the 16 launch pads ·
`F9` MIDI record · `F10` MIDI export.

## Platforms

| | Web | Android |
|---|---|---|
| Delivery | static Hugging Face Space (PWA, installable) | release-signed APK, served from the same Space (`download/`) |
| Requirements | WebGL 2 browser (Chrome, Edge, Firefox, Safari 16.4+) | Android 7.0+ (API 24), arm64 or armv7 |
| Saves patches | browser localStorage | app storage |
| Exports | browser downloads | `Download/Syntholiloquy/…` |
| Permissions | camera / microphone, asked only when AIR CAM / MIC is turned on | camera / microphone the same way; internet (ASK AI) |

## Build, test, deploy

```bash
godot --headless --path . -s res://tests/run_tests.gd   # 112 headless checks
./tools/build_web.sh                                    # -> build/web
node tools/verify/verify_web.mjs                        # Chromium E2E (audio metered, fake camera + mic)
./tools/build_android.sh                                # -> build/android/Syntholiloquy.apk
(cd deploy/ai-proxy && pytest -q tests)                 # AI service: validation, limits, CORS
godot --headless --path . -s tools/ai/export_schema.gd  # after changing the AI bridge schema
```

CI (`.github/workflows/build.yml`) runs all of the above on every push. Tags
`v*` deploy the Space (web build + APK) and publish a GitHub Release once the
signing and `HF_TOKEN` secrets are set. See
[docs/DEPLOYMENT.md](docs/DEPLOYMENT.md) for hosts, signing and the release
checklist.

## Architecture

Godot 4.5 (GL Compatibility renderer). The DSP runs in GDScript and streams
through `AudioStreamGenerator`s with an adaptive buffer lead. The original
game code is untouched apart from the fixes listed in the dev log. A thin
platform layer makes it run outside the Pillowfort host:

| Piece | Role |
|---|---|
| `platform/web/shell.html` | web host: branded loader, tap-to-play audio unlock, the `pillowfortGodotBridge` storage contract on localStorage, telemetry sink, CSP |
| `pillowfort/storage.gd` | storage singleton; adds a local JSON backend with the same limits and auto-save contract on native |
| `scripts/export_sink.gd` | single owner for MIDI/WAV output (download on web, `Download/` on Android) |
| `app/touch_text_entry.gd` | typing on touch screens: a touch on any text field opens a text sheet at the top of the screen (a real HTML input on the web), mirrored live into the field |
| `app/telemetry.gd` | privacy-first diagnostics (session, health, engine errors). See [docs/PRIVACY.md](docs/PRIVACY.md) |
| `scripts/ai_patch_client.gd` + `deploy/ai-proxy/` | ASK AI: in-app client and the FastAPI service (HF Docker Space) that turns a request into validated bridge commands |
| `tools/` | build scripts, Chromium verifier, icon/social-card renderer |

## Docs

- [docs/DEVLOG.md](docs/DEVLOG.md): timestamped development log
- [docs/DEPLOYMENT.md](docs/DEPLOYMENT.md): hosts, signing, releases
- [docs/PRIVACY.md](docs/PRIVACY.md): telemetry and local data
- [docs/VISUAL_CODEX_ENTRY.md](docs/VISUAL_CODEX_ENTRY.md): the "Neon Void" style spec for reuse
- [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md): engine, fonts and tool licenses

## License

The application code in this repository has no license file yet, so all
rights are reserved by the owner. Third-party components keep their own
licenses (see [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md)).
