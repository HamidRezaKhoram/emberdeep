class_name PartyFrames
extends VBoxContainer
## The party frames, bottom-left (roadmap 0.9.0 T2; DESIGN_NOTES 9.3, as Darkest Dungeon's
## and Hades'): one card per hero, its paper-doll token at 2x (HeroLooks), the player's badge,
## the name, an HP bar with the numbers inside whose colour steps at Bloodied (Palette's
## hp / hp_bloodied, a crack as the second cue; temporary HP as a pale ward past its end), the
## conditions as icons (StatusIcons, Concentration among them), Heroic Inspiration's candle;
## the acting hero's card raised (it stands out of the column) and edged in candle. A fallen hero is dimmed, with its death
## saves as pips. XP, potions and features live on the sheet now. A click on a card opens that
## hero's sheet (`picked`). View only. 0.11.0 T3: the purse after the name (a small coin and the
## gold in whole pieces, Shop.gold_short: "37", "1.5k"; the exact sum in the card's tooltip),
## hidden on a compact card.

signal picked(id: String)

const CARD_W := 168.0     # at UI scale 1.0
const TOKEN := 48.0       # the paper doll at 2x (its tiles are 24 px at 1x on the HUD)
const RAISE := 8.0        # the acting card stands out this much from the column

var ui_scale := 1.0
## Short of room (a big UI scale on a short window): the cards that aren't acting shrink to
## their token at 1x, the name and the bar; the acting hero's stays whole.
var compact := false:
	set(v):
		if v != compact:
			compact = v
			relayout()
## No pulsing (reduce motion): a low hero's bar is lit steadily.
var reduce_motion := false
var entries: Array = []
var _cards: Array = []
var _clock := 0.0


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	alignment = BoxContainer.ALIGNMENT_END
	add_theme_constant_override("separation", 3)


## One card per entry (the same entries as main.gd builds for the HUD): {id?, name, hp,
## max_hp, temp_hp?, acting, mine, color, statuses, token, inspiration?, dying?: {successes,
## failures}, dead?}.
func show_entries(list: Array) -> void:
	entries = list
	while _cards.size() < list.size():
		var holder := MarginContainer.new()   # indents the cards that aren't acting: the acting one stands out
		holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
		for side in ["margin_top", "margin_bottom", "margin_right"]:
			holder.add_theme_constant_override(side, 0)   # the theme's MarginContainer has 24 px
		add_child(holder)
		var c := Card.new()
		c.frames = self
		holder.add_child(c)
		_cards.append(c)
	for i in _cards.size():
		var c: Card = _cards[i]
		c.visible = i < list.size()
		c.get_parent().visible = c.visible
		if c.visible:
			c.entry = list[i]
			c.fill()
	relayout()


func set_ui_scale(s: float) -> void:
	ui_scale = s
	relayout()


func relayout() -> void:
	add_theme_constant_override("separation", roundi(3 * ui_scale))
	for c in _cards:
		c.relayout()
	reset_size()


## The height the cards would take at full size (the HUD makes them compact past half the window).
func full_height() -> float:
	var n := entries.size()
	return n * roundf((TOKEN + 4.0) * ui_scale) + maxf(0.0, n - 1) * roundf(3 * ui_scale)


## The card of hero `id` (tests and callouts), or null.
func card_of(id: String) -> Control:
	for c in _cards:
		if c.visible and str(c.entry.get("id", "")) == id:
			return c
	return null


func cards() -> Array:
	return _cards.filter(func(c): return c.visible)


func _process(delta: float) -> void:
	_clock += delta
	for c in _cards:
		if c.visible and c.low():
			c.pulse = 1.0 if reduce_motion else 0.5 + 0.5 * sin(_clock * TAU * 0.9)
			c.bar.queue_redraw()


## The words the frames show (the word count): the heroes' names.
func visible_words() -> PackedStringArray:
	var out := PackedStringArray()
	for c in cards():
		out.append_array(c.name_label.text.split(" ", false))
	return out


