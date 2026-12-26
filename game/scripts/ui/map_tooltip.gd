class_name MapTooltip
extends PanelContainer
## The small note beside the mouse over the map (main.gd: MapTooltip.short_text() and
## long_text() over MouseController.describe()): who stands on the square, in the world's
## words, and what a click would do. It never takes the mouse (MOUSE_FILTER_IGNORE), so it
## can't block a click, and stays inside the map area (left of the HUD's side panel).
##
## Two sizes (ROADMAP 0.9.0 T3, DESIGN_NOTES 9.3): the short one on hover, the number that
## matters first ("Click: attack · 55 % to hit · 4-11"), and, while the "more" key is held
## (bindings.json `tooltip_more`: Alt, pad Y), the long one: every line describe() gives,
## the foe's intent with what could change it, and the rule of every game word in it. Game
## words are keywords (Keywords): coloured and underlined in both sizes.

const GAP := Vector2(18, 20)

var text_label: RichTextLabel
var area_right := 0.0   # the map area's right edge on screen (the side panel's left edge); 0: the window's
## A screen point to keep clear (the hero): the note goes above the pointer when the hero is below it.
var avoid := Vector2(-1, -1)
## The plain text shown (before keyword markup).
var plain := ""
var _fitted_to := -1.0   # the area_right the text was last fitted to


func _init() -> void:
	theme_type_variation = "HintPanel"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	text_label = RichTextLabel.new()
	text_label.bbcode_enabled = true
	text_label.fit_content = true
	text_label.scroll_active = false
	text_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(text_label)
	visible = false


func _notification(what: int) -> void:
	if what == NOTIFICATION_THEME_CHANGED or what == NOTIFICATION_ENTER_TREE:
		_style()


## The tooltip's type, in one place so it can follow the theme's type scale (0.9.0 T1) when
## that lands. Today: the theme's "Note" size, in ink.
func _style() -> void:
	var size := get_theme_font_size("font_size", "Note")
	if size <= 0:
		size = UiTheme.px(UiTheme.SMALL, 1.0)
	for key in ["normal_font_size", "bold_font_size", "italics_font_size", "mono_font_size"]:
		text_label.add_theme_font_size_override(key, size)
	text_label.add_theme_color_override("default_color", UiTheme.INK)
	_fitted_to = -1.0


## Shows `text` near the screen point `at`, or hides the tooltip when text is "". Game words
## in it become keywords.
func show_at(at: Vector2, text: String) -> void:
	if text == "":
		visible = false
		return
	var screen := get_viewport_rect().size
	var right := area_right if area_right > 0.0 else screen.x
	if plain != text or _fitted_to != right:
		plain = text
		text_label.text = markup(text)
		_fit(right - 8.0)
	visible = true
	var s := get_combined_minimum_size()
	var p := at + GAP
	if p.x + s.x > right - 4.0:
		p.x = at.x - GAP.x - s.x
	var above := at.y - GAP.y * 0.5 - s.y
	if (p.y + s.y > screen.y - 4.0 or (avoid.y > at.y and avoid.y < at.y + GAP.y + s.y + 24.0)) and above >= 4.0:
		p.y = above
	position = Vector2(clampf(p.x, 4.0, maxf(4.0, right - s.x - 4.0)), clampf(p.y, 4.0, maxf(4.0, screen.y - s.y - 4.0)))


## BBCode for `text`: keywords coloured; the "more" line and the "Rules:" heading muted; under
## that heading only each rule's own name is a keyword (the rule reads as plain text).
static func markup(text: String) -> String:
	var out := PackedStringArray()
	var in_rules := false
	for l in text.split("\n"):
		if l.ends_with(": more") or l == "Rules:":
			out.append("[color=#%s]%s[/color]" % [UiTheme.MUTED.to_html(false), l.replace("[", "[lb]")])
			in_rules = in_rules or l == "Rules:"
		elif in_rules and l.contains(": "):
			var name := l.get_slice(": ", 0)
			out.append(Keywords.markup(name) + ": " + l.substr(name.length() + 2).replace("[", "[lb]"))
		else:
			out.append(Keywords.markup(l))
	return "\n".join(out)


## One line per entry while the note fits in `width` (the map area); longer ones wrap at
## that width (a condition's rule at a large UI scale), so the note is never cut off.
func _fit(width: float) -> void:
	_fitted_to = width + 8.0
	text_label.autowrap_mode = TextServer.AUTOWRAP_OFF
	text_label.custom_minimum_size = Vector2.ZERO
	text_label.reset_size()
	reset_size()
	var pad := get_combined_minimum_size().x - text_label.get_combined_minimum_size().x
	var whole := float(text_label.get_content_width()) + pad
	if whole > width:
		text_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		text_label.custom_minimum_size.x = maxf(120.0, width - pad)
	else:
		text_label.custom_minimum_size.x = float(text_label.get_content_width())
	reset_size()
	reset_size()


# --- the two sizes ------------------------------------------------------------------------

