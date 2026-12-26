class_name InventoryPanel
extends UiScreen
## The inventory (0.11.0 T3; ROADMAP 0.11.0 "Gold and gear"): what a hero carries as stacks with
## their icons, the purse in gold (the five coins on hover), what is equipped and attuned, and a
## card for the picked item (name in its rarity's colour beside the rarity's name, the item's
## text, whether the engine plays it or "the GM may make something of it", what it is worth and
## what the peddler pays) with Equip / Unequip, Attune, Use, Give (to the ally next to you) and
## Drop. Opened from the sheet's Carried card, the bar's pack button or O. Over the game, which
## goes on underneath. View only, like every screen: a button emits `intent_requested` with the
## item contract's intent and main.gd sends it; the host checks everything again.
##
## A dimmed button says why in its tooltip and, for the pad, in the line under the buttons when
## it has the focus (`reason_label`). The reasons come from `why_not()`: T2's
## `Inventory.problem(gs, hero, intent)` when the engine has it, else the few rules checked here
## (the turn, the fight, the ally next to you, Inventory.can_attune).
##
## Keyboard and pad: the arrows / D-pad move between the rows and the card's buttons, Enter / A
## presses, LB / RB (or PgUp / PgDn) step to the previous or next hero, Esc / B or O closes.
## Fits 1280x720 at UI scale 1; on a narrow window at a big scale the card goes under the list
## and the whole scrolls.
##
## API: open(hero_id), close(), refresh() (main.gd on every state change), select(key_or_index),
## model(gs, hero, mine) and card_model(gs, hero, stack, mine) (pure: tests read them),
## why_not(gs, hero, intent), icon(key) (ItemIcons.texture when T5's icons are in, else a stub
## square by category), RARITY_COLORS / rarity_color(r), coin_texture(px).

signal intent_requested(intent: Dictionary)
signal trade_requested(hero_id: String)
signal closed

const WIDTH := 1040.0       # the panel at UI scale 1, at most
const HEIGHT := 600.0
const LIST_W := 420.0       # the list's width at scale 1 beside the card
const CARD_W := 420.0
const ICON := 28.0          # a row's icon at scale 1
const CARD_ICON := 56.0
## Each rarity's colour on the panels (with its name beside it: the second cue). 4.5:1 on Card.
const RARITY_COLORS := {
	"mundane": Color("cdbfa3"), "common": Color("efe3c8"), "uncommon": Color("8fdc8a"), "rare": Color("8cbcf5"),
	"very_rare": Color("d4a8f0"), "legendary": Color("f5b06a"), "artifact": Color("f58c7a"),
}
const RARITY_NAMES := {"mundane": "Mundane", "common": "Common", "uncommon": "Uncommon", "rare": "Rare", "very_rare": "Very Rare",
	"legendary": "Legendary", "artifact": "Artifact"}
## A stand-in icon's colour by category (until T5's art/items/ icons are in).
const CATEGORY_COLORS := {"weapon": Color("9aa3b5"), "armor": Color("7f8794"), "shield": Color("8a6a45"), "ammunition": Color("b08a5a"),
	"tool": Color("a07850"), "gear": Color("8c7a5c"), "pack": Color("8c6a48"), "potion": Color("c0485a"), "scroll": Color("d8cba0"),
	"wondrous": Color("8a6fc0"), "ring": Color("d8a838"), "rod": Color("9a7a50"), "staff": Color("7a5a38"), "wand": Color("6a90c8"),
	"coin": Color("d8a838"), "": Color("6b5235")}
const SLOTS := ["main_hand", "off_hand", "armor", "shield"]
const MAX_ATTUNED := 3   # SRD 5.2.1: three attuned items at most (the item contract; T2 enforces it)
const SLOT_NAMES := {"main_hand": "Main hand", "off_hand": "Off hand", "armor": "Armor", "shield": "Shield"}

