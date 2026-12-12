"""Syntholiloquy AI — natural-language patch service.

Takes a short request ("dark rolling bass at 124 bpm") plus the synth's current
state, asks an open model through Hugging Face Inference Providers, and returns
a validated list of AI-bridge commands the app executes locally
(LlmBridge.execute_command). The model never reaches the app directly: every
command it returns is checked here against schema.json, which is exported from
the app itself (tools/ai/export_schema.gd) and kept in sync by the app's tests.

Configuration (environment; HF_TOKEN must be a Space *secret*):
  HF_TOKEN             token allowed to call Inference Providers (required)
  AI_MODELS            comma list, tried in order on upstream failure
  AI_MAX_TOKENS        completion cap incl. reasoning tokens (default 2000)
  AI_REASONING_EFFORT  reasoning effort sent to the models (default low; empty = omit)
  AI_TIMEOUT_S         total upstream budget per request (default 30)
  AI_RATE_PER_MIN      per-client requests per minute (default 8)
  AI_RATE_PER_DAY      per-client requests per UTC day (default 150)
  AI_GLOBAL_PER_DAY    all clients, per UTC day (default 3000)
  AI_ALLOWED_ORIGINS   extra browser origins, comma list
  AI_TRUSTED_HOPS      X-Forwarded-For entries added by trusted proxies (default 1)

Privacy: request text and state are sent to the inference provider to answer
the request and are not stored or logged here. Logs hold a request id, a
salted hash of the client address, sizes, timings and outcome only.
"""
from __future__ import annotations

import asyncio
import hashlib
import json
import logging
import os
import re
import secrets
import time
import uuid
from collections import deque
from contextlib import asynccontextmanager
from dataclasses import dataclass, field
from pathlib import Path
from typing import Any

import httpx
from fastapi import FastAPI, Request
from fastapi.middleware.cors import CORSMiddleware
from fastapi.responses import JSONResponse

SERVICE = "syntholiloquy-ai"
VERSION = "1.0.0"
ROUTER_URL = "https://router.huggingface.co/v1/chat/completions"

DEFAULT_MODELS = "openai/gpt-oss-120b,zai-org/GLM-5.3-Flash,meta-llama/Llama-3.3-70B-Instruct"
MAX_PROMPT_CHARS = 500
MAX_STATE_BYTES = 16 * 1024
MAX_BODY_BYTES = 24 * 1024
MAX_COMMANDS = 12

ALLOWED_ORIGIN_REGEX = (
    r"^(https://gen-rl-millz-syntholiloquy\.static\.hf\.space"
    r"|https://huggingface\.co"
    r"|http://(localhost|127\.0\.0\.1)(:\d+)?)$"
)


def _env_int(name: str, default: int) -> int:
    try:
        return int(os.environ.get(name, default))
    except ValueError:
        return default


@dataclass
class Config:
    token: str = field(default_factory=lambda: os.environ.get("HF_TOKEN", "").strip())
    models: list[str] = field(
        default_factory=lambda: [
            m.strip() for m in os.environ.get("AI_MODELS", DEFAULT_MODELS).split(",") if m.strip()
        ]
    )
    # Reasoning models spend completion tokens on thinking before the JSON, so
    # the cap is generous and the effort low (measured: ~300 tokens, 1-4 s).
    max_tokens: int = field(default_factory=lambda: _env_int("AI_MAX_TOKENS", 2000))
    reasoning_effort: str = field(default_factory=lambda: os.environ.get("AI_REASONING_EFFORT", "low").strip())
    timeout_s: float = field(default_factory=lambda: float(_env_int("AI_TIMEOUT_S", 30)))
    rate_per_min: int = field(default_factory=lambda: _env_int("AI_RATE_PER_MIN", 8))
    rate_per_day: int = field(default_factory=lambda: _env_int("AI_RATE_PER_DAY", 150))
    global_per_day: int = field(default_factory=lambda: _env_int("AI_GLOBAL_PER_DAY", 3000))
    extra_origins: list[str] = field(
        default_factory=lambda: [
            o.strip() for o in os.environ.get("AI_ALLOWED_ORIGINS", "").split(",") if o.strip()
        ]
    )


# --------------------------------------------------------------------------- #
# Schema-driven prompt and validation
# --------------------------------------------------------------------------- #

