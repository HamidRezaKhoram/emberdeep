class_name Presenter
extends RefCounted
## Plays GameState's events back over time, so the game reads like a tabletop turn
## instead of a teleport. The rules have already resolved; this only decides what the
## screen shows and when. Pure logic (no nodes): MapView draws from it, AudioDirector
## plays sounds from `played`, tests drive it with fake time. See docs/EVENTS.md.
##
## Responsiveness rules:
## - Events play strictly in order, so a monster's step never shows before the hit that
##   caused it. A player's input during playback is applied to the rules at once and its
##   animation simply queues: nothing is dropped or blocked (the input buffer).
## - When more than CATCH_UP_AFTER events are waiting, playback speeds up, so the screen
##   never falls far behind the game.
## - Idle (nothing queued), every token snaps to the true state, so the view can't drift.

## An event finished playing (sound, rumble and UI hang off this, in sync with the picture).
signal played(ev: Dictionary)
## An event starts playing (the dice roller starts tumbling here, so it lands as the
## result shows).
signal began(ev: Dictionary)

## Seconds each event type holds the queue. Types not listed play instantly.
const DURATIONS := {
	"spell_cast": 0.14,   # spells (0.8.0 T2): the name over the caster, then what it does
	"spell_hit": 0.22,
	"teleported": 0.12,
	"long_rest": 0.5,
	"moved": 0.09,
	"attack": 0.18,
	"monster_die": 0.22,
	"hero_down": 0.2,
	"hero_die": 0.3,
	"woke": 0.14,
	"lost_track": 0.1,
	"death_save": 0.25,
	"healed": 0.2,
	"door_open": 0.15,
	"turn_start": 0.08,
	"ranged_attack": 0.3,
	"save": 0.3,
	"opportunity_attack": 0.12,
	"second_wind": 0.1,
	"disengage": 0.12,
	"level_up": 0.6,
	"action_surge": 0.15,
	"dash": 0.1,
	"steady_aim": 0.12,
	"divine_spark": 0.15,
	"uncanny_dodge": 0.12,
	"door_locked": 0.12,
	"lock_picked": 0.12,
	"door_forced": 0.18,
	"trap_triggered": 0.25,
	"trap_found": 0.15,
	"trap_disarmed": 0.12,
	"secret_found": 0.2,
	"search": 0.15,
	"descend": 0.4,
	"condition_on": 0.15,
	"condition_off": 0.08,
	"condition_save": 0.25,
	"condition_immune": 0.1,
	"trait": 0.12,          # 0.8.0 T3: creature traits, Weapon Mastery, the new actions
	"species_trait": 0.12,  # 0.9.0: Giant Ancestry, Adrenaline Rush, Relentless Endurance
	"mastery": 0.1,
	"help": 0.12,
	"shove": 0.1,
	"turn_undead": 0.3,
	"preserve_life": 0.2,
	"escape": 0.12,
	"rider_save": 0.25,
	"surprised": 0.1,
	"lair_woke": 0.35,      # 0.10.0 T1: the dread creature sees the party, falls; a haven opens
	"lair_felled": 0.35,
	"haven": 0.15,
}
const CATCH_UP_AFTER := 6
## Damage numbers (0.9.0 T1): 20 px bold with a dark outline (UiTheme's "damage" style, drawn
## by MapView); a critical hit's bigger, with "CRIT" before it.
const DAMAGE_PX := 20
const CRIT_PX := 26
## A critical hit's weight: the picture holds still for 60 ms (a hit stop) and the camera
## gives a small shake. Both off with reduce motion. View only: the rules resolved long ago,
## and nothing recorded or replayed reads the presenter's clock.
const HIT_STOP_SECONDS := 0.06
const CRIT_SHAKE := 0.18
const FLOATER_SECONDS := 0.9
const TITLE_SECONDS := 1.8    # a room's name over its door
const RING_SECONDS := 0.45
## Feedback colors (warm lamplight palette, docs/DESIGN_NOTES.md).
const HIT_COLOR := Palette.HIT
const CRIT_COLOR := Color("ffd166")
const MISS_COLOR := Palette.MISS
const HEAL_COLOR := Palette.HEAL
const DOOR_COLOR := Color("f0c27a")
const TURN_COLOR := Color("ffe9a8")
const ARROW_COLOR := Color("e8dcc0")
const FIRE_COLOR := Color("ff8a3d")
const RADIANT_COLOR := Color("fff0a0")
const OPPORTUNITY_COLOR := Color("ff9f5a")
const LEVEL_COLOR := Color("ffd98a")   # a level-up: warm gold, brighter than a crit
const TRAP_COLOR := Color("e8554a")
const SECRET_COLOR := Color("ffd98a")
## Damage numbers by damage type (0.8.0 T1): the physical types keep the plain number's
## colour; the rest take a colour of their own. The words "resisted", "vulnerable" and
## "immune" float beside them, so colour is never the only cue.
const DAMAGE_COLORS := {"fire": Color("ff8a3d"), "cold": Color("8fd3ff"), "lightning": Color("fff27a"), "thunder": Color("9ad8c8"),
	"acid": Color("b6e35a"), "poison": Color("7ac74f"), "necrotic": Color("b48ae0"), "radiant": Color("fff0a0"),
	"psychic": Color("f0a0d8"), "force": Color("d8a8ff")}
