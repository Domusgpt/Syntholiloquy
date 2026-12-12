"""Proxy tests: validation, limits, CORS and upstream handling (upstream mocked)."""
from __future__ import annotations

import json
import sys
from pathlib import Path

import httpx
import pytest
from fastapi.testclient import TestClient

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
import app as appmod  # noqa: E402
from app import Config, RateLimiter, create_app, extract_json, validate_commands  # noqa: E402

STATIC_ORIGIN = "https://gen-rl-millz-syntholiloquy.static.hf.space"


def reply(content: str, status: int = 200) -> httpx.Response:
    if status != 200:
        return httpx.Response(status, json={"error": "nope"})
    return httpx.Response(200, json={"choices": [{"message": {"role": "assistant", "content": content}}]})


def make_client(handler, **cfg) -> tuple[TestClient, list[dict]]:
    seen: list[dict] = []

    def wrapped(request: httpx.Request) -> httpx.Response:
        body = json.loads(request.content)
        seen.append({"model": body["model"], "auth": request.headers.get("authorization"), "body": body})
        return handler(request, body)

    config = Config(token=cfg.pop("token", "test-token"), models=cfg.pop("models", ["m/a", "m/b"]), **cfg)
    return TestClient(create_app(config, transport=httpx.MockTransport(wrapped))), seen


GOOD = json.dumps({
    "say": "Dark rolling bass.",
    "commands": [
        {"action": "setParams", "params": {"waveform": "SAWTOOTH", "octave": -1, "filter_cutoff": 0.32,
                                           "bpm": 124, "arp_mode": "UP_DOWN", "scale": "Minor (Aeolian)",
                                           "release": 9, "not_a_param": 1}},
        {"action": "triggerChord", "notes": ["A1", "E2", "A2"], "duration_ms": 900},
    ],
})


# ---------------------------------------------------------------- validation

def test_validate_canonicalizes_enums_and_clamps():
    cmds, dropped = validate_commands(json.loads(GOOD))
    p = cmds[0]["params"]
    assert p["waveform"] == "SAW"
    assert p["arp_mode"] == "U-D"  # the app would mis-resolve "UP_DOWN" to "UP"
    assert p["scale"] == "MIN"
    assert p["octave"] == -1 and p["bpm"] == 124
    assert p["release"] == 1.4  # clamped to the schema range
    assert "param:not_a_param" in dropped
    assert cmds[1] == {"action": "triggerChord", "notes": ["A1", "E2", "A2"], "velocity": 0.85,
                       "duration_ms": 900, "strum_ms": 16}


@pytest.mark.parametrize("value,expected", [
    ("SQUARE", "SQR"), ("sine", "SINE"), ("tri", "TRI"), ("FM", "FM"), (2, 2), (99, 4), ("kazoo", None),
])
def test_waveform_values(value, expected):
    cmds, dropped = validate_commands({"commands": [{"action": "setParams", "params": {"waveform": value}}]})
    got = cmds[0]["params"]["waveform"] if cmds else None
    assert got == expected
    if expected is None:
        assert "value:waveform" in dropped


def test_nested_state_groups_are_flattened():
    cmds, dropped = validate_commands([{"action": "setParams", "params": {
        "filter": {"cutoff": 0.3, "mode": "lowpass", "res": 0.4}, "osc": {"waveform": "saw", "attack": 0.2},
        "fx": {"reverb_mix": 0.5}, "bpm": 120}}])
    assert cmds[0]["params"] == {"filter_cutoff": 0.3, "filter_mode": "LP", "filter_res": 0.4, "waveform": "SAW",
                                 "attack": 0.2, "reverb_mix": 0.5, "bpm": 120.0}
    assert dropped == []


def test_provider_without_reasoning_effort_is_retried_without_it():
    def handler(r, b):
        return httpx.Response(400, json={"error": "unknown param"}) if "reasoning_effort" in b else reply(GOOD)
    client, seen = make_client(handler)
    r = client.post("/v1/patch", json={"prompt": "pad"})
    assert r.status_code == 200 and r.json()["model"] == "m/a"
    assert "reasoning_effort" in seen[0]["body"] and "reasoning_effort" not in seen[1]["body"]


def test_scale_words_and_lfo_alias():
    cmds, _ = validate_commands([{"action": "setParams", "params": {
        "scale": "phrygian", "lfo1_waveform": "sample and hold", "key": "Eb", "reverb_preset": "cosmic"}}])
    p = cmds[0]["params"]
    assert p == {"scale": "PHRYG", "lfo1_waveform": "S&H", "key": "D#", "reverb_preset": "COSMIC"}


