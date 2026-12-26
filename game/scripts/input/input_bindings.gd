class_name InputBindings
extends RefCounted
## Registers the game's input actions in Godot's InputMap from data/input/bindings.json,
## then applies the player's overrides from settings.cfg ([input] section). Gameplay
## code only ever asks about actions ("end_turn"), never about keys, so keyboard,
## controller and remapped controls all take the same path. See docs/INPUT.md.

const DEFAULTS_PATH := "res://data/input/bindings.json"
const MOVES := {"move_up": Vector2i.UP, "move_down": Vector2i.DOWN, "move_left": Vector2i.LEFT, "move_right": Vector2i.RIGHT}
const DEADZONE := 0.5
const JOY_BUTTONS := {
	"a": JOY_BUTTON_A, "b": JOY_BUTTON_B, "x": JOY_BUTTON_X, "y": JOY_BUTTON_Y,
	"back": JOY_BUTTON_BACK, "start": JOY_BUTTON_START,
	"left_shoulder": JOY_BUTTON_LEFT_SHOULDER, "right_shoulder": JOY_BUTTON_RIGHT_SHOULDER,
	"left_stick": JOY_BUTTON_LEFT_STICK, "right_stick": JOY_BUTTON_RIGHT_STICK,
	"dpad_up": JOY_BUTTON_DPAD_UP, "dpad_down": JOY_BUTTON_DPAD_DOWN,
	"dpad_left": JOY_BUTTON_DPAD_LEFT, "dpad_right": JOY_BUTTON_DPAD_RIGHT,
}
const JOY_AXES := {"left_x": JOY_AXIS_LEFT_X, "left_y": JOY_AXIS_LEFT_Y, "right_x": JOY_AXIS_RIGHT_X, "right_y": JOY_AXIS_RIGHT_Y,
	"left_trigger": JOY_AXIS_TRIGGER_LEFT, "right_trigger": JOY_AXIS_TRIGGER_RIGHT}

## action -> human label, in file order
static var labels: Dictionary = {}
## action -> the binding strings in effect (defaults or the player's override)
static var bindings: Dictionary = {}
## action -> the default binding strings from bindings.json
static var defaults: Dictionary = {}
## actions marked "debug" in bindings.json (not on the rebinding screen, not in conflicts)
static var debug_actions: Dictionary = {}
## Pairs of actions that may share a binding because they never listen at the same time
## (Esc leaves the text box, and opens the menu when no text box is open). Help and Shove
## (0.8.0 T3) only listen in a fight: a rest only out of one, a new delve only after a wipe;
## the shoulder buttons pick a spell slot only while casting (the cast mode takes every key and
## button), when potions, rests and Help wait. The long tooltip (0.9.0 T3) is held, and pad Y
## talks only while no tooltip shows (main.gd). LB/RB walk the action bar (0.9.0 T2) except
## while casting, when they pick the slot.
const SHAREABLE := [["cancel", "pause"], ["rest", "help_action"], ["restart", "shove"], ["rest", "spell_level_down"], ["use_item", "spell_level_up"],
	["help_action", "spell_level_down"], ["talk", "tooltip_more"], ["bar_prev", "spell_level_down"], ["bar_next", "spell_level_up"],
	["switch_hero", "chat_channel"]]   # 0.10.0 T3: chat_channel listens only inside the talk box
## action -> the action a pad reaches it through ("pad_via" in bindings.json: Preserve Life
## through the second class feature's button; the spell keys 1-9 through the pad's spell wheel).
static var pad_via: Dictionary = {}