const ADJUST_WORDS := {"resisted": "resisted", "vulnerable": "vulnerable!", "immune": "immune", "resisted, vulnerable": "resisted, vulnerable"}


## The colour of a damage number: its type's (DAMAGE_COLORS), else the plain hit colour.
static func damage_color(ev: Dictionary) -> Color:
	return DAMAGE_COLORS.get(str(ev.get("damage_type", "")), Color("ffd0c8"))

var queue: Array = []
## actor id -> Vector2 in tile units (fractional while moving)
var visual: Dictionary = {}
## actor id -> seconds of hit flash left
var flashes: Dictionary = {}
## [{pos: Vector2 (tiles), text, color: Color, t: seconds left, dur, size?: font px}]
var floaters: Array = []
## dead monster id -> {pos: Vector2i, name, key, alpha}: drawn until its death has played
var ghosts: Dictionary = {}
## actor id -> Vector2 extra offset in tiles (attack lunge)
var offsets: Dictionary = {}
## [{pos: Vector2 (tiles), color, t: seconds left, dur, from, to: radius in tiles, width}]
## expanding rings: impacts, crits, heals, doors, turn starts
var rings: Array = []
## actor id -> Color of its current flash (absent: the default hit flash)
var flash_colors: Dictionary = {}
## [{from: Vector2, to: Vector2 (tiles), k: 0..1 along the way, color, kind: "arrow" | "bolt" | "flame"}]
## shots and spells in flight (ranged_attack, save): drawn by MapView
var projectiles: Array = []
## camera shake left, seconds
var shake := 0.0
## hit stop left, seconds: playback and effects hold still until it runs out
var hit_stop := 0.0
## No screen shake or token nudges and no expanding rings (settings: ui.reduce_motion).
var reduce_motion := false
## 1 = normal; debug slow motion sets 0.25 to inspect animations
var time_scale := 1.0
## How fast creatures' turns play back (Settings > Controls > enemy turn speed, DESIGN_NOTES
## B12: less waiting): "normal", "fast" (ENEMY_FAST times quicker) or "instant" (no waiting:
## each of their events plays at once, sounds and dice still follow). Heroes' events always
## play at normal speed. View only: the rules resolved long ago.
var enemy_speed := "normal"
const ENEMY_SPEEDS := ["normal", "fast", "instant"]
const ENEMY_FAST := 3.0
## The creature whose events are playing (a creature's turn being shown), "" when the
## events playing are no creature's. The turn bar and the camera follow it.
var shown_actor := ""
var _hurry := false   # hurry(): the creatures' events queued now play at once

var _current: Dictionary = {}
var _stale := true   # the true state may have changed since the last reconcile
var _t := 0.0
var _dur := 0.0
var _from := Vector2.ZERO


## The Presenter made last (the map's; tests make their own), for PerfCounters' read.
static var _latest: WeakRef = null


func _init() -> void:
	_latest = weakref(self)


## Events waiting to play (not counting the one playing now).
func queue_size() -> int:
	return queue.size()


## The latest Presenter's queue_size(), 0 when there is none (PerfCounters' presenter_queue).
static func live_queue_size() -> int:
	var p: Presenter = _latest.get_ref() if _latest != null else null
	return p.queue.size() if p != null else 0


func push(ev: Dictionary) -> void:
	if ev.get("type") == "reset":
		clear()
		return
	if ev.get("type") == "descend":
		clear()   # a new level: nothing of the one above stays on screen; the event still plays
	if ev.get("type") == "monster_die":
		# the rules removed the monster already; keep drawing it until its death plays
		ghosts[ev["actor"]] = {"pos": ev["pos"], "name": ev.get("name", ""), "key": ev.get("key", ""), "alpha": 1.0}
	queue.append(ev)
	_stale = true


## The rules state changed (also without events, e.g. a snapshot): re-sync when idle.
func mark_stale() -> void:
	_stale = true


## Who an event is the doing of: the mover, the attacker, the one whose turn starts, the
## caster of a save spell; "" for events nobody does (a door the GM opens, a reset).
static func actor_of(ev: Dictionary) -> String:
	match str(ev.get("type", "")):
		"attack", "ranged_attack", "opportunity_attack", "spell_hit":
			return str(ev.get("attacker", ""))
		"spell_cast", "teleported":
			return str(ev.get("actor", ""))
		"save", "rider_save":
			return str(ev.get("by", ""))
		"moved", "turn_start", "woke", "lost_track", "dash", "disengage", "trait", "species_trait", "mastery", "help", "shove", "turn_undead", "preserve_life", "escape":
			return str(ev.get("actor", ""))
	return ""


