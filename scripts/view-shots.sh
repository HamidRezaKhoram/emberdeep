#!/usr/bin/env bash
# 0.13.0 T6: the --ui-shots and --dev-shots pictures in both views (docs/DEBUG.md, "Pictures of
# both views"): OUT/top_down/{ui,dev}/ and OUT/2.5d/{ui,dev}/, each run with `--view=` and
# Godot's --fixed-fps 60 at 1280x720 (under xvfb-run when there is no $DISPLAY), from an empty
# user:// of its own (XDG_DATA_HOME under OUT) so the saved delves the Host page shows are the
# same in every run. In a build without the 2.5D board (scripts/view3d/board_3d.gd) the 2.5D
# runs print `VIEWSHOTS skipped` and take no pictures.
#
#   scripts/view-shots.sh OUT [--view=top_down|2.5d] [--ui-only|--dev-only] [--before=DIR]
#                             [--board3d=res://tests/stub_board_3d_t6.gd]
#
# --board3d= (debug builds) takes the 2.5D pictures through another board, e.g. the bench's
# STUB, to try the picture runs before the 2.5D board is merged.
#
# --before=DIR compares OUT/top_down with DIR/ui and DIR/dev (or DIR/top_down/{ui,dev}) using
# scripts/compare-shots.py and the noise files in scripts/shots-noise/: the top-down pictures
# must not change in 0.13.0 (view-contract.md section 8).
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
GODOT="${GODOT:-}"
if [[ -z "$GODOT" ]]; then
  if [[ -x "$ROOT/.tools/godot" ]]; then GODOT="$ROOT/.tools/godot"; else GODOT="godot"; fi
fi
OUT=""
views=(top_down 2.5d)
kinds=(ui dev)
before=""
extra=()
for a in "$@"; do
  case "$a" in
    --board3d=*) extra+=("$a") ;;
    --view=*) views=("${a#--view=}") ;;
    --ui-only) kinds=(ui) ;;
    --dev-only) kinds=(dev) ;;
    --before=*) before="${a#--before=}" ;;
    -*) echo "view-shots.sh: unknown argument $a" >&2; exit 2 ;;
    *) OUT="$a" ;;
  esac
done
[[ -n "$OUT" ]] || { awk 'NR > 1 && /^#/ { sub(/^# ?/, ""); print; next } NR > 1 { exit }' "$0"; exit 2; }
mkdir -p "$OUT"
OUT="$(cd "$OUT" && pwd)"
WINDOW=()
if [[ "$(uname)" == "Linux" && -z "${DISPLAY:-}" ]]; then WINDOW=(xvfb-run -a -s "-screen 0 1280x720x24"); fi
"$GODOT" --headless --path "$ROOT/game" --import >/dev/null 2>&1 || true

status=0
for v in "${views[@]}"; do
  for k in "${kinds[@]}"; do
    dir="$OUT/$v/$k"
    rm -rf "$dir" "$OUT/$v/xdg-$k"
    mkdir -p "$dir" "$OUT/$v/xdg-$k"
    if [[ "$k" == ui ]]; then
      args=(--ui-shots="$dir")
    else
      args=(--dev --seed=42 --world=hollow_hill --dev-level=3 --dev-shots="$dir")
    fi
    set +e
    XDG_DATA_HOME="$OUT/$v/xdg-$k" timeout 1800 ${WINDOW[@]+"${WINDOW[@]}"} "$GODOT" --path "$ROOT/game" --resolution 1280x720 --fixed-fps 60 \
      -- --view="$v" ${extra[@]+"${extra[@]}"} "${args[@]}" > "$OUT/$v/$k.log" 2>&1
    s=$?
    set -e
    n="$(find "$dir" -name '*.png' | wc -l | tr -d ' ')"
    if grep -q '^VIEWSHOTS skipped' "$OUT/$v/$k.log"; then
      echo "view-shots: $v $k: skipped (no 2.5D board in this build)"
    elif [[ $s -ne 0 || "$n" == 0 ]]; then
      echo "view-shots: $v $k: FAILED (exit $s, $n pictures; see $OUT/$v/$k.log)"
      status=1
    else
      echo "view-shots: $v $k: $n pictures in $dir"
    fi
  done
done

if [[ -n "$before" ]]; then
  for k in "${kinds[@]}"; do
    b="$before/$k"
    [[ -d "$before/top_down/$k" ]] && b="$before/top_down/$k"
    [[ -d "$b" && -d "$OUT/top_down/$k" ]] || continue
    echo "view-shots: top-down $k pictures against $b:"
    python3 "$ROOT/scripts/compare-shots.py" "$b" "$OUT/top_down/$k" --known="$ROOT/scripts/shots-noise/$k-1280x720.json" --diff="$OUT/diff-$k" || status=1
  done
fi
exit "$status"
