#!/usr/bin/env bash
# Balance playtest (roadmap G3): bots play seeded games for parties of 2-4 and every
# class mix, then print a table (rooms reached, rounds per fight, damage, potions, rests,
# wipes by depth, causes of death). Flags go to game/tests/playtest.gd, e.g.
#   scripts/playtest.sh --seeds=25 --sizes=2,3,4 --bot=sensible
# See docs/TESTING.md ("Balance playtests").
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
GODOT="${GODOT:-}"
if [[ -z "$GODOT" ]]; then
  if [[ -x "$ROOT/.tools/godot" ]]; then GODOT="$ROOT/.tools/godot"; else GODOT="godot"; fi
fi
"$GODOT" --headless --path "$ROOT/game" --import >/dev/null 2>&1 || true
TIMEOUT=()
if command -v timeout >/dev/null; then TIMEOUT=(timeout 1800)
elif command -v gtimeout >/dev/null; then TIMEOUT=(gtimeout 1800); fi
${TIMEOUT[@]+"${TIMEOUT[@]}"} "$GODOT" --headless --path "$ROOT/game" res://tests/playtest.tscn -- "$@" 2>&1 | grep -vE "^Godot Engine|^$"
exit "${PIPESTATUS[0]}"
