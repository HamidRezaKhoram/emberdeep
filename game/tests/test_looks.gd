class_name LooksTests
extends RefCounted
## Tests for heroes' looks (0.9.0 track T5; docs/DESIGN_NOTES.md 9.4): the lists in
## data/rules/looks.json, the checks a friend's hello gets (an unknown or missing id is
## refused), the forgiving clamp of local paths and the defaults, the choice and the hero,
## saves, migrations and replays, the paper doll (HeroLooks: layers by file name, stand-ins,
## the same pixels on every peer), the GM's line and the looks picker; 0.10.0 S2, the looks review
## (docs/DESIGN_NOTES.md "Looks review"): the skin ramp's even L* steps, every list's neighbours
## told apart (CIEDE2000), cloaks never a player's colour, marks that show on every skin, the
## highlight on dark hair, eyes that stay clear of the hair, the new species' layers. Cosmetic only: no
## test here may find a number that looks change. Run from test_main.gd: await LooksTests.run(self).

const MINE := {"skin": "stone_slate", "hair": "red", "hair_style": "braid", "beard": "long_braid", "mark": "freckles", "cloak": "moss", "height": "tall"}


static func run(t: Node) -> void:
	_test_data(t)
	_test_problem(t)
	_test_clamp_and_defaults(t)
	_test_choice_and_hero(t)
	_test_hello(t)
	_test_saves_and_replays(t)
	_test_never_a_number(t)
	_test_doll(t)
	_test_words(t)
	_test_review(t)
	await _test_picker(t)
	await _test_creator(t)


static func _test_data(t: Node) -> void:
	t.check(GameData.errors.is_empty(), "looks: data loads without errors (%s)" % str(GameData.errors))
	t.check(Looks.choices("skin").size() == 12, "looks: a 12-tone skin ramp (%d)" % Looks.choices("skin").size())
	t.check(Looks.species_skin("orc").size() >= 3 and Looks.species_skin("goliath").size() >= 3, "looks: Orc greens and Goliath greys besides the ramp")
	t.check(Looks.choices("skin", "orc")[0]["id"] == Looks.species_skin("orc")[0]["id"] and Looks.choices("skin", "orc").size() == 12 + Looks.species_skin("orc").size(),
		"looks: a species' own tones are offered first, then the whole ramp")
	t.check(Looks.choices("hair").size() == 12 and Looks.choices("hair_style").size() == 6 and Looks.choices("beard").size() == 4, "looks: 12 hair colours, 6 styles, 4 beards")
	var marks: Array = Looks.choices("mark").map(func(e): return e["id"])
	t.check(marks.has("none") and marks.has("scar") and marks.has("tattoo") and marks.has("freckles"), "looks: marks (none, freckles, a scar, woad, a tattoo) %s" % str(marks))
	t.check(Looks.choices("cloak")[0]["id"] == "player" and Looks.choices("cloak").size() == 13, "looks: the player's colour first, then 12 cloaks")
	t.check(Looks.choices("height").map(func(e): return e["id"]) == ["short", "average", "tall"], "looks: three heights")
	for part in ["skin", "hair", "mark"]:
		for e in Looks.choices(part, "goliath"):
			if part != "mark" or e["id"] != "none":
				t.check(e.has("color"), "looks: %s '%s' has a colour" % [part, e["id"]])
	var errs: Array[String] = []
	Looks.load_from(GameData._Reader.new({"skin": [{"id": "Bad Id", "name": "x"}], "hair": [], "hair_style": [{"id": "a", "name": "a"}],
		"beard": [{"id": "a", "name": "a"}], "mark": [{"id": "a", "name": "a", "color": "nope"}], "cloak": [{"id": "x", "name": "x"}],
		"height": [{"id": "a", "name": "a"}], "species_skin": {"dragon": []}}, "t.json", errs))
	var text := "\n".join(errs)
	t.check("not a fresh lower-case id" in text and "at least one choice" in text and "not #rrggbb" in text and "must offer 'player'" in text and "dragon: is not a species" in text,
		"looks: bad data is reported (%s)" % text)
	GameData.load_all()   # the real lists again


