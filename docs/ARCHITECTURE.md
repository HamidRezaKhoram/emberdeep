# Architecture

```
                 HOST (or single-player machine)                              CLIENTS
 ┌──────────────────────────────────────────────────────────────┐      ┌──────────────────┐
 │  input ──► Net.send_intent ──► GameState.handle_intent ◄──────┼──────┤ Net._rpc_intent  │
 │                                    │   (validates owner,       │      │                  │
 │                                    │    rules, dice)           │      │                  │
 │                     DungeonGenerator◄─┤ open_door             │      │                  │
 │                                    │                           │      │                  │
 │                         gm_event ──┼──► GameMaster ──► GMProvider ──► Claude / local LLM / offline
 │                                    │        ▲                  │      │                  │
 │       GameState.apply_gm_response ◄┼────────┘ JSON {narration, │      │                  │
 │          (validates every action)  │                 actions}  │      │                  │
 │                                    ▼                           │      │                  │
 │                        changed ──► Net._process ──snapshot─────┼─────►│ apply_snapshot   │
 │                           └──► main.gd HUD + map_view redraw   │      │  └► HUD + map    │
 └──────────────────────────────────────────────────────────────┘      └──────────────────┘
```

## Principles

1. **One source of truth.** `GameState` (autoload) on the host. Clients never change it;
   they send intents and render snapshots.
2. **Everything is an intent.** Local keyboard, hot-seat, LAN peers all go through
   `Net.send_intent()` → `GameState.handle_intent(sender, intent)`. The sender's peer id must
   own the hero. This is why single-player and multiplayer share one code path.
3. **The AI is an untrusted input.** Its reply is parsed, then every action is validated like a
   player intent. A broken or hostile reply can at worst produce odd narration.
4. **Determinism.** Dice and generation are seeded. The map behind a door depends only on
   (seed, door position). Tests rely on this; so will saves and replays.
5. **Data over code.** Every rules number, monster, class, item and prompt is a file in `game/data/`,
   loaded and validated by `GameData` ([DATA.md](DATA.md)). Code holds no balance constants.
6. **Rules resolve, the view replays.** `GameState` resolves every action instantly and emits
   ordered events; the `Presenter` decides when the player *sees* them. Rules never wait on
   animation, and animation can't change the rules ([EVENTS.md](EVENTS.md)).

## Files

