class_name Hud
extends UiScreen
## The in-game HUD. One rule: nothing covers anything else, at any window size or UI
## scale (tests/test_main.gd `_test_hud_layout` checks the rectangles).
##
##   +------------------------------------------+------------------+
##   |          [ turn banner ]                 | hosting line     |
##   |                                          | party (scrolls,  |
##   |              the map                     |  at most ~38%)   |
##   |                                          |------------------|
##   |                                          | log (fills)      |
##   |        [ first-run hint ]                | text box         |
##   |                                          | key help         |
##   +------------------------------------------+------------------+
##
## The side panel is a VBox: the party block sits in a ScrollContainer whose height is
## capped, the log takes what is left (EXPAND_FILL) but never less than a minimum, so a
## party of six with long names scrolls instead of pushing the log off the screen.
## The banner and the hint live over the map area only (left of the side panel).
## Nothing here takes keyboard focus except the text box, so game keys keep working.

signal hint_dismissed
signal side_width_changed(width: float)
## Pixels at the bottom of the map area the hint box takes (0 when no hint shows), so
## the dice roller in that corner can sit above it.
signal bottom_reserve_changed(px: float)
## The risky-move question was answered: go (true) or stay (false).
signal confirm_answered(go: bool)
signal confirm_never_toggled(on: bool)

const SIDE_WIDTH := 420.0    # at UI scale 1.0
const SIDE_MAX_SHARE := 0.42 # of the window's width
const PARTY_MAX_SHARE := 0.38 # of the window's height
const LOG_MIN := 90.0        # at UI scale 1.0

var side: PanelContainer
var party_scroll: ScrollContainer
var party_box: VBoxContainer
var host_label: Label
var status_label: Label      # the HUD as plain text (hidden): bots and tests read it
var log_label: NarrationLog
var input_line: LineEdit
var help_label: RichTextLabel   # Glyphs.help_line(): what you can do now, with button pictures
var banner_holder: MarginContainer
var banner: PanelContainer
var banner_label: RichTextLabel   # tagged text (Glyphs.rich): button pictures inline
## The banner's text as main.gd gave it, with {{action}} tags (Glyphs.plain() reads it as words).
var banner_text := ""
var _hint_text := ""
var _help_text := ""
var hint_holder: MarginContainer
var hint_panel: PanelContainer
var hint_label: RichTextLabel
var hint_close: Button
var side_width := SIDE_WIDTH
var turn_bar: TurnBar
## 0.8.0 T4: the spell bar (bottom of the map area, under the hint), the pad's spell wheel
## (over the map area) and the examine panel (top left of the map area, under the banner).
var spell_bar: SpellBar
var radial: SpellRadial
var examine: ExaminePanel
var bottom_stack: VBoxContainer
var hint_center: CenterContainer
var confirm_panel: PanelContainer
var confirm_label: RichTextLabel   # tagged text (Glyphs.rich), like the banner
var confirm_text := ""
var confirm_never: CheckBox
## No pulsing (settings: ui.reduce_motion): a hero's row below a third of HP is lit steadily.
var reduce_motion := false
var _clock := 0.0
var _rows: Array = []        # reused party rows
var _hint_id := ""
var _hint_yield := false
var _hint_held := false   # while casting: the banner says what to press, the area needs the room


## The hint waits while a spell is aimed (SpellView): the area preview and the banner need the room.
func hold_hint(on: bool) -> void:
	if on != _hint_held:
		_hint_held = on
		_show_hint_holder()


func _init() -> void:
	super()
	_build_side()
	_build_banner()
	_build_hint()
	resized.connect(_relayout)
	ui_scale_changed.connect(func(_s): _relayout())