var hero_id := ""
var selected := -1           # index into the model's stacks
var panel: PanelContainer
var scroll: ScrollContainer
var body: BoxContainer
var list_box: VBoxContainer
var card_holder: PanelContainer
var card_box: VBoxContainer
var title_label: Label
var purse: HBoxContainer
var purse_label: Label
var attuned_label: Label
var equipped_label: Label
var reason_label: Label
var trade_button: Button
var prev_button: Button
var next_button: Button
var close_button: Button
var rows: Array[Button] = []
var action_buttons: Array[Button] = []
## main.gd sets this: which heroes this screen may act for ((id) -> bool).
var is_mine: Callable = func(_id: String) -> bool: return true
var _model: Dictionary = {}

static var _icon_cache: Dictionary = {}
static var _icons_script: Variant = false   # T5's ItemIcons (a Script), null when absent; false: not looked yet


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
	purse = purse_box(header)
	purse_label = purse.get_child(1)
	attuned_label = label(header, "", "Caption")
	attuned_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	trade_button = button(header, "Trade", func(): trade_requested.emit(hero_id), "Small")
	prev_button = button(header, "‹ Hero", func(): _step(-1), "Small")
	next_button = button(header, "Hero ›", func(): _step(1), "Small")
	close_button = button(header, "Close", close, "Small")
	for b in [trade_button, prev_button, next_button, close_button]:
		b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	equipped_label = note(outer, "", "Note")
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
	var list_panel := PanelContainer.new()
	list_panel.theme_type_variation = "Card"
	list_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_child(list_panel)
	list_box = VBoxContainer.new()
	list_box.add_theme_constant_override("separation", 3)
	list_panel.add_child(list_box)
	card_holder = PanelContainer.new()
	card_holder.theme_type_variation = "Card"
	card_holder.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sized(card_holder, Vector2(CARD_W, 0))
	body.add_child(card_holder)
	card_box = VBoxContainer.new()
	card_box.add_theme_constant_override("separation", 4)
	card_holder.add_child(card_box)
	resized.connect(_fit)
	ui_scale_changed.connect(func(_s): _fit(); refresh())
	visible = false


## The purse: a coin and the gold, the five coins on hover. Returns the box (its label is child 1).
func purse_box(parent: Control) -> HBoxContainer:
	var box := HBoxContainer.new()
	box.add_theme_constant_override("separation", 4)
	box.mouse_filter = Control.MOUSE_FILTER_PASS
	box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	parent.add_child(box)
	var coin := TextureRect.new()
	coin.texture = coin_texture(32)
	coin.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	coin.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	coin.mouse_filter = Control.MOUSE_FILTER_PASS
	sized(coin, Vector2(20, 20))
	box.add_child(coin)
	var l := label(box, "", "BannerLabel")
	l.mouse_filter = Control.MOUSE_FILTER_PASS
	return box


func _fit() -> void:
	var margin := 24.0 * ui_scale
	var width := minf(WIDTH * ui_scale, size.x - 2 * margin)
	var height := minf(HEIGHT * ui_scale, size.y - 2 * margin)
	panel.offset_left = (size.x - width) / 2.0
	panel.offset_right = panel.offset_left + width
	panel.offset_top = (size.y - height) / 2.0
	panel.offset_bottom = panel.offset_top + height
	# the list and the card side by side when both fit, else the card under the list
	body.vertical = width - 40.0 * ui_scale < (LIST_W + CARD_W) * ui_scale
	card_holder.size_flags_horizontal = Control.SIZE_EXPAND_FILL if body.vertical else Control.SIZE_FILL


func open(id: String) -> void:
	hero_id = id
	selected = -1
	visible = true
	refresh()
	_fit()
	_focus_first(rows + [close_button])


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
	selected = -1
	refresh()
	_focus_first(rows + [close_button])


func _unhandled_input(event: InputEvent) -> void:
	if not is_visible_in_tree():
		return
	if UiScreen.is_back(event) or (InputMap.has_action("inventory") and event.is_action_pressed("inventory")) or (InputMap.has_action("pause") and event.is_action_pressed("pause")):
		close()
		get_viewport().set_input_as_handled()
	elif (InputMap.has_action("bar_prev") and event.is_action_pressed("bar_prev")) or (event is InputEventKey and event.pressed and event.keycode == KEY_PAGEUP):
		_step(-1)
		get_viewport().set_input_as_handled()
	elif (InputMap.has_action("bar_next") and event.is_action_pressed("bar_next")) or (event is InputEventKey and event.pressed and event.keycode == KEY_PAGEDOWN):
		_step(1)
		get_viewport().set_input_as_handled()
	elif event is InputEventKey or event is InputEventJoypadButton:
		get_viewport().set_input_as_handled()   # other game keys wait until the panel is closed


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and not panel.get_global_rect().has_point(event.global_position):
		close()
		accept_event()


