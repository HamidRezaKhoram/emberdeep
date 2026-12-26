class_name ItemEffects
extends RefCounted
## What items do in play (0.11.0 T2): the magic items the engine plays and the thrown gear,
## through the 0.8.0 hook points (docs/ARCHITECTURE.md "Resolution and hooks"; one Hooks.install()
## line). The numbers are data/rules/items.json's (magic, thrown, healers_kit); what a hero holds,
## wears and is attuned to is Inventory's (scripts/core/inventory.gd).
##
## Passive effects (Inventory.active(): what is held, worn, attuned, carried, drunk) are summed up
## on the hero as `item_fx` by summarise() whenever the gear changes, so the providers' gates read
## one key: d20 (saves, checks, Advantage, Initiative, a magic weapon's or +1 Ammunition's attack,
## a spell attack, Bless from a Potion of Heroism, a Critical Hit against Adamantine Armor turned
## into a hit, Disadvantage on Stealth in heavy armour), attack_hit (a magic weapon's damage, Flame
## Tongue's fire, Bracers of Archery, +1 Ammunition), attack_after (a piece of ammunition used),
## healing (Periapt of Wound Closure doubles Hit Point Dice), turn_start / turn_end / combat_end
## (Burning from Alchemist's Fire), damage_in / damaged (Oil), short_rest (attunements learned,
## potions end), long_rest (charges back). Armor Class, ability scores, Speed, resistances and
## condition immunities are folded into the hero's own numbers by Inventory._regear().
##
## Used items (the use_item intent: use()) and thrown ones (throw()) resolve here with Resolve's
## pipeline and Spellcasting's spells (a Spell Scroll, a wand, the Circlet of Blasting, a
## Necklace of Fireballs cast their spell through Spellcasting.cast() with the item's own DC and
## attack bonus: `item_cast` on the hero for that one cast).

const NO_FX := {}


static func install() -> void:
	Hooks.add("d20", "items", _d20, 75, _wants_d20)
	Hooks.add("attack_hit", "items", _attack_hit, 95)
	Hooks.add("attack_after", "items", _attack_after, 95)
	Hooks.add("healing", "items", _healing, 90)
	Hooks.add("damage_in", "items", _damage_in, 90)
	Hooks.add("damaged", "items", _damaged, 90)
	Hooks.add("turn_start", "items", _turn_start, 90)
	Hooks.add("turn_end", "items", _turn_end, 90)
	Hooks.add("combat_end", "items", _combat_end, 90)
	Hooks.add("short_rest", "items", _short_rest, 95)
	Hooks.add("long_rest", "items", _long_rest, 95)


static func fx(c: Dictionary) -> Dictionary:
	return c.get("item_fx", NO_FX)


# --- the passive effects ---------------------------------------------------------------------

## Sums up the hero's passive item effects into `item_fx` (absent when none). Inventory calls it
## after every change of gear.
static func summarise(hero: Dictionary) -> void:
	var out := {}
	var saves := 0
	var checks := 0
	var adv: Array = []
	var bonus: Array = []
	for a in Inventory.active(hero):
		var key := str(a[0])
		var m: Dictionary = a[2]
		var why := _why(a)
		saves += int(m.get("saves", 0))
		checks += int(m.get("checks", 0))
		for x in m.get("advantage", []):
			var e: Dictionary = (x as Dictionary).duplicate()
			e["why"] = why
			adv.append(e)
		for x in m.get("bonus", []):
			var e: Dictionary = (x as Dictionary).duplicate()
			e["why"] = why
			bonus.append(e)
		if m.get("no_crit", false):
			out["no_crit"] = why
		if m.get("no_stealth_dis", false):
			out["no_stealth_dis"] = true
		if int(m.get("light_ft", 0)) > int(out.get("light_ft", 0)):
			out["light_ft"] = int(m["light_ft"])
		if m.get("stabilise", false):
			out["stabilise"] = why
		if m.get("hit_dice_double", false):
			out["hit_dice_double"] = true
		if int(m.get("spell_attack", 0)) != 0:
			out["spell_attack"] = {"amount": int(m["spell_attack"]), "why": why}
		if m.has("ranged_damage"):
			out["ranged_damage"] = {"amount": int(m["ranged_damage"]["amount"]), "weapons": m["ranged_damage"]["weapons"], "why": why}
		if m.has("passive_advantage"):
			out["passive"] = str(m["passive_advantage"])
		if str(m.get("slot", "")) == "main_hand" and (m.has("attack") or m.has("extra")):
			out["weapon"] = {"attack": int(m.get("attack", 0)), "damage": int(m.get("damage", 0)), "extra": m.get("extra", {}), "why": why}
		if m.has("ammo"):
			out["ammo"] = {"attack": int(m["ammo"]["attack"]), "damage": int(m["ammo"]["damage"]), "weapons": m["ammo"]["weapons"], "why": why, "key": key}
		if m.has("bless"):
			out["bless"] = {"dice": str(m["bless"]), "why": why}
	if saves != 0:
		out["saves"] = saves
	if checks != 0:
		out["checks"] = checks
	if not adv.is_empty():
		out["advantage"] = adv
	if not bonus.is_empty():
		out["bonus"] = bonus
	var worn := Inventory.base_of_slot(hero, "armor")
	if worn != "" and Inventory.armor_entry(worn).get("stealth_disadvantage", false) and not out.has("no_stealth_dis"):
		out["stealth_dis"] = str(Inventory.armor_entry(worn).get("name", worn))
	out.erase("no_stealth_dis")
	if out.is_empty():
		hero.erase("item_fx")
	else:
		hero["item_fx"] = out


static func _why(a: Array) -> String:
	var key := str(a[0])
	if key.begins_with("temp:"):
		return str(GameData.item(key.trim_prefix("temp:")).get("name", key.trim_prefix("temp:")))
	return Inventory.display_name(null, a[1])


## The light radius in feet the hero's items give (0 for none): the view's torch (MapView).
static func light_feet(hero: Dictionary) -> int:
	return int(fx(hero).get("light_ft", 0))


## Whether an item gives Advantage on the hero's `skill` checks, so +5 to its passive score.
static func passive_advantage(hero: Dictionary, skill: String) -> bool:
	return str(fx(hero).get("passive", "")) == skill


## Periapt of Wound Closure: a dying hero who wears it is stable at the start of its turn
## (Resolve.death_save asks first). Returns true when it stabilised the hero (no death save).
static func wound_closure(gs: Node, hero: Dictionary) -> bool:
	var why := str(fx(hero).get("stabilise", ""))
	if why == "" or hero.get("stable", false) or hero.get("dead", false):
		return false
	hero["stable"] = true
	hero["death_successes"] = 0
	hero["death_failures"] = 0
	gs.add_log("combat", "%s's %s closes the wounds: they are stable." % [hero["name"], why])
	gs._emit("stabilized", {"actor": hero["id"], "by": "item", "item": why})
	return true


# --- providers ---------------------------------------------------------------------------------

static func _wants_d20(kind: String, roller: Dictionary, target: Dictionary, attack: String, _more: Dictionary) -> bool:
	var f := fx(roller)
	match kind:
		"attack":
			if fx(target).has("no_crit"):
				return true
			if f.is_empty():
				return false
			return f.has("bless") or (attack == "melee" and f.has("weapon")) or (attack == "ranged" and f.has("ammo")) or (attack == "spell" and f.has("spell_attack"))
		"save", "death_save":
			return f.has("saves") or f.has("bless")
		"check":
			return f.has("checks") or f.has("advantage") or f.has("bonus") or f.has("stealth_dis")
		"initiative":
			return f.has("advantage")
	return false