SCHEMA: dict[str, Any] = json.loads((Path(__file__).parent / "schema.json").read_text("utf-8"))
ENUMS: dict[str, list[str]] = SCHEMA["enums"]
PARAMS: dict[str, dict[str, Any]] = SCHEMA["parameters"]

# Parameters whose enum list lives under a different name in "enums".
PARAM_ENUM_SOURCE = {
    "lfo1_waveform": "lfo_waveform",
    "lfo2_waveform": "lfo_waveform",
    "beat_pattern": "beat_pattern",
    "theme": "theme",
}

ACTIONS = {
    "setparams": "setParams",
    "createpreset": "createPreset",
    "loadpreset": "loadPreset",
    "triggernote": "triggerNote",
    "triggerchord": "triggerChord",
    "settransport": "setTransport",
    "setchordmemory": "setChordMemory",
}
NOTE_RE = re.compile(r"^[A-Ga-g][#b]?-?\d$")


def _enum_values(param: str) -> list[str]:
    spec = PARAMS.get(param, {})
    if spec.get("values"):
        return list(spec["values"])
    src = PARAM_ENUM_SOURCE.get(param)
    return list(ENUMS.get(src, [])) if src else []


def _num(v: Any) -> float | None:
    if isinstance(v, bool):
        return None
    if isinstance(v, (int, float)):
        return float(v)
    if isinstance(v, str):
        try:
            return float(v.strip())
        except ValueError:
            return None
    return None


def _bool(v: Any) -> bool | None:
    if isinstance(v, bool):
        return v
    if isinstance(v, (int, float)) and v in (0, 1):
        return bool(v)
    if isinstance(v, str) and v.strip().lower() in ("true", "false", "on", "off"):
        return v.strip().lower() in ("true", "on")
    return None


def _clamp(x: float, lo: float, hi: float) -> float:
    return max(lo, min(hi, x))


# Words models use for values the app spells tersely. The app's own resolver
# falls back to the current value (or a wrong prefix match: "UP_DOWN" -> "UP")
# on anything it does not know, so names are made exact here.
ENUM_ALIASES = {
    "SQUARE": "SQR", "PULSE": "SQR", "SAWTOOTH": "SAW", "TRIANGLE": "TRI", "SINE": "SIN",
    "UPDOWN": "U-D", "UPANDDOWN": "U-D", "PINGPONG": "U-D", "DOWN": "DN", "RANDOM": "RND",
    "CONVERGE": "CNV", "STAB": "STB", "DIVERGE": "DIV", "ORDER": "ORD", "ORDERED": "ORD",
    "LOWPASS": "LP", "BANDPASS": "BP", "HIGHPASS": "HP",
    "SAMPLEANDHOLD": "S&H", "SAMPLEHOLD": "S&H", "SH": "S&H",
    "HARMONICMINOR": "HARM MIN", "HARMONIC": "HARM MIN", "CHROMATIC": "FREE",
    "AEOLIAN": "MIN", "NATURALMINOR": "MIN", "IONIAN": "MAJ", "POWER": "PWR", "SEVENTH": "7TH",
    "NONE": "OFF", "QUARTER": "1/4", "EIGHTH": "1/8", "SIXTEENTH": "1/16",
    "DB": "C#", "EB": "D#", "GB": "F#", "AB": "G#", "BB": "A#",
}


def _norm(x: Any) -> str:
    return re.sub(r"[\s_\-()]+", "", str(x).upper())


def _enum(v: Any, values: list[str], extra: list[str] | None = None) -> str | int | None:
    """Exact enum name for a loose string, or an in-range index; None if unknown."""
    if isinstance(v, str):
        c = _norm(v)
        if not c:
            return None
        by_norm = {_norm(n): n for n in values}
        if c in by_norm:
            return by_norm[c]
        for i, name in enumerate(extra or []):  # e.g. scale_full "Minor (Aeolian)"
            if _norm(name) == c and i < len(values):
                return values[i]
        alias = ENUM_ALIASES.get(c)
        if alias is not None and _norm(alias) in by_norm:
            return by_norm[_norm(alias)]
        # "PHRYGIAN" -> "PHRYG", "SAWTOOTHWAVE" -> "SAW": longest name the word starts with.
        hits = [n for k, n in by_norm.items() if len(k) >= 3 and c.startswith(k)]
        return max(hits, key=len) if hits else None
    n = _num(v)
    if n is not None and values and 0 <= int(n) < len(values):
        return int(n)
    return None


