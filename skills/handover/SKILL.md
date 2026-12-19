---
name: handover
description: >-
  Read or write ultra-pointed local session handovers to
  `/Users/harishraghavendranbalaji/agy-toolkit/state/latest_handover.md` to
  prevent context rot across sessions. Activate whenever the user says
  "handover", "write handover", "save handover", "wrap up", or sets handover
  rules.
---

# Pure-Local Pointed Handover Skill

Keep every session sharp with 100% local, zero-fluff handovers stored in `/Users/harishraghavendranbalaji/agy-toolkit/state/latest_handover.md` (auto-injected by the `SessionStart` hook).

## Files
- **Active Handover**: `/Users/harishraghavendranbalaji/agy-toolkit/state/latest_handover.md`
- **Config & Thresholds**: `/Users/harishraghavendranbalaji/agy-toolkit/state/handover_config.json`
- **Quota & Cache Telemetry**: `/Users/harishraghavendranbalaji/agy-toolkit/state/quota_telemetry.jsonl`

## Workflow
1. Read `/Users/harishraghavendranbalaji/agy-toolkit/state/handover_config.json` for active `handover_rules` and token thresholds.
2. Overwrite `/Users/harishraghavendranbalaji/agy-toolkit/state/latest_handover.md` strictly under ~600 tokens using crisp bullets only:
   - **What Was Done** (files changed + verified behavior)
   - **Current State & Key Files**
   - **Open Questions / Test Findings**
   - **Next Exact Step**
3. Confirm in 1–2 lines that `latest_handover.md` is updated locally.