## A creature's doing (monster ids start with "m"): fast or instant playback applies.
static func is_creature_event(ev: Dictionary) -> bool:
	return actor_of(ev).begins_with("m")


## Skip the creatures' animation that is playing (any key or click while one plays: the
## key still does its job). Everything queued of theirs lands at once; heroes' events after
## it play as usual.
func hurry() -> void:
	if busy() and (is_creature_event(_current) or (not queue.is_empty() and is_creature_event(queue[0]))):
		_hurry = true
		if is_creature_event(_current):
			_dur = _t   # the one playing ends now


## A creature's turn is playing on screen now.
func creatures_playing() -> bool:
	return busy() and shown_actor.begins_with("m")


## The seconds an event holds the queue at the current enemy speed.
func duration_of(ev: Dictionary) -> float:
	var d := float(DURATIONS.get(ev.get("type"), 0.0))
	if is_creature_event(ev):
		if _hurry or enemy_speed == "instant":
			return 0.0
		if enemy_speed == "fast":
			return d / ENEMY_FAST
	return d


func clear() -> void:
	shown_actor = ""
	_hurry = false
	queue.clear()
	visual.clear()
	flashes.clear()
	floaters.clear()
	ghosts.clear()
	offsets.clear()
	rings.clear()
	flash_colors.clear()
	projectiles.clear()
	_current = {}
	shake = 0.0
	hit_stop = 0.0


func busy() -> bool:
	return not queue.is_empty() or not _current.is_empty()


## Something is still moving on screen (redraw every frame while true).
func animating() -> bool:
	return busy() or not floaters.is_empty() or not flashes.is_empty() or not rings.is_empty() or shake > 0.0 or hit_stop > 0.0 or not projectiles.is_empty()


## How much faster than normal playback runs right now (1 = normal; more while a backlog
## catches up). Widgets that animate beside the queue (dice) shorten by this.
func speed() -> float:
	return 1.0 + maxf(0.0, float(queue.size() - CATCH_UP_AFTER)) * 0.5


## A backlog is being caught up: side animations should land at once.
func catching_up() -> bool:
	return queue.size() > CATCH_UP_AFTER


## Advances playback. `truth` returns {actor id: Vector2i}, where every token really
## is now; it is only called when idle and something changed, not every frame.
func advance(delta: float, truth: Callable) -> void:
	delta *= time_scale
	if hit_stop > 0.0:   # a critical hit's freeze frame: this much of the frame's time stands still
		var held := minf(hit_stop, delta)
		hit_stop -= held
		delta -= held
		if delta <= 0.0:
			return
	_tick_effects(delta)
	var budget := delta * speed()
	while true:
		if _current.is_empty():
			if queue.is_empty():
				shown_actor = ""
				_hurry = false
				_reconcile(truth)
				return
			_begin(queue.pop_front())
			began.emit(_current)
		var step := minf(budget, _dur - _t)
		_t += step
		budget -= step
		_animate(_current, 1.0 if _dur <= 0.0 else _t / _dur)
		if _t < _dur:
			return
		var done := _current
		_finish(done)
		_current = {}
		played.emit(done)
		if budget <= 0.0 and not queue.is_empty() and duration_of(queue[0]) > 0.0:
			return


## Where to draw an actor this frame, in tiles, or null when it shouldn't be drawn yet
## (it exists in the rules but its arrival hasn't played).
func position_of(id: String, truth_pos: Vector2i):
	if visual.has(id):
		return visual[id] + offsets.get(id, Vector2.ZERO)
	if not busy():
		return Vector2(truth_pos)
	return null


func _begin(ev: Dictionary) -> void:
	_current = ev
	_t = 0.0
	var who := actor_of(ev)
	if who != "":
		shown_actor = who
	if _hurry and not is_creature_event(ev) and who != "":
		_hurry = false   # the creatures' part is over: a hero's events play as usual
	_dur = duration_of(ev)
	match ev.get("type"):
		"moved":
			_from = visual.get(ev["actor"], Vector2(ev["from"]))
		"spawned":
			visual[ev["actor"]] = Vector2(ev["pos"])
		"attack":
			if not visual.has(ev["attacker"]) or not visual.has(ev["target"]):
				_dur = 0.0   # one side isn't on screen yet: nothing to show
		"teleported":
			visual[ev["actor"]] = Vector2(ev["to"])   # gone and back at once: no slide
		"ranged_attack", "save", "spell_hit":
			# the shot flies between the tiles the event names, even if a token isn't drawn
			var to := Vector2(ev.get("to", Vector2i.ZERO))
			var from := Vector2(ev.get("from", Vector2i.ZERO)) if ev["type"] != "save" else to + Vector2(0, -2.5)
			projectiles = [{"from": from, "to": to, "k": 0.0, "color": projectile_color(ev), "kind": projectile_kind(ev)}]