def _flatten(raw: dict[str, Any]) -> dict[str, Any]:
    """Models often mirror the nested state ({"filter": {"cutoff": .3}}):
    lift group members to their flat parameter names (filter_cutoff)."""
    flat: dict[str, Any] = {}
    for k, v in raw.items():
        key = str(k).strip().lower()
        if isinstance(v, dict) and key not in PARAMS:
            for k2, v2 in v.items():
                sub = str(k2).strip().lower()
                name = sub if sub in PARAMS else f"{key}_{sub}"
                if key == "filter" and sub == "mode":
                    name = "filter_mode"
                flat[name] = v2
        else:
            flat[key] = v
    return flat


def validate_params(raw: Any, dropped: list[str]) -> dict[str, Any]:
    out: dict[str, Any] = {}
    if not isinstance(raw, dict):
        return out
    for k, v in _flatten(raw).items():
        key = str(k).strip().lower()
        spec = PARAMS.get(key)
        if spec is None:
            dropped.append(f"param:{key}")
            continue
        t = spec.get("type", "")
        rng = spec.get("range")
        val: Any = None
        if t == "bool":
            val = _bool(v)
        elif t.startswith("enum"):
            extra = ENUMS.get("scale_full") if key == "scale" else None
            val = _enum(v, _enum_values(key), extra) if _enum_values(key) else None
            if val is None and isinstance(v, (int, float)) and rng:
                val = int(_clamp(float(v), rng[0], rng[1]))
        else:
            n = _num(v)
            if n is not None:
                n = _clamp(n, rng[0], rng[1]) if rng else n
                val = int(round(n)) if t == "int" else round(n, 4)
        if val is None:
            dropped.append(f"value:{key}")
            continue
        out[key] = val
    return out


def _note(v: Any) -> str | float | None:
    if isinstance(v, str) and NOTE_RE.match(v.strip()):
        return v.strip()
    n = _num(v)
    if n is not None and 24 <= n <= 4200:  # MIDI number or frequency in Hz
        return n
    return None


