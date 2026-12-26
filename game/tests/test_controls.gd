class_name ControlsTests
extends RefCounted
## Tests for controls and colour (roadmap 0.7.0 T4; docs/INPUT.md): the colour-blind-safe
## palette (Okabe-Ito heroes and states stay apart under simulated protanopia, deuteranopia and
## tritanopia, CIEDE2000 of 10 or more, each with a second cue), button pictures (pad families,
## labels, drawn stand-ins for every binding, tagged text, the device that was used last, the
## help line that shows only what you can do now), the rebinding model (bind, conflicts with
## swap and clear, reset one and all, the settings.cfg round trip, events back to bindings), the
## rebinding screen at every window size and UI scale, and the whole screen driven by pad
## events alone. Run from test_main.gd: await ControlsTests.run(self).

const SIMS := ["", "protanopia", "deuteranopia", "tritanopia"]


static func run(t: Node) -> void:
	_test_ciede2000(t)
	_test_simulation(t)
	_test_palette_heroes(t)
	_test_palette_states(t)
	_test_glyph_families(t)
	_test_glyph_pictures(t)
	_test_tagged_text(t)
	_test_device_follows_input(t)
	_test_help_line(t)
	_test_rebind_model(t)
	_test_rebind_roundtrip(t)
	_test_event_to_binding(t)
	await _test_rebind_layout(t)
	await _test_rebind_by_pad(t)
	await _test_rebind_keyboard_and_mouse(t)
	InputBindings.apply(null)
	Glyphs._set_device("keyboard", "xbox")
	Glyphs.override = "auto"
	Palette.set_mode("default")


## Sharma, Wu and Dalal (2005), Table 1: the published CIEDE2000 test pairs.
static func _test_ciede2000(t: Node) -> void:
	var pairs := [
		[Vector3(50, 2.6772, -79.7751), Vector3(50, 0, -82.7485), 2.0425],
		[Vector3(50, 3.1571, -77.2803), Vector3(50, 0, -82.7485), 2.8615],
		[Vector3(50, 2.8361, -74.0200), Vector3(50, 0, -82.7485), 3.4412],
		[Vector3(50, 0, 0), Vector3(50, -1, 2), 2.3669],
		[Vector3(50, 2.5, 0), Vector3(73, 25, -18), 27.1492],
		[Vector3(60.2574, -34.0099, 36.2677), Vector3(60.4626, -34.1751, 39.4387), 1.2644],
		[Vector3(22.7233, 20.0904, -46.6940), Vector3(23.0331, 14.9730, -42.5619), 2.0373],
	]
	var bad: Array = []
	for p in pairs:
		var d := Palette.ciede2000(p[0], p[1])
		var back := Palette.ciede2000(p[1], p[0])
		if absf(d - float(p[2])) > 0.0005 or absf(d - back) > 0.0001:
			bad.append("%s %s: %.4f (want %.4f)" % [p[0], p[1], d, p[2]])
	t.check(bad.is_empty(), "CIEDE2000 matches Sharma's published test pairs, both ways %s" % str(bad))
	var lab := Palette.to_lab(Color.WHITE)
	t.check(absf(lab.x - 100.0) < 0.01 and absf(lab.y) < 0.01 and absf(lab.z) < 0.01, "white is L*a*b* (100, 0, 0) (%s)" % lab)
	t.check(Palette.delta_e(Palette.SKY_BLUE, Palette.SKY_BLUE) < 0.0001, "a colour is 0 from itself")


static func _test_simulation(t: Node) -> void:
	for kind in SIMS:
		var w := Palette.simulate(Color.WHITE, kind)
		var k := Palette.simulate(Color.BLACK, kind)
		t.check(absf(w.r - 1) < 0.01 and absf(w.g - 1) < 0.01 and absf(w.b - 1) < 0.01 and k.r < 0.01 and k.g < 0.01 and k.b < 0.01,
			"%s keeps white white and black black" % (kind if kind != "" else "normal vision"))
	# red and green, the classic confusion, fall together for the red-green deficiencies
	var rg := Palette.delta_e(Color("d62728"), Color("2ca02c"))
	t.check(Palette.delta_e(Color("d62728"), Color("2ca02c"), "deuteranopia") < rg * 0.6 and Palette.delta_e(Color("d62728"), Color("2ca02c"), "protanopia") < rg * 0.6,
		"the simulation confuses red and green under deuteranopia and protanopia, as it should")
	t.check(Palette.delta_e(Color("1f77b4"), Color("2ca02c"), "tritanopia") < Palette.delta_e(Color("1f77b4"), Color("2ca02c")),
		"and brings blue and green together under tritanopia")
	t.check(Palette.simulate(Color(0.2, 0.4, 0.6, 0.5), "protanopia").a == 0.5, "the simulation keeps alpha")