def test_info_only_and_unknown_actions_are_dropped_safely():
    cmds, dropped = validate_commands([{"action": "getState"}, {"action": "rm -rf"}, "junk",
                                       {"action": "setTransport", "bpm": 500, "playing": "on"}])
    assert cmds == [{"action": "setTransport", "bpm": 180.0, "beat_enabled": True}]
    assert "action:rm -rf" in dropped and "not-an-object" in dropped


def test_command_cap():
    many = [{"action": "triggerNote", "note": "C4"}] * 40
    cmds, dropped = validate_commands(many)
    assert len(cmds) == appmod.MAX_COMMANDS and "over-limit" in dropped


def test_create_preset_and_chord_memory():
    cmds, _ = validate_commands([
        {"action": "createPreset", "name": "X" * 50, "category": "pads", "params": {"attack": 0.3}},
        {"action": "setChordMemory", "bank": "neo soul", "quantize": "1 bar", "enabled": True,
         "slots": [{"root": "F", "intervals": [0, 3, 7, 10, 99]}]},
    ])
    assert cmds[0]["name"] == "X" * 30 and cmds[0]["category"] == "PAD" and cmds[0]["params"] == {"attack": 0.3}
    assert cmds[1]["bank"] == "NEO SOUL" and cmds[1]["quantize"] == "1-BAR"
    assert cmds[1]["slots"][0]["root"] == "F" and cmds[1]["slots"][0]["intervals"][-1] == 36


def test_extract_json_variants():
    assert extract_json('<think>hmm {"x":1}</think>\n{"commands": []}') == {"commands": []}
    assert extract_json('Sure!\n```json\n{"a": [1]}\n```') == {"a": [1]}
    assert extract_json('prefix [ {"action":"getState"} ] suffix') == [{"action": "getState"}]
    with pytest.raises(ValueError):
        extract_json("no json here")


def test_system_prompt_is_built_from_the_app_schema():
    sp = appmod.SYSTEM_PROMPT
    for name in ("filter_cutoff", "reverb_preset: one of ROOM|HALL|CAVERN|COSMIC|OFF", "waveform: one of SINE|TRI|SAW|SQR|FM"):
        assert name in sp
    assert len(sp) < 9000


# ---------------------------------------------------------------- endpoint

def test_patch_happy_path_and_payload():
    client, seen = make_client(lambda r, b: reply(GOOD))
    r = client.post("/v1/patch", json={"prompt": "dark rolling bass", "state": {"bpm": 118}},
                    headers={"Origin": STATIC_ORIGIN})
    assert r.status_code == 200, r.text
    j = r.json()
    assert j["ok"] and j["model"] == "m/a" and len(j["commands"]) == 2 and j["say"] == "Dark rolling bass."
    assert r.headers["access-control-allow-origin"] == STATIC_ORIGIN
    assert r.headers["cache-control"] == "no-store"
    assert seen[0]["auth"] == "Bearer test-token"
    user_msg = seen[0]["body"]["messages"][1]["content"]
    assert '"bpm":118' in user_msg and "dark rolling bass" in user_msg
    assert seen[0]["body"]["max_tokens"] == 2000 and seen[0]["body"]["reasoning_effort"] == "low"


def test_fallback_to_next_model_on_upstream_error():
    client, seen = make_client(lambda r, b: reply("", 503) if b["model"] == "m/a" else reply(GOOD))
    r = client.post("/v1/patch", json={"prompt": "pad"})
    assert r.status_code == 200 and r.json()["model"] == "m/b"
    assert [s["model"] for s in seen] == ["m/a", "m/b"]


def test_fallback_when_reply_has_no_usable_commands():
    client, _ = make_client(lambda r, b: reply("I cannot do that.") if b["model"] == "m/a" else reply(GOOD))
    assert client.post("/v1/patch", json={"prompt": "pad"}).json()["model"] == "m/b"


def test_auth_failure_stops_and_reports():
    client, seen = make_client(lambda r, b: reply("", 401))
    r = client.post("/v1/patch", json={"prompt": "pad"})
    assert r.status_code == 502 and r.json()["error"]["kind"] == "upstream_auth"
    assert len(seen) == 1  # no point trying other models with a rejected token