def validate_command(cmd: Any, dropped: list[str]) -> dict[str, Any] | None:
    if not isinstance(cmd, dict):
        dropped.append("not-an-object")
        return None
    name = str(cmd.get("action", cmd.get("command", ""))).strip()
    action = ACTIONS.get(re.sub(r"[_\s]", "", name.lower()))
    if action is None:
        if name.lower() not in ("getstate", "getschema", "listpresets"):
            dropped.append(f"action:{name[:24] or '?'}")
        return None

    if action == "setParams":
        params = validate_params(cmd.get("params", {}), dropped)
        return {"action": action, "params": params} if params else None

    if action == "createPreset":
        params = validate_params(cmd.get("params", {}), dropped)
        cat = _enum(cmd.get("category", "LEAD"), ENUMS.get("preset_category", []))
        out = {
            "action": action,
            "name": (str(cmd.get("name", "AI Patch")).strip() or "AI Patch")[:30],
            "category": cat if isinstance(cat, str) else "LEAD",
            "description": str(cmd.get("description", "")).strip()[:72] or "Made with Syntholiloquy AI",
            "load": _bool(cmd.get("load", True)) is not False,
            "params": params,
        }
        return out

    if action == "loadPreset":
        target = cmd.get("name", cmd.get("id", cmd.get("preset")))
        if isinstance(target, str) and target.strip():
            return {"action": action, "name": target.strip()[:40]}
        dropped.append("loadPreset:name")
        return None

    if action in ("triggerNote", "triggerChord"):
        vel = _clamp(_num(cmd.get("velocity", 0.85)) or 0.85, 0.1, 1.0)
        dur = _clamp(_num(cmd.get("duration_ms", 800)) or 800, 50, 4000)
        if action == "triggerNote":
            note = _note(cmd.get("note", cmd.get("midi", "C4")))
            if note is None:
                dropped.append("triggerNote:note")
                return None
            return {"action": action, "note": note, "velocity": round(vel, 3), "duration_ms": int(dur)}
        notes_raw = cmd.get("notes", [])
        notes = [n for n in (_note(x) for x in notes_raw[:6]) if n is not None] if isinstance(notes_raw, list) else []
        if not notes:
            dropped.append("triggerChord:notes")
            return None
        strum = _clamp(_num(cmd.get("strum_ms", 16)) or 0, 0, 80)
        return {
            "action": action, "notes": notes, "velocity": round(vel, 3),
            "duration_ms": int(dur), "strum_ms": int(strum),
        }

    if action == "setTransport":
        out: dict[str, Any] = {"action": action}
        bpm = _num(cmd.get("bpm"))
        if bpm is not None:
            out["bpm"] = round(_clamp(bpm, 60, 180), 1)
        for src, dst in (
            ("playing", "beat_enabled"), ("beat_enabled", "beat_enabled"), ("beatEnabled", "beat_enabled"),
            ("arp_enabled", "arp_enabled"), ("arpEnabled", "arp_enabled"),
            ("seq_playing", "seq_playing"), ("seqPlaying", "seq_playing"),
            ("chord_mem_auto", "chord_mem_auto"), ("chordMemAuto", "chord_mem_auto"),
        ):
            if src in cmd and _bool(cmd[src]) is not None:
                out[dst] = _bool(cmd[src])
        return out if len(out) > 1 else None

    # setChordMemory
    out = {"action": action}
    if "bank" in cmd:
        b = _enum(cmd["bank"], ENUMS.get("chord_memory_bank", []))
        if b is not None:
            out["bank"] = b
    q = cmd.get("quantize", cmd.get("quantize_mode"))
    if q is not None:
        qv = _enum(q, ENUMS.get("chord_memory_quantize", []))
        if qv is not None:
            out["quantize"] = qv
    for key in ("enabled", "voice_leading", "bass_double", "key_follow", "auto_cycle", "immediate", "stop"):
        if key in cmd and _bool(cmd[key]) is not None:
            out[key] = _bool(cmd[key])
    for key, lo, hi in (("strum_ms", 0, 65), ("inversion", 0, 3), ("trigger_slot", 0, 7)):
        n = _num(cmd.get(key))
        if n is not None:
            out[key] = int(round(_clamp(n, lo, hi)))
    slots = cmd.get("slots")
    if isinstance(slots, list):
        clean = []
        for i, s in enumerate(slots[:8]):
            if not isinstance(s, dict):
                continue
            ivs = [
                round(_clamp(x, -24, 36), 2)
                for x in (_num(v) for v in (s.get("intervals") or [0, 4, 7])[:6]) if x is not None
            ] or [0, 4, 7]
            root = _enum(s.get("root", "C"), ENUMS.get("key", []))
            clean.append({
                "index": int(_clamp(_num(s.get("index", i)) or i, 0, 7)),
                "label": str(s.get("label", ""))[:12],
                "root": root if root is not None else 0,
                "intervals": ivs,
                "inversion": int(_clamp(_num(s.get("inversion", 0)) or 0, 0, 3)),
                "octave": int(_clamp(_num(s.get("octave", 0)) or 0, -2, 2)),
            })
        if clean:
            out["slots"] = clean
    return out if len(out) > 1 else None


def validate_commands(payload: Any) -> tuple[list[dict[str, Any]], list[str]]:
    """Model output → (safe commands, notes on what was dropped)."""
    if isinstance(payload, dict) and "commands" in payload:
        items = payload["commands"]
    elif isinstance(payload, dict):
        items = [payload]
    else:
        items = payload
    dropped: list[str] = []
    out: list[dict[str, Any]] = []
    if not isinstance(items, list):
        return out, ["no-command-list"]
    for item in items:
        c = validate_command(item, dropped)
        if c is not None:
            out.append(c)
        if len(out) >= MAX_COMMANDS:
            break
    if len(items) > MAX_COMMANDS:
        dropped.append("over-limit")
    return out, dropped