static func _d20(_gs: Node, t: Dictionary) -> void:
	var kind := str(t["test"])
	var roller: Dictionary = t.get("roller", {})
	var f := fx(roller)
	match kind:
		"attack":
			var target: Dictionary = t.get("target", {})
			if fx(target).has("no_crit"):
				t["no_crit"] = str(fx(target)["no_crit"])
			var attack := str(t.get("attack", ""))
			if attack == "melee" and f.has("weapon") and int(f["weapon"]["attack"]) != 0:
				t["bonuses"].append({"amount": int(f["weapon"]["attack"]), "why": str(f["weapon"]["why"])})
			if attack == "ranged" and f.has("ammo") and _ammo_fits(roller):
				t["bonuses"].append({"amount": int(f["ammo"]["attack"]), "why": str(f["ammo"]["why"])})
			if attack == "spell" and f.has("spell_attack"):
				t["bonuses"].append({"amount": int(f["spell_attack"]["amount"]), "why": str(f["spell_attack"]["why"])})
			if f.has("bless"):
				t["bonuses"].append({"dice": str(f["bless"]["dice"]), "why": str(f["bless"]["why"])})
		"save", "death_save":
			if int(f.get("saves", 0)) != 0:
				t["bonuses"].append({"amount": int(f["saves"]), "why": "magic items"})
			if f.has("bless"):
				t["bonuses"].append({"dice": str(f["bless"]["dice"]), "why": str(f["bless"]["why"])})
		"check":
			var ab := str(t.get("ability", ""))
			var sk := str(t.get("skill", ""))
			if int(f.get("checks", 0)) != 0:
				t["bonuses"].append({"amount": int(f["checks"]), "why": "magic items"})
			for a in f.get("advantage", []):
				if str(a.get("test", "")) == "check" and str(a.get("ability", ab)) == ab and str(a.get("skill", sk)) == sk:
					t["advantage"].append(str(a["why"]))
			for b in f.get("bonus", []):
				if str(b.get("test", "")) == "check" and str(b.get("ability", ab)) == ab and str(b.get("skill", sk)) == sk:
					t["bonuses"].append({"amount": int(b["amount"]), "why": str(b["why"])})
					break   # Gloves of Thievery: one +5, whichever line matches
			if f.has("stealth_dis") and ab == "dex" and sk == "stealth":
				t["disadvantage"].append(str(f["stealth_dis"]))
		"initiative":
			for a in f.get("advantage", []):
				if str(a.get("test", "")) == "initiative":
					t["advantage"].append(str(a["why"]))


static func _ammo_fits(hero: Dictionary) -> bool:
	var f := fx(hero)
	if not f.has("ammo") or Inventory.count(hero, str(f["ammo"]["key"])) <= 0:
		return false
	var cls: GameData.HeroClass = GameData.classes.get(str(hero.get("class_id", "")))
	return cls != null and Character.kit_of(cls, hero).ranged in f["ammo"]["weapons"]


static func _attack_hit(_gs: Node, ctx: Dictionary) -> void:
	var hero: Dictionary = ctx.get("attacker", NO_FX)
	var f := fx(hero)
	if f.is_empty():
		return
	var attack := str(ctx.get("attack", ""))
	var type := str(hero.get("damage_type", ""))
	if attack == "melee" and f.has("weapon"):
		var w: Dictionary = f["weapon"]
		if int(w["damage"]) != 0:
			ctx["extra"].append({"amount": int(w["damage"]), "type": type, "why": str(w["why"])})
		if not (w["extra"] as Dictionary).is_empty():
			ctx["extra"].append({"dice": str(w["extra"]["dice"]), "type": str(w["extra"]["type"]), "why": str(w["why"])})
	if attack == "ranged":
		if f.has("ranged_damage") and str(ctx.get("with", "")) in f["ranged_damage"]["weapons"]:
			ctx["extra"].append({"amount": int(f["ranged_damage"]["amount"]), "type": type, "why": str(f["ranged_damage"]["why"])})
		if f.has("ammo") and _ammo_fits(hero):
			ctx["extra"].append({"amount": int(f["ammo"]["damage"]), "type": type, "why": str(f["ammo"]["why"])})


## +1 Ammunition: one piece a shot (SRD 5.2.1: a piece that hits is used up; Emberdeep counts every shot).
static func _attack_after(gs: Node, ctx: Dictionary) -> void:
	var hero: Dictionary = ctx.get("attacker", NO_FX)
	if str(ctx.get("attack", "")) != "ranged" or not fx(hero).has("ammo") or not gs.players.has(str(hero.get("id", ""))):
		return
	if not _ammo_fits(hero):
		return
	var key := str(fx(hero)["ammo"]["key"])
	Inventory.remove(hero, key, 1)
	gs._emit("item_used", {"actor": hero["id"], "key": key, "n": 1, "left": Inventory.count(hero, key)})


static func _healing(_gs: Node, ctx: Dictionary) -> void:
	if str(ctx.get("item_id", "")) == "hit_dice" and fx(ctx.get("target", NO_FX)).get("hit_dice_double", false):
		ctx["amount"] = int(ctx["amount"]) * 2


## Oil: 5 more Fire damage while the creature is covered in it (pure; the "damaged" provider
## dries it off).
static func _damage_in(_gs: Node, ctx: Dictionary) -> void:
	var t: Dictionary = ctx.get("target", NO_FX)
	if t.has("oiled") and str(ctx["type"]) == "fire" and int(ctx["amount"]) > 0:
		ctx["amount"] = int(ctx["amount"]) + int(t["oiled"])
		ctx["adjust"] = "oiled" if str(ctx["adjust"]) == "" else str(ctx["adjust"]) + ", oiled"


static func _damaged(_gs: Node, ctx: Dictionary) -> void:
	var t: Dictionary = ctx.get("target", NO_FX)
	if t.has("oiled") and str(ctx.get("type", "")) == "fire":
		t.erase("oiled")


## Burning (Alchemist's Fire): 1d4 Fire at the start of the creature's turn.
static func _turn_start(gs: Node, ctx: Dictionary) -> void:
	var c: Dictionary = ctx.get("creature", NO_FX)
	if not c.has("burning") or ctx.get("hero", false):
		return
	var b: Dictionary = c["burning"]
	var dmg := Rules.damage(gs.dice, str(b.get("dice", "1d4")))
	var src: Dictionary = gs.players.get(str(b.get("by", "")), {})
	var d := Resolve.adjust_damage(gs, c, dmg, "fire", src)
	gs.add_log("combat", "The %s burns: %d fire damage%s." % [c["name"], int(d["amount"]), (" (%s)" % d["adjust"]) if d["adjust"] != "" else ""])
	gs._emit("item_effect", {"actor": c["id"], "effect": "burning", "damage": int(d["amount"]), "damage_type": "fire"})
	Resolve.take_damage(gs, c, int(d["amount"]), "fire", src)
	if int(c["hp"]) <= 0:
		gs._monster_fell_check(c)
		ctx["skip"] = "it burned"


static func _turn_end(gs: Node, ctx: Dictionary) -> void:
	var c: Dictionary = ctx.get("creature", NO_FX)
	if not c.has("burning") or ctx.get("hero", false) or not gs.monsters.has(str(c.get("id", ""))):
		return
	var r := Resolve.saving_throw(gs, c, "dex", int(c["burning"].get("end_dc", 10)), {"with": "alchemists_fire"})
	if r["success"]:
		c.erase("burning")
		gs.add_log("combat", "The %s beats out the flames." % c["name"])


static func _combat_end(gs: Node, _ctx: Dictionary) -> void:
	for id in gs.monsters:
		gs.monsters[id].erase("burning")
		gs.monsters[id].erase("oiled")


