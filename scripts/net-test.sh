#!/usr/bin/env bash
# Online play end to end on this machine: a headless host (2 hot-seat heroes) and two
# headless friends on 127.0.0.1, each played by the smoke bot (main.gd --bot; docs/DEBUG.md).
# Checks that
#   - every peer ends each round with the same party (names, owners), map and view hash;
#   - each friend gets the class, species and background it asked for in its hello, and
#     Ann's hand-picked build (point buy, her own background increase and skills) too;
#   - the host's new delve (as R after a wipe) reaches both friends, who keep a hero each;
#   - a friend with another version is turned away with a readable reason;
#   - friends land back in the menu, saying why, when the host quits;
#   - the payload bytes the host counts out to each friend are the bytes that friend counts
#     in, exactly, over the whole run (and back); snapshot sizes and their average printed.
#   scripts/net-test.sh [port]        (default 24565; uses UDP port and port+1 for discovery)
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
GODOT="${GODOT:-}"
if [[ -z "$GODOT" ]]; then
  if [[ -x "$ROOT/.tools/godot" ]]; then GODOT="$ROOT/.tools/godot"; else GODOT="godot"; fi
fi
PORT="${1:-24565}"
STEPS=120
# GNU timeout is `gtimeout` on macOS with Homebrew coreutils; run uncapped if neither exists.
TIMEOUT=()
if command -v timeout >/dev/null; then TIMEOUT=(timeout 120)
elif command -v gtimeout >/dev/null; then TIMEOUT=(gtimeout 120); fi

"$GODOT" --headless --path "$ROOT/game" --import >/dev/null 2>&1 || true

DIR="$(mktemp -d)"
PIDS=""
cleanup() {
  for p in $PIDS; do kill "$p" 2>/dev/null || true; done
  rm -rf "$DIR"
}
trap cleanup EXIT

# run NAME ARGS...: one headless copy of the game in the background, output in $DIR/NAME.log
run() {
  local name="$1"; shift
  ${TIMEOUT[@]+"${TIMEOUT[@]}"} "$GODOT" --headless --path "$ROOT/game" -- "$@" >"$DIR/$name.log" 2>&1 &
  PIDS="$PIDS $!"
  eval "PID_$name=$!"
}

run host --host --port="$PORT" --seed=42 --heroes=2 --name=Host --class=fighter --bot="$STEPS" --wait-friends=2 --restart --hold=4
sleep 2
# Ann hand-picks her hero (character creation by hand): point buy 8/14/15/15/10/8 (27
# points), Soldier's +2 Con +1 Dex, Nature and Religion: a Dwarf Wizard with max HP 10
# (6 + Con 17's +3 + Dwarven Toughness), AC 12, scores 8.15.17.15.10.8, a dagger.
ANN_BUILD='{"method":"pointbuy","scores":{"str":8,"dex":14,"con":15,"int":15,"wis":10,"cha":8},"increase":{"con":2,"dex":1},"skills":["nature","religion"]}'
ANN_EXPECT="10/12/8.15.17.15.10.8/dagger"
run ann --join="127.0.0.1:$PORT" --name=Ann --class=wizard --species=dwarf --background=soldier --build="$ANN_BUILD" --bot="$STEPS" --restart --bot-mouse
run bob --join="localhost:$PORT" --name=Bob --class=cleric --bot="$STEPS" --restart
run old --join="127.0.0.1:$PORT" --name=Old --bot --fake-version=0.0.0-old

FAILS=0
fail() { echo "FAIL: $*" >&2; FAILS=$((FAILS + 1)); }

for name in host ann bob old; do
  eval "pid=\$PID_$name"
  set +e
  wait "$pid"
  code=$?
  set -e
  [[ $code -eq 0 ]] || fail "$name exited with $code$([[ $code -eq 124 ]] && echo ' (timed out)')"
  if grep -qE "SCRIPT ERROR|Parse Error|Failed to load script" "$DIR/$name.log"; then
    fail "$name reported script errors"
  fi
