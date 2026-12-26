#!/usr/bin/env bash
# Renders a .glb / .gltf model into the game's token PNGs (tools/render_sprites/README.md).
#   game/tools/render_sprites/render.sh --model=goblin.glb --out=game/art/monsters/goblin.png [--normals] [--facings=4] ...
#   game/tools/render_sprites/render.sh --self-test
# Paths may be relative to where you run it. Needs a display: uses xvfb-run when there is none.
set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
ROOT="$(cd "$HERE/../../.." && pwd)"
GODOT="${GODOT:-}"
if [[ -z "$GODOT" ]]; then
  if [[ -x "$ROOT/.tools/godot" ]]; then GODOT="$ROOT/.tools/godot"; else GODOT="godot"; fi
fi
ARGS=()
for a in "$@"; do
  case "$a" in
    --model=*|--out=*|--make-test-model=*)
      key="${a%%=*}"; val="${a#*=}"
      [[ "$val" == /* || "$val" == res://* || "$val" == user://* ]] || val="$PWD/$val"
      ARGS+=("$key=$val") ;;
    *) ARGS+=("$a") ;;
  esac
done
RUN=("$GODOT" --audio-driver Dummy --path "$ROOT/game" --rendering-method gl_compatibility res://tools/render_sprites/render_sprites.tscn -- "${ARGS[@]}")
if [[ -z "${DISPLAY:-}" ]] && command -v xvfb-run >/dev/null; then RUN=(xvfb-run -a "${RUN[@]}"); fi
exec "${RUN[@]}"