static func _test_problem(t: Node) -> void:
	t.check(Looks.problem(MINE) == "", "looks: known ids pass")
	t.check("missing" in Looks.problem(null) and "missing" in Looks.problem("blue"), "looks: none at all is refused")
	var no_beard := MINE.duplicate()
	no_beard.erase("beard")
	t.check("no beard" in Looks.problem(no_beard), "looks: a missing part is refused (%s)" % Looks.problem(no_beard))
	var bad := MINE.duplicate()
	bad["skin"] = "neon_glitter"
	t.check("neon_glitter" in Looks.problem(bad), "looks: an unknown id is refused (%s)" % Looks.problem(bad))
	var extra := MINE.duplicate()
	extra["wings"] = "bat"
	t.check("wings" in Looks.problem(extra), "looks: an unknown part is refused")
	var typed := MINE.duplicate()
	typed["height"] = 2
	t.check(Looks.problem(typed) != "", "looks: a number where an id goes is refused")
	var swapped := MINE.duplicate()
	swapped["hair"] = "teal"   # a cloak id, not a hair colour
	t.check(Looks.problem(swapped) != "", "looks: an id of another part is refused")
	var long := MINE.duplicate()
	long["mark"] = "x".repeat(5000)
	t.check(Looks.problem(long).length() < 200, "looks: a long bad id is cut in the refusal")


static func _test_clamp_and_defaults(t: Node) -> void:
	var a := Looks.default_for("Ann", "orc")
	t.check(Looks.problem(a) == "" and a == Looks.default_for("Ann", "orc"), "looks: the defaults are known ids, the same every time")
	t.check(Looks.species_skin("orc").any(func(e): return e["id"] == a["skin"]), "looks: an Orc's default skin is one of the Orc tones")
	t.check(a["cloak"] == "player" and a["height"] == "average" and a["beard"] == "none" and a["mark"] == "none", "looks: default cloak (the player's colour), height, beard, mark")
	var names := {}
	for n in ["Ann", "Bob", "Cid", "Dee", "Eve", "Fay", "Gus", "Hal"]:
		names[str(Looks.default_for(n, "human"))] = true
	t.check(names.size() >= 6, "looks: different names get different default looks (%d of 8)" % names.size())
	var bad := MINE.duplicate()
	bad["hair"] = "teal"
	var c := Looks.clamped(bad, "Ann", "goliath")
	t.check(c["hair"] == Looks.default_for("Ann", "goliath")["hair"] and c["skin"] == "stone_slate", "looks: clamped() keeps the good parts, the default for a bad one")
	t.check(Looks.clamped(c, "Ann", "goliath") == c and Looks.clamped(null, "Ann", "elf") == Looks.default_for("Ann", "elf"), "looks: clamped() is idempotent; none gives the defaults")
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var ok := true
	for i in 40:
		ok = ok and Looks.problem(Looks.randomized(rng, "goliath")) == ""
		var dl := Looks.randomized(rng, "dragonborn")
		ok = ok and str(dl["skin"]).begins_with("scale_") and dl["beard"] == "none" and dl["hair_style"] == "shaved"
	t.check(ok, "looks: Randomise gives known ids; a Dragonborn gets scales, no hair, no beard")
	var hl := Looks.default_for("Ann", "halfling")
	hl["skin"] = "scale_blue"
	t.check(Looks.describe(hl, "Halfling").find("scales") == -1 and Looks.describe(hl, "Halfling").find("skin") != -1, "looks: a scale tone on a halfling reads as skin, not scales")