done

# field LINE KEY: the value of KEY=... in a NETBOT/NETMENU line (no spaces in the value)
field() { echo "$1" | sed -n "s/.* $2=\([^ ]*\).*/\1/p"; }
party() { echo "$1" | sed -n 's/.* party=\[\(.*\)\]$/\1/p'; }
line() { grep -E "^$2" "$DIR/$1.log" | head -n 1 || true; }

ann_peer=""
bob_peer=""
for round in 1 2; do
  h="$(line host "NETBOT round=$round ")"
  a="$(line ann "NETBOT round=$round ")"
  b="$(line bob "NETBOT round=$round ")"
  for pair in "host:$h" "ann:$a" "bob:$b"; do
    who="${pair%%:*}"; l="${pair#*:}"
    if [[ -z "$l" ]]; then fail "round $round: no NETBOT line from $who"; continue; fi
    echo "$who: $l"
    [[ "$(field "$l" in_game)" == "true" ]] || fail "round $round: $who is not in the game"
    [[ "$(field "$l" controls_own)" == "true" ]] || fail "round $round: $who does not control a hero of its own"
  done
  [[ -n "$h" && -n "$a" && -n "$b" ]] || continue
  [[ "$(field "$h" authority)" == "true" && "$(field "$a" authority)" == "false" ]] || fail "round $round: wrong authority"
  ann_peer="$(field "$a" peer)"
  bob_peer="$(field "$b" peer)"
  for key in rooms level mode game_over view heroes builds; do
    hv="$(field "$h" $key)"
    [[ "$hv" == "$(field "$a" $key)" && "$hv" == "$(field "$b" $key)" ]] || fail "round $round: peers disagree on $key"
  done
  hp="$(party "$h")"
  [[ "$hp" == "$(party "$a")" && "$hp" == "$(party "$b")" ]] || fail "round $round: peers disagree on the party"
  # Host's two heroes first, then one hero per friend, owned by that friend; Old never joins.
  [[ "$(echo "$hp" | tr '|' '\n' | sort | tr '\n' '|')" == "$(printf 'Ann/%s\nBob/%s\nCompanion 2/1\nHost/1\n' "$ann_peer" "$bob_peer" | sort | tr '\n' '|')" ]] \
    || fail "round $round: unexpected party [$hp]"
  [[ "$hp" == "Host/1|Companion 2/1|"* ]] || fail "round $round: host's heroes should come first [$hp]"
  # The host's Fighter and its Rogue companion, then the heroes the friends asked for.
  [[ "$(field "$h" heroes)" == "Human-Fighter|Halfling-Rogue|"* ]] || fail "round $round: host's heroes are not Fighter + Rogue [$(field "$h" heroes)]"
  [[ "|$(field "$h" heroes)|" == *"|Dwarf-Wizard|"* && "|$(field "$h" heroes)|" == *"|Dwarf-Cleric|"* ]] \
    || fail "round $round: friends didn't get the heroes they chose [$(field "$h" heroes)]"
  [[ "|$(field "$h" builds)|" == *"|$ANN_EXPECT|"* ]] || fail "round $round: Ann's hand-picked build didn't arrive whole [$(field "$h" builds)]"
done

# Ann plays by mouse: her click-to-move walks crossed the network a step at a time.
m="$(line ann "NETMOUSE round=1 ")"
echo "ann: $m"
[[ -n "$m" && "$(field "$m" steps)" -gt 0 ]] || fail "Ann's clicks walked no steps over the network [$m]"

# The host's HUD tells friends where to join.
hud="$(line host "NETHUD round=1 ")"
echo "host: $hud"
[[ "$hud" == "NETHUD round=1 Hosting on port $PORT · "*"(2 friends connected)" ]] || fail "the host's HUD doesn't show the port and friends"

