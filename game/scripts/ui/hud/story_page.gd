class_name StoryPage
extends Control
## The story page (roadmap 0.9.0 T2; DESIGN_NOTES 9.3): the log as a narrow panel on the
## right, a chapter heading per room, the GM's words larger in the serif italic, rolls and
## system lines as one-line rows with an icon (NarrationLog), a "story only" filter and the
## talk box under it. It folds to a tab at the window's edge that shows a "new words" dot
## while something was said since it folded. Folding is remembered by the HUD for the session
## (main.gd may save it). The talk key opens it.

signal fold_changed(folded: bool)

const WIDTH := 288.0       # at UI scale 1.0
const TAB := Vector2(34, 96)

var ui_scale := 1.0
var folded := false
var panel: PanelContainer
var log_label: NarrationLog
var input_line: LineEdit
var title_label: Label
var filter_button: Button
var fold_button: Button
var tab: Button
## Something new was said while folded (the tab's dot).
var unread := false


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel = PanelContainer.new()
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(panel)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 4)
	panel.add_child(col)
	var head := HBoxContainer.new()
	col.add_child(head)
	title_label = Label.new()
	title_label.text = "Story"
	UiTheme.apply_label(title_label, "subheading")
	title_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(title_label)
	filter_button = Button.new()
	filter_button.toggle_mode = true
	filter_button.focus_mode = Control.FOCUS_NONE
	filter_button.theme_type_variation = "Small"
	filter_button.text = "All"
	filter_button.tooltip_text = "Show every line (rolls, blows and notes) or only the story (the game master and the players)."
	filter_button.toggled.connect(func(on: bool): set_story_only(on))
	head.add_child(filter_button)
	fold_button = Button.new()
	fold_button.text = "›"
	fold_button.focus_mode = Control.FOCUS_NONE
	fold_button.theme_type_variation = "Small"
	fold_button.tooltip_text = "Fold the story page to a tab (it shows a dot when there are new words)."
	fold_button.pressed.connect(func(): set_folded(true))
	head.add_child(fold_button)
	log_label = NarrationLog.new()
	log_label.focus_mode = Control.FOCUS_NONE
	log_label.size_flags_vertical = Control.SIZE_EXPAND_FILL
	log_label.selection_enabled = false
	log_label.entry_added.connect(_on_entry)
	col.add_child(log_label)
	input_line = LineEdit.new()
	input_line.placeholder_text = "Speak to the game master"
	col.add_child(input_line)
	tab = Button.new()
	tab.focus_mode = Control.FOCUS_NONE
	tab.mouse_filter = Control.MOUSE_FILTER_STOP
	tab.tooltip_text = "Open the story page"
	tab.pressed.connect(func(): set_folded(false))
	tab.draw.connect(_draw_tab)
	add_child(tab)
	tab.visible = false


func set_story_only(on: bool) -> void:
	filter_button.set_pressed_no_signal(on)
	filter_button.text = "Story" if on else "All"
	log_label.story_only = on


func set_folded(on: bool) -> void:
	if on == folded:
		return
	folded = on
	if not on:
		unread = false
	panel.visible = not on
	tab.visible = on
	tab.queue_redraw()
	fold_changed.emit(on)


func _on_entry(e: Dictionary) -> void:
	if folded and str(e.get("kind", "")) in ["gm", "player", "combat", "roll"]:
		unread = true
		tab.queue_redraw()


func set_ui_scale(s: float) -> void:
	ui_scale = s
	log_label.ui_scale = s
	log_label.rebuild()
	tab.custom_minimum_size = TAB * s
	tab.size = TAB * s


## The rectangle the page (or its tab) covers, in this control's parent coordinates.
func covered() -> Rect2:
	if folded:
		return Rect2(position + tab.position, tab.size)
	return Rect2(position, size)


## The words the page shows (the word count leaves the page out; tests read it).
func visible_words() -> PackedStringArray:
	return PackedStringArray(["Story"]) if folded else PackedStringArray()


## The tab: a scroll's edge with the word up the side and the new-words dot.
func _draw_tab() -> void:
	var r := Rect2(Vector2.ZERO, tab.size)
	var s := ui_scale
	var fs := UiTheme.size("secondary", s)
	var font := UiTheme.font("label")
	# the word, turned up the side
	tab.draw_set_transform(Vector2(r.size.x / 2.0 + fs * 0.36, r.size.y / 2.0), -PI / 2.0)
	tab.draw_string(font, Vector2(-r.size.y / 2.0, 0), "Story", HORIZONTAL_ALIGNMENT_CENTER, r.size.y, fs, UiTheme.CANDLE)
	tab.draw_set_transform(Vector2.ZERO)
	if unread:
		var c := Vector2(r.size.x / 2.0, 9.0 * s)
		tab.draw_circle(c, 5.0 * s, Palette.WARNING)
		tab.draw_arc(c, 5.0 * s, 0, TAU, 16, Color(0.05, 0.03, 0.03, 0.9), maxf(1.0, s), true)
