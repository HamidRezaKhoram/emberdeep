#!/usr/bin/env bash
# The long bot soak: one headless host and several headless bot friends on this machine play
# for N minutes in lockstep checkpoints (game/scripts/debug/soak_bot.gd; docs/TESTING.md),
# while friends join, leave, crash and rejoin and the host starts a new delve after every
# wipe. At every checkpoint every peer must agree with the host on the party, the map and the
# view hash; at the end of every delve the host's recording must replay to its exact state
# hash; no process may report a script error or die on its own; and the host's memory must
# level off (the curve is printed at the end and written to memory.csv).
#
#   scripts/soak.sh [--minutes=N] [--port=N] [--seed=N] [--steps=N] [--friends=N] [--out=DIR] [--perf-log=FILE] [--stay [--save-every=N]]
#
#   --minutes=N  how long to play (default 60; under 10 the memory curve is reported, not judged)
#   --port=N     UDP game port (default 25400; the LAN beacon uses 24566 as always)
#   --seed=N     the first dungeon's seed and the chaos dice (default 7); delve D uses seed+K
#   --steps=N    bot key presses per peer per checkpoint (default 150)
#   --friends=N  at most N friends at once besides "Ann", who stays all along (default 3;
#                the host plays 1 hero, so 1 + 1 + 3 = 5 heroes, one under the party limit)
#   --out=DIR    keep the logs, the final replays and memory.csv in DIR (default: a temp
#                folder, removed on success and kept on failure)
#   --perf-log=FILE  the host writes PerfCounters' CSV (a row a second, docs/DEBUG.md) to FILE;
#                at the end it must have a row for every second of the soak, and the summary
#                prints its memory slope per hour after the warm-up (flat: under 1 MB/h)
#   --stay       (0.10.0) friends who stay: the delve starts from the lobby (Ann, F1 and F2 sit
#                down and mark ready), a friend who crashes or leaves keeps their hero "away" and
#                rejoins between checkpoints from the same install (client id) and name as the
#                same hero (same id, XP, level, items), and every --save-every=N checkpoints
#                (default 8) the host saves, everyone quits, a new host continues the save in the
#                lobby and every friend rejoins and takes back their hero. Without it, a friend
#                who drops is gone at once (--away-minutes=0), as before 0.10.0.
# NET_SCALE=2 doubles the waits. Prints "soak: ok (...)" or "soak: FAILED" and exits 0 or 1.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
GODOT="${GODOT:-}"
if [[ -z "$GODOT" ]]; then
  if [[ -x "$ROOT/.tools/godot" ]]; then GODOT="$ROOT/.tools/godot"; else GODOT="godot"; fi
fi
MINUTES=60
PORT=25400
SEED=7
STEPS=150
MAXF=3
OUT=""
PERF=""
STAY=0
SAVE_EVERY=8
for a in "$@"; do
  case "$a" in
    --minutes=*) MINUTES="${a#--minutes=}" ;;
    --port=*) PORT="${a#--port=}" ;;
    --seed=*) SEED="${a#--seed=}" ;;
    --steps=*) STEPS="${a#--steps=}" ;;
    --friends=*) MAXF="${a#--friends=}" ;;
    --out=*) OUT="${a#--out=}" ;;
    --perf-log=*) PERF="${a#--perf-log=}" ;;
    --stay) STAY=1 ;;
    --save-every=*) SAVE_EVERY="${a#--save-every=}" ;;
    -h|--help) sed -n '2,32p' "$0"; exit 0 ;;
    *) echo "usage: $0 [--minutes=N] [--port=N] [--seed=N] [--steps=N] [--friends=N] [--out=DIR] [--perf-log=FILE] [--stay [--save-every=N]]" >&2; exit 2 ;;
  esac
done
SCALE="${NET_SCALE:-1}"
PERF_ARGS=()
if [[ -n "$PERF" ]]; then
  mkdir -p "$(dirname "$PERF")"
  PERF="$(cd "$(dirname "$PERF")" && pwd)/$(basename "$PERF")"   # the game runs in game/: make it absolute
  rm -f "$PERF"
  PERF_ARGS=(--perf-log="$PERF")
