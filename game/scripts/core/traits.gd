class_name Traits
extends RefCounted
## Creatures with tricks and the martial and divine features of levels 1-5 (SRD 5.2.1;
## ROADMAP 0.8.0 track T3, docs/DATA.md "Creature traits", "Weapon Mastery", "Fighting
## Styles", "Divine Order"). Hook providers (scripts/core/hooks.gd) and the intents and
## creature-turn parts GameState calls:
##
## - creature traits (monsters.json `traits`): Pack Tactics, the Goblin's extra damage with
##   Advantage, Nimble Escape (Disengage), Undead Fortitude, the Ghast's Stench, typed extra
##   damage (a Ghoul's necrotic bite), riders (the Wolf's Prone bite, the Giant Centipede's
##   poison, the Ghoul's and Ghast's paralysing Claw, the Bugbear's Grab), Multiattack;
## - Weapon Mastery (Fighter and Rogue level 1): Cleave, Graze, Push, Sap, Slow, Topple, Vex;
## - Fighting Styles (Archery, Great Weapon Fighting in Resolve.weapon_damage; Defense in
##   Character.armor_class_for), Divine Order (Thaumaturge's checks; Protector in Character.kit_of);
## - Turn Undead and Sear Undead, Preserve Life and Disciple of Life (Life Domain);
## - the Help action (an attack or a check), Shove (push or Prone), escaping a grapple;
## - surprise: creatures caught asleep by an opening blow roll Initiative with Disadvantage.
##
## State it keeps: on a creature `helped` {by, name} (Help), `sapped` {by}, `slowed` {by},
## `surprised` (true), `turned_by` (a Cleric's id), `grappling` (a hero's id); on a hero
## `vex` {target, turns}, `help_check` {by, name, skills}, `cleave_used` (turn_key()), `stench_safe`
## [creature ids]; GameState.traits_seen {creature key: [trait ids]} (the party has seen it).
## Conditions go through Conditions (T1's engine). Numbers come from game/data/.
##
## 0.12.0 T5, the biomes' creatures (docs/DATA.md "Creature traits"): a swarm's weaker Bites
## once Bloodied and no healing (`swarm`), the Rust Monster's Antennae and Reflexive Antennae on
## nonmagical metal gear (`rust_metal`: a stack's `worn` penalty, Inventory's numbers), the
## Specter's Life Drain (`life_drain`: the hero's `drained` HP maximum, back on a long rest), the
## Sahuagin's Blood Frenzy, the Steam Mephit's Blurred Form, the mephits' Death Burst and
## breath (`breath`: recharge 6, `breath_spent` on the creature until a d6 brings it back).

const DIRS4 := [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT]
const DIRS8 := [Vector2i(-1, -1), Vector2i(0, -1), Vector2i(1, -1), Vector2i(-1, 0), Vector2i(1, 0), Vector2i(-1, 1), Vector2i(0, 1), Vector2i(1, 1)]
## The intents this module handles (GameState.handle_intent sends them here).
const INTENTS := ["help", "shove", "turn_undead", "preserve_life", "escape"]
## Each trait's name for the log, floaters and the examine panel.
const TRAIT_NAMES := {"pack_tactics": "Pack Tactics", "nimble_escape": "Nimble Escape", "advantage_damage": "Ambusher's Edge",
	"undead_fortitude": "Undead Fortitude", "stench": "Stench", "multiattack": "Multiattack", "rider": "", "plus": "",
	"swarm": "Swarm", "rust_metal": "Antennae", "life_drain": "Life Drain", "blood_frenzy": "Blood Frenzy",
	"blurred_form": "Blurred Form", "death_burst": "Death Burst", "breath": "Breath"}


static func install() -> void:
	Hooks.add("d20", "traits", _d20, 100, _wants_d20)
	Hooks.add("attack_hit", "traits", _attack_hit)
	Hooks.add("attack_after", "traits", _attack_after)
	Hooks.add("damaged", "traits", _damaged)
	Hooks.add("healing", "traits", _healing)
	Hooks.add("check_after", "traits", _check_after)
	Hooks.add("turn_start", "traits_flee", _turn_start_flee, 40)   # before conditions skip the turned
	Hooks.add("turn_start", "traits", _turn_start, 60)             # after conditions set Speed 0
	Hooks.add("turn_end", "traits", _turn_end)
	Hooks.add("combat_end", "traits", _combat_end)
	Hooks.add("long_rest", "traits", _long_rest)   # 0.12.0 T5: Life Drain's lost HP maximum comes back


# --- small helpers ------------------------------------------------------------------------

static func spec_of(c: Dictionary) -> GameData.MonsterSpec:
	return GameData.monsters.get(c["key"]) if c.has("key") else null


static func is_hero(gs: Node, c: Dictionary) -> bool:
	return gs.players.has(str(c.get("id", "")))


static func has_trait(c: Dictionary, id: String) -> bool:
	var sp := spec_of(c)
	return sp != null and sp.has_trait(id)


static func trait_of(c: Dictionary, id: String) -> Dictionary:
	var sp := spec_of(c)
	return sp.trait_ids.get(id, {}) if sp != null else {}


## A creature's type ("undead"); heroes are Humanoids.
static func type_of(gs: Node, c: Dictionary) -> String:
	if is_hero(gs, c):
		return "humanoid"
	var sp := spec_of(c)
	return sp.ctype if sp != null else ""


static func size_of(gs: Node, c: Dictionary) -> String:
	if is_hero(gs, c):
		return Character.size_of(c)
	var sp := spec_of(c)
	return sp.size if sp != null else "medium"


static func size_rank(size: String) -> int:
	return GameData.TrickRules.SIZES.find(size)


static func incapacitated(c: Dictionary) -> bool:
	return Conditions.has(c, "incapacitated") or Conditions.has(c, "paralyzed")


## "The goblin" or "Mira".
static func who(gs: Node, c: Dictionary) -> String:
	return str(c["name"]) if is_hero(gs, c) else "The %s" % c["name"]


## The creature's attack used by a hook's `with` ("attack": the stat line's).
static func attack_named(c: Dictionary, with: String) -> Dictionary:
	var sp := spec_of(c)
	if sp == null:
		return {}
	var a = sp.attack(with)
	if a == null and with == "attack" and not sp.attacks.is_empty():
		a = sp.attacks[0]
	return a if a != null else {}


## A trait (or rider) took effect: the party has seen it now. Emits `trait` {actor, key,
## trait, name, first (the first time this delve), target?}. The Presenter floats the name
## the first time; the examine panel lists what traits_seen holds.
static func show_trait(gs: Node, m: Dictionary, id: String, name: String, target: String = "") -> void:
	var key := str(m.get("key", ""))
	var seen: Array = gs.traits_seen.get(key, [])
	var first := not id in seen
	if first:
		seen.append(id)
		gs.traits_seen[key] = seen
	var ev := {"actor": m["id"], "key": key, "trait": id, "name": name, "first": first}
	if target != "":
		ev["target"] = target
	gs._emit("trait", ev)


## A conscious, awake creature (not a hero) at p other than `except_id`.
static func _creature_at(gs: Node, p: Vector2i, except_id: String = "") -> Dictionary:
	var mid: String = gs.monster_at(p)
	if mid == "" or mid == except_id or not gs._awake_ids.has(mid):
		return {}
	return gs.monsters[mid]


## Pack Tactics (SRD 5.2.1): an ally of the attacker within 5 ft of the target, not Incapacitated.
static func pack_ally(gs: Node, m: Dictionary, target: Dictionary) -> bool:
	for d in DIRS8:
		var o := _creature_at(gs, target["pos"] + d, str(m["id"]))
		if not o.is_empty() and not incapacitated(o):
			return true
	return false


# --- d20 Tests -------------------------------------------------------------------------------

## The d20 provider's gate: a creature's attack with Pack Tactics or while Sapped; any hero's
## attack roll or check (Help, Vex, Archery, a Divine Order); a Surprised creature's Initiative.
static func _wants_d20(kind: String, roller: Dictionary, target: Dictionary, attack: String, _more: Dictionary) -> bool:
	match kind:
		"attack":
			if roller.has("key"):
				return roller.has("sapped") or (not target.is_empty() and (has_trait(roller, "pack_tactics") or has_trait(roller, "blood_frenzy")))
			return target.has("helped") or roller.has("vex") or attack == "ranged" or (target.has("key") and has_trait(target, "blurred_form"))
		"check":
			return not roller.has("key")
		"initiative":
			return roller.get("surprised", false)
	return false


static func _d20(gs: Node, t: Dictionary) -> void:
	var roller: Dictionary = t["roller"]
	match str(t["test"]):
		"attack":
			var target: Dictionary = t["target"]
			if roller.has("key"):
				if not target.is_empty() and has_trait(roller, "pack_tactics") and pack_ally(gs, roller, target):
					t["advantage"].append("Pack Tactics")
				if roller.has("sapped"):
					t["disadvantage"].append("Sapped")
				if not target.is_empty() and blood_frenzy(roller, target):
					t["advantage"].append(TRAIT_NAMES["blood_frenzy"])
			else:
				if target.has("key") and blurred(target):
					t["disadvantage"].append(TRAIT_NAMES["blurred_form"])
				var helped = target.get("helped")
				if typeof(helped) == TYPE_DICTIONARY and str(helped["by"]) != str(roller["id"]):
					t["advantage"].append("Help (%s)" % helped["name"])
				var vex = roller.get("vex")
				if typeof(vex) == TYPE_DICTIONARY and str(vex["target"]) == str(target.get("id", "")):
					t["advantage"].append("Vex")
				if str(t["attack"]) == "ranged":
					var archery := int(Character.fighting_style(roller).get("ranged_attack", 0))
					if archery > 0:
						t["bonuses"].append({"amount": archery, "why": "Archery"})
		"check":
			if roller.has("key"):
				return
			var hc = roller.get("help_check")
			if typeof(hc) == TYPE_DICTIONARY and str(t.get("skill", "")) in hc["skills"]:
				t["advantage"].append("Help (%s)" % hc["name"])
			var order := Character.divine_order(roller)
			if not order.is_empty() and str(t.get("ability", "")) == "int" and str(t.get("skill", "")) in order["check_skills"]:
				t["bonuses"].append({"amount": maxi(1, Rules.ability_modifier(int(roller["abilities"]["wis"]))), "why": order["name"]})
		"initiative":
			if roller.get("surprised", false):
				t["disadvantage"].append("Surprised")


