#!/usr/bin/env bash
# The online tests on a bad network: scripts/net-test.sh and scripts/net-scenarios.sh with
# the game's UDP port impaired by the kernel's own tools (docs/TESTING.md):
#   - Linux `tc ... netem` (needs root or passwordless sudo, and the sch_netem module):
#     80 ms +-20 ms delay, 2% loss, 0.5% reordering on every packet to or from the port;
#   - else Linux `iptables -m statistic` (loss only, 2%), e.g. in containers without netem;
#   - else it says why and skips (exit 0), or fails with --require-netem.
# Only traffic to and from the game port is touched, and the rules are removed on exit,
# even when a test fails or the run is interrupted.
# On Windows use Clumsy, on macOS the Network Link Conditioner (docs/TESTING.md).
#
#   scripts/net-soak.sh [--port=N] [--repeat=N] [--require-netem] [--loss-only] [scenario ...]
# Override the conditions with NETEM="delay 150ms 40ms distribution normal loss 5%" or
# NETEM_LOSS=0.05 (the iptables fallback).
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
PORT=24580
REPEAT=1
REQUIRE=0
LOSS_ONLY=0
SCENARIOS=()
for a in "$@"; do
  case "$a" in
    --port=*) PORT="${a#--port=}" ;;
    --repeat=*) REPEAT="${a#--repeat=}" ;;
    --require-netem) REQUIRE=1 ;;
    --loss-only) LOSS_ONLY=1 ;;
    party|drop|late|spam) SCENARIOS+=("$a") ;;
    *) echo "usage: $0 [--port=N] [--repeat=N] [--require-netem] [--loss-only] [party|drop|late|spam ...]" >&2; exit 2 ;;
  esac
done
NETEM="${NETEM:-delay 80ms 20ms distribution normal loss 2% reorder 0.5%}"
NETEM_LOSS="${NETEM_LOSS:-0.02}"

skip() {
  echo "net-soak: skipped: $*"
  if [[ $REQUIRE -eq 1 ]]; then echo "net-soak: --require-netem was given, so this is a failure" >&2; exit 1; fi
  exit 0
}

[[ "$(uname -s)" == "Linux" ]] || skip "network impairment needs Linux tc/iptables; on Windows use Clumsy, on macOS the Network Link Conditioner (docs/TESTING.md)"
SUDO=()
if [[ "$(id -u)" -ne 0 ]]; then
  if command -v sudo >/dev/null && sudo -n true 2>/dev/null; then SUDO=(sudo -n); else skip "needs root or passwordless sudo to change the loopback's traffic rules"; fi
fi
as_root() { ${SUDO[@]+"${SUDO[@]}"} "$@"; }

MODE=""
undo() {
  case "$MODE" in
    netem-port|netem-all) as_root tc qdisc del dev lo root 2>/dev/null || true ;;
    iptables)
      for t in iptables ip6tables; do
        command -v "$t" >/dev/null || continue
        for dir in --dport --sport; do
          as_root "$t" -D INPUT -i lo -p udp "$dir" "$PORT" -m statistic --mode random --probability "$NETEM_LOSS" -j DROP 2>/dev/null || true
        done
      done ;;
  esac
  MODE=""
}
trap undo EXIT
trap 'undo; exit 130' INT TERM

# netem on the game port only: a 4-band prio root (bands 0-2 keep their usual traffic),
# netem on band 4, and filters that send packets to or from the port there.
netem_port() {
  command -v tc >/dev/null || return 1
  as_root tc qdisc add dev lo root handle 1: prio bands 4 priomap 1 2 2 2 1 2 0 0 1 1 1 1 1 1 1 1 2>/dev/null || return 1
  MODE=netem-port
  # shellcheck disable=SC2086
  as_root tc qdisc add dev lo parent 1:4 handle 40: netem $NETEM 2>/dev/null || { undo; return 1; }
  for dir in dport sport; do
    as_root tc filter add dev lo parent 1: protocol ip prio 1 u32 match ip "$dir" "$PORT" 0xffff flowid 1:4 || { undo; return 1; }
    as_root tc filter add dev lo parent 1: protocol ipv6 prio 2 u32 match ip6 "$dir" "$PORT" 0xffff flowid 1:4 || { undo; return 1; }
  done
}

# netem on the whole loopback (when prio isn't available): touches other local traffic too.
netem_all() {
  command -v tc >/dev/null || return 1
  # shellcheck disable=SC2086
  as_root tc qdisc add dev lo root netem $NETEM 2>/dev/null || return 1
  MODE=netem-all
}

iptables_loss() {
  command -v iptables >/dev/null || return 1
  MODE=iptables
  for t in iptables ip6tables; do
    command -v "$t" >/dev/null || continue
    for dir in --dport --sport; do
      if ! as_root "$t" -I INPUT -i lo -p udp "$dir" "$PORT" -m statistic --mode random --probability "$NETEM_LOSS" -j DROP 2>/dev/null; then
        [[ "$t" == ip6tables ]] && continue   # no IPv6 tables here: IPv4 only
        undo; return 1
      fi
    done
  done
}

if [[ $LOSS_ONLY -eq 0 ]] && netem_port; then
  echo "net-soak: tc netem on UDP port $PORT: $NETEM"
elif [[ $LOSS_ONLY -eq 0 ]] && netem_all; then
  echo "net-soak: tc netem on the whole loopback (no prio qdisc for port filtering): $NETEM"
else
  if [[ $LOSS_ONLY -eq 0 && $REQUIRE -eq 1 ]]; then
    skip "tc netem is not available here (no sch_netem in this kernel, or no tc: install iproute2)"
  fi
  iptables_loss || skip "neither tc netem nor iptables can impair the loopback here"
  echo "net-soak: tc netem is not available here; iptables drops $NETEM_LOSS of the packets to or from UDP port $PORT (loss only, no delay)"
fi
case "$MODE" in
  netem-port) as_root tc -s qdisc show dev lo | sed 's/^/  /' ;;
  netem-all) as_root tc qdisc show dev lo | sed 's/^/  /' ;;
  iptables) as_root iptables -S INPUT | grep statistic | sed 's/^/  /' ;;
esac

STATUS=0
for i in $(seq 1 "$REPEAT"); do
  echo "== net-test under impairment (run $i of $REPEAT)"
  "$ROOT/scripts/net-test.sh" "$PORT" || STATUS=1
done
NET_SCALE=2 "$ROOT/scripts/net-scenarios.sh" --port="$PORT" --repeat="$REPEAT" ${SCENARIOS[@]+"${SCENARIOS[@]}"} || STATUS=1
case "$MODE" in
  netem-port) echo "net-soak: netem counters:"; as_root tc -s qdisc show dev lo | sed 's/^/  /' ;;
  iptables) echo "net-soak: packets dropped:"; as_root iptables -L INPUT -v -n | grep statistic | sed 's/^/  /' ;;
esac
if [[ $STATUS -ne 0 ]]; then echo "net-soak: FAILED under impairment ($MODE)" >&2; exit 1; fi
echo "net-soak: ok under impairment ($MODE)"
