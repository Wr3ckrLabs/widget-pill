#!/usr/bin/env python3
"""
Antigravity Pure-Local SessionStart Hook — Injects state/latest_handover.md
into every new session with zero external/Notion dependencies.
"""

from __future__ import annotations

import json
import sys
from pathlib import Path

TOOLKIT_ROOT = Path("/Users/harishraghavendranbalaji/agy-toolkit")
STATE_DIR = TOOLKIT_ROOT / "state"
LATEST_HANDOVER_PATH = STATE_DIR / "latest_handover.md"
CONFIG_PATH = STATE_DIR / "handover_config.json"


def main() -> int:
    try:
        if not sys.stdin.isatty():
            _ = sys.stdin.read()
    except Exception:
        pass

    handover_text = ""
    if LATEST_HANDOVER_PATH.exists():
        try:
            handover_text = LATEST_HANDOVER_PATH.read_text(encoding="utf-8").strip()
        except Exception:
            handover_text = ""

    cfg = {}
    if CONFIG_PATH.exists():
        try:
            cfg = json.loads(CONFIG_PATH.read_text(encoding="utf-8"))
        except Exception:
            cfg = {}

    rules = cfg.get("handover_rules", [])

    headline = "Latest local handover loaded"
    for line in handover_text.splitlines():
        stripped = line.strip().lstrip("#").strip()
        if stripped:
            headline = stripped
            break

    banner = f"📋 **{headline}** *(pure-local checkpoint)*"

    rules_block = ""
    if rules:
        rules_block = "\nHANDOVER RULES:\n" + "\n".join(f"- {r}" for r in rules) + "\n"

    system_msg = (
        "[HANDOVER_SESSION_START]\n"
        "Source: /Users/harishraghavendranbalaji/agy-toolkit/state/latest_handover.md\n"
        f"{rules_block}\n"
        "--- LATEST HANDOVER ---\n"
        f"{handover_text or 'No local handover recorded yet.'}\n"
        "--- END HANDOVER ---\n"
        "Stay razor-sharp, concise, and step-by-step. Explain how things are built and what docs/files were read so the user can learn."
    )

    output = {
        "injectSteps": [
            {
                "systemMessage": {
                    "systemMessage": system_msg,
                    "metadata": {
                        "user_markdown": banner,
                    },
                }
            }
        ]
    }
    sys.stdout.write(json.dumps(output))
    sys.stdout.flush()
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