# --- damage, hits and riders -----------------------------------------------------------------

## Extra damage on a creature's hit: the Goblin's 1d4 with Advantage, and an attack's damage
## of another type (`plus`: a Ghoul's 1d6 necrotic).
static func _attack_hit(gs: Node, ctx: Dictionary) -> void:
	var m: Dictionary = ctx["attacker"]
	if not m.has("key"):
		return
	var sp := spec_of(m)
	if sp == null or not sp.hit_extras:
		return   # the common creature: nothing to add
	var with := str(ctx["with"])
	var a := attack_named(m, with) if str(ctx["attack"]) == "melee" else {}
	var type := str(a.get("damage_type", m.get("damage_type", "")))
	if str(ctx["attack"]) == "ranged" and typeof(m.get("ranged")) == TYPE_DICTIONARY:
		type = str(m["ranged"].get("damage_type", type))
	for p in a.get("plus", []):
		ctx["extra"].append({"dice": str(p.get("dice", "")), "amount": int(p.get("amount", 0)), "type": str(p["type"]), "why": str(p["type"])})
	var adv := trait_of(m, "advantage_damage")
	if not adv.is_empty() and int(ctx["mode"]) > 0:
		ctx["extra"].append({"dice": str(adv["dice"]), "type": type, "why": "Advantage"})
		show_trait(gs, m, "advantage_damage", TRAIT_NAMES["advantage_damage"], str(ctx["target"].get("id", "")))


static func _attack_after(gs: Node, ctx: Dictionary) -> void:
	var a: Dictionary = ctx["attacker"]
	var target: Dictionary = ctx["target"]
	if a.has("key"):
		a.erase("sapped")   # its next attack roll had the Disadvantage
		var sp := spec_of(a)
		if sp == null:
			return
		if sp.trait_ids.has("pack_tactics") and pack_ally(gs, a, target):
			show_trait(gs, a, "pack_tactics", TRAIT_NAMES["pack_tactics"], str(target["id"]))
		if sp.trait_ids.has("blood_frenzy") and int(target["hp"]) + (int(ctx["damage"]) if ctx["hit"] else 0) < int(target["max_hp"]):
			show_trait(gs, a, "blood_frenzy", TRAIT_NAMES["blood_frenzy"], str(target["id"]))
		if sp.trait_ids.has("life_drain") and ctx["hit"] and int(ctx["damage"]) > 0 and is_hero(gs, target) \
				and str(ctx["with"]) == str(sp.trait_ids["life_drain"]["attack"]):
			_life_drain(gs, a, target, int(ctx["damage"]))
		if sp.riders and ctx["hit"] and str(ctx["attack"]) == "melee" and int(target["hp"]) > 0:
			var atk := attack_named(a, str(ctx["with"]))
			if atk.has("rider"):
				_rider(gs, a, target, atk)
		return
	# a hero attacked
	var tid := str(target["id"])
	var helped = target.get("helped")
	if typeof(helped) == TYPE_DICTIONARY and str(helped["by"]) != str(a["id"]):
		target.erase("helped")   # used by this attack roll
	var vex = a.get("vex")
	if typeof(vex) == TYPE_DICTIONARY and str(vex["target"]) == tid:
		a.erase("vex")
	if gs.mode != "combat" and not target.get("awake", true):
		_surprise(gs, target)
	if target.has("key") and blurred(target):
		show_trait(gs, target, "blurred_form", TRAIT_NAMES["blurred_form"], str(a["id"]))
	if ctx["hit"] and gs.monsters.has(tid) and has_trait(target, "rust_metal"):
		_reflexive_antennae(gs, target, a)
	if str(ctx["attack"]) == "spell":
		return
	var wid := Character.weapon_id_named(str(ctx["with"]))
	var mastery := Character.mastery_of(a, wid)
	if mastery != "":
		_mastery(gs, a, target, wid, mastery, ctx)


## A sleeping creature that first notices the party as it walks in, out of a fight, was caught
## asleep (0.8.0 plan: "creatures caught asleep roll Initiative with Disadvantage"; SRD 5.2.1
## Surprise). One woken by noise (a forced door) heard them coming and is not surprised.
static func caught_asleep(gs: Node, m: Dictionary) -> void:
	if m.get("awake", false) or m.get("surprised", false):
		return
	m["surprised"] = true
	gs._emit("surprised", {"actor": m["id"]})


## An opening blow on a creature that hadn't noticed the party: it, and every creature asleep
## in its room, is surprised (SRD 5.2.1 Surprise: Disadvantage on its Initiative roll).
static func _surprise(gs: Node, m: Dictionary) -> void:
	var marked: Array = []
	if not m.get("surprised", false):
		m["surprised"] = true
		marked.append(m["id"])
	var room := int(m.get("room", -1))
	if room >= 0:
		for mid in gs.monsters:
			var o: Dictionary = gs.monsters[mid]
			if int(o.get("room", -2)) == room and not o.get("awake", false) and not o.get("surprised", false):
				o["surprised"] = true
				marked.append(mid)
	for mid in marked:
		gs._emit("surprised", {"actor": mid})


## A creature's rider on a hit (monsters.json traits: a condition, maybe after a save).
static func _rider(gs: Node, m: Dictionary, hero: Dictionary, atk: Dictionary) -> void:
	var rd: Dictionary = atk["rider"]
	var cond := str(rd["condition"])
	if rd.has("sizes") and not size_of(gs, hero) in rd["sizes"]:
		return
	if type_of(gs, hero) in rd.get("not_types", []) or str(hero.get("species", "")) in rd.get("not_species", []):
		return
	if rd.has("save"):
		var ab := str(rd["save"]["ability"])
		var dc := int(rd["save"]["dc"])
		var r := Resolve.saving_throw(gs, hero, ab, dc, {"source": m, "with": str(atk["id"])})
		var ev := {"actor": hero["id"], "by": m["id"], "attacker_key": m["key"], "ability": ab, "dc": dc, "natural": r["natural"],
			"modifier": r["modifier"], "total": r["total"], "success": r["success"], "condition": cond, "with": str(atk["id"])}
		Resolve.add_save_keys(ev, r, {})
		gs._emit("rider_save", ev)
		gs.add_log("roll", "%s makes a %s save against the %s's %s%s: %d%+d = %d vs DC %d, %s." % [hero["name"], Rules.ABILITY_NAMES[ab], m["name"],
			str(atk["name"]).to_lower(), Resolve.save_words(r), r["natural"], r["modifier"], r["total"], dc, "SUCCESS" if r["success"] else "FAILURE"])
		if r["success"]:
			return
	if cond == "grappled":
		var held := str(m.get("grappling", ""))
		if held != "" and held != str(hero["id"]) and gs.players.has(held):
			release(gs, gs.players[held], m)   # one creature at a time
	var owner := str(m["id"]) if str(rd.get("owner", "target")) == "self" else str(hero["id"])
	if Conditions.apply(gs, hero, cond, {"id": m["id"], "name": m["name"]}, {"until": str(rd.get("until", "permanent")), "owner": owner}):
		if cond == "grappled":
			m["grappling"] = hero["id"]
		show_trait(gs, m, "rider_" + str(atk["id"]), "%s: %s" % [atk["name"], (GameData.condition(cond).name if GameData.condition(cond) != null else cond.capitalize())], str(hero["id"]))


## Undead Fortitude (Zombie), and a damaged turned creature shaking off Turn Undead.
static func _damaged(gs: Node, ctx: Dictionary) -> void:
	var c: Dictionary = ctx["target"]
	if ctx.get("hero", false) or int(ctx["amount"]) <= 0:
		return
	if c.has("turned_by"):
		_end_turning(gs, c, "the pain breaks the holy dread")
	var sw := trait_of(c, "swarm")
	if not sw.is_empty() and int(c["hp"]) > 0 and int(c["hp"]) * 2 <= int(c["max_hp"]) and str(c["damage"]) != str(sw["bloodied_damage"]):
		c["damage"] = str(sw["bloodied_damage"])   # SRD 5.2.1: its Bites do less once it is Bloodied
		show_trait(gs, c, "swarm", "Swarm: Bloodied")
		gs.add_log("combat", "The %s thins out: its bites do %s now (Bloodied)." % [c["name"], c["damage"]])
	if int(c["hp"]) <= 0 and ctx["was_up"] and has_trait(c, "death_burst"):
		_death_burst(gs, c)
	var uf := trait_of(c, "undead_fortitude")
	if uf.is_empty() or int(c["hp"]) > 0 or not ctx["was_up"]:
		return
	var type := str(ctx["type"])
	if ctx["crit"] or type in uf.get("except", []):
		show_trait(gs, c, "undead_fortitude", TRAIT_NAMES["undead_fortitude"])
		gs.add_log("combat", "The %s's Undead Fortitude fails it (%s)." % [c["name"], "a critical hit" if ctx["crit"] else type + " damage"])
		return
	var dc := int(uf["dc"]) + int(ctx["amount"])
	var r := Resolve.saving_throw(gs, c, "con", dc, {"source": ctx.get("source", {}), "with": "undead_fortitude"})
	var ev := {"actor": c["id"], "actor_key": c["key"], "by": str(ctx.get("source", {}).get("id", "")), "ability": "con", "dc": dc,
		"natural": r["natural"], "modifier": r["modifier"], "total": r["total"], "success": r["success"], "damage": 0, "with": "undead_fortitude"}
	if c.has("pos"):
		ev["from"] = c["pos"]
		ev["to"] = c["pos"]
	Resolve.add_save_keys(ev, r, {})
	gs._emit("save", ev)
	show_trait(gs, c, "undead_fortitude", TRAIT_NAMES["undead_fortitude"])
	if r["success"]:
		c["hp"] = 1
		gs.add_log("combat", "The %s should fall, but it doesn't: Undead Fortitude (Constitution save %d%+d = %d vs DC %d). It stands with 1 HP." % [
			c["name"], r["natural"], r["modifier"], r["total"], dc])
	else:
		gs.add_log("combat", "The %s's Undead Fortitude fails (Constitution save %d vs DC %d)." % [c["name"], r["total"], dc])


