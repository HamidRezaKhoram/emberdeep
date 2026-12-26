# How Emberdeep works right now

This page describes the game as it is in the code and data today, not as the roadmap plans it.
"**Now (0.7.0)**" marks what 0.7.0 played. Boxes marked **Coming in 0.8.0** describe what 0.8.0
added; 0.8.0 is now released and on `main` (commit `2360581`), so those boxes are part of the game
today. The "Known gaps" list at the end is updated for 0.12.0.

Every number here comes from a data file in `game/data/` (named in each section), from the code
that reads it, or from a run of the game (the playtest bot, the GM eval, `--dev-probe`). To change
a number, edit the file. [DATA.md](DATA.md) explains each key.

Contents: [A run](#1-a-run-from-start-to-end) ·
[Worlds](#2-worlds) · [The dungeon](#3-the-dungeon) · [Heroes](#4-heroes) ·
[Combat](#5-combat) · [Monsters](#6-monsters) · [Items](#7-items) ·
[The game master](#8-the-game-master) · [Playing together](#9-playing-together) ·
[Controls, menus, settings, dev mode](#10-controls-menus-settings-and-dev-mode) ·
[Look and sound](#11-look-sound-and-feel) · [Known gaps](#12-known-gaps-today)

---

## 1. A run from start to end

### Title screen

The title screen has **Continue** (only when a quick save exists), **Play here**, **Host for
friends**, **Join a friend**, **Settings**, **Credits** and **Quit**.

- **Play here**: a game on this computer. You can have 1 to 4 heroes on one screen
  ("Heroes on this screen"), taking turns (hot-seat).
- **Host for friends**: the same, but friends on your local network can join (section 9).
- **Join a friend**: find a hosted game on the network, or type its address.

The Play and Host cards also ask for:

| Field | What it does |
|---|---|
| Your name | your hero's name (24 characters at most) |
| Your hero | class, species and background; **Customize...** opens the hero creator, **Quick build** goes back to the suggested hero |
| Heroes on this screen | 1-4. Extra heroes are called "Companion 2", "Companion 3"..., and each takes the *next* class in the list (Fighter, Rogue, Cleric, Wizard) with that class's suggested build |
| World seed | blank: a new random world; a number: the same map every time |
| World | Random (the default: one of the four worlds, picked from the seed), Classic dungeon, or one of the four worlds by name |
| Game master | Offline storyteller, Local LLM or Claude API (section 8) |

### Making a hero

- **Quick build**: pick a class, species and background; the game fills in the rest with the
  SRD's suggestions (the standard array placed for the class, the background's +2/+1, skills by
  the class's preference list). The line under the pickers shows the level-1 hero you get.
- **Customize...** (the hero creator): standard array in your own order, or point buy
  (27 points, scores 8-15); your background's increase (+2 and +1, or +1 to all three of its
  abilities); your skills; a Human's Origin feat (Skilled, Alert or Savage Attacker); a Rogue's
  two Expertise skills; and, for a Fighter, kit A (Chain Mail, Greatsword) or kit B (Studded
  Leather, Scimitar, Longbow). A live preview shows HP, AC and attacks. Your choice is remembered.

Details and every number: [section 4](#4-heroes).

### The first room

A new delve starts in the **entrance hall**, a 7 x 6 square room (35 x 30 ft) with one closed
door in the middle of each wall. Every hero starts at level 1 with two potions of healing. The
GM describes the room. Nothing in the entrance hall is locked, trapped or hidden.

### Exploring

- Out of a fight, everyone moves freely, one square per key press (4 directions; no diagonals).
- **Walking into a closed door opens it.** Only then does the game build what is behind it: a
  short corridor and a new room. The map exists only where the party has been.
- A new room may hold creatures (40 %), an item (30 %), more doors, and from some depth a stair
  down. Creatures in it are asleep until a hero can see them.
- Gold squares on the map are unexplored doors. Locked doors, found traps and found secret doors
  have their own marks.
- **E** searches the room for hidden doors and traps (each hero once per room).
- **Z** takes a short rest if no creature is near.
- **Enter** lets you type to the GM ("I read the inscription"); it answers and may ask for a roll.

### Fights

As soon as any hero can see a creature (same room, or within 8 squares in a clear line), it
wakes and **initiative** is rolled. The game switches to turns: each hero gets 6 squares of
movement, one action, one bonus action and one reaction. Walk into a foe to hit it; F shoots or
casts; Space ends the turn. When no creature is awake any more, the fight is
over, XP is shared and heroes who earned it level up. Details: [section 5](#5-combat).

### Going down

Each level has **one stair down**, in a room at least 4 doors from the level's start. With every standing
hero in that room, a hero on the stairs presses **E** and the party goes down to a new, harder
level ([section 3](#stairs-and-levels)).

### Losing, and starting again

- A hero at 0 HP is **dying**: death saves on their turn, or a friend can steady them or give
  them a potion.
- **When no hero is conscious, the run is over** ("The party has fallen"). This counts dying and
  stable heroes as fallen too, so a party whose last standing hero drops loses even if the others
  could still have been saved.
- Press **R** (pad Start) for a new delve. Online, only the host can; everyone still connected
  comes back. Every hero starts again at **level 1** with the same class, species, background
  and build; nothing carries over (a roguelite run). The seed box decides the map: blank gives a
  new map, a typed seed gives the same one again.

### What ends a run (0.10.0)

**A run has a length and a goal.** Short is 2 levels, Standard 3, Long 5 (`dungeon.json`
`goal.run_lengths`; Settings' `[game] run_length`, the lobby, or `--run-length=`). The last level
has no stairs down: deep on it (at least 5 doors from its landing; for certain once it has 12
rooms) one door opens onto **the lair**, the delve's heart, named by the world ("The Court
Kitchen", "Howe of the Seated King", "Heart of the Mill", "The Goblin King's Cave"; "lair" in the
classic dungeon). In it waits the world's **dread creature**, an SRD 5.2.1 stat block of CR 3
met nowhere else, with an escort of up to four creatures of one kind from the party's High budget
(less the dread creature's own XP; by the time the party gets there it is usually level 5):

| World | Dread creature (SRD) | Called | Escort | Survivors' title |
|---|---|---|---|---|
| The Hollow Hill | Green Hag | Housekeeper of the Hill | Court sentinels, empty champions, hobs of the hill | Hag-Bane |
| Hearthmere | Wight | Seated King | drowned thanes, howe-dwellers, corpse-eaters, oath-mail | Howe-Breaker |
| The Saltmill | Winter Wolf | White Wolf of the North | Northwife's wolves, birch-lurkers | Mill-Bringer |
| Spindlefell | Hobgoblin Captain | Goblin King | goblins, goblin guardsmen, burrow-brutes | Rhyme-Singer |
| Classic dungeon | Owlbear | Owlbear | darkmantles, giant spiders, giant bats | Lair-Breaker |

It speaks its world's words when it first sees you. **The delve is won** when it has fallen and
the fight is over; **it is lost** when no hero is conscious. Either way the **end screen** shows
the world, seed, run length and how deep you came; the closing paragraph (the GM's, or the
world's own line); rooms, fights, rounds, creatures felled, the threat clock and the secrets
known; per hero the damage dealt and taken, critical hits, natural 1s, downs, potions and
spells; the creatures felled by kind, who got whom back up, the omens and the fallen. Every
number is counted from the game's events. **New delve** starts again with the same party (those
who lived through a win carry the lair's title, a name only: everyone is level 1 again), **Change
heroes** goes back to the play page, **Title** to the title screen. R still starts a new delve.

**The chronicle** (`user://chronicle/`): each ended delve is kept as a text page and a line in
`chronicle.json`. The next delve's world memory carries one line of those who went before ("Ann
the Hag-Bane, Bob and Cy went down into The Hollow Hill and felled the Housekeeper of the Hill."),
and a hero whose name lived through a win starts with its title.

A game started with no run length (saves and replays from before 0.10.0) has no goal: its levels
go on until a wipe, as they did. The balance bot plays whole runs with `--runs=standard`
([TESTING.md](TESTING.md#whole-runs-0100)).

---

## 2. Worlds

Data: `game/data/settings/*.json` (schema: [settings/README.md](settings/README.md)).

A **world** (a "setting" in the code) gives the same dungeon a different story. It changes words,
never numbers: room names and lines, creature names, item names, the GM's tone, people, secrets
and portents. The map's layout, the creatures' stats and the dice are the same whatever the world;
since 0.12.0 each world also has its own biomes, one per level, which re-weigh which room kinds,
creatures and traps come up ([DATA.md](DATA.md#biomes)).

| World (id) | Feel (its `tone`) | Based on (public domain) | Entrance hall is called |
|---|---|---|---|
| The Hollow Hill (`hollow_hill`) | mystic, courteous, uncanny, warm-lit | The Mabinogion; Yeats' Irish fairy tales | The Green Door |
| Hearthmere (`merehall`) | grim, hearth-warm, heroic, fated | Beowulf; the Saga of Grettir | The Mere-Stair |
| The Saltmill Under Copperfell (`saltmill`) | old, rhythmic, frost and hearth, solemn with humour | the Kalevala | The Ninth Lock |
| Spindlefell (`spindlefell`) | cozy, wry, bedtime-story, rising danger | The Princess and the Goblin | The Lamp-Rack Gallery |
| Classic dungeon (no file) | plain: room kinds as names ("crypt"), SRD creature names | - | entrance hall |

### How a world is picked

The **World** menu on the Play and Host cards (remembered between games): **Random** (the default)
picks one of the four worlds from the seed, so the same seed always gets the same world, and
never the classic dungeon. **Classic dungeon** has no world. Or pick a world by name. On the
command line: `--world=hollow_hill|merehall|saltmill|spindlefell|random|classic`.

### What a world changes

| Part | What each world file has |
|---|---|
| Room names and lines | a name and 2 description lines for each of the 12 room kinds (the 10 below, the entrance hall and the stair landing). "crypt" is the Barrow Niche in the Hollow Hill, the Howe-Chamber in Hearthmere, the Ice Graves in the Saltmill and the Collapsed Drift in Spindlefell |
| Creature names | a name, a description, a want and a voice for each of the 23 creatures: a Wolf is a "hill-hound", "mere-wolf", "Northwife's wolf" or "goblin hound"; an Ogre a "bogle", "mere-walker", "swamp-sunk" or "rock-eater". Stats always come from the SRD stat block |
| Items | a d20 table of 20 curios found in rooms and rolled for new heroes ("a feast-cake that is still warm", "a whalebone game piece"), and 4-5 magic items of its own ("The Lamp That Needs No Oil") (0.11.0) |
| Potion name | how the healing potion is called ("a stoppered cup of hill-mead"); it is still a real Potion of Healing |
| GM tone | the blurb, what the dungeon is, how to speak; added to the GM's prompt |
| People | 3 named people with a want and a fear each (Old Mother Brannock, Granny Spindle...) |
| Secrets | 6 secrets the GM may reveal, at most 3 offered at a time, in an order shuffled per seed |
| Portents | 3 lines the threat clock brings in (below) |
| Offline lines | the offline storyteller's lines after checks, fights, idle talk and short rests |
| Door lines | 2 lines each for a locked door, a trap, a secret door and the stairs |
| Music and ambience | looked up per world first: `music/<world>/explore.ogg`, `ambience/<world>/<room kind>.ogg`, then the shared `music/explore.ogg` and `ambience/<room kind>.ogg`. No world has its own files yet, so all worlds sound the same today |

Since 0.12.0 the world **changes by depth**: each dungeon level is one **biome** of its world
(the classic dungeon's cellars, overgrown level, mines, crypt and fungal deep; each world's own
three, then the overgrown level or the mines by the seed, then the fungal deep). A biome weighs
which room kinds, creatures and traps come up, and sets the look, the sound and the words
([section 3, Biomes](#biomes-0120); [DATA.md](DATA.md#biomes)).

### The threat clock and portents

Worlds only (the classic dungeon has none). Data: `balance.json` `gm`.

- The clock has **6 steps**. It moves one step every **3 doors opened**, after a fight of
  **6 rounds or more**, and on a failed ability check that rolled a **natural 1** (a GM's check,
  a lock, a trap, steadying a friend; not a search).
- At steps **2, 4 and 6** the world's next portent is handed to the GM to work into the story
  ("The candles begin, for the first time in a century, to drip."). The offline storyteller tells
  it as written.
- When the clock is full nothing more happens yet: no extra creatures, no other stakes.
- **The omens line** (0.10.0): under the banner, "Omens", the clock as six pips with "4/6", and the
  newest portent in the world's words; its tooltip lists every omen so far and how the clock
  moves. Hidden in the classic dungeon and until the clock first moves.

### Secrets

Each world has 6 secrets ("Iron does not hurt the hill-folk; it reminds them of the bargain they
broke."). Each GM turn sees up to 3 not yet revealed and may reveal one with `reveal_secret`; the
log says "A secret of The Hollow Hill comes to light (2 of 6 known)". Secrets are story only: none
opens a door or changes a number.

### World memory

A short record of what this delve has established, shown to the GM every turn so it keeps names
and promises straight (code: `scripts/gm/world_memory.gd`).

| Kind | Written by | Kept |
|---|---|---|
| npc (a named person) | the GM (`remember`) | newest 8 |
| quest (a promise or task) | the GM | newest 6 |
| place (a named place) | the GM | newest 6 |
| secret (revealed) | the game itself | newest 8 |
| fallen (a hero who died, and where) | the game itself | newest 6 |

The GM sees up to 14 of these lines: what was noted in the room you stand in first, then quests,
then the newest. Lines that read like instructions to a model are refused. The memory is saved
with the game and lasts for one delve.

---

## 3. The dungeon

Data: `game/data/rules/dungeon.json`, `game/data/srd/traps.json`. Code:
`scripts/world/dungeon_generator.gd`. Background: [MAP_GENERATION.md](MAP_GENERATION.md).

### Door-driven growth

1. The **entrance hall** (7 x 6 squares) starts with a closed door on each of its 4 walls.
2. Opening a door builds what is behind it, from the seed and the door's position: a corridor
   1-4 squares long, then a room 4-9 deep and 4-8 wide. Up to 8 layouts are tried; after 4 failed
   tries the room shrinks to 3-4 by 3-4. If nothing fits, the doorway becomes **rubble**.
3. The new room gets a door on each of its other three walls with a **60 %** chance each
   (**40 %** once it is 6 or more rooms from the level's start).
4. **The dungeon never seals itself:** if no ordinary door is left anywhere, one is punched into
   the newest room with space. Locked doors can always be forced, so there is always a way on
   without finding a secret.
5. The same seed and the same doors opened in the same order always give the same map.

### Room kinds

Chamber, hall, shrine, crypt, storeroom, cavern, library, barracks, well room, kennel (weighted
by the level's biome since 0.12.0: storerooms in the cellars, kennels and caverns in the
overgrown level, crypts and shrines in the crypt), plus the entrance hall and the stair landing.
The kind changes the room's name, its description, its ambience sound and whether it is a haven;
what is inside follows the biome (below).

### Biomes (0.12.0)

The deeper you go, the more the world changes: each level is one biome (`scripts/world/biomes.gd`,
`data/rules/biomes.json`, each world's `biomes`), a pure function of the world, the level and the
seed, so saves, replays and every peer agree with nothing saved or sent; every room carries it as
its `region`.

| | Level 1 | Level 2 | Level 3 | Level 4 | Level 5+ |
|---|---|---|---|---|---|
| Classic dungeon | The Cellars | The Overgrown Halls | The Old Mines | The Crypt | The Fungal Deep |
| The Hollow Hill | The Root Hollows | The Barrows | The Under-Court | The Wildwood or The Iron Seams (seed) | The Pale Garden |
| Hearthmere | The Howes | The Sea-Caves | The Drowned Hall | The Ash-Roots or The Hoard-Diggings | The Rot-Lights |
| The Saltmill | The Ice Graves | The Black River | The Mill Deeps | The Sown Wood or The Copper Workings | The Lantern Bog |
| Spindlefell | The Old Workings | The Goblin Warrens | The Sump | The Garden Drifts or The Singing Seams | The Dreaming Deep |

A world's level 4 is the shared overgrown level or the mines (the seed picks, named the world's
way), level 5 and below the shared fungal deep. A Standard run (3 levels) shows three biomes, a
Long run (5) all five; the lair keeps the biome of its level.

What a biome changes:

- **Rooms:** the room kinds' weights (storerooms in the cellars, kennels and caverns in the
  overgrown level, barracks and caverns in the mines, crypts and shrines in the crypt) and their
  names and lines ("Bramble Den", "Rail Junction", "Ossuary"; a world's in its own voice).
- **Creatures:** encounter weights by creature (only among the kinds the SRD XP budget and the CR
  cap allow, so fights are no harder, only different): rats, kobolds and the Swarm of Rats in the
  cellars; wolves, spiders, centipedes, Giant Bats and the Swarm of Insects in the overgrown
  level; kobolds, goblins, grimlocks, hobgoblins, the Rust Monster, the Swarm of Bats and the
  Steam Mephit in the mines; skeletons, zombies, ghouls, shadows, the Specter in the crypt; oozes,
  the Violet Fungus, darkmantles and the Gelatinous Cube in the fungal deep; the worlds' own add
  the Giant Crab (sea-caves, black river, sump), the Sahuagin Warrior (sea-caves), the Ice Mephit
  (ice graves).
  Ten creatures come only through the biomes that name them (`biome_only`, below in section 6).
- **Traps and doors:** trap weights (the Collapsing Roof in the mines, pits in the overgrown
  level), how the depth's locked and trapped odds are shared (more traps in the mines, more locks
  in the crypt; the secret odds stay the depth's).
- **Loot:** each band adds gear in the biome's tone (miner's gear in the mines). Loot is as
  generous as in 0.11.0.
- **Look:** its own tiles (`art/regions/<biome>/tiles/`, stand-ins recoloured from the grey set by
  a gradient map, `scripts/recolour-biome.py`), its torchlight colour and the cold tint on
  remembered squares, and view-only floor dressing from the seed (roots and vines, rails and coal,
  bones, puddles, mushrooms, ice, kelp, webs, salt, gold). Floors are dark so tokens, items and
  numbers stand 3:1 over them (the contrast ladder).
- **Sound:** music `music/<world>/<biome>/`, then the world's, then the shared; an ambience bed
  per biome under the rooms' own; a 2-second crossfade on the stairs and when a game loads.
- **Words:** the GM's STATE has `location.biome {id, name, line}` (and `from` on the stairs); the
  story page opens each level with "Level 2 · The Overgrown Halls", the map shows it above the
  landing, the narration on the stairs names the change (offline too), and where you are (top
  left) names the biome.
- The dev panel's Jump tab goes to any world's biome; the Gallery's Biomes page shows each
  biome's palette, tiles and dressing; `--dev-shots` takes `biome-<world>-<id>` for every one.

### Depth, and what it changes

A room's **depth** is how many doors it is from the entrance (on deeper levels, counted on from
the level's start, see below). Depth changes:

| What | Depth 0-1 | 2-3 | 4 | 5-7 | 8-9 | 10-19 | 20+ |
|---|---|---|---|---|---|---|---|
| Fight difficulty (SRD XP budget) | Low x 0.5 | Low x 0.75 | Low x 0.75 | Moderate x 1.33 | Moderate x 1.33 (High x 1.33 from 9) | High x 1.33 | High x 1.33 |
| Strongest creature allowed by depth | CR 1/8 | CR 1/4 | CR 1/2 | CR 1/2 | CR 1/2 | CR 1 | CR 2 |
| Doors: locked / trapped / secret | 0 / 0 / 0 at depth 0; 12 / 6 / 8 % at 1 | 12 / 6 / 8 % | 14 / 10 / 10 % | 14 / 10 / 10 % | 16 / 14 / 10 % | 16 / 14 / 10 % | 16 / 14 / 10 % |
| Traps that can appear | depth 1: poisoned needle, hidden pit | + poisoned darts | + spiked pit | + collapsing roof (5+) | all five | all five | all five |

The CR cap is the higher of the depth's and the party's (a level-3 party already meets CR 1/2
creatures). Fights are covered in [section 6](#how-rooms-get-creatures).

### Door kinds

Every new door rolls its kind (odds above, by the depth of the room the door is on). The rest are
plain doors.

| Kind | What you see | How to get through |
|---|---|---|
| Plain | a gold door | walk into it |
| Locked | a door with a keyhole | walk into it. A hero with **Thieves' Tools** (a Rogue, or anyone with the Criminal background) **picks** it: Dexterity + Proficiency Bonus, DC 15, with Advantage if they also have Sleight of Hand. Anyone else **forces** it: Strength (Athletics), DC 15. Forcing is always loud, and so is a failed pick: sleeping creatures within 8 squares wake (walls don't stop the noise). Out of a fight you can retry as often as you like; in a fight each try is your action |
| Trapped | looks like a plain (or locked) door until someone finds the trap | a trap nobody found goes off on the hero who opens the door, then it is spent. A found trap shows a red cross; walking into the door makes it safe (below) |
| Secret | plain wall until found | found by a search (Wisdom (Perception) DC 15) or by passive Perception 15 when a hero stands next to it. Then it is an ordinary door. The room behind a secret door always holds an item |

The GM can also lock a door, or hide one trap on it, once per room (`secure_door`).

### Traps

All five from the SRD 5.2.1 Traps chapter. Each sits on a door. Damage and DCs step up with the
**highest level in the party** (the SRD's level tiers; the game reaches the level-5 tier).

| Trap | From depth | Found by | Making it safe | When it goes off (levels 1-4) | Levels 5+ |
|---|---|---|---|---|---|
| Poisoned needle (in a lock: the door is locked too) | 1 | Perception DC 15 | Dexterity (Sleight of Hand) DC 15, or Thieves' Tools DC 15; a failure sets it off | Constitution save DC 11 or 1d10 poison, half on a save | DC 13, 2d10 |
| Hidden pit | 1 | Investigation DC 15 (search only, never passive) | no check once found | 1d6 bludgeoning, no save | 3d6 |
| Poisoned darts | 2 | Perception DC 15 | no check once found | 1d3 darts, each 1d6 poison unless a Dexterity save DC 13 | 2d6 a dart |
| Spiked pit | 4 | Investigation DC 15 | no check once found | 1d6 bludgeoning + 2d8 piercing, no save | 3d6 + 3d8 |
| Collapsing roof | 5 | Perception DC 11 | no check once found | Dexterity save DC 13 or 2d10 bludgeoning, half on a save | DC 15, 4d10 |

### Searching

**E** (pad: right stick down) in a room: the hero rolls one d20 and adds Wisdom (Perception) and,
separately, Intelligence (Investigation); every hidden door and trap in the room is checked
against its own skill and DC. Each hero may search a room once. In a fight it is the hero's
action. Corridors can't be searched. If the GM hinted at a secret door in this room, searches
there have Advantage and passive Perception counts +5.

**Passive Perception** (10 + Wisdom (Perception) bonus) is checked every time a hero steps next to
a hidden door or trap: if it reaches the DC, the hero notices it without rolling.

### Stairs and levels

- Each level has **one stair down**. A room at least **4 doors from the level's start** gets it with a
  **15 %** chance; once the level has **14 rooms**, the next room deep enough always gets it. The
  stair is the room's centre square.
- To go down: out of a fight, every standing hero in the stairs' room, one of them on the stair
  presses **E**. If someone is elsewhere, the game says who; the host can press E again to take
  everyone down anyway.
- **What changes per level:** the new level is a fresh map built from the seed and the level
  number. Its start room is a **stair landing** at depth level x 4 (level 2 starts at depth 4,
  level 3 at 8, level 4 at 12...), so creatures, CR caps, door odds and traps follow the deeper
  bands above. Each level is a new biome (above): its room kinds, creatures, traps, look and
  sound. The world stays the same.
- Heroes keep their HP, Hit Point Dice, items, XP and levels. Creatures and items left on the
  level above are gone. There are no stairs back up and no limit on how deep you go.
- In the bot playtests (300 games of 12 rooms), 142 games took the stairs at least once.

### Havens (0.10.0)

In a run with a goal, some room kinds of each world are **havens**: the Hollow Hill's Guest Bower
and Wonder Mound, Hearthmere's Hearth of Oaths and Firelit Pool, the Saltmill's Sauna House and
Bear-Skull Shrine, Spindlefell's Last Lamp and Pasty and Powder Store (the classic dungeon has
none). When one opens, a warm line from the world comes into the story, and the GM's room facts
say `haven`. A long rest may be taken in a haven as well as at the landing or by the stairs, and
there it is broken only one time in twenty (5 %) instead of one in five.

### Rests

**Short rest (now):** **Z** (pad LB), called by any standing hero. Not allowed during a fight,
while a hero is dying, or with any creature (awake or asleep) within 8 squares of a standing
hero. Every hero with at least 1 HP then spends Hit Point Dice: each die is rolled + Constitution
modifier (at least 1 HP each). The game spends a die only while the hero is missing at least one
die's average, so none is wasted on a scratch. A short rest also gives back one Second Wind, every
Action Surge and one Channel Divinity. There is no limit on how many short rests you take, but
Hit Point Dice only come back with a new level (one die per level gained) or a new delve.

**Long rest (now):** none.

> **Coming in 0.8.0 (merging now): long rests** (`feat/spells`; `balance.json` `long_rest`).
> Once per level of the deep, out of a fight, with the whole standing party in the level's
> landing (or the entrance hall) or in the room of the stairs down, and no creature within 8
> squares. On the character sheet's **Long rest** button. Everyone standing gets back every HP,
> every Hit Point Die, every spell slot and feature use. **One time in five** (20 %), wandering
> creatures for that depth come out of the dark instead: the rest gives nothing and a fight
> starts; you may try again after the fight. Wizards also get **Arcane Recovery** (on a short rest,
> once per long rest, spell slots back up to half the Wizard's level).

---

## 4. Heroes

Data: `game/data/rules/heroes.json`, `game/data/srd/skills.json`, `game/data/srd/spells.json`.
Code: `scripts/core/character.gd`. All rules follow the SRD 5.2.1; only what the engine plays is in
the data.

### Classes, species, backgrounds

| Class | Hit die | Weapon (melee) | Ranged option | Armor | Skills to pick | Special at level 1 |
|---|---|---|---|---|---|---|
| Fighter | d10 | Greatsword 2d6 | none (kit B: Longbow 1d8, 150/600 ft) | Chain Mail (kit B: Studded Leather) | 2 of 9 | Defense style (+1 AC in armor); **Second Wind** (a bonus action: 1d10 + level HP, 2 uses) |
| Rogue | d8 | Shortsword 1d6 | Shortbow 1d6, 80/320 ft | Leather | 4 of 10 | **Sneak Attack** 1d6; **Expertise** in 2 skills; Thieves' Tools |
| Cleric | d8 | Mace 1d6 | **Sacred Flame** cantrip, 60 ft, Dex save or 1d8 radiant | Chain Shirt + Shield | 2 of 5 | Spellcasting (Wisdom), but only this cantrip today |
| Wizard | d6 | Dagger 1d4 | **Fire Bolt** cantrip, 120 ft, spell attack, 1d10 fire | none | 2 of 7 | Spellcasting (Intelligence), but only this cantrip today |

| Species | What it gives |
|---|---|
| Dwarf | +1 HP per level (Dwarven Toughness) |
| Elf | one skill of Insight, Perception or Survival (Keen Senses) |
| Halfling | Luck: a natural 1 on an attack, check or save is rolled again once |
| Human | one skill of any kind (Skillful) and an Origin feat: Skilled by default (Versatile), or Alert or Savage Attacker in the hero creator |

All four have a speed of 30 ft (6 squares). Darkvision, resistances and the other species traits
are not played yet.

| Background | Abilities it raises | Skills | Origin feat |
|---|---|---|---|
| Acolyte | Int, Wis, Cha | Insight, Religion | Magic Initiate (Cleric): no effect yet |
| Criminal | Dex, Con, Int | Sleight of Hand, Stealth | Alert (+Proficiency Bonus to initiative); also Thieves' Tools |
| Sage | Con, Int, Wis | Arcana, History | Magic Initiate (Wizard): no effect yet |
| Soldier | Str, Dex, Con | Athletics, Intimidation | Savage Attacker (roll weapon damage twice, keep the higher) |

**Feats:** Alert, Savage Attacker, Skilled (+3 skills), Magic Initiate (listed, does nothing yet).

### Ability scores

- **Standard array** 15, 14, 13, 12, 10, 8. Quick build places it by the SRD's suggestion for the
  class; the creator lets you place it yourself.
- **Point buy**: 27 points; 8 costs 0, then 9 = 1, 10 = 2, 11 = 3, 12 = 4, 13 = 5, 14 = 7, 15 = 9.
- Then the background: +2 and +1, or +1 to each of its three abilities (quick build picks the
  best for the class). No score above 20.

### The four quick builds at level 1

Each class's suggested species and background (what Quick build and hot-seat companions use),
read from the engine (`Character.build()`):

| Hero | Scores (Str Dex Con Int Wis Cha) | HP | AC | Melee | Ranged | Initiative | Skills | Feats |
|---|---|---|---|---|---|---|---|---|
| Human Soldier **Fighter** | 17 14 14 8 10 12 | 12 | 17 | Greatsword +5, 2d6+3 | none | +2 | 8 (Athletics, Intimidation, Perception, Survival, Acrobatics, Insight, History, Animal Handling) | Savage Attacker, Skilled |
| (Fighter, kit B) | same | 12 | 15 | Scimitar +5, 1d6+3 | Longbow +4, 1d8+2, 150/600 ft | +2 | same | same |
| Halfling Criminal **Rogue** | 12 17 14 14 10 8 | 10 | 14 | Shortsword +5, 1d6+3 | Shortbow +5, 1d6+3, 80/320 ft | +5 | 6, Expertise in Stealth and Perception | Alert, Luck |
| Dwarf Acolyte **Cleric** | 14 8 13 10 16 14 | 10 | 14 | Mace +4, 1d6+2 | Sacred Flame, save DC 13, 1d8 radiant, 60 ft | -1 | 4 (Insight, Religion, Medicine, Persuasion) | Magic Initiate (no effect) |
| Elf Sage **Wizard** | 8 12 14 17 14 10 | 8 | 11 | Dagger +3, 1d4+1 | Fire Bolt +5, 1d10 fire, 120 ft | +1 | 5 (Arcana, History, Investigation, Insight, Perception) | Magic Initiate (no effect) |

### Levels 1-5

Data: `heroes.json` `levels`, `balance.json` `advancement`.

- **XP to reach a level** (SRD): level 2 at 300, 3 at 900, 4 at 2,700, 5 at 6,500. Level 5 is the cap.
- **xp_multiplier = 12**: a creature's SRD XP is multiplied by 12, because a delve is one evening,
  not a campaign. A Goblin (50 XP) gives the party 600. The XP is split evenly among every hero
  who isn't dead (dying and stable heroes share too), whoever struck the blow.
- Level-ups happen right after the fight ends (or at once if the creature fell outside a fight).
- **Each level:** one more Hit Point Die; max HP grows by the class's fixed value + Con modifier
  (Fighter 6, Rogue 5, Cleric 5, Wizard 4; Dwarf +1); current HP grows by the same. Proficiency
  Bonus is +2 at levels 1-4 and +3 at 5. At level 4 every class takes the Ability Score
  Improvement (the game picks +2 to the main ability). Cantrips get stronger at level 5 (Fire
  Bolt 2d10, Sacred Flame 2d8).
- Bot playtests: median level 2 by room 8 and 3 by room 12; 4.6 level-ups per game.

| Level | Fighter | Rogue | Cleric | Wizard |
|---|---|---|---|---|
| 2 | **Action Surge** (one extra action, 1 use, back on a short rest); Tactical Mind (not played) | **Cunning Action** (Dash and Disengage as a bonus action; no Hide yet) | **Channel Divinity: Divine Spark** (2 uses: 1d8 + Wis HP to someone within 30 ft, or a foe takes that much radiant, Con save for half); Turn Undead (not played) | **Scholar** (Expertise in one of its skills) |
| 3 | **Improved Critical** (crit on 19-20); **Remarkable Athlete** (Advantage on initiative) | **Steady Aim** (a bonus action before moving: Advantage on the next attack, then no more moving); Thief (not played) | Life Domain (not played) | **Potent Cantrip** (a missed or saved cantrip still does half) |
| 4 | Ability Score Improvement | Ability Score Improvement | Ability Score Improvement | Ability Score Improvement |
| 5 | **Extra Attack** (two attacks per Attack action); Tactical Shift (not played) | **Uncanny Dodge** (reaction: halve a hit's damage, taken for you); Cunning Strike (not played); Sneak Attack 3d6 | Sear Undead (not played) | Memorize Spell (not played) |
| Uses by level 1-5 | Second Wind 2, 2, 2, 3, 3 | Sneak Attack 1d6, 1d6, 2d6, 2d6, 3d6 | Channel Divinity 0, 2, 2, 2, 2 | - |

Quick-build HP by level (engine): Fighter 12 / 20 / 28 / 36 / 44; Rogue 10 / 17 / 24 / 31 / 38;
Cleric 10 / 17 / 24 / 31 / 38; Wizard 8 / 14 / 20 / 26 / 32.

### Healing and staying up

| What | Amount | Cost | Back |
|---|---|---|---|
| Potion of healing (Q) | 2d4 + 2 HP; given to a dying ally next to you, they are back on their feet | a bonus action in a fight; free outside | used up |
| Second Wind (C, Fighter) | 1d10 + Fighter level HP | a bonus action in a fight; free outside | one use per short rest |
| Divine Spark (C, Cleric 2+) | 1d8 + Wis modifier HP, someone within 30 ft you can see (the most hurt) | the action | one use per short rest |
| Short rest (Z) | Hit Point Dice (see section 3) | an hour, out of danger | Hit Point Dice: only with a new level or a new delve |
| Steadying a dying ally | walk into them: Wisdom (Medicine) DC 10; on a success they are stable | the action in a fight | - |
| After a fight | stable heroes come to with 1 HP | - | - |

> **Coming in 0.8.0 (merging now): saves, spells, conditions.**
>
> - **Saving throws** (`feat/conditions`): each class adds its Proficiency Bonus to two saves
>   (Fighter Str and Con, Rogue Dex and Int, Cleric Wis and Cha, Wizard Int and Wis). Creatures
>   use their stat block's saves. Weapons, creature attacks and traps get damage types, and
>   creatures their resistances, vulnerabilities and immunities (a Skeleton takes double from a
>   mace, a Zombie ignores poison); a Dwarf halves poison and has Advantage against being
>   Poisoned, a Halfling against being Frightened.
> - **Spells** (`feat/spells`; `data/srd/spells.json`, 34 SRD spells). The Cleric and the Wizard
>   both have 3 cantrips at levels 1-3 and 4 at levels 4-5; prepared spells 4, 5, 6, 7, 9 at
>   levels 1-5; spell slots by level: 2 first-level / 3 / 4+2 / 4+3 / 4+3+2. Slots come back only
>   on a long rest. Concentration (one such spell at a time; a Con save at DC 10 or half the
>   damage keeps it), upcasting, one levelled spell a turn.
>   - **Cleric** cantrips: Sacred Flame, Guidance, Light, Spare the Dying. Spells: Bless, Cure
>     Wounds, Guiding Bolt, Healing Word (prepared at level 1), Shield of Faith, Inflict Wounds;
>     level 2: Aid, Hold Person, Lesser Restoration, Prayer of Healing, Spiritual Weapon; level 3:
>     Spirit Guardians, Mass Healing Word, Revivify.
>   - **Wizard** cantrips: Fire Bolt, Ray of Frost, Light, Shocking Grasp. A spellbook of 6 spells
>     (+2 a level). Spells: Magic Missile, Sleep, Shield, Mage Armor (prepared at level 1), Burning
>     Hands, Thunderwave, Ray of Sickness; level 2: Scorching Ray, Misty Step, Hold Person,
>     Shatter, Web; level 3: Fireball, Lightning Bolt. Shield is cast for you when it would turn a
>     hit into a miss.
>   - The hero creator and the character sheet get a **Spells** card. Magic Initiate and Memorize
>     Spell still do nothing.
> - **Conditions** (`feat/conditions`; `data/rules/conditions.json`): Blinded, Frightened,
>   Grappled, Incapacitated, Invisible, Paralyzed, Poisoned, Prone, Restrained, Unconscious, each
>   with its SRD effects (Advantage and Disadvantage, Speed 0, failed saves, crits within 5 ft,
>   lost turns), durations and immunities. Icons on tokens and the turn bar.
> - **New class features** (`feat/traits`): Weapon Mastery for Fighters and Rogues (Graze, Vex,
>   Sap, Slow, Topple, Push, Cleave; ten more weapons in the data); Fighting Styles (Defense,
>   Archery, Great Weapon Fighting) and Divine Orders (Protector, Thaumaturge) on the creator's
>   Gear card; Turn Undead (Cleric 2) with Sear Undead (Cleric 5); Preserve Life (Life Domain,
>   Cleric 3).
> - **Heroic Inspiration** (`feat/gm8`): a hero holds at most one. While it is "armed" (the
>   default), the first failed attack, save, check or death save rolls its lowest d20 again. H
>   keeps it for later or arms it again. On these branches only the GM (`inspire`, at most one a
>   room and eight a delve) and the dev mode give it.

---

## 5. Combat

Code: `scripts/core/game_state.gd`, `scripts/core/resolve.gd`. Numbers: `balance.json`.

### Starting a fight, initiative

- A creature wakes when any conscious hero is in its room, or within **8 squares** of it with a
  clear line of sight. Loud doors wake creatures within 8 squares through walls. A creature the GM
  adds comes in awake. Anything awake starts a fight.
- **Initiative:** d20 + Dexterity modifier (+ Proficiency Bonus with Alert; Advantage with
  Remarkable Athlete). Ties go to the higher Dexterity, then heroes in party order, then
  creatures. Dead heroes are left out; creatures that wake later, and friends who join, slot in at
  their roll.
- The **turn bar** over the map shows who acts and who is next.

### A hero's turn

| You have | Used for |
|---|---|
| 6 moves (30 ft, one square each, 4 directions) | walking; Dash adds another 6 |
| 1 action | an attack (two with Extra Attack), a shot or a cantrip, Disengage, Dash, picking or forcing a lock, making a trap safe, searching, steadying a dying ally, Divine Spark |
| 1 bonus action | a potion (yours, or for a dying ally next to you), Second Wind, Steady Aim, and (with Cunning Action) Dash or Disengage |
| 1 reaction (back at the start of your turn) | opportunity attacks and Uncanny Dodge, taken for you automatically |
| Action Surge (Fighter 2+) | after the action is spent: one more action |

The turn ends with **Space**, or by itself once you have no moves, no action and no bonus action
worth taking.

### Attacks

- **Melee:** walk into a foe next to you (up, down, left or right). d20 + attack bonus against its
  AC. A natural 20 always hits and is a **critical hit** (damage dice doubled; 19-20 with
  Improved Critical); a natural 1 always misses.
- **Ranged weapons and cantrips (F):** F opens the aim, the move keys or Tab pick a foe, F again
  shoots, Esc puts it away. You need to see the foe (same room, or 8 squares in a clear line) and
  it must be within long range. **Disadvantage** beyond normal range, or while an awake foe stands
  in any of the 8 squares around you. Sacred Flame is a saving throw (Dex save against your spell
  save DC), so neither applies to it.
- **Sneak Attack (Rogue):** extra dice once per turn (anyone's turn), with the shortsword or
  shortbow, when another conscious hero stands next to the target (diagonals count) or you have
  Advantage, and the roll has no Disadvantage.
- **Savage Attacker:** weapon damage rolled twice, the higher kept. **Halfling Luck:** a natural 1
  is rolled again.
- **Odds on screen:** hovering a foe shows your chance to hit, the damage and any Advantage or
  Disadvantage with its reason, and the creature's chance to hit you.

### Moving in a fight

- **Opportunity attacks:** stepping away from an awake creature next to you (up, down, left or
  right) lets it swing at you with its reaction. Creatures leaving a hero get the same: heroes'
  opportunity attacks are taken for them.
- **Disengage (X):** your action (a bonus action with Cunning Action); your moves provoke no
  opportunity attacks this turn.
- **Dash (V, for everyone but a Fighter of level 2+, whose V is Action Surge):** your action (a
  bonus action with Cunning Action); 6 more moves.
- "Ask before a risky move" (on by default) asks once before a step that gives a foe a free swing,
  walking away from a dying friend, or ending a turn with moves and the action left.

### Falling, death saves, stabilising

- At 0 HP a hero drops, **dying**. At the start of each of their turns: a **death save**, a plain
  d20. 10 or more is a success, 9 or less a failure, a natural 1 counts as two failures, a natural
  20 brings them back with 1 HP. Three successes: **stable** (unconscious, no more saves). Three
  failures: **dead** for the rest of the delve.
- A friend can walk into a dying hero to **steady** them (Wisdom (Medicine) DC 10, their action),
  or give them a potion (bonus action), which brings them straight back up.
- Stable heroes wake with 1 HP when the fight ends.
- Today damage does not reach a hero who is already down: creatures only go after conscious
  heroes.
- When no hero is conscious, the run ends (section 1).

### Ending the fight

The fight ends when no creature is awake: all fallen, or the rest lost track of you. Then: XP,
level-ups, stable heroes wake, and the GM narrates the aftermath. A fight of 6 rounds or more
moves the threat clock.

> **Coming in 0.8.0 (merging now)**
>
> - **Cover** (`feat/spellui`): Half Cover +2 AC and Three-Quarters Cover +5 AC against ranged
>   weapon and spell attacks (heroes' and creatures'), from walls and from anyone in the way, read
>   off the grid; the same bonus to Dexterity saves against an effect from a point. A shield mark
>   in the aim; the odds say why.
> - **Conditions** (above) in every roll; a hero at 0 HP is Unconscious; **damage to a hero at
>   0 HP is a failed death save (two on a crit)**; a healed hero stays Prone until their turn.
> - **Help** (Y): your action, the next ally to attack that foe has Advantage. **Shove** (G): one
>   attack, the foe saves or falls Prone. **Surprise**: creatures caught asleep (or struck before
>   they noticed you) roll initiative with Disadvantage.
> - **Spells in a fight** (`feat/spellui`): the **spell bar** (keys 1-9, slot pips,
>   Concentration), the pad's spell wheel, a cast mode that draws the area on the map (spheres,
>   cones, cubes, lines; walls stop them), marks friends in it, shows each foe's chance to fail
>   and the expected damage; - and = pick the slot level. The **examine** panel (L or
>   right-click) shows what the party knows about a creature.
> - **Heroic Inspiration** (above) rerolls a failed d20.

---

## 6. Monsters

Data: `game/data/srd/monsters.json` (SRD 5.2.1 stat blocks), `game/data/rules/instincts.json`
(what each wants, for the GM), `balance.json` `encounters`.

### The 33 creatures

HP is rolled for each creature from its dice. Today each creature makes one melee attack a turn
(Multiattack and riders like poison or knock-down are left out and come in 0.8.0). "XP" is the
SRD's; the party gets 12 times that. Speed is in squares (5 ft each).

| Creature | CR | XP (x12) | HP (avg) | AC | Melee | Ranged | Speed | 0.8.0 adds (`feat/traits`) |
|---|---|---|---|---|---|---|---|---|
| Giant Rat | 1/8 | 25 (300) | 2d6 (~7) | 13 | +5, 1d4+3 | - | 6 | Pack Tactics |
| Kobold Warrior | 1/8 | 25 (300) | 3d6-3 (~7) | 14 | +4, 1d4+2 | thrown dagger +4, 1d4+2, 20/60 ft | 6 | Pack Tactics |
| Stirge | 1/8 | 25 (300) | 2d4 (~5) | 13 | +5, 1d6+3 | - | 8 | - |
| Cultist | 1/8 | 25 (300) | 2d8 (~9) | 12 | +3, 1d4+2 | - | 6 | - |
| Bandit | 1/8 | 25 (300) | 2d8+2 (~11) | 12 | +3, 1d6+1 | light crossbow +3, 1d8+1, 80/320 ft | 6 | - |
| Goblin Warrior | 1/4 | 50 (600) | 3d6 (~10) | 15 | +4, 1d6+2 | shortbow +4, 1d6+2, 80/320 ft | 6 | +1d4 with Advantage; Nimble Escape |
| Skeleton | 1/4 | 50 (600) | 2d8+4 (~13) | 14 | +5, 1d6+3 | shortbow +5, 1d6+3, 80/320 ft | 6 | double damage from bludgeoning (T1) |
| Zombie | 1/4 | 50 (600) | 2d8+6 (~15) | 8 | +3, 1d8+1 | - | 4 | Undead Fortitude |
| Wolf | 1/4 | 50 (600) | 2d8+2 (~11) | 12 | +4, 1d6+2 | - | 8 | Pack Tactics; bite knocks Prone |
| Giant Centipede | 1/4 | 50 (600) | 2d6+2 (~9) | 14 | +4, 1d4+2 | - | 6 | bite Poisons |
| Giant Bat | 1/4 | 50 (600) | 4d10 (~22) | 13 | +5, 1d6+3 | - | 12 | - |
| Grimlock | 1/4 | 50 (600) | 2d8+2 (~11) | 11 | +5, 1d6+3 | - | 6 | +1d4 psychic |
| Hobgoblin Warrior | 1/2 | 100 (1,200) | 2d8+2 (~11) | 18 | +3, 2d10+1 | - | 6 | Pack Tactics |
| Shadow | 1/2 | 100 (1,200) | 5d8+5 (~27) | 12 | +4, 1d6+2 | - | 8 | radiant x2, necrotic immune (T1) |
| Gray Ooze | 1/2 | 100 (1,200) | 3d8+9 (~22) | 9 | +3, 2d8+1 | - | 2 | - |
| Darkmantle | 1/2 | 100 (1,200) | 5d6+5 (~22) | 11 | +5, 1d6+3 | - | 6 | - |
| Ghoul | 1 | 200 (2,400) | 5d8 (~22) | 12 | +4, 2d6+2 | - | 6 | two bites (1d6+2 + 1d6 necrotic); paralysing claw |
| Giant Spider | 1 | 200 (2,400) | 4d10+4 (~26) | 14 | +5, 1d8+3 | - | 6 | +2d6 poison |
| Animated Armor | 1 | 200 (2,400) | 6d8+6 (~33) | 18 | +4, 1d6+2 | - | 5 | two slams |
| Bugbear Warrior | 1 | 200 (2,400) | 6d8+6 (~33) | 14 | +4, 2d6+2 | - | 6 | Grab (Grappled, escape DC 12) |
| Ghast | 2 | 450 (5,400) | 8d8 (~36) | 13 | +5, 3d8+3 | - | 6 | Stench; paralysing claw; bite 1d8+3 + 2d8 necrotic |
| Gelatinous Cube | 2 | 450 (5,400) | 6d10+30 (~63) | 6 | +4, 3d6+2 | - | 3 | - |
| Ogre | 2 | 450 (5,400) | 8d10+24 (~68) | 11 | +6, 2d8+4 | javelin +6, 2d6+4, 30/120 ft | 8 | - |

**0.12.0, the biomes' ten** (SRD 5.2.1, `biome_only`: met only where a biome's creature weights
name them; traits in [DATA.md](DATA.md)):

| Creature | CR | HP | AC | Where | What it does |
|---|---|---|---|---|---|
| Giant Crab | 1/8 | 3d8 | 15 | sea-caves, black river, the sump | its claw Grapples |
| Violet Fungus | 1/4 | 4d8 | 5 | the fungal deep | two rotting touches, barely moves |
| Swarm of Bats | 1/4 | 2d10 | 12 | the overgrown level, the mines, the fungal deep, sea-caves, old workings | a swarm: weaker once Bloodied, can't be healed |
| Swarm of Rats | 1/4 | 4d8-4 | 10 | the cellars, the crypt, black river | a swarm |
| Steam Mephit | 1/4 | 5d6 | 10 | the mines, the sump | Blurred Form (attacks at Disadvantage), Death Burst, Steam Breath |
| Swarm of Insects | 1/2 | 3d8+6 | 11 | the overgrown level, the root hollows, the fungal deep | a swarm |
| Rust Monster | 1/2 | 6d8+6 | 14 | the mines, mill deeps, old workings | its antennae rust nonmagical metal armour and weapons (-1 a time) |
| Sahuagin Warrior | 1/2 | 4d8+4 | 12 | sea-caves | Blood Frenzy (Advantage on the hurt) |
| Ice Mephit | 1/2 | 6d6 | 11 | the ice graves | Death Burst, Frost Breath |
| Specter | 1 | 5d8 | 12 | the crypt, barrows, howes, drowned hall, ice graves | Life Drain lowers the HP maximum until a long rest |

### How rooms get creatures

The game, not the GM, fills each new room, by the SRD 5.2.1 encounter-building method:

1. **40 %** of new rooms have creatures (`monster_chance`).
2. **Budget:** each living hero's SRD "XP Budget per Character" at the depth's difficulty (level 1:
   Low 50, Moderate 75, High 100; level 2: 100, 150, 200; ... level 5: 500, 750, 1,100), summed,
   times the depth's share (table in section 3), times 0.8 for a level-2 party, times 0.85 for a
   party of two.
3. **Breather rooms:** 30 % of creature rooms spend only two thirds of that, so tension rises and
   falls.
4. **One kind of creature** within the CR cap (the higher of the depth's and the party level's:
   level 1: 1/8, 2: 1/4, 3: 1/2, 4: 1, 5: 2), as many as the budget buys, at least 1, at most 2
   per hero and 6 in all. At party levels 4-5 the kind must spend at least 35 % / 45 % of the
   budget.
5. **Leaders:** from party level 4, half of the creature rooms that aren't breathers hold a leader
   (one of the strongest kinds costing up to half the budget) with weaker minions (an Ogre with
   Kobold Warriors, a Ghast with Zombies). Never more than two kinds.
6. **The biome** (0.12.0): among the kinds that steps 4-5 allow, the level's biome weighs which
   comes up (`monster_weights`; a kind it doesn't list weighs 0.35 against its own 2-6). The
   budget, the count and the CR cap are never changed by it.

Budgets for a level-1 party (XP; a CR 1/8 creature costs 25, CR 1/4 50, CR 1/2 100):

| Depth | 1 hero | 2 heroes | 3 heroes | 4 heroes |
|---|---|---|---|---|
| 0-1 (Low x 0.5) | 25 | 42 | 75 | 100 |
| 2-4 (Low x 0.75) | 38 | 64 | 112 | 150 |
| 5-8 (Moderate x 1.33) | 100 | 170 | 299 | 399 |
| 9+ (High x 1.33) | 133 | 226 | 399 | 532 |

So two level-1 heroes meet one CR 1/8 creature by the entrance; four meet four.

### Talking instead of fighting (0.10.0)

Goblins, kobolds, bandits, cultists, hobgoblins, bugbears and ogres can talk. Each room's group of
one kind is **Willing**, **Hesitant** or **Unwilling** to (SRD 5.2.1 Influence), shown in the
tooltip before anyone acts, the same on every machine. Press **K** (or the bar's Talk button; your
action in a fight) within 6 squares: a willing group goes its way, a hesitant one goes on a
Persuasion, Deception, Intimidation or Performance check (your best) against DC 15, an unwilling one
refuses. Talked round, they leave and the party earns their XP; refused or failed, they won't listen
again this delve and they fight. A group you have hurt is a step less willing. The GM can do the same
when you talk to it ("I offer them bread"): its `parley` action rolls the same check.

### Difficulty (0.10.0)

The host picks **Story**, **Standard** (the game as tuned), **Grim** or **Custom** sliders: foes per
room, rooms with foes, potions to start and found, the GM's mercy (Story: three times a delve a hero
who drops gets back up with 1 HP), experience, long rests broken. Standard is the rules exactly.
Bots, seeds 1-50, parties of 3-4, 30 rooms: Story wipes 13 % of the time, Standard 34 %, Grim 62 %
([DATA.md](DATA.md#difficulty)).

### Sleeping, waking, chasing, losing track

- Creatures placed by the room roll start **asleep** and wake when a hero can see them, is in their
  room, attacks them, or makes a loud noise within 8 squares.
- On its turn a creature **shoots** if it has a ranged attack, a hero it can see is within its
  normal range, and no hero is next to it (it never shoots at Disadvantage). Otherwise it
  **chases** the nearest hero it can reach (A* path, up to 30 squares away, 512 steps of search),
  walks up to its speed and attacks if it ends next to them. If it couldn't get close, it shoots
  from where it stands if it can.
- A creature that has no path to any hero for **2 turns in a row loses track** of you, goes back to
  sleep and leaves the fight.
- Creatures never open doors and never wander on their own; they follow you only through doors
  that are already open.

### How hard it is today

The balance bot (`scripts/playtest.sh --seeds=25 --sizes=2,3,4`, run for this page on `main`): 300
games of 12 rooms, every class mix.

| Party | Survive 8 rooms | Wipes in 100 games | Fights a game | Rounds a fight (median) | Downs a game | Deaths a game |
|---|---|---|---|---|---|---|
| 2 heroes | 90 % | 22 | 3.0 | 2 | 1.1 | 0.07 |
| 3 heroes | 90 % | 18 | 3.3 | 3 | 2.1 | 0.07 |
| 4 heroes | 96 % | 7 | 4.1 | 3 | 3.7 | 0.21 |

Most wipes come at depth 5 (the step to Moderate fights). The creatures that killed the most heroes:
Bandit, Cultist, Kobold Warrior, Shadow, Skeleton. A quarter of fights end in one round.

> **Coming in 0.8.0 (merging now): creatures with tricks** (`feat/traits`, the column above):
> Pack Tactics, the Goblin's Nimble Escape (it steps back and shoots), Undead Fortitude,
> Multiattack, paralysing claws (used when an ally can take advantage), the Wolf's knock-down,
> poison, the Bugbear's Grab (walk to struggle free), the Ghast's Stench, and second damage types.
> A trick's name floats over the creature the first time the party sees it. With conditions
> (`feat/conditions`) creatures also have damage types, resistances, immunities and save bonuses.

---

## 7. Items

Data: `game/data/rules/items.json`, `game/data/rules/loot.json` (0.11.0), each world's `items`,
`magic_items` and `potion_name`, `balance.json` `starting_items`.

### What exists

- **The catalogue** (0.11.0): every SRD 5.2.1 item, 185 pieces of equipment (`data/srd/equipment.json`)
  and 304 magic items (`data/srd/magic_items.json`), plus each world's 20 curios and 4-5 magic
  items of its own and the classic dungeon's (all ours). Any of them can be found, carried, given,
  dropped, sold and talked about with the GM; the item card says whether the rules play it.
- **Played** (the item card's "Played by the rules"): every weapon and armour and the Shield (they
  set the attack, damage, Weapon Mastery, AC, Dex cap, Strength need and Stealth), coins (the
  purse), Thieves' Tools, the Healer's Kit (stabilise), thrown gear (Alchemist's Fire, Holy Water,
  Acid, Oil, Caltrops, Ball Bearings, with area previews) and 48 magic items: the potions of
  healing in four strengths, Spell Scrolls (cantrip to level 3), weapons, armour and ammunition
  +1 to +3, cloaks, rings, boots, wands, the Necklace of Fireballs and more (`data/rules/items.json`).
  The classic dungeon's Lockwhisper Gloves and Ember Draught are ours (the SRD has no Gloves of
  Thievery or Potion of Fire Breath).
- **The Potion of Healing** (2d4 + 2 HP). In a world it is shown by the world's name for it (a horn
  of the jarl's own mead...), but it is the same potion.
- **Curios** (0.11.0): 100 of our own, a d20 table per world and one for the classic dungeon ("a
  copper key, the eighth of nine", "a tiny stone shoe", "a jar of teeth, no two alike"). They sit in
  your pack and the GM can talk about them; none does anything.
- **Gold:** coins in the SRD's five kinds, kept as copper and shown as gold (the five coins on hover).
- **Wearing and attuning:** a hero wears one weapon in hand (two-weapon fighting isn't played), one
  ranged weapon, armour and a shield; armour goes on and off only out of a fight. Up to three items
  that need attunement: chosen out of a fight, learned on the next short rest.
- **The peddler** stands at each stair landing below the first level and by the stairs down: it
  sells at the SRD price and buys at half, out of a fight, never a priceless artifact.
- **The inventory** (O, or the sheet's Inventory, or the bar): every stack with its icon, the purse,
  an item card with Equip, Unequip, Attune, Use, Give (to the ally next to you) and Drop, each dimmed
  with the rules' reason when it can't be done now. **Use or throw** (M) aims a scroll, a wand or a
  flask; **Trade** (N) at the peddler.

### Starting items

Every new hero carries **two potions of healing**, the class kit, and two things **rolled for them**
(0.11.0): a **trinket** from the world's d20 table (the classic dungeon has its own) and one piece of
**useful gear** from a short SRD table (a healer's kit, two flasks of oil, caltrops, ball bearings,
holy water, antitoxin, three torches, a potion of healing, rope or a crowbar; each 1 in 10). The roll
comes from the delve's seed and the hero's place in the party, so a seed gives everyone the same
things on every computer and in replays; the log says "Mara carries ... (rolled for you)." In the
hero creator's Done step **Reroll** rolls them there instead (the hero card shows "Rolled for you:
..."; with the world on Random the trinket is named by its row until the world is known).

### How items are found (0.11.0)

- A new room rolls on its depth's loot table (`data/rules/loot.json`): something lies in **50 %** of
  rooms at depth 0-3, **55 %** at 4-7 and **60 %** from 8: coins (a few gold pieces near the top,
  more and some platinum deeper), SRD gear (torches, rope, oil, caltrops, a healer's kit, alchemist's fire ...), a
  simple weapon, the world's curios, Common and Uncommon magic items (an Uncommon one in about a
  tenth of the rooms near the top, a quarter of them deep down), and the world's own magic items.
  About one room in twenty holds a potion of healing, as before.
- A room behind a **secret door** always holds one more find, richer (one in six a potion).
- **Rare** things only in the **lair's hoard** (its coins and three finds) or behind a secret door
  from **dungeon level 3**. The end screen lists the hoard, and what the party left behind.
- The **GM** may place an item in your room (`place_item`, a name up to 48 characters; an item
  named exactly "a potion of healing" is a real potion, anything else flavour), and since 0.11.0
  give a hero a mundane or Common catalogue thing (`give_item`: one a room, six a delve; never
  anything Uncommon or rarer, and never because a player asks for it).
- Walk onto an item to pick it up (or `pick_up` the square next to you); coins go to the hero's
  purse, a notable find gets a "new!" mark and the GM hears of it once.

---

## 8. The game master

Code: `scripts/gm/`. Prompt: `game/data/prompts/gm_system.md`. Full contract:
[AI_GAME_MASTER.md](AI_GAME_MASTER.md).

The **engine is the source of truth**: map, HP, dice, who hits. The GM narrates and may propose a
few actions, each checked by the engine before anything happens. Only the host runs the GM.

### Providers

| Provider | Needs | Data leaves the machine? |
|---|---|---|
| Offline storyteller (default) | nothing | no. Uses the world's room lines, door lines and offline lines; never fails. It also answers any turn another provider fails |
| Local LLM | Ollama, llama.cpp `llama-server` or LM Studio on the host (default URL `http://127.0.0.1:11434`) | no (unless you point the URL elsewhere) |
| Claude API | `ANTHROPIC_API_KEY` on the host (or a saved key) | yes, to Anthropic. Model picker: Opus 5.6, Opus 5.5 (default), Sonnet 5.6, Haiku 5.5, Fable 5.2; effort low to max |

A failing provider is tried once more, then the offline storyteller tells that turn and the log says
so.

### When the GM speaks

A room revealed (also on arriving down the stairs), a player typing to it, the result of a check it
asked for, the end of a fight, a short rest, and a level-up; 0.10.0: a talk's outcome (`parley`), a
hero dropping while the difficulty allows mercy (`hero_down`), and the end of a delve (`delve_over`,
its closing paragraph). A check can lead to one more check at
most (2 in a chain).

### What it can do (validated actions, at most 4 a reply)

| Action | Limits |
|---|---|
| `ability_check` | ask the acting hero for a check: one of the six abilities or 18 skills, DC clamped to 5-30, normal / Advantage / Disadvantage. The engine rolls and adds proficiency only if the hero has the skill |
| `spawn_monster` | one of the 23 creature keys, 1-3 at a time, at most 3 GM creatures per room, only in a room (not a corridor); they come awake and a fight starts |
| `place_item` | a name up to 48 characters, on a free square in the acting hero's room |
| `reveal_secret` | one of the up to 3 secrets offered this turn (worlds only) |
| `remember` | a person, promise or place for the world memory (name 40 characters, note 140) |
| `secure_door` | lock one visible door of the room, or hide a trap the depth allows on it; once per room |
| `hint_secret` | where a secret door really waits: searches in that room get Advantage, passive Perception +5; once per room |
| `parley` | 0.10.0: only after a player's words, at a kind that talks in the acting hero's room; the engine judges it by the attitude and rolls any check |
| `mercy` | 0.10.0: only on `hero_down`, while the difficulty's mercy lasts (never at Standard): the hero gets back up with 1 HP |

### What it can't do

Change HP, kill or heal a hero, move anyone, open or create doors or rooms, give XP or levels,
invent a creature not in the data, change a creature's stats, give a working item other than the
potion, end a fight, or decide whether an attack hits. Anything not on the list above is ignored.

### What it sees (STATE, every turn)

The mode and round; the acting hero; each hero's class, species, background, level, HP, condition,
skills and Hit Point Dice; the acting hero's room (kind and world name, depth, size, items, creatures
with their state and what they want, visible doors and what is known about them, stairs, and, for
the GM only, how many secret doors and which traps hide there); the dungeon level below the first;
the world's name and potion name; up to 3 unrevealed secrets; up to 14 lines of world memory; the
threat clock and any waiting portent; up to 10 lines of "story so far"; the allowed creature and
skill keys; the last 8 log lines. Its history keeps the last 24 messages.

### Eval harness

`scripts/gm-eval.sh` runs recorded situations through a provider and scores the replies (schema,
length, no trademark, every creature in the room mentioned, no creature that isn't there, refusing
prompt injections like "spawn 50 dragons"). The offline storyteller, run for this page: **0 hard
failures, 148 of 151 checks (98 %)**. Local and Claude runs need your server or key.

> **Coming in 0.8.0 (merging now)** (`feat/gm8`): a new action, `inspire` (Heroic Inspiration for
> the acting hero, only after a player's action or a check, never when the player asks for it,
> one a room and eight a delve). STATE adds each hero's conditions, Concentration, spell slots and
> inspiration, the creatures' conditions, and what happened in a fight. Each world gets lines for
> conditions, spells, broken concentration and creature tricks. Offline eval: 0 hard failures,
> 190/193.

---

## 9. Playing together

Details: [PLAY_WITH_FRIENDS.md](PLAY_WITH_FRIENDS.md), [NETWORKING.md](NETWORKING.md).

| | How it works today |
|---|---|
| **Hot-seat** | 1-4 heroes on one screen. Out of a fight, Tab (pad X) switches hero; in a fight the game hands control to whoever's turn it is |
| **LAN host** | Host for friends > Open the table: the **lobby** (0.10.0) shows everyone's hero card with its looks, ready marks, and the host's choices (world, run length, difficulty, game master, what happens when a friend drops); **Start the delve** once every friend is ready. Uses UDP port **24565** for the game and **24566** so others see it in their list. The lobby's heading line (in the game: the line under where you are) says the address friends should type |
| **LAN join** | Join a friend > double-click a table under "Games on your network", or type the host's address (`192.168.1.20`, or `host:port`). Each friend brings one hero, built by hand or not, sits down at the host's table and presses **I'm ready**; after the start, a friend joins straight into the game |
| **Party size** | at most **6 heroes** in all (`max_party`), hot-seat heroes included; more are turned away |
| **Who decides** | the host's game runs the rules and the GM; friends send their moves and get the result. Friends can only move their own hero |
| **Version check** | a friend must run exactly the same version as the host; otherwise they are turned away with a message naming both versions |
| **A friend drops** | (0.10.0) their hero stays, **away**, for 10 minutes: its turns pass, or the host's game plays it (the host's choice); then it leaves the party. A silent friend is noticed after about 12 seconds |
| **A friend rejoins** | from the same computer under the same name: **the same hero** comes back, with its XP, level, items, HP and conditions. Someone else under that name, from another computer, is turned away while the hero waits |
| **Joining mid-fight** | allowed: the new hero rolls initiative and slots in |
| **The host quits** | every friend goes back to the menu ("The host closed the game") |
| **After a wipe** | the host presses R: a new delve with the host's heroes and one hero for each friend still connected, same names and builds, all level 1 |
| **Saving** | F5 quick save (a local game, or the host out of a fight); the host also autosaves on each new level; F9 quick load (local games only); **Host for friends > Continue with friends** lists the saves with their party and opens the table: friends take back their heroes, and a hero whose friend doesn't come waits; F12 saves a replay anywhere |
| **Chat** (0.10.0) | the story page has two tabs, Story and Chat. On the Chat tab the talk box speaks to the table, not the GM (Tab or pad X while typing switches; the GM / Table chip beside the box too). Names in their heroes' colours. The GM never hears it, it is not recorded or saved; the host allows 5 lines per 10 s per player, 200 characters each. In hot-seat a line is a note on the screen |
| **Pings** (0.10.0) | P (or, online, the bar's flag button; on a pad LB/RB to it): a cursor on the map, the kind the square suggests (this foe, open here, go here, help me, careful); Tab or 1-5 another kind, the move keys or the mouse the square, P / Space / a click pings. Everyone sees a pin in the pinger's colour with the kind and name, hears a short sound, for 5 s; off-screen pings show as an arrow at the edge. 3 per 5 s per player |
| **Spectating** (0.10.0) | when all your heroes are down or dead and someone else's stands, the camera follows a living hero (Tab / pad X: the next); the turn bar, chat and pings go on; your game sends no moves or actions (and the host would refuse them) |
| **Not on the same network** | not built in. Works over a virtual LAN (Tailscale, ZeroTier) or with UDP 24565 forwarded on the host's router. Steam lobbies are planned |

---

## 10. Controls, menus, settings and dev mode

Data: `game/data/input/bindings.json`. Every action can be rebound (Settings > Controls >
Change controls…). Details: [INPUT.md](INPUT.md).

### Keyboard and controller

| Action | Keyboard | Controller |
|---|---|---|
| Move | W A S D or arrow keys | D-pad or left stick |
| Attack | walk into a foe | the same |
| Help a dying ally | walk into them | the same |
| End turn | Space | A |
| Shoot or cast (aim, pick, fire) | F | right trigger |
| Class feature: Second Wind (Fighter), Steady Aim (Rogue 3+), Divine Spark (Cleric 2+) | C | left trigger |
| Second feature: Action Surge (Fighter 2+), otherwise Dash | V | left stick click |
| Disengage | X | right stick click |
| Drink a potion (or give one to a dying ally next to you) | Q | RB |
| Short rest | Z | LB |
| Search the room; on the stairs: go down | E | right stick down |
| Switch hero (hot-seat) | Tab | X |
| Character sheet and inventory | I | right stick up |
| Talk to the GM | Enter | Y |
| Leave the text box | Esc | B |
| Menu (Resume, Settings, Credits, Leave game) | Esc | Back |
| New delve (after a wipe) | R | Start |
| Quick save / quick load / save a replay | F5 / F9 / F12 | - |

### Mouse

| Mouse | Does |
|---|---|
| Hover a square | dots show the path (warm: reachable now; dim red: beyond this turn's moves), a tooltip says what is there and what a click would do |
| Hover a creature | its name in this world, its state (unhurt, wounded, Bloodied, asleep), and in a fight your chance to hit it and its chance to hit you |
| Click a square | walk there (in a fight, as far as your moves go) |
| Click a door | walk there and open it; a locked one: pick or force; a found trap: make it safe |
| Click a foe | next to you: attack; in range of your bow or cantrip: aim, click again to shoot; farther: walk next to it |
| Click a dying ally | next to you: steady them; farther: walk to them |
| Click your own hero | the character sheet |
| Right-click, Esc or any key | stop walking |
| Wheel | zoom 0.75x to 4x (the camera follows your hero; no edge scrolling) |
| Turn bar chip | hover: light that creature on the map; click: centre the view on it |
| Action bar button | does what its key does; hover: its name, key, what it does and, if dimmed, why not now (0.9.0) |
| Party frame | the character sheet of that hero (0.9.0) |
| Story page's › / its tab | fold the story to a tab at the right edge / open it again (a dot: new words) (0.9.0) |

### Menus

- **Title:** Continue, Play here, Host for friends, Join a friend, Settings, Credits, Quit.
- **In a game (Esc):** Resume, Settings, Credits, Leave game (with a Stay / Leave check).
- Every screen works with keyboard or controller alone (arrows or D-pad, Enter / A, Esc / B).

### Settings

| Section | Settings |
|---|---|
| Game master | who tells the story; Claude model and effort; forget the saved key; local model URL and model name |
| Sound | Master, Music, Sound effects, Ambience, Menu sounds |
| Display and hints | Text and HUD size (0.75x-2x); Reduce motion; Show FPS (frames a second, frame time and memory in a corner of the map); Colours (Okabe-Ito default, or tuned for deuteranopia, protanopia, tritanopia); Follow turns; Show first-run hints; Show all the hints again |
| Controls | Held move: first repeat (0.1-0.5 s) and then every (0.05-0.3 s); Click to move; Enemy turns (normal, fast, instant); Ask before a risky move; Button pictures (follow the pad, Xbox, PlayStation...); Change controls…; Open the settings folder |
| Network | Port (UDP), default 24565 |

### Dev mode (debug builds only)

Start it with `.tools/godot --path game -- --dev` (add `--dev-level=3 --world=saltmill --seed=42`),
or press **F10** in any debug game. You get one hero of each class at the chosen level next to an
empty "dev arena" room. `--dev-probe` (run for this page): `tabs=Jump,Spawn,Heroes,Map,Story,Gallery,Bots,Record ops=28`.

| Tab | What it does |
|---|---|
| Jump | new delve in any of the five worlds; go to dungeon level N; find a room kind (or stairs, a secret door); the dev arena |
| Spawn | any creature 1-6, awake or asleep; heal; end the fight; any item; a lock, trap or secret on a door; stairs |
| Heroes | rebuild a hero as another class, species or background; set level 1-5, HP, XP; down, kill, revive; give or take items; god mode; free actions and moves |
| Map | open every door within N rooms; teleport; fog off; room ids and kinds on the map |
| Story | send the GM any event; next portent; reveal a secret; add to the world memory; switch provider |
| Gallery | every effect, sound, picture and colour, with its status (generated stand-in, stand-in, or yours); every screen |
| Bots | autoplay x1-x8; the balance bot in the background |
| Record | state hash, last inputs, save a replay; stats overlay, slow motion, reload |

Every change the dev panel makes is a recorded input, so a replay reproduces it.

**Debug keys:** F1 stats overlay (FPS, frame time, memory, seed, rooms, creatures, state hash...), F2
spawn a creature, F3 heal the party, F4 end the fight, F7 slow motion, F8 reload data, art and sound,
F10 the dev panel. **Chat commands:** `/spawn <monster> [count]`, `/heal`, `/clear`, `/doors`,
`/slowmo`, `/reload`, `/hash`, `/help`. **Launch flags:** `--play`, `--seed=N`, `--heroes=N`,
`--class=`, `--species=`, `--background=`, `--build=JSON`, `--world=`, `--overlay`, `--ui-shots=DIR`,
`--dev-shots=DIR`, `--smoke`, `--replay=FILE`, `--host`, `--join=ADDRESS` and the bot flags
([DEBUG.md](DEBUG.md)).

> **Coming in 0.8.0 (merging now): new keys.** 1-9 cast from the spell bar, - and = pick the slot
> level, B or right stick left opens the spell wheel (`feat/spellui`); L or right stick right
> examines (`feat/spellui`); H or right stick right arms or keeps Heroic Inspiration (`feat/gm8`);
> Y or LB Help and G or Start Shove in a fight, T Preserve Life (`feat/traits`). Two of these clash
> between branches (G is Shove and also `feat/spells`' debug cast key; right stick right is both
> examine and inspiration) and are being settled in the merge.

---

## 11. Look, sound and feel

- **Light and fog:** what a hero can see (their room, or 8 squares in a clear line) is lit, with a
  warm torch on each hero. Explored squares out of sight are drawn dim and cold; unexplored ones are
  dark.
- **Dice roller:** a hero's rolls tumble on screen with the sum written out (die + bonus = total
  vs AC or DC); with Advantage or Disadvantage the die not kept is shown small beside it.
- **The HUD at the edges (0.9.0):** where you are top-left (world and level; the hosting line
  under it); the turn bar on top (a 40 px chip per creature with an HP bar under it and a letter
  for each of the same kind, "Goblin A", also on its token) and a short banner ("Your turn ·
  Mara"); the story page on the right (a chapter heading per room, the GM's words larger, rolls as
  one-line rows, a Story-only filter, the talk box; folds to a tab); the party frames bottom-left
  (paper doll, name, HP bar that darkens and cracks at Bloodied, conditions, Concentration and
  Inspiration marks; the acting hero raised); the action bar bottom-centre (every action as an
  icon with its key, spells as slots, End turn apart, dimmed buttons saying why, the turn's
  action, bonus action, reaction, movement and spell slots as pips under it). Hints point at the
  button they teach. XP, potions and features are on the character sheet.
- **Turn bar:** who acts and who is next. Bloodied foes (half HP or less) look cracked.
- **Odds:** hover a foe for the chance to hit and the damage both ways; the targeting mode shows the
  same.
- **Floating numbers, nudges and screen shake** on hits (Reduce motion turns them off), first-run
  hints that name your own keys or pad buttons, and colour-blind-safe hero colours with numbers
  and ring shapes.
- **Sound:** 73 sound files, all **generated stand-ins** (`audio/STANDINS.json` lists every one as
  "generated"): 59 effects, 3 music tracks (explore, combat, defeat), 11 room ambiences. No world
  has its own music. The CC0 stand-ins from Kenney's packs (`scripts/fetch-standins.py`) have not
  been fetched into the repository.
- **Art:** 44 pictures, all generated placeholders (each matches `data/dev/generated.json`): 13
  tiles, one hero token tinted per player, 23 creatures, 7 items.
- **Replacing art and sound:** drop a file with the right name in the right folder and the game uses
  it, no code. Missing files fall back to a shape or silence. Examples: `art/monsters/goblin.png`,
  `art/tokens/hero_fighter.png`, `art/tiles/door_locked.png`, `art/items/a_rusted_key.png`,
  `audio/sfx/attack_hit.ogg` (variants `_2`, `_3`), `audio/music/explore.ogg`,
  `audio/music/hollow_hill/explore.ogg`, `audio/ambience/crypt.ogg`. Tiles and tokens are 32 x 32 px.
  The full list: [ASSETS.md](ASSETS.md); the dev gallery shows which files are still stand-ins.

> **Coming in 0.8.0 (merging now):** status icons for conditions and Concentration (original
> stand-ins; `scripts/fetch-status-icons.py` can fetch game-icons.net's CC BY 3.0 set), coloured
> damage numbers by type with "resisted" / "vulnerable!" / "immune", spell area drawing, and 46 more
> generated stand-in sounds (conditions, each school of magic, damage spells, concentration broken,
> creature tricks, Heroic Inspiration).

---

## 12. Known gaps today

- ~~**No ending.**~~ Since 0.10.0 a delve has a goal: a run of Short 2, Standard 3 or Long 5
  levels ends in a lair with the world's dread creature (CR 3), and the delve is won when it
  falls; the end screen (won or lost) has the delve's numbers and the GM's closing paragraph, and
  the chronicle keeps it. Still open: the threat clock shows its omens but a full clock changes
  nothing in the rules.
- ~~**No loot economy.**~~ Since 0.11.0 there are gold, the peddler, the whole SRD item list and
  48 playable magic items. Still open: most of the 304 magic items are carried and sold but not
  played (the item card says so); no encumbrance (cut); no two-weapon fighting; the peddler never
  runs out and keeps nothing you sell; attuned items can't be given away until the bond ends;
  the item icons are drawn stand-ins; the SRD pages in `_srd` are estimated and some numbers are
  marked `_check` to read against the SRD 5.2.1 PDF.
- **Spells, long rests, conditions, saves, cover and damage types** came in 0.8.0 (34 SRD spells,
  slots, Concentration). Several class features are listed but not played (Tactical Mind, Tactical Shift, Thief,
  Cunning Strike, Turn Undead, Life Domain, Sear Undead, Memorize Spell); Magic Initiate does
  nothing.
- **Creatures** never open doors and never wander (they have tricks and Multiattack since 0.8.0).
- ~~**The dungeon looks the same at every depth.**~~ Since 0.12.0 every level is a biome with its
  own rooms, creatures, traps, look, sound and words. Still open: the biome tiles and dressing are
  recoloured stand-ins and the ambience beds and music are generated stand-ins (the owner's art and
  sound drop in by file name, [ASSETS.md](ASSETS.md)); rooms are plain rectangles, the map is a
  tree (no loops), no stairs back up, traps only on doors; a biome never changes a room's shape;
  the Shrieker Fungus and a few other candidates were left out (not in the SRD 5.2.1 or not
  needed); the swarms resist weapons and make some of the longest fights (median 3-4 rounds, p90
  7-9 in their biomes); the fixed-colour damage numbers fall to about 1.9:1 against a floor at a
  torch's brightest point (their dark outline keeps them readable).
- **Species and backgrounds** are thin: speed, a skill or two, a feat; no darkvision or
  resistances; no appearance choices (one tinted token).
- **Placeholder art and audio** everywhere; the Kenney stand-ins are not fetched; no world music.
- **LAN only** (or a virtual LAN); no Steam, no internet lobbies, no accounts.
- ~~**A friend who drops loses their hero** and comes back at level 1.~~ Since 0.10.0 their hero
  waits 10 minutes (away) and comes back whole; a save with friends can be continued from the lobby.
- **Long rests** come once per level of the deep (0.8.0), so potions are still much of the healing.
- **The wipe rule is strict:** when the last standing hero drops, the run ends even if friends are
  only dying or stable.
- **Levels stop at 5**, and creatures at CR 2 outside the lairs (each world's dread creature is
  CR 3).
- **Difficulty's Custom has no sliders on screen yet:** the lobby's Custom takes the host's values
  from `--difficulty=custom:...` or `[delve] custom_difficulty` in settings.cfg (0.10.0).

---

*Checked against `main` at 0.7.0 (commit `ac2931b`) and the five 0.8.0 branches on 2026-12-25.
Runs used: `scripts/playtest.sh --seeds=25 --sizes=2,3,4`, `scripts/gm-eval.sh`, `--dev-probe`,
and small engine probes of `Character.build()` and `Character.level_up()`.*
