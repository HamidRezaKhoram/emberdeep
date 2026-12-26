# Map generation

## How it works now: door-driven room accretion

1. The **start room** (7x6, "entrance hall") is carved at the origin with one unexplored door
   on each wall.
2. An **unexplored door** is a promise. Its record holds the room it belongs to and the
   direction it faces.
3. When a hero steps on it, `open_door(p)` seeds an RNG from `hash(world_seed | "door:x,y")`
   and tries up to 8 layouts: a corridor of 1-4 tiles, then a room 4-9 deep and 4-8 wide,
   shifted sideways at random. The last 4 tries use small rooms with a 1-tile corridor.
4. A layout **fits** if the room plus its wall ring, and the corridor plus its side walls, are
   all empty (`VOID`). So rooms never overlap and always have walls between them.
5. If one fits: carve corridor and room, make both ends `DOOR_OPEN`, pick a room kind, and
   add new unexplored doors on the other three walls (60% each, 40% past depth 6).
   If nothing fits: the door becomes `RUBBLE`.
6. **Frontier guarantee:** if no unexplored door is left anywhere, one is punched into the newest
   room that has space. The dungeon never seals itself.
7. The engine **populates** the room (`GameState._populate_room`, seeded by room id): 40% chance
   of a monster group bought with an SRD 5.2.1 XP budget for the party and the room's depth
   (`roll_monster_group`, [DATA.md](DATA.md#monsters)), 30% chance of an item.
8. The GM gets the room's facts and describes it.

Properties (covered by `game/tests/test_main.gd` and `test_doors.gd`): deterministic per seed and
door order, no overlapping rooms, every room reachable from the start, at least one unexplored
door left that needs no search.

## Doors

Generator v2 (`dungeon.json` `doors`, `data/srd/traps.json`). Each new unexplored door rolls a
**kind** from its own RNG (`doorkind:x,y`), after the room is laid out, so the layout is the same
as without kinds:

| kind | odds (depth of the room the door is on) | the map shows | how through |
|---|---|---|---|
| plain | the rest | `DOOR_UNEXPLORED` | walk into it |
| locked | 0 at depth 0, 12 % from depth 1, 14 % from 4, 16 % from 8 | `DOOR_LOCKED` | walk into it: a hero with Thieves' Tools **picks** it (Dexterity + Proficiency Bonus, Advantage with Sleight of Hand too, DC 15), anyone else **forces** it (Strength (Athletics), DC 15). It opens on a success. Forcing is loud, and so is a failed try: sleeping creatures within `noise_tiles` (8) steps wake. In a fight a try takes the hero's action. |
| trapped | 0, 6 %, 10 %, 14 % | as plain (or locked) until found, then `DOOR_TRAPPED` | a hidden trap goes off on the hero who opens the door, then is spent; found (passive Perception when next to the door, or a search), walking into the door works on it: most traps need no check (the SRD's wedged spike, cut wire), the poisoned needle takes Dexterity (Sleight of Hand) DC 15 or Thieves' Tools DC 15, and a failure sets it off |
| secret | 0, 8 %, 10 %, 10 % | `WALL` until found, then `DOOR_SECRET` | found by a search (Wisdom (Perception) DC 15) or passive Perception 15 next to it; then a plain door. The room behind it always holds an item (`secret_item`). |

The entrance hall's doors are always plain. A trapped door's trap is one of the traps allowed at
its depth (`min_depth` in `traps.json`: nuisance traps from depth 1, deadly ones deeper); a trap
on a lock (the poisoned needle) locks the door too. Damage and DCs follow the SRD's level tiers,
by the highest level in the party.

The door's record in `doors` holds the truth (`{room, dir, lock?, trap?, trap_found?, secret?,
found?}`); the tile shows what the party knows (`DungeonGenerator.door_tile()`), so light, fog,
line of sight and the map view need nothing new: a hidden secret door *is* a wall to them.
`GameState` changes a record (unlocked, trap found or gone, secret found, a GM's lock or trap)
only through an input, with `DungeonGenerator.set_door()`.

**Never stuck:** the frontier guarantee counts only doors that need no search
(`plain_way_count()`): when the last such door goes, a plain one is punched into the newest room
with space. Locked doors can always be forced (retries are allowed out of a fight), and traps go
off but don't block, so there is always a way on without finding a secret.

**Searching** (`{type: "search", actor}`, E): the hero searches the room it stands in, once per
hero and room. One d20 for the SRD's Search and Study actions together: each hidden door or trap
of the room is checked against its own skill (Wisdom (Perception) for secret doors and most
traps, Intelligence (Investigation) for pits). Advantage where the GM hinted at a secret door
(`hint_secret`). In a fight it is the hero's action.

**Stairs and levels.** A room whose depth on its level is at least `stairs.min_depth` (4) gets the
level's one stair down with a 15 % chance, for certain once the level has 14 rooms (RNG
`stairs:<room id>`); the stair is the room's center tile (`STAIRS_DOWN`, open floor). A hero on
it presses E (`{type: "descend", actor, confirm?}`) out of a fight: when every living hero is in
the stairs' room the party goes down; otherwise the host may lead everyone down anyway (pressing
E again sends `confirm: true`; only peer 1's is honoured). The next level is a new map from the
seed and the level index (every RNG key gets `L<index>|`; level 0's keys are v1's), its start
room a `stair landing` at depth `index x depth_per_level` (4), so creatures, CR caps and door odds
follow the deeper bands. Only one level is ever loaded: heroes keep HP, inventory, Hit Point Dice
and everything else; creatures and items left above are gone; searches, hints and the GM's door
features start again.

**v1 maps.** A save from generator v1 is migrated (save format 9) with `legacy_openings` = the
doors it had opened: those openings (and its start room) build v1 rooms, plain doors and no
stairs, so the old map rebuilds tile for tile; doors opened after the load are v2 doors.

## Why not BSP / WFC for the whole level

They need the level's bounds up front. We want the map to exist only where the party has
been, and to let the GM influence what comes next. Accretion gives that for free.
See [RESEARCH.md](RESEARCH.md#3-map-generation-as-you-go).

## Roadmap

1. **Room shapes:** L-shapes, circles, pillared halls, caves via cellular automata inside the
   room's footprint, WFC set pieces from hand-made tiles.
2. **Regions and themes:** done (generator v3, 0.12.0 biomes): each level is one biome of its
   world (`scripts/world/biomes.gd`, [DATA.md](DATA.md#biomes)); every room carries it as its
   `region`, which picks the tiles (`art/regions/<biome>/tiles/`), weighs room kinds, creatures,
   traps and the locked/trapped share of the doors, and sets the music and the GM's words.
3. **Loops:** sometimes join a new room to a nearby existing one (a second door) so the map is
   not a pure tree. Needs a check for corridor paths through void.
4. **GM hooks:** the GM can tag an unexplored door with a theme ("smells of incense"); the
   generator uses it to pick the room kind and contents.
5. **Stairs:** done (generator v2, see [Doors](#doors)): one stair per level, a new map per level
   from the seed and the level index, one level loaded; each level its biome (0.12.0). Open: stairs back up.
6. **Doors as gameplay:** done (generator v2): locked, trapped, secret ([Doors](#doors)). Open:
   keys, the Falling Net (needs the Restrained condition), traps in rooms, not only on doors.
7. **Art:** replace shape drawing with a TileMapLayer + autotiled walls; light radius and
   remembered-but-not-visible tiles for fog of war.

## Saves

Because the room behind a door depends only on (seed, level, door position), a save needs only
the seed, the level and `opened_doors` in order to rebuild the map exactly, plus the records of
the doors not yet opened (`doors`: a lock picked, a trap found, a secret door found). Monsters, items and heroes are
saved separately. (Changing the generator breaks old saves, so version the generator.) Generator
v3 (0.12.0 biomes) keeps v2's layout and secret doors: a biome only relabels room kinds (the same
one draw), weighs traps (the door's own RNG) and shares out a door's locked and trapped odds, so a
v2 save is migrated (`SaveGame.check()`) and rebuilds tile for tile with its saved door records
put back over the rebuilt ones.
