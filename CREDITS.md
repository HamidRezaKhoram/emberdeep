# Credits

Art, audio, fonts and data that Emberdeep uses from other people, with their licenses.
The rules content (SRD 5.2.1) and design sources are in [docs/LEGAL.md](docs/LEGAL.md).

## Fonts

| Font | Author | Source | License | Used for |
|---|---|---|---|---|
| Atkinson Hyperlegible (Regular, Bold, Italic, Bold Italic) | the Braille Institute of America (Applied Design Works, Elliott Scott, Megan Eiswerth, Linus Boman, Theodore Petrosky) | [Google Fonts](https://fonts.google.com/specimen/Atkinson+Hyperlegible) (`google/fonts`, `ofl/atkinsonhyperlegible`) | SIL Open Font License 1.1 (`game/ui/fonts/OFL-AtkinsonHyperlegible.txt`) | interface text when chosen in Settings > Display > UI font (the default in 0.9.0) |
| Open Sans (variable: weight and width) | The Open Sans Project Authors | [Google Fonts](https://fonts.google.com/specimen/Open+Sans) (`google/fonts`, `ofl/opensans`) | SIL Open Font License 1.1 (`game/ui/fonts/OFL-OpenSans.txt`) | all interface text (the default since 0.10.0); symbols Atkinson Hyperlegible lacks |
| IM FELL English (Roman, Italic), IM FELL English SC | Igino Marini | [Google Fonts](https://fonts.google.com/specimen/IM+Fell+English) (`google/fonts`, `ofl/imfellenglish`, `ofl/imfellenglishsc`) | SIL Open Font License 1.1 (`game/ui/fonts/OFL.txt`) | titles, headings of 28 px or more, the game master's narration |

Godot's own default font, also Open Sans (The Open Sans Project Authors), is compiled into the
engine under the SIL Open Font License 1.1 and is the last fallback for odd symbols.

The game's own Credits screen (title screen > Credits, or Esc > Credits in a game) shows these
credits from `game/data/credits.json`, the worlds' sources from their files, and the Godot Engine's
license notice and third-party components read from the engine itself ([docs/LEGAL.md](docs/LEGAL.md)).

## Heroes' looks

| Work | Author | Source | License | Used for |
|---|---|---|---|---|
| Monk Skin Tone Scale (its range of ten tones) | Dr. Ellis Monk with Google | [skintone.google](https://skintone.google) | CC BY 4.0 | the skin ramp of `game/data/rules/looks.json`, adapted: twelve tones respaced to even lightness steps over the scale's range (0.10.0) |

The paper-doll layers (`game/art/tokens/layers/`) are original stand-ins drawn by
`scripts/make-placeholders.py`, to be replaced by the owner's own.

## Engine

Emberdeep is made with the [Godot Engine](https://godotengine.org), MIT licensed:
Copyright (c) 2014-present Godot Engine contributors; Copyright (c) 2007-2014 Juan Linietsky,
Ariel Manzur. Godot includes third-party components (FreeType, ENet, Mbed TLS, HarfBuzz, zlib and
others) under their own licenses; the Credits screen lists each from the engine itself, with the
full license texts, and each release carries the same as `Emberdeep-<version>-licenses.txt`.
Portions of this software are copyright © The FreeType Project (www.freetype.org). All rights reserved.

## Worlds (settings)

The four worlds in `game/data/settings/` (The Hollow Hill, Hearthmere, The Saltmill Under
Copperfell, Spindlefell) are original text written for Emberdeep. They borrow folk motifs, not
sentences, from public-domain works, listed in each file's `sources`: the Mabinogion (trans.
Charlotte Guest), *Fairy and Folk Tales of the Irish Peasantry* (ed. W. B. Yeats), *The Princess
and the Goblin* (George MacDonald), the *Kalevala* (trans. J. M. Crawford), *Beowulf* (trans.
F. B. Gummere) and *The Story of Grettir the Strong* (trans. E. Magnússon and W. Morris). Why these
are public domain, and the open game-master guides the design notes credit: [docs/LEGAL.md](docs/LEGAL.md).

## Status icons

The condition icons in this build (`game/art/ui/status/`) are original stand-ins drawn by
`scripts/make-placeholders.py` for Emberdeep. `scripts/fetch-status-icons.py` can replace them with
icons from [game-icons.net](https://game-icons.net) (CC BY 3.0); when it does, each icon's author is
credited here and in `game/data/credits.json` ("Icons made by {author}. Available on
https://game-icons.net"), as the script prints and `game/art/ui/status/SOURCES.json` records.

## Item icons and sounds

The item icons in this build (`game/art/items/`: by key, family and category, 0.11.0) are original
32x32 pixel-art stand-ins drawn for Emberdeep by `scripts/make-item-icons.py` from simple shapes in
the action icons' style; no icon pack or third-party picture is used (game-icons.net could not be
reached when they were made). The owner replaces any of them by saving a picture under the same
name ([docs/ASSETS.md](docs/ASSETS.md#item-icons)). The item sounds (`item_pickup`, `coins`,
`shop_buy`, `shop_sell`, `attune`, `equip`) are generated stand-ins from
`scripts/make-placeholders.py`, recorded in `game/audio/STANDINS.json`.

## Items

The item catalogue (`game/data/srd/equipment.json`, `magic_items.json`) is SRD 5.2.1 material by
Wizards of the Coast LLC, CC-BY-4.0 (the attribution is in [docs/LEGAL.md](docs/LEGAL.md)); it was
checked entry by entry against the 5e-bits/5e-database dataset (MIT License, Copyright (c)
2018-2020 Adrian Padua, Christopher Ward), copying none of its text. The 100 curios, the worlds'
own magic items, the classic dungeon's Lockwhisper Gloves and Ember Draught, the loot tables and
every item's one-line `text` are original to Emberdeep.

## Creatures

The biomes' ten creatures (0.12.0: fungi, swarms, the Rust Monster, the Specter, the Giant Crab, the
Sahuagin Warrior and two mephits) are SRD 5.2.1 stat blocks (CC-BY-4.0, [docs/LEGAL.md](docs/LEGAL.md)),
checked against the 5e-bits/5e-database dataset (MIT License, Copyright (c) 2018-2020 Adrian Padua,
Christopher Ward), copying none of its text. Their tokens are original pixel stand-ins drawn by
`scripts/make-creature-tokens.py` with the shapes of `scripts/make-placeholders.py`; the worlds'
names and lines for them and their instincts are original to Emberdeep.

## Button pictures

The key and pad pictures in this build are drawn by the game itself (`game/scripts/ui/glyphs.gd`).
`scripts/fetch-glyphs.py` replaces them with **Input Prompts** by Kenney (www.kenney.nl,
https://kenney.nl/assets/input-prompts), CC0 1.0: thank you, Kenney. Once fetched, each file's
source and licence are in `game/art/ui/glyphs/SOURCES.json`. The hero and warning colours are
the Okabe-Ito colour-blind-safe set (Masataka Okabe and Kei Ito, *Color Universal Design*, 2002).

## Art and sound

The art and sound in `game/art/` and `game/audio/` are stand-ins made by
`scripts/make-placeholders.py` (including the `dice_roll` and `attack_fumble` sounds, the menu
sounds and the variants of the most-heard sounds), to be replaced by the owner's own work
([docs/ASSETS.md](docs/ASSETS.md)).
The 0.12.0 biome stand-ins are ours too: the region tiles (`game/art/regions/<biome>/tiles/`) are
the grey stand-in set recoloured by `scripts/recolour-biome.py` (a gradient map, Dead Cells'
method; the code and colours are ours), the floor dressing (`game/art/dressing/`) is drawn by
`scripts/make-placeholders.py`, and the sixteen biome ambience beds (`game/audio/ambience/<biome>.wav`)
are synthesised by `scripts/biome_sounds.py`.

Where each sound file came from, under which licence, is recorded in
`game/audio/STANDINS.json`. Open-licence stand-in sounds fetched by `scripts/fetch-standins.py`
(Kenney's CC0 packs) are credited here, pack by pack, when they are added; none is in the game yet.
