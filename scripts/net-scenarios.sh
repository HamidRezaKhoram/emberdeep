#!/usr/bin/env bash
# Multiplayer scenarios beyond scripts/net-test.sh: headless host and bot friends on this
# machine (main.gd --bot; docs/DEBUG.md), each scenario ending with every peer agreeing on
# the party, the map and the view hash, and the host's recording replaying to the host's
# exact state hash (the deterministic-replay check; docs/TESTING.md).
#
#   party  host with 2 hot-seat heroes + 4 friends (a party of 6) over 3 delves;
#          a 7th hero is refused because the party is full
#   drop   a friend's game dies (no goodbye) on its turn in a fight: the host passes the
#          turn and plays on; with no seat kept (--away-minutes=0, as before 0.10.0) the
#          friend comes back and gets a fresh hero
#   late   a friend joins in the middle of a fight and gets a place in the initiative
#   spam   a friend floods the host with intents it must not get away with (other heroes,
#          out of turn, broken, debug, host-only RPCs): the replay proves none changed anything
#   looks  (0.9.0) a friend picks their hero's looks and every peer draws the same tokens;
#          three cheating clients send a hello whose looks have an unknown id, none at all, or
#          an unknown part, and a fourth (0.10.0) a Dragonborn whose ancestry no species has:
#          the host refuses each (Looks.problem(), SpeciesTraits.choice_problem())
#   lobby  (0.10.0) the host opens the table and waits in the lobby: two friends sit down and
#          mark themselves ready at different times; the host's start is refused while one isn't
#          ready and goes through once all are; every peer's lobby cards agree (the same hash);
#          a friend who comes after the start still joins
#   reconnect (0.10.0) a friend with 900 XP and an extra potion has their game killed on their
#          turn in a fight: their hero stays "away" (the turn passes on), a cheating client with
#          the same name and another client id is refused, and the friend rejoins from the same
#          install as the same hero with the same XP, level and items
#   save_resume (0.10.0) the host saves mid-level with two friends, everyone quits; the host
#          continues the save in the lobby, a cheating client with a friend's name and another
#          client id is refused, the two friends rejoin and take back their heroes (the same XP,
#          level, items, HP and conditions), and every peer agrees
#   chat_ping  (0.10.0 T3) the host and two friends each say 8 lines and make 5 pings at once:
#          every peer hears the 5 lines and 3 pings of each that the host's rate limits let
#          through (5 per 10 s, 3 per 5 s), the rest are refused with a line saying why, and no
#          chat line is in the GM's input, the rules' recording or the game's log
#   spectate  (0.10.0 T3) the host kills a friend's hero (the dev op): the friend watches a
#          living hero, keeps getting snapshots, sends no rules intent (its bot keeps pressing
#          keys) and the ones it forces through the RPC are all refused by the host; the host's
#          heroes are in god mode (the dev op), so they stand to be watched all scenario
#
#   scripts/net-scenarios.sh [--port=N] [--repeat=N] [scenario ...]   (default: all; port 24575)
# Uses UDP port N (and 24566 for the LAN beacon). NET_SCALE=2 doubles the waits (slow networks);
# NET_KEEP=1 keeps each scenario's logs (the folder is printed).
# bash reports the friend that "drop" kills on purpose as "Killed"; that is expected.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
GODOT="${GODOT:-}"
if [[ -z "$GODOT" ]]; then
  if [[ -x "$ROOT/.tools/godot" ]]; then GODOT="$ROOT/.tools/godot"; else GODOT="godot"; fi
fi
PORT=24575
REPEAT=1
SCENARIOS=""
for a in "$@"; do
  case "$a" in
    --port=*) PORT="${a#--port=}" ;;
    --repeat=*) REPEAT="${a#--repeat=}" ;;
    party|drop|late|spam|looks|lobby|reconnect|save_resume|chat_ping|spectate) SCENARIOS="$SCENARIOS $a" ;;
    *) echo "usage: $0 [--port=N] [--repeat=N] [party|drop|late|spam|looks|lobby|reconnect|save_resume|chat_ping|spectate ...]" >&2; exit 2 ;;
  esac
done
[[ -n "$SCENARIOS" ]] || SCENARIOS="party drop late spam looks lobby reconnect save_resume chat_ping spectate"
SCALE="${NET_SCALE:-1}"
# GNU timeout is `gtimeout` on macOS with Homebrew coreutils; run uncapped if neither exists.
CAP=$((240 * SCALE))
TIMEOUT=()
if command -v timeout >/dev/null; then TIMEOUT=(timeout "$CAP")
elif command -v gtimeout >/dev/null; then TIMEOUT=(gtimeout "$CAP"); fi

"$GODOT" --headless --path "$ROOT/game" --import >/dev/null 2>&1 || true

DIR=""
PIDS=""
NAMES=""
FAILS=0
cleanup() {
  for p in $PIDS; do kill "$p" 2>/dev/null || true; done
  if [[ -n "$DIR" ]]; then rm -rf "$DIR"; fi
}
trap cleanup EXIT

