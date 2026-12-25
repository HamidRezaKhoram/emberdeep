class_name TurnBar
extends PanelContainer
## The turn order over the map in a fight (DESIGN_NOTES B5): every creature the party has
## seen, in initiative order, left to right, with the round number. The one acting is lit
## and a little larger, the next hero to act says "next", a foe at half its Hit Points or
## fewer shows Bloodied (a crack across its token and the word in its tooltip), the down
## and the dead are crossed out, and in hot-seat "you" names the hero whose hands are on the
## controls. Under each chip's token, its status icons (StatusIcons: conditions and
## Concentration; the chip's tooltip names them with a one-line rule each). Hovering a chip lights that creature on the map; a click centres the
## view on it for a moment (`hovered`, `picked`: main.gd tells the map). View only.
##
## Fits any number of chips: each is as wide as the bar allows, up to CHIP_WIDTH (at UI
## scale 1.0); when the chips get too narrow for names, the names go and the tokens stay
## (the tooltip still names each one). Text never goes under UiTheme.SMALL.

signal hovered(id: String)   # "" when the pointer leaves the bar
signal picked(id: String)

const CHIP_WIDTH := 66.0     # at UI scale 1.0
const NAME_MIN := 50.0       # narrower chips show no name
const TOKEN := 30.0          # the token's size at UI scale 1.0
const SLOT := 12.0           # the status icons' size under the token (0.8.0: conditions)

var ui_scale := 1.0
## The width the bar may take (the map area less its margins); set by the HUD on relayout.
var max_width := 800.0
## (entry: Dictionary) -> Texture2D or null: the token's picture (main.gd: the map's art).
var texture_for: Callable
var entries: Array = []
var row: HBoxContainer
var round_label: Label
var _chips: Array = []       # reused: {root, token, name, tag, slot}
var _shown_key := ""


func _init() -> void:
	theme_type_variation = "Banner"
	mouse_filter = Control.MOUSE_FILTER_STOP   # a click on the bar is not a click on the map
	row = HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(row)
	round_label = Label.new()
	round_label.theme_type_variation = "Note"
	round_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	round_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	round_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(round_label)
	mouse_exited.connect(func(): hovered.emit(""))
	visible = false


## The turn bar's entries from the rules state (read only), in initiative order:
## {id, name, hero, color, hp, max_hp, bloodied, down, dead, acting, next, yours, key, cls}.
## acting_id: the creature the screen shows acting (the Presenter's, while a creature's turn
## plays back; else GameState.current_actor()). seen: (id) -> bool, foes the party has seen.
## local_peer: this machine; hero_color: (color index) -> Color.
static func entries_from_state(acting_id: String, seen: Callable, local_peer: int, hero_color: Callable) -> Array:
	var out: Array = []
	if GameState.mode != "combat":
		return out
	var order: Array = GameState.initiative
	var acting_at := order.find(acting_id)
	if acting_at < 0:
		acting_at = order.find(GameState.current_actor())
	# the next hero who will act after the one acting now (the down and the dead pass)
	var next_id := ""
	for k in range(1, order.size() + 1):
		var id := str(order[(maxi(acting_at, 0) + k) % order.size()])
		if GameState.players.has(id) and id != str(order[maxi(acting_at, 0)]):
			var h: Dictionary = GameState.players[id]
			if int(h["hp"]) > 0 and not h.get("dead", false):
				next_id = id
				break
	var locals := 0
	for id in GameState.player_order:
		if int(GameState.players[id]["owner"]) == local_peer:
			locals += 1
	for i in order.size():
		var id := str(order[i])
		var e := {"id": id, "acting": i == acting_at, "next": id == next_id}
		if GameState.players.has(id):
			var h: Dictionary = GameState.players[id]
			e.merge({"name": str(h["name"]), "hero": true, "color": hero_color.call(int(h.get("color", 0))), "badge": Palette.hero_badge(int(h.get("color", 0))), "hp": int(h["hp"]), "max_hp": int(h["max_hp"]),
				"down": int(h["hp"]) <= 0, "dead": h.get("dead", false), "cls": str(h.get("class", "")), "key": "",
				"yours": int(h["owner"]) == local_peer, "hot_seat": locals > 1})
		elif GameState.monsters.has(id):
			if seen.is_valid() and not seen.call(id):
				continue   # foes only once the party has seen them
			var m: Dictionary = GameState.monsters[id]
			e.merge({"name": str(m["name"]), "hero": false, "color": Palette.FOE, "hp": int(m["hp"]), "max_hp": int(m["max_hp"]),
				"down": int(m["hp"]) <= 0, "dead": false, "cls": "", "key": str(m["key"]), "yours": false, "hot_seat": false})
		else:
			continue
		e["bloodied"] = Rules.is_bloodied(int(e["hp"]), int(e["max_hp"]))
		e["conditions"] = StatusIcons.ids_of(GameState.players[id] if e["hero"] else GameState.monsters[id])   # 0.8.0 T1: status icons
		e["statuses"] = StatusIcons.of(GameState.players[id] if e["hero"] else GameState.monsters[id])   # 0.8.0: conditions, Concentration
		out.append(e)
	return out


