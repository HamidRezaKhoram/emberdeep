class_name UiSounds
extends Node
## Menu and HUD sounds, wired to every control in the tree without touching the screens:
## a button or slider that gets focus or the pointer plays `ui_hover`, a press plays
## `ui_click` (`ui_confirm` for a Primary button, `ui_back` for Back/Close/Cancel), a check
## box `ui_toggle`, a slider `ui_slide`, and a screen (a UiScreen other than the HUD and
## the title) `ui_open` / `ui_close` as it shows and hides. Files are found by name like
## every other sound (docs/ASSETS.md: audio/sfx/ui_*.wav|ogg); a missing one falls back as
## `names_for()` says, then to silence. Plays on the "UI" bus (Settings > Sound > Menu sounds).
##
## A control can pick its own sound with `set_meta("ui_sound", "ui_confirm")`, or none with
## `set_meta("ui_sound", "")`; a screen opts out of open/close with `set_meta("ui_panel", false)`.
## View-only: never touches the game state, and its pitch jitter uses its own RNG.

const BUS := "UI"
const VOICES := 4
const HOVER_GAP_MS := 45       # hover sounds closer than this are dropped (a pointer sweeping a list)
const SLIDE_GAP_MS := 70
const AFTER_OPEN_MS := 150     # a screen that opens focuses its first button: no hover on top of the open
const BACK_WORDS := ["back", "close", "cancel", "resume", "done", "no", "leave", "quit to title", "keep playing"]

var assets: AssetLibrary
var _voices: Array[AudioStreamPlayer] = []
var _next := 0
var _last_ms := {}                     # sound name -> ticks of its last play
var _quiet_until := 0
var _rng := RandomNumberGenerator.new()   # view-only, never the game's Dice
## Every sound this node played, newest last (for tests and the dev gallery; capped).
var played: Array[String] = []


func _init(library: AssetLibrary = null) -> void:
	assets = library if library != null else AssetLibrary.new(AudioDirector.AUDIO_DIR)


func _ready() -> void:
	AudioDirector.ensure_buses()
	for i in VOICES:
		var p := AudioStreamPlayer.new()
		p.bus = BUS
		add_child(p)
		_voices.append(p)
	_rng.randomize()
	get_tree().node_added.connect(watch)
	watch_tree(get_tree().root)


## Wires `root` and everything under it (nodes added later are wired as they enter the tree).
func watch_tree(root: Node) -> void:
	watch(root)
	for c in root.get_children():
		watch_tree(c)


## Wires one node if it is a control that makes a sound. Safe to call twice.
func watch(n: Node) -> void:
	if not n is Control or n.has_meta("_ui_sounds"):
		return
	n.set_meta("_ui_sounds", true)
	var c := n as Control
	if c is BaseButton:
		var b := c as BaseButton
		b.mouse_entered.connect(_hover.bind(b))
		b.focus_entered.connect(_hover.bind(b))
		if b.toggle_mode:
			b.toggled.connect(func(_on: bool): play(names_for(b, "toggle")))
		else:
			b.pressed.connect(func(): play(names_for(b, "press")))
	elif c is Range and c.focus_mode != Control.FOCUS_NONE:
		var r := c as Range
		r.mouse_entered.connect(_hover.bind(r))
		r.focus_entered.connect(_hover.bind(r))
		r.value_changed.connect(func(_v: float): _slide(r))
	if is_panel(c):
		c.set_meta("_ui_shown", c.is_inside_tree() and c.is_visible_in_tree())
		c.visibility_changed.connect(_panel_toggled.bind(c))


## Screens that sound as they open and close: every UiScreen but the HUD and the title,
## unless it says otherwise (meta "ui_panel").
static func is_panel(c: Control) -> bool:
	if c.has_meta("ui_panel"):
		return bool(c.get_meta("ui_panel"))
	return c is UiScreen and not (c is Hud or c is TitleScreen)


## The sounds a control plays for `what` ("press", "toggle", "hover", "slide"), most specific
## first; the last is the fallback. Pure, tested.
static func names_for(c: Control, what: String) -> Array[String]:
	var out: Array[String] = []
	if c.has_meta("ui_sound") and what in ["press", "toggle"]:
		var own := str(c.get_meta("ui_sound"))
		if own == "":
			return out   # this control is silent
		out.append(own)
	match what:
		"hover":
			out.append("ui_hover")
		"slide":
			out.append_array(["ui_slide", "ui_hover"] as Array[String])
		"toggle":
			out.append_array(["ui_toggle", "ui_click"] as Array[String])
		_:
			if c is Button and is_back_button(c as Button):
				out.append("ui_back")
			elif c.theme_type_variation in ["Primary", "LargePrimary"]:
				out.append("ui_confirm")
			out.append("ui_click")
	return out


## A button that goes back or closes something, by its words ("Back", "Close", "Cancel" …).
static func is_back_button(b: Button) -> bool:
	var t := b.text.strip_edges().to_lower()
	for w in BACK_WORDS:
		if t == w or t.begins_with(w + " ") or t.ends_with(" " + w):
			return true
	return false


## Plays the first of `names` that has a file; returns it, or "".
func play(names: Array[String]) -> String:
	for n in names:
		var streams := assets.sounds("sfx/" + n)
		if streams.is_empty():
			continue
		var p := _voices[_next]
		_next = (_next + 1) % _voices.size()
		p.stream = streams[_rng.randi() % streams.size()]
		p.pitch_scale = 1.0 + _rng.randf_range(-1.0, 1.0) * AudioDirector.pitch_jitter(n)
		p.play()
		_last_ms[n] = Time.get_ticks_msec()
		played.append(n)
		if played.size() > 64:
			played.pop_front()
		return n
	return ""


func _hover(c: Control) -> void:
	if not c.is_visible_in_tree() or (c is BaseButton and (c as BaseButton).disabled):
		return
	var now := Time.get_ticks_msec()
	if now < _quiet_until or now - int(_last_ms.get("ui_hover", -100000)) < HOVER_GAP_MS:
		return
	play(names_for(c, "hover"))


func _slide(r: Range) -> void:
	# only a slider the player is moving (focused or under the pointer), not one set by code
	if not r.is_visible_in_tree() or not (r.has_focus() or r.get_global_rect().has_point(r.get_global_mouse_position())):
		return
	var now := Time.get_ticks_msec()
	if now - int(_last_ms.get("ui_slide", _last_ms.get("ui_hover", -100000))) < SLIDE_GAP_MS:
		return
	_last_ms["ui_slide"] = now
	play(names_for(r, "slide"))


func _panel_toggled(c: Control) -> void:
	var shown := c.is_visible_in_tree()
	if not c.is_node_ready() or shown == bool(c.get_meta("_ui_shown", false)):
		c.set_meta("_ui_shown", shown)
		return   # built hidden, or a parent's visibility changed nothing for this screen
	c.set_meta("_ui_shown", shown)
	if shown:
		_quiet_until = Time.get_ticks_msec() + AFTER_OPEN_MS
		play(["ui_open", "ui_click"] as Array[String])
	else:
		play(["ui_close", "ui_back"] as Array[String])