static func _test_choice_and_hero(t: Node) -> void:
	var ch := Character.choice({"class": "fighter", "species": "goliath", "looks": MINE})
	t.check(ch.get("looks") == MINE and not Character.is_custom(ch), "looks: the choice keeps good looks; looks alone are no hand-picked build")
	t.check(Character.choice(ch) == ch, "looks: choice(choice(x)) == choice(x)")
	var bad := MINE.duplicate()
	bad["skin"] = "neon"
	t.check(not Character.choice({"class": "fighter", "looks": bad}).has("looks"), "looks: a choice with bad looks drops them whole (the hero gets defaults)")
	var custom := Character.build({"class": "fighter", "species": "goliath", "ancestry": "fire_burn", "looks": MINE})
	t.check(not custom.has("looks") and not custom["choice"].has("looks"), "looks: the built numbers carry no looks (GameState.add_player adds them)")
	GameState.new_game(31, ["Ann", "Bob"], 1, [{"class": "fighter", "species": "goliath", "looks": MINE}, {"class": "wizard"}])
	var ann: Dictionary = GameState.players[GameState.player_order[0]]
	var bob: Dictionary = GameState.players[GameState.player_order[1]]
	t.check(ann["looks"] == MINE, "looks: the hero has the looks the player picked")
	t.check(bob["looks"] == Looks.default_for("Bob", str(bob["species"])), "looks: a hero without picked looks gets its defaults")
	var id := GameState.add_player("Cy", 5, {"class": "cleric", "looks": bad})
	t.check(GameState.players[id]["looks"] == Looks.default_for("Cy", str(GameState.players[id]["species"])), "looks: a local join with bad looks gets the defaults")


static func _test_hello(t: Node) -> void:
	var good := {"name": "Ann", "proto": Net.PROTOCOL, "version": Net.my_version(), "hero": {"class": "fighter", "species": "orc", "looks": MINE}}
	t.check(Net.hello_problem(good, Net.PROTOCOL, Net.my_version(), 1, 6) == "", "hello: known looks are let in")
	for bad_case in ["unknown", "missing", "extra", "part", "type"]:
		var hello: Dictionary = good.duplicate(true)
		match bad_case:
			"unknown":
				hello["hero"]["looks"]["skin"] = "neon_glitter"
			"missing":
				hello["hero"].erase("looks")
			"extra":
				hello["hero"]["looks"]["wings"] = "bat"
			"part":
				hello["hero"]["looks"].erase("cloak")
			"type":
				hello["hero"]["looks"] = "pretty"
		var why := Net.hello_problem(hello, Net.PROTOCOL, Net.my_version(), 1, 6)
		t.check("looks" in why, "hello: looks %s are refused (%s)" % [bad_case, why])
	t.check(Net.hello_problem({"name": "A", "proto": Net.PROTOCOL, "version": Net.my_version()}, Net.PROTOCOL, Net.my_version(), 1, 6) != "", "hello: a hello with no hero is refused")
	t.check(GameState.join_problem({"looks": MINE}) == "" and GameState.join_problem(42) != "", "GameState.join_problem: the host's check of a hello's hero")
	t.check(Net.PROTOCOL.get_slice("/", 1).to_int() >= 8, "protocol emberdeep/8 or later: hellos carry looks")