## The pass criterion: every pair of the six hero colours stays apart (CIEDE2000 >= 10) under
## normal vision and the three simulations, in every colour-vision set, and each has its badge.
static func _test_palette_heroes(t: Node) -> void:
	var bad: Array = []
	for m in Palette.MODES:
		var set: Array = Palette.heroes(m[0])
		if set.size() != 6:
			bad.append("%s has %d colours" % [m[0], set.size()])
			continue
		for kind in SIMS:
			var close := Palette.closest_pair(set, kind)
			if float(close[0]) < 10.0:
				bad.append("%s under %s: heroes %d and %d are %.1f apart" % [m[0], kind if kind != "" else "normal", close[1] + 1, close[2] + 1, close[0]])
			for i in set.size():
				var d := Palette.delta_e(set[i], Palette.FLOOR, kind)
				if d < 20.0:
					bad.append("%s under %s: hero %d is only %.1f from the floor" % [m[0], kind, i + 1, d])
	t.check(bad.is_empty(), "the six hero colours stay apart (CIEDE2000 >= 10) under protanopia, deuteranopia and tritanopia in every set, and stand out from the floor %s" % str(bad))
	for m in Palette.MODES:
		if m[0] == "default":
			continue
		var target: String = m[0]
		var own := float(Palette.closest_pair(Palette.heroes(target), target)[0])
		var base := float(Palette.closest_pair(Palette.heroes("default"), target)[0])
		t.check(own > base, "the %s set spreads the heroes further for %s than the default (%.1f > %.1f)" % [target, target, own, base])
	var badges := {}
	for i in 6:
		badges[Palette.hero_badge(i)] = true
	t.check(badges.size() == 6 and badges.has("1") and badges.has("6") and Palette.hero_badge(6) == "1", "each hero has its own number badge, 1 to 6")
	t.check(Palette.SECOND_CUE.has("hero"), "the heroes' second cue is written down")
	t.check(Palette.HERO_SETS["default"].all(func(c): return Palette.OKABE_ITO.has(c)), "the default heroes are Okabe-Ito colours")
	var cfg := ConfigFile.new()
	cfg.set_value("ui", "colours", "tritanopia")
	Palette.apply(cfg)
	t.check(Palette.mode == "tritanopia" and Palette.hero(0) == Palette.HERO_SETS["tritanopia"][0] and Palette.hero(7) == Palette.HERO_SETS["tritanopia"][1], "[ui] colours picks the set; hero numbers wrap")
	cfg.set_value("ui", "colours", "rainbow")
	Palette.apply(cfg)
	t.check(Palette.mode == "default", "an unknown colour set falls back to the default")
	t.check(Palette.ink_on(Palette.YELLOW) != Palette.ink_on(Palette.BLUE), "badge numbers are dark on light colours and light on dark ones")


static func _test_palette_states(t: Node) -> void:
	var bad: Array = []
	for pair in Palette.PAIRS:
		for kind in SIMS:
			var d := Palette.delta_e(Palette.state(pair[0]), Palette.state(pair[1]), kind)
			if d < 10.0:
				bad.append("%s/%s under %s: %.1f" % [pair[0], pair[1], kind, d])
		if str(pair[2]).length() < 10:
			bad.append("%s/%s has no second cue" % [pair[0], pair[1]])
		for name in [pair[0], pair[1]]:
			if not Palette.SECOND_CUE.has(name) or Palette.state(name) == Color.MAGENTA:
				bad.append("%s: no colour or no cue" % name)
	t.check(bad.is_empty(), "every pair of states a player must tell apart stays apart under the three simulations and has a second cue %s" % str(bad))
	t.check(Presenter.HIT_COLOR == Palette.HIT and Presenter.HEAL_COLOR == Palette.HEAL and Presenter.MISS_COLOR == Palette.MISS, "the presenter's hit, heal and miss colours come from the palette")
	var theme := UiTheme.build(1.0)
	t.check((theme.get_stylebox("fill", "ProgressBar") as StyleBoxFlat).bg_color == Palette.HP, "HP bars use the palette's HP colour")


static func _test_glyph_families(t: Node) -> void:
	var names := {"Xbox Series X Controller": "xbox", "XInput Controller": "xbox", "PS5 Controller": "playstation",
		"DualSense Wireless Controller": "playstation", "Sony Interactive Entertainment Wireless Controller": "playstation",
		"PS4 Controller": "playstation", "Nintendo Switch Pro Controller": "switch", "Joy-Con (L/R)": "switch",
		"Steam Deck Controller": "steamdeck", "Steam Virtual Gamepad": "xbox", "": "xbox", "8BitDo SN30 Pro": "xbox"}
	var bad: Array = []
	for n in names:
		if Glyphs.family_for_name(n) != names[n]:
			bad.append("%s -> %s" % [n, Glyphs.family_for_name(n)])
	t.check(bad.is_empty(), "pads are told apart by name %s" % str(bad))
	t.check(Glyphs.label("joy_button:a", "xbox") == "A" and Glyphs.label("joy_button:a", "playstation") == "Cross"
		and Glyphs.label("joy_button:a", "switch") == "B" and Glyphs.label("joy_button:b", "switch") == "A",
		"the bottom face button is A on Xbox, Cross on PlayStation, B on a Switch (Godot's buttons are by position)")
	t.check(Glyphs.label("joy_button:left_shoulder", "playstation") == "L1" and Glyphs.label("joy_axis:right_trigger+", "switch") == "ZR"
		and Glyphs.label("joy_axis:left_trigger+", "xbox") == "LT" and Glyphs.label("joy_button:start", "steamdeck") == "Menu",
		"shoulders, triggers and menu buttons in each family's own words")
	t.check(Glyphs.label("key:Escape") == "Esc" and Glyphs.label("key:Space") == "Space" and Glyphs.label("joy_axis:left_y-") == "left stick up"
		and Glyphs.label("joy_button:dpad_left") == "D-pad left", "keys and sticks read as players say them")
	t.check(Glyphs.file_name("key:Kp Enter") == "key_kp_enter" and Glyphs.file_name("joy_button:right_shoulder") == "rb"
		and Glyphs.file_name("joy_axis:right_trigger+") == "rt" and Glyphs.file_name("joy_axis:right_y-") == "rstick_up"
		and Glyphs.file_name("joy_button:left_stick") == "lstick_click", "each binding has a picture file name")