## What flies: "flame" falls on its target (a save spell), "bolt" for a spell attack,
## "arrow" for a weapon. Pure, so the mapping is tested.
static func projectile_kind(ev: Dictionary) -> String:
	if ev.get("type") == "save":
		return "flame"
	if ev.get("type") == "spell_hit":
		return "bolt"
	return "bolt" if ev.get("spell", false) else "arrow"


static func projectile_color(ev: Dictionary) -> Color:
	match projectile_kind(ev):
		"flame":
			return RADIANT_COLOR
		"bolt":
			return FIRE_COLOR
	return ARROW_COLOR


func _animate(ev: Dictionary, k: float) -> void:
	match ev.get("type"):
		"moved":
			var e := 1.0 - (1.0 - k) * (1.0 - k)   # ease out
			visual[ev["actor"]] = _from.lerp(Vector2(ev["to"]), e)
		"attack":
			if visual.has(ev["attacker"]) and visual.has(ev["target"]):
				var dir: Vector2 = (visual[ev["target"]] - visual[ev["attacker"]]).normalized()
				offsets[ev["attacker"]] = dir * 0.3 * sin(k * PI)   # lunge and return
				if not reduce_motion and k > 0.45:
					# the target reacts as the blow lands: knocked back on a hit, sidesteps a miss
					var r := sin((k - 0.45) / 0.55 * PI)
					offsets[ev["target"]] = (dir * 0.14 if ev["hit"] else Vector2(-dir.y, dir.x) * 0.2) * r
		"monster_die":
			if ghosts.has(ev["actor"]):
				ghosts[ev["actor"]]["alpha"] = 1.0 - k
		"ranged_attack", "save", "spell_hit":
			if not projectiles.is_empty():
				projectiles[0]["k"] = k
		"opportunity_attack":
			if visual.has(ev["attacker"]) and visual.has(ev["target"]):
				# a quick jab toward the one pulling away
				var dir: Vector2 = (visual[ev["target"]] - visual[ev["attacker"]]).normalized()
				offsets[ev["attacker"]] = dir * 0.2 * sin(k * PI)