static func _test_saves_and_replays(t: Node) -> void:
	GameState.new_game(52, ["Ann", "Bob", "Late"], 1, [{"class": "rogue", "species": "gnome", "looks": MINE}, {"class": "cleric", "species": "orc"},
		{"class": "wizard", "species": "goliath", "looks": MINE}])
	var h := GameState.state_hash()
	var data := {"format": SaveGame.FORMAT, "generator_version": GameData.dungeon.generator_version, "data_fingerprint": GameData.fingerprint, "state": GameState.to_save()}
	var loaded := SaveGame.check(data.duplicate(true))
	t.check(loaded["error"] == "" and GameState.load_save(loaded["data"]["state"]) == "" and GameState.state_hash() == h, "looks survive a save")
	t.check(GameState.players[GameState.player_order[0]]["looks"] == MINE and GameState.players[GameState.player_order[2]]["looks"] == MINE, "looks: each hero's own, after a load")
	# a format-12 save: no looks
	var old: Dictionary = data.duplicate(true)
	old["format"] = 12
	for id in old["state"]["players"]:
		old["state"]["players"][id].erase("looks")
	var mig := SaveGame.check(old)
	t.check(mig["error"] == "" and int(mig["data"]["format"]) == SaveGame.FORMAT, "a format-12 save loads (%s)" % mig["error"])
	var ann: Dictionary = mig["data"]["state"]["players"][GameState.player_order[0]]
	t.check(ann["looks"] == Looks.default_for("Ann", "gnome"), "a format-12 hero gets the looks its name and species pick")
	t.check(SaveGame.FORMAT >= 13, "save format 13 and later: looks")
	# a replay reproduces them
	GameState.new_game(52, ["Ann", "Bob"], 1, [{"class": "rogue", "species": "gnome", "looks": MINE}, {"class": "cleric"}])
	GameState.add_player("Late", 9, {"class": "wizard", "species": "goliath", "looks": MINE})
	var rec := GameState.recording.duplicate(true)
	rec["final_hash"] = GameState.state_hash()
	var r := Replay.run(rec)
	t.check(r["error"] == "" and r["matches"] and GameState.players[GameState.player_order[2]]["looks"] == MINE, "looks survive a replay (the join records them)")
	# a replay from before looks (joins without them) gives the defaults again
	var legacy := rec.duplicate(true)
	legacy["start"]["choices"] = [{"class": "rogue", "species": "gnome", "background": "criminal"}, {"class": "cleric", "species": "dwarf", "background": "acolyte"}]
	legacy.erase("final_hash")
	Replay.run(legacy)
	t.check(GameState.players[GameState.player_order[0]]["looks"] == Looks.default_for("Ann", "gnome"), "an older replay's heroes get their default looks")
	# a client applying the host's snapshot sees the same looks and draws the same token
	GameState.new_game(53, ["Ann"], 1, [{"class": "fighter", "species": "goliath", "looks": MINE}])
	var host_token := HeroLooks.token_hash(GameState.players[GameState.player_order[0]])
	var host_view := GameState.view_hash()
	var snap: Dictionary = GameState.to_snapshot(true).duplicate(true)
	var client: Dictionary = bytes_to_var(var_to_bytes(snap))   # over the wire
	GameState.apply_snapshot(client)
	t.check(GameState.view_hash() == host_view and HeroLooks.token_hash(GameState.players[GameState.player_order[0]]) == host_token,
		"every peer draws the same token (the view hash and the token's pixels match)")


static func _test_never_a_number(t: Node) -> void:
	var plain := Character.build({"class": "fighter", "species": "goliath"})
	var looked := Character.build({"class": "fighter", "species": "goliath", "looks": MINE})
	t.check(plain == looked, "looks change no number of the hero")
	GameState.new_game(61, ["A"], 1, [{"class": "fighter", "species": "goliath", "looks": MINE}])
	var a: Dictionary = GameState.players[GameState.player_order[0]].duplicate(true)
	GameState.new_game(61, ["A"], 1, [{"class": "fighter", "species": "goliath"}])
	var b: Dictionary = GameState.players[GameState.player_order[0]].duplicate(true)
	a.erase("looks")
	b.erase("looks")
	t.check(a == b, "two heroes who differ only in looks are the same hero to the rules")


