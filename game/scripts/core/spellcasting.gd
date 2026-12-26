class_name Spellcasting
extends RefCounted
## Spells, spell slots, Concentration, long rests and Arcane Recovery (SRD 5.2.1 Spells; the
## Cleric's and the Wizard's Spellcasting; Rules Glossary: Concentration, Long Rest, Short
## Rest). Roadmap 0.8.0 track T2. The spells are data (data/srd/spells.json, docs/DATA.md,
## Spells); this module plays each effect kind, through GameState's intents (`cast`,
## `long_rest`, `prepare`, `end_concentration`, `break_free`, `spell_options`) and the rules'
## hook points (Hooks; docs/ARCHITECTURE.md, "Resolution and hooks"). Install: Hooks.install().
##
## What a caster hero carries (Character.build() and level_up() call this module):
##   cantrips, prepared: spell ids; spellbook (Wizard): spell ids; slots: [left at level 1,
##   2, 3]; concentration: {} or {spell, level, rounds, targets: [ids], cells?, weapon?, dc};
##   arcane_recovery (Wizard): true while unused since the last long rest; can_prepare: the
##   prepared list may change (before the first fight, after a long rest).
## Kept on any hero only once used (absent = default): slot_turn (a slot was expended this
## turn), long_rest_level (the dungeon level of its last long rest), prayer_healed,
## auto_shield (false: never cast Shield for me), revivable, death_round, spell_targets (ids of
## creatures holding an effect of this caster's).
## Kept on any creature once a spell touches it: spell_effects: [{spell, name, by, kind,
## level, rounds (-1: none), until ("", caster_turn_start, caster_turn_end, own_turn_start),
## conc (ends with the caster's Concentration), and the kind's numbers}].
##
## Rules for this module as for any hook provider: dice only through gs.dice (in a fixed
## order: saves and attack rolls as they come, then the damage), never a creature's pos but
## through GameState.move_monster(), an event for whatever the player sees.

const INTENTS := ["cast", "long_rest", "prepare", "end_concentration", "break_free", "spell_options"]
const ORDINALS := ["cantrip", "1st", "2nd", "3rd", "4th", "5th", "6th", "7th", "8th", "9th"]
## The conditions that end Concentration (SRD 5.2.1: Incapacitated; Paralyzed and Unconscious
## include it) and stop casting.
const CANT_ACT := ["incapacitated", "paralyzed", "unconscious"]
const MAX_TARGETS := 12
const AFTER_FIGHT := -1000   # death_round of a hero who died in the last fight (Revivify)


# --- who casts what -----------------------------------------------------------------------------

## The class's spellcasting tables, or null for a hero whose class casts no spells.
static func caster(hero: Dictionary) -> GameData.CasterSpec:
	var cls: GameData.HeroClass = GameData.classes.get(str(hero.get("class_id", "")))
	if cls == null or cls.spellcasting == "":
		return null
	return GameData.caster(cls.id)


static func is_caster(hero: Dictionary) -> bool:
	return caster(hero) != null and hero.has("slots")


## The spellcasting ability ("wis", "int"), or "". A hero whose class casts no spells casts its
## species' spells (a Tiefling's Fiendish Legacy, 0.10.0) with SpeciesTraits.spell_ability().
static func ability(hero: Dictionary) -> String:
	var cls: GameData.HeroClass = GameData.classes.get(str(hero.get("class_id", "")))
	if cls != null and cls.spellcasting != "":
		return cls.spellcasting
	return SpeciesTraits.spell_ability(hero)


static func modifier(hero: Dictionary) -> int:
	var a := ability(hero)
	return Rules.ability_modifier(int(hero["abilities"][a])) if a != "" else 0


## SRD 5.2.1 Spells, Attack Rolls: spellcasting ability modifier + Proficiency Bonus.
static func attack_bonus(hero: Dictionary) -> int:
	if int(hero.get("item_cast", {}).get("bonus", 0)) > 0:
		return int(hero["item_cast"]["bonus"])   # 0.11.0 T2: an item's own (a Spell Scroll, the Circlet of Blasting)
	return modifier(hero) + Rules.proficiency_bonus(int(hero.get("level", 1)))


## SRD 5.2.1 Spells, Saving Throws: 8 + spellcasting ability modifier + Proficiency Bonus.
static func save_dc(hero: Dictionary) -> int:
	if int(hero.get("item_cast", {}).get("dc", 0)) > 0:
		return int(hero["item_cast"]["dc"])   # 0.11.0 T2: an item's own
	return 8 + attack_bonus(hero)


## Slots per spell level the hero's level gives: [level 1, level 2, ...].
static func slots_max(hero: Dictionary) -> Array[int]:
	var c := caster(hero)
	return c.slots_at(int(hero.get("level", 1))) if c != null else ([] as Array[int])


static func slot_left(hero: Dictionary, level: int) -> int:
	var s: Array = hero.get("slots", [])
	return int(s[level - 1]) if level >= 1 and level <= s.size() else 0


## The highest spell level the hero has slots for (0: none).
static func max_spell_level(hero: Dictionary) -> int:
	var c := caster(hero)
	return c.max_spell_level(int(hero.get("level", 1))) if c != null else 0


## The lowest slot level of at least `level` with a slot left, or 0.
static func lowest_slot(hero: Dictionary, level: int) -> int:
	var s: Array = hero.get("slots", [])
	for l in range(maxi(1, level), s.size() + 1):
		if int(s[l - 1]) > 0:
			return l
	return 0


static func knows(hero: Dictionary, id: String) -> bool:
	return str(hero.get("item_cast", {}).get("spell", "")) == id or id in hero.get("cantrips", []) or id in hero.get("prepared", []) or id in SpeciesTraits.cantrips_of(hero) \
		or id in SpeciesTraits.legacy_spells(hero)


## The spells the hero can cast at all, cantrips first then prepared, in their lists' order; a
## Tiefling's Fiendish Legacy cantrip after the class's, its legacy spells after the prepared (0.10.0).
static func known(hero: Dictionary) -> Array:
	var out: Array = []
	for id in hero.get("cantrips", []) + SpeciesTraits.cantrips_of(hero) + hero.get("prepared", []) + SpeciesTraits.legacy_spells(hero):
		if GameData.spell(str(id)) != null and not (str(id) in out):
			out.append(str(id))
	return out


## The spells a Cleric or Wizard of `class_id` may prepare from: the class's level 1+ spells
## (a Wizard's spellbook narrows it for a hero, see pool_of()).
static func class_list(class_id: String, cantrips_only: bool) -> Array:
	var out: Array = []
	for id in GameData.spells:
		var sp: GameData.SpellSpec = GameData.spells[id]
		if class_id in sp.classes and (sp.level == 0) == cantrips_only:
			out.append(id)
	return out


## What `hero` prepares from: its spellbook (Wizard) or its class list (Cleric), spells of a
## level it has slots for.
static func pool_of(hero: Dictionary) -> Array:
	var c := caster(hero)
	if c == null:
		return []
	var top := max_spell_level(hero)
	var from: Array = hero.get("spellbook", []) if c.spellbook > 0 else class_list(c.id, false)
	return from.filter(func(id): return GameData.spell(str(id)) != null and GameData.spell(str(id)).level <= top)


# --- a new hero, levels, the creator's choice -----------------------------------------------

## The spell keys of a new level-1 hero of class `class_id` from its (clamped) choice `ch`:
## the picks the player made (Character.choice keeps "cantrips", "spellbook", "spells"),
## topped up from the class's cantrip_picks and spell_picks. {} for a class without spells.
## The class's own ranged cantrip (its F key) is always among the cantrips.
static func initial_state(class_id: String, ch: Dictionary) -> Dictionary:
	var cls: GameData.HeroClass = GameData.classes.get(class_id)
	var c := GameData.caster(class_id)
	if cls == null or c == null or cls.spellcasting == "":
		return {}
	var kit := Character.kit_of(cls, ch)
	var cantrips: Array = []
	var own := SpeciesTraits.cantrips_of(ch)   # a Tiefling's legacy cantrip: known anyway, so the class picks another (0.10.0)
	if GameData.spell(kit.ranged) != null and not kit.ranged in own:
		cantrips.append(kit.ranged)
	var known := c.cantrips_at(1) + extra_cantrips(class_id, ch)
	var allowed := class_list(class_id, true).filter(func(id): return not id in own)
	_top_up(cantrips, ch.get("cantrips", []), allowed, known)
	_top_up(cantrips, c.cantrip_picks, allowed, known)
	var first: Array = class_list(class_id, false).filter(func(id): return GameData.spell(id).level <= c.max_spell_level(1))
	var out := {"cantrips": cantrips, "slots": c.slots_at(1).duplicate(), "concentration": {}, "can_prepare": true}
	var pool := first
	if c.spellbook > 0:
		var book: Array = []
		_top_up(book, ch.get("spellbook", []), first, c.spellbook)
		_top_up(book, c.spell_picks, first, c.spellbook)
		out["spellbook"] = book
		pool = book
	var prepared: Array = []
	_top_up(prepared, ch.get("spells", []), pool, c.prepared_at(1))
	_top_up(prepared, c.spell_picks, pool, c.prepared_at(1))
	out["prepared"] = prepared
	if c.arcane_recovery_share > 0.0:
		out["arcane_recovery"] = true
	var plain := {}
	for k in out:
		plain[k] = out[k]
	return plain


## Cantrips a Divine Order adds (the Thaumaturge's one more Cleric cantrip, heroes.json
## divine_orders: extra_cantrips; 0.8.0 T3) for a hero or choice `d` of class `class_id`.
static func extra_cantrips(class_id: String, d: Dictionary) -> int:
	var o := Character.order_of(class_id, d)
	return int(GameData.tricks.orders.get(o, {}).get("extra_cantrips", 0)) if o != "" else 0


## Adds the ids of `from` that are in `allowed` and not yet in `list`, until it holds `count`.
static func _top_up(list: Array, from: Variant, allowed: Array, count: int) -> void:
	if typeof(from) != TYPE_ARRAY:
		return
	for v in from.slice(0, MAX_TARGETS * 3):
		if list.size() >= count:
			return
		var id := str(v)
		if id in allowed and not (id in list):
			list.append(id)


## A hand-picked choice's spell parts (Character._clamp_custom): "cantrips" (the class's
## cantrips), "spellbook" (a Wizard's first six level 1 spells), "spells" (the level 1
## spells prepared: from the spellbook for a Wizard). Each part is kept only when every id in
## it is good, at most the table's count.
static func clamp_choice(d: Dictionary, out: Dictionary) -> void:
	var c := GameData.caster(str(out["class"]))
	if c == null:
		return
	var first: Array = class_list(c.id, false).filter(func(id): return GameData.spell(id).level <= c.max_spell_level(1))
	var parts := [["cantrips", class_list(c.id, true), c.cantrips_at(1) + extra_cantrips(c.id, out)]]
	if c.spellbook > 0:
		parts.append(["spellbook", first, c.spellbook])
	for p in parts:
		var picks := _picks(d.get(p[0]), p[1], int(p[2]))
		if not picks.is_empty():
			out[p[0]] = picks
	var pool: Array = first
	if c.spellbook > 0:
		pool = initial_state(c.id, out).get("spellbook", first)
	var spells := _picks(d.get("spells"), pool, c.prepared_at(1))
	if not spells.is_empty():
		out["spells"] = spells


static func _picks(raw: Variant, allowed: Array, count: int) -> Array:
	var out: Array = []
	if typeof(raw) != TYPE_ARRAY or count <= 0:
		return out
	for v in raw.slice(0, MAX_TARGETS * 3):
		if typeof(v) != TYPE_STRING or not (str(v) in allowed) or str(v) in out:
			return []   # a bad entry drops the whole part (the suggested picks stand in)
		if out.size() < count:
			out.append(str(v))
	return out


## Fills in what a caster from an older save lacks (save format 9 and older): the spells it
## would have been built with, full slots for its level, no Concentration.
static func upgrade_hero(h: Dictionary) -> void:
	var c := caster(h)
	if c == null or h.has("slots"):
		return
	var start := initial_state(str(h["class_id"]), h.get("choice", {}) if typeof(h.get("choice")) == TYPE_DICTIONARY else {})
	for k in start:
		h[k] = start[k]
	_grow(h, 1)
	h["slots"] = slots_max(h).duplicate()


## What a level-up brings a caster (Character.level_up()): the new slots (ready), a cantrip at
## the table's count, a Wizard's two spellbook spells, and prepared spells up to the table's
## count, all picked by the class's order. Returns names for the level-up line.
static func level_up(hero: Dictionary, old_level: int) -> Array:
	if not is_caster(hero):
		return []
	return _grow(hero, old_level)