## The short tooltip for `tile`: the name and its state, the foe's intent, then what a click
## does with the number that matters first; a last line names the "more" key.
static func short_text(mouse: MouseController, actor_id: String, tile: Vector2i) -> String:
	var lines := PackedStringArray()
	var p := mouse.plan(actor_id, tile)
	var mid := mouse.visible_monster_at(tile)
	var hid := mouse._hero_at(tile)
	if mid != "":
		var m: Dictionary = GameState.monsters[mid]
		var head := "%s  ·  %s" % [MouseController._cap(str(m["name"])), Rules.health_word(int(m["hp"]), int(m["max_hp"]))]
		if not m.get("awake", true):
			head += ", asleep"
		var conds := StatusIcons.names(m)
		lines.append(head + ("  ·  " + conds if conds != "" else ""))
		var talk := Parley.short_line(GameState, mid, actor_id)   # 0.10.0: Willing, Hesitant or Unwilling to talk
		if talk != "":
			lines.append(talk + ("" if talk.begins_with("Unwilling") else "  ·  %s: talk" % Hints.keys_for("parley").get_slice(" ", 0)))
		var it := IntentPreview.of(GameState, mid) if GameState.mode == "combat" else {}
		if not it.is_empty():
			lines.append("Next: " + IntentPreview.words(GameState, it))
	if hid != "":
		var h: Dictionary = GameState.players[hid]
		var conds := StatusIcons.names(h)
		var cond := GameState.hero_condition(h)
		lines.append("%s  ·  HP %d/%d%s%s" % [h["name"], int(h["hp"]), int(h["max_hp"]),
			"" if cond == "ok" else "  ·  " + cond, ("  ·  " + conds) if conds != "" else ""])
	if mid == "" and hid == "":
		for l in mouse.describe(actor_id, tile).split("\n"):
			if not (l.begins_with("Click") or l.begins_with("Out of moves") or l.begins_with("No known") or l.begins_with("Not ")
					or l.begins_with("Leaving") or l.begins_with("Careful") or l.begins_with("Then")):
				lines.append(l.get_slice("  ·  ", 0))
				break
	var act := short_action(mouse, p)
	if act != "":
		lines.append(act)
	if mid != "" or hid != "" or lines.size() > 1:
		lines.append("%s: more" % Hints.keys_for("tooltip_more").get_slice(" ", 0))
	return "\n".join(lines)


## The click line, short: the deed and its odds on one line.
static func short_action(mouse: MouseController, p: Dictionary) -> String:
	var hero: Dictionary = GameState.players.get(str(p.get("actor", "")), {})
	if hero.is_empty():
		return ""
	match str(p["kind"]):
		"attack":
			var o := Odds.melee(hero, str(p.get("target", "")))
			return "Click: attack" + (("  ·  " + odds_words(o)) if o.get("ok", false) else "")
		"aim":
			var o := Odds.ranged(hero, str(p.get("target", "")))
			return "Click: aim" + (("  ·  " + odds_words(o)) if o.get("ok", false) else "")
	return mouse.action_text(p).get_slice("\n", 0)


## "55 % to hit  ·  4-11" (+ "Advantage" / "Disadvantage"): Odds' numbers, short.
static func odds_words(o: Dictionary) -> String:
	var s := "%s to hit" % Rules.percent(float(o["chance"]))
	if str(o.get("kind", "")) == "save":
		s = "%s it fails its save" % Rules.percent(float(o["chance"]))
	if o.has("min") and o.has("max"):
		s += "  ·  %d-%d" % [int(o["min"]), int(o["max"])]
	var mode := int(o.get("mode", 0))
	if mode > 0:
		s += "  ·  Advantage"
	elif mode < 0:
		s += "  ·  Disadvantage"
	return s


## The long tooltip: describe()'s every line, the foe's intent and what could change it,
## then each game word's rule.
static func long_text(mouse: MouseController, actor_id: String, tile: Vector2i) -> String:
	var text := mouse.describe(actor_id, tile)
	var mid := mouse.visible_monster_at(tile)
	if mid != "" and GameState.mode == "combat":
		var it := IntentPreview.of(GameState, mid)
		if not it.is_empty():
			var line := "Its next turn: " + IntentPreview.words(GameState, it)
			if not (it["unsure"] as Array).is_empty():
				line += " (unless %s changes it)" % " or ".join(it["unsure"])
			var lines := text.split("\n")
			lines.insert(mini(1 + StatusIcons.lines(GameState.monsters[mid]).size(), lines.size()), line)
			text = "\n".join(lines)
	if mid != "":
		var talk := Parley.long_lines(GameState, mid, actor_id, Hints.keys_for("parley").get_slice(" ", 0))   # 0.10.0: its attitude and what talking does
		if not talk.is_empty():
			var lines := text.split("\n")
			lines.insert(mini(1 + StatusIcons.lines(GameState.monsters[mid]).size(), lines.size()), "\n".join(talk))
			text = "\n".join(lines)
	text = text.replace("gives it a free swing", "gives it a free swing (an Opportunity Attack)")
	return with_rules(text)


## `text` with a "Rules:" part: the rule of each keyword in it, once each, but for those whose
## rule the text already gives (a condition's line).
static func with_rules(text: String) -> String:
	var rules := PackedStringArray()
	for r in Keywords.rules(text):
		if not text.contains(r.substr(r.find(": ") + 2)):
			rules.append(r)
	if rules.is_empty():
		return text
	return text + "\nRules:\n" + "\n".join(rules)