static func _test_doll(t: Node) -> void:
	HeroLooks.use_art(AssetLibrary.new("res://art/"))
	var hero := {"looks": MINE, "species": "goliath", "class_id": "fighter", "color": 2, "name": "Ann"}
	var img := HeroLooks.image(hero)
	t.check(img.get_size() == Vector2i(HeroLooks.CANVAS, HeroLooks.CANVAS) and img.get_format() == Image.FORMAT_RGBA8, "doll: a %dx%d RGBA picture" % [HeroLooks.CANVAS, HeroLooks.CANVAS])
	t.check(img.get_data() == HeroLooks.image(hero).get_data(), "doll: the same looks give the same pixels")
	var other := hero.duplicate(true)
	other["looks"]["skin"] = "tone_01"
	t.check(HeroLooks.token_hash(other) != HeroLooks.token_hash(hero), "doll: another skin is another picture")
	var cloaked := hero.duplicate(true)
	cloaked["looks"]["cloak"] = "player"
	var c2 := cloaked.duplicate(true)
	c2["color"] = 4
	t.check(HeroLooks.token_hash(cloaked) != HeroLooks.token_hash(c2), "doll: the default cloak takes the player's colour")
	t.check(HeroLooks.token(hero) == HeroLooks.token(hero.duplicate(true)), "doll: composed once per look (cached)")
	# heights stand taller or shorter, feet on the tile's bottom
	var tall := _rows(HeroLooks.image(hero))
	var short_h := hero.duplicate(true)
	short_h["looks"]["height"] = "short"
	var short := _rows(HeroLooks.image(short_h))
	var gnome := hero.duplicate(true)
	gnome["species"] = "gnome"
	gnome["looks"]["height"] = "average"
	var gn := _rows(HeroLooks.image(gnome))
	t.check(tall[0] < short[0] and tall[1] == HeroLooks.CANVAS - 1 and short[1] == HeroLooks.CANVAS - 1, "doll: a tall hero stands taller, the feet on the tile (%s vs %s)" % [str(tall), str(short)])
	t.check(gn[0] > short[0] and gn[0] > tall[0], "doll: a gnome stands small (top at %d)" % gn[0])
	# layers from files: every look has its layer in art/ (the stand-ins) ...
	var missing: Array = []
	for sp in GameData.species:
		if HeroLooks.art().textures("tokens/layers/body/" + sp).is_empty():
			missing.append("body/" + sp)
	for cls in GameData.classes:
		if HeroLooks.art().textures("tokens/layers/outfit/" + cls).is_empty():
			missing.append("outfit/" + cls)
	for part in [["hair", "hair_style", "shaved"], ["beard", "beard", "none"], ["mark", "mark", "none"]]:
		for e in Looks.choices(part[1]):
			if e["id"] != part[2] and HeroLooks.art().textures("tokens/layers/%s/%s" % [part[0], e["id"]]).is_empty():
				missing.append("%s/%s" % [part[0], e["id"]])
	t.check(missing.is_empty(), "doll: a stand-in layer for every species, class and look in art/tokens/layers/ (%s)" % str(missing))
	# ... and with no files at all, drawn stand-ins in the same colours
	HeroLooks.use_art(AssetLibrary.new("user://no_such_art/", true))
	var drawn := HeroLooks.image(hero)
	t.check(_rows(drawn)[1] == HeroLooks.CANVAS - 1 and _opaque(drawn) > 120, "doll: with no layer files, a drawn stand-in (%d pixels)" % _opaque(drawn))
	var skin := Looks.color_of("skin", "stone_slate")
	t.check(_has_color(drawn, Color(0.92 * skin.r, 0.92 * skin.g, 0.92 * skin.b)), "doll: the stand-in's skin is the hero's tone")
	HeroLooks.use_art(AssetLibrary.new("res://art/"))
	# the tinting: grey pixels take the colour, coloured ones keep theirs
	var px := Image.create_empty(2, 1, false, Image.FORMAT_RGBA8)
	px.set_pixel(0, 0, Color(1, 1, 1))
	px.set_pixel(1, 0, Color(1, 0.2, 0.2))
	HeroLooks._tint(px, Color(0.5, 0.25, 1.0))
	var p0 := px.get_pixel(0, 0)
	var p1 := px.get_pixel(1, 0)
	t.check(absf(p0.r - 0.5) < 0.01 and absf(p0.g - 0.25) < 0.01 and absf(p0.b - 1.0) < 0.01 and absf(p1.g - 0.2) < 0.01 and absf(p1.r - 1.0) < 0.01, "doll: grey is tinted, colour is kept (%s, %s)" % [p0, p1])
	var r := HeroLooks.canvas_rect(Rect2(64, 32, 32, 32))
	t.check(r == Rect2(60, 24, 40, 40) and HeroLooks.canvas_rect(Rect2(0, 0, 64, 64)) == Rect2(-8, -16, 80, 80), "doll: the canvas sits over the tile, the feet on its bottom")


static func _rows(img: Image) -> Array:
	var top := -1
	var bottom := -1
	for y in img.get_height():
		for x in img.get_width():
			if img.get_pixel(x, y).a > 0.0:
				if top < 0:
					top = y
				bottom = y
				break
	return [top, bottom]


static func _opaque(img: Image) -> int:
	var n := 0
	for y in img.get_height():
		for x in img.get_width():
			if img.get_pixel(x, y).a > 0.0:
				n += 1
	return n


