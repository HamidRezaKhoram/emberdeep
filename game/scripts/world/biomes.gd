class_name Biomes
extends RefCounted
## STUB (0.12.0 T2, "the worlds' words"): a stand-in for T1's Biomes, with the API of the biome
## contract (/home/claude/briefs/biome-contract.md) and nothing more, so T2's words, STATE and
## narration can be built and tested before T1's rules are merged. THE INTEGRATOR REPLACES THIS
## FILE WITH T1's scripts/world/biomes.gd. It holds no rules: no palettes, weights or music, only
## the ids and the pure choice of which biome a level is.
##
## Which biome (the contract): classic L1 cellars, L2 overgrown, L3 mines, L4 crypt, L5+
## fungal_deep; a world L1-L3 its own three, L4 a seed choice between overgrown and mines, L5+
## fungal_deep. Pure: no saved state, no dice.

const SHARED: Array[String] = ["cellars", "overgrown", "mines", "crypt", "fungal_deep"]
const CLASSIC: Array[String] = ["cellars", "overgrown", "mines", "crypt", "fungal_deep"]
## STUB: T1 reads these from each world file's `biomes`.
const WORLDS := {
	"hollow_hill": ["root_hollows", "barrows", "under_court"],
	"merehall": ["howes", "sea_caves", "drowned_hall"],
	"saltmill": ["ice_graves", "black_river", "mill_deeps"],
	"spindlefell": ["old_workings", "warrens", "sump"],
}
const DEEP_CHOICE: Array[String] = ["overgrown", "mines"]


## The biome of a level (1-based) of a world ("" = the classic dungeon) for a seed.
static func of(world_id: String, level: int, seed_value: int) -> String:
	var lv := maxi(1, level)
	if not WORLDS.has(world_id):
		return CLASSIC[mini(lv, CLASSIC.size()) - 1]
	var own: Array = WORLDS[world_id]
	if lv <= own.size():
		return str(own[lv - 1])
	if lv == own.size() + 1:
		var rng := RandomNumberGenerator.new()
		rng.seed = hash("%d|biome:%s" % [seed_value, world_id])   # as T1's (a hash of the seed and the world)
		return DEEP_CHOICE[rng.randi() % DEEP_CHOICE.size()]
	return "fungal_deep"


## Every biome a world can show, in level order (the L4 choice's two both listed).
static func all_for(world_id: String) -> Array[String]:
	var out: Array[String] = []
	if not WORLDS.has(world_id):
		out.assign(CLASSIC)
		return out
	for id in WORLDS[world_id]:
		out.append(str(id))
	out.append_array(DEEP_CHOICE)
	out.append("fungal_deep")
	return out


## STUB: the merged entry, with the contract's keys (T1's takes the world too, for a world's
## override of a shared biome); the words (name, line) are T2's, read through BiomeWords; every
## rule field is empty here (T1 fills them).
static func info(id: String, _world_id: String = "") -> Dictionary:
	var words := BiomeWords.shared_entry(id)
	return {"id": id, "name": str(words.get("name", id.capitalize())), "line": str(words.get("line", "")),
		"palette": {}, "room_weights": {}, "monster_weights": {}, "trap_weights": {}, "door_weights": {},
		"music": "", "ambience": "", "dressing": []}


static func is_shared(id: String) -> bool:
	return id in SHARED
