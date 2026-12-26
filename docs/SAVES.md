# Saves and replays

## Saves

**F5** quick-saves, **F9** quick-loads, and the menu's **Continue** button loads the quick save.
With friends, see [Saves with friends](#saves-with-friends): the host's saves, the autosave on each
level and Host for friends > Continue with friends.
Files go to `user://saves/<slot>.sav` (macOS: `~/Library/Application Support/Godot/app_userdata/Emberdeep/saves/`).

What's stored (`GameState.to_save()`): seed, the level, the doors opened on it (in order) and the
records of those still unopened (locks, traps, secret doors), who searched where, heroes, monsters, items,
mode, initiative, log, id counters, the dice's RNG state, the world (`setting`, a setting id or
`""` for the classic dungeon) with the secrets the GM revealed (`secrets_known`), the GM's world
memory (`memory`) and threat clock (`threat`, `portent_pending`), and the AI game master's
conversation and story so far (`extra.gm_history`, `extra.gm_story`).
**The map isn't stored.** It's rebuilt from the seed and the opened doors (the generator is
deterministic), then checked against a hash of the saved map.

The test suite proves that loading a save and playing on gives exactly the same game as never
having stopped.

### Versioning

| Field | Meaning | On mismatch |
|---|---|---|
| `format` | layout of the save file (`SaveGame.FORMAT`) | older: migrated step by step in `SaveGame._migrate()`; newer: refused ("from a newer version") |
| `generator_version` | the dungeon rules (`data/rules/dungeon.json`) | refused: the map can't be rebuilt |
| `map_hash` | SHA-256 of every tile | refused if the rebuilt map differs |
| `data_fingerprint` | SHA-256 of all `game/data/` files | loads, with a warning in the log (balance changed) |
| `game_version` | `application/config/version` in `project.godot` | informational |