## Registers every action. Returns problems found ("action: binding: what is wrong");
## a bad binding is skipped, the rest of the action still works.
static func apply(cfg: ConfigFile = null) -> Array[String]:
	var errors: Array[String] = []
	labels.clear()
	bindings.clear()
	defaults.clear()
	debug_actions.clear()
	pad_via.clear()
	var data = JSON.parse_string(FileAccess.get_file_as_string(DEFAULTS_PATH))
	if typeof(data) != TYPE_DICTIONARY or typeof(data.get("actions")) != TYPE_DICTIONARY:
		errors.append("%s: missing or not valid JSON" % DEFAULTS_PATH)
		return errors
	for action in data["actions"]:
		var spec: Dictionary = data["actions"][action]
		labels[action] = str(spec.get("label", action))
		var list: Array = spec.get("bind", [])
		var defs: Array[String] = []
		for b in list:
			defs.append(str(b).strip_edges())
		defaults[action] = defs
		if spec.get("debug", false):
			debug_actions[action] = true
		if str(spec.get("pad_via", "")) != "":
			pad_via[action] = str(spec["pad_via"])
		if cfg and cfg.has_section_key("input", action):
			list = str(cfg.get_value("input", action)).split(",", false)
		var strings: Array[String] = []
		for b in list:
			strings.append(str(b).strip_edges())
		bindings[action] = strings
		if InputMap.has_action(action):
			InputMap.erase_action(action)
		InputMap.add_action(action, DEADZONE)
		for b in strings:
			var ev := parse(b)
			if ev == null:
				errors.append("%s: '%s' is not a binding (see docs/INPUT.md)" % [action, b])
			else:
				InputMap.action_add_event(action, ev)
	_pad_menus()
	for e in errors:
		push_warning("Input: " + e)
	return errors


## Menus press with pad A and go back with pad B (Godot's ui_accept and ui_cancel have only
## keys by default). These two are fixed, never rebound, so a pad can always reach Settings.
static func _pad_menus() -> void:
	for pair in [["ui_accept", JOY_BUTTON_A], ["ui_cancel", JOY_BUTTON_B]]:
		if not InputMap.has_action(pair[0]):
			continue
		var have := false
		for ev in InputMap.action_get_events(pair[0]):
			have = have or (ev is InputEventJoypadButton and ev.button_index == pair[1])
		if not have:
			var b := InputEventJoypadButton.new()
			b.button_index = pair[1]
			InputMap.action_add_event(pair[0], b)


## "key:W", "joy_button:a", "joy_axis:left_y-" -> an InputEvent, or null.
static func parse(binding: String) -> InputEvent:
	var parts := binding.split(":", true, 1)
	if parts.size() != 2:
		return null
	var kind := parts[0].strip_edges().to_lower()
	var value := parts[1].strip_edges()
	match kind:
		"key":
			var code := OS.find_keycode_from_string(value)
			if code == KEY_NONE:
				return null
			var k := InputEventKey.new()
			# InputMap matches keycode when set, else physical_keycode: so letters get
			# only the physical code (layout-independent), other keys only the keycode.
			if _is_letter(value):
				k.physical_keycode = code
			else:
				k.keycode = code
			return k
		"joy_button":
			var b := InputEventJoypadButton.new()
			if JOY_BUTTONS.has(value.to_lower()):
				b.button_index = JOY_BUTTONS[value.to_lower()]
			elif value.is_valid_int() and value.to_int() >= 0 and value.to_int() < JOY_BUTTON_SDL_MAX:
				b.button_index = value.to_int()
			else:
				return null
			return b
		"joy_axis":
			var sign := value.right(1)
			var axis := value.left(-1).to_lower()
			if (sign != "+" and sign != "-") or not JOY_AXES.has(axis):
				return null
			var m := InputEventJoypadMotion.new()
			m.axis = JOY_AXES[axis]
			m.axis_value = 1.0 if sign == "+" else -1.0
			return m
	return null


## True while a stick or trigger bound to `action` is pushed past the dead zone on any
## connected pad (screens that open on a push use it to tell a new push from the same one).
static func axis_held(action: String) -> bool:
	if not InputMap.has_action(action):
		return false
	for ev in InputMap.action_get_events(action):
		if ev is InputEventJoypadMotion:
			for pad in Input.get_connected_joypads():
				if Input.get_joy_axis(pad, ev.axis) * signf(ev.axis_value) > DEADZONE:
					return true
	return false


## Letters are bound by physical position, so WASD stays WASD on AZERTY layouts.
static func _is_letter(name: String) -> bool:
	return name.length() == 1 and name.to_upper() >= "A" and name.to_upper() <= "Z"


## "W / Up / D-pad up": the bindings of an action as players read them.
static func describe(action: String) -> String:
	var out: Array[String] = []
	for b in bindings.get(action, []):
		var parts: PackedStringArray = str(b).split(":", true, 1)
		if parts.size() != 2:
			continue
		match parts[0]:
			"key": out.append(parts[1])
			"joy_button": out.append("pad " + parts[1].replace("_", " "))
			"joy_axis": out.append(axis_name(parts[1]))
	return " / ".join(out)


