class_name MenuTests
extends RefCounted
## Tests for 0.9.0 track T4, the menus (docs/ROADMAP.md 0.9.0 "Menus", DESIGN_NOTES 9.3): the
## play and host page (the live hero card, the world cards), the hero creator in steps, the
## settings in sections, the character sheet that fits 1280x720 and the pause menu. Every menu
## screen at 1280x720, 1280x800, 1600x900 and 1920x1080 and UI scales 0.75 to 2.0: nothing
## overlaps or leaves the window, no text under 12 px at scale 1 (9 px at 0.75); the sheet
## fits without scrolling at 1280x720 and scale 1; a hero made step by step is the hero the
## same choices always made; keyboard-only and pad-only walks through the creator reach Done.
## Run from test_main.gd: await MenuTests.run(self).

const SIZES := [Vector2(1280, 720), Vector2(1280, 800), Vector2(1600, 900), Vector2(1920, 1080)]
const SCALES := [0.75, 1.0, 1.25, 1.5, 2.0]
## Controls whose own rect is what the player sees (their children are part of them).
const WHOLE := ["Button", "OptionButton", "LineEdit", "SpinBox", "HSlider", "CheckBox", "ItemList", "ProgressBar", "TextureRect"]


static func run(t: Node) -> void:
	InputBindings.apply(null)
	_test_theme_looks(t)
	_test_world_cards(t)
	await _test_hero_card(t)
	await _test_same_build(t)
	await _test_creator_steps(t)
	await _test_layouts(t)
	await _test_sheet_fits(t)
	await _test_settings_sections(t)
	await _test_creator_by_keys(t)
	await _test_creator_by_pad(t)


# --- helpers ---------------------------------------------------------------------------------

static func _settle(t: Node) -> void:
	for i in 4:
		await t.get_tree().process_frame


static func _press(t: Node, key: Key) -> void:
	for down in [true, false]:
		var ev := InputEventKey.new()
		ev.keycode = key
		ev.physical_keycode = key
		ev.pressed = down
		Input.parse_input_event(ev)
		await t.get_tree().process_frame
	await _settle(t)


static func _pad(t: Node, button: JoyButton) -> void:
	for down in [true, false]:
		var ev := InputEventJoypadButton.new()
		ev.device = 0
		ev.button_index = button
		ev.pressed = down
		ev.pressure = 1.0 if down else 0.0
		Input.parse_input_event(ev)
		await t.get_tree().process_frame
	await _settle(t)


static func _focus(t: Node) -> Control:
	return t.get_viewport().gui_get_focus_owner()


## Every visible control in `root` the player sees as one thing (a label with words, a
## button, a field...), with its rect clipped to the scroll containers around it; one inside
## a button or a field is part of it. [[control, rect]]
static func visible_parts(root: Control) -> Array:
	var out: Array = []
	for n in root.find_children("*", "Control", true, false):
		var c := n as Control
		if not c.is_visible_in_tree():
			continue
		var whole := false
		for w in WHOLE:
			if c.is_class(w):
				whole = true
		var words: bool = (c is Label and c.text.strip_edges() != "") or (c is RichTextLabel and c.get_parsed_text().strip_edges() != "")
		if not whole and not words:
			continue
		if c is TextureRect and (c.texture == null or c.size.x * c.size.y >= root.size.x * root.size.y * 0.5):
			continue   # nothing, or a screen's background
		var inside := false
		var p := c.get_parent()
		while p != null and p != root:
			for w in WHOLE:
				if p.is_class(w) and not (p is TextureRect):
					inside = true
			p = p.get_parent()
		if inside:
			continue
		var r := c.get_global_rect()
		p = c.get_parent()
		while p != null and p is Control:
			if p is ScrollContainer:
				r = r.intersection((p as Control).get_global_rect())
			p = p.get_parent()
		if r.size.x < 1 or r.size.y < 1:
			continue
		out.append([c, r])
	return out


