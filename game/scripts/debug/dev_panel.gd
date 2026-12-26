class_name DevPanel
extends UiScreen
## The dev panel (F10, debug builds only; docs/DEBUG.md, "Dev mode"). A dock on the left of
## the window, over the map, with eight tabs: Jump, Spawn, Heroes, Map, Story, Gallery, Bots,
## Record. Every button that changes the game sends one recorded `{type: "debug", op}`
## intent (DebugOps); the view-only switches (fog, room labels, the gallery, autoplay speed)
## never touch the rules. Keyboard, mouse and pad: the d-pad or arrows move the focus, the
## shoulder buttons or Page Up / Page Down change tabs, Esc or B closes it.
##
## `main` is main.gd in a game; the tests build the panel without it.

signal closed
signal screen_requested(id: String)
signal sample_requested(sample: Dictionary)
signal sound_requested(name: String)

const TABS := ["Jump", "Spawn", "Heroes", "Map", "Story", "Gallery", "Bots", "Record"]
const BASE_WIDTH := 440.0
const WIDTH_SHARE := 0.5      # never more than half the window
const MARGIN := 8.0
const SPEEDS := [1, 2, 4, 8]
const GALLERY_PAGES := ["Effects", "Sounds", "Art", "Palette", "Biomes", "2.5D", "Screens"]   # Biomes: 0.12.0 T3; 2.5D: 0.13.0 T5

var main: Node = null
var dock: PanelContainer
var tabs: TabContainer
var title_label: Label
var status_label: Label
var _pages: Dictionary = {}     # tab name -> VBoxContainer (the content)
var _dirty := true
var _sig := ""                  # what the dynamic lists were last built from

# Jump
var world_pick: OptionButton
var biome_pick: OptionButton   # 0.12.0 T1: the picked world's biomes (jump_biome)
var _biomes_of := "-"          # the world biome_pick was filled for
var seed_spin: SpinBox
var level_spin: SpinBox
var room_kind_pick: OptionButton
var jump_info: Label
# Spawn
var creature_pick: OptionButton
var count_spin: SpinBox
var awake_check: CheckBox
var item_pick: OptionButton
var door_pick: OptionButton
var feature_pick: OptionButton
# Spawn: items (0.11.0 T5)
var rarity_pick: OptionButton
var category_pick: OptionButton
var catalogue_pick: OptionButton
var item_count_spin: SpinBox
var item_to_pick: OptionButton
var gold_spin: SpinBox
var items_info: Label
var _item_to_chosen := false   # the player picked where items go; until then, their own hero's pack
# Heroes
var hero_pick: OptionButton
var hero_info: Label
var class_pick: OptionButton
var species_pick: OptionButton
var background_pick: OptionButton
var hero_level_spin: SpinBox
var hp_spin: SpinBox
var xp_spin: SpinBox
var give_pick: OptionButton
var take_pick: OptionButton
var god_check: CheckButton
var free_check: CheckButton
# Map
var reveal_spin: SpinBox
var room_pick: OptionButton
var who_pick: OptionButton
var fog_check: CheckButton
var labels_check: CheckButton
# Story
var gm_pick: OptionButton
var story_info: Label
var memory_kind_pick: OptionButton
var memory_name: LineEdit
var memory_note: LineEdit
var provider_pick: OptionButton
# Gallery
var gallery_pick: OptionButton
var gallery_box: VBoxContainer
var gallery_page := ""
# Bots
var autoplay_check: CheckButton
var speed_pick: OptionButton
var playtest_seeds: SpinBox
var playtest_sizes: OptionButton
var playtest_button: Button
var playtest_out: TextEdit
var _thread: Thread
# Record
var inputs_out: TextEdit
var hash_label: Label
var replay_label: Label
var perf_label: Label   # "Copy numbers": what was copied

## View-only switches the dev mode reads (DevMode draws and drives them).
var fog_off := false
var room_labels := false
var autoplay := false
var speed := 1


func _init() -> void:
	super()
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	dock = PanelContainer.new()
	dock.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(dock)
	var outer := VBoxContainer.new()
	dock.add_child(outer)
	var head := HBoxContainer.new()
	outer.add_child(head)
	title_label = label(head, "Dev mode", "Subheading")
	title_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var close_button := button(head, "Close (F10)", close)
	close_button.focus_mode = Control.FOCUS_NONE
	status_label = note(outer, "Every change here is a recorded input: a replay reproduces it.")
	tabs = TabContainer.new()
	tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	tabs.clip_tabs = true
	outer.add_child(tabs)
	for t in TABS:
		var scroll := ScrollContainer.new()
		scroll.name = t
		scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		scroll.follow_focus = true
		tabs.add_child(scroll)
		var box := VBoxContainer.new()
		box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		scroll.add_child(box)
		_pages[t] = box
	_build_jump(_pages["Jump"])
	_build_spawn(_pages["Spawn"])
	_build_heroes(_pages["Heroes"])
	_build_map(_pages["Map"])
	_build_story(_pages["Story"])
	_build_gallery(_pages["Gallery"])
	_build_bots(_pages["Bots"])
	_build_record(_pages["Record"])
	tabs.tab_changed.connect(func(_i): _dirty = true)
	visible = false


func _ready() -> void:
	GameState.changed.connect(func(): _dirty = true)
	_place()


func set_ui_scale(s: float) -> void:
	super(s)
	tabs.add_theme_font_size_override("font_size", UiTheme.px(UiTheme.SMALL, s))   # eight tabs in one row at 1280x720
	_place()


## The dock's place: the left edge, full height (anchored), BASE_WIDTH at the UI scale and
## at most half the window wide.
func _place() -> void:
	if dock == null:
		return
	var full: float = size.x if size.x > 0 else (get_viewport_rect().size.x if is_inside_tree() else 1280.0)
	var w := minf(BASE_WIDTH * ui_scale, full * WIDTH_SHARE)
	dock.anchor_left = 0.0
	dock.anchor_top = 0.0
	dock.anchor_right = 0.0
	dock.anchor_bottom = 1.0
	dock.offset_left = MARGIN
	dock.offset_top = MARGIN
	dock.offset_right = MARGIN + w
	dock.offset_bottom = -MARGIN
	_placed_for = Vector2(full, ui_scale)