def extract_json(text: str) -> Any:
    """First JSON object/array in a model reply (handles think-blocks and code fences)."""
    text = re.sub(r"<think>.*?</think>", "", text or "", flags=re.S).strip()
    fence = re.search(r"```(?:json)?\s*(.*?)```", text, flags=re.S)
    if fence:
        text = fence.group(1).strip()
    dec = json.JSONDecoder()
    for i, ch in enumerate(text):
        if ch in "{[":
            try:
                obj, _ = dec.raw_decode(text[i:])
                return obj
            except json.JSONDecodeError:
                continue
    raise ValueError("no JSON in model reply")


def _compact_schema() -> str:
    lines = []
    for name, spec in PARAMS.items():
        t = spec.get("type", "")
        if t == "bool":
            lines.append(f"{name}: bool")
        elif t.startswith("enum"):
            vals = _enum_values(name)
            lines.append(f"{name}: one of {'|'.join(vals)}" if vals else f"{name}: int {spec.get('range')}")
        else:
            lo, hi = spec.get("range", [0, 1])
            lines.append(f"{name}: {t} {lo}..{hi}")
    return "\n".join(lines)


SYSTEM_PROMPT = f"""You are the sound designer inside Syntholiloquy, a neon synthesizer app.
The user describes a sound, a mood, a genre or a change in plain words. You answer
with ONE JSON object and nothing else:
{{"say": "<one short sentence about what you did, max 120 chars>", "commands": [ ... ]}}

Commands (at most {MAX_COMMANDS}; usually 1-3):
- {{"action":"setParams","params":{{...}}}}  change any parameters below. Prefer ONE setParams with every change.
- {{"action":"createPreset","name":"<=30 chars","category":"{'|'.join(ENUMS.get('preset_category', []))}","description":"<=72 chars","load":true,"params":{{...}}}}
  only when the user asks to make, save or name a patch/preset.
- {{"action":"loadPreset","name":"<existing preset name>"}}
- {{"action":"setTransport","bpm":60-180,"beat_enabled":bool,"arp_enabled":bool,"seq_playing":bool}}
- {{"action":"setChordMemory","enabled":bool,"bank":"{'|'.join(ENUMS.get('chord_memory_bank', []))}","quantize":"{'|'.join(ENUMS.get('chord_memory_quantize', []))}","voice_leading":bool,"auto_cycle":bool}}
- {{"action":"triggerChord","notes":["C3","E3","G3"],"duration_ms":1200,"velocity":0.8}}  audition (max 6 notes)
- {{"action":"triggerNote","note":"A3","duration_ms":600,"velocity":0.8}}

Parameters (use these exact names, values inside the ranges):
{_compact_schema()}

Rules:
- Change only what the request needs; keep the rest of the current state.
- Musical judgement: bass = low octave, SAW/SQUARE, low-mid cutoff, short release; pads = slow attack,
  long release, chorus and reverb; plucks = fast attack, short decay, low sustain.
- After changing the sound, end with one triggerChord or triggerNote in the current key so the user hears it.
- Never invent parameters or actions. Output JSON only: no prose, no markdown."""


# --------------------------------------------------------------------------- #
# Limits
# --------------------------------------------------------------------------- #


class RateLimiter:
    def __init__(self, per_min: int, per_day: int, global_day: int):
        self.per_min, self.per_day, self.global_day = per_min, per_day, global_day
        self.minute: dict[str, deque[float]] = {}
        self.day: dict[str, int] = {}
        self.day_key = ""
        self.global_count = 0

    def check(self, client: str, now: float | None = None) -> str | None:
        now = time.time() if now is None else now
        dk = time.strftime("%Y-%m-%d", time.gmtime(now))
        if dk != self.day_key:
            self.day_key, self.day, self.global_count = dk, {}, 0
        if self.global_count >= self.global_day:
            return "global_daily_limit"
        if self.day.get(client, 0) >= self.per_day:
            return "daily_limit"
        q = self.minute.setdefault(client, deque())
        while q and now - q[0] > 60:
            q.popleft()
        if len(q) >= self.per_min:
            return "rate_limited"
        q.append(now)
        self.day[client] = self.day.get(client, 0) + 1
        self.global_count += 1
        if len(self.minute) > 5000:  # forget idle clients
            for k in [k for k, v in self.minute.items() if not v or now - v[-1] > 60][:2500]:
                self.minute.pop(k, None)
        return None


# --------------------------------------------------------------------------- #
# App
# --------------------------------------------------------------------------- #