func _build_side() -> void:
	side = PanelContainer.new()
	side.anchor_left = 1.0
	side.anchor_right = 1.0
	side.anchor_bottom = 1.0
	side.offset_left = -SIDE_WIDTH
	side.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(side)
	var box := VBoxContainer.new()
	side.add_child(box)
	party_scroll = ScrollContainer.new()
	party_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	party_scroll.focus_mode = Control.FOCUS_NONE
	box.add_child(party_scroll)
	party_box = VBoxContainer.new()
	party_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	party_box.minimum_size_changed.connect(_relayout.call_deferred)
	party_scroll.add_child(party_box)
	# the hosting line stays above the party block, never scrolled away with it
	host_label = note(box, "", "Status")
	box.move_child(host_label, party_scroll.get_index())
	host_label.visible = false
	status_label = Label.new()
	status_label.visible = false
	box.add_child(status_label)
	box.add_child(HSeparator.new())
	log_label = NarrationLog.new()
	log_label.bbcode_enabled = true
	log_label.scroll_following = true
	log_label.focus_mode = Control.FOCUS_NONE
	log_label.size_flags_vertical = Control.SIZE_EXPAND_FILL
	log_label.selection_enabled = false
	sized(log_label, Vector2(0, LOG_MIN))
	box.add_child(log_label)
	input_line = LineEdit.new()
	input_line.placeholder_text = "Enter: speak to the game master"
	box.add_child(input_line)
	help_label = _rich_label()
	help_label.theme_type_variation = "NoteRich"
	box.add_child(help_label)


func _build_banner() -> void:
	banner_holder = MarginContainer.new()
	banner_holder.anchor_right = 1.0
	banner_holder.offset_right = -SIDE_WIDTH
	banner_holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	banner_holder.add_theme_constant_override("margin_bottom", 0)
	add_child(banner_holder)
	# top of the map area, stacked so nothing covers anything: the turn order (in a fight),
	# the banner, and a question about a risky move when there is one
	var stack := VBoxContainer.new()
	stack.mouse_filter = Control.MOUSE_FILTER_IGNORE
	banner_holder.add_child(stack)
	turn_bar = TurnBar.new()
	turn_bar.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	stack.add_child(turn_bar)
	var center := CenterContainer.new()
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stack.add_child(center)
	_build_confirm(stack)
	banner = PanelContainer.new()
	banner.theme_type_variation = "Banner"
	banner.mouse_filter = Control.MOUSE_FILTER_STOP   # a click on the banner is not a click on the map
	center.add_child(banner)
	banner_label = _rich_label()
	banner_label.theme_type_variation = "BannerRich"
	banner_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	banner.add_child(banner_label)


func _build_confirm(stack: Control) -> void:
	var center := CenterContainer.new()
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stack.add_child(center)
	confirm_panel = PanelContainer.new()
	confirm_panel.theme_type_variation = "CombatBanner"
	confirm_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	center.add_child(confirm_panel)
	var col := VBoxContainer.new()
	confirm_panel.add_child(col)
	confirm_label = _rich_label()
	confirm_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(confirm_label)
	var buttons := HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	col.add_child(buttons)
	for pair in [["Go anyway", true], ["Stay", false]]:
		var b := button(buttons, pair[0], func(): confirm_answered.emit(pair[1]), "Small")
		b.focus_mode = Control.FOCUS_NONE   # game keys keep working: the same key again goes
	confirm_never = CheckBox.new()
	confirm_never.text = "Don't ask again"
	confirm_never.focus_mode = Control.FOCUS_NONE
	confirm_never.toggled.connect(func(on: bool): confirm_never_toggled.emit(on))
	buttons.add_child(confirm_never)
	confirm_panel.visible = false


## The question before a risky move or end of turn (RiskGuard), or "" to hide it.
func show_confirm(text: String) -> void:
	confirm_panel.visible = text != ""
	confirm_text = text
	confirm_label.text = Glyphs.rich(text, _glyph_px(confirm_label.get_theme_font_size("normal_font_size")))
	confirm_never.set_pressed_no_signal(false)
	# the question matters more than a first-run hint: the hint waits under it (short windows
	# at big UI scales have no room for both)
	_show_hint_holder()


