class_name ShopScreen
extends UiScreen
## Trading with the peddler (0.11.0 T3; scripts/core/shop.gd): the world's peddler and their
## greeting, the purse (the five coins on hover), the wares with Buy and their SRD price, what
## the hero carries with Sell and the half the peddler pays, and the card of the ware or item
## under the mouse or the focus (InventoryPanel.build_card). A dimmed Buy or Sell says why in its
## tooltip and in the line under the lists when it has the focus (the rules' own words:
## Shop.buy_problem / sell_problem), and the status line says why no trade can happen at all
## (from afar, in a fight). View only: Buy and Sell emit `intent_requested` with
## {type: "buy" | "sell", actor, key}; main.gd sends it and the host checks again.
##
## Opened by the bar's Trade button (only where the peddler stands), M, or the inventory's Trade.
## Keyboard and pad as the other screens: arrows / D-pad between the buttons, Enter / A presses,
## LB / RB the previous or next hero, Esc / B or M closes. Fits 1280x720 at UI scale 1; on a
## narrow window at a big scale the columns stack and scroll.
##
## API: open(hero_id), close(), refresh(), model(gs, hero) (pure: tests read it),
## draw_peddlers(layer, area, tile_px) (the map's figure, view only), buy_buttons, sell_buttons.

signal intent_requested(intent: Dictionary)
signal closed

const WIDTH := 1200.0
const HEIGHT := 640.0
const COLUMN_MIN := 300.0   # a column's width at scale 1, at least, for three side by side
const ROW_ICON := 24.0

var hero_id := ""
var panel: PanelContainer
var scroll: ScrollContainer
var body: BoxContainer
var title_label: Label
var line_label: Label
var status_label: Label
var purse: HBoxContainer
var purse_label: Label
var wares_box: VBoxContainer
var pack_box: VBoxContainer
var card_holder: PanelContainer
var card_box: VBoxContainer
var reason_label: Label
var prev_button: Button
var next_button: Button
var close_button: Button
var buy_buttons: Array[Button] = []
var sell_buttons: Array[Button] = []
var _columns: Array = []
var _model: Dictionary = {}
var _shown_key := ""


func _init() -> void:
	super()
	mouse_filter = Control.MOUSE_FILTER_STOP
	var dim := ColorRect.new()
	dim.color = UiTheme.DIM
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(dim)
	panel = PanelContainer.new()
	add_child(panel)
	var outer := VBoxContainer.new()
	outer.add_theme_constant_override("separation", 6)
	panel.add_child(outer)
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 10)
	outer.add_child(header)
	title_label = label(header, "", "Heading")
	title_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	title_label.clip_text = true
	purse = HBoxContainer.new()
	purse.add_theme_constant_override("separation", 4)
	purse.mouse_filter = Control.MOUSE_FILTER_PASS
	purse.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	header.add_child(purse)
	var coin := TextureRect.new()
	coin.texture = InventoryPanel.coin_texture(32)
	coin.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	coin.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	coin.mouse_filter = Control.MOUSE_FILTER_PASS
	sized(coin, Vector2(20, 20))
	purse.add_child(coin)
	purse_label = label(purse, "", "BannerLabel")
	purse_label.mouse_filter = Control.MOUSE_FILTER_PASS
	prev_button = button(header, "‹ Hero", func(): _step(-1), "Small")
	next_button = button(header, "Hero ›", func(): _step(1), "Small")
	close_button = button(header, "Close", close, "Small")
	for b in [prev_button, next_button, close_button]:
		b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	line_label = note(outer, "", "Story")
	status_label = note(outer, "", "Status")
	scroll = ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	outer.add_child(scroll)
	body = BoxContainer.new()
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 10)
	scroll.add_child(body)
	wares_box = _column("Wares")
	pack_box = _column("Yours to sell")
	card_holder = PanelContainer.new()
	card_holder.theme_type_variation = "Card"
	card_holder.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card_holder.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_child(card_holder)
	_columns.append(card_holder)
	card_box = VBoxContainer.new()
	card_box.add_theme_constant_override("separation", 4)
	card_holder.add_child(card_box)
	reason_label = note(outer, "", "Caption")
	resized.connect(_fit)
	ui_scale_changed.connect(func(_s): _fit(); refresh())
	visible = false