## A short rest: attunements chosen are learned; the potions' hour is over.
static func _short_rest(gs: Node, ctx: Dictionary) -> void:
	if not ctx.has("hero"):
		return
	var h: Dictionary = ctx["hero"]
	for key in Inventory.learn_attunements(h):
		var shown := Inventory.display_name(gs, Inventory.stack_of(h, key))
		gs.add_log("system", "%s attunes to %s." % [h["name"], shown])
		gs._emit("attuned", {"actor": h["id"], "key": key, "on": true, "pending": false})
		ctx["told"].append("%s attunes to %s" % [h["name"], shown])
	Inventory.end_temp(h)


## A long rest: charges and once-a-dawn items come back (a wand rolls its 1d6 + 1).
static func _long_rest(gs: Node, ctx: Dictionary) -> void:
	if not ctx.has("hero"):
		return
	var h: Dictionary = ctx["hero"]
	Inventory.end_temp(h)
	for st in Inventory.stacks(h):
		var m := Inventory.magic(str(st["key"]))
		var ch: Dictionary = m.get("charges", {})
		if ch.is_empty() or str(ch.get("on", "")) != "long_rest":
			continue
		var top := int(ch.get("max", 1))
		var before := int(st.get("charges", top))
		var back := int(gs.dice.roll(str(ch["regain"]))["total"]) if ch.has("regain") else top
		st["charges"] = mini(top, before + back)
		if int(st["charges"]) != before:
			gs._emit("item_charges", {"actor": h["id"], "key": str(st["key"]), "charges": int(st["charges"])})


# --- use_item ----------------------------------------------------------------------------------

## {type: "use_item", actor, key?, item? (0.10.0: inventory index | consumable id | name), target?,
## targets?, at? / point?, level?}: uses an item (what it does: items.json magic `use`, a Healer's
## Kit, thrown gear through throw()). Without key or item, the first healing potion. In a fight
## only on the hero's turn: a potion is a Bonus Action (SRD 5.2.1), a spell from an item is
## cast as its spell says (an action), the Healer's Kit and the dust take the action.
static func use(gs: Node, hero: Dictionary, i: Dictionary) -> void:
	if int(hero["hp"]) <= 0:
		return   # unconscious heroes can't act
	if gs.mode == "combat" and gs.current_actor() != hero["id"]:
		return
	var st := _stack_wanted(hero, i)
	if st.is_empty():
		var want = i.get("key", i.get("item"))
		gs.add_log("system", "%s has nothing usable like that." % hero["name"] if want != null else "%s has no potion to use." % hero["name"])
		return
	var key := str(st["key"])
	if not Inventory.thrown(key).is_empty():
		var t := i.duplicate()
		t["key"] = key
		throw(gs, hero, t)
		return
	if key == "healers_kit":
		_healers_kit(gs, hero, st, i)
		return
	var use: Dictionary = Inventory.magic(key).get("use", {})
	match str(use.get("kind", "")):
		"heal":
			_heal(gs, hero, st, use, i)
		"scroll":
			_scroll(gs, hero, st, use, i)
		"cast":
			_cast_item(gs, hero, st, use, i)
		"breath":
			_breath(gs, hero, st, use, i)
		"area_save":
			_dust(gs, hero, st, use)
		"bolt":
			_bolt(gs, hero, st, use, i)
		"temp", "cure":
			_drink(gs, hero, st, use)
		"slot":
			_pearl(gs, hero, st, use)
		_:
			gs.add_log("system", "%s can't be used like that; it works by itself." % Inventory.display_name(gs, st))


## The stack the intent names: key (a catalogue key), item (0.10.0: an inventory index, a
## consumable id or an item name), or none: the first healing potion carried (a fire breath still
## in the hero's throat first, when it asks for a target).
static func _stack_wanted(hero: Dictionary, i: Dictionary) -> Dictionary:
	var inv := Inventory.stacks(hero)
	var want = i.get("key", i.get("item"))
	match typeof(want):
		TYPE_NIL:
			for st in inv:
				if str(Inventory.magic(str(st["key"])).get("use", {}).get("kind", "")) == "heal":
					return st
		TYPE_INT, TYPE_FLOAT:
			if float(want) == floorf(float(want)) and int(want) >= 0 and int(want) < inv.size():
				var st: Dictionary = inv[int(want)]
				return st if _usable(str(st["key"])) else {}
		TYPE_STRING:
			for st in inv:
				var key := str(st["key"])
				var c := GameData.consumable_named(str(st.get("name", "")))
				if key == want or (c != null and (c.id == want or c.name == want)) or str(st.get("name", "")) == want:
					return st if _usable(key) else {}
			for legacy in Inventory.rules().get("legacy_names", {}):
				if legacy == want:
					return Inventory.stack_of(hero, str(Inventory.rules()["legacy_names"][legacy]))
			if want == "classic__ember_draught" and _breaths_left(hero) > 0:
				return {"key": "classic__ember_draught", "n": 0}
	return {}


static func _usable(key: String) -> bool:
	return not Inventory.magic(key).get("use", {}).is_empty() or not Inventory.thrown(key).is_empty() or key == "healers_kit"


## A Bonus Action in a fight (a potion, an elixir): false, and why in the log, when it's spent.
static func _bonus_action(gs: Node, hero: Dictionary) -> bool:
	if gs.mode != "combat":
		return true
	if not hero.get("has_bonus_action", true):
		gs.add_log("system", "%s has already used their bonus action this turn." % hero["name"])
		return false
	hero["has_bonus_action"] = false
	return true


static func _action(gs: Node, hero: Dictionary) -> bool:
	if gs.mode != "combat":
		return true
	if not hero.get("has_action", true):
		gs.add_log("system", "%s has already used their action this turn." % hero["name"])
		return false
	hero["has_action"] = false
	hero["attacks_left"] = 0
	return true


static func _used(gs: Node, hero: Dictionary, key: String, extra: Dictionary = {}) -> void:
	var ev := {"actor": hero["id"], "key": key, "n": 1, "left": Inventory.count(hero, key)}
	ev.merge(extra)
	gs._emit("item_used", ev)


static func _after(gs: Node, hero: Dictionary) -> void:
	gs._update_awareness()
	gs._check_party_fallen()
	if gs.mode == "combat" and gs.current_actor() == hero["id"]:
		gs._maybe_auto_end(hero)


## A potion of healing in its four strengths: drink it, or give it to an ally next to you (a
## dying one is back on their feet). SRD 5.2.1: a Bonus Action.
static func _heal(gs: Node, hero: Dictionary, st: Dictionary, use: Dictionary, i: Dictionary) -> void:
	var key := str(st["key"])
	var target: Dictionary = hero
	var want_target = i.get("target")
	if want_target != null and str(want_target) != str(hero["id"]):
		if typeof(want_target) != TYPE_STRING or not gs.players.has(want_target):
			return
		target = gs.players[want_target]
		if Rules.squares_between(target["pos"], hero["pos"]) != 1:
			gs.add_log("system", "%s can't reach %s from here." % [hero["name"], target["name"]])
			return
	if target.get("dead", false):
		gs.add_log("system", "It is too late for %s." % target["name"])
		return
	if int(target["hp"]) >= int(target["max_hp"]):
		gs.add_log("system", "%s is not hurt." % target["name"])
		return
	if not _bonus_action(gs, hero):
		return
	var shown := Inventory.display_name(gs, st)
	var legacy := _legacy_name(key)
	Inventory._take(hero, key, 1)
	var dice := str(use.get("dice", "2d4+2"))
	var r: Dictionary = gs.dice.roll(dice)
	var rolled := maxi(1, int(r["total"]))
	var was_down := int(target["hp"]) <= 0   # back on their feet: death saves reset
	var gained := Resolve.heal(gs, target, rolled, str(hero["id"]), legacy if legacy != "" else shown, key)
	var rolled_text := "%d HP (rolled %s = %d)" % [gained, dice, rolled]
	if target["id"] == hero["id"]:
		gs.add_log("roll", "%s drinks %s and regains %s." % [hero["name"], shown, rolled_text])
	else:
		gs.add_log("roll", "%s gives %s %s: %s regains %s%s." % [
			hero["name"], target["name"], shown, target["name"], rolled_text, " and is back on their feet" if was_down else ""])
	_used(gs, hero, key, {"target": target["id"]})
	if gs.mode == "combat":
		gs._maybe_auto_end(hero)


