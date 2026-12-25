#!/usr/bin/env bash
# The intent icons' honesty check (ROADMAP 0.9.0 T3): bots play seeded fights; before every
# creature's turn the intent icon the player last saw is compared with what it did; each
# mismatch is printed with its reason; then the same games run without previews and must end
# in the same state hashes. Flags go to game/tests/intent_check.gd:
#   scripts/intent-check.sh --fights=200 [--verbose]
# See docs/TESTING.md ("Intent icons").
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
GODOT="${GODOT:-}"
if [[ -z "$GODOT" ]]; then
  if [[ -x "$ROOT/.tools/godot" ]]; then GODOT="$ROOT/.tools/godot"; else GODOT="godot"; fi
fi
"$GODOT" --headless --path "$ROOT/game" --import >/dev/null 2>&1 || true
TIMEOUT=()
if command -v timeout >/dev/null; then TIMEOUT=(timeout 900)
elif command -v gtimeout >/dev/null; then TIMEOUT=(gtimeout 900); fi
${TIMEOUT[@]+"${TIMEOUT[@]}"} "$GODOT" --headless --path "$ROOT/game" res://tests/intent_check.tscn -- "$@" 2>&1 | grep -vE "^Godot Engine|^$"
exit "${PIPESTATUS[0]}"
