#!/usr/bin/env python3
"""
Antigravity Stop Hook — Records exact per-turn token, prefix-cache, and 16-decimal
5h/weekly quota burn telemetry to state/quota_telemetry.jsonl so we can empirically
test and determine optimal session handover thresholds.
"""

from __future__ import annotations

import datetime as dt
import json
import sys
import time
from pathlib import Path

TOOLKIT_ROOT = Path("/Users/harishraghavendranbalaji/agy-toolkit")
sys.path.insert(0, str(TOOLKIT_ROOT / "bin"))

import statusline  # noqa: E402

STATE_DIR = TOOLKIT_ROOT / "state"
TELEMETRY_FILE = STATE_DIR / "quota_telemetry.jsonl"
LAST_STATE_FILE = STATE_DIR / "telemetry_cursor.json"


def resolve_transcript_path(payload: dict) -> Path | None:
    raw_tp = payload.get("transcriptPath")
    if raw_tp:
        p = Path(raw_tp)
        if p.exists():
            return p

    art_dir = payload.get("artifactDirectoryPath")
    if art_dir:
        p = Path(art_dir) / ".system_generated" / "logs" / "transcript.jsonl"
        if p.exists():
            return p

    conv_id = payload.get("conversationId") or ""
    if conv_id:
        for _, brain_dir in statusline.BRAIN_SOURCES:
            p = brain_dir / conv_id / ".system_generated" / "logs" / "transcript.jsonl"
            if p.exists():
                return p
    return None


def extract_gemini_fractions(usage_payload: dict | None) -> tuple[float | None, float | None]:
    if not usage_payload:
        return None, None
    groups = (
        usage_payload.get("raw", {})
        .get("command", {})
        .get("data", {})
        .get("groups", [])
    )
    buckets = []
    for g in groups:
        if "gemini" in g.get("name", "").lower():
            buckets = g.get("buckets", [])
            break
    fh_rem = None
    wk_rem = None
    for b in buckets:
        w = b.get("window", "")
        bid = b.get("id", "")
        if w == "5h" or "5h" in bid:
            fh_rem = float(b.get("remaining_fraction"))
        elif w == "weekly" or "weekly" in bid:
            wk_rem = float(b.get("remaining_fraction"))
    return fh_rem, wk_rem


def main() -> int:
    raw_in = ""
    try:
        if not sys.stdin.isatty():
            raw_in = sys.stdin.read()
    except Exception:
        pass

    payload = {}
    if raw_in.strip():
        try:
            payload = json.loads(raw_in)
        except Exception:
            payload = {}

    if payload.get("terminationReason") != "NO_TOOL_CALL" or not payload.get("fullyIdle", False):
        sys.stdout.write("{}")
        return 0

    t_path = resolve_transcript_path(payload)
    conv_id = str(payload.get("conversationId") or "")
    row = statusline.extract_latest_row_from_transcript(t_path) if t_path else None

    if row is not None:
        STATE_DIR.mkdir(parents=True, exist_ok=True)
        prev_cursor = {}
        if LAST_STATE_FILE.exists():
            try:
                prev_cursor = json.loads(LAST_STATE_FILE.read_text(encoding="utf-8"))
            except Exception:
                prev_cursor = {}

        prev_fh = prev_cursor.get("five_hour_remaining_fraction")
        prev_step_key = prev_cursor.get("last_step_key")
        step_key = f"{conv_id}:{row['step_index']}"

        if step_key != prev_step_key:
            fresh_usage = statusline.refresh_cache_sync()
            fh_rem, wk_rem = extract_gemini_fractions(fresh_usage)

            fh_delta_pct = None
            if prev_fh is not None and fh_rem is not None:
                delta = (float(prev_fh) - float(fh_rem)) * 100.0
                if -0.001 <= delta <= 50.0:
                    fh_delta_pct = round(max(0.0, delta), 6)

            prompt_total = row["input_tokens"] + row["cache_read_tokens"]
            cache_hit_pct = round((row["cache_read_tokens"] / prompt_total) * 100.0, 2) if prompt_total > 0 else 0.0

            entry = {
                "ts": time.time(),
                "iso": dt.datetime.now(dt.timezone.utc).isoformat(),
                "conversation_id": conv_id,
                "step_index": row["step_index"],
                "model": row["model"],
                "input_tokens": row["input_tokens"],
                "cache_read_tokens": row["cache_read_tokens"],
                "output_tokens": row["output_tokens"],
                "total_context_tokens": row["tokens"],
                "cache_hit_pct": cache_hit_pct,
                "five_hour_remaining_fraction": fh_rem,
                "weekly_remaining_fraction": wk_rem,
                "five_hour_delta_pct": fh_delta_pct,
            }
            with TELEMETRY_FILE.open("a", encoding="utf-8") as f:
                f.write(json.dumps(entry) + "\n")

            LAST_STATE_FILE.write_text(
                json.dumps(
                    {
                        "last_step_key": step_key,
                        "five_hour_remaining_fraction": fh_rem,
                        "weekly_remaining_fraction": wk_rem,
                        "updated_at": time.time(),
                    },
                    indent=2,
                ),
                encoding="utf-8",
            )

    sys.stdout.write("{}")
    sys.stdout.flush()
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