## Disciple of Life (Life Domain, Cleric 3): a spell cast with a slot heals 2 + the slot's level more.
static func _healing(gs: Node, ctx: Dictionary) -> void:
	if typeof(ctx.get("target")) == TYPE_DICTIONARY and ctx["target"].has("key") and has_trait(ctx["target"], "swarm"):
		ctx["amount"] = 0   # SRD 5.2.1 Swarm: it can't regain Hit Points
		return
	var slot := int(ctx.get("slot_level", 0))
	if slot <= 0 or int(ctx["amount"]) <= 0 or not gs.players.has(str(ctx["by"])):
		return
	var healer: Dictionary = gs.players[str(ctx["by"])]
	if Character.has_feature(healer, "disciple_of_life"):
		ctx["amount"] = int(ctx["amount"]) + Character.feature("disciple_of_life").amount + slot


static func _check_after(_gs: Node, ctx: Dictionary) -> void:
	var hc = ctx["roller"].get("help_check")
	if typeof(hc) == TYPE_DICTIONARY and str(ctx["skill"]) in hc["skills"]:
		ctx["roller"].erase("help_check")   # used by this check


# --- Weapon Mastery ----------------------------------------------------------------------

## The ability modifier a hero attacked with: Dexterity for a ranged weapon, the better of
## Strength and Dexterity for a Finesse one, else Strength.
static func attack_mod(hero: Dictionary, weapon_id: String) -> int:
	var w: GameData.WeaponSpec = GameData.weapons.get(weapon_id)
	var st := Rules.ability_modifier(int(hero["abilities"]["str"]))
	var dx := Rules.ability_modifier(int(hero["abilities"]["dex"]))
	if w != null and w.is_ranged():
		return dx
	return maxi(st, dx) if w != null and w.finesse else st


static func _mastery(gs: Node, hero: Dictionary, m: Dictionary, wid: String, mastery: String, ctx: Dictionary) -> void:
	var mid := str(m["id"])
	var alive: bool = gs.monsters.has(mid)
	var name: String = GameData.tricks.masteries[mastery]["name"]
	var hit: bool = ctx["hit"]
	var dealt := int(ctx["damage"]) > 0
	var type := str(hero.get("damage_type", ""))
	if GameData.weapons.has(wid) and GameData.weapons[wid].is_ranged():
		var opt := Character.ranged_option(hero)
		type = str(opt.get("damage_type", type))
	match mastery:
		"graze":
			var mod := attack_mod(hero, wid)
			if hit or not alive or mod <= 0:
				return
			var d := Resolve.adjust_damage(gs, m, mod, type, hero)
			gs._emit("mastery", {"actor": hero["id"], "target": mid, "mastery": mastery, "damage": int(d["amount"])})
			gs.add_log("combat", "%s's %s still grazes the %s: %d damage (Graze)." % [hero["name"], hero["weapon"], m["name"], int(d["amount"])])
			Resolve.take_damage(gs, m, int(d["amount"]), type, hero)
			gs._monster_fell_check(m)
		"vex":
			if hit and dealt and alive:
				hero["vex"] = {"target": mid, "turns": 2 if gs.mode == "combat" and gs.current_actor() == hero["id"] else 1}
				gs._emit("mastery", {"actor": hero["id"], "target": mid, "mastery": mastery})
				gs.add_log("combat", "%s's next attack on the %s has Advantage (Vex)." % [hero["name"], m["name"]])
		"sap":
			if hit and alive:
				m["sapped"] = {"by": hero["id"]}
				gs._emit("mastery", {"actor": hero["id"], "target": mid, "mastery": mastery})
				gs.add_log("combat", "The %s reels: Disadvantage on its next attack (Sap)." % m["name"])
		"slow":
			if hit and dealt and alive:
				var feet := int(GameData.tricks.masteries[mastery].get("feet", 10))
				m["slowed"] = {"by": hero["id"], "squares": feet / GameData.heroes.feet_per_square}
				gs._emit("mastery", {"actor": hero["id"], "target": mid, "mastery": mastery})
				gs.add_log("combat", "The %s is slowed by %d feet until %s's next turn (Slow)." % [m["name"], feet, hero["name"]])
		"topple":
			if hit and alive:
				var dc := 8 + attack_mod(hero, wid) + Rules.proficiency_bonus(int(hero.get("level", 1)))
				var r := Resolve.saving_throw(gs, m, "con", dc, {"source": hero, "with": "topple"})
				var ev := {"actor": mid, "actor_key": m["key"], "by": hero["id"], "from": hero["pos"], "to": m["pos"], "ability": "con", "dc": dc,
					"natural": r["natural"], "modifier": r["modifier"], "total": r["total"], "success": r["success"], "damage": 0, "with": "topple"}
				Resolve.add_save_keys(ev, r, {})
				gs._emit("save", ev)
				gs.add_log("combat", "%s tries to topple the %s: Constitution save%s %d%+d = %d vs DC %d, %s." % [hero["name"], m["name"],
					Resolve.save_words(r), r["natural"], r["modifier"], r["total"], dc, "it keeps its feet" if r["success"] else "it goes down"])
				if not r["success"] and Conditions.apply(gs, m, "prone", {"id": hero["id"], "name": hero["name"]}, {"until": "permanent"}):
					gs._emit("mastery", {"actor": hero["id"], "target": mid, "mastery": mastery})
		"push":
			var max_size := str(GameData.tricks.masteries[mastery].get("max_size", "large"))
			if hit and alive and size_rank(size_of(gs, m)) <= size_rank(max_size):
				var feet := int(GameData.tricks.masteries[mastery].get("feet", 10))
				var moved := push(gs, m, m["pos"] - hero["pos"], feet / GameData.heroes.feet_per_square)
				if moved > 0:
					gs._emit("mastery", {"actor": hero["id"], "target": mid, "mastery": mastery, "squares": moved})
					gs.add_log("combat", "%s drives the %s back %d feet (Push)." % [hero["name"], m["name"], moved * GameData.heroes.feet_per_square])
		"cleave":
			if hit and str(ctx["attack"]) == "melee" and (gs.mode != "combat" or str(hero.get("cleave_used", "")) != turn_key(gs)):
				_cleave(gs, hero, m, wid)


## Which turn it is ("round:turn"; "" out of a fight): a once-a-turn use (Cleave) marks it.
static func turn_key(gs: Node) -> String:
	return "%d:%d" % [gs.round_num, gs.turn_index] if gs.mode == "combat" else ""


## Pushes creature `m` up to `squares` straight along `dir` (each square open, empty floor).
## Returns how many squares it moved.
static func push(gs: Node, m: Dictionary, dir: Vector2i, squares: int) -> int:
	var step := Vector2i(signi(dir.x), signi(dir.y))
	if step == Vector2i.ZERO:
		return 0
	var moved := 0
	for i in squares:
		var next: Vector2i = m["pos"] + step
		if not gs._monster_can_enter(next):
			break
		gs.move_monster(str(m["id"]), next)
		moved += 1
	return moved


## Cleave: a second creature within 5 ft of the first and in the hero's reach takes an attack
## roll; on a hit the weapon's damage dice (no ability modifier unless it is negative). Once a turn.
static func _cleave(gs: Node, hero: Dictionary, first: Dictionary, wid: String) -> void:
	var other := {}
	for d in DIRS4:
		var o := _creature_at(gs, hero["pos"] + d, str(first["id"]))
		if not o.is_empty() and Rules.squares_between(o["pos"], first["pos"]) <= 1:
			other = o
			break
	if other.is_empty():
		return
	hero["cleave_used"] = turn_key(gs)
	var test := Resolve.attack_test(gs, hero, other, "melee")
	var r := Resolve.roll_attack(gs, int(hero["attack_bonus"]), int(other["ac"]), test, Character.is_lucky(hero), Character.crit_on(hero))
	var dmg := 0
	var d := Resolve.NO_ADJUST
	var mod := attack_mod(hero, wid)
	var expr: String = GameData.weapons[wid].damage + ("%+d" % mod if mod < 0 else "")
	if r["hit"]:
		dmg = Resolve.weapon_damage(gs, hero, expr, r["crit"], wid)
		d = Resolve.adjust_damage(gs, other, dmg, str(hero.get("damage_type", "")), hero)
		dmg = int(d["amount"])
	var ev := {"attacker": hero["id"], "target": other["id"], "hit": r["hit"], "crit": r["crit"], "damage": dmg, "natural": r["natural"],
		"bonus": int(hero["attack_bonus"]) + int(test["flat"]), "total": r["total"], "ac": int(r["ac"]), "mastery": "cleave"}
	if int(test["mode"]) != 0:
		ev["mode"] = int(test["mode"])
		ev["rolls"] = r["rolls"]
	if d["adjust"] != "":
		ev["adjust"] = d["adjust"]
	gs._emit("mastery", {"actor": hero["id"], "target": other["id"], "mastery": "cleave"})
	gs._emit("attack", ev)
	gs.add_log("combat", "%s cleaves on into the %s: %s (rolled %d, total %d vs AC %d, Cleave)." % [hero["name"], other["name"],
		("%d damage" % dmg) if r["hit"] else "a miss", r["natural"], r["total"], r["ac"]])
	if r["hit"]:
		Resolve.take_damage(gs, other, dmg, str(hero.get("damage_type", "")), hero, r["crit"])
	gs._monster_fell_check(other)
	if gs.monsters.has(str(other["id"])):
		gs._wake(str(other["id"]), "is attacked")


# --- turns ----------------------------------------------------------------------------------

## A turned Undead flees from the Cleric on its turn (it can't act: Incapacitated).
static func _turn_start_flee(gs: Node, ctx: Dictionary) -> void:
	var c: Dictionary = ctx["creature"]
	if ctx.get("hero", false) or not c.has("turned_by"):
		return
	var cleric := turned_from(gs, c)
	if cleric.is_empty():
		_end_turning(gs, c, "the Cleric's power fails")
		return
	c["has_reaction"] = false
	var steps := creature_speed(gs, c)
	var id := str(c["id"])
	for i in steps:
		var best := Vector2i.ZERO
		var best_d := Rules.squares_between(c["pos"], cleric["pos"])
		for d in DIRS4:
			var p: Vector2i = c["pos"] + d
			var dist := Rules.squares_between(p, cleric["pos"])
			if dist > best_d and gs._monster_can_enter(p):
				best = d
				best_d = dist
		if best == Vector2i.ZERO:
			break
		if not gs._opportunity_attacks_on_monster(c, c["pos"] + best) or gs.mode != "combat":
			return   # it fell as it fled
		if not c.has("turned_by"):
			return   # a blow as it fled broke the turning: the rest of its turn is its own
		gs.move_monster(id, c["pos"] + best)
	if gs.monsters.has(id):
		ctx["skip"] = "turned"
		gs.add_log("combat", "The %s cowers from %s's holy symbol." % [c["name"], cleric["name"]])


