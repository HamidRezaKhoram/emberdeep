# Roadmap

Each milestone ends with something playable. Tick items as they land.

## The goal: a good indie game

Emberdeep is "good" when a group of 2-4 friends would choose to play a second evening. Each step
below has checks; a step is done when its checks pass and a bot or human playtest says so. Work
goes in loops: build, test, playtest with bots, review against the checks, refine. Each finished
step is a version tag with a [CHANGELOG](../CHANGELOG.md) entry.

Tone for every step: **cozy, old, mystic, fun, but grim at times** ([DESIGN_NOTES.md](DESIGN_NOTES.md)).

| # | Step | Checks | Status |
|---|---|---|---|
| G1 | Friends can play together | LAN host/join, restart after a wipe, builds for Linux/Windows/macOS, `net-test.sh` and `net-scenarios.sh` pass | done (0.2.0, 0.3.0) |
| G2 | Heroes worth choosing | 4 SRD classes, species, backgrounds; each class plays differently in a bot session | done (Unreleased): the SRD defaults (0.3.0) and character creation by hand (point buy or the array in any order, the background increase, skills, Versatile, Expertise, the Fighter's kit B) in the hero creator; open: hand-picked hot-seat companions, gold to buy gear |
| G3 | A session with a shape | A bot party of 2-4 survives at least 8 rooms on most seeds; fights last 2-6 rounds; there is a way to recover (potions, short rest); a wipe feels earned, not random | checks met by the bot playtest (`scripts/playtest.sh`); encounters scale with party size (Unreleased: the SRD 5.2.1 XP budget per hero, [DATA.md](DATA.md#monsters)): 87 / 89 / 89% of 2 / 3 / 4-hero parties survive 8 rooms (0.4.0: 80 / 97 / 99%), two thirds of fights 2-6 rounds, median 3 rounds (4 for 4 heroes), short rests, early wipes 8 in 300 games ([DESIGN_NOTES.md](DESIGN_NOTES.md#balance-playtests-g3)); open: a human playtest, shorter fights for 4 heroes (G7) | | checks met by the bot playtest (`scripts/playtest.sh`), re-tuned with G7's combat choices (0.5.0): encounters spend the SRD 5.2.1 XP budget per hero ([DATA.md](DATA.md#monsters)); seeds 1-25: 85 / 91 / 92% of 2 / 3 / 4-hero parties survive 8 rooms (0.4.0: 80 / 97 / 99%), median fight 3 rounds (2 for pairs), 67 / 70 / 64% of fights 2-6 rounds, early wipes 9 in 300 games; holdout seeds 101-125: 82 / 96 / 95% ([DESIGN_NOTES.md](DESIGN_NOTES.md#encounters-and-combat-choices-together-re-tuned-after-both-landed)); short rests; open: a human playtest, 4-hero packs run long (12% 7+ rounds: mixed groups or fleeing packs, in code) |
| G4 | A world with a mood | Each delve picks one of the open settings (`game/data/settings/`); offline narration, room kinds and monster names follow it; the GM prompt carries the tone | done (0.4.0): World menu, Random from the seed, saves/replays/snapshots carry it, offline lines, prompt tone ([settings/README.md](settings/README.md)); playtest with a Local LLM and Claude open |
| G5 | Clear first five minutes | A title screen, a settings screen (GM provider, model, local URL, privacy note, volume, UI scale), first-run hints for move/attack/end turn/potion/talk, readable HUD that never overlaps | done (0.4.0): title, settings, Esc menu, hints and HUD in `game/scripts/ui/`; `_test_hud_layout` and `_test_ui_screens` check nothing overlaps at four window sizes and UI scales 0.75 to 2.0. Rebinding is still done in `settings.cfg` (the Settings screen lists the bindings) |
| G6 | Game feel | Dice roll animation, narration typed out as it arrives, light radius and remembered tiles, hit/heal feedback, music and ambience per setting | mostly done (0.4.0): dice, typed narration, light and remembered tiles, feedback for hits/misses/crits/heals/doors/turns, reduce motion (Settings > Display) done; per-world music and ambience are looked up by file name (`music/<world>/`, `ambience/<world>/`, from G4) but the tracks themselves, and streaming the GM's tokens, are open |
| G7 | Combat with choices | Ranged attacks with line of sight, opportunity attacks, a class feature per class used in play (Second Wind, Sneak Attack, a cantrip-like attack) | checks met (0.5.0): SRD 5.2.1 ranged attacks (range, Disadvantage beyond normal range or with a foe within 5 ft, line of sight), opportunity attacks both ways with Reactions, Disengage, bonus actions (potions, Second Wind), the Rogue's shortbow with Sneak Attack, Fire Bolt and Sacred Flame, creatures' ranged attacks; a targeting mode (F); the bot playtest uses them (shots 3.5, cantrips 8.1, Second Winds 0.5 a game after the re-tune) and encounters were re-tuned with them (G3: 85 / 91 / 92 % survive 8 rooms, median fight 3 rounds, one-round fights 25 %, was 31-35 %) ([DATA.md](DATA.md#combat-choices), [DESIGN_NOTES.md](DESIGN_NOTES.md#combat-choices-g7)); open: cover, a human playtest |
| G8 | A GM that remembers | Rolling "story so far", sleeping creatures and secrets in the GM's view, GM eval fixtures | done (0.5.0): story so far, who sleeps, creature wants, secrets with `reveal_secret` (0.4.0); a bounded world memory (people, promises, places, revealed secrets, the fallen; the GM's `remember` action), the threat clock with portents, and the GM eval harness (`scripts/gm-eval.sh`, 17 fixtures, offline in CI) ([AI_GAME_MASTER.md](AI_GAME_MASTER.md#world-memory)); open: scoring a Local LLM and Claude on the pack (needs a server or a key) |
| G9 | Ready to hand out | Tested on two real machines, version tag builds a Release, credits screen with attributions, no crash in a 1-hour bot soak | partly (0.5.0): Credits screen from the title and the Esc menu (SRD 5.2.1, fonts, worlds' sources, GM guides, Godot's notice and components, read from data and the engine; a test keeps it in step with LEGAL.md, CREDITS.md and the README); `scripts/soak.sh` hour-long bot soak passed on 2026-12-25 (3602 s, 399 checkpoints, 97 delves, 143 joins, 58 leaves, 81 crashes, 97 replays reproduced, no desync or script error, host memory flat at ~60 MB; its first run found a log leak, now fixed; CI runs 1 min on every push, N min by hand); the tag path dry-run locally (packages, `SHA256SUMS`, licenses file, tag = `config/version` check; the GitHub Release itself not yet seen); **open: the two-machine test**, for the owner and a friend with [PLAYTEST_CHECKLIST.md](PLAYTEST_CHECKLIST.md) |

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