## A hero below a third of its HP (and still up): its bar pulses.
static func is_low(e: Dictionary) -> bool:
	return int(e["hp"]) > 0 and int(e["hp"]) * 3 < int(e["max_hp"])


class Card:
	extends PanelContainer
	var frames: PartyFrames
	var entry: Dictionary = {}
	var token: TextureRect
	var badge: Label
	var name_label: Label
	var bar: HpBar
	var icons: StatusIcons.Row
	var marks: Marks
	var coin: TextureRect   # 0.11.0 T3: the purse
	var gold_label: Label
	var pulse := 0.0
	var _hover := false

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_STOP
		var row := HBoxContainer.new()
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(row)
		var holder := Control.new()   # the token with its badge over the lower right
		holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(holder)
		token = HeroLooks.make_rect(PartyFrames.TOKEN)
		token.set_anchors_preset(Control.PRESET_FULL_RECT)
		holder.add_child(token)
		badge = Label.new()
		UiTheme.apply_label(badge, "caption")
		badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		badge.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
		holder.add_child(badge)
		var col := VBoxContainer.new()
		col.mouse_filter = Control.MOUSE_FILTER_IGNORE
		col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		col.alignment = BoxContainer.ALIGNMENT_CENTER
		row.add_child(col)
		var top := HBoxContainer.new()
		top.mouse_filter = Control.MOUSE_FILTER_IGNORE
		col.add_child(top)
		name_label = Label.new()
		UiTheme.apply_label(name_label, "secondary")
		name_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		name_label.clip_text = true
		name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		name_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		top.add_child(name_label)
		coin = TextureRect.new()   # 0.11.0 T3: the purse, short ("37", "1.5k"; the whole sum in the tooltip)
		coin.texture = InventoryPanel.coin_texture(32)
		coin.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		coin.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		coin.mouse_filter = Control.MOUSE_FILTER_IGNORE
		coin.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		top.add_child(coin)
		gold_label = Label.new()
		UiTheme.apply_label(gold_label, "caption")
		gold_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		gold_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		top.add_child(gold_label)
		marks = Marks.new()
		marks.mouse_filter = Control.MOUSE_FILTER_IGNORE
		top.add_child(marks)
		bar = HpBar.new()
		bar.card = self
		bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		col.add_child(bar)
		icons = StatusIcons.Row.new()
		icons.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		col.add_child(icons)
		mouse_entered.connect(func(): _hover = true; _restyle())
		mouse_exited.connect(func(): _hover = false; _restyle())

	func _gui_input(ev: InputEvent) -> void:
		if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
			accept_event()
			frames.picked.emit(str(entry.get("id", "")))

	func low() -> bool:
		return PartyFrames.is_low(entry)

	func acting() -> bool:
		return entry.get("acting", false)

	func fill() -> void:
		var e := entry
		token.texture = e.get("token")
		var hue := Palette.hero(int(e.get("color", 0)))
		badge.text = Palette.hero_badge(int(e.get("color", 0)))
		badge.add_theme_color_override("font_color", Palette.ink_on(hue))
		badge.add_theme_stylebox_override("normal", UiTheme.box(hue, Color(0, 0, 0, 0.7), 1, 2, 0))
		name_label.text = str(e["name"])
		name_label.add_theme_color_override("font_color", UiTheme.CANDLE if acting() else UiTheme.INK)
		gold_label.text = Shop.gold_short(int(e.get("gold_cp", 0)))
		marks.entry = e
		marks.queue_redraw()
		tooltip_text = _words(e)
		modulate = Color(1, 1, 1, 0.6) if int(e["hp"]) <= 0 else Color.WHITE
		if not low():
			pulse = 0.0
		bar.queue_redraw()
		relayout()

	## The card in words (its tooltip): "Mara, Human Fighter · HP 7/12 · Bloodied · Prone ...".
	func _words(e: Dictionary) -> String:
		var parts := PackedStringArray([("%s, %s" % [e["name"], e["title"]]) if e.has("title") else str(e["name"])])
		parts.append("HP %d/%d" % [int(e["hp"]), int(e["max_hp"])])
		if int(e.get("temp_hp", 0)) > 0:
			parts.append("%d temporary HP" % int(e["temp_hp"]))
		if int(e["hp"]) > 0 and Rules.is_bloodied(int(e["hp"]), int(e["max_hp"])):
			parts.append("Bloodied")
		var cond := str(e.get("cond", "ok"))
		if cond != "ok":
			parts.append(cond)
		if e.get("inspiration", false):
			parts.append("Heroic Inspiration%s" % (" (ready)" if e.get("inspiration_armed", false) else ""))
		if e.has("gold_cp"):
			parts.append("%s in the purse" % Shop.gold_text(int(e["gold_cp"])))
		var text := "  ·  ".join(parts)
		for it in e.get("statuses", []):
			text += "\n" + str(it["words"])
		return text + "\nClick: the character sheet"

	func relayout() -> void:
		var s := frames.ui_scale
		var small: bool = frames.compact and not acting()
		var t := roundf(PartyFrames.TOKEN * s * (0.5 if small else 1.0))
		var holder: Control = token.get_parent()
		holder.custom_minimum_size = Vector2(t, t)
		token.custom_minimum_size = Vector2.ZERO
		var b := roundf((11 if small else 15) * s)
		badge.custom_minimum_size = Vector2(b, b)
		badge.size = Vector2(b, b)
		badge.position = Vector2(t - b, t - b)
		var raise := roundf(PartyFrames.RAISE * s)
		custom_minimum_size = Vector2(roundf(PartyFrames.CARD_W * s) + (raise if acting() else 0.0), 0)
		var indent := 0 if acting() else int(raise)
		if get_parent().get_theme_constant("margin_left") != indent:
			get_parent().add_theme_constant_override("margin_left", indent)
		bar.custom_minimum_size = Vector2(0, roundf((13 if small else 16) * s))
		var shown := int(entry.get("inspiration", false)) + int(entry.get("concentrating", false))
		marks.custom_minimum_size = Vector2(roundf(15 * s) * shown, roundf(14 * s))
		name_label.visible = not small
		marks.visible = not small and shown > 0
		var purse: bool = not small and entry.has("gold_cp")
		coin.visible = purse
		gold_label.visible = purse
		coin.custom_minimum_size = Vector2(roundf(11 * s), roundf(11 * s))
		icons.show_items(entry.get("statuses", []) if not small else [], roundf(14 * s))
		icons.most = 6
		_restyle()

	func _restyle() -> void:
		var s := frames.ui_scale
		var edge := UiTheme.CANDLE if acting() else (Color(UiTheme.CANDLE, 0.6) if _hover else Color(UiTheme.EDGE, 0.9))
		var bg := Color("2e231b", 0.94) if acting() else Color(UiTheme.WOOD, 0.9)
		var sb := UiTheme.box(bg, edge, maxi(1, roundi((2.0 if acting() else 1.0) * s)), roundi(6 * s), roundi(2 * s))
		sb.content_margin_left = roundf(4 * s)
		sb.content_margin_right = roundf(6 * s)
		add_theme_stylebox_override("panel", sb)
		queue_redraw()