## The Cleric a turned creature flees from on its turn, or {} (not turned, or the turning
## fails at its turn's start: the Cleric down, dead or Incapacitated). Pure.
static func turned_from(gs: Node, c: Dictionary) -> Dictionary:
	if not c.has("turned_by"):
		return {}
	var cleric: Dictionary = gs.players.get(str(c["turned_by"]), {})
	if cleric.is_empty() or int(cleric["hp"]) <= 0 or cleric.get("dead", false) or incapacitated(cleric):
		return {}
	return cleric


static func _turn_start(gs: Node, ctx: Dictionary) -> void:
	var c: Dictionary = ctx["creature"]
	var id := str(ctx["actor"])
	_check_grapples(gs)
	if not ctx.get("hero", false):
		c.erase("surprised")
		if c.get("breath_spent", false) and has_trait(c, "breath"):
			_recharge(gs, c)
		return
	# effects that last "until the start of your next turn"
	for mid in gs._awake_ids:
		var m: Dictionary = gs.monsters[mid]
		for key in ["helped", "sapped", "slowed"]:
			if typeof(m.get(key)) == TYPE_DICTIONARY and str(m[key]["by"]) == id:
				m.erase(key)
	for hid in gs.players:
		var hc = gs.players[hid].get("help_check")
		if typeof(hc) == TYPE_DICTIONARY and str(hc["by"]) == id:
			gs.players[hid].erase("help_check")
	if not ctx.get("acting", true) or int(c["hp"]) <= 0:
		return
	# Prone: Conditions' own turn_start stands the hero up (half its Speed)
	_stench(gs, c)


## The Ghast's Stench (SRD 5.2.1): a creature that starts its turn within 5 ft makes a Con
## save or is Poisoned until the start of its next turn; on a success it is safe from that
## ghast's Stench (24 hours: the rest of the delve).
static func _stench(gs: Node, hero: Dictionary) -> void:
	for d in DIRS8:
		var g := _creature_at(gs, hero["pos"] + d)
		if g.is_empty() or not has_trait(g, "stench") or str(g["id"]) in hero.get("stench_safe", []):
			continue
		var dc := int(trait_of(g, "stench")["dc"])
		var r := Resolve.saving_throw(gs, hero, "con", dc, {"source": g, "with": "stench"})
		var ev := {"actor": hero["id"], "by": g["id"], "attacker_key": g["key"], "ability": "con", "dc": dc, "natural": r["natural"],
			"modifier": r["modifier"], "total": r["total"], "success": r["success"], "condition": "poisoned", "with": "stench"}
		Resolve.add_save_keys(ev, r, {})
		gs._emit("rider_save", ev)
		show_trait(gs, g, "stench", TRAIT_NAMES["stench"], str(hero["id"]))
		gs.add_log("roll", "The %s's stench: %s makes a Constitution save, %d vs DC %d, %s." % [g["name"], hero["name"], r["total"], dc, "SUCCESS" if r["success"] else "FAILURE"])
		if r["success"]:
			var safe: Array = hero.get("stench_safe", [])
			safe.append(g["id"])
			hero["stench_safe"] = safe
		else:
			Conditions.apply(gs, hero, "poisoned", {"id": g["id"], "name": g["name"]}, {"until": "turn_start", "owner": hero["id"]})


static func _turn_end(_gs: Node, ctx: Dictionary) -> void:
	if not ctx.get("hero", false):
		return
	var c: Dictionary = ctx["creature"]
	var vex = c.get("vex")
	if typeof(vex) == TYPE_DICTIONARY:
		vex["turns"] = int(vex["turns"]) - 1
		if int(vex["turns"]) <= 0:
			c.erase("vex")


static func _combat_end(gs: Node, _ctx: Dictionary) -> void:
	for mid in gs.monsters:
		var m: Dictionary = gs.monsters[mid]
		for key in ["helped", "sapped", "slowed", "surprised", "grappling", "breath_spent"]:
			m.erase(key)
		if m.has("turned_by"):
			_end_turning(gs, m, "")
	for hid in gs.players:
		for key in ["vex", "help_check", "cleave_used"]:
			gs.players[hid].erase(key)
		if Conditions.has(gs.players[hid], "grappled"):
			Conditions.remove(gs, gs.players[hid], "grappled")   # no grapple outlasts the fight (its grappler let go)


## A grapple ends when the grappler is gone, Incapacitated or more than 5 ft away (SRD 5.2.1 Grappling).
static func _check_grapples(gs: Node) -> void:
	for hid in gs.players:
		var h: Dictionary = gs.players[hid]
		if not h.has("conditions") or not Conditions.has(h, "grappled"):
			continue
		var g := grappler_of(gs, h)
		if g.is_empty() or incapacitated(g) or Rules.squares_between(g["pos"], h["pos"]) > 1 or not g.get("awake", false):
			release(gs, h, g)


## The creature grappling hero `h`, or {}.
static func grappler_of(gs: Node, h: Dictionary) -> Dictionary:
	for mid in gs._awake_ids:
		if str(gs.monsters[mid].get("grappling", "")) == str(h["id"]):
			return gs.monsters[mid]
	return {}


## Ends the grapple on hero `h` (g: the grappler, or {} when it is gone).
static func release(gs: Node, h: Dictionary, g: Dictionary) -> void:
	if not g.is_empty():
		g.erase("grappling")
		Conditions.remove(gs, h, "grappled", str(g["id"]))
	else:
		Conditions.remove(gs, h, "grappled")


static func _end_turning(gs: Node, c: Dictionary, why: String) -> void:
	var by := str(c["turned_by"])
	c.erase("turned_by")
	Conditions.remove(gs, c, "frightened", by)
	Conditions.remove(gs, c, "incapacitated", by)
	if why != "":
		gs.add_log("combat", "The %s is turned no longer: %s." % [c["name"], why])


# --- creatures' turns (GameState._monster_turn) -------------------------------------------------

## How far a creature moves this turn: its Speed, 10 ft less while Slowed (Slow), 0 with Speed
## 0 (Grappled, Paralyzed, Restrained); a Prone one stands up first for half its Speed.
static func creature_speed(gs: Node, m: Dictionary) -> int:
	if Conditions.has(m, "prone") and not Conditions.speed_zero(m):
		# Conditions' turn_start stands it up; asked outside one (a test, a flee), stand it up here
		@warning_ignore("integer_division")
		m["stood_up"] = int(m.get("stood_up", 0)) + int(m["speed"]) / 2
		Conditions.stand_up(gs, m)
	var speed := Conditions.steps_for_turn(m)   # its Speed; 0 with Speed 0, less after standing up
	if typeof(m.get("slowed")) == TYPE_DICTIONARY:
		speed = maxi(0, speed - int(m["slowed"]["squares"]))
	return speed


## The Speed creature_speed() would give `m` at the start of its turn, without standing it
## up or touching anything (the intent preview): a Prone creature pays half its Speed.
static func creature_speed_preview(_gs: Node, m: Dictionary) -> int:
	var stood := int(m.get("stood_up", 0))
	if Conditions.has(m, "prone") and not Conditions.speed_zero(m):
		@warning_ignore("integer_division")
		stood += int(m["speed"]) / 2
	var speed := int(m["speed"]) if not m.has("conditions") and stood == 0 else maxi(0, Conditions.speed(m) - stood)
	if typeof(m.get("slowed")) == TYPE_DICTIONARY:
		speed = maxi(0, speed - int(m["slowed"]["squares"]))
	return speed


## A creature's turn when a trait plays it (true: the turn is done): escape_plan(), then
## play_escape(). Kept for callers that ask a trait first.
static func creature_turn(gs: Node, m: Dictionary) -> bool:
	var plan := escape_plan(gs, m)
	if plan.is_empty():
		return false
	play_escape(gs, m, plan)
	return true


## Nimble Escape (Goblin), as a choice: next to a hero with a bow, it Disengages (a Bonus
## Action), steps back to a square with a clear shot and no hero within 5 ft, and shoots.
## {kind: "escape", trait, path: Array[Vector2i], target: the hero it shoots from there ("" if
## none)}, or {} when it wouldn't. Pure but for its Speed: `preview` asks
## creature_speed_preview(); the turn asks creature_speed() as it always did.
static func escape_plan(gs: Node, m: Dictionary, preview: bool = false) -> Dictionary:
	if not has_trait(m, "nimble_escape") or typeof(m.get("ranged")) != TYPE_DICTIONARY or not GameData.balance.monsters_shoot:
		return {}
	if not _hero_near(gs, m["pos"]):
		return {}
	var steps := creature_speed_preview(gs, m) if preview else creature_speed(gs, m)
	var normal := int(m["ranged"]["normal"]) / GameData.heroes.feet_per_square
	# breadth-first over open squares within its speed, nearest first, in a fixed order
	var seen := {m["pos"]: Vector2i(-99999, -99999)}
	var frontier: Array = [m["pos"]]
	var goal := Vector2i(-99999, -99999)
	for depth in steps:
		var next: Array = []
		for p in frontier:
			for d in DIRS4:
				var q: Vector2i = p + d
				if seen.has(q) or not gs._monster_can_enter(q):
					continue
				seen[q] = p
				next.append(q)
				if goal.x == -99999 and not _hero_near(gs, q) and _shot_from(gs, q, normal) != "":
					goal = q
		if goal.x != -99999 or next.is_empty():
			break
		frontier = next
	if goal.x == -99999:
		return {}
	var path: Array = []
	var p := goal
	while p != m["pos"]:
		path.push_front(p)
		p = seen[p]
	return {"kind": "escape", "trait": "nimble_escape", "path": path, "target": _shot_from(gs, goal, normal)}