static func _grow(hero: Dictionary, old_level: int) -> Array:
	var c := caster(hero)
	var lv := int(hero.get("level", 1))
	var names: Array = []
	var old_max := c.slots_at(old_level)
	var new_max := c.slots_at(lv)
	var slots: Array = hero.get("slots", []).duplicate()
	while slots.size() < new_max.size():
		slots.append(0)
	for i in new_max.size():
		var add := new_max[i] - (old_max[i] if i < old_max.size() else 0)
		if add > 0:
			slots[i] = int(slots[i]) + add
			if i >= old_max.size() or old_max[i] == 0:
				names.append("%s-level spell slots" % ORDINALS[i + 1])
	hero["slots"] = slots
	var cantrips: Array = hero.get("cantrips", [])
	var before := cantrips.size()
	var own := SpeciesTraits.cantrips_of(hero)
	_top_up(cantrips, c.cantrip_picks, class_list(c.id, true).filter(func(id): return not id in own), c.cantrips_at(lv) + extra_cantrips(c.id, hero))
	for id in cantrips.slice(before):
		names.append(GameData.spell(id).name)
	if c.spellbook > 0 and lv > old_level:
		var book: Array = hero.get("spellbook", [])
		var allowed: Array = class_list(c.id, false).filter(func(id): return GameData.spell(id).level <= c.max_spell_level(lv))
		var want := book.size() + c.spellbook_per_level * (lv - old_level)
		_top_up(book, c.spell_picks, allowed, want)
		hero["spellbook"] = book
	var prepared: Array = hero.get("prepared", [])
	before = prepared.size()
	_top_up(prepared, c.spell_picks, pool_of(hero), c.prepared_at(lv))
	for id in prepared.slice(before):
		names.append(GameData.spell(id).name)
	return names


# --- casting: the check ----------------------------------------------------------------------------

## Can `hero` cast what `intent` asks, now? (pure; the bots and the UI ask too.)
## intent: {spell, level? (slot level), target? (creature or hero id), targets? ([ids]: darts,
## rays, Bless's creatures, Hold Person's Humanoids), point? (Vector2i or [x, y]: a point
## spell's point, the aim of a Cone, Cube or Line from the caster, Misty Step's space), skill?
## (Guidance)}. Returns {ok, why} and, when ok: spell (SpellSpec), slot (0: no slot), cost
## ("action", "bonus" or ""), targets ([ids], in order; darts and rays may repeat), point,
## cells (the area's squares), recast (Spiritual Weapon moved again).
static func plan(gs: Node, hero: Dictionary, intent: Dictionary) -> Dictionary:
	var no := func(why: String) -> Dictionary: return {"ok": false, "why": why}
	var id := str(intent.get("spell", ""))
	if SpeciesTraits.is_breath(id):
		return SpeciesTraits.breath_plan(gs, hero, intent)   # a Dragonborn's Breath Weapon (0.10.0): SpeciesTraits.breathe()
	var sp := GameData.spell(id)
	if sp == null or not knows(hero, id):
		return no.call("%s has no such spell ready." % hero.get("name", "?"))
	if int(hero.get("hp", 0)) <= 0 or hero.get("dead", false):
		return no.call("%s can't cast while down." % hero["name"])
	for cond in CANT_ACT:
		if Conditions.has(hero, cond):
			return no.call("%s is %s and can't cast." % [hero["name"], cond])
	var combat: bool = gs.mode == "combat"
	if combat and gs.current_actor() != hero["id"]:
		return no.call("It isn't %s's turn." % hero["name"])
	if sp.casting == "reaction":
		return no.call("%s is a Reaction: it is cast for %s when an attack would hit them." % [sp.name, hero["name"]])
	if sp.casting == "minutes" and combat:
		return no.call("%s takes 10 minutes to cast: not in the middle of a fight." % sp.name)
	var conc: Dictionary = hero.get("concentration", {})
	var recast: bool = str(sp.effect.get("kind", "")) == "spiritual_weapon" and str(conc.get("spell", "")) == id
	var slot := 0
	var free := false   # a Tiefling's legacy spell cast without a slot, once a long rest (0.10.0)
	var asked = intent.get("level")
	var from_item := str(hero.get("item_cast", {}).get("spell", "")) == id   # 0.11.0 T2: cast from an item (ItemEffects.cast_from): no slot
	if from_item:
		free = true
	elif sp.level > 0 and not recast and SpeciesTraits.free_left(hero, id) and (typeof(asked) not in [TYPE_INT, TYPE_FLOAT] or int(asked) <= sp.level):
		free = true
	elif sp.level > 0 and not recast:
		var want = intent.get("level")
		slot = int(want) if typeof(want) in [TYPE_INT, TYPE_FLOAT] else lowest_slot(hero, sp.level)
		if slot < sp.level or slot_left(hero, slot) <= 0:
			if slot <= 0:
				return no.call("%s has no spell slot left for %s (a long rest brings them back)." % [hero["name"], sp.name])
			return no.call("%s has no %s-level slot left for %s." % [hero["name"], ORDINALS[clampi(slot, 1, 9)], sp.name])
	var cost := ""
	if combat:
		cost = "bonus" if sp.casting == "bonus" else "action"
		if cost == "action" and not hero.get("has_action", true):
			return no.call("%s has already used their action this turn." % hero["name"])
		if cost == "bonus" and not hero.get("has_bonus_action", true):
			return no.call("%s has already used their Bonus Action this turn." % hero["name"])
		if slot > 0 and hero.get("slot_turn", false):
			return no.call("%s has already expended a spell slot this turn (one a turn)." % hero["name"])
	var out := {"ok": true, "why": "", "spell": sp, "slot": slot, "cost": cost, "targets": [], "point": GameState.NO_TILE, "cells": [], "recast": recast}
	if free:
		out["free"] = true
	var cast_level := slot if slot > 0 else (int(hero["item_cast"].get("level", sp.level)) if from_item else sp.level)
	if from_item:
		out["item_level"] = cast_level
	var count := sp.count_at(cast_level)
	var range_sq := _range_squares(sp, hero)
	var hp: Vector2i = hero["pos"]
	var ids := _ids(intent)
	match sp.target:
		"foe":
			if ids.is_empty():
				return no.call("Choose a creature for %s." % sp.name)
			if recast:
				range_sq = int(sp.effect.get("move", 20)) / GameData.heroes.feet_per_square + 1
				hp = conc.get("weapon", hero["pos"])
			var repeats := sp.kind == "auto" or (sp.kind == "attack" and count > 1)
			var picked: Array = []
			for mid in ids:
				if not gs.monsters.has(mid):
					return no.call("There is nothing there to aim %s at." % sp.name)
				var m: Dictionary = gs.monsters[mid]
				if Rules.squares_between(hp, m["pos"]) > range_sq:
					return no.call("The %s is out of reach of %s (%d ft)." % [m["name"], sp.name, range_sq * GameData.heroes.feet_per_square])
				if not gs.can_see(hero["pos"], m["pos"]):
					return no.call("%s can't see the %s from here." % [hero["name"], m["name"]])
				if sp.creature_type != "" and str(m.get("type", sp.creature_type)) != sp.creature_type:
					return no.call("%s works only on a %s; the %s isn't one." % [sp.name, sp.creature_type.capitalize(), m["name"]])
				if repeats or not (mid in picked):
					picked.append(mid)
			if repeats:
				while picked.size() < count:
					picked.append(picked[0])
			elif sp.kind == "attack":
				count = 1
			out["targets"] = picked.slice(0, count)
		"ally", "dying", "dead":
			if ids.is_empty():
				ids = [str(hero["id"])] if sp.target == "ally" else []
			if ids.is_empty():
				return no.call("Choose who %s is for." % sp.name)
			var picked: Array = []
			for hid in ids:
				if not gs.players.has(hid):
					return no.call("%s works on the party's own." % sp.name)
				var h: Dictionary = gs.players[hid]
				var why := _ally_problem(gs, hero, h, sp)
				if why != "":
					return no.call(why)
				if Rules.squares_between(hero["pos"], h["pos"]) > range_sq:
					return no.call("%s is out of reach of %s (%d ft)." % [h["name"], sp.name, range_sq * GameData.heroes.feet_per_square])
				if hid != hero["id"] and not gs.can_see(hero["pos"], h["pos"]):
					return no.call("%s can't see %s from here." % [hero["name"], h["name"]])
				if not (hid in picked):
					picked.append(hid)
			out["targets"] = picked.slice(0, count)
		"self":
			out["targets"] = [str(hero["id"])]
			if not sp.area.is_empty():
				out["cells"] = area_cells(gs, sp, hero["pos"], hero["pos"])
		"point", "self_area", "space":
			var p := _tile(intent.get("point", intent.get("at")))
			if p == GameState.NO_TILE:
				return no.call("Choose where %s goes." % sp.name)
			if sp.target == "self_area":
				if p == hero["pos"]:
					return no.call("Choose which way %s goes." % sp.name)
			else:
				if Rules.squares_between(hero["pos"], p) > range_sq:
					return no.call("That is out of reach of %s (%d ft)." % [sp.name, range_sq * GameData.heroes.feet_per_square])
				if p != hero["pos"] and not gs.can_see(hero["pos"], p):
					return no.call("%s can't see that spot." % hero["name"])
				if gs.dungeon == null or not gs.dungeon.is_transparent(p):
					return no.call("%s needs open floor." % sp.name)
			if sp.target == "space":
				if p == hero["pos"] or not gs.dungeon.is_open_floor(p) or gs.monster_at(p) != "" or gs.player_at(p) != "":
					return no.call("%s needs an empty square you can see." % sp.name)
			else:
				out["cells"] = area_cells(gs, sp, hero["pos"], p)
			out["point"] = p
	return out


## Why `h` can't be the target of `sp` from `hero`, or "".
static func _ally_problem(_gs: Node, hero: Dictionary, h: Dictionary, sp: GameData.SpellSpec) -> String:
	match sp.target:
		"dying":
			if h.get("dead", false) or int(h["hp"]) > 0 or h.get("stable", false):
				return "%s works on someone dying (at 0 HP and not stable)." % sp.name
			return ""
		"dead":
			if not h.get("dead", false) or not h.get("revivable", false):
				return "%s brings back someone who died within the last minute." % sp.name
			return ""
	if h.get("dead", false):
		return "%s is beyond %s." % [h["name"], sp.name]
	if sp.kind != "heal" and int(h["hp"]) <= 0:
		return "%s is down: %s can't help them now." % [h["name"], sp.name]
	if sp.unarmored and Character.kit(h).armor != "":
		return "%s works only on someone wearing no armor." % sp.name
	if sp.effect.get("kind", "") == "once_per_long_rest" and h.get("prayer_healed", false):
		return "%s has had %s since their last long rest." % [h["name"], sp.name]
	if sp.effect.get("kind", "") == "light" and h["id"] != hero["id"]:
		return "%s goes on something you carry." % sp.name
	return ""


## The spell's reach in squares (Spare the Dying's grows with the caster's level; touch: 1).
static func _range_squares(sp: GameData.SpellSpec, hero: Dictionary) -> int:
	var ft := sp.range_at(int(hero.get("level", 1)))
	return maxi(1, ft / GameData.heroes.feet_per_square) if ft > 0 else 0


## The squares of `sp`'s area cast by a creature at `caster` aimed at `point` (the shared
## Rules.spell_area(), the same one the area previews draw; sizes in squares).
static func area_cells(gs: Node, sp: GameData.SpellSpec, caster_pos: Vector2i, point: Vector2i) -> Array[Vector2i]:
	if sp.area.is_empty():
		return [] as Array[Vector2i]
	var ft := GameData.heroes.feet_per_square
	var d := {"area": {"shape": str(sp.area["shape"]), "size_tiles": maxi(1, int(sp.area["size"]) / ft)},
		"target": "point" if sp.target == "point" else "self"}
	return Rules.spell_area(d, caster_pos, point, gs.dungeon)


static func _ids(intent: Dictionary) -> Array:
	var out: Array = []
	var many = intent.get("targets")
	if typeof(many) == TYPE_ARRAY:
		for v in many.slice(0, MAX_TARGETS):
			if typeof(v) == TYPE_STRING:
				out.append(str(v))
	if out.is_empty() and typeof(intent.get("target")) == TYPE_STRING:
		out.append(str(intent["target"]))
	return out


## A tile from a Vector2i, [x, y] or {x, y}; NO_TILE for anything else.
static func _tile(v: Variant) -> Vector2i:
	if typeof(v) == TYPE_VECTOR2I:
		return v
	if typeof(v) == TYPE_ARRAY and v.size() == 2 and typeof(v[0]) in [TYPE_INT, TYPE_FLOAT] and typeof(v[1]) in [TYPE_INT, TYPE_FLOAT]:
		return Vector2i(int(v[0]), int(v[1]))
	if typeof(v) == TYPE_DICTIONARY and typeof(v.get("x")) in [TYPE_INT, TYPE_FLOAT] and typeof(v.get("y")) in [TYPE_INT, TYPE_FLOAT]:
		return Vector2i(int(v["x"]), int(v["y"]))
	return GameState.NO_TILE