fail() { echo "FAIL [$SCENARIO]: $*" >&2; FAILS=$((FAILS + 1)); }

# run NAME ARGS...: one headless copy of the game in the background, output in $DIR/NAME.log
run() {
  local name="$1"; shift
  ${TIMEOUT[@]+"${TIMEOUT[@]}"} "$GODOT" --headless --path "$ROOT/game" -- "$@" >"$DIR/$name.log" 2>&1 &
  PIDS="$PIDS $!"
  NAMES="$NAMES $name"
  eval "PID_$name=$!"
}

line() { grep -E "^$2" "$DIR/$1.log" 2>/dev/null | head -n 1 || true; }
lines() { grep -E "^$2" "$DIR/$1.log" 2>/dev/null || true; }
field() { echo "$1" | sed -n "s/.* $2=\([^ ]*\).*/\1/p"; }
party() { echo "$1" | sed -n 's/.* party=\[\(.*\)\]$/\1/p'; }

# wait_for NAME REGEX SECONDS: until a line of NAME's log matches (0) or time runs out (1)
wait_for() {
  local until=$((SECONDS + $3 * SCALE))
  while [[ $SECONDS -lt $until ]]; do
    if grep -qE "$2" "$DIR/$1.log" 2>/dev/null; then return 0; fi
    sleep 0.2
  done
  return 1
}

# wait_until SECONDS COMMAND...: until COMMAND succeeds (0) or time runs out (1)
wait_until() {
  local until=$((SECONDS + $1 * SCALE)); shift
  while [[ $SECONDS -lt $until ]]; do
    if "$@"; then return 0; fi
    sleep 0.2
  done
  return 1
}

# finish [EXPECTED_CODE_NAME=CODE ...]: waits for every process; each must exit 0 (or the
# code given for it) and print no script errors.
finish() {
  local name pid code want
  for name in $NAMES; do
    eval "pid=\$PID_$name"
    set +e
    wait "$pid"
    code=$?
    set -e
    want=0
    for e in "$@"; do [[ "${e%%=*}" == "$name" ]] && want="${e#*=}"; done
    [[ $code -eq $want ]] || fail "$name exited with $code, expected $want$([[ $code -eq 124 ]] && echo ' (timed out)')"
    if grep -qE "SCRIPT ERROR|Parse Error|Failed to load script" "$DIR/$name.log"; then
      fail "$name reported script errors"
      grep -E -A3 "SCRIPT ERROR|Parse Error" "$DIR/$name.log" | head -n 12 >&2
    fi
  done
  PIDS=""
}

# agree ROUND_TAG PEER:ROUND ...: those NETBOT lines exist, are in the game, control a hero
# of their own and agree on rooms, mode, game over, view hash, looks, the tokens drawn (0.9.0)
# and party. Prints the party.
agree() {
  local tag="$1"; shift
  local first="" fl="" spec who r l
  for spec in "$@"; do
    who="${spec%%:*}"; r="${spec#*:}"
    l="$(line "$who" "NETBOT round=$r ")"
    if [[ -z "$l" ]]; then fail "$tag: no NETBOT round=$r from $who"; continue; fi
    echo "  $who: $(echo "$l" | cut -c1-150)..."
    [[ "$(field "$l" in_game)" == "true" ]] || fail "$tag: $who is not in the game"
    [[ "$(field "$l" controls_own)" == "true" ]] || fail "$tag: $who does not control a hero of its own"
    if [[ -z "$first" ]]; then first="$who"; fl="$l"; continue; fi
    for key in rooms mode game_over view looks tokens; do
      [[ "$(field "$l" $key)" == "$(field "$fl" $key)" ]] || fail "$tag: $who and $first disagree on $key"
    done
    [[ "$(party "$l")" == "$(party "$fl")" ]] || fail "$tag: $who and $first disagree on the party"
  done
  AGREED_PARTY="$(party "$fl")"
}

# replay_ok ROUND [HOST]: the host's recording of that round replays to the state hash the host
# printed in its NETBOT line (the same inputs give the same game).
replay_ok() {
  local r="$1" h="${2:-host}" rl file state out
  rl="$(line "$h" "NETREPLAY round=$r ")"
  file="$(field "$rl" file)"
  state="$(field "$(line "$h" "NETBOT round=$r ")" state)"
  if [[ -z "$file" || "$file" == "-" || ! -f "$file" ]]; then fail "round $r: the host saved no replay"; return; fi
  out="$(${TIMEOUT[@]+"${TIMEOUT[@]}"} "$GODOT" --headless --path "$ROOT/game" -- --replay="$file" 2>&1 | grep '^REPLAY' || true)"
  echo "  replay round $r: $out"
  [[ "$out" == *"matches=true"* ]] || fail "round $r: the host's replay does not reproduce its final state"
  [[ -n "$state" && "$(field "$out" hash)" == "$state" ]] || fail "round $r: the replay's hash is not the host's live state hash"
}

# friend_peers PARTY: owner ids other than 1, in party order
friend_peers() { echo "$1" | tr '|' '\n' | sed -n 's/.*\/\([0-9]*\)$/\1/p' | grep -v '^1$' || true; }