## Plays escape_plan()'s choice: Disengage, the steps, then the shot from where it lands.
static func play_escape(gs: Node, m: Dictionary, plan: Dictionary) -> void:
	var normal := int(m["ranged"]["normal"]) / GameData.heroes.feet_per_square
	show_trait(gs, m, "nimble_escape", TRAIT_NAMES["nimble_escape"])
	gs._emit("disengage", {"actor": m["id"], "bonus": true})
	gs.add_log("combat", "The %s slips away (Nimble Escape: Disengage as a bonus action)." % m["name"])
	for q in plan["path"]:
		gs.move_monster(str(m["id"]), q)
	m["lost_turns"] = 0
	var shot := _shot_from(gs, m["pos"], normal)
	if shot != "":
		Resolve.monster_ranged(gs, m, gs.players[shot])
	gs._check_party_fallen()


## A conscious hero within 5 ft of p (any of the eight squares around it).
static func _hero_near(gs: Node, p: Vector2i) -> bool:
	for d in DIRS8:
		var hid: String = gs.player_at(p + d)
		if hid != "" and int(gs.players[hid]["hp"]) > 0:
			return true
	return false


## The nearest conscious hero a creature at p could shoot within `normal` squares, or "".
static func _shot_from(gs: Node, p: Vector2i, normal: int) -> String:
	var best := ""
	var best_d := 0
	for hid in gs.living_players():
		var d := Rules.squares_between(p, gs.players[hid]["pos"])
		if d <= normal and (best == "" or d < best_d) and gs.can_see(p, gs.players[hid]["pos"]):
			best = hid
			best_d = d
	return best


## A creature's melee turn on `hero`: its Multiattack, or the attack whose rider pays now
## (a Ghoul's Claw on a hero who can be paralysed while another creature stands by to
## strike), or its stat line's attack (Resolve.monster_melee). melee_choice() decides.
static func creature_melee(gs: Node, m: Dictionary, hero: Dictionary) -> void:
	var choice := melee_choice(gs, m, hero)
	if str(choice["kind"]) == "breath":
		breathe(gs, m, hero)
		return
	_blows(gs, m, hero, choice)
	if has_trait(m, "rust_metal") and gs.monsters.has(str(m["id"])) and not gs.game_over:
		_antennae_turn(gs, m, hero)   # the rest of its Multiattack: Antennae twice


static func _blows(gs: Node, m: Dictionary, hero: Dictionary, choice: Dictionary) -> void:
	match str(choice["kind"]):
		"plain":
			Resolve.monster_melee(gs, m, hero)
			return
		"rider":
			Resolve.monster_melee(gs, m, hero, false, choice["attack"])
			return
	var sp := spec_of(m)
	if bool(choice["multi"]):
		show_trait(gs, m, "multiattack", TRAIT_NAMES["multiattack"])
	var target := hero
	for aid in choice["seq"]:
		if not gs.monsters.has(str(m["id"])) or gs.game_over:
			return
		if int(target["hp"]) <= 0:
			target = _next_victim(gs, m)
			if target.is_empty():
				return
		Resolve.monster_melee(gs, m, target, false, sp.attack(str(aid)))


## Which blow creature `m` would strike `hero` with (pure; creature_melee() and the intent
## preview): {kind: "plain" (its stat line's attack) | "rider" (attack: the attack whose rider
## pays now) | "sequence" (seq: attack ids, multi: true for a Multiattack), name: the
## attack's name ("" for the stat line's)}.
static func melee_choice(gs: Node, m: Dictionary, hero: Dictionary) -> Dictionary:
	var sp := spec_of(m)
	var br := trait_of(m, "breath")
	if not br.is_empty() and not m.get("breath_spent", false) and not breath_victims(gs, m, hero["pos"]).is_empty():
		return {"kind": "breath", "name": str(br["name"])}   # 0.12.0 T5: its breath, while charged, at whoever stands in the cone
	if sp == null or sp.attacks.is_empty():
		return {"kind": "plain", "name": ""}
	var rider_attack := {}
	for a in sp.attacks:
		if a.has("rider") and a != sp.attacks[0]:
			rider_attack = a
	if not rider_attack.is_empty() and _rider_worth(gs, m, hero, rider_attack):
		return {"kind": "rider", "attack": rider_attack, "name": str(rider_attack.get("name", ""))}
	var seq: Array = sp.multiattack if not sp.multiattack.is_empty() else [sp.attacks[0]["id"]]
	return {"kind": "sequence", "seq": seq, "multi": sp.multiattack.size() > 1, "name": str(sp.attacks[0].get("name", ""))}


## A rider attack is worth its weaker damage when the hero can suffer it, doesn't already,
## and another creature stands next to the hero to take advantage.
static func _rider_worth(gs: Node, m: Dictionary, hero: Dictionary, a: Dictionary) -> bool:
	var rd: Dictionary = a["rider"]
	if Conditions.has(hero, str(rd["condition"])) or str(hero.get("species", "")) in rd.get("not_species", []) or type_of(gs, hero) in rd.get("not_types", []):
		return false
	return pack_ally(gs, m, hero)


## Another conscious hero in the creature's reach (four squares), or {}.
static func _next_victim(gs: Node, m: Dictionary) -> Dictionary:
	for d in DIRS4:
		var hid: String = gs.player_at(m["pos"] + d)
		if hid != "" and int(gs.players[hid]["hp"]) > 0:
			return gs.players[hid]
	return {}


# --- 0.12.0 T5: the biomes' creatures ---------------------------------------------------------

## Blood Frenzy (Sahuagin Warrior): Advantage on attack rolls against a creature that doesn't
## have all its Hit Points.
static func blood_frenzy(m: Dictionary, target: Dictionary) -> bool:
	return has_trait(m, "blood_frenzy") and int(target.get("hp", 0)) < int(target.get("max_hp", 0))


## Blurred Form (Steam Mephit): attack rolls against it have Disadvantage unless it is Incapacitated.
static func blurred(c: Dictionary) -> bool:
	return has_trait(c, "blurred_form") and not incapacitated(c)


## Life Drain (Specter): the hero's Hit Point maximum drops by the damage taken (never below 1,
## ours); `drained` keeps the loss until a long rest gives it back.
static func _life_drain(gs: Node, m: Dictionary, hero: Dictionary, amount: int) -> void:
	var cut := mini(amount, int(hero["max_hp"]) - 1)
	if cut <= 0:
		return
	hero["max_hp"] = int(hero["max_hp"]) - cut
	hero["hp"] = mini(int(hero["hp"]), int(hero["max_hp"]))
	hero["drained"] = int(hero.get("drained", 0)) + cut
	show_trait(gs, m, "life_drain", TRAIT_NAMES["life_drain"], str(hero["id"]))
	gs.add_log("combat", "The %s drinks %s's life: their Hit Point maximum drops by %d to %d until a long rest." % [m["name"], hero["name"], cut, hero["max_hp"]])


static func _long_rest(_gs: Node, ctx: Dictionary) -> void:
	var h: Dictionary = ctx["hero"]
	var d := int(h.get("drained", 0))
	if d > 0:
		h["max_hp"] = int(h["max_hp"]) + d
		h["hp"] = int(h["max_hp"])   # the rest already healed it to the lower maximum
		h.erase("drained")


## A recharge roll at the start of the creature's turn (SRD 5.2.1 Recharge X-6): a d6 of at
## least the trait's number brings its breath back.
static func _recharge(gs: Node, c: Dictionary) -> void:
	var br := trait_of(c, "breath")
	var n := int(gs.dice.roll("1d6")["total"])
	if n >= int(br["recharge"]):
		c.erase("breath_spent")
		gs.add_log("roll", "The %s draws breath again (%s recharges: rolled %d)." % [c["name"], br["name"], n])


## The squares of creature m's breath aimed at `toward` (a 15-ft Cone: Rules.area), and the heroes
## standing in them, nearest first. Pure.
static func breath_area(gs: Node, m: Dictionary, toward: Vector2i) -> Array[Vector2i]:
	var br := trait_of(m, "breath")
	return Rules.area("cone", m["pos"], int(br.get("feet", 15)) / GameData.heroes.feet_per_square, toward, gs.dungeon)


static func breath_victims(gs: Node, m: Dictionary, toward: Vector2i) -> Array:
	var out: Array = []
	for p in breath_area(gs, m, toward):
		var hid: String = gs.player_at(p)
		if hid != "" and not gs.players[hid].get("dead", false) and int(gs.players[hid]["hp"]) > 0:
			out.append(hid)
	return out


## The breath (Ice Mephit's Frost Breath, Steam Mephit's Steam Breath): every creature in the
## cone makes the save; the damage is rolled once, half on a success. Spends it until recharged.
static func breathe(gs: Node, m: Dictionary, hero: Dictionary) -> void:
	var br := trait_of(m, "breath")
	m["breath_spent"] = true
	show_trait(gs, m, "breath", str(br["name"]), str(hero["id"]))
	gs.add_log("combat", "The %s exhales: %s (%s save, DC %d)." % [m["name"], br["name"], Rules.ABILITY_NAMES[str(br["ability"])], int(br["dc"])])
	_area_save(gs, m, br, breath_area(gs, m, hero["pos"]), "breath")


## Death Burst (the mephits): it explodes as it dies; each creature within 5 ft makes the save.
static func _death_burst(gs: Node, c: Dictionary) -> void:
	var db := trait_of(c, "death_burst")
	var squares: Array[Vector2i] = []
	for d in DIRS8:
		squares.append(c["pos"] + d)
	show_trait(gs, c, "death_burst", TRAIT_NAMES["death_burst"])
	gs.add_log("combat", "The %s bursts as it dies (%s save, DC %d)." % [c["name"], Rules.ABILITY_NAMES[str(db["ability"])], int(db["dc"])])
	_area_save(gs, c, db, squares, "death_burst")


