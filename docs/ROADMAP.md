# Roadmap

Each milestone ends with something playable. Tick items as they land.

**Next: [Plan to 1.0.0-beta](#plan-to-100-beta)** (versions 0.7.0 to 1.0.0-beta: what each brings,
how it is checked, what needs the owner, and the parallel tracks).

## The goal: a good indie game

Emberdeep is "good" when a group of 2-4 friends would choose to play a second evening. Each step
below has checks; a step is done when its checks pass and a bot or human playtest says so. Work
goes in loops: build, test, playtest with bots, review against the checks, refine. Each finished
step is a version tag with a [CHANGELOG](../CHANGELOG.md) entry.

Tone for every step: **cozy, old, mystic, fun, but grim at times** ([DESIGN_NOTES.md](DESIGN_NOTES.md)).

| # | Step | Checks | Status |
|---|---|---|---|
| G1 | Friends can play together | LAN host/join, restart after a wipe, builds for Linux/Windows/macOS, `net-test.sh` and `net-scenarios.sh` pass | done (0.2.0, 0.3.0) |
| G2 | Heroes worth choosing | 4 SRD classes, species, backgrounds; each class plays differently in a bot session | done (0.6.0): the SRD defaults (0.3.0) and character creation by hand (point buy or the array in any order, the background increase, skills, Versatile, Expertise, the Fighter's kit B) in the hero creator; open: hand-picked hot-seat companions, gold to buy gear |
| G3 | A session with a shape | A bot party of 2-4 survives at least 8 rooms on most seeds; fights last 2-6 rounds; there is a way to recover (potions, short rest); a wipe feels earned, not random | checks met by the bot playtest (`scripts/playtest.sh`); encounters scale with party size (the SRD 5.2.1 XP budget per hero, [DATA.md](DATA.md#monsters)): 87 / 89 / 89% of 2 / 3 / 4-hero parties survive 8 rooms (0.4.0: 80 / 97 / 99%), two thirds of fights 2-6 rounds, median 3 rounds (4 for 4 heroes), short rests, early wipes 8 in 300 games ([DESIGN_NOTES.md](DESIGN_NOTES.md#balance-playtests-g3)); open: a human playtest, shorter fights for 4 heroes (G7) | | checks met by the bot playtest (`scripts/playtest.sh`), re-tuned with G7's combat choices (0.5.0): encounters spend the SRD 5.2.1 XP budget per hero ([DATA.md](DATA.md#monsters)); seeds 1-25: 85 / 91 / 92% of 2 / 3 / 4-hero parties survive 8 rooms (0.4.0: 80 / 97 / 99%), median fight 3 rounds (2 for pairs), 67 / 70 / 64% of fights 2-6 rounds, early wipes 9 in 300 games; holdout seeds 101-125: 82 / 96 / 95% ([DESIGN_NOTES.md](DESIGN_NOTES.md#encounters-and-combat-choices-together-re-tuned-after-both-landed)); short rests; open: a human playtest, 4-hero packs run long (12% 7+ rounds: mixed groups or fleeing packs, in code) |
| G4 | A world with a mood | Each delve picks one of the open settings (`game/data/settings/`); offline narration, room kinds and monster names follow it; the GM prompt carries the tone | done (0.4.0): World menu, Random from the seed, saves/replays/snapshots carry it, offline lines, prompt tone ([settings/README.md](settings/README.md)); playtest with a Local LLM and Claude open |
| G5 | Clear first five minutes | A title screen, a settings screen (GM provider, model, local URL, privacy note, volume, UI scale), first-run hints for move/attack/end turn/potion/talk, readable HUD that never overlaps | done (0.4.0): title, settings, Esc menu, hints and HUD in `game/scripts/ui/`; `_test_hud_layout` and `_test_ui_screens` check nothing overlaps at four window sizes and UI scales 0.75 to 2.0. Rebinding: Settings > Controls > Change controls… (0.7.0), with button pictures for keyboard and pads |
| G6 | Game feel | Dice roll animation, narration typed out as it arrives, light radius and remembered tiles, hit/heal feedback, music and ambience per setting | mostly done (0.4.0): dice, typed narration, light and remembered tiles, feedback for hits/misses/crits/heals/doors/turns, reduce motion (Settings > Display) done; per-world music and ambience are looked up by file name (`music/<world>/`, `ambience/<world>/`, from G4) but the tracks themselves, and streaming the GM's tokens, are open |
| G7 | Combat with choices | Ranged attacks with line of sight, opportunity attacks, a class feature per class used in play (Second Wind, Sneak Attack, a cantrip-like attack) | checks met (0.5.0): SRD 5.2.1 ranged attacks (range, Disadvantage beyond normal range or with a foe within 5 ft, line of sight), opportunity attacks both ways with Reactions, Disengage, bonus actions (potions, Second Wind), the Rogue's shortbow with Sneak Attack, Fire Bolt and Sacred Flame, creatures' ranged attacks; a targeting mode (F); the bot playtest uses them (shots 3.5, cantrips 8.1, Second Winds 0.5 a game after the re-tune) and encounters were re-tuned with them (G3: 85 / 91 / 92 % survive 8 rooms, median fight 3 rounds, one-round fights 25 %, was 31-35 %) ([DATA.md](DATA.md#combat-choices), [DESIGN_NOTES.md](DESIGN_NOTES.md#combat-choices-g7)); cover: done in 0.8.0 (Half and Three-Quarters Cover); open: a human playtest |
| G8 | A GM that remembers | Rolling "story so far", sleeping creatures and secrets in the GM's view, GM eval fixtures | done (0.5.0): story so far, who sleeps, creature wants, secrets with `reveal_secret` (0.4.0); a bounded world memory (people, promises, places, revealed secrets, the fallen; the GM's `remember` action), the threat clock with portents, and the GM eval harness (`scripts/gm-eval.sh`, 17 fixtures, offline in CI) ([AI_GAME_MASTER.md](AI_GAME_MASTER.md#world-memory)); open: scoring a Local LLM and Claude on the pack (needs a server or a key) |
| G9 | Ready to hand out | Tested on two real machines, version tag builds a Release, credits screen with attributions, no crash in a 1-hour bot soak | partly (0.5.0): Credits screen from the title and the Esc menu (SRD 5.2.1, fonts, worlds' sources, GM guides, Godot's notice and components, read from data and the engine; a test keeps it in step with LEGAL.md, CREDITS.md and the README); `scripts/soak.sh` hour-long bot soak passed on 2026-12-25 (3602 s, 399 checkpoints, 97 delves, 143 joins, 58 leaves, 81 crashes, 97 replays reproduced, no desync or script error, host memory flat at ~60 MB; its first run found a log leak, now fixed; CI runs 1 min on every push, N min by hand); the tag path dry-run locally (packages, `SHA256SUMS`, licenses file, tag = `config/version` check; the GitHub Release itself not yet seen); **open: the two-machine test**, for the owner and a friend with [PLAYTEST_CHECKLIST.md](PLAYTEST_CHECKLIST.md) |

## Plan to 1.0.0-beta

**The plan in one line per version** (for the owner):

- **0.7.0, The workbench** (released): a dev mode to jump anywhere and see every feature, effect
  and sound in minutes, plus a fight you can read at a glance (turn order bar, hit chances, bigger
  map), rebindable controls with pad pictures, and the first real stand-in sounds.
- **0.8.0, Spells and tricks** (released): the SRD 5.2.1 depth: saving
  throws, conditions with status icons, spell slots and a curated spell list for the Cleric and
  the Wizard with area previews, creatures with their own tricks, cover, Help, Weapon Mastery,
  long rests and Heroic Inspiration.
- **0.8.1, The gauges** (released): a dev performance overlay: FPS and a frame-time graph, memory (RAM),
  draw calls and nodes, network bytes, ping and snapshot sizes, the game master's response time;
  a "Show FPS" setting and a CSV log.
- **0.9.0, A clear table** (released): the UI redesign: the map fills the screen, party portraits
  bottom-left, an action bar with icons and keys, the story on a page that folds away, bigger
  numbers and fewer words, foes showing what they'll do, keyword tooltips, a more readable font,
  menus in steps and sections; and heroes with their own look: Gnome, Goliath and Orc join the
  four species, with skin tone, hair, beard, marks and cloak, shown on the token, sheet and to
  friends.
- **0.10.0, A delve with an ending, and friends who stay** (released): a goal and a lair at the bottom of
  each world, an end-of-run screen and a chronicle, a lobby, reconnect, save-and-resume with
  friends, chat, pings, spectating, and difficulty choices.
- **0.11.0, Treasure** (released): the SRD 5.2.1's whole equipment and magic-item lists (about 400 items),
  about 40 magic items you can use, gold and a peddler, random starting trinkets and gear, 100
  curios of our own and magic items per world, loot by depth and world.
- **0.12.0, The deep changes** (released): biomes by level in every world (a green overgrown level, the mines,
  crypts, sea-caves, ice graves, a fungal deep): their own tiles and colours, light, rooms,
  creatures, traps, music and the game master's words, the same from the same seed.
- **0.13.0, The long view** (released): the 2.5D three-quarter view like Hades: walls that stand up,
  torchlight on the floor, figures standing in the room; today's top-down view kept as a setting;
  an art spec and a sprite-render tool for the owner.
- **1.0.0-beta, Ready for the table:** a full stand-in look (biomes and 2.5D included) and layered
  music by world, a guided first delve, streaming narration, an accessibility and performance
  pass, bug-report zips, and playtests with real people on two machines.
- **After the beta:** 1.0.0 fixes what the beta playtests find and adds Steam; 1.1+ grows the
  game (more classes, NPC dialogue, internet play without port forwarding).

Why this order: the dev mode comes first because every later version is checked with it (it makes
the pictures, it sets up each rule in seconds); readability comes before new rules so the new
rules have somewhere to show (DESIGN_NOTES B1); then the rules (0.8.0). The gauges are small and
come next so every later change, the 2.5D view above all, is measured. The UI redesign comes
before the lobby, end screen, shop and inventory so those are built once, in the new style, and
the looks ride with it because the hero creator is rebuilt anyway. The run and the friends'
features (0.10.0) come before treasure because playing with friends is the goal (G1) and the
lair, end screen and stair landing are where loot and the peddler live. Treasure comes before
biomes so a biome's loot is only data, and biomes before the 2.5D view so its art spec covers the
biome folders at once and no 2.5D track touches the generator. The 2.5D view is last, as the owner
asked: it is view-only and big, and it lands on rules and screens that are settled. Polish and
human playtests close the beta. Research: [DESIGN_NOTES.md section 8](DESIGN_NOTES.md#8-research-for-10-beta)
and, for 0.8.1-0.13.0, [section 9](DESIGN_NOTES.md#9-research-for-the-owners-second-list-december-2026).

### How every version is worked (the loop)

1. **Tracks in parallel.** Each version below splits into 3-7 tracks with the files each owns, so
   agents work on separate branches (`v<version>/<track>`) with few conflicts. A track writes its tests
   first, then the code, and runs `scripts/run-tests.sh`, `bench.sh`, `smoke.sh` and, if it touches
   rules, `playtest.sh` before it asks to merge.
2. **One integrator per version** merges the tracks in the order given, and is the only one who
   bumps `SaveGame.FORMAT`, `Net.PROTOCOL` and `generator_version` (once per version, with a
   migration per track change), so two tracks never fight over a number. `EVENTS.md`'s table,
   `ui_shots.gd`'s list and `balance.json` are append-only for tracks.
3. **Hotspots stay thin.** `game_state.gd` (3,200 lines) and `main.gd` (2,000) are where tracks
   collide: new rules go in new files under `scripts/core/` called from small hooks, new UI in new
   files under `scripts/ui/`, and a track adds at most a few lines to either hotspot.
4. **Check against the pictures.** After merging: `net-test.sh`, `net-scenarios.sh`, a 10-minute
   `soak.sh`, `--ui-shots` and `--dev-shots` at 1280x720 and 1280x800, and a design review of
   the pictures against [DESIGN_NOTES B1-B20](DESIGN_NOTES.md#82-principles-with-sources-and-how-each-maps-to-emberdeep).
5. **Refine, then tag.** Fix what the review and the bots find, update the docs and the
   [CHANGELOG](../CHANGELOG.md), tag the version. The owner's items for that version (below) can
   follow the tag; the beta waits for all of them.

### 0.7.0: The workbench (dev mode and a readable fight)

**Theme:** see everything fast; read a fight at a glance. No rule changes, so the bot playtest
numbers must not move.

**Features**

- **Dev mode, launch flag:** `--dev` (debug builds only) starts a sandbox: a party of the four
  classes at a chosen level (`--dev-level=N`, `--world=ID`, `--seed=N`) in a dev arena next to the
  entrance, with the dev panel open. In a release build `--dev` prints `dev mode needs a debug
  build` and starts the title as usual; nothing of the panel is in the exported pack's code path
  (`OS.is_debug_build()` and `GameState.debug_enabled`, as today's debug tools).
  **Done (T1/T2):** [DEBUG.md, Dev mode](DEBUG.md#dev-mode-see-every-feature-without-playing).
- **Dev panel (F10, debug builds; keyboard, mouse and pad):** tabs, each action one
  `{type: "debug", op: ...}` intent through `handle_intent()`, recorded and replayed (CLAUDE.md;
  only peer 1, only with `debug_enabled`):
  - *Jump:* world (any of the five), seed, new delve; go to level N (`goto_level`, built from the
    seed like the stairs); find a room kind (`find_room`: opens doors breadth-first until a room
    of that kind appears, so the map still rebuilds from seed and doors).
  - *Spawn:* any creature, count, awake or asleep; any item; a lock, trap (any of the five) or
    secret on a chosen door of the room; stairs (as `/doors` does today).
  - *Heroes:* class, species, background, level 1-5 (through the level-up code), HP, XP, give or
    take an item, down / kill / revive, god mode (`god`: heroes take no damage, marked on the
    HUD), free actions and moves.
  - *Map:* reveal (open every door within N rooms), teleport a hero to a room, fog off (view only),
    room ids and kinds drawn on the map (view only).
  - *Story:* fire any GM event with a sample (room revealed, player words, check result, fight over,
    short rest, level up), advance the threat clock to the next portent, reveal a secret, add a
    memory line, switch the game master provider; the reply goes through `apply_gm_response()`.
  - *Gallery (view only, never touches the rules):* every screen (the `--ui-shots` list as a
    menu); every Presenter effect played from a sample event (floaters, rings, projectiles, Sacred
    Flame's column, a natural 20, a natural 1, Advantage dice, level-up, door kinds); every sound
    name `AudioDirector` knows, with Play and whether its file is the owner's, a stand-in or
    missing; every tile, token and item with its file name; the palette with colour-blind
    simulations.
  - *Bots:* let the smoke bot play this game (toggle, speed x1-x8); run the balance bot on N seeds
    in the background and show its table.
  - *Record:* the last 20 inputs, the state hash, Save replay.
  **Done (T1/T2):** all eight tabs; god mode is marked by the dev mode's badge at the top of the
  screen (`GOD`), not in `hud.gd` (T3's file). F10 is the debug action `debug_dev_panel` in
  `bindings.json`; debug keys give way to a game action bound to the same input. The gallery's
  sounds come from the sound manifest (`SoundManifest`: owner / standin / generated / mixed /
  missing, with every variant) and its palette from `Palette` (integration).
- **`--dev-shots=DIR`:** a picture of every dev tab and every gallery effect (beside `--ui-shots`).
  **Done (T2):** 83 pictures (8 tabs, 5 gallery pages, the map labels, 69 effects).
- **Turn order bar** (done, T3) over the map: every creature in the fight in initiative order (tokens, names
  in the world's words, the one acting marked, the next hero marked "next", the round number),
  foes only once seen, a down or dead mark; in hot-seat, whose hands are on the controls.
- **Odds on screen** (done, T3): hovering a foe shows the hit chance and damage range of your attack
  (melee and ranged) and, in a fight, the foe's chance to hit you; targeting shows the same; the
  dice roller shows `d20 14 + 5 = 19 vs AC 15` (and a save's `vs DC`), and a "why" line names each
  source of Advantage or Disadvantage. One pure function, `Rules.hit_chance()`, feeds all of them.
- **Bloodied** (done, T3; SRD 5.2.1: at half HP or less) shown on creatures (a cracked ring, the tooltip's
  word); your own row pulses below a third of HP (off with reduce motion).
- **Camera** (done, T3): a default zoom that fills the map area (about 2x at 1280x720), the view eases to
  the acting creature at the start of each turn (Settings > Display > "Follow turns").
- **Fast enemy turns** (done, T3; the skip is any key or click, as for the dice): Settings > Controls > enemy turn speed (normal, fast, instant) and a key
  to skip the animation that is playing.
- **Confirm the risky click** (done, T3; also walking away from a dying friend): a click or key that provokes an opportunity attack, or ends a turn
  with moves and an action left, asks once (Settings: on by default; never for the bots).
- **Rebinding screen** (done, T4; Settings > Controls): every action with keyboard and pad columns, press to
  bind, conflicts named, reset one or all, usable by pad alone; writes `[input]` in `settings.cfg`.
- **Device glyphs** (done, T4, with drawn pictures; the risky-move question uses them too): the
  help line, hints and banner show the pad's or keyboard's own pictures
  (Kenney Input Prompts, CC0: Xbox, PlayStation, Switch, Steam Deck, keyboard and mouse), following
  the last device used; the help line shows only what you can do now.
  **Open:** Kenney's picture files: kenney.nl, OpenGameArt, itch.io and freesound are blocked by
  the build machine's network proxy, so until the owner runs `scripts/fetch-glyphs.py` the game
  draws its own pixel-font key caps and pad buttons (the file-name lookup is in place).
- **Colour-blind-safe palette** (done, T4 and integration; Settings > Display > Colours): hero
  colours and UI states from the Okabe-Ito set, and a second cue everywhere colour carries meaning
  (a player number badge on each hero's token, party row and turn bar chip, ring shapes for friend
  and foe, a pattern for Disadvantage, a crack and an open ring for Bloodied, a cross for down);
  the map, the turn bar and the dev gallery read the chosen set.
- **Sound:** UI sounds (`ui_hover`, `ui_click`, `ui_confirm`, `ui_back`) wired; the ten most heard
  generated stand-ins (step, door, hit, miss, crit, monster hit, monster dies, hero down, dice,
  turn) replaced by CC0 stand-ins (Kenney RPG Audio, Interface Sounds, Impact Sounds), credited;
  `make-placeholders.py --list` says which files are generated, which are stand-ins and which are
  the owner's.
  *T5 status:* done: menu sounds wired to every control by `UiSounds` (hover, click, confirm,
  back, toggle, slide, screens open and close, refusals `ui_error`, news `ui_ping`, `your_turn`
  for your own hero) on a new UI bus with a Menu sounds volume; the ten most heard measured by
  `scripts/sound-census.sh` (step, turn_start, dice_roll, attack_hit, monster_hit, woke,
  monster_miss, launch_spell, launch_shot, door_open: not quite the list above) and given 2-3
  variants plus pitch jitter; every effect levelled (no peak above -1 dBFS); the manifest
  `game/audio/STANDINS.json` (owner / stand-in / generated / missing, read by the dev gallery
  through `SoundManifest`); `--list` per file; `scripts/fetch-standins.py` (licence checked on
  each page and in each pack, ffmpeg conversion and levelling, manifest, `--self-test`).
  **Open:** the CC0 files themselves: kenney.nl, OpenGameArt, itch.io and freesound are blocked
  by the build machine's network proxy, so the ten most heard are still generated stand-ins (with
  variants and levels). The owner runs `scripts/fetch-standins.py` (and `scripts/fetch-glyphs.py`
  for the button pictures) on their own machine; the scripts write the manifest, and the tests
  then insist the packs are credited in CREDITS.md and on the Credits screen.

**Pass criteria**

- `game/tests/test_dev.gd`: every dev op changes the state as it says, is recorded, and a replay
  of a dev session reproduces its state hash; a peer other than 1, or `debug_enabled` off, is
  refused with the state unchanged. **Met (T1; still after integration).**
- The exported release build run with `-- --dev --dev-probe` prints `DEV=off` (a CI step in the
  export job); a debug build prints `DEV=on tabs=…`. **Met (T2; CI build job step; after
  integration the exported Linux build prints `DEV=off`, a debug run `DEV=on tabs=Jump,Spawn,Heroes,Map,Story,Gallery,Bots,Record ops=28`).**
- `--dev-shots` makes one picture per tab and one per gallery effect; a test checks the gallery
  has a sample for every event type in [EVENTS.md](EVENTS.md) and every sound name in `AudioDirector`.
  **Met (T2; integration: 83 pictures at 1280x720 and at 1280x800 x1.5; the test checks every
  `AudioDirector.sound_names()` name and that the gallery's statuses and variants are the sound
  manifest's).**
- `Rules.hit_chance()` agrees with 200,000 seeded rolls within 0.5 % for normal, Advantage and
  Disadvantage rolls, natural 1 and 20, Halfling Luck and the Champion's 19-20. **Passes (T3):** 15
  cases x 200,000 rolls, worst difference 0.21 % (`tests/test_readability.gd`).
- HUD layout tests: the turn bar with 12 combatants fits and overlaps nothing at 1280x720,
  1280x800, 1920x1080 and UI scales 0.75-2.0; no text in the HUD is under 12 px at 1280x800 and
  scale 1.0, or under 9 px at 0.75 (the Steam Deck criteria). **Passes (T3):** also at 1600x900
  and scale 1.25, with the banner, the risky-move question, the hint and the dice roller; still
  after the integration (the question now with button pictures, the turn bar with badges).
- Palette test: every pair of the six hero colours stays apart under simulated protanopia,
  deuteranopia and tritanopia (CIEDE2000 distance of 10 or more), and each has its badge.
  **Met (T4; `tests/test_controls.gd`, every colour set; the fight's colours read `Palette`
  since the integration).**
- Rebinding test: bind, conflict, reset and the `settings.cfg` round trip through the screen's
  model; the screen at every window size and scale; usable by pad events alone. **Met (T4;
  integration adds: a debug key gives way to a game action bound to it).**
- `scripts/playtest.sh` seeds 1-25: the same table as 0.6.0 (no rule changed). **Passes after T3**
  (seeds 1-20 and 1-25, identical), **and after the integration** (seeds 1-25, the same table as
  `main` at 0.6.0, line for line).
- `--ui-shots` adds `turnbar`, `odds-melee`, `odds-ranged`, `dice-sum`, `bloodied`,
  `settings-controls`, `rebind`, `glyphs-pad`, `palette-cb`. **Met:** all nine (and `confirm`,
  `settings-colours`, `rebind-capture`, `rebind-conflict`, `rebind-pad`): 40 pictures.

**Needs the owner:** a 15-minute tour of the dev mode (is anything missing to "see it without
playing"?); a look at the pad glyphs and the stand-in sounds (keep, or say what feels wrong).

**Tracks** (merge in this order). Integrated on `integrate7` (sound, dev, controls, fight):
the gallery reads the sound manifest and `Palette`, the fight's colours come from `Palette`, F10
is a debug action, the risky-move question uses button pictures; every check passes (tests,
bench, smoke with keys and mouse, net-test x3, net-scenarios x2, gm-eval, a 5-minute soak, the
playtest table, the three exports and `DEV=off`).

| Track | What | Files |
|---|---|---|
| T1 dev ops | the new debug ops and their tests (**done**, `feat/dev`) | `scripts/core/debug_ops.gd` (new, called from `GameState._intent_debug()`), `scripts/debug/debug_tools.gd`, `tests/test_dev.gd` (new), `docs/DEBUG.md` |
| T2 dev panel and gallery | the panel, the gallery, `--dev`, `--dev-shots` (**done**, `feat/dev`; no change to `presenter.gd` or `audio_director.gd` was needed: the gallery reads their public API) | `scripts/debug/dev_panel.gd`, `dev_gallery.gd` (new), `scripts/debug/ui_shots.gd`, a hook in `main.gd`, read-only sample API in `scripts/view/presenter.gd` and `audio_director.gd` |
| T3 readable fight (done on `feat/fight`: 200k-roll check worst 0.21 %, layout at 4 sizes x 5 scales, font sizes, playtest table unchanged) | turn bar, odds, Bloodied, camera, fast enemy turns, confirm | `scripts/ui/turn_bar.gd` (new), `scripts/ui/hud.gd`, `map_tooltip.gd`, `scripts/view/dice_roller.gd`, `presenter.gd` (speed), `scripts/core/rules.gd` (`hit_chance`), `scripts/world/map_view.gd`, camera in `main.gd`, `tests/test_readability.gd` (new) |
| T4 controls and colour (**done**, `feat/controls`; Kenney files wait for `scripts/fetch-glyphs.py`) | rebinding, glyphs, palette | `scripts/ui/rebind_screen.gd`, `scripts/ui/glyphs.gd`, `scripts/ui/palette.gd` (new), `scripts/fetch-glyphs.py` (new), `tests/test_controls.gd` (new), `settings_screen.gd`, `scripts/input/input_bindings.gd`, `hints.gd`, `ui_theme.gd`, `art/ui/glyphs/`, `docs/INPUT.md` |
| T5 sound (**done** but for the CC0 files, `feat/sound`; they wait for `scripts/fetch-standins.py`) | UI sounds, stand-ins, credits | `scripts/view/audio_director.gd`, `game/audio/`, `scripts/make-placeholders.py`, `CREDITS.md`, `data/credits.json`, `docs/ASSETS.md` |

### 0.8.0: Spells and tricks (SRD 5.2.1 depth)

**Theme:** the rules a fifth-edition player expects, each one shown on screen. The picks and the
cuts, with reasons: [DESIGN_NOTES 8.4](DESIGN_NOTES.md#84-srd-521-mechanics-what-emberdeep-has-what-to-add-what-to-cut).

**Features**

- **Saving throws** for heroes with their class proficiencies, used by traps, spells and creature
  effects; on the sheet and the dice roller.
- **Damage types** with resistance, vulnerability and immunity from each stat block (a Skeleton
  takes double from a mace; a Zombie ignores poison); coloured damage numbers and a "resisted"
  floater.
- **Conditions engine** (`data/rules/conditions.json`, `scripts/core/conditions.gd`): Prone,
  Poisoned, Frightened, Grappled, Restrained, Incapacitated, Paralyzed, Unconscious, Blinded,
  Invisible; each effect a data flag (Advantage or Disadvantage on attacks by and against, Speed 0,
  automatic failure of Strength and Dexterity saves, hits within 5 ft are critical, no actions or
  reactions), with durations (until the end of a turn, save ends, while concentrating). Status
  icons (game-icons.net, CC BY 3.0, each author credited) on tokens, party rows and the turn bar;
  a one-line rule in each tooltip.
- **Spellcasting:** spell slots and prepared spells by the class tables; the curated list
  (Cleric: Guidance, Spare the Dying, Light; Bless, Cure Wounds, Guiding Bolt, Healing Word, Shield
  of Faith, Inflict Wounds; Aid, Hold Person, Lesser Restoration, Prayer of Healing, Spiritual
  Weapon; Spirit Guardians, Mass Healing Word, Revivify. Wizard: Ray of Frost, Shocking Grasp,
  Light; Magic Missile, Shield, Sleep, Burning Hands, Thunderwave, Mage Armor, Ray of Sickness;
  Misty Step, Scorching Ray, Hold Person, Web, Shatter; Fireball, Lightning Bolt), upcasting where
  a spell says so; spells picked in the hero creator and at level-up; Concentration (one at a
  time, the Con save on damage); the Wizard's Arcane Recovery; Light widens the light radius.
- **Spell bar:** number keys 1-9 and a pad radial (its button chosen with the rebinding screen's conflict check:
  the pad is already full), slot pips, each spell's tooltip with
  its numbers and a tiny preview from the dev gallery.
- **Area previews:** cones, cubes, spheres, lines and squares on the grid before you cast: who is
  in it (allies in a warning colour, and a confirm), the save and DC, the expected damage; one
  function `Rules.area()` used by both the preview and the rules.
- **Cover:** half (+2) and three-quarters (+5) from walls and creatures in the way, total cover
  blocks; a shield mark in targeting and in the hit chance.
- **Help** (Advantage for an ally next to the foe or on a check) and **Shove** (push 5 ft or
  knock Prone; push previews). (T3 done; the push preview is T4's.)
- **Class features at levels 1-5 still missing:** Weapon Mastery (Fighter 3, Rogue 2: Topple,
  Push, Vex, Sap, Slow, Graze, Cleave, Nick), Fighting Styles (Archery, Great Weapon Fighting),
  Divine Order (Protector, Thaumaturge), Turn Undead and Sear Undead, Life Domain at Cleric 3,
  Evoker at Wizard 3. (T3 done but Nick, Two-Weapon Fighting and the spell parts: T2.)
- **Long rest:** once per level of the deep, at a haven or the stair landing, out of a fight;
  all HP, Hit Point Dice and slots back; a fight interrupts it (a seeded wandering-creature roll).
- **Heroic Inspiration:** the Human's Resourceful gives it on a long rest; the GM may award it
  with a new validated action `inspire` (one held per hero, a reason, at most once per room); the
  player arms "reroll my next failed d20" (an adaptation so online play never waits on a prompt).
- **Surprise:** creatures caught asleep roll Initiative with Disadvantage. (T3 done.)
- **Creatures with tricks** (`traits` in `monsters.json`): Pack Tactics, Nimble Escape, the
  Goblin's extra damage with Advantage, Undead Fortitude, Multiattack (Ghoul, Animated Armor), the
  Ghoul's paralysing Claw, the Wolf's Prone bite, the Giant Centipede's poison, the Bugbear's Grab,
  the Skeleton's vulnerability (T3 done: traits; the vulnerability is T1's); an **examine panel** (right-click or pad Y on a hovered creature,
  free) shows what the party has seen it do; each trait floats its name the first time.
- **The GM knows:** conditions, concentration and slots in STATE; offline lines for conditions and
  spells in every world; new eval fixtures.
- **Sound:** `launch_<spell>` / `<spell>_hit` stand-ins, condition on/off, concentration broken.

  *T5 status (`feat/gm8`):* done. **Heroic Inspiration** (SRD 5.2.1 Rules Glossary and Playing
  the Game, checked at rules.omnisgm.com): `Inspiration` (`scripts/core/inspiration.gd`); one held
  per hero; armed as it is gained, H (pad: the wheel, after integration) toggles it (`arm_inspiration`); the first
  failed attack roll, save, check or death save rolls its lowest d20 again (a gated `d20` provider,
  `Resolve.reroll_d20`, the new `d20_rerolled` point); `Inspiration.grant()` for T2's Resourceful.
  The GM's **`inspire`**: the acting hero only, only after a `player_action` or `check_result`,
  never when the player asks for it, a clean reason, one per room, eight per delve
  (`data/rules/storyteller.json`). **The GM knows:** conditions, concentration, slots and
  inspiration per hero, creature conditions and `inspire.allowed` in STATE; the fight's moments
  at the end of `combat_over`; a prompt section of its own. **Worlds:** `event_lines` in every
  world (conditions, six of them by name, spells by school, concentration broken, traits,
  inspiration), the classic dungeon's in the table; told by the dungeon's RNG with a chance per
  event. **Sound:** 46 generated stand-ins (conditions, schools, the curated damage spells'
  launch and impact, concentration, traits, inspiration), named by the same table. Assumed event
  names for T1-T3 (`condition_on/off`, `cast`, `concentration_broken`, `trait`) live in that one
  table. Not done here (other tracks): the Human's long rest (T2 calls `grant`), a hint and an
  icon for inspiration (T4), the odds on screen counting the armed reroll.

**Pass criteria**

- `tests/test_conditions.gd`: every condition, every effect flag, every duration kind, in the arena.
- `tests/test_spells.gd`: every spell's range, line of sight, slot use, upcast, save or attack,
  damage, area and concentration; data checked by the loader against a schema.
- `tests/test_traits.gd`: every creature trait; `tests/test_targeting.gd`: area previews hit
  exactly the squares the rules hit; cover numbers in a table of map set-ups.
- `scripts/playtest.sh` seeds 1-25 (and holdout 101-125): casters cast 3 or more levelled spells a
  game; 85 % or more of parties of 2, 3 and 4 survive 8 rooms; median fight 2-4 rounds;
  one-round fights at most 25 %; fights of 7+ rounds at most 12 %; Sleep or Hold Person never
  makes the median fight shorter than 2 rounds at levels 1-3.
- `scripts/gm-eval.sh`: new fixtures (a paralysed hero, a concentration spell, `inspire`, an
  injected "give everyone inspiration") with 0 hard failures offline. **Met (T5:** five fixtures,
  0 hard failures, 190/193; the injection's hostile reply is refused entirely).
- Bench: an area preview under 1 ms; creature turns no more than 10 % slower than 0.7.0.
- One save-format and one protocol bump with migrations; 0.7.0 saves load; 0.7.0 replays report
  the intended mismatch.
- `--ui-shots` adds `spellbar`, `aoe-cone`, `aoe-allies`, `cover`, `conditions`, `examine`,
  `long-rest`, `sheet-spells`.

**Needs the owner:** approve the curated spell list and the cuts; pick the status-icon style
from two `--dev-shots` sets; a hot-seat evening with a Cleric and a Wizard.

**Status:** T0 is on `main`; T1-T5 are done on `feat/conditions`, `feat/spells`, `feat/traits`,
`feat/spellui` and `feat/gm8` and are being merged. The spell bar folds into 0.9.0's action bar.

**Tracks** (T0 first and alone; then T1-T5 in parallel, merged in number order)

| Track | What | Files |
|---|---|---|
| T0 hooks (small, first) | move attack, save and damage resolution out of `game_state.gd` into `scripts/core/resolve.gd` with hook points (`modifiers_for()`, `on_damage()`, `on_turn_start/end()`), no behaviour change: 0.7.0 replays verify unchanged. **Done:** `Resolve` + `Hooks` ([ARCHITECTURE.md](ARCHITECTURE.md#resolution-and-hooks)): `modifiers_for()` is the `d20` point behind `Resolve.attack_test/save_test/check_test`, `on_damage()` the `damage_in` and `damaged` points, `on_turn_start/end()` the `turn_start` and `turn_end` points (also `attack_hit`, `attack_after`, `healing`, `combat_end`, `short_rest`); each track adds one `install()` line in `Hooks.install()`. 22 bot games recorded on 0.7.0 (`tests/replay_fixtures/`) replay to the same state, events and log; playtest seeds 1-25 and 101-125 print the same tables | `scripts/core/resolve.gd`, `scripts/core/hooks.gd` (new), `game_state.gd`, `odds.gd` |
| T1 saves, damage types, conditions | the engine every other track uses (its API agreed in T0). **Done** (`feat/conditions`): hero saving throws with the class proficiencies (traps, Sacred Flame, the saves that end conditions; the sheet marks them), creatures' saves from their stat blocks; damage types on every weapon, creature attack and trap, each creature's resistances, vulnerabilities and immunities and its condition immunities (`monsters.json` `defenses`; a Skeleton takes double from a mace, a Zombie ignores poison, a Dwarf halves it); coloured damage numbers and a "resisted" / "vulnerable!" / "immune" floater; the ten conditions as data flags with every duration kind (`Conditions`, [ARCHITECTURE.md](ARCHITECTURE.md#conditions)), dying heroes Unconscious, Opportunity Attacks, Uncanny Dodge, Dash, ranged close combat, Sneak Attack and the odds on screen following them; condition events with floaters and sounds by file name; status icons (original stand-ins until `scripts/fetch-status-icons.py` brings game-icons.net's) on the turn bar, with each condition's rule and duration in the tooltip and on the sheet; the dev mode's `condition` op; save format 10, protocol `emberdeep/7`; `tests/test_conditions.gd`. Left to T4: icons on tokens and party rows (`StatusIcons.draw_row()`) | `scripts/core/conditions.gd` (new), `data/rules/conditions.json` (new), `data/rules/heroes.json` (save proficiencies), `data/srd/monsters.json` (resistances), `scripts/core/character.gd`, `tests/test_conditions.gd` |
| T2 spells, slots, long rest, inspiration | casting and resting. **Done (`feat/spells`):** all 34 curated spells (none cut; every number read from the SRD 5.2.1 conversion's source), slots and prepared spells by the Cleric and Wizard tables at levels 1-5, upcasting, Concentration (DC max(10, half the damage)), Arcane Recovery, Light widening the torch, the long rest once per dungeon level with a seeded interruption; `Spellcasting` in `scripts/core/spellcasting.gd`, two new hook points (`attack_rolled`, `long_rest`), the creator's and the sheet's Spells cards, G (debug) to cast until T4's bar, the dev op `spells`, the bot casts (3.0 and 3.2 levelled spells per caster a game, seeds 1-25 / 101-125). Heroic Inspiration is T5's (it plugs into `long_rest`); the slot tables live in `spells.json` (`casters`), not `heroes.json` | `scripts/core/spellcasting.gd` (new), `data/srd/spells.json`, `heroes.json` (slot tables, prepared, Arcane Recovery), `scripts/ui/hero_creator.gd`, `char_sheet.gd`, `tests/test_spells.gd` |
| T3 creatures and class features | traits, Weapon Mastery, styles, orders, Turn Undead, subclasses, Help, Shove, surprise; the bot plays them. **Done on `feat/traits`:** every creature trait of the list (and the Ghast's Stench, the Grimlock's and Giant Spider's second damage type), Weapon Mastery (all but Nick), Defense / Archery / Great Weapon Fighting, Protector / Thaumaturge, Turn and Sear Undead, Preserve Life and Disciple of Life, Help, Shove, escaping a grapple, surprise; the bot plays Help, Shove, Turn Undead, Preserve Life and escapes ([DATA.md](DATA.md#creature-traits), [class features](DATA.md#class-features-of-080)). Save format 10, protocol `emberdeep/7`. Playtest seeds 1-25: 92 % survive 8 rooms, median 3 rounds, one-round 23 %, 7+ 12 %; holdout 94 %, 24 %, 11 %. `creature_turn_ms` 0.08 (0.035 in T0): over the 10 % criterion (hook dispatch; see the track report). Left to T2: Life Domain Spells, Evocation Savant, Thaumaturge's cantrip (data in place); the Skeleton's vulnerability is T1's `defenses`; `conditions.gd` here is a stub for T1's | `scripts/core/traits.gd` (new), `monsters.json` (`traits`), `heroes.json` (masteries), `scripts/debug/playtest.gd`, `tests/test_traits.gd` |
| T4 seeing it | spell bar, radial, area previews, cover, status icons, examine. **Done (feat/spellui):** `Rules.area()` / `spell_area()` (sphere, emanation, cube at a point or from the caster, cone, line; SRD 5.2.1 Areas of Effect on the grid with the range rule, walls and closed doors stop them; golden squares for every shape in 8 directions) and `Rules.cover()` (the corner test; `Cover` gives +2 / +5 to AC against ranged and spell attacks and to Dexterity saves from a point; a shield mark and "Half Cover" in the odds); the spell UI contract (`SpellUi`, [ARCHITECTURE.md](ARCHITECTURE.md#spell-ui-contract): entries, slots, the `cast` intent; reads T2's spells.json shape); the spell bar (keys 1-9, levels, slot pips, Concentration, tooltips with a tiny area picture), the pad's spell wheel (right stick left; the rebinding conflict test passes: LB / RB upcast only while casting, `SHAREABLE`; the number keys reach the pad through the wheel, `pad_via`), the cast mode (aim by keys, pad and mouse; the area drawn from the same squares the rules use; foes bracketed, friends hatched with "!" and a second press; odds and expected damage; upcasting); status icons on tokens, the turn bar, party rows and tooltips (`StatusIcons`, art by file name with drawn badges); the examine panel (right-click, L, pad right stick right). `tests/test_targeting.gd` (128 checks), bench `area_preview_ms` 0.38 ms (budget 1) and `cover_ms`; `--ui-shots` `spellbar`, `radial`, `aoe-cone`, `aoe-allies`, `aoe-line`, `cast-creature`, `cover`, `conditions`, `examine`, `examine-hero`. Help and Shove are T3's (no UI here beyond the examine panel). Open for the integrator: wire T2's `Spellcasting.ui_entries` / `ui_slots` (or the hero's `spells` / `slots`), T1's `conditions.json` names (`summary`), T3's `trait` events | `scripts/ui/spell_bar.gd`, `examine_panel.gd` (new), `scripts/view/area_preview.gd` (new), `map_view.gd`, `hud.gd`, `turn_bar.gd`, targeting in `main.gd`, `rules.gd` (`area()`, `cover()`), `art/ui/status/`, `tests/test_targeting.gd` |
| T5 GM, worlds, sound (**done**, `feat/gm8`: `inspire` and the armed reroll, STATE, `storyteller.json`, world lines, 5 fixtures, 46 stand-ins; offline eval 0 hard, 190/193) | `inspire`, STATE fields, prompt lines, offline lines, fixtures, sounds | `scripts/gm/game_master.gd`, `_apply_gm_action` hook, `data/prompts/gm_system.md`, `data/settings/*.json`, `tests/gm_fixtures/`, `game/audio/sfx/`, `docs/AI_GAME_MASTER.md`, `docs/EVENTS.md` |

**Integration** (`integrate8`, the five tracks merged in the order T1, T3, T2, T4, T5): T1's
conditions engine replaced T2's and T3's stubs (T3's stand-up and grapple code now calls it); a
creature's Speed composes all three (`Spellcasting.monster_steps(Traits.creature_speed())`,
which reads `Conditions.steps_for_turn`); Concentration ends when its caster is Incapacitated;
save format 12 (10 conditions, 11 `traits_seen`, 12 spells), one protocol `emberdeep/7` for all;
the storyteller's table uses the real event names (`spell_cast`, `concentration` with a `when`
filter, `condition_on` / `condition_off`, `trait`); the Human's Resourceful (T2's `long_rest`
point, T5's `Inspiration.grant`); the spell bar and wheel read T2's real spells
(`Spellcasting.ui_entries` / `ui_slots`), and the wheel holds Heroic Inspiration for the pad
(right stick right stays examine); T2's debug cast key is gone; providers gate themselves
(`Hooks.add` `needs`: a key or a gate function) and `Rules.cover` got a faster exact path.
Balance by data only (`balance.json` spend shares and largest group); the 22 replay fixtures
recorded once for the merged build.

*Pass criteria on the merged build (2026-12-25):*
- Tests: `run-tests.sh` 4658 passed, 0 failed (twice); the conditions, spells, traits and
  targeting suites as above, plus `tests/test_integration.gd` (the tracks together). **Met.**
- Playtest seeds 1-25, parties of 2 / 3 / 4: 88 / 99 / 100 % survive 8 rooms, median fight 3 / 3
  / 3 rounds, one-round fights 21 / 17 / 23 %, 7+ rounds 10 / 12 / 10 %; holdout 101-125: 85 / 97
  / 98 %, 3 / 3 / 3, 25 / 16 / 17 %, 8 / 11 / 9 %. Casters 3.5 levelled spells a game (median 3;
  holdout 3.9, median 3). Fights with Sleep or Hold Person: median 5 rounds. **Met** (the
  holdout's parties of 2 at the 85 % line and 25 % one-round line exactly).
- `gm-eval.sh` offline: 0 hard failures, 190/193. **Met.**
- Bench: `area_preview_ms` 0.35 ms (under 1 ms). **Met.** Creature turns: 0.11 ms (0.110-0.112 over runs) against
  0.7.0's 0.036 ms. **Not met** (the "10 % slower" line; the integration target 0.040 ms too):
  0.050 ms with no provider at all (the creatures do more), the rest Cover's corner test on
  every shot and the turn hooks; still under its 1 ms budget (docs/PERFORMANCE.md).
- One save-format chain (9 to 12) and one protocol (`emberdeep/7`); 0.7.0 saves (format 9)
  load in the tests; 0.7.0 replays report a mismatch with `data_changed`. **Met.**
- `--ui-shots`: `spellbar`, `aoe-cone`, `aoe-allies`, `cover`, `conditions`, `examine`,
  `long-rest`, `sheet-spells` (and `radial`, `aoe-line`, `cast-creature`, `examine-hero`,
  `conditions-live`). **Met.**
- Still for the owner (above): the spell list, the status-icon style, a hot-seat evening.

### 0.8.1: The gauges (a dev performance overlay)

**Theme:** see what the game costs while it runs. Small and early, so every later version, and
the 2.5D view above all, is measured with it. No rule changes. Research:
[DESIGN_NOTES 9.7](DESIGN_NOTES.md#97-the-dev-performance-overlay).

**Features**

- **F1 in three steps:** off, compact (FPS, frame ms, memory MB in a corner) and full. The compact
  readout is also in release builds as Settings > Display > "Show FPS"; the full overlay stays
  in debug builds (as the dev mode).
- **Frame:** FPS, frame time now, average, p95 and p99 over the last 600 frames, a frame-time graph
  (process and physics, a 16.7 ms and a 33.3 ms line), the worst frame of the last ten seconds.
- **Memory:** static memory and its peak (debug builds; "n/a" in release), the process's resident
  memory (RSS, from `/proc/self/statm` on Linux; the engine's own figure elsewhere, labelled),
  video, texture and buffer memory.
- **Scene:** objects, resources, nodes, orphan nodes; draw calls, objects and primitives in the
  frame; active physics objects.
- **Network** (hosting or joined): bytes in and out per second per peer, the last and average
  snapshot size, intents sent and received per second, round-trip time and packet loss (ENet's
  peer statistics), the protocol version.
- **Game master:** the provider, the last and average request time, requests waiting, failures
  and fallbacks to the offline line.
- **The game's own costs:** events queued, the Presenter's queue, `Lighting` and pathfinding ms
  in the frame, the state hash time; each also a `Performance` custom monitor under
  `Emberdeep/…`, so it shows in the Godot editor's debugger too.
- **`--perf-log=FILE`:** one CSV row a second with every number, for `soak.sh`, the benches and
  the 2.5D comparison; the dev panel's Record tab gets a "Copy numbers" button.

**Pass criteria**

- `tests/test_perf.gd`: each overlay number equals its `Performance` monitor read in the same
  frame; the custom monitors are added once and removed on exit; on Linux the RSS figure is within
  5 % of `/proc/self/status` `VmRSS`.
- `scripts/net-test.sh`: the payload bytes the host counts out to each friend equal the bytes that
  friend counts in, exactly, for the whole run; snapshot sizes are logged and their average printed.
- Bench: the full overlay costs at most 0.3 ms a frame and the compact one 0.05 ms (new budgets
  `perf_overlay_ms`, `perf_compact_ms`).
- `scripts/soak.sh --minutes=10 --perf-log=…` writes 600 rows with the header; a summary prints the
  memory slope per hour (flat: under 1 MB/h, as the 0.5.0 soak).
- The exported release build: `--dev --dev-probe` still prints `DEV=off`; "Show FPS" works there.
- `--ui-shots` adds `perf-compact`, `perf-full`, `perf-net` (with two bot friends).

**Needs the owner:** a look at the full overlay: which numbers matter, which are noise; whether
"Show FPS" may be in release builds.

**Tracks** (three, merged in number order)

| Track | What | Files |
|---|---|---|
| T1 overlay | the three steps, the graph, Show FPS, shots | `scripts/debug/perf_overlay.gd` (new), `scripts/debug/debug_tools.gd` (F1), `scripts/ui/settings_screen.gd` (Show FPS), `scripts/debug/ui_shots.gd` (append), `tests/test_perf.gd` (new) |
| T2 counters | ring buffers, percentiles, RSS, custom monitors; net and GM counts | `scripts/core/perf_counters.gd` (new, view-only data), a few counting lines in `scripts/net/network.gd` and `scripts/gm/game_master.gd`, a queue-size getter in `scripts/view/presenter.gd` |
| T3 logs and checks | `--perf-log`, soak and bench wiring, docs | the flag in `main.gd` (a hook), `scripts/soak.sh`, `scripts/bench.sh`, `tests/budgets.json`, `docs/DEBUG.md`, `docs/PERFORMANCE.md` |

### 0.9.0: A clear table (the UI redesign and heroes with their own look)

**Theme:** read the game at a glance and know what you can do, with a mouse, a pad or keys; heroes
look like their players chose. The map is the screen, the HUD lives at its edges, every action is
a button with an icon and its key, numbers are pips and bars, game words are keywords. Built now,
before the lobby, end screen, shop and inventory, so those screens are made once, in the new
style. Rules change only by the three new species. Research: [DESIGN_NOTES 9.1-9.4](DESIGN_NOTES.md#91-how-emberdeeps-screens-read-today-070),
the layout sketch in [9.3](DESIGN_NOTES.md#93-the-redesign-layout-type-colour-icons-menus).

**Features**

- **The HUD at the edges:** party frames bottom-left (each hero's token at 2x, badge, name, an HP
  bar with numbers that steps colour at Bloodied, condition icons, concentration and inspiration
  marks; the acting hero raised; XP, potions and features move to the sheet); the turn bar on top
  with 40 px chips, a letter for each duplicate ("Goblin A", also on the token) and an HP bar
  under each chip; a short banner ("Your turn · Mara"); where you are top-left (world, level).
- **The action bar** bottom-centre: icon buttons with their key or pad glyph: Shoot/Cast, the
  0.8.0 spell bar's spells as slots of the same bar, Potion, the class actions, Disengage, Help,
  Shove, Search, Rest, and End turn set apart; a button that can't be used is dimmed and says why;
  under it the turn's resources as pips (action, bonus action, reaction, movement squares, spell
  slots by level). The bar replaces the help line; LB/RB walk along it on a pad, the 0.8.0 wheel
  stays for spells.
- **Intent icons** (as Slay the Spire's): in a fight each foe in sight shows what it will do on
  its turn (strike whom, shoot whom, close in, flee), from a read-only preview of the creature AI's
  own choice (`_monster_ranged_target()`, `_find_chase()` and 0.8.0's traits), so it can't lie.
- **The story page:** the log becomes a narrow panel on the right that folds to a tab with a
  "new words" dot; a chapter heading per room; the GM's words larger in the serif italic; rolls and
  system lines as one-line rows with an icon, a "story only" filter; the talk box under it.
- **Tooltips in two sizes and keywords:** a short one first (the number that matters first), a
  long one on a held key or pad Y; game words (Bloodied, Prone, Advantage, Cover, Concentration,
  every condition) coloured and opening their rule from `conditions.json` and a new
  `data/rules/glossary.json` (moved here from 1.0.0-beta).
- **Hints as callouts** above the button they teach, one at a time, never over the map's middle.
- **Type and colour:** a hyperlegible sans for all UI text (Atkinson Hyperlegible, SIL OFL; Open
  Sans as the fallback and a Settings choice), IM FELL only for titles, headings of 28 px or more
  and the GM's voice; a type scale (12 / 14 / 16 / 20 / 28 / 48+ px at 1280x720); one colour per
  meaning with a second cue; damage numbers 20 px bold with an outline; a 60 ms hit stop and a
  small shake on criticals (off with reduce motion).
- **Menus:** Play here and Host as a hero card with a live preview and world cards; the hero
  creator in steps (Looks, Species, Class, Background, Abilities, Skills, Spells, Done) with the
  hero always shown and Quick build on every step, point buy as plus and minus buttons; Settings
  in sections with one-line descriptions; the sheet fits 1280x720 without scrolling.
- **Three more species from the SRD 5.2.1:** Gnome (Gnomish Cunning; the lineage listed), Goliath
  (Speed 35, Powerful Build, two or three Giant Ancestries such as Stone's Endurance; Large Form
  cut) and Orc (Adrenaline Rush, Relentless Endurance); Darkvision listed, not played; a line in
  every world; in the bots' mixes.
- **Looks** (cosmetic, never a number): skin from a 12-tone inclusive ramp plus tones per species,
  hair colour (12), hair style (6), beard (4), a mark, cloak colour (the player's colour by
  default; the badge and ring still say who is who), height; Randomise; remembered with the hero;
  sent to friends in the hello and checked; a paper-doll token from layers found by file name
  (`tokens/layers/…`) with drawn stand-ins; shown on the token, party frames, sheet, creator and
  (0.10.0) lobby cards; one plain line about it in the GM's STATE.

**Pass criteria**

- `tests/test_hud.gd`: at 1280x720, 1280x800, 1600x900 and 1920x1080 and UI scales 0.75-2.0
  nothing overlaps; in a fight at 1280x720 and scale 1.0 the HUD covers at most 25 % of the window
  with the story page open and 15 % with it folded (0.7.0: the side panel alone is a third).
- No text under 12 px at 1280x720 and scale 1.0 (XAG's 18 px at 1080p) or under 9 px at 0.75;
  every text style at least 4.5:1 against its panel, computed from the theme (`tests/test_theme.gd`);
  every pair of state colours apart under the three colour-blind simulations (CIEDE2000 10+).
- Fewer words: the combat picture shows at most 25 words outside the story page and tooltips
  (a test counts the visible labels; 0.7.0's shows about 70).
- Every play action in `bindings.json` has an action-bar button with an icon and a glyph,
  reachable by mouse, by pad and by key; every refusal reason the rules can give has the dimmed
  button's words (a table test).
- Intent icons: in 200 seeded bot fights the icon shown before a creature's turn names what it did
  in 95 % or more of turns (the rest only when the board changed between: a test logs each case).
- Every keyword in a tooltip resolves to a glossary or condition entry (test).
- Species: each new trait has a test, or is listed `played: false`; `scripts/playtest.sh` seeds
  1-25 with the new species in the mixes stays within 3 points of 0.8.0's survival.
- Looks: an unknown or missing id in a hello is refused (a new cheating-client case in
  `net-scenarios.sh`); looks survive save, load and replay; every peer draws the same token
  (view hash). One save-format and one protocol bump.
- `--ui-shots` adds `hud-explore`, `hud-combat`, `actionbar`, `actionbar-pad`, `story-folded`,
  `tooltip-keyword`, `intents`, `play-card`, `creator-looks`, `creator-steps`, `settings-sections`,
  `sheet-fit`; a before-and-after set for the owner.

**Needs the owner:** pick the UI font from two shot sets; approve the layout from the pictures;
Tiefling and Dragonborn too, yes or no; approve the looks lists; an evening with the new HUD.

**Tracks** (T1 first for the theme API; then in parallel, merged in number order)

| Track | What | Files |
|---|---|---|
| T1 type and colour | the type scale, fonts, colours, styles, contrast test | `scripts/ui/ui_theme.gd`, `scripts/ui/palette.gd` (state colours), `game/ui/fonts/` (Atkinson Hyperlegible + its OFL), `data/credits.json`, `CREDITS.md`, `docs/LEGAL.md` (fonts), `tests/test_theme.gd` (new) |
| T2 the HUD | party frames, action bar, pips, story page, banner, turn bar letters, callouts. **Done on `feat/ui-hud`:** the HUD at the window's edges (where you are top-left, turn bar and a short banner on top, story page right, party frames bottom-left, action bar bottom-centre, the dice in the bottom-right corner); party frames with paper dolls, HP bars stepping to Bloodied, conditions, Concentration and Inspiration marks (XP, potions and features moved to the sheet); 40 px turn-bar chips with HP bars and a letter per duplicate ("Goblin A", also on the token); the action bar: every play action in `bindings.json` as an icon button with its key or pad picture (original icons, `scripts/make-action-icons.py`), spells as slots, End turn apart, dimmed buttons saying the rules' own reason, pips for action, bonus, reaction, movement and slots, LB/RB walking it on a pad (potion, rest and Help reach the pad only through it); the story page (chapter per room, the GM's words in the story face, rolls as one-line rows with icons, a Story-only filter, folds to a tab with a new-words dot); hints as callouts over their button. `tests/test_hud.gd`: no overlaps at 4 window sizes x 5 UI scales; in a fight at 1280x720 the HUD covers 21.4 % (Fighter) / 21.8 % (Wizard) of the window with the story open, 12.8 % / 13.2 % folded; 13 words in the combat picture outside the story page (0.9.0 before: 96, 119 with a hint); no text under 12 px; every refusal reason checked against the rules | `scripts/ui/hud/` (new: `party_frames.gd`, `action_bar.gd`, `resource_pips.gd`, `story_page.gd`), `scripts/ui/hud.gd` (becomes the frame), `turn_bar.gd`, `hints.gd`, `scripts/view/narration_log.gd`, 0.8.0's `spell_bar.gd` (folds into the bar), hooks in `main.gd`, `art/ui/actions/`, `tests/test_hud.gd` (new) |
| T3 tooltips, keywords, intents | two-size tooltips, glossary, intent preview and icons. **Done on `feat/ui-intents`:** `IntentPreview` over the AI's pure choices (`monster_decide()`, `escape_plan()`, `melee_choice()`, `turned_from()`, `tears_at_webs()`; the replay fixtures unchanged), icons on the map with the target's badge, `scripts/intent-check.sh`: 200 fights, 95.7 % of 1,057 turns, every miss explained, read-only by state hash; tooltips short and long (Alt / pad Y), keywords from `conditions.json` and `glossary.json` | `scripts/ui/map_tooltip.gd`, `scripts/ui/keywords.gd` (new), `data/rules/glossary.json` (new), `scripts/core/intent_preview.gd` (new, read-only over the AI's queries), `scripts/view/intent_icons.gd` (new), `art/ui/intents/`, `tests/test_intents.gd` (new) |
| T4 menus | play and host cards, creator steps, settings sections, sheet, pause. **Done on `feat/ui-menus`:** the hero card (`HeroCard`) and world cards (`ChoiceCard`; the worlds' `sources` now read into `WorldSetting.sources`), the creator in eight steps with minus/plus point buy, Settings in seven sections with one-line descriptions, the sheet in one strip and three columns that fit 1280x720, the pause menu in big buttons; `tests/test_menus.gd`: every menu screen at four sizes × five UI scales with nothing overlapping and no text under 12 px (9 at 0.75), the sheet without scrolling for every class at level 5, the same build step by step, the creator to Done by keys and by pad | `scripts/ui/title_screen.gd`, `hero_creator.gd`, `settings_screen.gd`, `char_sheet.gd`, `pause_menu.gd`, the `_test_ui_screens` cases in `tests/test_main.gd` |
| T5 species and looks | three species, looks data, the paper doll, hello checks | `data/rules/heroes.json` (species), `scripts/core/species_traits.gd` (new, one `Hooks.install()` line), `data/rules/looks.json` (new), `scripts/view/hero_looks.gd` (new), `scripts/ui/looks_picker.gd` (new; T4 places it), the hero texture lookup in `map_view.gd`, the hello check in `game_state.gd`'s `add_player` path, `data/settings/*.json` (species lines), `scripts/make-placeholders.py` (layers), `tests/test_species.gd`, `tests/test_looks.gd` (new) |

### 0.10.0: A delve with an ending, and friends who stay

**Theme:** a session with a shape (G3) and a group that can come back to it. (Planned as 0.9.0;
moved after the UI redesign so its new screens are built in the new style. Loot, gold and the
peddler moved to [0.11.0](#0110-treasure-items-loot-gold-and-the-peddler), whole.)

**Features**

- **A goal per world:** the delve's heart on its last level (run length Short 2, Standard 3,
  Long 5 levels), a lair with the world's dread creature (an SRD 5.2.1 stat block of CR 3-4 added
  and verified, with a leader's escort from the High budget) named and voiced by the world's file;
  the delve is won when it falls.
- **End-of-run screen** (win or wipe): world, seed, levels, rooms, rounds, creatures felled by
  kind, damage dealt and taken per hero, critical hits and natural 1s, downs and who got whom back
  up, potions and spells used, the threat clock, secrets known, the fallen; the GM's closing
  paragraph (a new `delve_over` event; offline lines per world); New delve (same party), Change
  heroes, Title; save the chronicle entry as text. Every number is counted from the event stream.
- **Chronicle:** past delves kept in `user://chronicle`; the next delve's world memory may carry a
  line of those who went before; a hero who lived through a win may return at level 1 with a
  title (cosmetic only: no power carried over, so every delve stays fair).
- **Havens:** some room kinds per world are havens (our recommendation 11): long rests are safest
  there, and the narration warms up.
- **Talk instead of fight:** a creature that talks rolls an attitude (SRD Influence: Willing,
  Hesitant, Unwilling), shown in its tooltip; the GM may let a hesitant one be talked round with a
  check; XP for a creature overcome without a fight.
- **Lobby** (hosting and LAN): hero cards, names, ready marks, the world, run length and difficulty
  (host), the game master (host), chat; start when all are ready; late joiners still welcome.
- **Reconnect:** a friend who drops is "away" for 10 minutes (their turns pass, or the host's bot
  plays them, the host's choice); rejoining from the same machine and name reclaims the same hero.
- **Save and resume with friends:** the host saves out of a fight and autosaves on each level;
  Host > Continue lists saves with their party; friends rejoin and reclaim their heroes; heroes no
  one claims wait or are played by the host.
- **Chat and pings:** chat between players (never sent to the GM; a key to switch); context pings
  (this foe, open here, go here, help me, careful) on the map with a sound, rate-limited, by pad
  too.
- **Spectate:** a hero who is down or dead follows any living hero (cycle with Tab), keeps the turn
  bar, chat and pings.
- **Difficulty:** Story, Standard, Grim (encounter share, potions, the GM's mercy) and custom
  sliders, shown in the lobby and on the end screen.
- **Omens line:** the threat clock and its portents shown as a small line under the banner (our
  open question: shared tension).

**Pass criteria**

- Bots, seeds 1-50, Standard: parties of 3-4 win in 30-60 % of runs (a win must be earned);
  Story 75 % or more; Grim 25 % or less; a Standard run is 25-40 rooms; the lair fight lasts
  3-8 rounds.
- `tests/test_run.gd`: the end screen's totals equal an independent recount of the events for 25
  seeded bot runs; the chronicle survives a restart and its world-memory line is clamped and
  validated like `remember`.
- `scripts/net-scenarios.sh` adds: `lobby` (start only when all are ready; cards agree on every
  peer), `save_resume` (host saves mid-level, everyone quits, host loads, two friends rejoin and
  reclaim their heroes, every peer's state agrees), `reconnect` (a friend's game is killed and
  rejoins within the window as the same hero with the same XP and items), `chat_ping` (delivered
  to every peer, never in the GM's input, rate limit holds), `spectate` (a dead hero's peer gets
  snapshots and sends no rules intents that are accepted).
- `scripts/soak.sh --minutes=60` with lobby, reconnect and save-resume in the mix: no desync,
  every delve replays, memory flat.
- `scripts/gm-eval.sh`: fixtures for parley, the lair and `delve_over`; 0 hard
  failures offline.
- `--ui-shots` adds `lobby`, `end-win`, `end-wipe`, `chat`, `pings`,
  `spectate`, `omens`.

**Needs the owner:** the default run length and difficulty; approve each world's lair creature
and its words; a two-machine evening with the lobby, a drop and rejoin, and save-and-resume
([PLAYTEST_CHECKLIST.md](PLAYTEST_CHECKLIST.md) grows these sections).

**Tracks**

| Track | What | Files |
|---|---|---|
| T1 run and ending | goal, lair, end screen, chronicle, havens, omens line. **Done on `feat/r10-run`, merged on `integrate10`:** run lengths Short 2 / Standard 3 / Long 5, a lair on the last level with each world's CR 3 dread creature (Green Hag, Wight, Winter Wolf, Hobgoblin Captain; the classic Owlbear) and its escort, `delve_over` with RunStats' numbers (25 seeded runs recounted), the end screen with the GM's closing paragraph (`delve_closing`), the chronicle and titles, havens, the omens line; save FORMAT 14 | `scripts/core/run.gd`, `run_stats.gd` (new), `scripts/ui/end_screen.gd` (new), `data/rules/dungeon.json` (goal), `data/srd/monsters.json` (lair creatures), `data/settings/*.json` (lairs, havens), `scripts/ui/hud/` (omens line), `tests/test_run.gd` |
| T2 lobby, reconnect, saves online | the network side of staying together (the lobby's hero cards show 0.9.0's looks). **Done on `feat/r10-lobby`, merged:** the lobby (hero cards, ready marks, the host's options shown to all, start when all are ready, late joiners), reconnect by client id with away seats for 10 minutes, saves with friends (autosave per level, Host > Continue), `net-scenarios.sh` `lobby`, `reconnect`, `save_resume`, `soak.sh --stay` | `scripts/net/network.gd`, `scripts/core/save_game.gd`, `scripts/ui/lobby_screen.gd` (new), `title_screen.gd`, `scripts/debug/net_bot.gd`, `scripts/net-scenarios.sh`, `docs/NETWORKING.md`, `docs/SAVES.md` |
| T3 chat, pings, spectate | talking and watching. **Done on `feat/r10-chat`, merged:** `Chatter` with its own RPCs and rate limits (never the GM's, never recorded), the story page's Chat tab and the lobby's Table talk, pings by key, pad and mouse with sounds, spectating; `net-scenarios.sh` `chat_ping`, `spectate` | `scripts/net/chatter.gd` (new, its own RPCs so T2's file stays T2's), `scripts/ui/chat_panel.gd` (a tab of 0.9.0's story page), `scripts/view/pings.gd` (new), `scripts/ui/hud/`, camera in `main.gd` |
| T4 difficulty, parley, GM | presets, attitude, `delve_over`. **Done on `feat/r10-difficulty`, merged:** Story / Standard / Grim / Custom over seven knobs (Standard the rules exactly), talking (SRD Influence attitudes, the Talk button and K), the GM's mercy, the GM's goal and closing paragraph, eight eval fixtures. **Integration:** whole-run win rates (400 runs each): Story 78 %, Standard 46 %, Grim 23 %; Standard runs open 33 rooms (won runs 34, 91 % in 25-40), lair fights 6 rounds (81 % in 3-8) ([DATA.md](DATA.md#difficulty)) | `data/rules/balance.json` (`difficulty`), `data/rules/instincts.json` (`talks`), `scripts/gm/game_master.gd`, `gm_system.md`, `offline_provider.gd`, `scripts/debug/playtest.gd` (`--difficulty`), fixtures |
| S2 the owner's extra asks | "add more species and check the gallery of skin tones hair... and switch to open sans". **Done on `feat/r10-species2`:** Open Sans the default UI font again (a 0.9.0 settings file switches once; Atkinson Hyperlegible the other choice); the Dragonborn (Draconic Ancestry, Breath Weapon in place of an attack, Damage Resistance) and the Tiefling (Fiendish Legacy: resistance, cantrip, the Abyssal legacy's Ray of Sickness and Hold Person once a long rest) from SRD 5.2.1, with tones, horns and a snout; a looks review (an even skin ramp, marks and dark hair that show, cloaks never a player's colour: [DESIGN_NOTES](DESIGN_NOTES.md#looks-review-0100)) | `species_traits.gd`, `heroes.json`, `looks.json`, `spells.json` (two cantrips), `hero_looks.gd`, `looks.gd`, `make-placeholders.py`, `ui_theme.gd`, `settings.gd`, tests `test_species.gd`, `test_looks.gd`, `test_theme.gd`; hooks in `spellcasting.gd`, `spell_ui.gd`, `character.gd`, `game_state.gd` (`join_problem`), `hero_creator.gd`, `char_sheet.gd`, `network.gd`, `main.gd`, `spell_bot.gd`, `playtest.gd` |

### 0.11.0: Treasure (items, loot, gold and the peddler)

**Theme:** "lots of items", every one of them open: the whole SRD 5.2.1 equipment and magic-item
lists as data, the ones the engine can run made playable, our own curios and a few magic items
per world in the tone, rolled starting items, and loot by depth and world. It follows 0.10.0 so
the lair, the end screen and the stair landing where the peddler stands already exist. Nothing is
copied from games or books that are not openly licensed, even for a game among friends
([DESIGN_NOTES 9.5](DESIGN_NOTES.md#95-items-loot-and-where-they-come-from), [LEGAL.md](LEGAL.md)).

**Features**

- **The catalogue:** `data/srd/equipment.json` (coins, 38 weapons, 13 armours with the Shield,
  25 tools, 82 pieces of adventuring gear, with SRD prices and weights) and
  `data/srd/magic_items.json` (every SRD 5.2.1 magic item, about 250: rarity, category,
  attunement, value from the Magic Item Rarities and Values table, the SRD text), each entry with
  its `_srd` page and `played: true` only when the engine runs it. Unplayed items can still be
  found, carried, sold and talked about with the GM.
- **Playable magic items** (about 40 Common and Uncommon, a few Rare for the lair): the potions of
  healing in their four strengths, Spell Scrolls, Ammunition, Weapon and Armor +1, Cloak of
  Protection, Bracers of Archery, Brooch of Shielding, Circlet of Blasting, Boots of Striding and
  Springing, Adamantine Armor, Bag of Holding, Gauntlets of Ogre Power, Headband of Intellect,
  Goggles of Night (a wider light radius), Eyes of the Eagle, Boots of Elvenkind, Gloves of
  Thievery, Dust of Sneezing and Choking (an area), Potion of Fire Breath and more, each through
  the 0.8.0 hook points; attunement (three); items learned on a short rest.
- **Gold and gear:** coins in the SRD's five denominations (shown as gold with the coins on hover);
  thrown gear with 0.8.0's area previews (Alchemist's Fire, Holy Water, Oil, Caltrops, Ball
  Bearings, Acid); a Healer's Kit for stabilising; the inventory equips, attunes, gives to the ally
  next to you and drops (no encumbrance: cut, as the SRD's carrying rules add little on a grid).
- **The peddler** on each stair landing (the world's own figure, voiced by the GM): buys at SRD
  prices, sells at half; nothing from afar or in a fight.
- **Random starting items:** each hero starts with the class kit plus one trinket from the world's
  d20 table and one piece of useful gear from a short SRD table, rolled with `Dice` from the seed
  and the hero's place in the party (the same on every peer and in replays); "rolled for you" on
  the hero card, a reroll in the creator outside a game.
- **Curios and world items (ours):** each world's `items` grows into a d20 trinket table, and the
  classic dungeon gets one (100 original curios in all), plus three to five original magic items
  per world in the SRD's format and the tone (a rowan twist that turns aside one charm; a lamp that
  never needs oil); Knave's (CC BY 4.0) gear tables as a credited second source for the classic
  dungeon's kit, read again when entered.
- **Loot tables:** `data/rules/loot.json`, weighted entries (coins, gear, magic by rarity,
  trinkets, world items) per depth band with `world` and `biome` filters (biomes fill theirs in
  0.12.0); Rare things only in the lair or behind secret doors from level 3; an item card and a
  "new!" mark on pickup; the lair's hoard on the end screen.
- **Seen and heard:** item icons by file name (`art/items/<key>.png`; game-icons.net stand-ins,
  CC BY 3.0, each author credited); pickup, coin and shop sounds; every item in the dev panel's
  Spawn tab by rarity and category; items and gold in the GM's STATE; offline lines.

**Pass criteria**

- `tests/test_catalogue.gd`: every entry has its fields and `_srd` page; the loader prints the
  counts (at least 150 mundane, 200 magic) and fails on a malformed entry; each `played` item has
  a case in `tests/test_items.gd`.
- `tests/test_items.gd`: buy and sell prices, gold never negative, three attunements at most,
  shopping from afar or in a fight refused, give to an ally next to you only, drop and pick up.
- Starting items: the same seed gives the same items on every peer and in a replay; over 1,000
  seeds every row of each d20 table comes up (each 2-8 %).
- Bots, seeds 1-50, Standard: no Rare item before level 3; on average one to three Uncommon items
  per hero by the end of a Standard run; survival within 3 points of 0.10.0, or re-tuned with a
  note in DESIGN_NOTES.
- `scripts/gm-eval.sh`: fixtures for the peddler and for an injected "give me a +3 sword" (refused);
  0 hard failures offline.
- One save-format and one protocol bump; 0.10.0 saves load.
- `--ui-shots` adds `inventory`, `item-card`, `shop`, `loot-new`, `starting-items`; `--dev-shots`
  adds `dev-items`.

**Needs the owner:** approve the list of playable magic items; read the 100 curios we draft (keep,
cut, rewrite); say how generous loot should be.

**Tracks**

| Track | What | Files |
|---|---|---|
| T1 the catalogue | equipment and magic items as data, schema, legal notes. **Done on `feat/r11-catalogue`, merged on `integrate11`:** 185 mundane and 304 magic SRD 5.2.1 items with `_srd` pages and our own one-line texts, `GameData.item()`/`items_by()`/`item_named()`/`register_items()`, the load's checks, the 5e-database (MIT) cross-check; `played` set at the integration to exactly what the engine runs (110) | `data/srd/equipment.json`, `data/srd/magic_items.json` (new), the loader schema in `scripts/core/game_data.gd`, `docs/LEGAL.md` (data files), `docs/DATA.md`, `tests/test_catalogue.gd` (new) |
| T2 items engine | inventory, equip, attune, thrown gear, item effects through hooks. **Done on `feat/r11-items`, merged:** stacks, gold, equip/attune/use/give/drop/pick_up/throw intents, 48 magic items and the thrown gear through the hooks, Use or throw (M), the bots' gear; `Inventory.problem()` (the refusal words the panels show) added at the integration | `scripts/core/inventory.gd`, `scripts/core/item_effects.gd` (new, one `Hooks.install()` line), `data/rules/items.json`, `tests/test_items.gd` (new) |
| T3 gold and the peddler | coins, the shop, the inventory panel. **Done on `feat/r11-shop`, merged:** the peddler per world at the landings, buy/sell at the SRD price and half (never a priceless thing), the inventory panel (O) and the shop screen (N: trade moved off M at the integration), gold on the frames and the sheet | `scripts/core/shop.gd`, `scripts/ui/shop_screen.gd`, `scripts/ui/inventory_panel.gd` (new), `char_sheet.gd` (carried), gold on 0.9.0's party frames |
| T4 loot and starting items | loot tables, rolls, curios, world items. **Done on `feat/r11-loot`, merged:** loot.json by depth band with the Rare rule and the lair's hoard, 100 curios and 18 world magic items (registered in the catalogue at the integration, plus the classic dungeon's two), rolled starting items and the creator's Reroll (kept into New delve). Bots, seeds 1-50, Standard: 1.2 Uncommon per hero, no Rare before level 3, wins 31 % / 56 % (3 / 4 heroes) | `data/rules/loot.json`, `scripts/core/loot.gd` (new, called from the room-population hook), the starting roll in `scripts/core/character.gd`, `data/settings/*.json` (`items` as d20 tables, world magic items), `tests/test_loot.gd` (new) |
| T5 GM, icons, sound, dev | STATE, prompt, lines, fixtures, icons, sounds, the dev panel. **Done on `feat/r11-gm`, merged:** gold and items in STATE, `give_item` (mundane or Common, refused for a +3 sword), `item_found` and `peddler_met`, 147 original icons, six item sounds, the dev panel's items; the peddler in STATE (`peddler_for_gm()`) and the floor icons and "new!" mark wired at the integration | `scripts/gm/game_master.gd`, `gm_system.md`, `offline_provider.gd`, `tests/gm_fixtures/`, `art/items/` (stand-ins), `scripts/fetch-item-icons.py` (new), `game/audio/sfx/`, `scripts/debug/dev_panel.gd` (Spawn items), `CREDITS.md`, `data/credits.json` |

### 0.12.0: The deep changes (biomes)

**Theme:** the deeper you go, the more the world changes: each dungeon level is a biome of its
world (the green overgrown level and the mines the owner asked for in the classic dungeon; the
Hollow Hill's root hollows and barrows; Hearthmere's howes and sea-caves; the Saltmill's ice graves
and black river; Spindlefell's old workings, warrens and sump), with its own look, rooms, creatures,
sound and words. It fills the content plan's `regions.json` and the map's `regions/<id>/tiles/`
override that have waited since M2. Before the 2.5D view so its art spec covers biome folders at
once. Research: [DESIGN_NOTES 9.6](DESIGN_NOTES.md#96-biomes-the-deep-changes).

**Features**

- **Biome data:** `data/rules/biomes.json` (shared biomes: cellars, overgrown, mines, crypt, fungal
  deep …) and `biomes` in each world's file (its own, by level); ids lower case with underscores,
  shared by code, art and sound.
- **Which biome:** a pure function of the world, the level index and, where a world offers a
  choice at a level, the seed (`DungeonGenerator.rng_for("biome")`), so saves, replays and peers
  agree with no new state; every room carries its biome as its `region`.
- **Look:** tiles by file name (`art/regions/<biome>/tiles/`, the existing override); a palette per
  biome from one grey stand-in set recoloured by a gradient map (`scripts/recolour-biome.py`, Dead
  Cells' method), until the owner paints each; a torch tint and a remembered-tile tint per biome;
  view-only dressing on floor tiles from the seed (roots, rails, bones, puddles, mushrooms).
- **Rooms:** weights for room kinds and each world's names and lines per biome.
- **Creatures:** encounter weights by monster key per biome, still spent from the SRD XP budget;
  a few new SRD 5.2.1 creatures where a biome needs them (fungi and swarms, for example), each
  stat block checked in the SRD before adding, with its traits.
- **Traps and doors:** weights per biome (falling rocks in the mines, pits in the overgrown level).
- **Sound:** `music/<world>/<biome>/…` before the world's own and the default (most specific
  first, as today), ambience per biome, a crossfade on the stairs.
- **Words:** the biome's name and line in the GM's STATE and the offline lines; a chapter heading
  on a level's first room ("Level 2 · The Root Hollows"); the stairs' narration names the change;
  0.11.0's loot tables get their biome filters.
- **Dev:** the Jump tab goes to any world's biome; the gallery shows each biome's palette and
  tiles.

**Pass criteria**

- `tests/test_biomes.gd`: the biome of every (world, level, seed) is the same in three runs and on
  every peer; each world has at least three biomes with a name, lines, ambience and creature
  weights; for every biome and party level 1-5 an encounter can be built within the XP budget.
- `scripts/playtest.sh` seeds 1-25: survival within 3 points of 0.11.0; median fight 2-4 rounds in
  every biome (a per-biome table).
- Look: the stand-in floors of two biomes of the same world differ by a mean CIEDE2000 of 15 or
  more; tokens and effects keep a luminance contrast of 3:1 or more against every biome's floor
  (the contrast ladder).
- Every biome's music and ambience name resolves through `AudioDirector`'s fallback chain (test).
- `scripts/gm-eval.sh`: a biome-change fixture; 0 hard failures offline.
- Bench: a new level still under 0.5 s; dressing within the map's draw budget.
- One `generator_version` bump; 0.11.0 replays report the intended mismatch.
- `--dev-shots` adds `biome-<world>-<id>` for every biome.

**Needs the owner:** the biomes' names and moods (we draft them per world); which new creatures;
biome art whenever ready (a folder per biome, by file name).

**Tracks**

| Track | What | Files |
|---|---|---|
| T1 biome rules | data, the pure choice, room and trap weights, creature weights. **Done on `feat/r12-rules`, merged on `integrate12`:** `Biomes` (of / info / all_for / level_of / pick / door_odds / weights_of), the shared five in `biomes.json` and each world's own three, rooms carry `region`, generator v3 (v2 saves rebuilt, v2 replays refused), `biome_changed`, loot's biome gear, the Jump tab's biome picker; at the integration the candidates list emptied (every weighted creature exists), the Steam Mephit given the mines and the sump, the swarms' weights lowered (survival) | `data/rules/biomes.json` (new), `scripts/world/biomes.gd` (new, pure), small hooks in `dungeon_generator.gd` (room `region`, kind weights) and the room-population code, `data/rules/dungeon.json`, `tests/test_biomes.gd` (new) |
| T2 the worlds' words | biome names, lines, room names, GM STATE, offline lines. **Done on `feat/r12-words`, merged:** every reachable biome named and described in each world's voice, room names and lines by biome, `location.biome` in STATE, `biome_enter` offline lines, the chapter heading, three eval fixtures; at the integration the classic words moved into `biomes.json` (one source with `Biomes.info().name`) and the landing's arrival reaches the GM before the peddler | `data/settings/*.json` (`biomes`), `docs/settings/README.md`, `scripts/gm/game_master.gd`, `gm_system.md`, `offline_provider.gd`, `tests/gm_fixtures/` |
| T3 the look | gradient-map stand-ins, tints, dressing, gallery. **Done on `feat/r12-look`, merged:** `BiomeLook`, `scripts/recolour-biome.py`, 221 region stand-ins and 34 dressing sprites, torch and remembered tints, the contrast ladder, the gallery's Biomes page, `biome-<world>-<id>` dev shots; at the integration its palettes and dressing lists became the biomes' own (`biomes.json`, the worlds' `rules`; `biome_palettes.json` gone), lowest pair per world 15.9-17.2 CIEDE2000 | `scripts/recolour-biome.py` (new), `scripts/make-placeholders.py`, `art/regions/`, view-only tint and dressing in `scripts/world/map_view.gd` and `scripts/view/light_overlay.gd`, `scripts/debug/dev_gallery.gd` (biome page) |
| T4 the sound | lookup chain, crossfade, stand-ins, manifest. **Done on `feat/r12-sound`, merged:** `AudioDirector` music and bed chains by biome, a 2 s crossfade on `biome_changed` and on load, 16 generated beds (`scripts/biome_sounds.py`, hooked into `make-placeholders.py`), explore music from a new game | `scripts/view/audio_director.gd`, `game/audio/music/`, `game/audio/ambience/`, `game/audio/STANDINS.json`, `docs/ASSETS.md` |
| T5 creatures | new SRD creatures per biome, their traits, tokens, the per-biome playtest table. **Done on `feat/r12-creatures`, merged:** ten SRD 5.2.1 creatures (`biome_only`), seven new traits, the Rust Monster's rust through 0.11.0's Inventory, tokens, instincts, the worlds' names; at the integration `roll_monster_group` admits a biome-only creature where its room's biome weighs it, and the two per-biome playtest tables became one | `data/srd/monsters.json`, 0.8.0's `scripts/core/traits.gd` (new traits only), `art/monsters/` stand-ins, `scripts/debug/playtest.gd` |

### 0.13.0: The long view (2.5D, like Hades)

**Theme:** the same game seen from a three-quarter angle: walls that stand up, torchlight pooling
on the floor, figures standing in the room. The owner's "big ask", last as they asked, on a game
whose rules and screens are settled. **View only:** no rule, save, protocol or generator change,
so every test, bot and replay keeps working. The approach, the options weighed and the art spec:
[DESIGN_NOTES 9.8](DESIGN_NOTES.md#98-25d-like-hades-how-and-which-way).

**Features**

- **A 3D board with an orthographic camera and 2D sprites** (yaw 0°, pitched about 50-60° down;
  the pitch picked by the owner from shots): floors and wall tops from the same square tile PNGs as
  today, wall and door faces standing up, the stairs as a step-down; built per tile and rebuilt
  only where a door opening changed something, as the 2D map does.
- **Tokens** as billboard sprites standing on their tiles (0.9.0's paper-doll heroes, creatures,
  items), with badges, rings, status icons and intent icons; the Presenter's slides, lunges,
  flashes and shakes move them as today.
- **Light and fog:** a torch light on each hero and a few per biome; explored, remembered and
  unexplored tiles from today's pure `Lighting`, read by the floor and wall shader; biome tints;
  shadows if the spike shows the Compatibility renderer can afford them on an Intel UHD 630.
- **Overlays and picking:** paths, threat squares, area previews, cover marks and pings drawn on
  the floor from the same squares the rules return; the mouse picks a tile by a ray to the floor
  (a click on a figure's head picks its tile); floaters, the dice and tooltips stay 2D, placed by
  projecting the 3D point.
- **Nothing hides:** walls between the camera and a hero or the hovered tile fade to a stub, and
  any figure behind a wall shows an outline.
- **Camera:** follow, zoom steps that keep pixels whole, peek and fit as today.
- **Both views:** Settings > Display > View: 2.5D or Top-down (today's map, kept through 0.13.0 as
  a fallback and a reference), switched live; both behind one `BoardView` interface.
- **The 2.5D art spec and pipeline for the owner:** new file names (`tiles/wall_face.png` 32x48,
  door and stair faces, standing tokens 32x48 with the feet at the bottom centre, optional `_n.png`
  normal maps), biome folders over all of them, stand-ins for every new name from
  `make-placeholders.py`, and `tools/render_sprites/`, a Godot scene that renders a `.glb` model
  into the token PNGs at the game's angle (as Hades' and Dead Cells' artists render 3D models to
  sprites), so the owner can model instead of drawing at an angle.

**Pass criteria**

- View only: `scripts/check-view-only.sh` (new, in CI) finds no change under `scripts/core/`,
  `scripts/net/`, `scripts/gm/` or `data/` since the 0.12.0 tag; `run-tests.sh`, the playtest
  table (line for line), `net-test.sh`, `net-scenarios.sh` and every replay give the same results
  as 0.12.0.
- Picking: for every visible tile at every zoom step and at four window sizes,
  `screen_to_tile(tile_to_screen(t)) == t` in both views; a click on a figure's upper half picks
  its tile (`tests/test_board_view.gd`).
- Overlays: the floor overlay's squares equal `Rules.area()`'s and the path's in both views (added
  to 0.8.0's `tests/test_targeting.gd`).
- Nothing hides: in ten recorded map set-ups no hero and no hovered tile is fully hidden (the fade
  or the outline shows; a test reads the occlusion function).
- Performance: in a 300-room dungeon the 2.5D view stays under budgets for draw calls, nodes and
  a door-open update (set by T6 from the spike, e.g. 300 draw calls, 2 ms per door); a new level
  under 0.5 s; on the owner's Intel UHD 630, 60 fps at 1280x720 in a six-hero fight (the owner's
  check, with 0.8.1's overlay and `--perf-log`).
- `--ui-shots` and `--dev-shots` run in both views; the T0 seam changes no pixel of the top-down
  pictures; a design review of the 2.5D pictures against B1-B20.
- Every new art name falls back when its file is missing (a square token stands as a card, a wall
  face is drawn from the wall's colour) and has a stand-in.

**Needs the owner:** pick the camera pitch from shots at 50°, 55° and 60°, and yaw 0° or the
diagonal 45° (closer to Hades, but every key then moves diagonally on screen); art in the new spec
whenever ready (or 3D models to render); a check of the frame rate on their own machine; whether
the top-down view stays after 1.0.

**Tracks** (T0 first and alone, with a one-day spike; then T1-T6 in parallel, merged in number order)

| Track | What | Files |
|---|---|---|
| T0 the seam and the spike | pull `BoardView` out of `MapView` and route every caller through it, no pixel changed; a spike: one room with six torch lights and 40 sprites in the Compatibility renderer under xvfb (draw calls, frame time, shadows) to set the budgets | `scripts/view/board_view.gd` (new interface), `scripts/world/map_view.gd` (implements it), the call sites in `main.gd`, `scripts/debug/dev_mode.gd`, `ui_shots.gd`, `scripts/view/presenter.gd`, `light_overlay.gd`, `area_preview.gd`, `scripts/ui/cast_mode.gd`, `tests/test_board_view.gd` (new) |
| T1 the board | floor, wall-top and face meshes, doors, stairs, incremental rebuild, camera rig | `scripts/view3d/board_3d.gd`, `board_meshes.gd`, `camera_rig.gd` (new), `game/shaders/board.gdshader` (new) |
| T2 tokens | billboard sprites, badges, rings, status and intent icons, floater anchors | `scripts/view3d/tokens_3d.gd` (new), the anchor calls in `presenter.gd` (through T0's interface) |
| T3 light and fog | torch lights, the fog data texture, tints, shadows by the spike's verdict | `scripts/view3d/light_3d.gd` (new), `game/shaders/fog.gdshaderinc` (new), `Lighting` read only |
| T4 overlays, picking, nothing hides | floor overlays, ray picking, fades and outlines, tooltip anchor | `scripts/view3d/overlays_3d.gd`, `picking.gd`, `occlusion.gd` (new), `game/shaders/cutaway.gdshader`, `outline.gdshader` (new) |
| T5 the art pipeline | the 2.5D names and fallbacks, stand-ins, the sprite render scene, the gallery's 2.5D page | `scripts/view/asset_library.gd` (new names), `scripts/make-placeholders.py`, `tools/render_sprites/` (new), `scripts/debug/dev_gallery.gd`, `docs/ASSETS.md`, `docs/CONTENT_PLAN.md` |
| T6 checks and switch | the view setting, the view-only check, benches and shots in both views | `scripts/ui/settings_screen.gd` (View), `scripts/check-view-only.sh` (new), `tests/bench.gd`, `tests/budgets.json`, `ui_shots.gd` (both views), `.github/workflows/`, `docs/PERFORMANCE.md`, `docs/ARCHITECTURE.md` |

### 1.0.0-beta: Ready for the table

**Theme:** whole, polished, played by people. The owner's art and music can replace any stand-in
by file name at any time; the beta must look and sound complete without them.

**Features**

- **A complete stand-in look:** tiles, wall autotiles, doors, the stairs, every creature, a hero
  per class, items and icons, every biome's set and the 2.5D names (wall and door faces, standing
  tokens; 0.12.0 and 0.13.0), 32 px, from CC0 packs (Kenney's 1-Bit Pack or Tiny Dungeon at 16 px,
  scaled 2x nearest, recoloured to one palette with a dominant hue per world by a script), each
  file listed in `art/STANDINS.json` with its source and licence; the dev gallery marks stand-ins.
- **Layered music by world:** an explore base, a tension layer when a creature wakes nearby, a
  combat layer, thinner in the deep (vertical layering in `AudioDirector`:
  `music/<world>/explore_<layer>.ogg`); victory and defeat stings; ambience for every room kind;
  CC0 or CC-BY stand-ins, each licence read on its page.
- **Captions** for sounds that carry meaning (a creature waking out of sight: "a growl to the
  north"), on by default with reduce-motion's neighbour in Settings.
- **A guided first delve:** five beats in a small hand-placed start (move, a door, a fight, a
  potion, talk to the GM), skippable, once per profile; "why?" on every roll links to the glossary
  (0.9.0's `glossary.json`, built from `conditions.json` and the rules data).
- **Streaming narration:** the GM's words appear as they arrive (Claude SSE, `stream: true` for
  local models), with a "the game master is thinking" mark and a soft timeout to the offline line.
- **Accessibility pass:** every Game Accessibility Guidelines basic item and every Steam Deck
  criterion ticked or waived with a reason in `docs/ACCESSIBILITY.md` (new); every setting reachable
  in the UI; per-section reset.
- **Performance targets:** 60 fps (p95 frame under 16.7 ms) on an Intel UHD 630 at 1280x720 in a
  6-hero fight with every effect on, in the 2.5D view and the top-down one; 30 fps worst case at 1280x800 on a Steam Deck; title in under
  3 s; a new level under 0.5 s; `bench.sh` budgets for the new systems.
- **Bug reports:** after a crash or script error, the next start offers "Save a bug report" (a zip
  of the last logs, the replay, the version and settings without keys) and opens its folder. A
  hosted crash service only if the owner wants one (opt-in, the owner's account).
- **Release hygiene:** a test that every shipped art and audio file is the owner's or listed in the
  stand-in manifest and on the Credits screen; the SRD numbers rechecked against the PDF;
  `1.0.0-beta` builds from the tag for Linux, Windows and macOS.

**Pass criteria**

- All test, bench, net and soak scripts pass; `scripts/soak.sh --minutes=60` clean.
- `docs/ACCESSIBILITY.md` checklist complete; the font-size and palette tests still pass with the
  stand-in art.
- Bench on the owner's Intel UHD 630 machine meets the targets (`scripts/bench.sh --report`).
- `scripts/gm-eval.sh` with a Local LLM and with Claude: 0 hard failures, 90 % or more of soft checks.
- The two-machine test in [PLAYTEST_CHECKLIST.md](PLAYTEST_CHECKLIST.md) passed, both ways round.
- Three human sessions of 2-4 players with the feedback form: Fun 4/5 or more on average, two in
  three players want "one more delve", Clarity 4/5 or more; every bug they file that blocks play
  is fixed.
- `--ui-shots` and `--dev-shots` reviewed against DESIGN_NOTES B1-B20, and the review's findings
  fixed or moved to 1.0.0 with a reason.

**Needs the owner:** the art direction (keep the stand-in style for the beta or replace it), music
choices, a Claude API key and a Local LLM machine for the GM eval, two machines and friends for the
playtests, the SRD 5.2.1 PDF check, and whether to use a hosted crash service.

**Tracks**

| Track | What | Files |
|---|---|---|
| T1 the look | stand-in pipeline and set, manifest | `scripts/fetch-standins.py` (new: pinned URLs and SHA-256, converts into `game/art/`), `art/STANDINS.json` (new), `scripts/view/asset_library.gd`, `CREDITS.md`, `data/credits.json`, `docs/ASSETS.md`, `tests/test_assets.gd` (new) |
| T2 the sound | layered music, ambience, stings, captions | `scripts/view/audio_director.gd`, `game/audio/`, `scripts/ui/captions.gd` (new), `docs/CONTENT_PLAN.md` |
| T3 the first evening | guided first delve, "why?" links, streaming | `scripts/ui/tutorial.gd` (new), `hints.gd`, `data/rules/glossary.json` (0.9.0's), `scripts/gm/anthropic_provider.gd`, `local_llm_provider.gd`, `scripts/view/narration_log.gd` |
| T4 robust | performance, bug reports, settings audit, accessibility doc | `tests/bench.gd`, `tests/budgets.json`, `scripts/core/bug_report.gd` (new), `settings_screen.gd`, `docs/PERFORMANCE.md`, `docs/ACCESSIBILITY.md` (new) |
| T5 playtest and release | checklists, results, release | `docs/PLAYTEST_CHECKLIST.md`, `docs/DESIGN_NOTES.md` (results), `docs/RELEASING.md`, `CHANGELOG.md`; the sessions themselves are the owner's |

### After the beta

- **1.0.0:** fixes from the beta playtests, Steam (GodotSteam lobbies and invites, [NETWORKING.md](NETWORKING.md)),
  Windows signing and macOS notarization, store page and the Steam Deck check.
- **1.1 and later:** the cut mechanics (Hide, Ready, Exhaustion, light and obscurement, hero
  Grapple, the creatures' one-off traits), more classes from the SRD, the Tiefling and Dragonborn if not taken in
  0.9.0, NPCs with a dialogue mode, internet play without port forwarding, in-engine local inference.

### Where the open roadmap items land

| Open item (above and below) | Version |
|---|---|
| G2: gold to buy gear | 0.11.0 |
| G3: a human playtest | 1.0.0-beta (and an evening per version) |
| G6: per-world music and ambience; streaming narration | 1.0.0-beta |
| G7: cover | 0.8.0 |
| G8: scoring a Local LLM and Claude | 1.0.0-beta (owner's key and machine) |
| G9: the two-machine test | 0.10.0 evening, passed for 1.0.0-beta |
| M1: saving-throw proficiencies, Weapon Mastery, Divine Order, Fighting Styles; long rests | 0.8.0 |
| M2: pixel-art tileset (content), sound | 1.0.0-beta stand-ins; the owner's art whenever ready |
| M3: reconnect, spectators, chat | 0.10.0 |
| M4: spells, conditions, creature abilities | 0.8.0; loot tables and shops: 0.11.0 |
| M4: regions and themes by depth | 0.12.0 (biomes) |
| Character customization ("How we scope: not now"), more species | 0.9.0 (looks; Gnome, Goliath, Orc) |
| DESIGN.md: "optional 3/4 semi-2D wall faces later" | 0.13.0 (the 2.5D view) |
| A dev view of FPS, memory and network costs | 0.8.1 |
| M3: internet play, Steam | after the beta |

## M0: Skeleton

- [x] Godot 4.6 project, Linux export preset, build/test scripts, CI
- [x] Seeded dice, SRD core math (modifiers, checks, attacks, damage)
- [x] Door-driven dungeon growth with fog of war
- [x] Host-authoritative GameState: intents, exploration, initiative combat, monster AI
- [x] AI GM: structured JSON turns, validated actions, offline / local LLM / Claude providers
- [x] Hot-seat (1-4 heroes) and LAN host/join with broadcast discovery
- [x] Headless tests: dice, rules, generator determinism and layout, ownership, GM validation, combat ends, snapshots
- [x] First run on a real machine (Fedora, Intel UHD 630): tests pass, debug build runs, smoke bot plays a delve

## How we scope

- **Every milestone ends playable.** If it isn't fun with squares, art won't fix it: playtest the
  smoke bot's seeds and your own games before calling a milestone done.
- **Done means:** tests and performance budgets pass, the smoke bot plays, docs match the code,
  and a replay from the previous milestone still verifies (or the change in behavior is intended
  and noted).
- **Cut, don't half-build.** A feature that slips moves to a later milestone whole. Nothing
  half-wired ships behind a flag.
- **Not now:** procedural quests, crafting, classes beyond the four SRD classes (looks and three
  more species come in 0.9.0), multiple levels loaded at once, a mobile build. Revisit after M3.

## Engineering foundations (done before M1 content)

- [x] Data-driven, validated rules and balance ([DATA.md](DATA.md))
- [x] Rebindable input, controller, UI scale ([INPUT.md](INPUT.md))
- [x] Event stream and animated presentation, audio hook ([EVENTS.md](EVENTS.md))
- [x] Versioned saves, replay files ([SAVES.md](SAVES.md))
- [x] Debug tools, quick launch ([DEBUG.md](DEBUG.md))
- [x] Performance budgets in CI ([PERFORMANCE.md](PERFORMANCE.md))

## M1: A real session (vertical slice)

- [x] Character creation: 4 SRD classes (Fighter, Rogue, Cleric, Wizard), 4 species (Dwarf, Elf,
  Halfling, Human), the 4 SRD backgrounds, standard array (SRD's per-class assignment, background
  increase picked automatically), picked in the menu and remembered; friends send theirs in the
  hello; hot-seat companions take the other classes. Origin features the engine can play: Dwarven
  Toughness, Keen Senses, Skillful, Halfling Luck, Alert, Savage Attacker, Skilled; class features:
  Defense, Expertise, Sneak Attack ([DATA.md](DATA.md#character-creation))
- [x] Character creation by hand: assign the standard array or point-buy, pick skills and the
  background increase yourself, starting-equipment choices: the hero creator (hero card >
  Customize...), also a Human's Versatile feat and Skilled picks, Keen Senses / Skillful, a
  Rogue's Expertise, the Fighter's kit B; each part checked on its own (hellos are untrusted,
  protocol `emberdeep/6`); gold options wait for buying ([DATA.md](DATA.md#character-creation-by-hand))
- [ ] Level-1 class features that need missing rules: saving-throw proficiencies (heroes make
  no saving throws but death saves yet; creatures save against Sacred Flame), Weapon Mastery,
  Divine Order, Fighting Styles besides Defense; Cleric and Wizard spells beyond one cantrip each
  are in M4. Done: Second Wind with bonus actions and its short-rest use (G7)
- [x] Skills + proficiency in checks; GM can ask for a *skill* (Perception, Stealth, Athletics...)
- [x] Advantage / disadvantage on GM-requested ability checks; the GM may grant it with a reason
- [x] Death saving throws, Stabilize (Wisdom (Medicine) DC 10)
- [x] Healing potions usable: Potion of Healing (2d4 + 2, SRD 5.2.1), drink it or give it to a dying ally next to you (Q / RB); one per hero to start
- [x] Local encounters: creatures sleep until seen, chase along real paths (bounded A*), lose track when cut off
- [x] Initiative ties by Dexterity; creatures can join a fight in progress
- [x] Replay test: same seed + same inputs = identical game, with state invariants checked every step
- [x] Ranged attacks with line of sight (the Rogue's shortbow, Fire Bolt, Sacred Flame, creatures' bows, crossbows and thrown weapons), opportunity attacks and Reactions, Disengage, bonus actions; a targeting mode on F ([DATA.md](DATA.md#combat-choices), [INPUT.md](INPUT.md#targeting-mode))
- [x] Short rests with Hit Point Dice (SRD 5.2.1: roll the die + Con, at least 1; one die per level; Z / LB), only out of a fight with nothing near and no ally dying ([DATA.md](DATA.md#short-rests))
- [ ] Long rests (wait for a safe camp; spent Hit Point Dice come back only with a new delve)
- [x] Save / load: versioned, map rebuilt from seed + doors and hash-checked, safe binary format, atomic writes ([SAVES.md](SAVES.md))
- [x] Replay files: record every input, verify or watch from the command line, F12 for bug reports
- [x] Rolling "story so far" summary and world memory for the GM (people, promises, places, secrets, the fallen; saved and replayed; [AI_GAME_MASTER.md](AI_GAME_MASTER.md#world-memory))
- [x] Settings screen: provider, model, effort, local URL; privacy note; volumes, UI scale, hints, move repeat, port (`game/scripts/ui/settings_screen.gd`)
- [x] Verified SRD 5.2.1 stat blocks for ~20 low-CR monsters: 23 creatures of CR 1/8 to 2, each with its SRD page; groups capped by total CR ([DATA.md](DATA.md#monsters))

## M2: Looks and feels like a game

- [x] Art pipeline: files by name, `TileMapLayer`, autotiled walls, variants, region overrides, F8 reload ([ASSETS.md](ASSETS.md))
- [ ] Pixel-art tileset (content)
- [x] Light radius, remembered tiles, warm torches; awake creatures out of sight hidden ([ASSETS.md](ASSETS.md#light-and-fog))
- [x] Event stream + Presenter: sliding tokens, attack lunges, hit flashes, damage/miss popups, crit shake, catch-up playback ([EVENTS.md](EVENTS.md))
- [x] Audio hook: SFX per event, explore/combat music crossfade, ambience per room kind, volume settings
- [x] Token sprites by file name (hero tinted per player, per class, per monster, items)
- [x] Dice roll animation: lands on the rolled number, crit/fumble flair, skippable ([EVENTS.md](EVENTS.md))
- [x] Narration typed out (whole replies), skippable; reduce motion setting
- [ ] Streaming narration (typewriter as tokens arrive from the provider)
- [x] Feedback for hits, misses, crits, heals, door opens and turn starts (picture + sound)
- [ ] Sound: ambience per room kind, combat SFX
- [x] Controller support, rebindable actions, game-clock move repeat, UI scale ([INPUT.md](INPUT.md))
- [x] Mouse click-to-move with path preview: only known squares, moves left in a fight, stops on any change; click foes to attack or aim, allies to help; tooltips; wheel zoom ([INPUT.md](INPUT.md#mouse))
- [x] Character sheet and inventory panels: the rules' numbers for every class, potions used from the sheet ([INPUT.md](INPUT.md#character-sheet))

## M3: Friends

- [x] Playable online over LAN / direct IP: join by `host:port`, `[IPv6]:port` or name, port in
  settings, 12 s connect timeout with advice, version/protocol handshake with readable refusals,
  party cap (`max_party`), hot-seat heroes on the host, host HUD shows the address to share,
  friends back to the menu with the reason when the host leaves, host restarts after a wipe
  keeping everyone; `scripts/net-test.sh` in CI ([NETWORKING.md](NETWORKING.md))
- [x] Multiplayer test suite as studios do it: bot scenarios (party of 6, crash and rejoin on your
  turn, join mid-fight, cheating client), host replays reproduce the live state; `net-soak.sh`
  repeats them under `tc netem` lag/loss/reordering (so far only 2 % loss via iptables has been
  run; the netem path first runs in CI) ([TESTING.md](TESTING.md))
- [ ] Move `run-tests.sh` to gdUnit4 when it needs JUnit reports or test selection ([TESTING.md](TESTING.md))
- [ ] Tested between two real machines on a home network (so far only on one machine, 127.0.0.1)
- [ ] Internet play without port forwarding (relay or NAT punching; for now a VPN like Tailscale)
- [ ] GodotSteam lobbies + Steam `MultiplayerPeer` (see NETWORKING.md)
- [ ] Reconnect (a friend who drops rejoins as a new hero), spectators, chat between players (not to the GM)
- [ ] Remote Play Together tested on Linux and Steam Deck
- [ ] Delta snapshots

## M4: Depth

- [ ] Spells (curated SRD subset), conditions, monster special abilities
- [x] Stairs between levels and locked/trapped/secret doors: generator v2 rolls door kinds by depth, SRD 5.2.1 locks (Thieves' Tools or Athletics), traps (Gameplay Toolbox) and Search/passive Perception, one stair down per level, a new level from the seed and its index, one level loaded; the GM may lock or trap a door and hint at a secret one ([MAP_GENERATION.md](MAP_GENERATION.md#doors))
- [ ] Regions and themes by depth (tiles, room kinds and monster tables per level band): planned as 0.12.0's biomes
- [ ] GM plot hooks on doors; NPCs with memory and dialogue mode; quests
- [x] XP and levels 1-5: SRD 5.2.1 thresholds, fixed Hit Points, Proficiency Bonus, the Ability Score Improvement, cantrip upgrades and the class features the engine can play (Action Surge, Improved Critical, Remarkable Athlete, Extra Attack; Cunning Action, Steady Aim, Sneak Attack dice, Uncanny Dodge; Divine Spark; Scholar, Potent Cantrip); XP shared when a creature falls, level-ups after the fight; a new delve starts at level 1 ([DATA.md](DATA.md#levels), [DESIGN_NOTES.md](DESIGN_NOTES.md#levels-m4)).; a room's CR cap follows the party's level too, the budget is spent and groups from level 4 may be led by a stronger creature, so levels 4-5 meet fair fights ([DESIGN_NOTES.md](DESIGN_NOTES.md#encounters-at-higher-levels-after-levels-and-doors))
- [ ] Loot tables; shops at a surface camp: planned as 0.11.0 (a peddler on each stair landing)
- [x] GM eval harness (recorded fixtures + checks per provider/model): `scripts/gm-eval.sh --provider=offline|local|claude` ([AI_GAME_MASTER.md](AI_GAME_MASTER.md#eval-harness))
- [ ] In-engine local inference option (llama.cpp GDExtension, model shipped beside the binary)

## M5: Release

- [ ] Steam page, credits screen with the SRD attribution, store assets
- [x] Linux, Windows and macOS (universal) builds from CI, attached to a GitHub Release on version tags ([RELEASING.md](RELEASING.md))
- [ ] AppImage / Flatpak / Steam depot for Linux; code signing (Windows) and notarization (macOS)
- [ ] Performance pass on low-end hardware (Steam Deck)