# --- intents ----------------------------------------------------------------------------------------

## GameState.handle_intent() hands every spell intent here (the sender owns the hero).
static func intent(gs: Node, hero: Dictionary, kind: String, i: Dictionary) -> void:
	match kind:
		"cast":
			cast(gs, hero, i)
		"long_rest":
			long_rest(gs, hero)
		"prepare":
			prepare(gs, hero, i)
		"end_concentration":
			if not hero.get("concentration", {}).is_empty():
				end_concentration(gs, hero, "lets it go")
		"break_free":
			break_free(gs, hero)
		"spell_options":
			if typeof(i.get("auto_shield")) == TYPE_BOOL:
				hero["auto_shield"] = bool(i["auto_shield"])
				gs.add_log("system", "%s will %scast Shield when an attack would hit them." % [hero["name"], "" if hero["auto_shield"] else "not "])


## {type: "cast", actor, spell, level?, target?, targets?, point?, skill?}: casts a spell (plan()
## says what is allowed). In a fight: on the hero's turn, with its action or Bonus Action as the
## spell says, one slot a turn; outside a fight it costs no action, and a hostile spell opens the
## fight as a blow does.
static func cast(gs: Node, hero: Dictionary, i: Dictionary) -> void:
	if SpeciesTraits.is_breath(str(i.get("spell", ""))):
		SpeciesTraits.breathe(gs, hero, i)
		return
	var p := plan(gs, hero, i)
	if not p["ok"]:
		gs.add_log("system", p["why"])
		return
	var sp: GameData.SpellSpec = p["spell"]
	var slot := int(p["slot"])
	match str(p["cost"]):
		"action":
			hero["has_action"] = false
			hero["attacks_left"] = 0
		"bonus":
			hero["has_bonus_action"] = false
	if slot > 0:
		hero["slots"][slot - 1] = int(hero["slots"][slot - 1]) - 1
		if gs.mode == "combat":
			hero["slot_turn"] = true
	if p.get("free", false) and not p.has("item_level"):
		SpeciesTraits.spend_free(hero, sp.id)
	var level := slot if slot > 0 else int(p.get("item_level", sp.level))
	if sp.concentration and not p["recast"]:
		start_concentration(gs, hero, sp, level)
	var ev := {"actor": hero["id"], "spell": sp.id, "name": sp.name, "level": level, "slot": slot, "slots": hero.get("slots", []).duplicate(),
		"targets": p["targets"].duplicate(), "from": hero["pos"]}
	if p["point"] != GameState.NO_TILE:
		ev["point"] = p["point"]
	if not p["cells"].is_empty():
		ev["cells"] = p["cells"].duplicate()
	if p["recast"]:
		ev["recast"] = true
	gs._emit("spell_cast", ev)
	var how := "" if slot == 0 else " (a %s-level slot; %d left)" % [ORDINALS[slot], slot_left(hero, slot)]
	if p.get("free", false):
		how = " (its Fiendish Legacy: no slot, once a long rest)"
	if p.has("item_level"):
		how = " (from %s)" % str(hero["item_cast"].get("name", "an item"))
	if p["recast"]:
		how = " (moving it, a Bonus Action)"
	gs.add_log("combat" if gs.mode == "combat" else "system", "%s casts %s%s." % [hero["name"], sp.name, how])
	var touched := _resolve(gs, hero, sp, level, p, i)
	# hostile magic wakes what it touched and, outside a fight, starts one
	for mid in touched:
		if gs.monsters.has(mid):
			gs._wake(mid, "is struck by magic")
	gs._update_awareness()
	gs._check_party_fallen()
	if gs.mode == "combat" and gs.current_actor() == hero["id"]:
		gs._maybe_auto_end(hero)


## What the spell does; returns the creatures it struck (to wake them).
static func _resolve(gs: Node, hero: Dictionary, sp: GameData.SpellSpec, level: int, p: Dictionary, i: Dictionary) -> Array:
	var touched: Array = []
	var ek := str(sp.effect.get("kind", ""))
	match sp.kind:
		"attack":
			if ek == "spiritual_weapon":
				var mid: String = p["targets"][0]
				_place_weapon(gs, hero, gs.monsters[mid]["pos"])
			for mid in p["targets"]:
				if not gs.monsters.has(mid):
					continue   # felled by an earlier ray
				touched.append(mid)
				var r := spell_attack(gs, hero, sp, gs.monsters[mid], level)
				if r["hit"] and gs.monsters.has(mid):
					_rider(gs, hero, sp, gs.monsters[mid], level)
		"auto":
			for mid in p["targets"]:
				if gs.monsters.has(mid):
					touched.append(mid)
					_dart(gs, hero, sp, gs.monsters[mid])
		"save":
			touched = _save_spell(gs, hero, sp, level, p)
		"heal":
			for hid in p["targets"]:
				var h: Dictionary = gs.players[hid]
				var dice := _dice(sp.heal, sp.upcast_heal, level - sp.level, modifier(hero) if sp.heal_mod else 0)
				var rolled := maxi(0, int(gs.dice.roll(dice)["total"]))
				var gained := Resolve.heal(gs, h, rolled, str(hero["id"]), sp.name, sp.id, {"spell": true, "slot": int(p["slot"]), "dice": dice})
				gs.add_log("roll", "%s regains %d HP from %s (%s = %d; %d/%d)." % [h["name"], gained, sp.name, dice, rolled, h["hp"], h["max_hp"]])
				if ek == "once_per_long_rest":
					h["prayer_healed"] = true
		"effect":
			_effect_spell(gs, hero, sp, level, p, i)
	return touched


## A spell attack roll (SRD 5.2.1 Spells, Attack Rolls) at creature `m`: d20 + attack_bonus()
## against its AC through Resolve's pipeline (the "d20" hook; a ranged spell attack has
## Disadvantage with an awake foe within 5 feet, a melee one doesn't), the damage dice with the
## upcast, doubled on a Critical Hit, the "attack_hit" hook's extra damage, the target's
## resistances; a cantrip that misses still deals half with Potent Cantrip (SRD 5.2.1 Evoker),
## no rider. Emits ranged_attack (spell: true; melee: true for a touch). Returns {hit, crit, damage}.
static func spell_attack(gs: Node, hero: Dictionary, sp: GameData.SpellSpec, m: Dictionary, level: int) -> Dictionary:
	var reasons: Array = []
	if sp.attack == "ranged" and gs.foe_within_5ft(hero["pos"]) != "":
		reasons.append("a foe within 5 ft")
	var from: Vector2i = hero["pos"]
	if sp.effect.get("kind", "") == "spiritual_weapon":
		from = hero.get("concentration", {}).get("weapon", from)
	var test := Resolve.attack_test(gs, hero, m, "spell", {"disadvantage": reasons, "from": from})
	var bonus := attack_bonus(hero)
	var r := Resolve.roll_attack(gs, bonus, int(m["ac"]), test, Character.is_lucky(hero), 20)
	var dice := _damage_dice(hero, sp, level)
	var dmg := 0
	var potent := false
	var extra := Resolve.NO_EXTRA
	var d := Resolve.NO_ADJUST
	if r["hit"]:
		dmg = Rules.damage(gs.dice, dice, r["crit"])
		extra = Resolve.extra_damage(gs, hero, m, "spell", r, sp.id)
		dmg += int(extra["total"])
	elif sp.level == 0 and Character.has_feature(hero, "potent_cantrip"):
		@warning_ignore("integer_division")
		dmg = Rules.damage(gs.dice, dice) / 2
		potent = true
	if r["hit"] or potent:
		d = Resolve.adjust_damage(gs, m, dmg, sp.damage_type, hero)
		dmg = int(d["amount"])
	var how := Resolve.mode_words(test)
	var rolled := "rolled %s, keeping %d" % [str(r["rolls"]), r["natural"]] if int(test["mode"]) != 0 else "rolled %d" % r["natural"]
	var adjusted := (" (%s)" % d["adjust"]) if d["adjust"] != "" else ""
	if r["hit"]:
		gs.add_log("combat", "%s's %s %s the %s%s: %d %s damage%s%s (%s, total %d vs AC %d)." % [hero["name"], sp.name, "CRITS" if r["crit"] else "hits",
			m["name"], how, dmg, sp.damage_type, Resolve.extra_words(extra), adjusted, rolled, r["total"], r["ac"]])
	elif potent:
		gs.add_log("combat", "%s's %s misses the %s%s, but still sears it: %d %s damage%s (Potent Cantrip; %s, total %d vs AC %d)." % [hero["name"], sp.name,
			m["name"], how, dmg, sp.damage_type, adjusted, rolled, r["total"], r["ac"]])
	else:
		gs.add_log("combat", "%s's %s misses the %s%s (%s, total %d vs AC %d)." % [hero["name"], sp.name, m["name"], how, rolled, r["total"], r["ac"]])
	var ev := {"attacker": hero["id"], "target": m["id"], "from": from, "to": m["pos"], "hit": r["hit"], "crit": r["crit"],
		"damage": dmg, "natural": r["natural"], "rolls": r["rolls"], "mode": int(test["mode"]), "reasons": (test["disadvantage"] + test["advantage"]).duplicate(),
		"with": sp.id, "spell": true, "sneak_attack": 0, "lucky": r["rerolled"], "potent": potent,
		"bonus": bonus + int(test["flat"]), "total": r["total"], "ac": int(r["ac"]), "why": Resolve.why_with("%+d spell attack" % bonus, test)}
	if sp.attack == "melee":
		ev["melee"] = true
	if d["adjust"] != "":
		ev["adjust"] = d["adjust"]
	gs._emit("ranged_attack", ev)
	if r["hit"] or potent:
		Resolve.take_damage(gs, m, dmg, sp.damage_type, hero, r["crit"])
	gs._monster_fell_check(m)
	Resolve.after_attack(gs, hero, m, "spell", r, dmg, sp.id)
	return {"hit": bool(r["hit"]), "crit": bool(r["crit"]), "damage": dmg}


## The damage dice of `sp` cast at `level` by `hero`: a cantrip's by the hero's level, a
## spell's with its upcast dice per slot level above its own, plus the spellcasting modifier
## where the spell adds it (Spiritual Weapon).
static func _damage_dice(hero: Dictionary, sp: GameData.SpellSpec, level: int) -> String:
	var base := sp.damage_at(int(hero.get("level", 1))) if sp.level == 0 else sp.damage
	return _dice(base, sp.upcast_damage, level - sp.level if sp.level > 0 else 0, modifier(hero) if sp.damage_mod else 0)


## base + `times` x add (same die: "4d6" + 1 x "1d6" = "5d6") + `flat`.
static func _dice(base: String, add: String, times: int, flat: int = 0) -> String:
	var b := Dice.parse(base)
	if b.is_empty():
		return base
	var count := int(b["count"])
	var mod := int(b["modifier"]) + flat
	if add != "" and times > 0:
		var a := Dice.parse(add)
		if not a.is_empty() and int(a["sides"]) == int(b["sides"]):
			count += int(a["count"]) * times
			mod += int(a["modifier"]) * times
	return "%dd%d%s" % [count, int(b["sides"]), ("%+d" % mod) if mod != 0 else ""]


## A Magic Missile dart: it hits, 1d4 + 1 Force (each dart rolled on its own).
static func _dart(gs: Node, hero: Dictionary, sp: GameData.SpellSpec, m: Dictionary) -> void:
	var dmg := Rules.damage(gs.dice, sp.damage)
	var d := Resolve.adjust_damage(gs, m, dmg, sp.damage_type, hero)
	dmg = int(d["amount"])
	var ev := {"attacker": hero["id"], "target": m["id"], "from": hero["pos"], "to": m["pos"], "damage": dmg, "with": sp.id, "damage_type": sp.damage_type}
	if d["adjust"] != "":
		ev["adjust"] = d["adjust"]
	gs._emit("spell_hit", ev)
	gs.add_log("combat", "A dart of %s strikes the %s: %d %s damage%s." % [sp.name, m["name"], dmg, sp.damage_type, (" (%s)" % d["adjust"]) if d["adjust"] != "" else ""])
	Resolve.take_damage(gs, m, dmg, sp.damage_type, hero)
	gs._monster_fell_check(m)


