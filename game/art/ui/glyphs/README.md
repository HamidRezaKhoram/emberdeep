# Button pictures

`<family>/<name>.png` for the keyboard, `xbox`, `playstation`, `switch` and `steamdeck`: the
pictures hints, the help line, the banners and the rebinding screen show for a key or a pad
button (docs/INPUT.md "Button pictures", docs/ASSETS.md "Button pictures").

Empty in this build: the game draws its own pixel-font stand-ins. Fill it with Kenney's Input
Prompts (CC0) by running `python3 -I scripts/fetch-glyphs.py`, then
`.tools/godot --headless --path game --import`; the script writes `SOURCES.json` here with each
file's source, licence and SHA-256. To use your own pictures, save them under the same names.
