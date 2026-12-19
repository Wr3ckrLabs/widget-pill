#!/usr/bin/env python3
"""
Gemini / Antigravity Quota, Clock Window, Prefix-Cache & Smart Handover Engine.

Modes:
  statusline.py            -> Renders ANSI terminal status bar (reads optional agy JSON on stdin)
  statusline.py --json     -> Outputs parsed quota + clock + live session context & cache metrics as JSON
  statusline.py --refresh  -> Forces synchronous refresh of state/usage_cache.json via `agy usage --json`
"""

from __future__ import annotations

import datetime as dt
import json
import os
import shutil
import subprocess
import sys
import time
from pathlib import Path

TOOLKIT_ROOT = Path(__file__).resolve().parent.parent
STATE_DIR = TOOLKIT_ROOT / "state"
CACHE_FILE = STATE_DIR / "usage_cache.json"
CTX_CACHE_FILE = STATE_DIR / "context_cache.json"
CONFIG_FILE = STATE_DIR / "handover_config.json"
TELEMETRY_FILE = STATE_DIR / "quota_telemetry.jsonl"
LOCK_FILE = STATE_DIR / "usage_refresh.lock"

# Scan Desktop App, CLI, and IDE brain directories and pick whichever session updated most recently.
BRAIN_SOURCES: tuple[tuple[str, Path], ...] = (
    ("APP", Path.home() / ".gemini" / "antigravity" / "brain"),
    ("CLI", Path.home() / ".gemini" / "antigravity-cli" / "brain"),
    ("IDE", Path.home() / ".gemini" / "antigravity-ide" / "brain"),
)

CACHE_TTL_SECONDS = 60
FIVE_HOUR_SECONDS = 5 * 3600
WEEKLY_SECONDS = 7 * 86400

# Gemini 4 nominal context window is 1,048,576 tokens (~1M).
# Default smart safety ceiling is 350k (warm prefix cache makes mid-task work up to 300k-350k cost-efficient,
# while repo/milestone switches >= 80k trigger clean task-boundary handovers).
MODEL_MAX_CONTEXT_TOKENS = 1_048_576
DEFAULT_CEILING_TOKENS = 350_000
DEFAULT_WARN_TOKENS = 220_000


def load_thresholds() -> tuple[int, int]:
    warn_t = DEFAULT_WARN_TOKENS
    ceil_t = DEFAULT_CEILING_TOKENS
    if CONFIG_FILE.exists():
        try:
            cfg = json.loads(CONFIG_FILE.read_text(encoding="utf-8"))
            ceil_t = int(cfg.get("safety_ceiling_tokens") or DEFAULT_CEILING_TOKENS)
            warn_t = int(cfg.get("warn_tokens") or DEFAULT_WARN_TOKENS)
        except Exception:
            pass
    return max(1, warn_t), max(warn_t + 1, ceil_t)


def find_agy_binary() -> str:
    found = shutil.which("agy")
    if found:
        return found
    for candidate in (
        Path.home() / ".local" / "bin" / "agy",
        Path("/opt/homebrew/bin/agy"),
        Path("/usr/local/bin/agy"),
    ):
        if candidate.exists():
            return str(candidate)
    return "agy"


def refresh_cache_sync() -> dict | None:
    STATE_DIR.mkdir(parents=True, exist_ok=True)
    try:
        LOCK_FILE.write_text(str(os.getpid()))
        env = os.environ.copy()
        extra_paths = [
            str(Path.home() / ".local" / "bin"),
            "/opt/homebrew/bin",
            "/usr/local/bin",
        ]
        env["PATH"] = ":".join(extra_paths + [env.get("PATH", "")])
        proc = subprocess.run(
            [find_agy_binary(), "usage", "--json"],
            capture_output=True,
            text=True,
            timeout=8,
            env=env,
        )
        if proc.returncode != 0 or not proc.stdout.strip():
            return None

        raw_json = None
        for line in reversed(proc.stdout.strip().splitlines()):
            line = line.strip()
            if line.startswith("{") and line.endswith("}"):
                raw_json = json.loads(line)
                break
        if not raw_json:
            raw_json = json.loads(proc.stdout)

        payload = {
            "fetched_at": time.time(),
            "fetched_iso": dt.datetime.now(dt.timezone.utc).isoformat(),
            "raw": raw_json,
        }
        tmp_path = CACHE_FILE.with_suffix(".tmp")
        tmp_path.write_text(json.dumps(payload, indent=2))
        tmp_path.replace(CACHE_FILE)
        return payload
    except Exception:
        return None
    finally:
        try:
            LOCK_FILE.unlink(missing_ok=True)
        except Exception:
            pass


