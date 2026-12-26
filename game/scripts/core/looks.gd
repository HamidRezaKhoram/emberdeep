class_name Looks
extends RefCounted
## A hero's looks (0.9.0, docs/DESIGN_NOTES.md 9.4): cosmetic only, never a rule or a number.
## The lists are data/rules/looks.json's (loaded with the rest of GameData); a hero carries
## `looks` {skin, hair, hair_style, beard, mark, cloak, height}, one id of each part.
##
## Looks come from the menu, from saves and from friends' hellos, so they are checked:
## problem() says why a hello's looks are refused (an unknown or missing id, an unknown part:
## the host refuses that hello, as a cheating client's); clamped() is the forgiving check for
## local paths (a part that is wrong takes the hero's default), and default_for() picks
## looks from the hero's name and species with no dice (bots, hot-seat companions, heroes of
## older saves and replays), so every machine and every replay agrees.
## The paper doll that draws them is HeroLooks (scripts/view/hero_looks.gd).

const PARTS: Array[String] = ["skin", "hair", "hair_style", "beard", "mark", "cloak", "height"]
## The cloak id that means "the player's colour" (Palette.hero).
const PLAYER_CLOAK := "player"

static var _parts: Dictionary = {}         # part -> Array of {id, name, color?, scale?} (skin: the ramp)
static var _species_skin: Dictionary = {}  # species id -> Array of extra skin tones
static var _by_id: Dictionary = {}         # part -> {id: entry} (skin: ramp and every species tone)
static var _default: Dictionary = {}       # part -> id (data's default), for clamp's fallback
static var _species_scale: Dictionary = {}  # species id -> how big its doll stands (view only)
static var _species_default: Dictionary = {}  # species id -> {part: id}: its default looks' parts (0.10.0)


## Reads looks.json (GameData.load_all calls this, after the species).
static func load_from(r: GameData._Reader) -> void:
	_parts.clear()
	_species_skin.clear()
	_by_id.clear()
	for part in PARTS:
		_parts[part] = _entries(r, part)
		_by_id[part] = {}
		for e in _parts[part]:
			_by_id[part][e["id"]] = e
	if r.data.has("species_skin"):
		var ss := r.child("species_skin")
		for sid in ss.keys():
			if not GameData.species.has(sid):
				ss.fail(sid, "is not a species")
				continue
			_species_skin[sid] = _entries(ss, sid)
			for e in _species_skin[sid]:
				if _by_id["skin"].has(e["id"]):
					ss.fail(sid, "skin '%s' is listed twice" % e["id"])
				_by_id["skin"][e["id"]] = e
	_species_scale.clear()
	if r.data.has("species_scale"):
		var sc := r.child("species_scale")
		for sid in sc.keys():
			if not GameData.species.has(sid):
				sc.fail(sid, "is not a species")
				continue
			_species_scale[sid] = sc.float_(sid, 1.0, 0.6, 1.3)
	_species_default.clear()
	if r.data.has("species_default"):
		var sd := r.child("species_default")
		for sid in sd.keys():
			if not GameData.species.has(sid):
				sd.fail(sid, "is not a species")
				continue
			var parts := {}
			var raw = sd.data[sid]
			if typeof(raw) != TYPE_DICTIONARY:
				sd.fail(sid, "is {part: id}")
				continue
			for part in raw:
				if not str(part) in PARTS or not _by_id[str(part)].has(str(raw[part])):
					sd.fail(sid, "'%s: %s' is not a part and one of its ids" % [str(part), str(raw[part])])
					continue
				parts[str(part)] = str(raw[part])
			_species_default[sid] = parts
	if not _by_id["cloak"].has(PLAYER_CLOAK):
		r.fail("cloak", "must offer '%s' (the player's colour, the default)" % PLAYER_CLOAK)
		_parts["cloak"].push_front({"id": PLAYER_CLOAK, "name": "my player colour"})
		_by_id["cloak"][PLAYER_CLOAK] = _parts["cloak"][0]
	_default = {}
	var d := r.child("default") if r.data.has("default") else GameData._Reader.new({}, r.path + ".default", r.errors)
	for part in PARTS:
		var id := str(d.data.get(part, ""))
		if id != "" and not _by_id[part].has(id):
			d.fail(part, "'%s' is not one of the %s ids" % [id, part])
			id = ""
		if id != "":
			_default[part] = id