var _placed_for := Vector2.ZERO


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		_place()


func window_rect() -> Rect2:
	return dock.get_global_rect()


func tab_count() -> int:
	return TABS.size()


func current_tab() -> int:
	return tabs.current_tab


func show_tab(i: int) -> void:
	tabs.current_tab = posmod(i, TABS.size())
	refresh()
	focus_tab()


func open() -> void:
	visible = true
	_place()
	refresh()
	focus_tab()


func close() -> void:
	if not visible:
		return
	visible = false
	var f := get_viewport().gui_get_focus_owner() if is_inside_tree() else null
	if f and is_ancestor_of(f):
		f.release_focus()
	closed.emit()


## Focuses the first control of the open tab (deferred: the key that opened it doesn't press it).
func focus_tab() -> void:
	_focus_tab_now.call_deferred()


func _focus_tab_now() -> void:
	if not visible or not is_inside_tree():
		return
	var page: Control = _pages[TABS[tabs.current_tab]]
	var cands: Array = []
	_collect(page, cands, true)
	for c in cands:
		if c is Control and c.is_visible_in_tree() and c.focus_mode != Control.FOCUS_NONE and not (c is BaseButton and c.disabled):
			c.grab_focus()
			break
	# a new tab opens at its top (follow_focus may have scrolled before the layout settled)
	var scroll: ScrollContainer = page.get_parent()
	for i in 2:
		await get_tree().process_frame
	if is_instance_valid(scroll):
		scroll.scroll_vertical = 0


## Every visible control on the open tab (and the header), for the layout test.
func visible_controls() -> Array:
	var out: Array = []
	_collect(_pages[TABS[tabs.current_tab]], out, false)
	return out


func _collect(n: Node, out: Array, focusable: bool) -> void:
	for c in n.get_children():
		if c is Control and c.visible:
			if not focusable or (c.focus_mode != Control.FOCUS_NONE and not (c is Label)):
				if not (c is Container) or not focusable:
					out.append(c)
			_collect(c, out, focusable)


func _input(event: InputEvent) -> void:
	if not visible:
		return
	if event is InputEventJoypadButton and event.pressed:
		if event.button_index == JOY_BUTTON_RIGHT_SHOULDER or event.button_index == JOY_BUTTON_LEFT_SHOULDER:
			show_tab(tabs.current_tab + (1 if event.button_index == JOY_BUTTON_RIGHT_SHOULDER else -1))
			get_viewport().set_input_as_handled()
			return
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_PAGEDOWN or event.keycode == KEY_PAGEUP:
			show_tab(tabs.current_tab + (1 if event.keycode == KEY_PAGEDOWN else -1))
			get_viewport().set_input_as_handled()
			return
	var f := get_viewport().gui_get_focus_owner()
	if f is LineEdit and f.get_parent() is SpinBox and is_ancestor_of(f):
		# a number field, pad- and arrow-friendly: left / right change it, up / down leave it
		var spin: SpinBox = f.get_parent()
		for pair in [["ui_left", -1], ["ui_right", 1]]:
			if event.is_action_pressed(pair[0], true):
				spin.value += spin.step * int(pair[1]) * (10 if event is InputEventKey and event.shift_pressed else 1)
				get_viewport().set_input_as_handled()
				return
		for pair in [["ui_up", SIDE_TOP], ["ui_down", SIDE_BOTTOM]]:
			if event.is_action_pressed(pair[0], true):
				var next := spin.find_valid_focus_neighbor(pair[1])
				if next == null:
					next = f.find_valid_focus_neighbor(pair[1])
				if next != null and next != f:
					next.grab_focus()
				get_viewport().set_input_as_handled()
				return
	# Esc while typing leaves the text box; a pad's B always closes (a pad user reaches a
	# number box with the d-pad and is not typing in it)
	if f is LineEdit and f.has_focus() and is_ancestor_of(f) and event.is_action_pressed("ui_cancel") and not event is InputEventJoypadButton:
		f.release_focus()
		focus_tab()
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("ui_cancel") or (event is InputEventJoypadButton and event.pressed and event.button_index == JOY_BUTTON_B):
		close()
		get_viewport().set_input_as_handled()


func _process(_delta: float) -> void:
	if visible and _dirty:
		_dirty = false
		refresh()


# --- helpers ---------------------------------------------------------------------

func _row(parent: Control) -> HBoxContainer:
	var r := HBoxContainer.new()
	r.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(r)
	return r


func _pick(parent: Control, entries: Array) -> OptionButton:
	var o := OptionButton.new()
	o.fit_to_longest_item = false
	o.clip_text = true
	o.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for e in entries:
		o.add_item(str(e))
	parent.add_child(o)
	return o


func _spin(parent: Control, lo: float, hi: float, value: float) -> SpinBox:
	var s := SpinBox.new()
	s.min_value = lo
	s.max_value = hi
	s.value = value
	s.rounded = true
	sized(s, Vector2(84, 0))
	parent.add_child(s)
	return s


func _btn(parent: Control, text: String, cb: Callable) -> Button:
	var b := button(parent, text, cb)
	b.clip_text = true
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return b


func _section(parent: Control, text: String) -> void:
	var l := label(parent, text, "Subheading")
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL


func _text_box(parent: Control, base_height: float) -> TextEdit:
	var t := TextEdit.new()
	t.editable = false
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	t.wrap_mode = TextEdit.LINE_WRAPPING_NONE
	t.add_theme_font_size_override("font_size", UiTheme.size("caption", ui_scale))
	sized(t, Vector2(0, base_height))
	parent.add_child(t)
	return t