## The words for a chip's tooltip and for tests: "Goblin  ·  Bloodied  ·  acting now".
static func chip_words(e: Dictionary) -> String:
	var parts := PackedStringArray([str(e["name"]).capitalize() if not e["hero"] else str(e["name"])])
	if e["hero"]:
		parts.append("HP %d/%d" % [int(e["hp"]), int(e["max_hp"])])
	else:
		parts.append(Rules.health_word(int(e["hp"]), int(e["max_hp"])))
	if e.get("dead", false):
		parts.append("dead")
	elif e["hero"] and e["down"]:
		parts.append("down")
	for cid in e.get("conditions", []):
		parts.append(GameData.conditions[cid].name)
	if e["acting"]:
		parts.append("acting now")
	elif e["next"]:
		parts.append("next")
	var text := "  ·  ".join(parts)
	for it in e.get("statuses", []):
		text += "\n" + str(it["words"])
	return text


## Shows the bar for `list` (entries_from_state()), or hides it when it is empty.
func show_entries(list: Array, round_num: int) -> void:
	entries = list
	visible = not list.is_empty()
	if not visible:
		return
	round_label.text = "Round\n%d" % round_num
	while _chips.size() < list.size():
		_chips.append(_make_chip())
	for i in _chips.size():
		var c: Dictionary = _chips[i]
		c["root"].visible = i < list.size()
		if i < list.size():
			_fill(c, list[i])
	_layout()


