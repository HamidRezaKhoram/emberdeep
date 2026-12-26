class_name Biomes
extends RefCounted
## STUB (0.12.0 T4, the sound): a stand-in for T1's Biomes (scripts/world/biomes.gd), with
## the API of /home/claude/briefs/biome-contract.md, so the sound track can be built and
## tested before T1's rules are in this branch. THE INTEGRATOR REPLACES THIS FILE WITH T1's.
## Only what the sound reads is here: of(), info() (id, name, music, ambience) and all_for().
## Pure; no saved state.

## STUB: the shared biomes (data/rules/biomes.json in T1's branch), in classic level order.
const SHARED: Array[String] = ["cellars", "overgrown", "mines", "crypt", "fungal_deep"]
## STUB: each world's own biomes by level (each world file's `biomes` in T1's branch).
const WORLD_BIOMES := {
	"hollow_hill": ["root_hollows", "barrows", "under_court"],
	"merehall": ["howes", "sea_caves", "drowned_hall"],
	"saltmill": ["ice_graves", "black_river", "mill_deeps"],
	"spindlefell": ["old_workings", "warrens", "sump"],
}


## STUB: the biome of a level (1-based) of a world ("" = the classic dungeon), as the contract says.
static func of(world_id: String, level: int, seed_value: int) -> String:
	var lv := maxi(1, level)
	if not WORLD_BIOMES.has(world_id):
		return SHARED[mini(lv, SHARED.size()) - 1]
	var own: Array = WORLD_BIOMES[world_id]
	if lv <= own.size():
		return str(own[lv - 1])
	if lv == 4:
		var r := RandomNumberGenerator.new()
		r.seed = hash("%d|L%d|%s" % [seed_value, 3, "biome"])   # DungeonGenerator.rng_for("biome") on level index 3
		return "overgrown" if r.randi() % 2 == 0 else "mines"
	return "fungal_deep"


## STUB: the merged entry. T1's has palette, weights and words too; the sound reads `music` and
## `ambience` (names: here the biome's id, which is also its folder and file name).
static func info(id: String, _world_id: String = "") -> Dictionary:
	return {"id": id, "name": id.capitalize(), "line": "", "music": id, "ambience": id}


## STUB: every biome a world can show: its own, then the shared ones.
static func all_for(world_id: String) -> Array[String]:
	var out: Array[String] = []
	for b in WORLD_BIOMES.get(world_id, []):
		out.append(str(b))
	for b in SHARED:
		if not b in out:
			out.append(b)
	return out