## Every binding of every action has a picture in every family (drawn when no file is there),
## crisp (whole multiples of the pixel art) at the asked height.
static func _test_glyph_pictures(t: Node) -> void:
	InputBindings.apply(null)
	var bad: Array = []
	for action in InputBindings.bindings:
		for b in InputBindings.bindings[action]:
			for fam in Glyphs.FAMILIES:
				if Glyphs.is_pad_binding(b) == (fam == "keyboard"):
					continue
				var tex := Glyphs.texture(b, fam, 26)
				if tex == null or tex.get_height() < 13:
					bad.append("%s %s" % [b, fam])
				elif not Glyphs.has_file(b, fam) and tex.get_height() % Glyphs.BASE_H != 0:
					bad.append("%s %s is %d px tall" % [b, fam, tex.get_height()])
	t.check(bad.is_empty(), "every default binding has a picture in every family %s" % str(bad))
	var img := Glyphs.draw("joy_button:a", "playstation")
	var lit := 0
	for y in img.get_height():
		for x in img.get_width():
			lit += 1 if img.get_pixel(x, y) == Glyphs.FACE_TINTS["playstation"]["a"] else 0
	t.check(lit >= 7, "a PlayStation Cross is drawn as a cross (%d pixels)" % lit)
	t.check(Glyphs.draw("key:Space", "keyboard").get_width() > Glyphs.draw("key:W", "keyboard").get_width(), "a wide key name makes a wide key cap")
	t.check(Glyphs.texture("key:W", "keyboard", 26) == Glyphs.texture("key:W", "keyboard", 26), "pictures are made once and kept")
	t.check(Glyphs.texture("nonsense", "xbox") == null and Glyphs.binding_bbcode("nonsense", "xbox").begins_with("[b]"), "an unreadable binding falls back to its name in text")
	var tex := Glyphs.texture("key:Space", "keyboard", 22)
	t.check(ResourceLoader.load(tex.resource_path) == tex, "a drawn picture is found by its path (for [img] in rich text)")


static func _test_tagged_text(t: Node) -> void:
	InputBindings.apply(null)
	Glyphs._set_device("keyboard", "xbox")
	var r := Glyphs.rich("Press {{end_turn}} to [end] it")
	t.check(r.contains("[img=") and r.contains("[lb]end]") and not r.contains("{{"), "rich(): tags become pictures, brackets are escaped (%s)" % r)
	t.check(Glyphs.plain("Press {{end_turn}} or {{pause}}") == "Press Space or Esc", "plain(): tags become key names (%s)" % Glyphs.plain("Press {{end_turn}} or {{pause}}"))
	t.check(Glyphs.plain("{{move}}") == "W A S D" and Glyphs.rich("{{move}}").count("[img=") == 4, "the move tag is the four move keys")
	t.check(Glyphs.plain("no tags {{ here") == "no tags {{ here", "an unclosed tag is left as it is")
	var bad: Array = []
	for id in Hints.ORDER:
		for dev in ["keyboard", "xbox", "playstation"]:
			Glyphs._set_device(dev, dev if dev != "keyboard" else "xbox")
			if Hints.text(id).contains("{{") or Hints.rich(id).contains("{{") or Hints.text(id) == "" or Hints.text(id).contains("(unbound)"):
				bad.append("%s on %s" % [id, dev])
	Glyphs._set_device("keyboard", "xbox")
	t.check(bad.is_empty(), "every hint reads in words and in pictures on every device %s" % str(bad))
	var f := ThemeDB.fallback_font
	t.check(Glyphs.measure("Press {{end_turn}}", f, 16, 22) > Glyphs.measure("Press", f, 16, 22) + 22, "measure() counts the pictures' width")


