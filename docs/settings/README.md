# Settings ("worlds")

A setting re-skins the same dungeon engine: same room kinds, same SRD monsters, same rules,
different names, descriptions, people and tone. Four exist as data today. **None is wired into
code yet**: nothing in `game/scripts/` reads `game/data/settings/`. The design reasons behind them
are in [DESIGN_NOTES.md](../DESIGN_NOTES.md).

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
| `monster_flavor` | object | keyed by monster `key` from `game/data/srd/monsters.json`: `{name, description, instinct, voice}` |
| `monster_wishlist` | object[] | `{srd_name, as, note}`: SRD 5.2.1 creatures this setting would use if their stat blocks are added |
| `items` | string[] | flavor item names, lowercase with an article ("a dented gold cup") |
| `potion_name` | string | how this world names the Potion of Healing (display only) |
| `npcs` | object[] | `{name, role, want, fear, voice}` |
| `secrets` | string[] | about six facts the GM can reveal anywhere (see DESIGN_NOTES, "secrets and clues") |
| `portents` | string[] | three steps of the setting's threat, in order (see DESIGN_NOTES, "fronts and clocks") |
| `offline` | object | `{check_result: [], combat_over: [], idle: []}` lines for the offline storyteller |

Rules for the data:

- `room_kinds[].kind` must be one of `dungeon.json` `room_kinds` or `"entrance hall"`. Each
  setting covers all eleven, so it can replace `OfflineProvider.ROOM_LINES` completely.
  `name` is the setting's name for the room; `lines` are 2+ one- or two-sentence descriptions,
  second person, present tense, no creatures (the engine adds those).
- `monster_flavor` keys must exist in `monsters.json`. The flavor changes words, never numbers.
- Do not give a flavor item the exact name of a consumable (`"a potion of healing"`): that would
  make it a real potion. Use `potion_name` for the display name instead.
- Keep it free of the "D&D" trademark and of named official settings (see [LEGAL.md](../LEGAL.md)).

## Intended wiring (a later step)

1. **Pick a setting** per delve: host menu, saved with the seed (`SaveGame`), sent to clients in
   the snapshot. Bump `SaveGame.FORMAT` when this is added.
2. **GM prompt**: append `gm_tone`, `blurb` and `dungeon` to the system prompt (still identical
   every turn, so still cacheable).
3. **STATE**: add `setting: {id, room_name, monster_names}` for the current room, so the GM uses
   "hill-hound" for `wolf`. Add the creature's `instinct` to each creature entry.
4. **Offline storyteller**: choose a line from `room_kinds[kind].lines` with the room's RNG
   (`DungeonGenerator.rng_for("room_text:<id>")`, never `randi()`), and `offline` lines for the
   other events. Name creatures with `monster_flavor[key].name`.
5. **UI**: room name in the log header ("Feasting Hall"), monster display names, `potion_name`.
6. **Secrets and portents** need engine support first (DESIGN_NOTES, recommendations 6 and 8).
7. **Tests**: a data test that checks every setting file against the rules above (kinds, monster
   keys, no consumable names, non-empty lines), so a typo fails CI instead of a playtest.
