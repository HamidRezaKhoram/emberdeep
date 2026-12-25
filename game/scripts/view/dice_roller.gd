class_name DiceRoller
extends Control
## A small die in the corner of the map that tumbles when a roll plays and lands on the
## number the rules rolled (the event's `natural`), so every roll feels thrown. Crits
## glow gold, natural 1s crack red. View only: the result is already decided; the faces
## shown while it tumbles come from a view-only RNG, never the game's dice.
##
## - Starts on Presenter.began, so it lands about as the hit or miss shows.
## - Skippable: any key, click or button lands it at once (the press still does its job).
## - Catching up (a backlog of events) or reduce motion: lands at once, no spin.
## - Art by file name (docs/ASSETS.md): art/ui/die_d20.png, art/ui/die_heal.png
##   (drawn under the number); without them it draws its own shape.

const TUMBLE_SECONDS := 0.5
const FACE_SECONDS := 0.06     # how often the face changes while it tumbles
const POP_SECONDS := 0.16      # the bounce when it lands
const HOLD_SECONDS := 2.2      # stays up after landing...
const FADE_SECONDS := 0.5      # ...then fades
const DIE_SIZE := 72.0
const LABEL_HEIGHT := 22.0
const MARGIN := 16.0
const BONE := Color("e8dcc0")      # the heroes' dice: bone
const BONE_EDGE := Color("8a7a5c")
const GM_DIE := Color("6b3030")    # the creatures' dice: old bloodstone
const GM_EDGE := Color("2a1414")
const HEAL_DIE := Color("8fd49a")
const HEAL_EDGE := Color("2f6a3a")
const CRIT_GLOW := Color("ffd166")
const FUMBLE_RED := Color("ff5a4a")

var reduce_motion := false
var _ui_scale := 1.0
var _lift := 0.0
## The playback it follows (create()); its backlog makes the die land at once.
var presenter: Presenter
var art := AssetLibrary.new("res://art/")
## The roll on show (roll_of() of its event, plus `who`), {} when idle.
var roll: Dictionary = {}
var _t := 0.0          # seconds since this roll started
var _tumble := 0.0     # how long this roll tumbles
var _face := 0         # the face shown while tumbling
var _next_face := 0.0
var _rng := RandomNumberGenerator.new()


## Makes the roller, puts it in the bottom-left corner of `parent` (a CanvasLayer or a
## full-screen Control) and has it follow `presenter`.
static func create(parent: Node, presenter: Presenter, cfg: ConfigFile) -> DiceRoller:
	var d := DiceRoller.new()
	d.reduce_motion = Settings.reduce_motion(cfg)
	d.size = Vector2(DIE_SIZE * 4.0, DIE_SIZE + LABEL_HEIGHT * 2.5)
	d.anchor_top = 1.0
	d.anchor_bottom = 1.0
	d.set_ui_scale(Settings.ui_scale(cfg))
	parent.add_child(d)
	d.presenter = presenter
	presenter.began.connect(d._on_began)
	return d


## Follows the player's UI scale (settings: ui.scale), live; stays in the bottom-left corner.
func set_ui_scale(s: float) -> void:
	_ui_scale = s
	_place()


## Sits `px` higher than the corner, over whatever the HUD shows along the bottom (the
## hint box: Hud.bottom_reserve_changed), so the two never cover each other.
func set_lift(px: float) -> void:
	_lift = maxf(px, 0.0)
	_place()


## The rectangle the roller draws in, in its parent's coordinates (scaled).
func footprint() -> Rect2:
	return Rect2(position, size * scale)


func _place() -> void:
	var base := Vector2(DIE_SIZE * 4.0, DIE_SIZE + LABEL_HEIGHT * 2.5)
	scale = Vector2(_ui_scale, _ui_scale)
	offset_left = MARGIN
	offset_top = -MARGIN - _lift - base.y * _ui_scale
	offset_right = offset_left + base.x
	offset_bottom = offset_top + base.y


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rng.randomize()