## Picks a stack by its key (or its index in the list) and shows its card.
func select(which: Variant) -> void:
	var stacks: Array = _model.get("stacks", [])
	if typeof(which) == TYPE_STRING:
		for i in stacks.size():
			if stacks[i]["key"] == which:
				selected = i
	elif typeof(which) == TYPE_INT and which >= 0 and which < stacks.size():
		selected = which
	refresh()


## Rebuilds the list and the card from the hero as it is now (main.gd calls it on every change).
func refresh() -> void:
	if not GameState.players.has(hero_id):
		if GameState.player_order.is_empty():
			close()
			return
		hero_id = str(GameState.player_order[0])
	var had := get_viewport().gui_get_focus_owner() if is_inside_tree() else null
	var row_focus := rows.find(had)
	var action_focus := action_buttons.find(had)
	var h: Dictionary = GameState.players[hero_id]
	_model = model(GameState, h, is_mine.call(hero_id))
	var stacks: Array = _model["stacks"]
	if selected >= stacks.size():
		selected = stacks.size() - 1
	if selected < 0 and not stacks.is_empty():
		selected = 0
	title_label.text = _model["title"]
	purse_label.text = Shop.gold_text(int(_model["gold_cp"]))
	purse.tooltip_text = Shop.coins_text(int(_model["gold_cp"]))
	purse_label.tooltip_text = purse.tooltip_text
	attuned_label.text = "Attuned %d of %d" % [_model["attuned"].size(), MAX_ATTUNED]
	attuned_label.tooltip_text = ("Attuned: " + ", ".join(_model["attuned_names"])) if not _model["attuned"].is_empty() else "Nothing attuned yet (three at most; attuning takes a short rest)."
	attuned_label.mouse_filter = Control.MOUSE_FILTER_PASS
	equipped_label.text = _model["equipped_line"]
	trade_button.visible = _model["at_peddler"] and _model["mine"]
	trade_button.text = "Trade"
	trade_button.tooltip_text = "Trade with %s" % _model["peddler"]
	prev_button.visible = GameState.player_order.size() > 1
	next_button.visible = prev_button.visible
	for c in list_box.get_children():
		list_box.remove_child(c)
		c.queue_free()
	rows.clear()
	label(list_box, "Carried", "Subheading")
	if stacks.is_empty():
		note(list_box, "Nothing yet. The peddler at the stair landings sells gear; rooms hold more.")
	for i in stacks.size():
		var st: Dictionary = stacks[i]
		var b := Button.new()
		b.text = st["label"]
		b.icon = icon(str(st["key"]), str(st["category"]))
		b.expand_icon = false
		b.add_theme_constant_override("icon_max_width", roundi(ICON * ui_scale))
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		b.clip_text = true
		b.toggle_mode = true
		b.button_pressed = i == selected
		b.tooltip_text = "%s (%s)" % [st["name"], RARITY_NAMES.get(st["rarity"], "")]
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var idx := i
		b.pressed.connect(func(): selected = idx; refresh(); _focus_card())
		b.focus_entered.connect(_on_row_focus.bind(idx))
		list_box.add_child(b)
		rows.append(b)
	_refill_card()
	_fit()
	if row_focus >= 0 and not rows.is_empty():
		_focus_later(rows[clampi(selected, 0, rows.size() - 1)])   # the picked row keeps the focus (rows were rebuilt)
	elif action_focus >= 0:
		var usable := action_buttons.filter(func(b): return not b.disabled)
		_focus_later(usable[mini(action_focus, usable.size() - 1)] if not usable.is_empty() else (rows[0] if not rows.is_empty() else close_button))


func _on_row_focus(idx: int) -> void:
	if selected != idx:
		selected = idx
		_refill_card()


