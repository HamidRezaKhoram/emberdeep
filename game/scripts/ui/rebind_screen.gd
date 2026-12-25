class_name RebindScreen
extends UiScreen
## Settings > Controls > "Change controls": every action from data/input/bindings.json (debug
## keys aside) with two keyboard and two controller slots. Choose a slot and press the new key
## or button; a binding another action already uses is named, and you choose to swap the two,
## clear it there, or cancel. Each row resets to its defaults, and "Reset all" resets every
## action. Every change is written to settings.cfg's [input] section at once (only what differs
## from the defaults, in the format docs/INPUT.md describes) and works at once.
##
## The screen works with a pad alone: the D-pad or stick moves between slots, A changes one
## (then the next button, stick push or trigger pull is the new binding; holding any button for
## a second cancels), Y clears a slot, X resets its row, B goes back. With a keyboard: Enter
## changes (Esc cancels, Backspace clears), Delete clears. With a mouse: click to change,
## right-click to clear. Menus keep Godot's own ui_* actions, so a bad binding can never lock
## you out of this screen. The model is InputBindings.assign() / reset(); tests drive both.

signal closed
signal changed

const SLOTS := 2              # slots per kind shown on each row
const HOLD_TO_CANCEL := 1.0   # seconds a pad button held during capture cancels it
const CAPTURE_SECONDS := 8.0  # a capture that hears nothing ends by itself

var cfg: ConfigFile
var panel: PanelContainer
var scroll: ScrollContainer
var list: VBoxContainer
var header_line: HBoxContainer
var pad_header: Label
var key_header: Label
var header_gap: Label
var legend: RichTextLabel
var reset_all_button: Button
var back_button: Button
var overlay: Control
var overlay_panel: PanelContainer
var overlay_title: Label
var overlay_text: RichTextLabel
var overlay_bar: ProgressBar
var overlay_buttons: HBoxContainer
## One per action: {action, root, top_name, name, slots: {"key": [Button], "pad": [Button]}, reset}
var rows: Array = []
## The capture in progress: {} when none, else {action, kind, index, started, pending, pending_at}.
var capture: Dictionary = {}
var _stacked := false
var _slot_w := 96.0
var _return_focus: Control


func _init(config: ConfigFile) -> void:
	super()
	cfg = config
	mouse_filter = Control.MOUSE_FILTER_STOP
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR   # pictures from files are scaled down; drawn ones are 1:1
	var dim := ColorRect.new()
	dim.color = Color(UiTheme.DIM, 0.9)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(dim)
	panel = PanelContainer.new()
	panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(panel)
	var outer := VBoxContainer.new()
	panel.add_child(outer)
	var header := HBoxContainer.new()
	outer.add_child(header)
	label(header, "Controls", "Heading")
	var hint := note(header, "Choose a slot, then press the new key or button. Saved at once.")
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	hint.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	header_line = HBoxContainer.new()
	outer.add_child(header_line)
	var what := label(header_line, "Action", "Subheading")
	what.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	key_header = label(header_line, "Keyboard", "Subheading")
	pad_header = label(header_line, "Controller", "Subheading")
	header_gap = label(header_line, "")
	key_header.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	pad_header.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	scroll = ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	outer.add_child(scroll)
	list = VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(list)
	var footer := HBoxContainer.new()
	outer.add_child(footer)
	legend = RichTextLabel.new()
	legend.bbcode_enabled = true
	legend.fit_content = true
	legend.scroll_active = false
	legend.focus_mode = Control.FOCUS_NONE
	legend.mouse_filter = Control.MOUSE_FILTER_IGNORE
	legend.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	legend.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	footer.add_child(legend)
	reset_all_button = button(footer, "Reset all", _ask_reset_all)
	reset_all_button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	reset_all_button.focus_neighbor_bottom = NodePath(".")
	reset_all_button.focus_neighbor_left = NodePath(".")
	back_button = button(footer, "Back", close, "Primary")
	back_button.focus_neighbor_bottom = NodePath(".")
	back_button.focus_neighbor_right = NodePath(".")
	sized(back_button, Vector2(120, 40))
	_build_rows()
	_build_overlay()
	resized.connect(_relayout)
	ui_scale_changed.connect(func(_s): _relayout(); refresh())
	Glyphs.notifier.changed.connect(refresh)
	visible = false


