# Roadmap

Each milestone ends with something playable. Tick items as they land.

## M0: Skeleton (this commit)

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
- [ ] Character creation by hand: assign the standard array or point-buy, pick skills and the
  background increase yourself, starting-equipment choices (today the SRD defaults are taken)
- [ ] Level-1 class features that need missing rules: saving-throw proficiencies (no saving
  throws but death saves yet), Second Wind (bonus actions, rests), Weapon Mastery, Divine Order,
  Fighting Styles besides Defense; Cleric and Wizard spells are in M4
- [x] Skills + proficiency in checks; GM can ask for a *skill* (Perception, Stealth, Athletics...)
- [x] Advantage / disadvantage on GM-requested ability checks; the GM may grant it with a reason
- [x] Death saving throws, Stabilize (Wisdom (Medicine) DC 10)
- [x] Healing potions usable: Potion of Healing (2d4 + 2, SRD 5.2.1), drink it or give it to a dying ally next to you (Q / RB); one per hero to start
- [x] Local encounters: creatures sleep until seen, chase along real paths (bounded A*), lose track when cut off
- [x] Initiative ties by Dexterity; creatures can join a fight in progress
- [x] Replay test: same seed + same inputs = identical game, with state invariants checked every step
- [ ] Ranged attacks with line of sight; opportunity attacks
- [ ] Short and long rests; Hit Dice
- [x] Save / load: versioned, map rebuilt from seed + doors and hash-checked, safe binary format, atomic writes ([SAVES.md](SAVES.md))
- [x] Replay files: record every input, verify or watch from the command line, F12 for bug reports
- [ ] Rolling "story so far" summary and world memory for the GM
- [ ] Settings screen: provider, model, effort, local URL; privacy note
- [x] Verified SRD 5.2.1 stat blocks for ~20 low-CR monsters: 23 creatures of CR 1/8 to 2, each with its SRD page; groups capped by total CR ([DATA.md](DATA.md#monsters))

## M2: Looks and feels like a game

- [x] Art pipeline: files by name, `TileMapLayer`, autotiled walls, variants, region overrides, F8 reload ([ASSETS.md](ASSETS.md))
- [ ] Pixel-art tileset (content), light radius, remembered tiles
- [x] Event stream + Presenter: sliding tokens, attack lunges, hit flashes, damage/miss popups, crit shake, catch-up playback ([EVENTS.md](EVENTS.md))
- [x] Audio hook: SFX per event, explore/combat music crossfade, ambience per room kind, volume settings
- [x] Token sprites by file name (hero tinted per player, per class, per monster, items)
- [ ] Dice roll animation
- [ ] Streaming narration (typewriter as tokens arrive)
- [ ] Sound: ambience per room kind, combat SFX
- [x] Controller support, rebindable actions, game-clock move repeat, UI scale ([INPUT.md](INPUT.md))
- [ ] Mouse click-to-move with path preview
- [ ] Character sheet and inventory panels

## M3: Friends

- [x] Playable online over LAN / direct IP: join by `host:port`, `[IPv6]:port` or name, port in
  settings, 12 s connect timeout with advice, version/protocol handshake with readable refusals,
  party cap (`max_party`), hot-seat heroes on the host, host HUD shows the address to share,
  friends back to the menu with the reason when the host leaves, host restarts after a wipe
  keeping everyone; `scripts/net-test.sh` in CI ([NETWORKING.md](NETWORKING.md))
- [x] Multiplayer test suite as studios do it: bot scenarios (party of 6, crash and rejoin on your
  turn, join mid-fight, cheating client), host replays reproduce the live state, the same under
  `tc netem` lag/loss/reordering ([TESTING.md](TESTING.md))
- [ ] Move `run-tests.sh` to gdUnit4 when it needs JUnit reports or test selection ([TESTING.md](TESTING.md))
- [ ] Tested between two real machines on a home network (so far only on one machine, 127.0.0.1)
- [ ] Internet play without port forwarding (relay or NAT punching; for now a VPN like Tailscale)
- [ ] GodotSteam lobbies + Steam `MultiplayerPeer` (see NETWORKING.md)
- [ ] Reconnect (a friend who drops rejoins as a new hero), spectators, chat between players (not to the GM)
- [ ] Remote Play Together tested on Linux and Steam Deck
- [ ] Delta snapshots

## M4: Depth

- [ ] Spells (curated SRD subset), conditions, monster special abilities
- [ ] Regions and themes by depth, stairs between levels, locked/trapped/secret doors
- [ ] GM plot hooks on doors; NPCs with memory and dialogue mode; quests
- [ ] XP and levels 1-5; loot tables; shops at a surface camp
- [ ] GM eval harness (recorded fixtures + checks per provider/model)
- [ ] In-engine local inference option (llama.cpp GDExtension, model shipped beside the binary)

## M5: Release

- [ ] Steam page, credits screen with the SRD attribution, store assets
- [x] Linux, Windows and macOS (universal) builds from CI, attached to a GitHub Release on version tags ([RELEASING.md](RELEASING.md))
- [ ] AppImage / Flatpak / Steam depot for Linux; code signing (Windows) and notarization (macOS)
- [ ] Performance pass on low-end hardware (Steam Deck)