func _focus_card() -> void:
	var usable := action_buttons.filter(func(b): return not b.disabled)
	if not usable.is_empty():
		_focus_later(usable[0])


func _refill_card() -> void:
	for i in rows.size():
		rows[i].set_pressed_no_signal(i == selected)
	for c in card_box.get_children():
		card_box.remove_child(c)
		c.queue_free()
	action_buttons.clear()
	var stacks: Array = _model.get("stacks", [])
	if selected < 0 or selected >= stacks.size():
		note(card_box, "Pick something you carry to see its card.")
		reason_label = null
		return
	var h: Dictionary = GameState.players[hero_id]
	var c := card_model(GameState, h, stacks[selected], _model["mine"])
	build_card(self, card_box, c)
	if not c["actions"].is_empty():
		var flow := HFlowContainer.new()
		flow.add_theme_constant_override("h_separation", 6)
		flow.add_theme_constant_override("v_separation", 6)
		card_box.add_child(flow)
		for a in c["actions"]:
			var b := button(flow, a["label"], func(): intent_requested.emit(a["intent"]), "Small")
			b.disabled = not a["ok"]
			b.tooltip_text = a["why"] if not a["ok"] else a["does"]
			b.set_meta("action", a["action"])
			var line: String = ("%s: %s" % [a["label"], a["why"]]) if not a["ok"] else a["does"]
			b.focus_entered.connect(func(): if reason_label: reason_label.text = line)
			b.mouse_entered.connect(func(): if reason_label: reason_label.text = line)
			b.focus_mode = Control.FOCUS_ALL   # a dimmed button still takes the focus: the pad reads why
			action_buttons.append(b)
		reason_label = note(card_box, _first_reason(c["actions"]), "Caption")
	else:
		reason_label = null


static func _first_reason(actions: Array) -> String:
	for a in actions:
		if not a["ok"]:
			return "%s: %s" % [a["label"], a["why"]]
	return ""


## The card's words into `box` (shared with the shop screen): the icon, the name in its rarity's
## colour, the rarity and kind, the text, played or not, the value.
static func build_card(screen: UiScreen, box: VBoxContainer, c: Dictionary) -> void:
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 8)
	box.add_child(top)
	var pic := TextureRect.new()
	pic.texture = icon(str(c["key"]), str(c["category"]))
	pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	pic.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	screen.sized(pic, Vector2(CARD_ICON, CARD_ICON))
	top.add_child(pic)
	var names := VBoxContainer.new()
	names.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	names.add_theme_constant_override("separation", 0)
	top.add_child(names)
	var n := screen.note(names, str(c["name"]), "Subheading")
	n.add_theme_color_override("font_color", rarity_color(str(c["rarity"])))
	screen.note(names, str(c["kind_line"]), "Caption")
	if str(c["tags"]) != "":
		screen.note(names, str(c["tags"]), "Status")
	if str(c["text"]) != "":
		screen.note(box, str(c["text"]), "Body")
	screen.note(box, str(c["played_line"]), "Note")
	if str(c["value_line"]) != "":
		var v := screen.note(box, str(c["value_line"]), "Caption")
		v.tooltip_text = str(c.get("value_coins", ""))
		v.mouse_filter = Control.MOUSE_FILTER_PASS


# --- the model (pure: tests read it) --------------------------------------------------------------