log = logging.getLogger(SERVICE)
logging.basicConfig(level=logging.INFO, format="%(message)s")
SALT = secrets.token_hex(16)  # per process: client hashes are not linkable across restarts


TRUSTED_HOPS = max(1, _env_int("AI_TRUSTED_HOPS", 1))


def client_id(request: Request) -> str:
    """Salted hash of the client address. The address is the entry the
    trusted proxy appended to X-Forwarded-For (counted from the right), so a
    client cannot dodge the rate limit by sending its own header."""
    hops = [h.strip() for h in request.headers.get("x-forwarded-for", "").split(",") if h.strip()]
    if hops:
        ip = hops[-TRUSTED_HOPS] if len(hops) >= TRUSTED_HOPS else hops[0]
    else:
        ip = request.client.host if request.client else "?"
    return hashlib.sha256((SALT + ip).encode()).hexdigest()[:16]


def error(status: int, kind: str, message: str, rid: str, **extra: Any) -> JSONResponse:
    return JSONResponse(
        {"ok": False, "error": {"kind": kind, "message": message}, "request_id": rid, **extra},
        status_code=status,
        headers={"Cache-Control": "no-store", "X-Request-Id": rid},
    )


def create_app(config: Config | None = None, transport: httpx.AsyncBaseTransport | None = None) -> FastAPI:
    cfg = config or Config()
    limiter = RateLimiter(cfg.rate_per_min, cfg.rate_per_day, cfg.global_per_day)
    started = time.time()
    origin_re = re.compile(ALLOWED_ORIGIN_REGEX)
    http = httpx.AsyncClient(transport=transport, timeout=httpx.Timeout(cfg.timeout_s, connect=10))

    @asynccontextmanager
    async def lifespan(_app: FastAPI):
        yield
        await http.aclose()

    app = FastAPI(title="Syntholiloquy AI", version=VERSION, docs_url=None, redoc_url=None,
                  openapi_url=None, lifespan=lifespan)
    app.state.limiter = limiter
    app.state.http = http

    def origin_ok(origin: str | None) -> bool:
        return not origin or bool(origin_re.match(origin)) or origin in cfg.extra_origins

    app.add_middleware(
        CORSMiddleware,
        allow_origin_regex=ALLOWED_ORIGIN_REGEX,
        allow_origins=cfg.extra_origins,
        allow_methods=["GET", "POST", "OPTIONS"],
        allow_headers=["Content-Type", "X-Client"],
        expose_headers=["X-Request-Id"],
        max_age=600,
    )

    @app.middleware("http")
    async def security_headers(request: Request, call_next):
        resp = await call_next(request)
        resp.headers.setdefault("X-Content-Type-Options", "nosniff")
        resp.headers.setdefault("Referrer-Policy", "no-referrer")
        return resp

    @app.get("/")
    async def root():
        return {"service": SERVICE, "version": VERSION, "endpoints": ["GET /health", "POST /v1/patch"]}

    @app.get("/health")
    async def health():
        return {
            "ok": True, "service": SERVICE, "version": VERSION,
            "configured": bool(cfg.token), "models": cfg.models,
            "schema": SCHEMA.get("version"), "uptime_s": int(time.time() - started),
        }

    async def call_model(model: str, messages: list[dict[str, str]], budget: float) -> str:
        body: dict[str, Any] = {"model": model, "messages": messages,
                                "max_tokens": cfg.max_tokens, "temperature": 0.5}
        if cfg.reasoning_effort:
            body["reasoning_effort"] = cfg.reasoning_effort
        r = await app.state.http.post(
            ROUTER_URL, headers={"Authorization": f"Bearer {cfg.token}"}, json=body,
            timeout=httpx.Timeout(max(budget, 3.0), connect=10),
        )
        if r.status_code in (400, 422) and "reasoning_effort" in body:
            body.pop("reasoning_effort")  # a provider that does not take the parameter
            r = await app.state.http.post(
                ROUTER_URL, headers={"Authorization": f"Bearer {cfg.token}"}, json=body,
                timeout=httpx.Timeout(max(budget, 3.0), connect=10),
            )
        if r.status_code != 200:
            raise UpstreamError(r.status_code, r.text[:200])
        data = r.json()
        msg = data["choices"][0]["message"]
        return msg.get("content") or ""

    @app.post("/v1/patch")
    async def patch(request: Request):
        rid = uuid.uuid4().hex[:12]
        t0 = time.perf_counter()
        cid = client_id(request)
        outcome: dict[str, Any] = {"rid": rid, "client": cid}

        def done(resp: JSONResponse, **fields: Any) -> JSONResponse:
            outcome.update(fields, status=resp.status_code, ms=int((time.perf_counter() - t0) * 1000))
            log.info(json.dumps({"evt": "patch", **outcome}))
            return resp

        if not origin_ok(request.headers.get("origin")):
            return done(error(403, "origin", "Origin not allowed", rid))
        if int(request.headers.get("content-length") or 0) > MAX_BODY_BYTES:
            return done(error(413, "too_large", "Request too large", rid))
        body = await request.body()
        if len(body) > MAX_BODY_BYTES:
            return done(error(413, "too_large", "Request too large", rid))
        try:
            req = json.loads(body or b"{}")
            assert isinstance(req, dict)
        except Exception:
            return done(error(400, "bad_json", "Body must be a JSON object", rid))
        prompt = str(req.get("prompt", "")).strip()
        state = req.get("state", {})
        if not prompt:
            return done(error(400, "empty_prompt", "Say what you want to hear", rid))
        if len(prompt) > MAX_PROMPT_CHARS:
            return done(error(400, "prompt_too_long", f"Keep it under {MAX_PROMPT_CHARS} characters", rid))
        state_json = json.dumps(state if isinstance(state, dict) else {}, separators=(",", ":"))
        if len(state_json) > MAX_STATE_BYTES:
            return done(error(413, "state_too_large", "State too large", rid))
        outcome["prompt_len"] = len(prompt)
        if not cfg.token:
            return done(error(503, "not_configured", "The AI service has no inference token yet", rid))
        limit = limiter.check(cid)
        if limit:
            return done(error(429, limit, "Too many requests — try again in a minute", rid,
                              retry_after_s=60 if limit == "rate_limited" else 3600))

        messages = [
            {"role": "system", "content": SYSTEM_PROMPT},
            {"role": "user", "content": f"Current state:\n{state_json}\n\nRequest:\n{prompt}"},
        ]
        deadline = time.perf_counter() + cfg.timeout_s
        last_err = "upstream"
        for model in cfg.models:
            budget = deadline - time.perf_counter()
            if budget < 3:
                break
            try:
                text = await call_model(model, messages, budget)
                parsed = extract_json(text)
                commands, dropped = validate_commands(parsed)
                if not commands:
                    last_err = "empty_result"
                    continue
                say = str(parsed.get("say", "")).strip()[:160] if isinstance(parsed, dict) else ""
                ms = int((time.perf_counter() - t0) * 1000)
                return done(
                    JSONResponse(
                        {"ok": True, "say": say, "commands": commands, "dropped": dropped[:20],
                         "model": model, "ms": ms, "request_id": rid},
                        headers={"Cache-Control": "no-store", "X-Request-Id": rid},
                    ),
                    model=model, n_commands=len(commands), n_dropped=len(dropped),
                )
            except UpstreamError as e:
                last_err = "upstream_auth" if e.status in (401, 403) else f"upstream_{e.status}"
                outcome.setdefault("upstream", []).append({"model": model, "status": e.status})
                if e.status in (401, 403):
                    break
            except (httpx.TimeoutException, asyncio.TimeoutError):
                last_err = "timeout"
                outcome.setdefault("upstream", []).append({"model": model, "status": "timeout"})
            except (httpx.HTTPError, ValueError, KeyError, IndexError, TypeError):
                last_err = "bad_reply"
                outcome.setdefault("upstream", []).append({"model": model, "status": "bad_reply"})
        status = 504 if last_err == "timeout" else 502
        msg = {
            "upstream_auth": "The AI service's inference token was rejected",
            "timeout": "The model took too long — try again",
        }.get(last_err, "The model could not make a patch from that — try rephrasing")
        return done(error(status, last_err, msg, rid))

    return app


class UpstreamError(Exception):
    def __init__(self, status: int, detail: str):
        super().__init__(f"{status}: {detail}")
        self.status = status


app = create_app()