func _build_hint() -> void:
	hint_holder = MarginContainer.new()
	hint_holder.anchor_top = 1.0
	hint_holder.anchor_bottom = 1.0
	hint_holder.anchor_right = 1.0
	hint_holder.offset_right = -SIDE_WIDTH
	hint_holder.grow_vertical = Control.GROW_DIRECTION_BEGIN
	hint_holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hint_holder.add_theme_constant_override("margin_top", 0)
	add_child(hint_holder)
	bottom_stack = VBoxContainer.new()
	bottom_stack.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hint_holder.add_child(bottom_stack)
	var center := CenterContainer.new()
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bottom_stack.add_child(center)
	hint_center = center
	var bar_center := CenterContainer.new()
	bar_center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bottom_stack.add_child(bar_center)
	spell_bar = SpellBar.new()
	bar_center.add_child(spell_bar)
	spell_bar.visibility_changed.connect(_show_hint_holder)
	examine = ExaminePanel.new()
	add_child(examine)
	examine.visibility_changed.connect(_show_hint_holder)
	radial = SpellRadial.new()
	add_child(radial)
	hint_panel = PanelContainer.new()
	hint_panel.theme_type_variation = "HintPanel"
	hint_panel.mouse_filter = Control.MOUSE_FILTER_STOP   # nor is a click on the hint
	center.add_child(hint_panel)
	var row := HBoxContainer.new()
	hint_panel.add_child(row)
	hint_label = RichTextLabel.new()
	hint_label.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	hint_label.bbcode_enabled = true
	hint_label.fit_content = true
	hint_label.scroll_active = false
	hint_label.focus_mode = Control.FOCUS_NONE
	hint_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hint_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(hint_label)
	hint_close = button(row, "Got it", func(): hint_dismissed.emit(), "Small")
	hint_close.focus_mode = Control.FOCUS_NONE
	hint_close.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hint_holder.visible = false
	hint_holder.resized.connect(_emit_bottom_reserve)
	hint_holder.visibility_changed.connect(_emit_bottom_reserve)


## Sizes that depend on the window and the UI scale. Runs on every resize and scale
## change, and when the party block's size changes.
func _relayout() -> void:
	var s := ui_scale
	var w := floorf(clampf(SIDE_WIDTH * s, minf(280.0, size.x * SIDE_MAX_SHARE), size.x * SIDE_MAX_SHARE))
	if w != side_width:
		side_width = w
		side_width_changed.emit(w)
	side.offset_left = -w
	# the party block gets at most PARTY_MAX_SHARE of the height, and never more than
	# what the log, text box and key help leave free (big UI scales on short windows)
	var party_h := party_box.get_combined_minimum_size().y
	var others := side.get_combined_minimum_size().y - party_scroll.custom_minimum_size.y
	var cap := minf(floorf(size.y * PARTY_MAX_SHARE), floorf(size.y - others))
	party_scroll.custom_minimum_size.y = clampf(party_h, 0.0, maxf(cap, 0.0))
	var map_w := maxf(0.0, size.x - w)
	var edge := roundf(16 * s)
	for holder in [banner_holder, hint_holder]:
		holder.offset_right = -w
		for side_name in ["margin_left", "margin_right"]:
			holder.add_theme_constant_override(side_name, roundi(edge))
	banner_holder.add_theme_constant_override("margin_top", roundi(12 * s))
	hint_holder.add_theme_constant_override("margin_bottom", roundi(edge))
	var inner := maxf(40.0, map_w - 2 * edge - 40 * s)   # panel padding
	var bf := banner_label.get_theme_font("normal_font")
	var bs := banner_label.get_theme_font_size("normal_font_size")
	var widest := 0.0
	for line in banner_text.split("\n"):
		widest = maxf(widest, Glyphs.measure(line, bf, bs, _glyph_px(bs)))
	banner_label.custom_minimum_size.x = minf(widest, inner)
	var cf := confirm_label.get_theme_font("normal_font")
	var cs := confirm_label.get_theme_font_size("normal_font_size")
	var cw := 0.0
	for line in confirm_text.split("\n"):
		cw = maxf(cw, Glyphs.measure(line, cf, cs, _glyph_px(cs)))
	confirm_label.custom_minimum_size.x = minf(ceilf(cw) + 2.0, minf(inner, 640 * s))
	turn_bar.max_width = maxf(40.0, map_w - 2 * edge)
	turn_bar.set_ui_scale(s)
	spell_bar.max_width = maxf(40.0, map_w - 2 * edge)
	spell_bar.set_ui_scale(s)
	radial.ui_scale = s
	radial.area = Rect2(0, 0, map_w, size.y)
	var ring_top := top_reserve()
	var bar_h := spell_bar.size.y + edge if spell_bar.visible else edge
	radial.ring = Rect2(0, ring_top, map_w, maxf(0.0, size.y - ring_top - bar_h))   # over the hint: the wheel is modal
	if radial.visible:
		radial.position = Vector2.ZERO
		radial.size = radial.area.size
		radial.queue_redraw()
	examine.ui_scale = s
	_place_examine()
	hint_label.custom_minimum_size.x = minf(520 * s, maxf(40.0, inner - hint_close.get_combined_minimum_size().x - 16 * s))