fi
DELVE_MAX=6          # checkpoints before the host starts a new delve even without a wipe
RANDOM=$SEED         # the chaos is reproducible for a seed (timing still varies)

"$GODOT" --headless --path "$ROOT/game" --import >/dev/null 2>&1 || true

KEEP=0
if [[ -n "$OUT" ]]; then
  mkdir -p "$OUT"; DIR="$(cd "$OUT" && pwd)"; KEEP=1
  rm -f "$DIR"/*.log "$DIR"/go-* "$DIR"/check-* "$DIR"/restart-* "$DIR"/*.played-* "$DIR"/*.checked-* "$DIR"/*.leave "$DIR"/stop "$DIR"/*.replay "$DIR"/save-* "$DIR"/*.saved-*
else
  DIR="$(mktemp -d)"
fi
ALL=""      # every name ever started
PIDS=""
FAILS=0
cleanup() {
  for p in $PIDS; do kill "$p" 2>/dev/null || true; done
  if [[ $KEEP -eq 0 && $FAILS -eq 0 ]]; then rm -rf "$DIR"; fi
}
trap cleanup EXIT
trap 'echo "soak: interrupted" >&2; FAILS=$((FAILS + 1)); exit 1' INT TERM

say() { printf '[%3d:%02d] %s\n' $(((SECONDS - T0) / 60)) $(((SECONDS - T0) % 60)) "$*"; }
fail() { say "FAIL: $*" >&2; FAILS=$((FAILS + 1)); }
die() { fail "$*"; tail_logs; finish_report; exit 1; }
tail_logs() { for n in $ALL; do echo "----- $n.log (last 15 lines)"; tail -n 15 "$DIR/$n.log"; done >&2; }

# start NAME ARGS...: one headless copy of the game, with no wrapper so its pid is the game's
start() {
  local name="$1"; shift
  ( exec "$GODOT" --headless --path "$ROOT/game" -- "$@" >"$DIR/$name.log" 2>&1 ) &
  eval "PID_$name=$!"
  PIDS="$PIDS $!"
  ALL="$ALL $name"
}
alive() { local pid; eval "pid=\${PID_$1:-}"; [[ -n "$pid" ]] && kill -0 "$pid" 2>/dev/null; }
line() { grep -E "^$2" "$DIR/$1.log" 2>/dev/null | head -n 1 || true; }
count() { grep -cE "^$2" "$DIR/$1.log" 2>/dev/null || true; }
field() { echo "$1" | sed -n "s/.* $2=\([^ ]*\).*/\1/p"; }
party() { echo "$1" | sed -n 's/.* party=\[\(.*\)\]$/\1/p'; }

# wait_until SECONDS COMMAND...: until COMMAND succeeds (0) or time runs out (1)
wait_until() {
  local until=$((SECONDS + $1 * SCALE)); shift
  while [[ $SECONDS -lt $until ]]; do
    if "$@"; then return 0; fi
    sleep 0.2
  done
  return 1
}
has_line() { grep -qE "^$2" "$DIR/$1.log" 2>/dev/null; }
more_lines() { [[ "$(count "$1" "$2")" -gt "$3" ]]; }
all_files() { local n; for n in $2; do [[ -f "$DIR/$n.$1" ]] || return 1; done; }
gone() { ! alive "$1"; }

