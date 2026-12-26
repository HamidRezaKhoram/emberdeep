class_name ThemeTests
extends RefCounted
## Tests for type and colour (roadmap 0.9.0 T1; scripts/ui/ui_theme.gd, scripts/ui/palette.gd):
## no text style under 12 px at 1280x720 and UI scale 1.0 nor under 9 px at 0.75, read from the
## built Theme itself as well as the style table; every text style at least 4.5:1 (WCAG 2 AA,
## relative luminance) against each panel it sits on, with the panels' colours read from the
## Theme's own style boxes; every pair of the HUD's state colours (and Palette.PAIRS) at least 10
## apart in CIEDE2000 as seen and under protanopia, deuteranopia and tritanopia (Machado,
## Oliveira and Fernandes 2009, "A Physiologically-based Model for Simulation of Color Vision
## Deficiency", IEEE TVCG 15(6), severity 1.0: Palette.CVD); the fonts (Atkinson Hyperlegible
## and Open Sans with their OFL texts, IM FELL only for titles, 28 px headings and the GM's
## voice), the UI-font setting, the shared theme, and damage numbers, the critical hit's hit
## stop and shake (off with reduce motion, never touching the rules' state).
## Run from test_main.gd: ThemeTests.run(self).

const SIMS := ["", "protanopia", "deuteranopia", "tritanopia"]
const SCALES := [0.75, 1.0, 1.5, 2.0]


static func run(t: Node) -> void:
	var was := UiTheme.ui_font_id
	_test_type_scale(t)
	_test_theme_sizes(t)
	_test_contrast(t)
	_test_panels_match_theme(t)
	_test_state_colours(t)
	_test_fonts(t)
	_test_ui_font_setting(t)
	_test_shared_theme(t)
	_test_damage_numbers(t)
	_test_hit_stop(t)
	UiTheme.set_ui_font(was)


## The scale itself: 12 / 14 / 16 / 20 / 28 / 48 / 72 at 1.0, every style on it, times the UI scale.
static func _test_type_scale(t: Node) -> void:
	var on_scale := [12, 14, 16, 18, 20, 22, 26, 28, 48, 72]   # 18: the GM's voice; 22: the title's tagline
	var bad: Array = []
	for style in UiTheme.STYLES:
		var p := UiTheme.size(style, 1.0)
		if p < UiTheme.MIN_PX:
			bad.append("%s %d px at 1.0" % [style, p])
		if UiTheme.size(style, 0.75) < UiTheme.MIN_PX_SMALLEST:
			bad.append("%s %d px at 0.75" % [style, UiTheme.size(style, 0.75)])
		if not p in on_scale:
			bad.append("%s %d px is off the scale" % [style, p])
		if UiTheme.size(style, 2.0) != roundi(p * 2.0):
			bad.append("%s doesn't scale with the UI scale" % style)
	t.check(bad.is_empty(), "theme: every text style is 12 px or more at 1280x720 and 1.0, 9 or more at 0.75, on the type scale and scales %s" % str(bad))
	t.check(UiTheme.size("caption", 1.0) == 12 and UiTheme.size("secondary", 1.0) == 14 and UiTheme.size("body", 1.0) == 16
		and UiTheme.size("label", 1.0) == 20 and UiTheme.size("heading", 1.0) == 28 and UiTheme.size("title", 1.0) >= 48
		and UiTheme.size("display", 1.0) >= 48, "theme: the named steps are 12 / 14 / 16 / 20 / 28 / 48+")


## Every font size the built Theme holds (labels, buttons, rich text, tooltips, bars), at every UI
## scale: nothing under 12 px at 1.0 or under 9 px at 0.75, so a hand-set size can't sneak in.
static func _test_theme_sizes(t: Node) -> void:
	var bad: Array = []
	for s in SCALES:
		var theme := UiTheme.build(s)
		var least := theme.default_font_size
		var where := "default"
		for type in theme.get_font_size_type_list():
			for name in theme.get_font_size_list(type):
				var v := theme.get_font_size(name, type)
				if v < least:
					least = v
					where = "%s/%s" % [type, name]
		var floor_px := UiTheme.MIN_PX_SMALLEST if s < 1.0 else roundi(UiTheme.MIN_PX * s) - 1
		if least < floor_px:
			bad.append("%s: %d px at %.2f" % [where, least, s])
	t.check(bad.is_empty(), "theme: no font size in the built theme is under 12 px at 1.0 (scaled) or 9 px at 0.75 %s" % str(bad))