func _finish(ev: Dictionary) -> void:
	match ev.get("type"):
		"moved":
			visual[ev["actor"]] = Vector2(ev["to"])
		"item_picked_up":   # 0.11.0: a find gets its "new!" mark over the hero (a magic one in its rarity's colour)
			if visual.has(ev.get("actor", "")):
				var it := GameData.item(str(ev.get("key", "")))
				var rarity := str(it.get("rarity", "mundane"))
				var shown := str(it.get("name", ev.get("item", ""))).left(28)
				_float({"pos": visual[ev["actor"]], "text": "new! %s" % shown, "t": FLOATER_SECONDS,
					"color": InventoryPanel.RARITY_COLORS.get(rarity, HEAL_COLOR) if rarity != "mundane" else HEAL_COLOR})
		"ranged_attack":
			projectiles.clear()
			_impact(ev)
		"spell_hit":
			projectiles.clear()
			_impact({"target": ev["target"], "hit": true, "crit": false, "damage": ev["damage"]})
		"spell_cast":
			if visual.has(ev["actor"]):
				_ring(visual[ev["actor"]], RADIANT_COLOR if ev.get("reaction", false) else LEVEL_COLOR, 0.4, 1.1, 2.0)
				_float({"pos": visual[ev["actor"]], "text": str(ev.get("name", "")), "color": RADIANT_COLOR, "t": FLOATER_SECONDS})
		"concentration":
			if not ev.get("on", true) and str(ev.get("why", "")) != "" and visual.has(ev["actor"]):
				_float({"pos": visual[ev["actor"]], "text": "focus lost", "color": MISS_COLOR, "t": FLOATER_SECONDS})
		"long_rest":
			for id in visual:
				if GameState.players.has(id):
					_float({"pos": visual[id], "text": "ambush!" if ev.get("interrupted", false) else "rested", "color": HIT_COLOR if ev.get("interrupted", false) else HEAL_COLOR, "t": FLOATER_SECONDS})
		"save":
			projectiles.clear()
			if visual.has(ev["actor"]):
				var at: Vector2 = visual[ev["actor"]]
				if ev["success"]:
					_float({"pos": at, "text": "saved", "color": MISS_COLOR, "t": FLOATER_SECONDS})
				else:
					flashes[ev["actor"]] = 0.3
					flash_colors[ev["actor"]] = RADIANT_COLOR
					_ring(at, RADIANT_COLOR, 0.2, 1.0, 2.5)
					_float({"pos": at, "text": "%d" % int(ev["damage"]), "color": damage_color(ev), "t": FLOATER_SECONDS, "size": DAMAGE_PX})
			if visual.has(ev["actor"]) and ADJUST_WORDS.has(str(ev.get("adjust", ""))):
				_float({"pos": visual[ev["actor"]], "text": ADJUST_WORDS[str(ev["adjust"])], "color": MISS_COLOR, "t": FLOATER_SECONDS})
		"opportunity_attack":
			offsets.erase(ev["attacker"])
			if visual.has(ev["attacker"]):
				_ring(visual[ev["attacker"]], OPPORTUNITY_COLOR, 0.3, 0.9, 2.0)
				_float({"pos": visual[ev["attacker"]], "text": "opportunity!", "color": OPPORTUNITY_COLOR, "t": FLOATER_SECONDS})
		"disengage":
			if visual.has(ev["actor"]):
				_ring(visual[ev["actor"]], MISS_COLOR, 0.9, 0.4, 2.0)
				_float({"pos": visual[ev["actor"]], "text": "disengage", "color": MISS_COLOR, "t": FLOATER_SECONDS})
		"second_wind":
			if visual.has(ev["actor"]):
				_float({"pos": visual[ev["actor"]], "text": "Second Wind", "color": HEAL_COLOR, "t": FLOATER_SECONDS})
		"level_up":
			# the flourish: a slow golden swell, a bright flash, "Level N!" held like a room's name
			if visual.has(ev["actor"]):
				var at: Vector2 = visual[ev["actor"]]
				flashes[ev["actor"]] = 0.5
				flash_colors[ev["actor"]] = LEVEL_COLOR
				_ring(at, LEVEL_COLOR, 0.3, 2.2, 3.0)
				_ring(at, CRIT_COLOR, 0.2, 1.4, 2.0)
				_float({"pos": at, "text": "Level %d!" % int(ev["level"]), "color": LEVEL_COLOR, "t": TITLE_SECONDS, "size": 20})
		"action_surge":
			if visual.has(ev["actor"]):
				_ring(visual[ev["actor"]], OPPORTUNITY_COLOR, 0.4, 1.3, 2.5)
				_float({"pos": visual[ev["actor"]], "text": "Action Surge", "color": OPPORTUNITY_COLOR, "t": FLOATER_SECONDS})
		"dash":
			if visual.has(ev["actor"]):
				_float({"pos": visual[ev["actor"]], "text": "dash", "color": TURN_COLOR, "t": FLOATER_SECONDS})
		"steady_aim":
			if visual.has(ev["actor"]):
				_ring(visual[ev["actor"]], ARROW_COLOR, 1.0, 0.4, 1.5)
				_float({"pos": visual[ev["actor"]], "text": "steady aim", "color": ARROW_COLOR, "t": FLOATER_SECONDS})
		"divine_spark":
			if visual.has(ev["actor"]):
				_ring(visual[ev["actor"]], RADIANT_COLOR, 0.3, 1.0, 2.0)
				_float({"pos": visual[ev["actor"]], "text": "Divine Spark", "color": RADIANT_COLOR, "t": FLOATER_SECONDS})
		"uncanny_dodge":
			if visual.has(ev["actor"]):
				_float({"pos": visual[ev["actor"]], "text": "dodge", "color": MISS_COLOR, "t": FLOATER_SECONDS})
		"trait":
			# a creature's trick: its name floats the first time the party sees it this delve
			if ev.get("first", false) and visual.has(ev["actor"]):
				_ring(visual[ev["actor"]], OPPORTUNITY_COLOR, 0.3, 1.0, 2.0)
				_float({"pos": visual[ev["actor"]], "text": str(ev["name"]), "color": OPPORTUNITY_COLOR, "t": TITLE_SECONDS, "size": 15})
		"species_trait":
			# a hero's species trait at work (Stone's Endurance, Relentless Endurance ...): its name over the hero
			if visual.has(ev["actor"]):
				_float({"pos": visual[ev["actor"]], "text": str(ev["name"]), "color": RADIANT_COLOR, "t": FLOATER_SECONDS})
		"mastery":
			var where := str(ev.get("target", ev["actor"]))
			if visual.has(where):
				var label: String = GameData.tricks.masteries.get(str(ev["mastery"]), {}).get("name", str(ev["mastery"]))
				_float({"pos": visual[where], "text": label.to_lower(), "color": ARROW_COLOR, "t": FLOATER_SECONDS})
		"help":
			if visual.has(ev["target"]):
				_ring(visual[ev["target"]], HEAL_COLOR, 0.9, 0.4, 1.5)
				_float({"pos": visual[ev["target"]], "text": "help", "color": HEAL_COLOR, "t": FLOATER_SECONDS})
		"shove":
			if visual.has(ev["target"]) and ev.get("success", false):
				_float({"pos": visual[ev["target"]], "text": "prone" if ev["how"] == "prone" else "shoved", "color": OPPORTUNITY_COLOR, "t": FLOATER_SECONDS})
		"turn_undead":
			if visual.has(ev["actor"]):
				_ring(visual[ev["actor"]], RADIANT_COLOR, 0.3, 3.0, 3.0)
				_float({"pos": visual[ev["actor"]], "text": "Turn Undead", "color": RADIANT_COLOR, "t": FLOATER_SECONDS})
		"preserve_life":
			if visual.has(ev["actor"]):
				_ring(visual[ev["actor"]], HEAL_COLOR, 0.3, 3.0, 3.0)
				_float({"pos": visual[ev["actor"]], "text": "Preserve Life", "color": HEAL_COLOR, "t": FLOATER_SECONDS})
		"escape":
			if visual.has(ev["actor"]):
				_float({"pos": visual[ev["actor"]], "text": "free!" if ev["success"] else "held", "color": TURN_COLOR if ev["success"] else MISS_COLOR, "t": FLOATER_SECONDS})
		"surprised":
			if visual.has(ev["actor"]):
				_float({"pos": visual[ev["actor"]], "text": "surprised!", "color": Color("ffe066"), "t": FLOATER_SECONDS})
		"lair_woke":   # 0.10.0 T1: the dread creature's name, held like a room's
			if visual.has(ev["actor"]):
				_ring(visual[ev["actor"]], TRAP_COLOR, 0.2, 2.6, 2.5)
				_float({"pos": visual[ev["actor"]], "text": str(ev.get("name", "")), "color": TRAP_COLOR, "t": TITLE_SECONDS, "size": 18})
		"lair_felled":
			_ring(Vector2(ev["pos"]), RADIANT_COLOR, 0.2, 3.2, 3.0)
			_float({"pos": Vector2(ev["pos"]), "text": "%s falls!" % ev.get("name", ""), "color": RADIANT_COLOR, "t": TITLE_SECONDS, "size": 18})
		"haven":
			if visual.has(ev["actor"]):
				_ring(visual[ev["actor"]], HEAL_COLOR, 0.9, 0.5, 2.0)
				_float({"pos": visual[ev["actor"]], "text": "a haven", "color": HEAL_COLOR, "t": FLOATER_SECONDS})
		"attack":
			offsets.erase(ev["attacker"])
			offsets.erase(ev["target"])
			_impact(ev)
		"monster_die":
			ghosts.erase(ev["actor"])
			visual.erase(ev["actor"])
		"woke":
			if visual.has(ev["actor"]):
				_float({"pos": visual[ev["actor"]], "text": "!", "color": Color("ffe066"), "t": FLOATER_SECONDS})
		"lost_track":
			if visual.has(ev["actor"]):
				_float({"pos": visual[ev["actor"]], "text": "?", "color": Color("9aa0b0"), "t": FLOATER_SECONDS})
		"hero_down", "hero_die":
			flashes[ev["actor"]] = 0.35
		"healed":
			if visual.has(ev["actor"]):
				flashes[ev["actor"]] = 0.35
				flash_colors[ev["actor"]] = HEAL_COLOR
				_ring(visual[ev["actor"]], HEAL_COLOR, 0.5, 0.9, 2.0)
				_float({"pos": visual[ev["actor"]], "text": "+%d" % int(ev["amount"]), "color": HEAL_COLOR, "t": FLOATER_SECONDS})
		"door_open":
			var door := Vector2(ev["pos"])
			_ring(door, DOOR_COLOR, 0.2, 1.8, 2.0)
			# 0.12.0: the room's own name (the biome's: "Bramble Den"), its kind capitalised where it has none
			var room_name := str(ev.get("name", ""))
			if room_name == "" or room_name == str(ev.get("kind", "")):
				room_name = str(ev.get("kind", "")).capitalize()
			if room_name != "":
				_float({"pos": door, "text": room_name, "color": DOOR_COLOR, "t": TITLE_SECONDS, "size": 17})
		"door_blocked":
			_ring(Vector2(ev["pos"]), MISS_COLOR, 0.2, 1.0, 2.0)
			_float({"pos": Vector2(ev["pos"]), "text": "blocked", "color": MISS_COLOR, "t": FLOATER_SECONDS})
		"turn_start":
			if visual.has(ev["actor"]):
				_ring(visual[ev["actor"]], TURN_COLOR, 0.9, 0.5, 2.0)
		"death_save":
			if visual.has(ev["actor"]):
				_float({"pos": visual[ev["actor"]], "text": ("save %d" if ev["success"] else "failed %d") % int(ev["natural"]), "color": Palette.GOOD if ev["success"] else Palette.BAD, "t": FLOATER_SECONDS})
		"door_locked":
			_ring(Vector2(ev["pos"]), MISS_COLOR, 0.3, 0.9, 2.0)
			_float({"pos": Vector2(ev["pos"]), "text": "locked", "color": MISS_COLOR, "t": FLOATER_SECONDS})
		"lock_picked":
			_ring(Vector2(ev["pos"]), DOOR_COLOR, 0.2, 0.8, 2.0)
			_float({"pos": Vector2(ev["pos"]), "text": "click", "color": DOOR_COLOR, "t": FLOATER_SECONDS})
		"door_forced":
			_ring(Vector2(ev["pos"]), OPPORTUNITY_COLOR, 0.3, 1.6, 3.0)
			_float({"pos": Vector2(ev["pos"]), "text": "crash!", "color": OPPORTUNITY_COLOR, "t": FLOATER_SECONDS, "size": 17})
			if not reduce_motion:
				shake = 0.12
		"noise":
			_ring(Vector2(ev["pos"]), Color(OPPORTUNITY_COLOR, 0.5), 0.5, 4.0, 1.5)
		"trap_triggered":
			var at := Vector2(ev["pos"])
			if visual.has(ev["actor"]):
				at = visual[ev["actor"]]
				flashes[ev["actor"]] = 0.35
				flash_colors.erase(ev["actor"])
			_ring(Vector2(ev["pos"]), TRAP_COLOR, 0.3, 1.4, 3.0)
			_float({"pos": Vector2(ev["pos"]), "text": str(ev.get("name", "trap")) + "!", "color": TRAP_COLOR, "t": TITLE_SECONDS, "size": 17})
			if int(ev.get("damage", 0)) > 0:
				_float({"pos": at, "text": "%d" % int(ev["damage"]), "color": Color("ffd0c8"), "t": FLOATER_SECONDS, "size": DAMAGE_PX})
			if not reduce_motion:
				shake = 0.1
		"trap_found":
			_ring(Vector2(ev["pos"]), TRAP_COLOR, 0.2, 1.0, 2.0)
			_float({"pos": Vector2(ev["pos"]), "text": "trap: " + str(ev.get("name", "")), "color": TRAP_COLOR, "t": TITLE_SECONDS})
		"trap_disarmed":
			_ring(Vector2(ev["pos"]), HEAL_COLOR, 0.8, 0.3, 2.0)
			_float({"pos": Vector2(ev["pos"]), "text": "disarmed", "color": HEAL_COLOR, "t": FLOATER_SECONDS})
		"secret_found":
			_ring(Vector2(ev["pos"]), SECRET_COLOR, 0.2, 1.8, 2.5)
			_float({"pos": Vector2(ev["pos"]), "text": "hidden door!", "color": SECRET_COLOR, "t": TITLE_SECONDS, "size": 17})
		"search":
			if visual.has(ev["actor"]):
				_ring(visual[ev["actor"]], SECRET_COLOR, 0.4, 2.6, 1.5)
				if int(ev.get("found", 0)) == 0:
					_float({"pos": visual[ev["actor"]], "text": "nothing", "color": MISS_COLOR, "t": FLOATER_SECONDS})
		"descend":
			var at := Vector2(ev.get("pos", Vector2i.ZERO))
			_ring(at, DOOR_COLOR, 0.2, 2.5, 3.0)
			# 0.12.0: the chapter heading ("Level 2 · The Overgrown Halls"), two squares above the
			# landing's middle where the party arrives, so it never covers their tokens
			var heading := "Level %d" % int(ev.get("level", 1))
			if GameState.dungeon != null:
				var biome := GameState.dungeon.biome()
				if biome != "":
					heading = BiomeWords.chapter_title(int(ev.get("level", 1)), BiomeWords.biome_name(GameState.world(), biome))
			_float({"pos": at - Vector2(0, 2), "text": heading, "color": DOOR_COLOR, "t": TITLE_SECONDS, "size": 20})
		"condition_on":   # the condition's name in its colour, a ring (0.8.0 T1)
			var spec: GameData.ConditionSpec = GameData.conditions.get(str(ev.get("condition", "")))
			if spec != null and visual.has(ev["actor"]) and str(ev.get("source", "")) != Conditions.DYING["id"]:
				_ring(visual[ev["actor"]], spec.color, 0.9, 0.4, 2.0)
				_float({"pos": visual[ev["actor"]], "text": spec.name, "color": spec.color, "t": FLOATER_SECONDS})
		"condition_off":
			var spec: GameData.ConditionSpec = GameData.conditions.get(str(ev.get("condition", "")))
			if spec != null and visual.has(ev["actor"]) and str(ev.get("source", "")) != Conditions.DYING["id"]:
				_float({"pos": visual[ev["actor"]], "text": "gets up" if ev.get("stood", false) else "%s ends" % spec.name, "color": MISS_COLOR, "t": FLOATER_SECONDS})
		"condition_save":
			var spec: GameData.ConditionSpec = GameData.conditions.get(str(ev.get("condition", "")))
			if spec != null and visual.has(ev["actor"]):
				_float({"pos": visual[ev["actor"]], "text": ("shakes off %s" if ev["success"] else "still %s") % spec.name,
					"color": Palette.GOOD if ev["success"] else spec.color, "t": FLOATER_SECONDS})
		"condition_immune":
			if visual.has(ev["actor"]):
				_float({"pos": visual[ev["actor"]], "text": "immune", "color": MISS_COLOR, "t": FLOATER_SECONDS})
		"descend_wait":
			if visual.has(ev["actor"]):
				_float({"pos": visual[ev["actor"]], "text": "gather first", "color": MISS_COLOR, "t": FLOATER_SECONDS})


