class_name Biomes
extends RefCounted
## Biomes (0.12.0 T1, ROADMAP "The deep changes", DESIGN_NOTES 9.6): the deeper you go, the more
## the world changes. Each dungeon level is one biome, and every room carries its biome as its
## `region` (DungeonGenerator), so the look (T3), the sound (T4) and the words (T2) follow it.
##
## Pure: which biome a level is depends only on the world, the level and the seed, so saves,
## replays and every peer agree with no state saved or sent. Data: data/rules/biomes.json (the
## shared biomes and the order) and each world file's `biomes` ({id: {rules: {...}, name?, line?,
## ...}}: T1 owns `rules`, T2 the words beside it). docs/DATA.md "Biomes".
##
## API (the 0.12.0 contract, /home/claude/briefs/biome-contract.md):
##   Biomes.of(world_id, level, seed) -> String       level is 1-based; world_id "" = classic
##   Biomes.info(id, world_id = "") -> Dictionary     {id, name, line, palette: {floor, wall,
##       accent, torch, remembered}, room_weights, monster_weights, trap_weights, door_weights,
##       music, ambience, dressing, unlisted_weight, world, level}; {} for an unknown id
##   Biomes.all_for(world_id) -> Array[String]       every biome a delve there can reach, in order
##   Biomes.level_of(world_id, id, seed) -> int       the first level (1-based) with that biome, or -1
##   Biomes.pick(rng, options, weights, unlisted)     a weighted choice with exactly one draw
## Weights are relative; one a biome doesn't list weighs its unlisted_weight; 0 leaves it out.

const PATH := "res://data/rules/biomes.json"
const PALETTE_KEYS: Array[String] = ["floor", "wall", "accent", "torch", "remembered"]
const DEFAULT_PALETTE := {"floor": "#77706a", "wall": "#3c3835", "accent": "#b08a5a", "torch": "#ffb45e", "remembered": "#505059"}
const MAX_LEVEL := 50

static var shared: Dictionary = {}        # biome id -> entry (biomes.json, checked)
static var classic_order: Array[String] = []
static var choice_between: Array[String] = []
static var deep := ""
static var unlisted := {"rooms": 1.0, "monsters": 1.0, "traps": 1.0}
static var candidates: Array[String] = []
static var world_own: Dictionary = {}     # world id -> [biome id] by level (its own)
static var world_entries: Dictionary = {} # world id -> {biome id -> entry (own, or an override of a shared one)}
## Problems that are not errors yet: monster keys of the 0.12.0 creatures (T5) that aren't in
## monsters.json, skipped until they are. Printed once per load.
static var warnings: Array[String] = []
static var skipped: Array[String] = []    # the monster keys of those warnings, once each
static var _info_cache: Dictionary = {}


# --- which biome ------------------------------------------------------------------------------

## The biome of dungeon level `level` (1 = the first) of a delve in `world_id` ("" or an unknown
## world: the classic dungeon) on `seed_value`. Classic: biomes.json classic by level, its last
## one below. A world: its own biomes by level, then a seed's choice of world_choice.between, then
## deep. The lair level keeps the biome of its level number.
static func of(world_id: String, level: int, seed_value: int) -> String:
	GameData.ensure_loaded()
	var lv := clampi(level, 1, MAX_LEVEL)
	var own: Array = world_own.get(world_id, [])
	if own.is_empty():
		return classic_order[mini(lv, classic_order.size()) - 1] if not classic_order.is_empty() else ""
	if lv <= own.size():
		return str(own[lv - 1])
	if lv == own.size() + 1 and not choice_between.is_empty():
		var r := RandomNumberGenerator.new()
		r.seed = hash("%d|biome:%s" % [seed_value, world_id])
		return choice_between[r.randi() % choice_between.size()]
	return deep if deep != "" else str(own[-1])


## Every biome a delve in `world_id` can reach, in level order (the seed's choices both listed).
static func all_for(world_id: String) -> Array[String]:
	GameData.ensure_loaded()
	var out: Array[String] = []
	var own: Array = world_own.get(world_id, [])
	var ids: Array = classic_order if own.is_empty() else own + choice_between + [deep]
	for id in ids:
		if str(id) != "" and not str(id) in out:
			out.append(str(id))
	return out


