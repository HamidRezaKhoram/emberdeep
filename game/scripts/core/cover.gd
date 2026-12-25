class_name Cover
extends RefCounted
## Cover in play (roadmap 0.8.0 T4; SRD 5.2.1 Rules Glossary, Cover): a "d20" provider that
## gives the target of a ranged weapon or spell attack +2 AC behind Half Cover and +5 behind
## Three-Quarters Cover, and a creature making a Dexterity saving throw against an effect with
## a point of origin (`origin` in Resolve.save_test's extra) the same bonus to the save. How
## the degree is read off the grid is Rules.cover() (the corner test). Total Cover needs no
## provider: GameState already never lets a creature be targeted without a line of sight.
## Melee attacks get none: they come from a square next to the target, where only a wall's
## corner could stand between, and Emberdeep doesn't count that (the SRD's "about half"
## needs more of the target hidden than a corner). Pure: reads the state, rolls nothing.

## The words the odds and the log show for each degree.
const WORDS := {"half": "Half Cover", "three_quarters": "Three-Quarters Cover"}


static func install() -> void:
	Hooks.add("d20", "cover", _on_d20, 40, _wants_d20)


## The d20 provider's gate: a ranged weapon or spell attack, or a Dexterity save from a point.
static func _wants_d20(kind: String, _roller: Dictionary, target: Dictionary, attack: String, more: Dictionary) -> bool:
	if more.get("ignores_cover", false):
		return false
	if kind == "attack":
		return (attack == "ranged" or attack == "spell") and target.has("pos")
	return kind == "save" and str(more.get("ability", "")) == "dex" and more.has("origin")


## The cover `target_pos` has against an attack or effect from `from` (Rules.cover() with the
## creatures standing in between): {degree, bonus, by}.
static func between(gs: Node, from: Vector2i, target_pos: Vector2i) -> Dictionary:
	if gs.dungeon == null:
		return {"degree": "none", "bonus": 0, "by": ""}
	var heroes := {}
	for id in gs.players:
		var h: Dictionary = gs.players[id]
		if int(h["hp"]) > 0:
			heroes[h["pos"]] = true
	return Rules.cover(from, target_pos, gs.dungeon, [gs._monster_at_tile, heroes])


## "Half Cover (+2 AC, a wall)" for the odds' reasons; "" with none.
static func words(c: Dictionary, what: String = "AC") -> String:
	if int(c.get("bonus", 0)) <= 0:
		return ""
	var by := " behind a creature" if str(c.get("by", "")) == "creature" else ""
	return "%s%s (+%d %s)" % [WORDS.get(str(c["degree"]), "Cover"), by, int(c["bonus"]), what]


static func _on_d20(gs: Node, ctx: Dictionary) -> void:
	if ctx.get("ignores_cover", false):
		return
	match str(ctx.get("test", "")):
		"attack":
			if not str(ctx.get("attack", "")) in ["ranged", "spell"]:
				return
			var target: Dictionary = ctx.get("target", {})
			if not target.has("pos"):
				return
			var c := between(gs, ctx.get("from", Vector2i.ZERO), target["pos"])
			if int(c["bonus"]) > 0:
				ctx["ac_bonus"].append({"amount": int(c["bonus"]), "why": words(c), "cover": str(c["degree"])})
		"save":
			if str(ctx.get("ability", "")) != "dex" or not ctx.has("origin"):
				return
			var roller: Dictionary = ctx.get("roller", {})
			if not roller.has("pos"):
				return
			var c := between(gs, ctx["origin"], roller["pos"])
			if int(c["bonus"]) > 0:
				ctx["bonuses"].append({"amount": int(c["bonus"]), "why": words(c, "to the save"), "cover": str(c["degree"])})