## The die an event throws, or {} if it rolls none. Pure, so the mapping is tested:
## {kind: attack|save|check|heal, sides: 20 (0 for a heal total), value, flair: crit|fumble|"",
##  success, by_hero, actor, label, other: the die not kept on advantage/disadvantage or -1}
static func roll_of(ev: Dictionary) -> Dictionary:
	var t := str(ev.get("type", ""))
	var r := {}
	match t:
		"attack", "ranged_attack":
			var n := int(ev.get("natural", 0))
			var label := "attack"
			if t == "ranged_attack":
				label = str(ev.get("with", "shot")).replace("_", " ")
			elif ev.get("opportunity", false):
				label = "opportunity attack"
			r = {"kind": "attack", "sides": 20, "value": n, "success": bool(ev.get("hit", false)),
				"actor": str(ev.get("attacker", "")), "label": label,
				"by_hero": not ev.has("attacker_key"),
				"flair": "crit" if ev.get("crit", false) else ("fumble" if n == 1 else "")}
			var attack_rolls: Array = ev.get("rolls", [])
			if attack_rolls.size() == 2:   # Disadvantage: the higher die is shown small
				r["other"] = int(attack_rolls[1]) if int(attack_rolls[0]) == n else int(attack_rolls[0])
		"save":
			# a creature's saving throw against a hero's spell (Sacred Flame): its own die
			var n := int(ev.get("natural", 0))
			r = {"kind": "save", "sides": 20, "value": n, "success": bool(ev.get("success", false)),
				"actor": str(ev.get("actor", "")), "label": "%s save" % str(ev.get("ability", "dex")), "by_hero": false,
				"flair": ""}
		"death_save":
			var n := int(ev.get("natural", 0))
			r = {"kind": "save", "sides": 20, "value": n, "success": bool(ev.get("success", false)),
				"actor": str(ev.get("actor", "")), "label": "death save", "by_hero": true,
				"flair": "crit" if n == 20 else ("fumble" if n == 1 else "")}
		"check_success", "check_fail":
			if not ev.has("natural"):
				return {}
			var n := int(ev["natural"])
			var what := str(ev.get("skill", ""))
			if ev.has("method"):   # a locked door: picked with Thieves' Tools or forced
				what = "pick the lock" if ev["method"] == "pick" else "force the door"
			elif what == "":
				what = str(ev.get("ability", "check"))
			r = {"kind": "check", "sides": 20, "value": n, "success": t == "check_success",
				"actor": str(ev.get("actor", "")), "label": what.replace("_", " "), "by_hero": true,
				"flair": "crit" if n == 20 else ("fumble" if n == 1 else "")}
			var rolls: Array = ev.get("rolls", [])
			if rolls.size() == 2:
				r["other"] = int(rolls[1]) if int(rolls[0]) == n else int(rolls[0])
		"search":
			var n := int(ev.get("natural", 0))
			r = {"kind": "check", "sides": 20, "value": n, "success": int(ev.get("found", 0)) > 0,
				"actor": str(ev.get("actor", "")), "label": "search", "by_hero": true,
				"flair": "crit" if n == 20 else ("fumble" if n == 1 else "")}
			var search_rolls: Array = ev.get("rolls", [])
			if search_rolls.size() == 2:
				r["other"] = int(search_rolls[1]) if int(search_rolls[0]) == n else int(search_rolls[0])
		"trap_triggered":
			if not ev.has("natural"):
				return {}   # a pit: no save, nothing to roll
			var n := int(ev["natural"])
			r = {"kind": "save", "sides": 20, "value": n, "success": bool(ev.get("success", false)),
				"actor": str(ev.get("actor", "")), "label": "%s save" % str(ev.get("save", "dex")), "by_hero": true,
				"flair": "crit" if n == 20 else ("fumble" if n == 1 else "")}
		"healed":
			r = {"kind": "heal", "sides": 0, "value": int(ev.get("rolled", ev.get("amount", 0))), "success": true,
				"actor": str(ev.get("actor", "")), "label": str(ev.get("item", "heal")).to_lower(), "by_hero": true, "flair": ""}
		_:
			return {}
	if not r.has("other"):
		r["other"] = -1
	return r


func _on_began(ev: Dictionary) -> void:
	show_event(ev, presenter != null and presenter.catching_up())


## Throws the die for `ev` (ignored if it rolls none). `instant`: land at once.
func show_event(ev: Dictionary, instant: bool = false) -> void:
	var r := roll_of(ev)
	if r.is_empty():
		return
	r["who"] = _name_of(str(r["actor"]))
	roll = r
	_t = 0.0
	_tumble = 0.0 if instant or reduce_motion else TUMBLE_SECONDS
	_next_face = 0.0
	_face = _rng.randi_range(1, 20)
	queue_redraw()


