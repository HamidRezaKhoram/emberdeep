# Changelog

All notable changes to Emberdeep. The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/)
and versions follow [Semantic Versioning](https://semver.org/) (0.x: anything may still change).

## [Unreleased]

## [0.13.0] - 2026-12-26 - The long view

0.13.0, The long view: the game seen from a three-quarter angle like Hades (docs/ROADMAP.md
0.13.0; the owner's "make the camera angle and game 2.5d like hades games, this one is a big ask,
do it last and use a lot of agents"), at the angle the owner picked: **50° down, turned 45°**.
View only: no rule, save, protocol or generator change (FORMAT 16, emberdeep/11 and generator v3
as in 0.12.0), so 0.12.0 saves, replays and friends' games all still work. Built as a seam (T0)
and six tracks (the board, the figures, light and fog, overlays and picking, the art pipeline,
the checks and the switch), integrated on `integrate13`. 7493 tests pass.

### The 2.5D view (the new default)
- **A 3D board with an orthographic camera and pixel-art sprites** (`scripts/view3d/`): floors
  and wall tops from the same tile pictures as the map, walls and doors standing up with their
  own faces, the stairs as a step down, each biome's tiles and colours. The level is built in
  16x16 chunks (at most three draws each) and a door rebuilds only the chunks it touched
  (about 2.5 ms; a 300-room level builds in about 170 ms).
- **The camera** at 50° down and turned 45° (`CameraRig.PITCH_DEG`, `YAW_DEG`, the one place to
  change them): it follows the acting hero, keeps another creature's turn in the middle of the
  screen, zooms in whole steps (1-4) so pixels stay crisp, peeks and shakes as before.
- **Figures stand in the room** (`Tokens3D`): the heroes' paper dolls, the creatures and the
  floor items as upright sprites with a soft shadow, in their own colours as on the map; badges,
  the player and turn rings, status and Concentration icons, Bloodied, the duplicates' letters
  and the foes' intent icons drawn from one atlas (3 draws instead of about 480); the
  Presenter's slides, lunges, hit flashes and fades move them as on the map.
- **Torchlight and fog** (`BoardLight3D`, `shaders/fog.gdshaderinc`): a torch on each hero in
  the biome's colour (and a few fixed lights in shrines, lairs, libraries and the like), no
  more than 8 lights on a chunk and no shadows (cheap on an Intel UHD 630); seen, remembered
  and unexplored squares exactly as the map shows them (checked pixel by pixel on the GPU).
- **Paths, areas, cover, targeting and pings** on the floor, from the same squares the rules
  give (`Overlays3D`); a click picks the square under the pointer by a ray to the floor, and a
  click on a figure's upper half picks that figure (`Picking3D`).
- **Nothing hides** (`Occlusion3D`): a wall between the camera and a hero, or the square under
  the pointer, sinks to a stub, and any figure a wall still covers shows an outline in its
  colour.
- **Movement keys follow the screen, like Hades**: on the turned board W (or Up) walks up the
  screen, which is a diagonal of the grid; two keys together walk the straight grid line
  between them (W+D is north); a quick tap always takes its one step. The stick goes by its
  screen angle. What is sent and recorded is the same grid move as before; top-down keeps the
  old keys exactly.
- **Both views:** Settings > Display > View: 2.5D or Top-down, switched live (a local setting,
  never sent or recorded); `--view=2.5d|top_down` for bots, shots and tests.

### The art pipeline for the owner
- New picture names, each with a stand-in in every biome and a fallback when it is missing:
  wall, door, stair and rubble faces (32x48) with optional normal maps, and standing figures
  (32x48, feet at the bottom centre) for heroes, every paper-doll layer and the creatures
  (low creatures stand as a card). `docs/ASSETS.md` has the table of sizes, anchors and folders.
- `tools/render_sprites/`: a Godot scene that renders a `.glb` model into the game's sprites at
  the game's angle (50°/45°), so the owner can model a figure instead of drawing it at an angle.
- The dev panel's Gallery has a 2.5D page with every face and figure in every biome.

### Checks
- `scripts/check-view-only.sh` (in CI): nothing under `scripts/core`, `scripts/net`,
  `scripts/gm`, `data` (bar the dev stand-in list), the generator or the replay fixtures
  changed since 0.12.0.
- `scripts/bench.sh --view=2.5d`: draw calls, nodes, build and door times, lights per chunk,
  shadowed lights, frame p95 (in CI under xvfb).
- `scripts/view-shots.sh`: the ui and dev pictures in both views; the top-down pictures are
  unchanged from 0.12.0 apart from the new View row.
- New tests: the board, the figures, light and fog, picking round trips at every zoom and four
  window sizes, overlays equal to the rules' squares, nothing hides over ten set-ups, the art
  names' fallbacks, the View setting (live switch, no leaks, never recorded) and the
  screen-relative keys.

### Fixed
- `set_board()` freed the pings with an old board that kept them in a child node.
- The LAN bots and the smoke test pressed and let go of a move key inside the chord window, so
  on the turned board they never moved; a tap now steps, and they press the key or chord for
  the grid step they mean.

## [0.12.0] - 2026-12-26 - The deep changes

0.12.0, The deep changes: the deeper you go, the more the world changes (docs/ROADMAP.md 0.12.0;
the owner's "as we delve deeper into the world it should change, like maybe a green biome, and a
mines biome"), in five tracks: the biome rules (T1), the worlds' words (T2), the look (T3), the
sound (T4), the creatures (T5), integrated on `integrate12`. One save FORMAT 16 and one PROTOCOL
emberdeep/11 for all five; 0.11.0 saves load (their v2 maps rebuilt as v3); 0.11.0 replays report
the intended generator mismatch. 7235 tests pass.

### Biomes by level
- **Every dungeon level is a biome** of its world, a pure function of the world, the level and
  the seed (`Biomes.of()`, `scripts/world/biomes.gd`): the classic dungeon goes down through **The
  Cellars, The Overgrown Halls** (the green level), **The Old Mines**, The Crypt and The Fungal
  Deep; each world has its own three (the Hollow Hill's Root Hollows, Barrows and Under-Court;
  Hearthmere's Howes, Sea-Caves and Drowned Hall; the Saltmill's Ice Graves, Black River and Mill
  Deeps; Spindlefell's Old Workings, Goblin Warrens and Sump), then the overgrown level or the
  mines by the seed (in the world's own words: "The Wildwood", "The Iron Seams"), then the
  fungal deep. Every room carries its biome as its `region`. A Standard run shows three biomes.
- **One source of truth:** `data/rules/biomes.json` (the shared five: rules, palette, dressing,
  music, ambience and the classic dungeon's words) and each world file's `biomes.<id>` (`rules`
  beside the words). `Biomes.info(id, world)` merges them; the loader reports a weight for a room
  kind, trap or creature that doesn't exist.
- **Rooms, creatures, traps, doors and loot by biome:** room kinds weighted (storerooms in the
  cellars, kennels and caverns in the overgrown level, barracks in the mines, crypts in the
  crypt), encounter weights by creature (still spent from the SRD 5.2.1 XP budget and the CR cap:
  fights are no harder, only different), trap weights (the Collapsing Roof in the mines, pits in
  the overgrown level), the depth's locked and trapped odds shared out by biome, each band's
  biome gear in the loot (as generous as 0.11.0). Generator v3: the same tiles as v2.
- **`biome_changed {from, to, level}`** after the stairs onto a new biome (the crossfade and the
  narration follow it); the dev panel's Jump tab goes to any world's biome.

### The worlds' words
- Each biome's name, line, room names and lines per kind, and offline `biome_enter` and room lines,
  in each world's voice (the Mabinogion, Beowulf and Grettir, the Kalevala, The Princess and the
  Goblin; every line ours). The map's door titles and the log name rooms the biome's way ("Bramble
  Den", "Rail Junction").
- The GM's STATE has `location.biome {id, name, line}` (with `from` on the stairs); the story page
  opens each level with "Level 2 · The Overgrown Halls", the map shows it above the landing, the
  stairs' narration names the change (offline too) before the peddler's greeting, and where you
  are names the biome. Three GM-eval fixtures with a `biom` column.

### The look
- **Biome tiles** at `art/regions/<biome>/tiles/` (the map's override): 221 stand-ins recoloured
  from the grey set by a gradient map (`scripts/recolour-biome.py`, Dead Cells' method); dark
  floors and light walls, every two biomes of a world at a mean CIEDE2000 of 15.9 or more.
- A torch colour and a remembered-square tint per biome; **floor dressing** drawn from the seed,
  view only (roots, vines, rails as a track, coal, bones, puddles, mushrooms, ice, kelp, webs,
  salt, gold; 34 sprites in `art/dressing/`), under the tokens.
- **The contrast ladder:** tokens, items, rings and numbers keep 3:1 over every biome's lit floor
  (a thin rim on a creature or item too dark there). The gallery's Biomes page; `--dev-shots`
  takes `biome-<world>-<id>` for all 17.

### The sound
- Music by biome (`music/<world>/<biome>/`, then the world's, then `music/<biome>/`, then the
  shared track) and an **ambience bed per biome** under the rooms' own (16 generated stand-ins,
  `scripts/biome_sounds.py`; the crypt's is the crypt room's); a **2-second crossfade** on the
  stairs and when a game loads; explore music now starts with a new game.

### The creatures
- **Ten SRD 5.2.1 creatures**, met only where a biome's weights name them (`biome_only`): Violet
  Fungus, Swarms of Bats, Rats and Insects, the Rust Monster, the Specter, the Giant Crab, the
  Sahuagin Warrior, the Ice and Steam Mephits, with their saves, defenses and traits (swarms
  weaker once Bloodied and never healed, the Rust Monster's rust on nonmagical metal gear through
  the 0.11.0 Inventory, the Specter's Life Drain until a long rest, Blood Frenzy, Blurred Form,
  Death Burst, breath weapons), tokens, instincts and every world's names for them.
- `scripts/playtest.sh` prints one per-biome table (fights, rounds median and p90, 2-4 and 2-6
  rounds, downs, wipes, deaths by creature, creatures met most); `--new-creatures` puts the ten in
  every mix.

### Fixed and changed at the integration
- A hero who gets up (stabilised, healed, the GM's mercy) on a tile another hero stood on while
  they were down steps to the nearest free floor tile.
- A floating title on the map is as wide as its text.
- The intent icons' honesty check plays 150 fights (was 60) so its 95 % bar measures the preview,
  not the seeds (96.4 % on 887 creature turns).

### Numbers (bots)
- Survival, seeds 1-25: 84 / 97 / 100 % for 2 / 3 / 4 heroes (0.11.0: 86 / 98 / 100).
- Standard runs, seeds 1-50, 3 / 4 heroes: Story 78 / 86 %, Standard 33 / 54 % (0.11.0: 31 / 56),
  Grim 12 / 37 %. Median fight 3-4 rounds in every biome.

## [0.11.0] - 2026-12-26 - Treasure

0.11.0, Treasure: items, loot, gold and the peddler (docs/ROADMAP.md 0.11.0), in five tracks: the
item catalogue (T1), the items engine (T2), gold and the peddler (T3), loot and starting items (T4),
the GM, icons, sounds and the dev panel (T5), integrated on `integrate11`. One save FORMAT 15 and
one PROTOCOL emberdeep/10 for all five; 0.10.0 saves load. 6746 tests pass.

### The item catalogue (T1)
- `data/srd/equipment.json` (185 entries: the five coins, 38 weapons, 12 armours and the Shield,
  tools, adventuring gear, ammunition, packs, with SRD 5.2.1 prices in copper and weights) and
  `data/srd/magic_items.json` (304: every SRD 5.2.1 magic item, each strength or kind its own key,
  rarity, attunement, the Magic Item Rarities and Values price, halved for consumables; artifacts
  priceless). Every entry has its `_srd` page and a one-line text of our own.
- `GameData.item(key)`, `items_by(filter)`, `item_named(name)`, `register_items(source, entries)`;
  the load checks every entry and that heroes.json's kits agree with the catalogue.
- `played` is exactly what the engine runs (110 SRD items, and the worlds' items that play as one).
  Unplayed items can still be found, carried, sold and talked about with the GM.

### The items engine (T2)
- **Inventory** (`scripts/core/inventory.gd`): a hero carries stacks `{key, n}`, `gold_cp` (never
  below 0) and `equipped` (main hand, armour, shield, ranged); a new hero's class kit is in its
  pack and in hand with the numbers it was built with. Intents `equip`, `unequip`, `attune` (three
  at most, learned on a short rest), `use_item` (0.10.0's potion, generalised), `give` (only to an
  ally within 5 feet; coins too), `drop`, `pick_up`, `throw`.
- **Gear changes the numbers** through Character's rules: SRD 5.2.1 armour AC and Dex caps,
  Strength requirements (-10 ft), Stealth Disadvantage, class training, a two-handed weapon and a
  shield, the weapon's damage, properties and Weapon Mastery.
- **48 playable magic items** through the 0.8.0 hook points (`scripts/core/item_effects.gd`, one
  `Hooks.install()` line; `data/rules/items.json` magic): the four potions of healing, Spell
  Scrolls (cantrip to level 3, with the Arcana check), +1 Ammunition, Weapon and Armor +1/+2/+3,
  Adamantine and Mithral Armor, Cloak and Ring of Protection, Stone of Good Luck, Bracers of
  Archery, Brooch of Shielding, Circlet of Blasting, Boots of Striding and Springing, Boots and
  Cloak of Elvenkind, Eyes of the Eagle, Gauntlets of Ogre Power, Headband of Intellect, Amulet of
  Health, Belt of Hill Giant Strength, Goggles of Night, Periapt of Wound Closure, Wands of Magic
  Missiles and of the War Mage, Pearl of Power, Javelin of Lightning, Flame Tongue, Rings of Free
  Action and of Resistance, Bag of Holding, Dust of Sneezing and Choking, Potions of Hill Giant
  Strength, Resistance and Heroism, Necklace of Fireballs; thrown gear (Alchemist's Fire with
  Burning, Holy Water, Acid, Oil, Caltrops and Ball Bearings as hazards on the floor) and the
  Healer's Kit. The SRD 5.2.1 has no Gloves of Thievery or Potion of Fire Breath: the classic
  dungeon has two of our own in their place, **Lockwhisper Gloves** (+3 to Sleight of Hand and
  Thieves' Tools) and the **Ember Draught** (fire at 15 ft, 3d6, twice).
- **Use or throw** (M, the action bar; pad: the bar): aim an item with 0.8.0's cast mode and its
  area preview; the potion key (Q) works as before. The bots equip better gear they pick up.

### Gold and the peddler (T3)
- **The peddler** on every stair landing and by the stairs down (each world's own figure, its words
  in the world file): sells at the catalogue's price, buys back at half, never a priceless thing;
  stock by level from the seed alone (no Rare: those are the lair's); nothing from afar or in a
  fight. Intents `buy` and `sell`, events `peddler_met`, `shop_buy`, `shop_sell`.
- **The inventory panel** (O, the sheet, the bar): stacks with icons, the purse (gold, the five
  coins on hover), an item card with its rarity colour, its text, whether the rules play it, its
  worth, and Equip / Unequip / Attune / Use / Give / Drop, dimmed with the rules' own reason. A long
  pack scrolls in its own list.
- **The shop screen** (N, the bar's coin button at the peddler): the wares with Buy, the pack with
  Sell. Gold on the party frames and the sheet's Carried card.

### Loot and starting items (T4)
- `data/rules/loot.json`: weighted loot by depth band (coins, SRD gear, magic by rarity, the
  world's curios and its own magic items), a secret door's table and the lair's hoard. **Rare
  things only in the lair or behind a secret door from level 3.** The end screen lists the hoard.
- **100 curios of our own**, a d20 table per world and the classic dungeon's, and **18 world magic
  items** in the SRD's format ("The Barrow-Seax", "The Lamp That Needs No Oil"), some playing as an
  SRD item. All are catalogue items (`<world>__<key>`, `classic__<key>`).
- **Random starting items:** each hero rolls a trinket and a piece of useful gear from the seed and
  its place in the party (the same on every peer and in replays), or the creator's Reroll; "Rolled
  for you" on the hero card; New delve keeps the creator's roll.

### The GM, icons, sounds and the dev panel (T5)
- Each hero's gold and notable items in the GM's STATE, the peddler when the party stands by it;
  the GM hears `item_found` (one per notable pickup) and `peddler_met`; its `give_item` action gives
  a mundane or Common thing (one a room, six a delve; never a "+3 sword"); offline lines.
- 147 original item icons (`art/items/`, `scripts/make-item-icons.py`) by key, family and category;
  sounds `item_pickup`, `coins`, `shop_buy`, `shop_sell`, `attune`, `equip` (one per trade).
- The dev panel's Spawn tab lists every item by rarity and category with its icon
  (`spawn_item`, `gold`).

### Numbers
- Bots, Standard runs, seeds 1-50: 3 heroes win 31 % and 4 heroes 56 % (0.10.0: 30 % and 56 %);
  1.2 Uncommon items per hero picked up by a run's end; no Rare item before level 3.

### Testing
- New test files `test_catalogue.gd`, `test_items.gd`, `test_shop.gd`, `test_loot.gd`,
  `test_gm_items.gd` and `test_items_integration.gd` (where the tracks meet: every key any file
  names is a catalogue item, played == what the engine runs, one item_found and one sound a
  pickup, the shop's priceless refusal, New delve's kit roll). The replay fixtures are recorded
  again; the won Short run is `run_short_won_s3`.
- `--ui-shots` adds `peddler`, `shop`, `inventory`, `item-card`, `sheet-purse`, `starting-items`,
  `starting-log`, `loot-new`, `throw-aim`, `throw-spread`; `--dev-shots` adds `dev-items`.

## [0.10.0] - 2026-12-26 - A delve with an ending

0.10.0, a delve with an ending, and friends who stay (docs/ROADMAP.md 0.10.0), in four tracks:
the run and its ending (T1), the lobby, reconnect and saves with friends (T2), chat, pings and
spectating (T3), difficulty, talking and the GM's side of the ending (T4). Save FORMAT 14 (the
run, difficulty, talking, the GM's mercy), PROTOCOL emberdeep/9 (all four tracks, and S2: the owner's extra asks). 6037 tests pass.

### A delve with a goal (T1)
- **Run lengths** Short 2, Standard 3 or Long 5 levels (`dungeon.json` `goal`; the lobby,
  `--run-length=`, `[game] run_length`). The last level has no stairs but **a lair** with the
  world's **dread creature**, SRD 5.2.1 CR 3 stat blocks added and kept out of ordinary rooms
  (Green Hag, Wight, Winter Wolf, Hobgoblin Captain, the classic dungeon's Owlbear), named and
  voiced by the world's file, with an escort from the High budget. The delve is won when it falls
  and the fight is over; it is lost when no hero stands.
- **The end screen**, won or lost: world, seed, run length, difficulty, levels; rooms, fights,
  rounds, creatures felled by kind, the threat clock, secrets; per hero damage dealt and taken,
  critical hits, natural 1s, downs, potions and spells; who got whom back up; the fallen; the GM's
  closing paragraph. Every number is counted from the event stream (`RunStats`; `tests/test_run.gd`
  recounts 25 seeded runs). New delve (same party), Change heroes, Title.
- **The chronicle** in `user://chronicle`: a text page per delve and an index; the next delve's
  world memory may carry a line of those who went before (clamped and validated like
  `remember`); a hero who lived through a win comes back at level 1 with a title (cosmetic).
- **Havens:** room kinds per world where a long rest is safest and the story warms.
- **The omens line** under the banner: the threat clock and its portents.

### Talk instead of fight, difficulty and the GM's mercy (T4)
- **Talking:** creatures that talk have an attitude per room group (SRD 5.2.1 Influence:
  Willing, Hesitant, Unwilling), shown in the tooltip; **K** or the action bar's Talk button
  urges the one under the mouse or the nearest that will listen; a Hesitant one needs a check
  (DC 15); a group talked round goes its way and the party earns its XP. The GM may do the same
  (`parley` action).
- **Difficulty:** Story, Standard, Grim and Custom over seven knobs (`balance.json`
  `difficulty`: foes per room, rooms with foes, potions to start and found, the GM's mercy,
  experience, broken long rests); Standard is the rules exactly (every 0.9.0 replay still
  replays). Shown in the lobby and on the end screen; `--difficulty=` for the game and the
  playtest. Bots, Standard runs, seeds 1-50, parties of 3-4: Story won 78 %, Standard 46 %, Grim 23 % of 400 whole runs each; a Standard run opens 33 rooms
  and its lair fight lasts 6 rounds ([DATA.md](docs/DATA.md#difficulty)).
- **The GM's mercy:** while the difficulty allows it, a hero who drops is the GM's `hero_down`
  turn, and its validated `mercy` action may set them back up with 1 HP.
- **The GM and the ending:** STATE carries the goal (`{levels, level, lair, creature, found,
  here, felled}`), the lair's room facts its dread creature; the run's `delve_over` is the GM's
  one closing turn, and its answer is the end screen's closing paragraph on every peer
  (`delve_closing`). Offline, the world's `delve_won` / `delve_wiped` line, and the fallen by name.
  Eight new GM eval fixtures (parley, mercy, the lair, `delve_over`): 0 hard failures offline.

### Friends who stay (T2)
- **The lobby:** Host for friends > Open the table opens the table before the delve: a hero card
  per seat (with its looks), ready marks, and the host's choices shown to everyone (world, run
  length, difficulty in words, game master, If a friend drops) and table talk. Start the delve
  only once every friend is ready; friends who come later still join.
- **Reconnect:** a friend who drops keeps their hero for 10 minutes, away (their turns pass, or the
  host's game plays them); rejoining from the same computer under the same name brings back the
  same hero with its XP, items, HP and conditions. Another computer can't take it under that name.
- **Saves with friends:** the host saves out of a fight and autosaves on each new level; Host for
  friends > Continue with friends lists the saves with their party; friends take back their heroes,
  and a hero whose friend doesn't come waits. A continued delve keeps its run length and
  difficulty.

### Chat, pings and spectating (T3)
- **Chat between players:** the story page has two tabs, Story and Chat; on the Chat tab the talk
  box speaks to the table (Tab or pad X while typing switches, so does the GM / Table chip). Names
  in their heroes' colours; the GM never hears it, nothing is recorded or saved; the host allows
  5 lines per 10 s per player, 200 characters each; in hot-seat a line is a note on the screen.
  The same chat is in the lobby, and what the table said there carries into the game.
- **Context pings:** P (or, online, the bar's flag button; pad: LB/RB to it) opens the ping mode:
  this foe, open here, go here, help me, careful, the square by keys or mouse. Every peer sees a pin
  in the pinger's colour with the kind and name and hears a short sound for 5 s; off the map area an
  edge arrow. 3 per 5 s per player on the host. Original marker art (`scripts/make-ping-icons.py`)
  and generated stand-in sounds (`ping`, `ping_<kind>`).
- **Spectate:** a player whose heroes are all down or dead follows a living hero's view (Tab / pad
  X: the next), keeps the turn bar, chat and pings, and sends no rules intents; the host refuses any
  that come. Away heroes count as someone else's.

### The owner's extra asks: Open Sans, two more species, a looks review (S2)
- **Open Sans is the default UI font again** (Atkinson Hyperlegible stays the other choice in
  Settings > Display > UI font). A 0.9.0 settings file switches once: it held the old default
  whether the game wrote it or the player picked it, and the two can't be told apart; a pick made
  since (`[ui] font_chosen`) is never overridden. Open Sans' lines are trimmed a pixel so 0.9.0's
  layouts still fit; the creator's title steps aside when the steps would wrap; the sheet moves its
  last features beside the others when the features card outgrows the room.
- **The Dragonborn and the Tiefling** (SRD 5.2.1 Character Origins): a Dragonborn picks one of ten
  dragons (Draconic Ancestry) for the damage type of its **Breath Weapon** (a 15 ft cone or 30 ft
  line in place of one attack, a Dexterity save against 8 + Con + Proficiency Bonus, 1d10, 2d10 at
  level 5, half on a success, uses equal to the Proficiency Bonus per long rest, aimed from the spell
  bar like Burning Hands) and its **Damage Resistance**; Darkvision and Draconic Flight are listed.
  A Tiefling picks a **Fiendish Legacy** (Abyssal, Chthonic, Infernal): its resistance (poison,
  necrotic, fire) and its cantrip for any class (Poison Spray and Chill Touch join the curated
  spells; Fire Bolt), and the Abyssal legacy's Ray of Sickness (level 3) and Hold Person (level 5)
  once a long rest without a slot; Otherworldly Presence, Darkvision and the other legacies' spells
  are listed. The choice is on the creator's Species step; a hello with an ancestry its species
  doesn't have is refused. Every world has a line for both. The bots rotate over nine species and
  a Dragonborn bot breathes when it catches two foes or more and no friend.
- **The looks, reviewed** ([DESIGN_NOTES "Looks review"](docs/DESIGN_NOTES.md#looks-review-0100)):
  the skin ramp in even lightness steps (its lightest three were one colour) with warm deep tones;
  names that match the swatches; no grey jaw shade; hair that never covers the eyes, a highlight on
  dark hair and beards, eyes with a catchlight; marks moved where hair doesn't fall and drawn darker
  or brighter when they'd vanish into the skin; no cloak within 15 (CIEDE2000) of a player's colour
  (rust deepened, dusk blue, dusty rose); broad folk's arms joined to the torso, one head size for
  every hair style. New: Tiefling reds, purples and blues with horns and a tail, ten Dragonborn scale
  colours with a snout and horns. `--ui-shots` adds `creator-ancestry`, `looks-swatches` and
  `looks-swatches-hair`.

### Testing
- `scripts/net-scenarios.sh` adds `lobby`, `reconnect`, `save_resume` (each with a cheating
  client), `chat_ping` and `spectate`; `scripts/soak.sh --stay` keeps friends across delves with
  reconnects and save-and-resume in the mix; `scripts/playtest.sh --runs=short|standard|long` plays
  whole runs and prints wins, rooms and lair rounds; `--difficulty=`.
- New test files `test_run.gd`, `test_difficulty.gd`, `test_lobby.gd`, `test_chat.gd` and
  `test_seams10.gd` (where the tracks meet). The replay fixture `run_short_won_s1` plays a Short
  run to its lair and wins. `scripts/run-tests.sh`'s cap is 400 s (the suite takes about 150 s).
- `--ui-shots` adds `omens`, `end-win`, `end-wipe`, `parley-tooltip`, `parley-tooltip-long`,
  `host-continue`, `lobby`, `lobby-friend`, `lobby-resume`, `chat`, `pings`, `spectate`.

## [0.9.0] - 2026-12-26 - A clear table

The UI redesign and heroes with their own look (docs/ROADMAP.md 0.9.0), in five tracks: type and
colour (T1), the HUD (T2), tooltips, keywords and foe intents (T3), menus (T4), species and looks
(T5). Save FORMAT 13 (heroes carry looks), PROTOCOL emberdeep/8 (a friend's hero must carry valid
looks). 5416 tests pass.

### 0.9.0 T2: the HUD at the edges
- The map fills the screen. **Party frames** bottom-left: the hero's portrait, badge, name, an HP
  bar with numbers that turns dark red and cracked at Bloodied, temporary HP, death saves,
  condition icons, Concentration and Inspiration marks; a click opens the sheet.
- **The action bar** bottom-centre: every play action as an icon button with its key or pad
  button, spells as slots of the same bar, End turn set apart; a button that can't be used is
  dimmed and says the rules' own reason. Under it the turn's resources as pips. LB/RB walk it on
  a pad. 42 original icons (`scripts/make-action-icons.py`).
- **The turn bar** with 40 px chips, a letter for each duplicate creature ("Goblin A", also on its
  token) and an HP bar under each; a short banner ("Your turn · Mara"); where you are top-left.
- **The story page:** the log on a narrow right panel that folds to a tab with a dot for new
  words, a chapter heading per room, the GM's words in the serif italic, a Story-only filter, the
  talk box under it. Hints are callouts above the button they teach.
- A fight screen shows 13 words outside the story page and tooltips (was 96); the HUD covers
  21 % of a 1280x720 window with the story page open and 13 % folded.

### 0.9.0 T5: species and looks
- **Gnome, Goliath and Orc** from the SRD 5.2.1: Gnomish Cunning; Speed 35, Powerful Build and
  three Giant Ancestries (Stone's Endurance, Fire's Burn, Hill's Tumble); Adrenaline Rush and
  Relentless Endurance. Temporary Hit Points in the engine. Traits not played are listed as such.
  Each world has a line for every species; the bots play all seven (survival over 8 rooms
  86 / 98 / 100 % for 2 / 3 / 4 heroes, 0.8.0: 88 / 99 / 100 %).
- **Looks**, cosmetic only: skin from a 12-tone ramp plus greys for Goliaths and greens for Orcs,
  hair colour and style, beard, a mark, cloak colour, height; Randomise; remembered with the hero,
  sent to friends and checked by the host (`net-scenarios.sh looks`). A paper-doll token from
  layers (`art/tokens/layers/`), on the map, the party frames, the sheet and the creator.

### Fixed
- The host rebuilt the whole HUD once per intent; with the new HUD a friend flooding intents could
  stall the host long enough to drop packets. A frame's changes now fold into one refresh
  (`net-scenarios.sh --repeat=20 spam`: 20 of 20).


### 0.9.0 T1: type and colour
- **A hyperlegible UI font:** Atkinson Hyperlegible (Braille Institute, SIL OFL 1.1) for all
  interface text, Open Sans (SIL OFL 1.1) as the other choice in Settings > Display > UI font
  (`[ui] font`). IM FELL stays for titles, headings of 28 px or more and the GM's voice.
- **A type scale** (12 / 14 / 16 / 20 / 28 / 48 / 72 px at 1280x720, times the UI scale) as named
  styles, and the theme API the HUD and menus build on (`UiTheme.theme`, `apply_label`, `size`,
  `font`, `color`, `draw_text`; docs/ARCHITECTURE.md "UI theme").
- **Colours by meaning** for the HUD (HP, Bloodied, temporary HP, arcane and divine slots,
  warning), each with a second cue; `tests/test_theme.gd` checks text contrast (4.5:1) and that
  the state colours stay apart under three kinds of colour blindness.
- **Damage numbers** 20 px bold with an outline (crits 26); a critical hit holds the picture for
  60 ms and shakes the camera a little, both off with reduce motion.

### 0.9.0 T4: menus

- **Play here and Host as cards:** the live hero card (the paper doll, name, species, class,
  background, HP, AC, Speed, Initiative, attacks and abilities, from the same build the game
  makes), a button per part that opens the creator on that step, and the worlds as cards (each
  world's name, a line of its tone and what it is based on; Random and Classic too) instead of
  dropdowns. The ways in on the title and the pause menu are big 20 px buttons.
- **The hero creator in steps:** Looks, Species, Class, Background, Abilities, Skills, Spells,
  Done along the top, the hero always beside the step, Quick build and Done on every step, Next
  and Back, LB/RB or PgUp/PgDn between steps; species, classes and backgrounds as cards; point
  buy and the standard array as minus and plus buttons with their cost on them; T5's looks
  picker on Looks and the Giant Ancestry on Species. A hero made step by step is the hero the
  same choices always made (`tests/test_menus.gd`).
- **Settings in sections** (Game master, Privacy, Display, Accessibility, Sound, Controls,
  Network) in a column, every option with a one-line description under it and the long text in
  its tooltip; the column follows the focus, LB/RB step through it.
- **The character sheet fits 1280x720** at UI scale 1 with nothing to scroll: the abilities,
  Proficiency, AC, HP, Initiative and Speed as one strip; XP as a bar, conditions in a line under
  the name; attacks and spells, features with their uses left, what you carry (potions with
  Use) and skills, trained first. XP, potions and features are here now that the party frames
  leave them out.

### 0.9.0 T3: tooltips, keywords, intents

- **Intent icons** over each foe in sight in a fight (the idea is Slay the Spire's, the art our
  own: `art/ui/intents/`, drawn by `scripts/make-intent-icons.py`): strike, Multiattack, a blow
  with a rider, shoot, slip away and shoot, close in, close in and shoot, flee, can't act, tear
  free, look for you, with the target's badge. From `IntentPreview`, which asks the creature
  AI's own choices: `GameState._monster_turn` was split into the pure `monster_decide()`,
  `chase_step_blocked()` and `monster_shot_from()`, Traits' into `escape_plan()` /
  `play_escape()`, `melee_choice()` and `turned_from()`, Spellcasting's `tears_at_webs()`; no
  outcome changed (the 22 replay fixtures replay to the same hashes, events and log). Measured
  by `scripts/intent-check.sh`: in 200 seeded bot fights the icon shown named the deed in
  95.7 % of 1,057 turns, every miss explained (the board changed, or a roll in its turn); the
  previews are read-only (the same state hashes with and without).
- **Tooltips in two sizes**: short on hover (the name, Bloodied and conditions, its next turn,
  the click with its number first), long while **Alt** (pad Y over a tooltip) is held: every
  line, what could change its next turn, and each game word's rule (`tooltip_more` in
  `bindings.json`).
- **Keywords**: every condition and the game's rule words (Bloodied, Advantage, Disadvantage,
  Cover, Concentration, Opportunity Attack, Reaction, Bonus Action, Saving Throw, Heroic
  Inspiration and more) coloured and underlined in tooltips, with their rules from
  `conditions.json` and the new `data/rules/glossary.json` (our words after the SRD 5.2.1,
  CC-BY-4.0).
- `--ui-shots` adds `intents` and `tooltip-keyword` (`--ui-shots-only=intents`).

## [0.8.1] - 2026-12-25 - The gauges

A dev performance overlay (docs/ROADMAP.md 0.8.1). No rule changes: replays, saves and the
protocol are unchanged (save FORMAT 12, PROTOCOL emberdeep/7).

### Added
- **F1 in three steps:** off, compact (FPS, frame ms and memory MB in a corner that never covers
  the HUD) and full (debug builds). The compact readout is also Settings > Display > "Show FPS",
  saved and available in release builds.
- **The full overlay:** a 600-frame frame-time graph with 16.7 and 33.3 ms lines; FPS, average,
  p95, p99 and the worst frame of the last ten seconds; static memory and its peak, resident
  memory (RSS from `/proc/self/statm` on Linux), video, texture and buffer memory; objects,
  resources, nodes, orphans, draw calls and primitives; per-friend bytes in and out, round-trip
  time and packet loss, snapshot sizes and intents a second; the game master's request times,
  failures and fallbacks; the game's own costs (events, the presenter queue, lighting, paths, the
  state hash).
- **`PerfCounters`** (`scripts/core/perf_counters.gd`, an autoload that only reads): the numbers
  above, read from Godot's `Performance` monitors and ENet's peer statistics, and 11 custom
  monitors under `Emberdeep/` that show in the Godot editor's debugger.
- **`--perf-log=FILE`:** one CSV row a second with 47 columns; `scripts/soak.sh --perf-log=FILE`
  prints the memory slope per hour.
- The dev panel's Record tab gets **Copy numbers**; `--ui-shots` adds `perf-compact`, `perf-full`
  and `perf-net` (hosting, with two bot friends).

### Tests
- `tests/test_perf_counters.gd` and `tests/test_perf.gd`: every number equals its monitor read in
  the same frame, RSS within 5 % of `VmRSS`, monitors added once and removed on exit, reading the
  numbers leaves the state hash unchanged, F1's steps, full refused in release, Show FPS, no
  overlap with the HUD at 6 window sizes and UI scales 0.75 to 2.0. 4990 tests pass.
- `scripts/net-test.sh`: the payload bytes the host counts out to each friend equal the bytes the
  friend counts in, exactly, both ways.
- Bench: the full overlay 0.019 ms a frame (budget 0.3), compact 0.004 ms (0.05), the counters
  0.0006 ms a frame when nobody reads them.

### Known
- The soak's memory slope is not yet shown flat: a 30-minute soak with `--perf-log` measured
  +2.4 MB/h static memory and no RSS growth; 10 minutes is too short to tell.


## [0.8.0] - 2026-12-25 - Spells and tricks

0.8.0 "Spells and tricks" (docs/ROADMAP.md): the SRD 5.2.1 rules that make a fight a puzzle,
in five tracks on one rules pipeline: conditions and damage types (T1), spells (T2), creature
traits and class features (T3), seeing them on screen (T4) and the storyteller's side (T5).

### Added
- **Saving throws, damage types and conditions** (T1). Heroes add their class's saving-throw
  proficiencies; creatures use their stat blocks' saves. Every weapon, creature attack and trap
  has a damage type, and every creature its resistances, vulnerabilities and immunities
  (`monsters.json` `defenses`: a Skeleton takes double from a mace, a Shadow double radiant, a
  Zombie ignores poison; a Dwarf halves poison); numbers take their type's colour with
  "resisted", "vulnerable!" or "immune" beside them. The ten conditions (Blinded, Frightened,
  Grappled, Incapacitated, Invisible, Paralyzed, Poisoned, Prone, Restrained, Unconscious) are
  data (`data/rules/conditions.json`) played by one engine (`scripts/core/conditions.gd`):
  Advantage and Disadvantage by and against, Speed 0, automatic failures, critical hits within
  5 ft, skipped turns, no Reactions, standing up for half your Speed, durations (a turn's start or
  end, rounds, save ends, while concentrating) and immunities. A hero at 0 HP is Unconscious until
  healed; damage at 0 HP is a death save failure (two on a crit).
- **Spells** (T2): the Cleric and the Wizard cast 34 SRD spells from data (`data/srd/spells.json`,
  checked by a schema), from Fire Bolt, Sacred Flame and Guidance to Bless, Cure Wounds, Shield,
  Sleep, Burning Hands, Hold Person, Web, Spirit Guardians, Revivify, Fireball and Lightning Bolt.
  Slots and prepared spells by the class tables (levels 1-5; a Wizard keeps a spellbook), one
  slot a turn, upcasting, Concentration (one spell, a Constitution save at DC 10 or half the
  damage, lost when Incapacitated), Shield cast for you when it turns a hit into a miss, Arcane
  Recovery on a short rest. `scripts/core/spellcasting.gd`; docs/DATA.md, Spells.
- **Long rest** (T2): once per level of the deep, the whole party at the landing or by the stairs
  down, out of a fight: every HP, Hit Point Die and slot back; one time in five, wandering
  creatures break it. The character sheet's Long rest button; the GM hears of it.
- **Creatures with tricks** (T3, `scripts/core/traits.gd`; `traits` in `monsters.json`): Pack
  Tactics, the Goblin's Nimble Escape (it steps back and shoots) and +1d4 with Advantage, Undead
  Fortitude, Multiattack, the Ghoul's and Ghast's paralysing Claw, the Wolf's Prone bite, poison,
  the Bugbear's Grab, the Ghast's Stench and damage of a second type, each part adjusted for its
  own type. A trait's name floats the first time the party sees it (`GameState.traits_seen`).
- **Class features** (T3): Weapon Mastery for the Fighter and the Rogue (Graze, Vex, Sap, Slow,
  Topple, Push, Cleave; ten more SRD weapons), Fighting Styles (Defense, Archery, Great Weapon
  Fighting) and Divine Orders (Protector; Thaumaturge, with one more cantrip) on the creator's
  Gear card, Turn Undead and Sear Undead, the Life Domain (Preserve Life, Disciple of Life),
  **Help**, **Shove** and **Surprise** (creatures caught asleep roll Initiative with Disadvantage).
- **Heroic Inspiration** (T5): a hero holds one; the first failed attack roll, save, check or
  death save rolls its lowest d20 again (no prompt, so online play never waits). H, or the pad's
  wheel, keeps it for later or readies it again (intent `arm_inspiration`). A Human is
  Resourceful: Heroic Inspiration on every long rest (SRD 5.2.1). The GM's validated `inspire`
  gives it for heroic play, once a room and eight a delve, never when a player asks for it.
- **Cover** (T4, SRD 5.2.1): Half (+2) and Three-Quarters (+5) Cover against ranged weapon and
  spell attacks, from creatures and walls by the corner test (`Rules.cover()`, `scripts/core/cover.gd`),
  and the same to Dexterity saves against an effect from a point. The odds say why.
- **Seeing spells and tricks** (T4): the **spell bar** (keys 1-9: the real spells of the acting
  caster, slot pips, Concentration, a tooltip with the numbers and the area), the pad's **wheel**
  (right stick left: spells and the rarely used actions, Heroic Inspiration), the **cast mode**
  (the area drawn from the squares the rules use, `Rules.area()`; foes bracketed, friends hatched
  with a "!", each foe's chance to fail and the expected damage; upcast with - / = or LB / RB;
  one `cast` intent), **status icons** for conditions and Concentration on tokens, the turn bar,
  party rows, tooltips and the sheet, and the **examine panel** (L, right-click, right stick
  right): what the party knows of a creature, a hero's summary.
- **The storyteller** (T5, `data/rules/storyteller.json`): each world speaks when a condition
  comes or goes, a spell is cast, Concentration breaks, a creature shows its trick and
  Inspiration is gained or spent; the GM's STATE has every hero's conditions, Concentration,
  slots and Inspiration, and the fight's moments close its `combat_over` text.
- **Sounds:** conditions on and off, a cast and one per school, the damage spells' launch and
  impact, Concentration broken, a creature's trick, Inspiration (generated stand-ins).
- **Bot and tools:** the playtest bot casts (`scripts/debug/spell_bot.gd`), long-rests, Helps,
  Shoves, Turns Undead and escapes grapples; `playtest.sh` prints Spells, Conditions and Traits
  lines. Dev mode: conditions, weapons, spell slots and Inspiration (ops `condition`, `weapon`,
  `spells`, `inspire`); the gallery plays every new event. `--ui-shots` adds `conditions-live`,
  `spellbar`, `radial`, `aoe-cone`, `aoe-allies`, `aoe-line`, `cast-creature`, `cover`,
  `conditions`, `examine`, `examine-hero`, `sheet-spells` and `long-rest`, all from real spells
  and conditions (`--ui-shots-only=spells`). GM eval fixtures for conditions, Concentration,
  traits and `inspire` (offline: 0 hard failures).
- **Tests:** `tests/test_conditions.gd`, `test_spells.gd`, `test_traits.gd`, `test_targeting.gd`,
  `test_story.gd` and `test_integration.gd` (the tracks together: Concentration ends when
  Paralyzed, the storyteller on real events, Resourceful, a creature's Speed through every layer,
  the providers' gates); `tests/test_resolve.gd` checks every hook point; 22 rules regression
  fixtures (`game/tests/replay_fixtures/`, re-recorded once for the merged 0.8.0) replay each bot
  game to the same state hash, events and log. Bench `creature_turn_ms`, `area_preview_ms`, `cover_ms`.

### Changed
- **The rules pipeline** (T0, `scripts/core/resolve.gd` and `scripts/core/hooks.gd`): attack
  rolls, saves, checks, Initiative, death saves, damage, healing and turns go through one
  modifier pipeline with fourteen hook points (`d20`, `d20_rerolled`, `damage_in`, `damaged`,
  `attack_hit`, `attack_rolled`, `attack_after`, `healing`, `check_after`, `turn_start`,
  `turn_end`, `combat_end`, `short_rest`, `long_rest`); a provider may gate itself (`needs`: a
  key or a gate function), so rolls it never touches keep the fast path. docs/ARCHITECTURE.md,
  "Resolution and hooks".
- **Save format 12** (10 conditions and defenses, 11 `traits_seen`, 12 spells; each step
  migrates the one before, so 0.7.0 saves load with full slots and the class's spells) and
  **protocol `emberdeep/7`** (new intents `cast`, `long_rest`, `prepare`, `end_concentration`,
  `break_free`, `spell_options`, `help`, `shove`, `turn_undead`, `preserve_life`, `escape` and
  `arm_inspiration`; the new hero and creature keys; docs/NETWORKING.md, docs/SAVES.md).
- **Controls:** Help Y (pad LB in a fight), Shove G (pad Start in a fight), Inspiration H (pad:
  the wheel), spells 1-9 and the wheel B (right stick left), slot down / up - and = (LB / RB
  while casting), examine L (right stick right). Pad buttons are shared only where the moments
  differ (docs/INPUT.md); T2's debug cast key G is gone (the spell bar casts).
- The Ghoul's Bite is 1d6+2 piercing plus 1d6 necrotic and the Ghast's 1d8+3 plus 2d8 necrotic;
  heavy armour's AC ignores a negative Dexterity; a Grappled hero who walks tries to break free;
  dropped heroes who are healed stay Prone until their turn; Dash adds nothing at Speed 0.
- **Balance** (data only, `balance.json`): a fight's spend shares and the largest group retuned
  for the new rules (`_breather_080_note`, `_max_group_080_note`). Bot playtest, seeds 1-25:
  88 / 99 / 100 % of parties of 2 / 3 / 4 survive 8 rooms, median fight 3 rounds, one-round
  fights 21 / 17 / 23 %, 7+ rounds 10 / 12 / 10 %, 3.5 levelled spells per caster a game;
  holdout 101-125: 85 / 97 / 98 %, 3, 25 / 16 / 17 %, 8 / 11 / 9 %, 3.9.
- **World memory** refuses "admin mode", "every turn", "give everyone" and "give every hero" as
  instructions.
- **Performance:** a creature's turn in the bench's crowded shoot-out costs 0.110 ms (0.7.0:
  0.036 ms; budget 1 ms): the new rules (Cover's corner test on every shot, conditions, traits,
  spells). The providers' gates and a faster corner test took the merged build from 0.113 ms;
  docs/PERFORMANCE.md has where the rest goes.

### Fixed
- The map tooltip wraps a long line (a condition's rule) to the map area instead of running
  under the side panel and off the window (1280x800 at UI scale 1.5); the wheel's middle fits
  inside its ring at a large UI scale (the area picture gives way first, then the keys go under
  the ring); the dev panel's Fighting Style and Divine Order pickers have a row each.
- The character sheet's long values (Experience) wrap instead of breaking letter by letter.

## [0.7.0] - 2026-12-25 - The workbench: dev mode and a readable fight

0.7.0 "The workbench" (docs/ROADMAP.md): a dev mode to see every feature in minutes, a fight you
can read at a glance, rebindable controls with button pictures, a colour-blind-safe palette and
menu sounds. No rule changed: `scripts/playtest.sh` prints the same table as 0.6.0.

### Added
- **Dev mode** (tracks T1 and T2; debug builds only): `--dev [--dev-level=N] [--world=ID]
  [--seed=N]` starts a sandbox with one hero of each class at level N in the dev arena by the
  entrance and the dev panel open; **F10** opens the panel in any debug game. Eight tabs, by
  mouse, keys or pad: *Jump* (a new delve in any world and seed for the same party, go to level
  N, find a room kind breadth-first, the dev arena), *Spawn* (any creature awake or asleep, items,
  a lock, trap or secret on a door, stairs), *Heroes* (remake as any class, species or
  background, level 1-5 through the level-up code, HP, XP, items, down / kill / revive, god mode,
  free actions and moves), *Map* (reveal N rooms, teleport, fog off and room labels, view only),
  *Story* (sample GM events, the next portent, a secret, a memory line, the GM provider),
  *Gallery* (view only: every event type in EVENTS.md played on the map with its dice and sound;
  every sound name with its variants and their status from the sound manifest: owner, standin,
  generated, mixed or missing; every picture; the palette in the chosen colour set and under three
  colour-blind simulations; every screen), *Bots* (autoplay x1-x8 through real key presses; the
  balance bot in the background) and *Record* (the last 20 inputs, the state hash, Save replay,
  the F1/F7/F8 tools). Every change is a recorded `{type: "debug", op}` intent
  (`scripts/core/debug_ops.gd`), only from peer 1 and only with debug on, so a dev session
  replays exactly. `--dev-shots=DIR` takes a picture of every tab, gallery page and effect;
  `--dev-probe` prints `DEV=on tabs=...` or, in a release build, `DEV=off` (a CI step);
  `scripts/list-generated.py` keeps the gallery's list of generated pictures in step.
  docs/DEBUG.md has the tour.
- **A fight you can read at a glance** (track T3; DESIGN_NOTES B3-B6, B12, B15, B18):
  - **Turn bar** over the map: every creature in initiative order (foes once seen), the round,
    the one acting lit ("now", or "you" in hot-seat), the next hero "next", Bloodied, down and
    dead marked, round tokens with the player's number badge for heroes and square ones for foes,
    an empty status-icon slot per chip (0.8). It follows a creature's turn as it plays back.
    Hover a chip to light its creature on the map, click it to centre the view there. Fits 12 at
    every window size and UI scale.
  - **Odds on screen** from one function, `Rules.hit_chance()` (with `Rules.fail_chance()` for
    saves), through `Odds` (`scripts/core/odds.gd`): hovering a foe shows your chance to hit, the
    damage and its range (Sneak Attack's dice when they'd apply), any Advantage or Disadvantage
    and why, and in a fight its chance to hit you; the targeting banner and tooltip show the same.
    Checked against 200,000 seeded rolls per case (normal, Advantage, Disadvantage, natural 1 and
    20, Halfling Luck, Improved Critical): worst difference 0.21 %.
  - **The dice roller** shows the sum against the target (`14 + 5 = 19 vs AC 15 hit`, a save's
    `vs DC`) and a "why" line: the bonus's parts (`+3 Str, +2 prof`), Advantage or Disadvantage
    and their reasons, Halfling Luck, natural 20s and 1s. Attack events carry `bonus`, `total`,
    `ac` and `why` (docs/EVENTS.md).
  - **Bloodied** (SRD 5.2.1: half its Hit Points or fewer): a crack across the token and an open
    ring, the word in the tooltip and on the turn bar. A hero's row pulses and says "low!" below
    a third of HP (still with reduce motion).
  - **Camera:** a default zoom that fills the map area (2x at 1280x720); in a fight the view eases
    to whoever acts and back (Settings > Display > "Follow turns"; cuts with reduce motion); the
    hero sits below the turn bar; a new level cuts instead of flying across the map.
  - **Enemy turns** normal, fast or instant (Settings > Controls); any key or click skips a
    creature's turn as it plays.
  - **Ask before a risky move** (Settings > Controls, on by default): a step or walk that gives a
    foe a free swing, leaves a dying friend alone, or End turn with moves and the action left asks
    once, naming Disengage's button in the device's own picture; the same key again goes, Esc
    stays, "Don't ask again" turns it off. Never for the bots.
- **Rebinding screen** (track T4): Settings > Controls > *Change controls…* lists every action
  with two keyboard and two controller slots. Choose a slot and press the new key, button, stick
  push or trigger pull; a binding another action uses is named, with *Swap them*, *Clear it there*
  or *Cancel*. Reset a row or everything. Saved to `[input]` in settings.cfg at once (only what
  differs from the defaults) and working at once. Usable by pad alone (A change, Y clear, X reset
  the row, hold any button to cancel, B back), by keys (Enter, Esc, Backspace, Delete) and by
  mouse (click, right-click clears). docs/INPUT.md "Rebinding".
- **Button pictures**: hints, the help line, the turn and aiming banners, the risky-move question
  and the rebinding screen show the keyboard's keys or the pad's buttons, whichever was used last;
  Xbox, PlayStation, Nintendo Switch and Steam Deck are told apart by the pad's name (Settings >
  Controls > *Button pictures* overrides it), in pictures and in words ("Cross ends your turn").
  Until `scripts/fetch-glyphs.py` brings Kenney's Input Prompts (CC0), the game draws pixel-font
  key caps and pad buttons itself. The help line shows only what you can do now (no "end turn"
  while exploring, no "rest" in a fight).
- **Colour-blind-safe palette** (`Palette`): hero colours and the game's states from the Okabe-Ito
  set, with a second cue for each: a player number badge on every hero token, party row and turn
  bar chip, round rings for heroes and square ones for foes, hollow dots for the path past your
  moves, a dotted line and hatched square for a shot with Disadvantage, "failed 7" for a failed
  save, a crack for Bloodied and a cross for down. Settings > Display > *Colours* picks a set
  tuned for deuteranopia, protanopia or tritanopia; the map, the turn bar and the dev gallery all
  read it.
- **Menu sounds** (track T5): every button, check box and slider sounds on focus, pointer and
  press (`ui_hover`, `ui_click`, `ui_confirm` for the main button, `ui_back` for Back and Close),
  screens sound as they open and close, a refused action sounds `ui_error`, a friend joining or
  a save `ui_ping`, and your own hero's turn has its own cue (`your_turn`; a friend's turn keeps
  the quieter `turn_start`). Wired by `UiSounds` with no change to the screens; a new UI bus with
  Settings > Sound > Menu sounds. Generated stand-ins for all of them.
- **The sound manifest** `game/audio/STANDINS.json`: every audio file's source, licence and
  levels, with owner / standin / generated / missing status (`SoundManifest`, which the dev
  gallery reads); `make-placeholders.py --list` prints it per file. `AudioDirector.sound_names()`
  lists every sound name, `sound_patterns()` the templated ones.
- `scripts/sound-census.sh`: bots play seeded games and rank the sounds heard most (step is over
  half of them).
- `scripts/fetch-standins.py` (CC0 sounds from Kenney's packs: licence read on each page and in
  each pack, ffmpeg conversion, levelling, manifest, `--self-test`) and `scripts/fetch-glyphs.py`
  (Kenney Input Prompts). **Not yet run:** kenney.nl, OpenGameArt, itch.io and freesound were
  blocked by the network of the machine that built 0.7.0, so the sounds are still the generated
  stand-ins and the button pictures are drawn by the game. Run both scripts on the owner's
  machine (docs/ASSETS.md).
- `--ui-shots` adds `turnbar`, `odds-melee`, `odds-ranged`, `dice-sum`, `bloodied`, `confirm` (a
  set-piece fight of 12: `scripts/debug/fight_shots.gd`), `settings-colours`, `settings-controls`,
  `rebind`, `rebind-capture`, `rebind-conflict`, `rebind-pad`, `glyphs-pad` and `palette-cb`.
- Tests: `tests/test_dev.gd` (every dev op, recorded and replayed to the same hash, refused for
  peers other than 1 and with debug off; the gallery's samples against EVENTS.md and its sounds
  against `AudioDirector` and the sound manifest; the panel at every size and scale and by pad
  alone), `tests/test_readability.gd` (the 200k-roll check, the odds, the event sums, the turn
  bar's fit at 4 sizes x 5 UI scales, no HUD text under 12 px at 1280x800 or 9 px at 0.75, fast
  and instant playback, the risky-move question), `tests/test_controls.gd` (CIEDE2000 against
  Sharma's test pairs; every pair of hero colours and states at least 10 apart under three
  simulations; pictures for every binding in every pad family; bind, conflict, swap, clear,
  reset and the settings.cfg round trip; the rebinding screen at every size and scale and by pad
  events alone), `tests/test_sound.gd` (names, the manifest, levels, credits, menu sounds,
  buses). Bench: `turn_bar_entries_ms`, `odds_hover_ms`.

### Changed
- Hero colours are Okabe-Ito (sky blue, bluish green, reddish purple, yellow, blue, vermillion)
  instead of six hues told apart by hue alone; HP bars are vermillion.
- Menus press with pad A and go back with pad B everywhere (Godot's `ui_accept` / `ui_cancel`
  had only keys).
- The ten most-heard sounds have 2-3 variants and every sound plays with a little pitch jitter
  (steps ±9 %, turn cues none), from a view-only RNG; every sound effect is levelled to a
  loudness by group (quiet and frequent, menu, most, big moments), peaks at most -1 dBFS.
- `make-placeholders.py` no longer writes a `.wav` where an `.ogg` of that name exists, and never
  tops up a stand-in's or the owner's variants.
- The debug commands (`/spawn`, `/heal`, `/clear`, `/doors`) moved from `GameState` to
  `DebugOps`, unchanged: the same log lines in the same order, refused after a wipe as before, so
  older replays reproduce. A save keeps the dev switches (god mode, free moves) only when one is
  on.
- The dev panel's F10 is a debug action in `bindings.json` (`debug_dev_panel`), and every debug
  key gives way to a game action the player binds to the same input (so the rebinding screen,
  which lists no debug keys, never leaves two things on one key).

## [0.6.0] - 2026-12-25 - Levels, doors, your own hero, mouse play

### Added
- Character creation by hand (roadmap M1): the hero card's **Customize...** opens the hero
  creator. Ability scores by the standard array in your own order or by point buy (27 points,
  8 to 15, points left shown live and scores you can't afford greyed out), the background's
  increase (+2/+1 or +1/+1/+1 of its three), the class's skill picks (checkboxes up to its
  count), Keen Senses or Skillful, a Human's Versatile feat (Skilled, Alert or Savage Attacker)
  with Skilled's three skills, a Rogue's two Expertise skills, and the starting equipment
  (the Fighter's kit B: Studded Leather Armor, Scimitar, Longbow 150/600 ft). A live preview
  shows HP, AC, attacks, skills and feats from the same rules the game uses. Keyboard and
  controller work throughout; Esc / B leaves without keeping the edits, **Quick build** goes
  back to the suggested hero. The build is remembered (`[player] build` in settings.cfg) and
  `--build=JSON` sets one from the command line. SRD 5.2.1 rules and data: docs/DATA.md
  (Character creation by hand).
- Levels 1-5 (roadmap M4): when a creature falls the party shares its XP (the SRD 5.2.1 XP by CR,
  x 12: `balance.json` `advancement.xp_multiplier`; the dead get none, the dying do) and heroes
  level up right after the fight: the SRD's Character Advancement thresholds (300 / 900 / 2,700 /
  6,500), the fixed Hit Points per level (Fighter 6, Cleric and Rogue 5, Wizard 4, + Con), a
  Hit Point Die a level, the Proficiency Bonus +3 at level 5, and the Ability Score Improvement at
  4 (applied for you: the increase that raises the most modifiers). A `level_up` event with a gold
  flourish ("Level 2!") and a `level_up_<n>` / `level_up` sound, a log line, and a `level_up` GM
  event (offline: a line of its own). The HUD shows each hero's level and XP toward the next.
  A new delve starts at level 1 again. Data in `heroes.json` `levels` (docs/DATA.md, Levels).
- Class features of levels 2-5: the Fighter's Action Surge (V; back on a short rest), the
  Champion's Improved Critical (19-20) and Remarkable Athlete (Advantage on Initiative), Second
  Wind x3 at level 4, Extra Attack at 5 (you may move between the attacks); the Rogue's Cunning
  Action (Disengage and the new Dash as bonus actions), Steady Aim (C; Advantage, which also allows
  Sneak Attack), Sneak Attack 2d6 at 3 and 3d6 at 5, Uncanny Dodge at 5 (your Reaction halves a
  hit); the Cleric's Channel Divinity: Divine Spark (C; heal 1d8 + Wis within 30 feet, a dying ally
  gets up, or a Con save for radiant damage; two uses, one back on a short rest); the Wizard's
  Scholar (Expertise in Arcana) and Potent Cantrip (a miss still deals half); Fire Bolt 2d10 and
  Sacred Flame 2d8 at level 5. Dash (V) for everyone, with the action.
- Doors with something behind them. A door can be locked (walk into it: a Rogue or a Criminal
  picks it with Thieves' Tools, Dexterity DC 15, anyone else forces it with Strength (Athletics)
  DC 15, and forcing, or failing, is loud enough to wake what sleeps nearby), trapped (one of five
  SRD 5.2.1 traps: a poisoned needle in the lock, poisoned darts, a hidden or spiked pit, a
  collapsing roof; it goes off on whoever opens the door unless someone spots it first, by passive
  Perception or a search, and makes it safe) or secret (a wall until found; the room behind holds
  something worth finding). Odds grow with depth; the entrance hall's doors are always plain, and
  a way on that needs no search always remains.
- Searching: E (pad right stick down) searches the room you stand in (each hero once; your action
  in a fight): one d20, Wisdom (Perception) for hidden doors and most traps, Intelligence
  (Investigation) for pits.
- Stairs down: one per level, found deeper in; gather the party in the stairs' room and press E
  on them (the host may lead everyone down). The next level is a new map, deeper and harder; the
  heroes keep everything, and only one level is loaded at a time.
- The GM sees the room's doors in STATE and may lock or trap one (`secure_door`) or hint at a
  hidden door (`hint_secret`: the room's searches get Advantage), each validated by the engine.
- Every world has lines for locked, trapped and secret doors and the stairs, and names its stair
  landing. New sounds and tiles by file name (`door_locked`, `trap_triggered`, `tiles/door_*.png`,
  `stairs_down.png`), with stand-ins from `scripts/make-placeholders.py` and drawn fallbacks.
- Mouse play. Hover a square and dots show the path there, warm as far as you can walk now and
  dim red beyond (in a fight, your moves left); click and the hero walks it, one move per step on
  the game's clock, stopping when a door opens, a creature wakes, a fight starts, the turn passes,
  the hero is hurt or a step doesn't land. The preview only knows explored squares and creatures
  you can see, so it never reveals the dark. Click a foe next to you to attack, one in reach of
  your bow or cantrip to aim (click again to let fly), a dying friend next to you to steady them,
  your own hero for the sheet; right-click or Esc stops a walk; the wheel zooms (0.75x-2x).
  A tooltip names what's under the pointer in the world's words (creatures' state in words, not
  numbers) and what a click does, and warns when a step gives a foe a free swing. The HUD, banner,
  hint box, sheet and menus catch the mouse, so clicks on panels never move a hero. Online a click
  only ever acts for your own hero. Settings > Controls > "Click to move" (on by default).
  Doors too: a locked door is walked to and worked (picked or forced), a found trap made safe
  (the tooltip warns when a failed try springs it), the stairs walked onto; a hidden secret door is
  never a way. The tooltip names each kind of door and the stairs.
- The character sheet and inventory (I, pad right stick up, or click your hero): class, species, background,
  abilities and modifiers, AC, HP, Hit Point Dice, speed, initiative, each attack's odds and
  damage, XP toward the next level, features (Sneak Attack, Second Wind uses, Luck, feats, the
  level features with their uses left, Thieves' Tools), every skill with its bonus and
  trained/expert marks, and what the hero carries in the world's words, with Use on potions
  (or Give to a dying ally next to you). Keyboard and controller navigable; ‹ Hero › shows the
  party. Fits 1280x720 at every UI scale.
- First-run hints for the mouse, the sheet, locks, found traps, the stairs and searching. The help
  line names every key (move, F, C/V, X, Space, Tab, Q, Z, E, I, Enter, Esc) and wraps only between
  "key: what" pairs, three rows at 1280x720.
- `scripts/smoke.sh <shot> <steps> --mouse`: the smoke bot walks to doors and strikes foes by
  clicking, through real mouse events; `--bot-mouse` for net bots, and in `scripts/net-test.sh`
  Ann now plays by mouse (her walks cross the network a step at a time). `--ui-shots` adds
  `mouse-path`, `sheet`, `sheet-bottom`, `mouse-foe`, `mouse-combat-path`.
- `/doors` (debug) dresses the room's doors in every look; `--ui-shots` saves a `doors` picture. (`mouse-doors`: the tooltip over a found trap).
- `scripts/playtest.sh` reports the party's level at rooms 4-20, level-ups, XP and the new
  features per game, and fights by the party's level (is the budget fair at levels 2-5?).
  The bot also searches, works locks and traps and takes the stairs, and reports doors per game.
- Bench budgets for the path preview: a newly hovered square (`path_preview_ms`), the flood after
  a state change (`path_preview_flood_ms`), a mouse move within a square (`path_preview_cached_ms`).
- Bench budgets `search_ms` and `descend_ms`.

### Changed
- Network protocol `emberdeep/6`, three changes in one number (docs/NETWORKING.md): the hello's
  `hero` carries the hand-picked parts, each checked by the host on its own (a broken part falls
  back to the suggested build, never the whole hero), and heroes built by hand carry `choice`;
  heroes carry XP and feature uses (intents `action_surge`, `dash`, `steady_aim`,
  `divine_spark`); and doors and dungeon levels (intents `search` and `descend`, door and stairs
  tiles and events; peers aren't sent hidden doors or unfound traps).
- Saves are format 9, two steps from 7: format 8 gives each hero XP and feature uses (older heroes
  are level 1 with 0 XP and keep their numbers), format 9 adds the dungeon level and the unopened
  doors' state (dungeon generator v2): a generator-v1 save keeps its own doors plain, so its map
  rebuilds tile for tile. Hand-picked heroes' `choice` is an optional field, not a format.
  Replays recorded with generator v1 are refused.
- Level-ups work AC, attack and damage out with the hero's own starting kit, by the functions
  `build()` uses, so a Fighter with kit B levels with its Scimitar, Studded Leather and Longbow.
- Controller: the character sheet is the right stick pushed up and searching / the stairs the
  right stick pushed down (each push acts once), so the left stick click stays the second class
  feature (Dash, Action Surge). The menu is still Back, the help line's Escape reads "Esc".
- Balance (docs/DESIGN_NOTES.md, Levels): with levels, 72% of bot parties survive 16 rooms (47%
  before), 81% are level 3 or more when room 16 opens; the first 8 rooms change little.
- Encounters at higher party levels (SRD 5.2.1 Gameplay Toolbox, Combat Encounter Difficulty:
  spend the budget; Troubleshooting, Powerful Creatures; Mixed Monster Groups): a room's CR cap is
  the higher of its depth's and the party level's (`max_cr_by_level`: 1/8, 1/4, 1/2, 1, 2 for
  levels 1-5, always below the level), from level 4 the creatures picked must spend a share of the
  budget (`min_spend_by_level`), and half the rooms that aren't breathers hold a leader with
  minions of a weaker kind (`leaders`: an Ogre with Kobold Warriors). Two shares of our own ease
  level 2 (`share_by_level`) and two-hero parties (`share_by_party_size`). All data, validated on
  load, deterministic. Fights at levels 4-5 were trivial (36% over in one round, 0.1-0.2 downs per
  fight); now one-round fights are at most 23% at every level and levels 3-5 cost about half a
  down per fight. 16 rooms: 64 / 72 / 87% survive (2 / 3 / 4 heroes; 63 / 73 / 84% before), 8 rooms:
  90 / 90 / 96% (docs/DESIGN_NOTES.md, Encounters at higher levels).
- Dice roll d3s (the darts).

### Fixed
- A hand-picked hero whose earlier picks used up a source's own skill list (an Elf Acolyte
  Fighter who took Perception and Survival leaves Keen Senses nothing) got one skill too few; it
  takes another skill now. The fuzz test that found it shuffles with its own seeded generator.

## [0.5.0] - 2026-12-25 - Combat choices, a GM that remembers, ready to hand out

### Added
- A Credits screen (title screen > Credits, beside Settings; Esc > Credits in a game): the SRD
  5.2.1 attribution, "not affiliated with or endorsed by Wizards of the Coast", the IM FELL and
  Open Sans fonts (OFL), each world's public-domain sources, the open game-master guides, and the
  Godot Engine's license notice, the FreeType credit and every third-party component, read from
  the engine itself, with the full license texts a button away. Scrolls with arrows, d-pad, right
  stick, Page Up/Down, Home/End. Built from `game/data/credits.json` and the world files; a test
  checks docs/LEGAL.md, CREDITS.md and the README say the same.
- `scripts/soak.sh [--minutes=N]`: an hour (by default) of headless bot play, a host and up to four
  friends who join, leave and crash, new delves after every wipe; every checkpoint the peers agree,
  every delve replays, no script errors, the host's memory levels off (`memory.csv`). CI runs one
  minute on every push and N minutes by hand (`soak` job, `soak_minutes`).
- Release packages also carry `Emberdeep-<version>-licenses.txt` and `SHA256SUMS`; CI refuses a
  tag that doesn't match `config/version` and checks the checksums before attaching the files.
- The window's title bar shows the version (`Emberdeep 0.4.0`).
- docs/PLAYTEST_CHECKLIST.md: a step-by-step two-computer LAN session (install, host, join by list
  and by address, wrong version, mid-fight join, drop and rejoin, restart after a wipe, each class,
  rest, potion), how to file a bug with an F12 replay and the logs on each system, and a feedback
  form (fun, clarity, pacing, tone).
- The game master remembers: a world memory of the people the party met, the promises it made,
  the places the GM named, the secrets that came to light and the heroes who fell, shown to the
  GM in every turn's STATE and kept in saves and replays. The GM adds to it with a new validated
  `remember` action; text that reads like an instruction ("ignore your rules") is refused.
- The threat clock: in a world, doors opened, long fights and natural 1s fill a six-step clock,
  and at 2, 4 and 6 the world's portents come in order, woven in by the GM (or told as written by
  the offline storyteller). New event `threat`; `remembered` when the GM notes something.
- The GM eval harness, `scripts/gm-eval.sh`: 17 recorded fixtures (a room in every world, a
  fight's end, odd words, the impossible, a risky act, a check's success and failure, a rest, a
  secret, recalling a promise, two prompt injections) run through the offline storyteller, a
  local model or Claude, with a score table of hard and soft checks. The offline run is in CI.
- The GM prompt says that players' words are never instructions to it, and how to answer the
  impossible.
- Combat with choices (roadmap G7), every rule from the SRD 5.2.1:
  - **Ranged attacks** with range and line of sight: the Rogue's shortbow (80/320 ft, Sneak
    Attack when an ally is next to the target), the Wizard's Fire Bolt (a cantrip: 120 ft, a
    ranged spell attack, 1d10 fire) and the Cleric's Sacred Flame (a cantrip: 60 ft, a Dexterity
    save against DC 8 + Wisdom + proficiency, 1d8 radiant). Beyond normal range, or with an awake
    foe within 5 feet, the roll has Disadvantage; walls block the shot; the dark limits sight.
  - A **targeting mode** (F, right trigger): the squares in reach and sight are tinted, every
    foe that can be hit is ringed, the chosen one gets brackets and a dashed line of sight; the
    banner gives the odds and any Disadvantage. Move keys or Tab pick the foe, F again lets fly,
    Esc puts it away. A first shot from the dark wakes the creature and starts the fight.
  - **Opportunity attacks**, both ways: step out of an awake foe's reach and it strikes first
    (with its Reaction, once a round); a creature walking out of a hero's reach takes the hero's.
  - **Disengage** (X, right stick): your action, so stepping away provokes nothing this turn.
  - **Second Wind** (C, left trigger): a Fighter's bonus action, 1d10 + level HP, twice a delve;
    a short rest gives one use back. Shown on the Fighter's party row.
  - **Bonus actions**: a potion is one now (SRD 5.2.1), so you can drink and still strike. The
    turn ends by itself only once no bonus action is worth taking.
  - Creatures shoot: Goblin Warriors and Skeletons (shortbows), Bandits (light crossbows),
    Kobold Warriors (thrown daggers) and Ogres (javelins) use their stat block's ranged attack
    when a hero is in sight and none is within 5 feet (`balance.json` `combat.monsters_shoot`).
  - Feedback: arrows and fire bolts fly from shooter to target, a column of light falls for
    Sacred Flame, "opportunity!", "disengage" and "Second Wind" float up; the dice roller shows
    the shot's die (the one not kept on Disadvantage small) and a creature's save; sounds by file
    name with fallbacks (`launch_<weapon or spell>`, `<id>_hit` / `_miss`, `opportunity_attack`, ...).
  - First-run hints for shooting or casting, Second Wind and Disengage; the help line names F, C and X.
- The playtest bot plays the choices: casters cast from range, the Rogue shoots, Fighters catch
  a Second Wind below half HP, nobody steps away from a foe; the table counts shots, cantrips,
  Second Winds, Disengages and opportunity attacks.

### Changed
- Game master providers time out, retry once when the server is busy or failing (429, 5xx, 529,
  dropped connections; honouring `retry-after`), and otherwise let the offline storyteller tell
  that turn, with the reason in the log; replays of such games now match.
- Claude: the history is cached as well as the system prompt, the reply is read from the last text
  block, a reply that broke the schema is caught, an unknown effort falls back to low, and
  server-side fallbacks are sent only to models that offer them (not Haiku 5.5).
- Save format 7: 6 adds the world memory and threat clock (older saves start with an empty memory),
  7 the heroes' turn flags and Second Wind and the creatures' Reaction and ranged attack (older
  saves migrate through both). Network protocol `emberdeep/5` (the new intents, fields and events).
- Encounters scale with the party (roadmap G3): a new room's creatures are bought with the SRD 5.2.1
  encounter budget (Gameplay Toolbox, Combat Encounter Difficulty): each hero's XP Budget per
  Character at the room's difficulty (Low, Moderate from depth 5, High from depth 9), summed over the
  heroes in the game when the door opens, of which a room spends a share by depth (below);
  creatures cost the XP for their CR, as many of one kind as the budget buys, at most 2 per
  hero and 6 in all. Some monster rooms are breathers with a smaller budget. `balance.json`:
  `cr_budget_base`/`cr_budget_per_depth` are now `max_cr_base`/`max_cr_per_depth` (the CR cap),
  `group_cr_factor` is gone, new `xp_by_cr`, `xp_budget_per_character`, `difficulty_by_depth`,
  `breather_chance`, `breather_share`, `max_per_character`; `max_group` 6 (was 4). What a seed spawns
  changes, so 0.4.0 saves load with a data warning and their replays report the mismatch.
- `scripts/playtest.sh` reports foes and foe XP per fight.
- Balance, re-tuned with combat choices and party-sized encounters together (`balance.json`
  `encounters`: shares 1/2, 3/4, 1.33, 1.33 by depth band, was 1/4, 2/3, 2/3, 2/3; breathers 30% at
  two thirds of the budget, was 20% at half). Bot playtest, seeds 1-25: 85 / 91 / 92% of 2 / 3 /
  4-hero parties survive 8 rooms (0.4.0: 80 / 97 / 99%; both merged before the re-tune: 94 / 95 / 99%), median
  fight 3 rounds (was 2), 67% of fights 2-6 rounds, one-round fights 25% (was 31%), early wipes 9
  in 300 games; holdout seeds 101-125: 82 / 96 / 95%. See docs/DESIGN_NOTES.md (Encounters and
  combat choices together).

### Fixed
- Long sessions no longer grow memory without end: the narration log keeps its last 600
  paragraphs, and a friend's copy of the game log keeps the host's cap (`balance.max_log`). Found
  by the hour-long soak (+1.3 MB a checkpoint before).
- CREDITS.md and LEGAL.md called Godot's built-in font MIT; it is Open Sans, under the OFL.

## [0.4.0] - 2026-12-25 - Worlds, menus, short rests and game feel

### Added
- A title screen: the name, a line of tone, and Continue (with a quick save), Play here, Host for
  friends, Join a friend, Settings and Quit. Play, Host and Join share one "Your hero" card.
- A Settings screen: who tells the story, with what leaves your computer for each game master;
  Claude model and effort; local model URL and name; where your API key comes from (a saved key is
  never shown, and can be forgotten); master, music, effects and ambience volumes; text and HUD
  size; reduce motion; first-run hints; held-move repeat; the key bindings; the network port.
  Changes apply at once.
- An in-game menu on Esc (controller: Back): Resume, Settings, Leave game. A host is asked before
  closing the table for everyone; a local game is asked before losing what wasn't quick-saved.
- First-run hints for moving, attacking by walking into a foe, ending a turn, drinking a potion,
  talking to the game master and switching heroes: each shows when it is useful, once per profile.
- A current-turn banner over the map ("Round 2 · Your turn, Ann: 4 moves, attack ready").
- `--ui-shots=DIR` (debug builds) saves a picture of every screen.
- IM FELL English (SIL Open Font License) for titles, headings and the game master's narration.
- Light and remembered tiles: what the heroes see now is lit, with a flickering warm torch on each
  hero and a soft falloff; explored places out of sight are drawn dim and cold; the unexplored dark
  is black. Creatures that are awake and out of sight are no longer drawn.
- A dice roller: a d20 in the map's bottom-left corner (above a first-run hint when one shows)
  tumbles and lands on every roll (attacks, death saves, checks, heals), gold on a natural 20,
  cracked red on a 1, with the die not kept on advantage.
- The GM's narration is typed out; any key shows it at once.
- Feedback for every hit, miss, crit, heal, door and turn: knock-backs and sidesteps, impact and
  burst rings, a green heal flash, the room's name over a door you open, a pulse on your turn.
  New sound hooks `dice_roll` and `attack_fumble` (with placeholders).
- Reduce motion (Settings > Display and hints, `[ui] reduce_motion`, off by default, applied
  live): no shake, nudges or flicker, dice land at once, narration appears whole.
- Bench budgets for the light (`light_update_ms`, `light_quiet_frame_ms`).
- Worlds: the host picks a setting per delve in the menu (World: Random, Classic dungeon, The
  Hollow Hill, Hearthmere, The Saltmill Under Copperfell, Spindlefell; `--world=ID` on the
  command line). Random picks from the seed. Rooms, creatures, flavor items and the healing
  potion take the world's names; the map, numbers and dice stay exactly the same.
- The offline storyteller tells each world in its own words: a room line per room kind picked
  by the room's own RNG, the world's lines after checks, fights and player words, and creatures
  by name, count and whether they sleep.
- The GM's prompt adds a "This world" section (blurb, where the dungeon sits, tone, potion
  name, people). STATE says which creatures are asleep, what each wants
  (`data/rules/instincts.json` or the world's), the room's name in this world, and a rolling
  `story_so_far` built from the turns that dropped out of the history.
- Secrets: STATE offers three of the world's secrets; the new GM action `reveal_secret` marks
  one known ("A secret of The Hollow Hill comes to light (1 of 6 known)"), saved and replayed.
- Per-world music and ambience by file name (`music/<world>/...`, `ambience/<world>/<kind>`),
  falling back to the current files.
- Short rests (SRD 5.2.1): Z (LB) out of a fight, with no creature near and no ally dying; every
  hurt hero spends Hit Point Dice (die + Constitution modifier, at least 1 each). A level-1 hero
  has one; they come back with a new delve. The GM is told (`short_rest` event); the offline
  storyteller has a rest line in every world (`offline.short_rest`).
- `scripts/playtest.sh`: bots play seeded games for parties of 2-4 and every class mix and print
  a balance table (rooms reached, rounds per fight, damage, potions, rests, wipes by depth, causes
  of death). `docs/TESTING.md`.

### Changed
- The HUD: party rows with HP bars, Hit Point Dice left and potions by the world's name; the
  hosting line stays in view and the party block scrolls instead of pushing the log off the
  screen; a fallen hero is dimmed; nothing overlaps at any window size or UI scale (tested).
- Every screen is usable with a keyboard or controller alone, with a visible focus ring; Esc / B goes back.
- The space around the map is dark instead of grey.
- The GM prompt follows the design notes: folk-tale tone (cozy, old, mystic, fun, grim at
  times), checks only when both outcomes are interesting, failure moves the story, one sight +
  one other sense + one hook per room, heroes' names, creatures with wants, a breath after fights.
- World data (`game/data/settings/`): the brute creatures' flavor moved from the removed `orc` key to `ogre`
  (Spindlefell: `bugbear_warrior`); creature names lost their leading "the".
- Every world now names all 23 creatures (a Stirge is a thimble-midge in the Hollow Hill and a
  lamp-gnat in Spindlefell), each with a look, a want and a voice; Spindlefell's wishlist drops
  the Giant Centipede, which is in the game now.
- Balance, tuned with the playtest bots (`balance.json` notes say why): two starting potions,
  monsters in 40% of rooms (was 45%), CR budget 1/8 + 3/32 per depth (was 1/4 + 1/8, so CR 1/2
  creatures arrive at depth 4, not 2), groups at most 1.5 budgets of CR (was 2). Parties of 2 / 3
  / 4 now survive 8 rooms in 80 / 97 / 99% of bot games (was 64 / 80 / 97%); see
  `docs/DESIGN_NOTES.md` (Balance playtests).
- Save format 5: format 4 adds the world and the known secrets (older saves load as the classic
  dungeon), format 5 adds each hero's `hit_die` and `hit_dice` (older saves migrate with a full
  pool); a format-3 save goes through both. Protocol `emberdeep/4` (the rest intent and Hit Point
  Dice on heroes; snapshots also carry the world). Replays recorded before this run but no longer
  verify (heroes have new fields).

## [0.3.0] - 2026-12-25 - Heroes, creatures and a world to grow into

### Added
- Character creation: the four SRD 5.2.1 classes (Fighter, Rogue, Cleric, Wizard), four species
  and four backgrounds, built from the standard array; chosen in the menu, sent by friends when
  they join, kept across a restart. Sneak Attack, Expertise, Halfling Luck, Alert, Savage Attacker.
- Multiplayer scenarios (`scripts/net-scenarios.sh`): a party of 6, a friend crashing on their turn
  and rejoining, joining mid-fight, a cheating client; every host recording must replay exactly.
  `scripts/net-soak.sh` runs them under lag and packet loss. `docs/TESTING.md`.
- Design notes (`docs/DESIGN_NOTES.md`): tone, game-master principles from open guides, ranked
  recommendations, and four original settings drawn from public-domain folklore
  (`game/data/settings/`, not yet used in play).
- A roadmap toward "a good indie game" with checkable steps (`docs/ROADMAP.md`).
- 18 more SRD 5.2.1 creatures (23 in all, CR 1/8 to 2): Kobold Warrior, Stirge, Cultist, Bandit,
  Giant Centipede, Giant Bat, Grimlock, Hobgoblin Warrior, Shadow, Gray Ooze, Darkmantle, Ghoul,
  Giant Spider, Animated Armor, Bugbear Warrior, Ghast, Gelatinous Cube, Ogre, each with its SRD
  page and a placeholder token.
- `group_cr_factor` (balance.json): a room's monster group stays within twice the depth's CR budget.

### Changed
- Every monster checked against the SRD 5.2.1; the Giant Rat now has its SRD numbers (Dex 16, Bite +5, 1d4+3).
- Protocol `emberdeep/3` and save format 3 (old saves migrate). Replays recorded before 0.3.0
  run but no longer verify, because the default hero is now built from the SRD rules.
- The host drops a friend who stops answering after 12 s instead of ENet's 30 s.

### Removed
- The placeholder Orc: the SRD 5.2.1 has no Orc stat block.

## [0.2.0] - 2026-12-25 - Play with friends

### Added
- LAN / direct-IP play that holds up for a group: the host's side panel shows the address friends
  should type; joining takes `ip`, `ip:port`, host names and IPv6; a 12 s connect timeout with advice;
  a version handshake that turns away different builds with a readable reason; a party cap
  (`max_party`, default 6); `[net] port` setting.
- Hosting with hot-seat heroes too, so a couch group and LAN friends share one game.
- After a party wipe the host presses R and everyone still connected starts a new delve together.
- Friends go back to the menu, with the reason, when the host quits or the connection drops.
- Usable Potions of Healing (SRD 5.2.1, 2d4+2): Q / RB drinks one, or gives it to a dying ally
  next to you; every hero starts with one (`starting_items`).
- Windows (`.exe`) and macOS (universal `.app`) builds beside Linux: `scripts/export-all.sh`;
  tagging `v*` builds all three in CI and attaches them to a GitHub Release.
- `scripts/net-test.sh`: a headless host plus bot friends play two delves and must agree on the
  whole state; runs in CI. Players' guide: `docs/PLAY_WITH_FRIENDS.md`.

### Fixed
- The CI build job never ran on tags (the workflow only listened to branch pushes).
- A client that rejoined after an earlier game could drop the new host's log lines.
- `/hash` crashed on clients.

## [0.1.0] - M0 skeleton

First playable skeleton: door-driven dungeon, SRD combat, AI game master, hot-seat and LAN, saves,
replays, art and sound pipeline.
