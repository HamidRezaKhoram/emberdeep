#!/usr/bin/env bash
# Performance budgets: grows a 300-room dungeon and times the hot paths against
# game/tests/budgets.json. Exits 1 when anything is over budget. See docs/PERFORMANCE.md.
#
#   scripts/bench.sh                 the rules and the top-down map (headless), then the 2.5D
#                                    view's budgets when the build has the 2.5D board
#   scripts/bench.sh --view=2.5d     only the 2.5D view's budgets (0.13.0: draw calls, nodes, a
#                                    door, a new level, frame p95, lights per chunk, shadows)
#   scripts/bench.sh --view=top_down only the headless part
#   --board3d=res://tests/stub_board_3d_t6.gd   measure that board instead (the harness's STUB)
#
# The 2.5D part needs a real renderer: it runs in a window at 1280x720, under xvfb-run when
# there is no $DISPLAY (Linux; CI installs xvfb and Mesa). With no 2.5D board in the build
# (scripts/view3d/board_3d.gd) its lines are skips and it passes.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
GODOT="${GODOT:-}"
if [[ -z "$GODOT" ]]; then
  if [[ -x "$ROOT/.tools/godot" ]]; then GODOT="$ROOT/.tools/godot"; else GODOT="godot"; fi
fi
view=""
extra=()
for a in "$@"; do
  case "$a" in
    --view=*) view="${a#--view=}" ;;
    --board3d=*) extra+=("$a") ;;
    *) echo "bench.sh: unknown argument $a" >&2; exit 2 ;;
  esac
done
case "$view" in ""|2.5d|top_down) ;; *) echo "bench.sh: --view is 2.5d or top_down" >&2; exit 2 ;; esac
"$GODOT" --headless --path "$ROOT/game" --import >/dev/null 2>&1 || true
TIMEOUT=()
if command -v timeout >/dev/null; then TIMEOUT=(timeout 300)
elif command -v gtimeout >/dev/null; then TIMEOUT=(gtimeout 300); fi

status=0
if [[ "$view" != "2.5d" ]]; then
  set +e
  ${TIMEOUT[@]+"${TIMEOUT[@]}"} "$GODOT" --headless --path "$ROOT/game" res://tests/bench.tscn 2>&1 | grep -vE "^Godot Engine|^$"
  status=${PIPESTATUS[0]}
  set -e
fi
[[ "$view" == "top_down" ]] && exit "$status"

# the 2.5D view: a board in this build (or --board3d=), else every line a skip
board="game/scripts/view3d/board_3d.gd"
for a in ${extra[@]+"${extra[@]}"}; do board="game/${a#--board3d=res://}"; done
if [[ ! -f "$ROOT/$board" ]]; then
  echo "bench 2.5d: skipped: no 2.5D board in this build ($board); its budgets are measured once it is merged"
  exit "$status"
fi
WINDOW=()
if [[ "$(uname)" == "Linux" && -z "${DISPLAY:-}" ]]; then
  if command -v xvfb-run >/dev/null; then WINDOW=(xvfb-run -a -s "-screen 0 1280x720x24")
  else
    echo "bench 2.5d: FAIL: needs a window (no \$DISPLAY and no xvfb-run): install xvfb or run on a desktop" >&2
    exit 1
  fi
fi
set +e
${TIMEOUT[@]+"${TIMEOUT[@]}"} ${WINDOW[@]+"${WINDOW[@]}"} "$GODOT" --path "$ROOT/game" --resolution 1280x720 res://tests/bench.tscn -- --view=2.5d ${extra[@]+"${extra[@]}"} 2>&1 | grep -vE "^Godot Engine|^$|^OpenGL API"
s3=${PIPESTATUS[0]}
set -e
[[ $s3 -ne 0 ]] && status=$s3
exit "$status"