## The hero dev ops act through: the one this machine is playing (main), else the first.
func actor_id() -> String:
	if main != null and main.has_method("_acting_id"):
		var id: String = main._acting_id()
		if GameState.players.has(id):
			return id
	for id in GameState.player_order:
		if int(GameState.players[id]["owner"]) == Net.local_peer_id():
			return id
	return ""


## Sends one dev op as a recorded debug intent.
func send(op: String, extra: Dictionary = {}) -> void:
	var actor := actor_id()
	if actor == "":
		status_label.text = "No hero of yours to act through: start a game first."
		return
	var intent := {"type": "debug", "op": op, "actor": actor}
	intent.merge(extra, true)
	Net.send_intent(intent)
	status_label.text = "Sent %s. %s" % [op, DebugOps.OPS.get(op, "")]
	_dirty = true


func _selected_hero() -> String:
	var i := hero_pick.selected
	return str(hero_pick.get_item_metadata(i)) if i >= 0 else ""


# --- tabs --------------------------------------------------------------------------

func _build_jump(p: VBoxContainer) -> void:
	jump_info = note(p, "")
	_section(p, "New delve")
	var worlds: Array = ["Classic dungeon"]
	for id in GameData.settings:
		worlds.append((GameData.settings[id] as WorldSetting).name)
	var r := _row(p)
	world_pick = _pick(r, worlds)
	world_pick.set_item_metadata(0, "classic")
	var i := 1
	for id in GameData.settings:
		world_pick.set_item_metadata(i, id)
		i += 1
	r = _row(p)
	label(r, "Seed (0: any)")
	seed_spin = _spin(r, 0, 2000000000, 0)
	seed_spin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_btn(p, "New delve, same party", func(): send("new_delve", {"seed": int(seed_spin.value), "world": str(world_pick.get_item_metadata(world_pick.selected))}))
	_section(p, "Level of the deep")
	r = _row(p)
	level_spin = _spin(r, 1, 20, 2)
	_btn(r, "Go to level", func(): send("goto_level", {"level": int(level_spin.value)}))
	_section(p, "Biome")
	r = _row(p)
	biome_pick = _pick(r, [])
	_btn(r, "Go to biome", func(): send("jump_biome", {"world": str(world_pick.get_item_metadata(world_pick.selected)), "biome": str(biome_pick.get_item_metadata(biome_pick.selected)) if biome_pick.selected >= 0 else ""}))
	note(p, "The world picked above: its first level of that biome, in this delve if it has it, else a new delve there on a seed that reaches it.")
	world_pick.item_selected.connect(func(_i): _fill_biomes())
	_fill_biomes()
	_section(p, "Find a room")
	r = _row(p)
	room_kind_pick = _pick(r, Array(GameData.dungeon.room_kinds) + DebugOps.SPECIAL_ROOMS)
	_btn(r, "Find", func(): send("find_room", {"kind": room_kind_pick.get_item_text(room_kind_pick.selected)}))
	note(p, "Opens doors breadth-first until a room of that kind appears, then takes the party there. The map still rebuilds from the seed and the doors.")
	_btn(p, "Dev arena (an empty room next to the entrance)", func(): send("arena"))


## The picked world's biomes in level order (Biomes.all_for), "Level N · name" where this seed has it.
func _fill_biomes() -> void:
	var w := str(world_pick.get_item_metadata(world_pick.selected)) if world_pick.selected >= 0 else "classic"
	if w == _biomes_of:
		return
	_biomes_of = w
	var wid := "" if w == "classic" else w
	biome_pick.clear()
	for id in Biomes.all_for(wid):
		biome_pick.add_item(str(Biomes.info(id, wid).get("name", id)))
		biome_pick.set_item_metadata(biome_pick.item_count - 1, id)


func _build_spawn(p: VBoxContainer) -> void:
	_section(p, "Creatures in your room")
	var names: Array = []
	for key in GameData.monsters:
		var m: GameData.MonsterSpec = GameData.monsters[key]
		names.append("%s (CR %s)" % [m.name, _cr(m.cr)])
	creature_pick = _pick(p, names)
	var keys: Array = GameData.monsters.keys()
	for i in keys.size():
		creature_pick.set_item_metadata(i, keys[i])
	var r := _row(p)
	count_spin = _spin(r, 1, 6, 1)
	awake_check = CheckBox.new()
	awake_check.text = "awake"
	awake_check.button_pressed = true
	r.add_child(awake_check)
	_btn(r, "Spawn", func(): send("spawn", {"key": str(creature_pick.get_item_metadata(creature_pick.selected)), "count": int(count_spin.value), "awake": awake_check.button_pressed}))
	r = _row(p)
	_btn(r, "Heal party (F3)", func(): send("heal"))
	_btn(r, "End fight (F4)", func(): send("clear"))
	_build_spawn_items(p)
	_section(p, "A flavour item on the floor")
	r = _row(p)
	item_pick = _pick(r, [])
	_btn(r, "Drop", func(): send("item", {"item": item_pick.get_item_text(item_pick.selected)}))
	_section(p, "A door of your room")
	door_pick = _pick(p, [])
	r = _row(p)
	var feats: Array = ["lock", "secret (hidden)", "plain"]
	for id in GameData.traps:
		feats.append("trap: " + (GameData.traps[id] as GameData.TrapSpec).name)
	feature_pick = _pick(r, feats)
	_btn(r, "Set", _set_door)
	r = _row(p)
	_btn(r, "Stairs here", func(): send("stairs"))
	_btn(r, "Every door look", func(): send("doors"))
	note(p, "A secret door or stairs made here: a save made after it won't load (the map no longer rebuilds). Locks and traps are fine.")