## The first level (1-based, up to `most`) whose biome is `id` in this world on this seed, or -1.
static func level_of(world_id: String, id: String, seed_value: int, most: int = 20) -> int:
	for lv in range(1, most + 1):
		if of(world_id, lv, seed_value) == id:
			return lv
	return -1


## The biome's entry with every field (see the API above); a world's override of a shared biome
## is merged over it. {} for an id no world or biomes.json knows.
static func info(id: String, world_id: String = "") -> Dictionary:
	return _entry(id, world_id).duplicate(true)


## info() without the copy, for the generator's and the rooms' hot paths: never change it.
static func _entry(id: String, world_id: String) -> Dictionary:
	GameData.ensure_loaded()
	var key := "%s|%s" % [world_id, id]
	if _info_cache.has(key):
		return _info_cache[key]
	var out := {}
	var own: Dictionary = world_entries.get(world_id, {})
	if own.has(id):
		out = shared[id].duplicate(true) if shared.has(id) else {}
		for k in own[id]:
			out[k] = own[id][k].duplicate(true) if own[id][k] is Dictionary or own[id][k] is Array else own[id][k]
	elif shared.has(id):
		out = shared[id].duplicate(true)
	else:
		for w in world_entries:   # a world's own id, asked for without its world
			if world_entries[w].has(id) and not shared.has(id):
				out = world_entries[w][id].duplicate(true)
				break
	_info_cache[key] = out
	return out


## A weighted choice among `options` (one randi() from `rng`, as the even choice it replaces, so
## the draws after it are the same):
## each option weighs weights[option], else `unlisted_w`; 0 leaves it out, unless all weigh 0
## (then even). Empty weights: the even choice (rng.randi() % size), exactly as before biomes.
static func pick(rng: RandomNumberGenerator, options: Array, weights: Dictionary, unlisted_w: float = 1.0) -> Variant:
	if options.is_empty():
		return null
	if weights.is_empty():
		return options[rng.randi() % options.size()]
	var w: Array[float] = []
	var total := 0.0
	for o in options:
		var x := maxf(0.0, float(weights.get(o, unlisted_w)))
		w.append(x)
		total += x
	if total <= 0.0:
		return options[rng.randi() % options.size()]
	var at := float(rng.randi()) / 4294967296.0 * total   # randi(), not randf(): the same one draw as the even pick
	for i in options.size():
		at -= w[i]
		if at < 0.0:
			return options[i]
	return options[-1]


## The door odds of a door on a room of biome `id` in a depth band {locked, trapped, secret}:
## door_weights share the band's locked + trapped odds out between the two; secret stays the
## band's (so the same doors are secret, and a map rebuilds tile for tile).
static func door_odds(band: Dictionary, id: String, world_id: String = "") -> Dictionary:
	var out := {"locked": float(band["locked"]), "trapped": float(band["trapped"]), "secret": float(band["secret"])}
	var dw: Dictionary = _entry(id, world_id).get("door_weights", {})
	var lw: float = float(dw.get("locked", 1.0)) * float(out["locked"])
	var tw: float = float(dw.get("trapped", 1.0)) * float(out["trapped"])
	var both: float = float(out["locked"]) + float(out["trapped"])
	if lw + tw > 0.0:
		out["locked"] = both * lw / (lw + tw)
		out["trapped"] = both - out["locked"]
	return out


## Weights of `kind` ("rooms" | "monsters" | "traps") for biome `id`: [weights, unlisted weight].
static func weights_of(id: String, kind: String, world_id: String = "") -> Array:
	var e := _entry(id, world_id)
	if e.is_empty():
		return [{}, 1.0]
	var field: String = {"rooms": "room_weights", "monsters": "monster_weights", "traps": "trap_weights"}[kind]
	return [e.get(field, {}), float(e.get("unlisted_weight", unlisted).get(kind, 1.0))]