HOST_ARGS() { echo "--host --port=$PORT --name=Host --hold=4 --record=$DIR/host"; }
JOIN="127.0.0.1:$PORT"

# --- scenarios -------------------------------------------------------------------------

scenario_party() {
  # shellcheck disable=SC2046
  run host $(HOST_ARGS) --seed=7 --heroes=2 --bot=120 --wait-friends=4 --rounds=3 --restart
  sleep 2
  for n in Ann Bob Cid Dee; do run "$n" --join="$JOIN" --name="$n" --bot=120 --rounds=3 --restart; done
  if wait_for host "^NETBOT round=1 " 90; then
    run Eve --join="$JOIN" --name=Eve --bot
  else
    fail "the host never finished round 1"
  fi
  finish
  local r
  for r in 1 2 3; do
    echo " round $r"
    agree "round $r" host:$r Ann:$r Bob:$r Cid:$r Dee:$r
    local n
    n="$(echo "$AGREED_PARTY" | tr '|' '\n' | grep -c . || true)"
    [[ "$n" -eq 6 ]] || fail "round $r: party of $n, expected 6 [$AGREED_PARTY]"
    [[ "$AGREED_PARTY" == "Host/1|Companion 2/1|"* ]] || fail "round $r: the host's heroes should come first"
    [[ "$(friend_peers "$AGREED_PARTY" | sort -u | wc -l | tr -d ' ')" -eq 4 ]] || fail "round $r: not one hero per friend"
    replay_ok "$r"
  done
  for who in host Ann Bob Cid Dee; do
    local d1 d3
    d1="$(field "$(line "$who" "NETBOT round=1 ")" delves)"
    d3="$(field "$(line "$who" "NETBOT round=3 ")" delves)"
    if [[ -z "$d1" || -z "$d3" || $((d3 - d1)) -ne 2 ]]; then fail "$who did not see two new delves ($d1 -> $d3)"; fi
  done
  local m
  m="$(line Eve "NETMENU ")"
  echo "  Eve: $m"
  [[ "$m" == *"reason=The party is full (6 of 6 heroes)."* ]] || fail "a 7th hero was not refused as 'party is full'"
  [[ -z "$(line Eve "NETBOT ")" ]] || fail "the 7th hero got into the game"
}

# rejoined PEER: the host's line for a hero named Ann of another peer than PEER
rejoined() { lines host "NETPEER joined peer=" | grep ' name=Ann ' | grep -v "peer=$1 " | head -n 1 | grep . ; }

scenario_drop() {
  # shellcheck disable=SC2046
  # --await-drop: the host's bot doesn't spend its 200 steps while the friend's turn is up, so
  # however long the host takes to notice the crash (ENet: 5-12 s, longer under load) it has
  # steps left to play on with (it used to run out first: "the game did not go on").
  run host $(HOST_ARGS) --seed=42 --heroes=2 --bot=200 --wait-friends=1 --rounds=2 --gate="$DIR/gate" --await-drop --away-minutes=0
  sleep 2
  run ann1 --join="$JOIN" --name=Ann --bot=200 --drop-on-turn=crash
  local t0 t1
  if ! wait_for ann1 "^NETDROP" 90; then fail "the friend never dropped"; return; fi
  t0=$SECONDS
  local drop
  drop="$(line ann1 "NETDROP")"
  echo "  ann1: $drop"
  [[ "$drop" == "NETDROP peer="*" actor=h"* ]] || fail "the friend's turn in a fight never came ($drop)"
  local p
  p="$(field "$drop" peer)"
  if ! wait_for host "^NETPEER left peer=$p " 40; then fail "the host never noticed the dead friend"; fi
  t1=$SECONDS
  local left
  left="$(line host "NETPEER left peer=$p ")"
  echo "  host: $left (after $((t1 - t0)) s)"
  [[ "$(field "$left" bot_steps_left)" -ge 50 ]] 2>/dev/null || fail "the host's bot had too few steps left to play on ($(field "$left" bot_steps_left))"
  [[ $((t1 - t0)) -le $((15 * SCALE)) ]] || fail "the host took $((t1 - t0)) s to notice a dead friend (at most 15 s)"
  [[ "$(field "$left" heroes_left)" == "0" ]] || fail "the dead friend's hero is still in the party"
  [[ "$(field "$left" turn_owner)" != "$p" ]] || fail "the turn did not pass on from the dead friend"
  if [[ "$(field "$left" mode)" == "combat" && "$(field "$left" turn_owner)" == "0" && "$(field "$left" turn)" == "-" ]]; then
    fail "a fight with no one's turn"
  fi
  wait_for host "^NETBOT round=1 " 90 || fail "the host never finished round 1"
  [[ "$(field "$(line host "NETBOT round=1 ")" view)" != "$(field "$left" view)" ]] || fail "the game did not go on after the friend died"
  run ann2 --join="$JOIN" --name=Ann --bot=200
  wait_until 30 rejoined "$p" || fail "the friend could not come back"
  touch "$DIR/gate-2"
  finish ann1=137
  local first second
  first="$(lines host "NETPEER joined peer=$p " | head -n 1)"
  second="$(rejoined "$p")"
  echo "  host: $second"
  [[ -n "$second" && "$(field "$second" hero)" != "$(field "$first" hero)" ]] || fail "the friend did not get a fresh hero"
  local hp
  hp="$(field "$second" hp)"
  [[ -n "$hp" && "${hp%/*}" == "${hp#*/}" ]] || fail "the returning hero is not at full health ($hp)"
  echo " after the rejoin"
  agree "after the rejoin" host:2 ann2:1
  local q
  q="$(field "$second" peer)"
  [[ "$AGREED_PARTY" == "Host/1|Companion 2/1|Ann/$q" ]] || fail "party after the rejoin should be [Host/1|Companion 2/1|Ann/$q], is [$AGREED_PARTY]"
  if [[ "$(field "$(line host "NETBOT round=1 ")" game_over)" == "true" ]]; then
    echo "  note: the party had fallen before the friend came back"
  else
    [[ "$(field "$(line host "NETBOT round=1 ")" view)" != "$(field "$(line host "NETBOT round=2 ")" view)" ]] \
      || fail "the game did not go on after the rejoin"
  fi
  replay_ok 2
}