## Sizes the chips to fit `max_width` (call after show_entries and on resize or scale).
## Every chip gets the same width, up to CHIP_WIDTH; the acting and next chips at least
## enough for their word ("now", "you", "next"), the rest share what is left. Names show
## only when the chips are wide enough for them.
func _layout() -> void:
	var s := ui_scale
	var n := maxi(1, entries.size())
	var sep := maxf(1.0, roundf(3.0 * s))
	row.add_theme_constant_override("separation", int(sep))
	var pad := get_theme_stylebox("panel").get_minimum_size().x if has_theme_stylebox("panel") else 0.0
	round_label.custom_minimum_size = Vector2.ZERO
	var avail := max_width - pad - round_label.get_combined_minimum_size().x - sep * n - 2.0
	var font := round_label.get_theme_font("font")
	var fs := round_label.get_theme_font_size("font_size")
	var tag_w := ceilf(font.get_string_size("next", HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x) + 4.0
	var tagged := 0
	for e in entries:
		if e["acting"] or e["next"]:
			tagged += 1
	var w := floorf(minf(CHIP_WIDTH * s, avail / n))
	var w_tag := w
	if w < tag_w and n > tagged:
		w_tag = tag_w
		w = floorf(minf(CHIP_WIDTH * s, (avail - tagged * tag_w) / (n - tagged)))
	w = maxf(w, 8.0)
	var names := w >= NAME_MIN * s
	for i in _chips.size():
		var c: Dictionary = _chips[i]
		if not c["root"].visible:
			continue
		var e: Dictionary = entries[i]
		var cw := w_tag if (e["acting"] or e["next"]) else w
		c["root"].custom_minimum_size = Vector2(cw, 0)   # the acting chip is lit, not wider: the row never jumps
		c["name"].visible = names
		c["name"].custom_minimum_size = Vector2(maxf(0.0, cw - 4), 0)
		var t := maxf(6.0, minf(TOKEN * s, w - 4))
		c["token"].custom_minimum_size = Vector2(t, t)
		c["slot"].custom_minimum_size = Vector2(t, SLOT * s)
		var icons: StatusIcons.Row = c["icons"]
		icons.most = maxi(1, int((cw - 2.0) / (SLOT * s + 1.0)) - 1)
		icons.show_items(e.get("statuses", []), SLOT * s)
	reset_size()


func set_ui_scale(s: float) -> void:
	ui_scale = s
	if visible:
		_layout()


func _make_chip() -> Dictionary:
	var root := PanelContainer.new()
	root.theme_type_variation = "Bare"
	root.mouse_filter = Control.MOUSE_FILTER_STOP
	row.add_child(root)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 1)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(col)
	var token := _Token.new()
	token.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	token.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(token)
	var slot := HBoxContainer.new()   # status icons (0.8.0): StatusIcons.Row
	slot.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	slot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	slot.alignment = BoxContainer.ALIGNMENT_CENTER
	col.add_child(slot)
	var icons := StatusIcons.Row.new()
	icons.mouse_filter = Control.MOUSE_FILTER_IGNORE   # the chip's tooltip names them
	slot.add_child(icons)
	var name_label := Label.new()
	name_label.theme_type_variation = "Note"
	name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	name_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	name_label.clip_text = true
	name_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(name_label)
	var tag_label := Label.new()   # "now", "you", "next": kept even when names don't fit
	tag_label.theme_type_variation = "Note"
	tag_label.clip_text = true
	tag_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	tag_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(tag_label)
	var c := {"root": root, "token": token, "name": name_label, "tag": tag_label, "slot": slot, "icons": icons, "id": ""}
	root.mouse_entered.connect(func(): hovered.emit(str(c["id"])))
	root.gui_input.connect(func(ev: InputEvent):
		if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
			picked.emit(str(c["id"])))
	return c


func _fill(c: Dictionary, e: Dictionary) -> void:
	c["id"] = e["id"]
	var tag := ""
	if e["acting"]:
		tag = "you" if e.get("yours", false) and e.get("hot_seat", false) else "now"
	elif e["next"]:
		tag = "next"
	var name := str(e["name"])
	if not e["hero"]:
		name = name.capitalize()
	c["name"].text = name
	c["name"].add_theme_color_override("font_color", UiTheme.CANDLE if e["acting"] else (UiTheme.INK if e["hero"] else UiTheme.MUTED))
	c["tag"].text = tag
	c["tag"].add_theme_color_override("font_color", UiTheme.CANDLE if e["acting"] else UiTheme.INK)
	c["root"].tooltip_text = chip_words(e)
	var tok: _Token = c["token"]
	tok.entry = e
	tok.texture = texture_for.call(e) if texture_for.is_valid() else null
	tok.queue_redraw()


## The id under a chip (tests): "" if none.
func chip_id(i: int) -> String:
	return str(_chips[i]["id"]) if i < _chips.size() and _chips[i]["root"].visible else ""


## The chip of creature `id` (tests and the picture's checks), or null.
func chip_of(id: String) -> Control:
	for c in _chips:
		if c["root"].visible and c["id"] == id:
			return c["root"]
	return null