## "left_y-" -> "left stick up", "right_trigger+" -> "pad right trigger": an axis binding
## as players read it.
static func axis_name(value: String) -> String:
	if "trigger" in value:
		return "pad " + value.trim_suffix("+").trim_suffix("-").replace("_", " ")
	var stick := "left stick" if value.begins_with("left") else "right stick"
	var ways := {"x-": "left", "x+": "right", "y-": "up", "y+": "down"}
	return "%s %s" % [stick, ways.get(value.right(2), value)]


## Short help text for the HUD, keyboard bindings only (the first of each action), one
## paragraph of "key: what" pairs two spaces apart.
static func help_text() -> String:
	var first := func(action: String) -> String:
		for b in bindings.get(action, []):
			if str(b).begins_with("key:"):
				var k := str(b).trim_prefix("key:")
				return "Esc" if k == "Escape" else k   # the short name keeps the line on two rows
		return "?"
	return "%s/%s/%s/%s: move or attack  %s: shoot/cast  %s/%s: class  %s: disengage  %s: end turn  %s: hero  %s: potion  %s: short rest  %s: search  %s: sheet  %s: talk  %s: menu" % [
		first.call("move_up"), first.call("move_left"), first.call("move_down"), first.call("move_right"),
		first.call("fire"), first.call("class_action"), first.call("class_action_2"), first.call("disengage"),
		first.call("end_turn"), first.call("switch_hero"), first.call("use_item"), first.call("rest"), first.call("search"), first.call("sheet"),
		first.call("talk"), first.call("pause")]


## help_text() as the HUD shows it: the spaces inside each "key: what" pair don't break
## (U+00A0), so the side panel wraps the line only between pairs, never "X:" from its word.
static func help_text_wrapped() -> String:
	var pairs := help_text().split("  ")
	return "   ".join(Array(pairs).map(func(p: String): return p.replace(" ", "\u00a0")))


# --- rebinding (the model behind Settings > Controls > Change controls; rebind_screen.gd) ----

## "key" for keyboard bindings, "pad" for controller buttons, sticks and triggers.
static func kind_of(binding: String) -> String:
	return "pad" if binding.begins_with("joy_") else "key"


## The bindings of one kind of `action`, in order (the screen's columns).
static func slots(action: String, kind: String) -> Array[String]:
	var out: Array[String] = []
	for b in bindings.get(action, []):
		if kind_of(str(b)) == kind:
			out.append(str(b))
	return out


## An input event as a binding string ("key:W", "joy_button:a", "joy_axis:right_trigger+"),
## or "" for an event that can't be one (a release, a small stick wobble, the mouse).
static func event_to_binding(ev: InputEvent) -> String:
	if ev is InputEventKey:
		if not ev.pressed or ev.echo:
			return ""
		var code: Key = ev.keycode if ev.keycode != KEY_NONE else ev.physical_keycode
		var phys := OS.get_keycode_string(ev.physical_keycode) if ev.physical_keycode != KEY_NONE else ""
		if _is_letter(phys):
			return "key:" + phys   # letters by position, as parse() binds them
		var name := OS.get_keycode_string(code)
		return "" if name == "" or code == KEY_NONE else "key:" + name
	if ev is InputEventJoypadButton:
		if not ev.pressed:
			return ""
		for n in JOY_BUTTONS:
			if JOY_BUTTONS[n] == ev.button_index:
				return "joy_button:" + n
		return "joy_button:%d" % ev.button_index
	if ev is InputEventJoypadMotion:
		if absf(ev.axis_value) < 0.6:
			return ""
		for n in JOY_AXES:
			if JOY_AXES[n] == ev.axis:
				return "joy_axis:%s%s" % [n, "+" if ev.axis_value > 0.0 else "-"]
	return ""


static func same(a: String, b: String) -> bool:
	return a.strip_edges().to_lower() == b.strip_edges().to_lower()


## The other action (not a debug one, not a shareable partner) already using `binding`, or "".
static func conflict(action: String, binding: String) -> String:
	for other in bindings:
		if other == action or debug_actions.has(other) or _shareable(action, other):
			continue
		for b in bindings[other]:
			if same(str(b), binding):
				return other
	return ""