# cid NAME: the client id of NAME's "install" (one per friend; Net.client_id())
cid() { printf '%s' "$1" | md5sum | cut -c1-32; }
AWAY=""        # --stay: friends whose game crashed or who left, their heroes away until they rejoin
RECLAIMS=0; RESUMES=0
LIVE=""        # friends in the game now, Ann first
NEXT=1         # number of the next friend F<n>
JOINS=0; JOINS_FIGHT=0; LEAVES=0; CRASHES=0; REFUSED=0; DELVES=1; WIPES=0; REPLAYS=0
others() { local n; for n in $LIVE; do [[ "$n" == Ann ]] || echo "$n"; done; }
pick() { local a=($(others)); [[ ${#a[@]} -gt 0 ]] && echo "${a[$((RANDOM % ${#a[@]}))]}"; }
peer_of() { field "$(line "$1" "SOAKREADY ")" peer; }

# join NAME FROM_K: a friend joins and must be in the game, with a hero, at once
join() {
  local name="$1" before
  before="$(count host "NETPEER joined ")"
  start "$name" --join="127.0.0.1:$PORT" --name="$name" --bot="$STEPS" --soak="$DIR" --soak-from="$2" --client-id="$(cid "$name")" \
    --class="$(echo fighter rogue wizard cleric | cut -d' ' -f$((RANDOM % 4 + 1)))"
  wait_until 40 has_line "$name" "SOAKREADY " || die "$name could not join"
  wait_until 20 more_lines host "NETPEER joined " "$before" || die "the host gave $name no hero"
  local j
  j="$(grep -E "^NETPEER joined .* name=$name " "$DIR/host.log" | tail -n 1)"
  [[ -n "$j" ]] || die "no hero named $name joined"
  JOINS=$((JOINS + 1))
  if [[ "$(field "$j" mode)" == "combat" ]]; then
    JOINS_FIGHT=$((JOINS_FIGHT + 1))
    [[ "$(field "$j" in_initiative)" == "true" ]] || fail "$name joined a fight with no place in the initiative"
  fi
  LIVE="$LIVE $name"
  say "join  $name (peer $(peer_of "$name"), $(field "$j" mode), party of $(field "$j" party))"
}

# drop NAME: forget a friend that left; the host must notice within 40 s
dropped() {
  local name="$1" how="$2" p
  p="$(peer_of "$name")"
  LIVE="$(for n in $LIVE; do [[ "$n" == "$name" ]] || echo -n "$n "; done)"
  wait_until 40 has_line host "NETPEER left peer=$p " || fail "the host never noticed $name ($how) leave"
  say "$how $name (peer $p): $(line host "NETPEER left peer=$p " | cut -d' ' -f3-6)"
}

# --stay: rejoin NAME FROM_K: a friend whose hero is away comes back from the same install and
# name and must get the same hero back (the host's NETSEAT back line against its NETSEAT away line)
# (rejoin_start NAME FROM_K [ARG] starts it; rejoin_check NAME SEATLOG checks the hero it got
# against the last NETSEAT away/saved line for NAME in SEATLOG, the host's log by default)
rejoin_start() {
  local name="$1"
  if [[ -f "$DIR/$name.log" ]]; then mv "$DIR/$name.log" "$DIR/$name.k$2.log"; ALL="$ALL $name.k$2"; fi
  start "$name" --join="127.0.0.1:$PORT" --name="$name" --bot="$STEPS" --soak="$DIR" --soak-from="$2" --client-id="$(cid "$name")" ${3:+$3} \
    --class="$(echo fighter rogue wizard cleric | cut -d' ' -f$((RANDOM % 4 + 1)))"
  ALL="$(echo "$ALL" | tr ' ' '\n' | awk 'NF && !seen[$0]++' | tr '\n' ' ')"
}
rejoin() {
  local before
  before="$(count host "NETSEAT back ")"
  rejoin_start "$1" "$2"
  wait_until 20 more_lines host "NETSEAT back " "$before" || die "$1 did not get their hero back"
  rejoin_check "$1" "$DIR/host.log"
}
rejoin_check() {
  local name="$1" was b
  wait_until 60 has_line "$name" "SOAKREADY " || die "$name could not rejoin"
  was="$(grep -E "^NETSEAT (away|saved) .* name=$name " "$2" | tail -n 1)"
  wait_until 20 bash -c "grep -qE '^NETSEAT back .* name=$name ' '$DIR/host.log'" || die "$name did not get their hero back"
  b="$(grep -E "^NETSEAT back .* name=$name " "$DIR/host.log" | tail -n 1)"
  [[ -n "$b" && -n "$was" ]] || die "no seat lines for $name"
  for key in hero items; do
    [[ "$(field "$b" $key)" == "$(field "$was" $key)" ]] || fail "$name came back with another $key ($(field "$b" $key), was $(field "$was" $key))"
  done
  for key in xp level; do   # the party's XP keeps coming while a hero is away: never less
    [[ "$(field "$b" $key)" -ge "$(field "$was" $key)" ]] 2>/dev/null || fail "$name came back with less $key ($(field "$b" $key), was $(field "$was" $key))"
  done
  RECLAIMS=$((RECLAIMS + 1))
  say "back  $name (peer $(peer_of "$name")): $(field "$b" hero), $(field "$b" xp) XP, level $(field "$b" level)"
}

REPLAY_CAP=()
if command -v timeout >/dev/null; then REPLAY_CAP=(timeout 300); fi
verify_replay() {
  local k="$1" rl file state out
  rl="$(line host "SOAKREPLAY k=$k ")"
  file="$(field "$rl" file)"; state="$(field "$rl" state)"
  if [[ -z "$file" || "$file" == "-" || ! -f "$file" ]]; then fail "checkpoint $k: the host saved no replay"; return; fi
  out="$(${REPLAY_CAP[@]+"${REPLAY_CAP[@]}"} "$GODOT" --headless --path "$ROOT/game" -- --replay="$file" 2>&1 | grep '^REPLAY' || true)"
  REPLAYS=$((REPLAYS + 1))
  if [[ "$out" != *"matches=true"* || "$(field "$out" hash)" != "$state" ]]; then
    fail "checkpoint $k: the host's recording does not replay to its state ($out; live $state)"
    cp "$file" "$DIR/failed-$k.replay" 2>/dev/null || true; KEEP=1
  else
    say "replay delve $DELVES ends at checkpoint $k: $(field "$out" inputs) inputs, hash $state reproduced"
  fi
}

MEM="$DIR/memory.csv"
echo "minute,checkpoint,delve,host_static_mb,host_rss_mb,host_objects,host_nodes,host_orphans,host_resources,ann_static_mb,ann_rss_mb,friends" >"$MEM"
rss_mb() { local pid; eval "pid=\${PID_$1:-}"; ps -o rss= -p "$pid" 2>/dev/null | awk '{printf "%.1f", $1 / 1024}'; }

finish_report() {
  local n
  n=$(($(wc -l <"$MEM") - 1))
  echo
  echo "Memory (host and Ann, every ~5% of the run; all $n samples in memory.csv):"
  awk -F, -v n="$n" 'NR == 1 { printf "  %6s %5s %5s %10s %8s %8s %7s %8s %9s %9s\n", "minute", "ckpt", "delve", "static_MB", "rss_MB", "objects", "nodes", "orphans", "ann_stat", "ann_rss"; next }
    { i = NR - 1; step = int(n / 20); if (step < 1) step = 1
      if (i == 1 || i == n || i % step == 0) printf "  %6s %5s %5s %10s %8s %8s %7s %8s %9s %9s\n", $1, $2, $3, $4, $5, $6, $7, $8, $10, $11 }' "$MEM"
}

# --- start: the host and three friends -------------------------------------------------
T0=$SECONDS
DEADLINE=$((SECONDS + MINUTES * 60))
say "soak: $MINUTES min on port $PORT, seed $SEED, $STEPS steps per checkpoint, up to $((MAXF + 1)) friends; logs in $DIR"
HOST_ARGS=(--host --port="$PORT" --seed="$SEED" --heroes=1 --name=Host --class=fighter --bot="$STEPS" --soak="$DIR")
if [[ $STAY -eq 1 ]]; then
  # The lobby: Ann and the first friends sit down and mark ready; the host starts once all are.
  FIRST="Ann"; for i in $(seq 1 $((MAXF < 2 ? MAXF : 2))); do FIRST="$FIRST F$i"; done
  start host "${HOST_ARGS[@]}" --lobby --wait-friends="$(echo $FIRST | wc -w)" ${PERF_ARGS[@]+"${PERF_ARGS[@]}"}
  wait_until 30 has_line host "NETLOBBY view " || die "the host did not open the table"
  if [[ -n "$PERF" ]]; then DEADLINE=$((SECONDS + MINUTES * 60 + 1)); fi
  for n in $FIRST; do
    start "$n" --join="127.0.0.1:$PORT" --name="$n" --bot="$STEPS" --soak="$DIR" --soak-from=1 --client-id="$(cid "$n")" --ready-after=1 \
      --class="$(echo fighter rogue wizard cleric | cut -d' ' -f$((RANDOM % 4 + 1)))"
  done
  wait_until 90 has_line host "SOAKREADY " || die "the host never started the delve from the lobby"
  for n in $FIRST; do wait_until 40 has_line "$n" "SOAKREADY " || die "$n never got into the delve from the lobby"; done
  st="$(line host "NETLOBBY start ")"
  rd="$(field "$st" ready)"
  [[ -n "$rd" && "${rd%/*}" == "${rd#*/}" ]] || fail "the lobby started with someone not ready ($st)"
  LIVE="$FIRST"; JOINS=$((JOINS + $(echo $FIRST | wc -w))); NEXT=$(($(echo $FIRST | wc -w)))
  say "lobby: $(echo $FIRST | wc -w) friends sat down and got ready; the host started ($st)"
else
  start host "${HOST_ARGS[@]}" --away-minutes=0 ${PERF_ARGS[@]+"${PERF_ARGS[@]}"}
  wait_until 30 has_line host "SOAKREADY " || die "the host did not start"
  # With a perf log the minutes count from the host being up, so its log can cover them all.
  if [[ -n "$PERF" ]]; then DEADLINE=$((SECONDS + MINUTES * 60 + 1)); fi
  join Ann 1
  while [[ $(others | wc -l) -lt $((MAXF < 2 ? MAXF : 2)) ]]; do join "F$NEXT" 1; NEXT=$((NEXT + 1)); done
fi

K=1
DELVE_START=1
while true; do
  # A crash in the middle of play: kill -9, no goodbye, sometimes on the friend's turn in a fight.
  victim=""
  if [[ -n "$(others)" && $((RANDOM % 100)) -lt 18 ]]; then victim="$(pick)"; fi
  touch "$DIR/go-$K"
  if [[ -n "$victim" ]]; then
    sleep "$((1 + RANDOM % 4))"
    eval "kill -9 \$PID_$victim" 2>/dev/null || true
    wait "$(eval "echo \$PID_$victim")" 2>/dev/null || true
    CRASHES=$((CRASHES + 1))
    dropped "$victim" crash
    if [[ $STAY -eq 1 ]]; then
      wait_until 20 has_line host "NETSEAT away owner=$(peer_of "$victim") " || fail "the host kept no seat for $victim"
      AWAY="$AWAY $victim"
    fi
  fi
  SAVING=0
  if [[ $STAY -eq 1 && $SAVE_EVERY -gt 0 && $((K % SAVE_EVERY)) -eq 0 && $((SECONDS + 120)) -lt $DEADLINE ]]; then
    SAVING=1   # once this checkpoint is checked, the host saves and quits (save-K)
  fi
  wait_until 240 all_files "played-$K" "host $LIVE" || die "checkpoint $K: not every peer finished playing"
  touch "$DIR/check-$K"
  wait_until 60 all_files "checked-$K" "host $LIVE" || die "checkpoint $K: not every peer printed its checkpoint"
  for n in host $LIVE; do alive "$n" || die "$n died on its own (exit code below)"; done

  # Everyone agrees with the host.
  h="$(line host "SOAK k=$K ")"
  [[ -n "$h" ]] || die "checkpoint $K: the host printed nothing"
  for n in $LIVE; do
    l="$(line "$n" "SOAK k=$K ")"
    if [[ -z "$l" ]]; then fail "checkpoint $K: no line from $n"; continue; fi
    [[ "$(field "$l" in_game)" == "true" ]] || fail "checkpoint $K: $n is not in the game"
    for key in rooms mode game_over map view; do
      [[ "$(field "$l" $key)" == "$(field "$h" $key)" ]] || fail "checkpoint $K: $n and the host disagree on $key ($(field "$l" $key) vs $(field "$h" $key))"
    done
    [[ "$(party "$l")" == "$(party "$h")" ]] || fail "checkpoint $K: $n and the host disagree on the party"
  done
  heroes=$(party "$h" | tr '|' '\n' | grep -c . || true)
  away_n="$(echo $AWAY | wc -w)"
  [[ "$heroes" -eq $(($(echo $LIVE | wc -w) + 1 + away_n)) ]] || fail "checkpoint $K: party of $heroes, expected $(($(echo $LIVE | wc -w) + 1 + away_n)) [$(party "$h")]"
  ha="$(field "$h" away)"
  [[ "${ha%%:*}" == "$away_n" || -z "$ha" ]] || fail "checkpoint $K: the host has ${ha%%:*} heroes away, expected $away_n ($ha vs$AWAY)"
  a="$(line Ann "SOAK k=$K ")"
  mb() { awk -v b="$1" 'BEGIN { printf "%.1f", b / 1048576 }'; }
  echo "$(((SECONDS - T0) / 60)),$K,$DELVES,$(mb "$(field "$h" mem)"),$(rss_mb host),$(field "$h" objects),$(field "$h" nodes),$(field "$h" orphans),$(field "$h" resources),$(mb "$(field "$a" mem)"),$(rss_mb Ann),$(echo $LIVE | wc -w)" >>"$MEM"
  say "ckpt $K: delve $DELVES, $(field "$h" mode), rooms $(field "$h" rooms), $heroes heroes, game_over=$(field "$h" game_over), $(field "$h" inputs) inputs, host $(mb "$(field "$h" mem)") MB, view $(field "$h" view | cut -c1-12)"

  # End of a delve: a wipe, DELVE_MAX checkpoints, or the end of the soak. Its replay must hold.
  end_delve=0
  [[ "$(field "$h" game_over)" == "true" ]] && { end_delve=1; WIPES=$((WIPES + 1)); }
  [[ $((K - DELVE_START + 1)) -ge $DELVE_MAX ]] && end_delve=1
  [[ $SECONDS -ge $DEADLINE ]] && end_delve=1
  if [[ $end_delve -eq 1 || $SAVING -eq 1 ]]; then verify_replay "$K"; fi   # a save ends that host's recording too
  if [[ $KEEP -eq 0 || $end_delve -eq 0 ]]; then rm -f "$DIR/host-$K.replay"; fi
  [[ $SECONDS -lt $DEADLINE ]] || break

  # --stay: the host saved and quit; everyone quits; a new host continues the save and all rejoin.
  if [[ $SAVING -eq 1 ]]; then
    echo "soak-$PORT" >"$DIR/save-$K"
    wait_until 30 all_files "saved-$K" "host" || die "checkpoint $K: the host did not save"
    rm -f "$DIR/save-$K"   # the next host starts at K+1 and must not take it as its own
    sv="$(line host "NETSAVE ")"
    [[ "$(field "$sv" error)" == "-" ]] || die "checkpoint $K: the host's save failed ($sv)"
    for n in host $LIVE; do wait_until 40 gone "$n" || die "$n did not quit when the host did"; done
    mv "$DIR/host.log" "$DIR/host.k$K.log"; ALL="$ALL host.k$K"
    start host "${HOST_ARGS[@]}" --resume="soak-$PORT" --soak-from=$((K + 1)) --wait-friends="$(echo $LIVE $AWAY | wc -w)"
    wait_until 30 has_line host "NETLOBBY view " || die "the host could not continue the save"
    for n in $LIVE $AWAY; do rejoin_start "$n" $((K + 1)) --ready-after=1; done   # all sit down; the host starts once all are ready
    wait_until 90 has_line host "SOAKREADY " || die "the continued delve did not start"
    for n in $LIVE $AWAY; do rejoin_check "$n" "$DIR/host.k$K.log"; done   # each got back the hero the save held
    LIVE="$LIVE $AWAY"; AWAY=""
    RESUMES=$((RESUMES + 1))
    say "resume: the host saved at checkpoint $K, everyone quit, the save was continued and $(echo $LIVE | wc -w) friends took back their heroes"
  fi
  # --stay: friends whose hero is away come back as that hero.
  for n in $AWAY; do rejoin "$n" $((K + 1)); LIVE="$LIVE $n"; done
  AWAY=""
  # Between checkpoints: clean leaves, new friends (often mid-fight), now and then a wrong version.
  if [[ -n "$(others)" && $((RANDOM % 100)) -lt 15 ]]; then
    n="$(pick)"
    touch "$DIR/$n.leave"
    wait_until 30 gone "$n" || fail "$n did not quit after leaving"
    LEAVES=$((LEAVES + 1))
    dropped "$n" leave
    if [[ $STAY -eq 1 ]]; then   # a friend who left keeps the seat too, and comes back for it
      wait_until 20 has_line host "NETSEAT away owner=$(peer_of "$n") " || fail "the host kept no seat for $n"
      rm -f "$DIR/$n.leave"
      rejoin "$n" $((K + 1)); LIVE="$LIVE $n"
    fi
  fi
  if [[ $(others | wc -l) -lt $MAXF && ( $(others | wc -l) -eq 0 || $((RANDOM % 100)) -lt 45 ) ]]; then
    join "F$NEXT" $((K + 1)); NEXT=$((NEXT + 1))
  fi
  if [[ $((K % 20)) -eq 10 ]]; then
    start "old$K" --join="127.0.0.1:$PORT" --name=Old --bot --fake-version=0.0.0-old
    wait_until 30 gone "old$K" || fail "a wrong version was not turned away"
    m="$(line "old$K" "NETMENU ")"
    [[ "$m" == *"reason=Version mismatch"* ]] && REFUSED=$((REFUSED + 1)) || fail "a wrong version was not refused with a reason ($m)"
  fi
  if [[ $end_delve -eq 1 ]]; then
    touch "$DIR/restart-$((K + 1))"
    DELVES=$((DELVES + 1))
    DELVE_START=$((K + 1))
  fi
  K=$((K + 1))
done

touch "$DIR/stop"
for n in host $LIVE; do
  pid="$(eval "echo \$PID_$n")"
  set +e; wait "$pid"; code=$?; set -e
  [[ $code -eq 0 ]] || fail "$n exited with $code at the end"
done
PIDS=""
for n in $ALL; do
  if grep -qE "SCRIPT ERROR|Parse Error|Failed to load script|handle_crash|Program crashed" "$DIR/$n.log"; then
    fail "$n reported script errors or a crash"
    grep -E -A3 "SCRIPT ERROR|Parse Error|handle_crash|Program crashed" "$DIR/$n.log" | head -n 12 >&2
  fi
done

finish_report
# --stay: the save the soak made (in the game's own saves folder) goes when it's done
sv_file="$(field "$(grep -h '^NETSAVE ' "$DIR"/host*.log 2>/dev/null | tail -n 1)" file)"
if [[ -n "$sv_file" && "$sv_file" == *"/soak-$PORT.sav" ]]; then rm -f "$sv_file"; fi
# Memory must level off: after the first fifth of the checkpoints (warm-up: caches, the log
# filling up to its cap), the mean of the last fifth may be at most 10% + 4 MB above the mean of
# the second fifth. The least-squares slope after the warm-up is printed too. Judged on runs of
# 10 min or more (the leak the first hour-long run found, +1.3 MB a checkpoint, fails in 5 min).
verdict="$(awk -F, 'NR > 1 { v[++n] = $4 } END {
    if (n < 10) { print "too few samples"; exit }
    a = int(n / 5); s1 = 0; c1 = 0; s2 = 0; c2 = 0
    for (i = a + 1; i <= 2 * a; i++) { s1 += v[i]; c1++ }
    for (i = n - a + 1; i <= n; i++) { s2 += v[i]; c2++ }
    m1 = s1 / c1; m2 = s2 / c2
    sx = 0; sy = 0; sxx = 0; sxy = 0; k = 0
    for (i = a + 1; i <= n; i++) { sx += i; sy += v[i]; sxx += i * i; sxy += i * v[i]; k++ }
    slope = (k * sxx - sx * sx) > 0 ? (k * sxy - sx * sy) / (k * sxx - sx * sx) : 0
    printf "%s host static memory %.1f MB (second fifth) -> %.1f MB (last fifth), %+.1f%%; slope after warm-up %+.3f MB per checkpoint\n", (m2 > m1 * 1.10 + 4 ? "GROWS" : "flat"), m1, m2, (m2 - m1) * 100 / m1, slope }' "$MEM")"
echo "  $verdict"
if [[ "$verdict" == GROWS* && $MINUTES -ge 10 ]]; then fail "the host's memory keeps growing"; fi

# The host's perf log (--perf-log): a row a second for the whole soak plus the header, and the
# memory slope per hour by least squares on the rows after the warm-up (the first fifth):
# static memory (debug builds) and RSS; flat is under 1 MB/h, as the 0.5.0 soak.
PERF_NOTE=""
if [[ -n "$PERF" ]]; then
  if [[ ! -f "$PERF" ]]; then
    fail "the host wrote no perf log at $PERF"
  else
    rows=$(($(wc -l <"$PERF") - 1))
    want=$((MINUTES * 60))
    perf="$(awk -F, 'NR == 1 { for (i = 1; i <= NF; i++) col[$i] = i; next }
      { n++; t[n] = $col["time_s"]; st[n] = $col["mem_static_mb"]; rs[n] = $col["rss_mb"] }
      function slope(v,   i, a, k, sx, sy, sxx, sxy) {
        a = int(n / 5); k = 0; sx = 0; sy = 0; sxx = 0; sxy = 0
        for (i = a + 1; i <= n; i++) { if (v[i] < 0) return "n/a"; x = t[i] / 3600; sx += x; sy += v[i]; sxx += x * x; sxy += x * v[i]; k++ }
        if (k < 2 || k * sxx - sx * sx <= 0) return "n/a"
        return sprintf("%+.2f", (k * sxy - sx * sy) / (k * sxx - sx * sx)) }
      END { if (n < 10) { print "too-few-rows n/a n/a"; exit }
        s = slope(st); r = slope(rs)
        v = (s == "n/a" ? r : s); verdict = (v == "n/a" ? "n/a" : (v + 0 < 1.0 ? "flat" : "GROWS"))
        printf "%s %s %s %.1f %.1f %.1f %.1f\n", verdict, s, r, st[int(n / 5) + 1], st[n], rs[int(n / 5) + 1], rs[n] }' "$PERF")"
    read -r pv ps pr ps0 ps1 pr0 pr1 <<<"$perf"
    echo "  perf log: $rows rows and the header in $PERF ($want seconds of soak)"
    echo "  perf log memory after warm-up: static $ps0 -> $ps1 MB, slope $ps MB/h; RSS $pr0 -> $pr1 MB, slope $pr MB/h: $pv (flat: under 1 MB/h)"
    if [[ $RESUMES -eq 0 ]]; then
      [[ $rows -ge $want ]] || fail "the perf log has $rows rows, fewer than the soak's $want seconds"
    else
      echo "  perf log: --stay continued a save $RESUMES time(s); the log covers the first host only"
    fi
    PERF_NOTE=", perf log $rows rows, memory slope ${ps} MB/h static, ${pr} MB/h RSS ($pv)"
  fi
fi

echo
SUMMARY="$((SECONDS - T0)) s, $K checkpoints, $DELVES delves ($WIPES wipes), $REPLAYS replays verified, $JOINS joins ($JOINS_FIGHT mid-fight), $LEAVES leaves, $CRASHES crashes, $REFUSED wrong versions refused$(if [[ $STAY -eq 1 ]]; then echo ", the lobby, $RECLAIMS heroes taken back after a drop or a resume, $RESUMES saves continued"; fi)$PERF_NOTE"
if [[ $FAILS -gt 0 ]]; then
  KEEP=1
  echo "soak: FAILED, $FAILS failure(s): $SUMMARY; logs kept in $DIR" >&2
  exit 1
fi
echo "soak: ok ($SUMMARY)"