## A chip's token: the creature's picture or a shape (a circle for a hero, a square for a
## foe: the shape is the second cue beside colour), a ring when acting, a crack when
## Bloodied, a cross when down or dead.
class _Token:
	extends Control
	var entry: Dictionary = {}
	var texture: Texture2D

	func _draw() -> void:
		if entry.is_empty():
			return
		var r := Rect2(Vector2.ZERO, size)
		var c: Color = entry.get("color", Color.WHITE)
		var hero: bool = entry["hero"]
		var dim := 1.0 if not entry["down"] and not entry.get("dead", false) else 0.45
		var center := size / 2.0
		var rad := minf(size.x, size.y) / 2.0
		if entry["acting"]:
			draw_circle(center, rad, Color(UiTheme.CANDLE, 0.28))
		if texture:
			var inner := r.grow(-rad * 0.12)
			var mod: Color = c if hero and entry.get("tint", false) else Color.WHITE   # the grey hero.png takes the player's colour
			draw_texture_rect(texture, inner, false, Color(mod.r * dim, mod.g * dim, mod.b * dim, 1.0))
		elif hero:
			draw_circle(center, rad * 0.78, Color(c.r * dim, c.g * dim, c.b * dim))
			draw_string(ThemeDB.fallback_font, Vector2(0, center.y + rad * 0.32), str(entry["name"]).left(1), HORIZONTAL_ALIGNMENT_CENTER, size.x, int(rad * 0.9), Color.BLACK)
		else:
			var sq := r.grow(-rad * 0.22)
			draw_rect(sq, Color(c.r * dim, c.g * dim, c.b * dim))
			draw_string(ThemeDB.fallback_font, Vector2(0, center.y + rad * 0.32), str(entry["name"]).left(1).to_upper(), HORIZONTAL_ALIGNMENT_CENTER, size.x, int(rad * 0.9), Color(1, 1, 1, dim))
		# friend or foe by shape too: a round rim for a hero, a square one for a foe
		var rim := Color(c, 0.95)
		if hero:
			draw_arc(center, rad * 0.95, 0, TAU, 28, rim, maxf(1.5, rad * 0.1), true)
		else:
			draw_rect(r.grow(-rad * 0.08), rim, false, maxf(1.5, rad * 0.1))
		if entry["acting"]:
			draw_arc(center, rad, 0, TAU, 32, Palette.ACTIVE, maxf(2.0, rad * 0.14), true)
		if hero and entry.has("badge"):
			_draw_badge(entry)
		if entry.get("bloodied", false) and not hero:
			TurnBar.draw_crack(self, center, rad)
		if entry["down"] or entry.get("dead", false):
			var k := rad * 0.6
			draw_line(center - Vector2(k, k), center + Vector2(k, k), Palette.DOWN, maxf(2.0, rad * 0.14), true)
			draw_line(center + Vector2(-k, k), center + Vector2(k, -k), Palette.DOWN, maxf(2.0, rad * 0.14), true)

	## The hero's player number (1-6) in its colour at the lower right: Palette's second cue.
	func _draw_badge(e: Dictionary) -> void:
		var c: Color = e.get("color", Color.WHITE)
		var side := clampf(minf(size.x, size.y) * 0.36, 10.0, 18.0)
		var r := Rect2(size - Vector2(side, side), Vector2(side, side))
		draw_rect(r.grow(1), Color(0.05, 0.03, 0.04, 0.85))
		draw_rect(r, c)
		draw_string(ThemeDB.fallback_font, r.position + Vector2(0, side * 0.82), str(e["badge"]), HORIZONTAL_ALIGNMENT_CENTER, side, int(side * 0.85), Palette.ink_on(c))


## Bloodied's mark, shared with the map's tokens: a jagged crack across the upper right,
## dark under a blood-red line, so it reads on light and dark art alike.
static func draw_crack(ci: CanvasItem, center: Vector2, rad: float) -> void:
	var pts := PackedVector2Array([center + Vector2(rad * 0.15, -rad * 0.95), center + Vector2(rad * 0.3, -rad * 0.4),
		center + Vector2(rad * 0.05, -rad * 0.15), center + Vector2(rad * 0.45, rad * 0.25), center + Vector2(rad * 0.35, rad * 0.6)])
	ci.draw_polyline(pts, Color(0.05, 0.02, 0.02, 0.9), maxf(3.0, rad * 0.22), true)
	ci.draw_polyline(pts, Palette.BLOODIED, maxf(1.5, rad * 0.1), true)