## What a spell attack does on a hit besides damage (its effect kind).
static func _rider(gs: Node, hero: Dictionary, sp: GameData.SpellSpec, m: Dictionary, level: int) -> void:
	match str(sp.effect.get("kind", "")):
		"slow":
			add_effect(gs, m, _effect(sp, hero, level, {"until": sp.effect["until"], "feet": int(sp.effect["feet"])}))
		"no_reactions":
			m["has_reaction"] = false   # back at the start of its turn, as every creature's
			gs.add_log("combat", "The %s is jolted: no opportunity attacks until its turn." % m["name"])
		"advantage_against":
			add_effect(gs, m, _effect(sp, hero, level, {"until": sp.effect["until"]}))
		"condition":
			_add_condition_effect(gs, hero, sp, m, level, {"until": str(sp.effect.get("until", ""))})


## A saving-throw spell: the creatures it reaches (its targets, or every creature in its
## area; foes_only: only creatures, never heroes) each save against the caster's DC; the
## damage is rolled once for all of them (SRD 5.2.1 Playing the Game, Damage Rolls), half on a
## success where the spell says so; then its effect on a failure. Returns the creatures touched.
static func _save_spell(gs: Node, hero: Dictionary, sp: GameData.SpellSpec, level: int, p: Dictionary) -> Array:
	var ek := str(sp.effect.get("kind", ""))
	var who: Array = []   # [id, is_hero]
	if not p["cells"].is_empty():
		for c in p["cells"]:
			var mid: String = gs.monster_at(c)
			if mid != "":
				who.append(mid)
			var hid: String = gs.player_at(c)
			if hid != "" and not sp.foes_only and not (ek == "spirit_guardians"):
				who.append(hid)
	else:
		who = p["targets"].duplicate()
	var dc := save_dc(hero)
	var conc: Dictionary = hero.get("concentration", {})
	if ek == "spirit_guardians":
		conc["dc"] = dc
	elif ek == "web":
		conc["cells"] = p["cells"].duplicate()
		conc["dc"] = dc
	var dice := _damage_dice(hero, sp, level) if sp.damage != "" else ""
	var rolled := Rules.damage(gs.dice, dice) if dice != "" and not who.is_empty() else 0
	var touched: Array = []
	for cid in who:
		var cr: Dictionary = gs.monsters.get(cid, gs.players.get(cid, {}))
		if cr.is_empty() or (gs.players.has(cid) and int(cr["hp"]) <= 0):
			continue   # a hero already down: creatures here never strike the fallen either
		if gs.monsters.has(cid):
			touched.append(cid)
		saving_throw_vs(gs, hero, sp, cr, level, dc, rolled, p)
	return touched


## One creature's save against `sp` (and the damage `rolled` for all, adjusted for it), then
## the spell's effect on a failure. Emits save (actor: the creature; by: the caster).
static func saving_throw_vs(gs: Node, hero: Dictionary, sp: GameData.SpellSpec, cr: Dictionary, level: int, dc: int, rolled: int, p: Dictionary = {}) -> Dictionary:
	var ek := str(sp.effect.get("kind", ""))
	var is_hero: bool = gs.players.has(cr.get("id", ""))
	var r: Dictionary
	var immune: bool = ek == "sleep" and (str(sp.effect.get("immune_condition", "")) in cr.get("condition_immunities", []) or _never_sleeps(cr))
	if immune:
		r = {"natural": 0, "rolls": [], "modifier": 0, "total": 0, "success": true, "mode": 0, "auto_fail": ""}
	else:
		r = Resolve.saving_throw(gs, cr, sp.save, dc, {"source": hero, "with": sp.id})
	var dmg := 0
	var d := {"amount": 0, "adjust": ""}
	if rolled > 0 and (not r["success"] or sp.half):
		@warning_ignore("integer_division")
		dmg = rolled if not r["success"] else rolled / 2
		d = Resolve.adjust_damage(gs, cr, dmg, sp.damage_type, hero)
		dmg = int(d["amount"])
	var name_ := ("the %s" % cr["name"]) if not is_hero else str(cr["name"])
	var save_name: String = Rules.ABILITY_NAMES.get(sp.save, sp.save)
	var nums := "%s save%s %d%+d = %d vs DC %d" % [save_name, Resolve.save_words(r), r["natural"], int(r["modifier"]), r["total"], dc]
	if immune:
		nums = "it never sleeps"
	var outcome := ""
	if sp.damage != "":
		outcome = ": %d %s damage%s" % [dmg, sp.damage_type, (" (%s)" % d["adjust"]) if d["adjust"] != "" else ""]
	gs.add_log("combat", "%s %s %s%s (%s)." % [sp.name, "catches" if not r["success"] else "washes over", name_, outcome if (dmg > 0 or not r["success"]) else ", no harm", nums])
	var ev := {"actor": cr["id"], "by": hero["id"], "from": hero["pos"], "to": cr["pos"], "ability": sp.save, "dc": dc,
		"natural": r["natural"], "modifier": int(r["modifier"]), "total": r["total"], "success": r["success"], "damage": dmg, "with": sp.id}
	if not is_hero:
		ev["actor_key"] = cr.get("key", "")
	Resolve.add_save_keys(ev, r, d)
	gs._emit("save", ev)
	if dmg > 0:
		Resolve.take_damage(gs, cr, dmg, sp.damage_type, hero)
	if not is_hero:
		gs._monster_fell_check(cr)
		if not gs.monsters.has(cr.get("id", "")):
			return r
	elif int(cr["hp"]) <= 0:
		return r
	if not r["success"]:
		match ek:
			"push":
				_push(gs, hero["pos"], cr, int(sp.effect["feet"]))
			"condition":
				_add_condition_effect(gs, hero, sp, cr, level, {"repeat": str(sp.effect.get("repeat", "")), "dc": dc, "save": sp.save, "conc": sp.concentration})
			"sleep":
				_add_condition_effect(gs, hero, sp, cr, level, {"condition": str(sp.effect["first"]), "stage": 1, "dc": dc, "save": sp.save, "conc": true})
			"web":
				_add_condition_effect(gs, hero, sp, cr, level, {"condition": str(sp.effect["condition"]), "dc": dc, "conc": true})
	return r


## Creatures that don't sleep (SRD 5.2.1 Sleep: such as elves): a hero of a species whose data
## says so (Elf: Trance), until creature data marks others.
static func _never_sleeps(cr: Dictionary) -> bool:
	return str(cr.get("species", "")) == "elf"


## Pushes a creature `feet` straight away from `from` (8 directions), square by square, until a
## wall, a closed door or another creature stops it (SRD 5.2.1 Thunderwave; Emberdeep's grid).
static func _push(gs: Node, from: Vector2i, cr: Dictionary, feet: int) -> void:
	var start: Vector2i = cr["pos"]
	var d := Vector2i(signi(start.x - from.x), signi(start.y - from.y))
	if d == Vector2i.ZERO:
		return
	var at := start
	for k in feet / GameData.heroes.feet_per_square:
		var next := at + d
		if not gs.dungeon.is_open_floor(next) or gs.monster_at(next) != "" or gs.player_at(next) != "":
			break
		at = next
	if at == start:
		return
	if gs.players.has(cr["id"]):
		cr["pos"] = at
		gs._emit("moved", {"actor": cr["id"], "from": start, "to": at, "pushed": true})
	else:
		gs.move_monster(str(cr["id"]), at)
		gs._emit("moved", {"actor": cr["id"], "from": start, "to": at, "pushed": true})
	gs.add_log("combat", "%s%s is hurled back %d ft." % ["The " if gs.monsters.has(cr["id"]) else "", cr["name"], Rules.squares_between(start, at) * GameData.heroes.feet_per_square])


## Spells of kind "effect" (no damage, no healing).
static func _effect_spell(gs: Node, hero: Dictionary, sp: GameData.SpellSpec, level: int, p: Dictionary, i: Dictionary) -> void:
	var e := sp.effect
	match str(e.get("kind", "")):
		"d20_bonus":
			var skill := ""
			if e.get("skill", false):
				skill = str(i.get("skill", "perception"))
				if GameData.skill(skill) == null:
					skill = "perception"
			for hid in p["targets"]:
				add_effect(gs, gs.players[hid], _effect(sp, hero, level, {"dice": str(e["dice"]), "on": e["on"].duplicate(), "skill": skill, "conc": sp.concentration}))
		"ac_bonus":
			for hid in p["targets"]:
				add_effect(gs, gs.players[hid], _effect(sp, hero, level, {"amount": int(e["amount"]), "conc": sp.concentration, "until": str(e.get("until", ""))}))
		"base_ac":
			for hid in p["targets"]:
				var h: Dictionary = gs.players[hid]
				var unarmored := GameData.heroes.unarmored_ac + Rules.ability_modifier(int(h["abilities"]["dex"]))
				var with_spell := int(e["base"]) + Rules.ability_modifier(int(h["abilities"]["dex"]))
				add_effect(gs, h, _effect(sp, hero, level, {"ac": maxi(0, with_spell - unarmored), "rounds": sp.duration}))
		"hp_bonus":
			for hid in p["targets"]:
				var amount := int(e["amount"]) + int(e["per_level"]) * maxi(0, level - sp.level)
				add_effect(gs, gs.players[hid], _effect(sp, hero, level, {"hp": amount, "rounds": sp.duration}))
		"end_condition":
			for hid in p["targets"]:
				var h: Dictionary = gs.players[hid]
				var ended := ""
				for c in e["conditions"]:
					if Conditions.has(h, str(c)):
						ended = str(c)
						break
				if ended == "":
					gs.add_log("system", "%s has nothing %s can cure." % [h["name"], sp.name])
					continue
				_end_condition_everywhere(gs, h, ended)
				gs.add_log("combat", "%s is no longer %s." % [h["name"], ended])
		"stabilize":
			for hid in p["targets"]:
				var h: Dictionary = gs.players[hid]
				h["stable"] = true
				gs.add_log("combat", "%s is stable." % h["name"])
				gs._emit("stabilized", {"actor": hid, "by": hero["id"], "with": sp.id})
			if gs.mode == "explore":
				gs._recover_stable_heroes()
		"revive":
			for hid in p["targets"]:
				var h: Dictionary = gs.players[hid]
				h["dead"] = false
				h["revivable"] = false
				h.erase("death_round")
				gs._revive(h, int(e["hp"]))
				gs.add_log("combat", "%s draws breath again with %d HP." % [h["name"], h["hp"]])
		"light":
			for hid in p["targets"]:
				add_effect(gs, gs.players[hid], _effect(sp, hero, level, {"rounds": sp.duration, "feet": int(e["bright"]) + int(e["dim"]), "bright": int(e["bright"])}))
		"teleport":
			var from: Vector2i = hero["pos"]
			var to: Vector2i = p["point"]
			hero["pos"] = to
			gs._emit("teleported", {"actor": hero["id"], "from": from, "to": to, "with": sp.id})
			gs.add_log("combat" if gs.mode == "combat" else "system", "%s steps through silver mist and reappears %d ft away." % [hero["name"], Rules.squares_between(from, to) * GameData.heroes.feet_per_square])
			gs._pick_up_items(hero)
			gs._notice_passively(hero)


## Spiritual Weapon's force goes to the free square next to `near` closest to where it was (the
## caster at first), so it stands within 5 feet of its target.
static func _place_weapon(gs: Node, hero: Dictionary, near: Vector2i) -> void:
	var conc: Dictionary = hero.get("concentration", {})
	var was: Vector2i = conc.get("weapon", hero["pos"])
	var best := near
	var best_d := 1 << 30
	for dy in [-1, 0, 1]:
		for dx in [-1, 0, 1]:
			var q: Vector2i = near + Vector2i(dx, dy)
			if q == near or not gs.dungeon.is_open_floor(q) or gs.monster_at(q) != "":
				continue
			var dd := Rules.squares_between(was, q) * 100 + absi(q.y - was.y) * 10 + absi(q.x - was.x)
			if dd < best_d:
				best_d = dd
				best = q
	conc["weapon"] = best
	gs._emit("spirit_weapon", {"actor": hero["id"], "from": was, "to": best})


# --- spell effects on creatures ------------------------------------------------------------------

static func _effect(sp: GameData.SpellSpec, hero: Dictionary, level: int, extra: Dictionary) -> Dictionary:
	var e := {"spell": sp.id, "name": sp.name, "by": str(hero["id"]), "kind": str(sp.effect.get("kind", "")), "level": level, "rounds": -1, "until": "", "conc": false}
	e.merge(extra, true)
	if str(e["until"]) == "caster_turn_end":
		e["fresh"] = true   # it lasts through the end of the caster's next turn, not this one
	return e


static func effects_of(cr: Dictionary) -> Array:
	return cr.get("spell_effects", [])


## The effect of spell `spell` on the creature, or {}.
static func effect_of(cr: Dictionary, spell: String) -> Dictionary:
	for e in cr.get("spell_effects", []):
		if str(e["spell"]) == spell:
			return e
	return {}