## Problems with what `root` shows in `area`: a part off the window, two parts on top of each
## other, words smaller than `min_px`.
static func layout_problems(root: Control, area: Rect2, min_px: int, where: String) -> Array:
	var bad: Array = []
	var parts := visible_parts(root)
	for pr in parts:
		var c: Control = pr[0]
		var r: Rect2 = pr[1]
		if r.grow(-1).position.x < area.position.x or r.grow(-1).position.y < area.position.y or r.grow(-1).end.x > area.end.x or r.grow(-1).end.y > area.end.y:
			bad.append("%s off the window at %s" % [_name(c), where])
		var px := _font_px(c)
		if px > 0 and px < min_px:
			bad.append("%s in %d px at %s" % [_name(c), px, where])
	for i in parts.size():
		for j in range(i + 1, parts.size()):
			var a: Control = parts[i][0]
			var b: Control = parts[j][0]
			if a.is_ancestor_of(b) or b.is_ancestor_of(a):
				continue
			var ra: Rect2 = parts[i][1].grow(-1.5)
			var rb: Rect2 = parts[j][1].grow(-1.5)
			if ra.size.x > 0 and ra.size.y > 0 and rb.size.x > 0 and rb.size.y > 0 and ra.intersects(rb):
				bad.append("%s overlaps %s at %s" % [_name(a), _name(b), where])
	return bad


static func _font_px(c: Control) -> int:
	if c is RichTextLabel:
		return c.get_theme_font_size("normal_font_size")
	if c is Label or c is Button or c is LineEdit:
		return c.get_theme_font_size("font_size")
	return 0


static func _name(c: Control) -> String:
	var text := str(c.get("text")) if "text" in c else ""
	return "%s '%s'" % [c.get_class(), text.left(24)]


static func _frame(t: Node, screen: Control, size: Vector2, scale: float) -> Control:
	var frame := Control.new()
	frame.size = size
	t.add_child(frame)
	frame.add_child(screen)
	screen.theme = UiTheme.build(scale)
	if screen.has_method("set_ui_scale"):
		screen.set_ui_scale(scale)
	return frame


## `v` with every list sorted (the order a list was picked in is not part of the hero).
static func _sorted(v: Variant) -> Variant:
	if typeof(v) == TYPE_DICTIONARY:
		var out := {}
		for k in v:
			out[k] = _sorted(v[k])
		return out
	if typeof(v) == TYPE_ARRAY:
		var a: Array = v.map(func(x): return _sorted(x))
		a.sort_custom(func(x, y): return str(x) < str(y))
		return a
	return v


static func _cfg() -> ConfigFile:
	return Settings.load_config("user://test_menus_missing.cfg")


# --- the pieces --------------------------------------------------------------------------------

## The theme's new looks: Choice cards and Step chips with a picked look of their own (a lighter
## wood and a candle edge), on panels the contrast test knows; Large buttons in the 20 px label style.
static func _test_theme_looks(t: Node) -> void:
	var th := UiTheme.build(1.0)
	var normal := th.get_stylebox("normal", "Choice") as StyleBoxFlat
	var on := th.get_stylebox("pressed", "Choice") as StyleBoxFlat
	t.check(normal.bg_color.is_equal_approx(UiTheme.PANELS["choice"]) and on.bg_color.is_equal_approx(UiTheme.PANELS["choice_on"])
		and on.border_color == UiTheme.CANDLE and on.border_width_top > normal.border_width_top,
		"menus: a picked card is lighter and edged in candle light (two cues), on the panels the contrast test checks")
	t.check(th.get_font_size("font_size", "Large") == UiTheme.size("label", 1.0) and th.get_font("font", "Large") == UiTheme.font("label")
		and th.get_font_size("font_size", "LargePrimary") == UiTheme.size("label", 1.0), "menus: Large buttons use the 20 px label style")
	var low: Array = []
	for style in ["body", "secondary", "caption", "label", "subheading"]:
		for panel in ["choice", "choice_on"]:
			if UiTheme.contrast(UiTheme.color(style), UiTheme.PANELS[panel]) < 4.5:
				low.append("%s on %s" % [style, panel])
	t.check(low.is_empty(), "menus: every style on a card reads 4.5:1 or more %s" % str(low))