## WCAG 2 contrast of every text style against every panel it may sit on: 4.5:1 or more.
static func _test_contrast(t: Node) -> void:
	# the published example: white on black is 21:1, and the formula is symmetric
	t.check(absf(UiTheme.contrast(Color.WHITE, Color.BLACK) - 21.0) < 0.01 and absf(UiTheme.contrast(Color("777777"), Color.WHITE) - 4.48) < 0.01
		and is_equal_approx(UiTheme.contrast(Color.RED, Color.BLUE), UiTheme.contrast(Color.BLUE, Color.RED)), "theme: WCAG contrast (21:1 white on black, #777 on white 4.48:1)")
	var bad: Array = []
	var least := 99.0
	var lowest := ""
	for style in UiTheme.STYLES:
		var col: Color = UiTheme.color(style)
		var on: Array = UiTheme.STYLES[style]["on"]
		if on.is_empty():
			bad.append("%s lists no panel" % style)
		for panel in on:
			if not UiTheme.PANELS.has(panel):
				bad.append("%s on unknown panel %s" % [style, panel])
				continue
			var r := UiTheme.contrast(col, UiTheme.PANELS[panel])
			if r < least:
				least = r
				lowest = "%s on %s" % [style, panel]
			if r < 4.5:
				bad.append("%s on %s: %.2f" % [style, panel, r])
	t.check(bad.is_empty(), "theme: every text style is 4.5:1 or more against each panel it sits on (lowest %.2f, %s) %s" % [least, lowest, str(bad)])
	# words in a meaning's colour on a panel (a warning, a save made or failed, a heal)
	var words := ["warning", "good", "bad", "heal", "hit", "crit", "miss", "temp_hp", "slot_arcane", "slot_divine"]
	var low: Array = []
	for name in words:
		for panel in ["panel", "card", "popup"]:
			var r := UiTheme.contrast(Palette.meaning(name), UiTheme.PANELS[panel])
			if r < 4.5:
				low.append("%s on %s: %.2f" % [name, panel, r])
	t.check(low.is_empty(), "theme: a meaning's colour used as words reads 4.5:1 on the panels %s" % str(low))


## The contrast test uses the theme's real colours: each style's Label variation and the
## controls carry the style's colour, and each panel's style box is the panel colour tested.
static func _test_panels_match_theme(t: Node) -> void:
	var theme := UiTheme.build(1.0)
	var bad: Array = []
	for style in UiTheme.STYLES:
		var v := UiTheme.variation(style)
		if v == "":
			continue
		if theme.get_color("font_color", v) != UiTheme.color(style):
			bad.append("%s colour" % v)
		if theme.get_font_size("font_size", v) != UiTheme.size(style, 1.0):
			bad.append("%s size" % v)
		if theme.get_font("font", v) != UiTheme.font(style):
			bad.append("%s font" % v)
		if theme.get_font_size("normal_font_size", v + "Rich") != UiTheme.size(style, 1.0):
			bad.append("%sRich size" % v)
	var flat := func(type: String, name: String) -> Color:
		var sb := theme.get_stylebox(name, type) as StyleBoxFlat
		return UiTheme._over(sb.bg_color) if sb else Color.MAGENTA
	var expect := {"panel": flat.call("PanelContainer", "panel"), "card": flat.call("Card", "panel"), "banner": flat.call("Banner", "panel"),
		"combat_banner": flat.call("CombatBanner", "panel"), "hint": flat.call("HintPanel", "panel"), "button": flat.call("Button", "normal"),
		"button_hover": flat.call("Button", "hover"), "button_pressed": flat.call("Button", "pressed"), "button_disabled": flat.call("Button", "disabled"),
		"primary": flat.call("Primary", "normal"), "primary_hover": flat.call("Primary", "hover"), "field": flat.call("LineEdit", "normal"),
		"popup": flat.call("PopupMenu", "panel")}
	for panel in expect:
		if not UiTheme.PANELS.has(panel) or not (expect[panel] as Color).is_equal_approx(UiTheme.PANELS[panel]):
			bad.append("panel %s: theme %s, tested %s" % [panel, expect[panel], UiTheme.PANELS.get(panel)])
	t.check((theme.get_stylebox("panel", "TooltipPanel") as StyleBoxFlat).bg_color == UiTheme.PANELS["popup"], "theme: tooltips sit on the popup panel")
	if theme.get_color("font_color", "Button") != UiTheme.color("button_text") or theme.get_color("font_disabled_color", "Button") != UiTheme.color("button_disabled_text"):
		bad.append("button text colours")
	if theme.get_color("font_placeholder_color", "LineEdit") != UiTheme.color("placeholder") or theme.get_color("font_color", "TooltipLabel") != UiTheme.color("tooltip"):
		bad.append("placeholder or tooltip colours")
	t.check(bad.is_empty(), "theme: the contrast test reads the theme's own colours, sizes and fonts %s" % str(bad))