## Items (0.11.0 T5): every catalogue item (ItemLookup.items_by(): GameData.items_by() once the
## catalogue is merged), filtered by rarity and category, into a hero's pack or on the floor
## (op spawn_item), and gold for a hero (op gold). Both are recorded debug intents.
func _build_spawn_items(p: VBoxContainer) -> void:
	_section(p, "Items")
	var r := _row(p)
	rarity_pick = _pick(r, ["any rarity"] + Array(ItemLookup.RARITIES).map(func(x): return str(x).replace("_", " ")))
	category_pick = _pick(r, ["any category"] + item_categories())
	rarity_pick.item_selected.connect(func(_i): fill_catalogue())
	category_pick.item_selected.connect(func(_i): fill_catalogue())
	catalogue_pick = _pick(p, [])
	r = _row(p)
	item_count_spin = _spin(r, 1, 20, 1)
	item_to_pick = _pick(r, ["the floor"])
	item_to_pick.set_item_metadata(0, "")
	item_to_pick.item_selected.connect(func(_i): _item_to_chosen = true)
	_btn(r, "Spawn item", spawn_selected_item)
	r = _row(p)
	label(r, "Gold (gp)")
	gold_spin = _spin(r, -10000, 10000, 100)
	_btn(r, "Give gold", func():
		var to := _item_target()
		send("gold", {"cp": int(gold_spin.value) * 100, "target": to if to != "" else actor_id()}))
	items_info = note(p, "")
	fill_catalogue()


## The catalogue's categories, in the order they first appear.
static func item_categories() -> Array:
	var out: Array = []
	for it in ItemLookup.items_by({}):
		var c := str(it.get("category", ""))
		if c != "" and not c in out:
			out.append(c)
	return out


## The items the two filters leave, rarest last, by name; the list's metadata are the keys.
func fill_catalogue() -> void:
	var filter := {}
	if rarity_pick.selected > 0:
		filter["rarity"] = ItemLookup.RARITIES[rarity_pick.selected - 1]
	if category_pick.selected > 0:
		filter["category"] = category_pick.get_item_text(category_pick.selected)
	var found: Array = ItemLookup.items_by(filter)
	found.sort_custom(func(a, b):
		var ra := ItemLookup.rarity_rank(str(a.get("rarity", "")))
		var rb := ItemLookup.rarity_rank(str(b.get("rarity", "")))
		return ra < rb or (ra == rb and str(a.get("name", "")).to_lower() < str(b.get("name", "")).to_lower()))
	catalogue_pick.clear()
	for it in found:
		catalogue_pick.add_icon_item(ItemIcons.texture(str(it["key"])), "%s · %s %s%s" % [str(it.get("name", "")), str(it.get("rarity", "")).replace("_", " "), str(it.get("category", "")),
			"" if it.get("played", false) else " (not played)"])
		catalogue_pick.set_item_metadata(catalogue_pick.item_count - 1, str(it["key"]))
	if catalogue_pick.item_count == 0:
		catalogue_pick.add_item("(no item of that rarity and category)")
	if items_info != null:
		items_info.text = "%d of %d items." % [found.size(), ItemLookup.items_by({}).size()]


func _item_target() -> String:
	var i := item_to_pick.selected
	return str(item_to_pick.get_item_metadata(i)) if i >= 0 and item_to_pick.get_item_metadata(i) != null else ""


func spawn_selected_item() -> void:
	var i := catalogue_pick.selected
	if i < 0 or catalogue_pick.get_item_metadata(i) == null:
		status_label.text = "Pick an item first."
		return
	var extra := {"key": str(catalogue_pick.get_item_metadata(i)), "n": int(item_count_spin.value)}
	var to := _item_target()
	if to == "":
		extra["floor"] = true
	else:
		extra["target"] = to
	send("spawn_item", extra)


static func _cr(cr: float) -> String:
	if cr == 0.125:
		return "1/8"
	if cr == 0.25:
		return "1/4"
	if cr == 0.5:
		return "1/2"
	return str(int(cr))


func _set_door() -> void:
	var i := door_pick.selected
	if i < 0 or door_pick.get_item_metadata(i) == null:
		status_label.text = "No unexplored door in your room."
		return
	var f := feature_pick.get_item_text(feature_pick.selected)
	var extra := {"door": int(door_pick.get_item_metadata(i))}
	if f.begins_with("trap: "):
		extra["feature"] = "trap"
		extra["trap"] = GameData.traps.keys()[feature_pick.selected - 3]
	else:
		extra["feature"] = f.split(" ")[0]
	send("door", extra)