func _column(heading: String) -> VBoxContainer:
	var p := PanelContainer.new()
	p.theme_type_variation = "Card"
	p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	p.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_child(p)
	_columns.append(p)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 3)
	p.add_child(box)
	label(box, heading, "Subheading")
	var rows := VBoxContainer.new()
	rows.add_theme_constant_override("separation", 3)
	box.add_child(rows)
	return rows


func _fit() -> void:
	var margin := 24.0 * ui_scale
	var width := minf(WIDTH * ui_scale, size.x - 2 * margin)
	var height := minf(HEIGHT * ui_scale, size.y - 2 * margin)
	panel.offset_left = (size.x - width) / 2.0
	panel.offset_right = panel.offset_left + width
	panel.offset_top = (size.y - height) / 2.0
	panel.offset_bottom = panel.offset_top + height
	body.vertical = width - 40.0 * ui_scale < 3 * COLUMN_MIN * ui_scale


func open(id: String) -> void:
	hero_id = id
	_shown_key = ""
	visible = true
	refresh()
	_fit()
	_focus_first(buy_buttons.filter(func(b): return not b.disabled) + sell_buttons.filter(func(b): return not b.disabled) + buy_buttons + [close_button])


## Focus a control on the next frame, if it is still on screen by then.
## The first enabled control among `candidates`, focused on the next frame (UiScreen.focus_first,
## safe when the screen is gone by then).
func _focus_first(candidates: Array) -> void:
	for c in candidates:
		if c is Control and c.is_visible_in_tree() and c.focus_mode != Control.FOCUS_NONE and not (c is BaseButton and c.disabled):
			_focus_later(c)
			return


static func _focus_later(c: Control) -> void:
	(func(): if is_instance_valid(c) and c.is_inside_tree() and c.is_visible_in_tree(): c.grab_focus()).call_deferred()


func close() -> void:
	if not visible:
		return
	visible = false
	if is_inside_tree():
		get_viewport().gui_release_focus()
	closed.emit()


func _step(by: int) -> void:
	var order: Array = GameState.player_order
	if order.is_empty():
		return
	hero_id = str(order[posmod(order.find(hero_id) + by, order.size())])
	refresh()


func _unhandled_input(event: InputEvent) -> void:
	if not is_visible_in_tree():
		return
	if UiScreen.is_back(event) or (InputMap.has_action("trade") and event.is_action_pressed("trade")) or (InputMap.has_action("pause") and event.is_action_pressed("pause")):
		close()
		get_viewport().set_input_as_handled()
	elif (InputMap.has_action("bar_prev") and event.is_action_pressed("bar_prev")) or (event is InputEventKey and event.pressed and event.keycode == KEY_PAGEUP):
		_step(-1)
		get_viewport().set_input_as_handled()
	elif (InputMap.has_action("bar_next") and event.is_action_pressed("bar_next")) or (event is InputEventKey and event.pressed and event.keycode == KEY_PAGEDOWN):
		_step(1)
		get_viewport().set_input_as_handled()
	elif event is InputEventKey or event is InputEventJoypadButton:
		get_viewport().set_input_as_handled()


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and not panel.get_global_rect().has_point(event.global_position):
		close()
		accept_event()