## Each world's card has its name, a line of tone and what it is based on; Random and Classic too.
static func _test_world_cards(t: Node) -> void:
	var title := TitleScreen.new(_cfg())
	var ok := title.world_cards.has("random") and title.world_cards.has("")
	for id in GameData.settings:
		var w: WorldSetting = GameData.settings[id]
		var c: ChoiceCard = title.world_cards.get(id)
		ok = ok and c != null and c.title_label.text == w.name and c.lines.size() == 2 and c.lines[0].text.begins_with(w.tone[0])
		ok = ok and not w.sources.is_empty() and c.lines[1].text == "Based on %s" % w.sources[0]["title"] and c.tooltip_text == w.blurb
	t.check(ok, "play page: a card per world (its name, tone, 'Based on' its first source, its blurb in the tooltip), Random and Classic")
	title.select_world("spindlefell")
	t.check(title.world_choice() == "spindlefell" and title.world_cards["spindlefell"].button_pressed and not title.world_cards["random"].button_pressed, "play page: picking a world shows it picked")
	title.select_world("classic")
	t.check(title.world_choice() == "", "play page: Classic is the plain dungeon ('')")
	title.select_world("atlantis")
	t.check(title.world_choice() == "random", "play page: an unknown world is Random")
	title.world_cards["merehall"].button_pressed = true   # a click
	t.check(title.world_choice() == "merehall" and not title.world_cards["random"].button_pressed, "play page: a click on a card picks it, one at a time")
	title.free()


## The play page's hero card is live: what select_choice() picks, the doll, the numbers, the
## part buttons; a part button opens the creator on its step.
static func _test_hero_card(t: Node) -> void:
	var title := TitleScreen.new(_cfg())
	var frame := _frame(t, title, Vector2(1280, 720), 1.0)
	title.show_sub("play")
	title.name_edit.text = "Mara"
	var looks := {"skin": "orc_moss", "hair": "black", "hair_style": "topknot", "beard": "none", "mark": "tattoo", "cloak": "player", "height": "average"}
	title.select_choice({"class": "cleric", "species": "orc", "background": "acolyte", "looks": looks})
	await _settle(t)
	var b := Character.build(title.my_choice())
	var card: HeroCard = title.hero_view
	t.check(card.name_label.text == "Mara" and "Orc Cleric" in card.title_line.text and "Acolyte" in card.title_line.text
		and card.numbers["hp"].text == str(b["hp"]) and card.numbers["ac"].text == str(b["ac"]), "hero card: name, species, class, background, HP and AC from the build")
	t.check(card.doll.texture == HeroLooks.token({"looks": looks, "species": "orc", "class_id": "cleric", "color": 0, "name": "Mara"}), "hero card: the paper doll in the hero's looks")
	t.check(title.part_buttons["species"].text.contains("Orc") and title.part_buttons["class"].text.contains("Cleric") and title.part_buttons["background"].text.contains("Acolyte"),
		"hero card: a button per part names it")
	title.part_buttons["class"].pressed.emit()
	await _settle(t)
	t.check(title.creator.visible and title.creator.step_id() == "class" and title.creator.class_cards["cleric"].button_pressed, "hero card: Class opens the creator on the Class step, the Cleric picked")
	title.creator.close()
	await _settle(t)
	t.check(_focus(t) == title.part_buttons["class"], "hero card: Cancel brings the focus back to the button that opened it")
	frame.queue_free()
	await _settle(t)