# --- loading (GameData.load_all, after the monsters, traps and settings) -----------------------

static func load_from(r: GameData._Reader, settings_raw: Dictionary) -> void:
	shared.clear()
	classic_order.clear()
	choice_between.clear()
	world_own.clear()
	world_entries.clear()
	warnings.clear()
	skipped.clear()
	_info_cache.clear()
	deep = ""
	candidates = r.ids("candidates")
	var uw := r.child("unlisted_weight")
	unlisted = {"rooms": uw.float_("rooms", 1.0, 0.0, 1000.0), "monsters": uw.float_("monsters", 1.0, 0.0, 1000.0), "traps": uw.float_("traps", 1.0, 0.0, 1000.0)}
	var section := r.child("biomes")
	for id in section.keys():
		if not WorldSetting.is_valid_id(str(id)):
			section.fail(str(id), "a biome id is lower case letters, digits and underscores")
			continue
		var e := _read_entry(section.child(str(id)), str(id), true)
		shared[str(id)] = e
	for id in r.ids("classic"):
		if shared.has(id):
			classic_order.append(id)
		else:
			r.fail("classic", "'%s' is not a biome of this file" % id)
	if classic_order.is_empty():
		r.fail("classic", "names no biome")
	for id in r.child("world_choice").ids("between"):
		if shared.has(id):
			choice_between.append(id)
		else:
			r.fail("world_choice.between", "'%s' is not a biome of this file" % id)
	deep = r.str_("deep", "")
	if not shared.has(deep):
		r.fail("deep", "'%s' is not a biome of this file" % deep)
		deep = classic_order[-1] if not classic_order.is_empty() else ""
	for file in settings_raw:
		var data = settings_raw[file]
		var wid := str(file).get_basename()
		if typeof(data) != TYPE_DICTIONARY or not GameData.settings.has(wid) or not data.has("biomes"):
			continue
		_read_world(GameData._Reader.new(data["biomes"], "%s%s: biomes" % [GameData.SETTINGS_DIR, file], r.errors), wid)
	if not warnings.is_empty():
		print("Biomes: %d monster weights skipped until their creatures exist (0.12.0 candidates): %s" % [warnings.size(), ", ".join(skipped)])


static func _read_world(r: GameData._Reader, wid: String) -> void:
	var by_level := {}
	var entries := {}
	for id in r.keys():
		var sid := str(id)
		var er := r.child(sid)
		if not WorldSetting.is_valid_id(sid) or not er.data.has("rules"):
			r.fail(sid, "a biome needs a lower_snake_case id and its `rules`")
			continue
		var rr := er.child("rules")
		var own := rr.data.has("level")
		if not own and not shared.has(sid):
			rr.fail("level", "missing: a world's own biome needs its level (only a shared biome may be tuned without one)")
			continue
		if own and shared.has(sid):
			rr.fail("level", "'%s' is a shared biome (biomes.json): a world may tune it, not place it" % sid)
			continue
		var e := _read_entry(rr, sid, own)
		# T2's words beside the rules (optional here): name and line.
		for k in ["name", "line"]:
			if typeof(er.data.get(k)) == TYPE_STRING and str(er.data[k]).strip_edges() != "":
				e[k] = str(er.data[k]).strip_edges()
		e["world"] = wid
		if own:
			var lv := rr.int_("level", 1, 1, MAX_LEVEL)
			if by_level.has(lv):
				rr.fail("level", "%d is taken by '%s'" % [lv, by_level[lv]])
				continue
			by_level[lv] = sid
			e["level"] = lv
		entries[sid] = e
	var levels: Array = by_level.keys()
	levels.sort()
	var order: Array = []
	for i in levels.size():
		if int(levels[i]) != i + 1:
			r.fail("", "the world's own biomes must take levels 1, 2, 3, ... with no gap (level %d is missing)" % (i + 1))
			break
		order.append(by_level[levels[i]])
	world_entries[wid] = entries
	if not order.is_empty():
		world_own[wid] = order


