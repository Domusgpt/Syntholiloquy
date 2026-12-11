# Third-party notices

Syntholiloquy is built with, and ships, the components below. Each remains
under its own license. This file is distributed with the web build
(`THIRD_PARTY_NOTICES.md` next to `index.html`) and lives in the source
repository root.

## Engine

| Component | License | Notes |
|---|---|---|
| [Godot Engine](https://godotengine.org) 4.5.2-stable (web and Android export templates) | MIT | Copyright (c) 2014-present Godot Engine contributors; (c) 2007-2014 Juan Linietsky, Ariel Manzur. Godot bundles further third-party libraries (FreeType, HarfBuzz, ICU, libogg/libvorbis, zstd, mbedTLS, Emscripten runtime and others), listed with their licenses in Godot's [`COPYRIGHT.txt`](https://github.com/godotengine/godot/blob/4.5.2-stable/COPYRIGHT.txt). |

## Fonts (SIL Open Font License 1.1)

The full OFL text is in [`assets/fonts/OFL.txt`](assets/fonts/OFL.txt) and is
copied to `fonts/OFL.txt` in the web build.

| Font | Use |
|---|---|
| Chakra Petch (Regular, Bold) | in-app display face; web loader and social card |
| Space Mono (Bold) | in-app mono labels; web loader |
| Noto Sans (Bold) | default UI font |
| Noto Sans Symbols 2 (Regular) | symbol fallback |
| Noto Emoji (Regular) | emoji fallback |

## Original project and runtime files

The instrument began as *Neon Wave Synth*, generated on the Pillowfort game
platform. `pillowfort/gamepad.gd` and `pillowfort/storage.gd` are Pillowfort
runtime singletons ("synced into games by Pillowfort");
`pillowfort/storage.gd` was extended here with a local backend.
`LICENSES.txt` is the notice file that came with the platform export and is
kept unchanged. It lists packages the platform may include (Phaser,
Three.js, Rapier, Godot). Of those, this application uses only Godot.

## Build and verification tools (not shipped)

Playwright and Chromium (Apache-2.0 / BSD-3-Clause) are used by
`tools/verify` and `tools/branding` at build time only.
Android SDK build tools (Android Software Development Kit License) sign and
verify the APK at build time.
