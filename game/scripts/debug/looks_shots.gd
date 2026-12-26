class_name LooksShots
extends RefCounted
## The 0.9.0 T5 pictures for `--ui-shots` (docs/DEBUG.md; `--ui-shots-only=looks` takes just
## these): creator-looks (the hero creator's Looks card with a Goliath, Giant Ancestry under
## it), party-looks (a party of six heroes of six species, the Tiefling and Dragonborn too, with
## varied looks on the map and in the party rows), looks-gallery (every species' doll in a row, the lists' range: for the
## owner to approve), sheet-looks (the character sheet's portrait and the looks line);
## 0.10.0: looks-swatches (every skin tone, hair colour and mark on a doll over the map's floor
## colour, named as the picker names them: the looks review, docs/DESIGN_NOTES.md) and
## creator-ancestry (the Species step with a Dragonborn's Draconic Ancestry).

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
	["Sela", {"class": "wizard", "species": "tiefling", "ancestry": "abyssal"},
		{"skin": "fiend_violet", "hair": "sea", "hair_style": "long", "beard": "none", "mark": "none", "cloak": "player", "height": "tall"}],
	["Vrax", {"class": "fighter", "species": "dragonborn", "ancestry": "blue"},
		{"skin": "scale_blue", "hair": "black", "hair_style": "shaved", "beard": "none", "mark": "none", "cloak": "ash", "height": "average"}],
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
	# creator-ancestry (0.10.0): a Dragonborn on the Species step, its Draconic Ancestry under the cards
	main.title.select_choice({"class": "fighter", "species": "dragonborn", "background": "soldier", "ancestry": "blue", "looks": PARTY[5][2]})
	main.title.open_creator()
	c = main.title.creator
	c.show_step(HeroCreator._index("species"))
	await tree.process_frame
	c.scroll.ensure_control_visible(c.ancestry_option)
	c.ancestry_option.grab_focus()
	await shot.call("creator-ancestry")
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
	# looks-swatches, looks-swatches-hair: every choice of colour on a doll (0.10.0, the looks review)
	var swatches := swatch_panel(main, "skin")
	await shot.call("looks-swatches")
	swatches.get_parent().queue_free()
	swatches = swatch_panel(main, "hair")
	await shot.call("looks-swatches-hair")
	swatches.get_parent().queue_free()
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
	var back := ColorRect.new()   # 0.10.0: opaque, so the map doesn't show through the names
	back.color = UiTheme.WOOD
	back.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.add_child(back)
	var panel := PanelContainer.new()
	panel.theme = main.title.theme
	panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.add_child(panel)
	var grid := GridContainer.new()
	grid.columns = GameData.species.size()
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
			d.custom_minimum_size = Vector2(150, 0) if GameData.species.size() <= 7 else Vector2(128, 0)
			d.text = Looks.describe(looks, "")
			box.add_child(d)
			i += 1
	return panel


## A panel of swatches over the map's floor colour (Palette.FLOOR), each named as the picker
## names it. part "skin": the ramp on a Human and each species' own tones on its own doll, all
## shaved; "hair": every hair colour on the fairest and the deepest skin, every beard, every mark
## on three skins.
static func swatch_panel(main: Node, part: String = "skin") -> Control:
	var layer := CanvasLayer.new()
	layer.layer = 100
	main.add_child(layer)
	var back := ColorRect.new()
	back.color = Palette.FLOOR
	back.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.add_child(back)
	var margin := MarginContainer.new()
	margin.theme = main.title.theme
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 16)
	layer.add_child(margin)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 6)
	margin.add_child(col)
	var plain := {"hair": "black", "hair_style": "shaved", "beard": "none", "mark": "none", "cloak": "player", "height": "average"}
	var row := func(title: String, cells: Array) -> void:
		var head := Label.new()
		head.text = title
		head.theme_type_variation = "Caption"
		col.add_child(head)
		var flow := HFlowContainer.new()
		flow.add_theme_constant_override("h_separation", 6)
		flow.add_theme_constant_override("v_separation", 2)
		col.add_child(flow)
		for c in cells:
			var box := VBoxContainer.new()
			box.add_theme_constant_override("separation", 0)
			box.custom_minimum_size = Vector2(98, 0)
			flow.add_child(box)
			var r := HeroLooks.make_rect(64)
			r.texture = HeroLooks.token(c[0])
			box.add_child(r)
			var l := Label.new()
			l.text = c[1]
			l.theme_type_variation = "Caption"
			l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			l.custom_minimum_size = Vector2(98, 0)
			box.add_child(l)
	var doll := func(sid: String, cls: String, looks: Dictionary) -> Dictionary:
		return {"looks": looks, "species": sid, "class_id": cls, "color": 0, "name": sid}
	var ramp_ids: Array = Looks.choices("skin").map(func(e): return str(e["id"]))
	if part == "skin":
		var ramp: Array = []
		for e in Looks.choices("skin"):
			ramp.append([doll.call("human", "fighter", plain.merged({"skin": e["id"]}, true)), str(e["name"])])
		row.call("Skin for every species: the ramp, very fair to very deep", ramp)
		for sid in GameData.species:
			var own: Array = []
			for e in Looks.species_skin(sid):
				own.append([doll.call(sid, "rogue", plain.merged({"skin": e["id"]}, true)), str(e["name"])])
			if not own.is_empty():
				row.call("%s: offered first" % GameData.species[sid].name, own)
		return margin
	for skin in [ramp_ids[0], ramp_ids[ramp_ids.size() - 1]]:
		var hair: Array = []
		for e in Looks.choices("hair"):
			hair.append([doll.call("human", "rogue", plain.merged({"skin": skin, "hair": e["id"], "hair_style": "cropped"}, true)), str(e["name"])])
		row.call("Hair on %s skin" % Looks.entry("skin", skin)["name"], hair)
	var styles: Array = []
	for st in Looks.choices("hair_style"):
		for b in Looks.choices("beard"):
			if b["id"] == "none" or st["id"] in ["shaved", "long", "bun"]:
				styles.append([doll.call("human", "fighter", plain.merged({"skin": ramp_ids[6], "hair": "dark_brown", "hair_style": st["id"], "beard": b["id"]}, true)),
					"%s, %s" % [st["name"], b["name"]]])
	row.call("Styles and beards (dark brown hair, medium brown skin)", styles.slice(0, 14))
	var marks: Array = []
	for e in Looks.choices("mark"):
		if e["id"] == "none":
			continue
		for skin in [ramp_ids[0], ramp_ids[6], ramp_ids[ramp_ids.size() - 1]]:
			marks.append([doll.call("human", "cleric", plain.merged({"skin": skin, "mark": e["id"]}, true)), "%s (%s)" % [e["name"], Looks.entry("skin", skin)["name"]]])
	row.call("Marks on very fair, medium brown and very deep skin", marks)
	return margin
