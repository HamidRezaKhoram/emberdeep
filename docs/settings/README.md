# Settings ("worlds")

A setting re-skins the same dungeon engine: same room kinds, same SRD monsters, same rules,
different names, descriptions, people and tone. Four exist as data. The host picks one per
delve in the menu (**World**: Random, Classic dungeon, or a setting by name); Random picks from
the seed, so a seed always gives the same world. The map, the creatures' numbers and the dice
are the same whatever the world: only words change, except the world's own biomes (0.12.0,
[`biomes`](#biomes-0120)), whose rules re-weigh which room kinds, creatures and traps come up,
never their numbers or the encounter budget. The design reasons behind them are in
[DESIGN_NOTES.md](../DESIGN_NOTES.md).

Adding a world: drop a new `<id>.json` in `game/data/settings/` that follows the schema below.
It appears in the menu by itself; `scripts/run-tests.sh` checks it (the shipped files must load
without errors).

| Setting | Mood | Inspired by (public domain) | Page |
|---|---|---|---|
| The Hollow Hill | mystic, courteous, uncanny | the Mabinogion (Guest), Yeats's *Fairy and Folk Tales* | [hollow_hill.md](hollow_hill.md) |
| Spindlefell | cozy, wry, rising danger | MacDonald, *The Princess and the Goblin* | [spindlefell.md](spindlefell.md) |
| The Saltmill Under Copperfell | old, rhythmic, frost and hearth | the *Kalevala* (Crawford) | [saltmill.md](saltmill.md) |
| Hearthmere | grim, hearth-warm, fated | *Beowulf* (Gummere), *Grettir the Strong* (Morris and Magnússon) | [merehall.md](merehall.md) |

All four cover the tone "cozy, old, mystic, fun, but grim at times", each leaning a different way.
Every setting's text is original; the sources gave motifs (a cauldron that returns the mute dead,
goblins who hate rhymes), not sentences. Each JSON file lists what it took and from where.

The `.md` pages are generated from the JSON, so edit the JSON and regenerate (or edit both).

## Schema (version 1)

File: `game/data/settings/<id>.json`. `<id>` is lowercase with underscores and matches `id`.