static func _test_device_follows_input(t: Node) -> void:
	InputBindings.apply(null)
	Glyphs.override = "auto"
	Glyphs._set_device("keyboard", "xbox")
	var heard := [0]
	var on_change := func(): heard[0] += 1
	Glyphs.notifier.changed.connect(on_change)
	var pad := InputEventJoypadButton.new()
	pad.button_index = JOY_BUTTON_A
	pad.pressed = true
	t.check(Glyphs.note_event(pad) and Glyphs.current() == "xbox" and heard[0] == 1, "a pad button switches the pictures to the pad (an unnamed pad reads as Xbox)")
	t.check(Hints.keys_for("end_turn") == "A" and Glyphs.plain("{{use_item}}") == "RB", "and the words too (%s, %s)" % [Hints.keys_for("end_turn"), Glyphs.plain("{{use_item}}")])
	t.check(not Glyphs.note_event(pad) and heard[0] == 1, "the same device again changes nothing")
	var wobble := InputEventJoypadMotion.new()
	wobble.axis = JOY_AXIS_LEFT_X
	wobble.axis_value = 0.2
	Glyphs._set_device("keyboard", "xbox")
	t.check(not Glyphs.note_event(wobble) and Glyphs.current() == "keyboard", "a stick's small wobble doesn't switch to the pad")
	var cfg := ConfigFile.new()
	cfg.set_value("controls", "glyphs", "playstation")
	Glyphs.apply(cfg)
	Glyphs.note_event(pad)
	t.check(Glyphs.current() == "playstation" and Hints.keys_for("end_turn") == "Cross", "Settings can name the pad family (%s)" % Hints.keys_for("end_turn"))
	t.check(Hints.text("end_turn").contains("Cross") and not Hints.text("move").contains("arrow keys"), "hints speak the pad's language on a pad")
	var key := InputEventKey.new()
	key.keycode = KEY_D
	key.pressed = true
	Glyphs.note_event(key)
	t.check(Glyphs.current() == "keyboard" and Glyphs.pad_family == "playstation" and Hints.keys_for("end_turn") == "Space (pad A)", "a key switches back to the keyboard and keeps the pad's family for the pad column")
	Glyphs.notifier.changed.disconnect(on_change)
	cfg.set_value("controls", "glyphs", "auto")
	Glyphs.apply(cfg)
	Glyphs._set_device("keyboard", "xbox")


static func _test_help_line(t: Node) -> void:
	var fight := Glyphs.help_line({"in_game": true, "combat": true, "ranged": true, "heroes": 1})
	var explore := Glyphs.help_line({"in_game": true, "combat": false, "ranged": false, "heroes": 2})
	t.check(fight.contains("{{end_turn}}") and fight.contains("{{disengage}}") and fight.contains("{{fire}}") and not fight.contains("{{rest}}") and not fight.contains("{{talk}}") and not fight.contains("{{switch_hero}}"),
		"in a fight the help line offers end turn, disengage and the shot, not resting or talking")
	t.check(explore.contains("{{rest}}") and explore.contains("{{search}}") and explore.contains("{{switch_hero}}") and not explore.contains("{{end_turn}}") and not explore.contains("{{fire}}"),
		"exploring it offers rest, search and the next hero, not end turn or a shot nobody has")
	t.check(Glyphs.help_line({"in_game": true, "game_over": true}).contains("{{restart}}") and not Glyphs.help_line({"in_game": true, "game_over": true}).contains("{{move}}"), "after a loss: a new delve and the menu")
	t.check(Glyphs.help_line({}).contains("{{end_turn}}") and Glyphs.help_line({}).contains("{{rest}}"), "with no game it lists everything")
	t.check(not Glyphs.plain(fight).contains("{{") and Glyphs.plain(fight).contains("Space\u00a0end\u00a0turn"), "and reads in words")