## A hero made by hand step by step, card by card and button by button, is exactly the hero the
## same choices always made (Character.choice() of the raw choice, as a friend's hello is built).
static func _test_same_build(t: Node) -> void:
	var c := HeroCreator.new()
	var frame := _frame(t, c, Vector2(1280, 720), 1.0)
	var cases := [
		{"species": "dwarf", "class": "fighter", "background": "soldier", "method": "pointbuy", "steps": {"str": -2, "dex": 1}, "skills": ["perception"], "equipment": "b"},
		{"species": "goliath", "class": "rogue", "background": "criminal", "method": "array", "steps": {"cha": 1}, "skills": ["insight", "acrobatics"], "ancestry": "fire_burn"},
		{"species": "human", "class": "wizard", "background": "sage", "method": "", "skills": ["insight"], "feat": "alert"},
		{"species": "orc", "class": "cleric", "background": "acolyte", "method": "pointbuy", "steps": {"wis": -1, "con": 1}, "skills": []},
	]
	var bad: Array = []
	for case in cases:
		c.open({"class": "fighter", "species": "human", "background": "soldier"})
		c.show_step(HeroCreator._index("species"))
		c.species_cards[case["species"]].button_pressed = true
		c.show_step(HeroCreator._index("class"))
		c.class_cards[case["class"]].button_pressed = true
		c.show_step(HeroCreator._index("background"))
		c.background_cards[case["background"]].button_pressed = true
		if case.has("ancestry"):
			for i in c.ancestry_option.item_count:
				if str(c.ancestry_option.get_item_metadata(i)) == case["ancestry"]:
					c.ancestry_option.select(i)
					c.ancestry_option.item_selected.emit(i)
		c.show_step(HeroCreator._index("abilities"))
		if case["method"] != "":
			c.method_buttons[case["method"]].button_pressed = true
		var expect_scores: Dictionary = Character.base_scores(c.current).duplicate()
		for a in case.get("steps", {}):
			var by := int(case["steps"][a])
			for k in absi(by):
				var to := c.next_score(a, signi(by))
				if case["method"] == "array":   # the array swaps with whoever had that score
					for o in expect_scores:
						if o != a and int(expect_scores[o]) == to:
							expect_scores[o] = expect_scores[a]
				expect_scores[a] = to
				(c.plus_buttons[a] if by > 0 else c.minus_buttons[a]).pressed.emit()
		c.show_step(HeroCreator._index("skills"))
		for s in case["skills"]:
			if c.skill_checks.has(s) and not c.skill_checks[s].disabled:
				c.skill_checks[s].button_pressed = true
		if case.has("feat") and c.feat_option:
			for i in c.feat_option.item_count:
				if str(c.feat_option.get_item_metadata(i)) == case["feat"]:
					c.feat_option.select(i)
					c.feat_option.item_selected.emit(i)
		if case.has("equipment"):
			for i in c.equipment_option.item_count:
				if str(c.equipment_option.get_item_metadata(i)) == case["equipment"]:
					c.equipment_option.select(i)
					c.equipment_option.item_selected.emit(i)
		var raw := {"class": case["class"], "species": case["species"], "background": case["background"],
			"skills": case["skills"].filter(func(s): return s in GameData.classes[case["class"]].skill_choices and not s in GameData.backgrounds[case["background"]].skills)}
		if case["method"] != "":
			raw["method"] = case["method"]
			raw["scores"] = expect_scores
		for k in ["ancestry", "feat", "equipment"]:
			if case.has(k):
				raw[k] = case[k]
		var want := Character.choice(raw)
		var out := []
		c.done.connect(func(ch): out.append(ch), CONNECT_ONE_SHOT)
		c._done()
		var got: Dictionary = out[0].duplicate()
		got.erase("looks")
		# the same hero: the same build, and the same choices (lists in any order; the spells
		# the creator lists are the class's own picks, which the build fills in alike)
		var bg := Character.build(got)
		var bw := Character.build(want)
		bg.erase("choice")   # the hand-picked choice itself, which the comparison below checks
		bw.erase("choice")
		var same: bool = _sorted(bg) == _sorted(bw)
		for k in want:
			var a = got.get(k)
			var b = want[k]
			if typeof(a) == TYPE_ARRAY and typeof(b) == TYPE_ARRAY:
				a = a.duplicate()
				a.sort()
				b = b.duplicate()
				b.sort()
			same = same and a == b
		for k in got:
			same = same and (want.has(k) or k in ["cantrips", "spellbook", "spells"])
		if not same:
			bad.append("%s %s: %s vs %s" % [case["species"], case["class"], got, want])
	t.check(bad.is_empty(), "creator: a hero made step by step is the hero the same choices make (%s)" % str(bad))
	frame.queue_free()
	await _settle(t)