## Forgets the last roll (a new game, or back to the title): nothing shows until the next.
func clear() -> void:
	roll = {}
	_t = 0.0
	_tumble = 0.0
	queue_redraw()


## Lands the die now (a key press, or a backlog to catch up).
func skip() -> void:
	if not roll.is_empty() and not landed():
		_tumble = _t
		queue_redraw()


func landed() -> bool:
	return _t >= _tumble


## The number on top right now: a random face while it tumbles, the roll once it lands.
func face() -> int:
	return int(roll.get("value", 0)) if landed() else _face


## Still on screen (tumbling, held or fading).
func showing() -> bool:
	return not roll.is_empty() and _t < _tumble + HOLD_SECONDS + FADE_SECONDS


func advance(delta: float) -> void:
	if roll.is_empty():
		return
	_t += delta
	if not landed():
		_next_face -= delta
		if _next_face <= 0.0:
			_next_face = FACE_SECONDS
			var sides := int(roll["sides"]) if int(roll["sides"]) > 0 else 12
			_face = _rng.randi_range(1, sides)
	if not showing():
		roll = {}
	queue_redraw()


func _process(delta: float) -> void:
	if not roll.is_empty():
		advance(delta)


func _input(event: InputEvent) -> void:
	if roll.is_empty() or landed():
		return
	if (event is InputEventKey or event is InputEventMouseButton or event is InputEventJoypadButton) \
			and event.is_pressed() and not event.is_echo():
		skip()   # not marked handled: the press still moves, talks or ends the turn


func _name_of(id: String) -> String:
	if GameState.players.has(id):
		return str(GameState.players[id]["name"])
	if GameState.monsters.has(id):
		return str(GameState.monsters[id]["name"])
	if presenter and presenter.ghosts.has(id):
		return str(presenter.ghosts[id]["name"])   # the rules have it dead already; its attack is still playing
	return ""


func _draw() -> void:
	if roll.is_empty():
		return
	var alpha := 1.0
	var after := _t - _tumble - HOLD_SECONDS
	if after > 0.0:
		alpha = clampf(1.0 - after / FADE_SECONDS, 0.0, 1.0)
	var center := Vector2(DIE_SIZE * 0.6, DIE_SIZE * 0.6)
	var flair := str(roll["flair"])
	var heal: bool = roll["kind"] == "heal"
	var fill := HEAL_DIE if heal else (BONE if roll["by_hero"] else GM_DIE)
	var edge := HEAL_EDGE if heal else (BONE_EDGE if roll["by_hero"] else GM_EDGE)
	var ink := Color("2a1f14") if roll["by_hero"] or heal else Color("f3e3c8")
	var font := ThemeDB.fallback_font
	# tumble: spins and shrinks in, then pops on landing
	var rot := 0.0
	var s := 1.0
	if not landed():
		var k := _t / maxf(_tumble, 0.001)
		rot = (1.0 - k) * (1.0 - k) * 7.0
		s = 0.75 + 0.25 * k
	elif not reduce_motion and _t - _tumble < POP_SECONDS and _tumble > 0.0:
		s = 1.0 + 0.22 * sin((_t - _tumble) / POP_SECONDS * PI)
	if landed() and flair == "crit":
		for i in 3:
			draw_circle(center, DIE_SIZE * (0.62 + i * 0.1), Color(CRIT_GLOW, 0.22 * alpha / (i + 1)))
	elif landed() and flair == "fumble":
		draw_circle(center, DIE_SIZE * 0.62, Color(FUMBLE_RED, 0.18 * alpha))
	draw_set_transform(center, rot, Vector2(s, s))
	var tex: Texture2D = _die_texture(heal)
	var r := DIE_SIZE * 0.46
	if tex:
		draw_texture_rect(tex, Rect2(-Vector2(r, r), Vector2(r, r) * 2), false, Color(1, 1, 1, alpha))
	else:
		_draw_die_shape(r, Color(fill, alpha), Color(edge, alpha), heal)
	var text := ("+%d" % face()) if heal else str(face())
	var fs := 26 if text.length() <= 2 else 22
	var col := ink
	if landed() and flair == "fumble":
		col = FUMBLE_RED.darkened(0.2) if roll["by_hero"] else FUMBLE_RED
	col.a = alpha
	draw_string(font, Vector2(-r, fs * 0.36), text, HORIZONTAL_ALIGNMENT_CENTER, r * 2, fs, col)
	if landed() and flair == "fumble":
		# a crack across the face
		draw_polyline(PackedVector2Array([Vector2(-r * 0.5, -r * 0.6), Vector2(-r * 0.1, -r * 0.15),
			Vector2(-r * 0.3, r * 0.1), Vector2(r * 0.2, r * 0.6)]), Color(edge.darkened(0.3), alpha), 2.0)
	draw_set_transform(Vector2.ZERO)
	# the die not kept on advantage or disadvantage, small and faded beside it
	if landed() and int(roll["other"]) > 0:
		var oc := center + Vector2(DIE_SIZE * 0.72, DIE_SIZE * 0.18)
		draw_set_transform(oc, 0.0, Vector2(0.45, 0.45))
		_draw_die_shape(r, Color(fill, alpha * 0.45), Color(edge, alpha * 0.45), false)
		draw_string(font, Vector2(-r, 26 * 0.36), str(roll["other"]), HORIZONTAL_ALIGNMENT_CENTER, r * 2, 26, Color(ink, alpha * 0.6))
		draw_set_transform(Vector2.ZERO)
	# what was rolled, and how it went
	var line := str(roll["label"])
	if str(roll.get("who", "")) != "":
		line = "%s · %s" % [roll["who"], line]
	var shadow := Color(0.04, 0.03, 0.04, alpha * 0.8)
	var y := DIE_SIZE * 1.2 + 14.0
	draw_string_outline(font, Vector2(0, y), line, HORIZONTAL_ALIGNMENT_LEFT, size.x, 13, 3, shadow)
	draw_string(font, Vector2(0, y), line, HORIZONTAL_ALIGNMENT_LEFT, size.x, 13, Color(0.92, 0.88, 0.8, alpha))
	if landed():
		var tag := _tag()
		if tag != "":
			var tc := CRIT_GLOW if flair == "crit" else (FUMBLE_RED if flair == "fumble" else Color(0.75, 0.72, 0.66))
			tc.a = alpha
			draw_string_outline(font, Vector2(0, y + 17), tag, HORIZONTAL_ALIGNMENT_LEFT, size.x, 14, 3, shadow)
			draw_string(font, Vector2(0, y + 17), tag, HORIZONTAL_ALIGNMENT_LEFT, size.x, 14, tc)