# The restart: one more delve seen by everyone between rounds 1 and 2.
for who in host ann bob; do
  d1="$(field "$(line $who "NETBOT round=1 ")" delves)"
  d2="$(field "$(line $who "NETBOT round=2 ")" delves)"
  if [[ -z "$d1" || -z "$d2" || $((d2 - d1)) -ne 1 ]]; then fail "$who did not see exactly one new delve (delves $d1 -> $d2)"; fi
done

# Host quit: both friends back in the menu with the reason.
for who in ann bob; do
  m="$(line $who "NETMENU ")"
  echo "$who: $m"
  [[ "$m" == "NETMENU in_game=false menu=true hud=false map=false reason=The host closed the game (or the connection dropped)." ]] \
    || fail "$who did not return to the menu when the host quit"
done

# Wrong version: turned away with a readable reason, never in the game.
m="$(line old "NETMENU ")"
echo "old: $m"
[[ "$m" == *"menu=true"*"reason=Version mismatch: the host has Emberdeep "*", you have 0.0.0-old."* ]] || fail "a different version was not turned away with a reason"
[[ -z "$(line old "NETBOT ")" ]] || fail "the different version got into the game"

# Payload bytes (PerfCounters, Net.traffic): over the whole run, what the host counted out to
# each friend is exactly what that friend counted in from the host, and the other way round;
# every snapshot sent arrived; the snapshot sizes and their average are printed.
for who in ann bob old; do
  f="$(line $who "NETBYTES ")"
  me="$(field "$f" me)"
  h="$(grep -E "^NETBYTES role=host me=1 peer=$me " "$DIR/host.log" | head -n 1 || true)"
  echo "$who: $f"
  if [[ -z "$f" || -z "$me" || -z "$h" ]]; then fail "no NETBYTES lines for $who (peer ${me:-?}) from both sides"; continue; fi
  echo "host: $h"
  [[ "$(field "$h" out)" == "$(field "$f" in)" ]] || fail "$who: the host counted $(field "$h" out) bytes out, $who counted $(field "$f" in) in"
  [[ "$(field "$h" in)" == "$(field "$f" out)" ]] || fail "$who: $who counted $(field "$f" out) bytes out, the host counted $(field "$h" in) in"
  [[ "$(field "$h" snapshots)" == "$(field "$f" snapshots)" ]] || fail "$who: the host sent $(field "$h" snapshots) snapshots, $who got $(field "$f" snapshots)"
  [[ "$(field "$h" intents_in)" == "$(field "$f" intents_out)" ]] || fail "$who: $who sent $(field "$f" intents_out) intents, the host got $(field "$h" intents_in)"
  if [[ "$who" != old ]]; then
    [[ "$(field "$f" out)" -gt 0 && "$(field "$f" in)" -gt 0 && "$(field "$f" snapshots)" -gt 0 ]] || fail "$who: no traffic counted"
    echo "net-test: $who: $(field "$f" in) bytes in = host's out, $(field "$f" out) bytes out = host's in, $(field "$f" snapshots) snapshots (average $(field "$f" snapshot_avg) bytes, last $(field "$f" snapshot_last)), $(field "$f" intents_out) intents"
  fi
done
hb="$(line host "NETBYTES ")"
[[ -n "$hb" ]] && echo "net-test: the host sent snapshots of $(field "$hb" snapshot_avg) bytes on average (a broadcast counted once; last $(field "$hb" snapshot_last))"

if [[ $FAILS -gt 0 ]]; then
  for name in host ann bob old; do echo "----- $name.log"; tail -n 30 "$DIR/$name.log"; done >&2
  echo "net-test: $FAILS failure(s)" >&2
  exit 1
fi
echo "net-test: ok (host + 2 friends agree over 2 delves; a hand-picked hero arrives whole; wrong version refused; friends back in menu when host quits; payload bytes match both ways)"