static func _entries(r: GameData._Reader, key: String) -> Array:
	var out: Array = []
	var seen := {}
	for v in r.array(key):
		if typeof(v) != TYPE_DICTIONARY or typeof(v.get("id")) != TYPE_STRING or typeof(v.get("name")) != TYPE_STRING:
			r.fail(key, "each entry is {id, name, color?}")
			continue
		var id := str(v["id"])
		if not WorldSetting.is_valid_id(id) or seen.has(id):
			r.fail(key, "'%s' is not a fresh lower-case id" % id)
			continue
		seen[id] = true
		var e := {"id": id, "name": str(v["name"])}
		if v.has("color"):
			if typeof(v["color"]) != TYPE_STRING or not Color.html_is_valid(str(v["color"])):
				r.fail(key, "'%s': color '%s' is not #rrggbb" % [id, str(v.get("color"))])
			else:
				e["color"] = str(v["color"])
		if v.has("scale"):
			e["scale"] = clampf(float(v["scale"]), 0.7, 1.3) if typeof(v["scale"]) in [TYPE_INT, TYPE_FLOAT] else 1.0
		out.append(e)
	if out.is_empty():
		r.fail(key, "must list at least one choice")
		out.append({"id": "plain", "name": "plain", "color": "#a07e56"})
	return out


# --- the lists -----------------------------------------------------------------------------

## The choices of `part`, in order; for skin, the species' own tones first, then the ramp.
static func choices(part: String, species_id: String = "") -> Array:
	GameData.ensure_loaded()
	if part == "skin":
		return _species_skin.get(species_id, []) + _parts["skin"]
	return _parts.get(part, [])


## A species' own skin tones ([] for most), offered first to it.
static func species_skin(species_id: String) -> Array:
	GameData.ensure_loaded()
	return _species_skin.get(species_id, [])


## Every skin tone of every species (the ids a hello may name).
static func all_skin() -> Array:
	GameData.ensure_loaded()
	return _by_id["skin"].values()


static func entry(part: String, id: String) -> Dictionary:
	GameData.ensure_loaded()
	return _by_id.get(part, {}).get(id, {})


static func has(part: String, id: String) -> bool:
	return not entry(part, id).is_empty()


## The colour of a part's choice (skin, hair, mark, cloak); `fallback` for none ("player" is
## the caller's: Palette.hero()).
static func color_of(part: String, id: String, fallback: Color = Color.WHITE) -> Color:
	var e := entry(part, id)
	return Color.html(str(e["color"])) if e.has("color") else fallback


## How big a species' paper doll stands (1 for most); view only.
static func species_scale(species_id: String) -> float:
	GameData.ensure_loaded()
	return float(_species_scale.get(species_id, 1.0))


static func height_scale(looks: Dictionary) -> float:
	return float(entry("height", str(looks.get("height", ""))).get("scale", 1.0))


# --- checking ------------------------------------------------------------------------------

## Why a friend's looks can't be used, or "" when they can: every part present, each a
## known id of its part, nothing else. Hellos are untrusted; the host refuses one with a
## problem (GameState.join_problem()).
static func problem(raw: Variant) -> String:
	GameData.ensure_loaded()
	if typeof(raw) != TYPE_DICTIONARY:
		return "Your hero's looks are missing. Update the game to join."
	var d: Dictionary = raw
	for k in d:
		if typeof(k) != TYPE_STRING or not str(k) in PARTS:
			return "Your hero's looks have a part this game doesn't know (%s). Install the same version as the host." % str(k).left(24)
	for part in PARTS:
		if not d.has(part):
			return "Your hero's looks have no %s. Install the same version as the host." % part.replace("_", " ")
		var v = d[part]
		if typeof(v) != TYPE_STRING or not has(part, str(v)):
			return "Your hero's looks: the %s '%s' is not one this game knows. Install the same version as the host." % [part.replace("_", " "), str(v).left(24)]
	return ""


## Looks every part of which is known: the raw looks' good parts, the hero's defaults
## (default_for(name, species)) for the rest. clamped(clamped(x)) == clamped(x).
static func clamped(raw: Variant, hero_name: String, species_id: String) -> Dictionary:
	var base := default_for(hero_name, species_id)
	if typeof(raw) != TYPE_DICTIONARY:
		return base
	var out := {}
	for part in PARTS:
		var v = raw.get(part)
		out[part] = str(v) if typeof(v) == TYPE_STRING and has(part, str(v)) else base[part]
	return out