static func _test_rebind_model(t: Node) -> void:
	InputBindings.apply(null)
	var cfg := ConfigFile.new()
	var r := InputBindings.assign(cfg, "end_turn", "key", 0, "key:Tab")
	t.check(not r["ok"] and r["conflict"] == "switch_hero" and InputBindings.slots("end_turn", "key") == ["key:Space"] and not cfg.has_section("input"),
		"a key another action uses is a conflict, and nothing changes until you choose")
	r = InputBindings.assign(cfg, "end_turn", "key", 0, "key:Tab", "swap")
	t.check(r["ok"] and InputBindings.slots("end_turn", "key") == ["key:Tab"] and InputBindings.slots("switch_hero", "key") == ["key:Space"],
		"swap: each action gets the other's key")
	t.check(str(cfg.get_value("input", "end_turn", "")) == "key:Tab, joy_button:a" and str(cfg.get_value("input", "switch_hero", "")) == "key:Space, joy_button:x",
		"both are written to [input] in the settings.cfg format (%s; %s)" % [cfg.get_value("input", "end_turn", ""), cfg.get_value("input", "switch_hero", "")])
	t.check(_event_in("end_turn", KEY_TAB) and not _event_in("end_turn", KEY_SPACE) and _event_in("switch_hero", KEY_SPACE), "and the InputMap has them at once")
	r = InputBindings.assign(cfg, "end_turn", "key", 1, "key:Q", "clear")
	t.check(r["ok"] and InputBindings.slots("end_turn", "key") == ["key:Tab", "key:Q"] and InputBindings.slots("use_item", "key").is_empty() and InputBindings.unbound("use_item", "key"),
		"clear: the key moves here and the other action loses it (a second slot fills)")
	r = InputBindings.assign(cfg, "end_turn", "key", 0, "key:Q")
	t.check(r["ok"] and InputBindings.slots("end_turn", "key") == ["key:Q"], "binding a key already in another slot of the same action moves it")
	t.check(InputBindings.assign(cfg, "end_turn", "key", 1, "key:F2")["ok"], "debug keys are not conflicts (they are not on the screen)")
	var f2 := InputEventKey.new()
	f2.keycode = KEY_F2
	f2.pressed = true
	t.check(InputBindings.player_action_for(f2) == "end_turn" and not InputBindings.debug_pressed(f2, "debug_spawn"),
		"a debug key the player bound to a game action gives way: F2 ends the turn and spawns nothing")
	var f10 := InputEventKey.new()
	f10.keycode = KEY_F10
	f10.pressed = true
	t.check(InputBindings.debug_actions.has("debug_dev_panel") and InputBindings.debug_pressed(f10, "debug_dev_panel"),
		"F10 is the dev panel's debug action in bindings.json, pressed while no game action takes it")
	t.check(InputBindings.conflict("cancel", "key:Escape") == "" and InputBindings.conflict("pause", "key:Escape") == "", "cancel and pause may share Esc (never both listening)")
	r = InputBindings.assign(cfg, "fire", "pad", 0, "joy_axis:left_trigger+")
	t.check(not r["ok"] and r["conflict"] == "class_action", "a trigger another action uses is a conflict too")
	InputBindings.assign(cfg, "fire", "pad", 0, "joy_axis:left_trigger+", "swap")
	t.check(InputBindings.slots("fire", "pad") == ["joy_axis:left_trigger+"] and InputBindings.slots("class_action", "pad") == ["joy_axis:right_trigger+"], "swap works for pad inputs")
	InputBindings.assign(cfg, "talk", "key", 1, "")
	t.check(InputBindings.slots("talk", "key") == ["key:Enter"], "an empty binding clears a slot")
	InputBindings.reset(cfg, "end_turn")
	t.check(InputBindings.bindings["end_turn"] == InputBindings.defaults["end_turn"] and not cfg.has_section_key("input", "end_turn") and cfg.has_section_key("input", "fire"),
		"reset one: back to its defaults, its line leaves [input], the others stay")
	InputBindings.reset(cfg)
	var left := cfg.get_section_keys("input") if cfg.has_section("input") else PackedStringArray()
	t.check(left.is_empty() and InputBindings.bindings == InputBindings.defaults and _event_in("end_turn", KEY_SPACE), "reset all: every default back, no [input] lines left (%s)" % str(left))
	InputBindings.assign(cfg, "move_up", "key", 0, "")
	InputBindings.assign(cfg, "move_up", "key", 0, "")
	InputBindings.assign(cfg, "move_up", "pad", 0, "")
	InputBindings.assign(cfg, "move_up", "pad", 0, "")
	t.check(InputBindings.bindings["move_up"].is_empty() and str(cfg.get_value("input", "move_up", "x")) == "", "an action can be left with nothing bound, written as an empty line")
	InputBindings.reset(cfg)


static func _event_in(action: String, key: Key) -> bool:
	for ev in InputMap.action_get_events(action):
		if ev is InputEventKey and (ev.keycode == key or ev.physical_keycode == key):
			return true
	return false


## The screen's changes survive a save and a fresh start: settings.cfg as text, read again.
static func _test_rebind_roundtrip(t: Node) -> void:
	InputBindings.apply(null)
	var cfg := ConfigFile.new()
	InputBindings.assign(cfg, "end_turn", "key", 0, "key:Tab", "swap")
	InputBindings.assign(cfg, "sheet", "pad", 0, "joy_button:back", "clear")   # (start is shared by restart and Shove, 0.8.0)
	InputBindings.assign(cfg, "move_up", "key", 1, "key:Kp 8")
	var want := InputBindings.bindings.duplicate(true)
	var again := ConfigFile.new()
	t.check(again.parse(cfg.encode_to_text()) == OK, "the [input] section reads back")
	var errs := InputBindings.apply(again)
	t.check(errs.is_empty() and InputBindings.bindings == want, "settings.cfg round trip: the same bindings after a restart (%s)" % str(errs))
	t.check(InputBindings.slots("pause", "pad").is_empty() and InputBindings.slots("sheet", "pad") == ["joy_button:back"], "a cleared binding stays cleared after the restart")
	InputBindings.apply(null)