static func _legacy_name(key: String) -> String:
	for nm in Inventory.rules().get("legacy_names", {}):
		if str(Inventory.rules()["legacy_names"][nm]) == key:
			return str(nm)
	return ""


## The Healer's Kit (SRD 5.2.1): a use stabilizes a dying creature next to you (or yourself is
## impossible: you are unconscious). The action in a fight.
static func _healers_kit(gs: Node, hero: Dictionary, st: Dictionary, i: Dictionary) -> void:
	var tid := str(i.get("target", ""))
	if tid == "" or not gs.players.has(tid):
		for id in gs.player_order:
			if gs.is_dying(gs.players[id]) and Rules.squares_between(gs.players[id]["pos"], hero["pos"]) == 1:
				tid = id
				break
	if tid == "" or not gs.players.has(tid):
		gs.add_log("system", "There is no one dying next to %s to tend." % hero["name"])
		return
	var t: Dictionary = gs.players[tid]
	if not gs.is_dying(t):
		gs.add_log("system", "%s isn't dying." % t["name"])
		return
	if Rules.squares_between(t["pos"], hero["pos"]) != 1:
		gs.add_log("system", "%s can't reach %s from here." % [hero["name"], t["name"]])
		return
	if not _action(gs, hero):
		return
	st["charges"] = int(st.get("charges", 10)) - 1
	t["stable"] = true
	gs.add_log("roll", "%s binds %s's wounds with a Healer's Kit: they are stable (%d uses left)." % [hero["name"], t["name"], maxi(0, int(st["charges"]))])
	gs._emit("stabilized", {"actor": tid, "by": hero["id"], "item": "healers_kit"})
	if int(st["charges"]) <= 0:
		Inventory._take(hero, "healers_kit", 1)
	_used(gs, hero, "healers_kit", {"target": tid})
	_after(gs, hero)


## A spell cast from an item, with its own DC and attack bonus and no slot (Spellcasting reads
## `item_cast` for this one cast). Returns true when it was cast.
static func cast_from(gs: Node, hero: Dictionary, spell: String, level: int, dc: int, bonus: int, name: String, i: Dictionary) -> bool:
	hero["item_cast"] = {"spell": spell, "level": level, "dc": dc, "bonus": bonus, "name": name}
	var ci := {"type": "cast", "actor": hero["id"], "spell": spell, "level": level}
	for k in ["target", "targets", "point"]:
		if i.has(k):
			ci[k] = i[k]
	if not ci.has("point") and i.has("at"):
		ci["point"] = i["at"]
	var p := Spellcasting.plan(gs, hero, ci)
	if not p["ok"]:
		hero.erase("item_cast")
		gs.add_log("system", str(p["why"]))
		return false
	Spellcasting.cast(gs, hero, ci)
	hero.erase("item_cast")
	return true


## A Spell Scroll (SRD 5.2.1): a spell of your class's list; one above the level you can cast
## asks an Intelligence (Arcana) check (DC 10 + its level) or fades. The scroll is gone either way.
static func _scroll(gs: Node, hero: Dictionary, st: Dictionary, use: Dictionary, i: Dictionary) -> void:
	var spell := str(st.get("spell", ""))
	var sp := GameData.spell(spell)
	if sp == null:
		gs.add_log("system", "The scroll's writing means nothing to anyone here.")
		return
	if not spell in Spellcasting.class_list(str(hero.get("class_id", "")), sp.level == 0):
		gs.add_log("system", "%s isn't on %s's list: the scroll is unintelligible to them." % [sp.name, hero["name"]])
		return
	var key := str(st["key"])
	if sp.level > Spellcasting.max_spell_level(hero) and sp.level > 0:
		if gs.mode == "combat" and not hero.get("has_action", true):
			gs.add_log("system", "%s has already used their action this turn." % hero["name"])
			return
		var mod := Rules.check_modifier(hero, "int", "arcana")
		var r := Resolve.ability_check(gs, hero, "int", "arcana", mod, 10 + sp.level)
		if not r["success"]:
			if gs.mode == "combat":
				hero["has_action"] = false
				hero["attacks_left"] = 0
			Inventory._take(hero, key, 1)
			gs.add_log("roll", "%s reads %s, too great a spell for them: Arcana %d vs DC %d; the words fade from the page." % [hero["name"], sp.name, int(r["total"]), 10 + sp.level])
			_used(gs, hero, key, {"spell": spell, "failed": true})
			return
	var shown := Inventory.display_name(gs, st)
	var extra := {"spell": spell}
	if cast_from(gs, hero, spell, sp.level, int(use.get("dc", 13)), int(use.get("bonus", 5)), shown, i):
		_take_like(hero, st)
		_used(gs, hero, key, extra)


## Takes the very stack (its charges, its spell) the item came from.
static func _take_like(hero: Dictionary, st: Dictionary) -> void:
	var inv := Inventory.stacks(hero)
	var idx := inv.find(st)
	if idx < 0:
		Inventory._take(hero, str(st["key"]), 1)
		return
	if int(st.get("n", 1)) > 1:
		st["n"] = int(st["n"]) - 1
		Inventory._regear(hero)
		return
	var before := Inventory._numbers(hero)
	inv.remove_at(idx)
	if not Inventory.has(hero, str(st["key"])):
		Inventory._take(hero, str(st["key"]), 0)
	Inventory._regear(hero, before)


## A wand, the Circlet of Blasting, a Necklace of Fireballs: the item's spell; charges (a wand of
## Magic Missiles spends one a slot level, up to max_level: `level` in the intent).
static func _cast_item(gs: Node, hero: Dictionary, st: Dictionary, use: Dictionary, i: Dictionary) -> void:
	var key := str(st["key"])
	var spell := str(use["spell"])
	var level := int(use.get("level", 1))
	var cost := 1
	if use.get("charge_per_level", false) and typeof(i.get("level")) in [TYPE_INT, TYPE_FLOAT]:
		level = clampi(int(i["level"]), int(use["level"]), int(use.get("max_level", use["level"])))
		cost = level - int(use["level"]) + 1
	var left := int(st.get("charges", 1))
	if left < cost:
		gs.add_log("system", "%s has %s." % [Inventory.display_name(gs, st), "no charge left (a long rest brings them back)" if left <= 0 else "only %d charges left" % left])
		return
	var shown := Inventory.display_name(gs, st)
	if not cast_from(gs, hero, spell, level, int(use.get("dc", 0)), int(use.get("bonus", 0)), shown, i):
		return
	st["charges"] = left - cost
	var ch: Dictionary = Inventory.magic(key).get("charges", {})
	var gone := false
	if int(st["charges"]) <= 0:
		if not ch.has("on"):
			gone = true   # a Necklace of Fireballs' last bead
		elif ch.has("break_on_last") and gs.dice.roll_die(20) <= int(ch["break_on_last"]):
			gone = true
			gs.add_log("roll", "%s's last charge spent, the wand crumbles to ash." % hero["name"])
	if gone:
		_take_like(hero, st)
	_used(gs, hero, key, {"spell": spell, "charges": maxi(0, int(st.get("charges", 0))), "gone": gone})