# --- what main.gd shows ------------------------------------------------------------

## The line on top of the party block (hosting: where friends join); "" hides it.
func show_host(text: String) -> void:
	var was := host_label.visible
	host_label.text = text
	host_label.visible = text != ""
	if host_label.visible != was:
		_relayout.call_deferred()


## The current-turn banner. `combat` draws it in ember; `mine`: it's our move.
func show_banner(text: String, combat: bool) -> void:
	banner_text = text
	banner_label.text = Glyphs.rich(text, _glyph_px(banner_label.get_theme_font_size("normal_font_size")))
	banner.theme_type_variation = "CombatBanner" if combat else "Banner"
	_relayout()


## One row per hero: {name, title, hp, max_hp, ac, potions, potion_name, hit_dice, cond,
## acting, mine, second_wind?, second_wind_max?, level?, xp?, xp_next?, uses?, token? (the paper doll, 0.9.0)}. potion_name is how this world shows a
## healing potion (GameState.item_display_name()); hit_dice is how many Hit Point Dice are
## left (-1: not shown); second_wind the Fighter's uses left (-1: not shown).
func show_party(entries: Array) -> void:
	while _rows.size() < entries.size():
		_rows.append(_make_row())
	for i in _rows.size():
		var row: Dictionary = _rows[i]
		row["root"].visible = i < entries.size()
		if i >= entries.size():
			continue
		var e: Dictionary = entries[i]
		var acting: bool = e.get("acting", false)
		row["marker"].text = "»" if acting else ""
		row["name"].text = name_text(e)
		var hue := Palette.hero(int(e.get("color", i)))
		row["badge"].text = Palette.hero_badge(int(e.get("color", i)))
		row["badge"].add_theme_stylebox_override("normal", UiTheme.box(hue, Color(0, 0, 0, 0.6), 1, roundi(3 * ui_scale), 0))
		row["badge"].add_theme_color_override("font_color", Palette.ink_on(hue))
		row["badge"].add_theme_font_size_override("font_size", UiTheme.size("caption", ui_scale))
		row["token"].texture = e.get("token")   # 0.9.0: the hero's paper doll (HeroLooks), null: none
		row["token"].visible = e.get("token") != null
		row["token"].custom_minimum_size = Vector2(40, 40) * ui_scale
		row["name"].add_theme_color_override("font_color", UiTheme.CANDLE if acting else UiTheme.INK)
		row["bar"].max_value = maxi(1, int(e["max_hp"]))
		row["bar"].value = clampi(int(e["hp"]), 0, int(e["max_hp"]))
		var cond := str(e.get("cond", "ok"))
		row["stats"].text = stats_text(e) + ("  ·  low!" if is_low(e) else "")
		row["gear"].text = gear_text(e)
		row["icons"].show_items(e.get("statuses", []), roundf(14.0 * ui_scale))
		# a fallen hero is shown gently: dimmed, not removed (docs/DESIGN_NOTES.md, UI)
		row["root"].modulate = Color(1, 1, 1, 0.55) if int(e["hp"]) <= 0 else Color.WHITE
		# below a third of HP the bar pulses (DESIGN_NOTES B6), and says so in words too
		row["low"] = is_low(e)
		if not row["low"]:
			row["bar"].self_modulate = Color.WHITE
		if acting:
			_follow.call_deferred(row["root"])
	_relayout.call_deferred()


## A hero below a third of their HP (and still up): the row pulses.
static func is_low(e: Dictionary) -> bool:
	return int(e["hp"]) > 0 and int(e["hp"]) * 3 < int(e["max_hp"])


## The low-HP pulse: a slow glow on the bar (steady with reduce motion).
func _process(delta: float) -> void:
	_clock += delta
	if examine.visible:
		var top := top_reserve() + roundf(8 * ui_scale)
		if absf(examine.position.y - top) > 0.5:
			_place_examine()   # the banner above changed height
	for row in _rows:
		if row.get("low", false) and row["root"].visible:
			var k := 1.0 if reduce_motion else 0.5 + 0.5 * sin(_clock * TAU * 0.9)
			row["bar"].self_modulate = Color(1.0 + 0.9 * k, 1.0 + 0.5 * k, 1.0 + 0.4 * k)