## A blow or a shot lands (or misses) on its target: flash, number, ring, crit shake.
func _impact(ev: Dictionary) -> void:
	if not visual.has(ev["target"]):
		return
	var at: Vector2 = visual[ev["target"]]
	if ev["hit"]:
		flashes[ev["target"]] = 0.25
		flash_colors.erase(ev["target"])
		var text := ("CRIT %d" if ev["crit"] else "%d") % int(ev["damage"])
		_float({"pos": at, "text": text, "color": HIT_COLOR if ev["crit"] else damage_color(ev), "t": FLOATER_SECONDS, "size": CRIT_PX if ev["crit"] else DAMAGE_PX})
		if ADJUST_WORDS.has(str(ev.get("adjust", ""))):   # a resisted, doubled or ignored blow says so
			_float({"pos": at, "text": ADJUST_WORDS[str(ev["adjust"])], "color": MISS_COLOR if str(ev["adjust"]) != "vulnerable" else CRIT_COLOR, "t": FLOATER_SECONDS})
		if ev["crit"]:
			_ring(at, CRIT_COLOR, 0.3, 1.4, 3.0)
			if not reduce_motion:
				shake = CRIT_SHAKE
				hit_stop = HIT_STOP_SECONDS
		else:
			_ring(at, HIT_COLOR, 0.2, 0.75, 2.0)
	else:
		_float({"pos": at, "text": "miss", "color": MISS_COLOR, "t": FLOATER_SECONDS})


