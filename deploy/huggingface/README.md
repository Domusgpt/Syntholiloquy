---
title: Syntholiloquy
emoji: 🎛️
colorFrom: indigo
colorTo: pink
sdk: static
app_file: index.html
pinned: true
license: other
short_description: Gesture synth, drums, sequencer and launch pads
thumbnail: https://gen-rl-millz-syntholiloquy.static.hf.space/og-card.png
tags:
  - music
  - synthesizer
  - audio
  - godot
  - webassembly
---

# Syntholiloquy

A gesture-driven neon synthesizer workstation: an expressive touch/mouse synth
surface (theremin, laser harp, XY pad, gyro tilt, AIR CAM), a drum machine, a
step sequencer, launch pads, chord memory, MIC sync (follows the key and tempo of the music it hears),
MIDI input, a chromatic tuner, live MIDI recording and WAV stem export.

**ASK AI:** open AI BRIDGE, describe a sound ("dark rolling techno bass at 126
bpm") and the synth patches itself, through
[Syntholiloquy AI](https://huggingface.co/spaces/gen-rl-millz/syntholiloquy-ai)
(open models on Hugging Face Inference Providers).

**Play full-screen:** https://gen-rl-millz-syntholiloquy.static.hf.space
(best on a desktop browser or a phone in landscape; headphones recommended).

**Android app (7.0+, arm64/armv7):** [download Syntholiloquy.apk](https://huggingface.co/spaces/gen-rl-millz/Syntholiloquy/resolve/main/download/Syntholiloquy.apk)
([SHA-256](https://huggingface.co/spaces/gen-rl-millz/Syntholiloquy/resolve/main/download/Syntholiloquy.apk.sha256)).
Release-signed. Camera and microphone are asked for only when you turn on AIR CAM or MIC; internet is for ASK AI. Signing certificate SHA-256
`7f795abb042e1d71a4e60c5a110b7997b7dff6780311ccad7d2d3dead336d980`.

**Source, build and deployment docs:** https://github.com/Domusgpt/Syntholiloquy

Built with Godot 4.5 (web export, single-threaded, no special headers needed).
Patches and favourites are saved in your browser's local storage. Diagnostics
stay on your device; ASK AI sends your request and the current synth settings
to the AI service only when you use it. See `docs/PRIVACY.md` in the source
repository.
