# Debug tools

Available in **debug builds only**: running from the editor, `"$GODOT" --path game`, or a
`--export-debug` build. Release exports don't include them, and the rules ignore debug commands
unless `GameState.debug_enabled` is on.

## Dev mode: see every feature without playing

The dev mode is for looking at the game, not playing it: jump to any world, level or kind of
room, put any creature, item, lock or trap next to you, make a hero any class and level, fire
the game master's events, and play every effect and sound in a gallery. Debug builds only (from
the editor or `.tools/godot --path game`); in a release build `--dev` prints `dev mode needs a
debug build` and the title starts as usual.

**Start it:**

```bash
.tools/godot --path game -- --dev                                  # a random world and seed, level 1
.tools/godot --path game -- --dev --dev-level=3 --world=saltmill --seed=42
```

You get a local game with one hero of each class (Fighter, Rogue, Cleric, Wizard) at the level
asked for, standing in the entrance hall with the **dev arena** (the room next to it, opened and
emptied) beside them, and the dev panel open on the left. In any other debug game, **F10** opens
it. The badge at the top of the screen says what is switched on (`DEV · GOD · FREE MOVES ·
AUTOPLAY x4 · F10 panel`).

**Driving it:** mouse, keyboard or pad. The arrows or the d-pad move the focus; in a number
field left and right change it (Shift: by ten), up and down leave it; Enter / A presses; **Page
Up / Page Down** or the pad's **shoulder buttons** change tabs; **Esc / B** or **F10** closes the
panel. While the panel is open the map's centre moves right of it, so the party stays in view.

**A 15-minute tour:** start with `--dev --dev-level=3`; Spawn tab: three goblins, awake, and watch
the fight; Heroes tab: god mode on, then remake the Rogue as a Wizard; Jump tab: find a `library`,
then go to level 4; Map tab: room labels and fog off, reveal 3 rooms; Story tab: next portent,
reveal a secret; Gallery: Effects > "Play them all", then Sounds and Art (what is still a
stand-in); Bots: autoplay x4 and close the panel to watch; Record: save the replay of it all.

### The tabs

Every button that changes the game sends one `{type: "debug", op: ...}` intent through
`GameState.handle_intent()` (DebugOps, `scripts/core/debug_ops.gd`), so it is recorded: a replay
of a dev session reproduces it, and a bug found here comes with its replay (Record > Save replay,
or F12). The ops in brackets.

