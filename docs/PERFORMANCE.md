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
| network snapshot without the map | 200 KB | 122 KB |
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
look, run from the Godot editor and use the Debugger → Profiler and Monitors tabs.

## Targets

- 60 fps on a Steam Deck and on integrated graphics (Intel UHD 630 class), at 300+ rooms.
- No frame over 33 ms during play, including a big monster round or opening a door.

## Known next steps

- Network snapshots still send every monster on each change (122 KB at 300); switch to deltas
  of what changed (roadmap M3).
- The tile layer draws every revealed tile in one cached batch; move to `TileMapLayer` chunks
  when the art arrives.
