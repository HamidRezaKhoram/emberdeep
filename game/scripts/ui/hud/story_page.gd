class_name StoryPage
extends Control
## The story page (roadmap 0.9.0 T2; DESIGN_NOTES 9.3): the log as a narrow panel on the
## right, a chapter heading per room, the GM's words larger in the serif italic, rolls and
## system lines as one-line rows with an icon (NarrationLog), a "story only" filter and the
## talk box under it. It folds to a tab at the window's edge that shows a "new words" dot
## while something was said since it folded. Folding is remembered by the HUD for the session
## (main.gd may save it). The talk key opens it.
##
## 0.10.0 T3: two tabs, Story and Chat (ChatPanel: the players' table talk, which the GM never
## hears). The talk box under them speaks to whichever the tab says: `channel` is "gm" (the
## Story tab: a `say` intent to the game master) or "table" (the Chat tab: Chatter.say()).
## The chat_channel key (Tab, pad X) switches while typing; the chip left of the box and the
## tabs do it by mouse. A chat line while the Chat tab is hidden lights a dot on that tab.

signal fold_changed(folded: bool)
signal channel_changed(channel: String)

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
## 0.10.0 T3: who the talk box speaks to, "gm" or "table", and the Chat tab.
var channel := "gm"
var story_tab: Button
var chat_tab: Button
var channel_button: Button
var chat: ChatPanel
## A chat line came while the Chat tab was hidden (the Chat tab's dot).
var chat_unread := false
var _chat_dot: Control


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
	title_label = Label.new()   # kept for code that reads it; the tabs are the page's title now
	title_label.text = "Story"
	title_label.visible = false
	head.add_child(title_label)
	var tabs := ButtonGroup.new()
	story_tab = _tab_button("Story", "The story: the game master's words, rolls and blows.", tabs)
	head.add_child(story_tab)
	chat_tab = _tab_button("Chat", "Table talk: the players only. The game master never hears it.", tabs)
	head.add_child(chat_tab)
	_chat_dot = Control.new()   # the new-lines dot, drawn over the tab (not by it: a toggle that draws loses its text)
	_chat_dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_chat_dot.set_anchors_preset(Control.PRESET_FULL_RECT)
	_chat_dot.draw.connect(_draw_chat_dot)
	chat_tab.add_child(_chat_dot)
	story_tab.set_pressed_no_signal(true)
	story_tab.pressed.connect(func(): set_channel("gm"))
	chat_tab.pressed.connect(func(): set_channel("table"))
	var gap := Control.new()
	gap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	head.add_child(gap)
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
	chat = ChatPanel.new(false)
	chat.size_flags_vertical = Control.SIZE_EXPAND_FILL
	chat.visible = false
	chat.shown.connect(_on_chat)
	col.add_child(chat)
	var talk := HBoxContainer.new()
	talk.add_theme_constant_override("separation", 4)
	col.add_child(talk)
	channel_button = Button.new()
	channel_button.focus_mode = Control.FOCUS_NONE
	channel_button.theme_type_variation = "Small"
	channel_button.pressed.connect(func(): set_channel("table" if channel == "gm" else "gm"))
	talk.add_child(channel_button)
	input_line = LineEdit.new()
	input_line.placeholder_text = "Speak to the game master"
	input_line.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	input_line.gui_input.connect(_on_box_input)
	talk.add_child(input_line)
	_show_channel()
	tab = Button.new()
	tab.focus_mode = Control.FOCUS_NONE
	tab.mouse_filter = Control.MOUSE_FILTER_STOP
	tab.tooltip_text = "Open the story page"
	tab.pressed.connect(func(): set_folded(false))
	tab.draw.connect(_draw_tab)
	add_child(tab)
	tab.visible = false


func _tab_button(text: String, tip: String, group: ButtonGroup) -> Button:
	var b := Button.new()
	b.text = text
	b.toggle_mode = true
	b.button_group = group
	b.focus_mode = Control.FOCUS_NONE
	b.theme_type_variation = "Small"
	b.tooltip_text = tip
	return b


## Speak to the game master ("gm": the Story tab) or the table ("table": the Chat tab).
func set_channel(ch: String) -> void:
	ch = "table" if ch == "table" else "gm"
	if ch == channel:
		_show_channel()
		return
	channel = ch
	if ch == "table":
		chat_unread = false
	_show_channel()
	channel_changed.emit(ch)


func _show_channel() -> void:
	var table := channel == "table"
	story_tab.set_pressed_no_signal(not table)
	chat_tab.set_pressed_no_signal(table)
	log_label.visible = not table
	chat.visible = table
	filter_button.visible = not table
	channel_button.text = "Table" if table else "GM"
	channel_button.tooltip_text = "Who hears you: %s. Press to speak to %s (or %s while typing)." % [
		"the table (the players only)" if table else "the game master", "the game master" if table else "the table", Hints.keys_for("chat_channel")]
	if table:
		input_line.placeholder_text = "Say to the table (the GM never hears)" if Net.is_online() else "A note for the table (this screen)"
		input_line.max_length = Chatter.MAX_LEN
	else:
		input_line.placeholder_text = "Speak to the game master"
		input_line.max_length = 0
	_chat_dot.queue_redraw()


## While typing, the chat_channel key (Tab, pad X) switches who hears; the words stay.
func _on_box_input(event: InputEvent) -> void:
	if event.is_action_pressed("chat_channel") and not (event is InputEventKey and event.echo):
		set_channel("table" if channel == "gm" else "gm")
		input_line.accept_event()


func _on_chat(_msg: Dictionary) -> void:
	if channel != "table":
		chat_unread = true
		_chat_dot.queue_redraw()
	if folded:
		unread = true
		tab.queue_redraw()


func _draw_chat_dot() -> void:
	if not chat_unread:
		return
	var s := ui_scale
	var c := Vector2(_chat_dot.size.x - 5.0 * s, 5.0 * s)
	_chat_dot.draw_circle(c, 4.0 * s, Palette.WARNING)
	_chat_dot.draw_arc(c, 4.0 * s, 0, TAU, 16, Color(0.05, 0.03, 0.03, 0.9), maxf(1.0, s), true)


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
	chat.set_ui_scale(s)
	# the theme's "Small" chips have only a normal look: a pressed tab took the big buttons'
	# margins and lost its word. The tabs and the chip keep the small margins in every state.
	var b := maxi(1, roundi(s))
	var r := roundi(4 * s)
	var m := roundi(3 * s)
	var on := UiTheme.box(Color("5e472f"), UiTheme.CANDLE, b, r, m)
	var hover := UiTheme.box(UiTheme.WOOD_HOVER, Color(UiTheme.CANDLE, 0.6), b, r, m)
	var off := UiTheme.box(Color(UiTheme.WOOD_LIGHT, 0.8), Color(UiTheme.EDGE, 0.6), b, r, m)
	for box in [on, hover, off]:
		box.content_margin_left = roundi(10 * s)
		box.content_margin_right = roundi(10 * s)
	for btn in [story_tab, chat_tab, channel_button]:
		btn.add_theme_stylebox_override("normal", off)
		btn.add_theme_stylebox_override("pressed", on)
		btn.add_theme_stylebox_override("hover_pressed", on)
		btn.add_theme_stylebox_override("hover", hover)
	for btn in [story_tab, chat_tab]:   # the tabs are the page's title: the body size, not the chips'
		btn.add_theme_font_size_override("font_size", UiTheme.size("body", s))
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