## The steps: the order, Next and Back, a click on a step, Spells skipped (and dimmed) for a
## class without spells, the hero card live on every step, Quick build and Done on every step.
static func _test_creator_steps(t: Node) -> void:
	var c := HeroCreator.new()
	var frame := _frame(t, c, Vector2(1280, 720), 1.0)
	c.open({"class": "fighter", "species": "human", "background": "soldier"})
	await _settle(t)
	var ids: Array = HeroCreator.STEPS.map(func(s): return s[0])
	t.check(ids == ["looks", "species", "class", "background", "abilities", "skills", "spells", "done"], "creator: the steps in order (%s)" % str(ids))
	var seen: Array = [c.step_id()]
	for i in 10:
		c.next_button.pressed.emit()
		if seen.back() != c.step_id():
			seen.append(c.step_id())
	t.check(seen == ["looks", "species", "class", "background", "abilities", "skills", "done"] and not c.next_button.visible,
		"creator: Next walks the steps; a Fighter has no Spells step (%s)" % str(seen))
	t.check(c.step_buttons[HeroCreator._index("spells")].disabled and c.done_button.theme_type_variation == "LargePrimary", "creator: Spells is dimmed for a Fighter; on the last step Done stands out")
	c.back_button.pressed.emit()
	t.check(c.step_id() == "skills", "creator: Back goes to the step before")
	c.step_buttons[HeroCreator._index("species")].pressed.emit()
	t.check(c.step_id() == "species" and c.step_buttons[1].button_pressed and not c.step_buttons[0].button_pressed, "creator: a click on a step goes there and marks it")
	c.species_cards["gnome"].button_pressed = true
	t.check(c.current["species"] == "gnome" and "Gnome" in c.hero_card.title_line.text and not c.ancestry_box.visible, "creator: a species card picks it; the hero card follows at once")
	c.species_cards["goliath"].button_pressed = true
	t.check(c.ancestry_box.visible and c.ancestry_option.item_count == SpeciesTraits.ancestry_choices("goliath").size(), "creator: a Goliath's Giant Ancestry sits on the Species step")
	c.class_cards["wizard"].button_pressed = true
	t.check(c.current["class"] == "wizard" and c.current["species"] == "goliath" and c.current["background"] == "soldier" and c.step_open(HeroCreator._index("spells")),
		"creator: a new class keeps the species and background, and a Wizard has a Spells step")
	for id in ["looks", "species", "class", "background", "abilities", "skills", "spells", "done"]:
		c.show_step(HeroCreator._index(id))
		if not (c.quick_button.is_visible_in_tree() and c.done_button.is_visible_in_tree() and c.hero_card.is_visible_in_tree()):
			t.check(false, "creator: Quick build, Done and the hero card on the %s step" % id)
	c.show_step(HeroCreator._index("looks"))
	var o: OptionButton = c.looks_picker.options["hair"]
	for i in o.item_count:
		if str(o.get_item_metadata(i)) == "white":
			o.select(i)
			o.item_selected.emit(i)
	t.check(c.hero_card.doll.texture == HeroLooks.token({"looks": c.looks_picker.get_looks(), "species": "goliath", "class_id": "wizard", "color": 0, "name": ""}),
		"creator: a new hair colour shows on the hero card's doll at once")
	var out := []
	c.done.connect(func(ch): out.append(ch))
	c.quick_button.pressed.emit()
	t.check(out.size() == 1 and out[0]["class"] == "wizard" and out[0]["species"] == "goliath" and out[0]["looks"]["hair"] == "white" and not Character.is_custom(out[0]),
		"creator: Quick build keeps the species, class, background and looks, the rest suggested")
	frame.queue_free()
	await _settle(t)