static func _has_color(img: Image, c: Color) -> bool:
	for y in img.get_height():
		for x in img.get_width():
			var p := img.get_pixel(x, y)
			if p.a > 0.0 and absf(p.r - c.r) < 0.012 and absf(p.g - c.g) < 0.012 and absf(p.b - c.b) < 0.012:
				return true
	return false


static func _test_words(t: Node) -> void:
	var line := Looks.describe(MINE, "Goliath")
	t.check(line == "a tall goliath, slate skin, a red braid, a long braided beard, freckles, a moss cloak", "looks: one plain line (%s)" % line)
	var plain := Looks.describe(Looks.default_for("Ann", "elf"), "Elf")
	t.check(plain.begins_with("an elf, ") and not "cloak" in plain and not "average" in plain, "looks: the defaults read short (%s)" % plain)
	t.check(Looks.sentence(MINE, "Goliath").begins_with("A tall goliath") and Looks.sentence(MINE, "Goliath").ends_with("."), "looks: as a sentence for the sheet")
	GameState.new_game(71, ["Ann"], 1, [{"class": "fighter", "species": "goliath", "looks": MINE}], "merehall")
	var p: Dictionary = GameState.summary_for_gm(GameState.player_order[0])["party"][0]
	t.check(str(p.get("looks")) == line, "the GM's STATE carries one plain line about the hero's look")
	t.check("`looks`" in FileAccess.get_file_as_string("res://data/prompts/gm_system.md"), "gm_system.md tells the GM about looks")


static func _test_picker(t: Node) -> void:
	var picker := LooksPicker.new()
	t.add_child(picker)
	picker.set_hero("orc", "fighter", 1, "Ann")
	t.check(picker.get_looks() == Looks.default_for("Ann", "orc"), "picker: starts from the hero's defaults")
	t.check(str(picker.options["skin"].get_item_metadata(0)) == Looks.species_skin("orc")[0]["id"] and "(Orc)" in picker.options["skin"].get_item_text(0),
		"picker: the species' own tones first, marked")
	t.check(picker.options["skin"].item_count == 12 + Looks.species_skin("orc").size() and picker.options["cloak"].item_count == 13, "picker: every choice is offered")
	picker.set_looks(MINE)
	t.check(picker.get_looks() == MINE and str(picker.options["hair"].get_item_metadata(picker.options["hair"].selected)) == "red", "picker: set_looks() shows them")
	t.check(str(picker.options["skin"].get_item_metadata(picker.options["skin"].selected)) == "stone_slate", "picker: another species' tone is still shown and kept")
	var got := []
	picker.looks_changed.connect(func(l): got.append(l))
	var o: OptionButton = picker.options["beard"]
	for i in o.item_count:
		if str(o.get_item_metadata(i)) == "stubble":
			o.select(i)
			o.item_selected.emit(i)
	t.check(picker.get_looks()["beard"] == "stubble" and got.size() == 1 and got[0]["beard"] == "stubble", "picker: picking a beard changes the looks and says so")
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	picker.randomize_looks(rng)
	t.check(Looks.problem(picker.get_looks()) == "" and got.size() == 2, "picker: Randomise gives known looks")
	picker.keep_looks()
	t.check(picker.get_looks() == MINE, "picker: Keep my looks goes back to the looks it was given")
	t.check(picker.preview.texture != null and picker.preview.texture == HeroLooks.token(picker.hero_for_preview()), "picker: the live doll shows the looks")
	t.check(not ("goliath" in picker.description.text.to_lower()) and "orc" in picker.description.text.to_lower(), "picker: the line under the doll (%s)" % picker.description.text)
	picker.set_ui_scale(1.5)
	t.check(picker.preview.custom_minimum_size.x > LooksPicker.PREVIEW_PX * 1.4, "picker: sizes follow the UI scale")
	picker.queue_free()
	await t.get_tree().process_frame