func _build_rows() -> void:
	for action in InputBindings.labels:
		if InputBindings.debug_actions.has(action):
			continue   # debug keys: docs/DEBUG.md
		var root := VBoxContainer.new()
		root.add_theme_constant_override("separation", 2)
		list.add_child(root)
		var top_name := note(root, _short_label(action), "Label")
		top_name.visible = false
		var line := HBoxContainer.new()
		root.add_child(line)
		var name_label := note(line, _short_label(action), "Label")
		name_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		name_label.tooltip_text = InputBindings.labels[action]
		name_label.mouse_filter = Control.MOUSE_FILTER_PASS
		var slots := {"key": [], "pad": []}
		for kind in ["key", "pad"]:
			for i in SLOTS:
				var b := Button.new()
				b.focus_mode = Control.FOCUS_ALL
				b.expand_icon = false
				b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
				b.alignment = HORIZONTAL_ALIGNMENT_CENTER
				b.clip_text = true
				b.custom_minimum_size = Vector2(96, 34)   # _relayout() narrows them on small windows
				var a: String = action
				var k: String = kind
				var idx: int = i
				b.pressed.connect(func(): start_capture(a, k, idx))
				b.gui_input.connect(func(ev: InputEvent):
					if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_RIGHT:
						clear_slot(a, k, idx)
						accept_event())
				b.set_meta("slot", [action, kind, i])
				line.add_child(b)
				slots[kind].append(b)
		var reset := Button.new()
		reset.text = "Reset"
		reset.theme_type_variation = "Small"
		reset.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		sized(reset, Vector2(76, 0))
		var act: String = action
		reset.pressed.connect(func(): reset_action(act))
		reset.set_meta("row", action)
		line.add_child(reset)
		if rows.is_empty():
			for b in slots["key"] + slots["pad"]:
				b.focus_neighbor_top = NodePath(".")   # never up into the screen behind
		slots["key"][0].focus_neighbor_left = NodePath(".")
		reset.focus_neighbor_right = NodePath(".")
		rows.append({"action": action, "root": root, "top_name": top_name, "name": name_label, "line": line, "slots": slots, "reset": reset})


## The label before its explanation: "Shoot or cast at a foe" from "Shoot or cast at a foe: aim...".
static func _short_label(action: String) -> String:
	var text := str(InputBindings.labels.get(action, action))
	for sep in [": ", " (", "; "]:
		var i := text.find(sep)
		if i > 0:
			text = text.left(i)
	return text


func _build_overlay() -> void:
	overlay = Control.new()
	overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(overlay)
	var shade := ColorRect.new()
	shade.color = Color(0, 0, 0, 0.55)
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	overlay.add_child(shade)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	overlay.add_child(center)
	overlay_panel = PanelContainer.new()
	overlay_panel.theme_type_variation = "HintPanel"
	center.add_child(overlay_panel)
	var box := VBoxContainer.new()
	overlay_panel.add_child(box)
	overlay_title = label(box, "", "Subheading")
	overlay_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	overlay_text = RichTextLabel.new()
	overlay_text.bbcode_enabled = true
	overlay_text.fit_content = true
	overlay_text.scroll_active = false
	overlay_text.focus_mode = Control.FOCUS_NONE
	box.add_child(overlay_text)
	overlay_bar = ProgressBar.new()
	overlay_bar.show_percentage = false
	overlay_bar.max_value = CAPTURE_SECONDS
	sized(overlay_bar, Vector2(0, 6))
	box.add_child(overlay_bar)
	overlay_buttons = HBoxContainer.new()
	overlay_buttons.alignment = BoxContainer.ALIGNMENT_END
	box.add_child(overlay_buttons)
	overlay.visible = false


## The panel is at most 1000 px wide (at scale 1), centred, with a margin all round.
func _fit_panel() -> void:
	var margin := 24.0 * ui_scale
	var width := minf(1000.0 * ui_scale, size.x - 2 * margin)
	var side := maxf(margin, (size.x - width) / 2.0)
	var top := minf(margin, size.y * 0.04)
	panel.offset_left = side
	panel.offset_right = -side
	panel.offset_top = top
	panel.offset_bottom = -top
	overlay_panel.custom_minimum_size.x = minf(560.0 * ui_scale, size.x - 2 * margin)
	overlay_title.custom_minimum_size.x = overlay_panel.custom_minimum_size.x - 32 * ui_scale