## Puts an effect on a creature (replacing the same spell's: SRD 5.2.1 Combining Spell Effects;
## for Aid the higher bonus stays), with what it changes now (AC, HP), and remembers on the
## caster whom it touched. Emits spell_effect {actor, spell, by, on: true}.
static func add_effect(gs: Node, cr: Dictionary, e: Dictionary) -> void:
	var old := effect_of(cr, str(e["spell"]))
	if not old.is_empty():
		if int(old.get("hp", 0)) > int(e.get("hp", 0)) and e.has("hp"):
			return   # a stronger Aid already holds
		end_effect(gs, cr, old, "")
	if not cr.has("spell_effects"):
		cr["spell_effects"] = []
	cr["spell_effects"].append(e)
	if int(e.get("ac", 0)) != 0:
		cr["ac"] = int(cr["ac"]) + int(e["ac"])
	if int(e.get("hp", 0)) != 0:
		cr["max_hp"] = int(cr["max_hp"]) + int(e["hp"])
		if int(cr["hp"]) > 0:
			cr["hp"] = int(cr["hp"]) + int(e["hp"])
	var caster: Dictionary = gs.players.get(str(e["by"]), {})
	if not caster.is_empty():
		var list: Array = caster.get("spell_targets", [])
		if not (str(cr["id"]) in list):
			list.append(str(cr["id"]))
		caster["spell_targets"] = list
		if bool(e.get("conc", false)) and not caster.get("concentration", {}).is_empty():
			var t: Array = caster["concentration"].get("targets", [])
			if not (str(cr["id"]) in t):
				t.append(str(cr["id"]))
			caster["concentration"]["targets"] = t
	gs._emit("spell_effect", {"actor": cr["id"], "spell": e["spell"], "by": e["by"], "on": true})


## An effect that puts a condition on a creature (Hold Person: Paralyzed; Sleep: Incapacitated,
## then Unconscious; Web: Restrained; Ray of Sickness: Poisoned) through the Conditions API.
static func _add_condition_effect(gs: Node, hero: Dictionary, sp: GameData.SpellSpec, cr: Dictionary, level: int, extra: Dictionary) -> void:
	var cond := str(extra.get("condition", sp.effect.get("condition", "")))
	var e := _effect(sp, hero, level, extra)
	e["kind"] = "sleep" if sp.effect.get("kind", "") == "sleep" else "condition"
	e["condition"] = cond
	# this module ends it, with the effect (a repeated save, the caster's turn, Concentration):
	# the conditions engine's own clock is not asked to (no save, no turn-based duration)
	var until := "concentration" if bool(e.get("conc", false)) else "permanent"
	if not Conditions.apply(gs, cr, cond, _source(hero, sp), {"until": until, "owner": str(hero["id"])}):
		return   # immune (the engine says so)
	add_effect(gs, cr, e)


## The source a spell's condition names: the caster (so Concentration's end finds it) and the spell.
static func _source(hero: Dictionary, sp: GameData.SpellSpec) -> Dictionary:
	return {"id": str(hero["id"]), "name": sp.name, "spell": sp.id}


## Ends an effect: what it changed comes back (AC, the HP maximum), its condition goes.
## Emits spell_effect {on: false}.
static func end_effect(gs: Node, cr: Dictionary, e: Dictionary, why: String = "") -> void:
	var list: Array = cr.get("spell_effects", [])
	var i := list.find(e)
	if i < 0:
		return
	list.remove_at(i)
	if list.is_empty():
		cr.erase("spell_effects")
	if int(e.get("ac", 0)) != 0:
		cr["ac"] = int(cr["ac"]) - int(e["ac"])
	if int(e.get("hp", 0)) != 0:
		cr["max_hp"] = maxi(1, int(cr["max_hp"]) - int(e["hp"]))
		cr["hp"] = mini(int(cr["hp"]), int(cr["max_hp"]))
	if str(e.get("condition", "")) != "":
		Conditions.remove(gs, cr, str(e["condition"]), str(e["by"]))
	var caster: Dictionary = gs.players.get(str(e["by"]), {})
	if not caster.is_empty() and not caster.get("concentration", {}).is_empty() and bool(e.get("conc", false)):
		var t: Array = caster["concentration"].get("targets", [])
		t.erase(str(cr["id"]))
		if t.is_empty() and _ends_with_targets(str(caster["concentration"]["spell"])):
			end_concentration(gs, caster, "")
	gs._emit("spell_effect", {"actor": cr["id"], "spell": e["spell"], "by": e["by"], "on": false})
	if why != "":
		gs.add_log("combat" if gs.mode == "combat" else "system", "%s on %s%s %s." % [e["name"], "the " if gs.monsters.has(cr["id"]) else "", cr["name"], why])


## A Concentration spell that is nothing but its targets ends when the last one is free (Hold
## Person, Sleep, Bless...); one with an area or a force of its own goes on.
static func _ends_with_targets(spell_id: String) -> bool:
	var sp := GameData.spell(spell_id)
	return sp != null and sp.area.is_empty() and sp.effect.get("kind", "") != "spiritual_weapon"


## Ends every effect that holds condition `cond` on the creature, and the condition itself
## (Lesser Restoration).
static func _end_condition_everywhere(gs: Node, cr: Dictionary, cond: String) -> void:
	for e in effects_of(cr).duplicate():
		if str(e.get("condition", "")) == cond:
			end_effect(gs, cr, e)
	Conditions.remove(gs, cr, cond)


# --- Concentration (SRD 5.2.1 Rules Glossary) ----------------------------------------------------

## Starts Concentration on `sp`; one at a time: an earlier one ends the moment the new one
## starts. Emits concentration {actor, spell, on: true}.
static func start_concentration(gs: Node, hero: Dictionary, sp: GameData.SpellSpec, level: int) -> void:
	if not hero.get("concentration", {}).is_empty():
		end_concentration(gs, hero, "gives it up for %s" % sp.name)
	hero["concentration"] = {"spell": sp.id, "level": level, "rounds": sp.duration, "targets": []}
	gs._emit("concentration", {"actor": hero["id"], "spell": sp.id, "on": true})


## Ends the hero's Concentration and every effect that hangs on it. why: words for the log
## ("" for none). Emits concentration {actor, spell, on: false, why}.
static func end_concentration(gs: Node, hero: Dictionary, why: String) -> void:
	var conc: Dictionary = hero.get("concentration", {})
	if conc.is_empty():
		return
	hero["concentration"] = {}
	var spell := str(conc.get("spell", ""))
	for cid in hero.get("spell_targets", []).duplicate():
		var cr: Dictionary = gs.players.get(cid, gs.monsters.get(cid, {}))
		for e in effects_of(cr).duplicate():
			if str(e["by"]) == str(hero["id"]) and str(e["spell"]) == spell and bool(e.get("conc", false)):
				end_effect(gs, cr, e)
	_prune_targets(gs, hero)
	var sp := GameData.spell(spell)
	gs._emit("concentration", {"actor": hero["id"], "spell": spell, "on": false, "why": why})
	if why != "":
		gs.add_log("combat" if gs.mode == "combat" else "system", "%s %s: %s ends." % [hero["name"], why, sp.name if sp else spell])


static func _prune_targets(gs: Node, hero: Dictionary) -> void:
	var keep: Array = []
	for cid in hero.get("spell_targets", []):
		var cr: Dictionary = gs.players.get(cid, gs.monsters.get(cid, {}))
		for e in effects_of(cr):
			if str(e["by"]) == str(hero["id"]):
				keep.append(cid)
				break
	if keep.is_empty():
		hero.erase("spell_targets")
	else:
		hero["spell_targets"] = keep


## The Constitution save to keep Concentration after damage (SRD 5.2.1 Rules Glossary,
## Concentration): DC 10 or half the damage taken (round down), whichever is higher, at most 30.
static func concentration_dc(damage: int) -> int:
	@warning_ignore("integer_division")
	return clampi(maxi(10, damage / 2), 10, 30)


# --- long rests and Arcane Recovery --------------------------------------------------------------

## Why the party can't take a long rest now, or "" (SRD 5.2.1 Rules Glossary, Long Rest:
## at least 1 HP; Emberdeep (DESIGN_NOTES 8.4): once per level of the deep, out of a fight,
## with every standing hero in the level's landing (the room the stairs brought them to, or
## the entrance) or the room of the stairs down, and no creature close.
static func long_rest_problem(gs: Node) -> String:
	if gs.game_over:
		return "The party has fallen."
	if gs.mode == "combat":
		return "You can't rest in the middle of a fight."
	for id in gs.player_order:
		if gs.is_dying(gs.players[id]):
			return "%s is dying; tend to them first." % gs.players[id]["name"]
	var living: Array = gs.living_players()
	if living.is_empty():
		return "No one is standing."
	for id in living:
		if int(gs.players[id].get("long_rest_level", -1)) == gs.dungeon_level:
			return "The party has already had its long rest on this level of the deep."
	var rooms := [0]
	if gs.dungeon.stairs != DungeonGenerator.NO_STAIRS:
		rooms.append(gs.dungeon.room_at(gs.dungeon.stairs))
	var havens := Run.haven_rooms(gs)   # 0.10.0 T1: in a run with a goal, a haven too
	rooms.append_array(havens)
	for id in living:
		if not (gs.dungeon.room_at(gs.players[id]["pos"]) in rooms):
			if not havens.is_empty() or Run.active(gs):
				return "A long rest needs the whole party at the landing, by the stairs down or in a haven (%s is elsewhere)." % gs.players[id]["name"]
			return "A long rest needs the whole party at the landing or by the stairs down (%s is elsewhere)." % gs.players[id]["name"]
	var near := GameData.balance.rest_safe_tiles
	for id in living:
		var hp: Vector2i = gs.players[id]["pos"]
		for x in range(hp.x - near, hp.x + near + 1):
			for y in range(hp.y - near, hp.y + near + 1):
				var mid: String = gs.monster_at(Vector2i(x, y))
				if mid != "" and absi(x - hp.x) + absi(y - hp.y) <= near:
					return "It isn't safe to rest with the %s so close." % gs.monsters[mid]["name"]
	return ""


## {type: "long_rest", actor}: eight hours of sleep and watch (SRD 5.2.1 Long Rest). A seeded
## roll may bring a wandering group out of the dark first (balance.json long_rest): the rest is
## interrupted (Rolling Initiative stops it) and gives nothing, and the party may try again
## after the fight. Otherwise each standing hero regains all HP and all spent Hit Point Dice,
## every spell slot and feature use, Arcane Recovery and the right to change prepared spells;
## spells lasting 8 hours or less end (Aid, Mage Armor, Light, Concentration). Then the
## "long_rest" hook (Heroic Inspiration for a Human's Resourceful, conditions ending...).
static func long_rest(gs: Node, hero: Dictionary) -> void:
	if int(hero["hp"]) <= 0:
		return
	var problem := long_rest_problem(gs)
	if problem != "":
		gs.add_log("system", problem)
		return
	var b := GameData.balance
	var roll: int = gs.dice.roll_die(100)
	if roll <= int(round(Run.rest_interrupt_chance(gs) * 100.0)):   # 0.10.0 T1: lower in a haven
		var rid: int = gs.dungeon.room_at(hero["pos"])
		var room: Dictionary = gs.dungeon.rooms[rid]
		var rng: RandomNumberGenerator = gs.dungeon.rng_for("long_rest:%d:%d" % [gs.dungeon_level, gs.dice.roll_die(1000000)])
		var group := {}
		for attempt in 8:   # the roll said something comes: the first group the room's depth gives
			group = gs.roll_monster_group(rng, int(room["depth"]), gs.party_levels(), str(room.get("region", "")))   # 0.12.0: the room's biome
			if not group.is_empty():
				break
		var spawned := 0
		if group.has("leader") and gs._spawn_monster(group["leader"], room, rng, false):
			spawned += 1
		for k in int(group.get("count", 0)):
			if gs._spawn_monster(group["key"], room, rng, false):
				spawned += 1
		if spawned > 0:
			gs._emit("long_rest", {"actor": hero["id"], "interrupted": true, "roll": roll})
			gs.add_log("system", "%s calls a long rest, but in the small hours something comes out of the dark! The rest is broken." % hero["name"])
			gs.gm_event.emit({"kind": "long_rest", "text": "The party tried to sleep, but wandering creatures found the camp; the fight begins.", "actor": hero["id"], "chain": 0})
			gs._update_awareness()
			return
	var told: Array = []
	for id in gs.living_players():
		var h: Dictionary = gs.players[id]
		end_all(gs, h, 4800)
		h["hp"] = int(h["max_hp"])
		h["hit_dice"] = int(h.get("level", 1)) * GameData.heroes.hit_dice_per_level
		h["second_wind"] = Character.second_wind_max(h)
		h["action_surge"] = Character.action_surge_max(h)
		h["channel_divinity"] = Character.channel_divinity_max(h)
		if is_caster(h):
			h["slots"] = slots_max(h).duplicate()
			h["can_prepare"] = true
			if caster(h).arcane_recovery_share > 0.0:
				h["arcane_recovery"] = true
		h.erase("prayer_healed")
		h["long_rest_level"] = gs.dungeon_level
		if Hooks.any("long_rest"):
			Hooks.run("long_rest", gs, {"hero": h, "told": told})
	for id in gs.player_order:
		gs.players[id]["revivable"] = false   # more than a minute has passed
	gs._emit("long_rest", {"actor": hero["id"], "interrupted": false, "roll": roll})
	gs.add_log("system", "%s calls a long rest. The party sleeps in turns through the long hours, and wakes whole: every wound, Hit Point Die and spell slot restored." % hero["name"])
	told.push_front("every hero wakes with full HP, Hit Point Dice and spell slots")
	gs.gm_event.emit({"kind": "long_rest", "text": "The party takes a long rest of about eight hours: %s." % ", ".join(told), "actor": hero["id"], "chain": 0})