static func _test_creator(t: Node) -> void:
	var c := HeroCreator.new()
	t.add_child(c)
	var out := []
	c.done.connect(func(ch): out.append(ch))
	c.open({"class": "fighter", "species": "goliath", "looks": MINE})
	await t.get_tree().process_frame
	t.check(c.looks_picker.get_looks() == MINE and c.ancestry_box.visible and c.ancestry_option.item_count == 3, "creator: the looks card and a Goliath's Giant Ancestry")
	for i in c.ancestry_option.item_count:
		if str(c.ancestry_option.get_item_metadata(i)) == "hill_tumble":
			c.ancestry_option.select(i)
			c.ancestry_option.item_selected.emit(i)
	c._done()
	t.check(out.size() == 1 and out[0].get("looks") == MINE and out[0].get("ancestry") == "hill_tumble", "creator: Done hands back the looks and the ancestry (%s)" % str(out))
	c.open({"class": "wizard", "species": "elf"})
	t.check(not c.ancestry_box.visible and Looks.problem(c.looks_picker.get_looks()) == "", "creator: no ancestry for an Elf; default looks")
	c._quick()
	t.check(out.size() == 2 and out[1].has("looks"), "creator: Quick build keeps the looks")
	c.queue_free()
	await t.get_tree().process_frame


# --- 0.10.0 S2: the looks review ------------------------------------------------------------------

