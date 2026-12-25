# Game data

Every rules number and piece of content lives in `game/data/`, not in code. Code reads it through
`GameData` (`game/scripts/core/game_data.gd`) as typed values, such as `GameData.balance.sight_tiles`.
To tune the game, edit a file; no code changes needed.

| File | What | Notes |
|---|---|---|
| `data/rules/balance.json` | speed, sight range, how fast creatures lose track, chase range, party size (`max_party`), GM limits, encounter and item odds, CR budget by depth, items every new hero carries (`starting_items`) | safe to tune freely |
| `data/rules/dungeon.json` | room and corridor sizes, exit odds, room kinds, start room | **changes the map a seed makes**: bump `generator_version` |
| `data/rules/heroes.json` | character creation: classes, species, backgrounds, Origin feats, weapons, armor, the standard array ([below](#character-creation)) | SRD 5.2.1 derived |
| `data/rules/items.json` | item names rooms can hold; `consumables`: usable items by exact name (`effect: heal`, `amount` dice) | consumables SRD 5.2.1 derived (Potion of Healing 2d4+2) |
| `data/srd/skills.json` | skill ids, names and associated abilities | SRD 5.2.1 derived |
| `data/srd/monsters.json` | monster stat blocks | SRD 5.2.1 derived; placeholders until checked |
| `data/prompts/gm_system.md` | the AI game master's instructions | |

Keys starting with `_` (like `_note`) are comments and are ignored.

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

Ids that a choice names come from the menu, settings and friends' hellos, so `Character.choice()`
keeps only known ones: an unknown class becomes `default_class`, an unknown species or
background the class's `suggested_species` / `suggested_background`. Each class's suggestion is
also what hot-seat companions get (`Character.party_choices()`: each companion is the next class).

At level 1 with the suggested origin, the shipped data gives:

| Hero | Str Dex Con Int Wis Cha | HP | AC | Attack | Skills (expertise) |
|---|---|---|---|---|---|
| Human Fighter (Soldier) | 17 14 14 8 10 12 | 12 | 17 (Chain Mail, Defense) | greatsword +5, 2d6+3 | 8: Athletics, Intimidation, Perception, Survival, Acrobatics, Insight, History, Animal Handling |
| Halfling Rogue (Criminal) | 12 17 14 14 10 8 | 10 | 14 (Leather) | shortsword +5, 1d6+3, Sneak Attack 1d6 | Sleight of Hand, Stealth, Perception, Acrobatics, Investigation, Insight (Stealth, Perception) |
| Dwarf Cleric (Acolyte) | 14 8 13 10 16 14 | 10 | 14 (Chain Shirt, Shield) | mace +4, 1d6+2 | Insight, Religion, Medicine, Persuasion |
| Elf Wizard (Sage) | 8 12 14 17 14 10 | 8 | 11 (none) | dagger +3, 1d4+1 | Arcana, History, Investigation, Insight, Perception |

Features played today, and where: Sneak Attack (`classes.*.sneak_attack`; when another
conscious hero is within 5 feet of the target, `GameState._hero_attacks()`), Savage Attacker
and Alert (`feats.*`; damage and initiative), Halfling Luck (`species.*.lucky`; attack rolls,
checks and death saves, `Dice.d20(mode, lucky)`). Everything else in the SRD's class and origin
descriptions (saving-throw proficiencies, Second Wind, Weapon Mastery, spells and Magic
Initiate, darkvision, resistances, tool proficiencies, equipment beyond the weapon and armor) is
left out until the engine has the rules it needs ([ROADMAP.md](ROADMAP.md)). Cleric and Wizard
fight with their SRD weapon (mace, dagger) until spells arrive in M4. Each class's `note` is the
menu's one-line reminder of what plays differently or is missing.

## Fingerprint

`GameData.fingerprint` is a SHA-256 of all data files. Saves and replays record it, so a game is
only reproduced against the rules it was played with.

## Adding a new tunable

1. Add the key to the JSON file, with a `_note` if it isn't obvious.
2. Add a typed field to the matching class in `game_data.gd` (`Balance`, `DungeonRules`, …) and
   read it with `r.int_()`, `r.float_()`, `r.dice()`, etc., giving a default and a range.
3. Use `GameData.<section>.<field>` in code. Never copy the number into a constant.
4. Add a check to `_test_game_data()` if the validation is new.