## Narrow windows or big text put each action's name above its slots.
func _relayout() -> void:
	_fit_panel()
	var inner := size.x - 2 * maxf(24.0 * ui_scale, (size.x - minf(1000.0 * ui_scale, size.x - 48.0 * ui_scale)) / 2.0) - 40.0 * ui_scale
	var slots_w := (SLOTS * 2 * 96 + 76) * ui_scale + (SLOTS * 2 + 1) * roundf(8 * ui_scale)
	var stacked := inner - slots_w < 220.0 * ui_scale
	_stacked = stacked
	# the slots narrow (down to 48 at scale 1) when even a row of them alone is too wide
	var gaps := (SLOTS * 2 + 1) * roundf(8 * ui_scale) + 16 * ui_scale
	var slot_w := clampf((inner - 76 * ui_scale - gaps) / (SLOTS * 2), 40 * ui_scale, 96 * ui_scale)
	_slot_w = floorf(slot_w)
	for r in rows:
		r["top_name"].visible = stacked
		r["name"].visible = not stacked
		for kind in ["key", "pad"]:
			for b in r["slots"][kind]:
				b.custom_minimum_size = Vector2(floorf(slot_w), roundf(34 * ui_scale))
	header_line.visible = not stacked
	# the column headings sit over their slots
	var sep := float(rows[0]["line"].get_theme_constant("separation")) if not rows.is_empty() else 8.0 * ui_scale
	for hdr in [key_header, pad_header]:
		hdr.custom_minimum_size.x = SLOTS * _slot_w + (SLOTS - 1) * sep
	header_gap.custom_minimum_size.x = maxf(0.0, rows[0]["reset"].get_combined_minimum_size().x - sep) if not rows.is_empty() else 0.0


## Opens over whatever is behind (the settings screen).
func open() -> void:
	InputBindings.apply(cfg)   # in step with settings.cfg
	_return_focus = get_viewport().gui_get_focus_owner() if is_inside_tree() else null
	visible = true
	_relayout()
	refresh()
	_close_overlay()
	rows[0]["slots"]["key"][0].grab_focus.call_deferred()
	scroll.set_deferred("scroll_vertical", 0)


func close() -> void:
	if not visible:
		return
	capture = {}
	overlay.visible = false
	visible = false
	closed.emit()


## Every slot's picture, the pad column's family, the legend.
func refresh() -> void:
	var h := roundi(22 * ui_scale)
	var fam := Glyphs.pad_family
	pad_header.text = "Controller (%s)" % Glyphs.FAMILY_LABELS.get(fam, fam)
	for r in rows:
		var action: String = r["action"]
		for kind in ["key", "pad"]:
			var have := InputBindings.slots(action, kind)
			for i in SLOTS:
				var b: Button = r["slots"][kind][i]
				var binding := have[i] if i < have.size() else ""
				var family := "keyboard" if kind == "key" else fam
				var tex := Glyphs.texture(binding, family, h) if binding != "" else null
				var gh := h
				while tex and tex.get_width() > _slot_w - 12 and gh > Glyphs.BASE_H:   # a wide key cap in a narrow slot
					gh -= Glyphs.BASE_H
					tex = Glyphs.texture(binding, family, gh)
				b.icon = tex
				b.text = "" if tex else (Glyphs.label(binding, family) if binding != "" else "—")
				if i == SLOTS - 1 and have.size() > SLOTS:
					b.text = "+%d" % (have.size() - SLOTS)
				var what := (Glyphs.label(binding, family) if binding != "" else "empty")
				b.tooltip_text = "%s: %s. Click or press to change; right-click clears." % [_short_label(action), what]
				b.set_meta("binding", binding)
		var differs: bool = InputBindings.bindings.get(action, []) != InputBindings.defaults.get(action, [])
		r["reset"].disabled = not differs
		r["reset"].focus_mode = Control.FOCUS_ALL if differs else Control.FOCUS_NONE
	var keys := Glyphs.device == "keyboard"
	if keys:
		legend.text = "[color=#b3a68c]%s change   %s clear   %s back[/color]" % [
			Glyphs.binding_bbcode("key:Enter", "keyboard", roundi(18 * ui_scale)), Glyphs.binding_bbcode("key:Delete", "keyboard", roundi(18 * ui_scale)),
			Glyphs.binding_bbcode("key:Escape", "keyboard", roundi(18 * ui_scale))]
	else:
		var gh := roundi(18 * ui_scale)
		legend.text = "[color=#b3a68c]%s change   %s clear   %s reset row   %s back[/color]" % [
			Glyphs.binding_bbcode("joy_button:a", fam, gh), Glyphs.binding_bbcode("joy_button:y", fam, gh),
			Glyphs.binding_bbcode("joy_button:x", fam, gh), Glyphs.binding_bbcode("joy_button:b", fam, gh)]


func row_of(action: String) -> Dictionary:
	for r in rows:
		if r["action"] == action:
			return r
	return {}


func slot_button(action: String, kind: String, index: int) -> Button:
	var r := row_of(action)
	return r["slots"][kind][index] if not r.is_empty() else null


# --- capture ----------------------------------------------------------------------------