## Keeps the acting hero's row in view when the party block scrolls.
func _follow(row: Control) -> void:
	if is_instance_valid(row) and party_scroll.is_visible_in_tree():
		party_scroll.ensure_control_visible(row)


## A party row's name line: "Mara, Human Fighter  ·  level 2" (no level for an entry without one).
static func name_text(e: Dictionary) -> String:
	var text := "%s, %s" % [e["name"], e["title"]]
	if e.has("level"):
		text += "  ·  level %d" % int(e["level"])
	return text


## A party row's first line, beside the HP bar: "HP 7/12  ·  AC 14  ·  Hit Dice 1".
static func stats_text(e: Dictionary) -> String:
	var parts := PackedStringArray(["HP %d/%d" % [int(e["hp"]), int(e["max_hp"])], "AC %d" % int(e["ac"])])
	if int(e.get("hit_dice", -1)) >= 0:
		parts.append("Hit Dice %d" % int(e["hit_dice"]))
	return "  ·  ".join(parts)


## "XP 120/300" toward the next level, just "XP 6600" at the highest level played, "" for an
## entry without XP. It leads the second line, which wraps (the first stays one line).
static func xp_text(e: Dictionary) -> String:
	if not e.has("xp"):
		return ""
	return ("XP %d/%d" % [int(e["xp"]), int(e["xp_next"])]) if int(e.get("xp_next", -1)) >= 0 else "XP %d" % int(e["xp"])


## A party row's second line: "2 × potion of healing  ·  Second Wind 2/2  ·  dying (0
## successes, 1 failures)". second_wind: uses left (-1 or absent: the class has none).
static func gear_text(e: Dictionary) -> String:
	var parts := PackedStringArray([potions_text(int(e.get("potions", 0)), str(e.get("potion_name", "")))])
	if xp_text(e) != "":
		parts.insert(0, xp_text(e))
	if int(e.get("second_wind", -1)) >= 0:
		parts.append("Second Wind %d/%d" % [int(e["second_wind"]), int(e.get("second_wind_max", e["second_wind"]))])
	for u in e.get("uses", []):   # Action Surge, Channel Divinity (levels)
		parts.append(str(u))
	for it in e.get("statuses", []):   # conditions in words too: the icons' second cue
		parts.append(str(it["name"]))
	var cond := str(e.get("cond", "ok"))
	if cond != "ok":
		parts.append(cond)
	return "  ·  ".join(parts)


## "2 × potion of healing", "no horn of the jarl's own mead": the world's name for the
## potion without its article ("a", "an", "the"); plain "potions" when there is none.
static func potions_text(n: int, potion_name: String) -> String:
	var name := potion_name.strip_edges()
	for article in ["a ", "an ", "the "]:
		if name.to_lower().begins_with(article):
			name = name.substr(article.length())
			break
	if name == "":
		return "no potions" if n == 0 else ("1 potion" if n == 1 else "%d potions" % n)
	return ("no " + name) if n == 0 else "%d × %s" % [n, name]


func _make_row() -> Dictionary:
	var root := HBoxContainer.new()
	party_box.add_child(root)
	var marker := label(root, "", "Heading")
	sized(marker, Vector2(18, 0))
	marker.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	var token := HeroLooks.make_rect(24)   # 0.9.0: the hero's paper doll, as on the map
	token.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	root.add_child(token)
	var badge := label(root, "", "Label")   # the hero's number in its colour (Palette)
	badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	badge.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	badge.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	sized(badge, Vector2(20, 20))
	var col := column(root)
	col.add_theme_constant_override("separation", 2)
	var name_label := note(col, "", "Label")
	var line := HBoxContainer.new()
	col.add_child(line)
	var bar := ProgressBar.new()
	bar.show_percentage = false
	bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	sized(bar, Vector2(84, 10))
	line.add_child(bar)
	var stats := note(line, "")
	var icons := StatusIcons.Row.new()   # conditions and Concentration (0.8.0), names in its tooltip
	icons.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	line.add_child(icons)
	var gear := note(col, "")   # potions and condition, under the bar: world potion names are long
	return {"root": root, "marker": marker, "token": token, "badge": badge, "name": name_label, "bar": bar, "stats": stats, "gear": gear, "icons": icons}