## A save-for-half area of creature `m`'s (`spec`: {ability, dc, dice, damage_type}) over `squares`:
## heroes standing there save (`rider_save` with `damage`), creatures too (`save`); one damage roll.
static func _area_save(gs: Node, m: Dictionary, spec: Dictionary, squares: Array, with: String) -> void:
	var ab := str(spec["ability"])
	var dc := int(spec["dc"])
	var type := str(spec["damage_type"])
	var rolled := int(gs.dice.roll(str(spec["dice"]))["total"])
	var hit_creatures: Array = []
	for p in squares:
		var hid: String = gs.player_at(p)
		if hid != "" and not gs.players[hid].get("dead", false):
			var h: Dictionary = gs.players[hid]
			var r := Resolve.saving_throw(gs, h, ab, dc, {"source": m, "with": with, "origin": m["pos"]})
			@warning_ignore("integer_division")
			var d := Resolve.adjust_damage(gs, h, rolled / 2 if r["success"] else rolled, type, m)
			var ev := {"actor": hid, "by": m["id"], "attacker_key": m["key"], "ability": ab, "dc": dc, "natural": r["natural"], "modifier": r["modifier"],
				"total": r["total"], "success": r["success"], "condition": "", "with": with, "damage": int(d["amount"]), "damage_type": type}
			Resolve.add_save_keys(ev, r, d)
			gs._emit("rider_save", ev)
			gs.add_log("roll", "%s: %s save %d vs DC %d, %s: %d %s damage%s." % [h["name"], Rules.ABILITY_NAMES[ab], r["total"], dc,
				"SUCCESS" if r["success"] else "FAILURE", int(d["amount"]), type, (" (%s)" % d["adjust"]) if d["adjust"] != "" else ""])
			if int(d["amount"]) > 0:
				Resolve.take_damage(gs, h, int(d["amount"]), type, m)
			continue
		var mid: String = gs.monster_at(p)
		if mid != "" and mid != str(m["id"]):
			hit_creatures.append(mid)
	for mid in hit_creatures:
		if not gs.monsters.has(mid):
			continue
		var o: Dictionary = gs.monsters[mid]
		var r := Resolve.saving_throw(gs, o, ab, dc, {"source": m, "with": with, "origin": m["pos"]})
		@warning_ignore("integer_division")
		var d := Resolve.adjust_damage(gs, o, rolled / 2 if r["success"] else rolled, type, m)
		var ev := {"actor": mid, "actor_key": o["key"], "by": m["id"], "from": m["pos"], "to": o["pos"], "ability": ab, "dc": dc, "natural": r["natural"],
			"modifier": r["modifier"], "total": r["total"], "success": r["success"], "damage": int(d["amount"]), "with": with, "damage_type": type}
		Resolve.add_save_keys(ev, r, d)
		gs._emit("save", ev)
		if int(d["amount"]) > 0:
			Resolve.take_damage(gs, o, int(d["amount"]), type, m)
			gs._monster_fell_check(o)
	gs._check_party_fallen()


## The nonmagical metal armour or weapon the Rust Monster's Antennae go for on hero `h`: its
## worn armour first, then the weapon in its hand: {slot, key}, or {} when it has none. Pure.
static func metal_target(h: Dictionary, rm: Dictionary) -> Dictionary:
	var eq = h.get("equipped")
	if typeof(eq) != TYPE_DICTIONARY:
		return {}
	for slot in ["armor", "main_hand"]:
		var key := str(eq.get(slot, ""))
		if key == "" or not Inventory.magic(key).is_empty():
			continue   # nothing there, or magic gear (the Antennae take only nonmagical metal)
		var base := Inventory.base_of_slot(h, slot)
		if slot == "armor" and base in rm.get("metal_armor", []):
			return {"slot": slot, "key": key}
		if slot == "main_hand" and GameData.weapons.has(base) and not base in rm.get("nonmetal_weapons", []):
			return {"slot": slot, "key": key}
	return {}


## The rest of the Rust Monster's Multiattack: Antennae `uses` times at the hero it bit (or
## another within 5 ft with metal on it).
static func _antennae_turn(gs: Node, m: Dictionary, hero: Dictionary) -> void:
	var rm := trait_of(m, "rust_metal")
	for i in int(rm.get("uses", 2)):
		var target := hero
		if int(target["hp"]) <= 0 or Rules.squares_between(target["pos"], m["pos"]) > 1 or metal_target(target, rm).is_empty():
			target = {}
			for d in DIRS8:
				var hid: String = gs.player_at(m["pos"] + d)
				if hid != "" and int(gs.players[hid]["hp"]) > 0 and not metal_target(gs.players[hid], rm).is_empty():
					target = gs.players[hid]
					break
		if target.is_empty():
			return
		antennae(gs, m, target)


## Reflexive Antennae: when an attack roll hits it, its Reaction uses Antennae on the attacker
## (if within 5 ft and carrying metal).
static func _reflexive_antennae(gs: Node, m: Dictionary, attacker: Dictionary) -> void:
	var rm := trait_of(m, "rust_metal")
	if not rm.get("reaction", true) or not m.get("has_reaction", true) or incapacitated(m) or not m.get("awake", true):
		return
	if Rules.squares_between(m["pos"], attacker["pos"]) > 1 or metal_target(attacker, rm).is_empty():
		return
	m["has_reaction"] = false
	antennae(gs, m, attacker, true)


## One use of the Antennae on hero `h`: a Dexterity save, or the gear takes a -1 penalty
## (wear_gear(): destroyed at the floor). Returns what happened: "saved", "worn", "destroyed", "".
static func antennae(gs: Node, m: Dictionary, h: Dictionary, reflex: bool = false) -> String:
	var rm := trait_of(m, "rust_metal")
	var tgt := metal_target(h, rm)
	if tgt.is_empty():
		return ""
	var ab := str(rm["ability"])
	var dc := int(rm["dc"])
	var r := Resolve.saving_throw(gs, h, ab, dc, {"source": m, "with": "antennae"})
	var ev := {"actor": h["id"], "by": m["id"], "attacker_key": m["key"], "ability": ab, "dc": dc, "natural": r["natural"], "modifier": r["modifier"],
		"total": r["total"], "success": r["success"], "condition": "", "with": "antennae", "item": str(tgt["key"])}
	Resolve.add_save_keys(ev, r, {})
	gs._emit("rider_save", ev)
	show_trait(gs, m, "rust_metal", "Reflexive Antennae" if reflex else TRAIT_NAMES["rust_metal"], str(h["id"]))
	var shown := Inventory.display_name(gs, Inventory.stack_of(h, str(tgt["key"])))
	if r["success"]:
		gs.add_log("roll", "The %s's antennae brush %s's %s: Dexterity save %d vs DC %d, SUCCESS." % [m["name"], h["name"], shown, r["total"], dc])
		return "saved"
	var floor_ := int(rm["armor_floor"]) if str(tgt["slot"]) == "armor" else int(rm["weapon_floor"])
	var out := wear_gear(gs, h, str(tgt["slot"]), 1, floor_)
	if out == "destroyed":
		gs.add_log("combat", "The %s's antennae touch %s's %s (Dexterity save %d vs DC %d): it crumbles into rust!" % [m["name"], h["name"], shown, r["total"], dc])
	else:
		gs.add_log("combat", "The %s's antennae touch %s's %s (Dexterity save %d vs DC %d): it rusts, %s now (AC %d, %+d to hit)." % [m["name"], h["name"], shown,
			r["total"], dc, "-%d" % int(Inventory.wear_of(h, str(tgt["slot"]))), int(h["ac"]), int(h["attack_bonus"])])
	gs._emit("equipped", {"actor": h["id"], "key": str(h["equipped"].get(str(tgt["slot"]), "")), "slot": str(tgt["slot"]), "was": str(tgt["key"]),
		"ac": int(h["ac"]), "attack_bonus": int(h["attack_bonus"]), "worn": Inventory.wear_of(h, str(tgt["slot"])), "destroyed": out == "destroyed"})   # the gear's numbers changed: the sheet and frames redraw
	return out


## Wears down the gear in hero h's `slot` by `amount` (a stack's `worn`: the armour's AC or the
## weapon's attack rolls, through Inventory's numbers); destroyed when the armour's AC would fall
## to `floor_` (10) or the weapon's penalty reach it (-5). One of a stack of mundane weapons is
## split off first. Returns "worn", "destroyed" or "" (nothing there).
static func wear_gear(gs: Node, h: Dictionary, slot: String, amount: int, floor_: int) -> String:
	var eq: Dictionary = h.get("equipped", {})
	var key := str(eq.get(slot, ""))
	var inv := Inventory.stacks(h)
	var st := Inventory.stack_of(h, key)
	if key == "" or st.is_empty():
		return ""
	var before := Inventory._numbers(h)
	if int(st.get("n", 1)) > 1:
		st["n"] = int(st["n"]) - 1
		var one := st.duplicate(true)
		one["n"] = 1
		inv.insert(inv.find(st), one)   # first: the stack in hand is the first of its key
		st = one
	st["worn"] = int(st.get("worn", 0)) + amount
	var destroyed := false
	if slot == "armor":
		var ae := Inventory.armor_entry(Inventory.base_of(st))
		destroyed = int(ae.get("ac_base", 11)) - int(st["worn"]) <= floor_
	else:
		destroyed = -int(st["worn"]) <= floor_
	if destroyed:
		inv.erase(st)
		if Inventory.stack_of(h, key).is_empty():
			eq.erase(slot)
	Inventory._regear(h, before)
	return "destroyed" if destroyed else "worn"


# --- the heroes' new actions -------------------------------------------------------------------

## {type: "help" | "shove" | "turn_undead" | "preserve_life" | "escape", actor, ...}: the
## sender owns the hero (checked by GameState.handle_intent); each checks the turn here.
static func intent(gs: Node, hero: Dictionary, it: Dictionary) -> void:
	if int(hero["hp"]) <= 0:
		return
	if gs.mode == "combat" and gs.current_actor() != hero["id"]:
		return
	if incapacitated(hero):
		gs.add_log("system", "%s can't act." % hero["name"])
		return
	match str(it.get("type", "")):
		"help":
			_intent_help(gs, hero, it)
		"shove":
			_intent_shove(gs, hero, it)
		"turn_undead":
			_intent_turn_undead(gs, hero)
		"preserve_life":
			_intent_preserve_life(gs, hero)
		"escape":
			escape(gs, hero)
	if gs.mode == "combat":
		gs._maybe_auto_end(hero)