func _build_heroes(p: VBoxContainer) -> void:
	hero_pick = _pick(p, [])
	hero_pick.item_selected.connect(func(_i): _sig = ""; _dirty = true)
	hero_info = note(p, "")
	_section(p, "Class, species, background")
	class_pick = _pick(p, GameData.classes.values().map(func(c): return c.name))
	species_pick = _pick(p, GameData.species.values().map(func(c): return c.name))
	background_pick = _pick(p, GameData.backgrounds.values().map(func(c): return c.name))
	_btn(p, "Remake the hero (same level)", func(): send("rebuild", {"target": _selected_hero(),
		"class": GameData.classes.keys()[class_pick.selected], "species": GameData.species.keys()[species_pick.selected],
		"background": GameData.backgrounds.keys()[background_pick.selected]}))
	# 0.8.0 T3: a weapon for each Weapon Mastery, a Fighting Style, a Divine Order
	var melee: Array = GameData.weapons.keys().filter(func(w): return not GameData.weapons[w].is_ranged())
	var wr := _row(p)
	var weapon_pick := _pick(wr, melee.map(func(w): return "%s (%s)" % [GameData.weapons[w].name, GameData.tricks.weapon_mastery.get(w, "")]))
	_btn(wr, "Wield", func(): send("weapon", {"target": _selected_hero(), "weapon": melee[weapon_pick.selected]}))
	var styles: Array = GameData.tricks.styles.keys()
	var orders: Array = GameData.tricks.orders.keys()
	var sr := _row(p)
	var style_pick := _pick(sr, styles.map(func(st): return GameData.tricks.styles[st]["name"]))
	_btn(sr, "Style", func(): send("rebuild", {"target": _selected_hero(), "style": styles[style_pick.selected]}))
	var orr := _row(p)   # a row of its own: the names stay readable at a large UI scale
	var order_pick := _pick(orr, orders.map(func(o): return GameData.tricks.orders[o]["name"]))
	_btn(orr, "Order", func(): send("rebuild", {"target": _selected_hero(), "order": orders[order_pick.selected]}))
	var r := _row(p)
	label(r, "Level")
	hero_level_spin = _spin(r, 1, GameData.levels.max_level, 1)
	_btn(r, "Set level", func(): send("set_level", {"target": _selected_hero(), "level": int(hero_level_spin.value)}))
	r = _row(p)
	label(r, "HP")
	hp_spin = _spin(r, 0, 200, 1)
	_btn(r, "Set HP", func(): send("set_hp", {"target": _selected_hero(), "hp": int(hp_spin.value)}))
	r = _row(p)
	label(r, "XP")
	xp_spin = _spin(r, 0, 100000, 0)
	_btn(r, "Set XP", func(): send("set_xp", {"target": _selected_hero(), "xp": int(xp_spin.value)}))
	r = _row(p)
	_btn(r, "Down", func(): send("down", {"target": _selected_hero()}))
	_btn(r, "Kill", func(): send("kill", {"target": _selected_hero()}))
	_btn(r, "Revive", func(): send("revive", {"target": _selected_hero()}))
	_btn(r, "Refill spells", func(): send("spells", {"target": _selected_hero()}))
	_section(p, "Conditions (on or off)")
	r = _row(p)
	var cond_pick := _pick(r, GameData.conditions.values().map(func(c): return c.name))
	_btn(r, "Hero", func(): send("condition", {"target": _selected_hero(), "id": GameData.conditions.keys()[cond_pick.selected]}))
	_btn(r, "Nearest foe", func(): send("condition", {"creature": true, "id": GameData.conditions.keys()[cond_pick.selected]}))
	r = _row(p)
	_btn(r, "Inspire", func(): send("inspire", {"target": _selected_hero(), "on": true}))
	_btn(r, "Take inspiration", func(): send("inspire", {"target": _selected_hero(), "on": false}))
	_section(p, "Pack")
	r = _row(p)
	give_pick = _pick(r, [])
	_btn(r, "Give", func(): send("give", {"target": _selected_hero(), "item": give_pick.get_item_text(give_pick.selected)}))
	r = _row(p)
	take_pick = _pick(r, [])
	_btn(r, "Take", func(): send("take", {"target": _selected_hero(), "index": take_pick.selected}))
	_section(p, "Switches (whole party)")
	god_check = CheckButton.new()
	god_check.text = "God mode: heroes take no damage"
	god_check.toggled.connect(func(on): if on != GameState.dev.has("god"): send("god", {"on": on}))
	p.add_child(god_check)
	free_check = CheckButton.new()
	free_check.text = "Free actions and moves"
	free_check.toggled.connect(func(on): if on != GameState.dev.has("free"): send("free", {"on": on}))
	p.add_child(free_check)
	for c in [god_check, free_check]:
		c.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		c.size_flags_horizontal = Control.SIZE_EXPAND_FILL


func _build_map(p: VBoxContainer) -> void:
	_section(p, "Reveal")
	var r := _row(p)
	reveal_spin = _spin(r, 1, 10, 2)
	_btn(r, "Open every door within N rooms", func(): send("reveal", {"rooms": int(reveal_spin.value)}))
	_section(p, "Teleport")
	room_pick = _pick(p, [])
	r = _row(p)
	who_pick = _pick(r, [])
	_btn(r, "Teleport", func():
		var rid = room_pick.get_item_metadata(room_pick.selected) if room_pick.selected >= 0 else null
		if rid == null:
			return
		send("teleport", {"room": int(rid), "target": str(who_pick.get_item_metadata(who_pick.selected)) if who_pick.selected >= 0 else ""}))
	_section(p, "View only")
	fog_check = CheckButton.new()
	fog_check.text = "Fog off (no darkness)"
	fog_check.toggled.connect(func(on): fog_off = on)
	p.add_child(fog_check)
	labels_check = CheckButton.new()
	labels_check.text = "Room ids and kinds on the map"
	labels_check.toggled.connect(func(on): room_labels = on)
	p.add_child(labels_check)
	for c in [fog_check, labels_check]:
		c.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		c.size_flags_horizontal = Control.SIZE_EXPAND_FILL


func _build_story(p: VBoxContainer) -> void:
	story_info = note(p, "")
	_section(p, "Send the game master an event")
	var r := _row(p)
	gm_pick = _pick(r, DebugOps.GM_SAMPLES.keys().map(func(k): return str(k).replace("_", " ")))
	_btn(r, "Send", func(): send("gm_event", {"kind": DebugOps.GM_SAMPLES.keys()[gm_pick.selected]}))
	r = _row(p)
	_btn(r, "Next portent", func(): send("threat_next"))
	_btn(r, "Reveal a secret", func(): send("reveal_secret"))
	_section(p, "World memory")
	memory_kind_pick = _pick(p, WorldMemory.GM_KINDS)
	memory_name = LineEdit.new()
	memory_name.placeholder_text = "name (Old Wenna)"
	memory_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	p.add_child(memory_name)
	memory_note = LineEdit.new()
	memory_note.placeholder_text = "note (keeps the stair lamp)"
	memory_note.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	p.add_child(memory_note)
	_btn(p, "Remember", func(): send("remember", {"kind": WorldMemory.GM_KINDS[memory_kind_pick.selected],
		"name": memory_name.text if memory_name.text != "" else "Old Wenna", "note": memory_note.text if memory_note.text != "" else "keeps the stair lamp"}))
	_section(p, "Game master (this machine; not a game input)")
	r = _row(p)
	provider_pick = _pick(r, ["Offline storyteller", "Local LLM", "Claude"])
	_btn(r, "Switch", _switch_provider)


