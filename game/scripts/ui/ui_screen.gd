class_name UiScreen
extends Control
## Base for the screens built in code (title, settings, pause menu, HUD): full-rect,
## sizes that follow the UI scale, and small builders so every screen labels, spaces
## and focuses its controls the same way. Looks come from UiTheme (one Theme for all).

signal ui_scale_changed(scale: float)

var ui_scale := 1.0
var _sized: Array = []   # [control, base minimum size at scale 1.0]


func _init() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


## Gives `c` a minimum size of `base` (at UI scale 1.0) that follows the UI scale.
func sized(c: Control, base: Vector2) -> Control:
	_sized.append([c, base])
	c.custom_minimum_size = base * ui_scale
	return c


func set_ui_scale(s: float) -> void:
	ui_scale = s
	for pair in _sized:
		if is_instance_valid(pair[0]):
			pair[0].custom_minimum_size = pair[1] * s
	ui_scale_changed.emit(s)


func label(parent: Control, text: String, variation: String = "") -> Label:
	var l := Label.new()
	l.text = text
	if variation != "":
		l.theme_type_variation = variation
	parent.add_child(l)
	return l


## A label with word wrap that never asks for more width than its container gives it.
func note(parent: Control, text: String, variation: String = "Note") -> Label:
	var l := label(parent, text, variation)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return l


## `text` above `control`, both added to `parent`; returns the control.
func labeled(parent: Control, text: String, control: Control) -> Control:
	label(parent, text)
	parent.add_child(control)
	control.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return control


func button(parent: Control, text: String, cb: Callable, variation: String = "") -> Button:
	var b := Button.new()
	b.text = text
	if variation != "":
		b.theme_type_variation = variation
	b.pressed.connect(cb)
	parent.add_child(b)
	return b


func column(parent: Control) -> VBoxContainer:
	var col := VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(col)
	return col


func card(parent: Control, heading: String, base_width: float) -> VBoxContainer:
	var panel := PanelContainer.new()
	panel.theme_type_variation = "Card"
	sized(panel, Vector2(base_width, 0))
	parent.add_child(panel)
	var box := VBoxContainer.new()
	panel.add_child(box)
	if heading != "":
		label(box, heading, "Subheading")
	return box


## The first visible, enabled, focusable control among `candidates`, focused (deferred,
## so the key that opened the screen doesn't also press it).
func focus_first(candidates: Array) -> void:
	for c in candidates:
		if c is Control and c.is_visible_in_tree() and c.focus_mode != Control.FOCUS_NONE and not (c is BaseButton and c.disabled):
			c.grab_focus.call_deferred()
			return


## Esc / controller B on an open screen.
static func is_back(event: InputEvent) -> bool:
	return event.is_action_pressed("ui_cancel") or (InputMap.has_action("cancel") and event.is_action_pressed("cancel"))