static func _breaths_left(hero: Dictionary) -> int:
	for t in hero.get("item_temp", []):
		if str(t.get("key", "")) == "classic__ember_draught":
			return int(t.get("breaths", 0))
	return 0


## The Potion of Fire Breath: drinking it breathes the first time at the creature named (target,
## or a creature at `at`) within 30 ft; two more breaths are kept until the next rest, each a
## Bonus Action (use_item with the same key). A DC 13 Dexterity save, 4d6 Fire, half on a success.
static func _breath(gs: Node, hero: Dictionary, st: Dictionary, use: Dictionary, i: Dictionary) -> void:
	var drinking := _breaths_left(hero) <= 0
	if drinking and int(st.get("n", 0)) <= 0:
		return
	var mid := _target_creature(gs, i)
	if mid == "":
		gs.add_log("system", "Choose a creature to breathe fire at.")
		return
	var m: Dictionary = gs.monsters[mid]
	var reach := int(use.get("range_ft", 30)) / GameData.heroes.feet_per_square
	if Rules.squares_between(hero["pos"], m["pos"]) > reach or not gs.can_see(hero["pos"], m["pos"]):
		gs.add_log("system", "The %s is out of reach of the fire (%d ft) or out of sight." % [m["name"], int(use.get("range_ft", 30))])
		return
	if not _bonus_action(gs, hero):
		return
	var left := int(use.get("breaths", 3)) - 1 if drinking else _breaths_left(hero) - 1
	if drinking:
		Inventory._take(hero, "classic__ember_draught", 1)
		gs.add_log("system", "%s drinks a Potion of Fire Breath." % hero["name"])
	Inventory.add_temp(hero, {"key": "classic__ember_draught", "breaths": left})
	if left <= 0:
		var list: Array = hero.get("item_temp", [])
		for t in list.duplicate():
			if str(t.get("key", "")) == "classic__ember_draught":
				list.erase(t)
		if list.is_empty():
			hero.erase("item_temp")
	_save_damage(gs, hero, [mid], str(use["save"]), int(use["dc"]), str(use["damage"]), str(use["damage_type"]), "Potion of Fire Breath", hero["pos"])
	_used(gs, hero, "classic__ember_draught", {"breaths": maxi(0, left), "target": mid})
	if gs.monsters.has(mid):
		gs._wake(mid, "is scorched")
	_after(gs, hero)


static func _target_creature(gs: Node, i: Dictionary) -> String:
	var t := str(i.get("target", ""))
	if gs.monsters.has(t):
		return t
	var at := Spellcasting._tile(i.get("at", i.get("point")))
	if at != GameState.NO_TILE:
		return gs.monster_at(at)
	return ""


## Each creature in `who` saves (DC, ability) against `dice` of `type`, rolled once, half on a success.
static func _save_damage(gs: Node, hero: Dictionary, who: Array, ability: String, dc: int, dice: String, type: String, what: String, origin: Vector2i) -> void:
	var rolled := Rules.damage(gs.dice, dice) if not who.is_empty() else 0
	for cid in who:
		var cr: Dictionary = gs.monsters.get(cid, gs.players.get(cid, {}))
		if cr.is_empty() or int(cr.get("hp", 0)) <= 0:
			continue
		var r := Resolve.saving_throw(gs, cr, ability, dc, {"source": hero, "with": what, "origin": origin})
		@warning_ignore("integer_division")
		var raw := rolled if not r["success"] else rolled / 2
		var d := Resolve.adjust_damage(gs, cr, raw, type, hero)
		var dmg := int(d["amount"])
		var name := str(cr["name"])
		gs.add_log("combat", "%s: %s %s (%s %d vs DC %d): %d %s damage%s." % [what, ("The " + name) if gs.monsters.has(cid) else name,
			"resists half" if r["success"] else "is caught", Rules.ABILITY_NAMES.get(ability, ability), int(r["total"]), dc, dmg, type,
			(" (%s)" % d["adjust"]) if d["adjust"] != "" else ""])
		var ev := {"actor": cid, "by": hero["id"], "ability": ability, "dc": dc, "success": r["success"], "natural": r["natural"], "total": r["total"],
			"damage": dmg, "damage_type": type, "with": what}
		Resolve.add_save_keys(ev, r, d)
		gs._emit("save", ev)
		Resolve.take_damage(gs, cr, dmg, type, hero)
		if gs.monsters.has(cid):
			gs._monster_fell_check(cr)


## Dust of Sneezing and Choking: you and each creature in a 30-ft Emanation save (Constitution
## DC 15) or are Incapacitated, saving again at the end of each of their turns. The action.
static func _dust(gs: Node, hero: Dictionary, st: Dictionary, use: Dictionary) -> void:
	if not _action(gs, hero):
		return
	var key := str(st["key"])
	Inventory._take(hero, key, 1)
	var size := int(use["area"]["size"]) / GameData.heroes.feet_per_square
	var cells := Rules.area("emanation", hero["pos"], size, hero["pos"], gs.dungeon)
	var who: Array = []
	if use.get("self", false):
		who.append(str(hero["id"]))
	for c in cells:
		var mid: String = gs.monster_at(c)
		if mid != "":
			who.append(mid)
		var hid: String = gs.player_at(c)
		if hid != "" and hid != hero["id"]:
			who.append(hid)
	gs.add_log("combat" if gs.mode == "combat" else "system", "%s throws the Dust of Sneezing and Choking into the air." % hero["name"])
	gs._emit("item_effect", {"actor": hero["id"], "effect": "dust", "cells": cells, "from": hero["pos"]})
	var src := {"id": "item:" + key, "name": "Dust of Sneezing and Choking"}
	for cid in who:
		var cr: Dictionary = gs.monsters.get(cid, gs.players.get(cid, {}))
		if cr.is_empty() or int(cr.get("hp", 0)) <= 0:
			continue
		var r := Resolve.saving_throw(gs, cr, str(use["save"]), int(use["dc"]), {"source": hero, "with": key, "against": str(use["condition"])})
		gs.add_log("roll", "%s %s the dust (Constitution %d vs DC %d)." % [cr["name"], "holds their breath against" if r["success"] else "chokes on", int(r["total"]), int(use["dc"])])
		if not r["success"]:
			Conditions.apply(gs, cr, str(use["condition"]), src, {"until": "save_end", "save": {"ability": str(use["save"]), "dc": int(use["dc"])}})
		if gs.monsters.has(cid):
			gs._wake(cid, "chokes on the dust")
	_used(gs, hero, key)
	_after(gs, hero)


