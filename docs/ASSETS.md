# Assets: how art and sound get into the game

Drop a file with the right name in the right folder and the game uses it. No code, no
settings, no Godot editor needed. A file that's missing is drawn as today's colored shape (art)
or is silent (sound), so you can add things one file at a time.
[CONTENT_PLAN.md](CONTENT_PLAN.md) covers *making* the content; this page is the exact contract.

## Folders and names

```
game/art/
  tiles/floor.png  floor_2.png  floor_3.png     variants, picked per tile
  tiles/wall.png   wall_2.png                   plain walls (used if there is no autotile sheet)
  tiles/wall_autotile.png                       4x4 sheet of wall pieces (below); wins over wall.png
  tiles/door_closed.png  door_open.png  rubble.png
  tiles/door_locked.png  door_trapped.png  door_secret.png  stairs_down.png
                                                a locked door, a door with a trap the party found, a
                                                secret door found in the wall, the stairs down; without
                                                art each is drawn as a shape with its mark (a keyhole,
                                                a red cross, a dotted outline, steps)
  regions/<region id>/tiles/...                 same names; overrides tiles/ in that region's rooms
                                                (0.12.0: a region is a biome; below, "Biome looks")
  dressing/<id>.png  <id>_2.png ...             0.12.0: a biome's floor dressing (roots, vines, rails,
                                                bones, puddles, mushrooms, ice, kelp, webs, coal, gold,
                                                salt), drawn on some floor tiles under the tokens
  tokens/layers/<part>/<id>.png                 the hero's paper doll (0.9.0): every hero with looks is drawn
                                                from these layers, back to front, each 32x32 and tinted
                                                (below, "Hero layers")
  tokens/hero.png                               a hero without looks (none in play since 0.9.0): greyscale,
                                                tinted with each player's color
  tokens/hero_<class>.png                       e.g. hero_fighter.png; drawn as is, no tint (a hero without looks)
  monsters/<monster key>.png                    key from data/srd/monsters.json (giant_rat, goblin …)
  tiles/wall_face.png  wall_face_2.png ...      0.13.0, the 2.5D view: a wall's front, 32 wide x 48 tall (below,
                                                "The 2.5D art"); also door_closed_face, door_open_face,
                                                door_locked_face, door_trapped_face, door_secret_face,
                                                stairs_down_face, rubble_face
  standing/<the token's name>.png               0.13.0: a standing token, 32x48, feet at the bottom centre
                                                (standing/monsters/goblin.png, standing/tokens/layers/...);
                                                your own tall monsters/<key>.png wins over it
  <any name>_n.png                              0.13.0: that picture's normal map (optional)
  items/item.png  items/<item name>.png         name lower-case, spaces as _ ("old_coin.png")
  ui/die_d20.png  ui/die_heal.png               optional: the dice roller's die (any square size, e.g.
                                                64x64; the number is drawn on top); else a drawn d20
game/audio/
  sfx/<sound>.wav|ogg                           names: CONTENT_PLAN.md "Integration contract: audio";
                                                every name: AudioDirector.sound_names() (below)
  sfx/ui_hover  ui_click  ui_confirm  ui_back   menu sounds (below); ui_toggle and ui_slide are
  sfx/ui_open  ui_close  ui_error  ui_ping      optional (they fall back to ui_click and ui_hover)
  sfx/your_turn                                 your own hero's turn (others' turns: turn_start)
  sfx/condition_on[_<condition>]  condition_off  0.8.0: conditions on and off (condition_on_prone ...)
  sfx/cast[_<school>|_<spell>]                  a spell cast: its own, its school's (cast_evocation), any
  sfx/launch_<spell>  <spell>_hit  <spell>_fail  a spell leaving the caster, landing, a failed save
  sfx/concentration_broken  trait[_<trait>]     a spell slips; a creature's trick
  sfx/inspired  inspiration_used  inspiration_armed   Heroic Inspiration gained, spent, readied
                                                these names come from data/rules/storyteller.json
                                                (its `sound` per event type; docs/DATA.md)
  STANDINS.json                                 the sound manifest: where each file came from (below)
  music/explore.ogg  combat.ogg  defeat.ogg
  ambience/<room kind>.ogg                      spaces as _ ("well_room.ogg")
  music/<setting>/explore.ogg  ambience/<setting>/<room kind>.ogg   a world's own, found first
                                                (setting ids: game/data/settings/; e.g. hollow_hill)
  ambience/<biome>.ogg                          0.12.0: a biome's ambience bed, under the room's ("mines.ogg")
  ambience/<setting>/<biome>.ogg                a world's own bed for a biome, found first
  music/<setting>/<biome>/explore.ogg           0.12.0: a biome's own music (also combat, defeat),
  music/<biome>/explore.ogg                     found before the world's and the plain tracks (below)
```

- **Size:** tiles and tokens are **32×32 px** PNGs (0.13.0's faces and standing tokens are 32x48:
  "The 2.5D art" below). Bigger images use their top-left 32×32
  (or, for the autotile sheet, a grid of 32×32 pieces). Smaller ones are refused with a warning.
- **Variants:** `name.png`, `name_2.png`, `name_3.png` … up to `_9`, numbered **without gaps**
  (a missing `_2` hides `_3`). Tiles pick a variant from their position and the map's seed, so a
  tile always looks the same. Monsters pick one per creature. Sounds pick at random each time.
- **Most specific wins:** region art over default art; `hero_<class>` over `hero`;
  `monster_hit_<key>` over `monster_hit`; `items/<name>` over `items/item`.