func _switch_provider() -> void:
	if main == null or not Net.is_authority():
		status_label.text = "Only the host runs the game master."
		return
	main.provider_option.select(provider_pick.selected)
	main._start_gm()
	status_label.text = "Game master: %s" % provider_pick.get_item_text(provider_pick.selected)


func _build_gallery(p: VBoxContainer) -> void:
	note(p, "View only: nothing here touches the rules.")
	gallery_pick = _pick(p, GALLERY_PAGES)
	gallery_pick.item_selected.connect(func(i): show_gallery(GALLERY_PAGES[i]))
	gallery_box = VBoxContainer.new()
	gallery_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	p.add_child(gallery_box)
	show_gallery("Effects")


## Builds one page of the gallery (Effects, Sounds, Art, Palette, Screens).
func show_gallery(page: String) -> void:
	gallery_page = page
	gallery_pick.select(maxi(0, GALLERY_PAGES.find(page)))
	for c in gallery_box.get_children():
		c.queue_free()
	match page:
		"Effects":
			_btn(gallery_box, "Play them all, one after another", func(): sample_requested.emit({"name": "*all*"}))
			var group := ""
			for s in DevGallery.event_samples():
				if s["group"] != group:
					group = s["group"]
					_section(gallery_box, group)
				var sample: Dictionary = s
				var b := _btn(gallery_box, s["name"], func(): sample_requested.emit(sample))
				b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		"Sounds":
			var counts := {}
			var rows: Array = []
			for n in DevGallery.sound_names():
				var st := DevGallery.asset_status("res://audio/", n)
				counts[st["status"]] = int(counts.get(st["status"], 0)) + 1
				rows.append([n, st])
			note(gallery_box, "%d sounds: %s. From the sound manifest (audio/STANDINS.json): owner, your own file; standin, an open-licence file (scripts/fetch-standins.py); generated, make-placeholders.py; mixed, variants of more than one kind; missing, silent. ×N: N variants (hover for the files)." % [rows.size(), ", ".join(counts.keys().map(func(k): return "%d %s" % [counts[k], k]))])
			for row in rows:
				var r := _row(gallery_box)
				var nm: String = row[0]
				var st: Dictionary = row[1]
				var b := button(r, "Play", func(): sound_requested.emit(nm))
				b.disabled = st["status"] == "missing"
				var many: int = st["files"].size()
				var l := label(r, "%s  ·  %s" % [nm, st["status"]] + (" ×%d" % many if many > 1 else ""), "Note" if st["status"] == "missing" else "")
				l.clip_text = true
				l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				l.tooltip_text = "\n".join(st["files"] + ([st["note"]] if str(st["note"]) != "" else [])) if many > 0 else st["file"]
			_btn(gallery_box, "Stop music and ambience", func(): sound_requested.emit(""))
		"Art":
			var group := ""
			var grid: GridContainer = null
			var cols := maxi(1, int((dock.size.x - 40.0) / (128.0 * ui_scale)))
			for a in DevGallery.art_stems():
				if a["group"] != group:
					group = a["group"]
					_section(gallery_box, group)
					grid = GridContainer.new()
					grid.columns = cols
					grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
					gallery_box.add_child(grid)
				var st := DevGallery.asset_status("res://art/", a["stem"])
				var cell := VBoxContainer.new()
				sized(cell, Vector2(112, 0))
				grid.add_child(cell)
				var tex := TextureRect.new()
				tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
				tex.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
				tex.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
				sized(tex, Vector2(48, 48))
				if st["file"] != "":
					var lib := AssetLibrary.new("res://art/")
					var v := lib.textures(a["stem"])
					if not v.is_empty():
						tex.texture = v[0]
				cell.add_child(tex)
				var l := note(cell, "%s\n%s" % [str(a["stem"]).get_file(), st["status"]])
				l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		"Palette":
			note(gallery_box, "Each colour, then as seen with protanopia, deuteranopia and tritanopia (Machado 2009).")
			for e in DevGallery.palette():
				var r := _row(gallery_box)
				var l := label(r, str(e["name"]), "Note")
				l.clip_text = true
				l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				for kind in [""] + DevGallery.CVD:
					var sw := ColorRect.new()
					sw.color = DevGallery.simulate(e["color"], kind)
					sized(sw, Vector2(40, 22))
					sw.tooltip_text = kind if kind != "" else "normal"
					r.add_child(sw)
		"Biomes":
			DevGallery.build_biome_page(self, gallery_box)   # 0.12.0 T3: palettes, tiles, dressing
		"2.5D":
			DevGallery.build_25d_page(self, gallery_box)   # 0.13.0 T5: faces, standing tokens, fallbacks, normal maps
		"Screens":
			note(gallery_box, "Opens a screen over the game; F10 brings the dev panel back.")
			for sc in DevGallery.SCREENS:
				var id: String = sc[0]
				_btn(gallery_box, sc[1], func(): screen_requested.emit(id))


func _build_bots(p: VBoxContainer) -> void:
	_section(p, "Autoplay")
	note(p, "The smoke bot plays this game through real key presses (each one a recorded input). It pauses while the panel has the focus; close the panel to watch.")
	autoplay_check = CheckButton.new()
	autoplay_check.text = "Autoplay"
	autoplay_check.toggled.connect(func(on): autoplay = on)
	p.add_child(autoplay_check)
	var r := _row(p)
	label(r, "Speed")
	speed_pick = _pick(r, SPEEDS.map(func(s): return "x%d" % s))
	speed_pick.item_selected.connect(func(i): speed = SPEEDS[i])
	_section(p, "Balance bot (in the background)")
	r = _row(p)
	label(r, "Seeds")
	playtest_seeds = _spin(r, 1, 25, 3)
	playtest_sizes = _pick(r, ["2,3,4", "2", "3", "4"])
	playtest_button = _btn(p, "Run the balance bot", run_playtest)
	playtest_out = _text_box(p, 220)