scenario_late() {
  # shellcheck disable=SC2046
  run host $(HOST_ARGS) --seed=42 --heroes=2 --bot=300 --hold-combat-for=1
  if ! wait_for host "^NETHOLD" 90; then fail "no fight started"; return; fi
  echo "  host: $(line host NETHOLD)"
  run bob --join="$JOIN" --name=Bob --bot=300
  finish
  local j
  j="$(lines host "NETPEER joined peer=" | grep ' name=Bob ' | head -n 1)"
  echo "  host: $j"
  [[ "$(field "$j" mode)" == "combat" ]] || fail "Bob did not join during the fight"
  [[ "$(field "$j" in_initiative)" == "true" ]] || fail "Bob joined the fight but has no place in the initiative"
  agree "late join" host:1 bob:1
  [[ "$AGREED_PARTY" == "Host/1|Companion 2/1|Bob/"* ]] || fail "unexpected party [$AGREED_PARTY]"
  replay_ok 1
}

scenario_spam() {
  # shellcheck disable=SC2046
  run host $(HOST_ARGS) --seed=42 --heroes=1 --bot=200 --wait-friends=2
  sleep 2
  run ann --join="$JOIN" --name=Ann --bot=200
  run eve --join="$JOIN" --name=Eve --bot=200 --spam
  finish
  agree "spam" host:1 ann:1 eve:1
  [[ "$(echo "$AGREED_PARTY" | sed 's/\/[0-9]*//g')" == "Host|Ann|Eve" || "$(echo "$AGREED_PARTY" | sed 's/\/[0-9]*//g')" == "Host|Eve|Ann" ]] \
    || fail "unexpected party [$AGREED_PARTY] (a second hello must not add a hero)"
  replay_ok 1
  local file out
  file="$(field "$(line host "NETREPLAY round=1 ")" file)"
  out="$(${TIMEOUT[@]+"${TIMEOUT[@]}"} "$GODOT" --headless --path "$ROOT/game" -- --replay="$file" --spam-check 2>&1 | grep '^SPAMCHECK' || true)"
  echo "  $out"
  [[ "$(field "$out" violations)" == "0" && "$(field "$out" matches)" == "true" ]] || fail "spam changed the host's game: $out"
  grep -q "RPC '_rpc_snapshot' is not allowed" "$DIR/host.log" || fail "the host did not refuse a snapshot sent by a friend"
  grep -q "RPC '_rpc_lobby' is not allowed" "$DIR/host.log" || fail "the host did not refuse a lobby view sent by a friend"
  grep -q "_rpc_intent': Cannot convert argument 1" "$DIR/host.log" || fail "the host did not refuse an intent that isn't a Dictionary"
  local n
  n="$(field "$out" spam)"
  [[ -n "$n" && "$n" -ge 500 ]] || fail "too few spam intents reached the host ($n)"
}