## The Javelin of Lightning (once a long rest): a 5-ft Line of lightning to a creature within
## 120 ft (each other creature in it saves, DC 13 Dexterity, 4d6 Lightning, half on a success),
## then a ranged attack against it: the javelin's damage and 4d6 Lightning. Replaces an attack.
static func _bolt(gs: Node, hero: Dictionary, st: Dictionary, use: Dictionary, i: Dictionary) -> void:
	var key := str(st["key"])
	if int(st.get("charges", 1)) <= 0:
		gs.add_log("system", "The javelin's lightning is spent until a long rest.")
		return
	var mid := _target_creature(gs, i)
	if mid == "":
		gs.add_log("system", "Choose a creature to hurl the javelin at.")
		return
	var m: Dictionary = gs.monsters[mid]
	var reach := int(use.get("range_ft", 120)) / GameData.heroes.feet_per_square
	if Rules.squares_between(hero["pos"], m["pos"]) > reach or not gs.can_see(hero["pos"], m["pos"]):
		gs.add_log("system", "The %s is out of the javelin's reach (%d ft) or out of sight." % [m["name"], int(use.get("range_ft", 120))])
		return
	if gs.mode == "combat":
		if not gs.can_attack(hero):
			gs.add_log("system", "%s has no attack left this turn." % hero["name"])
			return
		gs._spend_attack(hero)
	st["charges"] = int(st.get("charges", 1)) - 1
	var cells := Rules.area("line", hero["pos"], Rules.squares_between(hero["pos"], m["pos"]), m["pos"], gs.dungeon)
	var who: Array = []
	for c in cells:
		var other: String = gs.monster_at(c)
		if other != "" and other != mid:
			who.append(other)
		var hid: String = gs.player_at(c)
		if hid != "" and hid != hero["id"]:
			who.append(hid)
	gs.add_log("combat" if gs.mode == "combat" else "system", "%s hurls the Javelin of Lightning: it becomes a bolt." % hero["name"])
	gs._emit("item_effect", {"actor": hero["id"], "effect": "bolt", "cells": cells, "from": hero["pos"], "to": m["pos"], "damage_type": "lightning"})
	_save_damage(gs, hero, who, str(use["save"]), int(use["dc"]), str(use["damage"]), str(use["damage_type"]), "the lightning", hero["pos"])
	if gs.monsters.has(mid):
		var test := Resolve.attack_test(gs, hero, m, "ranged", {})
		var prof := Rules.proficiency_bonus(int(hero.get("level", 1)))
		var bonus := Rules.ability_modifier(int(hero["abilities"]["str"])) + prof
		var r := Resolve.roll_attack(gs, bonus, int(m["ac"]), test, Character.is_lucky(hero))
		if r["hit"]:
			var base := Inventory.base_of(st)
			var w: GameData.WeaponSpec = GameData.weapon(base)
			var mod := Rules.ability_modifier(int(hero["abilities"]["str"]))
			var dmg := Rules.damage(gs.dice, w.damage if w else "1d6", r["crit"]) + mod
			var bolt := Rules.damage(gs.dice, str(use["damage"]), r["crit"])
			var d1 := Resolve.adjust_damage(gs, m, maxi(0, dmg), w.damage_type if w else "piercing", hero)
			var d2 := Resolve.adjust_damage(gs, m, bolt, "lightning", hero)
			var total := int(d1["amount"]) + int(d2["amount"])
			gs.add_log("combat", "The javelin strikes the %s: %d damage (%d lightning) (total %d vs AC %d)." % [m["name"], total, int(d2["amount"]), int(r["total"]), int(r["ac"])])
			gs._emit("ranged_attack", {"attacker": hero["id"], "target": mid, "from": hero["pos"], "to": m["pos"], "hit": true, "crit": r["crit"], "damage": total,
				"natural": r["natural"], "rolls": r["rolls"], "mode": int(test["mode"]), "with": key, "damage_type": "lightning", "bonus": bonus, "total": r["total"], "ac": r["ac"]})
			Resolve.take_damage(gs, m, total, "lightning", hero, r["crit"])
			gs._monster_fell_check(m)
		else:
			gs.add_log("combat", "The javelin misses the %s (total %d vs AC %d)." % [m["name"], int(r["total"]), int(r["ac"])])
			gs._emit("ranged_attack", {"attacker": hero["id"], "target": mid, "from": hero["pos"], "to": m["pos"], "hit": false, "crit": false, "damage": 0,
				"natural": r["natural"], "rolls": r["rolls"], "mode": int(test["mode"]), "with": key, "bonus": bonus, "total": r["total"], "ac": r["ac"]})
		if gs.monsters.has(mid):
			gs._wake(mid, "is struck by lightning")
	for o in who:
		if gs.monsters.has(o):
			gs._wake(o, "is struck by lightning")
	_used(gs, hero, key, {"charges": int(st["charges"]), "target": mid})
	_after(gs, hero)


## A potion that lasts until the next rest (Giant Strength, Resistance, Heroism) or an elixir
## that ends conditions. A Bonus Action.
static func _drink(gs: Node, hero: Dictionary, st: Dictionary, use: Dictionary) -> void:
	var key := str(st["key"])
	if str(use["kind"]) == "cure":
		var ends: Array = (use.get("conditions", []) as Array).filter(func(c): return Conditions.has(hero, str(c)))
		if ends.is_empty():
			gs.add_log("system", "%s has nothing the elixir would cure." % hero["name"])
			return
		if not _bonus_action(gs, hero):
			return
		Inventory._take(hero, key, 1)
		for c in ends:
			for e in Conditions.active(hero):
				if str(e["id"]) == str(c):
					Conditions.remove(gs, hero, str(c), str(e["source"]["id"]))
		gs.add_log("system", "%s drinks an %s: no longer %s." % [hero["name"], Inventory.display_name(gs, st), ", ".join(ends)])
		_used(gs, hero, key, {"ends": ends})
		return
	if not _bonus_action(gs, hero):
		return
	var shown := Inventory.display_name(gs, st)
	var effect := {"key": key}
	if use.has("set"):
		effect["set"] = use["set"]
	if use.get("resist_type", false):
		effect["resist"] = [str(st.get("damage_type", "fire"))]
	if use.has("bless"):
		effect["bless"] = str(use["bless"])
	Inventory._take(hero, key, 1)
	Inventory.add_temp(hero, effect)
	if int(use.get("temp_hp", 0)) > 0:
		SpeciesTraits.grant_temp_hp(hero, int(use["temp_hp"]))
	gs.add_log("system", "%s drinks %s (until the next rest)." % [hero["name"], shown])
	_used(gs, hero, key)


## The Pearl of Power: one expended spell slot of level 3 or lower back (the highest missing),
## once a long rest. The action in a fight.
static func _pearl(gs: Node, hero: Dictionary, st: Dictionary, use: Dictionary) -> void:
	if int(st.get("charges", 1)) <= 0:
		gs.add_log("system", "The pearl's power is spent until a long rest.")
		return
	var slots: Array = hero.get("slots", [])
	var top: Array = Spellcasting.slots_max(hero)
	var level := 0
	for l in range(mini(int(use.get("max_level", 3)), slots.size()), 0, -1):
		if int(slots[l - 1]) < int(top[l - 1]):
			level = l
			break
	if level == 0:
		gs.add_log("system", "%s has no spent spell slot the pearl could give back." % hero["name"])
		return
	if not _action(gs, hero):
		return
	slots[level - 1] = int(slots[level - 1]) + 1
	st["charges"] = int(st.get("charges", 1)) - 1
	gs.add_log("system", "%s draws on the Pearl of Power: a level %d spell slot back." % [hero["name"], level])
	_used(gs, hero, str(st["key"]), {"slot": level})


# --- throw -------------------------------------------------------------------------------------