## Everything the screen shows, for a hero (pure: tests read it): {title, line, gold_cp,
## problem, wares: [{key, name, price_cp, price, rarity, category, ok, why}], pack: [{key, n,
## name, label, price_cp, price, ok, why}]}.
static func model(gs: Node, h: Dictionary) -> Dictionary:
	var p := Shop.peddler(gs)
	var wares: Array = []
	for o in Shop.offer(gs, int(gs.dungeon_level)):
		var why := Shop.buy_problem(gs, h, str(o["key"]))
		wares.append({"key": o["key"], "name": Shop.item_name(gs, str(o["key"])), "price_cp": int(o["price_cp"]), "price": Shop.gold_text(int(o["price_cp"])),
			"rarity": o["rarity"], "category": o["category"], "ok": why == "", "why": why})
	var pack: Array = []
	for st in Shop.stacks(h):
		var key := str(st["key"])
		var why := Shop.sell_problem(gs, h, key) if key != "" else "The peddler has no use for that."
		var name := Shop.item_name(gs, key, str(st.get("flavor", "")))
		name = name.left(1).to_upper() + name.substr(1)   # a curio's words start the row like every other name
		pack.append({"key": key, "n": int(st["n"]), "name": name, "label": name + ("  ×%d" % int(st["n"]) if int(st["n"]) > 1 else ""),
			"price_cp": Shop.sell_price(key), "price": Shop.gold_text(Shop.sell_price(key)), "ok": why == "", "why": why,
			"category": str(GameData.item(key).get("category", "")) if key != "" else "", "flavor": str(st.get("flavor", ""))})
	return {"title": Shop.peddler_title(gs), "line": str(p.get("line", "")), "gold_cp": Inventory.gold(h), "problem": Shop.problem(gs, h),
		"wares": wares, "pack": pack, "hero": str(h["name"])}


func refresh() -> void:
	if not visible:
		return
	if not GameState.players.has(hero_id):
		close()
		return
	var had := get_viewport().gui_get_focus_owner() if is_inside_tree() else null
	var buy_focus := buy_buttons.find(had)
	var sell_focus := sell_buttons.find(had)
	var h: Dictionary = GameState.players[hero_id]
	_model = model(GameState, h)
	title_label.text = _model["title"]
	line_label.text = _model["line"]
	line_label.visible = _model["line"] != ""
	purse_label.text = "%s: %s" % [_model["hero"], Shop.gold_text(int(_model["gold_cp"]))]
	purse.tooltip_text = Shop.coins_text(int(_model["gold_cp"]))
	purse_label.tooltip_text = purse.tooltip_text
	status_label.text = ("! " + _model["problem"]) if _model["problem"] != "" else ""
	status_label.visible = _model["problem"] != ""
	prev_button.visible = GameState.player_order.size() > 1
	next_button.visible = prev_button.visible
	buy_buttons = _fill(wares_box, _model["wares"], "Buy", true)
	sell_buttons = _fill(pack_box, _model["pack"], "Sell", false)
	if _model["pack"].is_empty():
		note(pack_box, "Nothing carried yet.")
	if _shown_key == "" and not _model["wares"].is_empty():
		_show(str(_model["wares"][0]["key"]), "")
	else:
		_show(_shown_key, "")
	_fit()
	if buy_focus >= 0 and not buy_buttons.is_empty():
		_focus_later(buy_buttons[mini(buy_focus, buy_buttons.size() - 1)])
	elif sell_focus >= 0:
		_focus_later(sell_buttons[mini(sell_focus, sell_buttons.size() - 1)] if not sell_buttons.is_empty() else (buy_buttons[0] if not buy_buttons.is_empty() else close_button))