scenario_looks() {
  local mine='{"skin":"orc_moss","hair":"ember","hair_style":"braid","beard":"short","mark":"woad","cloak":"teal","height":"tall"}'
  # shellcheck disable=SC2046
  run host $(HOST_ARGS) --seed=11 --heroes=1 --bot=120 --wait-friends=1
  sleep 2
  run ann --join="$JOIN" --name=Ann --species=orc --looks="$mine" --bot=120
  if wait_for host "^NETPEER joined .* name=Ann " 60; then
    run eve --join="$JOIN" --name=Eve --bot --bad-looks=unknown
    run mal --join="$JOIN" --name=Mal --bot --bad-looks=missing
    run xan --join="$JOIN" --name=Xan --bot --bad-looks=extra
    run kay --join="$JOIN" --name=Kay --species=dragonborn --bot --bad-ancestry
  else
    fail "Ann never joined"
  fi
  finish
  agree "looks" host:1 ann:1
  [[ "$AGREED_PARTY" == "Host/1|Ann/"* ]] || fail "unexpected party [$AGREED_PARTY] (a refused hello must not add a hero)"
  local hl annl
  hl="$(field "$(line host "NETBOT round=1 ")" looks)"
  annl="$(echo "$hl" | cut -d'|' -f2)"
  echo "  Ann's looks on the host: $annl"
  [[ "$annl" == "orc_moss.ember.braid.short.woad.teal.tall" ]] || fail "the host did not build Ann with the looks Ann sent ($annl)"
  local who m
  for who in eve mal xan; do
    m="$(line "$who" "NETMENU ")"
    echo "  $who: $m"
    [[ "$m" == *"reason="*"looks"* ]] || fail "$who's hello with bad looks was not refused for its looks"
    [[ -z "$(line "$who" "NETBOT ")" ]] || fail "$who got into the game with bad looks"
  done
  m="$(line kay "NETMENU ")"   # 0.10.0 S2: a Dragonborn whose hello names an ancestry no species has
  echo "  kay: $m"
  [[ "$m" == *"reason="*"ancestry"* ]] || fail "Kay's hello with an unknown ancestry was not refused for it"
  [[ -z "$(line kay "NETBOT ")" ]] || fail "Kay got into the game with an unknown ancestry"
  replay_ok 1
}


# --- 0.10.0: the lobby, reconnect, save and resume ------------------------------------------

# Client ids (Net.client_id(): one per install; these stand in for three computers).
ANN_ID=a1a1a1a1a1a1a1a1a1a1a1a1a1a1a1a1
BOB_ID=b2b2b2b2b2b2b2b2b2b2b2b2b2b2b2b2
MAL_ID=e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5

# seat_of LINE: a NETSEAT/NETGIFT line's hero as it must come back (id, name, XP, level, items)
seat_of() { echo "$(field "$1" hero) $(field "$1" name) xp=$(field "$1" xp) level=$(field "$1" level) items=$(field "$1" items)"; }

scenario_lobby() {
  local mine='{"skin":"orc_moss","hair":"ember","hair_style":"braid","beard":"short","mark":"woad","cloak":"teal","height":"tall"}'
  # shellcheck disable=SC2046
  run host $(HOST_ARGS) --lobby --seed=7 --heroes=1 --bot=120 --wait-friends=2
  sleep 2
  run ann --join="$JOIN" --name=Ann --species=orc --looks="$mine" --bot=120 --ready-after=1
  run bob --join="$JOIN" --name=Bob --class=wizard --bot=120 --ready-after=6
  if wait_for host "^NETLOBBY start " 60; then
    run cid --join="$JOIN" --name=Cid --bot=40
  else
    fail "the host never started the delve"
  fi
  finish
  local refused start
  refused="$(line host "NETLOBBY refused=")"
  start="$(line host "NETLOBBY start ")"
  echo "  host: $refused"
  echo "  host: $start"
  [[ "$(field "$refused" refused)" == "true" && "$(field "$refused" missing)" == *Bob* ]] || fail "the host could start while Bob was not ready ($refused)"
  [[ "$(field "$start" ready)" == "3/3" ]] || fail "the delve started with someone not ready ($start)"
  lines host "NETLOBBY start " | while read -r l; do
    local rd; rd="$(field "$l" ready)"
    [[ "${rd%/*}" == "${rd#*/}" ]] || echo "x"
  done | grep -q x && fail "a start went through with someone not ready"
  local who hl h first=""
  for who in host ann bob; do
    hl="$(lines "$who" "NETLOBBY view " | grep ' ready=3/3 ' | tail -n 1)"
    h="$(field "$hl" hash)"
    echo "  $who: lobby $(field "$hl" cards) hash=${h:0:16}"
    [[ -n "$h" ]] || { fail "$who never saw everyone ready in the lobby"; continue; }
    [[ "$(field "$hl" cards)" == "[Host+|Ann+|Bob+]" || "$(field "$hl" cards)" == "[Host+|Bob+|Ann+]" ]] || fail "$who's lobby cards are not Host, Ann and Bob, all ready"
    if [[ -z "$first" ]]; then first="$h"; elif [[ "$h" != "$first" ]]; then fail "$who's lobby cards disagree with the host's"; fi
  done
  [[ -n "$(line ann "NETLOBBY ready ")" && -n "$(line bob "NETLOBBY ready ")" ]] || fail "a friend never marked ready"
  agree "lobby" host:1 ann:1 bob:1
  [[ "$(echo "$AGREED_PARTY" | sed 's/\/[0-9]*//g')" == Host\|Ann\|Bob* || "$(echo "$AGREED_PARTY" | sed 's/\/[0-9]*//g')" == Host\|Bob\|Ann* ]] \
    || fail "unexpected party [$AGREED_PARTY] (the host first, then the lobby's seats)"
  local annl
  annl="$(field "$(line host "NETBOT round=1 ")" looks | tr '|' '\n' | grep -c '^orc_moss.ember.braid.short.woad.teal.tall$' || true)"
  [[ "$annl" -ge 1 ]] || fail "Ann's lobby looks did not reach her hero"
  local cj
  cj="$(lines host "NETPEER joined peer=" | grep ' name=Cid ' | head -n 1)"
  echo "  host: $cj"
  [[ -n "$cj" ]] || fail "a friend who came after the start got no hero"
  [[ -z "$(line cid "NETMENU ")" || "$(line cid "NETMENU ")" == *"host closed"* ]] || fail "Cid was turned away: $(line cid "NETMENU ")"
  replay_ok 1
}

