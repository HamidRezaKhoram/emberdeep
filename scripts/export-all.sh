#!/usr/bin/env bash
# Builds release executables for every desktop platform from this one machine (Linux or macOS):
#   build/linux/emberdeep.x86_64      Linux x86_64, single file (data embedded)
#   build/windows/Emberdeep.exe       Windows x86_64, single file (data embedded), unsigned
#   build/macos/Emberdeep.zip         macOS universal (Intel + Apple silicon) Emberdeep.app, ad-hoc signed
# Needs export templates: run scripts/fetch-godot.sh --templates once.
#
#   scripts/export-all.sh                    # all three
#   scripts/export-all.sh linux windows      # just these
#   scripts/export-all.sh --package          # all three, plus ready-to-share files in build/dist/
#
# --package writes build/dist/Emberdeep-<version>-{linux-x86_64.tar.gz,windows-x86_64.exe,macos-universal.zip},
# Emberdeep-<version>-licenses.txt (the Credits screen's text: attributions, Godot's license
# notice, its third-party components and their licenses) and SHA256SUMS (a checksum of each).
# The Linux build goes in a .tar.gz so it stays executable after download. <version> is $VERSION
# if set (CI passes the tag), else config/version from game/project.godot.
# Exits non-zero if any export fails or an expected output is missing or implausibly small.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
GODOT="${GODOT:-}"
if [[ -z "$GODOT" ]]; then
  if [[ -x "$ROOT/.tools/godot" ]]; then GODOT="$ROOT/.tools/godot"; else GODOT="godot"; fi
fi

PACKAGE=0
TARGETS=()
for arg in "$@"; do
  case "$arg" in
    --package) PACKAGE=1 ;;
    linux|windows|macos) TARGETS+=("$arg") ;;
    -h|--help) sed -n '2,16p' "$0"; exit 0 ;;
    *) echo "Unknown argument: $arg (expected linux, windows, macos or --package)" >&2; exit 2 ;;
  esac
done
if [[ ${#TARGETS[@]} -eq 0 ]]; then TARGETS=(linux windows macos); fi

# target -> preset name in game/export_presets.cfg, and output path
preset_of() { case "$1" in linux) echo "Linux" ;; windows) echo "Windows Desktop" ;; macos) echo "macOS" ;; esac; }
output_of() {
  case "$1" in
    linux) echo "$ROOT/build/linux/emberdeep.x86_64" ;;
    windows) echo "$ROOT/build/windows/Emberdeep.exe" ;;
    macos) echo "$ROOT/build/macos/Emberdeep.zip" ;;
  esac
}
# The engine alone is >50 MB on every platform, so anything under 20 MB is a broken export.
MIN_SIZE=20000000
size_of() { wc -c <"$1" | tr -d ' '; }

"$GODOT" --headless --path "$ROOT/game" --import >/dev/null 2>&1 || true

failed=0
for t in "${TARGETS[@]}"; do
  out="$(output_of "$t")"
  mkdir -p "$(dirname "$out")"
  rm -f "$out" # never let a stale build pass the check below
  echo "== Exporting $t -> ${out#"$ROOT"/}"
  if ! "$GODOT" --headless --path "$ROOT/game" --export-release "$(preset_of "$t")" "$out"; then
    echo "!! Godot reported a failed export for $t" >&2
    failed=1
  fi
  if [[ ! -f "$out" ]]; then
    echo "!! Missing output: $out" >&2
    failed=1
    continue
  fi
  size="$(size_of "$out")"
  if (( size < MIN_SIZE )); then
    echo "!! Output too small ($size bytes): $out" >&2
    failed=1
  fi
  if [[ "$t" == linux ]]; then chmod +x "$out"; fi
done
if (( failed )); then
  echo "Export failed." >&2
  exit 1
fi

if (( PACKAGE )); then
  if [[ -z "${VERSION:-}" ]]; then
    VERSION="$(sed -n 's/^config\/version="\(.*\)"$/\1/p' "$ROOT/game/project.godot")"
  fi
  VERSION="${VERSION#v}"
  DIST="$ROOT/build/dist"
  rm -rf "$DIST" && mkdir -p "$DIST"
  for t in "${TARGETS[@]}"; do
    case "$t" in
      linux) tar -C "$ROOT/build/linux" -czf "$DIST/Emberdeep-$VERSION-linux-x86_64.tar.gz" emberdeep.x86_64 ;;
      windows) cp "$ROOT/build/windows/Emberdeep.exe" "$DIST/Emberdeep-$VERSION-windows-x86_64.exe" ;;
      macos) cp "$ROOT/build/macos/Emberdeep.zip" "$DIST/Emberdeep-$VERSION-macos-universal.zip" ;;
    esac
  done
  LICENSES="$DIST/Emberdeep-$VERSION-licenses.txt"
  "$GODOT" --headless --path "$ROOT/game" -s res://scripts/debug/write_credits.gd -- "$LICENSES" >/dev/null
  if ! grep -q "System Reference Document 5.2.1" "$LICENSES" || ! grep -q "This game uses Godot Engine" "$LICENSES"; then
    echo "!! $LICENSES is missing the attributions" >&2
    exit 1
  fi
  # sha256sum on Linux, shasum on macOS; names only, so `sha256sum -c SHA256SUMS` works in the folder
  if command -v sha256sum >/dev/null; then SUM=(sha256sum); else SUM=(shasum -a 256); fi
  (cd "$DIST" && "${SUM[@]}" Emberdeep-* >SHA256SUMS)
  (cd "$DIST" && "${SUM[@]}" -c SHA256SUMS >/dev/null) || { echo "!! SHA256SUMS does not verify" >&2; exit 1; }
fi

echo "Built:"
for t in "${TARGETS[@]}"; do
  out="$(output_of "$t")"
  printf '  %-8s %s (%s bytes)\n' "$t" "${out#"$ROOT"/}" "$(size_of "$out")"
done
if (( PACKAGE )); then
  for f in "$ROOT"/build/dist/*; do printf '  %-8s %s (%s bytes)\n' dist "${f#"$ROOT"/}" "$(size_of "$f")"; done
fi