## Takes the hero's action in a fight (false when it has none left).
static func _take_action(gs: Node, hero: Dictionary) -> bool:
	if gs.mode != "combat":
		return true
	if not hero["has_action"]:
		gs.add_log("system", "%s has already used their action this turn." % hero["name"])
		return false
	hero["has_action"] = false
	hero["attacks_left"] = 0
	return true


## Who the Help action would distract: an awake creature within 5 ft of the hero that the most
## other heroes stand next to (then the least hurt... the lowest HP), or "".
static func help_target(gs: Node, hero: Dictionary) -> String:
	var best := ""
	var best_score := -1
	for d in DIRS8:
		var m := _creature_at(gs, hero["pos"] + d)
		if m.is_empty():
			continue
		var allies := 0
		for hid in gs.living_players():
			if hid != hero["id"] and Rules.squares_between(gs.players[hid]["pos"], m["pos"]) <= 1:
				allies += 1
		var score := allies * 1000 + maxi(0, 999 - int(m["hp"]))
		if score > best_score:
			best = m["id"]
			best_score = score
	return best


## Help (SRD 5.2.1 Rules Glossary, Help action): target a creature within 5 ft (the next
## attack roll by an ally against it has Advantage, until the start of the hero's next turn)
## or an ally (Advantage on their next check with a skill the hero is proficient in). Default
## target: help_target(). The hero's action in a fight.
static func _intent_help(gs: Node, hero: Dictionary, it: Dictionary) -> void:
	var t = it.get("target", help_target(gs, hero))
	if typeof(t) != TYPE_STRING or t == "":
		gs.add_log("system", "%s has no foe within 5 feet to distract and no ally named to help." % hero["name"])
		return
	if gs.players.has(t):
		var ally: Dictionary = gs.players[t]
		if t == hero["id"] or int(ally["hp"]) <= 0 or Rules.squares_between(ally["pos"], hero["pos"]) > GameData.balance.sight_tiles \
				or not gs.can_see(hero["pos"], ally["pos"]):
			gs.add_log("system", "%s can't help %s from here." % [hero["name"], ally["name"]])
			return
		var skills: Array = hero.get("skills", []).duplicate()
		if skills.is_empty():
			return
		if not _take_action(gs, hero):
			return
		ally["help_check"] = {"by": hero["id"], "name": hero["name"], "skills": skills}
		gs._emit("help", {"actor": hero["id"], "target": t, "kind": "check"})
		gs.add_log("combat", "%s stands ready to help %s: Advantage on their next check with %s." % [hero["name"], ally["name"],
			", ".join(skills.map(func(s): return GameData.skill(s).name if GameData.skill(s) != null else s))])
		return
	if not gs.monsters.has(t):
		return
	var m: Dictionary = gs.monsters[t]
	if gs.mode != "combat":
		gs.add_log("system", "There is no fight to help in.")
		return
	if Rules.squares_between(m["pos"], hero["pos"]) > 1:
		gs.add_log("system", "%s must stand within 5 feet of the %s to distract it." % [hero["name"], m["name"]])
		return
	if not _take_action(gs, hero):
		return
	m["helped"] = {"by": hero["id"], "name": hero["name"]}
	gs._emit("help", {"actor": hero["id"], "target": t, "kind": "attack"})
	gs.add_log("combat", "%s distracts the %s: the next ally to attack it has Advantage (Help)." % [hero["name"], m["name"]])


## The creature the hero would shove: an awake one next to it (its reach), or "".
static func shove_target(gs: Node, hero: Dictionary) -> String:
	for d in DIRS4:
		var m := _creature_at(gs, hero["pos"] + d)
		if not m.is_empty():
			return m["id"]
	return ""


## Shove (SRD 5.2.1 Unarmed Strike: Shove): instead of one attack of the Attack action, a
## creature in reach no more than one size larger makes a Strength or Dexterity save (its
## better) against 8 + Strength modifier + Proficiency Bonus, or is pushed 5 ft away (how:
## "push") or knocked Prone (how: "prone", the default).
static func _intent_shove(gs: Node, hero: Dictionary, it: Dictionary) -> void:
	var t = it.get("target", shove_target(gs, hero))
	if typeof(t) != TYPE_STRING or not gs.monsters.has(t):
		gs.add_log("system", "%s has no one in reach to shove." % hero["name"])
		return
	var m: Dictionary = gs.monsters[t]
	if gs._manhattan(m["pos"], hero["pos"]) != 1:
		gs.add_log("system", "The %s is out of %s's reach." % [m["name"], hero["name"]])
		return
	if size_rank(size_of(gs, m)) > size_rank(Character.size_of(hero)) + 1:
		gs.add_log("system", "The %s is too big for %s to shove." % [m["name"], hero["name"]])
		return
	var how := "push" if str(it.get("how", "")) == "push" else "prone"
	if gs.mode == "combat":
		if not gs.can_attack(hero):
			gs.add_log("system", "%s has already attacked this turn (Space ends the turn)." % hero["name"])
			return
		gs._spend_attack(hero)
	var dc := shove_dc(hero)
	var ab := "str" if Resolve.save_modifier(gs, m, "str") >= Resolve.save_modifier(gs, m, "dex") else "dex"
	var r := Resolve.saving_throw(gs, m, ab, dc, {"source": hero, "with": "shove"})
	var ev := {"actor": t, "actor_key": m["key"], "by": hero["id"], "from": hero["pos"], "to": m["pos"], "ability": ab, "dc": dc,
		"natural": r["natural"], "modifier": r["modifier"], "total": r["total"], "success": r["success"], "damage": 0, "with": "shove"}
	Resolve.add_save_keys(ev, r, {})
	gs._emit("save", ev)
	var done := ""
	if not r["success"]:
		if how == "push":
			done = "pushed back 5 feet" if push(gs, m, m["pos"] - hero["pos"], 1) > 0 else "braced against the wall"
		elif Conditions.apply(gs, m, "prone", {"id": hero["id"], "name": hero["name"]}, {"until": "permanent"}):
			done = "knocked Prone"
		else:
			done = "unmoved (it can't be knocked down)"
	gs._emit("shove", {"actor": hero["id"], "target": t, "how": how, "success": not r["success"]})
	gs.add_log("combat", "%s shoves the %s: %s save%s %d%+d = %d vs DC %d, %s." % [hero["name"], m["name"], Rules.ABILITY_NAMES[ab],
		Resolve.save_words(r), r["natural"], r["modifier"], r["total"], dc, "it holds its ground" if r["success"] else done])
	if gs.monsters.has(t):
		gs._wake(t, "is shoved")
	gs._update_awareness()


static func shove_dc(hero: Dictionary) -> int:
	return 8 + Rules.ability_modifier(int(hero["abilities"]["str"])) + Rules.proficiency_bonus(int(hero.get("level", 1)))


## The Undead Turn Undead would reach: within its range and in sight, awake or asleep.
static func turn_targets(gs: Node, hero: Dictionary) -> Array:
	var out: Array = []
	var f := Character.feature("turn_undead")
	if f == null:
		return out
	var squares := f.range / GameData.heroes.feet_per_square
	for x in range(-squares, squares + 1):
		for y in range(-squares, squares + 1):
			var p: Vector2i = hero["pos"] + Vector2i(x, y)
			var mid: String = gs._monster_at_tile.get(p, "")
			if mid != "" and type_of(gs, gs.monsters[mid]) == "undead" and not gs.monsters[mid].has("turned_by") and gs.can_see(hero["pos"], p):
				out.append(mid)
	out.sort_custom(func(a, b): return gs._actor_rank(a) < gs._actor_rank(b))
	return out


## Turn Undead (Cleric 2, Channel Divinity; Sear Undead at 5): see heroes.json features.
static func _intent_turn_undead(gs: Node, hero: Dictionary) -> void:
	if not Character.has_feature(hero, "turn_undead"):
		gs.add_log("system", "%s can't turn the dead (a Cleric's Channel Divinity, from level 2)." % hero["name"])
		return
	if int(hero.get("channel_divinity", 0)) <= 0:
		gs.add_log("system", "%s has no Channel Divinity left; a short rest gives one back." % hero["name"])
		return
	var targets := turn_targets(gs, hero)
	if targets.is_empty():
		gs.add_log("system", "No Undead within %d feet of %s answers the holy symbol." % [Character.feature("turn_undead").range, hero["name"]])
		return
	if not _take_action(gs, hero):
		return
	hero["channel_divinity"] = int(hero["channel_divinity"]) - 1
	var f := Character.feature("turn_undead")
	var wis := Rules.ability_modifier(int(hero["abilities"]["wis"]))
	var dc := 8 + Rules.proficiency_bonus(int(hero.get("level", 1))) + wis
	var sear := Character.has_feature(hero, "sear_undead")
	gs._emit("turn_undead", {"actor": hero["id"], "targets": targets.duplicate(), "dc": dc, "from": hero["pos"], "sear": sear,
		"uses": int(hero["channel_divinity"]), "of": Character.channel_divinity_max(hero)})
	gs.add_log("combat", "%s raises the holy symbol: Turn Undead (Wisdom save, DC %d)." % [hero["name"], dc])
	var sear_roll := -1
	for mid in targets:
		if not gs.monsters.has(mid):
			continue
		var m: Dictionary = gs.monsters[mid]
		var r := Resolve.saving_throw(gs, m, "wis", dc, {"source": hero, "with": "turn_undead"})
		var dmg := 0
		var d := {"amount": 0, "adjust": ""}
		if not r["success"] and sear:
			if sear_roll < 0:   # one roll for every Undead that fails (SRD 5.2.1 Sear Undead)
				sear_roll = int(gs.dice.roll("%dd%d" % [maxi(1, wis), int(Character.feature("sear_undead").dice.split("d")[1])])["total"])
			d = Resolve.adjust_damage(gs, m, sear_roll, "radiant", hero)
			dmg = int(d["amount"])
		var ev := {"actor": mid, "actor_key": m["key"], "by": hero["id"], "from": hero["pos"], "to": m["pos"], "ability": "wis", "dc": dc,
			"natural": r["natural"], "modifier": r["modifier"], "total": r["total"], "success": r["success"], "damage": dmg, "with": "turn_undead"}
		Resolve.add_save_keys(ev, r, d)
		gs._emit("save", ev)
		if r["success"]:
			gs.add_log("combat", "The %s resists (Wisdom save %d vs DC %d)." % [m["name"], r["total"], dc])
		else:
			if dmg > 0:
				gs.add_log("combat", "Holy fire sears the %s: %d radiant damage%s (Sear Undead)." % [m["name"], dmg, (" (%s)" % d["adjust"]) if d["adjust"] != "" else ""])
				Resolve.take_damage(gs, m, dmg, "radiant", hero)   # before the turning: this damage doesn't end it
				gs._monster_fell_check(m)
			if gs.monsters.has(mid):
				var src := {"id": hero["id"], "name": hero["name"]}
				var dur := {"until": "rounds", "rounds": f.rounds, "owner": mid}
				var a := Conditions.apply(gs, m, "frightened", src, dur)
				var b := Conditions.apply(gs, m, "incapacitated", src, dur)
				if a or b:
					m["turned_by"] = hero["id"]
					gs.add_log("combat", "The %s recoils from %s and flees (Wisdom save %d vs DC %d, failed)." % [m["name"], hero["name"], r["total"], dc])
		if gs.monsters.has(mid):
			gs._wake(mid, "is turned")
	gs._update_awareness()