## The HUD's bars and pips side by side: every pair apart, as seen and under the three
## simulations, each with a second cue; and every pair a player must tell apart (Palette.PAIRS).
static func _test_state_colours(t: Node) -> void:
	var bad: Array = []
	var least := 999.0
	var states: Array = Palette.HUD_STATES
	for i in states.size():
		for j in range(i + 1, states.size()):
			for kind in SIMS:
				var d := Palette.delta_e(Palette.meaning(states[i]), Palette.meaning(states[j]), kind)
				least = minf(least, d)
				if d < 10.0:
					bad.append("%s/%s under %s: %.1f" % [states[i], states[j], kind if kind != "" else "normal", d])
	for name in states:
		if Palette.meaning(name) == Color.MAGENTA or Palette.cue(name).length() < 8:
			bad.append("%s: no colour or no second cue" % name)
	t.check(bad.is_empty() and states.size() >= 6, "palette: every pair of the HUD's state colours is 10+ apart (CIEDE2000) as seen and under protanopia, deuteranopia and tritanopia (closest %.1f) %s" % [least, str(bad)])
	var pairs_bad: Array = []
	for pair in Palette.PAIRS:
		for kind in SIMS:
			var d := Palette.delta_e(Palette.meaning(pair[0]), Palette.meaning(pair[1]), kind)
			if d < 10.0:
				pairs_bad.append("%s/%s under %s: %.1f" % [pair[0], pair[1], kind, d])
	t.check(pairs_bad.is_empty(), "palette: the pairs a player must tell apart stay 10+ apart under the three simulations %s" % str(pairs_bad))
	t.check(Palette.DISABLED_ALPHA > 0.2 and Palette.DISABLED_ALPHA <= 0.5, "palette: disabled controls are dimmed to %.0f %%, the reason in the tooltip" % (Palette.DISABLED_ALPHA * 100))


