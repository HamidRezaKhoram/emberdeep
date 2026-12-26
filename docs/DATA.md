# Game data

Every rules number and piece of content lives in `game/data/`, not in code. Code reads it through
`GameData` (`game/scripts/core/game_data.gd`) as typed values, such as `GameData.balance.sight_tiles`.
To tune the game, edit a file; no code changes needed.

| File | What | Notes |
|---|---|---|
| `data/rules/balance.json` | speed, sight range, how fast creatures lose track, chase range, party size (`max_party`), GM limits, encounter and item odds, how rooms build encounters (SRD 5.2.1 XP budget per character, XP by CR, difficulty and share by depth, breathers, CR cap by depth, group caps), items every new hero carries (`starting_items`), when a short rest is safe (`rest.safe_tiles`), whether creatures use their ranged attacks (`combat.monsters_shoot`); the difficulty presets and sliders (`difficulty`, [below](#difficulty)) | safe to tune freely; check with `scripts/playtest.sh` ([below](#balance-and-pacing)) |
| `data/rules/dungeon.json` | room and corridor sizes, exit odds, room kinds, start room; door kinds by depth, lock/force/secret DCs, noise reach, the GM's door limit (`doors`); stairs and levels ([below](#doors-and-traps)) | **changes the map a seed makes**: bump `generator_version` |
| `data/rules/heroes.json` | character creation: classes, species, backgrounds, Origin feats, weapons, armor, the standard array ([below](#character-creation)) | SRD 5.2.1 derived |
| `data/rules/looks.json` | heroes' looks (0.9.0): skin tones (a 12-tone ramp and tones per species), hair colours and styles, beards, marks, cloaks, heights, the doll's size per species ([Looks](#looks)) | cosmetic only, never a number; the ramp after the Monk Skin Tone Scale (CC BY 4.0) |
| `data/rules/items.json` | item names rooms can hold; `consumables`: usable items by exact name (`effect: heal`, `amount` dice) | consumables SRD 5.2.1 derived (Potion of Healing 2d4+2) |
| `data/srd/equipment.json` | the item catalogue's mundane half (0.11.0): the five coins, 38 weapons, 12 armours and the Shield, 37 tools, 80 pieces of adventuring gear, 5 kinds of ammunition, 7 equipment packs, with SRD prices in copper and weights ([Items](#items)) | SRD 5.2.1 derived; page per entry in `_srd`; `text` is ours |
| `data/srd/magic_items.json` | the item catalogue's magic half (0.11.0): every SRD 5.2.1 magic item, 304 entries with each strength or kind its own key: rarity, category, attunement, value ([Items](#items)) | SRD 5.2.1 derived; page per entry in `_srd`; `text` is ours |
| `data/rules/loot.json` | 0.11.0: loot tables by depth band (`shallow`, `middle`, `deep`), the `secret` table and the lair's hoard (`lair`): weighted entries of coins, gear, magic items by rarity, the world's trinkets and the world's own magic items, with `world` and `biome` filters; the Rare rule; the starting gear table; the classic dungeon's d20 curios ([below](#loot)) | ours, built on the SRD 5.2.1 Magic Item Rarities; every draw on the dungeon's RNG |
| `data/rules/biomes.json` | 0.12.0: the shared biomes (cellars, overgrown, mines, crypt, fungal_deep) and which dungeon level is which biome; per biome its name and line, palette, room, creature, trap and door weights, music, ambience and dressing ([below](#biomes)); each world's own biomes are the `biomes` of its file | **changes the map a seed makes**: bump `dungeon.json` `generator_version`; our design, the creatures SRD 5.2.1 keys |
| `data/srd/skills.json` | skill ids, names and associated abilities | SRD 5.2.1 derived |
| `data/srd/spells.json` | the curated Cleric and Wizard spells (7 cantrips, 27 of levels 1-3) as data-driven effects, and each caster's slots, cantrips and prepared spells by level ([Spells](#spells)) | SRD 5.2.1 derived |
| `data/srd/monsters.json` | monster stat blocks (below); `defenses`: each creature's saving throws, damage types, resistances, vulnerabilities, immunities and condition immunities ([below](#damage-types)) | SRD 5.2.1 derived, checked against the SRD; page per entry in `_srd` |
| `data/rules/conditions.json` | the conditions (Prone, Poisoned, Frightened, Grappled, Restrained, Incapacitated, Paralyzed, Unconscious, Blinded, Invisible): each a name, a one-line rule, an icon and its effect flags ([below](#conditions)) | SRD 5.2.1 derived (Rules Glossary), each entry cited in `_srd` |
| `data/srd/traps.json` | traps on doors (detect, disarm, save, damage by level tier, the depth they start at) and Thieves' Tools (who is proficient, the DCs) ([below](#doors-and-traps)) | SRD 5.2.1 derived (Gameplay Toolbox, Traps; Equipment, Tools); simplifications in each `_srd` |
| `data/rules/instincts.json` | what each creature wants (`instincts`: monster key -> text), shown to the GM in STATE `creature_wants`; who talks and how willing (`talks`, [below](#talking-instead-of-fighting)) | original text; a setting's `instinct` wins; words only (`talks` holds the SRD 5.2.1 Influence numbers) |
| `data/settings/<id>.json` | settings ("worlds"): room names and lines, creature and item names, potion name, GM tone, people, secrets, offline lines ([settings/README.md](settings/README.md)) | original text; re-skins only, never numbers, except the world's own `biomes` rules (0.12.0: weights and palettes, [Biomes](#biomes)); every `.json` here is offered in the menu |
| `data/prompts/gm_system.md` | the AI game master's instructions | |

Keys starting with `_` (like `_note`) are comments and are ignored.

## Monsters

0.10.0 adds five SRD 5.2.1 stat blocks of CR 3 for the lairs (`lair: true`): the Owlbear (the
classic dungeon), Green Hag, Wight, Winter Wolf and Hobgoblin Captain, each read at
rules.omnisgm.com (the SRD 5.2.1 conversion; its `_srd` says what is not modelled: the Green
Hag's spells, the Wight's Life Drain, the Winter Wolf's Cold Breath, the Captain's Aura of
Authority). Their `_srd` page numbers are estimated from the A-Z order.

`data/srd/monsters.json` holds 23 creatures of CR 1/8 to 2 from the SRD 5.2.1 (CC-BY-4.0,
[LEGAL.md](LEGAL.md)), and since 0.12.0 (track T5) ten more for the biomes, met only where a biome's
creature weights (`data/rules/biomes.json` `monster_weights`) name them (`biome_only`): Violet
Fungus, Swarm of Bats, Swarm of Rats, Swarm of Insects, Rust Monster, Specter, Giant Crab, Sahuagin
Warrior (`sahuagin`), Ice Mephit and Steam Mephit. Each entry has these fields, and `_srd` says where it came from:

| Field | Meaning |
|---|---|
| `key` | id used by code, the GM (`allowed_monsters`), debug `/spawn` and art (`art/monsters/<key>.png`); lower_case; never renamed |
| `name` | the SRD stat block's name |
| `cr` | Challenge Rating as a number (1/8 = `0.125`) |
| `ac`, `dex` | Armor Class and Dexterity score (Dexterity sets initiative) |
| `hp` | the stat block's Hit Point dice (`2d8+4`), rolled per creature |
| `speed` | in 5-ft squares (30 ft = 6); the fastest of its speeds, as the map has no flying or climbing yet |
| `attack_bonus`, `damage` | the main melee attack (an opportunity attack uses it). Extra damage of the same type is folded in (a Cultist's sickle); damage of another type, riders and Multiattack are in the `traits` section ([Creature traits](#creature-traits)) |
| `ranged` (optional) | the stat block's ranged or thrown attack: `{name, attack_bonus, damage, range: [normal, long]}` in feet ([Combat choices](#combat-choices)) |
| `_srd` | `"p. NNN; ..."`: the SRD 5.2.1 page and what the engine leaves out (or "traits below") |
| `biome_only` (optional) | 0.12.0: true for a creature met only where a biome's `monster_weights` name it; with no weights the encounter roll's even pick leaves it out (`GameData.in_common_pool()`; the lair's escort fallback too). `scripts/playtest.sh --new-creatures` puts them all in the mix |
| `_check` (optional) | true: a number or page we were unsure of; recheck against the SRD 5.2.1 PDF |

Only creatures that are in the SRD 5.2.1 may be added, with their SRD numbers; a creature
of our own goes in with a note that it is not SRD. The test suite checks that every entry has
every field, a page between 258 and 364 (the SRD's creature chapters), and numbers in the range of
SRD creatures of CR 0-2 (AC 5-19, attack +0 to +7, average damage 1-20 …); raise those ranges when
stronger creatures arrive.

**Encounters** (`GameState.roll_monster_group`) follow the SRD 5.2.1 encounter-building method
(Gameplay Toolbox, *Combat Encounter Difficulty*), with the numbers in `balance.json` `encounters`:

1. 40% of new rooms (`monster_chance`) get creatures. The room's **difficulty** comes from its
   depth band (`difficulty_by_depth`): Low, Moderate from depth 5, High from depth 9.
2. **XP budget:** each hero's *XP Budget per Character* for their level at that difficulty
   (`xp_budget_per_character`, the SRD table for levels 1-20: level 1 is 50 / 75 / 100), summed
   over the party, times the band's `share`: 1/2 in the first two depths, 3/4 to depth 4, 1.33 from
   depth 5; times the party level's `share_by_level` (the party's level is its lowest living
   hero's: 0.8 at level 2) and the party size's `share_by_party_size` (1 for every size since 0.8.0; was 0.85 for two heroes). The party is
   every hero in the game who isn't dead (a dying hero counts) when the door opens; a hero who joins
   later changes no room already open. Three monster rooms in ten (`breather_chance`) are breathers
   and spend 85% (`breather_share`; two thirds before 0.8.0).
3. **Spend it:** one kind of creature, picked evenly among those with CR at most the room's cap,
   the higher of the depth's, `max_cr_base + max_cr_per_depth × depth` (1/8 at the start, 1/4 from
   depth 2, 1/2 from depth 4, 1 from depth 10, 2 from depth 20), and the party level's
   (`max_cr_by_level`: 1/8, 1/4, 1/2, 1, 2 for levels 1-5), whose XP (`xp_by_cr`, the SRD's *Experience Points by Challenge Rating*: CR 1/8 =
   25, 1/4 = 50, 1/2 = 100, 1 = 200, 2 = 450) fits the budget; then as many as the budget buys
   without going over, at most `max_per_character` (2) per hero and `max_group` (4 since 0.8.0; was 6) in all. If the
   budget buys none, one of the cheapest creatures under the cap. The kind must also
   spend enough of the budget as a group (`min_spend_by_level`: 60% at levels 1-2 and 50% at 3
   since 0.8.0, 35% at level 4, 45% at 5; if no kind can, the kinds that spend the most), so a
   level-5 party no longer meets six rats and a pair no longer meets a lone rat.
4. **Leaders** (`leaders`): from party level 4, half the monster rooms that aren't breathers hold
   a mixed group, a leader of the strongest kind costing at most half the budget and minions of a
   weaker kind for the rest (an Ogre with Kobold Warriors, a Ghast with Zombies); the group limits
   count the leader. If no minion fits, the room holds one kind as above.

The SRD 5.2.1 has no encounter multiplier for groups (the 5.1 one is gone); its *Troubleshooting*
advice (more than two creatures per character calls for fragile ones; a creature of CR above the
party's level can fell a character in one action) is what `max_per_character` and the CR cap follow.
The `share` and the depth bands are Emberdeep's: depth stands in for the dungeon growing more
dangerous, the party's level for the heroes growing stronger (both raise the CR cap; the budget
follows each hero's level), and the heroes lack a long rest. The by-level tables follow the SRD's
*Step 3* ("spend as much of your XP budget as you can without going over") and *Troubleshooting*
(*Powerful Creatures*: every level's cap is below that level; *Number of Stat Blocks*: two kinds
at most; *Combat Encounters, Mixed Monster Groups* for leaders), checked in December 2026 against the
SRD 5.2.1 as converted at rules.omnisgm.com (Gameplay Toolbox).
Every creature's XP comes from its CR (`MonsterSpec.xp`); a CR missing from `xp_by_cr` is a load error.
The roll takes three RNG draws for a group (chance, breather, kind) and one for an empty room;
a party at the leaders' level draws once more (led or not), and a led room draws its leader and
its minions' kind in place of the kind.

Sampled over 3000 rooms per row for level-1 heroes (two heroes spend 0.85 of the budget) (the tests print this table, with parties of 1
and 6 as well); each cell is budget XP / mean group XP / mean creatures (largest group):

| Depth | Difficulty | Max CR | Kinds (2 / 4 heroes) | 2 heroes | 3 heroes | 4 heroes |
|---|---|---|---|---|---|---|
| 0 | Low × 1/2 | 1/8 | 5 / 5 | 42.5 / 25 / 1.0 (1) | 75 / 67 / 2.7 (3) | 100 / 85 / 3.4 (4) |
| 2 | Low × 3/4 | 5/16 | 12 / 12 | 63.75 / 43 / 1.3 (2) | 112.5 / 88 / 2.5 (4) | 150 / 135 / 3.8 (6) |
| 4 | Low × 3/4 | 1/2 | 12 / 16 | 63.75 / 42 / 1.3 (2) | 112.5 / 88 / 2.2 (4) | 150 / 125 / 3.1 (6) |
| 6 | Moderate × 1.33 | 11/16 | 16 / 16 | 169.57 / 114 / 2.6 (4) | 299.25 / 197 / 4.4 (6) | 399 / 237 / 5.0 (6) |
| 8 | Moderate × 1.33 | 7/8 | 16 / 16 | 169.57 / 115 / 2.7 (4) | 299.25 / 198 / 4.4 (6) | 399 / 238 / 5.0 (6) |
| 14 | High × 1.33 | 1 7/16 | 20 / 20 | 226.1 / 159 / 3.0 (4) | 399 / 232 / 4.3 (6) | 532 / 298 / 4.9 (6) |

A party of two meets a lone weak creature at first, then a pair or a lone stronger one, and never
two CR 1/2 creatures; a party of four meets
twice the XP, groups of up to six, and the Hobgoblin Warrior, Shadow and Gray Ooze from depth 4.
About three groups in ten are breathers in every row. Creatures cost 25 XP and up, so the budget
only changes a group at multiples of 25: a small change to a `share` can do nothing (0.75 to 0.83
buy the same groups), or move a party size across a threshold (0.9 instead of 0.75 from depth 2
cost 3-hero parties 3 points of survival and doubled early wipes).

At higher party levels (the tests print this, `LevelTests._test_encounters_by_level`; 3 heroes,
2000 rooms per row):

| Party level | Depth | Max CR | Budget XP | Mean group XP | Mean creatures | Led |
|---|---|---|---|---|---|---|
| 1 | 6 | 0.688 | 299 | 197 | 4.4 | 0% |
| 2 | 6 | 0.688 | 479 | 279 | 5.4 | 0% |
| 3 | 6 | 0.688 | 898 | 333 | 6.0 | 0% |
| 4 | 6 | 1.0 | 1496 | 794 | 5.9 | 35% |
| 5 | 6 | 2.0 | 2992 | 1902 | 5.7 | 34% |
| 1 | 12 | 1.25 | 399 | 233 | 4.3 | 0% |
| 2 | 12 | 1.25 | 638 | 349 | 5.2 | 0% |
| 3 | 12 | 1.25 | 1596 | 481 | 5.9 | 0% |
| 4 | 12 | 1.25 | 1995 | 941 | 6.0 | 32% |
| 5 | 12 | 2.0 | 4389 | 2285 | 6.0 | 33% |

These numbers were tuned with `scripts/playtest.sh` (bots, parties of 2-4); every change and why
is in the `_note`s of `balance.json`, and the before/after tables are in
[DESIGN_NOTES.md](DESIGN_NOTES.md#balance-playtests-g3). Re-run it after changing any of them.

Changing the list or the budget changes what a seed spawns (not the map): the data fingerprint
changes with it, so old saves load with a warning and old replays report the mismatch.

## Validation

`GameData.load_all()` checks every value: type, whole number vs fraction, allowed range, dice
expressions (`1d8+2`), required keys and sections, and repeated monster keys. Each problem is
reported as `file: key: what is wrong`, for example:

```
res://data/rules/balance.json: sight_tiles: expected a whole number, got 2.5
res://data/srd/monsters.json: monsters[3]: hp: 'lots' is not a dice expression like 1d8+2
```

A bad value falls back to a safe default (or is clamped into range), so the game still runs,
and the error is printed. The test suite fails if the shipped files have any error.

The encounter tables in `balance.json` are checked as tables: `xp_by_cr` keys must be CRs as the
SRD writes them (`1/8`, `1/2`, `3`) with whole XP that never drops as CR rises, and every CR in
`monsters.json` must have a row; `xp_budget_per_character` must run unbroken from level 1, each row
`[low, moderate, high]` with low ≤ moderate ≤ high and no column below the level before;
`difficulty_by_depth` must start at depth 0, rise, and name `low`, `moderate` or `high`:

```
res://data/rules/balance.json.encounters.xp_budget_per_character: 2: expected [low, moderate, high]: ...
res://data/rules/balance.json.encounters.difficulty_by_depth[0]: difficulty: 'deadly' is not one of low, moderate, high
res://data/srd/monsters.json: monsters[23]: cr: 3 has no XP in res://data/rules/balance.json encounters.xp_by_cr
```

Settings are checked against the engine (`WorldSetting.from_data()`): every room kind covered
with 2+ lines, monster keys that exist, no article in creature names (the engine writes "The
hill-hound"), no flavor item named like a consumable, offline lines present, no trademark. A
file that can't be a setting at all (not an object, another `schema`, an `id` that isn't the file
name) is left out of the menu; any other problem falls back (the classic room line, the SRD
name) and is reported like the rest:

```
res://data/settings/hollow_hill.json: room_kinds[0]: kind: 'ballroom' is not a room kind (...)
res://data/settings/hollow_hill.json.monster_flavor: dragon: is not a monster key in monsters.json
```

## Character creation

A hero is built from a choice of class, species and background (`Character.build()` in
`game/scripts/core/character.gd`, SRD 5.2.1 Character Creation, level 1). Nothing derived is
stored in `heroes.json`; the file holds the SRD's pieces and the code does the SRD's arithmetic:

| Number | How (SRD 5.2.1) | Data |
|---|---|---|
| Ability scores | the class's standard-array assignment ("Standard Array by Class"), then the background's increase: +2/+1 or +1/+1/+1 among its three abilities, max 20. The engine takes the pattern that raises the most modifiers, weighted by the class's `ability_priority`; among equals, the one with more points on the more important abilities | `classes.*.abilities`, `ability_priority`, `standard_array` (validated: each class uses it once each), `background_increases`, `max_ability_score`, `backgrounds.*.abilities` |
| Hit points | hit die + Constitution modifier (+1 per level for Dwarven Toughness), at least 1 | `hit_die`, `species.*.hp_per_level` |
| Armor Class | armor base + Dexterity modifier up to the armor's limit (`dex_max`: -1 none, 0 heavy), or `unarmored_ac` + Dexterity; + `shield_ac` with a shield; + `armored_ac_bonus` (Defense) while armored | `armor`, `shield`, `armored_ac_bonus`, `armor.*` |
| Attack and damage | +2 proficiency (every class is proficient with its starting weapon) + Strength, or the better of Strength and Dexterity with a finesse weapon; that modifier is added to the weapon's dice | `weapon`, `weapons.*` |
| Skills | the background's two, then the class's `skill_count` picks from `skill_choices`, then the species' (Keen Senses, Skillful), then feats' (Skilled), each taking the next skill in the class's `skill_preference` the hero lacks; Expertise doubles the proficiency bonus for `expertise_count` of them | `skill_*`, `expertise_count`, `species.*.skill_*`, `feats.*.extra_skills` |
| Speed | species speed in feet / `feet_per_square` (30 ft = 6 squares) | `species.*.speed` |
| Hit Point Dice | one of the class's hit die per level ("At level 1, your character has 1 Hit Die"); spent on short rests | `hit_dice_per_level`, `hit_die` |
| Ranged option | a ranged weapon: Dexterity + proficiency to hit and Dexterity to damage; a cantrip: the class's spellcasting ability + proficiency to hit (spell attack), or a save DC of 8 + that modifier + proficiency (`Character.ranged_option()`) | `ranged`, `spellcasting`, `weapons.*.range`, `spells.json` |
| Second Wind | uses at level 1 (Fighter: 2), healing dice + Fighter level | `second_wind.uses`, `second_wind.heal`; later levels: `levels.classes.fighter.second_wind` |
| Level | 1; XP, levels 2-5 and their features: [Levels](#levels) | `levels` |

Speed: Goliath 35 ft (7 squares); the others (Dragonborn and Tiefling too) 30 ft.

Ids that a choice names come from the menu, settings and friends' hellos, so `Character.choice()`
keeps only known ones (and checks every hand-picked part: [Character creation by hand](#character-creation-by-hand)): an unknown class becomes `default_class`, an unknown species or
background the class's `suggested_species` / `suggested_background`. Each class's suggestion is
also what hot-seat companions get (`Character.party_choices()`: each companion is the next class).

At level 1 with the suggested origin, the shipped data gives:

| Hero | Str Dex Con Int Wis Cha | HP | AC | Attack | Skills (expertise) |
|---|---|---|---|---|---|
| Human Fighter (Soldier) | 17 14 14 8 10 12 | 12 | 17 (Chain Mail, Defense) | greatsword +5, 2d6+3; Second Wind ×2 (1d10 + 1) | 8: Athletics, Intimidation, Perception, Survival, Acrobatics, Insight, History, Animal Handling |
| Halfling Rogue (Criminal) | 12 17 14 14 10 8 | 10 | 14 (Leather) | shortsword +5, 1d6+3; shortbow +5, 1d6+3, 80/320 ft; Sneak Attack 1d6 | Sleight of Hand, Stealth, Perception, Acrobatics, Investigation, Insight (Stealth, Perception) |
| Dwarf Cleric (Acolyte) | 14 8 13 10 16 14 | 10 | 14 (Chain Shirt, Shield) | mace +4, 1d6+2; Sacred Flame, DC 13 Dex save, 1d8 radiant, 60 ft | Insight, Religion, Medicine, Persuasion |
| Elf Wizard (Sage) | 8 12 14 17 14 10 | 8 | 11 (none) | dagger +3, 1d4+1; Fire Bolt +5, 1d10 fire, 120 ft | Arcana, History, Investigation, Insight, Perception |

### Species (0.9.0: Gnome, Goliath, Orc; 0.10.0: Dragonborn, Tiefling)

Nine species from SRD 5.2.1 Character Origins: Dwarf, Elf, Halfling, Human, from 0.9.0 Gnome,
Goliath and Orc, and from 0.10.0 Dragonborn and Tiefling (`heroes.json species`; sizes in `sizes.species`). Every trait the SRD gives a
species is listed under its `traits` as `{id, name, played, _srd}`: `played: true` means the engine
plays it and `tests/test_species.gd` names its test (`TESTED`); `false` means it is shown on the
sheet and in the creator ("not played yet") and does nothing. The rules that act live in
`SpeciesTraits` (`scripts/core/species_traits.gd`, through `Hooks`):

| Species | Trait | Played | Data | How |
|---|---|---|---|---|
| Gnome (Small, 30 ft) | Gnomish Cunning | yes | `save_advantage_abilities: [int, wis, cha]` | a "d20" provider: Advantage on those saving throws |
| | Darkvision (60 ft), Gnomish Lineage | no | | no light and obscurement yet; the lineages' spells (Minor Illusion, Speak with Animals, Mending, Prestidigitation) are not in the curated list |
| Goliath (Medium, 35 ft) | Giant Ancestry | yes (3 of 6) | `giant_ancestry`: `uses: "proficiency"` (per Long Rest), `default`, `choices.<id>` | the hero carries `ancestry_used`; a hand-picked `ancestry` (the choice's, [below](#character-creation-by-hand)) or `default`. Used for the player when it applies: **Stone's Endurance** ("damaged": the Reaction, `dice` 1d12 + Con off the damage, for a blow of at least `min_share` of the HP maximum or one that would drop the hero), **Fire's Burn** ("attack_hit": `dice` 1d10 of `type` fire on any hit), **Hill's Tumble** ("attack_after": a melee hit that deals damage knocks a creature up to `max_size` Prone; never a ranged hit, which would hand the archers Disadvantage). Cloud's Jaunt, Frost's Chill and Storm's Thunder are listed, `played: false` |
| | Powerful Build | yes | `powerful_build` | Advantage on a grappled Goliath's Athletics or Acrobatics check (the escape is the only such check); carrying capacity is not played |
| | Large Form | no | | cut: a Large hero needs a 2x2 footprint on the grid |
| Orc (Medium, 30 ft) | Adrenaline Rush | yes | `adrenaline_rush` (`uses`, `temp_hp`: the Proficiency Bonus) | the Dash intent as a Bonus Action while a use is left (after a Rogue's Cunning Action, before the action; `with: "action"` asks for the action); Temporary Hit Points; `rush_used`, back on a Short or Long Rest |
| | Relentless Endurance | yes | `relentless_endurance.hp` (1) | "damaged": reduced to 0 HP, drop to 1 instead, once per Long Rest (`relentless_used`); Emberdeep has no instant death, so it always applies |
| | Darkvision (120 ft) | no | | |
| Dragonborn (Medium, 30 ft; 0.10.0) | Draconic Ancestry | yes (all 10) | `draconic_ancestry`: `default` (red), `choices.<id>` {name, played, `type`} | the choice's `ancestry` ([below](#character-creation-by-hand)); its `type` (acid, cold, fire, lightning or poison, as the SRD's Draconic Ancestors table) is the Breath Weapon's and the resistance's |
| | Breath Weapon | yes | `breath_weapon`: `uses: "proficiency"` (per Long Rest), `save` (dex), `dice` 1d10 and `upgrade` (character levels 5, 11, 17), `cone` 15, `line` 30 and `line_width` 5 (feet) | the cast intent with `spell: "breath_cone"` or `"breath_line"` and the aim as `point` (the spell bar and the cast mode aim it like Burning Hands). In a fight it is one attack of the Attack action (`GameState._spend_attack`: with Extra Attack the other is left); outside one it costs nothing and opens the fight. Every creature in the area, heroes too but never the breather, makes a Dexterity save against 8 + Con modifier + Proficiency Bonus (`SpeciesTraits.breath_dc()`), the damage rolled once, half on a success (`Spellcasting.saving_throw_vs()` with a SpellSpec built from this data). `breath_used`, back on a Long Rest; event `species_trait` `breath_weapon` with `cells` |
| | Damage Resistance | yes | the ancestry's `type` | `Character.defenses()` gives the hero `resistances` (`SpeciesTraits.resistances()`) |
| | Darkvision (60 ft), Draconic Flight | no | | no light yet; level 5 flight: nothing flies over the map yet |
| Tiefling (Medium, 30 ft; 0.10.0) | Fiendish Legacy | yes | `fiendish_legacy`: `default` (infernal), `choices.<id>` {name, played, `resistance`, `cantrip`, `level_3`, `level_5`} | the choice's `ancestry`: the legacy's resistance (`resistances`), its cantrip known to any class (`SpeciesTraits.cantrips_of()`, added by `Spellcasting.known()`: Abyssal Poison Spray, Chthonic Chill Touch, Infernal Fire Bolt; a Wizard's own picks step around it), and from levels 3 and 5 its spells when `data/srd/spells.json` has them (`legacy_spells()`: the Abyssal Ray of Sickness and Hold Person), each once a Long Rest without a slot (`legacy_used`) or with a class's slots. The spells use the class's spellcasting ability, or for a class that casts none the highest of Int, Wis and Cha (ties: Cha; the SRD has the player choose) |
| | Otherworldly Presence, Darkvision (60 ft), Legacy spells (Chthonic, Infernal) | no | | Thaumaturgy, False Life, Ray of Enfeeblement, Hellish Rebuke and Darkness are not in the curated list; Small size is not offered (Medium only) |

**Temporary Hit Points** (SRD 5.2.1 Rules Glossary; 0.9.0, for Adrenaline Rush): a hero's `temp_hp`,
absent at 0. Damage takes them first (the "damaged" provider gives back the HP they saved); they
don't stack (the higher amount stays); healing never restores them; a Long Rest ends them.

The bots' heroes (`Playtest.bot_choice()`) rotate over every species: hero *i* of the game with seed
*s* is the species at (*s* + *i*) in file order (a species' ancestry or legacy by the seed too; a
Dragonborn bot breathes when its cone or line catches two foes or more and no friend, or one foe
for more than its attack would do: `SpellBot.breath_intent()`), with its class's suggested build
(`scripts/playtest.sh --species=suggested` plays each class's own species instead, as 0.8.0 did).

Each world says how it sees each species in `folk` (one line per species id, [settings/README.md](settings/README.md));
the GM's STATE `party` carries the line for each hero's species.

### Looks

`data/rules/looks.json` (0.9.0; `Looks`, `scripts/core/looks.gd`): cosmetic only, never a rule or a
number (`tests/test_looks.gd` checks that two heroes who differ only in looks are the same hero to
the rules). A hero carries `looks: {skin, hair, hair_style, beard, mark, cloak, height}`, one id of each:

| Part | Choices | Notes |
|---|---|---|
| `skin` | 12 on one ramp (`tone_01` very fair to `tone_12` very deep, after the Monk Skin Tone Scale's range; 0.10.0: even CIELAB L* steps of 6.4 from 90 to 20, the deep tones kept warm: [DESIGN_NOTES "Looks review"](DESIGN_NOTES.md#looks-review-0100)), and `species_skin` per species (Goliath stone greys, Orc greens, ten Dragonborn scale colours, seven Tiefling reds, purples and blues) | any hero may take any tone; a species' own are offered first. Every two choices of a picker's list are 5 or more apart in CIEDE2000 (`tests/test_looks.gd`) |
| `hair` | 12: black, browns, auburn, red, blond, ash grey, white, and four dyes | the colour of hair and beard |
| `hair_style` | 6: shaved, cropped, long, braid, bun, topknot | a doll layer each (shaved: none) |
| `beard` | 4: none, stubble, short, long braided | |
| `mark` | none, freckles, a scar, woad lines, a tattoo of the world's sign | each with its colour |
| `cloak` | `player` (the player's own colour, the default) and 12 colours | the badge and the ring under the token always show the player's colour; no other cloak is within 15 (CIEDE2000) of a player colour |
| `height` | short, average, tall: `scale` of the doll | never the creature's size |

`default` gives the parts a hero has unless picked (beard none, mark none, the player's cloak,
average); skin, hair and hair style default to a pick from the hero's name and species
(`Looks.default_for()`: a hash, never `Dice`), so bots, hot-seat companions and heroes of older
saves and replays look the same on every machine; `species_default` (0.10.0) overrides parts of
that for a species (a Dragonborn: shaved, no beard). `species_scale` is how big each species' doll
stands (view only). Each entry is `{id, name, color?, scale?}`; ids lower case.

The checks: `Looks.problem()` is a friend's hello's: every part present, a known id of that part,
nothing else, or the host refuses the hello (`GameState.join_problem()`; a cheating client is
turned away, `scripts/net-scenarios.sh looks`). Local paths are forgiving: `Character.choice()`
keeps `looks` only when they pass, and `GameState.add_player()` clamps them (`Looks.clamped()`: a bad
part takes the hero's default). One plain line (`Looks.describe()`: "a tall goliath, slate skin, a red
braid, ...") goes to the GM's STATE `party[].looks` and the sheet.

### Character creation by hand

Roadmap M1. The title's "Your hero" card picks class, species and background and offers
**Customize...** (the hero creator, `game/scripts/ui/hero_creator.gd`) and **Quick build** (the
suggested build above). A hand-picked choice is the same dict with optional parts
(`Character.CUSTOM_KEYS`); each is checked against SRD 5.2.1 on its own by `Character.choice()`
and dropped when it breaks a rule, so that part (only) falls back to the suggested build. The
choice comes from the menu, `settings.cfg` (`[player] build`), the command line (`--build=JSON`)
and friends' hellos, so it is untrusted everywhere:

| Part | SRD 5.2.1 | Kept when | Absent: |
|---|---|---|---|
| `method` + `scores` | *Character Creation, Step 3: Generate Your Scores*: Standard Array (15, 14, 13, 12, 10, 8) or Point Cost (27 points; 8-15 cost 0, 1, 2, 3, 4, 5, 7, 9). Random generation is not offered | `"array"`: the six scores are a permutation of `standard_array`; `"pointbuy"`: each score is in `point_buy.costs` and they cost at most `point_buy.budget`. Whole numbers only (a JSON `15.0` is 15) | the class's *Standard Array by Class* assignment |
| `increase` | *Step 3: Adjust Ability Scores*: +2 and +1, or +1 to all three, of the background's abilities; never above 20 | `{ability: points}` matching a `background_increases` pattern on the background's own abilities, every score staying at or under `max_ability_score` | the best increase for the class (above), on the hero's own scores |
| `skills` | *Core [Class] Traits, Skill Proficiencies* ("Choose 2: ...", Rogue 4) | skills from the class's `skill_choices` that the background doesn't already give, each once, at most `skill_count` | picked from `skill_preference` |
| `species_skills` | *Character Origins*: Elf Keen Senses (Insight, Perception or Survival), Human Skillful (any skill) | from the species' `skill_choices`, not already picked, at most `skill_count` | likewise |
| `feat` | *Character Origins*, Human Versatile ("an Origin feat of your choice"); *Feats, Parts of a Feat*: a feat is taken once unless it is Repeatable | one of the species' `feat_choices` (Skilled, Alert, Savage Attacker: the Origin feats the engine plays; Magic Initiate waits for spells) and not the background's own feat unless `repeatable` | the species' `feat` (Skilled) |
| `feat_skills` | *Feats*, Skilled: three skills (or tools) of your choice | any skills not already picked, at most the feats' `extra_skills` | likewise |
| `ancestry` (0.9.0) | *Character Origins*, Goliath, Giant Ancestry: "choose one of the following benefits"; 0.10.0: Dragonborn, Draconic Ancestry ("choose the kind of dragon"), Tiefling, Fiendish Legacy ("choose a legacy") | a played choice of the species' `giant_ancestry`, `draconic_ancestry` or `fiendish_legacy` other than its `default` (`SpeciesTraits.clamp_choice()`). A friend's hello whose `ancestry` is not a played choice of its species is refused (`SpeciesTraits.choice_problem()`, as unknown looks are) | the species' `default` (Stone's Endurance, Red Dragon, Infernal) |
| `expertise` | *Rogue, Level 1: Expertise*: two of your skill proficiencies | skills the hero ends up with, at most `expertise_count` | picked from `skill_preference` |
| `equipment` | *Core [Class] Traits, Starting Equipment*: "Choose A or B" | an id in the class's `equipment_options` (`"a"` is the class's own `weapon`/`armor`/`shield`/`ranged`) | option A |

Hand-picked skills are handed out before the automatic ones, so an automatic pick steps around
a hand-picked one: background, then every hand-picked skill (class, species, Skilled), then what
each source still owes; a source whose own list the earlier picks have used up (an Elf Acolyte
Fighter who took Perception and Survival leaves Keen Senses nothing) takes another skill, by the
class's `skill_preference`, so the count is always whole. `choice(choice(x)) == choice(x)`, and a choice with none of these parts
is exactly `{class, species, background}`: replays, saves and hellos from before build the same
heroes, with the same state hashes. A hero built from a hand-picked choice keeps it as
`hero["choice"]` (only then), which `Character.kit()` (weapon, armor, ranged option) and the feats
(Alert, Savage Attacker) read in play, and which a new delve after a wipe rebuilds from
(`GameState.party_for_restart()`). `Character.point_cost()`, `increase_options()`,
`final_abilities()` and `base_scores()` are the creator's helpers.

Starting equipment: only the Fighter has a second kit that isn't gold, **B: Studded Leather Armor
(12 + Dex), Scimitar (1d6, Finesse), Longbow (1d8, 150/600 ft)** (`equipment_options.b`; the
Shortsword of the kit is left out, as two-weapon fighting isn't played). Every class's gold option
(Fighter C 155 GP, Rogue B 100 GP, Cleric B 110 GP, Wizard B 55 GP) is left out because gold buys
nothing yet, and so are the backgrounds' A/B kits (tools, packs, trinkets). A Fighter with B: AC
12 + Dex + 1 (Defense works in any armor), its melee attack with the better of Str and Dex, and
the Longbow as its ranged option (F).

Not hand-picked yet: hot-seat companions (they keep their class's suggestion); the Cleric's and
Wizard's cantrips (one each is played); tool proficiencies; the name of a Skilled pick that is a
tool.

Features played at level 1, and where (later levels: [Levels](#levels)): Sneak Attack (`classes.*.sneak_attack`; once per turn, with the
melee weapon or the shortbow, when the roll has Advantage, or another conscious hero is within 5 feet of the target and the
roll has no Disadvantage, `Resolve.sneak_attack()`), Second Wind (`second_wind`), the class's
ranged option (`ranged`: [Combat choices](#combat-choices)), Savage Attacker and Alert
(`feats.*`; damage and initiative), Halfling Luck (`species.*.lucky`; attack rolls, checks and
death saves, `Dice.d20(mode, lucky)`). Everything else in the SRD's class and origin descriptions
(saving-throw proficiencies, Weapon Mastery, Magic Initiate,
darkvision, resistances, tool proficiencies, equipment beyond
the weapons and armor) is left out until the engine has the rules it needs
([ROADMAP.md](ROADMAP.md)). Each class's `note` is the menu's one-line reminder of what plays
differently or is missing.

### Creature traits

0.8.0 track T3 (`scripts/core/traits.gd`, `Traits`). A separate section of `monsters.json`,
`traits`, keyed by the creature's key (every creature needs an entry; each stat line above stays
as it was), holds what the engine plays of each stat block, read from SRD 5.2.1 (Monsters A-Z and
Animals, as converted at rules.omnisgm.com; each entry's `_srd` names it):

| Key | Meaning |
|---|---|
| `type`, `size` | the creature type ("undead": Turn Undead) and size (`tiny` .. `gargantuan`: Shove, Push, the Wolf's and the Bugbear's riders) |
| `traits` | `[{id, ...}]`, the traits played (below) |
| `attacks` | its melee attacks: `{id, name, attack_bonus, damage, damage_type, plus?, rider?}`; the first must be the stat line's (the loader checks); `plus: [{dice` or `amount, type}]` is damage of another type, adjusted for its own type (a Ghoul's necrotic bite against necrotic resistance halves only that part: `Resolve.adjust_parts()`); `rider: {condition, save?: {ability, dc}, until?, owner? (self` or `target), escape_dc?, sizes?, not_types?, not_species?}` |
| `multiattack` | the attack ids of its Multiattack action |

| Creature | Trait (SRD 5.2.1) | In Emberdeep |
|---|---|---|
| Giant Rat, Wolf, Kobold Warrior, Hobgoblin Warrior | **Pack Tactics**: Advantage on an attack roll against a creature if an ally is within 5 ft of it and isn't Incapacitated | a `d20` provider; the reason "Pack Tactics" shows on the dice roller and in the odds |
| Goblin Warrior | Scimitar and Shortbow: **+1d4** of the attack's type if the roll had Advantage; **Nimble Escape**: Disengage or Hide as a Bonus Action | `advantage_damage` (an `attack_hit` provider); a Goblin with a bow and a hero within 5 ft Disengages, steps back to the nearest square with a shot and no hero within 5 ft, and shoots (`Traits.creature_turn()`); Hide is not played |
| Zombie | **Undead Fortitude**: reduced to 0 HP, a Con save DC 5 + the damage taken, unless the damage is Radiant or from a Critical Hit: 1 HP instead | a `damaged` provider; the save is a `save` event `with: "undead_fortitude"` |
| Wolf | Bite: a Medium or smaller target is knocked **Prone** | a rider; the hero stands up at the start of its turn for half its Speed |
| Giant Centipede | Bite: **Poisoned** until the start of the centipede's next turn (no save) | a rider, `until: turn_start, owner: self` |
| Ghoul | **Multiattack**: two Bites (1d6+2 piercing plus 1d6 necrotic); **Claw**, an action of its own: 1d4+2, a target that isn't Undead or an elf makes a DC 10 Con save or is **Paralyzed** until the end of its next turn | the Ghoul Claws when the hero can be paralysed and another creature stands next to it to exploit it (attacks on the Paralyzed have Advantage and crit within 5 ft), else bites twice **(ours: the choice)** |
| Ghast | Bite (1d8+3 plus 2d8 necrotic) or Claw (2d6+3, a non-Undead target: DC 10 Con or Paralyzed); **Stench**: a creature that starts its turn within 5 ft makes a DC 10 Con save or is Poisoned until the start of its next turn; on a success it is immune to that ghast's Stench for 24 hours | as the Ghoul (no Multiattack); Stench at the hero's turn start (`stench_safe` on the hero: for the rest of the delve) |
| Animated Armor | **Multiattack**: two Slams | |
| Bugbear Warrior | Grab: a Medium or smaller target is **Grappled** (escape DC 12) | one creature at a time; the grapple ends when the Bugbear falls, sleeps, is Incapacitated or more than 5 ft away (its 10-ft reach is 5 ft here, like every melee attack); walking while Grappled struggles free (below). Light Hammer and Abduct are not played |
| Grimlock, Giant Spider | Bone Cudgel +1d4 psychic; Bite +2d6 poison | `plus` (these extras were left out before 0.8.0) |
| Skeleton | Vulnerability to Bludgeoning | the damage-type data (`defenses`, track T1) |

0.12.0 track T5 adds the biomes' creatures' traits (trait ids `swarm`, `rust_metal`, `life_drain`,
`blood_frenzy`, `blurred_form`, `death_burst`, `breath`; tests in `tests/test_creatures.gd`). A
stat block's trait the engine doesn't play is listed in its `unplayed` ([{id, name, why}]):

| Creature | Trait (SRD 5.2.1) | In Emberdeep |
|---|---|---|
| Swarms of Bats, Rats, Insects | **Swarm**: can share another creature's space; can't regain HP or gain Temporary HP. Bites 2d4 (Insects 2d4+1), **1d4 (1d4+1) if Bloodied** | `swarm`: once at half its HP or less (Bloodied) its damage becomes `bloodied_damage` (a `damaged` provider; the trait floats); healing on it is 0. Sharing a space is unplayed (one creature to a square). Resistant to B/P/S; immune to Grappled, Prone, Restrained and the rest (`defenses`) |
| Rust Monster | **Multiattack**: one Bite and **Antennae** twice: a nonmagical metal armour or weapon of a creature within 5 ft, DC 11 Dex save or a cumulative -1 to the AC it offers (destroyed at AC 10) or to its attack rolls (destroyed at -5); **Reflexive Antennae** (a Reaction when an attack roll hits it) | `rust_metal`: after its Bite, Antennae twice at the hero it bit (else another beside it with metal); worn armour first, then the weapon in hand (`metal_armor`, `nonmetal_weapons` in its data; magic gear is spared). The penalty is the stack's `worn` (one of a stack of mundane weapons is split off), read by Inventory's numbers so it follows the gear through equip and unequip; destroyed gear leaves the inventory (a destroyed weapon leaves the class kit's as the engine's fallback **(ours)**). Reflexive Antennae on the hero whose attack hit it, if within 5 ft. Events: `rider_save` (`with` "antennae", `item`) and `equipped` (`worn`, `destroyed`). Iron Scent and Destroy Metal are unplayed |
| Specter | **Life Drain**: 2d6 necrotic, the target's HP maximum decreases by the damage taken | `life_drain`: the hero's `max_hp` drops by the damage (never below 1 **(ours)**), kept in `drained`, given back by a long rest (the `long_rest` hook). Incorporeal Movement and Sunlight Sensitivity unplayed |
| Sahuagin Warrior | **Blood Frenzy**: Advantage on attack rolls against a creature that doesn't have all its HP; Multiattack two Claws | a `d20` provider; the swimming traits are unplayed (no water) |
| Steam Mephit | **Blurred Form**: attack rolls against it have Disadvantage unless it is Incapacitated | a `d20` provider on the heroes' attacks |
| Ice and Steam Mephits | **Death Burst**: it explodes as it dies, a save (Ice: Con, Steam: Dex) DC 10 in a 5-ft Emanation, 2d4 cold / fire, half on a success; **Frost / Steam Breath** (Recharge 6): DC 10 Con in a 15-ft Cone, 3d4 cold / 2d4 fire, half on a success | `death_burst` (a `damaged` provider as it drops to 0) and `breath`: when charged and a hero stands in the cone (`Rules.area("cone")` toward its target) it breathes instead of clawing; spent (`breath_spent`) until a d6 at the start of its turn rolls 6, back after the fight. Each hero in the area makes a `rider_save` (with `with` and `damage`), each creature a `save`; one damage roll for all. The Steam Breath's Speed cut and the Ice Mephit's Fog Cloud are unplayed |
| Giant Crab | Claw: a Medium or smaller target is **Grappled** (escape DC 11) | a rider, like the Bugbear's Grab; its second claw's grapple unplayed (one hero at a time) |
| Violet Fungus | **Multiattack**: two Rotting Touches (1d8 necrotic), reach 10 ft; Speed 5 ft | two attacks a turn; it moves one square; its reach is 5 ft like every melee attack here |

Each trait that takes effect emits `trait` (its name floats the first time this delve) and goes
into `GameState.traits_seen` (creature key → trait ids: what the party has seen it do; the examine
panel and the GM read it). Cut, with reasons (DESIGN_NOTES 8.4): the Stirge's attach, the Shadow's
Strength drain, the Gelatinous Cube's Engulf, the Darkmantle's darkness, the Gray Ooze's
corrosion, Sunlight Sensitivity, the Giant Spider's Web, the Hobgoblin's Longbow (0.12.0's
Antennae machinery, `Traits.wear_gear()`, could carry the Gray Ooze's corrosion later).

## Combat choices

Roadmap G7. Each rule is SRD 5.2.1; the section is named in the data's `_srd` / `_note` and in
the code comments. What Emberdeep decides itself is marked **(ours)**.

| Rule | SRD 5.2.1 | In Emberdeep |
|---|---|---|
| Ranged attacks | *Playing the Game, Ranged Attacks*: a range of normal/long; beyond normal range the attack roll has Disadvantage, beyond long range it can't be made; a ranged attack roll has Disadvantage while an enemy who can see you is within 5 feet | `GameState.ranged_check()`. Range counts squares, a diagonal as one, 5 feet each (`Rules.squares_between()`) **(ours: movement stays four-way)**. "Within 5 feet" is any of the 8 squares around you, and only an awake creature counts as one who can see you |
| Seeing the target | *Spells, Targets*: a clear path, no Total Cover; Sacred Flame: a creature you can see | `GameState.can_see()`: a clear line of sight (`DungeonGenerator.has_line_of_sight()`), and the same room or within `sight_tiles` grid steps, as the rules' awareness and the light on screen use **(ours)**. So the dark caps a long range: a shortbow's 320 feet reaches only what the party sees |
| Cover | *Rules Glossary, Cover*; *Playing the Game, Cover*: Half Cover +2 to AC and Dexterity saves (a creature, friend or foe, or an object over half the target), Three-Quarters Cover +5, Total Cover: can't be targeted; only the best degree counts; only from an effect on the far side | 0.8.0: `Rules.cover()` reads it off the grid with the usual corner test **(ours; the SRD gives no grid method)**: from the attacker's best corner, lines to the four corners of the target's square; 1-2 blocked by walls, or any by a creature: Half; 3-4 by walls with the target still in sight: Three-Quarters; no line of sight: Total. `Cover` (`scripts/core/cover.gd`, a `d20` provider) adds it to the AC against ranged weapon and spell attacks, and to Dexterity saves against an effect with a point of origin (`origin` in `Resolve.save_test`). Melee gets none (an adjacent square; only a wall's corner could be in the way). Sacred Flame ignores it, as the SRD says |
| Ranged weapons | *Equipment*: Shortbow 1d6, Ammunition (80/320), Two-Handed; *Attack Rolls*: a ranged weapon uses Dexterity | `heroes.json` `weapons.shortbow.range`; the Rogue's `ranged` (its starting equipment A has a Shortbow and 20 Arrows). Arrows are not counted **(ours)** |
| Cantrips | *Spells*: a cantrip uses no spell slot; spell attack = spellcasting modifier + Proficiency Bonus; spell save DC = 8 + spellcasting modifier + Proficiency Bonus | `spells.json`: Fire Bolt (Wizard, Intelligence: 120 ft, a ranged spell attack, 1d10 fire) and Sacred Flame (Cleric, Wisdom: 60 ft, a Dexterity save or 1d8 radiant, none on a success). A level-1 Wizard and Cleric know three cantrips; these are the ones played. A creature's save is d20 + the Save column of its stat block (`monsters.json` `defenses.<key>.saves`; 0.8.0 T1) |
| Opportunity attacks | *Rules Glossary, Opportunity Attacks*: a creature you can see leaving your reach provokes one; you take your Reaction to make one melee attack right before it leaves | both ways: an awake creature strikes a hero who steps out of its reach (`_opportunity_attacks_on_hero()`), a hero strikes a creature that walks out of theirs (`_opportunity_attacks_on_monster()`). Reach is the four squares next to you, where a melee attack lands here **(ours)**. Heroes always take the opportunity (there is no prompt in the middle of a creature's turn) **(ours)** |
| Reactions | *Playing the Game, Reactions*: one, back at the start of your turn | `has_reaction` on heroes and creatures, reset at the start of each one's turn and when a fight starts |
| Disengage | *Actions, Disengage*: your movement doesn't provoke Opportunity Attacks for the rest of the turn | intent `disengage` (X): takes the action, sets `disengaged` until the turn ends; only in a fight. Any class can; from level 2 a Rogue's Cunning Action makes it a Bonus Action ([Levels](#levels)) |
| Bonus actions | *Playing the Game, Bonus Actions*: one per turn, only when a feature says so | `has_bonus_action`, reset each turn: Second Wind and potions use it. Outside a fight both are free, as potions were |
| Potion of Healing | *Equipment*: "As a Bonus Action, you can drink it or administer it to another creature within 5 feet" | it was the action until 0.4.0; now drink and attack in one turn |
| Second Wind | *Fighter, level 1*: a Bonus Action to regain 1d10 + Fighter level HP; 2 uses at level 1; one comes back on a Short Rest, all on a Long Rest | intent `second_wind` (C): `second_wind` uses on the hero; a short rest gives one back (and a spent use is reason enough to rest); with no long rests yet, a new delve gives them all back |
| Sneak Attack | *Rogue*: once per turn, Finesse or Ranged weapon, Advantage or an ally within 5 feet of the target and no Disadvantage | `sneak_used`, reset at the start of every turn (anyone's: an opportunity attack on a creature's turn can sneak too); the dice grow with level (`levels.classes.rogue.sneak_attack`) |
| Creatures' ranged attacks | the stat blocks: Goblin Warrior and Skeleton Shortbow, Bandit Light Crossbow, Kobold Warrior's thrown Dagger, Ogre's Javelin | `monsters.json` `ranged`; a creature shoots the nearest hero it can see within its *normal* range when no hero is within 5 feet of it, so it never shoots at Disadvantage **(ours)**; otherwise it closes in, and shoots after moving if it couldn't reach. The Hobgoblin's Longbow (1d8+1 plus 3d4 poison) isn't played: one damage expression can't hold two kinds of dice. `balance.json` `combat.monsters_shoot: false` keeps every creature to its melee attack |

A hero's turn now also ends by itself only when no bonus action is worth taking
(`GameState.bonus_action_useful()`: hurt with a potion or Second Wind left, or a potion and a
dying ally next to them), so a hurt hero can still drink after striking.

## Saving throws

0.8.0 T1. SRD 5.2.1 (Playing the Game, *Saving Throws*: "You add your Proficiency Bonus to your
saving throw if you have proficiency in that kind of save"; each class's *Core Traits* table).

| Who | The save's modifier | Data |
|---|---|---|
| A hero | the ability modifier, plus the Proficiency Bonus for its class's two: Fighter Strength and Constitution, Rogue Dexterity and Intelligence, Cleric Wisdom and Charisma, Wizard Intelligence and Wisdom | `heroes.json` `classes.<id>.save_proficiencies` (cited in `_save_proficiencies_srd`); `Character.defenses()` copies them onto the hero (`save_proficiencies`); `Resolve.save_modifier()` / `save_proficiency()` |
| A creature | the Save column of its stat block (the Zombie's Wisdom save is +0 though its Wisdom is 6; the Cultist's +2; the Giant Rat's Dexterity +5) | `monsters.json` `defenses.<key>.saves` (all six); read by kind through `Resolve.defense()`, so the dungeon's creatures carry no copy |
| Species | Advantage on saves to avoid or end a condition: the Dwarf's Dwarven Resilience (Poisoned), the Halfling's Brave (Frightened) | `heroes.json` `species.<id>.save_advantage`; the save passes the condition as `against` (`Resolve.save_test`) |

Traps (`spring_trap`), Sacred Flame, Divine Spark and the saves that end conditions all go through
`Resolve.saving_throw()`, so they all add the proficiency; the dice roller shows the sum. A
creature with a condition that fails a save automatically (Paralyzed, Unconscious: Strength and
Dexterity) rolls nothing: the event has `auto_fail` and `natural` 0.

## Damage types

0.8.0 T1. SRD 5.2.1 (Rules Glossary, *Damage Types*, *Resistance*, *Vulnerability*, *Immunity*;
Playing the Game, *Damage and Healing*: adjustments first, then Resistance, then Vulnerability;
each applies once to one instance of damage). `GameData.DAMAGE_TYPES` lists the thirteen; the
loader refuses any other.

| Where | Data |
|---|---|
| A hero's melee blow | its weapon's type, `heroes.json` `weapons.<id>.damage_type` (Equipment, Weapons table: Dagger, Shortsword, Shortbow, Longbow Piercing; Greatsword, Scimitar Slashing; Mace Bludgeoning), on the hero as `damage_type` |
| A hero's shot or cantrip | the weapon's, or the spell's (`spells.json`: Fire Bolt fire, Sacred Flame radiant) |
| A creature's attacks | `monsters.json` `defenses.<key>.damage_type` (melee) and `ranged_damage_type` (an attack that adds a second type keeps its first: the Ghoul's Bite is Piercing, its Necrotic folded in, as its `_srd` says) |
| Traps | `traps.json` `effect.damage_type` |
| Resistance, vulnerability, immunity | creatures: `defenses.<key>.resistances`, `vulnerabilities`, `immunities` (the Skeleton is vulnerable to bludgeoning and immune to poison; the Zombie, Ghoul, Ghast and Animated Armor ignore poison; the Shadow resists acid, cold, fire, lightning and thunder, takes double radiant and no necrotic; the Gray Ooze resists acid, cold and fire; the Gelatinous Cube ignores acid; the Ghast resists necrotic). Heroes: the species' `resistances` (Dwarven Resilience: poison) |

The maths is `Resolve.adjust_damage()`: immunity 0; resistance halves (round down), then
vulnerability doubles (7 fire on a creature with both: 3, then 6). The `attack`, `ranged_attack`,
`save` and `trap_triggered` events carry `damage_type` and, when it changed the damage, `adjust`
("resisted", "vulnerable", "immune"): the Presenter colours the number by type and floats the
word beside it ([EVENTS.md](EVENTS.md)).

## Conditions

0.8.0 T1. `data/rules/conditions.json`, played by `Conditions` (`scripts/core/conditions.gd`;
the API in [ARCHITECTURE.md](ARCHITECTURE.md#conditions)). The engine knows effect flags; each
condition is a list of them, so a new one (or a house rule) is a data edit. Every entry cites its
SRD 5.2.1 glossary entry in `_srd`.

| Condition | Effects (flags) | Emberdeep's notes **(ours)** |
|---|---|---|
| Blinded | its attacks Disadvantage, attacks against it Advantage (`attacks_by`, `attacks_against`); checks that need sight fail (`auto_fail_sight_checks`: the skills in `sight_checks`, Perception and Investigation, as searching here is looking); it sees nothing (`cant_see`): no Opportunity Attacks, no Uncanny Dodge, no hindrance to a ranged attack next to it | |
| Frightened | Disadvantage on attacks and checks while the source is in its line of sight (`while_source_seen`); can't move closer to the source (`cant_approach_source`: the hero's step is refused, a creature stops) | the source is the creature that frightened it; gone, it hinders nothing |
| Grappled | Speed 0 (`speed_zero`: Dash adds nothing); Disadvantage on attacks against anyone but the grappler (`except_against_source`); ends when the grappler is Incapacitated, farther than its reach, or gone (`ends_if_source_incapacitated`, `ends_beyond_squares` 1) | being dragged and escaping are a later track's (T3: the Bugbear's Grab) |
| Incapacitated | no actions, Bonus Actions or Reactions (`no_actions`, `no_bonus_actions`, `no_reactions`): the turn passes (the log says why), no Opportunity Attacks or Uncanny Dodge; Concentration breaks (`breaks_concentration`: watchers hear of it); Disadvantage on Initiative | a hero Incapacitated on its own turn loses the action and Bonus Action left |
| Invisible | attacks against it Disadvantage, its own Advantage, Advantage on Initiative; no one sees it (`unseen`): its moves provoke no Opportunity Attack | nothing in the game sees the invisible yet |
| Paralyzed | Incapacitated (`includes`), Speed 0, fails Strength and Dexterity saves (`auto_fail_saves`), attacks against it Advantage, a hit from within 5 ft is a Critical Hit (`crit_within_5ft`) | |
| Poisoned | Disadvantage on attack rolls and ability checks | |
| Prone | its attacks Disadvantage; attacks against it Advantage from within 5 ft, Disadvantage from farther (`against_within_5ft`, `against_beyond_5ft`); standing costs half its Speed, round down (`stand_up`) | a creature stands at the start of its turn in a fight (a hero's moves, a creature's steps), and on its first step outside one (free); a hero knocked down on its own turn stands on its next step if half its Speed and a square are left. Crawling is cut. With Speed 0 it can't stand |
| Restrained | Speed 0; attacks against it Advantage, its own Disadvantage; Disadvantage on Dexterity saves (`save_disadvantage`) | |
| Unconscious | Incapacitated and Prone (`includes`), Speed 0, fails Strength and Dexterity saves, attacks against it Advantage, critical within 5 ft; when it ends the creature stays Prone (`leaves`) | a hero who drops to 0 HP is Unconscious (source "dying") until it regains HP (Playing the Game, *Dropping to 0 Hit Points*); healing, a natural 20 and coming to after a fight end it, and the hero gets up on its turn |

"Within 5 ft" is any of the eight squares around (`Rules.squares_between() <= 1`). Several
conditions' Advantage and Disadvantage cancel as any others do (one d20). A creature's
`condition_immunities` (`monsters.json` `defenses`) refuse a condition (`condition_immune`).

**Durations** (the `duration` of `Conditions.apply()`): `turn_end` / `turn_start` (the end or start
of the owner's next turn: the Ghoul's Claw, the Giant Centipede's poison), `rounds` (counted at the
start of the owner's turns), `save_end` and any duration with a `save` (the creature repeats the
save at the end of each of its turns; a success ends it: `condition_save`), `concentration` (its
spell ends it), `permanent`. **(ours):** turn-based durations end when the fight ends (the game has
no clock outside a fight); a duration owned by a creature that falls ends (its next turn never
comes), except rounds, which go on counted on the bearer's own turns.

**Dying** (Playing the Game, *Damage at 0 Hit Points*): damage to a hero at 0 HP is one death save
failure, two from a Critical Hit, and ends stability (a `death_save` event with `damage`).
Instant death from massive damage is left out **(ours)**.

### The glossary (`data/rules/glossary.json`, 0.9.0 T3)

The tooltips' keywords besides the conditions (`scripts/ui/keywords.gd`): `terms` maps an id
to `{name, forms, short, rule, played?}`. `forms` are the spellings matched in tooltip text as
whole words, case as written (so "Action" and "your action" are keywords, a bare "action" in a
sentence is not), the longest form first; `short` is one line, `rule` the full rule in our own
words after the SRD 5.2.1 (CC-BY-4.0); `[[Name]]` in a rule names another keyword (tested to
resolve); `played: false` marks a term the SRD has and the game doesn't play yet (Charmed,
Deafened, Stunned, Exhaustion). A condition's name is a keyword with `conditions.json`'s `rule`;
an id may not be both. It is presentation text: not in `GameData.ALL_PATHS`, so editing it
changes no fingerprint, save or replay.

## Short rests

SRD 5.2.1 (Rules Glossary, *Short Rest*; Character Creation, *Hit Point Dice*): a short rest is an
hour of light activity; a creature needs at least 1 HP to start one; it may spend Hit Point Dice,
each rolled + its Constitution modifier (at least 1 HP per die), and rolling Initiative or taking
damage stops it. A level-1 hero has one Hit Point Die; a long rest would give them all back.

In Emberdeep (`GameState._intent_rest()`, intent `{type: "rest", actor}`, key Z): any standing
hero's owner calls it for the whole party, and every hero with at least 1 HP spends dice. Our
own choices, marked as such:

- **No rest** during a fight, while an ally is dying (tend to them first), or with any creature,
  asleep or not, within `rest.safe_tiles` grid steps of a standing hero (`GameState.rest_problem()`
  says why, in the log). The rest is instant, so nothing can interrupt it halfway.
- **Who spends:** a hero spends one die at a time while missing at least one die's average
  (die / 2 + 0.5 + Con, at least 1), so no die goes to a scratch. The SRD leaves this to the player.
- **No long rests yet:** spent dice come back only with a new delve. A long rest in the dungeon
  would refill everything, so it waits for a safe camp (M4).

## Levels

Roadmap M4, "XP and levels 1-5". The rules numbers are SRD 5.2.1 and live in `heroes.json`
`levels` (each `_srd` / `_note` names its section); how XP is earned is ours and lives in
`balance.json` `advancement`. Code: `Character` (levels section: `level_up()`, `max_hp_at()`,
`has_feature()`...) and `GameState` (levels section: `_award_xp()`, `_check_level_ups()` and the
feature intents). What Emberdeep decides itself is marked **(ours)**.

| Rule | SRD 5.2.1 | In Emberdeep |
|---|---|---|
| XP to level | *Character Creation, Level Advancement* (table Character Advancement): 0, 300, 900, 2,700, 6,500 for levels 1-5 | `levels.xp_thresholds`, `levels.max_level` 5 (levels 6+ wait: no class features for them, no creatures above CR 2) |
| Earning XP | *Monsters, Challenge Rating*: "XP is awarded for defeating the monster in combat or otherwise neutralizing it", by its CR | when a creature falls, its XP (`encounters.xp_by_cr`) × `advancement.xp_multiplier` is shared evenly by every hero who isn't dead (the dying and the stable too), whoever struck it; a remainder goes one point each to the first heroes in party order **(ours)**. A creature that loses track of the party gives none. `xp_multiplier` is 12 **(ours)**: a delve is an evening, not a campaign, and at the SRD's own rate a party barely reaches level 2 in 20 rooms (DESIGN_NOTES.md, Levels) |
| When | | right after the fight ends (`combat_end`, then `level_up`), or at once when a creature falls outside a fight; one level at a time, each with its event; never for the dead or once the party has fallen **(ours)** |
| Hit Points | *Gaining a Level*: one more Hit Die; roll it + Con (at least 1) or take the fixed value (*Fixed Hit Points by Class*: Fighter 6, Cleric and Rogue 5, Wizard 4, + Con) | always the fixed value, so a level-up rolls nothing **(ours)**: `levels.classes.*.hp_per_level`; Dwarven Toughness adds its 1 again. Current HP grow by the same amount (the SRD speaks only of the maximum) except at 0 HP **(ours)**. A Constitution increase counts for every level (`max_hp_at()`) |
| Hit Point Dice | one per level | `hit_dice` + 1 (spent dice stay spent until a new delve) |
| Proficiency Bonus | +2 at levels 1-4, +3 at 5 | `Rules.proficiency_bonus()`: attack rolls, spell attacks and save DCs, skills, Alert |
| Ability Score Improvement | *Feats*: the General feat at level 4 (each class's feature): +2 to one score or +1 to two, none above 20 | `levels.asi`; applied for the player **(ours)**: the pattern that raises the most modifiers, weighted by the class's `ability_priority` (as a background's increase is picked). The shipped heroes each take +2 on their primary ability (Str 19, Dex 19, Wis 18, Int 19); +1/+1 wins where two odd scores would each gain a modifier. AC, attack and damage follow, worked out with the hero's own starting kit (`Character.kit()`: a Fighter with kit B keeps its Scimitar and Studded Leather) by the functions `build()` uses (`armor_class_for()`, `attack_mod_for()`) |
| Cantrip Upgrade | *Spells*: Fire Bolt 2d10 and Sacred Flame 2d8 at level 5 (3 dice at 11, 4 at 17) | `spells.json` `upgrade`; `SpellSpec.damage_at(level)` |

The class features of levels 2-5 (`levels.features`; which class gains which at which level:
`levels.classes.*.features`; the per-level columns of each class's features table:
`second_wind`, `action_surge`, `sneak_attack`, `channel_divinity`):

| Class, level | Feature (SRD 5.2.1) | In Emberdeep |
|---|---|---|
| Fighter 2 | **Action Surge**: on your turn, one additional action (not the Magic action); one use, back on a Short or Long Rest | intent `action_surge` (V): once the action is spent, it comes back; `action_surge` uses on the hero, back on a short rest. The turn doesn't end by itself while a surge could still hit something |
| Fighter 3 | Champion: **Improved Critical** (weapon attacks crit on 19-20), **Remarkable Athlete** (Advantage on Initiative; Athletics too) | `Character.crit_on()` → `Rules.attack_roll(..., crit_on)`; Initiative rolls two d20s. Athletics checks and the move after a crit are not played |
| Fighter 4 | Second Wind 3 uses | `levels.classes.fighter.second_wind` [2, 2, 2, 3, 3]; the new use comes ready |
| Fighter 5 | **Extra Attack**: attack twice instead of once whenever you take the Attack action; you may move between the attacks | `attacks_left` on the hero's turn: the first blow or shot takes the action and leaves one more; a cantrip (the Magic action) ends it |
| Rogue 2 | **Cunning Action**: Dash, Disengage or Hide as a Bonus Action | Disengage (X) and Dash (V) use the bonus action while there is one (`with: "action"` asks for the action). Hide is not played (no stealth against creatures yet) |
| Rogue 3 | **Steady Aim**: a Bonus Action for Advantage on your next attack roll this turn, only if you haven't moved; Speed 0 after. Sneak Attack dice 2d6 | intent `steady_aim` (C): `steady_aim` until the next attack roll (melee or shot); Advantage and Disadvantage cancel; Advantage alone allows Sneak Attack (the SRD's "if you have Advantage on the roll"). The Thief's Fast Hands and Second-Story Work are not played |
| Rogue 5 | Sneak Attack 3d6; **Uncanny Dodge**: your Reaction halves an attack's damage from an attacker you can see (round down) | taken for the player whenever the Reaction is free, as heroes' opportunity attacks are **(ours)**. Cunning Strike is not played (it needs conditions) |
| Cleric 2 | **Channel Divinity** (two uses, one back on a Short Rest): **Divine Spark**, a Magic action at a creature within 30 feet you can see: 1d8 + Wis HP back, or a Con save for that much Radiant damage, half on a success; **Turn Undead** | intent `divine_spark` (C: the most hurt ally in reach, the dying first; any `target` by intent): in a fight it takes the action, outside it's free; a dying hero gets up. Turn Undead: [Class features of 0.8.0](#class-features-of-080) |
| Cleric 3-5 | Life Domain (Disciple of Life, Life Domain Spells, Preserve Life), Sear Undead | [Class features of 0.8.0](#class-features-of-080); the domain spells wait for spells (track T2) |
| Wizard 2 | **Scholar**: Expertise in one of Arcana, History, Investigation, Medicine, Nature or Religion you're proficient in | the first of them by the class's `skill_preference` (Arcana for the shipped Wizard) |
| Wizard 3 | Evoker: **Potent Cantrip**: a cantrip that misses, or whose target saves, still deals half its damage | `ranged_attack` `potent: true`, half of a fresh damage roll (round down). Evocation Savant is not played (no spellbook) |
| Wizard 5 | Memorize Spell | not played: prepared spells change after a long rest ([Spells](#spells)) |
| everyone 4 | Ability Score Improvement | above |

Features marked `"played": false` are listed (the level-up log names only the played ones; its
event's `later` has the rest) so the data reads like the SRD's features table. Spell slots and
levelled spells are [Spells](#spells); Tactical Mind, Tactical Shift and Cunning Strike wait for
conditions (0.8.0 T3).

The suggested heroes at level 5 (from the level-1 table under [Character creation](#character-creation)):

| Hero | HP | AC | Attack | Level 2-5 |
|---|---|---|---|---|
| Human Fighter | 44 | 17 | greatsword +7, 2d6+4, twice per Attack action, crits on 19-20 | Action Surge, Improved Critical, Remarkable Athlete, Str 19, Second Wind ×3, Extra Attack |
| Halfling Rogue | 38 | 15 | shortsword +7, 1d6+4; shortbow +7, 1d6+4; Sneak Attack 3d6 | Cunning Action, Steady Aim, Dex 19, Uncanny Dodge |
| Dwarf Cleric | 38 | 14 | mace +5, 1d6+2; Sacred Flame DC 15, 2d8 | Divine Spark ×2, Wis 18 |
| Elf Wizard | 32 | 11 | dagger +4, 1d4+1; Fire Bolt +7, 2d10 | Scholar (Arcana), Potent Cantrip, Int 19 |

**A new delve starts at level 1** (a roguelite run, **ours**): `party_for_restart()` carries each
hero's class, species and background, never XP. Encounters already follow the party
(`party_levels()` sums each hero's XP budget per character), so a levelled party meets bigger
groups.

## Class features of 0.8.0

0.8.0 track T3 (`Traits`, `Character`); numbers in `heroes.json` (`weapon_mastery`,
`fighting_styles`, `divine_orders`, `sizes`, `extra_weapons` and `levels.features`). What
Emberdeep decides itself is marked **(ours)**.

| Feature | SRD 5.2.1 | In Emberdeep |
|---|---|---|
| **Weapon Mastery** (Fighter 1: three kinds of weapons, four from level 4; Rogue 1: two) | *Equipment, Mastery Properties*: Cleave, Graze, Nick, Push, Sap, Slow, Topple, Vex | a hero masters its own weapons, melee first, then its kit's ranged weapon (`Character.mastery_of()`): the Fighter's greatsword Grazes (a miss deals the Strength modifier), kit B's scimitar has Nick and its longbow Slows; the Rogue's shortsword and shortbow Vex (a hit that deals damage gives Advantage on the next attack on that creature before the end of its next turn). Sap (Disadvantage on its next attack before your next turn), Push (10 ft straight away, Large or smaller), Topple (Con save DC 8 + the attack's ability modifier + PB or Prone) and Cleave (a second creature within 5 ft of the first and in reach: an attack roll, the weapon's dice without the modifier, once a turn) are played with the dev mode's weapon op (`extra_weapons`). Each emits `mastery`. **Nick is not played** (no two-weapon fighting yet). The masteries are taken for the player whenever they apply **(ours, as opportunity attacks are)**; weapons aren't swapped on a long rest |
| **Fighting Style** (Fighter 1) | *Feats, Fighting Style feats*; Defense is recommended | the hero creator's Gear card (choice `style`): Defense (+1 AC in armor, the default: a suggested Fighter is as before), Archery (+2 to ranged weapon attack rolls, a `d20` bonus named in the sum), Great Weapon Fighting (each damage die of a Two-Handed or Versatile melee weapon, no shield, counts at least 3: `Rules.damage(..., min_die)`). Two-Weapon Fighting is cut (no two-weapon fighting) |
| **Divine Order** (Cleric 1) | Protector (Martial weapons, Heavy armor training) or Thaumaturge (one more cantrip; Int (Arcana or Religion) checks add the Wis modifier, at least +1) | choice `order`; the default is Thaumaturge **(ours)**: its check bonus is a `d20` bonus; its cantrip is `extra_cantrips` for spells (track T2). A Protector wears Chain Mail (AC 16 + shield 18) in place of the kit's Chain Shirt **(ours: no gold to buy it yet)** |
| **Turn Undead** (Cleric 2, Channel Divinity) | a Magic action: each Undead of your choice within 30 ft makes a Wis save against your spell save DC; on a failure Frightened and Incapacitated for 1 minute, moving as far from you as it can; it ends if it takes damage, or if you are Incapacitated or die | intent `turn_undead` (V for a Cleric from level 2): every Undead in sight within 30 ft **(ours: all of them)**; 10 rounds; on its turns a turned creature flees (opportunity attacks may strike it), then can't act; any damage ends it |
| **Sear Undead** (Cleric 5) | roll Wis-modifier d8s (at least one); each Undead that fails takes that much Radiant; it doesn't end the effect | one roll for all who fail, dealt before the turning starts |
| **Disciple of Life** (Life Domain 3) | a spell cast with a slot that heals: 2 + the slot's level more | a `healing` provider reading `slot_level` (spells pass it: track T2) |
| **Preserve Life** (Life Domain 3, Channel Divinity) | a Magic action: 5 × Cleric level HP divided among Bloodied creatures within 30 ft (you too), none above half its HP maximum | intent `preserve_life` (T; on a pad V when no Undead are near): the heroes in range at half HP or less, the most hurt (the dying) first **(ours: the division)** |
| Evoker (Wizard 3) | Evocation Savant (spellbook), Potent Cantrip | Potent Cantrip as before; Evocation Savant waits for the spellbook (track T2) |

**Actions for everyone** (SRD 5.2.1 *Rules Glossary*):

| Action | SRD 5.2.1 | In Emberdeep |
|---|---|---|
| **Help** | Assist an attack roll (a foe within 5 ft: the next attack roll by an ally against it has Advantage, until the start of your next turn) or an ability check (an ally's next check with one of your skill proficiencies has Advantage, until the start of your next turn) | intent `help` (Y, pad LB in a fight): the foe within 5 ft that the most allies stand by (`Traits.help_target()`), or `target` a creature or an ally; for a check, any skill the helper is proficient in **(ours: the skill is chosen when it is used)**. The action in a fight |
| **Shove** | an Unarmed Strike option, instead of one attack of the Attack action: a creature in reach no more than one size larger makes a Str or Dex save (its choice) against 8 + Str modifier + PB, or is pushed 5 ft or knocked Prone | intent `shove` (G, pad Start in a fight; `how: "push"` or `"prone"`, the default): the creature takes its better save **(ours)**. Heroes don't Grapple (cut, DESIGN_NOTES 8.4) |
| **Escaping a grapple** | the action: a Str (Athletics) or Dex (Acrobatics) check against the escape DC | walking while Grappled tries it (intent `escape`), with the better of the two; once free the hero's movement is back |
| **Surprise** | a creature caught unawares by the start of combat has Disadvantage on its Initiative | a sleeping creature that first notices the party walking in, out of a fight, was caught asleep (the 0.8.0 plan); so is one struck before it noticed them, with every sleeper in its room. One woken by noise (a forced door, the stairs) heard them coming and is not (`surprised` event; `Traits.caught_asleep()`) |

## Spells

0.8.0 T2. `data/srd/spells.json`, loaded and checked against a schema by `GameData._load_spells()`
(`SpellSpec`, `CasterSpec`); played by `scripts/core/spellcasting.gd` (`Spellcasting`). Every
spell's `_srd` names its SRD 5.2.1 section and says what is played and what is left out; the
numbers were read from the SRD 5.2.1 conversion at rules.omnisgm.com (its source repository,
`07_Spells.md` and the Cleric and Wizard class files) on 2026-12-25. None of the curated list
([DESIGN_NOTES.md](DESIGN_NOTES.md) §8.4) was cut.

| Level | Cleric | Wizard |
|---|---|---|
| Cantrip | Sacred Flame, Guidance, Spare the Dying, Light | Fire Bolt, Ray of Frost, Shocking Grasp, Light |
| 1 | Bless, Cure Wounds, Guiding Bolt, Healing Word, Shield of Faith, Inflict Wounds | Magic Missile, Shield, Sleep, Burning Hands, Thunderwave, Mage Armor, Ray of Sickness |
| 2 | Aid, Hold Person, Lesser Restoration, Prayer of Healing, Spiritual Weapon | Misty Step, Scorching Ray, Hold Person, Web, Shatter |
| 3 | Spirit Guardians, Mass Healing Word, Revivify | Fireball, Lightning Bolt |

**Keys** (one object per spell id): `level` (0 = cantrip), `classes`, `school`, `casting`
(`action`, `bonus`, `reaction`, or `minutes`: out of a fight only), `range` in feet (0 = self;
`touch: true` spells have 5), `target` (`foe`, `ally`, `self`, `point`, `self_area`, `dying`,
`dead`, `space`), `count` and `count_per_level` (creatures, darts or rays; more per slot level
above the spell's), `area` (`shape` sphere, cube, cone, line or emanation; `size` in feet;
`width` for a line: read by `Rules.spell_area()`, the one function the preview and the rules
share), `kind` (`attack` with `attack` ranged or melee; `save` with `save` and `half`; `auto`;
`heal`; `effect`), `damage`, `damage_type`, `damage_mod`, `heal`, `heal_mod`, `upcast`
(`damage` / `heal` dice added per slot level above), `upgrade` (a cantrip's dice at levels 5, 11
and 17) and `upgrade_range`, `concentration`, `duration` in rounds (1 minute = 10, 10 minutes =
100, 1 hour = 600, 8 hours = 4800), `effect` (`kind` one of `SpellSpec.EFFECTS`, with its own
numbers), `creature_type`, `disadvantage_types`, `foes_only`, `unarmored`. The loader refuses an
unknown key, kind, target, shape or effect, a damage roll that isn't dice, and a pick list that
names a spell off the class's list.

**Casters** (`casters.cleric`, `casters.wizard`; kept in `spells.json`, not `heroes.json`, so
the class rows stay T1's and T3's): per level 1-5 the Cleric and Wizard Features tables'
`cantrips` (3, 3, 3, 4, 4), `prepared` (4, 5, 6, 7, 9) and `slots` ([2], [3], [4, 2], [4, 3],
[4, 3, 2]); `cantrip_picks` and `spell_picks`, the order Emberdeep chooses for a hero whose
player doesn't (the SRD's recommendations first). The Wizard adds `spellbook` (6 level-1 spells)
and `spellbook_per_level` (2 at each Wizard level after 1, of a level it has slots for), and
`arcane_recovery` (`share` 0.5: slots whose levels add up to half the Wizard level, rounded up,
`max_slot_level` 5; none of level 6+).

| Rule | SRD 5.2.1 | In Emberdeep |
|---|---|---|
| Spell slots | *Spells, Spell Slots*; the class tables | `hero.slots` (left per level); a slot is spent when the spell is cast, at least the spell's level; all back on a long rest |
| Prepared spells | *Cleric / Wizard, Spellcasting*: change the list after a Long Rest | `hero.spells`; the creator's Spells card, the `prepare` intent (before the delve's first fight, or after a long rest), a level-up adds the new picks |
| Casting | *Casting Spells*: casting time, range, a target you can see, one levelled spell a turn with a slot | intent `cast` {`spell`, `level`, `target` / `targets` / `point`}: `Spellcasting.plan()` checks the action, range (squares, a diagonal as one), line of sight and `GameState.can_see()`, the slot; one slot per turn (*One Spell with a Spell Slot per Turn*; `slot_turn`) |
| Upcasting | each spell's *Using a Higher-Level Spell Slot* | `upcast` dice per level above; `count_per_level` (Magic Missile darts, Scorching Ray rays, Hold Person and Aid targets) |
| Concentration | *Rules Glossary, Concentration*: one spell at a time; damage forces a Con save, DC 10 or half the damage (round down), whichever is higher, up to DC 30; ends at Incapacitated or death | `hero.concentration`; `Spellcasting.concentration_dc()`; the `damaged` hook rolls it (`concentration_save`); a new concentration spell ends the old one |
| Cantrip upgrade | the cantrip's *Cantrip Upgrade* | `upgrade` dice at character level 5 |
| Light | *Light*: bright light 20 ft, dim 20 ft more | an hour-long effect on the caster (`Spellcasting.light_feet()`): `MapView` widens that hero's torch by `glow` |
| Arcane Recovery | *Wizard 1*: once per Long Rest, on a Short Rest | the `short_rest` hook; `hero.arcane_recovery` is true while unused since the last long rest; the highest slots first, within the budget |
| Long Rest | *Rules Glossary, Long Rest*: 8 hours; all HP, all Hit Point Dice, all spell slots; interrupted by combat | intent `long_rest` (the sheet's Long rest button), once per dungeon level, the whole party in the landing room or the room with the stairs down, out of a fight, no creature within `rest_safe_tiles`. A d100 under `balance.long_rest.interrupt_chance` (0.2) brings wandering creatures from the level's group table and a fight begins **(ours)**; the rest is spent either way |
| Shield | a Reaction when hit | cast for the player when it turns a hit into a miss and a slot is free (`auto_shield`, on by default) **(ours: no prompt mid-turn)** |

Adapted: Prayer of Healing heals but gives no Short Rest benefit; Revivify needs no 300 GP
diamond (no gold yet) and works within 10 rounds of the death in a fight, or until the next
fight, rest or stairs if it was the fight's last; Spirit Guardians hurts a creature that ends
its turn in the emanation (the trigger for entering it is left out); Web restrains and is
torn free with a Strength (Athletics) check, without difficult terrain or obscurement.

## Doors and traps

`dungeon.json` `doors`:

| key | meaning |
|---|---|
| `kinds_by_depth` | `[{from_depth, locked, trapped, secret}]`, rising; the odds for a door on a room at that depth (the last band at or below it). The three add up to at most 1; the rest are plain doors. The first band starts at 0. |
| `lock_dc` / `force_dc` / `secret_dc` | 15 each: forcing a locked door with Strength (Athletics), finding a secret door with Wisdom (Perception) (SRD 5.2.1 Playing the Game: Medium DC 15). Picking takes `traps.json` `thieves_tools.pick_lock_dc`. |
| `noise_tiles` | forcing a door, or failing to pick or force one, wakes sleeping creatures this many steps away |
| `gm_max_per_room` | locks and traps the GM may add with `secure_door` in one room |
| `secret_item` | a room behind a secret door always holds an item |

`stairs`: `min_depth` (depth on the level), `chance`, `guarantee_after_rooms`. `levels`:
`depth_per_level` (a level's start depth is its index times this), `landing_kind` (the start
room's kind below the first level; every setting names it).

### The delve's goal (0.10.0)

`dungeon.json` `goal` (`scripts/core/run.gd`, read by `GameData.DungeonRules`):

| key | meaning |
|---|---|
| `run_lengths` | `{short: 2, standard: 3, long: 5}`: levels in a run; the last holds the lair and no stairs down |
| `default_length` | the length when none is chosen (`standard`) |
| `lair_kind` | the lair room's kind (`lair`; every setting names it) |
| `lair_min_depth`, `lair_chance`, `lair_guarantee_after_rooms` | where the lair goes on the last level, as the stairs' rule: at least this many doors from the level's start, by chance per room (RNG `lair:<room id>`), for certain once the level has this many rooms |
| `classic_lair` | `{creature, escort}` for the classic dungeon (a world's own is its file's `lair`) |
| `escort_difficulty`, `escort_share`, `escort_max` | the escort: the party's XP budget at this difficulty (SRD 5.2.1 Combat Encounter Difficulty, summed per living hero) times the share, less the dread creature's own XP, buys up to `escort_max` creatures of one kind (the lair's `escort` kinds within the depth's CR cap, else any kind of lower CR) |
| `haven_interrupt_chance` | a long rest taken with the whole standing party in a haven is broken at this chance instead of `balance.json` `long_rest.interrupt_chance` |

A monster with `lair: true` in `monsters.json` (CR 3 and 4 are allowed for these alone; checked
by `tests/test_main.gd`) never fills an ordinary room, a long rest's interruption or the GM's
`spawn_monster`: it is met only in its lair. A lair's `creature` must be such a monster, its
`escort` ordinary ones (`GameData._check_goal()`).

`data/srd/traps.json` `traps`: one entry per trap, each from the SRD 5.2.1 Gameplay Toolbox:
`severity`, `min_depth` (the shallowest room whose doors may carry it), `on_lock` (it sits in a
lock, so its door is locked too), `detect` `{skill: perception | investigation, dc}` (Perception:
the Search action and passive Perception; Investigation: the Study action, folded into the one
search, never passive), `disarm` `{skill, dc, fail_triggers}` (`dc` 0: no check once found),
`effect` `{save, dc, damage, extra_damage?, count?, damage_type, half_on_save}` and `by_level`
(the SRD's higher-level versions, picked by the party's highest level). A hero proficient with
Thieves' Tools may disarm any trap that needs a check with them instead (Dexterity, `disarm_dc`
15). Shipped: poisoned needle, poisoned darts, hidden pit, spiked pit, collapsing roof. Left out:
the Falling Net (it needs the Restrained condition), Fire-Casting Statue and Rolling Stone (area
traps, not door traps); the needle's Poisoned condition (no conditions in the engine yet). Trap
saving throws add the ability modifier only: heroes have no saving-throw proficiencies yet.

`thieves_tools`: `ability` (dex), `skill` (proficiency in it too gives Advantage: SRD 5.2.1 Tool
Proficiency; Sleight of Hand), `pick_lock_dc`, `disarm_dc` (15 each, the tool's Utilize DCs),
and who is proficient: `classes` (the Rogue) and `backgrounds` (the Criminal). Checked against
the class and background ids in `heroes.json`; a trap's skills against `skills.json`.

## The storyteller

`data/rules/storyteller.json` (`Storyteller`, `scripts/gm/storyteller.gd`; 0.8.0 T5):

- `inspiration`: Heroic Inspiration (SRD 5.2.1, Rules Glossary and Playing the Game, checked at
  rules.omnisgm.com). `auto_arm` (true: a hero who gains it has the reroll of the next failed d20
  ready at once), `rerolls` (the d20 Tests it rerolls: `attack`, `save`, `check`, `death_save`;
  `initiative` is allowed but off). `gm`: the GM's `inspire`: `per_room` (1; each level's rooms
  apart, a passage counts as one room), `per_delve` (8), `events` (only in reply to
  `player_action` and `check_result`), `refuse_when_asked` (word stems: refused when the
  player's own words contain one; "inspir"), `reason_chars` (80).
- `state_fields`: the hero keys where the GM's STATE finds `conditions`, `concentration`,
  `slots` and `slots_max` (the first key present wins).
- `events`: one entry per event type, keyed by the type exactly as `GameState` emits it:
  `line` (the line family a world writes in `event_lines`), `refine` (event fields that pick a
  more specific line and sound, most specific first), `who` (the fields that may hold the
  creature it is about), `chance` (0-1: the share told in the log), `unless` (`{field: [values]}`
  told never), `sound` (the base name), `note` (how it is told to the GM after a fight; "" for
  none). `fight_notes` caps the notes per fight (6). `named_sounds`: the concrete sound names
  made for 0.8.0 (schools, conditions, the curated spells' `launch_<spell>`, `<spell>_hit`,
  `<spell>_fail`), so the dev gallery and the sound tests know them.
- `classic_lines`: the classic dungeon's lines, the same keys as a world's `event_lines`
  ([settings/README.md](settings/README.md)).

- `gm_items` (0.11.0 T5; `GMItems`, docs/AI_GAME_MASTER.md "Items, gold and the peddler"): the
  limits on the GM's `give_item`: `rarities` (`mundane`, `common`), `max_value_cp` (5000: 50 gp),
  `max_count` (3), `single` (the categories given one at a time: weapon, armor, shield),
  `per_room` (1), `per_delve` (6), `events` (`player_action`, `check_result`), `refuse_when_asked`
  (refused when the player's own words contain one: "give me", "+3", "magic sword"...); and which
  pickups the GM hears of as `item_found`: `found_min_rarity` (common), `found_min_value_cp` (2500),
  `found_from` (the `from` values that count: loot, floor, pickup, search, hoard, lair, chest).
- `item_lines`: the offline storyteller's item lines per world id (`classic`: the classic
  dungeon): `treasure` (`{name}` the hero, `{item}`), `peddler` (`{peddler}`, `{name}`),
  `grant_refused` (`{name}`); checked like the event lines (family, placeholders, 300 characters).

The loader checks every entry (ids, chances in 0-1, placeholders in notes) and every line
(known family, one lowercase refinement such as `cast.fireball`, only `{name}` and the family's
refine fields as placeholders, at most 300 characters); a bad line is dropped and reported.

## Difficulty

`balance.json` `difficulty` (0.10.0; `scripts/core/difficulty.gd`). The host picks one of
`order` (`story`, `standard`, `grim`, `custom`) in the lobby; the game reads it once at the start
(`GameState.difficulty_choice` -> `GameState.difficulty`, `{id, values}`), saves it (format 14),
sends it in snapshots and records it in replays, all only when it isn't Standard.

Each **knob** scales or replaces one number of the rules, where the rules read it:

| knob | what it does | where | Standard | Story | Grim | slider |
|---|---|---|---|---|---|---|
| `encounter_share` | x every room's XP budget (fewer or weaker creatures per room), and the lair's escort budget (0.10.0 integration) | `GameState.encounter_budget()`, `Run.escort()` | 1 | 0.5 | 1.35 | 0.5-1.5 |
| `monster_chance` | share of new rooms with creatures (replaces `encounters.monster_chance`) | `roll_monster_group()` | 0.40 | 0.25 | 0.55 | 0.2-0.6 |
| `starting_potions` | potions of healing a new hero carries (replaces those in `starting_items`) | `add_player()` | 2 | 4 | 1 | 0-4 |
| `potions_found` | x the potions rooms hold: below 1 a found potion may be gone, above 1 a room may hold one more (on the room's own `rng_for("difficulty:potions:<room>")`, so the room's other draws never change) | `_populate_room()` | 1 | 3 | 0.5 | 0-3 |
| `mercy` | times a delve the GM may set a dropped hero back up with 1 HP (`hero_down` event, `mercy` action) | `GameState._gm_mercy()` | 0 | 5 | 0 | 0-5 |
| `xp_share` | x the XP a fallen (or talked-round) creature gives | `_award_xp()` | 1 | 1.5 | 1 | 0.5-2 |
| `long_rest_interrupt` | chance a long rest is broken (replaces `long_rest.interrupt_chance`) | `Spellcasting.long_rest()` (`Run.rest_interrupt_chance()`: in a haven the lower of this and the haven's) | 0.20 | 0.05 | 0.30 | 0-0.5 |

A knob entry is `{label, min, max, step, standard, format}`: `label` and `format` (`times`,
`percent`, `count`) are for the lobby's slider and the end screen; `standard` documents the rules'
value (the loader takes it from the rules themselves, so Standard can never drift). A preset is
`{label, blurb, values}`, listing only the knobs it changes; `standard`'s `values` must be empty and
`custom`'s start from Standard. Data may tune labels, ranges and the presets' values; a new knob
needs a hook in code (`Difficulty.KNOB_IDS`).

**Standard is the rules exactly**: every hook takes the old path when its knob is at its standard
value (no extra multiplication, no extra draw), the log, events, saves, snapshots, hashes and
recordings carry nothing new, and every replay fixture recorded before still replays.

Tuning: `scripts/playtest.sh --difficulty=story|grim|custom:encounter_share=0.8,mercy=2`. Bots,
seeds 1-50, parties of 3 and 4 (400 games each), 0.9.0 game without a lair:

| difficulty | survive 8 rooms (12-room runs: 3 / 4 heroes) | wipes in 12 rooms | survive 20 rooms (30-room runs: 3 / 4) | wipes in 30 rooms (3 / 4) | the GM's mercy a game (12 / 30 rooms) |
|---|---|---|---|---|---|
| Story | 100 % (100 / 100) | 2 of 400 | 95 % (92 / 99) | 13 % (20 % / 6 %) | 1.2 / 2.5 |
| Standard | 99 % (97 / 100) | 20 of 400 | 84 % (74 / 94) | 34 % (48 % / 20 %) | 0 |
| Grim | 92 % (85 / 99) | 50 of 400 | 65 % (49 / 81) | 62 % (81 % / 44 %) | 0 |

The 0.10.0 win-rate targets (Story 75 % or more, Standard 30-60 %, Grim 25 % or less), measured
after the integration with the run's lair (track T1): `scripts/playtest.sh --runs=standard
--seeds=50 --sizes=3,4 --difficulty=<id>`, 400 whole Standard runs (3 levels, the lair on the
last) each, every world's lair:

| difficulty | won (3 / 4 heroes) | reached the lair | rooms opened, median (won runs) | lair fight rounds, median (in 3-8) | the GM's mercy a run |
|---|---|---|---|---|---|
| Story | **78 %** (74 / 81) | 81 % | 36 (36) | 6 (79 %) | 3.8 |
| Standard | **46 %** (37 / 54) | 51 % | 33 (34, 91 % in 25-40) | 6 (81 %) | 0 |
| Grim | **23 %** (12 / 34) | 28 % | 26 (35) | 6 (79 %) | 0 |

The integration's tuning, Story and Grim only (Standard untouched): with T4's first presets the
runs were won 57 % (Story) and 26 % (Grim). Most Story losses came before the lair, at party
level 5 against the deep's Ogres and Gelatinous Cubes, so Story moved every knob that thins the way
down to the edge of its slider (`encounter_share` 0.5, `monster_chance` 0.25, 4 potions to start,
3x potions found, mercy 5, 1.5x XP, long rests broken 5 %); Grim's rooms hold foes more often
(`monster_chance` 0.55). `encounter_share` also scales the lair's escort budget (`Run.escort()`),
so Story's lair is gentler and Grim's fiercer. Tried on the way (all 400 runs): Story 0.6 / 0.3 /
mercy 5 / 4 potions 71 %; 0.65 / 0.3 / mercy 4 66 %; 0.5 / 0.3 / 2.5x found / 1.5x XP 74 %;
Grim `encounter_share` 1.4 26 %. Grim parties of 4 still win a third of their runs: Grim's
pass criterion is met over both sizes, not by each.

## Talking instead of fighting

`instincts.json` `talks` (0.10.0; `scripts/core/parley.gd`; the rules in
[AI_GAME_MASTER.md](AI_GAME_MASTER.md#talk-instead-of-fight-0100)): SRD 5.2.1 Influence.

| key | what |
|---|---|
| `dc` | the DC to talk a Hesitant one round, or its `int` if higher (SRD: 15) |
| `range_tiles` | how near (grid steps) a hero must stand, and see it |
| `hurt_shift` | steps less willing a group is once the party has hurt one of it (0-2) |
| `skills` | the Influence skills (Deception, Intimidation, Performance, Persuasion); `beast_skill` Animal Handling, for a Beast or Monstrosity |
| `weights` | the default attitude weights `{willing, hesitant, unwilling}` |
| `creatures` | the kinds that talk: `{int, weights}` (Intelligence from the SRD 5.2.1 stat block) |

A room's group of one kind shares one attitude, rolled by `weights` on the dungeon's RNG for that
room and kind (never the dice: the same on every peer and in every replay). Tune how often talking
works with the weights; a kind left out of `creatures` never talks.

## Items

0.11.0 T1. The **item catalogue** is every item a game can name: the SRD 5.2.1's equipment
(`data/srd/equipment.json`, 185 entries) and magic items (`data/srd/magic_items.json`, 304), plus
the items a world or the classic dungeon registers as its own. `ItemCatalogue`
(`scripts/core/item_catalogue.gd`) reads and checks both files when `GameData` loads
(before the settings) and prints one line, `Item catalogue: 185 mundane, 304 magic items (24 played)`.
Code reads it through `GameData`:

| Call | Gives |
|---|---|
| `GameData.item(key)` | one item as a read-only Dictionary, `{}` for an unknown key. Every entry has `key`, `name`, `category`, `rarity` (`"mundane"` for equipment), `value_cp`, `weight_lb`, `played`, `source` (`"equipment"`, `"magic"` or the world id), `world` (`""` for the SRD's), and its file's own fields |
| `GameData.items_by(filter)` | the items passing `filter`, in catalogue order (equipment, magic, then registered, so the same on every peer). Keys: `category`, `rarity`, `source`, `world` (each a value or a list), `played`, `consumable`, `priceless`, `cursed`, `attunement` (needs attunement), `magic` (bool), `min_value_cp`, `max_value_cp`; an unknown key matches nothing; `{}` is everything |
| `GameData.item_named(name)` | the item of that name (any case, a leading "a", "an", "the" ignored), or `{}`: the bridge from the old flavor-item names |
| `GameData.register_items(source, entries)` | adds a world's (`source` = its id) or the classic dungeon's (`"classic"`) own items, each keyed `<source>__<key>` in the shapes below (no `_srd` needed; `category` may also be `trinket` or `curio`; `rarity` defaults to `mundane`; value from `value_gp`, `cost_cp` or `value_cp`). Call it while the data loads; `load_all()` clears them first. Returns the problems, also in `GameData.errors` |
| `GameData.catalogue`, `catalogue_order`, `catalogue_counts` | the tables behind them (`{mundane, magic, played, registered}`) |

Entries are read-only all the way down: copy one (`duplicate(true)`) to change it.

**equipment.json** `items`: `{key, name, category, cost_cp, weight_lb, played, _srd}`, `category`
one of `coin`, `weapon`, `armor`, `shield`, `tool`, `gear`, `ammunition`, `pack`; and by category:

| Category | Fields |
|---|---|
| `coin` | `symbol` (`cp` `sp` `ep` `gp` `pp`); `cost_cp` is its worth (1, 10, 50, 100, 1000); 50 coins weigh a pound |
| `weapon` | `weapon_kind` (`simple`/`martial`), `attack` (`melee`/`ranged`), `damage` (dice, or a flat `1` for the Blowgun), `damage_type`, `properties` (`ammunition` `finesse` `heavy` `light` `loading` `reach` `thrown` `two_handed` `versatile`), `mastery` (the 0.8.0 Weapon Mastery property), `range` `[normal, long]` in feet (a ranged weapon's, or a thrown weapon's throw), `versatile` (two-handed dice), `ammo` (the ammunition key) |
| `armor` | `kind` (`light`/`medium`/`heavy`), `ac_base`, `dex_cap` (absent: no cap; `0`: Dexterity doesn't count), `str_req`, `stealth_disadvantage`, `don`, `doff` |
| `shield` | `ac_bonus` (2) |
| `tool` | `group` (`artisan`, `other`, `gaming_set`, `musical_instrument`), `ability` |
| `gear` | `text`; thrown gear has `thrown`, `range`, `damage`, `damage_type`, `save` and `dc` (a number, or `"dex_pb"`: 8 + the thrower's Dexterity modifier and Proficiency Bonus), `area` for 0.11.0's area previews; light sources `light_ft`; the Healer's Kit `uses` |
| `ammunition` | `count` per bundle, `storage` (the quiver, case or pouch key) |
| `pack` | `contents` `{item key: count}` |

The engine still plays the kits' weapons and armour from `data/rules/heroes.json` (`weapons`,
`extra_weapons`, `armor`, `shield_ac`, `weapon_mastery`); the catalogue's entries carry the same
keys (`leather`, `chain_shirt`, `chain_mail`, `studded_leather`, ...), and the load checks that
both say the same damage, damage type, Finesse, range, mastery, properties, AC and Dexterity cap,
and that items.json's Potion of Healing heals what the catalogue says (`ItemCatalogue.check_engine`):
a disagreement is a load error. So no number the game plays changed, and replays still replay.

**magic_items.json** `items`: `{key, name, category, rarity, attunement, value_gp, played, text, _srd}`,
`category` one of `armor`, `potion`, `ring`, `rod`, `scroll`, `staff`, `wand`, `weapon`,
`wondrous`; `rarity` one of `common`, `uncommon`, `rare`, `very_rare`, `legendary`, `artifact`;
`attunement` `true`, `false` or who may attune (`"by a spellcaster"`, `"by a Paladin"`). A magic
item that comes in strengths or kinds is one key each: `potion_of_healing`,
`potion_of_healing_greater` / `_superior` / `_supreme`; `weapon_plus_1..3`, `armor_plus_1..3`,
`shield_plus_1..3`, `ammunition_plus_1..3`, `wand_of_the_war_mage_plus_1..3`;
`spell_scroll_cantrip`, `spell_scroll_1..9`; `belt_of_<hill|frost|stone|fire|cloud|storm>_giant_strength`
and `potion_of_<...>_giant_strength`; `ioun_stone_<kind>`, `figurine_<kind>`, `feather_token_<kind>`,
`horn_of_valhalla_<silver|brass|bronze|iron>`. Optional numbers for the engine (SRD values):
`bonus` (+N), `heal` (dice), `temp_hp`, `charges`, `sets_score` (`{ability: score}`), `spell_level`,
`save_dc`, `attack_bonus`, `damage_bonus`, `darkvision_ft`, `save` and `dc` (an ability and its DC), `emanation_ft`; flags `consumable`, `cursed`,
`ammunition`, `priceless`; `base` names what it is made from ("any simple or martial").

**Values.** `value_gp` is the SRD 5.2.1's *Magic Item Rarities and Values*: Common 100,
Uncommon 400, Rare 4,000, Very Rare 40,000, Legendary 200,000 gp, an artifact priceless
(`value_gp` 0, `priceless: true`: never bought or sold); halved for a consumable (`consumable: true`:
potions, oils, scrolls, ammunition, dusts, feather tokens), so a Potion of Healing is 50 gp, its
Greater strength 200. The cantrip and level 1 Spell Scrolls take the Adventuring Gear table's 30
and 50 gp. `value_cp` is `value_gp` × 100 (equipment: `cost_cp`). The shop sells at `value_cp` and
buys at half (0.11.0 T3).

**played.** `true` exactly for what the engine runs (`Inventory.played()`; `tests/test_items_integration.gd`
checks every item): every weapon and armour and the Shield (Character's rules play any of them),
the five coins (they go to the purse), Thieves' Tools, the Healer's Kit, the thrown gear and every
magic item `data/rules/items.json` gives an effect: 64 equipment and 46 magic items at the 0.11.0
integration, and the worlds' items that play as one of them (`as`). Everything else can be found,
carried, sold and talked about. Making an item work is an entry in items.json, its `played` here
and a case in `tests/test_items.gd`.

**Not in the SRD.** The ROADMAP names Gloves of Thievery and a Potion of Fire Breath among the
playable items; neither is in the SRD 5.2.1 (they are in other books), so they are not in the
catalogue. The classic dungeon has two items of our own in their place, Lockwhisper Gloves and the
Ember Draught (`loot.json` `classic_magic_items`, keyed `classic__`; [Loot](#loot)).

**Checks** (each a load error, the entry left out): a lower_snake_case key, unique across both
files; a name; a known category; `played` true or false; `_srd` starting `SRD 5.2.1 p.N` with a
page of the SRD (1-364); `cost_cp`, `value_gp` and `weight_lb` never negative (a magic item worth 0
must be a priceless artifact); a valid rarity and attunement; a `text` of 1-300 characters; a
weapon's kind, attack, dice, damage type, properties and mastery, and a range for a ranged or
thrown weapon; an armour's kind and AC 10-20; a pack's contents and a weapon's ammo that exist.
`tests/test_catalogue.gd` also checks the counts (at least 150 mundane, 200 magic; 38 weapons by
group, 12 armours by kind, 5 coins), each chapter's page range, every value against the table,
the strengths' keys and numbers, the ROADMAP's playable keys, and that no name or text holds a
trademark.

`_check: true` marks an entry (30 equipment, 9 magic) whose numbers should be read against the
SRD 5.2.1 PDF before release: the dataset we checked against disagreed or was unclear. The page
numbers in `_srd` are estimated from each chapter's order (Equipment pp. 89-99, Magic Items A-Z
pp. 207-253), like the 0.10.0 lair monsters'; recheck them with the PDF. Sources: [LEGAL.md](LEGAL.md#data-files).

## Item effects (0.11.0 T2, `data/rules/items.json`)

The items engine (`scripts/core/inventory.gd`, `scripts/core/item_effects.gd`) reads the catalogue
(`GameData.item(key)`: `data/srd/equipment.json`, `magic_items.json`) for names, categories,
weapons' damage, properties and mastery, armour's `ac_base`, `dex_cap`, `str_req`,
`stealth_disadvantage` and `kind`; what the items do in play is this file's:

| Key | What it says |
|---|---|
| `attunement_max` | 3 (SRD 5.2.1 Attunement) |
| `coins` | copper per coin, by the catalogue's keys (`copper_piece` 1 ... `platinum_piece` 1000): a coin item gained is added to `gold_cp` |
| `legacy_names` | the item names inventories held before 0.11.0 and their keys ("a potion of healing": `potion_of_healing`) |
| `kit_keys` | heroes.json armour ids the catalogue keys differently (empty: since the 0.11.0 integration both use T1's keys, `leather`, `studded_leather`, `chain_shirt`, `chain_mail`) |
| `martial_weapons`, `training` | SRD 5.2.1 Weapon Proficiencies and Armor Training per class (`martial_light_finesse`: the Rogue's); equipping what a class isn't trained in is refused |
| `str_penalty_ft`, `throw_range_ft` | Speed lost below an armour's Strength (10 ft); a flask's reach (20 ft) |
| `thrown` | thrown gear: `save`, `dc` (`"dex_pb"`: 8 + Dex + PB), `damage`, `damage_type`, `only_types`, `burning`, `oiled`, or `spread` (a hazard on the floor: `area`, `save`, `dc`, `damage`, `prone`, `speed_zero`) |
| `healers_kit` | `uses` (10) |
| `magic` | per key, what it does: `slot` (main_hand, armor, shield, worn, carried), `attune`, `base`/`default_base`/`bases` (a magic weapon's or armour's kind), passive effects (`ac`, `saves`, `checks`, `attack`, `damage`, `extra`, `ranged_damage`, `proficient`, `spell_attack`, `set`, `speed_min_ft`, `no_str_req`, `no_stealth_dis`, `no_crit`, `resist`, `resist_type`, `condition_immune`, `advantage`, `bonus`, `passive_advantage`, `light_ft`, `stabilise`, `hit_dice_double`, `ammo`), `use` (`kind`: heal, scroll, cast, breath, area_save, bolt, temp, cure, slot, with its numbers) and `charges` (`max`, `regain` dice, `on: long_rest`, `break_on_last`); every entry has `_srd` |
| `resistance_types`, `scroll_spells` | what a Potion or Ring of Resistance and an unnamed Spell Scroll get when found (picked from the hero and the stack, no dice) |

A new playable item is an entry under `magic` (or `thrown`) made of these keys, and a case in
`tests/test_items.gd` (the test fails for a played key without one). A new kind of effect is a key
read in `ItemEffects.summarise()` and a few lines in a provider.

## The peddler

`data/rules/shop.json` (0.11.0 T3; `scripts/core/shop.gd`, ROADMAP 0.11.0 "The peddler"). The
peddler stands in the stairs-down room of every level (once a door opens onto it) and in the
landing (room 0) of every level below the first. Lists go by level of the deep (index 0 = level
1); past the end, the last entry holds.

| key | what |
|---|---|
| `sell_percent` | what the peddler pays back, in percent of the price (SRD 5.2.1 Selling Treasure: 50) |
| `mundane` | how many wares of each equipment category (`weapon`, `armor`, `shield`, `ammunition`, `tool`, `gear`) |
| `mundane_max_gp` | the dearest mundane ware per level, in gp (no plate on level 1) |
| `always` | keys always for sale (the Potion of Healing) |
| `common`, `uncommon` | how many Common and Uncommon magic items per level (no Uncommon on level 1; never Rare: those are the lair's) |
| `magic_categories` | the magic item categories the peddler carries |
| `peddler` | the classic dungeon's `{name, line}` ("a peddler"); each world names its own in its file (`peddler`, [settings/README](settings/README.md)) |

The stock (`Shop.offer(gs, level) -> [{key, price_cp, name, category, rarity}]`) is drawn from
the seed and the level on an RNG of its own (`hash("<seed>|shop|L<level>")`), never the dice, so
every peer and replay sees the same wares, and nothing about it is saved; it never runs out.
Prices are the catalogue's `value_cp` (T1: the SRD 5.2.1 price, or the Magic Item Rarities and
Values table). World items (`<world>__key`) come up only in their own world, `classic__` in the
classic dungeon. Coins are kept as copper (`gold_cp`) and shown as gold: `Shop.gold_text(cp)`
("12.5 gp", "5 sp"), `Shop.coins(cp)` and `Shop.coins_text(cp)` (pp, gp, ep, sp, cp; the hover).

## Loot

`data/rules/loot.json` (0.11.0 T4; code: `scripts/core/loot.gd`, `Loot`). The SRD 5.2.1 has no
treasure tables and no trinket table, so both are ours (DESIGN_NOTES 9.5).

| Key | Meaning |
|---|---|
| `rarities`, `rare_from`, `rare_from_level` | the rarities in order; from `rare_from` ("rare") up a thing is Rare and comes up only in the lair's hoard, or behind a secret door from dungeon level `rare_from_level` (3; the first level is 1). A Rare draw anywhere else is made one step down (Uncommon) |
| `coins` | copper per coin: cp 1, sp 10, ep 50, gp 100, pp 1000 (SRD 5.2.1 Coins). Finds keep coins as `gold_cp` |
| `starting.gear` | the useful-gear table every new hero rolls once on (uniform rows): `{key, n}` |
| `tables.<id>` | `{from_depth?, chance, finds, always?, entries}`. A table with `from_depth` is a depth band: a new room rolls on the last band whose `from_depth` is at most its depth. `secret` is rolled once more for a room behind a secret door (`dungeon.json` `doors.secret_item`), `lair` is the lair's hoard. `chance`: the share of rooms that hold anything; `finds`: how many weighted draws (a number or dice); `always`: entries every roll adds |
| entries | `{kind, weight, ...}`: `coins {dice, unit}`; `item {key \| keys, n?}` (one of the keys, `n` a number or dice); `magic {rarity, category?, played?}` (any catalogue magic item of that rarity, not a world's; `played: true` only those the engine runs, falling back to any); `trinket` (the world's d20 curio table); `world {rarity?}` (the world's own magic items; none in the classic dungeon, where the draw is made on the other entries). Filters on any entry: `world` [setting ids, `classic` for none], `biome` [biome ids: the room's region, [Biomes](#biomes)], `min_level` (dungeon level) |
| `classic_curios` | the classic dungeon's d20 trinket table: `{key, name, text}`, keyed `classic__<key>` |
| `classic_magic_items` | the classic dungeon's own magic items in a world's `magic_items` format (0.11.0 integration: Lockwhisper Gloves, the Ember Draught; ours, not the SRD's) |

Every world file's `items` is its own d20 trinket table and `magic_items` its own magic items
([settings/README.md](settings/README.md)): 100 curios in all, 18 world magic items. They are
registered in the catalogue while the data loads (`Loot.register_catalogue()` ->
`GameData.register_items()`), so `GameData.item("<world>__<key>")` knows each; a world item with
`as` plays as that item (`Inventory.magic()` follows it) and is `played` when it is. Loot lies on
the floor as the items engine's floor items (`Inventory.floor_item()`; coins `{key: "gold",
gold_cp}`) and is picked up by walking onto it or the `pick_up` intent. `Loot.problems()` lists any
key loot.json, items.json, shop.json, the kits or balance.json name that the catalogue doesn't know.

**Rolls.** A room's roll on a table draws on the dungeon's RNG `loot:<room id>:<table>`, and its
finds are laid on free floor tiles with `loot-place:<room id>` (after the room's creatures, which
don't change), so a seed lays the same loot on every peer and in every replay. A new hero's
trinket and gear are rolled on `starting-items:<place in party>` from the delve's seed, or on the
hero creator's own roll (a choice's `kit_roll`) when the player rolled there. Potions come up
about as often as before (one room in twenty at every depth, one in six behind a secret door).

**What the tables give:** shallow (depth 0-3) holds something in 50 % of rooms, middle (4-7)
55 %, deep (8+) 60 %; an Uncommon thing in about 1 room in 10, 1 in 5 and 1 in 4 of them; coins
(3d6 gp near the top, 6d6 and 10d6 gp deeper) in about a third of the finds; a potion of healing
in about 1 room in 20 everywhere. The bots' summary line "Loot per hero"
(`scripts/playtest.sh --runs=standard --seeds=50 --sizes=3,4`) measures what a party picks up
(DESIGN_NOTES 9.5, "Loot: what the bots find").

## Biomes

0.12.0 T1 (`scripts/world/biomes.gd`, `Biomes`; DESIGN_NOTES 9.6): the deeper you go, the more the
world changes. A **biome** is one dungeon level: its rooms carry it as their `region`, and it
weighs what the generator and the rooms draw, sets the look's palette (T3), the music and
ambience names (T4) and the words (T2).

**Which biome** (`Biomes.of(world, level, seed)`, level from 1; pure, nothing saved or sent):

| | level 1 | level 2 | level 3 | level 4 | level 5 and below |
|---|---|---|---|---|---|
| classic dungeon | cellars | overgrown | mines | crypt | fungal_deep |
| the Hollow Hill | root_hollows | barrows | under_court | overgrown or mines (by the seed) | fungal_deep |
| Hearthmere (merehall) | howes | sea_caves | drowned_hall | overgrown or mines | fungal_deep |
| the Saltmill | ice_graves | black_river | mill_deeps | overgrown or mines | fungal_deep |
| Spindlefell | old_workings | warrens | sump | overgrown or mines | fungal_deep |

The lair level keeps the biome of its level number (a Standard run's lair is on level 3). The
choice on a world's level 4 is a RandomNumberGenerator seeded with the hash of
`"<seed>|biome:<world>"`. `biome_changed {from, to, level}` is emitted right after `descend` when
the new level's biome differs (docs/EVENTS.md).

`data/rules/biomes.json`:

| Key | Meaning |
|---|---|
| `classic` | the classic dungeon's biomes by level; the last goes on below |
| `world_choice.between` | the shared biomes a world's level after its own (level 4) chooses between by the seed |
| `deep` | the biome below that (fungal_deep) |
| `unlisted_weight` | `{rooms, monsters, traps}`: what a kind, key or trap a biome doesn't list weighs (1, 0.35, 1) |
| `candidates` | creatures a biome may weigh before they are in monsters.json (a warning, skipped; any other unknown key is an error). Empty since the 0.12.0 integration: every weighted creature exists |
| `biomes.<id>` | `{name, line, palette, room_weights, monster_weights, trap_weights, door_weights, music, ambience, dressing, unlisted_weight?, rooms?, offline?}` |

A biome's fields: `name` and `line` (the GM's words and the chapter heading; T2), `palette`
`{floor, wall, accent, torch, remembered}` (hex; the stand-in recolour, the torch tint and the
remembered-tile tint; T3), `room_weights` {room kind: weight} (dungeon.json `room_kinds`),
`monster_weights` {monster key: weight}, `trap_weights` {trap id: weight} (traps.json, among the
traps allowed at the depth), `door_weights` `{locked, trapped}`, `music` and `ambience` (names
AudioDirector resolves: `music/<world>/<biome>/`, then `music/<world>/`, then the default;
`ambience/<name>`; T4), `dressing` (view-only floor dressing ids, art/dressing/<id>.png: roots,
vines, rails, coal, bones, puddles, mushrooms, ice, kelp, webs, salt, gold; T3), and the classic
dungeon's room words `rooms` {kind: {name, lines}} and `offline` {biome_enter, room} (T2,
BiomeWords). The palette and the dressing here (and in a world's `rules`) are the one source the
game's look (`BiomeLook`) and `scripts/recolour-biome.py` both read: dark floors (luminance 0.04
or less) so tokens stand 3:1 over them.

Each world's file holds its own three under `biomes`: `{<id>: {rules: {level, palette,
room_weights, monster_weights, trap_weights, door_weights, music, ambience, dressing}, name?,
line?, ...}}`. T1 owns `rules`; the words (`name`, `line`, room names and lines, offline lines) sit
beside it (T2, [settings/README.md](settings/README.md)). `rules.level` places it (1, 2, 3, no
gaps); an entry for a shared biome without `level` tunes that biome in this world (merged over
biomes.json, `Biomes.info(id, world)`).

**How the weights act** (relative; a kind a biome doesn't list weighs `unlisted_weight`; 0 leaves
it out unless every option weighs 0):

- **Room kinds:** the generator's kind draw, the same one `randi()` of the layout RNG as the even
  draw it replaced, so the layout is unchanged; the entrance, the landing and the lair are never
  drawn.
- **Creatures:** `GameState.roll_monster_group(rng, depth, levels, biome)`. The SRD 5.2.1 budget,
  the CR cap and the "spend at least min_spend" filter choose the kinds that fit, exactly as
  before; the biome's weights only choose among them (one draw), and the leader of a mixed group
  too. So a biome never makes a room harder, only different (kobolds and goblins in the mines,
  undead in the crypt). Without a biome (`""`) the pick is the old even one, draw for draw.
- **Traps:** the trapped door's trap among those allowed at its depth (the door's own RNG, one draw).
- **Doors:** `door_weights` share the depth band's locked + trapped odds out between the two (the
  mines: more traps, fewer locks); the secret odds stay the band's. So the same doors are secret
  as in generator v2, and a v2 map rebuilds tile for tile once its saved door records are put back
  (SaveGame migrates a v2 save to v3; v2 replays are refused).

Shipped flavour: cellars rats, kobolds, bandits and storerooms, needles; overgrown beasts and
spiders, kennels and caverns, pits; mines kobolds, goblins, grimlocks, hobgoblins, darkmantles,
falling rocks (Collapsing Roof); crypt undead and crypts and shrines, locks; fungal deep oozes,
the cube, darkmantles, caverns and wells; each world's three in its tone (the Hollow Hill's
hill-hounds in the root hollows, its barrow dead; Hearthmere's howe-dwellers and sea-caves; the
Saltmill's sung-down singers in the ice graves and the raked ones of the black river; Spindlefell's
lost shift in the old workings, the goblin warrens, the drowned miners of the sump). The loot
tables' biome entries add each band's gear: the cellars' stores, miner's gear in the mines and
old workings, a forager's kit in the overgrown levels, grave goods in the crypts and barrows,
spore-proofing in the fungal deep, wet-work gear by the water, raiders' leavings in the warrens.

`Biomes.info(id, world = "")` returns the whole entry (a copy); `Biomes.all_for(world)` every
biome a delve there reaches; `Biomes.level_of(world, id, seed)` its first level. The loader
checks every room kind, trap, monster key (not a lair's dread creature), colour and sound name;
`tests/test_biomes.gd` checks the rest (docs/TESTING.md). The dev panel's Jump tab goes to any
world's biome (`jump_biome {world, biome}`, docs/DEBUG.md).

## Fingerprint

`GameData.fingerprint` is a SHA-256 of all data files (the item catalogue's two files too, since 0.11.0), the settings included (their words are
part of a game's state: names, log lines). Saves and replays record it, so a game is only
reproduced against the rules it was played with.

## Adding a new tunable

1. Add the key to the JSON file, with a `_note` if it isn't obvious.
2. Add a typed field to the matching class in `game_data.gd` (`Balance`, `DungeonRules`, …) and
   read it with `r.int_()`, `r.float_()`, `r.dice()`, etc., giving a default and a range.
3. Use `GameData.<section>.<field>` in code. Never copy the number into a constant.
4. Add a check to `_test_game_data()` if the validation is new.