scenario_reconnect() {
  # shellcheck disable=SC2046
  # The gift also starts a fight in the first room (two goblins), so Ann's turn comes up at once.
  run host $(HOST_ARGS) --seed=42 --heroes=2 --bot=300 --wait-friends=1 --rounds=2 --gate="$DIR/gate" --await-drop --gift=Ann
  sleep 2
  run ann1 --join="$JOIN" --name=Ann --client-id=$ANN_ID --bot=400 --drop-on-turn=crash
  if ! wait_for ann1 "^NETDROP" 90; then fail "the friend never dropped"; return; fi
  local drop p gift away left
  drop="$(line ann1 "NETDROP")"
  echo "  ann1: $drop"
  [[ "$drop" == "NETDROP peer="*" actor=h"* ]] || fail "the friend's turn in a fight never came ($drop)"
  p="$(field "$drop" peer)"
  gift="$(line host "NETGIFT ")"
  echo "  host: $gift"
  if ! wait_for host "^NETSEAT away owner=$p " 40; then fail "the host did not keep the dropped friend's seat"; return; fi
  away="$(line host "NETSEAT away owner=$p ")"
  left="$(line host "NETPEER left peer=$p ")"
  echo "  host: $away"
  echo "  host: $left"
  [[ "$(field "$gift" hero)" == "$(field "$away" hero)" && "$(field "$away" xp)" -ge 900 ]] 2>/dev/null || fail "the away hero is not Ann's gifted hero ($away)"
  [[ "$(field "$left" away)" == "1" && "$(field "$left" heroes_left)" == "1" ]] || fail "the dropped friend's hero left the party ($left)"
  # a cheating client: Ann's name, another install's id
  run mal --join="$JOIN" --name=Ann --client-id=$MAL_ID --bot
  wait_for mal "^NETMENU" 40 || fail "the cheating client was not answered"
  echo "  mal: $(line mal "NETMENU ")"
  [[ "$(line mal "NETMENU ")" == *"reason=A hero named Ann is kept for"* ]] || fail "a different client id with Ann's name was not refused"
  [[ -z "$(line mal "NETBOT ")" ]] || fail "the cheating client got into the game"
  wait_for host "^NETBOT round=1 " 90 || fail "the host never finished round 1"
  run ann2 --join="$JOIN" --name=Ann --client-id=$ANN_ID --bot=200
  wait_for host "^NETSEAT back " 40 || fail "the friend could not come back"
  local back q
  back="$(line host "NETSEAT back ")"
  echo "  host: $back"
  touch "$DIR/gate-2"
  finish ann1=137
  q="$(field "$back" owner)"
  # the same hero: its id, its items, and every XP it had (a party's XP keeps coming while it is away)
  [[ "$(field "$back" hero)" == "$(field "$away" hero)" && "$(field "$back" items)" == "$(field "$away" items)" \
    && "$(field "$back" xp)" -ge "$(field "$away" xp)" && "$(field "$back" level)" -ge "$(field "$away" level)" ]] 2>/dev/null \
    || fail "Ann came back as another hero: [$(seat_of "$back")] vs [$(seat_of "$away")]"
  local at
  at="$(field "$(line host "NETBOT round=1 ")" away_turns)"
  echo "  host: away turns passed before the rejoin: $at"
  [[ "${at:-0}" -ge 1 ]] || fail "the dropped friend's turn did not pass on"
  [[ "$(field "$back" away)" == "false" && "$q" != "$p" ]] || fail "the returning hero is not Ann's new connection's ($back)"
  echo " after the rejoin"
  agree "after the rejoin" host:2 ann2:1
  [[ "$AGREED_PARTY" == "Host/1|Companion 2/1|Ann/$q" ]] || fail "party after the rejoin should be [Host/1|Companion 2/1|Ann/$q], is [$AGREED_PARTY]"
  [[ "$(lines host "NETPEER joined peer=" | grep ' name=Ann ' | sed 's/.* hero=\([^ ]*\).*/\1/' | sort -u | wc -l | tr -d ' ')" -eq 1 ]] || fail "Ann got a second hero"
  replay_ok 2
}

