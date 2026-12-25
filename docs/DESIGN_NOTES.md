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