| Tab | What it does | Picture (`--dev-shots`) |
|---|---|---|
| **Jump** | a new delve for the same party (classes, levels, god mode kept) in any of the five worlds (the four settings and the classic dungeon) on a seed (0: one from this game) [`new_delve`]; go to level N of the deep, built from the seed like the stairs [`goto_level`]; go to any world's biome (0.12.0; the world picked above, its biomes in level order): this delve's first level of it when the delve is in that world and reaches it, else a new delve for the party in that world on the first seed up from this one that reaches it, then the level [`jump_biome {world, biome}`]; the info line names the level's biome; find a room kind (or `stairs`, `secret`, or `lair` on a run's last level, 0.10.0: go to the last level, then find the lair to see the dread creature and the end screen): doors open breadth-first, nearest rooms first, until one appears, then the party goes there [`find_room`]; the dev arena [`arena`] | `dev-jump.png` |
| **Spawn** | any creature, 1-6, awake (a fight starts) or asleep [`spawn`]; heal the party (F3) [`heal`], end the fight (F4) [`clear`]; **Items** (0.11.0): every catalogue item with its icon, filtered by rarity and category (T1's whole catalogue, the worlds' own items included), so many of it into a hero's pack or onto your room's floor [`spawn_item`], and gold for a hero, or taken away (never below 0) [`gold`]; a flavour item on the floor of your room [`item`]; on one of your room's doors (hidden ones listed too): a lock, a hidden secret door, plain again, or any of the five traps (found) [`door`]; stairs in your room [`stairs`]; every door look at once (`/doors`) [`doors`] | `dev-spawn.png`, `dev-items-tab.png`, `dev-items.png` (the item list open) |
| **Heroes** | pick a hero; remake it as another class, species or background at the same level, or with another Fighting Style or Divine Order [`rebuild` with `style` / `order`]; wield any melee weapon of `heroes.json` to try each Weapon Mastery (Cleave, Push, Sap, Topple...) [`weapon`]; level 1-5 through the level-up code, up or down [`set_level`]; HP (0: down and dying) [`set_hp`], XP (out of a fight the levels it reaches follow) [`set_xp`]; Down [`down`], Kill [`kill`], Revive (also after a wipe) [`revive`]; Refill spells: slots full, Arcane Recovery unused, the level's long rest and a new choice of prepared spells free again [`spells`]; give or take Heroic Inspiration (armed at once) [`inspire`]; give or take an item [`give`, `take`]; god mode: heroes take no damage [`god`]; free actions and moves: a turn keeps its moves, action and bonus action and doesn't end by itself [`free`]; any condition on or off, on the picked hero or the nearest awake creature (permanent from the panel; the op also takes `until`, `rounds`, `save`, `dc`) [`condition`] | `dev-heroes.png` |
| **Map** | open every door within N rooms of yours [`reveal`]; teleport a hero or the whole party to any room [`teleport`]; view only: fog off (no darkness), room ids and kinds drawn on the map | `dev-map.png`, `dev-map-labels.png` |
| **Story** | send the game master a sample event (room revealed, player words, check result, fight over, short rest, level up) [`gm_event`]; its reply goes through `apply_gm_response()` and is recorded like any reply; advance the threat clock to the next portent [`threat_next`]; reveal one of the world's secrets [`reveal_secret`] and add a person, promise or place to the world memory [`remember`] (both as a GM reply inside the debug intent, so the reply isn't recorded twice); switch the game master provider (this machine only, not a game input) | `dev-story.png` |
| **Gallery** | view only, never touches the rules. *Effects*: a sample of every event type in [EVENTS.md](EVENTS.md) played on a stage next to your hero through the map's Presenter, with its dice and sound (a natural 20, a natural 1, Advantage and Disadvantage dice, Sneak Attack, Halfling Luck, Fire Bolt, Sacred Flame's column of light, the level-up flourish, every door kind and trap, the threat clock, conditions coming and going, a resisted and a doubled blow...), or all of them one after another. *Sounds*: every sound name `AudioDirector` can ask for (with each creature's, trap's, weapon's and spell's own names, the level stings, music and ambience per world), with Play, its variants and their status from the sound manifest (`audio/STANDINS.json`, read by `SoundManifest`): **owner** (your own file, or a file whose bytes no longer match the manifest), **standin** (an open-licence file from `scripts/fetch-standins.py`, with its source, author and licence), **generated** (what `make-placeholders.py` writes), **mixed** (variants of more than one kind), **missing** (silence; most are optional variants with a fallback). *Art*: every tile, token, creature and item picture with its file name and status (**standin** if listed in `art/STANDINS.json`, **generated** if byte for byte what `make-placeholders.py` writes, from `data/dev/generated.json`, else **owner**). *Palette*: the six hero colours in the set Settings > Display > Colours picked, `Palette`'s states and the other feedback and UI colours, each beside how it looks with protanopia, deuteranopia and tritanopia. *2.5D* (0.13.0): every 2.5D art name (docs/ASSETS.md "The 2.5D art"): the faces of every biome, the fallbacks a missing file gets, the standing dolls beside their top-down ones, every standing creature or square card, the normal maps, each with its file and status. *Screens*: title, Play, Host, Join, the hero creator, Settings, Credits, the character sheet, the Esc menu and its leave confirm, opened over the game (F10 comes back) | `dev-gallery-effects.png`, `dev-gallery-sounds.png`, `dev-gallery-art.png`, `dev-gallery-palette.png`, `dev-gallery-2.5d.png`, `dev-gallery-screens.png`, `fx-NN-<effect>.png` |
| **Bots** | autoplay: the smoke bot plays this game through real key presses (each one a recorded input) at x1-x8 (the animation runs that much faster too); it waits while the panel or a menu has the focus, so close the panel to watch; it stops when the party falls. The balance bot: N seeds (1-25) for parties of 2, 3, 4 or all, in a second Godot process in the background; its table shows below when done | `dev-bots.png` |
| **Record** | the state hash and view hash, the last 20 inputs (debug ops named), Save replay; and the older tools: the performance overlay's next step (F1), **Copy numbers** (every number of the performance overlay as text, on the clipboard), slow motion (F7), reload data, art and sound (F8) | `dev-record.png` |

A secret door or stairs made in the dev mode (Spawn) can't be rebuilt from the seed, so a save
made after one won't load; everything else (jumps, rooms found, levels, locks, traps, god mode)
keeps saves loadable.

### Pictures of both views: `scripts/view-shots.sh` (0.13.0)

```bash
scripts/view-shots.sh build/viewshots [--view=top_down|2.5d] [--ui-only|--dev-only] [--before=DIR]
```

