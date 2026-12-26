# Performance

The dungeon has no size limit, so the rule is: **the cost of one action must not grow with the
size of the world.** See "Scaling rules" in [ARCHITECTURE.md](ARCHITECTURE.md) for how the code
keeps to that: indexes for lookups, work only near the heroes, capped searches, cached drawing.

## Budgets

`scripts/bench.sh` grows a 300-room dungeon with 300 creatures, times the hot paths, and fails when
one goes over its budget in `game/tests/budgets.json`. CI runs it on every push.

| Measure | Budget | Measured (Apple Silicon laptop, 2026-11-25) |
|---|---|---|
| open a door (generate + fill the room) | 2 ms | 0.07 ms (0.11 ms with door kinds and stairs, Linux CI box, 2026-12-25) |
| `room_at`, `monster_at` | 0.01 ms | 0.0002 ms |
| awareness check (who wakes up) | 1 ms | 0.08 ms |
| a hero's step while exploring | 2 ms | 0.10 ms |
| a full round of a 20-monster fight | 10 ms | 1.9 ms |
| a creature's turn in a close fight (8 creatures shoot and strike a sturdy hero; the rules' hot path) | 1 ms | 0.026 ms on 0.7.0; 0.035 ms with the rules' hooks (0.8.0 T0, no provider yet) (Linux CI box, 2026-12-25); same box, same run: 0.037 ms without a provider, 0.045 ms with a do-nothing `d20` provider (any provider), 0.062 ms with Cover (0.8.0 T4: every shot reads cover, in a crowded room); 0.8.0 integrated (all five tracks: conditions, spells, traits, Cover, Inspiration; goblins now Nimble Escape and shoot): 0.113 ms merged, 0.110 ms after the provider gates and the faster corner test, 0.050 ms with every provider removed (same box, same run; see below) |
| a search (the room's doors, among every unexplored door) | 2 ms | 0.02 ms (Linux CI box, 2026-12-25) |
| taking the stairs (a new level, the party moved) | 20 ms | 1.1 ms (Linux CI box, 2026-12-25) |
| save write / load, 300 rooms | 400 / 800 ms | 11 / 28 ms |
| network snapshot without the map | 220 KB (200 before 0.12.0) | 122 KB; 181 KB with 326 creatures on 0.11.0, 202 KB with 374 on 0.12.0 T1 (the bench's 300-room first level is the cellars: more, smaller groups, the same 0.54 KB a creature) |
| draw the whole map (loading a game), 21k tiles | 1000 ms | 103 ms |
| repaint after a door opens (incl. generating it) | 2 ms | 0.08 ms |
| light: a party of 4 changes tile (sight + shading the camera's window) | 6 ms | 0.67 ms (Linux CI box, 2026-12-25) |
| light: a quiet frame (nothing changed; torch flicker only) | 0.05 ms | 0.004 ms |
| mouse: a newly hovered square (path preview + tooltip) | 1 ms | 0.03 ms (Linux CI box, 2026-12-25) |
| mouse: the first square after a state change (the flood, 2400 squares) | 15 ms | 5.2 ms (Linux CI box, 2026-12-25) |
| mouse: a move within the same square (cached) | 0.01 ms | 0.001 ms |
| an area preview (0.8.0 T4: the squares, who is inside, each one's odds and expected damage; the slowest of a Fireball, a Lightning Bolt and Burning Hands) | 1 ms | 0.38 ms (Linux CI box, 2026-12-25) |
| cover: one attacker and target, the corner test | 0.5 ms | 0.006 ms (Linux CI box, 2026-12-25) |
| the turn bar's entries, a fight of 12 (on each state change in a fight) | 0.5 ms | 0.06 ms (Linux CI box, 2026-12-25) |
| a hovered foe's odds (melee, ranged and its chance to hit you) | 0.5 ms | 0.04 ms (Linux CI box, 2026-12-25) |
| the gauges' counters in a frame nobody reads (`perf_counters_ms`: a frame time into the ring, two accumulators) | 0.02 ms | 0.0006 ms (Linux container, 2026-12-25) |
| the compact readout, `PerfCounters.compact()` (`perf_compact_ms`: FPS, frame ms, memory MB) | 0.05 ms | 0.0007 ms (Linux container, 2026-12-25) |
| one read of `/proc/self/statm` (`perf_rss_read_ms`; at most every 0.25 s) | 0.2 ms | 0.009 ms (Linux container, 2026-12-25) |
| every number, `PerfCounters.snapshot()` (`perf_snapshot_ms`: percentiles of 600 frames, the history) | 0.3 ms | 0.02 ms (Linux container, 2026-12-25) |
| counting one snapshot's payload, 300 rooms (`perf_net_count_ms`; once per broadcast, only once someone reads the network numbers) | 5 ms | 1.2 ms (Linux container, 2026-12-25) |

Budgets are set well above the measured values so a slower CI machine passes. A regression that
changes how cost scales (an O(n) scan in a hot path) still blows through them. Tighten budgets
as the game matures; never loosen one to make a change pass without understanding why.

The 16.6 ms frame (60 fps) is the real limit: anything that runs in one frame, such as a whole
monster round, must stay well under it. That's why monsters beyond `chase_range` (balance.json)
don't run a path search at all: it cut a 20-monster round from 17 ms to 2 ms.

The light is the only per-frame work the map does when nothing moves, which is why it has a
quiet-frame budget: sight is recomputed only when a hero's tile or the map changes, and the shading
(one pixel per tile, `Lighting.paint`) only for the camera's window, never the whole map.

The mouse's path preview floods from the hero once per state change (capped at
`MouseController.PATH_BUDGET` squares, about a widest-zoom screen and more), only when the pointer
is over the map and no walk is under way; every newly hovered square is then a walk back along the
flood. A mouse move inside the same square costs nothing (the plan is cached).

The screen follows the state at most twice a frame (`main.gd` `_on_game_changed`): the first
`GameState.changed` in a frame refreshes the HUD, map and sheet at once, and any more in that frame
are folded into one refresh at its end. A refresh costs about 3 ms with 0.9.0's party frames and
action bar (1.2 ms on 0.8.1), and a host can take many intents in one frame. One refresh per intent
made `net-scenarios.sh spam` flaky (3 of 20 runs failed): the cheating friend's ~14,000 intents cost the
host about 13 s of HUD rebuilds in a 23 s round. Its frames stretched, it polled ENet too seldom, and its
UDP receive buffer overflowed. The kernel dropped 800-2,100 datagrams a run, the honest friend's among
them. Friends' views then stalled for seconds and they printed a stale `NETBOT`, or the honest friend
timed out. Folded, the host drops 0-150 a run and the scenario takes 33 s instead of 45 s.

### The rules' hot path after 0.8.0

The integrated 0.8.0 build missed the 0.8.0 target of 0.040 ms a creature turn (0.7.0: 0.036 ms
on the same box). What a turn costs now, measured on the bench's arena (8 goblins and skeletons
shooting a sturdy Rogue; Linux CI box, 2026-12-25):

- 0.050 ms with every provider removed: the creatures do more than in 0.7.0 (a goblin's Nimble
  Escape looks for a square to shoot from, damage types, the storyteller's lines).
- a ranged attack's test ~29 us (was 46 us): Cover's corner test (~11 us in a crowd, was 22 us)
  and building the test; a melee attack's ~6 us (was 10 us) since the gates keep its fast path.
- the turn hooks ~14 us a turn (Conditions' look for anyone with a condition, Traits, spells).

What was done: providers' gates asked once per roll (`Hooks.d20_providers`), the fast path kept
for any roll no provider wants, and `Rules.cover` working out its box once (no line of sight walk
when the box holds no wall, lines tried against the box's blockers only; a test checks it against
the plain walk on 300 random maps). Replays stayed identical. Next, if it matters: a count of
creatures with conditions (Conditions' turn hooks without the scan), cheaper gates than a
Callable per provider, and sharing the line of sight a creature already traced to shoot.

## Watching it in play

Press **F1** in a debug build for FPS, frame time and memory ([DEBUG.md](DEBUG.md)). For a deeper
look, run from the Godot editor and use the Debugger → Profiler and Monitors tabs; the game's own
numbers are there too, under **Emberdeep** (below). `--perf-log=FILE` writes them all to a CSV,
a row a second ([DEBUG.md](DEBUG.md#launch-flags)).

### The counters (`PerfCounters`, 0.8.1)

`scripts/core/perf_counters.gd` is an autoload, `PerfCounters`, that the overlay, the perf log,
the soak and the benches read. It only reads (the engine's monitors, `GameState`, `Net`, the
game master) and is never asked by the rules, so replays and state hashes are unchanged
(`tests/test_perf_counters.gd` checks it). Where the engine measures something, the number is
the engine's: each built-in figure is `Performance.get_monitor()` read in the same call.

| Key (`snapshot()`) | What, and where it comes from |
|---|---|
| `fps` | `TIME_FPS` (updated once a second by the engine) |
| `frame_ms`, `frame_avg_ms`, `frame_p95_ms`, `frame_p99_ms`, `frame_history`, `worst_10s_ms` | the time between two frames (`Time.get_ticks_usec()`, measured first thing each frame); a ring of the last 600 for the average, the percentiles (nearest rank) and the graph (oldest first); the worst frame of the last ten seconds from a maximum per second |
| `process_ms`, `physics_ms` | `TIME_PROCESS`, `TIME_PHYSICS_PROCESS` in ms |
| `mem_static_mb`, `mem_static_peak_mb` | `MEMORY_STATIC`, `MEMORY_STATIC_MAX`; -1 in release builds, which don't track it |
| `rss_mb`, `rss_source` | the resident memory: `/proc/self/statm`'s resident pages (`"statm"`; the page size worked out once from `/proc/self/status` `VmRSS`; read at most every 0.25 s) on Linux, else the engine's static memory (`"engine"`; -1 in a release build) |
| `video_mb`, `texture_mb`, `buffer_mb` | `RENDER_VIDEO_MEM_USED`, `RENDER_TEXTURE_MEM_USED`, `RENDER_BUFFER_MEM_USED` |
| `objects`, `resources`, `nodes`, `orphan_nodes` | `OBJECT_COUNT`, `OBJECT_RESOURCE_COUNT`, `OBJECT_NODE_COUNT`, `OBJECT_ORPHAN_NODE_COUNT` (0 in release) |
| `draw_calls`, `render_objects`, `primitives`, `physics_active` | `RENDER_TOTAL_DRAW_CALLS_IN_FRAME`, `RENDER_TOTAL_OBJECTS_IN_FRAME`, `RENDER_TOTAL_PRIMITIVES_IN_FRAME`, `PHYSICS_2D_ACTIVE_OBJECTS` |
| `net` | `role` (`off`, `host`, `client`), `protocol` (`Net.PROTOCOL`), `peers` (`[{id, bytes_in_s, bytes_out_s, rtt_ms, loss_pct}]`: a host's accepted friends, a friend's host; bytes and intents per second over the last whole second; `rtt_ms` and `loss_pct` from ENet, `ENetPacketPeer.get_statistic()` `PEER_ROUND_TRIP_TIME` and `PEER_PACKET_LOSS` / `PACKET_LOSS_SCALE`), `bytes_in_total`, `bytes_out_total`, `snapshot_last_bytes`, `snapshot_avg_bytes`, `intents_in_s`, `intents_out_s` |
| `gm` | `provider` (its display name), `last_ms` and `avg_ms` (from the event handed to the provider to the reply applied, retries and an offline fallback included), `pending` (queued and in flight), `failures` (the provider's), `fallbacks` (turns the offline storyteller told instead) |
| `game` | `events_queued` (events held for snapshots, `GameState.recent_events`), `presenter_queue` (the map's Presenter, `Presenter.live_queue_size()`), `lighting_ms` and `path_ms` (time spent in the last frame in `LightOverlay.update()` and in pathfinding: `Pathfinder.find_path()` and the mouse's flood; both keep a microsecond total, `spent_usec`), `hash_ms` (one `GameState.state_hash()`, timed every 5 s on the host while someone reads the numbers) |

`compact()` is `{fps, frame_ms, mem_mb}` (`mem_mb`: the RSS, or the static memory where there is
none); `csv_header()` and `csv_row()` are the flat columns of the perf log. Keys may be added,
never renamed or removed: the overlay codes against them.

**Network bytes** are payload bytes: the `var_to_bytes()` size of each RPC's argument (snapshots,
intents, hellos, refusals), which is what Godot's RPC encodes, without its few header bytes and
ENet's own. A friend's copy of a snapshot is decoded from the host's bytes and encodes to as many,
so the host's "out" to a friend and that friend's "in" are the same number: `scripts/net-test.sh`
checks it for the whole run and prints the snapshot sizes and their average (about 15.6 KB on its
small dungeon, 2026-12-25). Counting a byte means encoding the snapshot once more (1.2 ms at 300
rooms), so `Net.count_payload` is off until someone reads the network numbers (it then stays on),
and on from the start with `--perf-log` and the bots; intents and snapshots are always counted.

**Cheap when nobody reads:** each frame the counters write one frame time and read two
accumulators (`perf_counters_ms`); once a second they sample Net's totals for the rates (and write
a CSV row with `--perf-log`). The percentiles and everything else are worked out only when asked.

**Custom monitors** (`PerfCounters.MONITORS`, added once when the game starts and removed when it
quits): `Emberdeep/events_queued`, `presenter_queue`, `lighting`, `pathfinding`, `state_hash`,
`frame_p99`, `rss`, `net_in_per_s`, `net_out_per_s`, `snapshot_last`, `gm_last_request`.

**The soak's perf log:** `scripts/soak.sh --minutes=10 --perf-log=FILE` has the host write the
CSV; at the end the log must hold a row for every second of the soak (and the header), and the
summary prints the memory slope per hour after the warm-up (the first fifth of the rows), static
memory and RSS, by least squares (flat: under 1 MB/h).

Measured (4-core Linux container, 2026-12-25, beside a second soak): `--minutes=10
--perf-log=...` wrote 608 rows and the header (the host's 608 seconds), every checkpoint agreed,
16 delves replayed. Host static memory about 96-100 MB, rising during a delve and falling at the
next; the perf log's slope after the warm-up was +30 MB/h static and +17 MB/h RSS, and the 0.8.0
build without the counters, run at the same time, gave +13 MB/h by the same least squares on its
checkpoints (both "flat" by the soak's fifths rule). Ten minutes is too short for the slope to
say "under 1 MB/h": each delve's own ups and downs of 2-4 MB swamp it. A 30-minute soak (same
box and day: 1802 rows, 170 checkpoints, 47 delves replayed) gave +2.4 MB/h static and
-0.00 MB/h RSS after the warm-up (static 99.3 MB in the second fifth, 100.0 MB in the last).
Judge the slope on an hour's soak, as the 0.5.0 one.

## Targets

- 60 fps on a Steam Deck and on integrated graphics (Intel UHD 630 class), at 300+ rooms.
- No frame over 33 ms during play, including a big monster round or opening a door.

## Known next steps

- Network snapshots still send every monster on each change (122 KB at 300); switch to deltas
  of what changed (roadmap M3).
- The tile layer draws every revealed tile in one cached batch; move to `TileMapLayer` chunks
  when the art arrives.