def test_timeout_maps_to_504():
    def boom(r, b):
        raise httpx.ReadTimeout("slow", request=r)
    client, _ = make_client(boom)
    r = client.post("/v1/patch", json={"prompt": "pad"})
    assert r.status_code == 504 and r.json()["error"]["kind"] == "timeout"


def test_not_configured_without_token():
    client, seen = make_client(lambda r, b: reply(GOOD), token="")
    r = client.post("/v1/patch", json={"prompt": "pad"})
    assert r.status_code == 503 and r.json()["error"]["kind"] == "not_configured" and not seen
    h = client.get("/health").json()
    assert h["ok"] and h["configured"] is False and "token" not in json.dumps(h).lower().replace("configured", "")


@pytest.mark.parametrize("body,status,kind", [
    ({"prompt": ""}, 400, "empty_prompt"),
    ({"prompt": "x" * 501}, 400, "prompt_too_long"),
    ({"prompt": "ok", "state": {"blob": "y" * 17000}}, 413, "state_too_large"),
])
def test_input_limits(body, status, kind):
    client, seen = make_client(lambda r, b: reply(GOOD))
    r = client.post("/v1/patch", json=body)
    assert r.status_code == status and r.json()["error"]["kind"] == kind and not seen


def test_body_size_and_bad_json():
    client, _ = make_client(lambda r, b: reply(GOOD))
    assert client.post("/v1/patch", content=b"x" * 30000, headers={"content-type": "application/json"}).status_code == 413
    assert client.post("/v1/patch", content=b"[1,2]", headers={"content-type": "application/json"}).json()["error"]["kind"] == "bad_json"


def test_foreign_origin_rejected_but_app_and_localhost_allowed():
    client, seen = make_client(lambda r, b: reply(GOOD))
    assert client.post("/v1/patch", json={"prompt": "a"}, headers={"Origin": "https://evil.example"}).status_code == 403
    assert client.post("/v1/patch", json={"prompt": "a"}, headers={"Origin": "http://localhost:8060"}).status_code == 200
    assert client.post("/v1/patch", json={"prompt": "a"}).status_code == 200  # native app: no Origin
    pre = client.options("/v1/patch", headers={"Origin": STATIC_ORIGIN, "Access-Control-Request-Method": "POST",
                                               "Access-Control-Request-Headers": "content-type"})
    assert pre.status_code == 200 and pre.headers["access-control-allow-origin"] == STATIC_ORIGIN


def test_rate_limit_per_client():
    client, _ = make_client(lambda r, b: reply(GOOD), rate_per_min=2)
    codes = [client.post("/v1/patch", json={"prompt": "a"}, headers={"x-forwarded-for": "1.2.3.4"}).status_code
             for _ in range(3)]
    assert codes == [200, 200, 429]
    other = client.post("/v1/patch", json={"prompt": "a"}, headers={"x-forwarded-for": "5.6.7.8"})
    assert other.status_code == 200


def test_forged_forwarded_for_does_not_reset_the_limit():
    client, _ = make_client(lambda r, b: reply(GOOD), rate_per_min=2)
    codes = [client.post("/v1/patch", json={"prompt": "a"},
                         headers={"x-forwarded-for": f"10.0.0.{i}, 1.2.3.4"}).status_code for i in range(3)]
    assert codes == [200, 200, 429]


def test_rate_limiter_windows():
    rl = RateLimiter(per_min=2, per_day=3, global_day=4)
    t = 1_800_000_000.0
    assert rl.check("a", t) is None and rl.check("a", t + 1) is None
    assert rl.check("a", t + 2) == "rate_limited"
    assert rl.check("a", t + 70) is None
    assert rl.check("a", t + 140) == "daily_limit"
    assert rl.check("b", t + 141) is None
    assert rl.check("c", t + 142) == "global_daily_limit"
    assert rl.check("a", t + 86400) is None  # new UTC day


def test_logs_hold_no_prompt_text(caplog):
    client, _ = make_client(lambda r, b: reply(GOOD))
    with caplog.at_level("INFO", logger="syntholiloquy-ai"):
        client.post("/v1/patch", json={"prompt": "my secret melody idea", "state": {}},
                    headers={"x-forwarded-for": "9.9.9.9"})
    text = " ".join(r.getMessage() for r in caplog.records)
    assert '"evt": "patch"' in text and "secret melody" not in text and "9.9.9.9" not in text
