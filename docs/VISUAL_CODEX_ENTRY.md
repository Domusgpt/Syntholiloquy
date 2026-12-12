# Visual codex entry: "Neon Void" instrument style

A reusable style spec taken from Syntholiloquy, written to be added to the
team's visual codex / agent visual style guide. It covers dark, glowing,
music-and-tool UIs (synths, visualizers, WebGL/WebGPU instruments, Flutter
audio apps).

## Tokens

| Token | Value | Use |
|---|---|---|
| `void` | `#05040F` | page / splash background, Android adaptive-icon background base |
| `void-2` | `#0B0A24` | raised fields, radial-gradient centre |
| `cyan` | `#1AEBFF` | primary accent, active state, focus glow |
| `violet` | `#8A5CFF` | secondary accent, gradient midpoint |
| `magenta` | `#FF3DB8` | tertiary accent, record/alert-adjacent highlights |
| `ink` | `#E6F7FF` | primary text on void |
| `muted` | `#8D9BC4` | secondary text, captions |
| signature gradient | `linear-gradient(90deg, cyan, violet 55%, magenta)` | wordmarks, progress fill, icon ring |
| ambient fields | violet `rgba(110,60,220,.20)` at left, teal `rgba(14,120,140,.20)` at right, radial | backgrounds (never flat black) |

## Type

- Display: **Chakra Petch Bold**, uppercase, tracking `0.10–0.22em`, with the
  signature gradient clipped to the text.
- Labels and data: **Space Mono Bold**, uppercase or sentence case, tracking
  `0.04–0.08em`, `muted` colour.
- UI body inside the app: Noto Sans Bold, with Symbols 2 / Emoji fallbacks.
- All OFL-licensed. Ship the `OFL.txt` with the fonts.

## Glow

- One soft glow per element: `drop-shadow(0 0 18px rgba(26,235,255,.35))`.
- In SVG, the stroke gets `feGaussianBlur stdDeviation 5–9` merged under the
  source. Engines that drop SVG filters (Godot's ThorVG) should get the PNG.
- Pulsing calls to action: box-shadow breathing at 2.4 s. Respect
  `prefers-reduced-motion` and drop all looping animation.

## Iconography

- Mark construction: a rounded tile in `void` with a violet top-left radial
  and a teal bottom-right radial; a 22 px gradient stroke ring; an 17 px
  inner glyph stroke. Round caps and joins everywhere.
- Android adaptive icons: the foreground mark is scaled to 0.70 of the
  432 px canvas, so the farthest point stays inside the 66 dp safe circle.
  Provide a **monochrome** variant (white strokes, no filters) for
  themed icons.
- Render every raster from one SVG master with a script (see
  `tools/branding/render_icons.mjs`). Never hand-export.

## Loader / start-gate pattern (web)

1. Full-bleed `void` field with the ambient radials and a slow conic aura (14 s).
2. Mark draws on with `pathLength="1"` dash animation (1.6 s).
   Normalising the path length avoids truncated strokes.
3. Gradient wordmark, mono tagline, 6 px pill progress bar with a glowing
   fill, and byte progress ("Loading 12.3 / 41.0 MB").
4. On ready: one pill CTA ("TAP TO PLAY"). The tap is the user gesture that
   unlocks audio, fullscreen and orientation lock.
5. Secondary links as quiet mono pills; errors as an inline alert card with
   a reload action.

## Text entry sheet (touch, canvas apps)

For any app that draws its own text fields in a canvas (Godot, WebGL, WebGPU),
where a phone's on-screen keyboard cannot type into them reliably and, in
landscape, covers the lower half of the screen.

1. A touch on a field opens a sheet pinned to the top edge (inside the safe
   area): small cyan display-type title (the field's name), ✕ cancel, the
   input, one solid cyan action pill named for what Enter does (MORPH, ASK,
   SAVE, DONE). Under it, a `void` scrim at 62%.
2. On the web the input is a real `<input>` / `<textarea>` (17 px system UI,
   so iOS does not zoom), with `enterkeyhint` and `inputmode` set from the
   field. On native it is the engine's own field in the same layout, sized in
   dp so it stays finger-sized at any stretch scale.
3. Text mirrors live into the canvas field. Enter / action = commit and
   submit, scrim tap = keep without submitting, ✕ / Escape = restore.
4. Mouse and hardware-keyboard use goes straight to the field; only touches
   open the sheet. While input is touch, canvas fields do not take focus, so
   the engine never starts its own hidden keyboard path behind the sheet.
5. Keep the input's background slightly translucent (`rgba(…, 0.96)`):
   Chromium culled the canvas behind an opaque, scrolling textarea in the
   wrong place.

Reference: `app/touch_text_entry.gd` + `#text-entry` in
`platform/web/shell.html` (Syntholiloquy 1.2.2).

## Reuse checklist

- [ ] Background is a field (radials), not flat black
- [ ] Exactly one accent glow per focal element
- [ ] Display type gradient-clipped; data type mono
- [ ] Reduced-motion fallback
- [ ] Icon set rendered from the master by script, monochrome included
- [ ] Canvas text fields open the touch text sheet on phones
- [ ] Contrast checked: `ink` on `void` 18.5:1, `muted` on `void` 7.4:1 (both pass WCAG AAA for body text)