## The HP bar: the numbers inside, red-orange stepping to dark red at Bloodied (with a crack),
## temporary HP as a pale ward past the end, death saves as pips while dying.
class HpBar:
	extends Control
	var card

	func _draw() -> void:
		var e: Dictionary = card.entry
		if e.is_empty():
			return
		var s: float = card.frames.ui_scale
		var r := Rect2(Vector2.ZERO, size)
		var hp := int(e["hp"])
		var most := maxi(1, int(e["max_hp"]))
		var temp := int(e.get("temp_hp", 0))
		draw_rect(r, Color(0.06, 0.04, 0.03, 0.95))
		var inner := r.grow(-maxf(1.0, s))
		var bloodied := hp > 0 and Rules.is_bloodied(hp, most)
		var col := Palette.meaning("hp_bloodied") if bloodied else Palette.meaning("hp")
		if card.pulse > 0.0:
			col = col.lerp(Color(1.0, 0.85, 0.6), 0.35 * card.pulse)
		var span := float(most + temp)
		var fill_w := inner.size.x * clampf(hp / span, 0.0, 1.0)
		draw_rect(Rect2(inner.position, Vector2(fill_w, inner.size.y)), col)
		if temp > 0:
			var tw := inner.size.x * temp / span
			draw_rect(Rect2(inner.position + Vector2(fill_w, 0), Vector2(tw, inner.size.y)), Palette.meaning("temp_hp"))
		if bloodied:   # the second cue: a crack across the bar's end
			var x := inner.position.x + fill_w
			var pts := PackedVector2Array([Vector2(x - 6 * s, inner.position.y), Vector2(x - 2 * s, inner.get_center().y), Vector2(x - 5 * s, inner.end.y)])
			draw_polyline(pts, Color(0.05, 0.02, 0.02, 0.9), maxf(1.5, 2 * s), true)
		var fs := maxi(UiTheme.size("caption", s), 9)
		var font := UiTheme.font("label")
		var dying: Dictionary = e.get("dying", {})
		if hp <= 0 and not dying.is_empty() and not e.get("dead", false):
			# death saves: three for, three against
			var pr := inner.size.y * 0.32
			var x0 := inner.position.x + pr + 3 * s
			for k in 3:
				var c := Vector2(x0 + k * pr * 2.6, inner.get_center().y)
				if k < int(dying.get("successes", 0)):
					draw_circle(c, pr, Palette.GOOD)
				else:
					draw_arc(c, pr, 0, TAU, 12, Palette.GOOD, maxf(1.0, s), true)
			x0 = inner.end.x - pr - 3 * s
			for k in 3:
				var c := Vector2(x0 - k * pr * 2.6, inner.get_center().y)
				if k < int(dying.get("failures", 0)):
					draw_circle(c, pr, Palette.DOWN)
				else:
					draw_arc(c, pr, 0, TAU, 12, Palette.DOWN, maxf(1.0, s), true)
			return
		var text := "%d/%d" % [hp, most] + (" +%d" % temp if temp > 0 else "")
		var y := inner.get_center().y + fs * 0.36
		draw_string_outline(font, Vector2(inner.position.x, y), text, HORIZONTAL_ALIGNMENT_CENTER, inner.size.x, fs, maxi(2, roundi(3 * s)), Color(0.05, 0.03, 0.03, 0.95))
		draw_string(font, Vector2(inner.position.x, y), text, HORIZONTAL_ALIGNMENT_CENTER, inner.size.x, fs, UiTheme.INK)

	func text_px() -> int:
		return maxi(UiTheme.size("caption", card.frames.ui_scale), 9)


## Concentration's ring and Heroic Inspiration's candle, beside the name.
class Marks:
	extends Control
	var entry: Dictionary = {}

	func _draw() -> void:
		var x := size.x
		var side := size.y
		if entry.get("inspiration", false):
			x -= side
			var c := Vector2(x + side / 2.0, side / 2.0)
			var lit: bool = entry.get("inspiration_armed", false)
			draw_rect(Rect2(c + Vector2(-side * 0.16, -side * 0.05), Vector2(side * 0.32, side * 0.55)), UiTheme.INK)
			var flame := PackedVector2Array([c + Vector2(0, -side * 0.5), c + Vector2(side * 0.2, -side * 0.15), c + Vector2(0, -side * 0.02), c + Vector2(-side * 0.2, -side * 0.15)])
			draw_colored_polygon(flame, UiTheme.CANDLE if lit else Color(UiTheme.CANDLE, 0.45))
		if entry.get("concentrating", false):
			x -= side
			StatusIcons.draw_badge(self, "concentration", Rect2(Vector2(x, 0), Vector2(side, side)))
