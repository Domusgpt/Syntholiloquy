# Privacy and telemetry

Syntholiloquy collects **runtime diagnostics only**. With the shipped
configuration nothing leaves the device.

## What is recorded

`app/telemetry.gd` (the `AppTelemetry` autoload) records these events, schema 1:

| Event | Contents |
|---|---|
| `session_start` | app version, platform, engine version, renderer, GPU name, screen and window size, touch support, UI language, audio mix rate and output latency |
| `health` (every 15 s) | frames per second, process time, static memory; for each audio engine (synth, drums): underruns since the last sample, adaptive buffer lead, playing state |
| `engine_error` | engine/script error or warning: file:line, function, first 200 characters of the message (at most 40 per session) |
| `view_changed` | which view was opened (`synth`, `beat`, `seq`, `launch`) |
| `air_cam` | AIR CAM state (`live`, `denied`, `unavailable`, `no_frames`, `disconnected`), source (`web` or `native`), and on Android the camera mode used (e.g. `320x240 YUV_420_888`) |
| `file_exported` | file extension, size, where it was saved (`download`, `shared`, `app`, `user`) |
| `app_paused`, `app_resumed`, `session_end` | lifecycle and session length |

The web page adds host-side events: `audio_context`, `audio_state`,
`engine_started` (load time), `start_tap`, `page_error`, `page_rejection`,
`storage_error`, `missing_features`.

**Never recorded:** audio, performances, MIDI, presets or patch contents,
typed text (the MOOD box), camera frames, motion-sensor values, names,
accounts, IP-derived data, advertising IDs, or any stable identifier. Each
launch gets a fresh random 64-bit session id.

## Where it goes

| Build | Sink | Leaves the device? |
|---|---|---|
| Web | in-page ring buffer (last 200 events), readable in the browser console with `syntholiloquy.diagnostics()` | Only if the page is built with a `TELEMETRY_ENDPOINT` **and** the browser sends neither Do Not Track nor Global Privacy Control. The shipped build has no endpoint. |
| Android / desktop | `user://telemetry/events.jsonl` in app-private storage, rotated at 256 KB with one backup | Never. Native builds contain no upload code. |

To turn telemetry off in a native build, pass the user argument `--no-telemetry`.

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
- **Android APK:** declares `CAMERA` (for AIR CAM, above) and nothing else.
  Motion sensors (tilt/gyro control) need no permission.
- **Web:** on iOS, tilt control asks for motion access when GYRO is used.