func _fill(box: VBoxContainer, entries: Array, verb: String, buying: bool) -> Array[Button]:
	for c in box.get_children():
		box.remove_child(c)
		c.queue_free()
	var out: Array[Button] = []
	for e in entries:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 6)
		row.mouse_filter = Control.MOUSE_FILTER_PASS
		box.add_child(row)
		var pic := TextureRect.new()
		pic.texture = InventoryPanel.icon(str(e["key"]), str(e["category"]))
		pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		pic.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		pic.mouse_filter = Control.MOUSE_FILTER_PASS
		sized(pic, Vector2(ROW_ICON, ROW_ICON))
		pic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(pic)
		var n := label(row, str(e.get("label", e["name"])), "Body")
		n.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		n.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		n.clip_text = true
		n.mouse_filter = Control.MOUSE_FILTER_PASS
		n.tooltip_text = str(e["name"])
		if buying:
			n.add_theme_color_override("font_color", InventoryPanel.rarity_color(str(e["rarity"])) if str(e["rarity"]) != "mundane" else UiTheme.INK)
		var key := str(e["key"])
		var b := button(row, "%s · %s" % [verb, e["price"]] if int(e["price_cp"]) > 0 else verb, func(): intent_requested.emit({"type": "buy" if buying else "sell", "actor": hero_id, "key": key}), "Small")
		b.disabled = not e["ok"]
		b.focus_mode = Control.FOCUS_ALL   # dimmed, it still takes the focus: the pad reads why below
		b.tooltip_text = e["why"] if not e["ok"] else "%s %s for %s." % [verb, e["name"], e["price"]]
		b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var line: String = ("%s %s: %s" % [verb, e["name"], e["why"]]) if not e["ok"] else ("%s %s for %s." % [verb, e["name"], e["price"]])
		var flavor := str(e.get("flavor", ""))
		var show := func(): _show(key, line, flavor)
		b.focus_entered.connect(show)
		b.mouse_entered.connect(show)
		row.mouse_entered.connect(show)
		out.append(b)
	return out


func _show(key: String, line: String, flavor := "") -> void:
	_shown_key = key
	if line != "":
		reason_label.text = line
	for c in card_box.get_children():
		card_box.remove_child(c)
		c.queue_free()
	if key == "" and flavor == "":
		note(card_box, "Point at a ware to see its card.")
		return
	var h: Dictionary = GameState.players.get(hero_id, {})
	if h.is_empty():
		return
	var c := InventoryPanel.card_model(GameState, h, {"key": key, "n": 1, "flavor": flavor}, false)
	InventoryPanel.build_card(self, card_box, c)


# --- the peddler on the map (view only) ------------------------------------------------------------

## Draws the peddler in each room of this level where they stand and the party has seen (a
## hooded figure with a lantern and a pack; no creature, blocks nothing). `layer` is the map's
## token layer, `area` the visible tiles, `tile_px` a square's side.
static func draw_peddlers(layer: CanvasItem, area: Rect2i, tile_px: int) -> void:
	if GameState.dungeon == null:
		return
	for r in Shop.peddler_rooms(GameState):
		var t := Shop.peddler_tile(GameState, int(r))
		if not area.has_point(t) or not GameState.dungeon.revealed.get(t, false):
			continue
		var o := Vector2(t * tile_px)
		var s := float(tile_px)
		var cloak := Color("5a4a7a")
		var c := o + Vector2(s * 0.5, s * 0.5)
		layer.draw_set_transform(c + Vector2(0, s * 0.36), 0.0, Vector2(1.0, 0.38))
		layer.draw_circle(Vector2.ZERO, s * 0.38, Color(0, 0, 0, 0.35))   # its shadow
		layer.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		var fig := PackedVector2Array([c + Vector2(-s * 0.26, s * 0.36), c + Vector2(s * 0.26, s * 0.36), c + Vector2(s * 0.12, -s * 0.08), c + Vector2(-s * 0.12, -s * 0.08)])
		layer.draw_colored_polygon(fig, cloak)
		layer.draw_polyline(fig + PackedVector2Array([fig[0]]), Color(0.08, 0.05, 0.05), maxf(1.0, s * 0.05), true)
		layer.draw_circle(c + Vector2(0, -s * 0.18), s * 0.13, cloak.lightened(0.15))   # the hood
		layer.draw_circle(c + Vector2(0, -s * 0.16), s * 0.07, Color("2a1e18"))
		layer.draw_rect(Rect2(c + Vector2(-s * 0.36, -s * 0.02), Vector2(s * 0.18, s * 0.26)), Color("8a6440"))   # the pack
		layer.draw_circle(c + Vector2(s * 0.3, s * 0.06), s * 0.08, Color("f0c070"))   # the lantern
		layer.draw_circle(c + Vector2(s * 0.3, s * 0.06), s * 0.16, Color(1.0, 0.8, 0.4, 0.18))