## The player's (non-debug) action that `event` presses, or "". Debug keys give way to it: a
## player who binds End turn to F2 ends the turn with F2, and the debug spawn stays quiet
## (debug_tools.gd, dev_mode.gd), so the rebinding screen need not list debug keys as conflicts.
static func player_action_for(event: InputEvent) -> String:
	for action in bindings:
		if not debug_actions.has(action) and InputMap.has_action(action) and InputMap.event_is_action(event, action, true):
			return action
	return ""


## True when `event` presses the debug action and no player action has taken that input.
static func debug_pressed(event: InputEvent, action: String) -> bool:
	return event.is_action_pressed(action) and player_action_for(event) == ""


## True when actions a and b may share a binding (SHAREABLE).
static func shareable(a: String, b: String) -> bool:
	return _shareable(a, b)


static func _shareable(a: String, b: String) -> bool:
	for pair in SHAREABLE:
		if pair.has(a) and pair.has(b):
			return true
	return false


## Puts `binding` in slot `index` of `action`'s column `kind` (past the end: added; "" clears
## the slot). If another action uses it, nothing changes unless `resolve` says what to do:
## "swap" gives the other action this slot's old binding in its place (or just removes it when
## the slot was empty), "clear" removes it from the other action. Saves the [input] overrides to
## `cfg` and applies them at once. Returns {ok: bool, conflict: other action or ""}.
static func assign(cfg: ConfigFile, action: String, kind: String, index: int, binding: String, resolve: String = "") -> Dictionary:
	var other := conflict(action, binding) if binding != "" else ""
	if other != "" and resolve == "":
		return {"ok": false, "conflict": other}
	var column := slots(action, kind)
	var old := column[index] if index < column.size() else ""
	for i in range(column.size() - 1, -1, -1):   # the same binding in another slot moves here
		if binding != "" and i != index and same(column[i], binding):
			column.remove_at(i)
			if i < index:
				index -= 1
	if binding == "":
		if index < column.size():
			column.remove_at(index)
	elif index < column.size():
		column[index] = binding
	else:
		column.append(binding)
	_set_column(action, kind, column)
	if other != "":
		var theirs: Array[String] = []
		for b in bindings[other]:
			if same(str(b), binding):
				if resolve == "swap" and old != "" and not same(old, binding):
					theirs.append(old)
			else:
				theirs.append(str(b))
		bindings[other] = theirs
	commit(cfg)
	return {"ok": true, "conflict": other}


static func _set_column(action: String, kind: String, column: Array[String]) -> void:
	var out: Array[String] = []
	for b in bindings.get(action, []):
		if kind_of(str(b)) != kind:
			out.append(str(b))
	if kind == "key":
		column.append_array(out)   # keys first, as bindings.json lists them
		out = column
	else:
		out.append_array(column)
	bindings[action] = out


## Back to the bindings.json defaults: one action, or every action ("").
static func reset(cfg: ConfigFile, action: String = "") -> void:
	for a in bindings:
		if action == "" or a == action:
			bindings[a] = defaults.get(a, []).duplicate()
	commit(cfg)


## Writes the bindings that differ from the defaults to [input] (and erases the rest), then
## registers them in the InputMap, so a change works at once.
static func commit(cfg: ConfigFile) -> void:
	if cfg:
		save_overrides(cfg)
	var cur := bindings.duplicate(true)
	if cfg:
		apply(cfg)
	else:
		_register(cur)


static func save_overrides(cfg: ConfigFile) -> void:
	for a in bindings:
		var list: Array = bindings[a]
		var def: Array = defaults.get(a, [])
		var differs := list.size() != def.size()
		for i in mini(list.size(), def.size()):
			differs = differs or not same(str(list[i]), str(def[i]))
		if differs:
			cfg.set_value("input", a, ", ".join(PackedStringArray(list)))
		elif cfg.has_section_key("input", a):
			cfg.erase_section_key("input", a)


## Registers `table` (action -> binding strings) in the InputMap without reading any file.
static func _register(table: Dictionary) -> void:
	for action in table:
		bindings[action] = table[action]
		if InputMap.has_action(action):
			InputMap.erase_action(action)
		InputMap.add_action(action, DEADZONE)
		for b in table[action]:
			var ev := parse(str(b))
			if ev:
				InputMap.action_add_event(action, ev)


## True when `action` has nothing left to press on one kind of device.
static func unbound(action: String, kind: String) -> bool:
	return slots(action, kind).is_empty()