## Everything the panel shows for a hero: {title, mine, gold_cp, attuned, attuned_names,
## equipped (slot -> key), equipped_line, at_peddler, peddler, stacks: [{key, n, index, id?,
## name, label, rarity, category, tags}]}.
static func model(gs: Node, h: Dictionary, mine: bool) -> Dictionary:
	var eq: Dictionary = h.get("equipped", {}) if typeof(h.get("equipped")) == TYPE_DICTIONARY else {}
	var attuned: Array = h.get("attuned", []) if typeof(h.get("attuned")) == TYPE_ARRAY else []
	var stacks: Array = []
	for st in Shop.stacks(h):
		var it := GameData.item(str(st["key"])) if str(st["key"]) != "" else {}
		var name := Shop.item_name(gs, str(st["key"]), str(st.get("flavor", "")))
		var tags: Array = []
		for slot in SLOTS:
			if str(eq.get(slot, "")) == str(st["key"]) and str(st["key"]) != "":
				tags.append(SLOT_NAMES[slot].to_lower())
		if str(st["key"]) in attuned:
			tags.append("attuned")
		var e: Dictionary = st.duplicate()
		e["name"] = name
		e["label"] = name + ("  ×%d" % int(st["n"]) if int(st["n"]) > 1 else "") + ("  · " + ", ".join(tags) if not tags.is_empty() else "")
		e["rarity"] = str(it.get("rarity", "mundane"))
		e["category"] = str(it.get("category", ""))
		e["tags"] = tags
		stacks.append(e)
	var line: Array = []
	for slot in SLOTS:
		if str(eq.get(slot, "")) != "":
			line.append("%s: %s" % [SLOT_NAMES[slot], Shop.item_name(gs, str(eq[slot]))])
	var weapon := str(h.get("weapon", ""))
	return {
		"title": "%s's pack" % h["name"], "mine": mine, "gold_cp": Inventory.gold(h),
		"attuned": attuned, "attuned_names": attuned.map(func(k): return Shop.item_name(gs, str(k))),
		"equipped": eq,
		"equipped_line": ("In hand and worn: " + "  ·  ".join(line)) if not line.is_empty() else ("Fighting with %s; nothing else equipped." % weapon if weapon != "" else "Nothing equipped."),
		"at_peddler": gs.dungeon != null and Shop.room_of(gs, h) >= 0, "peddler": str(Shop.peddler(gs)["name"]),
		"stacks": stacks,
	}


## One item's card: {key, name, rarity, rarity_name, category, kind_line, tags, text, played,
## played_line, value_line, value_coins, actions: [{action, label, ok, why, does, intent}]}.
static func card_model(gs: Node, h: Dictionary, st: Dictionary, mine: bool) -> Dictionary:
	var key := str(st.get("key", ""))
	var it := GameData.item(key) if key != "" else {}
	var rarity := str(it.get("rarity", "mundane"))
	var cat := str(it.get("category", ""))
	var att = it.get("attunement", false)
	var kind := "%s %s" % [RARITY_NAMES.get(rarity, rarity.capitalize()), _category_word(cat)] if key != "" else "A curio"
	if att is String and att != "":
		kind += " (attunement %s)" % att
	elif att is bool and att:
		kind += " (needs attunement)"
	var played: bool = bool(it.get("played", false))
	var price := Shop.buy_price(key)
	var c := {"key": key, "name": Shop.item_name(gs, key, str(st.get("flavor", ""))), "rarity": rarity, "rarity_name": RARITY_NAMES.get(rarity, rarity),
		"category": cat, "kind_line": kind + ("  ×%d" % int(st.get("n", 1)) if int(st.get("n", 1)) > 1 else ""),
		"tags": ", ".join(st.get("tags", [])).capitalize() if not st.get("tags", []).is_empty() else "",
		"text": _text_of(it), "played": played,
		"played_line": "Played: the rules run it." if played else "Not played by the rules yet: the GM may make something of it.",
		"value_line": ("Worth %s; the peddler pays %s." % [Shop.gold_text(price), Shop.gold_text(Shop.sell_price(key))]) if price > 0 else ("Worth nothing to the peddler." if key != "" else ""),
		"value_coins": Shop.coins_text(price) if price > 0 else "",
		"actions": actions_for(gs, h, st, it) if mine and key != "" else []}
	return c


static func _category_word(cat: String) -> String:
	match cat:
		"armor": return "armor"
		"gear": return "gear"
		"wondrous": return "wondrous item"
		"ammunition": return "ammunition"
		"": return "item"
	return cat