## Every menu screen at every size and UI scale: on the window, nothing on top of anything
## else, no words under 12 px at scale 1 (9 px at 0.75).
static func _test_layouts(t: Node) -> void:
	var bad: Array = []
	GameState.new_game(91, ["Bartholomew Underhill the Unready", "Ann"], 1, [{"class": "wizard", "species": "goliath"}, {"class": "rogue"}], "hollow_hill")
	for size in SIZES:
		for scale in SCALES:
			var area := Rect2(Vector2.ZERO, size)
			var min_px := UiTheme.MIN_PX_SMALLEST if scale < 1.0 else roundi(UiTheme.MIN_PX * scale) - 1
			var where := "%dx%d x%.2f" % [size.x, size.y, scale]
			var cfg := _cfg()
			var title := TitleScreen.new(cfg)
			var frame := _frame(t, title, size, scale)
			title.select_choice({"class": "rogue", "species": "human", "background": "criminal"})
			title.show_main()
			await _settle(t)
			bad.append_array(layout_problems(title, area, min_px, "title " + where))
			for mode in ["play", "host", "join"]:
				title.show_sub(mode)
				await _settle(t)
				bad.append_array(layout_problems(title, area, min_px, "%s %s" % [mode, where]))
			title.show_sub("play")
			title.open_creator()
			for i in HeroCreator.STEPS.size():
				title.creator.show_step(i)
				await _settle(t)
				bad.append_array(layout_problems(title.creator, area, min_px, "creator %s %s" % [title.creator.step_id(), where]))
			title.creator.close()
			var settings := SettingsScreen.new(cfg)
			frame.add_child(settings)
			settings.theme = title.theme
			settings.set_ui_scale(scale)
			settings.open(false)
			for pair in SettingsScreen.SECTIONS:
				settings.show_section(pair[0], false)
				await _settle(t)
				bad.append_array(layout_problems(settings, area, min_px, "settings %s %s" % [pair[0], where]))
			settings.close()
			var sheet := CharSheet.new()
			frame.add_child(sheet)
			sheet.theme = title.theme
			sheet.set_ui_scale(scale)
			sheet.open(GameState.player_order[0])
			await _settle(t)
			bad.append_array(layout_problems(sheet, area, min_px, "sheet " + where))
			for l in sheet.strip.find_children("*", "Label", true, false):   # the tiles' numbers are never cut
				if l.get_theme_font(&"font").get_string_size(l.text, HORIZONTAL_ALIGNMENT_LEFT, -1, l.get_theme_font_size(&"font_size")).x > l.size.x + 1.0:
					bad.append("sheet tile '%s' cut at %s" % [l.text, where])
			sheet.close()
			var pause := PauseMenu.new()
			frame.add_child(pause)
			pause.theme = title.theme
			pause.set_ui_scale(scale)
			pause.open("Hosting: 2 friends at the table", "Leave and close the table?")
			await _settle(t)
			bad.append_array(layout_problems(pause, area, min_px, "pause " + where))
			pause._on_leave()
			await _settle(t)
			bad.append_array(layout_problems(pause, area, min_px, "pause-leave " + where))
			frame.queue_free()
	t.check(bad.is_empty(), "menus: every screen at 1280x720 to 1920x1080 and scales 0.75-2.0: on the window, nothing overlaps, no text under 12 px (9 at 0.75) (%d: %s)" % [bad.size(), str(bad.slice(0, 8))])


## The sheet fits 1280x720 at UI scale 1 without scrolling, for every class at level 5 with two
## conditions, potions and a resistance; XP, potions and features are on it.
static func _test_sheet_fits(t: Node) -> void:
	var bad: Array = []
	for cls in GameData.classes:
		for sp in ["human", "goliath", "dwarf"]:
			GameState.new_game(92, ["Bartholomew Underhill the Unready"], 1, [{"class": cls, "species": sp}], "hollow_hill")
			var id: String = GameState.player_order[0]
			var h: Dictionary = GameState.players[id]
			h.merge(Character.level_state(h), false)
			while int(h["level"]) < 5:
				h["xp"] = Character.xp_for_level(int(h["level"]) + 1)
				Character.level_up(h)
			for cond in ["poisoned", "prone"]:
				Conditions.apply(GameState, h, cond, {}, {"until": "rounds", "rounds": 3})
			var sheet := CharSheet.new()
			var frame := _frame(t, sheet, Vector2(1280, 720), 1.0)
			sheet.open(id)
			await _settle(t)
			var room := sheet.scroll.get_global_rect()
			var content := sheet.body.get_combined_minimum_size()
			if content.y > room.size.y + 0.5 or sheet.scroll.get_v_scroll_bar().visible:
				bad.append("%s %s: %d px of %d" % [sp, cls, content.y, room.size.y])
			var shown := " ".join(visible_parts(sheet).map(func(p): return str(p[0].get("text")) if "text" in p[0] else ""))
			if not ("XP" in sheet.xp_label.text and sheet.xp_bar.is_visible_in_tree() and "Poisoned" in sheet.status_label.text):
				bad.append("%s %s: no XP bar or conditions" % [sp, cls])
			for f in sheet.model(h)["features"]:
				if not str(f).get_slice(":", 0) in shown:
					bad.append("%s %s: feature %s not shown" % [sp, cls, str(f).get_slice(":", 0)])
			if not sheet.use_buttons.any(func(b): return b.text == "Use"):
				bad.append("%s %s: no potion with Use" % [sp, cls])
			frame.queue_free()
			await t.get_tree().process_frame
	t.check(bad.is_empty(), "sheet: fits 1280x720 at scale 1 without scrolling, every class at level 5, with XP, conditions, features and potions (%s)" % str(bad.slice(0, 6)))


