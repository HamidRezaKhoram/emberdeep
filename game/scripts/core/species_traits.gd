class_name SpeciesTraits
extends RefCounted
## The species' traits that act in play (0.9.0 T5): SRD 5.2.1 Character Origins, Gnome,
## Goliath and Orc, plugged into the rules through Hooks (docs/ARCHITECTURE.md, "Resolution
## and hooks"). The numbers are data/rules/heroes.json's (species.<id>); every trait the SRD
## gives a species is listed there under `traits` with played true or false.
##
## - Gnomish Cunning (Gnome): Advantage on Intelligence, Wisdom and Charisma saving throws
##   (a "d20" provider: save_advantage_abilities).
## - Powerful Build (Goliath): Advantage on ability checks to end the Grappled condition (a
##   "d20" provider on a grappled Goliath's Athletics or Acrobatics check: escaping is the only
##   such check the engine rolls).
## - Giant Ancestry (Goliath): one boon, used a number of times equal to the Proficiency Bonus,
##   all back on a Long Rest; the hero carries `ancestry_used`. Emberdeep uses it for the player
##   whenever it applies (online play never waits for a prompt):
##   Stone's Endurance ("damaged": a Reaction, 1d12 + Constitution modifier off the damage, for
##   a blow worth `min_share` of the Hit Point maximum or one that would drop the hero);
##   Fire's Burn ("attack_hit": 1d10 Fire on a hit); Hill's Tumble ("attack_after": a melee hit
##   that deals damage knocks a Large or smaller creature Prone).
## - Adrenaline Rush (Orc): the Dash intent as a Bonus Action with Temporary Hit Points equal to
##   the Proficiency Bonus (GameState._intent_dash asks rush()); uses equal to the Proficiency
##   Bonus, back on a Short or Long Rest; the hero carries `rush_used`.
## - Relentless Endurance (Orc): reduced to 0 HP (not killed outright: Emberdeep has no instant
##   death), drop to 1 HP instead, once per Long Rest (`relentless_used`).
## - Temporary Hit Points (SRD 5.2.1 Rules Glossary): `temp_hp` on a hero, absent at 0. Damage
##   takes them first; they don't stack (the higher stays); a Long Rest ends them.
##
## Keys a hero carries are absent for the species that don't use them, so heroes, saves and
## hashes of the four older species read exactly as before.

const STONE := "stone_endurance"
const FIRE := "fire_burn"
const HILL := "hill_tumble"


static func install() -> void:
	Hooks.add("d20", "species", _d20, 70, _wants_d20)
	Hooks.add("damaged", "species", _damaged, 30)   # before Concentration (spells, 60) sees the damage
	Hooks.add("attack_hit", "species", _attack_hit, 90)
	Hooks.add("attack_after", "species", _attack_after, 90)
	Hooks.add("short_rest", "species", _short_rest, 90)
	Hooks.add("long_rest", "species", _long_rest, 90)


static func spec(c: Dictionary) -> GameData.SpeciesSpec:
	return GameData.species.get(str(c.get("species", ""))) if c.has("species") else null


# --- what a hero carries --------------------------------------------------------------------

## The keys a new hero of this choice carries for its species' traits (merged by
## Character.build()): {} for the species with no uses to count.
static func initial_state(species_id: String) -> Dictionary:
	var sp: GameData.SpeciesSpec = GameData.species.get(species_id)
	if sp == null:
		return {}
	var out := {}
	if not sp.ancestries.is_empty():
		out["ancestry_used"] = 0
	if sp.adrenaline_rush:
		out["rush_used"] = 0
	if sp.relentless_hp > 0:
		out["relentless_used"] = false
	return out


## The Giant Ancestry boon of a hero or choice: the hand-picked `ancestry` (a played one of its
## species'), else the species' default; "" for a species without one.
static func ancestry_of(d: Dictionary) -> String:
	var sp: GameData.SpeciesSpec = GameData.species.get(str(d.get("species", "")))
	if sp == null or sp.ancestries.is_empty():
		return ""
	var ch = d.get("choice", d)
	var pick := str(ch.get("ancestry", "")) if typeof(ch) == TYPE_DICTIONARY else ""
	if sp.ancestries.has(pick) and sp.ancestries[pick]["played"]:
		return pick
	return sp.ancestry_default