## The word under the die once it lands.
func _tag() -> String:
	match str(roll["flair"]):
		"crit":
			return "CRITICAL!" if roll["kind"] == "attack" else "natural 20!"
		"fumble":
			return "fumble" if roll["kind"] == "attack" else "natural 1"
	match str(roll["kind"]):
		"attack":
			return "hit" if roll["success"] else "miss"
		"save", "check":
			return "success" if roll["success"] else "fail"
	return ""


func _die_texture(heal: bool) -> Texture2D:
	var v := art.textures("ui/die_heal" if heal else "ui/die_d20")
	return null if v.is_empty() else v[0]


## A d20 seen face-on: a hexagon outline with the front triangle drawn in (a rounded
## square for a heal's total).
func _draw_die_shape(r: float, fill: Color, edge: Color, heal: bool) -> void:
	if heal:
		var box := Rect2(-Vector2(r, r) * 0.85, Vector2(r, r) * 1.7)
		draw_rect(box, fill)
		draw_rect(box, edge, false, 2.5)
		return
	var hexagon := PackedVector2Array()
	for i in 6:
		var a := -PI / 2 + i * TAU / 6
		hexagon.append(Vector2(cos(a), sin(a)) * r)
	draw_colored_polygon(hexagon, fill)
	var tri := PackedVector2Array([Vector2(0, -r * 0.62), Vector2(r * 0.6, r * 0.42), Vector2(-r * 0.6, r * 0.42)])
	draw_colored_polygon(tri, fill.lightened(0.12))
	var closed := hexagon.duplicate()
	closed.append(hexagon[0])
	draw_polyline(closed, edge, 2.5, true)
	var tri_closed := tri.duplicate()
	tri_closed.append(tri[0])
	draw_polyline(tri_closed, Color(edge, edge.a * 0.6), 1.5, true)
	# the facets around the front triangle: [hexagon corner, triangle corner]
	for pair in [[0, 0], [1, 0], [1, 1], [2, 1], [3, 1], [3, 2], [4, 2], [5, 2], [5, 0]]:
		draw_line(hexagon[pair[0]], tri[pair[1]], Color(edge, edge.a * 0.5), 1.0, true)
