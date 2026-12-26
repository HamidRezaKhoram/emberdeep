#!/usr/bin/env bash
# 0.13.0 is VIEW ONLY (docs/ROADMAP.md 0.13.0, docs/TESTING.md "View only"): nothing that decides
# what happens in a game may change since 0.12.0. This fails (exit 1) when anything changed under
#   game/scripts/core/  game/scripts/net/  game/scripts/gm/  game/data/
# (the rules, saves, the protocol, the game master and the rules' data), and under the
# generator's and the rules' files in game/scripts/world/ (dungeon_generator.gd, biomes.gd,
# pathfinder.gd) or the recorded replays (game/tests/replay_fixtures/: re-recording them would
# hide a rule change). The view's own files (map_view.gd, scripts/view/, scripts/view3d/, ...)
# may change freely.
#
# Two files under game/data/ hold no rules and are allowed to change (listed, not failed):
#   game/data/dev/generated.json  the dev gallery's hashes of make-placeholders.py's stand-ins
#                                 (0.13.0 T5 adds the 2.5D stand-ins; list-generated.py writes it)
#   game/data/credits.json        the Credits screen (a new open-licensed asset is credited there)
#
# What it compares against, the first that exists:
#   BASE=<commit or tag> (environment) or --base=<commit or tag>
#   the v0.12.0 tag (local only on the owner's machine; not always pushed)
#   commit 4484554 (Release 0.12.0, what v0.12.0 points at)
# In a shallow clone (CI's checkout defaults to depth 1) neither may be present: CI checks out
# with fetch-depth: 0; locally `git fetch --unshallow` or set BASE.
#
# By default it compares the base with the working tree, so uncommitted edits and new untracked
# files count too; --committed compares the base with HEAD only.
#
#   scripts/check-view-only.sh [--base=REV] [--committed]
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

PATHS=(game/scripts/core game/scripts/net game/scripts/gm game/data
  game/scripts/world/dungeon_generator.gd game/scripts/world/biomes.gd game/scripts/world/pathfinder.gd
  game/tests/replay_fixtures)
ALLOWED=(game/data/dev/generated.json game/data/credits.json)
FALLBACK_COMMIT=4484554
base="${BASE:-}"
committed=0
for a in "$@"; do
  case "$a" in
    --base=*) base="${a#--base=}" ;;
    --committed) committed=1 ;;
    -h|--help) awk 'NR > 1 && /^#/ { sub(/^# ?/, ""); print; next } NR > 1 { exit }' "$0"; exit 0 ;;
    *) echo "check-view-only: unknown argument $a" >&2; exit 2 ;;
  esac
done

have() { git rev-parse --verify -q "$1^{commit}" >/dev/null 2>&1; }
if [[ -z "$base" ]]; then
  if have v0.12.0; then base=v0.12.0
  elif have "$FALLBACK_COMMIT"; then base="$FALLBACK_COMMIT"
  else
    echo "check-view-only: neither the v0.12.0 tag nor commit $FALLBACK_COMMIT is in this clone." >&2
    echo "  Fetch the history (git fetch --unshallow, or actions/checkout with fetch-depth: 0) or set BASE=<rev>." >&2
    exit 2
  fi
elif ! have "$base"; then
  echo "check-view-only: BASE $base is not a commit in this clone." >&2
  exit 2
fi
base_commit="$(git rev-parse --short "$base^{commit}")"

if [[ $committed -eq 1 ]]; then
  changed="$(git diff --name-status "$base" HEAD -- "${PATHS[@]}")"
  untracked=""
else
  changed="$(git diff --name-status "$base" -- "${PATHS[@]}")"
  untracked="$(git ls-files --others --exclude-standard -- "${PATHS[@]}" | sed 's/^/?\t/')"
fi
all="$(printf '%s\n%s\n' "$changed" "$untracked" | sed '/^$/d')"
allowed=""
for f in "${ALLOWED[@]}"; do
  hit="$(printf '%s\n' "$all" | awk -F'\t' -v f="$f" '$NF == f')"
  if [[ -n "$hit" ]]; then
    allowed="$(printf '%s\n%s' "$allowed" "$hit")"
    all="$(printf '%s\n' "$all" | awk -F'\t' -v f="$f" '$NF != f')"
  fi
done
if [[ -n "$allowed" ]]; then
  echo "check-view-only: allowed (no rules in them):"
  printf '%s\n' "$allowed" | sed '/^$/d; s/^/  /'
fi

if [[ -n "$all" ]]; then
  n="$(printf '%s\n' "$all" | wc -l | tr -d ' ')"
  echo "check-view-only: FAIL: $n file(s) changed since $base ($base_commit) where 0.13.0 may change nothing:"
  printf '%s\n' "$all" | sed 's/^/  /'
  echo "0.13.0 is view only: no rule, save, protocol, generator or data change (docs/ROADMAP.md 0.13.0)."
  exit 1
fi
echo "check-view-only: ok: nothing changed since $base ($base_commit) under ${PATHS[*]}"