func start_capture(action: String, kind: String, index: int) -> void:
	capture = {"action": action, "kind": kind, "index": index, "started": _now(), "pending": "", "pending_at": 0.0}
	var what := _short_label(action)
	overlay_title.text = "New %s for \u201c%s\u201d" % ["key" if kind == "key" else "controller button", what]
	if kind == "key":
		overlay_text.text = "Press a key.\n[color=#b3a68c]%s cancels  ·  %s clears this slot  ·  a pad button cancels[/color]" % [
			Glyphs.binding_bbcode("key:Escape", "keyboard"), Glyphs.binding_bbcode("key:Backspace", "keyboard")]
	else:
		overlay_text.text = "Press a button, push a stick or pull a trigger.\n[color=#b3a68c]Hold any button for a second to cancel  ·  %s cancels  ·  %s clears this slot[/color]" % [
			Glyphs.binding_bbcode("key:Escape", "keyboard"), Glyphs.binding_bbcode("key:Backspace", "keyboard")]
	overlay_bar.visible = true
	overlay_bar.value = CAPTURE_SECONDS
	for c in overlay_buttons.get_children():
		c.queue_free()
	overlay.visible = true
	get_viewport().gui_release_focus()


func capturing() -> bool:
	return not capture.is_empty()


func cancel_capture() -> void:
	if not capturing():
		return
	var c := capture
	capture = {}
	_close_overlay()
	_focus_slot(c["action"], c["kind"], c["index"])


func _process(delta: float) -> void:
	if not capturing():
		return
	var left := CAPTURE_SECONDS - (_now() - float(capture["started"]))
	overlay_bar.value = maxf(0.0, left)
	if left <= 0.0:
		cancel_capture()
	elif capture["pending"] != "" and capture["kind"] == "pad" and _now() - float(capture["pending_at"]) >= HOLD_TO_CANCEL:
		overlay_title.text = "Let go to cancel"


func _now() -> float:
	return Time.get_ticks_msec() / 1000.0


func _input(event: InputEvent) -> void:
	if not is_visible_in_tree():
		return
	if capturing():
		get_viewport().set_input_as_handled()
		_capture_input(event)
		return
	if overlay.visible:
		if UiScreen.is_back(event) or (event is InputEventJoypadButton and event.pressed and event.button_index == JOY_BUTTON_B):
			get_viewport().set_input_as_handled()
			_close_overlay()
			_focus_after_overlay()
		return
	var f := get_viewport().gui_get_focus_owner()
	var slot: Array = f.get_meta("slot") if f and f.has_meta("slot") else []
	if event is InputEventJoypadButton and event.pressed:
		if event.button_index == JOY_BUTTON_Y and not slot.is_empty():
			get_viewport().set_input_as_handled()
			clear_slot(slot[0], slot[1], slot[2])
		elif event.button_index == JOY_BUTTON_X and (not slot.is_empty() or (f and f.has_meta("row"))):
			get_viewport().set_input_as_handled()
			reset_action(slot[0] if not slot.is_empty() else str(f.get_meta("row")))
	elif event is InputEventKey and event.pressed and not event.echo and event.keycode in [KEY_DELETE, KEY_BACKSPACE] and not slot.is_empty():
		get_viewport().set_input_as_handled()
		clear_slot(slot[0], slot[1], slot[2])


func _unhandled_input(event: InputEvent) -> void:
	if is_visible_in_tree() and not capturing() and not overlay.visible and UiScreen.is_back(event):
		get_viewport().set_input_as_handled()
		close()


## A key, button, stick or trigger heard while capturing. Keys bind on press; pad buttons on
## release (so holding one can cancel), sticks and triggers when they come back to rest.
func _capture_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_ESCAPE:
			cancel_capture()
		elif event.keycode in [KEY_BACKSPACE, KEY_DELETE]:
			var c := capture
			capture = {}
			_close_overlay()
			clear_slot(c["action"], c["kind"], c["index"])
		elif capture["kind"] == "key":
			var b := InputBindings.event_to_binding(event)
			if b != "":
				_offer(b)
		return
	if event is InputEventMouseButton and event.pressed:
		cancel_capture()
		return
	if capture["kind"] == "key":
		if event is InputEventJoypadButton and event.pressed:
			cancel_capture()   # a pad can't press a key: it means "never mind"
		return
	if event is InputEventJoypadButton:
		var b := InputBindings.event_to_binding(event) if event.pressed else ""
		if event.pressed and b != "" and capture["pending"] == "":
			capture["pending"] = b
			capture["pending_at"] = _now()
		elif not event.pressed and capture["pending"] != "" and InputBindings.event_to_binding(_pressed_copy(event)) == capture["pending"]:
			if _now() - float(capture["pending_at"]) >= HOLD_TO_CANCEL:
				cancel_capture()
			else:
				_offer(capture["pending"])
	elif event is InputEventJoypadMotion:
		var b := InputBindings.event_to_binding(event)
		if b != "" and capture["pending"] == "":
			capture["pending"] = b
			capture["pending_at"] = _now()
		elif absf(event.axis_value) < 0.3 and str(capture["pending"]).begins_with("joy_axis:") \
				and InputBindings.JOY_AXES.get(str(capture["pending"]).trim_prefix("joy_axis:").left(-1), -1) == event.axis:
			_offer(capture["pending"])