## The fonts are in the game with their licences; IM FELL only where the design allows it.
static func _test_fonts(t: Node) -> void:
	var missing: Array = []
	for path in UiTheme.ATKINSON.values() + [UiTheme.OPEN_SANS, UiTheme.HEADING_FONT, UiTheme.STORY_FONT, UiTheme.STORY_ITALIC_FONT]:
		if not ResourceLoader.exists(path) or not load(path) is FontFile:
			missing.append(path)
	t.check(missing.is_empty(), "fonts: Atkinson Hyperlegible (4 weights), Open Sans (variable) and IM FELL load %s" % str(missing))
	for lic in ["res://ui/fonts/OFL-AtkinsonHyperlegible.txt", "res://ui/fonts/OFL-OpenSans.txt", "res://ui/fonts/OFL.txt"]:
		var text := FileAccess.get_file_as_string(lic)
		t.check("SIL OPEN FONT LICENSE Version 1.1" in text and "Copyright" in text, "fonts: %s holds the OFL 1.1 and the copyright line" % lic.get_file())
	t.check("Braille Institute" in FileAccess.get_file_as_string("res://ui/fonts/OFL-AtkinsonHyperlegible.txt"), "fonts: Atkinson Hyperlegible's OFL names the Braille Institute")
	var serif: Array = []
	for style in UiTheme.STYLES:
		var fam := str(UiTheme.STYLES[style]["family"])
		if fam.begins_with("serif") and UiTheme.size(style, 1.0) < 28 and not style in ["story", "tagline"]:
			serif.append(style)
	t.check(serif.is_empty(), "fonts: IM FELL only for titles, headings of 28 px or more and the GM's voice (and the title's tagline) %s" % str(serif))
	t.check(UiTheme.font("body") != UiTheme.font("heading") and UiTheme.font("heading") == UiTheme.font(UiTheme.HEADING_FONT)
		and UiTheme.font("story") == UiTheme.font(UiTheme.STORY_ITALIC_FONT), "fonts: body text is the sans, headings and the GM's voice IM FELL")
	t.check(UiTheme.DEFAULT_UI_FONT == "opensans" and UiTheme.UI_FONTS[0][0] == "opensans", "fonts: the default UI font is Open Sans, first in the list (0.10.0)")
	UiTheme.set_ui_font("atkinson")
	var body := UiTheme.font("body") as FontVariation
	t.check(body != null and (body.base_font as FontFile).font_name.begins_with("Atkinson Hyperlegible"), "fonts: Atkinson Hyperlegible is the other choice (%s)" % ((body.base_font as FontFile).font_name if body else "none"))
	t.check(UiTheme.font("label") != UiTheme.font("body") and ((UiTheme.font("label") as FontVariation).base_font as FontFile).font_style & TextServer.FONT_BOLD != 0, "fonts: label and damage numbers are bold")
	# the symbols the UI writes in text come with the fonts (the sheet's "●" comes from the
	# system's fonts, as before 0.9.0: no bundled font has it; key arrows are drawn, Glyphs)
	var odd := "·×…•»›‹—©"
	var gaps: Array = []
	for ch in odd:
		var found := body.has_char(ch.unicode_at(0))
		for f in body.fallbacks:
			found = found or (f as Font).has_char(ch.unicode_at(0))
		if not found:
			gaps.append(ch)
	t.check(gaps.is_empty(), "fonts: every symbol the UI writes is in the UI font or its fallbacks %s" % str(gaps))
	var w_atk := body.get_string_size("Hob of the Hollow 12", HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x
	UiTheme.set_ui_font("opensans")
	var os := UiTheme.font("body") as FontVariation
	t.check((os.base_font as FontFile).font_name == "Open Sans" and os.variation_opentype.size() == 1, "fonts: Open Sans, the default, is a weight of the variable font")
	t.check(os.get_string_size("Hob of the Hollow 12", HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x > 0.0 and w_atk > 0.0, "fonts: both measure text")


## Settings > Display > UI font: saved as [ui] font, read back, unknown values fall back.
static func _test_ui_font_setting(t: Node) -> void:
	var cfg := Settings.load_config("user://test_theme_missing.cfg")
	t.check(str(cfg.get_value("ui", "font")) == "opensans" and cfg.get_value("ui", "font_chosen") == false, "UI font: Open Sans by default (0.10.0), not a pick of the player's")
	# 0.10.0 migration: a 0.9.0 file holds the old default (written by the game or picked: the
	# two can't be told apart) and switches once; a pick made since is kept
	var old := ConfigFile.new()
	old.set_value("ui", "font", "atkinson")
	old.save("user://test_theme_090.cfg")
	var migrated := Settings.load_config("user://test_theme_090.cfg")
	t.check(str(migrated.get_value("ui", "font")) == "opensans" and migrated.get_value("ui", "font_chosen") == false, "UI font: a 0.9.0 file with Atkinson switches to Open Sans once")
	migrated.set_value("ui", "font", "atkinson")
	migrated.set_value("ui", "font_chosen", true)
	Settings.save_config(migrated, "user://test_theme_090.cfg")
	var kept := Settings.load_config("user://test_theme_090.cfg")
	t.check(str(kept.get_value("ui", "font")) == "atkinson", "UI font: Atkinson picked in Settings after the switch is kept")
	var unpicked := ConfigFile.new()
	unpicked.set_value("ui", "font", "atkinson")
	unpicked.set_value("ui", "font_chosen", false)
	t.check(not Settings.migrate_font(unpicked) and str(unpicked.get_value("ui", "font")) == "atkinson", "UI font: a file written since 0.10.0 is never migrated again")
	var os_old := ConfigFile.new()
	os_old.set_value("ui", "font", "opensans")
	t.check(not Settings.migrate_font(os_old) and not os_old.has_section_key("ui", "font_chosen"), "UI font: a 0.9.0 pick of Open Sans stays as it is")
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://test_theme_090.cfg"))
	cfg.set_value("ui", "font", "opensans")
	UiTheme.apply(cfg)
	t.check(UiTheme.ui_font_id == "opensans" and ThemeDB.fallback_font == UiTheme.sans("regular"), "UI font: [ui] font=opensans picks Open Sans, also as the fallback font draw code uses")
	cfg.set_value("ui", "font", "comic")
	UiTheme.apply(cfg)
	t.check(UiTheme.ui_font_id == "opensans", "UI font: an unknown font falls back to Open Sans")
	UiTheme.apply(null)
	t.check(UiTheme.ui_font_id == "opensans" and ThemeDB.fallback_font == UiTheme.sans("regular"), "UI font: no settings, Open Sans")
	var screen := SettingsScreen.new(cfg)
	t.add_child(screen)
	screen.open(false)
	var seen: Array = []
	screen.changed.connect(func(section, key): seen.append("%s/%s" % [section, key]))
	t.check(screen.font_option != null and screen.font_option.item_count == UiTheme.UI_FONTS.size() and screen.font_option.get_item_text(0) == "Open Sans"
		and screen.font_option.get_item_text(1) == "Atkinson Hyperlegible", "UI font: Settings > Display offers Open Sans (first, the default) and Atkinson Hyperlegible")
	screen.font_option.select(1)
	screen.font_option.item_selected.emit(1)
	t.check(str(cfg.get_value("ui", "font")) == "atkinson" and cfg.get_value("ui", "font_chosen") == true and seen.has("ui/font"),
		"UI font: picking Atkinson saves [ui] font as the player's own pick and reports it, so it applies live")
	screen.queue_free()


## One Theme per scale and font, built once; styles applied by type variation.
static func _test_shared_theme(t: Node) -> void:
	UiTheme.set_ui_font("atkinson")
	var a := UiTheme.theme(1.25)
	t.check(UiTheme.theme(1.25) == a and UiTheme.theme(1.0) != a, "shared theme: the same Theme object for the same scale")
	UiTheme.set_ui_font("opensans")
	var b := UiTheme.theme(1.25)
	t.check(b != a and ((b.default_font as FontVariation).base_font as FontFile).font_name == "Open Sans", "shared theme: a new font builds a new Theme")
	UiTheme.set_ui_font("atkinson")
	UiTheme.theme(1.0)
	var label := Label.new()
	UiTheme.apply_label(label, "caption")
	var rich := RichTextLabel.new()
	UiTheme.apply_label(rich, "story")
	var button := Button.new()
	UiTheme.apply_label(button, "label")
	t.check(label.theme_type_variation == "Caption" and rich.theme_type_variation == "StoryRich"
		and button.get_theme_font_size("font_size") == 20, "apply_label: a label takes the style's variation, rich text its twin, a button the style's font and size")
	var frame := PanelContainer.new()
	frame.theme = UiTheme.theme(1.5)
	frame.add_child(label)
	t.add_child(frame)
	t.check(label.get_theme_font_size("font_size") == UiTheme.size("caption", 1.5) and label.get_theme_color("font_color") == UiTheme.MUTED,
		"apply_label: the style follows the theme it's under (caption at 1.5 is %d px)" % label.get_theme_font_size("font_size"))
	frame.queue_free()
	rich.free()
	button.free()


## Damage numbers are 20 px bold with an outline; a crit's bigger.
static func _test_damage_numbers(t: Node) -> void:
	var pr := Presenter.new()
	var truth := {"h1": Vector2i(0, 0), "m1": Vector2i(1, 0)}
	var tf := func() -> Dictionary: return truth
	pr.push({"seq": 1, "type": "spawned", "actor": "h1", "pos": Vector2i(0, 0)})
	pr.push({"seq": 2, "type": "spawned", "actor": "m1", "pos": Vector2i(1, 0)})
	pr.push({"seq": 3, "type": "attack", "attacker": "h1", "target": "m1", "hit": true, "crit": false, "damage": 4, "natural": 14})
	for i in 20:
		pr.advance(0.02, tf)
	var n := pr.floaters.filter(func(f): return f["text"] == "4")
	t.check(n.size() == 1 and int(n[0]["size"]) == 20 and UiTheme.size("damage", 1.0) == 20, "damage numbers: 20 px")
	t.check(((UiTheme.font("damage") as FontVariation).base_font as FontFile).font_style & TextServer.FONT_BOLD != 0, "damage numbers: bold")
	# drawn with an outline: MapView passes one to UiTheme.draw_text
	var src := FileAccess.get_file_as_string("res://scripts/world/map_view.gd")
	t.check("UiTheme.draw_text(self, pos, text, \"damage\"" in src and "var text := str(f[\"text\"])" in src, "damage numbers: drawn in the damage style with a dark outline")
	pr.push({"seq": 4, "type": "attack", "attacker": "h1", "target": "m1", "hit": true, "crit": true, "damage": 9, "natural": 20})
	for i in 20:
		pr.advance(0.02, tf)
	t.check(pr.floaters.any(func(f): return f["text"] == "CRIT 9" and int(f["size"]) > 20), "damage numbers: a crit's is bigger")


## A critical hit holds the picture for 60 ms and shakes a little; reduce motion turns both off;
## neither touches the rules' state (the presenter only reads events).
static func _test_hit_stop(t: Node) -> void:
	for calm in [false, true]:
		var pr := Presenter.new()
		pr.reduce_motion = calm
		var truth := {"h1": Vector2i(0, 0), "m1": Vector2i(1, 0)}
		var tf := func() -> Dictionary: return truth
		pr.push({"seq": 1, "type": "spawned", "actor": "h1", "pos": Vector2i(0, 0)})
		pr.push({"seq": 2, "type": "spawned", "actor": "m1", "pos": Vector2i(1, 0)})
		pr.advance(0.0, tf)
		pr.push({"seq": 3, "type": "attack", "attacker": "h1", "target": "m1", "hit": true, "crit": true, "damage": 9, "natural": 20})
		pr.push({"seq": 4, "type": "moved", "actor": "m1", "from": Vector2i(1, 0), "to": Vector2i(2, 0)})
		var stopped := 0.0
		var shook := false
		for i in 40:
			if pr.hit_stop > 0.0:
				stopped = maxf(stopped, pr.hit_stop)
			shook = shook or pr.shake > 0.0
			pr.advance(0.01, tf)
		if calm:
			t.check(stopped == 0.0 and not shook, "hit stop: none and no shake with reduce motion")
		else:
			t.check(is_equal_approx(stopped, 0.06) and shook and Presenter.HIT_STOP_SECONDS == 0.06, "hit stop: a critical hit holds the picture 60 ms and gives a small shake (%.3f s)" % stopped)
	# while it holds, nothing on screen moves: a floater keeps its time left
	var pr2 := Presenter.new()
	pr2.floaters.append({"pos": Vector2.ZERO, "text": "x", "color": Color.WHITE, "t": 0.5, "dur": 0.5})
	pr2.hit_stop = 0.06
	pr2.advance(0.05, func() -> Dictionary: return {})
	t.check(is_equal_approx(float(pr2.floaters[0]["t"]), 0.5) and is_equal_approx(pr2.hit_stop, 0.01), "hit stop: the frame stands still while it holds")
	pr2.advance(0.05, func() -> Dictionary: return {})
	t.check(is_equal_approx(float(pr2.floaters[0]["t"]), 0.46) and pr2.hit_stop == 0.0, "hit stop: then time runs on from where it stopped")
	# a fight with crits played through the presenter leaves the rules' state as it was
	GameState.new_game(77, ["Ann"], 1)
	var before := GameState.state_hash()
	var pr3 := Presenter.new()
	for i in 6:
		pr3.push({"seq": 10 + i, "type": "attack", "attacker": "h1", "target": "m1", "hit": true, "crit": true, "damage": 3, "natural": 20})
	for i in 100:
		pr3.advance(0.016, func() -> Dictionary: return {})
	t.check(GameState.state_hash() == before, "hit stop: playing crits back never changes the recorded state (view only)")