**When you change the save layout:** bump `SaveGame.FORMAT`, add a migration step from the old
format, and add a test that loads an old-format save. Format 2 adds each hero's `skills` list;
format-1 saves receive the pregenerated Fighter's proficiencies. Format 3 (character creation)
adds `class_id`, `species`, `background`, `expertise` and `speed` to each hero; older heroes
become the pregenerated Fighter they were (`Character.upgrade_hero()`): same numbers, no species
or background, so they gain no origin features and the old game plays on exactly as before.
Format 4 (worlds) adds `setting` and `secrets_known`; older saves become the classic dungeon
(`""`, no secrets), which is what they were. A save whose world isn't installed loads as the
classic dungeon and says so in the log; its creatures keep the names they were saved with.
Format 5 (short rests) adds `hit_die` (the class's die size) and `hit_dice` (how many are left
to spend) to each hero; older heroes get their class's die and a full pool (one per level), HP
unchanged. A format-3 save goes through both steps.
Format 6 (the GM that remembers) adds the world memory (`memory`: `{kind, name, note, room, by}`
entries, see [AI_GAME_MASTER.md](AI_GAME_MASTER.md#world-memory)) and the threat clock (`threat`,
`portent_pending`); older saves start with an empty memory and an empty clock, which is what they
had. The migration is its own step (`5:` in `_migrate()`), so another format bump chains after it.
A save's memory is rebuilt entry by entry on load (`WorldMemory.sanitize()`): junk, unknown kinds
and instruction-like text are dropped.
Format 7 (combat choices) adds each hero's turn flags (`has_bonus_action`, `has_reaction`,
`disengaged`, `sneak_used`, all ready) and `second_wind` (a full set of uses: 2 for a Fighter,
0 otherwise), and each creature's `has_reaction` and its stat block's `ranged` attack
(`GameState.upgrade_monster()`), so an old game's archers shoot. Numbers are otherwise unchanged;
the turn rules are not (potions are a bonus action now), so an old save plays on under the new
rules, and an old replay reports `data_changed` (see below).
A hero made by hand (character creation by hand, [DATA.md](DATA.md#character-creation-by-hand))
also holds `choice`, its clamped hand-picked choice, which its kit and Versatile feat are read
from in play; heroes with the suggested build don't have it. That is an optional field, not a
new format: a save without it (every older one) is a game of suggested builds, which is what
it was, and a broken `choice` in an edited save counts as none (kit A, the species' own feat).
Format 8 (levels) adds each hero's `xp` (what its level needs: 0, since every older hero is
level 1), the uses of Action Surge and Channel Divinity (full; 0 for a level-1 hero, who has
neither), and the turn's `attacks_left` (Extra Attack) and `steady_aim` (`Character.upgrade_hero_levels()`).
Numbers are unchanged; the rules now award XP, so an old game levels up from its next fight on, and
an old replay reports `data_changed`.
Format 9 (doors and dungeon levels, dungeon generator v2) adds `level` (which level of the deep the party
is on, 0 = the first), `doors` (the records of the unexplored doors of that level: a lock picked,
a trap found or made safe, a secret door found, the GM's locks and traps), `searched` (room id ->
the heroes who searched it), `hinted` (rooms where the GM hinted at a secret door), `gm_doors`
(the GM's door features per room) and `legacy_openings`. Its migration is its own step (`8:` in
`_migrate()`, after levels' `7:` step): an older save is on the first level with nothing searched,
and since generator v1 had no door kinds, the save's generator version 1 becomes 2 with
`legacy_openings` set to the doors it had opened: the rebuilt map builds those openings (and the
start room) as v1 rooms, plain doors and no stairs, so it matches the saved map hash tile for
tile, and only doors opened after the load are v2 doors. On load the doors are
rebuilt from the seed and the doors opened, each saved record is put back, and a save whose doors
don't match the rebuilt ones (a different set, or a secret door where the map has none) is refused.
Replays that start from an old save get the same treatment in `GameState.load_save()` (a missing
world is the classic dungeon; `Character.upgrade_hero()` fills in every hero field, levels'
included (`upgrade_hero_levels()`), `GameState.upgrade_monster()` every creature field, and a state
without `level` is on the first dungeon level with v1 rooms for the doors it had opened).
Format 10 (0.8.0 T1: saving throws, damage types, conditions) adds each hero's
`save_proficiencies` (its class's two), `damage_type` (its melee weapon's) and, for a Dwarf,
`resistances` (`Character.upgrade_hero_defenses()`), and makes a hero at 0 HP who is not dead
Unconscious (`conditions: [{id: "unconscious", source: {id: "dying"}, ...}]`), as the rules now
say. Creatures need nothing: they read their saves and defenses from their kind
(`monsters.json` `defenses`). Any hero or creature may now carry `conditions` (absent when none;
[ARCHITECTURE.md](ARCHITECTURE.md#conditions)). The migration is its own step (`9:` in
`_migrate()`), so another track's bump chains after it; `Character.upgrade_hero()` calls the same
function for replays that start from an old state. An old game plays on under the new rules
(proficient saves, typed damage, conditions), and an old replay reports `data_changed`.

Format 11 (0.8.0 T3, traits and features) adds `traits_seen` (creature key -> the trait
ids the party has seen it use this delve: what the examine panel and the GM may name); an older
save starts with none seen, which is what it had. Its migration is its own step (`10:` in
`_migrate()`). The other T3 state is optional fields that an older save simply lacks: a hero's
`style` / `order` choices (a missing one is the class default: Defense, Thaumaturge), the turn's
`help_*`, `vex`, `sapped`, `slowed`, `cleave_used` marks, a creature's `grappling`, `turned_by`,
`surprised`, and a hero's `stench_safe`. A save made before conditions stores none, so nothing
is Prone or Grappled on load.

Format 12 (spells, 0.8.0 T2) adds each Cleric's and Wizard's `cantrips`, `prepared`, `spellbook`
(Wizard), `slots` (left per spell level), `concentration`, `arcane_recovery` and `can_prepare`
(`Spellcasting.upgrade_hero()`, its own `11:` step in `_migrate()`): an older caster gets the
spells its class picks for a hero whose player didn't choose ([DATA.md](DATA.md#spells)) and full
slots for its level, its HP and everything else unchanged; heroes of other classes are untouched.
Creatures and heroes gain `spell_effects`, and heroes `long_rest_level`, `slot_turn`,
`auto_shield`, `revivable`, `death_round` and `spell_targets`, only once a spell or a long rest
touches them, so an older save simply has none. An old replay reports `data_changed`: the bot's
casters now cast.

Format 13 (species and looks, 0.9.0 T5) adds every hero's `looks` (`{skin, hair, hair_style,
beard, mark, cloak, height}`, [DATA.md](DATA.md#looks)); its `12:` step in `_migrate()` gives an
older hero the looks its name and species pick (`Looks.default_for()`, the same a hero of an older
replay gets), so nothing else changes. The Gnome, Goliath and Orc came with this format: their
heroes carry `ancestry_used` (Goliath), `rush_used` and `relentless_used` (Orc), and any hero may
carry `temp_hp` (absent at 0); the older species carry none of them, so their hashes stay.
Format 14 (0.10.0) also carries the Dragonborn's `breath_used` and the Tiefling's `legacy_used`
(the legacy spells cast without a slot since its long rest; absent when none): new keys of new
species, nothing to migrate.

Format 14 (0.10.0) is one format for two tracks. The delve's shape (T1) adds to `state`
`run_length` (`"short"`, `"standard"`, `"long"`, or `""` for a delve with no goal), `run_state`
(`{boss, felled, won, spoke, room}` once the lair is built) and `run_stats` (the end screen's
numbers, counted from the events; saved, never hashed), and a hero who lived through a win may
carry a cosmetic `title`; the `13:` step in `_migrate()` gives an older save `run_length: ""` and
`run_state: {}`, a delve with no goal that goes on until a wipe, as it was played. Difficulty
and talking (T4) add three optional keys to `state`: `difficulty`
(`{id, values}`, [DATA.md](DATA.md#difficulty); absent for a Standard delve), `parley` (the groups
that were urged in vain, `"<level>:<room>:<kind>": "failed" | "refused"`; absent until one is) and
`mercy_used` (absent at 0), for which the same `13:` step adds nothing: an older save is a
Standard delve nobody had talked to, which is what it was. A loaded difficulty is clamped to the
sliders (`Difficulty.resolve()`), and `parley` keeps only those two values. A new game's recording
`start` carries `difficulty` the same way (only when it isn't Standard), and `Replay.begin()` hands
it to `new_game()`, so a Story or Grim replay plays at its own difficulty and every older replay at
Standard.

Format 15 (0.11.0 "Treasure") is one format for all five tracks, with one `14:` step.

**T2, the items engine.** A hero's `inventory` is a list of stacks `{key, n}` (was a list of item names; a stack
may add `name`, `base`, `spell`, `damage_type`, `charges`, `used`: `scripts/core/inventory.gd`),
and every hero carries `gold_cp` (copper, never below 0) and `equipped` (`{main_hand?, armor?,
shield?, ranged?}`: catalogue keys); a hero may carry `attuned`, `attune_pending`,
`item_abilities`, `item_fx`, `item_speed`, `item_added` and `item_temp` (absent until used). Floor
items carry `key` and `n` besides `name` (a spread hazard also `hazard`, `cells`, `by`; coins
`gold_cp`), and a creature may carry `burning` and `oiled`. The `14:` step in `_migrate()` runs
`Inventory.upgrade_hero()` on every hero (the old names become stacks: "a potion of healing" is
`potion_of_healing`, a world's flavor item the key of the curio of that name in its d20 table (T4), any other name `<world>__<words>` keeping its name, the classic dungeon's
`classic__`; gold 0; the class kit's weapon, armour, shield and ranged weapon put in the pack and
in hand, so its numbers stay what they were) and `Inventory.upgrade_floor()` on the floor items.
`GameState.load_save()` runs the same two (a replay from an old save skips `_migrate()`).

**T3, the peddler,** saves nothing: the stock is drawn from the seed and the level, the purse is
T2's `gold_cp`.

**T4, loot and starting items,** adds only optional keys: loot lies as T2's floor items (`{key, n}`,
coins `{key: "gold", gold_cp}`); heroes may carry `rolled` (`[{key, n}]`: the trinket and gear rolled
for them); `run_state` may carry `hoard` (the lair's finds with their floor ids); a choice may carry
`kit_roll` (the hero creator's roll). A 0.10.0 hero rolled nothing and an older lair has no hoard.

**T5, the GM's items:** a hero may carry `gm_gifts`, the rooms (`"<level>:<room>"`) where the GM's
`give_item` gave them something, so the limits (one a room, six a delve) hold across a save; absent
on every older hero (none given).

`tests/test_items.gd` loads a 0.10.0 (format 14) save through the step.

Heroic Inspiration (0.8.0 T5) needs no new format: a hero holds `inspiration: true` and
`inspiration_armed: true` only while it has it (absent otherwise), and the save's
`inspired_rooms` (the GM's awards, one `"<level>:<room>"` each) is there only once the GM has
given one; a save without them (every older one) is a game with none, which is what it was, and
the state hash of a game without them is the same as before. The fight's moments for the GM
(`GameState.story_notes`) are narration only and never saved.
Seats and the away mark (0.10.0 T2) need no new format either: a host's save holds who may come
back for which hero in `extra.seats` (outside the rules, beside the GM's conversation), and a hero
whose player was away when the game was saved holds `away: true`, which `load_save()` drops (seats
are given out again after every load). A save without seats (every older one, and every local one)
is a party of the host's own heroes, which is what it was.

Format 16 (0.12.0 "The deep changes") is one format for all five tracks, with a `15:` step that
adds nothing: a hero may carry `drained` (a Specter's Life Drain on its HP maximum, given back by
a long rest) and a gear stack `worn` (a Rust Monster's rust on nonmagical metal armour or
weapons), both absent until used, and the map is generator v3 (rooms carry `region`, their
biome). A v2 save is rebuilt as v3 by `SaveGame.check()` (the same tiles and secret doors; its
saved door records go back over the rebuilt ones, so the map hash still checks it); a v2 replay
reports the intended mismatch. The words, the look and the sound follow the rooms' region and
`Biomes.of()`, so nothing of theirs is saved.

**When you change dungeon generation:** bump `generator_version` in `dungeon.json`.

## Saves with friends

*0.10.0 T2*, [NETWORKING.md](NETWORKING.md#saves-with-friends).

- **The host saves** with F5, out of a fight; in a fight the log says "With friends, saves are
  made out of a fight: finish it first."
- **The host autosaves** on each new level (`user://saves/autosave.sav`, `SaveGame.AUTO`), after
  the stairs; nothing is written to the log (the log is part of the game's state, and a save is
  not an input), the console prints `AUTOSAVE level=N ok`.
- **What a host's save adds:** `extra.seats`, `{hero id: {key, name}}` for each friend's hero
  (`Net.save_seats()`): `key` is the SHA-256 of that friend's client id (`user://client_id` on their
  computer), never the id itself, so a shared save can't be used to pose as them.
  `Net.saved_seats(data)` reads them back and drops anything malformed.
- **Host for friends > Continue with friends** lists every save in `user://saves/`
  (`SaveGame.list_saves()`, newest first: the slot, the world and level, the party with each hero's
  class and level, how many heroes friends may take back, or why it can't be continued) and opens
  the table for the one picked. Friends who join from the same computer under the same name take
  back their heroes (the same id, XP, level, items, HP and conditions); another computer under that
  name is refused; a new name sits down for a new hero. At the start the save is loaded
  (`GameState.load_save`, a `save` start of the recording), each claimed hero is given to its friend
  and each unclaimed one waits as nobody's (owner 0, away: its turns pass or the host's game plays
  it, the host's choice in the lobby; its friend may still come back for it), through recorded
  `seat` inputs, so the continued delve replays.

### Safety

- Saves use Godot's binary Variant format, read with objects **disallowed**, so a save file
  someone sends you can hold data but never run code. Exact types survive (ints stay ints,
  `Vector2i` stays `Vector2i`), unlike JSON.
- Writes go to a `.tmp` file that is then renamed over the old save, so a crash mid-save never
  destroys the previous one.
- A save that fails a check is refused before anything in the running game changes.
- LAN: only the host can save, and only out of a fight. F9 and the title's Continue load locally:
  every hero becomes the local player's, none away. Continuing with friends goes through the lobby
  (below).

## Replays

The game records how it started (new game with a seed, or a save) and **every input to the
rules**, in order: player intents, applied AI game master replies, players joining or leaving.
That's `GameState.recording`. Since the rules are deterministic, replaying the inputs reproduces
the game exactly. The AI's replies are recorded, so its randomness doesn't matter.

- **F12** saves the current game's replay to `user://replays/<date>.replay` and prints the path.
  Attach it to a bug report.
- Check that a replay reproduces (exit code 0 if it does):
  ```bash
  "$GODOT" --headless --path game -- --replay=path/to/file.replay
  ```
- Watch it play:
  ```bash
  "$GODOT" --path game -- --replay=path/to/file.replay --watch
  ```
- The smoke bot can record one: `-- --smoke --record=out.replay`.

A replay stores the hash of the final state, so a mismatch means the rules' behavior changed
(intended or a bug). A `new` start lists each hero's `choices` ({class, species, background}, and the hand-picked
parts of a hero made by hand) and every `join` input carries the joiner's, clamped, so replays
rebuild the same heroes. It also records
the world as the id that was used (`"setting"`; a Random pick is stored as the setting it picked),
so the same names come back; recordings without it replay as the classic dungeon. Recordings from
before character creation (no choices) still run, with default heroes, but no longer match:
the default hero changed from the pregenerated Fighter to an SRD-built one (intended). It also records the generator version and data fingerprint, and reports when
the data has changed since it was recorded.