## Ends every spell effect the hero holds or has cast that lasts `rounds` or less (a short
## rest: 600, an hour; a long rest: 4800, eight hours; the end of a fight: 10, a minute), and
## its Concentration if that spell lasts no longer.
static func end_all(gs: Node, h: Dictionary, rounds: int) -> void:
	var conc: Dictionary = h.get("concentration", {})
	if not conc.is_empty() and int(conc.get("rounds", 0)) <= rounds:
		end_concentration(gs, h, "")
	for e in effects_of(h).duplicate():
		if str(e.get("until", "")) != "" or (int(e.get("rounds", -1)) >= 0 and int(e["rounds"]) <= rounds):
			end_effect(gs, h, e)
	for cid in h.get("spell_targets", []).duplicate():
		var cr: Dictionary = gs.monsters.get(cid, {})
		for e in effects_of(cr).duplicate():
			if str(e["by"]) == str(h["id"]) and (str(e.get("until", "")) != "" or (int(e.get("rounds", -1)) >= 0 and int(e["rounds"]) <= rounds)):
				end_effect(gs, cr, e)
	_prune_targets(gs, h)


## Arcane Recovery (SRD 5.2.1 Wizard level 1): on a short rest, spent slots of a combined level
## up to half the Wizard level (round up), none of level 6+, once per long rest; Emberdeep
## recovers the highest that fit first. Returns the slot levels recovered.
static func arcane_recovery(gs: Node, h: Dictionary) -> Array:
	var c := caster(h)
	if c == null or c.arcane_recovery_share <= 0.0 or not h.get("arcane_recovery", false):
		return []
	var budget := ceili(float(int(h.get("level", 1))) * c.arcane_recovery_share)
	var most := slots_max(h)
	var got: Array = []
	var level := mini(c.arcane_recovery_max, most.size())
	while level >= 1 and budget > 0:
		if level <= budget and int(h["slots"][level - 1]) < most[level - 1]:
			h["slots"][level - 1] = int(h["slots"][level - 1]) + 1
			budget -= level
			got.append(level)
		else:
			level -= 1
	if got.is_empty():
		return []
	h["arcane_recovery"] = false
	gs._emit("arcane_recovery", {"actor": h["id"], "levels": got.duplicate(), "slots": h["slots"].duplicate()})
	gs.add_log("system", "%s studies their spellbook (Arcane Recovery): %s back." % [h["name"],
		", ".join(got.map(func(l): return "a %s-level slot" % ORDINALS[l]))])
	return got


## The dev mode's "spells" op (DebugOps): every slot back, Arcane Recovery unused, the level's
## long rest not yet taken, the prepared spells open to change. False for a non-caster.
static func dev_refill(gs: Node, h: Dictionary) -> bool:
	if not is_caster(h):
		return false
	h["slots"] = slots_max(h).duplicate()
	if caster(h).arcane_recovery_share > 0.0:
		h["arcane_recovery"] = true
	h.erase("long_rest_level")
	h["can_prepare"] = true
	h.erase("slot_turn")
	return true


## A short rest would give this hero something besides HP: Arcane Recovery with a slot spent.
static func short_rest_useful(h: Dictionary) -> bool:
	if not is_caster(h) or not h.get("arcane_recovery", false) or int(h.get("hp", 0)) <= 0:
		return false
	var most := slots_max(h)
	for i in most.size():
		if int(h["slots"][i]) < most[i]:
			return true
	return false


## {type: "prepare", actor, spells: [ids]}: a new list of prepared spells (SRD 5.2.1 Changing
## Your Prepared Spells: after a Long Rest; Emberdeep: also before the first fight of a delve),
## out of a fight; each from the hero's pool (pool_of()), at most the table's count.
static func prepare(gs: Node, hero: Dictionary, i: Dictionary) -> void:
	var c := caster(hero)
	if c == null or not is_caster(hero):
		return
	if gs.mode == "combat" or not hero.get("can_prepare", false):
		gs.add_log("system", "%s can change their prepared spells after a long rest, out of a fight." % hero["name"])
		return
	var picks := _picks(i.get("spells"), pool_of(hero), c.prepared_at(int(hero.get("level", 1))))
	if picks.is_empty():
		gs.add_log("system", "Those spells can't be prepared together.")
		return
	hero["prepared"] = picks
	gs._emit("prepared", {"actor": hero["id"], "spells": picks.duplicate()})
	gs.add_log("system", "%s prepares %s." % [hero["name"], ", ".join(picks.map(func(id): return GameData.spell(id).name))])


## {type: "break_free", actor}: a hero Restrained by Web uses its action for a Strength
## (Athletics) check against the caster's spell save DC (SRD 5.2.1 Web).
static func break_free(gs: Node, hero: Dictionary) -> void:
	if int(hero["hp"]) <= 0 or (gs.mode == "combat" and (gs.current_actor() != hero["id"] or not hero["has_action"])):
		return
	for e in effects_of(hero).duplicate():
		if str(e.get("spell", "")) == "web":
			if gs.mode == "combat":
				hero["has_action"] = false
				hero["attacks_left"] = 0
			var mod := Rules.check_modifier(hero, "str", "athletics")
			var r := Resolve.ability_check(gs, hero, "str", "athletics", mod, int(e.get("dc", 10)))
			gs._emit("check_success" if r["success"] else "check_fail", {"actor": hero["id"], "ability": "str", "skill": "athletics", "modifier": mod,
				"natural": r["natural"], "rolls": r["rolls"], "dc": int(e.get("dc", 10)), "total": r["total"], "mode": "normal", "proficient": false, "proficiency": 0})
			gs.add_log("roll", "%s strains against the webs: Strength (Athletics) %d%+d = %d vs DC %d, %s." % [hero["name"], r["natural"], mod, r["total"], int(e.get("dc", 10)), "FREE" if r["success"] else "still stuck"])
			if r["success"]:
				end_effect(gs, hero, e)
			if gs.mode == "combat":
				gs._maybe_auto_end(hero)
			return
	gs.add_log("system", "%s isn't caught in anything." % hero["name"])


# --- speed --------------------------------------------------------------------------------------

## The squares a creature may walk on its turn: its Speed, less Ray of Frost's 10 feet, halved in
## Spirit Guardians (SRD 5.2.1), 0 with a condition that stops it (Restrained, Paralyzed...).
static func monster_steps(gs: Node, m: Dictionary, base: int = -1) -> int:
	var steps := int(m["speed"]) if base < 0 else base   # base: what the conditions and traits leave it
	if not m.has("spell_effects") and not m.has("conditions") and not _guardians_up(gs):
		return steps
	if Conditions.speed_zero(m):
		return 0
	for e in effects_of(m):
		if str(e["kind"]) == "slow":
			steps -= int(e.get("feet", 10)) / GameData.heroes.feet_per_square
	var half := _guardian_over(gs, m["pos"])
	if not half.is_empty():
		steps = floori(steps * float(GameData.spell("spirit_guardians").effect.get("speed", 0.5)))
	return maxi(0, steps)


static func _guardians_up(gs: Node) -> bool:
	return _anyone_concentrating(gs, "spirit_guardians")


## Whether a hero concentrates on `spell` (allocation-free: it runs on every creature's turn).
static func _anyone_concentrating(gs: Node, spell: String) -> bool:
	for id in gs.player_order:
		var c = gs.players[id].get("concentration")
		if c != null and not c.is_empty() and str(c["spell"]) == spell:
			return true
	return false


## The hero whose Spirit Guardians' Emanation covers `p`, or {}.
static func _guardian_over(gs: Node, p: Vector2i) -> Dictionary:
	if not _guardians_up(gs):
		return {}
	for id in gs.player_order:
		var h: Dictionary = gs.players[id]
		if str(h.get("concentration", {}).get("spell", "")) == "spirit_guardians" and int(h["hp"]) > 0:
			var sp := GameData.spell("spirit_guardians")
			var reach := int(sp.area["size"]) / GameData.heroes.feet_per_square
			if p != h["pos"] and Rules.squares_between(p, h["pos"]) <= reach and gs.dungeon.has_line_of_sight(h["pos"], p):
				return h
	return {}


## The light a hero's Light spell sheds, in feet (bright + dim), or 0 (the map's torch reads it).
static func light_feet(hero: Dictionary) -> int:
	for e in effects_of(hero):
		if str(e["kind"]) == "light":
			return int(e.get("feet", 0))
	return 0


## A Bonus Action spell worth keeping the turn open for: a healing word for a hurt or dying
## ally in reach, or the Spiritual Weapon's next swing.
static func bonus_spell_useful(gs: Node, hero: Dictionary) -> bool:
	if not is_caster(hero) or gs.mode != "combat" or not hero.get("has_bonus_action", true):
		return false
	for id in known(hero):
		var sp := GameData.spell(id)
		if sp.casting != "bonus":
			continue
		if sp.kind == "heal" and not hero.get("slot_turn", false) and lowest_slot(hero, sp.level) > 0:
			for hid in gs.player_order:
				var h: Dictionary = gs.players[hid]
				if not h.get("dead", false) and int(h["hp"]) * 2 < int(h["max_hp"]) and plan(gs, hero, {"spell": id, "target": hid})["ok"]:
					return true
		if sp.effect.get("kind", "") == "spiritual_weapon" and str(hero.get("concentration", {}).get("spell", "")) == id:
			return not options(gs, hero, id).is_empty()
	return false


# --- hooks ------------------------------------------------------------------------------------------

static func install() -> void:
	Hooks.add("d20", "spells", _on_d20, 60, _wants_d20)
	Hooks.add("attack_rolled", "spells", _on_attack_rolled, 60, _wants_attack_rolled)
	Hooks.add("attack_after", "spells", _on_attack_after, 60)
	Hooks.add("damaged", "spells", _on_damaged, 60)
	Hooks.add("turn_start", "spells", _on_turn_start, 40)
	Hooks.add("turn_end", "spells", _on_turn_end, 60)
	Hooks.add("combat_end", "spells", _on_combat_end, 60)
	Hooks.add("short_rest", "spells", _on_short_rest, 60)
	Conditions.watch("spells", _on_condition)   # Concentration ends the moment its caster is Incapacitated


## SRD 5.2.1 Concentration: it ends if you have the Incapacitated condition (also through
## Paralyzed or Unconscious).
static func _on_condition(gs: Node, c: Dictionary, id: String, on: bool) -> void:
	if on and id == "incapacitated" and not c.get("concentration", {}).is_empty():
		end_concentration(gs, c, "is Incapacitated")


## Bless (+1d4 to attack rolls and saves, death saves too: they are saving throws), Guidance
## (+1d4 to checks with its skill), Shield of Faith and Shield (+AC), Guiding Bolt (Advantage on
## the next attack roll against its target), Shatter (Disadvantage for Constructs).
## The d20 provider's gate: a spell effect on the roller (Bless, Guidance) or on an attack's
## target (Shield of Faith, Guiding Bolt's mark), or a save against a spell (Ray of Sickness).
static func _wants_d20(kind: String, roller: Dictionary, target: Dictionary, _attack: String, more: Dictionary) -> bool:
	return roller.has("spell_effects") or (kind == "attack" and target.has("spell_effects")) or (kind == "save" and str(more.get("with", "")) != "")


## The "attack_rolled" provider's gate: only a target with spell slots can cast Shield.
static func _wants_attack_rolled(_kind: String, _roller: Dictionary, target: Dictionary, _attack: String, _more: Dictionary) -> bool:
	return target.has("slots")