def trigger_background_refresh() -> None:
    try:
        if LOCK_FILE.exists() and (time.time() - LOCK_FILE.stat().st_mtime) < 15:
            return
        subprocess.Popen(
            [sys.executable, str(Path(__file__).resolve()), "--refresh"],
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
            stdin=subprocess.DEVNULL,
            start_new_session=True,
        )
    except Exception:
        pass


def load_usage_payload(force_sync: bool = False) -> dict | None:
    if force_sync:
        fresh = refresh_cache_sync()
        if fresh:
            return fresh

    if CACHE_FILE.exists():
        try:
            cached = json.loads(CACHE_FILE.read_text())
            age = time.time() - float(cached.get("fetched_at", 0))
            if age >= CACHE_TTL_SECONDS:
                trigger_background_refresh()
            return cached
        except Exception:
            pass

    return refresh_cache_sync()


def extract_latest_row_from_transcript(t_path: Path, max_scan_bytes: int = 2_097_152) -> dict | None:
    """
    Scans backward in 64 KB chunks from EOF so large parallel tool-call outputs
    logged after a PLANNER_RESPONSE never hide the latest token counts.
    """
    try:
        with t_path.open("rb") as f:
            f.seek(0, os.SEEK_END)
            file_size = f.tell()
            if file_size <= 0:
                return None

            chunk_size = 65536
            scanned = 0
            carry = b""
            pos = file_size

            while pos > 0 and scanned < max_scan_bytes:
                read_len = min(chunk_size, pos)
                pos -= read_len
                scanned += read_len
                f.seek(pos, os.SEEK_SET)
                buf = f.read(read_len) + carry

                lines = buf.split(b"\n")
                if pos > 0:
                    carry = lines[0]
                    candidate_lines = lines[1:]
                else:
                    carry = b""
                    candidate_lines = lines

                for raw_line in reversed(candidate_lines):
                    s = raw_line.strip()
                    if not s.startswith(b"{"):
                        continue
                    try:
                        row = json.loads(s.decode("utf-8", errors="ignore"))
                    except Exception:
                        continue
                    inp = int(row.get("input_tokens") or 0)
                    cache = int(row.get("cache_read_tokens") or 0)
                    out = int(row.get("output_tokens") or 0)
                    if (inp + cache) > 0:
                        return {
                            "input_tokens": inp,
                            "cache_read_tokens": cache,
                            "output_tokens": out,
                            "tokens": inp + cache + out,
                            "model": str(row.get("model") or ""),
                            "step_index": int(row.get("step_index") or 0),
                        }
    except Exception:
        return None
    return None


def read_last_turn_burn(conv_id: str) -> float | None:
    if not conv_id or not TELEMETRY_FILE.exists():
        return None
    try:
        with TELEMETRY_FILE.open("rb") as f:
            f.seek(0, os.SEEK_END)
            size = f.tell()
            f.seek(max(0, size - 32768), os.SEEK_SET)
            tail = f.read().decode("utf-8", errors="ignore")
        for line in reversed(tail.splitlines()):
            line = line.strip()
            if not line.startswith("{"):
                continue
            row = json.loads(line)
            if row.get("conversation_id") == conv_id and row.get("five_hour_delta_pct") is not None:
                val = float(row["five_hour_delta_pct"])
                if val >= 0.0:
                    return round(val, 2)
    except Exception:
        pass
    return None


def update_context_from_stdin(stdin_raw: str) -> dict | None:
    if not stdin_raw or not stdin_raw.strip():
        return None
    try:
        data = json.loads(stdin_raw)
        if not isinstance(data, dict):
            return None
        cw = data.get("context_window") or data.get("contextWindow") or {}
        tokens = None
        if isinstance(cw, dict):
            for key in ("used_tokens", "usedTokens", "current_tokens", "total_input_tokens", "tokens"):
                if isinstance(cw.get(key), (int, float)) and cw[key] > 0:
                    tokens = int(cw[key])
                    break
        if tokens is not None:
            STATE_DIR.mkdir(parents=True, exist_ok=True)
            snap = {
                "updated_at": time.time(),
                "conversation_id": data.get("conversation_id") or data.get("conversationId") or "",
                "model": data.get("model") or "",
                "tokens": tokens,
                "source": "CLI",
            }
            CTX_CACHE_FILE.write_text(json.dumps(snap))
            return snap
    except Exception:
        pass
    return None