## Runs scripts/playtest.sh's scene in a second Godot process on a thread, so the game
## goes on; the table appears below when it is done.
func run_playtest() -> void:
	if _thread != null and _thread.is_alive():
		return
	if not ResourceLoader.exists("res://tests/playtest.tscn"):
		playtest_out.text = "The balance bot's scene (tests/playtest.tscn) isn't in this build."
		return
	var args := PackedStringArray(["--headless", "--path", ProjectSettings.globalize_path("res://"), "res://tests/playtest.tscn", "--",
		"--seeds=%d" % int(playtest_seeds.value), "--sizes=" + playtest_sizes.get_item_text(playtest_sizes.selected)])
	playtest_out.text = "Running: %s %s" % [OS.get_executable_path().get_file(), " ".join(args)]
	playtest_button.disabled = true
	_thread = Thread.new()
	_thread.start(func():
		var out: Array = []
		var code := OS.execute(OS.get_executable_path(), args, out, true)
		_playtest_done.call_deferred(code, "".join(out)))


func _playtest_done(code: int, text: String) -> void:
	if _thread:
		_thread.wait_to_finish()
		_thread = null
	playtest_button.disabled = false
	var keep: Array = []
	for line in text.split("\n"):
		if not line.begins_with("Godot Engine") and line.strip_edges() != "":
			keep.append(line)
	playtest_out.text = "exit %d\n%s" % [code, "\n".join(keep)]


func _exit_tree() -> void:
	if _thread != null:
		_thread.wait_to_finish()


func _build_record(p: VBoxContainer) -> void:
	hash_label = note(p, "")
	var r := _row(p)
	_btn(r, "State hash now", _update_hash)
	_btn(r, "Save replay", func():
		var path := Replay.save()
		replay_label.text = "Replay saved: %s" % ProjectSettings.globalize_path(path) if path != "" else "Nothing to save (no game).")
	replay_label = note(p, "")
	_section(p, "The last 20 inputs")
	inputs_out = _text_box(p, 300)
	_section(p, "Debug tools")
	r = _row(p)
	_btn(r, "Performance overlay (F1)", func(): _tool("overlay"))
	_btn(r, "Copy numbers", copy_numbers)
	_btn(r, "Slow motion (F7)", func(): _tool("/slowmo"))
	perf_label = note(p, "")
	_btn(p, "Reload data, art and sound (F8)", func(): _tool("/reload"))


## Every number of the performance overlay (PerfCounters.snapshot()) as text, on the
## clipboard; returns the text. View only.
func copy_numbers() -> String:
	var counters := get_node_or_null("/root/PerfCounters")
	if counters == null:
		perf_label.text = "No performance counters."
		return ""
	var text := PerfOverlay.as_text(counters.snapshot())
	DisplayServer.clipboard_set(text)
	perf_label.text = "Copied %d lines of numbers to the clipboard." % text.strip_edges().split("\n").size()
	return text


## The older debug tools (F1: the performance overlay's next step, F7, F8), from the panel.
func _tool(what: String) -> void:
	if what == "overlay":
		if main != null and main.get("perf") != null:
			main.perf.cycle()
		return
	if main == null or main.debug == null:
		return
	else:
		main.debug.run(what)
		if what == "/reload":
			DevGallery.forget()
			if gallery_page in ["Sounds", "Art"]:
				show_gallery(gallery_page)


func _update_hash() -> void:
	if GameState.dice == null:
		hash_label.text = "State hash: (the host's only)   view hash: %s" % (GameState.view_hash().left(16) if GameState.dungeon else "-")
		return
	hash_label.text = "State hash: %s\nView hash: %s" % [GameState.state_hash().left(32), GameState.view_hash().left(32)]


## A recorded input in one line.
static func input_line(op: Array) -> String:
	match str(op[0]):
		"intent":
			var it: Dictionary = op[2].duplicate()
			var kind := str(it.get("type", "?"))
			var actor := str(it.get("actor", ""))
			it.erase("type")
			it.erase("actor")
			if kind == "debug":
				kind = "debug " + str(it.get("op", ""))
				it.erase("op")
			return "peer %d  %s  %s  %s" % [int(op[1]), actor, kind, JSON.stringify(it) if not it.is_empty() else ""]
		"gm":
			var acts: Array = op[1].get("actions", []) if op[1] is Dictionary else []
			return "gm  %s  %s" % [str(op[2].get("kind", "")) if op[2] is Dictionary else "", ", ".join(acts.map(func(a): return str(a.get("type", "?")) if a is Dictionary else "?"))]
		"join":
			return "join  %s  (peer %d)" % [str(op[1]), int(op[2])]
		"leave":
			return "leave  peer %d" % int(op[1])
	return str(op)


# --- refresh -------------------------------------------------------------------------

