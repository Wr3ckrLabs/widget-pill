#!/usr/bin/env bash
set -euo pipefail

mkdir -p "$HOME/.gemini/config/skills/handover"
cp /Users/harishraghavendranbalaji/agy-toolkit/skills/handover/SKILL.md "$HOME/.gemini/config/skills/handover/SKILL.md"
cp /Users/harishraghavendranbalaji/agy-toolkit/hooks/hooks.json "$HOME/.gemini/config/hooks.json"

echo "Installed global skill: $HOME/.gemini/config/skills/handover/SKILL.md"
echo "Installed global hooks: $HOME/.gemini/config/hooks.json"