## What an item does in words: the catalogue's text, else its weapon or armour numbers.
static func _text_of(it: Dictionary) -> String:
	if str(it.get("text", "")) != "":
		return str(it["text"])
	if it.has("damage"):
		return "%s %s damage%s." % [it["damage"], it.get("damage_type", ""), (" · " + ", ".join(it["properties"])) if it.get("properties", []) is Array and not it.get("properties", []).is_empty() else ""]
	if it.has("ac_base"):
		return "Armor Class %d%s (%s armor)." % [int(it["ac_base"]), "" if str(it.get("kind", "")) == "heavy" else " + Dex modifier" + (" (max %d)" % int(it["dex_cap"]) if it.has("dex_cap") else ""), it.get("kind", "")]
	if str(it.get("category", "")) == "shield":
		return "+2 Armor Class while you carry it."
	return ""


## The buttons for one stack (the item contract's intents) with their reasons.
static func actions_for(gs: Node, h: Dictionary, st: Dictionary, it: Dictionary) -> Array:
	var key := str(st["key"])
	var id := str(h["id"])
	var cat := str(it.get("category", ""))
	var out: Array = []
	var slot := slot_for(it)
	var eq: Dictionary = h.get("equipped", {}) if typeof(h.get("equipped")) == TYPE_DICTIONARY else {}
	if slot != "":
		if str(eq.get(slot, "")) == key:
			out.append(_act(gs, h, "unequip", "Unequip", "Put it away (back in the pack).", {"type": "unequip", "actor": id, "key": key, "slot": slot}))
		else:
			out.append(_act(gs, h, "equip", "Equip", "%s: %s." % [SLOT_NAMES[slot], "wield it" if slot == "main_hand" else "wear it"], {"type": "equip", "actor": id, "key": key, "slot": slot}))
	var att = it.get("attunement", false)
	if (att is bool and att) or (att is String and att != ""):
		if not key in h.get("attuned", []):
			out.append(_act(gs, h, "attune", "Attune", "Learn the item over a short rest (three at most).", {"type": "attune", "actor": id, "key": key}))
	if usable(it, key):
		var ally := GameState.dying_ally_next_to(h["pos"]) if gs == GameState else ""
		var intent := {"type": "use_item", "actor": id, "key": key, "item": key}
		var lbl := "Use"
		if ally != "":
			intent["target"] = ally
			lbl = "Use on %s" % gs.players[ally]["name"]
		out.append(_act(gs, h, "use_item", lbl, "Drink or use it (a bonus action in a fight).", intent))
	var friend := ally_next_to(gs, h)
	out.append(_act(gs, h, "give", "Give to %s" % gs.players[friend]["name"] if friend != "" else "Give", "Hand one to the ally next to you.",
		{"type": "give", "actor": id, "key": key, "n": 1, "to": friend}))
	out.append(_act(gs, h, "drop", "Drop", "Leave one on the floor here.", {"type": "drop", "actor": id, "key": key, "n": 1}))
	var _unused := cat
	return out


static func _act(gs: Node, h: Dictionary, action: String, lbl: String, does: String, intent: Dictionary) -> Dictionary:
	var why := why_not(gs, h, intent)
	return {"action": action, "label": lbl, "ok": why == "", "why": why, "does": does, "intent": intent}


## The equipment slot an item goes in, or "".
static func slot_for(it: Dictionary) -> String:
	match str(it.get("category", "")):
		"weapon": return "main_hand"
		"armor": return "armor"
		"shield": return "shield"
	return ""


static func usable(it: Dictionary, key: String) -> bool:
	if GameData.consumables.has(key):
		return true
	return str(it.get("category", "")) in ["potion", "scroll"] and bool(it.get("played", false))


## A living ally next to the hero (up, down, left or right), or "".
static func ally_next_to(gs: Node, h: Dictionary) -> String:
	for id in gs.player_order:
		var o: Dictionary = gs.players[id]
		if str(id) != str(h["id"]) and not o.get("dead", false) and absi(o["pos"].x - h["pos"].x) + absi(o["pos"].y - h["pos"].y) == 1:
			return str(id)
	return ""