## One biome's rules: every field checked, unknown names reported and left out. `full`: a whole
## entry (a shared or a world's own biome: palette, music, ambience required); else an override
## (only the fields it has).
static func _read_entry(r: GameData._Reader, id: String, full: bool) -> Dictionary:
	var e := {"id": id}
	if full:
		e.merge({"name": "The " + id.capitalize(), "line": "", "palette": DEFAULT_PALETTE.duplicate(), "room_weights": {}, "monster_weights": {},
			"trap_weights": {}, "door_weights": {"locked": 1.0, "trapped": 1.0}, "music": id, "ambience": id, "dressing": [] as Array[String],
			"unlisted_weight": unlisted.duplicate(), "world": "", "level": 0})
		for k in ["name", "line"]:
			if typeof(r.data.get(k)) == TYPE_STRING and str(r.data[k]).strip_edges() != "":
				e[k] = str(r.data[k]).strip_edges()
	if full or r.data.has("palette"):
		var pr := r.child("palette")
		var pal: Dictionary = DEFAULT_PALETTE.duplicate()
		for k in PALETTE_KEYS:
			var v := pr.str_(k, pal[k]) if full or pr.data.has(k) else str(pal[k])
			if not Color.html_is_valid(v):
				pr.fail(k, "'%s' is not a colour like #6b625a" % v)
				v = pal[k]
			pal[k] = v
		e["palette"] = pal
	if full or r.data.has("room_weights"):
		e["room_weights"] = _weights(r, "room_weights", func(k): return k in GameData.dungeon.room_kinds, "a room kind of dungeon.json room_kinds")
	if full or r.data.has("trap_weights"):
		e["trap_weights"] = _weights(r, "trap_weights", func(k): return GameData.traps.has(k), "a trap of data/srd/traps.json")
	if full or r.data.has("monster_weights"):
		e["monster_weights"] = _monster_weights(r)
	if full or r.data.has("door_weights"):
		var dr := r.child("door_weights")
		e["door_weights"] = {"locked": dr.float_("locked", 1.0, 0.0, 100.0), "trapped": dr.float_("trapped", 1.0, 0.0, 100.0)}
	for k in ["music", "ambience"]:
		if full or r.data.has(k):
			var v := r.str_(k, id)
			if not WorldSetting.is_valid_id(v):
				r.fail(k, "'%s' is not a sound name (lower_snake_case)" % v)
				v = id
			e[k] = v
	if full or r.data.has("dressing"):
		e["dressing"] = r.ids("dressing") if r.data.has("dressing") else ([] as Array[String])
	if r.data.has("unlisted_weight"):
		var ur := r.child("unlisted_weight")
		var u: Dictionary = unlisted.duplicate()
		for k in u:
			if ur.data.has(k):
				u[k] = ur.float_(k, float(u[k]), 0.0, 1000.0)
		e["unlisted_weight"] = u
	return e


static func _weights(r: GameData._Reader, key: String, known: Callable, what: String) -> Dictionary:
	var out := {}
	var wr := r.child(key)
	for k in wr.keys():
		if not known.call(str(k)):
			wr.fail(str(k), "is not %s" % what)
			continue
		out[str(k)] = wr.float_(str(k), 1.0, 0.0, 1000.0)
	return out


## Monster weights: a key in monsters.json (not a lair's dread creature); a key of the 0.12.0
## candidates T5 may add is skipped with a warning while it is missing; any other is an error.
static func _monster_weights(r: GameData._Reader) -> Dictionary:
	var out := {}
	var wr := r.child("monster_weights")
	for k in wr.keys():
		var key := str(k)
		if not GameData.monsters.has(key):
			if key in candidates:
				warnings.append("%s.%s: no such monster yet (a 0.12.0 candidate): skipped" % [wr.path, key])
				if not key in skipped:
					skipped.append(key)
			else:
				wr.fail(key, "is not a monster key of data/srd/monsters.json")
			continue
		if GameData.monsters[key].lair:
			wr.fail(key, "is a lair's dread creature: it never comes up in an ordinary room")
			continue
		out[key] = wr.float_(key, 1.0, 0.0, 1000.0)
	return out
