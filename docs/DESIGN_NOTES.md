# Design notes: tone, game-master craft and worlds

> **Tone: cozy, old, mystic, fun, but grim at times.**
>
> A lamp in a dark place. The dungeon is old and strange and sometimes cruel, but there is
> always a warm thing to hold on to: bread from home, a song from above, a joke the world plays
> on you, a creature that would rather bargain than bite. Grimness is real, rare and earned.

These notes come from reading open game-master guides and public-domain stories (sources at the
end, each license checked). Everything here is written in our own words; nothing is copied. Four
example worlds built from these notes are in [settings/](settings/README.md). How this connects
to the code: [AI_GAME_MASTER.md](AI_GAME_MASTER.md), [CONTENT_PLAN.md](CONTENT_PLAN.md),
[MAP_GENERATION.md](MAP_GENERATION.md).

Contents: 1. What the tone means, concretely. 2. GM principles and how each maps to Emberdeep.
3. Recommendations, ranked. 4. Worldbuilding principles. 5. Changes to the GM prompt (proposal).
6. Sources. 7. Open questions. 8. Research for 1.0 beta (how great games of this kind look and
behave, co-op essentials, the SRD 5.2.1 mechanics we pick; the plan is in [ROADMAP.md](ROADMAP.md#plan-to-100-beta)).
9. Research for the owner's second list (the UI redesign, species and looks, items and loot,
biomes, the dev performance overlay, and the 2.5D view).

---

## 1. What the tone means, concretely

| Word | It means | It does not mean |
|---|---|---|
| **Cozy** | small comforts, homely objects, havens, people who care about the heroes | safety; nothing at stake |
| **Old** | everything was made by someone for something; history shows in wear, repairs, names cut in stone | lore dumps; dates and dynasties |
| **Mystic** | strange rules shown, not explained (never eat the hill's food; the thread leads home) | random weirdness; magic that solves the problem |
| **Fun** | wit, odd creatures, boasts and riddles, the world playing a trick, players' ideas working | parody; winking at the camera |
| **Grim at times** | real danger, losses that matter, sorrow in the deep places | gore, cruelty for its own sake, hopelessness |

A useful rule of thumb for any piece of content: **one warm thing, one old thing, one strange
thing, and a shadow at the edge.** A room with all four is an Emberdeep room.

### Narration

- Short (the prompt's 1-4 sentences is right). One sight, one other sense, one thing to poke.
- Concrete nouns over adjectives: "a lunch tin, licked clean by small teeth" beats "an eerie room".
- Give homely details first, the wrong detail last: "Bread is set out on the table. It is still
  warm. Nobody has lived here for a hundred years."
- Humour comes from the world and its creatures (a goblin offended by your boots), never from the
  narrator mocking the heroes.
- Grim moments are plain and quiet, not graphic: "He does not get up." Then a breath.
- Use names: the heroes', and the names creatures give themselves.

### Rooms

- **Depth is a tone dial.** Near the entrance: homely, odd, half remembered by people above.
  Middle: the dungeon's own people and their customs. Deep: old, cold, sad and dangerous. The
  engine already sends `depth` to the GM, and the settings' `dungeon` text says what depth means
  in each world.
- Each room kind should have a reason it exists (who built it, what for) and a sign of what
  happened since (a repair, a stain, an offering). The settings' room lines follow this.
- **Havens.** Some rooms should feel safe: a sauna-house with warm stones, a shrine with a lamp
  kept lit. They are where short rests will happen when rests exist, and where narration warms up.

### Monsters

- Every creature wants something (an *instinct*). A goblin wants a better deal, a skeleton wants
  to keep the door it swore to keep. Wants make creatures talk, flee, bargain or lie, which is
  half the fun of a table GM.
- Undead are sad before they are frightening; animals are hungry, not evil; the clever ones are
  vain. Keep a few comic, a few tragic, one truly dreadful per world.
- Reskin, don't reinvent: the settings map the six SRD stat blocks we have to local creatures
  (the `wolf` key is a "hill-hound" in one world and a "Northwife's wolf" in another).

### Music and art direction

- **Palette:** warm lamplight (amber, honey, ember red) against cold stone and deep water
  (slate, moss green, blue-black). Light is the cozy thing; the dark eats it. A small light radius
  with remembered tiles drawn dimmer (fog of war, already on the map roadmap) does more for the
  tone than any texture.
- **Art:** pixel art with folk motifs: carved wood, knotwork, embroidery borders, chalk marks.
  Hand-made and a little worn, never chrome or neon. Monsters readable at 32 px, with one strong
  silhouette idea each (the white hound's red ears).
- **Music:** modal folk instruments: fiddle, harp or zither, low drone, frame drum, a music box
  for havens. Exploration loops slow and sparse with space for silence; combat adds drum and
  drone rather than speed. The deepest regions drop the melody and keep the drone.
- **Ambience:** hearth crackle in havens, drips and wind elsewhere, distant singing far off.
- **SFX:** wooden, soft and tactile: a page turn for GM text (already the `gm_speak` hook),
  bone-dice clatter, a creak for doors.

### UI

- A storybook at a table: parchment or wood panels, candle-coloured text for the GM (the log
  already uses warm italics), serif type. Open fonts under the SIL Open Font License are fine
  (check each font's license and add it to `CREDITS.md`).
- Show the room's *name* ("Feasting Hall") as a small chapter heading in the log when a door
  opens. It costs nothing and makes the dungeon feel authored.
- Dice should feel physical (bone or wood), and a hero falling should be shown gently: a
  dimmed portrait, a single low note.

### Pacing

- Alternate tension and calm: a few rooms of poking around, a fight, then a breath. The prompt
  change below makes `combat_over` that breath.
- Telegraph before you hurt: sleeping creatures are noticed before they notice you; a trap shows
  a sign; a threat's portents come in order.
- Don't stall: skip rolls whose failure changes nothing; a failed roll moves the story.
- A breath you can take: out of a fight, with nothing near, the party can take a short rest
  (Z) and spend Hit Point Dice. At level 1 that is one die each, so potions carry most of the
  recovery; the rest is the quiet beat after a hard fight, and the GM narrates it as one.

### Balance playtests (G3)

Roadmap G3 asks: a bot party of 2-4 survives at least 8 rooms on most seeds; fights last 2-6
rounds; there is a way to recover; a wipe feels earned, not random. Measured with
`scripts/playtest.sh` (docs/TESTING.md): the *sensible* bot (walks as a party, the sturdiest
hero opens doors, focuses the weakest awake foe, drinks below 1/3 HP, helps the dying, rests,
picks up what is in the room; never flees), 25 seeds x 4 class mixes per party size, goal 12
rooms past the entrance, no GM.

Before (0.3.0 data, with short rests):

| party | survive 8 rooms | rooms (median) | wipes by room 12 | fights/game | rounds median, p90 | fights in 2-6 rounds | potions/game | rests/game |
|---|---|---|---|---|---|---|---|---|
| 2 | 64% | 11 | 52 | 2.7 | 3, 7 | 71% | 1.17 | 0.46 |
| 3 | 80% | 12 | 34 | 3.2 | 3, 6 | 67% | 1.54 | 0.57 |
| 4 | 97% | 12 | 20 | 3.5 | 3, 8 | 64% | 2.27 | 0.81 |

Wipes by depth: 1: 4, **2: 25**, 3: 13, 4: 27, 5: 23, 6: 13. In the wiping fight: Gray Ooze,
Giant Bat, Hobgoblin Warrior and Shadow (CR 1/2 creatures reachable from depth 2). Without rests
the 2-hero row was 60%; the old naive bot (one hero explores alone) managed 49 / 64 / 77%.

After (this tuning):

| party | survive 8 rooms | rooms (median) | wipes by room 12 | fights/game | rounds median, p90 | fights in 2-6 rounds | potions/game | rests/game |
|---|---|---|---|---|---|---|---|---|
| 2 | 80% | 12 | 40 | 2.6 | 3, 7 | 71% | 1.59 | 0.33 |
| 3 | 97% | 12 | 11 | 2.9 | 3, 6 | 67% | 1.94 | 0.42 |
| 4 | 99% | 12 | 3 | 3.0 | 3, 8 | 65% | 2.52 | 0.56 |

Wipes by depth: 1: 1, 2: 7, 3: 10, 4: 12, 5: 12, 6: 10, 7+: 2. On 25 other seeds (101-125)
the same data gives 81 / 96 / 99% (before: 60 / 82 / 95%). On a longer delve (goal 20 rooms)
the party wears down: survive 16 rooms 37 / 70 / 87%, and wipes cluster at depth 6-10, where
CR 1/2 creatures come in threes and fours. That is the shape we want: the first rooms teach,
the middle tests, the deep end is where a careless party falls.

What changed, all in `balance.json` (each `_note` says why): two starting potions instead of
one; monsters in 40% of rooms instead of 45%; CR budget 1/8 + 3/32 per depth instead of
1/4 + 1/8 (CR 1/2 creatures from depth 4, not 2); a group's total CR at most 1.5 budgets
instead of 2.

Reading the checks:

- **Survive 8 rooms on most seeds:** met for 2, 3 and 4 heroes.
- **Fights of 2-6 rounds:** the median is 3 and two thirds of fights are 2-6 rounds; about a
  fifth end in round 1 (a lone rat or kobold at the start) and about one in nine runs 7+
  rounds, mostly Giant Bats (22 HP, 60 ft flight, SRD numbers) and Shadows.
- **A way to recover:** potions (now two each, plus what rooms hold) and short rests. Rests
  matter less than potions at level 1 (one Hit Point Die each; 2-hero survival 77% without
  them, 80% with).
- **A wipe feels earned:** early wipes (depth 1-2) fell from 29 to 8 in 300 games; most now
  come after the party has fought several times and spent its potions.

#### Doors and stairs (generator v2, after 0.5.0)

Locked, trapped and secret doors and the stairs down, measured with the same bot (it now searches
each new room once, works locks and found traps by walking into them, and takes known stairs
once 6 rooms are open on a level), seeds 1-20 x 4 class mixes per size, goal 12 rooms on all
levels:

| party | survive 8 rooms (0.5.0) | survive 8 rooms (doors) | wipes (0.5.0 / doors) | fights/game | damage taken/fight median |
|---|---|---|---|---|---|
| 2 | 85% | 84% | 25 / 27 | 2.5 → 3.1 | 6 → 7 |
| 3 | 89% | 90% | 22 / 19 | 2.8 → 3.1 | 8 → 7 |
| 4 | 91% | 93% | 17 / 14 | 3.8 → 4.0 | 9 → 10 |

Per game: 4.8 searches, 0.28 secret doors found, 0.36 traps found (0.26 made safe), 0.44 traps
sprung for 2.0 damage in all, 0.28 locks picked, 0.96 doors forced, 1.05 failed tries; 117 of 240
games took the stairs. No game got stuck. Doors add a little danger (noise wakes the next room's
sleepers into a fight: fights per game rose by about 0.4; traps cost about 2 HP a game) without
moving survival: traps are telegraphed (passive Perception, a search finds them, the GM must give
a sign of its own) and the deadly ones wait for depth 4 and 5.

#### Encounters that scale with the party (XP budget, after 0.4.0)

0.4.0 rolled the same group for 2 heroes as for 4, so tuning for pairs left a party of four nearly
safe. Rooms now spend the SRD 5.2.1 encounter budget (Gameplay Toolbox, Combat Encounter
Difficulty: XP Budget per Character by level and difficulty, summed over the party; creatures cost
the XP for their CR; no group multiplier in 5.2.1), with Emberdeep's depth bands, share, breathers
and group caps ([DATA.md](DATA.md#monsters)). Same bot, seeds 1-25:

| party | survive 8 rooms | rooms (median) | wipes by room 12 | fights/game | rounds median, p90 | fights in 2-6 rounds | foes/fight median, max | foe XP/fight median, p90 | potions/game | rests/game | deaths/game |
|---|---|---|---|---|---|---|---|---|---|---|---|
| 2 (before) | 80% | 12 | 40 | 2.6 | 3, 7 | 71% (1: 17%, 7+: 11%) | | | 1.59 | 0.33 | 0.07 |
| 3 (before) | 97% | 12 | 11 | 2.9 | 3, 6 | 67% (1: 23%, 7+: 10%) | | | 1.94 | 0.42 | 0.07 |
| 4 (before) | 99% | 12 | 3 | 3.0 | 3, 8 | 65% (1: 21%, 7+: 14%) | | | 2.52 | 0.56 | 0.11 |
| **2** | **87%** | 12 | 32 | 2.5 | 3, 6 | 64% (1: 27%, 7+: 9%) | 1, 4 | 50, 100 | 1.37 | 0.40 | 0.06 |
| **3** | **89%** | 12 | 30 | 3.0 | 3, 8 | 66% (1: 19%, 7+: 15%) | 1, 6 | 50, 100 | 2.86 | 0.46 | 0.15 |
| **4** | **89%** | 12 | 24 | 3.8 | 4, 9 | 66% (1: 14%, 7+: 20%) | 2, 6 | 50, 125 | 4.03 | 0.72 | 0.39 |

Wipes by depth: 2: 8, 3: 18, 4: 14, 5: 30, 6: 14, 7+: 2 (before: 1: 1, 2: 7, 3: 10, 4: 12, 5: 12,
6: 10, 7+: 2). On seeds 1-50 the same data gives 85 / 87 / 92% (before: 79 / 97 / 100%), fights
2-6 rounds 66 / 68 / 66% (before 72 / 69 / 70%). Cleric + Wizard pairs survive 8 rooms 17/25
(before 13/25). The data fingerprint changed, so 0.4.0 saves load with a warning and its replays
report the mismatch.

How the numbers were found (25 or 50 seeds a try; every value is in `balance.json`): the budget moves a
group only at multiples of 25 XP for the party, so the share works in steps. A share of 1/2 left
parties of three at 94-97%; 0.6 gave 88 / 94 / 96%; 0.75 in the Low band dropped pairs and fours to
77 / 74% (25 seeds); 2/3 with 1/4 in the first two depths is the even point. Moderate from depth 4
and High from depth 8 instead of 5 and 9 dropped every size to 80-82%. A breather in 20% of monster
rooms (10-25% tried) barely moves survival and keeps lone easy rooms coming at every depth.

Reading the checks:

- **Similar survival for 2, 3 and 4 heroes:** met (87 / 89 / 89%; 85 / 87 / 92% on 50 seeds). A
  party of four now loses one game in ten by room 8, a pair no longer one in five.
- **Fights of 2-6 rounds:** two thirds of fights for every size, median 3 rounds for 2 and 3
  heroes but **4 for 4 heroes** (p90 9, a fifth run 7+ rounds): the way to threaten four level-1
  heroes with CR 1/8-1/2 creatures is packs of 5-6 (Bandits, Giant Bats, rats, Cultists), and packs
  take longer. `max_group` 4 gives a 3-round median and 69% in 2-6 rounds, but four heroes survive
  96% again; a kind filter that drops groups spending under 3/4 of the budget gave 87% but only 59%
  of fights in 2-6 rounds. Shorter fights for big parties wait for G7 (opportunity attacks, ranged
  attacks, class features), not for data. Pairs have the most one-round fights (a quarter): until
  depth 5 their budget buys one CR 1/4 creature or two CR 1/8 ones.
- **A wipe feels earned:** early wipes (depth 1-2) are 8 in 300 games, as before; wipes now
  cluster at depth 3-5, after the first fights, for every party size.

What data alone can't fix, and the next levers (not done here):

1. **Fights for four heroes run long** (above): G7's opportunity attacks and class features, or
   letting deeper rooms mix kinds (the SRD's "mixed monster groups"), would make fewer, stronger
   creatures the threat instead of packs.
2. **Cleric + Wizard pairs** survive 8 rooms two times in three (17/25, was 13/25): both fight with a
   mace or dagger until spells and class features land (G7, M4). Data can't give them one.
3. **No way out of a bad fight.** The bot never retreats, and the rules give it no reason to:
   there is no Disengage or opportunity attack yet (G7), and a creature that loses the party
   goes back to sleep. Fleeing a Gray Ooze (speed 10 ft) is what a human would do.
4. **Long rests** would refill Hit Point Dice; they wait for a safe camp, or a delve would be a
   string of full heals.

### Balance after 0.8.0

0.8.0's rules changed how fights go: Surprise gives creatures caught asleep Disadvantage on
Initiative (a duo's single-creature breathers died before they acted: 28-30 % one-round fights),
and spells, conditions and creature traits made big groups drag (7+ rounds in 16-18 % of the
fights of 3-4 heroes). Data only (`balance.json`, never an SRD number): breathers spend 85 % of the
budget (was two thirds), a room's kind spends at least 60 % of it at levels 1-2 and 50 % at 3
(`min_spend_by_level`, was 0), a pair of heroes gets the full budget (`share_by_party_size` 1, was
0.85), and a group is 4 creatures at most (`max_group`, was 6). Tuned with `scripts/playtest.sh` on
seeds 1-25, checked on 101-125 (G3 for 0.8.0: 85 %+ survive 8 rooms at every size, median 2-4
rounds, one-round fights 25 % at most, 7+ rounds 12 % at most):

| Seeds | Party | Survive 8 rooms | Median rounds | One-round | 7+ rounds |
|---|---|---|---|---|---|
| 1-25 | 2 | 88 % | 3 | 21 % | 10 % |
| 1-25 | 3 | 99 % | 3 | 17 % | 12 % |
| 1-25 | 4 | 100 % | 3 | 23 % | 10 % |
| 101-125 | 2 | 85 % | 3 | 25 % | 8 % |
| 101-125 | 3 | 97 % | 3 | 16 % | 11 % |
| 101-125 | 4 | 98 % | 3 | 17 % | 9 % |

Casters cast 3.5 levelled spells a game (median 3; holdout 3.9, median 3); fights with Sleep or
Hold Person last 5 rounds at the median. Before the re-tune (merged, 0.7.0 data): 95 / 94 / 99 %,
one-round 28 / 20 / 22 %, 7+ rounds 7 / 16 / 18 %. The holdout's duo sits on the 85 % and 25 %
lines: the next tuning should give pairs a little more room.

### Difficulty presets (0.10.0)

Difficulty is data (`balance.json` `difficulty`, [DATA.md](DATA.md#difficulty)): seven knobs over
numbers the rules already had, so Standard is today's game exactly (every replay fixture replays).
Story (fewer and weaker foes, three potions, potions found twice as often, the GM's mercy three
times a delve, more XP, fewer broken long rests) and Grim (budgets x1.35, half the rooms hold foes,
one potion, half the potions found, more broken long rests, no mercy). Bots, seeds 1-50, parties of
3 and 4 (400 games each), the 0.9.0 game (no lair yet):

| Difficulty | Survive 8 of 12 rooms | Wipes in 12 rooms | Survive 20 of 30 rooms | Wipes in 30 rooms |
|---|---|---|---|---|
| Story | 100 % | 0.5 % | 95 % | 13 % |
| Standard | 99 % | 5 % | 84 % | 34 % |
| Grim | 92 % | 12.5 % | 65 % | 62 % |

Grim's first try (x1.25, 45 % of rooms) wiped 50 % of 30-room runs (35 % of 4-hero parties
survived them all), too close to Standard for "Grim 25 % or less" once the lair is added; x1.35
and 50 % moved it to 62 %. The win-rate targets are checked with the lair (track T1); the knobs to
move first are `encounter_share` and `monster_chance`, then `starting_potions` and `mercy`.

### Combat choices (G7)

Roadmap G7 asks for ranged attacks with line of sight, opportunity attacks and a class feature
per class used in play. What landed (SRD 5.2.1 throughout; [DATA.md](DATA.md#combat-choices)
says which section each rule comes from): the Rogue's shortbow with Sneak Attack, the Wizard's
Fire Bolt, the Cleric's Sacred Flame, the Fighter's Second Wind, potions as a bonus action,
Disengage, opportunity attacks both ways, and creatures' bows, crossbows and thrown weapons.
The sensible bot uses them (it picks the attack with the best expected damage, casts from range,
steps to a clear shot, catches a Second Wind below half HP and never steps away from a foe).

Same 25 seeds and goal as the G3 tables above (12 rooms, survive 8):

| | party | survive 8 rooms | wipes by room 12 | rounds median, p90 | fights in 2-6 rounds (1 round) | potions/game | downs/game |
|---|---|---|---|---|---|---|---|
| before (0.4.0) | 2 | 80% | 40 | 3, 7 | 71% (17%) | 1.59 | 1.65 |
| | 3 | 97% | 11 | 3, 6 | 67% (23%) | 1.94 | 1.67 |
| | 4 | 99% | 3 | 3, 8 | 65% (21%) | 2.52 | 1.99 |
| after (G7) | 2 | 89% | 23 | 2, 5 | 66% (30%) | 1.24 | 1.11 |
| | 3 | 100% | 4 | 2, 4 | 65% (33%) | 1.21 | 0.73 |
| | 4 | 100% | 2 | 2, 4 | 57% (41%) | 1.11 | 0.78 |

Per game: 2.2 shots, 4.5 cantrips, 0.19 Second Winds, 1.2 shots by creatures. Cleric + Wizard
pairs survive 8 rooms 18/25 (was 13/25); on 50 other seeds (101-150) 37/50 (was 34/50), and the
2 / 3 / 4-hero rows read 88 / 98 / 100 % (were 83 / 97 / 100 %). On the long delve (20 rooms,
survive 16) 53 / 83 / 95 % (were 37 / 70 / 87 %): the deep end still bites. With creatures'
shooting switched off (`--set=combat.monsters_shoot=false`) the 8-room row is 92 / 100 / 100 %,
so archers cost a pair about three games in a hundred.

Reading it:

- **Every class now has a choice that matters**, and the numbers show it: the casters' cantrips
  are the most common attack in a 2-hero game, a Fighter's Second Wind keeps a front line up,
  and potions at a bonus action halve how many a party drinks (a hero drinks and strikes).
- **Fights got shorter.** A third end in round 1: a shot or a cantrip fells a lone CR 1/8
  creature before it reaches anyone, where before the heroes had to walk up to it. The 7+ round
  slogs (Giant Bats, Shadows) fell from about one in nine to one in thirty. G3's "fights last
  2-6 rounds" still holds for two thirds of fights; scaling encounters with the party's size
  (the next lever above) is where the short fights should be fixed, not by weakening the heroes.
- **Opportunity attacks almost never fire in a bot game**, by design: a creature goes for the
  nearest hero and never steps away from one, and the bot never steps away from a creature.
  They are the rule that keeps a human player from walking past a foe; Disengage is the way out
  for a caster caught in melee (the bot doesn't need it, so it never uses it).
- **Monsters' ranged attacks** are kept to normal range and never at Disadvantage (a creature
  with a hero next to it fights hand to hand), so an archer is a threat to the back line, not a
  sniper from the dark (sight still limits what it can see).

#### Encounters and combat choices together (re-tuned after both landed)

The XP-budget encounters and G7's combat choices were tuned apart. Together the heroes were too
safe and fights too short: casters and the Rogue fell a lone creature before it reached anyone.
Only `encounters` data moved (no SRD numbers): the shares 1/4 / 2/3 / 2/3 / 2/3 became
1/2 / 3/4 / 1.33 / 1.33, and breathers 20% at half the budget became 30% at two thirds
(`max_group` 6 and `max_per_character` 2 stay). Same bot, 12 rooms, survive 8:

| seeds | party | survive 8 rooms | wipes by room 12 | fights/game | rounds median, p90 | fights in 2-6 rounds (1 round, 7+) | foes/fight median | potions/game | deaths/game |
|---|---|---|---|---|---|---|---|---|---|
| 1-25 before | 2 | 94% | 20 | 2.6 | 2, 5 | 61% (35%, 4%) | 1 | 1.33 | 0.01 |
| | 3 | 95% | 15 | 2.9 | 2, 5 | 65% (29%, 5%) | 1 | 1.96 | 0.12 |
| | 4 | 99% | 6 | 3.4 | 2, 5 | 64% (31%, 6%) | 2 | 2.70 | 0.12 |
| 1-25 after | **2** | **85%** | 29 | 2.5 | 2, 5 | **67%** (29%, 4%) | 1 | 1.46 | 0.04 |
| | **3** | **91%** | 26 | 3.0 | 3, 6 | **70%** (23%, 7%) | 2 | 2.26 | 0.16 |
| | **4** | **92%** | 24 | 3.9 | 3, 7 | **64%** (24%, 12%) | 2 | 3.97 | 0.44 |
| 101-125 before | 2 | 92% | 23 | 3.1 | 2, 4 | 69% (28%, 3%) | 1 | 1.29 | 0.02 |
| (holdout) | 3 | 94% | 13 | 3.5 | 2, 6 | 65% (29%, 6%) | 1 | 2.02 | 0.13 |
| | 4 | 97% | 5 | 3.7 | 2, 5 | 69% (26%, 5%) | 2 | 2.90 | 0.15 |
| 101-125 after | 2 | 82% | 35 | 3.2 | 2, 5 | 69% (27%, 4%) | 1 | 1.44 | 0.03 |
| (holdout) | 3 | 96% | 14 | 3.6 | 3, 5 | 70% (25%, 5%) | 2 | 2.55 | 0.12 |
| | 4 | 95% | 15 | 4.3 | 3, 7 | 61% (27%, 12%) | 2 | 3.98 | 0.41 |

All sizes, seeds 1-25: survive 96% → 89%, median fight 2 → 3 rounds, 2-6 rounds 63% → 67%,
early wipes (depth 1-2) 4 → 9 in 300 games. Holdout: 94% → 91%, median 2 → 2 (3 for 3 and 4
heroes), 68% → 67%, early wipes 3 → 8. On seeds 1-75 (900 games, the set the values were
picked on) 86 / 93 / 93%, median 3 rounds overall (2 / 3 / 3 by size), 67 / 68 / 64% in 2-6
rounds, early wipes 20 (6.7 in 300).

How it was found (about 60 tries, 25 or 75 seeds each): a share only moves a group where the
party's budget crosses a creature's XP, so most values change nothing (0.75-0.83 from depth 2
buy the same groups; 0.9-1.3 from depth 5 the same for 2 heroes). 1.33 from depth 5 is the most
that still buys a pair one CR 1/2 creature (199.5 of 200 XP) while three heroes get three and
four get four; 0.9 from depth 2 instead of 0.75 doubled early wipes for 3 heroes. Lower shares
(2/3 from depth 2) gave pairs 92% but left fours at 97-99%; `max_group` 5 lifted fours' 2-6
round share to 66-67% but their survival to 95-98%; a higher CR cap gave bigger parties lone
strong creatures and shorter fights (median 2); `max_per_character` 1 made every size easier.

What the data can't do:

- **A pair's median fight stays at 2 rounds.** Two heroes' budget buys one or two creatures
  before depth 5, and one creature in sight of a caster and a Rogue is usually down before it
  acts (a lone creature ends in round 1 about half the time, for every party size). More
  creatures for pairs cost them 5-15 points of survival. The overall median is 3.
- **Four heroes trade length for danger.** Threatening four level-1 heroes takes packs of 5-6
  (Bandits with crossbows, rats, Giant Bats), and packs run long: 12% of their fights go 7+
  rounds, so 2-6 rounds is 61-64% (the target is 65%). Capping groups at 5 fixes the length
  and makes fours safe again (95-98%). Mixed groups (a leader and a few weak ones, the SRD's
  mixed monster groups) or creatures that flee when their pack breaks are the levers, in code.
- **Survival moves 3-5 points between seed sets** (82-86% for pairs, 91-96% for threes): 100
  games per size is a ±3 point measurement, so the 85-92% target is met on the tuning seeds and
  near it on the holdout.

### Levels (M4)

Roadmap M4 "XP and levels 1-5": SRD 5.2.1 thresholds, fixed Hit Points, the Proficiency Bonus and
a class feature or two per level (docs/DATA.md, Levels). The question for balance: how fast should
a party level, and are fights still fair at levels 2-5? Measured with
`scripts/playtest.sh --rooms=20 --survive=16` (a delve twice as deep as G3's), seeds 1-25 for
tuning (300 games per row), 101-125 to check. The only number tuned is `advancement.xp_multiplier`.

**The SRD's own XP is a campaign's pace.** A party that shares each creature's XP (the SRD's
numbers; the budget per character is built for exactly that) earns about 120 XP per hero in 20
rooms: level 2 needs 300. One in a hundred games saw a level-up. A delve is one evening, so the
award is scaled:

| xp_multiplier | survive 16 rooms (2 / 3 / 4 heroes, all) | level at room 16: median, share at 3+ (all) | level-ups / game |
|#### Encounters at higher levels (after levels and doors)

The SRD 5.2.1 Gameplay Toolbox (*Combat Encounter Difficulty*, checked at rules.omnisgm.com in
December 2026) asks for three things the depth cap alone couldn't give a level 4-5 party: *Step 3*,
"spend as much of your XP budget as you can without going over"; *Troubleshooting, Powerful
Creatures*, a creature whose CR is above the party's level "might deal enough damage with a single
action to take out one or more characters" (so the cap may rise with the level, staying below it);
and *Combat Encounters, Mixed Monster Groups* ("a diverse force is more powerful") with
*Troubleshooting, Number of Stat Blocks* (two or three at most). In `balance.json` `encounters`
(docs/DATA.md, Monsters): `max_cr_by_level` (a room's cap is the higher of the depth's and the
level's: 1/8, 1/4, 1/2, 1, 2 for levels 1-5), `min_spend_by_level` (from level 4 the kind picked
must spend 35% / 45% of the budget as a group), `leaders` (from level 4, half the monster rooms
that aren't breathers: the strongest kind within half the budget, minions of a weaker kind for the
rest), and two Emberdeep shares, `share_by_level` (0.8 at level 2, the hardest step) and
`share_by_party_size` (0.85 for two heroes). The party's level is its lowest living hero's.

Measured on the integrated build (character creation by hand, mouse, levels, doors and stairs),
`scripts/playtest.sh --rooms=20 --survive=16` and the default 12-room run, 25 seeds × every mix:

| | survive 16 rooms (2 / 3 / 4) | survive 8 rooms (2 / 3 / 4) |
|---|---|---|
| levels' own branch (before doors) | 61 / 67 / 87% | 91 / 94 / 93% |
| integrated, before (seeds 1-25) | 63 / 73 / 84% | 88 / 91 / 95% |
| **integrated, after (seeds 1-25)** | **64 / 72 / 87%** | **90 / 90 / 96%** |
| integrated, before (holdout 101-125) | 49 / 72 / 79% | 77 / 91 / 94% |
| **integrated, after (holdout 101-125)** | **60 / 69 / 81%** | **96 / 94 / 93%** |

Fights by the party's level when they start (seeds 1-25, 20 rooms):

| party level | before: fights, 1 round, downs/fight | after: fights, 1 round, downs/fight |
|---|---|---|
| 1 | 460, 23%, 0.75 | 479, 23%, 0.71 |
| 2 | 421, 17%, 0.99 | 438, 18%, 0.82 |
| 3 | 617, 21%, 0.59 | 635, 21%, 0.54 |
| 4 | 542, 36%, 0.22 | 370, 20%, 0.51 |
| 5 | 55, 35%, 0.09 | 124, 22%, 0.52 |

Holdout 101-125 after: downs/fight 0.52 / 0.75 / 0.50 / 0.41 / 0.62 and one-round fights 27 / 21 /
27 / 17 / 16% at levels 1-5 (before: 0.62 / 0.97 / 0.52 / 0.23 / 0.12, and 32-37% at levels 4-5).
No level is trivial any more (one-round fights at most 23% at every level on seeds 1-25), and levels
3-5 cost about half a down per fight; level 2 is still the hardest step but less so (0.82, was 0.99).
Fights also pay more, so parties level a little faster (party XP per game 9,900 → 12,800,
level-ups 7.0 → 7.3).

What was tried on seeds 1-25 (and 26-50 where the difference was small):

| variant | survive 16 (2 / 3 / 4) | downs/fight at level 2 / 3 / 4 / 5 |
|---|---|---|
| CR cap by level only (1/8, 1/2, 1, 2, 2) | 61 / 73 / 88% | 0.92 / 0.56 / 0.41 / 0.34 (L5: 37% one-round) |
| + spend at least half the budget at every level | 51 / 63 / 70% | 1.12 / 0.74 / 0.87 / 0.57 |
| + leaders from level 3 | 44 / 55 / 70% | 1.12 / 0.80 / 0.83 / 0.59 |
| cap by level + spend 40 / 50% at levels 4 / 5 + leaders from 4 | 61 / 70 / 84% | 0.92 / 0.56 / 0.76 / 0.57 |
| the same, level 2 × 0.7, level 3 × 0.9 | 63 / 74 / 84% | 0.70 / 0.59 / 0.78 / 0.61 |
| **shipped**: cap 1/8, 1/4, 1/2, 1, 2; spend 35 / 45%; leaders from 4; level 2 × 0.8; 2 heroes × 0.85 | **64 / 72 / 87%** | **0.82 / 0.54 / 0.51 / 0.52** |

A higher CR cap at level 2 (1/2) made level 2 slightly *easier* (fewer, bigger creatures) but
pushed 4-hero parties past 97% in the first 8 rooms; the gentler caps keep the strongest creatures
(CR 2: Ogre, Ghast, Gelatinous Cube) for level 5. Seed-to-seed noise is large: the same data on
seeds 26-50 moves a column by up to 10 points, so differences under about 5 points are noise.

Open: 4-hero parties survive the first 8 rooms more often than the 85-93% aimed at (96% here, 95%
before); nothing in the encounter data moves it without costing them the 16-room column (more
budget for 4 heroes made more fights, more XP and the same 98%). The bot is the likely limit: it
never retreats and plays every hero alike.

---|---|---|---|
| 0 (no levels; the same games as before levels) | 46 / 41 / 55%, 47% | 1, 0% | 0 |
| 6 | 50 / 49 / 76%, 58% | 2, 42% | 3.8 |
| 8 | 54 / 51 / 77%, 61% | 3, 62% | 4.9 |
| 10 | 55 / 58 / 81%, 65% | 3, 71% (3 heroes 69%, 4 heroes 78%) | 5.6 |
| **12 (shipped)** | **61 / 67 / 87%, 72%** | **3, 81% (3 heroes 79%, 4 heroes 85%)** | 6.6 |
| 12, holdout seeds 101-125 | 51 / 75 / 83%, 70% (no levels: 41 / 43 / 49%, 44%) | 4, 96% | 7.3 |

At 12 a party is level 2 near room 6, 3 near room 11 and 4 near room 17 (a level every two fights
or so); of the parties that open room 20, the median is level 4 and 97% are level 3 or more. Survival to room 16 rises from
47% to 72% (holdout 44% → 70%): levels are the "way to get stronger" the deeper rooms assumed (their
budgets already followed `party_levels()`), so the wall at depths 5-7 that ended most delves before
is now where a party at level 2-3 meets it. The first 8 rooms change little: `scripts/playtest.sh`
(12 rooms) gives 91 / 94 / 93% surviving 8 (0.5.0: 85 / 91 / 92%), because most parties are still
level 1-2 there.

**Fights by the party's level when they start** (seeds 1-25, multiplier 12):

| party level | fights | rounds median | 1 round | 2-6 rounds | downs/fight | wiping fights |
|---|---|---|---|---|---|---|
| 1 | 457 | 3 | 23% | 68% | 0.85 | 24 |
| 2 | 432 | 4 | 16% | 57% | 1.14 | 36 |
| 3 | 556 | 3 | 24% | 61% | 0.43 | 21 |
| 4 | 405 | 2 | 28% | 60% | 0.29 | 8 |
| 5 | 136 | 2 | 41% | 58% | 0.06 | 0 |

Levels 1-3 are fair (level 2 is the hardest: the Moderate band from depth 5 arrives with it).
**From level 4 fights get easy**: the XP budget per character keeps growing (375 Moderate at 4,
750 at 5), but a room's creatures are capped by depth (CR 1/2 until depth 10, CR 1 until 20) and
by count (2 per hero, 6 in all), so the budget can't be spent. Data alone doesn't fix it; tried at
multiplier 12 (seeds 1-25):

| variant | survive 16 | downs/fight at level 2 / 4 / 5 |
|---|---|---|
| shipped | 72% | 1.14 / 0.29 / 0.06 |
| `max_per_character` 3, `max_group` 8 | 55% | 1.41 / 0.38 / 0.26 |
| `max_cr_per_depth` 0.125 (CR 1 from depth 7) | 69% | 1.02 / 0.27 / 0.17 |
| both, CR per depth 0.11 | 55% | 1.42 / 0.37 / 0.17 |

Bigger groups make level 2 the killer (the lowest level meets them first) long before they
trouble level 4-5. The fix needed code: [Encounters at higher levels](#encounters-at-higher-levels-after-levels-and-doors) below.

The class features are used: per game, Action Surges 1.4, Divine Sparks 1.3 (the bot heals a
dying or badly hurt ally in reach before attacking), Steady Aims 5.8 (the Rogue aims whenever it
can shoot or strike from where it stands), Uncanny Dodges 0.2 (few Rogues reach level 5). The bot
doesn't Dash or take Cunning Action's Disengage (it never steps away from a foe).

### Whole runs (0.10.0)

0.10.0 gives a delve a length and an end ([HOW_IT_WORKS.md](HOW_IT_WORKS.md#what-ends-a-run-0100)):
Short 2, Standard 3, Long 5 levels, the last one holding the lair. Pass criteria (ROADMAP 0.10.0),
judged with `scripts/playtest.sh --runs=standard --seeds=50 --sizes=3,4` (400 runs, every class
mix, the world picked from the seed, the sensible bot also resting in havens):

| Party | Runs | Won | Lair reached | Rooms, all runs (median, 25-40) | Rooms, won runs (median, 25-40) | Lair fight rounds (median, 3-8) |
|---|---|---|---|---|---|---|
| 3 heroes | 200 | 37 % | 44 % | 30 (60 %) | 32 (92 %) | 5 (85 %) |
| 4 heroes | 200 | 54 % | 59 % | 35 (68 %) | 35 (91 %) | 6 (78 %) |
| all | 400 | 46 % | 51 % | 33 (64 %) | 34 (91 %) | 6 (81 %) |

By dread creature (lair fights won / fought): Green Hag 31/41, Wight 63/68, Winter Wolf 44/48,
Hobgoblin Captain 45/48. Most runs that are lost end on the way down (the lair is reached in 51 %
and won in 89 % of those), so a win is earned over the whole delve; the lair is its climax, not
its gate. The rooms of all runs include the early wipes (as few as 3); a run that reaches the end
opens 25-40 rooms nine times in ten.

Tuning (dungeon.json `goal`, every row 400 runs on seeds 1-50):

| Escort | Won | Lair won | Lair rounds (median, 3-8) |
|---|---|---|---|
| any kind the lair names (weak ones: goblins, skeletons, wolves), at most `max_group` - 1 = 3, budget High x 1.0-2.0 | 49 % | 93 % | 5 (89 %) |
| stronger kinds named (CR 1/2-1), the strongest picked, at most 4 | 46 % | 88 % | 7 (67 %) |
| the same, at most 5 | 44 % | 88 % | 8 (56 %) |
| the same, at most 3 | 48 % | 91 % | 6 (76 %) |
| **stronger kinds named, picked evenly, at most 4, High x 1.0 (shipped)** | **46 %** | **89 %** | **6 (81 %)** |

The budget hardly matters: by the lair the party is level 5 (the XP multiplier of 12), whose High
budget buys far more than four creatures, so `escort_max` and the kinds decide. A bigger escort
makes the lair fight longer before it makes it deadlier. Short runs (seeds 1-50, 400 runs): won
58 % (3 heroes 48 %, 4 heroes 68 %), 24 rooms, lair fights 7 rounds; their lair comes at party
level 3-4. Long runs (seeds 1-10, 80 runs): won 22 %, 42 rooms, the lair always won: five levels
of the deep wear a party down more than any lair. Left for the owner and T4's difficulty presets:
whether Long should be easier on the way down.

Not modelled yet in the lair creatures (their `_srd` says so): the Green Hag's spells
(Invisibility, Ray of Sickness), the Wight's Life Drain, the Winter Wolf's Cold Breath and the
Hobgoblin Captain's Aura of Authority. The Winter Wolf without its breath is the weakest of the
four, which its pack's Pack Tactics makes up for in part.

---

## 2. GM principles, and how each maps to Emberdeep

Distilled from the sources in section 6, in our own words. "Where" says which part of Emberdeep
would carry it: the GM **prompt**, the **STATE** block the GM reads, the **engine**
(`GameState`), or **data** files.

| # | Principle | Learned from | What it means here | Where |
|---|---|---|---|---|
| P1 | **Roll only when both outcomes are interesting.** Skip trivial or no-stakes rolls. | Fate Core SRD ("what to do during play"), Lazy GM's Resource Document (improvising), Cairn ("information") | The GM asks for fewer, better checks; obvious things are simply told. | prompt |
| P2 | **Failure moves the story.** Fail forward: a cost, a complication, a new lead; the hero stays competent. | Fate Core SRD (succeed at a cost, blame the circumstances) | `check_result` failures change the situation instead of "nothing happens". | prompt |
| P3 | **Telegraph danger, then let it bite.** Threats should be visible and fair; traps sparing and never undetectable. | Cairn (danger), Dungeon World (show signs of an approaching threat), SRD 5.2.1 Gameplay Toolbox (traps) | The GM is told which creatures are asleep and hints at them; future traps always have a sign. | STATE + prompt; engine for traps later |
| P4 | **Give every monster life.** Each has an instinct, a look, marks it leaves on its home. | Dungeon World (monsters chapter, GM principles) | Monster `instinct` in data and STATE; creatures act on it in narration. | data + STATE |
| P5 | **Name every person** and keep the names. | Dungeon World (GM principles), Lazy GM (NPCs: a name, a link, an archetype) | Settings ship a few named NPCs; later the world memory stores names the GM invents. | data; memory later |
| P6 | **Locations are a title plus a few striking features.** | Lazy GM (fantastic locations) | Each room kind gets a name and sensory lines; the GM gives one sight, one other sense, one hook. | data + prompt |
| P7 | **Secrets and clues, not plots.** Keep a short list of abstract truths and reveal them wherever they fit. | Lazy GM (secrets and clues) | Each setting has ~6 `secrets`; STATE can carry unrevealed ones for the GM to drop into any room. | data + STATE |
| P8 | **Threats advance off-screen.** A danger has an impulse and a few grim portents leading to its doom; or a clock that fills. | Dungeon World (fronts, think offscreen), Blades in the Dark SRD (progress clocks) | A delve-level clock the engine fills (doors opened, noise, rounds); each step is a portent the GM narrates. | engine + data + prompt |
| P9 | **Portray a fantastic world; embrace the fantastic.** | Dungeon World (agenda, principles) | Mystic rules shown in the world, not explained. The tone section of the prompt. | prompt + data |
| P10 | **Begin and end with the fiction; never name your move.** | Dungeon World | No jargon in narration (already in the prompt); engine results narrated as events. | prompt (kept) |
| P11 | **Address the characters by name.** | Dungeon World | Narration uses hero names from STATE. | prompt |
| P12 | **Offer clear choices when players are unsure.** | Cairn (choice) | When the party dithers, end narration on a fork between two things in view. | prompt |
| P13 | **Creatures have attitudes, not just hit points.** A quick reaction roll decides how an unsure creature greets you. | Cairn (reaction roll; a long-standing generic tabletop mechanic) | Talkative creatures (goblin, orc) roll a 2d6 attitude when they wake; hostile ones fight, others talk first. | engine + STATE |
| P14 | **Treasure belongs to its place** and lures heroes into risk; riches at a price. | Cairn (treasure), Dungeon World (dungeon moves) | `place_item` names tie to the room and its people; setting item lists do the same. | prompt + data |
| P15 | **Alternate tense and calm; keep a brisk pace.** | Lazy GM (running the game), Fate Core SRD (scenes: cut in late, out early) | `combat_over` is a breath; havens; short narration; skip dull rolls. | prompt + data |
| P16 | **Keep fights readable.** Few creatures per hero, two or three kinds at once, a swarm instead of many tiny ones. | SRD 5.2.1 Gameplay Toolbox (combat encounters, troubleshooting) | Check `_populate_room` and GM spawns against roughly two creatures per hero and at most two kinds. | engine + data |
| P17 | **A strong start.** Open with something happening. | Lazy GM (strong start), Fate Core SRD (start scenes with something happening) | The entrance narration hints at motion behind a door; the setting's entrance lines do this. | data + prompt |
| P18 | **The world is the players' to discover; the map has blanks.** | Dungeon World (draw maps, leave blanks; the world) | Already true: the dungeon grows as doors open. Let the GM tag unexplored doors with hints (MAP_GENERATION roadmap). | engine (planned) |
| P19 | **Sites are a theme plus a domain** (a haunted barrow, a corrupted mine). | Ironsworn: Delve (site themes and domains; CC-BY text) | Settings are the "domain"; depth or region can add a theme. Region data can use the same two-part idea. | data |

---

## 3. Recommendations, ranked

Ranked by impact for effort. **QW** marks a quick win: under an hour, no new systems, low risk.

Status (0.4): **done** 1, 2, 3, 4, 7, and 6 (secrets, with `reveal_secret`); 5 half done (the
door's log line names the room the world's way; the heading in the log is UI work). Since 0.4:
8 (the threat clock and portents; raising the stakes at the end of the clock is still open) and 14
(the GM eval harness checks names, senses, creatures, numbers and gore;
[AI_GAME_MASTER.md](AI_GAME_MASTER.md#eval-harness)). Open: 9-13, 15.
How each is wired: [settings/README.md](settings/README.md#wiring-done-in-04-except-where-noted).

| Rank | Change | Principles | Impact | Effort | QW | Where |
|---|---|---|---|---|---|---|
| 1 | **Apply the prompt change in section 5**: tone line, roll only when it matters, failure moves the story, one sight / one sense / one hook, hero names, creature wants, a breath after fights. | P1 P2 P6 P11 P12 P14 P15 | high | tiny | **QW** | `gm_system.md` |
| 2 | **Tell the GM who is asleep**: add `asleep`/`awake` to each creature in `_room_facts()` (`"Goblin Warrior (unhurt, asleep)"`). The GM can then telegraph instead of surprise. | P3 | high | tiny | **QW** | `game_state.gd` |
| 3 | **Settings into the offline storyteller**: pick room lines from a setting by the room's RNG (`rng_for`), name monsters by flavor. The offline mode, the fallback and the tests all get the tone for free. | P6 P17 | high | small | **QW** | `offline_provider.gd` + data |
| 4 | **Monster instincts in STATE**: add `instinct` (from the setting, or a default per monster key) to each creature line the GM sees. | P4 P13 | high | small | **QW** | data + `_room_facts()` |
| 5 | **Room names in the log**: when a door opens, log the setting's room name as a heading before the GM's text. | P6 | medium | small | **QW** | UI (`main.gd`) + data |
| 6 | **Secrets**: STATE carries 2-3 unrevealed secrets from the setting; the GM may weave one in (narration or `place_item`); the engine marks it revealed when the GM's reply has a `reveal_secret` action. Needs a schema entry, validation and a test (CLAUDE.md rules for new GM actions). | P7 | high | medium | | engine + schema + data |
| 7 | **Choose a setting per delve** (menu, save, snapshot), and append its `gm_tone` and `blurb` to the system prompt. | P9 | high | medium | | menu, `SaveGame`, `GameMaster` |
| 8 | **Threat clock with portents**: a 0-6 clock that the engine fills (every N doors opened, loud failures, long fights). At 2, 4, 6 the GM gets a `portent` event with the setting's next portent; at 6 the engine raises the stakes (an awake group spawns, within the existing spawn limits). | P8 | high | medium | | engine + data + prompt |
| 9 | **Reaction roll for talkers**: when a creature with `talks: true` wakes, the engine rolls 2d6 for its attitude (hostile / wary / curious / kind / helpful); only hostile ones start combat at once, the rest give the GM a chance to parley. | P13 | high | medium | | engine + data + prompt |
| 10 | **Encounter sanity check**: cap a room's group at about two creatures per conscious hero and two kinds (`balance.json`), matching the SRD toolbox advice. | P16 | medium | small | | `_populate_room` + balance |
| 11 | **Havens**: mark some room kinds per setting as `haven: true`; when short rests exist, rests are only safe there, and the narration warms up. | P15 | medium | small now, more with rests | | data, then rests |
| 12 | **Boasts and riddles**: let players "boast" before a deed (stored in world memory, mentioned on success or failure) and let some creatures accept a riddle contest (a check instead of combat). Strong fit for Hearthmere and the Saltmill. | P9 P13 | medium | medium | | engine + prompt |
| 13 | **Door hints**: the GM can tag an unexplored door ("cold air and singing") that biases the room kind behind it (already on the MAP_GENERATION roadmap). | P8 P18 | medium | medium | | generator + schema |
| 14 | **Eval fixtures for tone**: add checks to the planned eval harness: uses a hero's name, gives a non-visual sense, mentions every creature, no numbers, no gore words, at most 4 sentences. | all | medium | medium | | tests / tools |
| 15 | **Traps done fairly**: when traps come, each has a visible sign and a Perception/Investigation reveal, per the SRD toolbox's advice to use them sparingly and never make them undetectable. | P3 | medium | large | **done** (doors: passive Perception, a search, the GM gives a sign of a trap it sets) | engine + data |

---

## 4. Worldbuilding principles

What the open guides and the old stories agree on, turned into rules for writing an Emberdeep
world (each setting in [settings/](settings/README.md) follows them).

1. **Start with a place people love and a reason it is in danger.** A town, a hall, a village above
   the dungeon gives the heroes a home to fight for, and gives the cozy half of the tone somewhere
   to live. (Fate Core's game creation starts from setting and the issues that press on it.)
2. **Two pressures: one now, one coming.** A present trouble (the raids, the rising water) and a
   looming one (the cauldron's dead walking up). Fate Core calls these current and impending
   issues; Dungeon World's fronts give the looming one portents.
3. **The dungeon has a purpose.** Somebody built each part for something; what happened since is
   written on it. "Old" lives here.
4. **Show the threat by its marks**, not its name: burnt fields, empty lamp hooks, claw marks on
   the inside of a door. (Dungeon World: fronts appear on the map as their effects.)
5. **Few names, used often.** Three people, each with a want, a fear and a voice, beat thirty with
   biographies. (Lazy GM: name, link, archetype; Dungeon World: name every person.)
6. **Rules of the otherworld.** Folklore's power is its taboos: do not eat the food, do not open
   the third door, give salt and you are a guest. One or two such rules per world make it mystic
   and give players something clever to do. (From the folk tales themselves: the Mabinogion's
   forbidden door at Gwales; the many food taboos in Yeats's collection.)
7. **Words with power.** Songs, names, origins, riddles and boasts are tools in old stories (the
   Kalevala's singing contest; healing that needs iron's origin-tale; goblins who flee a rhyme).
   They give non-fighting heroes a way to win.
8. **Secrets, not a plot.** Write down truths about the world, not the order they come out.
   (Lazy GM.) The players' path through the doors decides the order.
9. **Leave blanks.** The world grows as it is played; write what you need for the first delve and
   let the GM and the players fill the rest. (Dungeon World.)
10. **A site is a domain plus a theme.** Mine plus flooded, barrow plus haunted, hill plus
    enchanted. It is a quick way to vary rooms inside one world. (Ironsworn: Delve.)
11. **Borrow motifs, not text.** Folk motifs (a cauldron of rebirth, a guiding thread, a mill
    that grinds plenty) are shared human heritage. Take the motif from a public-domain source,
    cite it, and write every sentence fresh. Avoid motifs that are a modern author's signature
    (for example, a named, trademarked kind of creature from a recent novel or game).

---

## 5. Changes to the GM prompt (applied in 0.4)

Applied to `gm_system.md` together with recommendation 2 (sleep in STATE), with the extra lines
that STATE's new fields and `reveal_secret` need. Still to do: check the narration with a Local
LLM and with Claude on a few seeds, because small models may follow "one sight, one sense, one
hook" too literally. The diff as proposed:

A proposed diff of `game/data/prompts/gm_system.md`. It changes only tone and craft; every rule
about who decides what, the schema and the actions stays as it is. It applies cleanly to the
current file (`git apply --check` passed). Line 3 of the `room_revealed` change ("if a creature is
asleep") works best together with recommendation 2, which puts sleep in STATE; without it the GM
simply sees no sleeping creatures. Apply it, then check the narration with a Local LLM and with
Claude on a few seeds before merging, because small models may follow "one sight, one sense, one
hook" too literally.

```diff
--- a/game/data/prompts/gm_system.md
+++ b/game/data/prompts/gm_system.md
@@ -1,4 +1,4 @@
-You are the game master of Emberdeep, a dark-fantasy dungeon crawl played with fifth-edition-style rules (SRD 5.2.1). One to six heroes explore a dungeon that the game engine builds room by room as they open doors.
+You are the game master of Emberdeep, a folk-tale dungeon crawl played with fifth-edition-style rules (SRD 5.2.1). One to six heroes explore a dungeon that the game engine builds room by room as they open doors.
 
 ## Who decides what
 
@@ -9,23 +9,28 @@
 - The STATE block is authoritative. If your memory of the story disagrees with STATE, STATE wins.
 - Each hero in STATE has a `condition`: ok, dying, unconscious and stable, or dead. Narrate it truthfully; only the engine changes it.
 - When the outcome of something a hero tries is uncertain and matters, ask for an ability check instead of deciding. The engine rolls it and sends you the result as a new event. Narrate success or failure then.
+- Ask for a check only when both success and failure would be interesting. If failure would change nothing, let the hero succeed. If a hero looks at or asks about something plainly there, just tell them; save checks for what is hidden, risky or contested.
 
 ## Each turn
 
 You receive STATE (JSON: party, the acting hero's location and what is in it, recent log) and one EVENT:
 
-- `room_revealed`: a door was opened. Describe the new area in 2-4 sentences using its `kind`, size, `creatures` and `items`. Mention every creature and item listed, and nothing that contradicts the list.
+- `room_revealed`: a door was opened. Describe the new area in 2-4 sentences using its `kind`, size, `creatures` and `items`. Mention every creature and item listed, and nothing that contradicts the list. Give one thing seen, one other sense (sound, smell, cold, touch) and one detail worth poking at. If a creature is asleep, let the party notice it before it notices them. Deeper rooms (higher `depth`) feel older, colder and stranger.
 - `player_action`: a player typed something their hero says or does. Respond as the world and its creatures would. Ask for a check when the outcome is uncertain.
-- `check_result`: the result of a check you asked for. Narrate the consequence in 1-3 sentences.
-- `combat_over`: the fight ended. One or two sentences of aftermath.
+- `check_result`: the result of a check you asked for. Narrate the consequence in 1-3 sentences. A failure changes the situation (a cost, a noise, a new danger, a different way forward); it is never a dead end, and the hero stays competent.
+- `combat_over`: the fight ended. One or two sentences of aftermath. Let the quiet be a breath: a small warm or odd detail after the danger.
 
 Reply with JSON only, matching the schema: `narration` plus a list of `actions`. Every action object has all fields; put "" or 0 in fields that do not apply.
 
 - `ability_check`: for a skill check, set `skill` to one of the allowed skill ids and leave `ability` empty; the engine uses the skill's ability and adds the acting hero's proficiency bonus if they are trained. For a plain ability check, leave `skill` empty and set `ability` (str, dex, con, int, wis, cha). Also set `dc` (5 very easy, 10 easy, 15 medium, 20 hard, 25 very hard), `mode` ("normal", "advantage" or "disadvantage") and `reason` (a few words). Use a normal roll by default. Grant advantage or disadvantage only when the fiction clearly calls for it, and explain why in `reason`.
 - `spawn_monster`: `monster` (one of `allowed_monsters`), `count` (1-3). Use rarely: only when the story clearly calls for it, such as a noisy failure or an alarm. The engine may refuse.
-- `place_item`: `item` (short name, e.g. "a bloodstained letter"). For clues and flavor; the engine places it in the room. An item named exactly "a potion of healing" is a real potion the heroes can drink: place one only as a rare reward.
+- `place_item`: `item` (short name, e.g. "a bloodstained letter"). For clues and flavor; the engine places it in the room. Tie it to the place and who lived there. An item named exactly "a potion of healing" is a real potion the heroes can drink: place one only as a rare reward.
 - Use an empty `actions` list when nothing mechanical happens. Most turns need no actions.
 
 ## Style
 
-Second person, present tense, addressed to the party ("You see..."). Vivid but brief: 1-4 sentences. No lists, no headings, no game jargon in narration. Leave choices to the players: never decide what a hero thinks, feels or does next. Keep a consistent tone: grim, mysterious, with small moments of warmth and humor. Creatures can talk, bargain, flee or lie when that fits them.
+Second person, present tense, addressed to the party ("You see..."). Vivid but brief: 1-4 sentences. No lists, no headings, no game jargon in narration. Use heroes' names from STATE when one of them acts. Leave choices to the players: never decide what a hero thinks, feels or does next. When the party seems unsure, end on a clear choice between two things in view.
+
+Tone: cozy, old, mystic, fun, but grim at times. Cozy: small comforts and homely details (bread, lamplight, a song from above). Old: the place has a history; things were made by someone, for something. Mystic: show strange rules, never explain them. Fun: wit, odd creatures, a joke the world plays. Grim at times: danger is real and losses matter, but violence stays at tabletop level, never gore. Most rooms carry one warm or odd detail; save real dread for the deep, the dying and the dead.
+
+Creatures want things. Give each one a want that fits it and show it in what it does. Creatures can talk, bargain, flee or lie when that fits them. Name anyone who speaks, and keep using that name.
```

When settings are wired (recommendation 7), append the chosen setting's `gm_tone`, `blurb` and
`dungeon` under a `## This world` heading at the end of the prompt, and add the room's setting
name and creature flavor names to STATE (see [settings/README.md](settings/README.md)).

The DESIGN.md "Content and tone" line ("Dark fantasy with warmth and humor") should be updated to
the tone statement above in the same commit that applies this prompt change.

---

## 6. Sources

Every license below was read on the source's own page (or, for Project Gutenberg, the work is a
pre-1929 publication whose authors and translators died long ago). "Used" means ideas only, in
our own words, unless it says otherwise. No text was copied from any of them into the game or
these docs, apart from short titles and proper names.

### Game-master and worldbuilding guides

| Title | Author | URL | License | What we used |
|---|---|---|---|---|
| System Reference Document 5.2.1, "Gameplay Toolbox" | Wizards of the Coast | https://www.dndbeyond.com/srd | CC-BY-4.0 | encounter troubleshooting (creatures per character, few stat blocks, swarms), traps used sparingly and never undetectable, fear as the Frightened condition. Also the rules base of the whole game. |
| The Lazy GM's Resource Document | Michael E. Shea (SlyFlourish.com) | https://slyflourish.com/lazy_gm_resource_document.html | CC-BY-4.0 | the eight prep steps (strong start, secrets and clues, fantastic locations as a title plus features, NPCs as name/link/archetype), pacing (alternate tense and calm), skip rolls that do not matter |
| Dungeon World (text, via the HTML SRD) | Sage LaTorra and Adam Koebel (Sage Kobold Productions); HTML SRD by Andrew Codispoti | https://acodispo.github.io/Dungeon-World-HTML-SRD/gm/basics | CC-BY-3.0 | GM agenda and principles (leave blanks, give every monster life, name every person, address the characters, think offscreen, begin and end with the fiction), dungeon moves, fronts with impulses, grim portents and impending doom, monster instincts, showing threats on the map by their marks |
| Fate Core System SRD | Evil Hat Productions | https://fate-srd.com/fate-core/what-do-during-play | CC-BY-3.0 | roll only when both outcomes are interesting, succeed at a cost, failure without dead ends, scenes that start with something happening and end early, game creation from setting, scale and current/impending issues |
| Cairn (first edition SRD) | Yochai Gal | https://cairnrpg.com/first-edition/cairn-srd/ | CC-BY-SA-4.0 | Warden principles (free information, telegraphed danger, treasure tied to place, clear choices), the 2d6 reaction-roll idea. **No text copied**, so share-alike does not apply to our files (see LEGAL.md). |
| Blades in the Dark SRD | John Harper (One Seven Design) | https://bladesinthedark.com/node/33 (licensing page) | CC-BY-3.0 (Unported, linked from the licensing page) | progress clocks for dangers that advance; NPCs with a desire and a method; the GM presents and follows rather than owning the story |
| Ironsworn: Delve (theme and domain card text) | Shawn Tomkin | https://tomkinpress.com/pages/licensing | CC-BY-4.0 for the SRD and the Delve theme/domain card text (the full rulebooks are CC-BY-NC-SA, not used) | the idea of a site as a domain plus a theme |

### Public-domain stories (inspiration for the four settings)

| Title | Author / translator | URL | License | What we used |
|---|---|---|---|---|
| The Mabinogion (Pwyll; Branwen) | trans. Lady Charlotte Guest (1838-49) | https://www.gutenberg.org/ebooks/5160 | public domain | cauldron that returns slain men who cannot speak; the eighty-year feast at Gwales ended by opening a forbidden door; white hounds with red ears; a mound where the sitter sees a wonder or takes blows (The Hollow Hill) |
| Fairy and Folk Tales of the Irish Peasantry | ed. W. B. Yeats (1888) | https://www.gutenberg.org/ebooks/33887 | public domain | trooping fairies, changelings, fairy doctors, the otherworld where time runs differently (The Hollow Hill) |
| The Princess and the Goblin | George MacDonald (1872) | https://www.gutenberg.org/ebooks/708 | public domain | goblins who once lived above ground, cannot bear verse or song, have soft feet, keep strange pets and plot to flood the mine; a guiding spun thread (Spindlefell) |
| Kalevala | comp. Elias Lönnrot, trans. John Martin Crawford (1888) | https://www.gutenberg.org/ebooks/5186 | public domain | a mill grinding grain, salt and money, locked in a copper mountain behind nine locks with deep roots; a singing contest that sinks the loser in a swamp; healing that needs iron's origin-tale; a mother raking her son from the river of the dead; a pike-bone harp (The Saltmill) |
| Beowulf | trans. Francis B. Gummere (1910) | https://www.gutenberg.org/ebooks/981 | public domain | a mead-hall raided from a mere; a fire-lit hall under the water; a giant's sword whose blade melts; a hoard woken by a stolen cup (Hearthmere) |
| The Story of Grettir the Strong | trans. Eiríkr Magnússon and William Morris (1869) | https://www.gutenberg.org/ebooks/12747 | public domain | a barrow with strange fire on a headland; a dead man in a high-seat among horse bones and gold; laying the dead by setting the head at the thigh; a revenant's curse of fearing the dark (Hearthmere) |

Some passages were checked on sacred-texts.com's transcriptions of the same public-domain
translations (Kalevala runes III, IX and X; Grettir chapters XVIII and XXXV).

### Checked and not used

| Title | Why not |
|---|---|
| Principia Apocrypha (Ben Milton, Steven Lumpkin, David Perry) | CC-BY-NC-SA-4.0: non-commercial; we may sell the game |
| Ironsworn and Ironsworn: Delve full rulebooks | CC-BY-NC-SA-4.0 for the full text (only the SRD and card text are CC-BY) |
| The 5E Dungeon Master's Guide / "Basic Rules" | not open (see LEGAL.md) |
| Lord Dunsany's early books (1905-1919), Hope Mirrlees's *Lud-in-the-Mist* (1926) | public domain in the US, but still under copyright in the UK/EU (authors died 1957 and 1978). Their style influenced the tone discussion only; no setting draws on them. |
| Daggerheart SRD GM guide | under the Darrington Press Community Gaming License, not Creative Commons |

---

## 7. Open questions

- Should a delve's setting be chosen by the host, rolled from the seed, or fixed per campaign?
  (Leaning: host picks, default rolled from the seed.)
- Regions by depth (CONTENT_PLAN) and settings overlap. Proposal: a setting *is* the world, and
  its depth bands are its regions; `regions.json` would live inside the setting.
- How visible should portents be? A small "omens" line in the UI would make the threat clock a
  shared tension rather than a GM secret.
- The settings' NPCs are written but nothing places them yet; they need the world-memory work in
  AI_GAME_MASTER.md ("Next").

---

## 8. Research for 1.0 beta

December 2026, for the owner's ask: "get it to version 1.0 beta: figure out what essential features
are missing, improve visuals, audio and controls, and play test", "research the way a great game
like this should look and behave", "a dev mode to explore all the features without playing", and
"research the fifth-edition mechanics". The plan that follows from it is
[ROADMAP.md: Plan to 1.0.0-beta](ROADMAP.md#plan-to-100-beta).

What was read: reviews, developer talks and interviews about well-regarded games of this kind
(Baldur's Gate 3, Solasta, Pathfinder: Wrath of the Righteous, Divinity: Original Sin 2,
Gloomhaven's digital edition, Into the Breach, Darkest Dungeon, Wildermyth, Hades), the Game
Accessibility Guidelines, Valve's Steam Deck review criteria, writing on adaptive music and on
ping systems, and the SRD 5.2.1 itself (as converted at rules.omnisgm.com; dndbeyond.com is blocked
from the machine that did the reading). Sources are in [8.7](#87-sources). We take
**principles, never looks**: no game's art, layout, names, icons or sounds are copied, and the
trademark stays out of game text (CLAUDE.md, [LEGAL.md](LEGAL.md)).

*Version numbers in this section are the first plan's. Since the owner's second list
([section 9](#9-research-for-the-owners-second-list-december-2026)), what is marked 0.9 here is
in 0.10.0, except loot, gold, gear and the peddler (0.11.0); the HUD items are redone in 0.9.0's
redesign; and "regions by depth" became 0.12.0's biomes.*

### 8.1 How Emberdeep looks today (0.6.0)

From `--ui-shots` at 1280x720 (title, game, combat, sheet, settings):

| Looks good | Needs work |
|---|---|
| The title screen and the serif type (IM FELL) already say "old and cozy"; the warm-on-black palette fits the tone | The map is small in the middle of a large black area (one 9x7 room at 32 px fills about a fifth of the window); tokens are tiny recoloured figures that read mostly by colour |
| The tooltip says what a click does and warns about a free swing (a readable, honest UI) | Initiative is a line in the log: no turn order on screen, no "who is next" |
| The banner names whose turn it is and what is left (moves, attack) | Hit chance shows only in the ranged targeting banner; melee odds, a foe's health state and its tricks show nowhere at a glance |
| The character sheet is clear, in plain words, every number explained | Party rows are dense text with three identical red bars; no portraits, no status icons (there are no conditions yet) |
| Dice roller, floaters, light and remembered tiles exist | Hero colours (blue, green, pink, yellow, cyan, orange) are told apart by hue alone; the help line is twelve key pairs |
| Settings explain what leaves the computer | Key rebinding only in `settings.cfg`; glyphs are text ("A", "RB"), not the pad's pictures |
| | Most sounds are generated stand-ins; no UI sounds; music is two loops with no layers |

### 8.2 Principles, with sources, and how each maps to Emberdeep

"Have" is what 0.6.0 already does; "Plan" is the version in [ROADMAP.md](ROADMAP.md#plan-to-100-beta)
that brings the rest.

| # | Principle | Learned from | Emberdeep: have | Emberdeep: plan |
|---|---|---|---|---|
| B1 | **Clarity beats a cool idea.** Keep a mechanic only if it can be shown clearly; cut or redesign what playtesters can't read. | Into the Breach (Subset Games' UI talk: "sacrifice cool ideas for the sake of clarity every time") | the tooltip and banner say what will happen | a rule of the plan: every new mechanic in 0.8 lands with its picture (icon, overlay, tooltip line) or it doesn't land; the dev gallery shows each one |
| B2 | **Show, don't tell.** A short animated preview teaches better than three sentences of text. | Into the Breach (animated weapon tooltips, "the most important decision we made" for its UI) | floaters, projectiles, dice | the dev mode's effect gallery (0.7) doubles as the source of tiny previews in spell and feature tooltips (0.8) |
| B3 | **Telegraph threat before it lands.** Show who will be hit and from where; show where danger will appear. | Into the Breach (enemy intent shown in advance), Hades (spawn rings before enemies arrive), our own P3 | opportunity-attack warning on a path; sleeping creatures are seen first | foe reach and threat squares on hover (0.7); AoE previews that mark allies in the blast (0.8); a growl caption for a creature that wakes out of sight (1.0-beta) |
| B4 | **Show the odds as the numbers really compared.** A percentage on hover; the roll shown as die + modifiers = total against the target, not the bare die beside a DC. | Baldur's Gate 3 (hit chance on hover), Pathfinder: WotR review (criticised: unmodified rolls next to the DC), Solasta review ("I always knew what was happening and why") | odds in the ranged banner; the dice roller shows the d20 | hit chance for every attack and save, the full sum on the dice roller, a "why?" line naming each Advantage/Disadvantage source (0.7); cover and conditions in the same sum (0.8) |
| B5 | **Turn order on screen.** Initiative as a strip, left to right, current one marked. | Baldur's Gate 3 (initiative across the top of the screen) | the log line "Roll for initiative!" and the banner | a turn bar over the map (0.7), with status icons on it (0.8) |
| B6 | **Status in peripheral vision.** Health, resources and conditions readable without looking away from the fight; a pulse when health is low; a free "examine" of a creature. | Hades (HUD at the edge, health bar pulses below a threshold), Baldur's Gate 3 (right-click examine costs no action) | party rows with HP bars | Bloodied (an SRD term) on foes and a low-HP pulse (0.7); status icons on tokens, rows and turn bar, and an examine panel (0.8) |
| B7 | **Physical, fair dice the player watches.** Seeing the roll and the modifiers applied is part of the thrill. | Baldur's Gate 3 review (skill-check rolls "often pleasing"), our pillar "fair dice" | the d20 tumbles and lands, crit/fumble flair | saves, spell attacks and concentration on the roller too (0.8) |
| B8 | **Every hit gets distinct feedback, picture and sound together.** | Hades (each hit distinct; layered sound-and-picture feedback) | hits, misses, crits, heals, doors, turns | per damage type and per condition (0.8); stand-in sounds for all of them (0.7 for the top ten, 1.0-beta for the rest) |
| B9 | **One identity, every system pushing it.** A strong, narrow identity widened its audience. Limited palette with one dominant hue per area, warm parchment cast, a touch of cuteness so grimness doesn't crush. | Darkest Dungeon (design talk: every system says "you're weak, think"; art direction: woodcut ink, warm yellowed palette, a dominant hue per dungeon) | the tone statement, light and dark, the worlds | Emberdeep's identity is "a lamp in a dark place": the light radius, havens and warmth are the systems that carry it. A dominant hue per world in the stand-in art (1.0-beta); a palette test (0.7) |
| B10 | **A narrator who reacts, and saves its excitement for big moments.** Lines chosen to fit the run's state. | Darkest Dungeon (narrator excited only by big hits and kills), Hades (events picked by run state, e.g. low health) | the AI GM narrates events; offline lines per world | milestone events for the GM (a crit that kills, a hero up from 0 HP, the last foe) and the end-of-run recap (0.9) |
| B11 | **A death or a wipe is never wasted time.** Story moves on across runs; the fallen come back as legend. | Hades (narrative progress tied to each run), Wildermyth (legacy heroes, folklore retold and garbled) | world memory remembers the fallen within a delve | a chronicle of past delves that the next delve's GM can draw on; the end screen (0.9) |
| B12 | **Less waiting in co-op.** Waiting through other turns is the main co-op complaint; let players plan and talk while others act. | Baldur's Gate 3 (shared turns "because you're constantly discussing combos"; review criticised waiting through enemy turns), Divinity: Original Sin 2 (players idle until their turn), Gloomhaven review (AI pauses after you move) | free movement outside fights | fast/instant monster turns and skippable animation (0.7); pings, chat and path previews while waiting (0.9). We keep the SRD's one-creature-at-a-time initiative: it is the tabletop feel |
| B13 | **Talk without a microphone.** One button marks a thing with context; the marker and a voice line reach everyone. | Apex Legends (Respawn tested it by playing with muted mics for a month) | the text box goes to the GM only | context pings (foe: "this one", door: "open here", square: "go here", "help me") and chat between players (0.9) |
| B14 | **Players may split up and react to each other.** | Divinity: Original Sin 2 (each player follows their own lead; the table feel comes from reacting to each other) | free exploration, any hero may talk to the GM | spectate the others when down (0.9) |
| B15 | **Guard against misclicks.** No undo and no confirmation are the reviewers' irritants. | Gloomhaven review (no undo), Wildermyth review (no order confirmation) | click shows the path before it walks; free-swing warning | confirm a click that provokes an opportunity attack, ends the turn with moves and an action left, or catches an ally in an area (0.7/0.8) |
| B16 | **Teach the rules by playing; pop-ups are good.** | Solasta review (the first hours teach the fifth-edition rules), Pathfinder: WotR review (tutorial pop-ups and stacking warnings help) | first-run hints | "why?" on every roll and a glossary from the rules data (0.8); a guided first delve (1.0-beta) |
| B17 | **Let the table pick the challenge.** Story, balanced, brutal, and custom. | Baldur's Gate 3 review (custom difficulty), Wildermyth review (low settings for roleplay, high for a bloody war), Game Accessibility Guidelines (wide choice of difficulty) | one balance | difficulty presets and sliders (0.9) |
| B18 | **Accessibility basics.** Remap every control, all menus with the same input as play, readable default font, no information by colour alone, separate volumes, subtitles, settings remembered, no flicker. On a handheld: glyphs match the device, smallest text at least 9 px at 1280x800 (12 recommended), 30 fps at 800p, text entry with a pad. | Game Accessibility Guidelines (basic level), Steam Deck compatibility criteria | volumes, UI scale, reduce motion, pad everywhere, narration as text | rebinding screen, device glyphs, colour-safe palette with a second cue, font-size test (0.7); captions for important sounds and a checklist pass (1.0-beta) |
| B19 | **Music that follows the game in layers.** Stems that play in sync, added and removed by intensity, location or progress, rather than hard switches. | Game Developer, GDC 2021 "Pure vertical layering" (Spyder examples) | explore/combat crossfade, ambience per room kind | layers per world: base, a tension layer when something wakes nearby, a combat layer; the deep thins the melody (1.0-beta) |
| B20 | **A session has a shape: start, depth, climax, an ending that sums up.** | Hades (after a boss: where you are, what you used, what you got), our G3 step | levels and stairs, but no goal and no end but a wipe | a goal and a lair per world, an end screen with stats from the event stream (0.9) |

### 8.3 Co-op crawler essentials for a 1.0 beta

What a group of friends expects from a co-op crawl before they'd call it a beta, checked against
Emberdeep (sources: the reviews above, [NETWORKING.md](NETWORKING.md), [TESTING.md](TESTING.md)).

| Essential | Why | Emberdeep 0.6.0 | Plan |
|---|---|---|---|
| Save and resume with friends | an evening ends before a delve does | host-only quick save; loading makes every hero local | host saves and autosaves per level; friends rejoin and reclaim their heroes (0.9) |
| Reconnect | Wi-Fi drops; a friend's game crashes | a dropped friend loses the hero and rejoins as a new one | keep the hero 10 minutes, reclaim by name and machine token (0.9) |
| Lobby and ready-up | everyone sees the party, the world and the rules before the first door | join and play at once | lobby with hero cards, world, run length, difficulty, ready (0.9) |
| Chat and pings | not everyone talks on voice; the GM box is for the story | text box to the GM only | chat between players, context pings (0.9) |
| Spectate when dead | a fallen friend shouldn't stare at nothing | the HUD dims the fallen | follow any living hero, still chat and ping (0.9) |
| Run structure | a goal, a climax, an end screen | levels go on until a wipe | goal + lair + end screen + chronicle (0.9) |
| Meta goals | a reason for a second evening | none | a chronicle and legacy titles, cosmetic only (0.9); no power creep, to keep fairness |
| Difficulty options | groups differ | one balance | Story, Standard, Grim + sliders (0.9) |
| Settings coverage | nothing only in a config file | bindings only in `settings.cfg` | rebinding screen (0.7); audit (1.0-beta) |
| Accessibility | B18 | partial | 0.7 and 1.0-beta |
| Performance targets | handhelds and old laptops | budgets on a 300-room map, 1-hour soak flat at ~60 MB | 60 fps on an Intel UHD 630 at 720p, 30 fps worst case on a Steam Deck at 800p, title in under 3 s (1.0-beta) |
| Crash reporting | bugs from friends need logs and a replay | F12 replay, logs kept | after a crash, the next start offers a bug-report zip (1.0-beta); a hosted service (Sentry has a Godot SDK) only if the owner wants an account, opt-in |
| Dev mode | the owner wants to see every feature without playing | `/spawn`, F2-F4, `/doors`, `--ui-shots` | a dev panel for everything (0.7) |

### 8.4 SRD 5.2.1 mechanics: what Emberdeep has, what to add, what to cut

Read in the SRD 5.2.1 (Rules Glossary, Spells, Classes: Cleric and Wizard, Equipment, Magic Items,
Gameplay Toolbox, and the stat blocks of the Zombie, Goblin Warrior, Kobold Warrior, Ghoul and
Bugbear Warrior). Numbers go into `game/data/` with an `_srd` note when each lands, re-read from
the SRD then (as [LEGAL.md](LEGAL.md) asks), never from this table.

**Already in the game (0.6.0):** ability scores and modifiers, Proficiency Bonus, all 18 skills,
checks with Advantage/Disadvantage, attack rolls with critical hits (19-20 for the Champion),
damage dice, AC, Hit Points, initiative (Dexterity breaks ties; Alert; Remarkable Athlete), Speed,
death saving throws, Stabilize (Medicine DC 10), Potion of Healing as a Bonus Action, short rests
with Hit Point Dice, ranged attacks with range and line of sight, Disadvantage at long range or
with a foe within 5 ft, Opportunity Attacks and Reactions, Disengage, Dash, Bonus Actions, the
Search action and passive Perception, Thieves' Tools (locks, traps), five traps with saving throws
(ability modifier only), XP and levels 1-5 with the Ability Score Improvement, point buy and the
standard array, four classes (Second Wind, Action Surge, Improved Critical, Extra Attack; Sneak
Attack, Expertise, Cunning Action, Steady Aim, Uncanny Dodge; Divine Spark; Scholar, Potent
Cantrip), Fire Bolt and Sacred Flame with their Cantrip Upgrade, four species and backgrounds with
their traits and Origin feats, 23 creatures of CR 1/8 to 2, each reduced to one melee and an
optional ranged attack.

**Not in the game:** saving throws for heroes with proficiency, conditions, damage types and
resistances, spell slots and levelled spells, concentration, cover, Help, Grapple and Shove,
Hide, Ready, Influence, long rests, Heroic Inspiration, surprise, Weapon Mastery, Fighting
Styles other than Defense, Divine Order, Turn Undead, subclasses for the Cleric and Wizard,
Arcane Recovery, every creature trait (Pack Tactics, Nimble Escape, Undead Fortitude,
Multiattack, riders), magic items, gold, shops and gear, Exhaustion, light and obscurement rules.

Ranked by fun and impact for the effort, and by how well each shows on a top-down grid:

| Mechanic (SRD 5.2.1) | Fun / impact | Effort | Shows on screen as | Decision |
|---|---|---|---|---|
| Saving throws with class proficiency (Fighter Str/Con, Rogue Dex/Int, Cleric Wis/Cha, Wizard Int/Wis) | needed by everything below | small | the dice roller's sum vs DC; the sheet | **0.8** |
| Damage types; resistance, vulnerability, immunity (from the stat blocks) | Skeletons fear maces, Zombies shrug off poison: choices matter | small | coloured damage numbers, "resisted" floater | **0.8** |
| Conditions: Prone, Poisoned, Frightened, Grappled, Restrained, Incapacitated, Paralyzed, Unconscious, Blinded, Invisible | high: the language every spell and trait speaks | medium (one data-driven engine) | status icons on tokens, rows and the turn bar; one-line rule in tooltips | **0.8**. Charmed, Stunned, Deafened, Petrified: **cut** (nothing in the curated lists causes them) |
| Spell slots + curated levelled spells (below), prepared spells by the class table | very high: the Cleric and the Wizard become themselves | large | spell bar / pad radial, area previews, slot pips | **0.8** |
| Concentration (Con save DC 10 or half the damage, max 30; one at a time) | medium: the caster's tension | small after conditions | an icon and a thin line to the effect | **0.8** |
| Cover: half (+2 AC and Dex saves), three-quarters (+5), total (no target) | medium: positioning on the grid | medium (line tests on the map) | a shield mark in targeting; part of the hit chance | **0.8** (G7's open item) |
| Help action (Advantage on an ally's next attack against a foe within 5 ft of you, or a check) | high for co-op: the glue between friends | small | a hand icon on the helped ally; the roller shows the Advantage reason | **0.8** |
| Shove (save DC 8 + Str + PB: push 5 ft or knock Prone) | medium: push foes into pits, off allies | small after Prone | push arrow preview | **0.8**; hero **Grapple cut** (monsters still grapple: the Bugbear) |
| Weapon Mastery (Fighter 3, Rogue 2: Topple, Push, Vex, Sap, Slow, Graze, Cleave, Nick) | high: martial heroes get choices every swing | medium | a mastery tag on the attack line and its floater | **0.8** (M1's open item) |
| Fighting Styles (Archery, Great Weapon Fighting besides Defense), Divine Order (Protector, Thaumaturge) | small but expected at level 1 | small | sheet | **0.8** |
| Turn Undead (Wis save: Frightened + Incapacitated, flees; Sear Undead at 5) | high in these worlds (barrows, revenants) | small after conditions | a fear icon, the undead turning away | **0.8** |
| Subclass features at 3: Life Domain (Disciple of Life, domain spells), Evoker (Evocation Savant; Potent Cantrip exists) | medium | small | sheet, heal numbers | **0.8** |
| Arcane Recovery (short rest: slots up to half Wizard level, once per long rest) | medium | small | rest panel | **0.8** |
| Long rest (all HP and Hit Point Dice, slots; interrupted by a fight; once per level of the deep, at a haven or the stair landing) | high: needed by slots; a breath between levels | medium | a camp scene beat, the GM's quiet narration | **0.8** |
| Heroic Inspiration (reroll one die; the Human's Resourceful gives it on a long rest; the GM may award it) | high with an AI GM: rewards good play and roleplay | small | a candle icon on the hero; the reroll on the roller | **0.8**, with a new validated GM action `inspire`. Adaptation for online play: the owner arms "reroll my next failed d20" ahead of time instead of a prompt after each roll (a prompt would stall the host) |
| Surprise (a surprised creature has Disadvantage on Initiative) | medium: sneaking up on sleepers pays | small | "surprised!" floater on the turn bar | **0.8** |
| Creature traits: Pack Tactics, Nimble Escape, the Goblin's extra damage with Advantage, Undead Fortitude, Multiattack (Ghoul, Animated Armor), Ghoul's paralysing Claw (DC 10 Con, elves and undead immune), Wolf's Bite knocks Prone, Giant Centipede's poison, Bugbear's Grab (Grappled, escape DC 12), Skeleton's vulnerability | very high: creatures stop being bags of HP; each fight has a trick to read | medium | trait icon in the examine panel, a named floater ("Pack Tactics") the first time | **0.8**. Stirge's attach, Shadow's Strength drain, Gelatinous Cube's Engulf, Darkmantle's darkness, Gray Ooze's corrosion, Sunlight Sensitivity: **cut** for the beta (each needs a one-off system) |
| Magic items, Common and Uncommon (Potion of Healing variants, Spell Scroll, Ammunition +1, Cloak of Protection, Bracers of Archery, Brooch of Shielding, Circlet of Blasting, Boots of Striding and Springing, Adamantine Armor, Bag of Holding), attunement (3) | high: loot is half the fun of a crawl | medium | item icons, "new!" on pickup, the sheet | **0.9** |
| Gold and gear at SRD prices (Potion of Healing 50 GP, Healer's Kit, Holy Water, Alchemist's Fire, Oil, Caltrops, Ball Bearings, Antitoxin), a peddler on each stair landing | high: choices between levels (G2's open item "gold to buy gear") | medium | a shop screen; thrown items with area previews | **0.9** |
| Influence / a reaction roll for creatures that talk (Willing, Hesitant, Unwilling) | high with an AI GM: fights can be talked out of | medium (engine owns the roll; GM narrates) | an attitude word in the tooltip | **0.9** (our recommendation 9) |
| Hide (DC 15 Stealth when heavily obscured or behind cover; Invisible while hidden) | medium | medium-large (needs obscurement) | | **cut** to after 1.0 (Invisibility the spell covers the feeling) |
| Ready action | low on a grid with free exploration; heavy UI | medium | | **cut** to after 1.0 |
| Exhaustion (−2 per level on d20 tests, −5 ft Speed; death at 6) | grim long delves | small | | **cut** to after 1.0 (no source in the beta's content) |
| Light and obscurement (dim light, darkness, Darkvision) | high for the tone | large (touches sight, waking, AI) | | **cut** to after 1.0; the Light cantrip still widens the light radius on screen in 0.8 |
| Grapple for heroes, Charm Person, Command, Counterspell, Haste and other complex spells | low per effort | | | **cut** |

**Curated spell list** (each a short entry in `spells.json`; numbers re-read from the SRD 5.2.1
when entered; the ones marked * were not on the pages read for this research and need reading first):

| Class | Cantrips (3 at level 1, 4 at level 4) | Level 1 | Level 2 (character level 3) | Level 3 (character level 5) |
|---|---|---|---|---|
| Cleric | Sacred Flame (have), Guidance, Spare the Dying, Light | Bless, Cure Wounds, Guiding Bolt, Healing Word, Shield of Faith, Inflict Wounds | Aid, Hold Person, Lesser Restoration, Prayer of Healing (out of a fight), Spiritual Weapon* | Spirit Guardians*, Mass Healing Word*, Revivify* |
| Wizard | Fire Bolt (have), Ray of Frost, Shocking Grasp, Light | Magic Missile, Shield (a Reaction), Sleep, Burning Hands, Thunderwave, Mage Armor, Ray of Sickness | Misty Step, Scorching Ray, Hold Person, Web*, Shatter* | Fireball*, Lightning Bolt* |

Slots follow the class tables (Cleric and Wizard alike: 2 first-level slots at level 1, 3 at 2,
4 + 2 at 3, 4 + 3 at 4, 4 + 3 + 2 at 5); prepared spells 4, 5, 6, 7, 9. Five area shapes cover them:
a cone (Burning Hands), a cube (Thunderwave), spheres (Sleep, Fireball, Shatter, Spirit Guardians
around the caster), a line (Lightning Bolt), and a square area (Web).

### 8.5 Assets: open licences, stand-ins the owner swaps

The owner makes the final art and audio. Until then, stand-ins may come from open packs if each
file's licence is read on its own page when it is downloaded, credited in `CREDITS.md` and
`credits.json`, and recorded in a manifest so the dev gallery and `make-placeholders.py --list`
can say which files are stand-ins. The owner replaces one by saving over it under the same name
([ASSETS.md](ASSETS.md)). Checked so far:

| Source | Licence (as stated on its page) | Fits | Note |
|---|---|---|---|
| Kenney (kenney.nl): 1-Bit Pack (16 px, 1,078 files), Tiny Dungeon, Input Prompts (Xbox, PlayStation, Switch, Steam Deck, keyboard and mouse; 64 px), Interface Sounds (100 OGG), RPG Audio (50 files) | CC0; credit optional, don't use Kenney's logo | stand-in tiles and tokens (16 px scaled 2x, nearest, recoloured to our palette by a script), pad glyphs, UI and foley sounds | we credit Kenney anyway |
| game-icons.net | CC BY 3.0: credit each icon's author ("Icons made by {author}. Available on https://game-icons.net") | status and condition icons, item icons | the credit list is per author: the manifest records the author of each icon |
| Freesound | per sound: CC0, CC BY 4.0, or CC BY-NC 4.0 | ambience, foley | **never NC** (we may sell the game); credit title, user, link, licence |
| OpenGameArt | per item: CC0, CC-BY, OGA-BY, CC-BY-SA, GPL... | music loops, ambience | CC0 and CC-BY only for files we ship; OGA-BY may be relicensed as CC-BY 3.0; no SA or GPL in art/audio (it would bind the files) |
| Okabe-Ito colour set (#E69F00, #56B4E9, #009E73, #F0E442, #0072B2, #D55E00, #CC79A7) | a published palette, not a work to license | hero colours and UI states that stay distinct for colour-blind players | always with a second cue (a letter badge, a ring shape) |

### 8.6 What this changes in how we work

- **The look is judged from pictures each version**: `--ui-shots` grows with every screen and
  effect, and the dev mode's `--dev-shots` takes the rest; a design review compares them with
  section 8.2 before a tag.
- **Mechanics land with their picture** (B1): a rule without an icon, overlay or tooltip line waits.
- **Numbers in tooltips come from the same functions as the rules** (`Rules.hit_chance()`), so the
  screen can't lie, and a test proves it against many rolls.
- **Every dev-panel change is a debug intent** (CLAUDE.md), so a session explored in dev mode
  replays, and a bug found there comes with its replay.

### 8.7 Sources

Read in December 2026. Reviews and talks were read for what they say, never copied; no art, sound
or text from these games is used.

| Source | URL | Used for |
|---|---|---|
| Game Developer, "Into the Breach dev on UI design: sacrifice cool ideas for the sake of clarity every time" | https://gamedeveloper.com/design/-i-into-the-breach-i-dev-on-ui-design-sacrifice-cool-ideas-for-the-sake-of-clarity-every-time- | B1, B2, B3 |
| GamesRadar, "The complete guide to combat in Baldur's Gate 3" | https://gamesradar.com/baldurs-gate-3-combat | B4, B5, B6 |
| PC Gamer, "Baldur's Gate 3's simultaneous turn-based combat is a blessing for multiplayer" | https://www.pcgamer.com/baldurs-gate-3s-simultaneous-turn-based-combat-is-a-blessing-for-multiplayer/ | B12 |
| RPGamer, Baldur's Gate III review | https://rpgamer.com/review/baldurs-gate-iii-review/ | B7, B12, B17 (dice, radial menus, waiting, custom difficulty, Steam Deck) |
| PC Gamer, Solasta: Crown of the Magister review | https://www.pcgamer.com/solasta-crown-of-the-magister-review | B4, B16 (rules taught by play; lighting matters) |
| PC Gamer, Pathfinder: Wrath of the Righteous review | https://www.pcgamer.com/pathfinder-wrath-of-the-righteous-review | B4, B16 (unmodified rolls criticised; tutorial pop-ups praised) |
| PC Gamer, "Divinity: Original Sin 2 is the best tabletop RPG that doesn't require a table" | https://pcgamer.com/divinity-original-sin-2-is-the-best-tabletop-rpg-that-doesnt-require-a-table | B14 |
| PC Gamer, Gloomhaven review | https://www.pcgamer.com/gloomhaven-review/ | B12, B15 (no undo, AI pauses) |
| Game Developer, "Darkest Dungeon: designing for despair" | https://gamedeveloper.com/business/-i-darkest-dungeon-i-designing-for-despair-and-kicking-you-when-you-re-down | B9, B10 |
| GameSpot, "The gothic sensibilities of Darkest Dungeon" | https://www.gamespot.com/articles/the-gothic-sensibilities-of-darkest-dungeon/1100-6424880/ | B9 (palette, a dominant hue per area, a touch of cuteness) |
| PC Gamer, Wildermyth review | https://www.pcgamer.com/wildermyth-review/ | B11, B15, B17 |
| Nat Rowley, "How Hades creates a responsive underworld" | https://medium.com/@Nat.Rowley/how-hades-creates-a-responsive-underworld-915715a7c2a | B3, B6, B8, B20 |
| Game Developer, "How Supergiant weaves narrative rewards into Hades' cycle of perpetual death" | https://gamedeveloper.com/design/how-supergiant-weaves-narrative-rewards-into-i-hades-i-cycle-of-perpetual-death | B10, B11 |
| Game Developer, "Respawn played with muted mics to get Apex Legends' smart comms system just right" | https://gamedeveloper.com/design/respawn-played-with-muted-mics-to-get-i-apex-legends-i-smart-comms-system-just-right | B13 |
| Game Developer, "Pure vertical layering for game music composers" (GDC 2021) | https://www.gamedeveloper.com/game-platforms/pure-vertical-layering-for-game-music-composers-from-spyder-to-sackboy-gdc-2021- | B19 |
| Game Accessibility Guidelines, basic level | https://gameaccessibilityguidelines.com/?p=21 | B18 |
| Steamworks, Steam Deck compatibility review | https://partner.steamgames.com/doc/steamdeck/compat | B18, performance targets |
| Sentry for Godot (docs) | https://docs.sentry.io/platforms/godot/ | crash reporting option (needs an account and a DSN; opt-in) |
| SRD 5.2.1 as converted at rules.omnisgm.com: Rules Glossary, Spells, Cleric, Wizard, Equipment, Magic Items, Gameplay Toolbox, stat blocks (Zombie, Goblin Warrior, Kobold Warrior, Ghoul; Bugbear Warrior in Monsters A-Z) | https://rules.omnisgm.com/en/dnd/srd-5.2/rules-glossary/ and the section pages linked from https://rules.omnisgm.com/en/dnd/srd-5.2/legal/ | 8.4 (CC-BY-4.0; attribution in LEGAL.md; recheck against the PDF before release) |
| Kenney support page (licence) and asset pages: 1-Bit Pack, Tiny Dungeon (itch.io), Input Prompts, RPG Audio; Interface Sounds (on OpenGameArt) | https://kenney.nl/support, https://kenney.nl/assets/1-bit-pack, https://kenney-assets.itch.io/tiny-dungeon, https://kenney.nl/assets/input-prompts, https://kenney.nl/assets/rpg-audio, https://opengameart.org/content/interface-sounds | 8.5 |
| game-icons.net, About (licence) | https://game-icons.net/about.html | 8.5 |
| Freesound FAQ (licences, how to credit) | https://freesound.org/help/faq | 8.5 |
| OpenGameArt, OGA-BY 3.0 FAQ | https://opengameart.org/content/oga-by-30-faq | 8.5 |
| Okabe-Ito palette, hex reference | https://conceptviz.app/blog/okabe-ito-palette-hex-codes-complete-reference | 8.5, B18 |

Checked and not used: Pillars of Eternity's turn-based mode (search results only, nothing read in
depth); OpenGameArt pages for dungeon music (the site refuses automated reading, so each file is
checked by hand when picked); dndbeyond.com (blocked from this machine).

## 9. Research for the owner's second list (December 2026)

For the owner's asks of 25 December 2026: "character customization, not too much, a few races and
the ability to change their skin color and some other things"; "random starting items, we need
lots of items"; "in dev mode we need to see other important stats like ram use, fps and such";
"as we delve deeper into the world it should change, like maybe a green biome, and a mines biome";
"I don't like the overall UI of the game, it's hard to read and not intuitive: see how other good
indie games do their style and copy them when it makes sense"; "make the camera angle and game
2.5D like Hades, do it last". The plan that follows is in
[ROADMAP.md](ROADMAP.md#plan-to-100-beta) (versions 0.8.1 to 0.13.0). Sources are in
[9.9](#99-sources). As in section 8 we borrow **layouts, conventions and principles, never looks**:
art, icons, fonts and words stay our own or come from openly licensed packs.

One limit set with the owner's ask about items: the owner suggested copying a whole item list or
setting from another game "even if it is not open source", since the game is for friends. We
don't: a published game's or book's lists, names and text are someone's copyrighted work whether
or not we sell, and the project is a public repository. The SRD 5.2.1 (CC-BY-4.0) alone has about
160 pieces of mundane equipment and roughly 250 magic items, which is "lots of items"; the
worlds add our own on top ([9.5](#95-items-loot-and-where-they-come-from)).

### 9.1 How Emberdeep's screens read today (0.7.0)

From `--ui-shots` at 1280x720 (title, play, creator, game, doors, combat, odds-melee, sheet,
settings), judged against [B1-B20](#82-principles-with-sources-and-how-each-maps-to-emberdeep)
and the text guidance of the Xbox Accessibility Guidelines (XAG 101):

| Screen | What works | What makes it hard to read or use |
|---|---|---|
| Game (exploring) | the room is clear; tokens have number badges; the hint names the keys with pictures | a third of the window (the 420 px side panel) is text; the map is a small island in black; each party row is three lines (HP, AC, Hit Dice, XP, potions by their world name, Second Wind) at 13-16 px, the same weight for everything; the log mixes join lines, the seed, debug lines and the GM's narration in one column; the help line is nine key pairs in 13 px at the bottom right |
| Combat | the turn bar exists; the banner says what is left; the tooltip gives the odds | the turn bar's names are cut ("Hob Of T…", "Goblin …", "Kobold …"), two of the same creature can't be told apart, chips are 24 px; the banner is a sentence in small caps ("Round 1 · Your turn, Companion 2: 6 moves, attack ready") where pips would do; the hint box covers the bottom of the map (a token is under it in `combat.png`); the dice roller and its caption float over the map's left edge; there is no button for any action: a mouse player can't see what they can do; HP bars are all the same orange whatever the HP |
| Tooltip | says what a click does, with numbers | five lines of the same weight; the important number (55 % to hit) is last |
| Sheet | every number explained, cards in a grid | it scrolls at 720p; the header line is a paragraph; skills are a long list in two weights |
| Play setup | everything on one screen | three dropdowns for class, species and background and no picture of the hero; the quick-build summary is six lines of 13 px grey text |
| Hero creator | shows every rule choice | a form of a dozen dropdowns and checkboxes ("Picked for you" five times), no live hero, no steps; the scores' arithmetic is in words |
| Settings | honest about what leaves the computer | one long scrolling page; explanations are paragraphs in the same size as the options; no sections to jump to |
| Title | the serif title and tagline already say "old and cozy" | fine as is |

Type and colour, measured from `ui_theme.gd`: body 16 px, small 13 px, banner 20 px, headings
24 px at 1280x720. XAG 101 asks for at least 18 px at 1080p on PC (12 px at our 720p canvas), so
the sizes pass, but the small-caps IM FELL in the banner and headings has a low x-height and reads
smaller than its size; ink `#efe3c8` on wood `#1d1712` is about 14:1 and muted `#b3a68c` about 7:1
(both above 4.5:1), so the problem is **hierarchy and density, not contrast**: everything is the
same weight, too many words are on screen at once, and nothing is a button.

### 9.2 What well-loved indie games do, and what we borrow

| Game | What it does (as read, or as the game shows it) | What Emberdeep borrows |
|---|---|---|
| Hades | HUD at the screen's edges: health and resources bottom-left, abilities bottom-right as icons with their button, nothing in the middle of the fight; health pulses when low; a colour script per region; characters built as 3D models with hand-painted line work, rendered into a fixed three-quarter view over painted rooms (Supergiant: Maya models, Photoshop 2D, a colour script per biome) | edges-only HUD; icon buttons with key glyphs; a dominant hue per biome ([9.6](#96-biomes-the-deep-changes)); the three-quarter view ([9.8](#98-25d-like-hades-how-and-which-way)) |
| Slay the Spire | everything relevant stays on screen (designed so a stream viewer can follow at once); the foe's next move as an icon with a number over its head; game words in card text are keywords with their own tooltip; familiar layout conventions; colour per character | the foe's **intent icon** (what it will do on its turn, from the AI that already decides it) over its token in a fight; **keyword tooltips**: Bloodied, Prone, Advantage, Cover in any tooltip open their rule from the data; colour per player kept on badges |
| Into the Breach | sacrifice cool ideas for clarity; animated previews; threat shown before it lands (section 8) | already B1-B3; the action bar's tooltips show the effect gallery's preview |
| Darkest Dungeon | the party along the bottom, each hero a portrait with HP under it; a strong, narrow identity; warm parchment palette, a dominant hue per area (section 8) | party frames bottom-left as portraits with an HP bar under each, not text rows |
| Dead Cells | biomes drawn in grey and recoloured with gradient maps so a palette can be swapped; threats (foes, shots, spells) get the most saturation, contrast and brightness; interactive things sit between background and threats; warm places with an unsettling detail | biome palettes as gradient-map recolours of one tile set ([9.6](#96-biomes-the-deep-changes)); the contrast ladder: floor < walls < doors and items < creatures and effects |
| Sea of Stars | the counter to a foe's big move (its weakness "lock") is drawn on the threat itself, and progress toward breaking it is shown | the readable cue sits on the thing: a door's lock, trap or secret mark on the door, a creature's condition on its token, not only in the log |
| Cult of the Lamb | "2.5D": 2D sprites in a 3D scene with a mostly fixed camera; important things placed toward the top of the screen; lighting does much of the mood | the 2.5D approach (3D scene, 2D sprites, fixed angle) and real lights for "a lamp in a dark place" ([9.8](#98-25d-like-hades-how-and-which-way)) |
| Baldur's Gate 3, Solasta (section 8) | turn order across the top; hotbar of actions bottom-centre; examine for free | the turn bar stays on top; an action bar bottom-centre |
| Stardew Valley, Wildfrost, Inscryption, Wildermyth | not read for this note; the conventions everyone knows from them: a numbered hotbar at the bottom (Stardew), big readable numbers on units (Wildfrost), a tactile table look (Inscryption), comic-panel story beats (Wildermyth) | big numbers on tokens (damage floaters 20 px bold with an outline); the story log as a page with a chapter heading per room |
| XAG 101 (Xbox Accessibility Guidelines, text display) | at least 18 px text at 1080p on PC, scalable to 200 %; a plain sans-serif choice beside any stylised font; lines of 80 characters or fewer; left-aligned body text; sentence case as an option to all caps | a minimum of 12 px at 1280x720 (18 px at 1080p) stays the test; a plain font for all UI text, the serif only for titles and the GM's voice; log lines wrap at about 60 characters |

### 9.3 The redesign: layout, type, colour, icons, menus

**The rule of the redesign:** the map is the screen; the HUD lives at the edges; every action is a
button with an icon and its key; numbers are pips and bars, not sentences; game words are
keywords with a tooltip; the log is for the story.

```
 ┌───────────────────────────────────────────────────────────────────────────────┐
 │ The Hollow Hill · Root Hollows · L2        [turn bar: round · chips 40 px]  ≡ │  top: where, who acts, menu
 │ omens line (0.10)                          [  Your turn · Mara           ]     │
 │                                                                     ┌────────┐ │
 │                                                                     │ Story  │ │  right: narrow story page
 │                              THE MAP                                │ (fold) │ │  (320 px, folds to a tab;
 │                     (tokens, intents over foes,                     │        │ │   GM text 18 px serif,
 │                      path and area previews)                        │ talk ⏎ │ │   rolls as one-line icons)
 │ [dice]                                                              └────────┘ │
 │ ┌hero┐┌hero┐┌hero┐┌hero┐      [ ⚔ F | ✦1 ✦2 ✦3 … | ⚗ Q | ↺ C | ⇥ X | ☐ E ]  [END ␣] │  bottom: party frames, action bar,
 │ │ HP ││ HP ││ HP ││ HP │       ●action ▲bonus ◆reaction  ▮▮▮▮▮▮ moves  slots ◉◉○  │  resources as pips
 │ └────┘└────┘└────┘└────┘            hint callout sits above the bar (one at a time)│
 └───────────────────────────────────────────────────────────────────────────────┘
```

- **Party frames (bottom-left, Darkest Dungeon and Hades):** one card per hero, 64 px tall: the
  hero's token at 2x (with their looks, [9.4](#94-species-and-looks)), the player badge, the name,
  an HP bar with the numbers inside and its colour stepping at Bloodied, condition icons, a
  concentration mark and Heroic Inspiration's candle. The acting hero's card is raised. XP,
  potions and features move to the sheet (I). In hot-seat the card of the hands on the controls
  says so.
- **Action bar (bottom-centre, BG3 and Stardew):** icon buttons with their key or pad glyph in a
  corner (from `Glyphs`): the attack or move hint, Shoot/Cast (F), the 0.8.0 spell bar's spells
  (1-9) as slots in the same bar, Potion (Q), the class actions (C, V), Disengage (X), Help,
  Shove, Search (E), Rest (Z), End turn (Space) set apart and bigger. A button that can't be used
  now is dimmed and its tooltip says why ("no action left", "a foe is near"). Under the bar, the
  turn's resources as pips: action, bonus action, reaction, six movement squares, spell slots by
  level. The bar replaces the help line; the pad uses the bar with LB/RB to move along it and the
  0.8.0 wheel for spells.
- **Turn bar (top-centre, kept from 0.7.0):** chips 40 px, a letter for duplicates ("Goblin A",
  "Goblin B", also on the token), a thin HP bar under each chip (foes as Bloodied or not, never a
  number), condition icons; names in full in the tooltip only.
- **Banner:** "Your turn · Mara" (or "Exploring"); the rest is in the pips.
- **Intent icons (Slay the Spire):** in a fight each awake foe the party can see shows what it
  means to do on its next turn (a sword with a target arrow, a bow, a run-away arrow, a spell
  school mark), from the creature AI's own choice in a pure preview, so the icon can't lie (B4).
- **Story page (right):** a narrow panel (320 px at 1280x720) that folds to a tab with a "new
  words" dot; a chapter heading per room ("Feasting Hall"); the GM's words in IM FELL italic
  18 px; rolls and system lines as one-line rows with an icon (a d20, a heart, a door), a filter
  for "story only"; the talk box under it.
- **Tooltips:** two sizes: a short one on hover (name, the one number that matters first, e.g.
  "55 % to hit · 5-15"), a long one on a held key or a second hover (Alt / pad Y): every
  modifier and the rules. Keywords in either are coloured and open their rule from
  `conditions.json` and a glossary (B16).
- **Hints:** a callout above the action bar pointing at the button it teaches, never over the
  map's middle; one at a time; "Got it" or acting on it closes it.
- **Floaters and juice:** damage numbers 20 px bold with an outline, "miss" smaller; a 60 ms hit
  stop on a critical hit and a small shake (both off with reduce motion); buttons that grow 3 %
  on hover with the menu sounds of 0.7.0.

**Type system.** Two families: IM FELL (OFL, already shipped) only for the title, headings of 28 px
or more and the GM's voice; a hyperlegible sans for everything else: **Atkinson Hyperlegible**
(Braille Institute, SIL OFL 1.1, on Google Fonts), designed for low-vision readers, with Open Sans
(today's default) as the fallback and a Settings choice between them. Scale at 1280x720, UI
scale 1.0: 12 (minimum: captions, key glyph labels), 14 (secondary), 16 (body), 20 (numbers that
matter, buttons), 28 (headings), 48-72 (titles). Numbers use tabular figures. Sentence case
everywhere but the title; small caps only in headings.
*0.10.0:* the owner asked for Open Sans, so it is the default again and Atkinson Hyperlegible the
other choice (Settings > Display > UI font; a 0.9.0 settings file switches once, ARCHITECTURE
"UI theme"). Open Sans is about 8 % wider and its line box 1-2 px taller; a pixel off the top of
its lines and the creator's title stepping aside when the steps would wrap keep every 0.9.0
layout test passing.

**Colour system.** Panels keep the dark wood (`#1d1712` at 90 % over the map) with a brass edge;
ink and muted text as today. Meaning has one colour each, always with a second cue (shape or
icon; B18): HP red-orange stepping to dark red at Bloodied; temporary HP pale gold; arcane slots
blue and divine slots gold (pips with the school mark); friend and foe from the Okabe-Ito set as
today (blue rings and vermilion rings with different shapes); warnings yellow with a "!" mark;
disabled at 40 % opacity with the reason in the tooltip. A test checks every text style against
its panel at 4.5:1 or more (WCAG's AA for normal text) and every pair of state colours under
the three colour-blind simulations (as 0.7.0's palette test does for hero colours).

**Icons.** One original line style for the action bar and items: 32 px (64 px source), a 2 px
dark outline, one fill colour from the palette, readable as a silhouette at 24 px. Stand-ins from
game-icons.net (CC BY 3.0, each author credited, as 0.8.0's status icons) until the owner draws
their own; found by file name (`art/ui/actions/<action>.png`, `art/items/<item key>.png`).

**Menus.** The title stays. *Play here / Host:* a hero card with a live preview on the left
(token, name, species, class, background) and world cards with their colour and blurb on the
right, instead of dropdowns. *Hero creator:* steps along the top (Looks → Species → Class →
Background → Abilities → Skills → Spells → Done), the live hero card always on the left, Quick
build on every step; point buy as plus and minus buttons with the cost on them. *Settings:*
sections in a left column (Game master, Display, Sound, Controls, Accessibility), one line per
option with a one-line description beside it, the long text in a tooltip. *Sheet:* fits
1280x720 without scrolling: abilities and saves in a strip, then three columns (defence and
attacks; features and spells; skills, with the trained ones first).

### 9.4 Species and looks

**Species in the SRD 5.2.1** (Character Origins, read in the Fantasy Grounds library's conversion):
Dragonborn, Dwarf, Elf, Gnome, Goliath, Halfling, Human, Orc, Tiefling. Emberdeep has four
(Dwarf, Elf, Halfling, Human). The SRD gives no appearance options (only that a Dragonborn's
ancestry shows in their look), so looks are ours.

| Species | Traits (SRD 5.2.1) | Playable with the engine after 0.8.0 | Fits the four folk-tale worlds | Decision |
|---|---|---|---|---|
| Gnome | Darkvision; Gnomish Cunning (Advantage on Int, Wis and Cha saves); Gnomish Lineage (a cantrip and spells by lineage) | Cunning: yes (saves exist); Lineage: the Forest Gnome's Minor Illusion and Speak with Animals are not in the curated spells, so the lineage is listed, not played, as the Elf's is | very well: hill-folk, mines, tinkers (Spindlefell, Hollow Hill) | **add** |
| Goliath | Giant Ancestry (one of six boons, each usable a few times per long rest), Large Form (level 5), Powerful Build; Speed 35 | Speed, Powerful Build (flavour: no carrying limits yet); Giant Ancestry: Stone's Endurance (a Reaction that reduces damage) and Fire's Burn / Frost's Chill (extra damage on a hit) fit the hook points; Large Form cut (size changes the grid) | well: giant-kin in Hearthmere and the Saltmill's north | **add** with two or three of the six ancestries |
| Orc | Adrenaline Rush (Dash as a Bonus Action with temporary HP), Darkvision, Relentless Endurance (once per long rest, drop to 1 HP instead of 0) | yes: Dash and bonus actions exist; temporary HP come with 0.8.0 (Aid); Relentless Endurance is one `damage_in` hook | well, written as a people of the old roads and mines, never as a monster race | **add** |
| Tiefling | Darkvision, Fiendish Legacy (a cantrip, then spells at 3 and 5), Otherworldly Presence (Thaumaturgy) | partly: the legacies' spells (e.g. Fire Bolt for one, Ray of Sickness and Hold Person for others) overlap the curated list, the rest need spells we cut | the "mystic" note, as a person marked by an old bargain (Hollow Hill's Court) | **owner's choice** (a second batch) |
| Dragonborn | Draconic Ancestry, Breath Weapon (a cone or line save), Damage Resistance, Darkvision, Draconic Flight (level 5) | Breath Weapon: yes with 0.8.0's areas; flight cut | the least folk-tale of the nine | **owner's choice** (a second batch) |

The owner asked for "a few": **add Gnome, Goliath and Orc** (seven species), and ask about
Tiefling and Dragonborn. Darkvision stays listed, not played, until light and obscurement (after
1.0). Each new species gets its line in every world (how that world sees them), a stand-in token
layer, and a pick in the bots' class mixes.

**Looks** (cosmetic only: never a rule, never a number):

| Part | Choices | Notes |
|---|---|---|
| Skin | 12 tones on one inclusive ramp from very light to very deep (sampled from a published skin-tone scale such as the Monk Skin Tone Scale's ten, plus two), and per species a few more: Orc greens and grey-greens, Goliath stone greys with marks, Tiefling reds, violets and blues, Dragonborn scales by ancestry | every species may take any tone of the human ramp; the extra tones are offered first to their species |
| Hair | 12 colours (black, browns, auburn, red, blond, ash, grey, white, and four dyes: moss, ember, sea, plum) | |
| Hair style | 6: shaved, cropped, long, braid, bun, topknot | drawn as a token layer |
| Beard | 4: none, stubble, short, long braided | any species |
| Mark | none, freckles, a scar, woad lines, a tattoo of the world's sign | |
| Cloak | the player's own colour by default (the Okabe-Ito hero colour), or any of the palette's 12 | the player colour still shows on the badge and ring, so a cloak of another colour never hides who is who |
| Height | short, middle, tall within the species (a few pixels of the token) | |

How it is built: `data/rules/looks.json` (ids, names, colours, which species offers what);
`hero.looks` `{skin, hair, hair_style, beard, mark, cloak, height}` in the hero's state, sent in
the hello and checked like every other choice (unknown ids refused: hellos are untrusted), saved
and replayed; the token is a paper doll composed once per hero by `HeroLooks` from greyscale
layers found by file name (`tokens/layers/body_<species>.png`, `hair_<style>.png`,
`beard_<style>.png`, `mark_<id>.png`, `cloak.png`, `outfit_<class>.png`), each tinted, cached as
one texture; with no files, a drawn figure in the same colours. The GM gets one plain line
("a tall grey goliath with a long red braid") so narration can mention it. Randomise and
"keep my looks" buttons; looks are remembered with the hero.

*0.10.0:* the owner asked for "more species": the **Tiefling** and the **Dragonborn** join (nine
species; [DATA.md, Species](DATA.md#species-090-gnome-goliath-orc-0100-dragonborn-tiefling)).
The Dragonborn's Breath Weapon reuses 0.8.0's areas and the spells' save code; the Tiefling's
legacy cantrips needed two more SRD cantrips (Poison Spray, Chill Touch) and a cantrip a
non-caster can cast; the Abyssal legacy's Ray of Sickness and Hold Person are played (curated),
the Chthonic and Infernal legacies' level 3 and 5 spells are listed. Flagged as not certain from
memory of SRD 5.2.1: the Draconic Ancestors table's damage types (Black and Copper acid; Blue and
Bronze lightning; Brass, Gold and Red fire; Green poison; Silver and White cold), the legacies'
spells (Abyssal: Poison Spray, Ray of Sickness, Hold Person; Chthonic: Chill Touch, False Life,
Ray of Enfeeblement; Infernal: Fire Bolt, Hellish Rebuke, Darkness), Poison Spray as a 30 ft
ranged spell attack for 1d12 and Chill Touch as a melee spell attack for 1d10 that stops healing.

#### Looks review (0.10.0)

The owner asked to "check the gallery of skin tones, hair...". We looked at `looks-gallery`,
`creator-looks`, `party-looks` and `sheet-looks` as a pixel artist would, zoomed 2-6x, measured
every colour in CIELAB and CIEDE2000, and added two boards for the next look
(`looks-swatches`: every skin tone on a doll over the map's floor colour, each named as the
picker names it; `looks-swatches-hair`: hair on the fairest and deepest skin, styles with beards,
marks on three skins). Before and after pictures: `/mnt/project-files/emberdeep/0.10.0/looks-review/`.
What we found and changed:

| Found | Changed | Why |
|---|---|---|
| The ramp's three lightest tones were 1.9 and 0.8 apart in L*, `light` lighter than `fair` (CIEDE2000 1.9: the same colour on screen); the rest stepped unevenly (4 to 14 in ΔE) | twelve new tones on even L* steps of 6.4, 90 down to 20, chroma rising to the middle and falling, hue warm all the way; every neighbour 5.2 or more apart (CIEDE2000), the closest pair of the whole ramp too | twelve choices should be twelve looks; "after the Monk Skin Tone Scale" keeps its range and credit |
| The two deepest tones were nearly grey (chroma 4 to 7), which reads ashen on a 32 px doll, and L* 15 vanished into the dark floor | the deep end keeps warmth (chroma 12 at L* 20) and stops at L* 20 | deep skin should read as skin, not as a shadow or an illness |
| Names: `golden`, `medium` and `deep` no longer matched the swatches | very fair, fair, light, light tan, tan, golden, medium brown, warm brown, brown, dark brown, deep brown, very deep | the picker's words should match what you see |
| The face's "jaw shade" (a multiplied grey) read as a grey beard or a dirty chin on fair skin | removed | a multiplied shade only darkens, never warms: it reads grey |
| A hair style's outline covered the eyes' top row (every style but shaved): faces looked eyeless on deep skin | the hair layers keep the face clear; eyes carry a light catchlight | a face needs its eyes on every skin |
| Black and dark brown hair and dark beards vanished on deep skin and the floor | highlight pixels (alpha 254 in a layer: tinted, then 35 % toward white) along the hair and beard; black hair L* 9.6 to 13, dark brown to 24 | dark hair keeps its shape without changing its colour |
| The forehead woad stripe and the tattoo sat under every hair style but shaved; the scar crossed the eye; freckles and the tattoo were invisible on deep skin | woad under the eyes, the tattoo on the cheek in a teal ink, the scar beside the eye; a mark too close in L* to the skin under it is drawn darker (on fair skin) or brighter in its own hue (on deep skin) until 18 apart (`HeroLooks.mark_tint()`) | a mark you pick should show |
| Rust, sky and rose cloaks were 9 or less (CIEDE2000) from the vermillion, blue and reddish-purple player colours: a cloak could pass for another player's | rust deepened, sky became dusk blue, rose became dusty rose: every cloak 15 or more from every player colour | the ring and badge say who is who; the cloak shouldn't argue |
| Broad folk's arms (Dwarf, Goliath, Orc) floated a pixel off the torso; the Gnome's wider head showed skin past every hair style | broad arms are a pixel wider instead of further out; one head size for all, so every style fits every species | layers must line up between species |
| The Goliath's stone tones were out of lightness order (granite after slate) | pale stone, stone grey, granite, slate | a list reads light to dark |
| The gallery's panel let the map show through its words, and fit seven species | an opaque panel, a column per species | |
| "a auburn topknot", "a ash cloak", "red scales skin" | articles from the word; a Dragonborn's scales are named as scales | |

New for the two species: Tiefling horns (coloured, never tinted) and a tail behind the right
leg; a Dragonborn's snout, brows and two backswept horns in its scale colour; ten scale colours
named for the Draconic Ancestors (offered first; a Dragonborn's default looks are scales and no
hair) and seven Tiefling tones (crimson, brick red, rose, plum, violet, lilac, indigo), every one
5 or more apart from every other in its picker list. `tests/test_looks.gd` keeps all of this true.

### 9.5 Items, loot and where they come from

| Source | Licence | What it gives | Use |
|---|---|---|---|
| SRD 5.2.1, Equipment (Wizards of the Coast) | CC-BY-4.0 (attribution as in [LEGAL.md](LEGAL.md)) | coins (CP, SP, EP, GP, PP); 38 weapons, 13 armours (with the Shield), 25 tools, 82 pieces of adventuring gear (Acid, Alchemist's Fire, Antitoxin, Ball Bearings, Caltrops, Healer's Kit, Holy Water, Oil, rope, lanterns, spell scrolls of cantrips and level 1 …), mounts and vehicles, lifestyle and services; prices and weights | the whole mundane catalogue as data (`data/srd/equipment.json`), each entry `played: true` only when the engine does something with it (weapons, armour, thrown gear with areas, healing, light); the rest are carried, sold and talked about |
| SRD 5.2.1, Magic Items | CC-BY-4.0 | roughly 250 items A-Z (counted when entered; of the first 107 entries read, Adamantine Armor to Ioun Stone: 1 Common, 36 Uncommon, 34 Rare, 18 Very Rare, 9 Legendary, 1 Artifact, 8 varying), their rarity, category and attunement, the Magic Item Rarities and Values table (read when entered; Rare is 4,000 GP) | the whole list as data (`data/srd/magic_items.json`, name, rarity, category, attunement, value, the SRD text), `played` for the ones the engine can run at levels 1-5: about 40 Common and Uncommon items (the first plan's list and more: Gauntlets of Ogre Power, Headband of Intellect, Goggles of Night as a light radius, Eyes of the Eagle as Perception, Boots of Elvenkind as Stealth, Gloves of Thievery as Thieves' Tools, Weapon and Armor +1, Potion of Fire Breath, Dust of Sneezing and Choking as an area …) and a few Rare ones for the lair |
| SRD 5.2.1 | — | **no trinket table** (it has no Trinkets section; the 2024 rule books' table is not open) and no treasure-hoard tables | trinkets are ours (below); loot tables are ours, built from the rarity table |
| Knave (Ben Milton), first edition | CC BY 4.0 (stated on its itch.io page) | short random tables of dungeon gear, general gear and traits, for rolling a starting kit | a second source for the classic dungeon's random starting kit, credited by name and licence; read again when entered |
| Our worlds (`data/settings/*.json` `items`) | ours (MIT with the code) | 7 curios per world today, each a small story ("a guest's cup with a name worn off it") | grow to a **d20 trinket table per world** and one for the classic dungeon (100 original curios), and a few original magic items per world in the SRD's format, written in the tone (the Hollow Hill's rowan-twist that turns aside one fey charm; Spindlefell's lamp that never needs oil) |
| Checked, not used | | Cairn (CC-BY-SA 4.0: share-alike would bind our data files); OGL 1.0a material (Open5e's third-party sets): a different licence with Product Identity rules, not mixed in; any commercial game's or book's lists: not open | |

**Random starting items:** each hero starts with the SRD class kit (as today) plus one trinket
rolled on the world's d20 table and one piece of useful gear rolled on a short table of the SRD's
(a Healer's Kit, Oil, Caltrops, Ball Bearings, a Holy Water, an Antitoxin, a Torch bundle, a
Potion of Healing), all with `Dice` from the delve's seed and the hero's place in the party, so a
seed reproduces them; shown on the hero card in the lobby and the creator ("rolled for you").

**Loot by depth, world and biome:** `data/rules/loot.json`: tables of weighted entries
(`coins`, `gear`, `magic` by rarity, `trinket`, `world` items) per depth band, with
`world` and `biome` filters ([9.6](#96-biomes-the-deep-changes)): Common and Uncommon from the
first level, Rare only in the lair or behind secret doors at level 3+; coins in the SRD's
denominations; the peddler (0.10.0's figure per world) sells from the same catalogue at SRD prices
and buys at half. Every number in data; a fingerprint change like any other data.

**Loot: what the bots find (0.11.0 T4).** `scripts/playtest.sh --runs=standard --seeds=50
--sizes=3,4` (400 runs), against the same command on main (bb20bc9) with the same seeds:

| | won (3 / 4 heroes / all) | rooms (median) | Uncommon picked up per hero | magic per hero | gold per hero | Rare laid before level 3 |
|---|---|---|---|---|---|---|
| main (0.10.0 + S2) | 30 % / 56 % / 42 % | 32 | - | - | - | - |
| first tables (45-55 % of rooms, coins in silver) | 26 % / 58 % / 42 % | 33 | 0.4 | 0.5 | 13 gp | 0 |
| shipped by T4 (50-60 %, an Uncommon in 1 room in 10 near the top, 1 in 4 deep; coins in gold) | 28 % / 58 % / 43 % | 32 | 1.2 | 1.3 | 23 gp | 0 |
| **0.11.0 integrated (T2's item effects playing, the kit and rolled gear in the pack, bots equipping)** | **31 % / 56 % / 44 %** | **32** | **1.2** | **1.4** | **24 gp** | **0** |

Survival stays within 3 points of main, at T4's branch (where the magic items found did nothing
yet) and integrated (where T2's effects play and the bots equip what they find): no re-tuning was
needed. Integrated, Story wins 78 % (74 % / 82 % for 3 / 4 heroes) and Grim 24 % (14 % / 35 %) of 400 runs each,
inside their targets (Story at least 75 %, Grim at most 25 %). Potions come up as often as before:
about one room in twenty. The bots never pick up the lair's
hoard (the delve ends when its creature falls), so the measure leaves it out; a party that
stays gets three more finds (a Rare thing in about half the hoards) and about 40 gp and 10 pp. Left
for the owner: how generous loot should be (the roadmap asks for 1-3 Uncommon per hero; gold
is the peddler's track's to price against).

### 9.6 Biomes: the deep changes

Each world's file already says what its depth means: the Hollow Hill's Court halls, then root
hollows and barrows, then the Cauldron Pool; Hearthmere's mead-hall, then howes and hoards, then
the sea-caves; the Saltmill's salt stores and root rooms, then singers' halls and ice graves, then
the black river; Spindlefell's worked-out mine, then the goblin warrens, then the sump. The
content plan's `regions.json` contract (CONTENT_PLAN.md) and the map's `regions/<id>/tiles/`
override (ASSETS.md, `MapView._region_at()`) were made for this and never filled. A **biome** is
that region: one per dungeon level band, so a level is one biome and the stairs are the change.

| World | Level 1 | Level 2 | Level 3 | Level 4+ (Long runs) |
|---|---|---|---|---|
| Classic dungeon | Cellars (stone, torchlit) | **Overgrown** (green: roots through the walls, moss, a green-gold light) | **Mines** (timber props, rails, ore veins, lamp-orange) | Crypt, then Fungal deep (violet glow) |
| The Hollow Hill | Court halls (warm, bowers) | **Root hollows** (green) | Barrows | The Cauldron Pool (deep water, silver) |
| Hearthmere | The drowned mead-hall | Howes and hoards (gold in the dark) | Sea-caves (blue-black, wet) | Firelit pools |
| The Saltmill | Salt stores (white, grey) | Singers' halls and ice graves (blue) | The black river | the mill's roots |
| Spindlefell | **The old workings** (mines) | Goblin warrens | The sump (flooded, green-black) | below the sump |

What a biome sets (`data/rules/biomes.json` for shared biomes, `biomes` in each world's file for
its own; ids lower case with underscores, used by code, art and sound alike):

- **Look:** a tile set by file name, `art/regions/<biome>/tiles/` (the override that exists), and a
  palette: Dead Cells' trick of a grey set recoloured by a gradient map per biome, so one stand-in
  set gives every biome its hue until the owner paints each; a light tint for the torches and the
  remembered tiles; view-only **dressing** (roots, rails, bones, puddles, mushrooms) drawn on
  floor tiles from the seed, never in the rules.
- **Rooms:** weights for room kinds (more caverns and wells in the deep, kennels in the overgrown
  level) and its own room names and lines per world.
- **Creatures:** an encounter-table weight by monster key (overgrown: wolf, giant spider, giant
  centipede, stirge, giant bat; mines: kobold, goblin, hobgoblin, bugbear, grimlock, darkmantle,
  animated armour; crypt: skeleton, zombie, ghoul, ghast, shadow, cultist; fungal deep: gray ooze,
  gelatinous cube, darkmantle, grimlock, ogre), still spent from the SRD XP budget, so balance
  holds; new SRD creatures per biome (e.g. Shrieker and Violet Fungus for the fungal deep, a
  Swarm of Bats or Rats) each checked in the SRD 5.2.1 before adding, as the worlds' wishlists say.
- **Traps and doors:** weights (falling rocks in the mines, pits in the overgrown level).
- **Sound:** `music/<world>/<biome>/explore.ogg` before `music/<world>/explore.ogg` (most specific
  first, as today); ambience per biome (wind and leaves, dripping timber, the river).
- **Story:** the biome's name and a line in the GM's STATE and in the offline lines; a chapter
  heading on the level's first room ("Level 2 · The Root Hollows"); the stairs' narration names
  the change.

**Deterministic:** a level's biome is a pure function of the world, the level index and, for
worlds with a choice at a level, the seed (`DungeonGenerator.rng_for("biome")`), so saves,
replays and every peer agree with no new state sent; changing biomes bumps `generator_version`
once.

**What 0.12.0 measured (the integration, `integrate12`).** Bots, `scripts/playtest.sh`, data as
shipped:

- Survival, seeds 1-25, 12 rooms, classic dungeon: 84 / 97 / 100 % of 2 / 3 / 4-hero parties
  survive 8 rooms (0.11.0: 86 / 98 / 100). The first merge gave 82 / 97 / 100: the swarms (they
  resist weapons and can't be healed, Bloodied halves their bites) made the longest fights and
  the most deaths in the cellars, so their **biome weights** came down (the cellars' Swarm of Rats
  5 -> 2, the overgrown level's Swarm of Insects 4 -> 2); Standard's presets are untouched.
- Whole Standard runs, seeds 1-50, 3 and 4 heroes, the worlds: Story wins 78 / 86 % (82 % all),
  Standard 33 / 54 % (44 %; 0.11.0: 31 / 56), Grim 12 / 37 % (24 %). Long runs (5 levels, seeds
  1-25): the worlds 7 / 27 %, the classic dungeon 8 / 20 %.
- Fights per biome: the median is 3 or 4 rounds in every one of the 17 (Standard runs for the
  worlds' own, Long runs for their level 4 and 5 and for the classic crypt and fungal deep, the
  survival run for the cellars and the overgrown level); p90 6-9 rounds.
- What is left as it is: from party level 4 the encounter roll's minimum spend leaves few kinds
  that fill the budget, so the Ogre (the one CR 2 most biomes allow) is the creature met most in
  the mines, the worlds' overgrown level and the fungal deep, and the mines are the classic Long
  run's deadliest level (52 wipes in 200 runs); the weights only choose among what the SRD budget
  allows, and the loot stays as generous as 0.11.0 (the owner's word).

### 9.7 The dev performance overlay

0.7.0's F1 overlay shows version, FPS, frame time, static memory and game counts. The owner asked
for "RAM use, FPS and such". What Godot 4.6 measures for us (`Performance` monitors, read in the
engine's class reference): `TIME_FPS`, `TIME_PROCESS`, `TIME_PHYSICS_PROCESS`, `MEMORY_STATIC` and
`MEMORY_STATIC_MAX` (debug builds only), `OBJECT_COUNT`, `OBJECT_RESOURCE_COUNT`,
`OBJECT_NODE_COUNT`, `OBJECT_ORPHAN_NODE_COUNT` (debug only), `RENDER_TOTAL_OBJECTS_IN_FRAME`,
`RENDER_TOTAL_PRIMITIVES_IN_FRAME`, `RENDER_TOTAL_DRAW_CALLS_IN_FRAME`, `RENDER_VIDEO_MEM_USED`,
`RENDER_TEXTURE_MEM_USED`, `RENDER_BUFFER_MEM_USED`, physics counts; and
`Performance.add_custom_monitor("Emberdeep/…", callable)` puts our own numbers in the same list
(and in the editor's debugger). What we add: the process's resident memory (RSS: `/proc/self/statm`
on Linux, the engine's static memory elsewhere, labelled as such), frame-time percentiles from a
ring of the last 600 frames, net bytes in and out per second per peer and snapshot sizes (counted
in `Net` where it sends and receives), round-trip time and loss from ENet's peer statistics, GM
request latency and queue length, and the game's own costs (events queued, the Presenter's queue,
`Lighting`, pathfinding, the state hash). Three levels on F1: off, compact (FPS, ms, MB in a
corner, also allowed in release builds as "Show FPS" in Settings), and full (graphs and every
number). `--perf-log=FILE` writes a CSV a second for `soak.sh` and the 2.5D comparison.

### 9.8 2.5D like Hades: how, and which way

**What Hades does:** a fixed three-quarter camera over rooms painted in 2D; characters made as 3D
models with hand-painted line work and rendered into sprites (MCV and Game Developer interviews);
the camera never turns. Cult of the Lamb gets a similar look with 2D sprites standing in a 3D
scene under a mostly fixed camera, with real lights doing much of the mood (Unity's case study).

**What our view must keep:** a square grid (the rules, `Rules.area()`, cover and paths are grid
maths and never change); procedurally grown rooms (no hand-painted rooms); the owner's art by file
name with a fallback shape; light and remembered tiles; mouse picking, path, threat and area
previews; tokens with badges and status icons; floaters; camera follow, zoom and peek; and every
test, bot and replay working, since the rules never see the view.

| Option | How | For | Against | Cost |
|---|---|---|---|---|
| A. **3D scene, orthographic camera, 2D sprites** (Cult of the Lamb's way; Hades' look) | floors and wall tops as quads, wall faces as upright quads (or a `MultiMeshInstance3D` per tile kind), built from the same square tile PNGs; `Camera3D` orthographic, pitched about 50-60° down, yaw 0°; tokens as `Sprite3D` billboards (fixed-Y, nearest filter); torches as `OmniLight3D`; fog and remembered tiles as a per-tile data texture the floor and wall shader read (from today's pure `Lighting`); picking by a ray to the floor plane | true depth: walls stand up and hide what is behind them; real light and soft shadows for "a lamp in a dark place"; the **floor and wall-top art stays the square 32 px PNGs**, so 2D art carries over and only wall faces and standing tokens are new; zoom and a later camera tilt are free; picking is one plane test | the biggest change of the view: every `_draw` in `map_view.gd`, the light overlay, area previews and floaters must be redone in 3D or projected; the Compatibility renderer (which we use for old laptops) has fewer lights per object; ui-shots under xvfb get slower | large (6-7 tracks) |
| B. 2D isometric `TileMapLayer` (diamond tiles, y-sort) | `TILE_SHAPE_ISOMETRIC`, tall wall tiles with a texture origin, y-sort on every layer (Godot's TileSet docs: isometric works best with y-sort on all sibling layers) | stays 2D; Godot's tile tools | all art redrawn as diamonds and four wall facings; the grid turns 45° so WASD moves diagonally on screen; walls hide tokens with no light to help; picking diamond maths; the light overlay redone anyway | large, and the owner's art redone |
| C. 2D three-quarter (Zelda / Stardew style) | the square grid stays; walls get a front face drawn below their top; tokens stand with their feet at the tile's centre and y-sort; floors squashed a little | cheapest; art close to today's | not the Hades look the owner asked for; no real depth or light | small-medium |

**Chosen: A, a 3D scene with an orthographic camera and 2D sprites, yaw 0°.** It is the only one
that gives the Hades feel (standing walls, depth, light pooling around a lamp) on rooms that grow at
run time, and the one that keeps the owner's square tile art. Yaw 0° keeps "up" on the keyboard as
"up" on the screen, since heroes move in four grid directions; a 45° diagonal view, the closest to
Hades, would make every key move diagonally on screen, so it is an owner's choice, not the
default. The 2D `MapView` stays as **Settings > Display > View: 2.5D / Top-down** through 0.13.0
(a fallback for old machines and a reference for tests), behind one view interface so `main.gd`
and the Presenter don't know which is drawing.

**The seam that makes it parallel:** first one small track pulls a `BoardView` interface out of
`MapView` (`refresh()`, `reload_art()`, `screen_to_tile()`, `tile_to_screen()`, camera follow,
zoom, peek and fit, `shows_creature()`, an overlay API for paths, areas, threat squares and pings,
and an anchor for floaters and the tooltip). Every caller today (`main.gd`, `dev_mode.gd`,
`ui_shots.gd`, `light_overlay.gd`, `presenter.gd`, 0.8.0's `area_preview.gd` and `cast_mode.gd`)
goes through it, with no picture changing. Then the 3D board, tokens, light and fog, overlays and
picking, the art pipeline and the checks go to separate tracks.

**Hard parts and how we meet them:**

- *Walls hiding heroes:* walls between the camera and a hero or the hovered tile fade to a low
  stub (a cut-away shader by distance to the heroes), and tokens behind any wall draw an outline
  (a second pass with depth test reversed), as isometric crawlers do.
- *Light in the Compatibility renderer:* one `OmniLight3D` per hero (at most six) plus a few
  fixed lights per biome; the per-object light limit and shadow support are checked in a spike
  first; if shadows cost too much on an Intel UHD 630, lights stay without shadows and the fog
  texture does the shading as today.
- *Pixel-art crispness:* sprites with nearest filtering, the camera's size snapped so a tile is a
  whole number of pixels at each zoom step, optional snapping of sprite positions to the pixel grid.
- *Text and effects:* floaters, the dice and the tooltips stay 2D on a `CanvasLayer`, placed with
  `Camera3D.unproject_position()`; rings, paths and areas are floor overlays (one quad per tile in
  a `MultiMesh`, or one overlay texture), drawn from the same squares the rules return.
- *Tests and bots:* the rules never change, so `run-tests.sh`, playtests, net tests and replays
  run as before (headless, no view); a new test round-trips `tile_to_screen` and `screen_to_tile`
  at every zoom and checks that every visible tile maps back to itself; `--ui-shots` runs in both
  views.

**The 2.5D art spec (by file name, as ever):** floors and wall tops keep `tiles/floor*.png` and
`tiles/wall*.png` (32x32, seen from above); new `tiles/wall_face.png` (32 wide x 48 tall, the
wall's front, variants `_2`…), `tiles/door_closed_face.png`, `door_open_face.png` and the other
door kinds' faces (32x48), `tiles/stairs_down_face.png`; tokens become **standing sprites**:
`tokens/hero_<class>.png`, `monsters/<key>.png` and the looks layers at 32 wide x 48 tall with the
feet at the bottom centre (a square 32x32 token still works: it stands on its tile as a card);
optional `_n.png` normal maps beside any of them for the lights; biome folders override all of it
(`regions/<biome>/tiles/wall_face.png`). Like Hades and Dead Cells, the owner may model in 3D and
render to sprites: a small Godot scene (`tools/render_sprites/`, an orthographic camera at the
game's pitch, transparent background, one PNG per pose, as Kenney's guide does) turns a `.glb`
model into the token PNGs, so the owner never has to draw a figure from the camera's angle by hand.
`make-placeholders.py` writes stand-ins of every new name.

### 9.9 Sources

Read on 25 December 2026, for what they say; nothing in the game is copied from them.

| Source | URL | Used for |
|---|---|---|
| SRD 5.2.1, Character Origins (Fantasy Grounds library's conversion) | https://www.fantasygrounds.com/library/5e/dd-srd-5-2-1/character-origins | 9.4: the nine species and their traits |
| SRD 5.2.1, Equipment (same) | https://www.fantasygrounds.com/library/5e/dd-srd-5-2-1/equipment | 9.5: counts, the gear list, no trinkets |
| SRD 5.2.1, Magic Items (same) | https://www.fantasygrounds.com/library/5e/dd-srd-5-2-1/magic-items | 9.5: rarities, categories, the values table |
| SRD 5.2.1, Gameplay Toolbox (same) | https://www.fantasygrounds.com/library/5e/dd-srd-5-2-1/gameplay-toolbox | 9.5: no treasure tables |
| Knave (Ben Milton), itch.io page (licence) | https://questingbeast.itch.io/knave | 9.5: CC BY 4.0, random gear tables |
| Cairn SRD (licence) | https://github.com/yochaigal/cairn/blob/main/cairn-srd.md | 9.5: checked, not used (CC-BY-SA 4.0) |
| Edge, on Slay the Spire's design (via PressReader) | https://www.pressreader.com/australia/edge/20190620/282351156287993 | 9.2: everything relevant on screen, familiar layout, colour per character |
| MCV/Develop, "Behind the art of Hades" | https://mcvuk.com/business-news/behind-the-art-of-hades-we-value-artistic-integrity-and-excellence-in-artistic-craft-at-supergiant-however-were-first-and-foremost-a-game-design-lead-team/ | 9.2, 9.8: 2D painted assets, 3D models in Maya, a colour script per biome |
| Game Developer, "Learn how Supergiant brought Hades' hand-painted characters to life" | https://gamedeveloper.com/art/learn-how-supergiant-brought-i-hades-i-hand-painted-characters-to-life | 9.8: 3D characters with hand-painted lines |
| Nat Rowley, "How Hades creates a responsive underworld" (section 8) | https://medium.com/@Nat.Rowley/how-hades-creates-a-responsive-underworld-915715a7c2a | 9.2: HUD at the edges, low-health pulse |
| Game Developer, "Art Design Deep Dive: giving back colors to cryptic worlds in Dead Cells" | https://gamedeveloper.com/production/art-design-deep-dive-giving-back-colors-to-cryptic-worlds-in-i-dead-cells-i- | 9.2, 9.6: palettes per biome by gradient maps, the contrast ladder for threats |
| Unity, "Creepy, cute, compelling: the recipe behind Cult of the Lamb" | https://unity.com/blog/games/recipe-behind-smash-hit-cult-of-the-lamb | 9.2, 9.8: 2.5D with a fixed camera, lighting |
| Nintendo Life, "Sea of Stars shares in-depth look at its combat" | https://nintendolife.com/news/2022/07/sea-of-stars-shares-in-depth-look-at-chrono-trigger-inspired-combat | 9.2: the counter shown on the threat |
| Xbox Accessibility Guidelines 101, text display | https://devdocs.xbox.com/build/game-principles/accessibility/xag-deep-dives/xag-101-text-display.md | 9.1, 9.3: minimum sizes, line length, a plain font |
| Atkinson Hyperlegible (Google Fonts repository, licence) | https://github.com/googlefonts/atkinson-hyperlegible | 9.3: SIL OFL 1.1 |
| Godot class reference: TileSet (isometric shape), TileMapLayer and CanvasItem (y-sort), Performance (monitors, custom monitors), via Context7's copy of docs.godotengine.org/en/stable | https://docs.godotengine.org/en/stable/classes/class_tileset.html, https://docs.godotengine.org/en/stable/classes/class_performance.html | 9.7, 9.8 |
| Kenney, "Rendering isometric sprites using Godot" | https://www.kenney.nl/knowledge-base/learning/rendering-isometric-sprites-using-godot | 9.8: the sprite render scene for the owner's models |

Not read for this note, though named in the owner's ask or the brief: Inscryption, Wildfrost,
Stardew Valley and Wildermyth's UI (only their well-known conventions are named in 9.2, marked so);
the Monk Skin Tone Scale's page (named as a model for the ramp; read it when the tones are picked).