takes `--ui-shots` and `--dev-shots` (the command below) once per view, with `--view=` and
Godot's `--fixed-fps 60` at 1280x720 (xvfb-run when there is no `$DISPLAY`), each run from an
empty user:// of its own, into `build/viewshots/<view>/{ui,dev}/` with a log beside each. The
runs print `UISHOTS view=…` / `DEVSHOTS view=…` first; a build without the 2.5D board skips the
2.5D runs. `--before=DIR` (a folder with `ui/` and `dev/`, or `top_down/ui` and `top_down/dev`, from
the same command on the code before) compares the top-down pictures with
`scripts/compare-shots.py` and the noise files in `scripts/shots-noise/`: 0.13.0 must not
change them (the Settings screen's Display section, which gained the View row, aside).

### Pictures of all of it: `--dev-shots`

```bash
xvfb-run -a .tools/godot --path game --resolution 1280x720 -- --dev --seed=42 --world=hollow_hill --dev-level=3 --dev-shots=$PWD/build/devshots [--ui-scale=1.5]
```

starts the sandbox, then saves a picture of every tab (`dev-<tab>.png`), every gallery page
(`dev-gallery-<page>.png`), the room labels with fog off (`dev-map-labels.png`) and every gallery
effect caught on the map (`fx-01-a-new-game.png` ... `fx-81-the-threat-clock-a-portent.png`), the Spawn tab's items (`dev-items-tab.png`, `dev-items.png`), prints
`DEVSHOT <path>` for each and `DEVSHOTS count=N`, and quits (131 pictures in 0.11.0, about a minute).
0.12.0 adds the gallery's Biomes page (`dev-gallery-biomes.png`: each biome's palette, tiles and
dressing) and `biome-<world>-<id>.png` for every biome (`classic` for the classic dungeon's five,
then each world's own three; seed 42, three rooms opened), with `biome-classic-overgrown-ladder.png`
and `biome-classic-crypt-ladder.png` (dark creatures and items on the lit floor: the rims).

`--dev-probe` prints `DEV=on tabs=Jump,Spawn,Heroes,Map,Story,Gallery,Bots,Record ops=34` in a
debug build and `DEV=off` in a release build, and quits (CI checks the release build).

`scripts/list-generated.py` rewrites `game/data/dev/generated.json` (the SHA-256 of every picture
`make-placeholders.py` writes; sounds are in the sound manifest, `game/audio/STANDINS.json`, which
`make-placeholders.py` refreshes itself) after the placeholder script changes; `--check` says
whether it is in step.

## Keys

| Key | What |
|---|---|
| F1 | The performance overlay (`scripts/debug/perf_overlay.gd`), in three steps: off, **compact** (FPS, frame ms and memory MB in a corner of the map, moving to the first spot no HUD block covers) and **full** (version, seed, rooms, doors, monsters, mode, inputs and data errors on top; a graph of the last 600 frame times with 16.7 ms and 33.3 ms lines and this frame's process and physics time; then Frame, Memory, Scene, Network (hosting or joined), Game master and Game costs; "n/a" for anything not measured in this build). Numbers from `PerfCounters`, four times a second. The compact step is also Settings > Display > Show FPS, in every build; release builds have no F1 and no full step. The state hash is in the dev panel's Record tab |
| F2 | Spawn an awake monster in your room (cycles through the monster list) |
| F3 | Heal the whole party (also revives the dead) |
| F4 | Remove every awake monster, ending the fight |
| F7 | Slow motion (x0.25) for animations, to tune timing |
| F8 | Reload `game/data/`, the key bindings, art and sound without restarting ([ASSETS.md](ASSETS.md)) |
| F10 | The dev panel (above; the `debug_dev_panel` action) |
| G | Cast a spell: the aim with the acting hero's spells (G again: the next spell; the move keys or Tab: the next target; F, Enter or Space: cast; Esc: put it away). A stand-in for T4's spell bar, so it is a debug key (the pad is full) |
| F12 | Save a replay (works in every build; see [SAVES.md](SAVES.md)) |

The debug keys are actions in `game/data/input/bindings.json` marked `"debug": true`. The
rebinding screen does not list them, and a debug key gives way to a game action bound to the
same input: if you bind End turn to F2, F2 ends the turn and spawns nothing
(`InputBindings.player_action_for()`).

## Commands

Type these in the GM text box (Enter):

| Command | What |
|---|---|
| `/spawn <monster> [count]` | e.g. `/spawn skeleton 3`, in your room (keys: `data/srd/monsters.json`) |
| `/heal`, `/clear` | as F3, F4 |
| `/doors` | dresses the doors of your room in every look (locked, a found trap, a found secret door) and puts stairs in it if the level has none: for screenshots (`--ui-shots` takes a `doors` picture). A save made after it won't load (the map no longer rebuilds) |
| `/slowmo`, `/reload` | as F7, F8 |
| `/hash` | print the state hash (compare two runs; host or local game only) and the view hash (the same on every peer of one online game) |
| `/help` | list commands |

## Launch flags

Put these after `--`, e.g. `"$GODOT" --path game -- --play --seed=42 --heroes=2 --overlay`.

| Flag | What |
|---|---|
| `--dev [--dev-level=N] [--world=ID] [--seed=N]` | the dev mode's sandbox (above): the four classes at level N (1-5) in the dev arena, the dev panel open |
| `--dev-shots=DIR [--ui-scale=S]` | in a window: the sandbox, then a picture of every dev tab, gallery page and effect, then quit (above) |
| `--dev-probe` | print `DEV=on tabs=...` (debug build) or `DEV=off` (release build) and quit |
| `--view=top_down\|2.5d` | 0.13.0: the board for this run only, whatever Settings > Display > View says (never written to `settings.cfg`): for `--ui-shots`, `--dev-shots`, `--smoke`, the bots and `--play`. A build without the 2.5D board prints `VIEW 2.5d is not in this build: top_down` and goes on top-down, except a picture run (`--ui-shots`, `--dev-shots`), which prints `VIEWSHOTS skipped view=2.5d` and quits 0. Both views' pictures: `scripts/view-shots.sh OUT [--before=DIR]` (below). `--board3d=res://…` (debug builds) takes the 2.5D board from another script, e.g. the bench's STUB `res://tests/stub_board_3d_t6.gd`, to try a run before the 2.5D board is merged |
| `--play` | skip the menu: start a local game at once |
| `--seed=N`, `--heroes=N` | with `--play` |
| `--class=ID`, `--species=ID`, `--background=ID` | pick the menu's hero (ids from `data/rules/heroes.json`; unknown ones fall back), e.g. `--play --class=rogue`; also with `--host` / `--join` |
| `--build=JSON` | add a hand-picked build to that hero (the parts in [DATA.md](DATA.md#character-creation-by-hand), clamped like a friend's hello), e.g. `--build='{"method":"pointbuy","scores":{"str":15,"dex":15,"con":15,"int":8,"wis":8,"cha":8},"equipment":"b"}'`; `scripts/net-test.sh` joins a friend this way |
| `--looks=JSON` | the hero's looks (0.9.0; [DATA.md](DATA.md#looks)), e.g. `--looks='{"skin":"orc_moss","hair":"ember","hair_style":"braid","beard":"short","mark":"woad","cloak":"teal","height":"tall"}'`; looks with an unknown id are dropped (the hero's defaults); `net-scenarios.sh looks` joins a friend this way |
| `--world=ID` | pick the menu's world: a setting id from `data/settings/` (`hollow_hill`, `merehall`, `saltmill`, `spindlefell`), `random` or `classic`; e.g. `--play --seed=42 --world=saltmill`; also with `--host` and `--smoke` (which otherwise uses Random) |
| `--difficulty=ID` | 0.10.0: the next delve's difficulty (`story`, `standard`, `grim`, or `custom:encounter_share=0.8,mercy=2`; [DATA.md](DATA.md#difficulty)); e.g. `--play --difficulty=story`; also with `--host`. The lobby sets the same (`main.difficulty_pick`) |
| `--overlay` | start with the F1 performance overlay at its full step (handy for performance screenshots) |
| `--perf-log=FILE` | every build: write `PerfCounters`' numbers to FILE as CSV, a header and then one row a second until the game quits (each row flushed, so a killed process keeps its rows). A relative FILE is relative to `game/` (Godot's `--path`), so give an absolute one. The columns (`PerfCounters.CSV_COLUMNS`) are the overlay's numbers flattened: `time_s` (seconds since start), the frame (`fps`, `frame_ms`, `frame_avg_ms`, `frame_p95_ms`, `frame_p99_ms`, `worst_10s_ms`, `process_ms`, `physics_ms`), memory (`mem_static_mb`, `mem_static_peak_mb`: -1 in release builds; `rss_mb`, `rss_source`; `video_mb`, `texture_mb`, `buffer_mb`), the scene (`objects`, `resources`, `nodes`, `orphan_nodes`, `draw_calls`, `render_objects`, `primitives`, `physics_active`), the network (`net_role`, `net_peers`, bytes in and out per second and in total, the worst peer's `net_rtt_ms_max` and `net_loss_pct_max`, snapshot sizes, intents per second), the game master (`gm_provider`, `gm_last_ms`, `gm_avg_ms`, `gm_pending`, `gm_failures`, `gm_fallbacks`) and the game's own costs (`events_queued`, `presenter_queue`, `lighting_ms`, `path_ms`: the worst frame of that second, `hash_ms`). Prints `PERFLOG file=<path>`. `scripts/soak.sh --perf-log=FILE` passes it to the host ([PERFORMANCE.md](PERFORMANCE.md#watching-it-in-play)) |
| `--run-length=short\|standard\|long` | 0.10.0 T1: the next delve's run length (2, 3 or 5 levels, the lair on the last), for this session; Settings' `[game] run_length` otherwise (the lobby sets it: `main.set_run_length()`) |
| `--chat-test[=N]`, `--spectate-kill`, `--spectate-test`, `--spectate-cheat` | debug builds, with `--host` or `--join` and `--bot` (0.10.0 T3, `scripts/debug/table_bot.gd`, `scripts/net-scenarios.sh chat_ping` and `spectate`): `--chat-test` waits for a party of N heroes (3), says 8 lines and makes 5 pings at once and prints `NETCHAT ... heard=Ann:5,Bob:5,Host:5 pings=... refusals=R gm_chat= recorded_chat= logged_chat=` (and the host `NETCHATHOST` with its rate limit's counts) whenever a count changes; `--spectate-kill` (host) turns on the dev op `god` at once (its heroes stand all scenario) and kills the first friend's hero with the dev op `kill` once it is in (`NETKILL ... standing=N god=true`) and prints `NETSPECTATE role=host refused=N down_passed=M`; `--spectate-test` (friend) waits for its hero to die and prints `NETSPECTATE role=friend ... spectating= watching= focus= intents_out_after= snapshots_after= cheats= pinged=`; `--spectate-cheat` also forces 60 rules intents for the dead hero through the RPC, which the host must refuse |
| `--ui-shots=DIR [--ui-scale=S] [--ui-font=atkinson\|opensans]` | debug builds, in a window: open every screen in turn (title, play, host, join, the hero creator's Abilities and Skills steps and the hero card after it, settings' Game master, Display and Network sections, credits top and bottom, a 3-hero game with its first hint, a hovered path and its tooltip, the character sheet top and bottom, a fight, a hovered creature, a hovered path past the moves left, a set-piece fight of 12 (`turnbar`, `odds-melee`, `odds-ranged`, `dice-sum`, `bloodied`, `damage-numbers`, `confirm`: `scripts/debug/fight_shots.gd`), conditions on a hero and a creature (`conditions-live`: turn-bar icons and a tooltip; `sheet-conditions`), the Esc menu and its leave confirm, the title after leaving, a hosted game on `--port` or 24860 and its leave confirm; and for controls and colour: Settings > Display > Colours, Settings > Controls, the rebinding screen, listening for a key, a conflict, the screen with Xbox pictures, the game as a PlayStation pad shows it, and the game in the deuteranopia colour set; and seeing spells and tricks, 0.8.0 T4 (`scripts/debug/spell_shots.gd`): `spellbar` (with a slot's tooltip), `radial` (the pad's spell wheel), `aoe-cone`, `aoe-allies` (a Fireball over friends, after the first press), `aoe-line`, `cast-creature` (Magic Missile's picks), `cover` (a shot past a goblin), `conditions` (status icons everywhere, conditions applied by the real engine), `examine`, `examine-hero`, `sheet-spells` (the character sheet's Spells card) and `long-rest` (a party of four with a Wizard resting at the landing); all from a level 5 Wizard's real spells (`SpellShots.make_caster`); `--ui-shots-only=spells` takes only these); and the foes' intents, 0.9.0 T3 (`scripts/debug/intent_shots.gd`): `intents` (the intent icons over the foes and their target's badge, with a short tooltip) and `tooltip-keyword` (the long tooltip over a Prone, Bloodied foe: its keywords and their rules); `--ui-shots-only=intents` takes only these); and talking, 0.10.0 T4 (`scripts/debug/parley_shots.gd`): `parley-tooltip` (the short tooltip over a goblin that is Hesitant to fight, with the action bar's Talk button) and `parley-tooltip-long` (what talking does, and Influence's rule); `--ui-shots-only=parley` takes only these); and heroes' looks, 0.9.0 T5 (`scripts/debug/looks_shots.gd`): `creator-looks` (the creator's Looks step with a Goliath), `party-looks` (six heroes of every species with varied looks on the map and in the party rows), `looks-gallery` (each species' doll in two looks, for approving the lists), `sheet-looks` (the sheet's portrait and looks line), and 0.10.0's `creator-ancestry` (the Species step with a Dragonborn's Draconic Ancestry), `looks-swatches` (every skin tone on a doll over the map's floor colour, named as the picker names it) and `looks-swatches-hair` (hair on the fairest and deepest skin, styles with beards, marks on three skins: the looks review, DESIGN_NOTES); `--ui-shots-only=looks` takes only these); and the menus, 0.9.0 T4 (`scripts/debug/menu_shots.gd`): `play-card` and `host-card` (the live hero card and the world cards), `creator-steps-<n>-<step>` (the stepped creator, a picture per step), `settings-sections-<id>` (a picture per section), `sheet-fit` (a level 5 Cleric with two conditions: the sheet with nothing to scroll) and `pause-menu`; `--ui-shots-only=menus` takes only these); and the performance overlay, 0.8.1 T1: `perf-compact` (Show FPS's corner readout), `perf-full` (F1's full step) and `perf-net` (the full step while hosting, with two headless bot friends the shot starts on the hosting port and stops after; if they aren't in within 30 s the network numbers are made up and `PERFNET friends=… faked=net` says so); and the HUD at the edges, 0.9.0 T2 (`scripts/debug/hud_shots.gd`): `hud-explore` (a 3-hero game's first room: where you are, the party frames, the action bar, the story page and the first hint as a callout over its button), `hud-combat` (the fight of twelve on the Fighter's turn: the turn bar's 40 px chips with letters and HP bars, the banner, the pips), `actionbar` (a level 5 Wizard's turn: spells as slots of the bar and a dimmed button's tooltip saying why not now), `actionbar-pad` (the same bar as an Xbox pad shows it, RB having walked the focus to the potion) and `story-folded` (the story page folded to its tab with the new-words dot), 0.12.0 T2's `biome-stairs` (down the stairs to level 2: the story page's "Level 2 · <biome>" heading, the narration naming the change of biome, the biome in where you are), and 0.11.0 T2's `throw-aim` (the Fighter aiming a flask of Alchemist's Fire with the bar's Use or throw, M: the cast mode's DC and odds on the foe) and `throw-spread` (M again: caltrops aimed at a square); `--ui-shots-only=hud` takes only these); and the performance overlay, 0.8.1 T1: `perf-compact` (Show FPS's corner readout), `perf-full` (F1's full step) and `perf-net` (the full step while hosting, with two headless bot friends the shot starts on the hosting port and stops after; if they aren't in within 30 s the network numbers are made up and `PERFNET friends=… faked=net` says so), and the delve's end, 0.10.0 T1 (`scripts/debug/run_shots.gd`): `omens` (the threat clock four steps in under the banner), `end-win` and `end-wipe` (whole Short runs the bot plays, the end screen with their real numbers); `--ui-shots-only=run` takes only these; and the lobby, 0.10.0 T2 (`scripts/debug/lobby_shots.gd`): `host-continue` (Host for friends > Continue with friends with two saved delves), `lobby` (the host's table on `--port` or 24861 with two headless bot friends, one ready and one not), `lobby-friend` (the same table as the ready friend sees it) and `lobby-resume` (the table for a saved delve: the host's heroes, a dim card for each awaited friend); `--ui-shots-only=lobby` takes only these; and gold and the peddler, 0.11.0 T3 (`scripts/debug/shop_shots.gd`): `peddler` (level 3's landing with the peddler's figure and the purses on the party frames), `shop` (the world's peddler, the wares with Buy, the pack with Sell, a ware's card), `inventory` (a pack after shopping, a weapon's card with Equip, Give, Drop), `item-card` (a potion's card, its dimmed Use and the reason under the buttons) and `sheet-purse` (the sheet's Carried card with the purse); `--ui-shots-only=shop` takes only these; and table talk, 0.10.0 T3 (`scripts/debug/chat_shots.gd`): `chat` (the story page's Chat tab with four players' lines and a refusal, the box switched to the table), `pings` (a ping of each kind, one off the map as an edge arrow, and the ping mode open on a door) and `spectate` (a dead hero's player watching another's turn); `--ui-shots-only=chat` takes only these; and loot, 0.11.0 T4 (`scripts/debug/loot_shots.gd`): `starting-items` (the creator's Done step in Spindlefell after a Reroll: the hero card's "Rolled for you" line, the step's section and its Reroll button), `starting-log` (a new delve: the log says what was rolled for each hero) and `loot-new` (a room's loot on the floor, the tooltip over one, the log after a hero picks up the coins); `--ui-shots-only=loot` takes only these, save `DIR/<screen>.png` for each, then quit. `--ui-font` takes them in that UI font (0.9.0 T1; default: the one in settings). Nothing is saved to settings. Pick the window with Godot's `--resolution`, e.g. `xvfb-run -a "$GODOT" --path game --resolution 1920x1080 -- --ui-shots=$PWD/build/shots --ui-scale=1.5` |
| `--smoke [--steps=N] [--shot=file.png] [--record=file.replay]` | a bot plays through real key events: walks, fights, drinks (Q), catches a Second Wind (C) and shoots through the targeting mode (F, F); the first time it aims it also saves `<shot>-targeting.png` and prints the banner (`SMOKE targeting_shot=...`), and the summary counts `potions_used`, `shots` and `second_winds`. With `--mouse` it walks to doors and strikes foes by clicking (real mouse events; `scripts/smoke.sh <shot> <steps> --mouse`) and prints `SMOKE mouse_walks=… mouse_steps=… mouse_attacks=… last_stop=…` |
| `--replay=file [--watch]` | verify or watch a replay |
| `--host [--seed=N] [--heroes=N] [--name=X] [--port=N]` | host an online game at once (`--heroes` = hot-seat heroes on the host) |
| `--join=ADDRESS [--name=X] [--port=N]` | join one; ADDRESS as in the join box (`1.2.3.4`, `host:port`, `[IPv6]:port`, a name); `--port` is the default when ADDRESS has none |
| `--bot[=steps]` | with `--host`/`--join`: the smoke bot plays this machine's heroes (default 300 steps), waits until the game is quiet for 2 s, then prints `NETBOT round=N peer=… authority=… in_game=… rooms=… mode=… game_over=… controls_own=… delves=… away_turns=<away heroes' turns the host passed or played, 0.10.0> view=<view hash> heroes=Species-Class\|… party=[name/owner\|…]` |
| `--wait-friends=N` | host bot: wait (up to 30 s) for N friends before playing |
| `--restart` | bot: a second round; the host starts a new delve as R does after a party wipe, friends follow it |
| `--hold=S` | host bot: stay S seconds (default 3) after the last NETBOT, then leave and quit |
| `--shot=file.png` | bot, in a window: save `file-<round>.png` at each NETBOT |
| `--fake-version=X` | debug builds: report version X in the hello, to test the version check |
| `--replay=file --spam-check` | debug builds: replay a host recording and prove every intent a `--spam` bot sent that the rules must refuse left the state hash unchanged; prints `SPAMCHECK error=… spam=… allowed=… violations=… matches=… hash=… first=…`, exit 0 only with no violations |

Scenario flags for the bots (debug builds only; `scripts/net-scenarios.sh`, [TESTING.md](TESTING.md)):

| Flag | What |
|---|---|
| `--rounds=N` | bot: play N rounds, a NETBOT line each (with `--restart` each round after the first is a new delve; `--restart` alone means 2) |
| `--gate=PATH` | host bot: before round r ≥ 2, wait (up to 120 s) for the file `PATH-r`, so the test script decides when the next round starts |
| `--record=PATH` | host bot: save the recording as `PATH-<round>.replay` at each NETBOT and print `NETREPLAY round=… file=… state=<state hash>` |
| `--drop-on-turn` | friend bot: on its first turn in a fight print `NETDROP peer=… actor=… round=… how=…` and hang up; `=crash` kills its own process instead (no goodbye packet, like a crash or a pulled cable) |
| `--await-drop` | host bot: until a friend has left, a friend's turn in a fight spends none of `--bot`'s steps; it waits for the turn to pass (once per turn, at most `Net.PEER_TIMEOUT_MS` + 5 s), so a crashed friend's turn can't use up the steps before the host notices. `NETPEER left` prints `bot_steps_left` |
| `--bot-mouse` | with `--bot`: the bot clicks (through `main.gd`'s own click handling) to walk to the nearest closed door and to strike a foe next to it, so click-to-move crosses the network a step at a time; prints `NETMOUSE round=N clicks=… steps=… last_stop=…` after each NETBOT line. `scripts/net-test.sh` runs Ann this way |
| `--hold-combat-for=N` | host bot: in the first fight, stop acting (printing `NETHOLD`) until N friends are in, so one can join mid-fight |
| `--spam` | friend bot: with every step also send a burst of intents it must not get away with (tagged `_spam`), and once the host-only RPCs |
| `--bad-looks=unknown\|missing\|extra` | friend bot (debug builds): send a hello whose looks name an unknown skin, carry no looks, or add an unknown part, as a cheating client would; the host must refuse it (`net-scenarios.sh looks`) |
| `--bad-ancestry` | friend bot (debug builds, 0.10.0): send a hello whose `ancestry` no species has (pair it with `--species=dragonborn`); the host must refuse it (`net-scenarios.sh looks`) |
| `--lobby` | host (0.10.0): open the table (the lobby) instead of starting at once; with `--bot` the host waits (at most 60 s) for `--wait-friends=N` friends to sit down, then tries to start every 0.2 s: the first try while someone isn't ready prints `NETLOBBY refused=true missing=… ready=R/N`, the start `NETLOBBY start seats=N ready=N/N hash=…` |
| `--resume=SLOT` | host (0.10.0): Continue with friends: the lobby for the save SLOT (implies `--lobby`); at the start the host prints `NETSEAT back owner=… hero=… name=… xp=… level=… hp=… items=… conditions=… away=…` for each hero a friend took back and `NETSEAT away owner=0 …` for each that waits |
| `--ready-after=S` | friend bot (0.10.0): mark ready S seconds after sitting down in the lobby (`NETLOBBY ready peer=…`). Every bot prints `NETLOBBY view peer=… seats=N ready=R/N hash=<the cards' hash> cards=[Host+|Ann-|…]` for each lobby view it sees |
| `--client-id=X` | debug builds (0.10.0): this copy's client id instead of `user://client_id`, as another install would have (16-64 hex digits) |
| `--away-minutes=M` | host (0.10.0): how long a dropped friend's seat is kept (default 10); 0 drops them at once, as before 0.10.0 (`net-scenarios.sh drop`, `soak.sh` without `--stay`). The host bot prints `NETSEAT away owner=… hero=…` when a friend's hero goes away and `NETSEAT back …` when it is taken back; `NETPEER left` prints `away=N` |
| `--away-bot` | host (0.10.0): If a friend drops: my game plays them (the sensible bot), instead of passing their turns |
| `--gift=NAME` | host bot (0.10.0): when NAME's hero joins (once), the dev ops `set_xp` 900, `give` a potion and `spawn` two goblins in the first room (recorded), printed as `NETGIFT hero=…` (`net-scenarios.sh reconnect`) |
| `--save-to=SLOT` | host bot (0.10.0): after the last round and `--hold`, out of a fight (the dev ops `revive` after a wipe, then `clear`), save as F5 does to SLOT with the friends' seats; prints `NETSAVE slot=… error=… mode=… seats=… state=… file=…` and `NETSEAT saved owner=… hero=…` per hero |
| `--soak=DIR [--soak-from=K]` | host or friend bot: the long soak's checkpoints instead of rounds (`SoakBot`, `scripts/debug/soak_bot.gd`; driven by `scripts/soak.sh` through files in DIR: `go-K`, `restart-K`, `check-K`, `NAME.leave`, `stop`, and with `--stay` `save-K`: once every peer has printed checkpoint K, the host saves to the slot the file names, writes `host.saved-K` and quits). Prints `SOAKREADY name=… peer=… k=…` once in the game, then at each checkpoint `SOAK k=… name=… peer=… in_game=… rooms=… mode=… game_over=… map=… inputs=… view=… state=… mem=<static bytes> objects=… nodes=… orphans=… resources=… away=N:names party=[…]`; the host also saves `DIR/host-K.replay` and prints `SOAKREPLAY k=… file=… state=…`. A friend started later passes the first checkpoint it plays in as `--soak-from` |

With `--bot` the host also prints `NETPEER joined peer=… hero=… name=… hp=… mode=… in_initiative=… party=…`
for every hero added and `NETPEER left peer=… heroes_left=… mode=… turn=… turn_owner=… round=… party=… view=…`
for every friend who leaves, after the rules have dealt with it. NETBOT lines carry `state=<state hash>`
on the host (`-` on friends).

A bot that ends up back in the menu (host quit, refused, unreachable) prints
`NETMENU in_game=… menu=… hud=… map=… reason=…` and quits. Just before it quits (a friend after
NETMENU, the host after `--hold`) a bot prints a line per peer it exchanged data with:
`NETBYTES role=host|client me=<own peer id> peer=<id> out=… in=… intents_out=… intents_in=… snapshots=… snapshot_last=… snapshot_avg=…`,
the payload bytes (`var_to_bytes()` sizes of each RPC's argument, `Net.traffic`) of the whole
session; `scripts/net-test.sh` checks that the host's `out` to a friend is that friend's `in`, exactly. Command-line sessions don't save the
menu choices to `settings.cfg`. `scripts/net-test.sh` and `scripts/net-scenarios.sh` use these.

## Rules for debug commands

Commands that change the game (spawn, heal, clear) are **inputs like any other**: they go through
`GameState.handle_intent` as `{type: "debug", op: ...}`. So:
- they're recorded, and replays reproduce them (the replay remembers that debug was allowed);
- they keep every invariant (indexes, initiative, combat start and end);
- only the host's own player (peer 1) can send them, so LAN guests can't cheat in a debug host.

View-only tools (overlay, slow motion, reload) don't touch the rules.

- only with `debug_enabled` (debug builds) and only from peer 1; any other peer, or debug off, is
  refused with the state unchanged (`tests/test_dev.gd` checks every op both ways);
- the four older ops (`spawn`, `heal`, `clear`, `doors`) behave exactly as before and stay refused
  after a party wipe, so older replays reproduce; every newer op also works after a wipe (revive,
  a new delve);
- jumps keep the map rebuildable from the seed, the level and the doors opened (a save after
  them loads with the same state hash);
- the dev switches (`god`, `free`) live in `GameState.dev`, saved and hashed only when one is on;
- a new delve starts a new recording ("new"); the levels and switches carried over are recorded
  debug intents after it, so its replay reproduces too.

Adding an op: a line in `DebugOps.OPS`, a branch in `DebugOps.run()`, sample arguments and a
check in `tests/test_dev.gd` (the test fails while an op has none), a control in
`scripts/debug/dev_panel.gd`, and a row in the table above. A `/word` in `DebugTools.run()` and a
key in `data/input/bindings.json` (`"debug": true`) are optional.
