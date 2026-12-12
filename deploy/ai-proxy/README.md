---
title: Syntholiloquy AI
emoji: 🎛️
colorFrom: purple
colorTo: pink
sdk: docker
app_port: 7860
pinned: false
license: other
short_description: Natural-language patch service for Syntholiloquy
---

# Syntholiloquy AI

The service behind **ASK AI** in [Syntholiloquy](https://huggingface.co/spaces/gen-rl-millz/Syntholiloquy).
Describe a sound ("dark rolling techno bass at 126 bpm") and the synth patches itself.

```
POST /v1/patch   {"prompt": "<= 500 chars", "state": {current synth state}}
              -> {"ok": true, "say": "...", "commands": [...], "model": "...", "ms": 1830, "request_id": "..."}
GET  /health     -> {"ok": true, "configured": true, "models": [...], ...}
```

- An open model answers through Hugging Face Inference Providers (models in `AI_MODELS`,
  tried in order). The model's reply is never passed through as-is: every command is
  checked against `schema.json`, which is exported from the app (`tools/ai/export_schema.gd`)
  and kept in sync by the app's test suite. Unknown actions and parameters are dropped,
  numbers are clamped to their ranges and names are made exact.
- Limits: 500-character requests, 16 KB of state, 12 commands, 8 requests a minute and
  150 a day per client, 3000 a day in total (all configurable).
- Browsers may call it only from the Syntholiloquy site, huggingface.co and localhost;
  the Android app calls it directly.
- Privacy: the request text and synth state go to the inference provider to answer the
  request. Nothing is stored. Logs hold a request id, a salted hash of the client address,
  sizes, timings and the outcome, never the request text.

## Configuration

| Name | Kind | Default |
|---|---|---|
| `HF_TOKEN` | **secret**: a fine-grained token with "Make calls to Inference Providers" | (required) |
| `AI_MODELS` | variable | `openai/gpt-oss-120b,zai-org/GLM-5.3-Flash,meta-llama/Llama-3.3-70B-Instruct` |
| `AI_MAX_TOKENS`, `AI_TIMEOUT_S`, `AI_REASONING_EFFORT` | variable | `2000`, `30`, `low` |
| `AI_RATE_PER_MIN`, `AI_RATE_PER_DAY`, `AI_GLOBAL_PER_DAY` | variable | `8`, `150`, `3000` |
| `AI_ALLOWED_ORIGINS`, `AI_TRUSTED_HOPS` | variable | (none), `1` |

Source and tests: `deploy/ai-proxy/` in the Syntholiloquy repository
(`pip install -r requirements-dev.txt && pytest -q tests`).
