class_name Biomes
extends RefCounted
## STUB (0.12.0 T3, the look): T1 owns this file (biomes.json, the weights, the real API).
## This stand-in has only what the look needs, with the contract's API and ids
## (/home/claude/briefs/biome-contract.md), so the look can be built and tested before T1's code
## is merged. The integrator keeps T1's biomes.gd over this one; BiomeLook reads the palettes and
## dressing from data/rules/biome_palettes.json either way.
##
##   Biomes.of(world_id, level, seed) -> String     level is 1-based; world_id "" = classic
##   Biomes.info(id, world_id = "") -> Dictionary   {id, name, palette (hex), dressing}; {} if unknown
##   Biomes.all_for(world_id) -> Array[String]     every biome a delve there can reach, in order

const CLASSIC: Array[String] = ["cellars", "overgrown", "mines", "crypt", "fungal_deep"]   # STUB
const WORLD_OWN := {   # STUB: the contract's world biomes by level
	"hollow_hill": ["root_hollows", "barrows", "under_court"],
	"merehall": ["howes", "sea_caves", "drowned_hall"],
	"saltmill": ["ice_graves", "black_river", "mill_deeps"],
	"spindlefell": ["old_workings", "warrens", "sump"],
}
const CHOICE: Array[String] = ["overgrown", "mines"]   # STUB: a world's level 4, by the seed
const DEEP := "fungal_deep"                             # STUB: level 5 and below

static var _entries: Dictionary = {}


## STUB: classic L1 cellars, L2 overgrown, L3 mines, L4 crypt, L5+ fungal_deep; a world its own
## three, then overgrown or mines by the seed, then fungal_deep.
static func of(world_id: String, level: int, seed_value: int) -> String:
	var lv := maxi(1, level)
	var own: Array = WORLD_OWN.get(world_id, [])
	if own.is_empty():
		return CLASSIC[mini(lv, CLASSIC.size()) - 1]
	if lv <= own.size():
		return str(own[lv - 1])
	if lv == own.size() + 1:
		var r := RandomNumberGenerator.new()
		r.seed = hash("%d|biome:%s" % [seed_value, world_id])
		return CHOICE[r.randi() % CHOICE.size()]
	return DEEP


## STUB: every biome a delve in `world_id` can reach, in level order.
static func all_for(world_id: String) -> Array[String]:
	var out: Array[String] = []
	var own: Array = WORLD_OWN.get(world_id, [])
	var ids: Array = CLASSIC if own.is_empty() else own + CHOICE + [DEEP]
	for id in ids:
		if not str(id) in out:
			out.append(str(id))
	return out


## STUB: {id, name, palette, dressing} from data/rules/biome_palettes.json; {} for an unknown id.
static func info(id: String, _world_id: String = "") -> Dictionary:
	if _entries.is_empty():
		var data = JSON.parse_string(FileAccess.get_file_as_string("res://data/rules/biome_palettes.json"))
		_entries = data.get("biomes", {}) if data is Dictionary else {}
	if not _entries.has(id):
		return {}
	var e: Dictionary = _entries[id]
	return {"id": id, "name": id.capitalize(), "palette": e.get("palette", {}), "dressing": e.get("dressing", [])}