## The boon's data ({name, played, dice, ...}), or {}.
static func ancestry(hero: Dictionary) -> Dictionary:
	var id := ancestry_of(hero)
	return spec(hero).ancestries.get(id, {}) if id != "" else {}


## The played choices of a species' Giant Ancestry, in file order: [id] ([] for none).
static func ancestry_choices(species_id: String) -> Array:
	var sp: GameData.SpeciesSpec = GameData.species.get(species_id)
	if sp == null:
		return []
	return sp.ancestries.keys().filter(func(id): return sp.ancestries[id]["played"])


## Character._clamp_custom: a hand-picked Giant Ancestry (`ancestry`) is kept when it is a
## played choice of the clamped species' other than its default (the default is left out,
## as a Fighting Style's is).
static func clamp_choice(d: Dictionary, out: Dictionary) -> void:
	var sp: GameData.SpeciesSpec = GameData.species.get(str(out["species"]))
	var pick = d.get("ancestry", "")
	if sp == null or typeof(pick) != TYPE_STRING or sp.ancestries.is_empty():
		return
	if sp.ancestries.has(pick) and sp.ancestries[pick]["played"] and pick != sp.ancestry_default:
		out["ancestry"] = str(pick)


## Uses of the Proficiency-Bonus traits (Giant Ancestry, Adrenaline Rush) a hero has in all.
static func uses_max(hero: Dictionary) -> int:
	return Rules.proficiency_bonus(int(hero.get("level", 1)))


static func ancestry_left(hero: Dictionary) -> int:
	return maxi(0, uses_max(hero) - int(hero.get("ancestry_used", 0))) if hero.has("ancestry_used") else 0


static func rush_left(hero: Dictionary) -> int:
	return maxi(0, uses_max(hero) - int(hero.get("rush_used", 0))) if hero.has("rush_used") else 0


static func temp_hp(hero: Dictionary) -> int:
	return int(hero.get("temp_hp", 0))


## Gives Temporary Hit Points: they don't stack, the higher amount stays (SRD 5.2.1). True
## when the hero's changed.
static func grant_temp_hp(hero: Dictionary, amount: int) -> bool:
	if amount <= temp_hp(hero):
		return false
	hero["temp_hp"] = amount
	return true


static func _show(gs: Node, hero: Dictionary, trait_id: String, name: String, more: Dictionary = {}) -> void:
	var ev := {"actor": hero["id"], "trait": trait_id, "name": name}
	ev.merge(more)
	gs._emit("species_trait", ev)


# --- d20 Tests: Gnomish Cunning, Powerful Build -----------------------------------------------

static func _wants_d20(kind: String, roller: Dictionary, _target: Dictionary, _attack: String, _more: Dictionary) -> bool:
	if kind != "save" and kind != "check":
		return false
	var sp := spec(roller)
	if sp == null:
		return false
	return (kind == "save" and not sp.save_advantage_abilities.is_empty()) or (kind == "check" and sp.powerful_build)


static func _d20(_gs: Node, t: Dictionary) -> void:
	var sp := spec(t["roller"])
	if sp == null:
		return
	if t["test"] == "save" and str(t.get("ability", "")) in sp.save_advantage_abilities:
		t["advantage"].append("Gnomish Cunning")
	elif t["test"] == "check" and sp.powerful_build and Conditions.has(t["roller"], "grappled") \
			and str(t.get("skill", "")) in ["athletics", "acrobatics"]:
		t["advantage"].append("Powerful Build")


# --- damage: Temporary Hit Points, Stone's Endurance, Relentless Endurance --------------------