## {type: "throw", actor, key, at}: thrown gear (items.json thrown): a flask or vial at a creature
## within 20 ft that saves (Dexterity, 8 + Dex + PB), or caltrops and ball bearings spread on the
## floor near you. In a fight it replaces one attack of the Attack action.
static func throw(gs: Node, hero: Dictionary, i: Dictionary) -> void:
	if int(hero["hp"]) <= 0:
		return
	var key := str(i.get("key", ""))
	var t := Inventory.thrown(key)
	if t.is_empty():
		if key == "javelin_of_lightning":
			use(gs, hero, i)
			return
		gs.add_log("system", "That isn't something to throw.")
		return
	if not Inventory.has(hero, key):
		gs.add_log("system", "%s has no %s." % [hero["name"], Inventory.display_name(gs, key)])
		return
	var p := plan_throw(gs, hero, key, i.get("at", i.get("point", i.get("target"))))
	if not p["ok"]:
		gs.add_log("system", str(p["why"]))
		return
	if gs.mode == "combat":
		gs._spend_attack(hero)
	var shown := Inventory.display_name(gs, key)
	Inventory._take(hero, key, 1)
	var at: Vector2i = p["at"]
	if t.has("spread"):
		var sp: Dictionary = t["spread"]
		var it := Inventory.floor_item(gs, key, 1, at, {"hazard": sp.duplicate(true), "cells": p["cells"].duplicate(), "by": hero["id"]})
		gs.items.append(it)
		gs.add_log("system", "%s spreads %s on the floor." % [hero["name"], shown])
		gs._emit("item_effect", {"actor": hero["id"], "effect": "spread", "key": key, "cells": p["cells"].duplicate(), "pos": at})
		_used(gs, hero, key, {"at": at})
		_after(gs, hero)
		return
	var mid: String = p["target"]
	var m: Dictionary = gs.monsters[mid]
	gs.add_log("combat" if gs.mode == "combat" else "system", "%s throws %s at the %s." % [hero["name"], shown, m["name"]])
	gs._emit("item_effect", {"actor": hero["id"], "effect": "throw", "key": key, "from": hero["pos"], "to": m["pos"], "cells": p["cells"].duplicate()})
	var dc := throw_dc(hero, t)
	var r := Resolve.saving_throw(gs, m, str(t.get("save", "dex")), dc, {"source": hero, "with": key, "origin": hero["pos"]})
	var dmg := 0
	var type := str(t.get("damage_type", ""))
	var d := Resolve.NO_ADJUST
	var hurts: bool = not t.has("only_types") or Traits.type_of(gs, m) in t["only_types"]
	if not r["success"]:
		if t.has("damage") and hurts:
			d = Resolve.adjust_damage(gs, m, Rules.damage(gs.dice, str(t["damage"])), type, hero)
			dmg = int(d["amount"])
		if t.has("burning"):
			m["burning"] = {"dice": str(t["burning"]["dice"]), "end_dc": int(t["burning"]["end_dc"]), "by": hero["id"]}
		if t.has("oiled"):
			m["oiled"] = int(t["oiled"])
	var what := "dodges" if r["success"] else ("is drenched" if t.has("oiled") else ("is splashed" if hurts else "is splashed, unharmed"))
	gs.add_log("combat", "The %s %s (Dexterity %d vs DC %d)%s%s." % [m["name"], what, int(r["total"]), dc,
		(": %d %s damage%s" % [dmg, type, (" (%s)" % d["adjust"]) if d["adjust"] != "" else ""]) if dmg > 0 else "",
		" and catches fire" if m.has("burning") and not r["success"] else ""])
	var ev := {"actor": mid, "by": hero["id"], "ability": str(t.get("save", "dex")), "dc": dc, "success": r["success"], "natural": r["natural"], "total": r["total"],
		"damage": dmg, "damage_type": type, "with": key}
	Resolve.add_save_keys(ev, r, d)
	gs._emit("save", ev)
	if dmg > 0:
		Resolve.take_damage(gs, m, dmg, type, hero)
		gs._monster_fell_check(m)
	if gs.monsters.has(mid):
		gs._wake(mid, "is hit by a thrown flask")
	_used(gs, hero, key, {"at": at, "target": mid})
	_after(gs, hero)


## 8 + Dexterity modifier + Proficiency Bonus (SRD 5.2.1 Adventuring Gear), or the gear's own DC.
static func throw_dc(hero: Dictionary, t: Dictionary) -> int:
	if str(t.get("dc", "")) == "dex_pb":
		return 8 + Rules.ability_modifier(int(hero["abilities"]["dex"])) + Rules.proficiency_bonus(int(hero.get("level", 1)))
	return int(t.get("dc", 10))


## What a throw of `key` at `at` would do (pure; the preview and the intent use it): {ok, why, at,
## target (a creature id for a flask), cells (the squares it covers: Rules.area at the point, or
## the one target's square)}.
static func plan_throw(gs: Node, hero: Dictionary, key: String, at_raw: Variant) -> Dictionary:
	var no := func(why: String) -> Dictionary: return {"ok": false, "why": why, "at": GameState.NO_TILE, "target": "", "cells": []}
	var t := Inventory.thrown(key)
	if t.is_empty():
		return no.call("That isn't something to throw.")
	if gs.mode == "combat":
		if gs.current_actor() != hero["id"]:
			return no.call("It isn't %s's turn." % hero["name"])
		if not gs.can_attack(hero):
			return no.call("%s has no attack left this turn." % hero["name"])
	var at := Spellcasting._tile(at_raw)
	if typeof(at_raw) == TYPE_STRING and gs.monsters.has(str(at_raw)):
		at = gs.monsters[str(at_raw)]["pos"]
	if at == GameState.NO_TILE:
		return no.call("Choose where to throw it.")
	var feet := GameData.heroes.feet_per_square
	var reach := int(t.get("range_ft", Inventory.rules().get("throw_range_ft", 20))) / feet
	if Rules.squares_between(hero["pos"], at) > reach:
		return no.call("That is too far to throw (%d ft)." % (reach * feet))
	if at != hero["pos"] and not gs.can_see(hero["pos"], at):
		return no.call("%s can't see that spot." % hero["name"])
	if t.has("spread"):
		if gs.dungeon == null or not gs.dungeon.is_open_floor(at):
			return no.call("It needs open floor.")
		var size := maxi(1, int(t["spread"]["area"]["size"]) / feet)
		var cells: Array = Rules.area("square", at, size, at, gs.dungeon)
		return {"ok": true, "why": "", "at": at, "target": "", "cells": cells}
	var mid: String = gs.monster_at(at)
	if mid == "":
		return no.call("Throw it at a creature.")
	return {"ok": true, "why": "", "at": at, "target": mid, "cells": [at]}


## A spell-UI-contract entry for aiming a throw with CastMode (scripts/ui/cast_mode.gd): the area
## preview of 0.8.0 draws its squares; SpellUi.cast_intent() sends the throw intent for it.
static func throw_entry(hero: Dictionary, key: String) -> Dictionary:
	var t := Inventory.thrown(key)
	if t.is_empty():
		return {}
	var feet := GameData.heroes.feet_per_square
	var e := {"id": "throw:" + key, "throw_key": key, "name": "Throw %s" % Inventory.display_name(null, key), "level": 0,
		"range_tiles": int(t.get("range_ft", Inventory.rules().get("throw_range_ft", 20))) / feet, "time": "attack",
		"uses_left": Inventory.count(hero, key)}
	if t.has("spread"):
		e["target"] = "point"
		e["area"] = {"shape": "cube", "size_tiles": maxi(1, int(t["spread"]["area"]["size"]) / feet)}
		e["summary"] = "Spread on the floor: a creature walking in makes a DC %d Dexterity save." % int(t["spread"]["dc"])
	else:
		e["target"] = "creature"
		e["save"] = str(t.get("save", "dex"))
		e["dc"] = throw_dc(hero, t)
		if t.has("damage"):
			e["damage"] = str(t["damage"])
			e["damage_type"] = str(t.get("damage_type", ""))
		e["summary"] = "A Dexterity save (DC %d)%s." % [throw_dc(hero, t), (" or %s %s" % [t["damage"], t.get("damage_type", "")]) if t.has("damage") else ""]
	return e


# --- hazards on the floor -----------------------------------------------------------------------