scenario_save_resume() {
  local slot="t2resume-$PORT" file
  # shellcheck disable=SC2046
  # --hold=6: a friend whose last keys change nothing (out of turn) settles after the host does; the save waits for it
  run host --host --port="$PORT" --name=Host --hold=6 --seed=42 --heroes=1 --bot=150 --wait-friends=2 --gift=Ann --save-to="$slot"
  sleep 2
  run ann --join="$JOIN" --name=Ann --client-id=$ANN_ID --bot=150
  run bob --join="$JOIN" --name=Bob --client-id=$BOB_ID --class=cleric --bot=150
  finish
  echo " before the save"
  agree "before the save" host:1 ann:1 bob:1
  local saved_party="$AGREED_PARTY"
  local sv
  sv="$(line host "NETSAVE ")"
  echo "  host: $sv"
  [[ "$(field "$sv" error)" == "-" && "$(field "$sv" mode)" == "explore" && "$(field "$sv" seats)" == "2" ]] || fail "the host's save mid-level failed ($sv)"
  file="$(field "$sv" file)"
  local sa sb
  sa="$(lines host "NETSEAT saved " | grep ' name=Ann ' | head -n 1)"
  sb="$(lines host "NETSEAT saved " | grep ' name=Bob ' | head -n 1)"
  [[ -n "$sa" && -n "$sb" && "$(field "$sa" xp)" -ge 900 ]] 2>/dev/null || fail "the save does not hold Ann (with her 900 XP) and Bob ($sa / $sb)"
  for who in ann bob; do [[ "$(line "$who" "NETMENU ")" == *"host closed"* ]] || fail "$who did not go back to the menu when the host quit"; done
  echo " the host continues the save"
  NAMES=""
  # shellcheck disable=SC2046
  run host2 --host --port="$PORT" --name=Host --hold=4 --record="$DIR/host2" --resume="$slot" --bot=150 --wait-friends=2
  sleep 2
  run mal --join="$JOIN" --name=Ann --client-id=$MAL_ID --bot --ready-after=0.5
  wait_for mal "^NETMENU" 40 || fail "the cheating client was not answered"
  run ann2 --join="$JOIN" --name=Ann --client-id=$ANN_ID --bot=150 --ready-after=1
  run bob2 --join="$JOIN" --name=Bob --client-id=$BOB_ID --bot=150 --ready-after=1
  finish
  echo "  mal: $(line mal "NETMENU ")"
  [[ "$(line mal "NETMENU ")" == *"reason=A hero named Ann is kept for"* ]] || fail "a different client id with Ann's name was not refused"
  echo "  host2: $(line host2 "NETLOBBY start ")"
  local ba bb
  ba="$(lines host2 "NETSEAT back " | grep ' name=Ann ' | head -n 1)"
  bb="$(lines host2 "NETSEAT back " | grep ' name=Bob ' | head -n 1)"
  echo "  host2: $ba"
  echo "  host2: $bb"
  [[ "$(seat_of "$ba")" == "$(seat_of "$sa")" && "$(field "$ba" hp)" == "$(field "$sa" hp)" && "$(field "$ba" conditions)" == "$(field "$sa" conditions)" ]] \
    || fail "Ann did not take back her saved hero: [$(seat_of "$ba")] vs [$(seat_of "$sa")]"
  [[ "$(seat_of "$bb")" == "$(seat_of "$sb")" && "$(field "$bb" hp)" == "$(field "$sb" hp)" ]] || fail "Bob did not take back his saved hero"
  [[ "$(field "$ba" away)" == "false" && "$(field "$bb" away)" == "false" ]] || fail "a returning friend's hero is still away"
  [[ -z "$(lines host2 "NETSEAT away ")" ]] || fail "a saved hero was left waiting: $(lines host2 "NETSEAT away ")"
  echo " after the resume"
  agree "after the resume" host2:1 ann2:1 bob2:1
  [[ "$(echo "$AGREED_PARTY" | sed 's/\/[0-9]*//g')" == "$(echo "$saved_party" | sed 's/\/[0-9]*//g')" ]] || fail "the party after the resume [$AGREED_PARTY] is not the saved one [$saved_party]"
  replay_ok 1 host2
  if [[ -n "$file" && -f "$file" ]]; then rm -f "$file"; fi
}

# --- 0.10.0 T3: chat, pings, spectate ------------------------------------------------------

# last NAME REGEX: the last line of NAME's log that starts with REGEX
last() { grep -E "^$2" "$DIR/$1.log" 2>/dev/null | tail -n 1 || true; }

