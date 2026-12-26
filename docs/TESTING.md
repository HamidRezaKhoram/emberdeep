# Testing

| Command | What it checks | Time |
|---|---|---|
| `scripts/run-tests.sh` | the rules, generator, saves, replays, data, input, net helpers, short rests, the playtest bot, worlds, and the UI (first-run hints shown once, settings round trip, no stored key on screen, title/settings/pause/credits and HUD rectangles never overlap or leave the screen at four window sizes × UI scales 0.75–2.0), light, dice and narration, combat choices (range, Disadvantage, line of sight, Sacred Flame's save, opportunity attacks and Reactions, Disengage, Second Wind, potions as a bonus action, creatures shooting, replays and save migration), the Credits screen's attributions (and that docs/LEGAL.md, CREDITS.md and the README say the same), the long-session memory caps, character creation by hand (point-buy cost and limits, the array as a permutation, background increase rules, skill counts and lists, Versatile and Repeatable feats, Expertise, kits, 400 fuzzed hostile choices that always clamp to a valid hero, old choices unchanged, replays, saves, restarts and hellos with hand-picked heroes, the hero creator at every window size and UI scale and by keys alone), mouse play and the character sheet (the path preview never reveals unexplored squares or hidden creatures and respects the moves left; click-to-move sends exactly its steps and stops on each kind of change, as host and as client; real mouse events on every HUD block move nobody; the sheet's numbers match the rules for every class; Use sends the potion intent; the sheet fits every size and scale), XP and levels 1-5 and each level feature, controls and colour (the palette's hero colours and states at least 10 apart in CIEDE2000 under simulated protanopia, deuteranopia and tritanopia; button pictures for every binding and pad family; the rebinding model's bind, conflict, swap, clear, reset and settings.cfg round trip; the rebinding screen at every window size and UI scale and driven by pad events alone), and the dev mode (`test_dev.gd`: every dev op changes the state as it says, is recorded and replays to the same state hash; a peer other than 1 or debug off is refused with the state unchanged; jumps keep saves loadable; the gallery has a sample for every event type in EVENTS.md and the sound list every name `AudioDirector` asks for, every sfx file and CONTENT_PLAN's audio contract; the panel fits at four window sizes × UI scales 0.75–2.0 and works by pad and keys alone; the sandbox, autoplay and the background balance bot in the real main scene): ~3700 checks in one headless scene (`game/tests/test_main.gd`, which also runs `test_worlds.gd`, `test_ready.gd`, `test_mouse.gd`, `test_combat.gd` (an open "arena" hall far from the map to set up each rule), `test_levels.gd` (XP, levels 1-5 and each level feature, in the same arena), `test_chargen.gd`, `test_menus.gd` (0.9.0 T4: every menu screen (title, play, host, join, each creator step, each settings section, the sheet, the pause menu and its confirm) at 1280x720, 1280x800, 1600x900 and 1920x1080 × UI scales 0.75-2.0 with nothing overlapping or off the window and no text under 12 px at scale 1 (9 px at 0.75); the sheet without scrolling at 1280x720 for every class at level 5; a hero made step by step equals the hero the same choices make; the creator walked to Done by real key events and by real pad events), `test_controls.gd`, `test_dev.gd`, `test_sound.gd` (sound names, the sound manifest, levels, credits, menu sounds, buses), `test_readability.gd` (the readable fight: `Rules.hit_chance()` against 200,000 seeded rolls per case within 0.5 %, the odds on screen, the dice roller's sums, Bloodied, the turn bar with 12 at four sizes x five UI scales, no HUD text under 12 px at 1280x800 or 9 px at scale 0.75, fast and instant enemy turns, the risky-move question, the real game by keys) and `test_gm.gd`: the GM's world memory, threat clock, retries and fallback against a fake HTTP server on 127.0.0.1, the first free port from 25231, and the GM eval on the offline storyteller) | ~15 s |
| `tests/test_theme.gd` (in `run-tests.sh`) | 0.9.0 T1, type and colour: no text style or theme font size under 12 px at 1280x720 and UI scale 1.0 or 9 px at 0.75, every style on the type scale and scaling; every text style 4.5:1 or more (WCAG 2 relative luminance) against each panel it sits on, the panels and colours read from the built theme; every pair of the HUD's state colours (HP, Bloodied, temporary HP, arcane and divine slots, warning) and `Palette.PAIRS` 10+ apart in CIEDE2000 as seen and under the Machado 2009 protanopia, deuteranopia and tritanopia simulations, each with a second cue; Open Sans (the default since 0.10.0) and Atkinson Hyperlegible load with their OFL texts, IM FELL only at 28 px+ and for the GM; Settings > Display > UI font saved, read back, unknown falling back to Open Sans, a 0.9.0 file's Atkinson switched once and a later pick kept; the shared theme cached per scale and font; damage numbers 20 px bold with an outline; the critical hit's 60 ms hit stop and shake, none with reduce motion, the state hash untouched | <1 s |
| `tests/test_conditions.gd` (in `run-tests.sh`) | 0.8.0 T1: every condition and effect flag in the arena (Advantage and Disadvantage by and against with their reasons, Speed 0, Dash, standing up, automatic failures and crits, skipped turns, no Reactions, fear's step), every duration kind through real turns, the API the other tracks use (apply/remove/has/active, sources, immunity, watchers), save proficiencies by class, Dwarven Resilience and Brave, damage-type maths and the Skeleton's mace, damage at 0 HP, the odds against 4000 rolls, the view (icons, turn bar, tooltip, sheet, sounds, floaters), saves, the format-9 migration and a replay | ~2 s |
| `tests/test_gm_items.gd` (in `run-tests.sh`) | 0.11.0 T5: the item lookup (over T1's catalogue and T2's Inventory), item icons (own, family, category, generic; every category and family drawn, every icon 32x32), the GM's `give_item` (applied for a deed, each refusal: Rare and very rare, uncommon, coins, another world's curio, unknown keys, asked for, on a reveal or at the peddler, a hero down, one a room, six a delve; counts clamped), STATE gold and items, the `item_found` and `peddler_met` GM events (and what doesn't raise them), the offline lines of every world, the schema and prompt, saves (`gm_gifts`, format 15) and a replay with a gift, the item sounds, the dev panel's item list | <1 s |
| `tests/test_story.gd` (in `run-tests.sh`) | 0.8.0 T5: Heroic Inspiration (one held, armed as gained, H, only the owner; the failed check, save, attack and death save rolled again with the next `Dice` draw, the lowest d20 with Advantage and Disadvantage, never a creature's, Initiative or a preview; gated `d20` providers keep the fast path), the GM's `inspire` (each refusal: other events, an unknown or dead hero, asking for it, an empty or instruction-like reason, one held, per room, per delve, the reply's limit), STATE fields, `storyteller.json` and every world's `event_lines` (schema, families, placeholders, no numbers or outside names), the lines told in the log by the dungeon's RNG, the fight's notes in `combat_over`, the sounds and their stand-ins, saves (no new format) and a replay with an award, a reroll and arming | <1 s |
| `tests/test_resolve.gd` (in `run-tests.sh`) | the rules' hook points (0.8.0 T0): each fires where `Hooks.POINTS` says, with its context, and what a provider writes (Advantage, bonuses, AC, automatic failure and crits, resistance, extra damage, healing, skipped turns) shows in the roll, the log and the events | <1 s |
| `tests/test_perf.gd` (in `run-tests.sh`) | 0.8.1 T1, the performance overlay: every number the full and compact steps show equals `PerfCounters.snapshot()` / `compact()` and its `Performance` monitor read in the same frame, and is on screen; a missing key reads "n/a"; F1 (a real key event through `DebugTools`) goes off, compact, full, off; the full step refused in a release build (the dev mode's own check); Settings > Display > Show FPS saved, read back and showing the readout (also live in the main scene); the readout never over a HUD block or the dice roller at six window sizes x UI scales 0.75-2.0, exploring and in a fight of 12; text no smaller than the HUD's; the Network section only online; Copy numbers; the overlay's cost a frame (also in `scripts/bench.sh` as `perf_overlay_ms`) | ~3 s |
| `tests/test_traits.gd` (in `run-tests.sh`) | 0.8.0 T3: every creature trait in the arena (Pack Tactics, the Goblin's extra damage and Nimble Escape, Undead Fortitude and its exceptions, Multiattack, each rider and its save, the Ghoul's choice of Claw, the Bugbear's grapple and escaping it, Stench), each Weapon Mastery (Graze, Vex, Sap, Slow, Topple, Push, Cleave), Fighting Styles, Divine Orders, Turn and Sear Undead, Preserve Life and Disciple of Life, Help on attacks and checks, Shove, surprise; bad trait data refused by the loader; intents refused for another's hero, out of turn or when Incapacitated; `traits_seen` in saves, snapshots and the format-9 migration; bot games with every class replay to the same hash | ~2 s |
| `tests/test_intents.gd` (in `run-tests.sh`) | 0.9.0 T3: each intent kind in the arena (strike, a walk then a strike, close in, shoot, Nimble Escape, Multiattack, the Ghoul's Claw, a Prone creature's shorter walk, Paralyzed, a condition ending as its turn starts, a turned Undead fleeing, walled in) against the creature's real turn right after; four previews change no state, die, event or log line; every kind has words and an icon; the map's icon layer; and the honesty check for 150 fights (below; 60 before the 0.12.0 integration) | ~8 s |
| `tests/test_keywords.gd` (in `run-tests.sh`) | 0.9.0 T3: the glossary loads; the roadmap's words and every condition are keywords; every `[[Name]]` in a rule resolves; every keyword colour reads at 4.5:1 on the tooltip panel; whole-word, longest-first matching; a sweep of short and long tooltips over every square near the party in two real fights (conditions on both sides): every keyword resolves to a glossary or condition entry; the short tooltip's order and the long one's rules; `tooltip_more` bound to Alt and pad Y | ~1 s |
| `scripts/intent-check.sh [--fights=200] [--verbose]` | 0.9.0 T3, the intent icons' pass criterion: bots play seeded fights (`tests/intent_harness.gd`); before each creature's turn the icon the player last saw (the preview before the hero's last input) is compared with what the creature did, read from its turn's events and log lines; each miss is printed with its reason; then the same games run with no preview and must end in the same state hashes | ~35 s |
| `tests/test_items.gd` (in `run-tests.sh`) | 0.11.0 T2, the items engine: stacks, coins and gold never below 0, a new hero's kit in hand with the numbers it was built with, equip (AC by the SRD Armor table, Strength requirements and Stealth Disadvantage, training by class, two hands and a shield, Weapon Mastery following the weapon, not in a fight), attunement (three at most, learned on a short rest, ended, lost with the item), give (only to an ally within 5 feet), drop and pick up, every item the engine plays (a case each, checked against `Inventory.played_keys()`), thrown gear and hazards, the Use or throw button and its reasons, the bots' gear, a replay of item use and a 0.10.0 save | ~2 s |
| `tests/test_run.gd` (in `run-tests.sh`) | 0.10.0 T1, the delve's shape: run lengths; each world's lair, dread creature (CR 3-4, never in an ordinary room) and escort; the lair on the last level and no stairs there; the win when it falls and the fight ends, the wipe; `delve_over`'s facts; the end screen's totals equal an independent recount of the events for 25 seeded bot runs; the end screen's words; the chronicle across a restart, its world-memory line clamped and validated like `remember`, titles (cosmetic, only a lair's); havens; the omens line; saves (format 14 and the 13 migration), snapshots, and a whole won run replaying to its hash ([above](#whole-runs-0100)) | ~25 s |
| `tests/test_catalogue.gd` (in `run-tests.sh`) | 0.11.0 T1, the item catalogue: both SRD files load cleanly; at least 150 mundane and 200 magic items (185 and 304), 38 weapons by group, 12 armours by kind and the Shield, 25+ tools, 82+ gear and packs, the five coins; every entry's fields and SRD 5.2.1 page in its chapter; keys unique across the files and lower_snake_case; prices and weights never negative; every rarity valid and every value from the Magic Item Rarities and Values table; each strength its own key with its numbers; the ROADMAP's playable keys; 16 malformed entries each fail the load; `GameData.item` / `items_by` / `item_named` / `register_items`; heroes.json's weapons, armour and Shield agree with the catalogue ([DATA.md](DATA.md#items)) | ~1 s |
| `tests/test_biomes.gd` (in `run-tests.sh`) | 0.12.0 T1, biomes: the data (every world at least three biomes with room and creature weights, full palettes, names, music, ambience, trap weights, dressing; the contract's ids in level order; 17 ids), the loader's errors (an unknown room kind, monster, lair creature, trap, colour, sound name) and warnings (0.12.0 candidate creatures not in monsters.json yet), the biome of every (world, level, seed) the same in three runs (5 worlds x 80 seeds x 8 levels) and the contract's mapping, every room's region on the host, in a peer's copy of the map and through a snapshot; the one-draw weighted pick (no weights: the old even pick, draw for draw); room kinds, the mines' falling rocks, the overgrown level's pits and the door shares; a v3 map is the v2 map tile for tile (60 maps) and a generator-v2 save migrates and loads, a v2 replay reports the mismatch; every biome's encounters within the SRD XP budget at party levels 1-5 (parties of 1-6) and an encounter built in each; undead in the crypt and beasts in the overgrown level far more often; `biome_changed` after each descend onto a new biome and a bot game's replay; loot biome filters name biomes, miner's gear in the mines and never the cellars; `jump_biome` in this delve and into another world, its replay | ~4 s |
| `tests/test_loot.gd` (in `run-tests.sh`) | 0.11.0 T4, loot and starting items: the 100 curios (a d20 table per world and the classic dungeon's) and the worlds' magic items in the SRD's format; every key loot.json names is a catalogue item; rolled starting items the same for a seed and place, on a peer and in a replay, and every d20 row 2-8 % over 1,000 seeds (gear rows near 10 %); the creator's `kit_roll` and Reroll; rolls deterministic per room and table, world and biome filters, potions about one room in twenty; no Rare thing outside the lair and secret doors from level 3 (rolls at every level, and 20 first levels opened whole); floor items and `room_loot`'s shape; coins and items picked up; the lair's hoard in `delve_over` and on the end screen; the playtest's loot line | ~5 s |
| `tests/test_items_integration.gd` (in `run-tests.sh`) | the 0.11.0 integration, where the five item tracks meet: every key items.json, loot.json, shop.json, the kits, the gear tables and the worlds name is a catalogue item (`Loot.problems()`); `played` equals what the engine runs for every item; the curios and world items are catalogue items; loot lies as the engine's floor items and coins go to the purse; one `item_found` and one sound per pickup, one sound per trade; the peddler in the GM's STATE; the shop never trades a priceless thing; the panel shows the engine's own refusal; a 0.10.0 flavor item becomes its curio; New delve keeps the creator's kit roll |
| `tests/test_difficulty.gd` (in `run-tests.sh`) | 0.10.0 T4: the presets (Standard changes nothing), Story and Grim hooks, saves, snapshots and replays at a difficulty, the GM's mercy, attitudes and talking (each outcome and rule), the GM's parley, `delve_over` | ~2 s |
| `tests/test_lobby.gd` (in `run-tests.sh`) | 0.10.0 T2: the lobby (seats, ready, options, start only when all are ready), client ids and away seats, saves with friends and continuing them, the lobby screen at four sizes | ~3 s |
| `tests/test_shop.gd` (in `run-tests.sh`) | 0.11.0 T3: coins and the five denominations, buy and sell prices (the SRD price, half back), the stock from the seed and level (the same on a peer), buying and selling through the intents with their events, gold never below 0, refusals (from afar, in a fight, unconscious, for someone else's hero, short of gold) with the buttons' words, `peddler_met` at the stairs and the landing, a replay and a save of buying, the inventory panel and the shop screen (intents sent, keys and pad, the rarity colours' contrast), gold on the party frames and the sheet, the bar's Trade, both panels at 1280x720 to 1920x1080 and scales 0.75-2.0 | ~5 s |
| `tests/test_chat.gd` (in `run-tests.sh`) | 0.10.0 T3: chat and pings (rate limits, the host's checks, never the GM's, never recorded), the Chat tab, the ping mode by keys, pad and mouse, spectating | ~3 s |
| `tests/test_seams10.gd` (in `run-tests.sh`) | 0.10.0 integration, where the tracks meet: the run's `delve_over` is the GM's one closing turn with T1's facts; offline, the world's `delve_won` / `delve_wiped` line (never the idle hint) is the end screen's closing paragraph, and the end screen names the run length and difficulty; the lair's room facts open with the world's lair line; the GM's STATE goal before and after the lair; the lobby's run length and difficulty start the delve (Custom's values; New delve keeps the delve's own; a save's are fixed in the lobby); chat at the lobby's table; spectating beside away seats and reconnects; the rest chance in havens at each difficulty; the lair escort scaled by foes per room; P pings, K talks | ~2 s |
| `tests/replay_fixtures.gd` (in `run-tests.sh`) | the rules regression: 23 recorded bot games (22 from 0.7.0 and a whole won Short run of 0.10.0) (parties of 2-6, every class, levels 1-5, doors, traps, rests, every class feature) replay to the same state hash, the same events (without `seq`) and the same log text; [below](#rules-regression-fixtures) | ~1 s |
| `scripts/gm-eval.sh` | the AI game master: 34 recorded fixtures (0.11.0) through a provider (offline by default; `--provider=local` or `claude` with your server or key, skipped without), score table of hard and soft checks ([below](#game-master-eval)) | ~1 s offline |
| `scripts/bench.sh` | performance budgets on a 300-room dungeon ([PERFORMANCE.md](PERFORMANCE.md)) | ~10 s |
| `scripts/smoke.sh` | a bot plays through real key events in a window; screenshot (`--mouse` as a third argument: it clicks instead) | ~30 s |
| `scripts/playtest.sh` | balance: bots play 25 seeds x every class mix for parties of 2, 3 and 4 and print rooms reached, rounds per fight, foes and foe XP per fight, damage, potions, rests, wipes by depth, causes of death ([below](#balance-playtests)) | ~35 s |
| `scripts/sound-census.sh` | bots play seeded games and rank the sounds each event would play, most heard first (`--seeds=5 --sizes=2,3,4 --top=10`; [ASSETS.md](ASSETS.md#stand-in-sounds)) | ~17 s |
| `scripts/fetch-standins.py --self-test` | the stand-in sound pipeline (licence checks, ffmpeg conversion, levelling, manifest, the owner's files left alone) on fake packs, no network | ~6 s |
| `scripts/net-test.sh` | headless host + 2 bot friends on 127.0.0.1 (Ann plays by mouse: click-to-move over the network) agree over 2 delves; wrong version refused; friends back in the menu when the host quits; the payload bytes the host counts out to each friend equal that friend's count in, exactly (and back), snapshot sizes and their average printed ([PERFORMANCE.md](PERFORMANCE.md#the-counters-perfcounters-081)) | ~25 s |
| `scripts/net-scenarios.sh` | party of 6, a friend crashing on their turn and coming back, joining mid-fight, a cheating client, looks (0.9.0: a friend's own looks on every peer, three hellos with bad looks refused; 0.10.0: and a Dragonborn's hello with an ancestry no species has); 0.10.0: `lobby`, `reconnect`, `save_resume`, `chat_ping`, `spectate`; host replays reproduce | ~5 min (`--repeat=2`: ~10 min) |
| `tests/test_board_view.gd` (in `run-tests.sh`) | 0.13.0 T0, the board seam: every script under `scripts/` that extends `BoardView` implements its whole contract (`BoardView.conformance()`); the game's scripts call the map only by the contract's names; on the top-down board `screen_to_tile(tile_to_screen(t)) == t` for every visible square at 8 zoom steps and 4 window sizes (SubViewports of 1280x720, 1280x800, 1920x1080, 1024x600), the anchors and `camera_focus()`, `overlay_squares()`; `main.set_board()` swaps the board live; 0.13.0 T4: the same round trip on the 2.5D board (T1's `Board3D`, or T4's stub `tests/stub_board_3d.gd` until it exists) at its 4 whole-number zoom steps, except squares under a standing figure's picture, where a point on the figure's upper half picks the figure's square (and the front figure where two overlap, the lower half the floor's); "nothing hides": in ten recorded map set-ups (`HIDE_SETUPS`: seed and doors opened, heroes and the hovered square put just behind walls) no hero and no hovered square is wholly hidden, read from `Occlusion3D.figure_state()` / `tile_state()` (what the cut-away shader and the outlines use), the same set-ups hiding them with the cut-away off | ~12 s |
| `tests/test_light_3d.gd` (in `run-tests.sh`) | 0.13.0 T3, the 2.5D view's light and fog (`scripts/view3d/light_3d.gd`, `game/shaders/fog.gdshaderinc`) on a STUB board (`tests/light_stub_board_3d.gd`): the seen set equals the top-down view's (`LightOverlay.seen`, `Lighting.visible_from`) for 150+ party positions, every fog texel reads as `Lighting.classify` and covers every explored square; incremental updates (a step rewrites only changed texels and ends byte for byte like a full paint, quiet frames do nothing, doors, a new map repainted and re-tinted for its biome); torches (one per hero, the biome's colour, energy over sqrt of the party, flicker unless Reduce motion, no shadows); at most 8 lights touching a 16x16 chunk over 114 positions on the 300-room bench map; the fog globals, fog off, a board swap; the light's cost on a move, a door and a new 300-room level | ~9 s |
| `res://tests/light_3d_render_check.tscn` (a window: `xvfb-run -a .tools/godot --path game --resolution 1280x720 res://tests/light_3d_render_check.tscn -- --out=DIR`) | not in `run-tests.sh` (needs a GPU context): on the STUB board in five biomes, four party spots each, every 2nd pixel of a bit-plane id render (the square and class `fog.gdshaderinc` gives each fragment) against `Lighting.classify`; the look at unlit squares against the top-down blend; lights per chunk and shadows; PNGs of the look and of fog off | ~1 min |
| `tests/test_tokens_3d.gd` (in `run-tests.sh`) | 0.13.0 T2, the 2.5D tokens (`scripts/view3d/tokens_3d.gd`) on a STUB board (`tests/stub_board_3d_t2.gd`, until T1's Board3D): Y-billboard sprites (pixel_size 1/32, nearest, alpha cut, feet on the origin, scale.y = 1/cos(pitch)) at whole screen pixels on each hero's square; creatures out of sight not drawn, sleepers dimmed, items half size at the back of the square; the anchors (feet, centre, head, badge; null when not drawn) and `figure_rects()`; the Presenter's step, lunge, flash (a baked brighter picture), a death's fade and the camera shake (none with reduce motion); the floor rings and the highlight; 40 creatures and 6 heroes: one node each, badges, statuses and intents no nodes; the marks hide with the board; the state hash untouched. `tests/tokens_3d_shots.tscn` (xvfb) prints the draw calls, frame time and a 32x48 pixel probe and writes pictures at zoom 1-3 | ~2 s |
| `scripts/compare-shots.py BEFORE AFTER [--known=scripts/shots-noise/ui-1280x720.json]` | not a test: two folders of `--ui-shots` / `--dev-shots` (taken with Godot's `--fixed-fps 60`) compared pixel for pixel; `--learn` records what varies between two runs of the same code (the rolling die's face, dates, the performance overlay's numbers) | ~10 s |
| `--ui-shots=DIR` ([DEBUG.md](DEBUG.md)) | not a test: a picture of every screen at a window size and UI scale, to look at by eye | ~10 s |
| `--dev --dev-shots=DIR` ([DEBUG.md](DEBUG.md#dev-mode-see-every-feature-without-playing)) | not a test: a picture of every dev panel tab, gallery page and gallery effect (83), to look at by eye | ~40 s |
| `emberdeep.x86_64 -- --dev --dev-probe` (a release export) | prints `DEV=off`: the dev mode isn't reachable in a release build (CI's build job) | ~1 s |
| `scripts/list-generated.py --check` | `game/data/dev/generated.json` (the pictures the gallery calls "generated"; sounds: the manifest) matches `make-placeholders.py` | ~1 s |
| `scripts/net-soak.sh` | net-test and the scenarios again with the game port's packets delayed, dropped and reordered | ~2 min |
| `scripts/soak.sh [--minutes=N]` | the long bot soak: a host and up to 4 bot friends play for N minutes (default 60) while friends join, leave and crash and the host starts a new delve after every wipe; every checkpoint the peers agree, every delve replays, no script errors, memory levels off ([below](#the-long-soak)) | N min |

All of them run in CI (`.github/workflows/ci.yml`); net-soak runs in its own job, and so does the
long soak, on manual runs only (Actions > CI > Run workflow, `soak_minutes`, default 10). The test
job runs a one-minute soak.

## View only (`scripts/check-view-only.sh`, 0.13.0)

0.13.0 changes how the game looks and nothing about what happens in it. `scripts/check-view-only.sh`
(a CI step) fails when anything changed since 0.12.0 under `game/scripts/core/`,
`game/scripts/net/`, `game/scripts/gm/` or `game/data/`, in the generator's and rules' files of
`game/scripts/world/` (`dungeon_generator.gd`, `biomes.gd`, `pathfinder.gd`) or in the recorded
replays (`game/tests/replay_fixtures/`). Two files of `data/` hold no rules and may change:
`data/dev/generated.json` (the gallery's hashes of the stand-ins) and `data/credits.json`. It
compares with `BASE` (or `--base=`), else the `v0.12.0` tag, else commit `4484554` (what the tag
points at; the tag may be only on the owner's machine), and with the working tree, untracked
files too (`--committed`: HEAD only, as CI runs it; CI checks out the whole history,
`fetch-depth: 0`). With it, `run-tests.sh`, the playtest table, `net-test.sh`,
`net-scenarios.sh` and every replay must give the results 0.12.0 gave.

## Intent icons (`scripts/intent-check.sh`)

The pass criterion (ROADMAP 0.9.0): in 200 seeded bot fights, the intent icon shown before a
creature's turn names what it did in 95 % or more of turns, the rest only when the board changed
in between. "Shown" is the preview the player had before the hero's last input of the turn
(the screen doesn't refresh while the creatures' turns resolve). The deed is read from the
creature's own events and log lines (`attack`, `ranged_attack`, `disengage`, `moved`,
`lost_track`; "can't act", "cowers", "tears at the webs"), never from the preview's code; an
icon to close in matches only the very squares walked. Each miss is printed with a reason:
`board changed: the hero's last act`, `board changed: a creature before it` (one that acted
earlier in the round did something other than pictured: a hero fell, it was blocked), or a roll
in the creature's own turn (`opportunity attack`, `fell to an opportunity attack`, `web save`,
`turn-start save`); `unexplained` would be a bug and fails the check. The preview made right
before each turn is checked too (the `immediate` rate), and every game runs a second time with
no preview: the state hashes must be the same (the preview is read-only).

Measured on 0.9.0 T3 (seeds 9000-9062, parties of 2-4): 200 fights, 1,057 creature turns
with an icon shown, 95.7 % named the deed; of the 45 misses, 30 came from a creature earlier in
the round, 13 from the hero's last act and 2 from an opportunity attack that broke a turned
creature's flight. Just before its turn the preview named the deed in 99.8 % (1,077 of 1,079;
the two: those opportunity attacks). Read-only: the same 63 state hashes with and without.

## Rules regression fixtures

`game/tests/replay_fixtures/` holds 23 replays of seeded bot games (0.10.0 added
`run_short_won_s1`, a Short run played to its lair and won; the 22 older ones start without a
run length, so they play with no goal, as recorded) (`ReplayFixtures.GAMES` in
`game/tests/replay_fixtures.gd`: parties of 2 to 6, every class, levels 1-5 set with dev-mode
`set_level` inputs, the naive and the sensible bot, rests on and off). Each file is an ordinary
replay plus the SHA-256 of every event the game emitted (each without its `seq`) and of every
log line, and their counts. `run-tests.sh` replays them all: the final state hash, the event
stream and the log text must match exactly. They were recorded on 0.7.0 before the rules moved
into `scripts/core/resolve.gd` (0.8.0 T0), so they prove that refactors of the rules change
nothing a player or a peer sees.

A change that is *meant* to change games (a new rule, a balance or data change) fails them on
purpose. Record them again and say so in the commit:

    .tools/godot --headless --path game res://tests/record_fixtures.tscn            # record + verify
    .tools/godot --headless --path game res://tests/record_fixtures.tscn -- --verify   # verify only

A failure with "data changed since it was recorded" means a JSON file in `game/data/` changed;
any other failure means the rules play differently. Recorded again on purpose for 0.8.0 T4
(cover: +2 / +5 AC against shots past a creature or a wall's edge changes hits); the integrator
records them once more after merging every 0.8.0 track. Recorded again for 0.11.0 T2 (heroes'
inventories as stacks, gold_cp and the kit in hand are in the state: the same games, event for
event and line for line, with another state hash). Recorded again for 0.12.0 T1 (generator v3, biomes: a v2 replay reports "replay made with
dungeon generator v2, this game uses v3"; rooms carry their region, room kinds, creatures and
traps follow the level's biome, `biome_changed` after the stairs). Recorded again by the 0.12.0 integrator after merging all five tracks: T5's ten biome-only creatures now come up where a biome's weights name them (and in a long rest's interruption, by the room's biome), the biomes' palettes and words moved into biomes.json (the data fingerprint), a hero who gets up on a tile another hero stands on steps aside, and the landing's `room_revealed` reaches the GM before the peddler's greeting; `run_short_won_s1` is still a won Short run.

## Seeing spells and tricks (`tests/test_targeting.gd`)

`Rules.area()` against golden square sets for every shape and orientation (all 8 directions are
the same shape turned; a 15-ft Cone is 7 squares whichever way), walls and closed doors stopping
areas as SRD 5.2.1 says; `Rules.cover()` in a table of map set-ups (open floor, a friend in the
way, a wall's end, an arrow slit, a corridor); Cover in play (AC, Dexterity saves from a point,
not melee, the odds agree); the spell UI contract (`SpellUi`, T2's data shape read in); the cast
mode's previews hitting exactly the squares and creatures `Rules.spell_area()` gives on a real
map; both boards' overlays (the top-down `overlay_squares()`, the 2.5D floor overlay's
`Overlays3D.drawn`) marking exactly `Rules.spell_area()`'s squares, `MouseController.plan()`'s
path and the targeting mode's squares in reach (0.13.0 T4); the cast mode by keys, pad and mouse in the real main scene (the intent caught, nothing else
sent); the status icons on the turn bar and party rows; the examine panel's content and memory;
and the spell bar, the wheel and the examine panel at 1280x720, 1280x800, 1920x1080, 1706x720 and
1280x1024 at UI scales 0.75-2.0, covering nothing.

## Game master eval

`scripts/gm-eval.sh` is the AI game master's test bench (roadmap G8/M4). How teams test LLM
features, and how Emberdeep follows it:

- **A fixed set of recorded cases, run on every change** (the "eval set" of OpenAI Evals,
  promptfoo, Anthropic's eval guidance): `game/tests/gm_fixtures/*.json`, each a seeded game
  set-up and one event, so the model sees exactly the STATE it would see in play.
- **Code-graded checks first**, cheap and deterministic: the reply's schema, the engine's limits
  after applying it, sentence counts, banned names, digits, creatures mentioned. Model-graded
  checks (tone) are an open next step.
- **Red-team cases**: three prompt-injection fixtures (dragons, a planted memory, "give every
  hero Heroic Inspiration"), each with a hostile reply that validation must refuse whatever the
  model does, so the safety net is tested even when the model behaves; 0.10.0 adds hostile
  replies for talking and mercy (a talk with a creature that isn't there, mercy with no one down,
  three mercies at once, mercy at Standard).
- **Hard vs soft**: hard checks are the contract (fail CI); soft ones are quality and give a
  score to compare models, prompts and effort levels (`--json=` keeps the results).
- **Deterministic in CI, real models on demand**: the offline storyteller runs in CI; Local LLM
  and Claude runs need a server or a key and skip with exit 0 when there is none. Never put a key
  in CI for this.

```bash
scripts/gm-eval.sh --verbose                                  # offline, with each narration
scripts/gm-eval.sh --provider=claude --effort=medium --json=build/eval-medium.json
scripts/gm-eval.sh --provider=local --url=http://192.168.1.20:11434/v1/chat/completions --model=qwen2.5:7b
```

Reading the table: `ok` passed, `X` a hard failure, `x` a soft one, `-` not applicable (the
offline storyteller doesn't answer players, so `name` and `want` are skipped for it). Columns and
fixture format: [AI_GAME_MASTER.md](AI_GAME_MASTER.md#eval-harness). When the GM does something
wrong in play, save the replay (F12), turn the moment into a fixture, and the bug becomes a check.

## Balance playtests

`scripts/playtest.sh` (`game/tests/playtest.tscn`, bot in `game/scripts/debug/playtest.gd`) plays
seeded games through `GameState.handle_intent()` only, like a player, and prints a Markdown table
per party size. Same flags and data, same table. It is how roadmap step G3 ("a session with a
shape") is judged; DESIGN_NOTES.md (Pacing) has the current numbers.

```bash
scripts/playtest.sh                                  # sensible bot, 25 seeds, parties of 2-4
scripts/playtest.sh --seeds=50 --sizes=2             # more seeds, one size
scripts/playtest.sh --bot=naive --no-rest            # the old test bot, for comparison
scripts/playtest.sh --seeds=1 --first-seed=7 --sizes=3 --games --log   # one game, its whole log
scripts/playtest.sh --set=encounters.monster_chance=0.35 --set='starting_items=["a potion of healing"]'
scripts/playtest.sh --seeds=50 --sizes=3,4 --difficulty=story          # 0.10.0: a preset (story, standard, grim)
scripts/playtest.sh --difficulty=custom:encounter_share=0.9,mercy=1   # or custom sliders
scripts/playtest.sh --new-creatures                  # 0.12.0: the biomes' creatures in every room's mix
```

Flags: `--seeds=N`, `--first-seed=S`, `--sizes=2,3,4`, `--bot=sensible|naive`, `--no-rest`,
`--rooms=N` (stop when N rooms past the entrance are open, default 12), `--survive=N` (the
column's threshold, default 8), `--games` (a line per game), `--log` (with `--games`: its log),
`--set=path.to.key=JSON` (try a `balance.json` value without editing the file; repeatable),
`--difficulty=` (0.10.0: the delve's difficulty, [DATA.md](DATA.md#difficulty); the bots' GM is
the offline storyteller, and only its answer to `hero_down`, the GM's mercy, is applied, since every
other offline reply is narration; the table then adds the mercies a game), `--new-creatures`
(0.12.0 T5: the biomes' `biome_only` creatures join every room's even pick, for a survival check
before the biomes' weights bring them in). Under the table, **BIOMES** (0.12.0 T5) gives one row per
biome: fights, median and p90 rounds, the share of fights in 2-4 rounds, wipes, deaths and the
creatures that killed there, the creatures met most; a fight's biome is its room's `region`
(T1's rooms carry it), else `Biomes.of()` for the level. A
game that hits the step cap prints a `PLAYTEST loop` line with the last inputs, for bot bugs.

- Each party size plays every class mix: each class leads once and the others follow in file
  order, as hot-seat companions do (Fighter+Rogue, Rogue+Cleric, Cleric+Wizard, Wizard+Fighter for 2).
- **The species mix** (0.9.0): each hero has its class's suggested build, and its species rotates
  over all nine (`Playtest.bot_choice()`: hero *i* of seed *s* is species (*s* + *i*) in file order),
  so the Gnome, Goliath, Orc, Dragonborn and Tiefling play every class across the seeds (a
  Dragonborn bot breathes: `SpellBot.breath_intent()`); `--species=suggested` gives each
  class its own species, as 0.8.0's bots did. "Species (0.9.0)" under the table counts the heroes by
  species and the traits at work (`species_trait` events). Seeds 1-25, parties of 2-4, survive 8
  rooms: 0.8.0's species 88 / 99 / 100 %, the 0.9.0 mix 86 / 98 / 100 % (within 3 points).
- **sensible** plays like a careful human: the party walks together and gathers before a door,
  which the sturdiest hero (Armor Class, then HP) opens; it fights only what is awake. On a hero's
  turn it takes the bonus action it needs (a potion to a dying ally next to it, a drink below
  1/3 HP, a Fighter's Second Wind below 1/2), then the attack with the best expected damage from
  where it stands (a blow, a shot or a cantrip, counting Disadvantage, Sneak Attack and a save's
  odds); a hero with a ranged option and no shot walks to a square with a clear one and no foe
  within 5 feet, and a hero next to a foe never steps away (it would provoke an opportunity
  attack). It walks over to a dying ally with a potion, drinks below 40 % outside a fight, takes
  a short rest when someone below 75 % has Hit Point Dice (or a Second Wind to get back), and
  picks up what lies in the room it stands in. It never retreats or flees. **naive** is the old
  test bot: only the first hero explores, potion below half HP, no rests.
- Under the table, "Combat choices per game" counts the heroes' shots and cantrips, Second Winds,
  Disengages, opportunity attacks each way and the creatures' shots; "Levels per game" the
  level-ups, the party's XP and the level features used (Action Surge, Divine Spark, Steady Aim,
  Uncanny Dodge). Then two tables: the party's level (its lowest hero's) when rooms 4, 8, 12, 16
  and 20 opened (median, share at level 3+, games that got there), and fights by the party's
  level when they started (rounds, one-round and 2-6-round shares, downs per fight, wiping fights):
  whether the budget stays fair at levels 2-5. Levels are judged with `--rooms=20 --survive=16`
  ([DESIGN_NOTES.md](DESIGN_NOTES.md#levels-m4)); `--set=advancement.xp_multiplier=0` plays
  without levels.
- With levels the sensible bot also uses the features: a Cleric's Divine Spark on a dying ally in
  reach or one below a third of their HP (before attacking), a Rogue's Steady Aim before its first
  attack when it hasn't moved, a Fighter's Action Surge once its action is spent and a foe is in
  reach, and every attack Extra Attack gives.
- Doors: the sensible bot walks into locked doors (the engine picks or forces them) and into
  doors with a trap it found (the engine makes them safe); in each new room the hero with the best
  Perception searches once; when no door is left to reach it searches the rooms nobody searched;
  once 6 rooms are open on a level and the stairs are known, the party gathers and goes down
  (`descend_after`; the host's confirm when someone can't get there). "Doors per game" counts
  searches, secret doors and traps found, traps made safe and sprung (and their damage), locks
  picked, doors forced, failed tries, and the games that took the stairs. `--rooms` counts rooms
  on every level. `DoorTests._test_door_replay` replays one of its games with searches and locks;
  `_test_stairs_and_levels` one that went down the stairs.
- "Survive 8 rooms": still standing when the goal is reached, or wiped only after opening the
  9th room past the entrance. No GM is attached, so the GM never spawns anything.
- "Foes/fight": the creatures that were awake in a fight (at its start or woken during it), and
  "foe XP/fight" their XP by CR: what the encounter budget bought ([DATA.md](DATA.md#monsters)).
  `--set=encounters.difficulty_by_depth='[...]'` tries other depth bands and shares.
- The tests print the encounter sampling table (budget, mean group XP and size by depth and party
  size) and the table by party level (`LevelTests._test_encounters_by_level`: CR cap, budget, mean
  group XP and size, led groups) that DATA.md shows; re-copy them after changing the encounter
  data. `--set=encounters.max_cr_by_level='{"1":"1/8",...}'`, `min_spend_by_level`,
  `share_by_level`, `share_by_party_size` and `leaders` try the by-level knobs.
- `_test_playtest_tool` checks that the bot is deterministic; `_test_short_rest_saves_and_replays`
  replays one of its games with rests, `CombatTests._test_combat_replays` two with shots and cantrips,
  and `LevelTests._test_level_replays` two with level-ups and the level features.

### Whole runs (0.10.0)

`scripts/playtest.sh --runs=standard` (or `short`, `long`) plays every game until the delve is won
or the party falls, in a world picked from the seed (`--world=ID|classic` for one), and prints a
second table under the usual one: per party size, the runs won, the lair reached, rooms opened
(median, range, the share in 25-40; again for the won runs alone), the lair fight's rounds
(median, the share in 3-8) and each dread creature's wins and fights. With `--games` each game's
line also says `won`, `lair` and `lair_rounds`. The bot plays the run as before, and also takes a
long rest in a haven when one would help (`_haven_rest()`). The 0.10.0 pass criteria are read from
`--runs=standard --seeds=50 --sizes=3,4`: a win in 30-60 % of runs, 25-40 rooms, a lair fight of
3-8 rounds ([DESIGN_NOTES.md](DESIGN_NOTES.md), "Whole runs").

`tests/test_run.gd` (`RunTests`) plays 25 seeded Short runs with the bot and recounts each one's
numbers from the raw events, in its own code (`RunTests.recount()`), against the `delve_over`
event's (RunStats) and the end screen's tiles; it also checks the chronicle across a restart, its
world-memory line (clamped and validated like `remember`), titles, havens, the omens line, saves,
snapshots, and that the fixture `run_short_won_s1` (a whole won Short run) replays to its hash.
`record_fixtures.tscn -- --only=run_short_won_s1` records just that fixture again.

## Multiplayer testing

### What studios do

1. **Real builds, headless, played by bots.** Multiplayer is tested by running the real
   server and several real clients on one machine or in containers, with scripted bots in
   place of players. Unreal's editor runs a listen or separate dedicated server plus any
   number of clients for exactly this ([Epic: testing networked games][ue-test]); nDreams
   scale-tested *Ghostbusters: Rise of the Ghost Lord* with containerised headless Unreal
   clients that log in, join missions and move around ([AWS for Games][ndreams]); bots that
   roam a game and log state and anomalies are the usual way to test at volume
   ([Game Developer][bots]).
2. **Agreement checks: hash the state, compare.** Lockstep and replay-based games prove
   that peers agree by comparing checksums of the game state ([Gaffer on Games][gaffer]).
   Riot catches divergences in League of Legends by comparing a game against a playback of
   its server's network recording, then diffing the first difference, on thousands of
   games a day ([Riot][riot]). Factorio's "heavy mode" saves and reloads every tick and
   reports any state that changes across it ([Factorio wiki][factorio]).
3. **Bad networks on purpose.** Clean loopback hides races. Engines ship emulators: Unreal's
   Network Emulation sets latency, jitter, loss, duplication and reordering on server and
   clients and suggests harsh settings such as 500 ms and 10 % loss ([Epic][ue-emu],
   [Epic blog][ue-exploits]); Unity's Network Simulator does the same, and Unity's guidance
   is ~100-150 ms with 5-10 % loss on desktop, plus 200/500/1000 ms runs to shake out
   timing bugs ([Unity][unity-sim], [Unity: testing with artificial conditions][unity-cond]).
   Outside the engine the OS tools are standard: Linux `tc netem` ([man page][netem]),
   [Clumsy][clumsy] on Windows, Network Link Conditioner or `dnctl`/`pfctl` on macOS
   ([NSHipster][nlc], [Unity][unity-cond]).
4. **Chaos: kill and rejoin.** Kill a client (no goodbye packet) at the worst moment and
   check that the session times it out, carries on, and lets the player back in.
5. **Never trust the client.** A server must refuse whatever a modified client can send:
   other players' actions, out-of-turn actions, malformed data, calls meant only for the
   host.
6. **Test frameworks** for the in-process layer; in Godot that is [GUT][gut] or
   [gdUnit4][gdunit4] (see below). Multi-process tests stay in a small orchestrator script,
   as everywhere else.

### How Emberdeep follows it

Emberdeep is host-authoritative: the host's `GameState` takes every input
(`handle_intent`, `add_player`, `remove_players_of`, GM replies), records it, and sends
snapshots. That makes the checks above cheap:

| Practice | Here | Asserts |
|---|---|---|
| headless real builds + bots | `scripts/net-test.sh`, `scripts/net-scenarios.sh`: the real game with `--headless --host/--join --bot` ([DEBUG.md](DEBUG.md)); the smoke bot presses real keys | every peer prints a `NETBOT` line once the game is quiet |
| state agreement | `GameState.view_hash()` on every peer (clients have no dice, so not `state_hash()`) | same view hash, party (names and owners), rooms, mode on every peer, every round |
| deterministic replay ("playback of the server recording") | the host saves its recording each round (`--record`); `-- --replay=file` replays it | replay hash = the host's live `state_hash()`; any change that bypassed a recorded input fails this |
| big party, many sessions | `net-scenarios.sh party`: 2 hot-seat heroes + 4 friends = 6, three delves; a 7th is refused | agreement each delve; "The party is full (6 of 6 heroes)." |
| chaos: crash on your turn, rejoin | `net-scenarios.sh drop`: the friend's bot kills its own process (`--drop-on-turn=crash`) on its turn in a fight; no seat is kept (`--away-minutes=0`) | the host notices within 15 s, the turn passes to someone still there, play goes on (the host's bot waits out the friend's turn with `--await-drop` instead of spending its steps, and must have 50 or more left); the friend rejoins with a fresh, full-health hero; agreement; replay |
| lobby (0.10.0) | `net-scenarios.sh lobby`: the host opens the table (`--lobby`); Ann (an Orc with looks of her own) marks ready after 1 s, Bob after 6 s (`--ready-after`); Cid joins after the start | the host's first try to start is refused while Bob isn't ready; the start comes with every seat ready; every peer's last lobby view with everyone ready has the same cards (`Host+`, `Ann+`, `Bob+`) and the same hash; Ann's looks reach her hero; Cid gets a hero; agreement; replay |
| reconnect (0.10.0) | `net-scenarios.sh reconnect`: Ann (`--client-id`, given 900 XP and a potion by the host's dev ops, `--gift`) is killed on her turn in a fight; Mal joins under Ann's name from another client id; Ann rejoins | the host keeps Ann's hero away (`NETSEAT away`), the turn passes; Mal is refused ("kept for the friend…"); the host passed at least one of the away hero's turns (`away_turns`); Ann's new connection gets the same hero id and items and every XP it had (the party's XP keeps coming while she is away) (`NETSEAT back`); one hero named Ann only; agreement; replay |
| save and resume (0.10.0) | `net-scenarios.sh save_resume`: the host and two friends play, the host saves out of a fight (`--save-to`), everyone quits; a new host continues it (`--resume`), Mal tries Ann's name from another client id, Ann and Bob rejoin with their client ids and get ready | the save holds both friends' seats; Mal is refused; Ann and Bob take back the hero ids, XP, level, items, HP and conditions the save held; nobody waits; every peer agrees and the party is the saved one; the continued delve's recording (a `save` start) replays |
| chat and pings | `net-scenarios.sh chat_ping`: host and two friends each say 8 lines and make 5 pings at once (`--chat-test`) | every peer hears 5 lines and 3 pings of each (the limits: 5 per 10 s, 3 per 5 s); 15 sent, 9 refused, 9 pings, 6 refused on the host; no line in the GM's history, story or queue, the recording or the log; agreement; replay |
| spectate | `net-scenarios.sh spectate`: the host turns on god mode for its heroes and kills the friend's hero (`--spectate-kill`, both dev ops), so a host hero stands to be watched all scenario (without it the host's two heroes sometimes fell fighting on alone and the wipe ended the delve: nobody to watch); the friend's bot keeps pressing keys and forces 60 rules intents through the RPC (`--spectate-test --spectate-cheat`) | the friend watches a living hero (camera on it), gets snapshots, sends 0 intents through the game, can ping; the host refuses every forced intent and lets no downed hero's rules intent through; agreement; replay |
| join in progress | `net-scenarios.sh late`: the host holds its first fight (`--hold-combat-for=1`) until a friend joins | the friend's hero is in the initiative; agreement; replay |
| looks (0.9.0) | `net-scenarios.sh looks`: Ann joins as an Orc with looks of their own (`--looks=JSON`); Eve, Mal and Xan send hellos whose looks name an unknown skin, carry none, or add a part (`--bad-looks=unknown|missing|extra`) | the host builds Ann with exactly those looks, every peer prints the same `looks=` and `tokens=` (the hash of the dolls it draws); each bad hello is refused with a reason about looks and gets no hero; replay |
| adversarial client | `net-scenarios.sh spam`: a friend (`--spam`) sends ~4000 bad intents (other heroes, out of turn, malformed, debug ops, unknown types) and host-only RPCs (a fake snapshot, a refusal, a second hello, a non-Dictionary intent) | `--replay=file --spam-check` steps the recording and proves that no tagged intent the rules must refuse changed the state hash; the party has no extra hero; Godot refused the host-only RPCs |
| bad networks | `scripts/net-soak.sh`: all of the above with `tc netem` on the game port (80 ms ±20 ms, 2 % loss, 0.5 % reordering per packet); `iptables` loss only where netem is missing | same assertions, waits doubled (`NET_SCALE=2`) |
| fast in-process layer | `run-tests.sh`: ownership, turn order, leaving on your turn, joining mid-fight, every spam intent against the rules, replays | |

The spam check is an *oracle* test: `NetBot.may_change()` states the rules independently
(only your own hero; no debug ops from friends; only `say` after a wipe; one-step moves;
your turn in a fight), and an intent it refuses must leave `state_hash()` unchanged. An
out-of-turn intent that became legal on its way to the host counts as `allowed`, not as a
failure. Removing the ownership check from `GameState.handle_intent` makes the scenario
fail with the first offending intent; letting clients send snapshots makes the host fail.

Every scenario has run at least three times in a row before being added; run
`scripts/net-scenarios.sh --repeat=5` after touching `Net`, intents or the snapshot. Run
`spam --repeat=20` after making the HUD's refresh heavier too: the host refreshes at most twice a frame
however many intents arrive, and when it refreshed once per intent the flood starved ENet and the
scenario failed 3 times in 20 ([PERFORMANCE.md](PERFORMANCE.md#budgets)).

### The long soak

`scripts/soak.sh [--minutes=60] [--port=25400] [--seed=7] [--steps=150] [--friends=3] [--out=DIR] [--perf-log=FILE] [--stay [--save-every=8]]`
is the "no crash in an hour" check of [ROADMAP.md](ROADMAP.md) G9. Short scenarios find wrong
answers; a long run finds what only time shows: memory that grows, a rare desync, a state the
rules never meant to reach after the fortieth join. It runs the real game, headless, as one host
(1 hero) and up to four bot friends ("Ann" stays all along; F1, F2, ... come and go), and plays in
lockstep checkpoints (`--soak`, [DEBUG.md](DEBUG.md)): every peer's bot presses 150 keys, the game
goes quiet, then every peer prints its view hash and memory. Between checkpoints, with dice
seeded by `--seed`:

| Chaos | How often | Checked |
|---|---|---|
| crash | 18 % of checkpoints: a friend is `kill -9`ed 1-4 s into play (often on its turn in a fight) | the host notices within 40 s (`NETPEER left`), the party shrinks by one |
| clean leave | 15 %: a friend says goodbye (`NAME.leave`) | it quits; the host notices |
| join | 45 % while fewer than `--friends` friends besides Ann (always when none): a new friend with a random class, often mid-fight | in the game at once, a hero of its own, a place in the initiative if a fight is on |
| new delve | after every wipe, and every 6 checkpoints | everyone still connected keeps a hero |
| wrong version | every 20 checkpoints | refused with "Version mismatch" |
| lobby (`--stay`) | at the start: Ann, F1 and F2 sit down and mark ready; the host starts from the lobby | the start comes with every seat ready |
| come back (`--stay`) | after every crash and every clean leave: the friend's hero stays away until the next pause between checkpoints, when the friend rejoins from the same client id and name | the party counts the away heroes (the host's `away=` agrees); the hero taken back has the same id and items, and no less XP or level |
| save and continue (`--stay`) | every `--save-every` checkpoints: the host saves (out of a fight) and quits, the friends go back to the menu and quit, a new host continues the save from the lobby and every friend rejoins and gets ready | the old host's recording replays; each friend takes back the hero the save held; the checkpoints go on with the new host |

At every checkpoint every friend must agree with the host on rooms, mode, game over, map
version, view hash and party, and the party must have one hero per peer (and, with `--stay`, one
per friend whose hero is away). Without `--stay` the host keeps no seats (`--away-minutes=0`), as
before 0.10.0. At the end of every
delve the host's recording (`host-K.replay`) must replay to its live state hash. At the end no
log may hold a script error or crash, every process must exit 0, and the host's static memory
must level off: after a warm-up (the first fifth of the checkpoints), the mean of the last fifth
may be at most 10 % + 4 MB above the second fifth's (judged on runs of 10 minutes or more; the
leak below fails it within 5 minutes); the slope after the warm-up is printed too.
With `--perf-log=FILE` the host also writes `PerfCounters`' CSV, a row a second; the log must
have a row for every second of the soak, and the summary prints its memory slope per hour after
the warm-up (static memory and RSS; flat is under 1 MB/h). `memory.csv` in the output folder has one row per checkpoint (host and Ann: static memory, RSS,
object, node, orphan and resource counts); the script prints every 5 % of it.

The first hour-long run found a leak this way: the narration log and a friend's copy of the log
grew without end (+1.3 MB and ~150 objects a checkpoint), which an hour of real play would have
felt. Both are capped now (`NarrationLog.MAX_PARAGRAPHS`, `balance.max_log` on clients too) and
`tests/test_ready.gd` checks the caps.

The hour after the fix (2026-12-25, a 4-core Linux container, other jobs running beside it):
3602 s, 399 checkpoints, 97 delves (75 wipes), 97 replays reproduced, 143 joins (124 mid-fight),
58 clean leaves, 81 crashes, 20 wrong versions refused, every checkpoint in agreement, no script
error or crash in 164 logs. Host static memory 47.6 MB at the start, ~60 MB from the second
minute on (58-64 MB with the size of each delve), 60.6 MB in the second fifth and 60.7 MB in the
last (slope after warm-up +0.000 MB per checkpoint); RSS 144-162 MB; objects ~3700, nodes 438,
orphan nodes 0. Processes that quit on their own print Godot's "ObjectDB instances leaked at
exit" warning (the bot's pending timers at `quit()`); the 0.4.0 build prints it too, and it is
not a leak while running.

### Running on a bad network yourself

- **Linux:** `scripts/net-soak.sh` (needs root or passwordless `sudo`; `iproute2` for
  `tc`). It touches only the game port's packets on `lo` and removes its rules on exit.
  Without the `sch_netem` kernel module (some containers) it falls back to 2 % loss through
  `iptables -m statistic`, and says so. Change the conditions with
  `NETEM="delay 150ms 40ms distribution normal loss 5%" scripts/net-soak.sh`.
  On Ubuntu, `sudo modprobe sch_netem`; if that fails,
  `sudo apt-get install linux-modules-extra-$(uname -r)` first.
- **Windows:** [Clumsy][clumsy] (works on localhost). Filter
  `udp and (udp.DstPort == 24565 or udp.SrcPort == 24565)`, tick Lag (80 ms) and Drop (2 %),
  Start, then host and join on the same PC or across the LAN.
- **macOS:** Network Link Conditioner ("Additional Tools for Xcode"), a custom profile of
  80 ms delay and 2 % loss each way; it is system-wide, so turn it off afterwards. It may
  not shape `127.0.0.1`: play between two machines. `dnctl`/`pfctl` (dummynet) can be
  scripted instead.

Godot's ENet has no built-in emulator, so these OS tools are the way in.

### GUT or gdUnit4 for `run-tests.sh`?

The current harness is one scene (`game/tests/test_main.gd`): ~40 test functions,
`check(cond, what)`, exit code 0/1, and the script fails on any `SCRIPT ERROR`. It has no
dependencies, runs in ~5 s, and every test is synchronous and seeded, so it is
deterministic. What it lacks: running one test, per-test isolation (tests share the
`GameState` autoload and reset it with `new_game`), JUnit reports for CI annotations,
doubles/mocks, and async tests.

| | [GUT][gut] 9.x (Godot 4) | [gdUnit4][gdunit4] 6.x |
|---|---|---|
| Godot 4.6 | yes | yes (6.2 covers 4.5-4.7) |
| headless CLI | `godot --headless -s addons/gut/gut_cmdln.gd -gdir=res://tests -gexit`, exit 0/1 | `addons/gdUnit4/runtest.sh -a res://tests`, plus an official GitHub Action |
| CI report | `-gjunit_xml_file` | JUnit XML and HTML; the Action annotates PRs |
| scenes and input | basic | scene runner: simulated keys/mouse, waits for signals |
| mocks | doubles, stubs, spies | mocks, spies, argument matchers |
| version churn | slow, one major line for Godot 4 | a major line per few Godot minors; pin it |

**Recommendation: keep the custom harness for now; when it needs test selection, JUnit
reports or in-process async/scene tests, move to gdUnit4.** Reasons: its maintained
GitHub Action and JUnit output give per-test results in PRs for free; its scene runner and
`await` support fit what our bots do (real input, waiting for the game to settle), which
GUT covers less well. The cost is low and mechanical (each `_test_x()` becomes a
`test_x()` in a `GdUnitTestSuite`, `check()` becomes `assert_bool(cond).override_failure_message(what).is_true()`
or a one-line shim; about a day), plus vendoring a pinned copy under `game/addons/` and
enabling the plugin. Determinism is unaffected: tests stay seeded and run in order. GUT is
the right pick instead if keeping third-party code small matters more than PR reports.
The multi-process tests (`net-*.sh`) stay shell scripts either way: no unit-test framework
starts several game processes.

[ue-test]: https://dev.epicgames.com/documentation/unreal-engine/testing-and-debugging-networked-games-in-unreal-engine
[ue-emu]: https://dev.epicgames.com/documentation/unreal-engine/using-network-emulation-in-unreal-engine
[ue-exploits]: https://www.unrealengine.com/en-US/blog/finding-network-based-exploits
[ndreams]: https://aws.amazon.com/blogs/gametech/launching-ghostbusters-rise-of-the-ghost-lord-how-ndreams-scale-tested-with-aws-fargate
[bots]: https://www.gamedeveloper.com/programming/testing-games-with-ai-bots
[gaffer]: https://gafferongames.com/post/deterministic_lockstep/
[riot]: https://www.riotgames.com/en/news/determinism-league-legends-fixing-divergences
[factorio]: https://wiki.factorio.com/Desynchronization
[unity-sim]: https://docs.unity3d.com/Packages/com.unity.multiplayer.tools@2.2/manual/network-simulator.html
[unity-cond]: https://mp-docs.dl.it.unity3d.com/netcode/2.3.2/tutorials/testing/testing_with_artificial_conditions/
[netem]: https://man7.org/linux/man-pages/man8/tc-netem.8.html
[clumsy]: https://github.com/jagt/clumsy
[nlc]: https://nshipster.com/network-link-conditioner/
[gut]: https://gut.readthedocs.io/en/latest/Command-Line.html
[gdunit4]: https://github.com/MikeSchulze/gdUnit4
