class_name LooksShots
extends RefCounted
## The 0.9.0 T5 pictures for `--ui-shots` (docs/DEBUG.md; `--ui-shots-only=looks` takes just
## these): creator-looks (the hero creator's Looks card with a Goliath, Giant Ancestry under
## it), party-looks (a party of six heroes of every species with varied looks on the map and
## in the party rows), looks-gallery (every species' doll in a row, the lists' range: for the
## owner to approve), sheet-looks (the character sheet's portrait and the looks line).

const AT := Vector2i(2600, 2600)
## Six heroes for party-looks: name, choice (class, species) and looks.
const PARTY := [
	["Brak", {"class": "fighter", "species": "goliath", "ancestry": "hill_tumble"},
		{"skin": "stone_slate", "hair": "red", "hair_style": "braid", "beard": "long_braid", "mark": "woad", "cloak": "player", "height": "tall"}],
	["Nim", {"class": "wizard", "species": "gnome"},
		{"skin": "tone_04", "hair": "white", "hair_style": "bun", "beard": "short", "mark": "freckles", "cloak": "navy", "height": "short"}],
	["Urza", {"class": "cleric", "species": "orc"},
		{"skin": "orc_moss", "hair": "black", "hair_style": "topknot", "beard": "none", "mark": "tattoo", "cloak": "player", "height": "average"}],
	["Pip", {"class": "rogue", "species": "halfling"},
		{"skin": "tone_10", "hair": "auburn", "hair_style": "cropped", "beard": "none", "mark": "scar", "cloak": "forest", "height": "average"}],
	["Sela", {"class": "wizard", "species": "elf"},
		{"skin": "tone_12", "hair": "sea", "hair_style": "long", "beard": "none", "mark": "none", "cloak": "player", "height": "tall"}],
	["Odo", {"class": "fighter", "species": "dwarf"},
		{"skin": "tone_07", "hair": "ember", "hair_style": "shaved", "beard": "long_braid", "mark": "none", "cloak": "crimson", "height": "short"}],
]


static func run(main: Node, shot: Callable) -> void:
	var tree: SceneTree = main.get_tree()
	# creator-looks: a Goliath Fighter with hand-picked looks, the Looks card in view
	main.title.show_sub("play")
	main.title.select_choice({"class": "fighter", "species": "goliath", "background": "soldier", "looks": PARTY[0][2]})
	main.title.open_creator()
	var c: HeroCreator = main.title.creator
	await tree.process_frame
	c.scroll.scroll_vertical = 0
	c.looks_picker.options["skin"].grab_focus()
	await shot.call("creator-looks")
	c.close()
	main.title.select_choice(Character.suggested("fighter"))
	main.title.show_main()
	# party-looks: six heroes of every look on a lit floor, their rows in the party block
	main.seed_edit.text = "4646"
	main.heroes_spin.value = 1
	main.provider_option.select(0)
	main._start_local()
	await tree.create_timer(0.4).timeout
	stage(main)
	main.map_view.zoom_level = 3.0
	await tree.create_timer(0.4).timeout
	await shot.call("party-looks")
	# looks-gallery: every species, two looks each, big
	var gallery := gallery_panel(main)
	await shot.call("looks-gallery")
	gallery.get_parent().queue_free()
	# sheet-looks: the Goliath's sheet
	main._open_sheet(str(GameState.player_order[0]))
	await shot.call("sheet-looks")
	main.sheet.close()


## The party of PARTY in a lit 14x8 hall at AT, exploring.
static func stage(main: Node) -> void:
	var names: Array = PARTY.map(func(p): return p[0])
	var choices: Array = PARTY.map(func(p): return (p[1] as Dictionary).merged({"looks": p[2]}))
	GameState.new_game(4646, names, 1, choices, "")
	var g := DungeonGenerator.new(4646)
	for x in range(-1, 15):
		for y in range(-1, 9):
			g.tiles[AT + Vector2i(x, y)] = DungeonGenerator.Tile.WALL if x < 0 or x > 13 or y < 0 or y > 7 else DungeonGenerator.Tile.FLOOR
			g.revealed[AT + Vector2i(x, y)] = true
	GameState.dungeon = g
	GameState.monsters.clear()
	GameState.items.clear()
	for i in GameState.player_order.size():
		GameState.players[GameState.player_order[i]]["pos"] = AT + Vector2i(3 + 2 * (i % 3), 3 + 2 * (i / 3))
	GameState._rebuild_indexes()
	main.map_view.presenter.clear()
	main.controlled_id = ""
	main.map_view.refresh()
	main._on_state_changed()


## A panel over the screen: each species' doll in two looks (its defaults for one name and
## a randomised one), at 3x, with the species and the looks line under each.
static func gallery_panel(main: Node) -> Control:
	var layer := CanvasLayer.new()
	layer.layer = 100
	main.add_child(layer)
	var panel := PanelContainer.new()
	panel.theme = main.title.theme
	panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.add_child(panel)
	var grid := GridContainer.new()
	grid.columns = 7
	grid.add_theme_constant_override("h_separation", 10)
	panel.add_child(grid)
	var rng := RandomNumberGenerator.new()
	rng.seed = 909
	var classes: Array = GameData.classes.keys()
	for row in 2:
		var i := 0
		for sid in GameData.species:
			var looks := Looks.default_for("Gallery %d" % i, sid) if row == 0 else Looks.randomized(rng, sid)
			var hero := {"looks": looks, "species": sid, "class_id": classes[i % classes.size()], "color": i % 6, "name": sid}
			var box := VBoxContainer.new()
			grid.add_child(box)
			var r := HeroLooks.make_rect(96)
			r.texture = HeroLooks.token(hero)
			box.add_child(r)
			var l := Label.new()
			l.text = GameData.species[sid].name
			l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			box.add_child(l)
			var d := Label.new()
			d.theme_type_variation = "Note"
			d.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			d.custom_minimum_size = Vector2(150, 0)
			d.text = Looks.describe(looks, "")
			box.add_child(d)
			i += 1
	return panel