## Every default binding, turned into the event a device sends and back, is itself.
static func _test_event_to_binding(t: Node) -> void:
	InputBindings.apply(null)
	var bad: Array = []
	for action in InputBindings.defaults:
		for b in InputBindings.defaults[action]:
			var ev := InputBindings.parse(b)
			if ev is InputEventKey:
				if ev.keycode == KEY_NONE:
					ev.keycode = ev.physical_keycode   # a real key press carries both
				elif ev.physical_keycode == KEY_NONE:
					ev.physical_keycode = ev.keycode
				ev.pressed = true
			elif ev is InputEventJoypadButton:
				ev.pressed = true
			var back := InputBindings.event_to_binding(ev)
			if not InputBindings.same(back, b):
				bad.append("%s -> %s" % [b, back])
	t.check(bad.is_empty(), "every default binding survives event -> binding %s" % str(bad))
	var azerty := InputEventKey.new()   # the key where Q sits on QWERTY, which prints A on AZERTY
	azerty.physical_keycode = KEY_Q
	azerty.keycode = KEY_A
	azerty.pressed = true
	t.check(InputBindings.event_to_binding(azerty) == "key:Q", "letters are captured by position, as they are bound")
	var release := InputEventKey.new()
	release.keycode = KEY_W
	t.check(InputBindings.event_to_binding(release) == "", "a release is no binding")
	var small := InputEventJoypadMotion.new()
	small.axis = JOY_AXIS_RIGHT_X
	small.axis_value = -0.3
	t.check(InputBindings.event_to_binding(small) == "", "a small stick push is no binding")
	small.axis_value = -0.9
	t.check(InputBindings.event_to_binding(small) == "joy_axis:right_x-", "a full push is (%s)" % InputBindings.event_to_binding(small))
	var b20 := InputEventJoypadButton.new()
	b20.button_index = 15 as JoyButton
	b20.pressed = true
	t.check(InputBindings.event_to_binding(b20) == "joy_button:15" and InputBindings.parse("joy_button:15") != null, "an unnamed pad button is bound by number")


const SIZES := [Vector2(1280, 720), Vector2(1280, 800), Vector2(1920, 1080), Vector2(1024, 600), Vector2(800, 600)]
const SCALES := [0.75, 1.0, 1.5, 2.0]


## The rebinding screen at every window size and UI scale: on screen, no row's controls
## overlapping or leaving the panel, the footer and the conflict question visible, text big enough.
static func _test_rebind_layout(t: Node) -> void:
	InputBindings.apply(null)
	var bad: Array = []
	for size in SIZES:
		for scale in SCALES:
			var screen := RebindScreen.new(ConfigFile.new())
			var frame: Control = t._ui_frame(screen, size, scale)
			screen.open()
			await t._settle()
			var area := Rect2(Vector2.ZERO, size)
			var tag := "%dx%d at %s" % [size.x, size.y, scale]
			var pr := screen.panel.get_global_rect()
			if not t._inside(pr, area):
				bad.append("panel %s" % tag)
			for b in [screen.back_button, screen.reset_all_button]:
				if not t._inside(b.get_global_rect(), area):
					bad.append("%s %s" % [b.text, tag])
			if screen.back_button.get_global_rect().intersects(screen.reset_all_button.get_global_rect()):
				bad.append("footer buttons overlap %s" % tag)
			var sr := screen.scroll.get_global_rect()
			for r in screen.rows:
				var parts: Array = [r["name"] if r["name"].visible else null] + r["slots"]["key"] + r["slots"]["pad"] + [r["reset"]]
				parts = parts.filter(func(c): return c != null)
				for i in parts.size():
					var a: Rect2 = parts[i].get_global_rect()
					if a.position.x < sr.position.x - 1 or a.end.x > sr.end.x + 1:
						bad.append("%s %s leaves the list %s" % [r["action"], parts[i].get_class(), tag])
					for j in range(i + 1, parts.size()):
						if a.grow(-1).intersects(parts[j].get_global_rect().grow(-1)):
							bad.append("%s overlaps in its row %s" % [r["action"], tag])
				if r["top_name"].visible and r["top_name"].get_global_rect().size.x < 40:
					bad.append("%s name squeezed %s" % [r["action"], tag])
			var fs: int = screen.rows[0]["slots"]["key"][0].get_theme_font_size("font_size")
			var ns: int = screen.legend.get_theme_font_size("normal_font_size")
			if mini(fs, ns) < (9 if scale < 1.0 else 12):
				bad.append("text %d/%d px %s" % [fs, ns, tag])
			screen.start_capture("end_turn", "key", 0)
			screen._offer("key:Tab")
			await t._settle()
			if not screen.asking() or not t._inside(screen.overlay_panel.get_global_rect(), area):
				bad.append("conflict question %s" % tag)
			for c in screen.overlay_choices():
				if not t._inside(c.get_global_rect(), area):
					bad.append("choice %s %s" % [c.text, tag])
			frame.queue_free()
	await t._settle()
	t.check(bad.is_empty(), "the rebinding screen fits every window size and UI scale, rows never overlap, the question shows %s" % str(bad.slice(0, 8)))
	InputBindings.apply(null)