def read_latest_transcript_context() -> dict:
    """
    Reads the most recently updated Antigravity Desktop App, CLI, or IDE transcript.jsonl
    to compute exact live context usage, prefix-cache hit %, and smart handover status.
    """
    warn_tokens, ceiling_tokens = load_thresholds()
    target_label = f"{ceiling_tokens // 1000}k"

    default = {
        "tokens": 0,
        "input_tokens": 0,
        "cache_read_tokens": 0,
        "output_tokens": 0,
        "cache_hit_pct": 0.0,
        "last_turn_burn_pct": None,
        "tokens_label": "0k",
        "target_tokens": ceiling_tokens,
        "target_label": target_label,
        "max_window_tokens": MODEL_MAX_CONTEXT_TOKENS,
        "handover_pct": 0.0,
        "window_pct": 0.0,
        "status": "FRESH",
        "source": "APP",
        "model": "",
        "conversation_id": "",
        "full_conversation_id": "",
        "active": False,
    }

    best_transcript: Path | None = None
    best_source = "APP"
    best_mtime = 0.0

    for source_tag, brain_dir in BRAIN_SOURCES:
        try:
            if not brain_dir.exists():
                continue
            for conv_dir in brain_dir.iterdir():
                if not conv_dir.is_dir():
                    continue
                t_path = conv_dir / ".system_generated" / "logs" / "transcript.jsonl"
                try:
                    st = t_path.stat()
                    if st.st_mtime > best_mtime:
                        best_mtime = st.st_mtime
                        best_transcript = t_path
                        best_source = source_tag
                except Exception:
                    continue
        except Exception:
            continue

    tokens = 0
    inp_tokens = 0
    cache_tokens = 0
    out_tokens = 0
    model_name = ""
    conv_id = ""
    source = best_source

    if best_transcript is not None:
        conv_id = best_transcript.parent.parent.parent.name
        parsed = extract_latest_row_from_transcript(best_transcript)
        if parsed is not None:
            tokens = parsed["tokens"]
            inp_tokens = parsed["input_tokens"]
            cache_tokens = parsed["cache_read_tokens"]
            out_tokens = parsed["output_tokens"]
            model_name = parsed["model"]

    # Fallback to stdin/persisted cache if transcript wasn't readable inside a restricted sandbox
    if tokens == 0 and CTX_CACHE_FILE.exists():
        try:
            snap = json.loads(CTX_CACHE_FILE.read_text())
            tokens = int(snap.get("tokens") or 0)
            inp_tokens = int(snap.get("input_tokens") or 0)
            cache_tokens = int(snap.get("cache_read_tokens") or 0)
            out_tokens = int(snap.get("output_tokens") or 0)
            model_name = str(snap.get("model") or "")
            conv_id = str(snap.get("conversation_id") or "")
            source = str(snap.get("source") or "APP")
        except Exception:
            pass
    elif tokens > 0:
        try:
            STATE_DIR.mkdir(parents=True, exist_ok=True)
            CTX_CACHE_FILE.write_text(
                json.dumps(
                    {
                        "updated_at": time.time(),
                        "conversation_id": conv_id,
                        "source": source,
                        "model": model_name,
                        "tokens": tokens,
                        "input_tokens": inp_tokens,
                        "cache_read_tokens": cache_tokens,
                        "output_tokens": out_tokens,
                    }
                )
            )
        except Exception:
            pass

    if tokens <= 0:
        return default

    prompt_total = inp_tokens + cache_tokens
    cache_hit_pct = round((cache_tokens / prompt_total) * 100.0, 1) if prompt_total > 0 else 0.0
    handover_pct = round((tokens / ceiling_tokens) * 100.0, 1)
    window_pct = round((tokens / MODEL_MAX_CONTEXT_TOKENS) * 100.0, 1)
    tokens_k = f"{tokens / 1000.0:.0f}k" if tokens >= 10000 else f"{tokens / 1000.0:.1f}k"

    if tokens >= ceiling_tokens:
        status = "HANDOVER"
    elif tokens >= warn_tokens:
        status = "MILESTONE"
    else:
        status = "SHARP"

    last_burn = read_last_turn_burn(conv_id)

    return {
        "tokens": tokens,
        "input_tokens": inp_tokens,
        "cache_read_tokens": cache_tokens,
        "output_tokens": out_tokens,
        "cache_hit_pct": cache_hit_pct,
        "last_turn_burn_pct": last_burn,
        "tokens_label": tokens_k,
        "target_tokens": ceiling_tokens,
        "target_label": target_label,
        "max_window_tokens": MODEL_MAX_CONTEXT_TOKENS,
        "handover_pct": handover_pct,
        "window_pct": window_pct,
        "status": status,
        "source": source,
        "model": model_name,
        "conversation_id": conv_id[:8] if conv_id else "",
        "full_conversation_id": conv_id,
        "active": True,
    }


