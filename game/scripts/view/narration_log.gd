class_name NarrationLog
extends RichTextLabel
## The story page's text (0.9.0 T2: the log becomes a page; scripts/ui/hud/story_page.gd holds
## it). The GM's words are the story: larger, in the serif italic ("story" style), typed out
## like a storyteller speaking by tweening `visible_characters`. Rolls, blows and system lines
## are one-line rows in the small sans with an icon (a d20, crossed swords, a door, a note),
## at once. A chapter heading opens each room the party walks into (chapter()). With
## `story_only` the rolls and system rows are hidden (the GM, the players' words and the
## chapters stay); every entry is kept, so the filter can be turned back.
##
## - Any key, click or button shows the line whole at once (the press still does its job).
## - A new line arriving while one is being typed finishes it first, so rolls and combat
##   are never held back behind narration; a long reply (or a backlog) types faster.
## - Reduce motion (settings): every line appears whole.
## - Only the last MAX_PARAGRAPHS entries are kept.

const CHARS_PER_SECOND := 60.0
const MAX_TYPE_SECONDS := 4.0   # a longer line types faster, so it never takes longer
const COLORS := {
	"gm": "#f0d9a0", "player": "#8fd3ff", "roll": "#9be07a", "combat": "#ff9f8a",
}
const OTHER_COLOR := "#b8b0bf"
const CHAPTER_COLOR := "#f0c070"
## Entries kept; older ones are dropped (an hour-long session would otherwise grow the
## label, and the memory behind it, without end: found by scripts/soak.sh).
const MAX_PARAGRAPHS := 600
## The row icon of each kind (art/ui/actions/row_*.png); system lines about doors get a door.
const ROW_ICONS := {"roll": "row_roll", "combat": "row_combat", "system": "row_note", "player": "talk"}

signal entry_added(entry: Dictionary)

var reduce_motion := false
## Hide rolls and system rows: only the story (the GM, the players, the chapters).
var story_only := false:
	set(v):
		if v != story_only:
			story_only = v
			rebuild()
var ui_scale := 1.0
var _entries: Array = []   # {kind, text} and {kind: "chapter", text}
var _tween: Tween
var _typing_to := -1    # characters visible when the current line is done; -1: not typing


func _init() -> void:
	bbcode_enabled = true
	scroll_following = true


## Adds a log entry ({kind, text}); GM lines are typed out.
func add_entry(entry: Dictionary) -> void:
	finish()
	var e := {"kind": str(entry.get("kind", "")), "text": str(entry.get("text", ""))}
	_entries.append(e)
	_trim()
	if not shows(e):
		entry_added.emit(e)
		return
	var before := get_total_character_count()
	append_text(_bbcode(e))
	if e["kind"] == "gm" and not reduce_motion and is_inside_tree():
		_type(before, get_total_character_count())
	entry_added.emit(e)


## A chapter heading: the room the party walked into ("Feasting Hall").
func chapter(title: String) -> void:
	if title.strip_edges() == "":
		return
	for k in range(_entries.size() - 1, -1, -1):   # the same room as the last heading: no new one
		if _entries[k]["kind"] == "chapter":
			if _entries[k]["text"] == title:
				return
			break
	finish()
	var e := {"kind": "chapter", "text": title}
	if not _entries.is_empty() and _entries[-1]["kind"] == "chapter":
		# nothing was said under the last heading (the party only passed through): this one
		# takes its place, so walking back and forth doesn't stack empty headings
		_entries[-1] = e
		rebuild()
		return
	_entries.append(e)
	_trim()
	append_text(_bbcode(e))


## Does the page show this entry under the filter?
func shows(e: Dictionary) -> bool:
	return not story_only or str(e["kind"]) in ["gm", "player", "chapter"]


## The entries kept (tests): [{kind, text}].
func entries() -> Array:
	return _entries


## Writes every kept entry again (the filter changed, or the UI scale).
func rebuild() -> void:
	finish()
	clear()
	for e in _entries:
		if shows(e):
			append_text(_bbcode(e))
	while get_paragraph_count() > MAX_PARAGRAPHS:
		remove_paragraph(0)


func clear_entries() -> void:
	_entries.clear()
	finish()
	clear()


func _trim() -> void:
	while _entries.size() > MAX_PARAGRAPHS:
		_entries.pop_front()
	while get_paragraph_count() > MAX_PARAGRAPHS:
		remove_paragraph(0)


func _bbcode(e: Dictionary) -> String:
	var text := str(e["text"]).replace("[", "[lb]")
	var kind := str(e["kind"])
	var small := UiTheme.size("secondary", ui_scale)
	match kind:
		"gm":
			return "[color=%s][i]%s[/i][/color]\n\n" % [COLORS["gm"], text]
		"chapter":
			var px := UiTheme.size("label", ui_scale)
			return "[font=%s][font_size=%d][color=%s]%s[/color][/font_size][/font]\n" % [UiTheme.HEADING_FONT, px, CHAPTER_COLOR, text]
		_:
			var icon := str(ROW_ICONS.get(kind, "row_note"))
			if kind == "system" and ("door" in text.to_lower() or "stairs" in text.to_lower()):
				icon = "row_door"
			var path := ActionBar.ICON_DIR + icon + ".png"
			var img := "[img=%dx%d]%s[/img] " % [small, small, path] if ResourceLoader.exists(path) else ""
			return "%s[font_size=%d][color=%s]%s[/color][/font_size]\n" % [img, small, COLORS.get(kind, OTHER_COLOR), text]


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