## Pad events alone, from Settings: open the rebinding screen, move to a slot, capture a pad
## button, resolve the conflict, clear, reset a row, cancel by holding, reset all, back out.
static func _test_rebind_by_pad(t: Node) -> void:
	var main: Node = load("res://scenes/main.tscn").instantiate()
	main.set("save_choices", false)
	t.add_child(main)
	await t._settle()
	var saved_input := {}
	if main.cfg.has_section("input"):
		for k in main.cfg.get_section_keys("input"):
			saved_input[k] = main.cfg.get_value("input", k)
	InputBindings.reset(main.cfg)   # a known start, whatever the player's file says
	main._open_settings(false)
	await t._settle()
	var st: SettingsScreen = main.settings_screen
	for i in 12:   # 0.9.0: the D-pad down the sections to Controls, right into it, down to Change controls
		if _focus_text(t) == "Controls":
			break
		await _pad(t, JOY_BUTTON_DPAD_DOWN)
	t.check(_focus_text(t) == "Controls" and st.section == "controls", "the D-pad down the column shows Settings > Controls (%s)" % st.section)
	await _pad(t, JOY_BUTTON_DPAD_RIGHT)
	for i in 80:
		if _focus_text(t) == "Change controls…":
			break
		await _pad(t, JOY_BUTTON_DPAD_DOWN)
	t.check(_focus_text(t) == "Change controls…", "the D-pad reaches Settings > Controls > Change controls (%s)" % _focus_text(t))
	await _pad(t, JOY_BUTTON_A)
	var rb: RebindScreen = st.rebind
	t.check(rb.visible and not st.panel.visible and _slot_of(t) == ["move_up", "key", 0], "pad A on Change controls opens the screen, focus on the first slot (%s)" % str(_slot_of(t)))
	t.check(Glyphs.current() != "keyboard", "the pad's pictures show while the pad is used")
	var ok := await _walk_to(t, ["end_turn", "pad", 0])
	t.check(ok, "the D-pad reaches End turn's controller slot (%s)" % str(_slot_of(t)))
	await _pad(t, JOY_BUTTON_A)
	t.check(rb.capturing() and rb.capture["action"] == "end_turn" and rb.capture["kind"] == "pad", "A starts listening for a button")
	await _pad(t, JOY_BUTTON_Y)   # Y is Talk's: a conflict
	t.check(rb.asking() and InputBindings.slots("end_turn", "pad") == ["joy_button:a"], "a button Talk uses asks first (%s)" % str(InputBindings.slots("end_turn", "pad")))
	await _pad(t, JOY_BUTTON_A)   # "Swap them" has the focus
	t.check(not rb.asking() and InputBindings.slots("end_turn", "pad") == ["joy_button:y"] and InputBindings.slots("talk", "pad") == ["joy_button:a"]
		and str(main.cfg.get_value("input", "end_turn", "")).contains("joy_button:y"), "A on Swap: End turn is Y, Talk is A, saved to [input]")
	t.check(_slot_of(t) == ["end_turn", "pad", 0], "focus comes back to the slot")
	await _pad(t, JOY_BUTTON_X)   # reset the row
	t.check(InputBindings.slots("end_turn", "pad") == ["joy_button:a"], "X resets the row")
	await _pad(t, JOY_BUTTON_Y)   # clear the slot
	t.check(InputBindings.slots("end_turn", "pad").is_empty() and str(main.cfg.get_value("input", "end_turn", "?")) == "key:Space", "Y clears the slot (%s)" % main.cfg.get_value("input", "end_turn", "?"))
	await _pad(t, JOY_BUTTON_A)
	await _pad_hold(t, JOY_BUTTON_B, RebindScreen.HOLD_TO_CANCEL + 0.15)
	t.check(not rb.capturing() and InputBindings.slots("end_turn", "pad").is_empty() and rb.visible, "holding a button cancels listening")
	await _pad(t, JOY_BUTTON_A)
	await _pad(t, JOY_BUTTON_B)   # a short press of B binds B: Cancel's, so a conflict
	t.check(rb.asking(), "B pressed briefly is a binding (Leave text box uses it: asked)")
	await _pad(t, JOY_BUTTON_DPAD_RIGHT)
	await _pad(t, JOY_BUTTON_A)   # "Clear it there"

	t.check(InputBindings.slots("end_turn", "pad") == ["joy_button:b"] and InputBindings.slots("cancel", "pad").is_empty(), "Clear it there: End turn is B, Leave text box has none")
	await _pad(t, JOY_BUTTON_A)
	await _axis(t, JOY_AXIS_TRIGGER_RIGHT, 1.0)
	t.check(rb.capturing(), "a trigger is heard only once it comes back to rest")
	await _axis(t, JOY_AXIS_TRIGGER_RIGHT, 0.0)
	t.check(rb.asking(), "the right trigger is Fire's: asked")
	await _pad(t, JOY_BUTTON_B)   # B answers the question: cancel
	t.check(not rb.asking() and InputBindings.slots("end_turn", "pad") == ["joy_button:b"], "B on the question cancels it")
	ok = await _walk_to(t, null)   # down to Reset all
	t.check(ok, "the D-pad reaches Reset all (%s)" % _focus_text(t))
	await _pad(t, JOY_BUTTON_A)
	t.check(rb.asking(), "Reset all asks first")
	await _pad(t, JOY_BUTTON_A)
	t.check(InputBindings.bindings == InputBindings.defaults and (not main.cfg.has_section("input") or main.cfg.get_section_keys("input").is_empty()), "Reset all: the defaults, no [input] lines")
	await _pad(t, JOY_BUTTON_B)
	t.check(not rb.visible and st.visible and st.panel.visible and _focus_text(t) == "Change controls…", "B leaves the screen, back on Change controls")
	await _pad(t, JOY_BUTTON_B)
	t.check(not st.visible, "B again leaves Settings")
	for k in saved_input:
		main.cfg.set_value("input", k, saved_input[k])
	InputBindings.apply(main.cfg)
	main.queue_free()
	await t._settle()
	InputBindings.apply(null)
	Glyphs._set_device("keyboard", "xbox")