## Why the rules would refuse `intent` now, or "". T2's `Inventory.problem(gs, hero, intent)`
## when the engine has it (the host's own words); else the checks here, the same ones the
## host makes for these intents in the item contract.
static func why_not(gs: Node, h: Dictionary, intent: Dictionary) -> String:
	if _inventory_has("problem"):
		var engine: Variant = Inventory   # T2's static function, asked without naming it to the parser
		return str(engine.call("problem", gs, h, intent))
	if gs.game_over:
		return "The delve is over."
	if int(h.get("hp", 0)) <= 0:
		return "Unconscious: can't act."
	var kind := str(intent["type"])
	var key := str(intent.get("key", ""))
	var combat: bool = gs.mode == "combat"
	if combat and gs.current_actor() != str(h["id"]):
		return "Only on %s's turn in a fight." % h["name"]
	if Inventory.count(h, key) <= 0:
		return "Not carried."
	match kind:
		"equip", "unequip":
			if combat and str(intent.get("slot", "")) in ["armor", "shield"]:
				return "Armor takes minutes to don or doff: not in a fight."
		"attune":
			var a := Inventory.can_attune(h, key)
			if a != "":
				return a
			if combat:
				return "Attuning takes a short rest: not in a fight."
		"use_item":
			if combat and not h.get("has_bonus_action", true):
				return "Bonus action already used this turn."
			var spec: GameData.ConsumableSpec = GameData.consumables.get(key)
			if spec != null and spec.effect == "heal" and not intent.has("target") and int(h["hp"]) >= int(h["max_hp"]):
				return "Not hurt."
		"give":
			if str(intent.get("to", "")) == "":
				return "No ally next to you to take it."
		"drop":
			var eq: Dictionary = h.get("equipped", {}) if typeof(h.get("equipped")) == TYPE_DICTIONARY else {}
			if key in eq.values() and Inventory.count(h, key) <= 1:
				return "Take it off first (it is equipped)."
	return ""


static func _inventory_has(fn: String) -> bool:
	for m in (Inventory as Script).get_script_method_list():
		if str(m["name"]) == fn:
			return true
	return false


# --- pictures ---------------------------------------------------------------------------------------

## An item's icon: T5's ItemIcons.texture(key) when it is in the game, else a stand-in square in
## the category's colour (cached).
static func icon(key: String, category := "") -> Texture2D:
	if typeof(_icons_script) == TYPE_BOOL:
		_icons_script = null
		for c in ProjectSettings.get_global_class_list():
			if str(c["class"]) == "ItemIcons":
				_icons_script = load(str(c["path"]))
	if _icons_script != null and key != "":
		var t = _icons_script.call("texture", key)
		if t is Texture2D:
			return t
	var cat := category if CATEGORY_COLORS.has(category) else ""
	if not _icon_cache.has(cat):
		var img := Image.create(32, 32, false, Image.FORMAT_RGBA8)
		img.fill(Color(0, 0, 0, 0))
		var col: Color = CATEGORY_COLORS[cat]
		for x in range(4, 28):
			for y in range(4, 28):
				var edge := x < 6 or y < 6 or x > 25 or y > 25
				img.set_pixel(x, y, col.darkened(0.45) if edge else col)
		for x in range(9, 15):   # a highlight: reads as a thing, not a hole
			img.set_pixel(x, 9, col.lightened(0.4))
		_icon_cache[cat] = ImageTexture.create_from_image(img)
	return _icon_cache[cat]


## A gold coin, drawn once (the purse's mark on the frames, the sheet and the panels).
static func coin_texture(px: int = 32) -> Texture2D:
	var k := "coin:%d" % px
	if _icon_cache.has(k):
		return _icon_cache[k]
	var img := Image.create(px, px, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var c := Vector2(px, px) / 2.0
	var r := px * 0.46
	for x in px:
		for y in px:
			var d := Vector2(x + 0.5, y + 0.5).distance_to(c)
			if d <= r:
				var rim := d > r * 0.78
				var col := Color("8a5a12") if d > r - 1.2 else (Color("d8a838") if rim else Color("f0c858"))
				if not rim and absf(x + 0.5 - c.x) < px * 0.08 and absf(y + 0.5 - c.y) < r * 0.45:
					col = Color("b88424")   # the mint's stroke
				img.set_pixel(x, y, col)
	var t := ImageTexture.create_from_image(img)
	_icon_cache[k] = t
	return t


static func rarity_color(r: String) -> Color:
	return RARITY_COLORS.get(r, UiTheme.INK)