static func _on_d20(_gs: Node, t: Dictionary) -> void:
	var kind := str(t["test"])
	var roller: Dictionary = t.get("roller", {})
	if roller.has("spell_effects"):
		for e in roller["spell_effects"]:
			if str(e["kind"]) != "d20_bonus":
				continue
			var on: Array = e.get("on", [])
			if kind in on or (kind == "death_save" and "save" in on):
				if kind == "check" and str(e.get("skill", "")) != "" and str(t.get("skill", "")) != str(e["skill"]):
					continue
				t["bonuses"].append({"dice": str(e["dice"]), "why": str(e["name"])})
	if kind == "attack":
		var target: Dictionary = t.get("target", {})
		if target.has("spell_effects"):
			for e in target["spell_effects"]:
				match str(e["kind"]):
					"ac_bonus":
						t["ac_bonus"].append({"amount": int(e["amount"]), "why": str(e["name"])})
					"advantage_against":
						t["advantage"].append(str(e["name"]))
	elif kind == "save" and str(t.get("with", "")) != "":
		var sp := GameData.spell(str(t["with"]))
		if sp != null and str(roller.get("type", "")) in sp.disadvantage_types:
			t["disadvantage"].append("a %s" % str(roller["type"]))


## Shield (SRD 5.2.1): a Reaction when an attack roll hits the Wizard: +5 AC until the start of
## its next turn, the triggering attack included. Cast for the player when it turns the hit
## into a miss (not a Critical Hit: a natural 20 always hits), with a slot and the Reaction free.
static func _on_attack_rolled(gs: Node, ctx: Dictionary) -> void:
	var hero: Dictionary = ctx["target"]
	if not ctx["hit"] or ctx["crit"] or not hero.has("slots") or not gs.players.has(hero.get("id", "")) or int(hero.get("hp", 0)) <= 0:
		return
	if not hero.get("has_reaction", true) or not hero.get("auto_shield", true) or not knows(hero, "shield"):
		return
	for cond in CANT_ACT:
		if Conditions.has(hero, cond):
			return
	var sp := GameData.spell("shield")
	var amount := int(sp.effect["amount"])
	if int(ctx["total"]) >= int(ctx["ac"]) + amount:
		return   # it would hit anyway
	var slot := lowest_slot(hero, sp.level)
	if slot <= 0:
		return
	hero["slots"][slot - 1] = int(hero["slots"][slot - 1]) - 1
	hero["has_reaction"] = false
	add_effect(gs, hero, _effect(sp, hero, slot, {"amount": amount, "until": "own_turn_start"}))
	ctx["ac_bonus"].append({"amount": amount, "why": sp.name})
	gs._emit("spell_cast", {"actor": hero["id"], "spell": sp.id, "name": sp.name, "level": slot, "slot": slot, "slots": hero["slots"].duplicate(),
		"targets": [hero["id"]], "from": hero["pos"], "reaction": true})
	gs.add_log("combat", "%s snaps up a Shield (a Reaction; a %s-level slot, %d left): AC %d against this blow." % [hero["name"], ORDINALS[slot],
		slot_left(hero, slot), int(ctx["ac"]) + amount])


## Guiding Bolt's Advantage is used up by the next attack roll made against its target.
static func _on_attack_after(gs: Node, ctx: Dictionary) -> void:
	var target: Dictionary = ctx.get("target", {})
	if not target.has("spell_effects"):
		return
	for e in target["spell_effects"].duplicate():
		if str(e["kind"]) == "advantage_against":
			end_effect(gs, target, e)


## Damage: a caster keeps Concentration with a Constitution save (concentration_dc()), and loses
## it at 0 HP (Unconscious); Sleep's spell ends on a creature that takes damage.
static func _on_damaged(gs: Node, ctx: Dictionary) -> void:
	var target: Dictionary = ctx["target"]
	var amount := int(ctx["amount"])
	if amount <= 0:
		return
	if target.has("spell_effects"):
		for e in target["spell_effects"].duplicate():
			if str(e["kind"]) == "sleep":
				end_effect(gs, target, e, "breaks as it is hurt")
	if not ctx.get("hero", false) or target.get("concentration", {}).is_empty():
		return
	if int(target["hp"]) <= 0:
		end_concentration(gs, target, "falls")
		return
	var dc := concentration_dc(amount)
	var conc: Dictionary = target["concentration"]
	var r := Resolve.saving_throw(gs, target, "con", dc, {"with": "concentration", "source": ctx.get("source", {})})
	var ev := {"actor": target["id"], "spell": conc["spell"], "dc": dc, "natural": r["natural"], "modifier": int(r["modifier"]),
		"total": r["total"], "success": r["success"], "damage": amount}
	if int(r.get("mode", 0)) != 0:
		ev["mode"] = int(r["mode"])
		ev["rolls"] = r["rolls"]
	gs._emit("concentration_save", ev)
	var sp := GameData.spell(str(conc["spell"]))
	gs.add_log("roll", "%s keeps hold of %s? Constitution save%s %d%+d = %d vs DC %d: %s." % [target["name"], sp.name if sp else conc["spell"],
		Resolve.save_words(r), r["natural"], int(r["modifier"]), r["total"], dc, "held" if r["success"] else "LOST"])
	if not r["success"]:
		end_concentration(gs, target, "loses their focus")


## A creature's turn that no spell touches: it has no spell effects, no hero is dead
## (Revivify's clock) or concentrating. Most creature turns are; they skip the rest.
static func _untouched(gs: Node, ctx: Dictionary) -> bool:
	if ctx.get("hero", false) or not ctx.has("creature") or ctx["creature"].has("spell_effects"):
		return not ctx.has("creature")
	for hid in gs.player_order:
		var h: Dictionary = gs.players[hid]
		if h.get("dead", false):
			return false
		var c = h.get("concentration")
		if c != null and not c.is_empty():
			return false
	return true


static func _on_turn_start(gs: Node, ctx: Dictionary) -> void:
	if _untouched(gs, ctx):
		return
	var id := str(ctx["actor"])
	var cr: Dictionary = ctx["creature"]
	_track_the_dead(gs)
	if ctx.get("hero", false):
		cr["slot_turn"] = false
		if cr.get("can_prepare", false):
			cr["can_prepare"] = false   # the fight has begun
		var conc: Dictionary = cr.get("concentration", {})
		if not conc.is_empty():
			conc["rounds"] = int(conc["rounds"]) - 1
			if int(conc["rounds"]) <= 0:
				end_concentration(gs, cr, "lets the spell's time run out")
			else:
				for c in CANT_ACT:
					if Conditions.has(cr, c):
						end_concentration(gs, cr, "is %s" % c)
						break
		_end_marks(gs, cr, "caster_turn_start")
	if cr.has("spell_effects"):
		for e in cr["spell_effects"].duplicate():
			if str(e.get("until", "")) == "own_turn_start":
				end_effect(gs, cr, e)
			elif int(e.get("rounds", -1)) > 0 and not bool(e.get("conc", false)):
				e["rounds"] = int(e["rounds"]) - 1
				if int(e["rounds"]) <= 0:
					end_effect(gs, cr, e, "fades")
	if cr.has("spell_effects") or _anyone_concentrating(gs, "web"):
		_web_turn_start(gs, ctx)
	if ctx.get("hero", false) and ctx.get("acting", true) and Conditions.speed_zero(cr):
		cr["moves_left"] = 0


static func _on_turn_end(gs: Node, ctx: Dictionary) -> void:
	if _untouched(gs, ctx):
		return
	var cr: Dictionary = ctx["creature"]
	if ctx.get("hero", false):
		_end_marks(gs, cr, "caster_turn_end")
	for e in (cr["spell_effects"].duplicate() if cr.has("spell_effects") else []):
		match str(e["kind"]):
			"condition":
				if str(e.get("repeat", "")) == "turn_end":
					var r := Resolve.saving_throw(gs, cr, str(e.get("save", "wis")), int(e.get("dc", 10)), {"with": str(e["spell"])})
					_log_repeat(gs, cr, e, r)
					if r["success"]:
						end_effect(gs, cr, e, "is shaken off")
			"sleep":
				if int(e.get("stage", 1)) == 1:
					var r := Resolve.saving_throw(gs, cr, str(e.get("save", "wis")), int(e.get("dc", 10)), {"with": str(e["spell"])})
					_log_repeat(gs, cr, e, r)
					if r["success"]:
						end_effect(gs, cr, e, "wears off")
					else:
						var then := str(GameData.spell(str(e["spell"])).effect.get("then", "unconscious"))
						Conditions.remove(gs, cr, str(e["condition"]), str(e["by"]))
						e["condition"] = then
						e["stage"] = 2
						var sp := GameData.spell(str(e["spell"]))
						Conditions.apply(gs, cr, then, {"id": str(e["by"]), "name": sp.name, "spell": sp.id}, {"until": "concentration", "owner": str(e["by"])})
	if gs.monsters.has(str(ctx["actor"])):
		var h := _guardian_over(gs, cr["pos"])
		if not h.is_empty():
			var sp := GameData.spell("spirit_guardians")
			var lv := int(h["concentration"].get("level", sp.level))
			var dice := _damage_dice(h, sp, lv)
			saving_throw_vs(gs, h, sp, cr, lv, int(h["concentration"].get("dc", save_dc(h))), Rules.damage(gs.dice, dice))
			gs._check_party_fallen()


static func _log_repeat(gs: Node, cr: Dictionary, e: Dictionary, r: Dictionary) -> void:
	var ab := str(e.get("save", "wis"))
	gs._emit("save", {"actor": cr["id"], "actor_key": cr.get("key", ""), "by": e["by"], "from": cr["pos"], "to": cr["pos"], "ability": ab,
		"dc": int(e.get("dc", 10)), "natural": r["natural"], "modifier": int(r["modifier"]), "total": r["total"], "success": r["success"],
		"damage": 0, "with": e["spell"], "repeat": true})
	gs.add_log("roll", "%s%s fights %s: %s save %d%+d = %d vs DC %d, %s." % ["The " if gs.monsters.has(cr["id"]) else "", cr["name"], e["name"],
		Rules.ABILITY_NAMES.get(ab, ab), r["natural"], int(r["modifier"]), r["total"], int(e.get("dc", 10)), "success" if r["success"] else "failure"])


## Ends the effects of `hero`'s spells that last until the start or end of its turn.
static func _end_marks(gs: Node, hero: Dictionary, point: String) -> void:
	if not hero.has("spell_targets"):
		return
	for cid in hero["spell_targets"].duplicate():
		var cr: Dictionary = gs.players.get(cid, gs.monsters.get(cid, {}))
		for e in effects_of(cr).duplicate():
			if str(e["by"]) == str(hero["id"]) and str(e.get("until", "")) == point:
				if e.get("fresh", false):
					e.erase("fresh")
				else:
					end_effect(gs, cr, e)
	_prune_targets(gs, hero)


## Web at the start of a creature's turn (SRD 5.2.1): in the webs and not caught, it saves or
## is Restrained; caught but pushed out, it is free; a creature caught with no hero in reach
## spends its turn tearing free (a Strength (Athletics) check), else it fights where it stands.
static func _web_turn_start(gs: Node, ctx: Dictionary) -> void:
	var cr: Dictionary = ctx["creature"]
	var caught := effect_of(cr, "web")
	for hid in gs.player_order:
		var h: Dictionary = gs.players[hid]
		var conc: Dictionary = h.get("concentration", {})
		if str(conc.get("spell", "")) != "web":
			continue
		var inside: bool = cr["pos"] in conc.get("cells", [])
		if caught.is_empty() and inside and int(cr.get("hp", 0)) > 0:
			var sp := GameData.spell("web")
			saving_throw_vs(gs, h, sp, cr, int(conc.get("level", 2)), int(conc.get("dc", save_dc(h))), 0)
			caught = effect_of(cr, "web")
		elif not caught.is_empty() and str(caught["by"]) == hid and not inside:
			end_effect(gs, cr, caught, "no longer holds it")
			caught = {}
	if caught.is_empty() or ctx.get("hero", false) or not ctx.get("acting", true) or str(ctx.get("skip", "")) != "":
		return
	if not tears_at_webs(gs, cr):
		return   # a hero in reach: it fights from the webs instead
	var dc := int(caught.get("dc", 10))
	var mod := Rules.ability_modifier(int(cr.get("str", 10)))
	var test := Resolve.check_test(gs, cr, "str", "athletics", dc)
	var r := Resolve.roll_test(gs, mod, dc, test)
	gs.add_log("roll", "The %s tears at the webs: Strength (Athletics) %d%+d = %d vs DC %d, %s." % [cr["name"], r["natural"], mod, r["total"], dc, "FREE" if r["success"] else "still stuck"])
	gs._emit("check_success" if r["success"] else "check_fail", {"actor": cr["id"], "ability": "str", "skill": "athletics", "modifier": mod,
		"natural": r["natural"], "rolls": r["rolls"], "dc": dc, "total": r["total"]})
	if r["success"]:
		end_effect(gs, cr, caught)
	ctx["skip"] = "tears at the webs"


