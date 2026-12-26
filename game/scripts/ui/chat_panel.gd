class_name ChatPanel
extends VBoxContainer
## Talk at the table (ROADMAP 0.10.0 T3): the players' chat, never the game master's ears.
## The story page's "Chat" tab holds one (without a box of its own: the story page's talk box
## speaks to the table while that tab is up); T2's lobby hosts another, with its own box, in
## the container it leaves for it:
##
##     var chat := ChatPanel.build_into(lobby.chat_slot)   # fills the slot, with a talk box
##     chat.set_ui_scale(s)                                # follow the UI scale (optional)
##
## Either way the lines come from Chatter (scripts/net/chatter.gd), which keeps the last
## lines, so what was said in the lobby is still there in the game. Each line is the speaker's
## name in their hero's colour (lightened where the panel needs it to read) and their words;
## a hot-seat note says "note"; a refusal (too fast) is a muted line. Words are escaped (no
## BBCode from anyone). View only: it never touches GameState.

signal shown(msg: Dictionary)   # a line was added (the story page's tab shows a dot)

const EMPTY_TEXT := "Talk to the table: only the players read this, never the game master."

var log_label: RichTextLabel
var input: LineEdit            # null when the panel has no box of its own (the story page's tab)
var empty_label: Label
var ui_scale := 1.0
var _lines: Array = []          # the messages shown, for a rebuild at another scale


## Makes a panel inside `parent` (it fills it), connected to Chatter, with the lines said so far.
static func build_into(parent: Control, with_input: bool = true) -> ChatPanel:
	var p := ChatPanel.new(with_input)
	p.set_anchors_preset(Control.PRESET_FULL_RECT)
	p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	p.size_flags_vertical = Control.SIZE_EXPAND_FILL
	parent.add_child(p)
	return p


func _init(with_input: bool = true) -> void:
	add_theme_constant_override("separation", 4)
	mouse_filter = Control.MOUSE_FILTER_STOP
	empty_label = Label.new()
	empty_label.text = EMPTY_TEXT
	empty_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	UiTheme.apply_label(empty_label, "secondary")
	add_child(empty_label)
	log_label = RichTextLabel.new()
	log_label.bbcode_enabled = true
	log_label.scroll_following = true
	log_label.focus_mode = Control.FOCUS_NONE
	log_label.selection_enabled = false
	log_label.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(log_label)
	if with_input:
		input = LineEdit.new()
		input.placeholder_text = "Say to the table"
		input.max_length = Chatter.MAX_LEN
		input.text_submitted.connect(_on_submit)
		add_child(input)
	for m in Chatter.history:
		_add(m)
	Chatter.message.connect(_on_message)


func _exit_tree() -> void:
	if Chatter.message.is_connected(_on_message):
		Chatter.message.disconnect(_on_message)


func _enter_tree() -> void:
	if not Chatter.message.is_connected(_on_message):
		Chatter.message.connect(_on_message)


func set_ui_scale(s: float) -> void:
	ui_scale = s
	log_label.clear()
	for m in _lines:
		log_label.append_text(line_bbcode(m, ui_scale))


## Forgets the lines shown (a new local game).
func clear_lines() -> void:
	_lines.clear()
	log_label.clear()
	empty_label.visible = true


## The lines shown, as plain text (tests).
func text() -> String:
	return log_label.get_parsed_text()


func _on_message(msg: Dictionary) -> void:
	_add(msg)
	shown.emit(msg)


func _add(msg: Dictionary) -> void:
	_lines.append(msg)
	while _lines.size() > Chatter.HISTORY + 20:
		_lines.pop_front()
	empty_label.visible = false
	log_label.append_text(line_bbcode(msg, ui_scale))


func _on_submit(t: String) -> void:
	input.clear()
	Chatter.say(t)


## One chat line in BBCode: "Name: words", the name bold in its hero's colour; the words escaped.
static func line_bbcode(msg: Dictionary, s: float = 1.0) -> String:
	var px := UiTheme.size("body", s)
	var words := str(msg.get("text", "")).replace("[", "[lb]")
	match str(msg.get("kind", "chat")):
		"system":
			return "[font_size=%d][color=#%s]%s[/color][/font_size]\n" % [UiTheme.size("secondary", s), UiTheme.MUTED.to_html(false), words]
		"note":
			var who := str(msg.get("name", "")).replace("[", "[lb]")
			return "[font_size=%d][color=#%s][b]%s[/b][/color] [color=#%s](note)[/color]  [color=#%s]%s[/color][/font_size]\n" % [
				px, name_color(int(msg.get("color", -1))).to_html(false), who if who != "" else "Note", UiTheme.MUTED.to_html(false), UiTheme.INK.to_html(false), words]
	var who2 := str(msg.get("name", "?")).replace("[", "[lb]")
	return "[font_size=%d][color=#%s][b]%s:[/b][/color]  [color=#%s]%s[/color][/font_size]\n" % [
		px, name_color(int(msg.get("color", -1))).to_html(false), who2, UiTheme.INK.to_html(false), words]


## A hero colour that reads on the panel's dark wood (WCAG 4.5:1): Palette.hero(i), lightened
## as far as needed; candle for a speaker with no hero yet (the lobby).
static func name_color(i: int) -> Color:
	var c := Palette.hero(i) if i >= 0 else UiTheme.CANDLE
	var step := 0
	while UiTheme.contrast(c, UiTheme.WOOD) < 4.5 and step < 8:
		c = c.lightened(0.15)
		step += 1
	return c
