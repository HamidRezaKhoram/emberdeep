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
| G3 | A session with a shape | A bot party of 2-4 survives at least 8 rooms on most seeds; fights last 2-6 rounds; there is a way to recover (potions, short rest); a wipe feels earned, not random | checks met by the bot playtest (`scripts/playtest.sh`); encounters scale with party size (Unreleased: the SRD 5.2.1 XP budget per hero, [DATA.md](DATA.md#monsters)): 87 / 89 / 89% of 2 / 3 / 4-hero parties survive 8 rooms (0.4.0: 80 / 97 / 99%), two thirds of fights 2-6 rounds, median 3 rounds (4 for 4 heroes), short rests, early wipes 8 in 300 games ([DESIGN_NOTES.md](DESIGN_NOTES.md#balance-playtests-g3)); open: a human playtest, shorter fights for 4 heroes (G7) | | checks met by the bot playtest (`scripts/playtest.sh`), re-tuned with G7's combat choices (0.5.0): encounters spend the SRD 5.2.1 XP budget per hero ([DATA.md](DATA.md#monsters)); seeds 1-25: 85 / 91 / 92% of 2 / 3 / 4-hero parties survive 8 rooms (0.4.0: 80 / 97 / 99%), median fight 3 rounds (2 for pairs), 67 / 70 / 64% of fights 2-6 rounds, early wipes 9 in 300 games; holdout seeds 101-125: 82 / 96 / 95% ([DESIGN_NOTES.md](DESIGN_NOTES.md#encounters-and-combat-choices-together-re-tuned-after-both-landed)); short rests; open: a human playtest, 4-hero packs run long (12% 7+ rounds: mixed groups or fleeing packs, in code) |
| G4 | A world with a mood | Each delve picks one of the open settings (`game/data/settings/`); offline narration, room kinds and monster names follow it; the GM prompt carries the tone | done (0.4.0): World menu, Random from the seed, saves/replays/snapshots carry it, offline lines, prompt tone ([settings/README.md](settings/README.md)); playtest with a Local LLM and Claude open |
| G5 | Clear first five minutes | A title screen, a settings screen (GM provider, model, local URL, privacy note, volume, UI scale), first-run hints for move/attack/end turn/potion/talk, readable HUD that never overlaps | done (0.4.0): title, settings, Esc menu, hints and HUD in `game/scripts/ui/`; `_test_hud_layout` and `_test_ui_screens` check nothing overlaps at four window sizes and UI scales 0.75 to 2.0. Rebinding: Settings > Controls > Change controls… (Unreleased, 0.7.0), with button pictures for keyboard and pads |
| G6 | Game feel | Dice roll animation, narration typed out as it arrives, light radius and remembered tiles, hit/heal feedback, music and ambience per setting | mostly done (0.4.0): dice, typed narration, light and remembered tiles, feedback for hits/misses/crits/heals/doors/turns, reduce motion (Settings > Display) done; per-world music and ambience are looked up by file name (`music/<world>/`, `ambience/<world>/`, from G4) but the tracks themselves, and streaming the GM's tokens, are open |
| G7 | Combat with choices | Ranged attacks with line of sight, opportunity attacks, a class feature per class used in play (Second Wind, Sneak Attack, a cantrip-like attack) | checks met (0.5.0): SRD 5.2.1 ranged attacks (range, Disadvantage beyond normal range or with a foe within 5 ft, line of sight), opportunity attacks both ways with Reactions, Disengage, bonus actions (potions, Second Wind), the Rogue's shortbow with Sneak Attack, Fire Bolt and Sacred Flame, creatures' ranged attacks; a targeting mode (F); the bot playtest uses them (shots 3.5, cantrips 8.1, Second Winds 0.5 a game after the re-tune) and encounters were re-tuned with them (G3: 85 / 91 / 92 % survive 8 rooms, median fight 3 rounds, one-round fights 25 %, was 31-35 %) ([DATA.md](DATA.md#combat-choices), [DESIGN_NOTES.md](DESIGN_NOTES.md#combat-choices-g7)); cover: done in 0.8.0 (Half and Three-Quarters Cover, unreleased); open: a human playtest |
| G8 | A GM that remembers | Rolling "story so far", sleeping creatures and secrets in the GM's view, GM eval fixtures | done (0.5.0): story so far, who sleeps, creature wants, secrets with `reveal_secret` (0.4.0); a bounded world memory (people, promises, places, revealed secrets, the fallen; the GM's `remember` action), the threat clock with portents, and the GM eval harness (`scripts/gm-eval.sh`, 17 fixtures, offline in CI) ([AI_GAME_MASTER.md](AI_GAME_MASTER.md#world-memory)); open: scoring a Local LLM and Claude on the pack (needs a server or a key) |
| G9 | Ready to hand out | Tested on two real machines, version tag builds a Release, credits screen with attributions, no crash in a 1-hour bot soak | partly (0.5.0): Credits screen from the title and the Esc menu (SRD 5.2.1, fonts, worlds' sources, GM guides, Godot's notice and components, read from data and the engine; a test keeps it in step with LEGAL.md, CREDITS.md and the README); `scripts/soak.sh` hour-long bot soak passed on 2026-12-25 (3602 s, 399 checkpoints, 97 delves, 143 joins, 58 leaves, 81 crashes, 97 replays reproduced, no desync or script error, host memory flat at ~60 MB; its first run found a log leak, now fixed; CI runs 1 min on every push, N min by hand); the tag path dry-run locally (packages, `SHA256SUMS`, licenses file, tag = `config/version` check; the GitHub Release itself not yet seen); **open: the two-machine test**, for the owner and a friend with [PLAYTEST_CHECKLIST.md](PLAYTEST_CHECKLIST.md) |

## Plan to 1.0.0-beta

**The plan in one line per version** (for the owner):

- **0.7.0, The workbench:** a dev mode to jump anywhere and see every feature, effect and sound
  in minutes, plus a fight you can read at a glance (turn order bar, hit chances, bigger map),
  rebindable controls with pad pictures, and the first real stand-in sounds.
- **0.8.0, Spells and tricks:** the SRD 5.2.1 depth: saving throws, conditions with status
  icons, spell slots and a curated spell list for the Cleric and the Wizard with area previews,
  creatures with their own tricks, cover, Help, Weapon Mastery, long rests and Heroic Inspiration.
- **0.9.0, A delve with an ending, and friends who stay:** a goal and a lair at the bottom of each
  world, an end-of-run screen and a chronicle, loot, gold and a peddler, a lobby, reconnect,
  save-and-resume with friends, chat, pings, spectating, and difficulty choices.
- **1.0.0-beta, Ready for the table:** a full stand-in look and layered music by world, a guided
  first delve, streaming narration, an accessibility and performance pass, bug-report zips, and
  playtests with real people on two machines.
- **After the beta:** 1.0.0 fixes what the beta playtests find and adds Steam; 1.1+ grows the
  game (more classes, regions, NPC dialogue, internet play without port forwarding).

Why this order: the dev mode comes first because every later version is checked with it (it makes
the pictures, it sets up each rule in seconds); readability comes before new rules so the new
rules have somewhere to show (DESIGN_NOTES B1); the rules come before the run structure because
the run's lair, loot and end screen are built from them; polish and human playtests come last,
on a game that is whole. Research behind every item: [DESIGN_NOTES.md section 8](DESIGN_NOTES.md#8-research-for-10-beta).

### How every version is worked (the loop)

1. **Tracks in parallel.** Each version below splits into 3-5 tracks with the files each owns, so
   agents work on separate branches (`v0.7/<track>`) with few conflicts. A track writes its tests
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

### 0.9.0: A delve with an ending, and friends who stay

**Theme:** a session with a shape (G3) and a group that can come back to it.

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
- **Loot and gold:** coins in rooms; SRD 5.2.1 magic items, Common and Uncommon (Potion of Healing
  and Greater Healing, Spell Scroll, Ammunition +1, Cloak of Protection, Bracers of Archery, Brooch
  of Shielding, Circlet of Blasting, Boots of Striding and Springing, Adamantine Armor, Bag of
  Holding), attunement (three), a loot table by depth in data; items learned on a short rest.
- **Gear and a peddler:** SRD prices for Healer's Kit, Holy Water, Alchemist's Fire, Oil,
  Caltrops, Ball Bearings, Antitoxin, potions and ammunition; a peddler on each stair landing
  (the world's own figure, voiced by the GM); buy and sell (half price); thrown gear with area
  previews; the inventory can equip, attune, give to the ally next to you and drop.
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
- `tests/test_items.gd`: every item, buy and sell prices, gold never negative, attunement limits;
  shopping from afar or in a fight refused.
- `scripts/net-scenarios.sh` adds: `lobby` (start only when all are ready; cards agree on every
  peer), `save_resume` (host saves mid-level, everyone quits, host loads, two friends rejoin and
  reclaim their heroes, every peer's state agrees), `reconnect` (a friend's game is killed and
  rejoins within the window as the same hero with the same XP and items), `chat_ping` (delivered
  to every peer, never in the GM's input, rate limit holds), `spectate` (a dead hero's peer gets
  snapshots and sends no rules intents that are accepted).
- `scripts/soak.sh --minutes=60` with lobby, reconnect and save-resume in the mix: no desync,
  every delve replays, memory flat.
- `scripts/gm-eval.sh`: fixtures for parley, the peddler, the lair and `delve_over`; 0 hard
  failures offline.
- `--ui-shots` adds `lobby`, `shop`, `inventory`, `end-win`, `end-wipe`, `chat`, `pings`,
  `spectate`, `omens`.

**Needs the owner:** the default run length and difficulty; approve each world's lair creature
and its words; a two-machine evening with the lobby, a drop and rejoin, and save-and-resume
([PLAYTEST_CHECKLIST.md](PLAYTEST_CHECKLIST.md) grows these sections).

**Tracks**

| Track | What | Files |
|---|---|---|
| T1 run and ending | goal, lair, end screen, chronicle, havens, omens line | `scripts/core/run.gd`, `run_stats.gd` (new), `scripts/ui/end_screen.gd` (new), `data/rules/dungeon.json` (goal), `data/srd/monsters.json` (lair creatures), `data/settings/*.json` (lairs, havens), `hud.gd` (omens), `tests/test_run.gd` |
| T2 loot and peddler | gold, magic items, gear, shop, inventory | `data/srd/magic_items.json` (new), `data/rules/items.json`, `scripts/core/inventory.gd` (new), `scripts/ui/shop_screen.gd` (new), `char_sheet.gd`, `tests/test_items.gd` |
| T3 lobby, reconnect, saves online | the network side of staying together | `scripts/net/network.gd`, `scripts/core/save_game.gd`, `scripts/ui/lobby_screen.gd` (new), `title_screen.gd`, `scripts/debug/net_bot.gd`, `scripts/net-scenarios.sh`, `docs/NETWORKING.md`, `docs/SAVES.md` |
| T4 chat, pings, spectate | talking and watching | `scripts/net/chatter.gd` (new, its own RPCs so T3's file stays T3's), `scripts/ui/chat_panel.gd`, `scripts/view/pings.gd` (new), `hud.gd`, camera in `main.gd` |
| T5 difficulty, parley, GM | presets, attitude, peddler voice, `delve_over` | `data/rules/balance.json` (`difficulty`), `data/rules/instincts.json` (`talks`), `scripts/gm/game_master.gd`, `gm_system.md`, `offline_provider.gd`, `scripts/debug/playtest.gd` (`--difficulty`), fixtures |

### 1.0.0-beta: Ready for the table

**Theme:** whole, polished, played by people. The owner's art and music can replace any stand-in
by file name at any time; the beta must look and sound complete without them.

**Features**

- **A complete stand-in look:** tiles, wall autotiles, doors, the stairs, every creature, a hero
  per class, items and icons, 32 px, from CC0 packs (Kenney's 1-Bit Pack or Tiny Dungeon at 16 px,
  scaled 2x nearest, recoloured to one palette with a dominant hue per world by a script), each
  file listed in `art/STANDINS.json` with its source and licence; the dev gallery marks stand-ins.
- **Layered music by world:** an explore base, a tension layer when a creature wakes nearby, a
  combat layer, thinner in the deep (vertical layering in `AudioDirector`:
  `music/<world>/explore_<layer>.ogg`); victory and defeat stings; ambience for every room kind;
  CC0 or CC-BY stand-ins, each licence read on its page.
- **Captions** for sounds that carry meaning (a creature waking out of sight: "a growl to the
  north"), on by default with reduce-motion's neighbour in Settings.
- **A guided first delve:** five beats in a small hand-placed start (move, a door, a fight, a
  potion, talk to the GM), skippable, once per profile; "why?" on every roll links to a glossary
  built from `conditions.json` and the rules data.
- **Streaming narration:** the GM's words appear as they arrive (Claude SSE, `stream: true` for
  local models), with a "the game master is thinking" mark and a soft timeout to the offline line.
- **Accessibility pass:** every Game Accessibility Guidelines basic item and every Steam Deck
  criterion ticked or waived with a reason in `docs/ACCESSIBILITY.md` (new); every setting reachable
  in the UI; per-section reset.
- **Performance targets:** 60 fps (p95 frame under 16.7 ms) on an Intel UHD 630 at 1280x720 in a
  6-hero fight with every effect on; 30 fps worst case at 1280x800 on a Steam Deck; title in under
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
| T3 the first evening | guided first delve, glossary, streaming | `scripts/ui/tutorial.gd` (new), `hints.gd`, `data/rules/glossary.json` (new), `scripts/gm/anthropic_provider.gd`, `local_llm_provider.gd`, `scripts/view/narration_log.gd` |
| T4 robust | performance, bug reports, settings audit, accessibility doc | `tests/bench.gd`, `tests/budgets.json`, `scripts/core/bug_report.gd` (new), `settings_screen.gd`, `docs/PERFORMANCE.md`, `docs/ACCESSIBILITY.md` (new) |
| T5 playtest and release | checklists, results, release | `docs/PLAYTEST_CHECKLIST.md`, `docs/DESIGN_NOTES.md` (results), `docs/RELEASING.md`, `CHANGELOG.md`; the sessions themselves are the owner's |

### After the beta

- **1.0.0:** fixes from the beta playtests, Steam (GodotSteam lobbies and invites, [NETWORKING.md](NETWORKING.md)),
  Windows signing and macOS notarization, store page and the Steam Deck check.
- **1.1 and later:** the cut mechanics (Hide, Ready, Exhaustion, light and obscurement, hero
  Grapple, the creatures' one-off traits), more classes from the SRD, regions by depth, NPCs with
  a dialogue mode, internet play without port forwarding, in-engine local inference.

### Where the open roadmap items land

| Open item (above and below) | Version |
|---|---|
| G2: gold to buy gear | 0.9.0 |
| G3: a human playtest | 1.0.0-beta (and an evening per version) |
| G6: per-world music and ambience; streaming narration | 1.0.0-beta |
| G7: cover | 0.8.0 |
| G8: scoring a Local LLM and Claude | 1.0.0-beta (owner's key and machine) |
| G9: the two-machine test | 0.9.0 evening, passed for 1.0.0-beta |
| M1: saving-throw proficiencies, Weapon Mastery, Divine Order, Fighting Styles; long rests | 0.8.0 |
| M2: pixel-art tileset (content), sound | 1.0.0-beta stand-ins; the owner's art whenever ready |
| M3: reconnect, spectators, chat | 0.9.0 |
| M4: spells, conditions, creature abilities | 0.8.0; loot tables and shops: 0.9.0 |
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
- **Not now:** procedural quests, crafting, character customization beyond the four SRD classes,
  multiple levels loaded at once, a mobile build. Revisit after M3.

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
- [ ] Regions and themes by depth (tiles, room kinds and monster tables per level band)
- [ ] GM plot hooks on doors; NPCs with memory and dialogue mode; quests
- [x] XP and levels 1-5: SRD 5.2.1 thresholds, fixed Hit Points, Proficiency Bonus, the Ability Score Improvement, cantrip upgrades and the class features the engine can play (Action Surge, Improved Critical, Remarkable Athlete, Extra Attack; Cunning Action, Steady Aim, Sneak Attack dice, Uncanny Dodge; Divine Spark; Scholar, Potent Cantrip); XP shared when a creature falls, level-ups after the fight; a new delve starts at level 1 ([DATA.md](DATA.md#levels), [DESIGN_NOTES.md](DESIGN_NOTES.md#levels-m4)).; a room's CR cap follows the party's level too, the budget is spent and groups from level 4 may be led by a stronger creature, so levels 4-5 meet fair fights ([DESIGN_NOTES.md](DESIGN_NOTES.md#encounters-at-higher-levels-after-levels-and-doors))
- [ ] Loot tables; shops at a surface camp
- [x] GM eval harness (recorded fixtures + checks per provider/model): `scripts/gm-eval.sh --provider=offline|local|claude` ([AI_GAME_MASTER.md](AI_GAME_MASTER.md#eval-harness))
- [ ] In-engine local inference option (llama.cpp GDExtension, model shipped beside the binary)

## M5: Release

- [ ] Steam page, credits screen with the SRD attribution, store assets
- [x] Linux, Windows and macOS (universal) builds from CI, attached to a GitHub Release on version tags ([RELEASING.md](RELEASING.md))
- [ ] AppImage / Flatpak / Steam depot for Linux; code signing (Windows) and notarization (macOS)
- [ ] Performance pass on low-end hardware (Steam Deck)