scenario_chat_ping() {
  # shellcheck disable=SC2046
  run host $(HOST_ARGS) --seed=7 --heroes=1 --bot=120 --wait-friends=2 --chat-test=3
  sleep 2
  run ann --join="$JOIN" --name=Ann --bot=120 --chat-test=3
  run bob --join="$JOIN" --name=Bob --bot=120 --chat-test=3
  finish
  agree "chat_ping" host:1 ann:1 bob:1
  local who l want="Ann:5,Bob:5,Host:5" wantp="Ann:3,Bob:3,Host:3"
  for who in host ann bob; do
    l="$(last "$who" "NETCHAT ")"
    echo "  $who: $l"
    [[ "$(field "$l" heard)" == "$want" ]] || fail "$who heard $(field "$l" heard) of the table's lines, expected $want (delivered to every peer, rate limit 5 per 10 s)"
    [[ "$(field "$l" pings)" == "$wantp" ]] || fail "$who saw pings $(field "$l" pings), expected $wantp (rate limit 3 per 5 s)"
  done
  for who in ann bob; do
    l="$(last "$who" "NETCHAT ")"
    [[ "$(field "$l" refusals)" -ge 5 ]] 2>/dev/null || fail "$who was not told its 3 extra lines and 2 extra pings were refused ($(field "$l" refusals))"
  done
  l="$(last host "NETCHAT ")"
  [[ "$(field "$l" gm_chat)" == "false" ]] || fail "a chat line reached the GM's input"
  [[ "$(field "$l" recorded_chat)" == "false" ]] || fail "a chat line is in the rules' recording"
  [[ "$(field "$l" logged_chat)" == "false" ]] || fail "a chat line is in the game's log"
  l="$(last host "NETCHATHOST ")"
  echo "  host: $l"
  [[ "$(field "$l" chat_sent)" == "15" && "$(field "$l" chat_refused)" == "9" && "$(field "$l" ping_sent)" == "9" && "$(field "$l" ping_refused)" == "6" ]] \
    || fail "the host's rate limits: $l (expected 15 lines sent, 9 refused, 9 pings sent, 6 refused)"
  replay_ok 1
}

scenario_spectate() {
  # shellcheck disable=SC2046
  run host $(HOST_ARGS) --seed=42 --heroes=2 --bot=200 --wait-friends=1 --spectate-kill
  sleep 2
  run ann --join="$JOIN" --name=Ann --bot=200 --spectate-test --spectate-cheat
  finish
  local k h a
  k="$(line host "NETKILL ")"
  echo "  host: $k"
  [[ "$(field "$k" dead)" == "true" ]] || fail "the host could not kill the friend's hero ($k)"
  # the host's heroes are in god mode (--spectate-kill): someone stands to be watched all along.
  # Should the party still be wiped, the delve is over and nobody is watched: say so plainly.
  [[ "$(field "$k" god)" == "true" && "$(field "$k" standing)" -ge 1 ]] 2>/dev/null || fail "no host hero in god mode stood when the friend's hero died ($k)"
  [[ "$(field "$(line host "NETBOT round=1 ")" game_over)" == "false" ]] || fail "the party was wiped after the kill (game over): no one was left to watch"
  a="$(last ann "NETSPECTATE ")"
  echo "  ann: $a"
  [[ "$(field "$a" dead)" == "true" && "$(field "$a" spectating)" == "true" ]] || fail "the friend is not watching after its hero died ($a)"
  [[ "$(field "$a" watching)" != "-" && "$(field "$a" watching)" == "$(field "$a" focus)" ]] || fail "the friend's camera does not follow a living hero ($a)"
  [[ "$(field "$a" intents_out_after)" == "0" ]] || fail "the dead hero's game sent $(field "$a" intents_out_after) intents"
  [[ "$(field "$a" snapshots_after)" -ge 3 ]] 2>/dev/null || fail "the dead hero's game got too few snapshots ($(field "$a" snapshots_after))"
  [[ "$(field "$a" pinged)" == "true" ]] || fail "the dead hero's player could not ping"
  h="$(last host "NETSPECTATE ")"
  echo "  host: $h"
  [[ "$(field "$h" refused)" -ge "$(field "$a" cheats)" && "$(field "$a" cheats)" -ge 50 ]] 2>/dev/null \
    || fail "the host did not refuse every forced intent of the dead hero ($h, cheats $(field "$a" cheats))"
  [[ "$(field "$h" down_passed)" == "0" ]] || fail "the host let a downed hero's intent through ($h)"
  agree "spectate" host:1 ann:1
  replay_ok 1
}

# --- main ------------------------------------------------------------------------------

TOTAL=0
for i in $(seq 1 "$REPEAT"); do
  for SCENARIO in $SCENARIOS; do
    DIR="$(mktemp -d)"
    NAMES=""
    before=$FAILS
    echo "== $SCENARIO (run $i of $REPEAT, port $PORT)"
    start=$SECONDS
    "scenario_$SCENARIO"
    if [[ $FAILS -gt $before ]]; then
      for name in $NAMES; do echo "----- $name.log"; tail -n 25 "$DIR/$name.log"; done >&2
      echo "== $SCENARIO: FAILED ($((SECONDS - start)) s)"
    else
      echo "== $SCENARIO: ok ($((SECONDS - start)) s)"
    fi
    for p in $PIDS; do kill "$p" 2>/dev/null || true; done
    PIDS=""
    if [[ -n "${NET_KEEP:-}" ]]; then echo "   logs kept in $DIR"; else rm -rf "$DIR"; fi
    DIR=""
    TOTAL=$((TOTAL + 1))
  done
done
if [[ $FAILS -gt 0 ]]; then
  echo "net-scenarios: $FAILS failure(s) in $TOTAL scenario run(s)" >&2
  exit 1
fi
echo "net-scenarios: ok ($TOTAL scenario run(s):$SCENARIOS x $REPEAT)"