## Fills the lists that follow the game (heroes, rooms, doors, packs) and the info lines.
func refresh() -> void:
	var gs := GameState
	var has_game: bool = gs.dungeon != null and not gs.player_order.is_empty()
	var actor := actor_id()
	var me: Dictionary = gs.players.get(actor, {})
	var rid: int = gs.dungeon.room_at(me["pos"]) if has_game and not me.is_empty() else -1
	var sel := _selected_hero() if hero_pick.item_count > 0 else ""
	var sig := "%d|%d|%d|%s|%s|%s|%d" % [gs.map_version, gs.player_order.size(), rid, sel, str(gs.player_order), gs.setting_id, gs.items.size()]
	for id in gs.player_order:
		sig += "|%s" % str(gs.players[id]["inventory"].size())
	if sig != _sig:
		_sig = sig
		_fill_lists(has_game, rid, sel)
	# info lines (cheap)
	if has_game:
		var w := gs.world()
		jump_info.text = "Seed %d · %s · level %d (%s) · %d rooms · %d doors left · %s%s" % [gs.world_seed, w.name if w else "classic dungeon", gs.dungeon_level + 1,
			str(Biomes.info(gs.dungeon.biome(), gs.setting_id).get("name", gs.dungeon.biome())), gs.dungeon.rooms.size(), gs.dungeon.doors.size(), gs.mode, " · round %d" % gs.round_num if gs.mode == "combat" else ""]
		var hid := _selected_hero()
		if gs.players.has(hid):
			var h: Dictionary = gs.players[hid]
			hero_info.text = "%s the %s · level %d · %d/%d HP · AC %d · %d XP (next %d) · %s" % [h["name"], Character.title(h), int(h["level"]),
				int(h["hp"]), int(h["max_hp"]), int(h["ac"]), int(h.get("xp", 0)), Character.next_level_xp(h), gs.hero_condition(h)]
			hp_spin.max_value = int(h["max_hp"])
		god_check.set_pressed_no_signal(gs.dev.has("god"))
		free_check.set_pressed_no_signal(gs.dev.has("free"))
		story_info.text = "Threat %d of %d%s · secrets known %d%s · memory %d lines · last GM reply: %s" % [gs.threat, GameData.balance.threat_max,
			" (a portent waits)" if gs.portent_pending >= 0 else "", gs.secrets_known.size(), " of %d" % w.secrets.size() if w else "",
			gs.memory.size(), str(gs.last_gm_result) if not gs.last_gm_result.is_empty() else "-"]
	else:
		jump_info.text = "No game yet: start one (or run with --dev)."
		hero_info.text = ""
		story_info.text = ""
	if tabs.current_tab == TABS.find("Record"):
		var lines: Array = []
		for op in gs.recording.get("inputs", []).slice(-20):
			lines.append(input_line(op))
		inputs_out.text = "\n".join(lines) if not lines.is_empty() else "(no inputs yet)"
		replay_label.text = replay_label.text if replay_label.text != "" else "%d inputs recorded since %s (seed %s)." % [gs.recording.get("inputs", []).size(),
			str(gs.recording.get("start", {}).get("kind", "-")), str(gs.recording.get("start", {}).get("seed", "-"))]
		if hash_label.text == "" and has_game:
			_update_hash()


func _fill_lists(has_game: bool, rid: int, sel: String) -> void:
	var gs := GameState
	var items := DebugOps.item_names()
	for o in [item_pick, give_pick]:
		var keep: int = o.selected
		o.clear()
		for n in items:
			o.add_item(gs.item_display_name(n) if has_game else n)
		o.select(clampi(keep, 0, o.item_count - 1))
	# where a spawned item goes: the floor or a hero's pack
	var keep_to := _item_target()
	item_to_pick.clear()
	item_to_pick.add_item("the floor")
	item_to_pick.set_item_metadata(0, "")
	for id in gs.player_order:
		item_to_pick.add_item("%s's pack" % gs.players[id]["name"])
		item_to_pick.set_item_metadata(item_to_pick.item_count - 1, id)
		if (_item_to_chosen and id == keep_to) or (not _item_to_chosen and id == actor_id()):
			item_to_pick.select(item_to_pick.item_count - 1)
	# the hero list
	hero_pick.clear()
	who_pick.clear()
	who_pick.add_item("the whole party")
	who_pick.set_item_metadata(0, "")
	var pick_i := 0
	for id in gs.player_order:
		var h: Dictionary = gs.players[id]
		hero_pick.add_item("%s (%s %d)" % [h["name"], h["class"], int(h["level"])])
		hero_pick.set_item_metadata(hero_pick.item_count - 1, id)
		who_pick.add_item(str(h["name"]))
		who_pick.set_item_metadata(who_pick.item_count - 1, id)
		if id == sel:
			pick_i = hero_pick.item_count - 1
	if hero_pick.item_count > 0:
		hero_pick.select(pick_i)
		var h: Dictionary = gs.players[_selected_hero()]
		class_pick.select(maxi(0, GameData.classes.keys().find(h.get("class_id", ""))))
		species_pick.select(maxi(0, GameData.species.keys().find(h.get("species", ""))))
		background_pick.select(maxi(0, GameData.backgrounds.keys().find(h.get("background", ""))))
		hero_level_spin.value = int(h["level"])
		hp_spin.max_value = int(h["max_hp"])
		hp_spin.value = int(h["hp"])
		xp_spin.value = int(h.get("xp", 0))
		take_pick.clear()
		for n in Inventory.stacks(h):
			take_pick.add_item(Inventory.display_name(gs, n))
	# the doors of your room
	door_pick.clear()
	if has_game and rid >= 0:
		var doors: Array = gs._room_doors(rid, false)
		for i in doors.size():
			var rec: Dictionary = gs.dungeon.doors[doors[i]]
			door_pick.add_item("%s door: %s" % [gs._wall_name(rec["dir"]), DebugOps.describe_door(rec)])
			door_pick.set_item_metadata(i, i)
	if door_pick.item_count == 0:
		door_pick.add_item("(no unexplored door in your room)")
	# the rooms of this level
	var keep_room := room_pick.selected
	room_pick.clear()
	if has_game:
		for r in gs.dungeon.rooms:
			room_pick.add_item("%d: %s (depth %d)%s" % [int(r["id"]), gs.room_name(r), int(r["depth"]), " · stairs" if r.has("stairs") else ""])
			room_pick.set_item_metadata(room_pick.item_count - 1, int(r["id"]))
		room_pick.select(clampi(keep_room, 0, room_pick.item_count - 1))
		world_pick.select(maxi(0, ["classic"].find(gs.setting_id) if gs.setting_id == "" else GameData.settings.keys().find(gs.setting_id) + 1))
		_fill_biomes()