| Path | Role |
|---|---|
| `game/scripts/core/game_state.gd` | Autoload `GameState`. Heroes, monsters, items, modes, initiative, log. Intent handling, combat, room population, GM action validation, snapshots. |
| `game/scripts/core/game_data.gd` | `GameData`: loads and validates every file in `game/data/` into typed rules (balance, dungeon, classes, monsters, items); data fingerprint. See [DATA.md](DATA.md). |
| `game/scripts/core/dice.gd` | `Dice`: seeded roller, `NdM+K` parser, d20 with advantage. |
| `game/scripts/core/rules.gd` | `Rules`: SRD math (modifiers, checks, attacks, damage). Pure functions. |
| `game/scripts/core/character.gd` | `Character`: character creation. Clamps an untrusted {class, species, background} choice, builds a level-1 hero's numbers from it, hot-seat defaults, and the origin features played at the table (Luck, Alert, Savage Attacker, Sneak Attack). See [DATA.md](DATA.md#character-creation). |
| `game/scripts/core/save_game.gd` | `SaveGame`: versioned save files, checks, migrations. See [SAVES.md](SAVES.md). |
| `game/scripts/core/replay.gd` | `Replay`: write, read, run and verify recordings of every input. |
| `game/scripts/core/settings.gd` | `Settings`: `user://settings.cfg`, API key from env. |
| `game/scripts/core/world_setting.gd` | `WorldSetting`: one setting ("world") from `game/data/settings/`, checked against the engine; names rooms, creatures, items and the potion, and carries the GM's tone. `GameState.setting_id` says which one a delve uses. See [settings/README.md](settings/README.md). |
| `game/scripts/world/dungeon_generator.gd` | `DungeonGenerator`: door-driven room accretion, door kinds (locked, trapped, secret) and the stairs, one dungeon level per instance, fog of war, line of sight, O(1) `room_at()` through a tile → room index. |
| `game/scripts/input/mouse_controller.gd` | `MouseController`: mouse play. `plan()` says what a click on a square would do (walk, open a door, work a lock or a found trap, take the stairs, attack, aim, help, the sheet) from what the party knows only (explored squares, found doors, creatures the map shows), read from one bounded flood per state change; `click()` sends the intent or starts a walk that `tick()` paces on the game clock, one `move` per step, stopping when the state changes; `describe()` is the tooltip; `draw_preview()` is drawn by the map's effects layer. Sends intents only, through the `send` callable (`Net.send_intent` in the game). See [INPUT.md](INPUT.md#mouse). |
| `game/scripts/world/pathfinder.gd` | `Pathfinder`: A* on the tile grid with a cap on tiles expanded, so cost doesn't grow with the map. Deterministic tie-breaking. |
| `game/scripts/world/map_view.gd` | Wheel zoom (`zoom_by()`, 0.75x-2x), `screen_to_tile()` / `tile_to_screen()` for the mouse, the path preview (`path_preview`) and the targeting overlay on the effects layer. Two layers: tiles in a `TileMapLayer` (only tiles a door opening changed are repainted, autotiled walls, art by file name) and tokens (sprites or shapes, animated, culled to the camera). Frame-rate-independent camera. See [ASSETS.md](ASSETS.md). |
| `game/scripts/debug/debug_tools.gd` | `DebugTools` (debug builds only): F1 overlay, spawn/heal/clear as recorded debug intents, slow motion, data hot reload, `/commands`. See [DEBUG.md](DEBUG.md). |
| `game/scripts/core/debug_ops.gd` | `DebugOps`: every dev op (jumps, spawns, heroes, map, story) run by `GameState._intent_debug()` for a recorded `debug` intent from peer 1 with `debug_enabled`. See [DEBUG.md](DEBUG.md#dev-mode-see-every-feature-without-playing). |
| `game/scripts/debug/dev_mode.gd`, `dev_panel.gd`, `dev_gallery.gd` | The dev mode (debug builds only): `--dev`'s sandbox, the F10 panel's eight tabs, and the view-only gallery (event samples played through the Presenter, sound and art lists with their files' status, the palette under colour-blind simulation). |
| `game/scripts/debug/net_bot.gd` | `NetBot` (debug builds only): bad intents for the `--spam` bot and the replay check that proves they changed nothing. See [TESTING.md](TESTING.md). |
| `game/scripts/debug/soak_bot.gd` | `SoakBot` (debug builds only): `--soak=DIR`, the lockstep checkpoints of the long bot soak (`scripts/soak.sh`). See [TESTING.md](TESTING.md#the-long-soak). |
| `game/scripts/view/presenter.gd` | `Presenter`: plays `GameState.game_event`s back over time (slides, lunges, flashes, floating numbers), catches up when behind, snaps to the truth when idle. See [EVENTS.md](EVENTS.md). |
| `game/scripts/view/asset_library.gd` | `AssetLibrary`: finds art and sound files by name, variants, region overrides, cached; reads raw files in editor builds so new files need no import. |
| `game/scripts/view/audio_director.gd` | `AudioDirector`: sound effects on played events, music crossfade (explore/combat), ambience by room kind (a world's own first); files by name, missing = silent. |
| `game/scripts/net/network.gd` | Autoload `Net`: ENet host/join, address parsing, version handshake and party cap, intents, snapshots, LAN beacon, timeouts and disconnects. See [NETWORKING.md](NETWORKING.md). |
| `game/scripts/gm/game_master.gd` | `GameMaster`: event queue, prompt (+ the world's section) + history, the rolling story so far, schema, provider fallback. |
| `game/scripts/gm/*_provider.gd` | `GMProvider` base (timeouts, one retry on busy servers) + Anthropic, local OpenAI-compatible, offline (tells each world in its own lines). |
| `game/scripts/gm/world_memory.gd` | `WorldMemory`: the GM's bounded world memory (people, promises, places, secrets, the fallen), stored in `GameState.memory`. |
| `game/scripts/main.gd` | The coordinator: builds the screens below, menu choices → new game / host / join, input actions → intents, game state → HUD. Keeps the old menu field names (`name_edit`, `heroes_spin`, `seed_edit`, `provider_option`, `ip_edit`, `lan_list`, `menu_status`, class/species/background options) pointing into the title screen. |
| `game/scripts/ui/ui_theme.gd` | `UiTheme`: the one `Theme` for every screen, built in code from the UI scale (fonts, colours, panels, focus rings); screens pick looks by type variation (`Title`, `Heading`, `Note`, `Card`, `Banner`, `Primary`…). |
| `game/scripts/ui/ui_screen.gd` | `UiScreen`: base of the screens (full rect, sizes that follow the UI scale, label/button/card builders, `focus_first`, Esc/B as back). |
| `game/scripts/ui/title_screen.gd` | `TitleScreen`: name, tagline, Continue / Play here / Host / Join / Settings and Credits (one row) / Quit; the hero card shared by Play, Host and Join; "The table" (`game_options`: new-game options go here, the World picker among them) and "Find a table" cards. |
| `game/scripts/ui/hero_creator.gd` | `HeroCreator`: character creation by hand, opened from the hero card's Customize (ability scores by array or point buy, the background increase, skills, feat, Expertise, kit, a live preview); every edit goes through `Character.choice()`. See [DATA.md](DATA.md#character-creation-by-hand). |
| `game/scripts/ui/settings_screen.gd` | `SettingsScreen`: GM provider and per-provider privacy notes, Claude model and effort, local URL and model, where the key comes from (a stored key is never shown), volumes, UI scale, reduce motion, hints, move repeat, bindings list, port. Writes `cfg` live, emits `changed`. |
| `game/scripts/ui/pause_menu.gd` | `PauseMenu`: Esc in a game: Resume, Settings, Credits, Leave game (asks first when hosting or in a local game). Stops only this player's input; the shared game goes on. |
| `game/scripts/ui/credits_screen.gd` | `CreditsScreen`: the attributions [LEGAL.md](LEGAL.md) requires, built from `data/credits.json`, the worlds' `sources` and the engine's own license and copyright info; scrolls by keyboard, d-pad and right stick. `plain_text()` is also written next to release builds (`scripts/debug/write_credits.gd`). |
| `game/scripts/ui/hud.gd` | `Hud`: side panel (hosting line, then party rows with HP, Hit Point Dice and potions in a capped `ScrollContainer`, log that always keeps its room, text box, key help), the current-turn banner and the hint box over the map area. Never takes focus but in the text box. |
| `game/scripts/ui/char_sheet.gd` | `CharSheet`: the character sheet and inventory (I, pad right stick up, a click on your hero), cards in a flow that fits any width; `model()` computes every number from the hero and `Character` / `Rules`; Use emits `use_requested` and `main.gd` sends `use_item`. |
| `game/scripts/ui/map_tooltip.gd` | `MapTooltip`: the note beside the pointer over the map (never takes the mouse, stays left of the side panel). |
| `game/scripts/ui/hints.gd` | `Hints`: first-run hints (move, attack, end turn, potion, talk, switch hero): which one applies now, done once per profile (`[hints]` in `settings.cfg`). Pure logic, tested headless. |
| `game/scripts/debug/ui_shots.gd` | `UiShots` (debug builds): `--ui-shots=DIR` saves a picture of every screen. See [DEBUG.md](DEBUG.md). |
| `game/ui/fonts/` | IM FELL English (SIL Open Font License, `OFL.txt`): titles, headings, GM narration. |
| `game/scripts/input/` | `InputBindings` (actions from `data/input/bindings.json` + player overrides), `MoveRepeater` (held-move repeat on the game clock). See [INPUT.md](INPUT.md). |
| `game/data/rules/*.json` | Balance, dungeon generation, hero classes, items. |
| `game/data/srd/monsters.json` | Stat blocks from SRD 5.2.1, simplified to one attack each ([DATA.md](DATA.md#monsters)). |
| `game/data/prompts/gm_system.md` | The GM system prompt. |
| `game/tests/` | Headless test scene (`scripts/run-tests.sh`). Multiplayer tests: [TESTING.md](TESTING.md). |

## State shapes

Hero: `{id, name, owner, class (display name), class_id, species, background, level,
abilities{str..cha}, skills[], expertise[], hp, max_hp, ac, attack_bonus, damage, weapon, speed
(squares), pos: Vector2i, moves_left, has_action, inventory[] (item names), color,
death_successes, death_failures, stable, dead}` (made by `Character.build()`; `species` and
`background` are "" for heroes from saves before character creation)

Monster: `{id, key, name, pos, hp, max_hp, ac, attack_bonus, damage, speed, dex, awake, room, lost_turns}`

## Scaling rules

The dungeon has no size limit, so per-action costs must not grow with it:

- **Indexes for lookups.** `GameState._monster_at_tile` (tile → monster) and `_awake_ids`, and
  `DungeonGenerator._room_of` (tile → room) make `monster_at()` and `room_at()` O(1). They are
  derived data: kept in step by the functions that move, spawn, remove, wake and sleep creatures
  (`move_monster`, `_spawn_monster`, `_remove_monster`, `_wake`, `_sleep`), rebuilt after a
  snapshot, and never sent over the network. Never assign `monster["pos"]` directly.
- **Local work only.** Awareness scans the tiles around each hero, not every creature.
  Path searches stop after `PATH_BUDGET` tiles. Only awake creatures enter initiative.
- **Measured** at 300 rooms / 21k tiles / 300 creatures: opening a door 0.06 ms, `room_at` and
  `monster_at` 0.2 µs each.

Room: `{id, rect: Rect2i, depth, kind, center, entry, stairs?: Vector2i, secret?: true}`

Unexplored door (`DungeonGenerator.doors`): `{room, dir, lock?, trap?: trap id, trap_found?, secret?, found?}`;
the tile shows what the party knows (`door_tile()`). See [MAP_GENERATION.md](MAP_GENERATION.md#doors).

Intent: `{type: "move"|"end_turn"|"say"|"use_item"|"rest"|"ranged"|"second_wind"|"disengage"|"search"|"descend", actor: hero id,
dir?: Vector2i, text?: String, item?: inventory index | consumable id | item name (default: first consumable),
target?: hero id (use_item: an adjacent ally) | creature id (ranged: who to shoot or cast at)}`. Every one
checks that the sender owns the hero, and in a fight that it is that hero's turn.

GM event: `{kind: "room_revealed"|"player_action"|"check_result"|"combat_over", text, actor, chain}`

## Known shortcuts (fine for a skeleton, fix as we grow)

- Snapshots send the whole state; the map only when it changed. Switch to deltas when rooms number in the hundreds.
- UI is built in code, one file per screen under `game/scripts/ui/`, with one Theme built in code
  (`UiTheme`) so the UI scale can rebuild it live. Move screens to `.tscn` scenes (and the Theme to
  a `.tres`) if the editor's layout tools start to pay for themselves; the tests in `_test_ui_screens`
  and `_test_hud_layout` check sizes either way.
- The map view redraws every revealed tile on each change; move to `TileMapLayer` (chunked, cached).
