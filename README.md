# Emberdeep

A top-down, tabletop-style dungeon crawl where an **AI game master** narrates, voices
creatures and calls for rolls, and the **dungeon is built room by room as you open doors**.
Rules follow the fifth-edition **SRD 5.2.1**. Play solo, hot-seat on one screen, or with
friends over **LAN** (Steam lobbies planned). Built with **Godot 4.6**, with native executables for Linux, Windows and macOS.

> Status: **0.13.0, playable with friends on a LAN, in a 2.5D view like Hades** ([how](docs/PLAY_WITH_FRIENDS.md)). Still
> bare: placeholder art, four SRD classes, nine species and your own look to pick at the start, levels 1-5, a lair to win at the bottom of each world, the SRD items with about 50 that work in play, loot, gold and a peddler, levels that change biome as you go deeper (a green overgrown level, the mines and more), SRD monsters. See [docs/ROADMAP.md](docs/ROADMAP.md)
> and [CHANGELOG.md](CHANGELOG.md).
>
> **How the game plays right now** (the run, worlds, dungeon, heroes, combat, monsters, items,
> the GM, multiplayer, controls, known gaps), with the real numbers: [docs/HOW_IT_WORKS.md](docs/HOW_IT_WORKS.md).

## Quick start (Linux, macOS)

```bash
scripts/fetch-godot.sh            # downloads the pinned Godot 4.6.3 editor into .tools/ (or set GODOT=/path/to/godot)
scripts/run-tests.sh              # headless test suite
.tools/godot --path game          # play from source
scripts/smoke.sh                  # bot plays a seeded game in a window, saves build/smoke.png
scripts/bench.sh                  # performance budgets on a 300-room dungeon
scripts/net-test.sh               # headless host + 2 friends play online on 127.0.0.1 and must agree
scripts/net-scenarios.sh          # party of 6, crash + rejoin, join mid-fight, cheating client (docs/TESTING.md)
scripts/net-soak.sh               # the online tests on a bad network (tc netem; needs sudo)
scripts/soak.sh --minutes=60      # an hour of bot play: joins, leaves, crashes, new delves; no desync, leak or crash
```

## Build

```bash
scripts/fetch-godot.sh --templates   # once: export templates (~1 GB)
scripts/export-all.sh                # Linux, Windows and macOS, all from one Linux or macOS machine
scripts/export-linux.sh              # or just Linux
```

| Platform | Output |
|---|---|
| Linux x86_64 | `build/linux/emberdeep.x86_64` (single file) |
| Windows x86_64 | `build/windows/Emberdeep.exe` (single file, unsigned) |
| macOS universal | `build/macos/Emberdeep.zip` (`Emberdeep.app`, ad-hoc signed, not notarized) |

`scripts/export-all.sh --package` also puts share-ready copies in `build/dist/`. Pushing a `v*` tag
makes CI build all three and attach them to a GitHub Release.
The Windows and macOS builds are unsigned, so the first launch warns: on Windows choose
**More info > Run anyway**; on macOS right-click the app > **Open** (macOS 15+: System Settings >
Privacy & Security > **Open Anyway**), or run `xattr -dr com.apple.quarantine Emberdeep.app`.
Details: [docs/RELEASING.md](docs/RELEASING.md).

Dev (debug) build: `.tools/godot --headless --path game --export-debug Linux "$PWD/build/linux/emberdeep-dev.x86_64"`.
Any build accepts `-- --smoke [--shot=out.png] [--steps=N]` for the bot run.

Or open `game/` in the Godot 4.6 editor.

## Menus

The title screen has **Play here** (alone, or up to four heroes taking turns on one screen),
**Host for friends**, **Join a friend**, **Continue** (when you have a quick save), **Settings** and
**Quit**. In a game, **Esc** (controller: Back) opens a menu with Resume, Settings and Leave game.
Settings covers the game master (and what each one sends off your computer), sound volumes, text
and HUD size, first-run hints, held-move repeat and the network port. Everything works with a
keyboard or a controller alone.

## Your hero