## Looks picked from the hero's name and species, the same on every machine (a hash, never
## Dice: looks change no roll): a skin tone of the species' own if it has any, else of the
## ramp; any hair colour and style; the data's defaults for beard, mark, cloak and height.
static func default_for(hero_name: String, species_id: String) -> Dictionary:
	GameData.ensure_loaded()
	var h := ("%s|%s" % [hero_name, species_id]).sha256_buffer()
	var skins: Array = _species_skin.get(species_id, [])
	if skins.is_empty():
		skins = _parts["skin"]
	var out := {}
	out["skin"] = skins[int(h[0]) % skins.size()]["id"]
	out["hair"] = _parts["hair"][int(h[1]) % _parts["hair"].size()]["id"]
	out["hair_style"] = _parts["hair_style"][int(h[2]) % _parts["hair_style"].size()]["id"]
	for part in ["beard", "mark", "cloak", "height"]:
		out[part] = _default.get(part, _parts[part][0]["id"])
	out.merge(_species_default.get(species_id, {}), true)   # 0.10.0: a Dragonborn has no hair by default
	return out


## Looks drawn at random from `rng` (the Randomise button: a menu choice, never game logic):
## the species' own tones count for half the skin draws.
static func randomized(rng: RandomNumberGenerator, species_id: String) -> Dictionary:
	GameData.ensure_loaded()
	var out := {}
	for part in PARTS:
		var list: Array = _parts[part]
		if part == "skin" and _species_skin.has(species_id) and (_scaled(species_id) or rng.randf() < 0.5):
			list = _species_skin[species_id]   # a scaled species (the Dragonborn) draws only its scales
		out[part] = list[rng.randi_range(0, list.size() - 1)]["id"]
	out.merge(_species_default.get(species_id, {}), true)   # a Dragonborn stays bald and beardless
	return out


## True for a species whose own tones are all scales (ids "scale_..."): Randomise never gives
## it skin from the ramp (0.10.0 looks review).
static func _scaled(species_id: String) -> bool:
	var own: Array = _species_skin.get(species_id, [])
	if own.is_empty():
		return false
	for e in own:
		if not str(e["id"]).begins_with("scale_"):
			return false
	return true


# --- words ---------------------------------------------------------------------------------

## One plain line for the GM and the sheet: "a tall goliath, slate skin, a long red braid,
## a short beard, freckles, a moss cloak". Average height, no beard, no mark and the
## player's cloak are left out.
static func describe(looks: Dictionary, species_name: String) -> String:
	var bits: Array = []
	var height := str(looks.get("height", "average"))
	var who := species_name.to_lower() if species_name != "" else "hero"
	bits.append(("a %s %s" % [height, who]) if height != "average" and has("height", height) else _article(who))
	var skin := _name("skin", looks)
	if skin.ends_with(" scales") and who != "dragonborn":
		skin = skin.trim_suffix(" scales")   # a scale tone on another species reads as skin ("blue skin")
	bits.append(skin if skin.ends_with("scales") else "%s skin" % skin)   # a Dragonborn's "red scales" (0.10.0)
	var style := str(looks.get("hair_style", ""))
	var hair := _name("hair", looks)
	match style:
		"shaved":
			bits.append("a shaved head")
		"braid":
			bits.append(_article(hair) + " braid")
		"bun":
			bits.append("%s hair in a bun" % hair)
		"topknot":
			bits.append(_article(hair) + " topknot")
		_:
			bits.append("%s %s hair" % [_name("hair_style", looks), hair])
	if str(looks.get("beard", "none")) != "none":
		bits.append(_article(_name("beard", looks)) if str(looks["beard"]) != "stubble" else "stubble")
	if str(looks.get("mark", "none")) != "none":
		bits.append(_name("mark", looks))
	if str(looks.get("cloak", PLAYER_CLOAK)) != PLAYER_CLOAK:
		bits.append(_article(_name("cloak", looks)) + " cloak")
	return ", ".join(bits)


## describe() as a sentence: "A tall goliath, slate skin, ... ."
static func sentence(looks: Dictionary, species_name: String) -> String:
	var t := describe(looks, species_name)
	return t.left(1).to_upper() + t.substr(1) + "."


static func _name(part: String, looks: Dictionary) -> String:
	return str(entry(part, str(looks.get(part, ""))).get("name", "plain"))


static func _article(word: String) -> String:
	return ("an " if word.left(1) in ["a", "e", "i", "o", "u"] else "a ") + word