## Sections: each has its page; every option has its one-line description (one line at
## 1280x720); the column shows a section as the focus moves along it; LB/RB step through.
static func _test_settings_sections(t: Node) -> void:
	var cfg := _cfg()
	var st := SettingsScreen.new(cfg)
	var frame := _frame(t, st, Vector2(1280, 720), 1.0)
	st.open(false)
	await _settle(t)
	t.check(st.pages.size() == SettingsScreen.SECTIONS.size() and st.section_buttons.size() == st.pages.size() and _focus(t) == st.section_buttons["gm"],
		"settings: a page per section, the column focused on Game master")
	var long: Array = []
	for pair in SettingsScreen.SECTIONS:
		st.show_section(pair[0], false)
		await _settle(t)
		for l in st.descriptions:
			if l.is_visible_in_tree() and l.text != "" and l.get_line_count() > 1:
				long.append(l.text.left(40))
	t.check(long.is_empty(), "settings: every option's description is one line at 1280x720 (%s)" % str(long))
	var homes := {"provider_option": "gm", "privacy_label": "privacy", "scale_slider": "display", "font_option": "display", "show_fps_check": "display",
		"reduce_motion_check": "access", "colours_option": "access", "hints_check": "access", "rebind_button": "controls", "click_to_move_check": "controls", "port_spin": "network"}
	var wrong: Array = []
	for field in homes:
		var c: Control = st.get(field)
		if not st.pages[homes[field]].is_ancestor_of(c):
			wrong.append(field)
	t.check(wrong.is_empty() and st.pages["sound"].is_ancestor_of(st.volume_sliders["ui"]), "settings: each option in its section (%s)" % str(wrong))
	st.section_buttons["gm"].grab_focus()
	await _press(t, KEY_DOWN)
	t.check(st.section == "privacy" and st.pages["privacy"].visible and not st.pages["gm"].visible, "settings: Down the column shows the next section")
	await _pad(t, JOY_BUTTON_RIGHT_SHOULDER)
	t.check(st.section == "display" and _focus(t) == st.section_buttons["display"], "settings: RB steps to the next section")
	await _pad(t, JOY_BUTTON_LEFT_SHOULDER)
	await _pad(t, JOY_BUTTON_LEFT_SHOULDER)
	t.check(st.section == "gm", "settings: LB steps back")
	frame.queue_free()
	await _settle(t)


## The real main scene by keys only: Play -> Make your hero -> every step by Down/Right/Enter
## (a species and a class picked by keys) -> Done -> Begin the delve with that hero.
static func _test_creator_by_keys(t: Node) -> void:
	var main: Node = load("res://scenes/main.tscn").instantiate()
	main.set("save_choices", false)
	t.add_child(main)
	await _settle(t)
	main.title.show_sub("play")
	main.title.select_choice({"class": "fighter", "species": "human", "background": "soldier"})
	main.title.focus_first([main.title.customize_button])
	await _settle(t)
	await _press(t, KEY_ENTER)
	var c: HeroCreator = main.title.creator
	t.check(c.visible and c.step_id() == "looks", "keys: Enter on Make your hero opens the creator on Looks")
	var visited: Array = [c.step_id()]
	var picked := {}
	for guard in 12:
		if c.step_id() == "species" and not picked.has("species"):
			t.check(_focus(t) == c.species_cards["human"], "keys: on Species the picked card has the focus")
			await _press(t, KEY_RIGHT)
			await _press(t, KEY_ENTER)
			picked["species"] = c.current["species"]
		if c.step_id() == "class" and not picked.has("class"):
			await _press(t, KEY_RIGHT)
			await _press(t, KEY_ENTER)
			picked["class"] = c.current["class"]
		if c.step_id() == "done":
			break
		if not await _keys_to(t, c, c.next_button):
			break
		var was := c.step_id()
		await _press(t, KEY_ENTER)
		if c.step_id() != was:
			visited.append(c.step_id())
	t.check(c.step_id() == "done" and visited.size() >= 7, "keys: Down, Right and Enter reach every step up to Done (%s)" % str(visited))
	t.check(picked.get("species", "human") != "human" and picked.get("class", "fighter") != "fighter", "keys: a species and a class picked by Right and Enter (%s)" % str(picked))
	var want: Dictionary = c.current.duplicate(true)
	await _keys_to(t, c, c.done_button)
	await _press(t, KEY_ENTER)
	t.check(not c.visible and main.title.my_choice() == Character.choice(want), "keys: Enter on Done keeps that hero")
	main.title.start_button.grab_focus()
	await _settle(t)
	await _press(t, KEY_ENTER)
	var hero: Dictionary = GameState.players[GameState.player_order[0]] if not GameState.player_order.is_empty() else {}
	t.check(main.in_game and str(hero.get("species", "")) == str(want["species"]) and str(hero.get("class_id", "")) == str(want["class"]), "keys: the game's hero is the one made by keys")
	Net.leave()
	main.queue_free()
	await _settle(t)