Pick a class (Fighter, Rogue, Cleric, Wizard), species (Dwarf, Elf, Halfling, Human, Gnome,
Goliath, Orc, Dragonborn, Tiefling) and background (Acolyte, Criminal, Sage, Soldier) on the title screen's hero card; the line under them shows the
level-1 hero you get (SRD 5.2.1 rules, standard array). **Customize...** makes the hero by hand, starting with how they look (skin, hair, beard, a mark,
cloak, height, or Randomise; your friends see the same token):
the standard array in your own order or point buy (27 points), your background's increase, your
skills (and a Human's Origin feat, a Rogue's Expertise), and the Fighter's archer kit (Studded
Leather, Scimitar, Longbow); a live preview shows HP, AC and attacks. **Quick build** goes back
to the suggested hero. Your choice is remembered. Hot-seat companions take the other classes
with their suggested builds; friends who join bring their own, built by hand or not. Every hero
starts a delve at level 1; the party shares each creature's XP and levels up after the fight, up
to level 5, with the SRD's Hit Points, Proficiency Bonus, Ability Score Improvement and a class
feature or two a level (Action Surge and Extra Attack, Cunning Action and Steady Aim, Divine
Spark, Potent Cantrip...; [docs/DATA.md](docs/DATA.md#levels)). The HUD shows each hero's level
and XP. Spells beyond cantrips come later, so for now the Cleric and the Wizard fight with a mace
and a dagger up close.

## Choosing a game master

Pick one under Settings (or on the Play / Host card). Settings shows the same notes as this table.

| Game master | Needs | Data leaves your machine? |
|---|---|---|
| Offline storyteller | nothing | no |
| Local LLM | [Ollama](https://ollama.com) (`ollama pull llama3.1:8b`), llama.cpp `llama-server`, or LM Studio, on the host | no (unless you point its URL at another machine) |
| Claude API | `export ANTHROPIC_API_KEY=...` on the host | yes, to Anthropic |

Only the host needs a model or a key. The model, effort, local URL and model name are under
Settings; they are stored in
`~/.local/share/godot/app_userdata/Emberdeep/settings.cfg` (`local_url`, `local_model`,
`claude_model`, `claude_effort`).

## Controls

Arrows / WASD or D-pad / stick move · walk into a monster to attack, or into a dying ally to help ·
Space (A) ends your combat turn · F (right trigger) aims a shot or a cantrip: the move keys or Tab
pick the foe, F again lets fly, Esc puts it away (the Rogue's shortbow, the Wizard's Fire Bolt,
the Cleric's Sacred Flame) · C (left trigger) is the class feature: a Fighter's Second Wind, a
Rogue's Steady Aim, a Cleric's Divine Spark · V (left stick click) the second: a Fighter's Action
Surge, Dash for everyone else ·
X (right stick) Disengages, so stepping away from a foe provokes no opportunity attack (a Rogue's Cunning Action makes Dash and Disengage bonus actions) ·
Q (RB) drinks a potion (a bonus action), or gives it to a dying ally next to you ·
Z (LB) takes a short rest: everyone hurt spends Hit Point Dice (out of a fight, nothing near) ·
E (right stick down) searches the room for hidden doors and traps, or on the stairs takes the party down ·
1-9 (right stick left: the spell wheel) casts a spell from the spell bar: the map shows its area and who it would catch (friends hatched, a second press needed), - / = (LB / RB) pick a higher or lower slot, F or Space casts, Esc puts it away ·
L (right stick right) or a right-click looks closer at a creature or hero: its conditions, what the party has seen it do ·
Tab (X) switches hero (hot-seat) · I (right stick up) opens the character sheet and inventory · Enter (Y) talks to the GM ·
Esc opens the menu (Back on a controller), or leaves the text box (B) · F5 / F9 quick save / load · F12 saves a replay for bug reports.
Mouse: hover a square to see the path, click to walk there (in a fight, as far as your moves go),
click a foe to attack or aim, a dying friend to help, your hero for the sheet; right-click stops,
the wheel zooms. Hovering a foe shows your chance to hit and its damage, and its chance to hit you.
In a fight the turn bar over the map shows who acts and who is next; Bloodied foes are cracked;
status icons show conditions on tokens, chips and party rows. A shot at a foe behind a friend or a
wall's edge shows a shield: Half Cover (+2 AC) or Three-Quarters (+5), counted in the odds.
A move that gives a foe a free swing asks once (press again to go). Settings: "Follow turns"
(Display), "Enemy turns" normal / fast / instant and "Ask before a risky move" (Controls); any
key skips a creature's turn as it plays.
All rebindable: [docs/INPUT.md](docs/INPUT.md). Saves and replays: [docs/SAVES.md](docs/SAVES.md). Adding art and sound: [docs/ASSETS.md](docs/ASSETS.md).
Gold squares are unexplored doors. Walk into a locked one to pick or force its lock, and into
one with a trap you found to make it safe; secret doors hide in the walls until someone spots them.

## How it fits together

- The **engine is the source of truth**: map, HP, dice, combat. The AI GM only narrates and
  proposes a few validated actions (ask for an ability check, add a monster, place an item).
- The **host** runs the game state and the GM; everyone else sends intents and gets snapshots.
- The **map** grows deterministically from the seed and the doors you open.

Docs:
[How it works now](docs/HOW_IT_WORKS.md) ·
[Research](docs/RESEARCH.md) ·
[Design](docs/DESIGN.md) ·
[Design notes](docs/DESIGN_NOTES.md) ·
[Architecture](docs/ARCHITECTURE.md) ·
[AI game master](docs/AI_GAME_MASTER.md) ·
[Map generation](docs/MAP_GENERATION.md) ·
[Networking](docs/NETWORKING.md) ·
[Play with friends](docs/PLAY_WITH_FRIENDS.md) ·
[Two-machine playtest](docs/PLAYTEST_CHECKLIST.md) ·
[Changelog](CHANGELOG.md) ·
[Roadmap](docs/ROADMAP.md) ·
[Releasing](docs/RELEASING.md) ·
[Legal](docs/LEGAL.md)

## Repository layout

```
game/                  Godot project (open this in the editor)
  scripts/core/        GameState (autoload), Dice, Rules, Settings
  scripts/world/       DungeonGenerator, map view
  scripts/gm/          GameMaster + providers (offline, local LLM, Claude)
  scripts/net/         Net (autoload): LAN host/join, discovery
  data/srd/            rules data (monster stat blocks)
  data/prompts/        GM system prompt
  tests/               headless test scene
scripts/               fetch-godot, run-tests, smoke, bench, export-all, export-linux
docs/                  research, design and planning
```

## Legal

Emberdeep is not affiliated with or endorsed by Wizards of the Coast.
The game's Credits screen (title screen > Credits) shows every attribution: the SRD 5.2.1, the
fonts, the public-domain sources of the worlds, the open game-master guides, and the Godot
Engine's license notice with its third-party components ([CREDITS.md](CREDITS.md), [docs/LEGAL.md](docs/LEGAL.md)).

This work includes material from the System Reference Document 5.2.1 ("SRD 5.2.1") by Wizards
of the Coast LLC, available at https://www.dndbeyond.com/srd. The SRD 5.2.1 is licensed under the
Creative Commons Attribution 4.0 International License, available at
https://creativecommons.org/licenses/by/4.0/legalcode.

Code: MIT, see [LICENSE](LICENSE).
