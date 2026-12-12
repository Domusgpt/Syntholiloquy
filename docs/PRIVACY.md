# Privacy and telemetry

Syntholiloquy collects **runtime diagnostics only**. With the shipped
configuration diagnostics never leave the device. The one feature that sends
data off the device is **ASK AI**, and only when you use it (see below).

## What is recorded

`app/telemetry.gd` (the `AppTelemetry` autoload) records these events, schema 1:

| Event | Contents |
|---|---|
| `session_start` | app version, platform, engine version, renderer, GPU name, screen and window size, touch support, UI language, audio mix rate and output latency |
| `health` (every 15 s) | frames per second, process time, static memory; for each audio engine (synth, drums): underruns since the last sample, adaptive buffer lead, playing state |
| `engine_error` | engine/script error or warning: file:line, function, first 200 characters of the message (at most 40 per session) |
| `view_changed` | which view was opened (`synth`, `beat`, `seq`, `launch`) |
| `air_cam` | AIR CAM state (`live`, `denied`, `unavailable`, `no_frames`, `disconnected`), source (`web` or `native`), and on Android the camera mode used (e.g. `320x240 YUV_420_888`) |
| `mic_sync` | MIC sync state (`listening`, `off`, `denied`, `unavailable`) and source (`web` or `native`) |
| `ai_bridge_used` | once per session, when the AI bridge first runs a command; whether the web API is active |
| `ai_request` | an ASK AI request finished: success, time taken, number of commands, error kind, attempts. Never the request text |
| `text_entry` | the touch text sheet opened or closed (`open`, `commit`, `close`, `cancel`), which field (`mood`, `ask ai`, …), `web` or `native`, and the number of characters. Never the text |
| `file_exported` | file extension, size, where it was saved (`download`, `shared`, `app`, `user`) |
| `app_paused`, `app_resumed`, `session_end` | lifecycle and session length |

The web page adds host-side events: `audio_context`, `audio_state`,
`engine_started` (load time), `start_tap`, `page_error`, `page_rejection`,
`storage_error`, `missing_features`.

**Never recorded:** audio, performances, MIDI, presets or patch contents,
typed text (the MOOD box, the ASK AI box), camera frames, microphone audio,
motion-sensor values, names,
accounts, IP-derived data, advertising IDs, or any stable identifier. Each
launch gets a fresh random 64-bit session id.

## Where it goes

| Build | Sink | Leaves the device? |
|---|---|---|
| Web | in-page ring buffer (last 200 events), readable in the browser console with `syntholiloquy.diagnostics()` | Only if the page is built with a `TELEMETRY_ENDPOINT` **and** the browser sends neither Do Not Track nor Global Privacy Control. The shipped build has no endpoint. |
| Android / desktop | `user://telemetry/events.jsonl` in app-private storage, rotated at 256 KB with one backup | Never. Native builds contain no upload code. |

To turn telemetry off in a native build, pass the user argument `--no-telemetry`.

## ASK AI

When you press **ASK AI** (in the AI BRIDGE panel), the app sends your
request text (at most 500 characters) and the synth's current settings (key,
scale, tempo, oscillator, filter, effects, LFO, arpeggiator and chord-memory
values; no audio, recordings, presets library or personal data) to
**Syntholiloquy AI** (`gen-rl-millz-syntholiloquy-ai.hf.space`, source in
`deploy/ai-proxy/`). That service passes them to an open model through
Hugging Face Inference Providers to make the patch, and returns synth
commands. The provider sees the request and settings for the time it takes to
answer. Syntholiloquy AI stores neither: its logs hold a request id, a salted
hash of your address that changes when the service restarts, sizes, timings
and the outcome. Nothing is sent until you press ASK AI or tap an idea.

## Local data the app keeps

| Data | Web | Android |
|---|---|---|
| Current patch, user presets, favourites | `localStorage` keys prefixed `syntholiloquy:v1:` (limit 256 KB) | `user://pillowfort_storage.json` plus the original `user://*_v1.json` files |
| Exported MIDI / WAV | browser download | `Download/Syntholiloquy/{midi_exports,stem_exports}` (or the app's own external folder) |

Clear web data with `syntholiloquy.resetStorage()` in the console or by
clearing site data. On Android, uninstalling the app removes everything
except exports in `Download/`. Android backup is disabled
(`allowBackup=false`).

## Permissions

- **Camera (AIR CAM), web and Android:** asked for only when you turn on
  AIR CAM in THEREMIN mode, never at launch. Each frame is shrunk in memory
  to a 24×18 brightness grid, and the motion between two grids steers pitch
  and volume. Frames are never recorded, stored or sent. On Android the
  camera is released when the app goes to the background or AIR CAM is
  turned off. If you deny the permission, AIR CAM falls back to touch.
- **Microphone (MIC sync), web and Android:** asked for only when you turn
  on MIC. The sound is analysed in memory into a 12-note chroma profile, an
  onset envelope and a level to follow the key and tempo of the music; it is
  never recorded, played back, stored or sent. On Android the analysis runs
  on a muted bus, and the microphone is released when the app goes to the
  background or MIC is turned off.
- **Android APK:** declares `CAMERA` (AIR CAM), `RECORD_AUDIO` (MIC sync),
  each asked for only when you turn the feature on, and `INTERNET` (ASK AI;
  a normal permission, granted at install). Motion sensors (tilt/gyro
  control) need no permission.
- **Web:** on iOS, tilt control asks for motion access when GYRO is used.