## Moves the focus by arrow keys to `target` in the creator's footer (Down out of the page,
## then Right or Left along the footer). True when it got there.
static func _keys_to(t: Node, c: HeroCreator, target: Button) -> bool:
	var footer := [c.quick_button, c.back_button, c.next_button, c.done_button]
	for i in 40:
		var f := _focus(t)
		if f == target:
			return true
		if f in footer:
			await _press(t, KEY_RIGHT if footer.find(f) < footer.find(target) else KEY_LEFT)
		else:
			await _press(t, KEY_DOWN)
	return _focus(t) == target


## A pad only: the D-pad and A through the creator, RB and LB between steps, B to cancel.
static func _test_creator_by_pad(t: Node) -> void:
	var main: Node = load("res://scenes/main.tscn").instantiate()
	main.set("save_choices", false)
	t.add_child(main)
	await _settle(t)
	main.title.show_main()
	main.title.continue_button.visible = false
	main.title.focus_first([main.title.play_button])
	await _settle(t)
	await _pad(t, JOY_BUTTON_A)
	t.check(main.title.mode == "play", "pad: A on Play here opens the play page")
	main.title.focus_first([main.title.customize_button])
	await _settle(t)
	await _pad(t, JOY_BUTTON_A)
	var c: HeroCreator = main.title.creator
	t.check(c.visible and c.step_id() == "looks", "pad: A on Make your hero opens the creator")
	await _pad(t, JOY_BUTTON_B)
	t.check(not c.visible and main.title.mode == "play", "pad: B cancels the creator, back on the hero card")
	main.title.focus_first([main.title.customize_button])
	await _settle(t)
	await _pad(t, JOY_BUTTON_A)
	await _pad(t, JOY_BUTTON_RIGHT_SHOULDER)
	t.check(c.step_id() == "species" and _focus(t) is ChoiceCard, "pad: RB to Species, a card focused")
	await _pad(t, JOY_BUTTON_DPAD_DOWN)
	await _pad(t, JOY_BUTTON_A)
	var sp := str(c.current["species"])
	t.check(sp != "human", "pad: the D-pad and A pick another species (%s)" % sp)
	await _pad(t, JOY_BUTTON_RIGHT_SHOULDER)
	await _pad(t, JOY_BUTTON_LEFT_SHOULDER)
	t.check(c.step_id() == "species", "pad: LB goes back a step")
	var steps: Array = [c.step_id()]
	for i in 10:
		await _pad(t, JOY_BUTTON_RIGHT_SHOULDER)
		if steps.back() != c.step_id():
			steps.append(c.step_id())
	t.check(c.step_id() == "done", "pad: RB walks to Done (%s)" % str(steps))
	var want: Dictionary = c.current.duplicate(true)
	for i in 30:   # D-pad to the Done button
		if _focus(t) == c.done_button:
			break
		var f := _focus(t)
		await _pad(t, JOY_BUTTON_DPAD_RIGHT if f in [c.quick_button, c.back_button, c.next_button] else JOY_BUTTON_DPAD_DOWN)
	t.check(_focus(t) == c.done_button, "pad: the D-pad reaches Done")
	await _pad(t, JOY_BUTTON_A)
	t.check(not c.visible and main.title.my_choice() == Character.choice(want) and main.title.my_choice()["species"] == sp, "pad: A on Done keeps the hero")
	Glyphs._set_device("keyboard", Glyphs.pad_family)   # the keyboard again, as a key press would
	Net.leave()
	main.queue_free()
	await _settle(t)