| Field | Type | Meaning |
|---|---|---|
| `_note` | string | provenance; ignored by code |
| `schema` | int | `1` |
| `id` | string | same as the file name |
| `name` | string | shown to players (menu, title card) |
| `blurb` | string | one paragraph pitch: the place, why people go down |
| `dungeon` | string | where the dungeon sits in this world and how depth feels |
| `tone` | string[] | 3-4 mood words, for the menu and for picking music |
| `gm_tone` | string | tone guidance for the GM, to append to `gm_system.md` (see below) |
| `sources` | object[] | `{title, author, url, license, used}`: what was taken from each source |
| `room_kinds` | object[] | one entry per engine room kind: `{kind, name, lines}` |
| `monster_flavor` | object | keyed by monster `key` from `game/data/srd/monsters.json`: `{name, description, instinct, voice}`. Monsters it leaves out keep their SRD name and the default want in `data/rules/instincts.json`; the shipped settings name all of them (a test checks) |
| `monster_wishlist` | object[] | `{srd_name, as, note}`: SRD 5.2.1 creatures this setting would use if their stat blocks are added |
| `items` | object[] | 0.11.0: the world's **d20 trinket table**, row 1 first (at most 20): `{key, name, text}`; `key` lower_snake_case (the item is `<world id>__<key>`), `name` lowercase with an article ("a dented gold cup"), `text` a line or two about it. A bare name (as before 0.11.0) still reads, keyed from its words. Rooms and new heroes roll on it (`data/rules/loot.json`) |
| `magic_items` | object[], optional | 0.11.0: three to five of the world's own magic items in the SRD's format: `{key, name, category, rarity, attunement, value_gp, played, as?, text}` (category one of armor, potion, ring, rod, scroll, staff, wand, weapon, wondrous; value by the SRD 5.2.1 rarity table: Common 100 GP, Uncommon 400, Rare 4,000); `as` an SRD item whose effect it shares, so it plays when that one does; `played: false` for an effect of its own the engine doesn't run yet. Keys differ from the curios' |
| `potion_name` | string | how this world names the Potion of Healing (display only) |
| `npcs` | object[] | `{name, role, want, fear, voice}` |
| `secrets` | string[] | about six facts the GM can reveal anywhere (see DESIGN_NOTES, "secrets and clues") |
| `portents` | string[] | three steps of the setting's threat, in order (see DESIGN_NOTES, "fronts and clocks") |
| `offline` | object | `{check_result: [], combat_over: [], short_rest: [], idle: []}` lines for the offline storyteller (each list non-empty); optional (0.10.0): `delve_won`, `delve_wiped` (the closing paragraph of a delve), `delve_mourn` (`{names}`: the fallen), `mercy` (`{name}`: the GM spares a hero), `parley_talked`, `parley_failed` (after a talk), `lair` (the lair's door opens); a world without one gets the classic line |
| `door_lines` | object, optional | `{locked: [], trapped: [], secret: [], stairs: []}`: lines the engine adds to the log when a lock gives way, a trap goes off, a hidden door is found and stairs are found (one per door, picked by its position); a missing kind adds nothing. The shipped worlds have two of each |
| `folk` | object, optional | 0.9.0: how this world sees each species: `{species id: one line}` (ids of `data/rules/heroes.json`, at most 300 characters), for the GM's STATE (`party[].folk`) and the creator. The shipped worlds have a line for every species (`tests/test_species.gd`) |
| `lair` | object, optional | 0.10.0: the delve's heart on its last level (`scripts/core/run.gd`): `{creature, name, title, words, felled, escort, won, lost}`. `creature` a `monsters.json` key with `lair: true` (an SRD 5.2.1 stat block of CR 3-4); `name` what the world calls it (no article; its `monster_flavor` name too); `title` (at most 24 characters) what a hero who lived through its fall is called next time (cosmetic); `words` what it says when the party first sees it; `felled` a line when it falls; `escort` monster keys its escort is drawn from (when they fit the depth's CR cap); `won` and `lost` the offline closing paragraphs of the end screen. Every list non-empty. The shipped worlds: the Green Hag (Hollow Hill), the Wight (Hearthmere), the Winter Wolf (the Saltmill), the Hobgoblin Captain (Spindlefell); the classic dungeon's is `dungeon.json` `goal.classic_lair` (the Owlbear) |
| `havens` | object, optional | 0.10.0: `{kinds: [room kinds], lines: [..]}`: in a run with a goal, a room of these kinds is a haven (a long rest may be taken there, and is broken less often: `dungeon.json` `goal.haven_interrupt_chance`); when one opens, one of `lines` warms the story and the GM's room facts say `haven`. Not the lair or a kind the engine lacks |
| `biomes` | object, optional | 0.12.0: the world's biomes, one per dungeon level, by id (lower_snake_case; the biome contract's: its own three, then `overgrown` or `mines` by the seed, then `fungal_deep`). Each holds T1's `rules` (scripts/world/biomes.gd: level, palette, weights, music, ambience, dressing; `{}` for a shared biome the world doesn't tune) and T2's words beside them: `name` (at most 40 characters, "The Root Hollows"), `line` (one or two sentences: what the biome is, for the GM's STATE `location.biome`), `rooms` (`{room kind: {name, lines}}`: the biome's own name and 2+ lines for the kinds it shows most; other kinds keep the world's `room_kinds`), `offline` (`biome_enter`: 3+ lines for coming into it, each naming it, told on the stairs and on the delve's first room; `room`: 2+ one-sentence lines of its air, added after a one-sentence room line). The world's own biomes need `name`, `line` and `biome_enter`; its words for a shared biome may say only some (the rest are the classic dungeon's, `data/rules/biome_words.json`, but a world's rooms are never named the classic way). See "Biomes" below |
| `event_lines` | object, optional | 0.8.0: the storyteller's lines for conditions, spells, concentration, creature traits and Heroic Inspiration, keyed by a line family of `data/rules/storyteller.json` (`condition_on`, `condition_off`, `cast`, `concentration_broken`, `trait`, `inspired`, `inspiration_used`) or a family refined by one id (`condition_on.paralyzed`, `cast.evocation`, `cast.fireball`, `trait.pack_tactics`): lists of lines, the most specific key with lines wins. Placeholders: `{name}` (a hero's name, or "the" and a creature's name), and the family's own (`{condition}`, `{spell}`, `{trait}`) shown as words. Told now and then (each event's `chance`), never numbers. The shipped worlds have every family, the six common conditions and five schools |

Rules for the data:

- `room_kinds[].kind` must be one of `dungeon.json` `room_kinds`, `"entrance hall"`,
  `"stair landing"` (the start room below the first level, `dungeon.json` `levels.landing_kind`)
  or `"lair"` (0.10.0: the delve's heart, `goal.lair_kind`). Each setting covers all thirteen, so it can replace `OfflineProvider.ROOM_LINES` completely.
  `name` is the setting's name for the room; `lines` are 2+ one- or two-sentence descriptions,
  second person, present tense, no creatures (the engine adds those).
- `monster_flavor` keys must exist in `monsters.json`. The flavor changes words, never numbers.
  `name` has no article ("hill-hound", not "the hill-hound"): the engine writes "The hill-hound
  hits Ann". At most 40 characters (room names too).
- Do not give a flavor item the exact name of a consumable (`"a potion of healing"`): that would
  make it a real potion. Use `potion_name` for the display name instead.
- Curio names are at most 48 characters. Since 0.11.0 rooms hold loot from `data/rules/loot.json`:
  coins, the catalogue's gear and magic items, the world's own curios and magic items (never
  another world's); a potion stays a real potion (shown as `potion_name`).
- Keep it free of the "D&D" trademark and of named official settings (see [LEGAL.md](../LEGAL.md)).
  The loader refuses the trademark anywhere in the file's text.

The loader is `WorldSetting.from_data()` (`game/scripts/core/world_setting.gd`), called by
`GameData.load_all()`. Problems are reported as `file: key: what is wrong` and fall back (the
classic room line, the SRD name); a file that is not an object, has another `schema` or an `id`
that differs from its file name is left out.

## What a player sees

- The menu's World list shows each setting's name and first mood words; its tooltip, the blurb.
- The first log line: "A new delve begins in The Hollow Hill (seed 42)."
- Doors: "Ann opens a door: Feasting Hall." (`door_open` events carry `name` for the UI).
- Creatures by the setting's names in the log, on the map and in narration; potions by
  `potion_name` when picked up or drunk; the setting's flavor items in rooms.
- The offline storyteller reads the setting's room lines and `offline` lines.
- Conditions, spells, a creature's trick and Heroic Inspiration now and then get a line of the
  world's own (`event_lines`), with every provider (0.8.0).
- With a Local LLM or Claude, the GM's prompt carries the setting (below) and STATE names rooms
  and creatures the setting's way, with each creature's want and three secrets to reveal.
- Music and ambience: `audio/music/<id>/<track>.ogg` and `audio/ambience/<id>/<room kind>.ogg`
  are played when they exist, else the plain files (docs/ASSETS.md).

## Wiring (done in 0.4, except where noted)

1. [x] **Pick a setting** per delve: host menu (`main.gd`, `[world] setting` in settings.cfg,
   `--world=ID|random|classic` on the command line), `GameState.new_game(..., setting)`; Random
   uses `DungeonGenerator.rng_for("setting")`, so the dungeon's own RNG is untouched. Recorded
   in the replay's start as the id used, saved (`SaveGame.FORMAT` 4, older saves migrate to the
   classic dungeon) and sent in the snapshot (`setting`).
2. [x] **GM prompt**: `GameMaster.prompt_for()` appends `## This world: <name>` with `blurb`,
   `dungeon`, `gm_tone`, the potion name and the `npcs` (identical every turn, so cacheable).
3. [x] **STATE**: `world: {name, potion_name}`, `location.name` (the room's name here), creature
   names from `monster_flavor`, `location.creature_wants` from each creature's `instinct`.
4. [x] **Offline storyteller**: a line from `room_kinds[kind].lines` picked with
   `DungeonGenerator.rng_for("room_text:<id>")`, `offline` lines for checks, fights and player
   words (an RNG keyed on the event), creatures by their setting names.
5. [~] **UI**: creature names, room names in the door log line and the `door_open` event,
   `potion_name` in the log. Still open: a chapter heading in the log when a door opens, and the
   HUD's potion label (UI work, see ROADMAP G5/G6).
6. [x] **Secrets**: STATE `secrets` offers three unrevealed ones; the GM's `reveal_secret` action
   marks one known (saved, replayed, `secret_revealed` event) and the world memory keeps its words.
   **Portents**: the threat clock (DESIGN_NOTES, recommendation 8) brings them in order at 2, 4 and
   6 of 6, in STATE `threat.portent` for the GM and as written by the offline storyteller
   ([AI_GAME_MASTER.md](../AI_GAME_MASTER.md#the-threat-clock)).
7. [x] **Tests**: `game/tests/test_worlds.gd` checks every shipped file against the rules above
   and a deliberately broken one against every error message, plus the random pick, replays,
   saves, snapshots, offline lines, STATE, secrets and the prompt.

## `peddler` (0.11.0 T3, optional)

`{"name": "Pip Lanternbag", "line": "…"}`: who trades at the stair landings in this world (the
log and the shop write the name as it stands, so a common noun takes its article: "a peddler"),
and how they greet the party (one line, at most 300 characters, our own words in the world's
voice). Left out or broken: the classic dungeon's (`data/rules/shop.json` `peddler`).

## `biomes` (0.12.0)

The world's own dungeon levels: `{<biome id>: {rules: {...}, name, line, ...}}`, three of them
(levels 1-3; below them every world goes to the shared `overgrown` or `mines` by the seed, then
`fungal_deep`, `data/rules/biomes.json`). `rules` (T1, `scripts/world/biomes.gd`) holds the
numbers: `level`, `palette`, `room_weights`, `monster_weights`, `trap_weights`, `door_weights`,
`music`, `ambience`, `dressing` ([DATA.md](../DATA.md#biomes)); the words sit beside it (T2: the
biome's `name`, its `line`, its rooms' names and lines, offline lines). A shared biome's id here
without a `level` tunes that biome in this world. The rules re-weigh creatures and rooms, never the
SRD numbers or the encounter budget.

### The words (T2)

The deeper a delve goes, the more the world changes: each dungeon level is a **biome** (DESIGN_NOTES
9.6), chosen by `Biomes.of(world, level, seed)` (T1, pure), and every room carries it as its
`region`. The rules (palette, room and creature weights, music) are T1's; these are the words:

| World | Level 1 | Level 2 | Level 3 | Level 4 (seed: overgrown or mines) | Level 5+ |
|---|---|---|---|---|---|
| Classic dungeon | The Cellars | The Overgrown Halls | The Old Mines | The Crypt | The Fungal Deep |
| The Hollow Hill | The Root Hollows | The Barrows | The Under-Court | The Wildwood or The Iron Seams | The Pale Garden |
| Hearthmere | The Howes | The Sea-Caves | The Drowned Hall | The Ash-Roots or The Hoard-Diggings | The Rot-Lights |
| The Saltmill | The Ice Graves | The Black River | The Mill Deeps | The Sown Wood or The Copper Workings | The Lantern Bog |
| Spindlefell | The Old Workings | The Goblin Warrens | The Sump | The Garden Drifts or The Singing Seams | The Dreaming Deep |

- **Where the words live:** a world's under `biomes.<id>` of its file (above); the classic dungeon's
  (the five shared biomes) in `game/data/rules/biome_words.json` `biomes.<id>`, the same shape as
  T1's `data/rules/biomes.json` `biomes.<id>` so the two merge by key (words found in biomes.json
  are read too; biome_words.json's win). Read by `BiomeWords` (`game/scripts/gm/biome_words.gd`).
- **What a player sees:** the story page opens each level with a heading, "Level 2 · The Root
  Hollows"; coming down the stairs into another biome, the narration names it (offline: one of its
  `biome_enter` lines, in place of the landing's line); the delve's first room is followed by its
  biome's line; rooms are named and described the biome's way where it names their kind
  ("Ann opens a door: Red Seam Gallery."), else the world's.
- **The GM:** STATE `location.biome` is `{id, name, line}`; on the stairs' arrival into a new biome
  it adds `from` (the biome left above), and `gm_system.md` ("The deep changes") asks the GM to
  name the change. A `biome_changed` GM event (`GameMaster.biome_changed_event()`, T1's
  `{from, to, level}`) is narrated the same way if raised.
- **Voices:** the Hollow Hill's biomes take their feel from the Mabinogion and the Irish fairy
  tales (the hill's guests who never left, the cauldron, hounds white with red ears); Hearthmere's
  from Beowulf and the Grettir saga (howes and their greedy kings, the hall under the water, fire
  that burns on the mere); the Saltmill's from the Kalevala (the singers, the black river of the
  dead and the mother with her rake, the sower of the trees, the field of snakes); Spindlefell's
  from The Princess and the Goblin (the miners' old workings, the goblins' warrens and their plot
  to flood the mine, a thread of light). Every line is ours.
- **Tests:** `game/tests/test_biome_words.gd` (every world has words for every biome in
  `Biomes.all_for(world)`, no creatures or other worlds' names in them, STATE, the stairs, the
  heading), `scripts/gm-eval.sh --fixtures='biome*'` (the eval's `biom` column).

