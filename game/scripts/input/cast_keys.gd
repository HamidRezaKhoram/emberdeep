class_name CastKeys
extends RefCounted
## A minimal keyboard way to cast (roadmap 0.8.0 T2), until the spell bar and its cast mode
## (T4: number keys, the pad's spell wheel, area previews) take over: the debug key G opens the
## targeting mode (F) with a spell instead of the ranged option; G again picks the next spell,
## the move keys or Tab the next target, F, Enter or Space casts, Esc puts it away. View
## state only: main.gd keeps the aim, the cast goes as an intent (Spellcasting.options()).

## The spells `hero` can cast by hand, cantrips first (Shield, a Reaction, is cast for them).
static func spells(hero: Dictionary) -> Array:
	return Spellcasting.known(hero).filter(func(id): return GameData.spell(id).casting != "reaction")


## The spell after `current` in spells(), or the first.
static func next_spell(hero: Dictionary, current: String) -> String:
	var list := spells(hero)
	if list.is_empty():
		return ""
	var i := list.find(current)
	return str(list[(i + 1) % list.size()])


## Where on the map an option aims (its creature, its point, or the caster).
static func pos_of(hero: Dictionary, intent: Dictionary) -> Vector2i:
	if typeof(intent.get("point")) == TYPE_VECTOR2I:
		return intent["point"]
	var id := str(intent.get("target", ""))
	if id == "" and typeof(intent.get("targets")) == TYPE_ARRAY and not intent["targets"].is_empty():
		id = str(intent["targets"][0])
	if GameState.monsters.has(id):
		return GameState.monsters[id]["pos"]
	if GameState.players.has(id):
		return GameState.players[id]["pos"]
	return hero["pos"]


## The targeting overlay for map_view.targeting: the spell's reach, the options' squares, the
## chosen one, and the area's squares (cells) when the spell has an area.
static func overlay(hero: Dictionary, spell_id: String, options: Array, index: int) -> Dictionary:
	var sp := GameData.spell(spell_id)
	var reach := maxi(1, sp.range_at(int(hero.get("level", 1))) / GameData.heroes.feet_per_square) if sp.range > 0 else 0
	var t := {"actor": hero["id"], "origin": hero["pos"], "normal": reach, "long": reach, "kind": sp.kind,
		"targets": options.map(func(i): return pos_of(hero, i))}
	if not options.is_empty():
		var sel: Dictionary = options[clampi(index, 0, options.size() - 1)]
		t["selected"] = pos_of(hero, sel)
		var p := Spellcasting.plan(GameState, hero, sel)
		if p.get("ok", false) and not p["cells"].is_empty():
			t["cells"] = p["cells"]
	return t


## The banner while aiming a spell: its numbers, the target, the slots, and the keys.
static func banner(hero: Dictionary, spell_id: String, options: Array, index: int) -> String:
	var keys := "%s: next spell  ·  %s / move keys: next target  ·  %s: cast  ·  %s: back" % [
		Glyphs.tag("debug_cast") if InputMap.has_action("debug_cast") else "G", Glyphs.tag("switch_hero"), Glyphs.tag("fire"), Glyphs.tag("cancel")]
	var line := Spellcasting.describe(hero, spell_id)
	var slots := str(Spellcasting.summary(hero).get("slots", ""))
	if slots != "":
		line += "  ·  slots %s" % slots
	if options.is_empty():
		var why := Spellcasting.plan(GameState, hero, {"spell": spell_id, "target": str(hero["id"])})
		return "%s\nNo target for it now%s.  ·  %s" % [line, (": " + str(why["why"])) if not why.get("ok", false) else "", keys]
	var sel: Dictionary = options[clampi(index, 0, options.size() - 1)]
	var who := ""
	var id := str(sel.get("target", ""))
	if typeof(sel.get("targets")) == TYPE_ARRAY:
		who = ", ".join(sel["targets"].map(func(x): return _name(x)))
	elif id != "":
		who = _name(id)
	elif sel.has("point"):
		var p := Spellcasting.plan(GameState, hero, sel)
		var caught := 0
		for c in p.get("cells", []):
			if GameState.monster_at(c) != "" or GameState.player_at(c) != "":
				caught += 1
		who = "%d caught in it" % caught
	return "%s  ·  %s (%d of %d)\n%s" % [line, who, index + 1, options.size(), keys]


static func _name(id: String) -> String:
	if GameState.monsters.has(id):
		return "the " + str(GameState.monsters[id]["name"])
	return str(GameState.players.get(id, {}).get("name", id))
