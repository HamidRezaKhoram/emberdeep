class_name Biomes
extends RefCounted
## STUB (0.12.0 track T5's branch only): the biome contract's API (/home/claude/briefs/biome-contract.md)
## with the contract's ids and order, so the per-biome playtest table (scripts/debug/playtest.gd)
## can name each fight's biome before track T1's real scripts/world/biomes.gd (data/rules/biomes.json,
## its weights and words) is merged. The integrator replaces this whole file with T1's.
## Pure; no saved state; the level is 1-based; world_id "" is the classic dungeon.

const SHARED: Array[String] = ["cellars", "overgrown", "mines", "crypt", "fungal_deep"]   # STUB: the contract's shared biomes
const WORLDS := {   # STUB: each world's own three, by level
	"hollow_hill": ["root_hollows", "barrows", "under_court"],
	"merehall": ["howes", "sea_caves", "drowned_hall"],
	"saltmill": ["ice_graves", "black_river", "mill_deeps"],
	"spindlefell": ["old_workings", "warrens", "sump"],
}


## STUB: the biome of `level` (1-based) in world `world_id` for the delve's seed (the contract's rule).
static func of(world_id: String, level: int, seed_value: int) -> String:
	var lv := maxi(1, level)
	if not WORLDS.has(world_id):
		return SHARED[mini(lv, SHARED.size()) - 1]
	if lv <= 3:
		return str(WORLDS[world_id][lv - 1])
	if lv == 4:
		var rng := RandomNumberGenerator.new()
		rng.seed = hash("%d:biome" % seed_value)   # STUB: T1 uses DungeonGenerator.rng_for("biome")
		return "overgrown" if rng.randi() % 2 == 0 else "mines"
	return "fungal_deep"


## STUB: the biomes a delve in `world_id` may pass through, in order.
static func all_for(world_id: String) -> Array[String]:
	var out: Array[String] = []
	if WORLDS.has(world_id):
		for b in WORLDS[world_id]:
			out.append(str(b))
		out.append_array(["overgrown", "mines", "fungal_deep"])
		return out
	return SHARED.duplicate()


## STUB: {id, name} only (T1's entry has palette, weights, music ...).
static func info(id: String, _world_id: String = "") -> Dictionary:
	return {"id": id, "name": id.capitalize()}