def parse_iso_utc(ts: str | None) -> dt.datetime | None:
    if not ts:
        return None
    try:
        if ts.endswith("Z"):
            ts = ts[:-1] + "+00:00"
        parsed = dt.datetime.fromisoformat(ts)
        if parsed.tzinfo is None:
            parsed = parsed.replace(tzinfo=dt.timezone.utc)
        return parsed.astimezone(dt.timezone.utc)
    except Exception:
        return None


def format_duration_short(seconds: float) -> str:
    if seconds <= 0:
        return "resetting"
    s = int(seconds)
    days, rem = divmod(s, 86400)
    hours, rem = divmod(rem, 3600)
    mins, _ = divmod(rem, 60)
    if days > 0:
        return f"{days}d {hours}h"
    if hours > 0:
        return f"{hours}h {mins:02d}m"
    return f"{mins}m"


def compute_metrics(payload: dict | None) -> dict:
    now_utc = dt.datetime.now(dt.timezone.utc)
    now_local = now_utc.astimezone()

    result = {
        "ok": False,
        "updated_at_local": now_local.strftime("%I:%M %p").lstrip("0"),
        "cache_age_seconds": None,
        "five_hour": {
            "quota_used_pct": 0.0,
            "quota_remaining_pct": 100.0,
            "clock_elapsed_pct": 0.0,
            "seconds_until_reset": 0,
            "time_left_label": "fresh window",
            "reset_local_label": "—",
            "active": False,
        },
        "weekly": {
            "quota_used_pct": 0.0,
            "quota_remaining_pct": 100.0,
            "clock_elapsed_pct": 0.0,
            "seconds_until_reset": 0,
            "time_left_label": "fresh window",
            "reset_local_label": "—",
            "active": False,
        },
        "context": read_latest_transcript_context(),
    }

    if not payload:
        return result

    result["cache_age_seconds"] = max(0, int(time.time() - float(payload.get("fetched_at", time.time()))))
    groups = (
        payload.get("raw", {})
        .get("command", {})
        .get("data", {})
        .get("groups", [])
    )

    gemini_buckets = []
    for g in groups:
        if "gemini" in g.get("name", "").lower():
            gemini_buckets = g.get("buckets", [])
            break

    if not gemini_buckets and groups:
        gemini_buckets = groups[0].get("buckets", [])

    for b in gemini_buckets:
        window = b.get("window", "")
        bid = b.get("id", "")
        rem_frac = float(b.get("remaining_fraction", 1.0))
        rem_frac = max(0.0, min(1.0, rem_frac))
        used_pct = round((1.0 - rem_frac) * 100.0, 1)
        rem_pct = round(rem_frac * 100.0, 1)
        reset_dt = parse_iso_utc(b.get("reset_time"))

        is_5h = window == "5h" or "5h" in bid
        is_weekly = window == "weekly" or "weekly" in bid
        if not (is_5h or is_weekly):
            continue

        total_window = FIVE_HOUR_SECONDS if is_5h else WEEKLY_SECONDS
        target = result["five_hour"] if is_5h else result["weekly"]

        if reset_dt and reset_dt > now_utc:
            secs_left = (reset_dt - now_utc).total_seconds()
            secs_left = min(float(total_window), max(0.0, secs_left))
            elapsed_pct = round(((total_window - secs_left) / total_window) * 100.0, 1)
            local_reset = reset_dt.astimezone()
            if is_5h:
                reset_str = local_reset.strftime("%I:%M %p").lstrip("0")
            else:
                reset_str = local_reset.strftime("%a %b %-d, %I:%M %p")
            target.update(
                {
                    "quota_used_pct": used_pct,
                    "quota_remaining_pct": rem_pct,
                    "clock_elapsed_pct": max(0.0, min(100.0, elapsed_pct)),
                    "seconds_until_reset": int(secs_left),
                    "time_left_label": format_duration_short(secs_left),
                    "reset_local_label": reset_str,
                    "active": True,
                }
            )
        else:
            target.update(
                {
                    "quota_used_pct": 0.0 if (reset_dt and reset_dt <= now_utc) else used_pct,
                    "quota_remaining_pct": 100.0 if (reset_dt and reset_dt <= now_utc) else rem_pct,
                    "clock_elapsed_pct": 0.0,
                    "seconds_until_reset": 0,
                    "time_left_label": "ready (5h)" if is_5h else "ready (7d)",
                    "reset_local_label": "not started",
                    "active": False,
                }
            )

    result["ok"] = True
    return result


