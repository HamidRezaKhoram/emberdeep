class_name PauseMenu
extends UiScreen
## The in-game menu (Esc, or the controller's Back/View button): Resume, Settings,
## Credits, Leave game. The game is turn-based and shared, so nothing is frozen behind it: it
## only stops this player's input. Leaving asks first when it costs something: a host
## closes the table for every friend; a local game loses what wasn't quick-saved.
## A friend who joined just leaves (back to the title).
##
## 0.9.0 T4: the new style: a narrow card in the middle, the heading in the book type, one
## status line, the ways out as big buttons in the 20 px label style (Resume first, Leave set
## apart at the bottom) and a caption naming the key that closes it.

signal resume_requested
signal settings_requested
signal credits_requested
signal leave_requested

var heading: Label
var info: Label
var buttons: VBoxContainer
var resume_button: Button
var settings_button: Button
var credits_button: Button
var leave_button: Button
var keys_label: Label
var confirm_box: VBoxContainer
var confirm_label: Label
var confirm_leave: Button
var confirm_stay: Button
## Set by main.gd before opening: what leaving costs ("" = leave without asking).
var leave_warning := ""


func _init() -> void:
	super()
	mouse_filter = Control.MOUSE_FILTER_STOP
	var dim := ColorRect.new()
	dim.color = UiTheme.DIM
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var panel := PanelContainer.new()
	center.add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	sized(box, Vector2(380, 0))
	panel.add_child(box)
	heading = label(box, "A moment by the fire", "Heading")
	heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	info = note(box, "")
	info.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	buttons = VBoxContainer.new()
	box.add_child(buttons)
	resume_button = button(buttons, "Resume", func(): resume_requested.emit(), "LargePrimary")
	settings_button = button(buttons, "Settings", func(): settings_requested.emit(), "Large")
	credits_button = button(buttons, "Credits", func(): credits_requested.emit(), "Large")
	var gap := Control.new()
	sized(gap, Vector2(0, 8))
	buttons.add_child(gap)
	leave_button = button(buttons, "Leave game", _on_leave, "Large")
	for b in [resume_button, settings_button, credits_button, leave_button]:
		sized(b, Vector2(0, 48))
	keys_label = label(box, "Esc or B: back to the table", "Caption")
	keys_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	confirm_box = VBoxContainer.new()
	box.add_child(confirm_box)
	confirm_label = note(confirm_box, "", "Label")
	confirm_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	confirm_box.add_child(row)
	confirm_stay = button(row, "Stay", _cancel_confirm, "LargePrimary")
	confirm_leave = button(row, "Leave", func(): leave_requested.emit(), "Large")
	for b in [confirm_stay, confirm_leave]:
		sized(b, Vector2(160, 48))
	visible = false


## `status`: one line under the heading (e.g. "Hosting: 2 friends at the table").
func open(status: String, warning: String) -> void:
	info.text = status
	info.visible = status != ""
	leave_warning = warning
	visible = true
	_cancel_confirm()


func close() -> void:
	visible = false


func _on_leave() -> void:
	if leave_warning == "":
		leave_requested.emit()
		return
	confirm_label.text = leave_warning
	buttons.visible = false
	confirm_box.visible = true
	focus_first([confirm_stay])


func _cancel_confirm() -> void:
	buttons.visible = true
	confirm_box.visible = false
	focus_first([resume_button])


func _unhandled_input(event: InputEvent) -> void:
	if not is_visible_in_tree():
		return
	if UiScreen.is_back(event) or event.is_action_pressed("pause"):
		if confirm_box.visible:
			_cancel_confirm()
		else:
			resume_requested.emit()
		get_viewport().set_input_as_handled()
