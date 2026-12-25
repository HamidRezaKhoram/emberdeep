class_name NarrationLog
extends RichTextLabel
## The game log. The GM's lines are typed out, like a storyteller speaking, by tweening
## `visible_characters`; everything else (rolls, combat, system lines) appears at once.
##
## - Any key, click or button shows the line whole at once (the press still does its job).
## - A new line arriving while one is being typed finishes it first, so rolls and combat
##   are never held back behind narration; a long reply (or a backlog) types faster.
## - Reduce motion (settings): every line appears whole.
## - Only the last MAX_PARAGRAPHS paragraphs are kept.
## Streaming the providers' tokens as they arrive is not done yet: a whole reply is typed.

const CHARS_PER_SECOND := 60.0
const MAX_TYPE_SECONDS := 4.0   # a longer line types faster, so it never takes longer
const COLORS := {
	"gm": "#f0d9a0", "player": "#8fd3ff", "roll": "#9be07a", "combat": "#ff9f8a",
}
const OTHER_COLOR := "#a9a3b3"
## Paragraphs kept on screen; older ones are dropped (an hour-long session would otherwise
## grow the label, and the memory behind it, without end: found by scripts/soak.sh).
const MAX_PARAGRAPHS := 600

var reduce_motion := false
var _tween: Tween
var _typing_to := -1    # characters visible when the current line is done; -1: not typing


func _init() -> void:
	bbcode_enabled = true
	scroll_following = true


## Adds a log entry ({kind, text}) in its color; GM lines are typed out.
func add_entry(entry: Dictionary) -> void:
	finish()
	while get_paragraph_count() > MAX_PARAGRAPHS:
		remove_paragraph(0)
	var text := str(entry.get("text", "")).replace("[", "[lb]")
	var kind := str(entry.get("kind", ""))
	var before := get_total_character_count()
	match kind:
		"gm":
			append_text("[color=%s][i]%s[/i][/color]\n\n" % [COLORS["gm"], text])
		"player", "roll", "combat":
			append_text("[color=%s]%s[/color]\n" % [COLORS[kind], text])
		_:
			append_text("[color=%s]%s[/color]\n" % [OTHER_COLOR, text])
	if kind == "gm" and not reduce_motion and is_inside_tree():
		_type(before, get_total_character_count())


## A line is being typed out.
func typing() -> bool:
	return _typing_to >= 0


## Shows the line being typed whole, at once.
func finish() -> void:
	if _tween:
		_tween.kill()
		_tween = null
	_typing_to = -1
	visible_characters = -1


func _type(from: int, to: int) -> void:
	var chars := to - from
	if chars <= 0:
		return
	_typing_to = to
	visible_characters = from
	_tween = create_tween()
	_tween.tween_property(self, "visible_characters", to, minf(chars / CHARS_PER_SECOND, MAX_TYPE_SECONDS))
	_tween.tween_callback(finish)


func _input(event: InputEvent) -> void:
	if not typing():
		return
	if (event is InputEventKey or event is InputEventMouseButton or event is InputEventJoypadButton) \
			and event.is_pressed() and not event.is_echo():
		finish()   # not marked handled: the key still moves, talks or ends the turn