## The keyboard and mouse ways: Enter to listen, Esc cancels, a key binds, Backspace clears,
## a right-click clears, Delete clears the focused slot.
static func _test_rebind_keyboard_and_mouse(t: Node) -> void:
	InputBindings.apply(null)
	var screen := RebindScreen.new(ConfigFile.new())
	var frame: Control = t._ui_frame(screen, Vector2(1024, 600), 1.0)   # inside the headless window, for the click
	screen.open()
	await t._settle()
	screen.slot_button("rest", "key", 0).grab_focus()
	await t._press(KEY_ENTER)
	t.check(screen.capturing() and screen.capture["action"] == "rest", "Enter on a slot listens for a key")
	await t._press(KEY_ESCAPE)
	t.check(not screen.capturing() and screen.visible and InputBindings.slots("rest", "key") == ["key:Z"], "Esc cancels and leaves the binding as it was")
	await t._press(KEY_ENTER)
	await t._press(KEY_K)
	t.check(InputBindings.slots("rest", "key") == ["key:K"] and str(screen.cfg.get_value("input", "rest", "")) == "key:K, joy_button:left_shoulder", "a free key binds at once and is saved (%s)" % screen.cfg.get_value("input", "rest", ""))
	await t._press(KEY_ENTER)
	await t._press(KEY_BACKSPACE)
	t.check(InputBindings.slots("rest", "key").is_empty(), "Backspace while listening clears the slot")
	screen.slot_button("talk", "key", 1).grab_focus()
	await t._press(KEY_DELETE)
	t.check(InputBindings.slots("talk", "key") == ["key:Enter"], "Delete clears the focused slot")
	var b := screen.slot_button("search", "key", 0)
	screen.scroll.ensure_control_visible(b)
	await t._settle()
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_RIGHT
	click.pressed = true
	click.position = b.get_global_rect().get_center()
	click.global_position = click.position
	t.get_viewport().push_input(click, true)
	click = click.duplicate()
	click.pressed = false
	t.get_viewport().push_input(click, true)
	await t._settle()
	t.check(InputBindings.slots("search", "key").is_empty(), "a right-click clears a slot")
	t.check(not screen.row_of("search")["reset"].disabled and screen.row_of("end_turn")["reset"].disabled, "Reset is offered only on changed rows")
	screen.reset_all()
	t.check(InputBindings.bindings == InputBindings.defaults, "reset all from the model")
	await t._press(KEY_ESCAPE)
	t.check(not screen.visible, "Esc closes the screen")
	frame.queue_free()
	await t._settle()


static func _slot_of(t: Node) -> Array:
	var f: Control = t.get_viewport().gui_get_focus_owner()
	return f.get_meta("slot") if f and f.has_meta("slot") else []


static func _focus_text(t: Node) -> String:
	var f: Control = t.get_viewport().gui_get_focus_owner()
	return str(f.get("text")) if f else ""


## D-pad presses until the focus is on `slot` ([action, kind, index]), or on Reset all for null.
static func _walk_to(t: Node, slot) -> bool:
	for i in 60:
		var here := _slot_of(t)
		if slot == null and _focus_text(t) == "Reset all":
			return true
		if slot != null and here == slot:
			return true
		if slot == null:
			await _pad(t, JOY_BUTTON_DPAD_DOWN if not here.is_empty() or _focus_text(t) == "Reset" else JOY_BUTTON_DPAD_LEFT)
			continue
		var rows: Array = InputBindings.labels.keys().filter(func(a): return not InputBindings.debug_actions.has(a))
		if here.is_empty():
			await _pad(t, JOY_BUTTON_DPAD_LEFT)
		elif rows.find(here[0]) < rows.find(slot[0]):
			await _pad(t, JOY_BUTTON_DPAD_DOWN)
		elif rows.find(here[0]) > rows.find(slot[0]):
			await _pad(t, JOY_BUTTON_DPAD_UP)
		elif here[1] != slot[1] or here[2] != slot[2]:
			var col := ["key", "pad"].find(here[1]) * 2 + int(here[2])
			var want := ["key", "pad"].find(slot[1]) * 2 + int(slot[2])
			await _pad(t, JOY_BUTTON_DPAD_RIGHT if col < want else JOY_BUTTON_DPAD_LEFT)
	return false


static func _pad(t: Node, button: JoyButton) -> void:
	await _pad_hold(t, button, 0.0)


static func _pad_hold(t: Node, button: JoyButton, seconds: float) -> void:
	var ev := InputEventJoypadButton.new()
	ev.device = 0
	ev.button_index = button
	ev.pressed = true
	ev.pressure = 1.0
	Input.parse_input_event(ev)
	await t.get_tree().process_frame
	if seconds > 0.0:
		await t.get_tree().create_timer(seconds).timeout
	var up := ev.duplicate()
	up.pressed = false
	up.pressure = 0.0
	Input.parse_input_event(up)
	await t._settle()


static func _axis(t: Node, axis: JoyAxis, value: float) -> void:
	var ev := InputEventJoypadMotion.new()
	ev.device = 0
	ev.axis = axis
	ev.axis_value = value
	Input.parse_input_event(ev)
	await t._settle()