## A hero lost HP (Resolve.take_damage, before it drops): Temporary Hit Points take the damage
## first, then Stone's Endurance (a Reaction) reduces what is left, then Relentless Endurance
## keeps an Orc at 1 HP. The HP lost are given back by what these saved. ctx.amount becomes the
## damage after Stone's Endurance (Concentration's save, later, reads it).
static func _damaged(gs: Node, ctx: Dictionary) -> void:
	if not ctx.get("hero", false) or not ctx["was_up"] or int(ctx["amount"]) <= 0:
		return
	var h: Dictionary = ctx["target"]
	var temp := temp_hp(h)
	var sp := spec(h)
	if temp <= 0 and (sp == null or (sp.ancestries.is_empty() and sp.relentless_hp <= 0)):
		return   # the common hero: nothing to do
	var before := int(ctx.get("hp_before", int(h["hp"]) + int(ctx["amount"])))
	var dmg := int(ctx["amount"])
	if temp > 0:
		var absorbed := mini(temp, dmg)
		dmg -= absorbed
		if temp - absorbed > 0:
			h["temp_hp"] = temp - absorbed
		else:
			h.erase("temp_hp")
		gs.add_log("combat", "%s's Temporary Hit Points take %d of it%s." % [h["name"], absorbed, "" if h.has("temp_hp") else " (none left)"])
	var a := ancestry(h)
	if dmg > 0 and str(a.get("id", "")) == STONE and ancestry_left(h) > 0 and h.get("has_reaction", true) and not Traits.incapacitated(h) \
			and (dmg >= before or float(dmg) >= float(a.get("min_share", 0.25)) * float(h["max_hp"])):
		var con := Rules.ability_modifier(int(h["abilities"]["con"]))
		var roll := Rules.damage(gs.dice, str(a.get("dice", "1d12")), false)
		var cut := mini(dmg, maxi(0, roll + con))
		dmg -= cut
		h["has_reaction"] = false
		h["ancestry_used"] = int(h["ancestry_used"]) + 1
		ctx["amount"] = dmg
		_show(gs, h, STONE, str(a["name"]), {"amount": cut})
		gs.add_log("combat", "%s braces like stone: %s takes %d off the blow (1d12 %d%+d; %d of %d left)." % [h["name"], a["name"], cut, roll, con,
			ancestry_left(h), uses_max(h)])
	var hp := maxi(0, before - dmg)
	if hp == 0 and sp != null and sp.relentless_hp > 0 and not h.get("relentless_used", true):
		hp = sp.relentless_hp
		h["relentless_used"] = true
		_show(gs, h, "relentless_endurance", "Relentless Endurance", {"hp": hp})
		gs.add_log("combat", "%s should fall, but doesn't: Relentless Endurance keeps them on their feet with %d HP." % [h["name"], hp])
	h["hp"] = hp


# --- hits: Fire's Burn, Hill's Tumble ----------------------------------------------------------

static func _attack_hit(gs: Node, ctx: Dictionary) -> void:
	var h: Dictionary = ctx["attacker"]
	if not h.has("ancestry_used"):
		return
	var a := ancestry(h)
	if str(a.get("id", "")) != FIRE or ancestry_left(h) <= 0:
		return
	h["ancestry_used"] = int(h["ancestry_used"]) + 1
	ctx["extra"].append({"dice": str(a.get("dice", "1d10")), "type": str(a.get("type", "fire")), "why": str(a["name"])})
	_show(gs, h, FIRE, str(a["name"]), {"target": str(ctx["target"].get("id", ""))})


static func _attack_after(gs: Node, ctx: Dictionary) -> void:
	var h: Dictionary = ctx["attacker"]
	if not h.has("ancestry_used") or not ctx["hit"] or int(ctx["damage"]) <= 0 or str(ctx["attack"]) != "melee":
		return
	var a := ancestry(h)
	var m: Dictionary = ctx["target"]
	if str(a.get("id", "")) != HILL or ancestry_left(h) <= 0 or not gs.monsters.has(str(m.get("id", ""))) or int(m["hp"]) <= 0:
		return
	if Conditions.has(m, "prone") or Traits.size_rank(Traits.size_of(gs, m)) > Traits.size_rank(str(a.get("max_size", "large"))):
		return
	if Conditions.apply(gs, m, "prone", {"id": h["id"], "name": h["name"]}, {"until": "permanent"}):
		h["ancestry_used"] = int(h["ancestry_used"]) + 1
		_show(gs, h, HILL, str(a["name"]), {"target": str(m["id"])})
		gs.add_log("combat", "%s's blow bowls the %s over: %s (%d of %d left)." % [h["name"], m["name"], a["name"], ancestry_left(h), uses_max(h)])


# --- Adrenaline Rush ---------------------------------------------------------------------------

## Whether the Dash intent `it` is an Orc's Adrenaline Rush: a use left, the Bonus Action free,
## and the intent doesn't ask for the action (`with: "action"`).
static func can_rush(hero: Dictionary, it: Dictionary) -> bool:
	var sp := spec(hero)
	return sp != null and sp.adrenaline_rush and rush_left(hero) > 0 and hero.get("has_bonus_action", true) and str(it.get("with", "")) != "action"