## A creature caught in the webs spends its turn tearing free unless a conscious hero is in
## its reach (four squares), when it fights from the webs instead. Pure (the intent preview).
static func tears_at_webs(gs: Node, cr: Dictionary) -> bool:
	for d in [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT]:
		var hid: String = gs.player_at(cr["pos"] + d)
		if hid != "" and int(gs.players[hid]["hp"]) > 0:
			return false
	return true


## Revivify's minute: a hero who has just died is revivable for 10 rounds of the fight (or,
## dying in the fight's last round, until the next fight, rest or stairs).
static func _track_the_dead(gs: Node) -> void:
	for hid in gs.player_order:
		var h: Dictionary = gs.players[hid]
		if not h.get("dead", false):
			continue
		if not h.has("death_round"):
			h["death_round"] = gs.round_num
			h["revivable"] = true
		elif h.get("revivable", false):
			var dr := int(h["death_round"])
			var within := int(GameData.spell("revivify").effect.get("within", 10)) if GameData.spell("revivify") else 10
			if dr == AFTER_FIGHT or gs.round_num - dr > within:
				h["revivable"] = false


## The fight is over: the minute of a 1-minute spell is past, and so is any "until your next
## turn" effect; a hero who died in it stays revivable until something else happens.
static func _on_combat_end(gs: Node, _ctx: Dictionary) -> void:
	for hid in gs.player_order:
		var h: Dictionary = gs.players[hid]
		end_all(gs, h, 10)
		if h.get("dead", false):
			if not h.has("death_round"):
				h["revivable"] = true
			h["death_round"] = AFTER_FIGHT


## A short rest: Arcane Recovery, and spells of an hour or less end.
static func _on_short_rest(gs: Node, ctx: Dictionary) -> void:
	var h: Dictionary = ctx["hero"]
	end_all(gs, h, 600)
	var got := arcane_recovery(gs, h)
	if not got.is_empty():
		ctx["told"].append("%s recovers spell slots by study" % h["name"])
	for hid in gs.player_order:
		gs.players[hid]["revivable"] = false


# --- for the UI and the bots ---------------------------------------------------------------------

## The intents that would cast `spell_id` now, one per sensible target (plan() ok for each):
## each foe in reach for a spell at a creature (darts and rays all at it), each ally for a
## heal or a blessing (and one with the nearest allies for a spell of several), each foe's
## square for a point or a direction for an area from the caster, the caster for a self
## spell, open squares in eight directions for Misty Step. For the keyboard's cast mode and
## the bots; the spell bar (T4) builds its own.
static func options(gs: Node, hero: Dictionary, spell_id: String) -> Array:
	var sp := GameData.spell(spell_id)
	var out: Array = []
	if sp == null or not knows(hero, spell_id):
		return out
	var base := {"type": "cast", "actor": hero["id"], "spell": spell_id}
	var tries: Array = []
	match sp.target:
		"foe", "point", "self_area":
			for mid in _foes_near(gs, hero, sp):
				var i := base.duplicate()
				if sp.target == "foe":
					i["target"] = mid
				else:
					i["point"] = gs.monsters[mid]["pos"]
				tries.append(i)
		"ally", "dying", "dead":
			var ids: Array = []
			for hid in gs.player_order:
				var h: Dictionary = gs.players[hid]
				if Rules.squares_between(hero["pos"], h["pos"]) <= maxi(1, _range_squares(sp, hero)) and _ally_problem(gs, hero, h, sp) == "":
					ids.append(hid)
			ids.sort_custom(func(a, b):
				var da := Rules.squares_between(hero["pos"], gs.players[a]["pos"])
				var db := Rules.squares_between(hero["pos"], gs.players[b]["pos"])
				return da < db if da != db else gs.player_order.find(a) < gs.player_order.find(b))
			if sp.count > 1 and ids.size() > 1:
				var group := base.duplicate()
				group["targets"] = ids.filter(func(x): return x == hero["id"] or gs.can_see(hero["pos"], gs.players[x]["pos"])).slice(0, sp.count_at(maxi(sp.level, lowest_slot(hero, sp.level))))
				tries.append(group)
			for hid in ids:
				var i := base.duplicate()
				i["target"] = hid
				tries.append(i)
		"self":
			tries.append(base.duplicate())
		"space":
			var reach := _range_squares(sp, hero)
			for d in Rules.DIRS_8:
				for k in range(reach, 0, -1):
					var q: Vector2i = hero["pos"] + d * k
					var i := base.duplicate()
					i["point"] = q
					if plan(gs, hero, i)["ok"]:
						tries.append(i)
						break
	for i in tries:
		if plan(gs, hero, i)["ok"]:
			out.append(i)
	return out


## Creatures a spell might reach from the hero: the awake ones, and any within its range and
## sight (nearest first, then by spawn order).
static func _foes_near(gs: Node, hero: Dictionary, sp: GameData.SpellSpec) -> Array:
	var hp: Vector2i = hero["pos"]
	var reach := _range_squares(sp, hero)
	if not sp.area.is_empty() and sp.target == "self_area":
		reach = int(sp.area["size"]) / GameData.heroes.feet_per_square
	if sp.effect.get("kind", "") == "spiritual_weapon" and str(hero.get("concentration", {}).get("spell", "")) == sp.id:
		reach = int(sp.effect.get("move", 20)) / GameData.heroes.feet_per_square + 1
		hp = hero["concentration"].get("weapon", hp)
	var near := mini(reach, GameData.balance.sight_tiles)
	var seen := {}
	for mid in gs.monsters:
		var m: Dictionary = gs.monsters[mid]
		if m.get("awake", false) and Rules.squares_between(hp, m["pos"]) <= reach:
			seen[mid] = true
	for x in range(hp.x - near, hp.x + near + 1):
		for y in range(hp.y - near, hp.y + near + 1):
			var mid: String = gs.monster_at(Vector2i(x, y))
			if mid != "":
				seen[mid] = true
	var out: Array = seen.keys()
	out.sort_custom(func(a, b):
		var da := Rules.squares_between(hp, gs.monsters[a]["pos"])
		var db := Rules.squares_between(hp, gs.monsters[b]["pos"])
		return da < db if da != db else gs._actor_rank(a) < gs._actor_rank(b))
	return out


## The spell UI contract's entries (docs/ARCHITECTURE.md, "Spell UI contract"; read by T4's
## SpellUi): one per spell the hero can cast, cantrips included, Shield (a Reaction) too.
static func ui_entries(hero: Dictionary) -> Array:
	var out: Array = SpeciesTraits.ui_entries(hero)   # a Dragonborn's Breath Weapon, both shapes (0.10.0)
	var ft := GameData.heroes.feet_per_square
	for id in known(hero):
		var sp := GameData.spell(id)
		var e := {"id": id, "name": sp.name, "level": sp.level, "range_tiles": _range_squares(sp, hero),
			"target": "creature" if sp.target in ["foe", "ally", "dying", "dead"] else ("point" if sp.target in ["point", "space"] else "self"),
			"count": sp.count_at(sp.level), "time": sp.casting if sp.casting != "minutes" else "action",
			"dc": save_dc(hero), "bonus": attack_bonus(hero), "concentration": sp.concentration, "summary": ui_summary(sp)}
		if sp.target in ["ally", "dying", "dead"]:
			e["ally"] = true
		if SpeciesTraits.free_left(hero, id):
			e["free"] = true   # a Tiefling's legacy spell, once a long rest without a slot (0.10.0)
		if not sp.area.is_empty():
			e["area"] = {"shape": str(sp.area["shape"]), "size_tiles": maxi(1, int(sp.area["size"]) / ft)}
		if sp.kind == "save":
			e["save"] = sp.save
		if sp.kind == "attack":
			e["attack"] = true
		if sp.damage != "":
			e["damage"] = _damage_dice(hero, sp, sp.level)
			e["damage_type"] = sp.damage_type
			e["half_on_save"] = sp.half
			if sp.level > 0 and sp.upcast_damage != "":
				var at := {}
				for l in range(sp.level + 1, 10):
					at[str(l)] = _damage_dice(hero, sp, l)
				e["damage_at"] = at
				e["upcast"] = "+%s for each slot level above %s" % [sp.upcast_damage, ORDINALS[sp.level]]
		if sp.heal != "":
			e["heal"] = _dice(sp.heal, "", 0, modifier(hero) if sp.heal_mod else 0)
			if sp.upcast_heal != "":
				e["upcast"] = "+%s for each slot level above %s" % [sp.upcast_heal, ORDINALS[sp.level]]
		if sp.count_per_level > 0:
			e["upcast"] = "one more for each slot level above %s" % ORDINALS[sp.level]
		out.append(e)
	return out


## Spell slots for the UI: {level: [left, max]} for every level the hero has slots at.
static func ui_slots(hero: Dictionary) -> Dictionary:
	var out := {}
	var most := slots_max(hero)
	for i in most.size():
		if most[i] > 0:
			out[i + 1] = [slot_left(hero, i + 1), most[i]]
	return out


## The spell bar's second tooltip line (what SpellUi.numbers_line() doesn't say): the casting
## time and how long it lasts ("a Bonus Action", "Concentration, 1 minute"; Shield: cast for you).
static func ui_summary(sp: GameData.SpellSpec) -> String:
	var parts := PackedStringArray()
	if sp.casting == "reaction":
		parts.append("a Reaction: cast for you when it turns a hit into a miss")
	else:
		parts.append({"action": "an action", "bonus": "a Bonus Action", "minutes": "10 minutes, out of a fight"}.get(sp.casting, "an action"))
	if sp.concentration:
		parts.append("Concentration, %s" % _duration_words(sp.duration))
	elif sp.duration > 1:
		parts.append(_duration_words(sp.duration))
	return "  ·  ".join(parts)


## One line about a spell for a tooltip, the sheet and the keyboard's cast banner: its level,
## time, range, area, roll and dice at `slot_level`, Concentration and duration.
static func describe(hero: Dictionary, id: String, slot_level: int = 0) -> String:
	var sp := GameData.spell(id)
	if sp == null:
		return ""
	var lv := maxi(slot_level, sp.level)
	var parts := PackedStringArray([sp.name, "cantrip" if sp.level == 0 else "%s level" % ORDINALS[lv]])
	parts.append({"action": "an action", "bonus": "a Bonus Action", "reaction": "a Reaction", "minutes": "10 minutes"}.get(sp.casting, "an action"))
	var r := sp.range_at(int(hero.get("level", 1)))
	parts.append("touch" if sp.touch else ("self" if r == 0 else "%d ft" % r))
	if not sp.area.is_empty():
		parts.append("%d-ft %s" % [int(sp.area["size"]), str(sp.area["shape"]).capitalize()])
	if sp.kind == "attack":
		parts.append("%+d to hit" % attack_bonus(hero))
	elif sp.kind == "save":
		parts.append("DC %d %s save%s" % [save_dc(hero), Rules.ABILITY_NAMES.get(sp.save, sp.save), ", half on a success" if sp.half else ""])
	if sp.damage != "":
		var n := sp.count_at(lv) if sp.kind in ["auto", "attack"] and sp.count > 1 else 1
		parts.append("%s%s %s" % ["%d x " % n if n > 1 else "", _damage_dice(hero, sp, lv), sp.damage_type])
	if sp.heal != "":
		parts.append("heals %s" % _dice(sp.heal, sp.upcast_heal, lv - sp.level, modifier(hero) if sp.heal_mod else 0))
	if sp.concentration:
		parts.append("Concentration, %s" % _duration_words(sp.duration))
	elif sp.duration > 1:
		parts.append(_duration_words(sp.duration))
	return "  ·  ".join(parts)


static func _duration_words(rounds: int) -> String:
	if rounds >= 600:
		return "%d hour%s" % [rounds / 600, "s" if rounds >= 1200 else ""]
	if rounds >= 10:
		return "%d minute%s" % [rounds / 10, "s" if rounds >= 20 else ""]
	return "%d round%s" % [rounds, "s" if rounds > 1 else ""]


## For the GM's STATE and the sheet: {slots: "2/2 · 1/2", concentration: spell name or "",
## prepared: [names]} of a caster; {} for anyone else.
static func summary(hero: Dictionary) -> Dictionary:
	if not is_caster(hero):
		return {}
	var most := slots_max(hero)
	var s: Array = []
	for i in most.size():
		s.append("%d/%d" % [slot_left(hero, i + 1), most[i]])
	var conc := str(hero.get("concentration", {}).get("spell", ""))
	return {"slots": " · ".join(s), "concentration": GameData.spell(conc).name if conc != "" and GameData.spell(conc) else "",
		"prepared": hero.get("prepared", []).map(func(id): return GameData.spell(id).name), "cantrips": hero.get("cantrips", []).map(func(id): return GameData.spell(id).name)}
