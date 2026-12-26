# render_sprites: a 3D model into the game's token PNGs

Hades' and Dead Cells' artists build their characters as 3D models and render them into 2D
sprites, so nobody has to draw a figure from the camera's angle by hand. This tool does the same
for Emberdeep's 2.5D view (0.13.0): it loads a `.glb` or `.gltf` model, looks at it the way the
2.5D board's camera does (orthographic, pitched 55° down, yaw 0°: the game's own angle, read from
`scripts/view3d/camera_rig.gd` when that names it), and writes a PNG with a transparent background:
32 px wide and 48 px tall, the feet on the bottom row's centre, the size and anchor the game wants
for a standing token (`docs/ASSETS.md`, "The 2.5D art").

It is a tool, not part of the game: `export_presets.cfg` leaves `tools/*` out of every export.

## Quick start

From the repository's root (paths may be relative; the script makes them absolute; it uses
`xvfb-run` when there is no display, since rendering needs a window):

```sh
# check it works on this machine (renders the shipped test figure every way and checks the PNGs)
game/tools/render_sprites/render.sh --self-test

# your model -> a standing creature token (the owner's file under the token's own name wins)
game/tools/render_sprites/render.sh --model=~/models/goblin.glb --out=game/art/monsters/goblin.png --outline

# a hero layer, with its normal map for the torches, and four turns for later
game/tools/render_sprites/render.sh --model=cloak.glb --out=game/art/standing/tokens/layers/cloak/cloak.png --normals --facings=4
```

Then press F8 in a running debug game (or restart) to see it, and look at it in the dev
panel's Gallery > 2.5D page (F10 in a debug build).

## Making a model for it

- **Units:** one model unit is one map square (32 px across). A person standing about 1.6-2 units
  tall fills the 48 px frame; by default the tool scales the model to fit the frame anyway, and
  prints the scale it used (`RENDER_SPRITES ... scale=0.96`). To keep a set of creatures in
  proportion, render them all with that one `--scale=`.
- **Facing:** the front faces +Z (glTF's and Blender's export default: "forward" toward the camera).
- **The feet:** stand the model on its origin (0, 0, 0): that point becomes the token's feet, at the
  bottom centre of the PNG. (A model whose origin is somewhere else: `--center=box`.)
- **Colours:** use the game's palette (`docs/CONTENT_PLAN.md`, "Specs"). Flat colours or a small
  hand-painted texture read best at 32 px; low-poly facets help. `--flat` drops the light for
  textures that already carry their shading. The light comes from the top-left, as in all the art.
- **Paper-doll layers** (`tokens/layers/<part>/<id>.png`) must line up: model them on one shared
  body, export each part as its own `.glb` (with the same origin), and render them all with the same
  `--scale=`. Paint the parts that the game tints (skin, hair, cloak) in greys.
- **Normal maps** (`--normals`, `<name>_n.png`): the surface's direction in the standing sprite's
  frame (red right, green up, blue toward the camera, OpenGL style), for the 2.5D torches. Optional:
  a token without one is lit flat.
- **Facings** (`--facings=4` or `8`): the extra turns go in `facings/<name>_<degrees>.png` beside
  the output. The game shows only the front today; they are there for when tokens turn.

## Options

| Option | Default | What |
|---|---|---|
| `--model=PATH` | | the `.glb` / `.gltf` to render (any path) |
| `--out=PATH.png` | | where the front goes (its folders are made) |
| `--pitch=55` `--yaw=0` | the game's | the camera's angle in degrees |
| `--size=32x48` | 32x48 | the PNG's size; `32x32` for a card-sized token |
| `--scale=S` | fit | model units to squares; without it the model is fitted to the frame |
| `--margin=1` | 1 | pixels left clear at the top and sides when fitting (room for `--outline`) |
| `--center=origin` | origin | `box`: the feet at the bounding box's middle instead of the origin |
| `--facings=N` | 1 | also render N turns of the model |
| `--supersample=N` | 1 | render N times larger and average down (softer shapes; the edges stay hard) |
| `--outline` | off | a 1 px dark outline, as the stand-ins have |
| `--normals` | off | also write `<name>_n.png` |
| `--flat` | off | no light, the model's own colours |
| `--make-test-model=PATH` | | write the test figure as a `.glb` and quit |
| `--self-test` | | render the test figure every way, check the PNGs (exit 0 when all pass) |

Run by hand: `xvfb-run -a .tools/godot --path game res://tools/render_sprites/render_sprites.tscn -- --model=/abs/x.glb --out=/abs/x.png`.

## The test model

`models/test_figure.glb` (37 KB) is an original figure made of Godot's primitive meshes (a hooded
traveller with a staff), written by `--make-test-model` (`render_sprites.gd`, `test_figure()`), so
the tool proves it reads a real model file. `models/.gdignore` keeps Godot from importing it into
the project. It is the repository's own work, under the game's licence.

## How it works

A `SubViewport` with a transparent background holds the model, an orthographic `Camera3D` at the
game's pitch and yaw (`camera.size` = the frame's height in squares, so one square is 32 px across),
a light from the top-left and a soft ambient light, no anti-aliasing (crisp pixels). The model is
loaded at run time with `GLTFDocument.append_from_file()` and `generate_scene()`, fitted from its
vertices (every facing at once, so the turns line up), and the camera is placed so the model's
lowest point on screen sits on the bottom row. Alpha is made hard (0 or 255) because the game
draws tokens with an alpha cut. The normal pass swaps every mesh's material for a small shader
that writes the normal in the billboard's frame.