## The Dash was taken with Adrenaline Rush (GameState._intent_dash spent the Bonus Action):
## one use, and Temporary Hit Points equal to the Proficiency Bonus.
static func rush(gs: Node, hero: Dictionary) -> void:
	hero["rush_used"] = int(hero.get("rush_used", 0)) + 1
	var amount := Rules.proficiency_bonus(int(hero.get("level", 1)))
	var got := grant_temp_hp(hero, amount)
	_show(gs, hero, "adrenaline_rush", "Adrenaline Rush", {"temp_hp": temp_hp(hero)})
	gs.add_log("combat", "%s surges forward on an Adrenaline Rush (a bonus action)%s; %d of %d left." % [hero["name"],
		": %d Temporary Hit Points" % amount if got else "", rush_left(hero), uses_max(hero)])


# --- rests -------------------------------------------------------------------------------------

static func _short_rest(_gs: Node, ctx: Dictionary) -> void:
	var h: Dictionary = ctx["hero"]
	if int(h.get("rush_used", 0)) > 0:
		h["rush_used"] = 0
		(ctx["told"] as Array).append("%s has Adrenaline Rush again" % h["name"])


static func _long_rest(_gs: Node, ctx: Dictionary) -> void:
	var h: Dictionary = ctx["hero"]
	h.erase("temp_hp")   # Temporary Hit Points last until a Long Rest
	if h.has("ancestry_used"):
		h["ancestry_used"] = 0
	if h.has("rush_used"):
		h["rush_used"] = 0
	if h.get("relentless_used", false):
		h["relentless_used"] = false
		(ctx["told"] as Array).append("%s's Relentless Endurance is back" % h["name"])


# --- the sheet ---------------------------------------------------------------------------------

## Lines for the character sheet: the 0.9.0 species' traits with their uses ("Giant
## Ancestry, Stone's Endurance: 2 of 2 left"), Temporary Hit Points, then what the SRD gives
## the species that isn't played yet ("Not played yet: Darkvision (60 ft), ..."). The older
## species' played traits have their own lines (Luck, Toughness, resistances).
static func sheet_lines(h: Dictionary) -> Array:
	var sp := spec(h)
	if sp == null:
		return []
	var out: Array = []
	for t in sp.traits:
		if not t["played"]:
			continue
		match str(t["id"]):
			"giant_ancestry":
				var a := ancestry(h)
				if not a.is_empty():
					out.append("Giant Ancestry, %s: %d of %d left (a Long Rest)" % [a["name"], ancestry_left(h), uses_max(h)])
			"adrenaline_rush":
				out.append("Adrenaline Rush (dash as a bonus action, +%d temporary HP): %d of %d left" % [uses_max(h), rush_left(h), uses_max(h)])
			"relentless_endurance":
				out.append("Relentless Endurance: %s" % ("used (back on a Long Rest)" if h.get("relentless_used", false) else "ready"))
			"gnomish_cunning":
				out.append("Gnomish Cunning: Advantage on Intelligence, Wisdom and Charisma saves")
			"powerful_build":
				out.append("Powerful Build: Advantage on checks to escape a grapple")
	if temp_hp(h) > 0:
		out.append("Temporary Hit Points: %d" % temp_hp(h))
	var listed: Array = sp.traits.filter(func(t): return not t["played"]).map(func(t): return t["name"])
	if not listed.is_empty():
		out.append("Not played yet: " + ", ".join(listed))
	return out


## One line for the creator: "Goliath traits: Giant Ancestry (Stone's Endurance), Powerful
## Build; listed, not played yet: Large Form" for a choice.
static func traits_line(ch: Dictionary) -> String:
	var sp: GameData.SpeciesSpec = GameData.species.get(str(ch.get("species", "")))
	if sp == null or sp.traits.is_empty():
		return ""
	var played: Array = []
	var listed: Array = []
	for t in sp.traits:
		if not t["played"]:
			listed.append(t["name"])
		elif str(t["id"]) == "giant_ancestry":
			var a: Dictionary = sp.ancestries.get(ancestry_of(ch), {})
			played.append("%s (%s)" % [t["name"], a.get("name", "")])
		else:
			played.append(t["name"])
	return "%s traits: %s%s" % [sp.name, ", ".join(played), ("; listed, not played yet: " + ", ".join(listed)) if not listed.is_empty() else ""]