Music and ambience can be `.ogg` or `.wav` (`.wav` is looked up first). They loop, except
`defeat`, which plays once.

### Biome sound (0.12.0)

Each dungeon level is a biome (`Biomes.of(world, level, seed)`; the ids are in
`data/rules/biomes.json` and each world's `biomes`), and each biome names its `music` and its
`ambience` (by default its own id). The game looks for the most specific file first:

| What | Looked for, in order |
|---|---|
| music (explore, combat, defeat) | `music/<world>/<biome>/<track>`, `music/<world>/<track>`, `music/<biome>/<track>`, `music/<track>` |
| the biome's ambience bed | `ambience/<world>/<biome>`, `ambience/<biome>` |

The classic dungeon has no world, so its chain is `music/<biome>/<track>`, then `music/<track>`.
A shared biome inside a world (the overgrown level or the mines at a world's level 4) finds the
world's own music before the shared biome's. The bed plays for the whole level on the Ambience
bus, 3 dB under the room's ambience (`ambience/<room kind>`, as before), and a room whose ambience
is the bed's own file (a crypt room in the crypt) stays quiet. On the stairs (`biome_changed`, or
`descend`) and when a game starts or loads mid-level, the bed and the music **crossfade over 2 s**
(`AudioDirector.BIOME_CROSSFADE`); a biome with no music of its own keeps the track playing.

**Drop-in paths for the owner.** Save your bed as `game/audio/ambience/<biome>.ogg` (delete the
generated `<biome>.wav`: `.wav` is looked up first), or as `game/audio/ambience/<world>/<biome>.ogg`
for one world only; your music as `game/audio/music/<world>/<biome>/explore.ogg` (or
`music/<biome>/explore.ogg` for every world). Then run `scripts/make-placeholders.py` (it records
yours as `owner`). Make a bed a seamless loop of a few seconds to a minute, quieter than the
room ambiences (about -27 dB RMS; they are about -26), with sparse events over a soft bed.

**The stand-ins** (`scripts/biome_sounds.py`, called by `make-placeholders.py`; generated, status
`generated` in the manifest, 8 s seamless loops, 11 025 Hz mono, about 170 KB each):

| Biome | Bed |
|---|---|
| `cellars` | a low room rumble, old wood creaking, rats squeaking and scurrying, a drip |
| `overgrown` | wind in leaves, gusting; small birds; a drip |
| `mines` | dripping water with echoes, distant picks on stone, trickling grit, a deep rumble |
| `crypt` | the crypt room's own low hum and drips (`ambience/crypt.wav`, shared with the room kind) |
| `fungal_deep` | a wet low drone, bubbling, soft puffs of spores |
| `root_hollows` (Hollow Hill) | soil trickling, roots creaking, one far fair-folk chime |
| `barrows` (Hollow Hill) | a moaning wind over the barrow mouths, a far stone knock |
| `under_court` (Hollow Hill) | a warm low chord, far bells of the Fair Court |
| `howes` (Hearthmere) | cold wind over the mounds, a crow far off |
| `sea_caves` (Hearthmere) | two slow waves washing the cave mouth, drips |
| `drowned_hall` (Hearthmere) | everything muffled under water, bubbles, a huge slow groan |
| `ice_graves` (Saltmill) | a thin high wind, ice settling with sharp ticks |
| `black_river` (Saltmill) | dark water running, gurgling |
| `mill_deeps` (Saltmill) | the great stone grinding, the wheel's four beats a loop, creaks |
| `old_workings` (Spindlefell) | dust and grit trickling, drips, one far pick |
| `warrens` (Spindlefell) | scurrying and chittering in the walls, drips |
| `sump` (Spindlefell) | muffled still water, bubbles, drips |

No biome has stand-in music: each plays its world's (or the plain) tracks through the chain until
the owner adds some.


### Hero layers (0.9.0, the paper doll)

A hero's token is composed from layers found by file name (`HeroLooks`, `scripts/view/hero_looks.gd`),
once per look, cached as one texture, and drawn on the map, the turn bar, the party rows, the sheet
and the creator. Back to front:

| Layer | File | Tinted with |
|---|---|---|
| cloak | `tokens/layers/cloak/cloak.png` | the cloak's colour (the player's own by default) |
| body | `tokens/layers/body/<species>.png` (dwarf, elf, gnome, goliath, halfling, human, orc, dragonborn, tiefling) | the skin tone |
| outfit | `tokens/layers/outfit/<class>.png` (fighter, rogue, cleric, wizard) | nothing: drawn as is |
| mark | `tokens/layers/mark/<mark>.png` (freckles, scar, woad, tattoo) | the mark's colour |
| beard | `tokens/layers/beard/<beard>.png` (stubble, short, long_braid) | the hair colour |
| hair | `tokens/layers/hair/<style>.png` (cropped, long, braid, bun, topknot) | the hair colour |
| horns (0.10.0) | `tokens/layers/horns/<species>.png` (dragonborn, tiefling; other folk draw none) | the skin tone (a Tiefling's horns are coloured, so they keep theirs) |

Ids are `data/rules/looks.json`'s (none and shaved have no layer). Draw each layer at 32x32 on the
same frame (the head about (16, 10), the feet on the bottom row). **Grey pixels are multiplied by
the tint; pixels with colour (eyes, tusks, a buckle, the outfits) keep their colour**, so paint
skin, hair and cloth in greys and details in colour. 0.10.0: **a grey pixel at alpha 254 is a highlight**, tinted and then
mixed 35 % toward white (so black hair keeps its shape on deep skin); keep the face (eyes about
(13-18, 9-10)) clear in the hair layers; marks are drawn darker or brighter when their colour sits
too close to the skin (`HeroLooks.mark_tint()`). The doll stands on its tile's bottom edge,
scaled by the species' `species_scale` and the height's `scale` (a 40x40 canvas: a tall hero
reaches over the tile above); the player's coloured ring is drawn at its feet. A missing layer is
drawn as a plain stand-in shape in the same colours; `scripts/make-placeholders.py` writes the
shipped stand-ins (original pixel art, to be replaced).

## Biome looks (0.12.0)

Each dungeon level is a biome (`Biomes.of(world, level, seed)`; the ids are the 0.12.0 contract's:
`cellars`, `overgrown`, `mines`, `crypt`, `fungal_deep` and each world's own three). How one looks:

**At a glance, for the owner** (every path under `game/`; a file you add wins over the stand-in,
by file name; run `scripts/make-placeholders.py` afterwards so the manifest records it as yours):

| What | Where | Ids |
|---|---|---|
| Biome tiles | `art/regions/<biome>/tiles/<name>.png` (the names of `art/tiles/`: `floor`, `floor_2`, `floor_3`, `wall`, `wall_2`, `wall_autotile`, `door_closed`, `door_open`, `door_locked`, `door_trapped`, `door_secret`, `rubble`, `stairs_down`) | `cellars`, `overgrown`, `mines`, `crypt`, `fungal_deep`; `root_hollows`, `barrows`, `under_court` (the Hollow Hill); `howes`, `sea_caves`, `drowned_hall` (Hearthmere); `ice_graves`, `black_river`, `mill_deeps` (the Saltmill); `old_workings`, `warrens`, `sump` (Spindlefell) |
| Floor dressing | `art/dressing/<id>.png`, variants `<id>_2.png`, `<id>_3.png` (32x32) | `roots`, `vines`, `rails`, `coal`, `bones`, `puddles`, `mushrooms`, `ice`, `kelp`, `webs`, `salt`, `gold` |
| Ambience bed | `audio/ambience/<biome>.ogg` (or `audio/ambience/<world>/<biome>.ogg` for one world; delete the generated `.wav`) | the biome ids above |
| Music | `audio/music/<world>/<biome>/explore.ogg` (one world), `audio/music/<biome>/explore.ogg` (the classic dungeon, and any world without its own); looked up after the world's biome: `music/<world>/explore.ogg`, then `music/explore.ogg` | the biome ids; worlds `hollow_hill`, `merehall`, `saltmill`, `spindlefell` |
| Palette, dressing list, music and ambience names | `data/rules/biomes.json` (the shared five), `data/settings/<world>.json` `biomes.<id>.rules` (a world's own) | |

- **Tiles:** `art/regions/<biome>/tiles/` with the same names as `tiles/`, file by file (a missing
  one falls back to `tiles/`). The stand-ins there are the grey `tiles/` set recoloured by
  `scripts/recolour-biome.py`: a **gradient map** (Dead Cells' method) that looks up each pixel's
  lightness on a gradient through the biome's colours (shadow, floor, wall, the accent on lit
  edges); pixels with a colour of their own (a door's wood, its handle, a trap's red cross) keep
  it. Paint a biome's tiles and drop them in its folder; or paint `tiles/` in greys and run
  `scripts/recolour-biome.py --force` to recolour it for every biome (only files still generated
  are rewritten, never yours). `--check` prints the floors' mean CIEDE2000 between the biomes of
  each world (15 or more) and their luminance (0.04 or less).
- **Palette:** the biome's `palette` in `data/rules/biomes.json` (the shared five) or in its world file's
  `biomes.<id>.rules` (`data/settings/*.json`, the world's own), one source for the game and the
  recolour script: `floor`, `wall`, `accent`, `torch` (the heroes'
  torchlight there), `remembered` (the cold overlay on explored tiles out of sight, near-black).
  Keep floors dark: tokens, numbers and markers must stand 3:1 over them (tests/test_biome_look.gd).
- **Dressing:** `art/dressing/<id>.png` (32x32, variants `_2`, `_3`), drawn on about one floor
  tile in ten, picked from the seed and the square (rails as a track along a room's middle row),
  on a layer above the tiles and under the tokens. Paint grey pixels to take the biome's accent
  (a vine is green in the overgrown level, rose in the Under-Court); coloured pixels keep theirs
  (roots, rails, bones, coal, gold). Keep it faint: under 3:1 over its floor, so it never reads as
  an item. `scripts/make-placeholders.py` writes the stand-ins.
- The map gives a creature or a floor item whose picture is too dark over a biome's lit floor a
  thin rim (the foes' colour, or candle light for items), and lightens a hero's ring there.

## The 2.5D art (0.13.0)

The 2.5D view (Settings > Display > View, DESIGN_NOTES 9.8) is a 3D scene seen from above at
an angle: floors and wall tops lie flat, wall and door faces stand up, and every figure stands on
its square as a flat picture facing the camera. **Floors and wall tops keep today's square
`tiles/*.png` (32x32, seen from above)**; only the standing things are new. Everything here is by
file name as ever, a file you add wins over the stand-in, biome folders override all of it, and
every name has a fallback, so the 2.5D view never shows a hole.

**At a glance, for the owner** (paths under `game/art/`; sizes in pixels, width x height):

| What | File | Size, anchor | When it's missing |
|---|---|---|---|
| a wall's front | `tiles/wall_face.png`, variants `wall_face_2.png` ... (picked per square, like floors) | 32x48; the top row meets the wall's top, the bottom row the floor | drawn in the wall's colour (the wall top's mean colour, else the top-down view's), 25 % darker, a lit lip on top and a shadow at the foot |
| a door's front | `tiles/door_closed_face.png`, `door_open_face.png` (the doorway see-through: leave it transparent), `door_locked_face.png`, `door_trapped_face.png`, `door_secret_face.png` | 32x48 | the square door tile stretched to 32x48 (each row 1.5 times); with no tile either, drawn in the wall's colour with the door's panel and mark (keyhole, red cross, dotted outline) |
| the stairs down | `tiles/stairs_down_face.png` | 32x48 | the stairs tile stretched |
| rubble in a doorway | `tiles/rubble_face.png` (clear above the heap) | 32x48 | the rubble tile stretched |
| a standing creature | `monsters/<key>.png` drawn 32x48 (both views use it), or `standing/monsters/<key>.png` (the 2.5D view only) | 32x48, **feet on the bottom row's centre** | the square token stands on its square as a card (just shorter) |
| a hero without looks | `tokens/hero_<class>.png` or `tokens/hero.png` at 32x48, or `standing/tokens/...` | 32x48, feet at the bottom centre | the square one as a card |
| the paper doll's layers | `tokens/layers/<part>/<id>.png` at 32x48, or `standing/tokens/layers/<part>/<id>.png` | 32x48 on one frame, the feet on the bottom row, the head where the square layer has it (rows 0-15 the same) | that square layer at the frame's bottom (a card) |
| a normal map for the torches | `<the picture's name>_n.png` beside it (`tiles/wall_face_n.png`, `standing/monsters/goblin_n.png`) | the picture's size; red right, green up, blue toward the camera (OpenGL style) | lit flat |
| a biome's own | `regions/<biome>/<any name above>` (`regions/mines/tiles/wall_face.png`, `regions/crypt/standing/monsters/ghoul.png`) | | the shared file, then its fallback; a biome's picture without its own `_n.png` uses the shared one's |

- **Why 32x48:** at the view's angle a standing face shows 48 whole screen pixels per 32 of width
  at zoom 1 (the board stands walls `1.5 / cos(pitch)` squares tall and scales sprites to match),
  so draw faces and figures straight on, in pixels, as you see them: no foreshortening by hand.
- **Draw a figure standing**, its feet on the bottom row in the middle (the board puts that point
  on the square's centre), its head near the top. A square 32x32 token works too: it stands as a
  card. Creatures that are low or seen from above (rats, wolves, spiders, oozes, swarms) look right
  as cards; people and the walking dead are better tall.
- **Which picture a token uses, in order:** your token under its own name if it is tall (at least
  1.25 times as tall as wide: `AssetLibrary.CARD_RATIO`); else `standing/<name>`; else the square
  token as a card. So a tall `monsters/goblin.png` shows standing in the 2.5D view (the top-down
  view still squeezes it into its square), while `standing/monsters/goblin.png` changes only the
  2.5D view.
- **A stale stand-in:** if you redraw a square token whose creature has a generated standing
  stand-in (`standing/monsters/<key>.png`, a figure or a flyer), the 2.5D view keeps showing the
  old stand-in until you draw the tall one or delete that file. `make-placeholders.py --list`
  names such files as `stale`.
- **The stand-ins** (`scripts/make-placeholders.py`, original pixel art; `generated` in the
  gallery): the faces (a stone wall in 8 px courses, oak doors in a stone frame, the stairs as an
  archway with steps falling away, a heap of stones) in `tiles/` and recoloured into every biome's
  folder by the same gradient map as the tiles (`scripts/recolour-biome.py`, its `FACES`); the
  wall faces' normal maps (from their lightness); standing tokens in `standing/`: figures (people,
  the walking dead, armour: the square token's rows 0-15 kept, rows 16-31 each drawn twice, boots
  added), flyers (bats, stirges, darkmantles, specters, mephits: the square token hovering over a
  shadow) and every paper-doll layer through the same rows so they still line up. Beasts,
  crawlers, oozes, swarms, crabs and the fungus have none: their square tokens stand as cards.
- **Model instead of drawing:** `game/tools/render_sprites/` renders a `.glb` / `.gltf` model at
  the game's angle into these PNGs (Hades' and Dead Cells' way):
  `game/tools/render_sprites/render.sh --model=goblin.glb --out=game/art/monsters/goblin.png --outline [--normals] [--facings=4]`.
  Its [README](../game/tools/render_sprites/README.md) has units, the feet, layers and every option.
- **See it:** F10 > Gallery > **2.5D** in a debug build: every face of every biome, the fallbacks,
  the standing dolls beside their top-down ones, every standing creature or card, the normal maps,
  each with its file and status (`dev-gallery-2.5d.png` in `--dev-shots`).

**For code** (`AssetLibrary`, `scripts/view/asset_library.gd`; the board's `art`):
`face_textures(kind, biome)` (the variants or `[fallback]`; `[]` for the floor), `face(kind, biome,
p, seed)`, `wall_face(biome, p, seed)`, `door_face(kind, biome)`, `stair_face(biome)`,
`face_fallback(kind, biome)`, `wall_colour(biome)`; `standing_textures(stem, biome)`,
`standing_token(kind, key, biome, id)` (`"monster"`, `"hero_class"`, `"hero"`, `"item"`),
`standing_hero(hero)` / `standing_hero_image(hero)` (the paper doll standing: HeroLooks' layers,
tints and scale), `standing_hero_texture(cls, biome)` (`[texture, tint?]`), `standing_source(stem)`
(`tall`, `standing`, `card` or ""); `normal_map(texture)`; `is_standing(texture)`,
`feet_offset(texture)` (a `Sprite3D`'s offset: the feet on its origin), `stem_of(texture)`,
`fallback_of(texture)` (`""`, `"tile"`, `"colour"`); `region_stems(stem, biome)`; `names_25d()`,
`layer_stems()`; `FACE_SIZE`, `STAND_SIZE`, `FACE_NAMES`, `FALLBACK_COLORS` (MapView's), `FACE_FRONT_DARKEN`,
`FACE_SIDE_DARKEN`, `SIDE_MODULATE` (multiply a front face by it for a side face). All cached until
`clear()` (F8). Tests: `tests/test_assets_25d.gd`.

## Light and fog

Not a file: the map is shaded from what the heroes see right now (`Lighting`, a pure function
tested headless, and `LightOverlay`). Tiles in a hero's sight (the room they stand in, or within
`sight_tiles` with line of sight, the same reach the rules use to wake creatures) are lit, with a
warm `PointLight2D` torch on each hero and a soft falloff toward the edge of sight; explored tiles
out of sight are drawn dim and cold (remembered); unexplored tiles are dark. The torches warm the
tiles only: tokens keep their own colors (a player's hero color must stay readable), though the
shading still dims them. Draw tiles at full brightness: the shading is applied on top. Sound hooks for the feedback are `dice_roll` (bone dice
tumbling, for the heroes' rolls) and `attack_fumble` (a hero's natural 1; falls back to
`attack_miss`); the whole list is in [EVENTS.md](EVENTS.md).

## Placeholders

`scripts/make-placeholders.py` writes a full set of stand-in art and sound so there is something
to see and hear while developing. It never overwrites a file, skips a sound that already has a
file in any format (a `step.ogg` keeps `step.wav` from being written), never tops up a stand-in's
or your set of variants with generated ones, and refreshes the sound manifest (below). `--list`
says for every file whether it is **generated** (still a placeholder), a **stand-in** (an
open-licence file, with its pack and licence) or **the owner's**.
0.8.0 adds `spell_sfx()`: conditions on and off (six with their own), a cast and one per school
of magic, concentration broken, a creature's trick, Heroic Inspiration gained, spent and readied,
and the curated damage spells' `launch_<spell>` with `<spell>_hit` (attacks) or `<spell>_fail`
(saves). They are generated, not fetched: open-licence packs can't be downloaded from the
machine that made them; `fetch-standins.py` can replace any of them later.

### Replacing a sound (for the owner)

1. Save your file as `game/audio/sfx/<name>.ogg` (or `.wav`); variants as `<name>_2.ogg`,
   `<name>_3.ogg` … The names are in the table of [EVENTS.md](EVENTS.md) and in
   `AudioDirector.sound_names()`; the dev gallery (F10 > Gallery, debug builds) lists each with
   Play and its status.
2. If yours is `.ogg` and a `.wav` of the same name is there, delete the `.wav` (it is looked up
   first), and any leftover variants you don't want (`step_3.wav`).
3. Run `scripts/make-placeholders.py`: it records your files in the manifest as `owner`, `own`
   licence. (Skipping this only makes `scripts/run-tests.sh` remind you; the game plays your file
   either way, and a file whose bytes changed already counts as yours.)

No script ever overwrites or deletes a file the manifest calls the owner's.

## The sound manifest

`game/audio/STANDINS.json` says where every file under `game/audio/` came from. The game reads it
through `SoundManifest` (`scripts/view/sound_manifest.gd`, read-only, debug builds: the dev
gallery); `make-placeholders.py` and `fetch-standins.py` write it (`scripts/audio_levels.py`).
One entry per line, so a diff shows which files changed:

```json
{
 "_note": "…",
 "schema": 1,
 "sources": {
  "generated": {"title": "scripts/make-placeholders.py", "author": "Emberdeep (generated stand-ins, to be replaced)", "license": "own", "url": ""},
  "kenney_rpg_audio": {"title": "RPG Audio", "author": "Kenney (kenney.nl)", "license": "CC0", "license_url": "https://creativecommons.org/publicdomain/zero/1.0/",
                       "url": "https://kenney.nl/assets/rpg-audio", "download": "https://kenney.nl/…/kenney_rpg-audio.zip", "license_checked": "2026-…: the page and the pack's License.txt state CC0"},
  "owner": {"title": "the owner's own work", "author": "the owner", "license": "own", "url": ""}
 },
 "files": {
  "sfx/step.wav": {"status": "generated", "source": "generated", "license": "own", "sha256": "…", "peak_db": -12.8, "loudness_db": -26.0},
  "sfx/door_open.ogg": {"status": "standin", "source": "kenney_rpg_audio", "original": "doorOpen_1.ogg", "license": "CC0", "sha256": "…", "peak_db": -4.0, "loudness_db": -18.0, "fetched": "2026-…"},
  "sfx/hero_down.ogg": {"status": "owner", "source": "owner", "license": "own", "sha256": "…"}
 }
}
```

- `files` keys are paths under `game/audio/`. `status`: `generated`, `standin` or `owner`.
  `license`: one of `CC0`, `CC-BY-3.0`, `CC-BY-4.0`, `OFL`, `own` (never NC, SA or GPL:
  [DESIGN_NOTES 8.5](DESIGN_NOTES.md#85-assets-open-licences-stand-ins-the-owner-swaps)). A file
  from a source with per-file authors (Freesound) adds `"author"` and `"url"` to its entry.
- **Status as readers see it** (`SoundManifest.status_of()`, `make-placeholders.py --list`): a
  file with no entry, or whose SHA-256 differs from its `generated`/`standin` entry, is the
  owner's; a sound name with no file is `missing` (silent, or its fallback plays);
  `SoundManifest.sound(name)` gives a name's variants, each with status, source, author and
  licence, and the name's overall status (`mixed` if the variants differ).
- Tests (`tests/test_sound.gd`) keep it true: every audio file listed with an allowed licence,
  no entry for a file that is gone, recorded levels equal to the files', every stand-in with its
  source page, author and original name, and every stand-in source and CC-BY author named in
  `CREDITS.md` and on the Credits screen (`data/credits.json`).

## Stand-in sounds

The owner makes the final audio; until then the most-heard sounds get open-licence stand-ins.

- **Which ones:** `scripts/sound-census.sh` lets the balance bots play seeded games and counts
  which sound each event would play. Seeds 1-5, parties of 2-4 (60 games, 33,833 sounds): step
  52.9 %, turn_start 7.5 %, dice_roll 7.2 %, attack_hit 3.5 %, monster_hit 2.7 %, woke 2.5 %,
  monster_miss 2.4 %, launch_spell 2.3 %, launch_shot 2.3 %, door_open 1.9 % (then monster_die,
  attack_miss, healed). These ten got generated variants (2-3 each, so a sound heard hundreds of
  times an evening doesn't repeat exactly) and are the first in the fetch plan.
- **Fetching:** `scripts/fetch-standins.py` takes them from Kenney's CC0 packs (Interface
  Sounds, Impact Sounds, RPG Audio, Casino Audio), reproducibly: it reads each pack's page and its
  `License.txt` and refuses a pack that doesn't state CC0, downloads into a new empty directory,
  takes only the files its `PLAN` names (checked as Ogg or WAV by their bytes; nothing in a pack
  is run), converts with ffmpeg (mono, silence trimmed, levelled as below, Ogg Vorbis), checks
  the peak of the result, installs `sfx/<name>.ogg` and its variants, deletes the generated
  `.wav` files of that sound, records each file in the manifest, and prints the credit lines to
  add. `--dry-run` shows the plan, `--only=step,ui_click` fetches some, `--self-test` runs the
  whole pipeline on fake packs with no network. It refuses a sound any of whose files is the
  owner's.
- **Status (0.7.0):** the fetch could not run on the machine that built 0.7.0 (kenney.nl,
  its itch.io page and OpenGameArt were not reachable from it), so every sound is still
  generated; run `scripts/fetch-standins.py` on a machine that can reach kenney.nl, listen, then
  add the printed credits to `CREDITS.md` and `data/credits.json` (the tests insist).

## Menu sounds

`UiSounds` (`scripts/view/ui_sounds.gd`, a child of `AudioDirector`, no autoload) wires every
control in the tree as it enters, so screens need no code:

| What | Sound (falls back to) |
|---|---|
| focus (keyboard or pad) or the pointer on a button or slider | `ui_hover` (dropped if closer than 45 ms to the last) |
| press | `ui_click`; a `Primary` button `ui_confirm`; Back/Close/Cancel/Resume/Done `ui_back` |
| check box, toggle | `ui_toggle` (`ui_click`) |
| a slider the player moves (focused or under the pointer, not one set by code) | `ui_slide` (`ui_hover`) |
| a screen (any `UiScreen` but the HUD and the title) shows / hides | `ui_open` / `ui_close` (`ui_back`) |
| a refusal in the log ("has already used their action", "can't reach") | `ui_error` |
| news in the log (a friend joins or leaves, saved, loaded) | `ui_ping` |
| your own hero's turn (hot-seat: every hero; LAN: yours) | `your_turn` (`turn_start`); a friend's turn: `turn_start` |

A control picks its own sound with `set_meta("ui_sound", "ui_confirm")` or none with
`set_meta("ui_sound", "")`; a screen opts out of open/close with `set_meta("ui_panel", false)`.
They play on the **UI** bus (Settings > Sound > Menu sounds, `[audio] ui`, default 0.8).

## Loudness and variation

- Every sound effect is levelled to its group's loudness (the loudest 50 ms window's RMS):
  quiet, frequent sounds (step, dice_roll, search, gm_speak, the misses, turn_start, ui_hover)
  -26 dB; menu sounds -22 dB; most effects -18 dB; big moments (a crit, a hero down or dead, a
  forced or blocked door, a trap) -15 dB; the peak never above -1 dBFS. The targets live in
  `scripts/audio_levels.py`, used by both scripts; the tests check that no file peaks above
  -1 dBFS and that every effect sits between -34 and -10 dB, so an owner's file far out of line
  is caught (aim for the same targets; music and ambience are not levelled).
- Each play gets a little pitch jitter (`AudioDirector.pitch_jitter()`: steps ±9 %, blows ±6 %,
  most ±2 %, the turn cues none) from a view-only RNG, on top of a random variant.

## Button pictures

`game/art/ui/glyphs/<family>/<name>.png`: the pictures of keys and pad buttons in hints, the action
bar's buttons, the banners and the rebinding screen ([INPUT.md](INPUT.md#button-pictures)). Families:
`keyboard`, `xbox`, `playstation`, `switch`, `steamdeck`; names: `key_<godot key name>` (lower case,
`_` for spaces: `key_space`, `key_kp_enter`, `key_f5`), the face buttons by position `a b x y`
(the bottom one is `a`, whatever the pad prints on it), `back start lb rb lt rt`, `dpad`,
`dpad_up` and the other three, `lstick` / `rstick`, `lstick_up` and the others, `lstick_click` /
`rstick_click`. Any size: they are drawn at the text's height, smoothly scaled.

`python3 -I scripts/fetch-glyphs.py` fills the folder from Kenney's **Input Prompts** (CC0) with
only the pictures the game shows (about a hundred small PNGs, well under 1 MB): it downloads the
pack from kenney.nl into a new temporary directory (or takes `--zip` of one you downloaded), checks
each file is a small PNG, writes it under our name and records its source, licence and SHA-256 in
`game/art/ui/glyphs/SOURCES.json`; `--sha256` pins the pack, `--list` only shows the plan. Then
run `.tools/godot --headless --path game --import`. A missing file is no problem: the game draws a
pixel-font stand-in for it (`Glyphs.draw()`), so today's build, which has no files there yet (the
machine that built 0.7.0 could not reach kenney.nl), shows only drawn ones. To use your own
pictures, save them under the same names.

## Status icons

`game/art/ui/status/<icon>.png`: one icon per condition (`data/rules/conditions.json`, its `icon`:
`blinded`, `frightened`, `grappled`, `incapacitated`, `invisible`, `paralyzed`, `poisoned`, `prone`,
`restrained`, `unconscious`), drawn by `StatusIcons` (`scripts/ui/status_icons.gd`) on the turn
bar's chips, and for tokens and party rows; any size, scaled smoothly into a small disc with a
ring in the condition's colour. Today's files are original stand-ins from
`scripts/make-placeholders.py` (24 px: a dark disc, the condition's colour, a pictogram: a drop for
Poisoned, Zz for Unconscious, a zigzag for Paralyzed...); without a file `StatusIcons.draw()` draws
the same pictogram in code, so a condition is never invisible.

`python3 -I scripts/fetch-status-icons.py` puts **game-icons.net** icons (CC BY 3.0) in their place:
it reads game-icons.net's PNG pack (downloaded from the site into a new temporary directory, or
`--zip` of one you downloaded), takes for each condition the first of a few candidate icons the pack
has (`CANDIDATES` in the script: edit it to pick others), checks each is a sane PNG, writes it under
our name, and records author, icon, licence and SHA-256 per file in `game/art/ui/status/SOURCES.json`;
`--list` shows the plan, `--sha256` pins the pack, `--self-test` checks the matching offline. CC BY
3.0 asks for every icon's **author** to be credited: the script prints the lines to add to
`CREDITS.md` and `game/data/credits.json`. The machine that built 0.8.0 T1 could not reach
game-icons.net, so the stand-ins ship until the owner runs it (and picks the style: ROADMAP 0.8.0,
"Needs the owner"). To use your own, save them under the same names.

## Action icons

`game/art/ui/actions/<name>.png` (0.9.0 T2): the action bar's icons, 64 px with a transparent
background: one per play action (`fire`, `use_item`, `class_action`, `disengage`, `help_action`,
`shove`, `search`, `rest`, `inspiration`, `examine`, `sheet`, `switch_hero`, `talk`, `end_turn`,
`spell_menu`, the class features, `descend`, `escape`), one per kind of spell (`spell_fire`,
`spell_cold`, `spell_lightning`... by damage type, and `spell_heal`, `spell_ward`, `spell_control`,
`spell_utility`) and the story page's row icons (`row_roll`, `row_combat`, `row_door`, `row_note`).
They are original drawings made by `python3 -I scripts/make-action-icons.py` (Pillow: layered
shapes drawn at 256 px with a dark outline, scaled down; no third-party art); `--check` only
reports which files are missing or differ. `ActionBar.icon()` loads them; a missing one is drawn
as a plain stand-in disc so a button is never blank. To use your own, save them under the same
names (any square size) and run `.tools/godot --headless --path game --import`.

## Item icons

`game/art/items/` (0.11.0 T5): the icons of the inventory, the shop, the item card, the loot mark
and the dev panel, 32x32 with a transparent background (any square size works; they are scaled).
`ItemIcons.texture(key)` (`scripts/view/item_icons.gd`) takes the first file that exists:

1. `<key>.png`, the item's own icon, by its catalogue key (`potion_of_healing_greater.png`,
   `longsword.png`, `cloak_of_protection.png`, `gp.png`); a world item (`hollow_hill__rowan_twist`)
   also tries its key without the world (`rowan_twist.png`);
2. `_family_<family>.png`, a shape shared by many keys, picked by words in the key
   (`ItemIcons.FAMILIES`: anything with `sword` is a sword, `crossbow` before `bow`, `chain_mail`
   heavy armour, `cloak_of_*` a cloak, `ring_*` a ring...);
3. `_category_trinket.png` for a world's curio, then `_category_<category>.png` by the catalogue's
   category (`weapon`, `armor`, `shield`, `tool`, `gear`, `coin`, `ammunition`, `pack`, `potion`,
   `ring`, `rod`, `scroll`, `staff`, `wand`, `wondrous`);
4. `_generic.png`, and should that be gone a plain drawn square: an item is never blank.

**Dropping in real art (for the owner):** save a PNG under the item's key, `art/items/<key>.png`
(the keys are in `data/srd/equipment.json`, `data/srd/magic_items.json` and the worlds' item
tables; the dev panel's Spawn tab lists every item), or replace a `_family_` or `_category_` file
to change every item that uses it; then run `.tools/godot --headless --path game --import` (debug
F8 shows new art at once). Today's 147 files are original stand-ins drawn by
`python3 -I scripts/make-item-icons.py` (Pillow: layered shapes in the action icons' style, each
with a dark outline, drawn at 256 px, scaled down with a hard alpha edge so they read as pixel art;
potions by strength in colour, weapons, armour by kind, scrolls, rings, wands, rods, staves, cloaks,
boots, gloves, amulets, bags, coins by denomination, gear, kits, tools). The script records each
drawing's SHA-256 in `art/items/ICONS.json` and never redraws a file whose bytes changed, so your
own art is safe; `--check` lists what is missing, `--list` the names. game-icons.net could not be
reached from the machine that built 0.11.0, so no third-party icon is used (the roadmap's
fetch-item-icons.py became this script). The older floor pictures in the same folder
(`a_potion_of_healing.png`, `item.png`, by item name) are the map's, from `make-placeholders.py`.

## Item sounds

0.11.0 T5: `item_pickup` (a find), `coins` (two variants), `shop_buy`, `shop_sell`, `attune` and
`equip`, generated stand-ins from `make-placeholders.py` (`item_sfx()`) in the sound manifest.
`AudioDirector.item_sounds()` maps the item contract's events to them: `item_gained` and
`item_picked_up` play `item_pickup` (`shop_buy` when `from` is the shop), `gold` plays `coins`
(`shop_sell` or `shop_buy` at the peddler), `equipped` `equip`, `attuned` `attune`; the shop's own
event names (`bought`, `sold`, `item_bought`, `item_sold`) are mapped too. Replace any as in
"Replacing a sound" above.

## Wall autotiles

`tiles/wall_autotile.png` is **128×128**: 16 pieces of 32×32 in a 4×4 grid. Each wall picks
the piece that matches which of its four neighbours are also wall-like (wall, any door or rubble):

| bit | neighbour |
|---|---|
| 1 | up |
| 2 | right |
| 4 | down |
| 8 | left |

Add up the bits of the neighbours that are walls; that's the piece number *m*, found at
column `m % 4`, row `m / 4` (counting from 0, top-left). For example:

```
 0: alone        1: up           2: right        3: up+right
 4: down         5: up+down      6: right+down   7: up+right+down
 8: left         9: up+left     10: left+right  11: up+left+right
12: down+left   13: up+down+left 14: left+right+down 15: all four
```

A horizontal wall run is piece 10, a vertical one piece 5, a room's top-left corner piece 6.
Variants work here too (`wall_autotile_2.png`). Draw doors as whole tiles: they replace the wall.

## Seeing your changes

- Running from the source folder (`"$GODOT" --path game`, or the editor), files are read
  straight from disk: no import step.
- In a running debug game press **F8**: data, art and sound are reloaded, so you can edit a PNG,
  save it, press F8 and see it.
- Exported builds use Godot's imported copies. Open the project in the Godot editor once (or run
  `scripts/run-tests.sh`, which imports) before exporting, so new files are included.

## How it works (for code)

- `AssetLibrary` (`scripts/view/asset_library.gd`): finds files by stem, collects variants,
  caches results including misses, `clear()` for reloads, `pick_variant()` for stable choices.
  In editor builds it reads raw files; in exports, imported resources.
- `MapView` (`scripts/world/map_view.gd`): draws tiles in a `TileMapLayer`. Each texture becomes
  a `TileSet` source the first time it's used. When a door opens, only the changed tiles and their
  neighbours are repainted (`DungeonGenerator.take_changes()`), so the cost doesn't grow with the
  map. Tokens are drawn with the same library, falling back to shapes.
- `AudioDirector` loads sounds through its own `AssetLibrary` rooted at `res://audio/`.
  `sound_names()` lists every name it can play (sorted), `sound_patterns()` the templated ones
  (`monster_hit_<key>`, `launch_<with>` …), `OPTIONAL` the names that may have no file;
  0.12.0: `music_stems(world, track, biome)` and `bed_stems(world, biome)` give the chains above,
  `resolve_biome(world, biome, "ambience"|track)` the file that would play (or ""), `set_biome(id)`
  crossfades to a biome (idempotent; a running fade is replaced, so rapid changes never stack
  more than a pair's two players), `on_game_event()` (connected to `GameState.game_event`)
  follows a new or loaded game, `crossfade_scale` (1.0; 0 cuts) scales every fade. The biome is
  read from the rules' state (`biome_of_state()`), never saved: the sound changes no state.
  `played` keeps the last 64 names played (tests, the dev gallery). Buses: Music, SFX, Ambience
  and UI, made at start if the project has none (`ensure_buses()`).
- `DiceRoller` looks for `ui/die_d20` and `ui/die_heal` under `res://art/`.
- `LightOverlay` shades the camera's window of tiles: one pixel per tile in an `ImageTexture`,
  scaled up with linear filtering, repainted only when a hero changes tile, the map changes or the
  camera crosses a tile (`light_update_ms` in the bench).
- Tests write PNGs to `user://` and check variants, region overrides, autotile pieces, fallbacks,
  and that repainting only the changes gives the same map as a full repaint.
