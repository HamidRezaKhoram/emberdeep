#!/usr/bin/env bash
# Sound census: bots play seeded games and count which sound each event would play,
# ranking the most-heard sounds (roadmap 0.7.0 T5; docs/ASSETS.md "Stand-in sounds").
#   scripts/sound-census.sh --seeds=5 --sizes=2,3,4 --top=10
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
${TIMEOUT[@]+"${TIMEOUT[@]}"} "$GODOT" --headless --path "$ROOT/game" res://tests/sound_census.tscn -- "$@" 2>&1 | grep -vE "^Godot Engine|^$"
exit "${PIPESTATUS[0]}"