## The hint steps aside while a roll shows and there is no room for both (a short window
## at a big UI scale: FightView asks), and while the risky-move question is up.
func yield_hint(on: bool) -> void:
	if on != _hint_yield:
		_hint_yield = on
		_show_hint_holder()


## The hint box's height whether or not it shows now (0 with no hint).
func hint_height() -> float:
	return hint_holder.get_combined_minimum_size().y if _hint_text != "" else 0.0


func _show_hint_holder() -> void:
	# the hint waits under the risky-move question and the examine panel (no room for all on short windows)
	hint_center.visible = _hint_text != "" and not confirm_panel.visible and not _hint_yield and not examine.visible and not _hint_held
	hint_holder.visible = hint_center.visible or spell_bar.visible
	_relayout()


## The spell bar for `hero` (SpellBar.show_hero; hidden for a hero without spells), with
## slot `selected` lit while it is being cast.
func show_spells(hero: Dictionary, selected: int = -1) -> void:
	spell_bar.selected = selected
	spell_bar.show_hero(hero)
	_show_hint_holder()


## The examine panel sits at the top left of the map area, under the turn bar and banner, and
## above the hint and the spell bar; it scrolls when it has more to say than room.
func _place_examine() -> void:
	if not examine.visible:
		return
	var s := ui_scale
	var edge := roundf(16 * s)
	var map_w := maxf(0.0, size.x - side_width)
	var top := top_reserve() + roundf(8 * s)
	var bottom := size.y - bottom_reserve() - edge
	examine.max_size = Vector2(minf(360.0 * s, maxf(80.0, map_w - 2 * edge)), maxf(60.0, bottom - top))
	examine.fit()
	examine.position = Vector2(edge, top)


## Opens the examine panel on creature or hero `id` (false: nothing there).
func show_examine(id: String) -> bool:
	var ok := examine.open(id)
	_place_examine()
	return ok


## How far down the map area the turn bar, banner and question reach, in pixels.
func top_reserve() -> float:
	return banner_holder.get_global_rect().end.y if banner_holder.is_visible_in_tree() else 0.0


## A first-run hint (Hints.text()), or "" to hide it.
func show_hint(id: String, text: String) -> void:
	_hint_id = id
	_hint_text = text
	_show_hint_holder()
	hint_label.text = "[color=#f0c070]Hint[/color]  %s" % Glyphs.rich(text, _glyph_px(hint_label.get_theme_font_size("normal_font_size"))) if text != "" else ""
	_relayout()


## The key help under the text box: tagged text (Glyphs.help_line()).
func show_help(text: String) -> void:
	if text == _help_text and help_label.text != "":
		return
	_help_text = text
	help_label.text = Glyphs.rich(text, _glyph_px(help_label.get_theme_font_size("normal_font_size")))


## The banner, hint and help again (the device changed, or the bindings did).
func refresh_glyphs() -> void:
	show_banner(banner_text, banner.theme_type_variation == "CombatBanner")
	show_hint(_hint_id, _hint_text)
	if confirm_panel.visible:
		var keep := confirm_never.button_pressed
		show_confirm(confirm_text)
		confirm_never.set_pressed_no_signal(keep)
	var h := _help_text
	_help_text = ""
	show_help(h)


## Button pictures a little taller than the text beside them.
static func _glyph_px(font_size: int) -> int:
	return maxi(13, roundi(font_size * 1.35))


func _rich_label() -> RichTextLabel:
	var r := RichTextLabel.new()
	r.bbcode_enabled = true
	r.fit_content = true
	r.scroll_active = false
	r.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	r.focus_mode = Control.FOCUS_NONE
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	r.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	r.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR   # Kenney's 64 px pictures, shown small; drawn ones are 1:1 either way
	return r


## How much of the map area's bottom the hint box covers, in pixels (0: no hint).
func bottom_reserve() -> float:
	return hint_holder.size.y if hint_holder.visible else 0.0


func _emit_bottom_reserve() -> void:
	bottom_reserve_changed.emit(bottom_reserve())


func hint_id() -> String:
	return _hint_id if _hint_text != "" else ""
