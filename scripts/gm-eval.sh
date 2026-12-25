#!/usr/bin/env bash
# GM eval harness (roadmap G8/M4): recorded fixtures (game/tests/gm_fixtures/) run through
# a game-master provider, with checks on each reply, printed as a score table.
#   scripts/gm-eval.sh                         offline storyteller: deterministic, runs in CI
#   scripts/gm-eval.sh --provider=local [--url=http://127.0.0.1:11434/v1/chat/completions] [--model=llama3.1:8b]
#   scripts/gm-eval.sh --provider=claude [--model=claude-opus-5-5] [--effort=low]   (needs ANTHROPIC_API_KEY)
#   ... --fixtures='room_*' --verbose --json=build/gm-eval.json --strict
# local/claude skip cleanly (exit 0) when no server or key is there. See docs/AI_GAME_MASTER.md.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
GODOT="${GODOT:-}"
if [[ -z "$GODOT" ]]; then
  if [[ -x "$ROOT/.tools/godot" ]]; then GODOT="$ROOT/.tools/godot"; else GODOT="godot"; fi
fi
"$GODOT" --headless --path "$ROOT/game" --import >/dev/null 2>&1 || true
TIMEOUT=()
CAP="${GM_EVAL_TIMEOUT:-3600}"   # seconds; CI sets less (the offline run takes a few)
if command -v timeout >/dev/null; then TIMEOUT=(timeout "$CAP")
elif command -v gtimeout >/dev/null; then TIMEOUT=(gtimeout "$CAP"); fi
ARGS=()
for a in "$@"; do   # --json= is relative to where you run this, not to game/
  if [[ "$a" == --json=* && "${a#--json=}" != /* ]]; then
    a="--json=$PWD/${a#--json=}"
  fi
  if [[ "$a" == --json=* ]]; then mkdir -p "$(dirname "${a#--json=}")"; fi
  ARGS+=("$a")
done
LOG="$(mktemp)"
trap 'rm -f "$LOG"' EXIT
set +e
${TIMEOUT[@]+"${TIMEOUT[@]}"} "$GODOT" --headless --path "$ROOT/game" res://tests/gm_eval.tscn -- ${ARGS[@]+"${ARGS[@]}"} 2>&1 \
  | grep -vE "^Godot Engine|^$" | tee "$LOG"
STATUS=${PIPESTATUS[0]}
set -e
if grep -qE "SCRIPT ERROR|Parse Error|Failed to load script" "$LOG"; then
  echo "Script errors reported (see above)." >&2
  exit 1
fi
exit "$STATUS"