## Adds a ring around a tile, growing from `from` to `to` tiles across (or, with reduce
## motion, fading in place at its final size).
func _ring(at: Vector2, color: Color, from: float, to: float, width: float) -> void:
	var r0 := to if reduce_motion else from
	rings.append({"pos": at, "color": color, "t": RING_SECONDS, "dur": RING_SECONDS, "from": r0, "to": to, "width": width})


const FLOAT_RISE := 18.0   # pixels a floating label rises per second
const FLOAT_GAP := 14.0    # pixels between stacked labels (a big label takes two)
const TILE_PX := 32.0      # BoardView.TILE: a label from the tile below starts this much lower


## Adds a floating label; it starts above any label still rising from the same tile or
## the one below it in the same column, so labels never cover each other as they rise.
## `base` is its starting height in pixels; it rises FLOAT_RISE a second from there.
func _float(f: Dictionary) -> void:
	f["dur"] = f["t"]
	var base := 0.0
	var at := Vector2(f["pos"])
	for other in floaters:
		var p := Vector2(other["pos"])
		if absf(p.x - at.x) < 0.5 and p.y - at.y > -0.5 and p.y - at.y < 1.5:
			var gap := FLOAT_GAP * (2.0 if int(other.get("size", 15)) > 15 else 1.0)
			base = maxf(base, floater_rise(other) - (p.y - at.y) * TILE_PX + gap)
	f["base"] = base
	floaters.append(f)


## How high (pixels) a floating label is drawn above its tile now.
static func floater_rise(f: Dictionary) -> float:
	return (float(f["dur"]) - float(f["t"])) * FLOAT_RISE + float(f.get("base", 0.0))


func _tick_effects(delta: float) -> void:
	for id in flashes.keys():
		flashes[id] -= delta
		if flashes[id] <= 0.0:
			flashes.erase(id)
			flash_colors.erase(id)
	for r in rings:
		r["t"] -= delta
	rings = rings.filter(func(r): return r["t"] > 0.0)
	for f in floaters:
		f["t"] -= delta
	floaters = floaters.filter(func(f): return f["t"] > 0.0)
	shake = maxf(0.0, shake - delta)


func _reconcile(truth_fn: Callable) -> void:
	if not _stale:
		return
	_stale = false
	var truth: Dictionary = truth_fn.call()
	for id in visual.keys():
		if not truth.has(id):
			visual.erase(id)
	for id in truth:
		visual[id] = Vector2(truth[id])
	offsets.clear()
	ghosts.clear()