## A creature stepped onto square p (GameState's chase walk calls it): caltrops or ball bearings
## lying there make it save. Returns true when its walk stops here (a failed save, or it fell).
static func stepped_on(gs: Node, m: Dictionary, p: Vector2i) -> bool:
	if gs.items.is_empty():
		return false
	for it in gs.items:
		if not it.has("hazard") or not (p in it.get("cells", [it["pos"]])):
			continue
		var hz: Dictionary = it["hazard"]
		var src: Dictionary = gs.players.get(str(it.get("by", "")), {})
		var r := Resolve.saving_throw(gs, m, str(hz.get("save", "dex")), int(hz.get("dc", 10)), {"source": src, "with": str(it["key"])})
		var shown := Inventory.display_name(gs, str(it["key"])).to_lower()
		if r["success"]:
			gs.add_log("roll", "The %s picks its way over the %s (Dexterity %d vs DC %d)." % [m["name"], shown, int(r["total"]), int(hz["dc"])])
			continue
		var stop := false
		if hz.has("damage"):
			var raw := int(str(hz["damage"])) if str(hz["damage"]).is_valid_int() else Rules.damage(gs.dice, str(hz["damage"]))
			var d := Resolve.adjust_damage(gs, m, raw, str(hz.get("damage_type", "piercing")), src)
			gs.add_log("combat", "The %s steps on the %s: %d %s damage, and it stops (Dexterity %d vs DC %d)." % [m["name"], shown, int(d["amount"]),
				str(hz.get("damage_type", "piercing")), int(r["total"]), int(hz["dc"])])
			Resolve.take_damage(gs, m, int(d["amount"]), str(hz.get("damage_type", "piercing")), src)
			stop = true
		if hz.get("prone", false):
			gs.add_log("combat", "The %s slips on the %s and falls (Dexterity %d vs DC %d)." % [m["name"], shown, int(r["total"]), int(hz["dc"])])
			Conditions.apply(gs, m, "prone", {"id": "item:" + str(it["key"]), "name": shown})
			stop = true
		gs._emit("item_effect", {"actor": m["id"], "effect": "hazard", "key": str(it["key"]), "pos": p})
		if int(m["hp"]) <= 0:
			gs._monster_fell_check(m)
		return stop
	return false


# --- the action bar's Use item / Throw (docs/INPUT.md, "Adding an action") -----------------------

## What the hero can use or throw now besides the healing potions (the potion button's): one
## spell-UI-contract entry per item, in pack order. A thrown or aimed one has `throw_key` or
## `item_key` and is aimed with the cast mode (SpellUi.cast_intent() sends its intent); one used on
## yourself has `self_use` and its `intent`. `why`: the rules' reason it can't be used now ("" if it can).
static func gear_entries(gs: Node, hero: Dictionary) -> Array:
	var out: Array = []
	var seen := {}
	for st in Inventory.stacks(hero):
		var key := str(st["key"])
		if seen.has(key):
			continue
		seen[key] = true
		var e := {}
		if not Inventory.thrown(key).is_empty():
			e = throw_entry(hero, key)
		elif key == "healers_kit":
			e = {"id": "item:" + key, "item_key": key, "self_use": true, "name": "Healer's Kit", "level": 0, "target": "self", "range_tiles": 1, "time": "action",
				"summary": "Stabilize the dying ally next to you (%d uses)." % int(st.get("charges", 0)),
				"intent": {"type": "use_item", "actor": hero["id"], "key": key}}
		else:
			var use: Dictionary = Inventory.magic(key).get("use", {})
			match str(use.get("kind", "")):
				"cast", "scroll":
					e = _spell_entry(hero, st, use)
				"breath", "bolt":
					var ft := GameData.heroes.feet_per_square
					e = {"id": "item:" + key, "item_key": key, "name": Inventory.display_name(gs, st), "level": 0, "target": "creature",
						"range_tiles": int(use.get("range_ft", 30)) / ft, "save": str(use.get("save", "dex")), "dc": int(use.get("dc", 13)),
						"damage": str(use.get("damage", "")), "damage_type": str(use.get("damage_type", "")), "half_on_save": true,
						"time": "bonus" if str(use["kind"]) == "breath" else "attack", "summary": str(Inventory.magic(key).get("_srd", Inventory.magic(key).get("_ours", "")))}
				"temp", "cure", "slot", "area_save":
					e = {"id": "item:" + key, "item_key": key, "self_use": true, "name": Inventory.display_name(gs, st), "level": 0, "target": "self",
						"range_tiles": 0, "time": "action" if str(use["kind"]) in ["slot", "area_save"] else "bonus",
						"summary": str(Inventory.magic(key).get("_srd", Inventory.magic(key).get("_ours", ""))), "intent": {"type": "use_item", "actor": hero["id"], "key": key}}
					if str(use["kind"]) == "area_save":
						e["area"] = {"shape": "emanation", "size_tiles": int(use["area"]["size"]) / GameData.heroes.feet_per_square}
		if e.is_empty():
			continue
		e["why"] = _gear_why(gs, hero, e, st)
		out.append(e)
	return out


static func _spell_entry(hero: Dictionary, st: Dictionary, use: Dictionary) -> Dictionary:
	var spell := str(st.get("spell", use.get("spell", "")))
	var sp := GameData.spell(spell)
	if sp == null:
		return {}
	var key := str(st["key"])
	var ft := GameData.heroes.feet_per_square
	var level := int(use.get("level", sp.level))
	var e := {"id": "item:" + key, "item_key": key, "name": "%s (%s)" % [sp.name, Inventory.display_name(null, st)], "level": level, "free": true,
		"range_tiles": Spellcasting._range_squares(sp, hero),
		"target": "creature" if sp.target in ["foe", "ally", "dying", "dead"] else ("point" if sp.target in ["point", "space"] else "self"),
		"count": sp.count_at(level), "time": sp.casting if sp.casting != "minutes" else "action", "dc": int(use.get("dc", 13)), "bonus": int(use.get("bonus", 5)),
		"summary": Spellcasting.ui_summary(sp)}
	if sp.target in ["ally", "dying", "dead"]:
		e["ally"] = true
	if not sp.area.is_empty():
		e["area"] = {"shape": str(sp.area["shape"]), "size_tiles": maxi(1, int(sp.area["size"]) / ft)}
	if sp.kind == "save":
		e["save"] = sp.save
	if sp.kind == "attack":
		e["attack"] = true
	if sp.damage != "":
		e["damage"] = Spellcasting._damage_dice(hero, sp, level)
		e["damage_type"] = sp.damage_type
		e["half_on_save"] = sp.half
	if st.has("charges"):
		e["uses_left"] = int(st["charges"])
	return e


static func _gear_why(gs: Node, hero: Dictionary, e: Dictionary, st: Dictionary) -> String:
	if int(hero.get("hp", 0)) <= 0:
		return "%s is down" % hero.get("name", "")
	if st.has("charges") and int(st["charges"]) <= 0:
		return "no charge left (a long rest)"
	var key := str(st["key"])
	var use: Dictionary = Inventory.magic(key).get("use", {})
	if str(use.get("kind", "")) == "scroll":
		var sp := GameData.spell(str(st.get("spell", "")))
		if sp == null or not sp.id in Spellcasting.class_list(str(hero.get("class_id", "")), sp.level == 0):
			return "not a spell of %s's list" % hero.get("name", "")
	if str(use.get("kind", "")) == "slot" and not Spellcasting.is_caster(hero):
		return "only a spellcaster can draw on it"
	if gs.mode == "combat":
		if gs.current_actor() != str(hero.get("id", "")):
			return "not your turn"
		match str(e.get("time", "action")):
			"bonus":
				if not hero.get("has_bonus_action", true):
					return "bonus action used"
			"action":
				if not hero.get("has_action", true):
					return "action already used"
			"attack":
				if not gs.can_attack(hero):
					return "no attack left this turn"
	return ""