static func _pressed_copy(event: InputEventJoypadButton) -> InputEventJoypadButton:
	var e := InputEventJoypadButton.new()
	e.button_index = event.button_index
	e.pressed = true
	return e


## The binding heard: assign it, or ask what to do when another action uses it.
func _offer(binding: String) -> void:
	var c := capture
	capture = {}
	var result := InputBindings.assign(cfg, c["action"], c["kind"], c["index"], binding)
	if result["ok"]:
		_done(c)
		return
	var other: String = result["conflict"]
	var family := "keyboard" if c["kind"] == "key" else Glyphs.pad_family
	_ask("Already in use",
		"%s already does \u201c%s\u201d. Use it for \u201c%s\u201d?" % [Glyphs.binding_bbcode(binding, family), _short_label(other), _short_label(c["action"])],
		[["Swap them", func(): InputBindings.assign(cfg, c["action"], c["kind"], c["index"], binding, "swap"); _done(c)],
		["Clear it there", func(): InputBindings.assign(cfg, c["action"], c["kind"], c["index"], binding, "clear"); _done(c)],
		["Cancel", func(): _close_overlay(); _focus_slot(c["action"], c["kind"], c["index"])]])


func _done(c: Dictionary) -> void:
	_close_overlay()
	refresh()
	changed.emit()
	_focus_slot(c["action"], c["kind"], c["index"])


func clear_slot(action: String, kind: String, index: int) -> void:
	if index >= InputBindings.slots(action, kind).size():
		return
	InputBindings.assign(cfg, action, kind, index, "")
	refresh()
	changed.emit()


func reset_action(action: String) -> void:
	InputBindings.reset(cfg, action)
	refresh()
	changed.emit()
	if get_viewport() and get_viewport().gui_get_focus_owner() == null:
		_focus_slot(action, "key", 0)


func _ask_reset_all() -> void:
	_ask("Reset all controls?", "Every action goes back to its default keys and buttons.",
		[["Reset all", func(): reset_all(); _close_overlay(); back_button.grab_focus()],
		["Cancel", func(): _close_overlay(); reset_all_button.grab_focus()]])


func reset_all() -> void:
	InputBindings.reset(cfg)
	refresh()
	changed.emit()


## A question on the overlay with a button per choice ([text, callable]); the first is focused.
func _ask(title: String, bbcode: String, choices: Array) -> void:
	overlay_title.text = title
	overlay_text.text = bbcode
	overlay_bar.visible = false
	for c in overlay_buttons.get_children():
		overlay_buttons.remove_child(c)
		c.queue_free()
	var first: Button = null
	var made: Array[Button] = []
	for ch in choices:
		var b := button(overlay_buttons, ch[0], ch[1], "Primary" if first == null else "")
		made.append(b)
		if first == null:
			first = b
	# the focus stays on the question: left and right go round its buttons, up and down nowhere
	for i in made.size():
		var b := made[i]
		var left := made[posmod(i - 1, made.size())].get_path()
		var right := made[posmod(i + 1, made.size())].get_path()
		b.focus_neighbor_left = left
		b.focus_neighbor_right = right
		b.focus_previous = left
		b.focus_next = right
		b.focus_neighbor_top = b.get_path()
		b.focus_neighbor_bottom = b.get_path()
	overlay.visible = true
	first.grab_focus.call_deferred()


func asking() -> bool:
	return overlay.visible and not capturing()


func overlay_choices() -> Array:
	return overlay_buttons.get_children().filter(func(c): return not c.is_queued_for_deletion())


func _close_overlay() -> void:
	overlay.visible = false


func _focus_after_overlay() -> void:
	var f := get_viewport().gui_get_focus_owner()
	if f == null or not f.is_visible_in_tree():
		rows[0]["slots"]["key"][0].grab_focus()


func _focus_slot(action: String, kind: String, index: int) -> void:
	var b := slot_button(action, kind, index)
	if b and b.is_visible_in_tree():
		b.grab_focus.call_deferred()