## The heroes Preserve Life would heal, most in need first: Bloodied (at half HP or less),
## within range and in sight (the Cleric too), not dead.
static func preserve_targets(gs: Node, hero: Dictionary) -> Array:
	var out: Array = []
	var f := Character.feature("preserve_life")
	if f == null:
		return out
	var squares := f.range / GameData.heroes.feet_per_square
	for hid in gs.player_order:
		var h: Dictionary = gs.players[hid]
		if h.get("dead", false) or int(h["hp"]) * 2 > int(h["max_hp"]):
			continue
		if hid != hero["id"] and (Rules.squares_between(h["pos"], hero["pos"]) > squares or not gs.can_see(hero["pos"], h["pos"])):
			continue
		out.append(hid)
	out.sort_custom(func(a, b):
		var ra := float(gs.players[a]["hp"]) / float(maxi(1, int(gs.players[a]["max_hp"])))
		var rb := float(gs.players[b]["hp"]) / float(maxi(1, int(gs.players[b]["max_hp"])))
		return ra < rb if ra != rb else gs.player_order.find(a) < gs.player_order.find(b))
	return out


## Preserve Life (Life Domain, Cleric 3, Channel Divinity): 5 x Cleric level HP divided
## among the Bloodied in range, most hurt first, none above half its HP maximum.
static func _intent_preserve_life(gs: Node, hero: Dictionary) -> void:
	if not Character.has_feature(hero, "preserve_life"):
		gs.add_log("system", "%s can't Preserve Life (a Life Domain Cleric's Channel Divinity, from level 3)." % hero["name"])
		return
	if int(hero.get("channel_divinity", 0)) <= 0:
		gs.add_log("system", "%s has no Channel Divinity left; a short rest gives one back." % hero["name"])
		return
	var targets := preserve_targets(gs, hero)
	if targets.is_empty():
		gs.add_log("system", "No one within %d feet is badly hurt (at half their HP or less)." % Character.feature("preserve_life").range)
		return
	if not _take_action(gs, hero):
		return
	hero["channel_divinity"] = int(hero["channel_divinity"]) - 1
	var pool: int = Character.feature("preserve_life").amount * int(hero.get("level", 1))
	gs._emit("preserve_life", {"actor": hero["id"], "targets": targets.duplicate(), "pool": pool, "from": hero["pos"],
		"uses": int(hero["channel_divinity"]), "of": Character.channel_divinity_max(hero)})
	var parts: Array = []
	for hid in targets:
		if pool <= 0:
			break
		var h: Dictionary = gs.players[hid]
		@warning_ignore("integer_division")
		var room := int(h["max_hp"]) / 2 - maxi(0, int(h["hp"]))
		var give := mini(pool, room)
		if give <= 0:
			continue
		pool -= give
		var got := Resolve.heal(gs, h, give, str(hero["id"]), "Preserve Life", "preserve_life")
		parts.append("%s %d" % [h["name"], got])
	gs.add_log("roll", "%s presents the holy symbol: Preserve Life restores %s." % [hero["name"], ", ".join(parts)])


## The DC to escape the grapple on hero `h` (the grappler's rider), or 0 when not grappled.
static func escape_dc(gs: Node, h: Dictionary) -> int:
	var g := grappler_of(gs, h)
	if g.is_empty():
		return 0
	for a in spec_of(g).attacks:
		if a.has("rider") and str(a["rider"]["condition"]) == "grappled":
			return int(a["rider"].get("escape_dc", 10))
	return 10


## Escaping a grapple (SRD 5.2.1 Grappling): the hero's action, a Strength (Athletics) or
## Dexterity (Acrobatics) check, its better, against the escape DC. Also what walking does
## while Grappled (GameState._intent_move).
static func escape(gs: Node, hero: Dictionary) -> void:
	var g := grappler_of(gs, hero)
	if not Conditions.has(hero, "grappled") or g.is_empty():
		gs.add_log("system", "%s is not held." % hero["name"])
		return
	if not _take_action(gs, hero):
		return
	var dc := escape_dc(gs, hero)
	var ath := Rules.check_modifier(hero, "str", "athletics")
	var acr := Rules.check_modifier(hero, "dex", "acrobatics")
	var ab := "str" if ath >= acr else "dex"
	var skill := "athletics" if ab == "str" else "acrobatics"
	var r := Resolve.ability_check(gs, hero, ab, skill, maxi(ath, acr), dc)
	gs._emit("check_success" if r["success"] else "check_fail", {"actor": hero["id"], "ability": ab, "skill": skill, "modifier": maxi(ath, acr),
		"target": g["id"], "mode": gs._mode_name(int(r["mode"])), "natural": r["natural"], "rolls": r["rolls"], "dc": dc, "total": r["total"]})
	gs._emit("escape", {"actor": hero["id"], "by": g["id"], "success": r["success"]})
	gs.add_log("roll", "%s struggles against the %s's grip: %s (%s) check %d%+d = %d vs DC %d, %s." % [hero["name"], g["name"], Rules.ABILITY_NAMES[ab],
		GameData.skill(skill).name, r["natural"], maxi(ath, acr), r["total"], dc, "FREE" if r["success"] else "still held"])
	if r["success"]:
		release(gs, hero, g)
		if gs.mode == "combat" and int(hero.get("moves_left", 0)) <= 0:
			hero["moves_left"] = int(hero.get("speed", 6))   # Speed 0 is over: its movement this turn is back


## What the hero can do with this module's actions now, for the HUD, the help line and a
## radial: [{id, name, intent, ok, why}] (ok false with why when it can't).
static func actions(gs: Node, hero: Dictionary) -> Array:
	var out: Array = []
	var id := str(hero["id"])
	var acting: bool = gs.mode != "combat" or gs.current_actor() == id
	var action_free: bool = gs.mode != "combat" or bool(hero.get("has_action", true))
	var ht := help_target(gs, hero)
	out.append({"id": "help", "name": "Help", "intent": {"type": "help", "actor": id, "target": ht},
		"ok": acting and action_free and ht != "", "why": "" if ht != "" else "no foe within 5 feet"})
	var st := shove_target(gs, hero)
	out.append({"id": "shove", "name": "Shove", "intent": {"type": "shove", "actor": id, "target": st, "how": "prone"},
		"ok": acting and gs.can_attack(hero) and st != "", "why": "" if st != "" else "no foe in reach"})
	if Character.has_feature(hero, "turn_undead"):
		var n := turn_targets(gs, hero).size()
		out.append({"id": "turn_undead", "name": "Turn Undead", "intent": {"type": "turn_undead", "actor": id},
			"ok": acting and action_free and n > 0 and int(hero.get("channel_divinity", 0)) > 0, "why": "" if n > 0 else "no Undead in sight"})
	if Character.has_feature(hero, "preserve_life"):
		var n := preserve_targets(gs, hero).size()
		out.append({"id": "preserve_life", "name": "Preserve Life", "intent": {"type": "preserve_life", "actor": id},
			"ok": acting and action_free and n > 0 and int(hero.get("channel_divinity", 0)) > 0, "why": "" if n > 0 else "no one badly hurt"})
	if Conditions.has(hero, "grappled"):
		out.append({"id": "escape", "name": "Escape the grapple", "intent": {"type": "escape", "actor": id},
			"ok": acting and action_free, "why": ""})
	return out


## The sheet's lines for this module's class features (CharSheet.model): Fighting Style,
## Weapon Mastery, Divine Order, Turn Undead, Sear Undead, Preserve Life, Disciple of Life.
static func sheet_lines(h: Dictionary) -> Array:
	var out: Array = []
	var style := Character.fighting_style(h)
	if not style.is_empty():
		out.append("Fighting Style: %s: %s" % [style["name"], style["rule"]])
	for w in Character.weapon_ids(h):
		var m := Character.mastery_of(h, w)
		if m != "":
			out.append("Weapon Mastery, %s: %s. %s" % [GameData.weapons[w].name, GameData.tricks.masteries[m]["name"], GameData.tricks.masteries[m]["rule"]])
	var order := Character.divine_order(h)
	if not order.is_empty():
		out.append("Divine Order: %s: %s" % [order["name"], order["rule"]])
	if Character.has_feature(h, "turn_undead"):
		out.append("Turn Undead: a Channel Divinity use, your action: Undead within %d ft make a Wisdom save or flee, Frightened and Incapacitated (%s)%s" % [
			Character.feature("turn_undead").range, Hints.keys_for("class_action_2").get_slice(" ", 0),
			"; Sear Undead: those who fail also take %dd8 radiant" % maxi(1, Rules.ability_modifier(int(h["abilities"]["wis"]))) if Character.has_feature(h, "sear_undead") else ""])
	if Character.has_feature(h, "preserve_life"):
		out.append("Preserve Life: a Channel Divinity use, your action: %d HP shared among the badly hurt within %d ft, up to half their HP (%s)" % [
			Character.feature("preserve_life").amount * int(h.get("level", 1)), Character.feature("preserve_life").range, Hints.keys_for("class_action_3").get_slice(" ", 0)])
	if Character.has_feature(h, "disciple_of_life"):
		out.append("Disciple of Life: healing spells cast with a slot heal 2 + the slot's level more")
	return out