static func _test_review(t: Node) -> void:
	# the skin ramp: L* from light to deep in even steps, every neighbour apart
	var ls: Array = Looks.choices("skin").map(func(e): return Palette.to_lab(Color.html(e["color"])).x)
	var steps: Array = []
	for i in range(1, ls.size()):
		steps.append(float(ls[i - 1]) - float(ls[i]))
	var lo: float = steps.min()
	var hi: float = steps.max()
	t.check(lo > 0.0 and hi - lo <= 1.0, "skin ramp: L* falls in even steps (%.1f to %.1f)" % [lo, hi])
	t.check(float(ls[0]) <= 92.0 and float(ls[-1]) >= 18.0, "skin ramp: no tone so pale it reads as paper or so deep it vanishes on the floor (L* %.0f to %.0f)" % [ls[0], ls[-1]])
	var deep := Palette.to_lab(Color.html(Looks.choices("skin")[-1]["color"]))
	t.check(Vector2(deep.y, deep.z).length() >= 8.0, "skin ramp: the deepest tone keeps its warmth (chroma %.1f; a grey tone reads as ashen)" % Vector2(deep.y, deep.z).length())
	# every list the picker shows: neighbours at least 5 apart in CIEDE2000, any two at least 5
	var near: Array = []
	var lists := {"hair": Looks.choices("hair"), "mark": Looks.choices("mark"), "cloak": Looks.choices("cloak")}
	for sid in GameData.species:
		lists["skin " + sid] = Looks.choices("skin", sid)
	for name in lists:
		var cs: Array = (lists[name] as Array).filter(func(e): return e.has("color"))
		for i in cs.size():
			for j in range(i + 1, cs.size()):
				var d := Palette.delta_e(Color.html(cs[i]["color"]), Color.html(cs[j]["color"]))
				if d < 5.0:
					near.append("%s: %s / %s %.1f" % [name, cs[i]["id"], cs[j]["id"], d])
	t.check(near.is_empty(), "looks: every two choices of a list are 5 or more apart in CIEDE2000 (%s)" % str(near))
	# a cloak is never taken for another player's colour (the ring and badge show who is who)
	var close: Array = []
	for e in Looks.choices("cloak"):
		if e.has("color"):
			for i in 6:
				var d := Palette.delta_e(Color.html(e["color"]), Palette.HERO_SETS["default"][i])
				if d < 15.0:
					close.append("%s ~ hero %d (%.1f)" % [e["id"], i + 1, d])
	t.check(close.is_empty(), "looks: no cloak within 15 (CIEDE2000) of a player's colour (%s)" % str(close))
	# names: what the picker calls a tone
	t.check(Looks.entry("skin", "tone_01")["name"] == "very fair" and Looks.entry("skin", "tone_12")["name"] == "very deep" and Looks.entry("cloak", "sky")["name"] == "dusk blue",
		"looks: names follow what the swatches show (very fair to very deep; sky renamed dusk blue)")
	# marks show on every tone of the ramp
	var faint: Array = []
	for m in Looks.choices("mark"):
		if not m.has("color"):
			continue
		for e in Looks.choices("skin"):
			var skin := Color.html(e["color"])
			var c := HeroLooks.mark_tint(Color.html(m["color"]), skin)
			var dl := absf(Palette.to_lab(Color(c.r * 0.72, c.g * 0.72, c.b * 0.72)).x - Palette.to_lab(skin * 0.925).x)
			if dl < HeroLooks.MARK_CONTRAST - 0.5:
				faint.append("%s on %s (%.1f)" % [m["id"], e["id"], dl])
	t.check(faint.is_empty(), "looks: every mark stands %d in L* from every skin it can sit on (%s)" % [HeroLooks.MARK_CONTRAST, str(faint)])
	var fair_freckle := HeroLooks.mark_tint(Color.html(Looks.entry("mark", "freckles")["color"]), Color.html(Looks.entry("skin", "tone_01")["color"]))
	var deep_freckle := HeroLooks.mark_tint(Color.html(Looks.entry("mark", "freckles")["color"]), Color.html(Looks.entry("skin", "tone_12")["color"]))
	t.check(fair_freckle.v < deep_freckle.v and deep_freckle.s >= 0.35, "looks: freckles go darker on fair skin, lighter but still coloured on very deep skin")
	# black hair on very deep skin keeps a highlight; the eyes stay clear of every hair style
	HeroLooks.clear()
	var dark := {"species": "human", "class_id": "rogue", "color": 0, "looks": {"skin": "tone_12", "hair": "black", "hair_style": "cropped", "beard": "none", "mark": "none", "cloak": "player", "height": "average"}}
	var img := HeroLooks.image(dark)
	var black := Color.html(Looks.entry("hair", "black")["color"])
	var lit := 0
	for y in range(int(HeroLooks.TILE_RECT.position.y), int(HeroLooks.TILE_RECT.position.y) + 10):   # the head
		for x in HeroLooks.CANVAS:
			var p := img.get_pixel(x, y)
			if p.a > 0.9 and p.r > black.r + 0.2 and absf(p.r - p.g) < 0.06:
				lit += 1
	t.check(lit >= 3, "looks: black hair on very deep skin has its highlight (%d light pixels in the hair)" % lit)
	var hidden: Array = []
	for st in Looks.choices("hair_style"):
		var h := dark.duplicate(true)
		h["looks"]["hair_style"] = st["id"]
		h["looks"]["skin"] = "tone_06"
		var im := HeroLooks.image(h)
		var eye := im.get_pixel(int(HeroLooks.TILE_RECT.position.x) + 13, int(HeroLooks.TILE_RECT.position.y) + 9)   # the left eye's catchlight
		if eye.v < 0.8:
			hidden.append(st["id"])
	t.check(hidden.is_empty(), "looks: no hair style covers the eyes (%s)" % str(hidden))
	# the new species' dolls: a horns layer, a Dragonborn bald by default, scales named as scales
	for sid in ["dragonborn", "tiefling"]:
		t.check(not HeroLooks.art().textures("tokens/layers/body/" + sid).is_empty() and not HeroLooks.art().textures("tokens/layers/horns/" + sid).is_empty(),
			"looks: %s has its body and horns layers" % sid)
	t.check(HeroLooks._layer_id(["horns", "species", "skin"], {}, "elf", "fighter") == "", "looks: other folk draw no horns")
	t.check(Looks.default_for("Vrax", "dragonborn")["hair_style"] == "shaved" and str(Looks.default_for("Vrax", "dragonborn")["skin"]).begins_with("scale_"),
		"looks: a Dragonborn by default: scales, no hair")
	t.check(Looks.species_skin("tiefling").size() >= 5 and Looks.species_skin("dragonborn").size() == 10, "looks: Tiefling reds, purples and blues; ten Dragonborn scale colours")
	var words := Looks.describe({"skin": "scale_red", "hair": "auburn", "hair_style": "topknot", "beard": "none", "mark": "none", "cloak": "ash", "height": "average"}, "Dragonborn")
	t.check(words == "a dragonborn, red scales, an auburn topknot, an ash cloak", "looks: words read right (%s)" % words)