def ansi_color_for_pct(used_pct: float, warn: float = 60.0, crit: float = 85.0) -> str:
    if used_pct >= crit:
        return "\033[38;5;203m"  # Coral Red
    if used_pct >= warn:
        return "\033[38;5;214m"  # Amber
    return "\033[38;5;78m"       # Emerald Green


def make_bar(pct: float, width: int = 7, color: str = "") -> str:
    reset = "\033[0m"
    dim = "\033[38;5;240m"
    clamped = max(0.0, min(100.0, pct))
    filled = int(round((clamped / 100.0) * width))
    empty = width - filled
    fill_str = "█" * filled
    empty_str = "░" * empty
    if color:
        return f"{color}{fill_str}{reset}{dim}{empty_str}{reset}"
    return f"{fill_str}{empty_str}"


def render_terminal_bar(metrics: dict) -> str:
    reset = "\033[0m"
    bold = "\033[1m"
    dim = "\033[38;5;245m"
    cyan = "\033[38;5;75m"
    sep = f" {dim}│{reset} "

    ctx = metrics.get("context", {})
    ctx_pct = float(ctx.get("handover_pct", 0.0))
    ctx_c = ansi_color_for_pct(ctx_pct, warn=63.0, crit=95.0)
    ctx_bar = make_bar(ctx_pct, width=7, color=ctx_c)
    cache_hit = float(ctx.get("cache_hit_pct", 0.0))
    src = ctx.get("source", "APP")
    ctx_part = (
        f"{bold}CTX·{src}{reset} {ctx_bar} {ctx_c}{ctx.get('tokens_label', '0k')}/{ctx.get('target_label', '350k')}{reset} "
        f"{dim}({cache_hit:.0f}% cache · {ctx.get('status', 'SHARP')}){reset}"
    )

    if not metrics.get("ok"):
        return f"⚡ {dim}Quota syncing…{reset}{sep}{ctx_part}"

    fh = metrics["five_hour"]
    wk = metrics["weekly"]

    fh_c = ansi_color_for_pct(fh["quota_used_pct"])
    wk_c = ansi_color_for_pct(wk["quota_used_pct"])

    fh_q_bar = make_bar(fh["quota_used_pct"], width=6, color=fh_c)
    wk_q_bar = make_bar(wk["quota_used_pct"], width=6, color=wk_c)

    fh_part = (
        f"{bold}5H{reset} {fh_q_bar} {fh_c}{fh['quota_used_pct']:.0f}%{reset} "
        f"{dim}· ⏱ {cyan}{fh['clock_elapsed_pct']:.0f}%{reset} {dim}({fh['time_left_label']}){reset}"
    )
    wk_part = (
        f"{bold}WK{reset} {wk_q_bar} {wk_c}{wk['quota_used_pct']:.0f}%{reset} "
        f"{dim}· ⏱ {cyan}{wk['clock_elapsed_pct']:.0f}%{reset} {dim}({wk['time_left_label']}){reset}"
    )
    return f"⚡ {fh_part}{sep}{wk_part}{sep}{ctx_part}"


def main() -> int:
    args = set(sys.argv[1:])
    if "--refresh" in args:
        ok = refresh_cache_sync() is not None
        _ = read_latest_transcript_context()
        return 0 if ok else 1

    if not sys.stdin.isatty() and "--json" not in args:
        try:
            raw_in = sys.stdin.read()
            update_context_from_stdin(raw_in)
        except Exception:
            pass

    payload = load_usage_payload(force_sync=("--sync" in args))
    metrics = compute_metrics(payload)

    if "--json" in args:
        print(json.dumps(metrics, indent=2))
        return 0

    print(render_terminal_bar(metrics))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
