class_name Inventory
extends RefCounted
## What a hero carries and wears (0.11.0 T2, the items engine; /home/claude/briefs/items-contract.md
## "Hero inventory"; docs/ARCHITECTURE.md "Items"). The rules' numbers are data/rules/items.json's;
## the items themselves are the catalogue's (GameData.item(): data/srd/equipment.json and
## magic_items.json). What the magic items do in play is ItemEffects (scripts/core/item_effects.gd),
## through the 0.8.0 hook points.
##
## A hero carries:
## - `inventory`: Array of stacks {key, n} (n >= 1), in the order they were gained. A stack may add
##   `name` (an item the catalogue doesn't know: a world's flavor item from before 0.11.0), `base`
##   (a magic weapon's or armour's catalogue weapon or armour: "longsword"), `spell` (a Spell
##   Scroll's), `damage_type` (a Potion or Ring of Resistance's), `charges` (a wand's, a Healer's
##   Kit's uses), `used` (true: a once-a-rest item spent). Gear that is one of a kind (magic
##   weapons, armour and worn things, anything with charges) never shares a stack: each is n 1.
## - `gold_cp`: coins as copper (shown as gold), never below 0. A coin item (cp, sp, ep, gp, pp)
##   gained is added here instead.
## - `equipped`: {main_hand?, armor?, shield?, ranged?} -> key; `off_hand` is in the contract and
##   refused (two-weapon fighting isn't played). Character.kit() follows it, so the hero's attack,
##   damage, Armor Class, Weapon Mastery and Sneak Attack are the worn gear's (refresh()).
## - `attuned`: [key] (at most attunement_max, 3), `attune_pending` (chosen, learned on the next
##   short rest), and the keys refresh() keeps: `item_abilities` ({ability: points an item adds}),
##   `item_fx` (the passive effects ItemEffects reads; absent when none), `item_speed` (squares of Speed the
##   gear gives or takes now), `item_added` (resistances
##   and condition immunities an item gave), `item_temp` (a potion's effects until the next rest).
## Every key but inventory, gold_cp and equipped is absent until used, so heroes, saves and hashes
## of heroes without such items stay small.
##
## Only GameState's intents change these (intent(), through GameState.handle_intent); the
## functions here that change a hero are called from them or from the other tracks' rules code
## (the shop, loot), never from view code.

const SLOTS := ["main_hand", "off_hand", "armor", "shield", "ranged"]
const INTENTS := ["equip", "unequip", "attune", "use_item", "give", "drop", "pick_up", "throw"]
const RULES_PATH := "res://data/rules/items.json"
const GOLD_KEY := "gold"        # a floor item of coins: {key: "gold", gold_cp}

static var _rules: Dictionary = {}
static var _magic: Dictionary = {}
static var _thrown: Dictionary = {}
static var _synced := -1         # GameData.weapons.size() after sync(): -1 not yet
const _NONE := {}                # read-only: no entry


# --- the rules' data ----------------------------------------------------------------------------

## data/rules/items.json, parsed once (read-only).
static func rules() -> Dictionary:
	if _rules.is_empty():
		var d = JSON.parse_string(FileAccess.get_file_as_string(RULES_PATH))
		_rules = d if typeof(d) == TYPE_DICTIONARY else {"magic": {}, "thrown": {}}
		_rules.make_read_only()
		_magic = _rules.get("magic", {})
		_thrown = _rules.get("thrown", {})
	return _rules


## What the engine plays of magic item `key` (items.json magic), or {} (read-only). A world's own
## magic item with `as` (T4: "plays as" an SRD item) plays as that item.
static func magic(key: String) -> Dictionary:
	if _rules.is_empty():
		rules()
	if not _magic.has(key) and "__" in key:
		var as_key := str(GameData.item(key).get("as", ""))
		if as_key != "" and as_key != key:
			return _magic.get(as_key, _NONE)   # an SRD item, or the classic dungeon's own
	return _magic.get(key, _NONE)


## Thrown gear `key` (items.json thrown), or {} (read-only).
static func thrown(key: String) -> Dictionary:
	if _rules.is_empty():
		rules()
	return _thrown.get(key, _NONE)


## Whether the engine plays item `key` (it does something in play): the keys T1's `played` flags follow.
static func played(key: String) -> bool:
	var e := GameData.item(key)
	var cat := str(e.get("category", ""))
	return not magic(key).is_empty() or not thrown(key).is_empty() or key in ["healers_kit", "thieves_tools"] or rules().get("coins", {}).has(key) \
		or (cat == "weapon" and e.has("damage")) or (cat in ["armor", "shield"] and (e.has("ac_base") or e.has("ac_bonus")))


## Every key the engine plays (items.json magic, thrown, the Healer's Kit), sorted.
static func played_keys() -> Array:
	var out: Array = []
	for k in rules().get("magic", {}):
		if not str(k).begins_with("_"):
			out.append(str(k))
	for k in rules().get("thrown", {}):
		if not str(k).begins_with("_"):
			out.append(str(k))
	out.append("healers_kit")
	out.sort()
	return out


## Why the host would refuse `intent` (equip, unequip, attune, use_item, throw, give, drop,
## pick_up) for `hero` now, in the words its log would use; "" when it would go ahead. The
## inventory panel's and the action bar's reasons (0.11.0 integration: T3's
## InventoryPanel.why_not asks this). Pure: changes nothing.
static func problem(gs: Node, hero: Dictionary, intent: Dictionary) -> String:
	var who := str(hero.get("name", "?"))
	if gs != null and gs.game_over:
		return "The delve is over."
	if int(hero.get("hp", 0)) <= 0:
		return "%s is down: unconscious heroes can't act." % who
	var kind := str(intent.get("type", ""))
	var key := str(intent.get("key", ""))
	var combat: bool = gs != null and gs.mode == "combat"
	var my_turn: bool = not combat or gs.current_actor() == str(hero["id"])
	var eq: Dictionary = hero.get("equipped", {}) if typeof(hero.get("equipped")) == TYPE_DICTIONARY else {}
	match kind:
		"equip":
			return equip_problem(gs, hero, key, str(intent.get("slot", "")))
		"unequip":
			var slot := str(intent.get("slot", ""))
			if slot == "" and key != "":
				for s2 in eq:
					if str(eq[s2]) == key:
						slot = s2
			if not eq.has(slot):
				return "%s has nothing there." % who
			if slot == "main_hand":
				return "%s keeps a weapon in hand: equip another one instead." % who
			if slot == "armor" and combat:
				return "Armour takes minutes to put on or off: not in a fight."
			if not my_turn:
				return "It isn't %s's turn." % who
		"attune":
			if intent.get("off", false) == true:
				return "" if key in hero.get("attuned", []) or key in hero.get("attune_pending", []) else "%s isn't attuned to that." % who
			if combat:
				return "Attuning takes a short rest: not in the middle of a fight."
			return can_attune(hero, key)
		"use_item", "throw":
			if not my_turn:
				return "It isn't %s's turn." % who
			if not has(hero, key):
				return "%s doesn't carry that." % who
			if str(magic(key).get("use", {}).get("kind", "")) == "heal":
				var t = intent.get("target")
				var target: Dictionary = gs.players.get(str(t), hero) if t != null and gs != null else hero
				if target.get("dead", false):
					return "It is too late for %s." % target.get("name", "?")
				if int(target.get("hp", 0)) >= int(target.get("max_hp", 0)):
					return "%s is not hurt." % target.get("name", "?")
				if combat and not hero.get("has_bonus_action", true):
					return "%s has already used their bonus action this turn." % who
				return ""
			for e in ItemEffects.gear_entries(gs, hero):
				if str(e.get("item_key", "")) == key:
					var why := str(e.get("why", ""))
					return why.left(1).to_upper() + why.substr(1) + ("." if why != "" and not why.ends_with(".") else "")
			if not ItemEffects._usable(key):
				return "%s works by itself: nothing to use." % display_name(gs, stack_of(hero, key))
		"give", "drop":
			if not my_turn:
				return "It isn't %s's turn." % who
			if kind == "give":
				var to := str(intent.get("to", ""))
				if gs == null or not gs.players.has(to) or to == str(hero["id"]):
					return "No ally next to you to take it."
				if gs.players[to].get("dead", false):
					return "It is too late for %s." % gs.players[to]["name"]
				if Rules.squares_between(hero["pos"], gs.players[to]["pos"]) > 1:
					return "%s can't reach %s from here: stand next to them." % [who, gs.players[to]["name"]]
				if intent.has("gold_cp"):
					return "" if gold(hero) > 0 else "%s has no coins to give." % who
			var n := _n(intent.get("n", 1))
			if count(hero, key) < n:
				return "%s doesn't carry that many." % who if has(hero, key) else "%s doesn't carry that." % who
			if str(eq.get("main_hand", "")) == key and count(hero, key) <= n:
				return "%s keeps a weapon in hand: equip another one first." % who
		"pick_up":
			var p: Vector2i = hero["pos"] if typeof(intent.get("at")) != TYPE_VECTOR2I else intent["at"]
			if Rules.squares_between(p, hero["pos"]) > 1:
				return "%s can't reach that from here." % who
			if gs == null or items_at(gs, p).is_empty():
				return "There is nothing to pick up there."
	return ""


static func attunement_max() -> int:
	return int(rules().get("attunement_max", 3))


# --- the catalogue's weapons and armour as GameData's ---------------------------------------------

## Makes every weapon and armour of the catalogue known to GameData.weapons, GameData.armor and the
## Weapon Mastery tables (heroes.json's keep theirs), so Character's rules (kit_of, armor_class_for,
## attack_mod_for, mastery_of, min_damage_die) work with any of them. Again after GameData reloads.
static func sync() -> void:
	if _synced >= 0 and _synced == GameData.weapons.size():
		return
	GameData.ensure_loaded()
	if _synced == GameData.weapons.size() and _synced >= 0:
		return
	var errs: Array[String] = []
	for e in GameData.items_by({"category": "weapon"}):
		var key := str(e.get("key", ""))
		if key == "" or GameData.weapons.has(key) or not e.has("damage") or Dice.parse(str(e["damage"])).is_empty():
			continue
		var props: Array = e.get("properties", [])
		var spec := {"name": str(e.get("name", key)).to_lower(), "damage": str(e["damage"]), "damage_type": str(e.get("damage_type", "bludgeoning")),
			"finesse": "finesse" in props}
		if e.has("range") and "ammunition" in props:
			spec["range"] = e["range"]
		GameData.weapons[key] = GameData.WeaponSpec.new(GameData._Reader.new(spec, "catalogue: " + key, errs))
		if not GameData.tricks.weapon_properties.has(key):
			GameData.tricks.weapon_properties[key] = props.map(func(p): return str(p))
		var mastery := str(e.get("mastery", ""))
		if mastery != "" and GameData.tricks.masteries.has(mastery) and not GameData.tricks.weapon_mastery.has(key):
			GameData.tricks.weapon_mastery[key] = mastery
	for cat in ["armor", "shield"]:
		for e in GameData.items_by({"category": cat}):
			var key := str(e.get("key", ""))
			if key == "" or key == "shield" or GameData.armor.has(key) or not e.has("ac_base"):
				continue
			var kind := str(e.get("kind", "light"))
			var cap := int(e.get("dex_cap", {"light": -1, "medium": 2, "heavy": 0}.get(kind, -1)))
			GameData.armor[key] = GameData.ArmorSpec.new(GameData._Reader.new({"name": str(e.get("name", key)), "base": int(e["ac_base"]), "dex_max": cap},
				"catalogue: " + key, errs))
	_synced = GameData.weapons.size()


## The catalogue entry of a hero's armour id (heroes.json's ids are mapped: kit_keys), or {}.
static func armor_entry(id: String) -> Dictionary:
	return GameData.item(str(rules().get("kit_keys", {}).get(id, id)))


# --- stacks ------------------------------------------------------------------------------------

## The hero's stacks, made sure of: a name (an inventory from before 0.11.0) becomes a stack
## (legacy_key()). Returns the hero's own Array.
static func stacks(hero: Dictionary) -> Array:
	if not hero.has("inventory") or typeof(hero["inventory"]) != TYPE_ARRAY:
		hero["inventory"] = []
	var inv: Array = hero["inventory"]
	for i in inv.size():
		if typeof(inv[i]) == TYPE_STRING:
			inv[i] = legacy_stack(str(inv[i]), "")
	return inv


## The stack an item name of the old inventories becomes: {key, n: 1} (and `name` when the
## catalogue doesn't know the key). `world`: the delve's setting id ("" the classic dungeon).
static func legacy_stack(item_name: String, world: String) -> Dictionary:
	var key := legacy_key(item_name, world)
	var st := {"key": key, "n": 1}
	if GameData.item(key).is_empty():
		st["name"] = item_name
	return st


## The key an old item name becomes: legacy_names (the potion), else "<world>__<words>"
## ("classic__a_rusted_key" in the classic dungeon).
static func legacy_key(item_name: String, world: String) -> String:
	var known: Dictionary = rules().get("legacy_names", {})
	if known.has(item_name):
		return str(known[item_name])
	if not GameData.item(item_name).is_empty():
		return item_name   # already a catalogue key (the dev mode's give)
	for c in Loot.curios_of(world):   # 0.11.0 T4: a world's old flavor item is a row of its trinket table now
		if str(c["name"]) == item_name:
			return str(c["key"])
	var slug := ""
	for ch in item_name.to_lower():
		slug += ch if (ch >= "a" and ch <= "z") or (ch >= "0" and ch <= "9") else "_"
	while slug.contains("__"):
		slug = slug.replace("__", "_")
	return "%s__%s" % [world if world != "" else "classic", slug.strip_edges().trim_prefix("_").trim_suffix("_").left(40)]


## Whether item `key` keeps one stack per item (magic gear, anything with charges).
static func unique(key: String) -> bool:
	var m := magic(key)
	return str(m.get("slot", "")) in ["main_hand", "armor", "shield", "worn"] or m.get("attune", false) or m.has("charges") \
		or m.has("base") or key == "healers_kit"


static func count(hero: Dictionary, key: String) -> int:
	var n := 0
	for st in stacks(hero):
		if str(st["key"]) == key:
			n += int(st.get("n", 1))
	return n


static func has(hero: Dictionary, key: String) -> bool:
	return count(hero, key) > 0


## The first stack of `key`, or {} (the hero's own Dictionary: change it only through intents).
static func stack_of(hero: Dictionary, key: String) -> Dictionary:
	for st in stacks(hero):
		if str(st["key"]) == key:
			return st
	return {}


## Adds n of `key` (coins go to gold_cp). `extra`: fields the new stacks carry (base, spell,
## damage_type, charges, name). A unique item gets one stack each, filled in by _fill().
## Returns the stacks added or grown.
static func add(hero: Dictionary, key: String, n: int = 1, extra: Dictionary = {}) -> Array:
	var out: Array = []
	if key == "" or n <= 0:
		return out
	var coins: Dictionary = rules().get("coins", {})
	if coins.has(key):
		add_gold(hero, int(coins[key]) * n)
		return out
	var inv := stacks(hero)
	var before := _numbers(hero)
	if unique(key):
		for i in n:
			var st := {"key": key, "n": 1}
			st.merge(extra, true)
			_fill(hero, st)
			inv.append(st)
			out.append(st)
		_regear(hero, before)
		return out
	for st in inv:
		if str(st["key"]) == key and _same_extra(st, extra):
			st["n"] = int(st.get("n", 1)) + n
			out.append(st)
			_regear(hero, before)
			return out
	var st := {"key": key, "n": n}
	st.merge(extra, true)
	_fill(hero, st)
	inv.append(st)
	out.append(st)
	_regear(hero, before)
	return out


static func _same_extra(st: Dictionary, extra: Dictionary) -> bool:
	for k in st:
		if k != "key" and k != "n" and st[k] != extra.get(k):
			return false
	for k in extra:
		if st.get(k) != extra[k]:
			return false
	return true


## Takes n of `key`; false (and nothing taken) when the hero has fewer, or when it would take
## the last weapon the hero holds in its main hand (equip another first). An item no longer
## carried is unequipped and its attunement ends.
static func remove(hero: Dictionary, key: String, n: int = 1) -> bool:
	if n <= 0 or count(hero, key) < n:
		return false
	if str(hero.get("equipped", {}).get("main_hand", "")) == key and count(hero, key) <= n:
		return false
	_take(hero, key, n)
	return true


## Takes n of key without the checks (the caller made them); returns the stacks taken
## [{key, n, ...}] (their extra fields, for give and drop).
static func _take(hero: Dictionary, key: String, n: int) -> Array:
	var inv := stacks(hero)
	var before := _numbers(hero)
	var taken: Array = []
	var left := n
	for i in range(inv.size() - 1, -1, -1):
		if left <= 0:
			break
		var st: Dictionary = inv[i]
		if str(st["key"]) != key:
			continue
		var k := mini(left, int(st.get("n", 1)))
		var part := st.duplicate(true)
		part["n"] = k
		taken.push_front(part)
		left -= k
		st["n"] = int(st.get("n", 1)) - k
		if int(st["n"]) <= 0:
			inv.remove_at(i)
	if not has(hero, key):
		var eq: Dictionary = hero.get("equipped", {})
		for slot in eq.keys():
			if str(eq[slot]) == key:
				eq.erase(slot)
		var att: Array = hero.get("attuned", [])
		att.erase(key)
		if att.is_empty():
			hero.erase("attuned")
		var pend: Array = hero.get("attune_pending", [])
		pend.erase(key)
		if pend.is_empty():
			hero.erase("attune_pending")
	_regear(hero, before)
	return taken


## The hero's coins, in copper.
static func gold(hero: Dictionary) -> int:
	return maxi(0, int(hero.get("gold_cp", 0)))


## Adds (or, negative, takes) copper; never below 0. Returns the change made.
static func add_gold(hero: Dictionary, cp: int) -> int:
	var before := gold(hero)
	hero["gold_cp"] = maxi(0, before + cp)
	return int(hero["gold_cp"]) - before


## "12 gp" / "12 gp 5 sp 3 cp" (the coins on hover).
static func gold_text(cp: int, coins: bool = false) -> String:
	@warning_ignore("integer_division")
	var gp := cp / 100
	if not coins:
		return "%d gp" % gp
	@warning_ignore("integer_division")
	var sp := (cp % 100) / 10
	var parts := ["%d gp" % gp]
	if sp > 0:
		parts.append("%d sp" % sp)
	if cp % 10 > 0:
		parts.append("%d cp" % (cp % 10))
	return " ".join(parts)


## Fills in what a new unique stack needs: a magic weapon's or armour's base, a Spell Scroll's
## spell, a resistance item's damage type, charges. No dice: the pick follows the hero and what
## it carries, so peers and replays agree.
static func _fill(hero: Dictionary, st: Dictionary) -> void:
	var key := str(st["key"])
	var m := magic(key)
	if m.has("base") and not st.has("base"):
		st["base"] = _base_for(hero, m)
	var use: Dictionary = m.get("use", {})
	if str(use.get("kind", "")) == "scroll" and not st.has("spell"):
		var pool: Array = rules().get("scroll_spells", {}).get(str(int(use.get("level", 1))), [])
		pool = pool.filter(func(s): return GameData.spell(str(s)) != null)
		if not pool.is_empty():
			st["spell"] = str(pool[_pick(hero, key, pool.size())])
	if (m.get("resist_type", false) or use.get("resist_type", false)) and not st.has("damage_type"):
		var types: Array = rules().get("resistance_types", ["fire"])
		st["damage_type"] = str(types[_pick(hero, key, types.size())])
	if m.has("charges") and not st.has("charges"):
		st["charges"] = int(m["charges"].get("max", 1))
	if key == "healers_kit" and not st.has("charges"):
		st["charges"] = int(rules().get("healers_kit", {}).get("uses", 10))


static func _pick(hero: Dictionary, key: String, size: int) -> int:
	var seen := 0
	for s in hero.get("inventory", []):
		seen += int(s.get("n", 1)) if typeof(s) == TYPE_DICTIONARY else 1
	return absi(("%s:%s:%d" % [str(hero.get("id", "")), key, seen]).hash()) % maxi(1, size)


## A magic weapon's or armour's base: what the hero holds or wears of that kind (if allowed),
## else the item's default.
static func _base_for(hero: Dictionary, m: Dictionary) -> String:
	var allowed: Array = m.get("bases", [])
	var mine := ""
	match str(m.get("base", "")):
		"weapon":
			mine = base_of_slot(hero, "main_hand")
		"armor":
			mine = base_of_slot(hero, "armor")
	if mine != "" and (allowed.is_empty() or mine in allowed) and _kind_ok(mine, m):
		return mine
	return str(m.get("default_base", ""))


static func _kind_ok(base: String, m: Dictionary) -> bool:
	var e := GameData.item(base)
	match str(m.get("base", "")):
		"weapon":
			return str(e.get("category", "")) == "weapon" and not "ammunition" in e.get("properties", [])
		"armor":
			return str(e.get("category", "")) == "armor"
	return true


## The catalogue key a stack is in the hand: its base for magic gear, else its key.
static func base_of(st: Dictionary) -> String:
	if st.is_empty():
		return ""
	var m := magic(str(st["key"]))
	if m.has("base"):
		return str(st.get("base", m.get("default_base", "")))
	return str(st["key"])


## The base key of what the hero has in `slot` ("" for nothing).
static func base_of_slot(hero: Dictionary, slot: String) -> String:
	var eq = hero.get("equipped")
	if typeof(eq) != TYPE_DICTIONARY or not eq.has(slot):
		return ""
	var key := str(eq[slot])
	if not magic(key).has("base"):
		return key   # mundane gear is its own base: no need to look in the pack
	return base_of(stack_of(hero, key))


## How an item is shown: the world's potion name for the Potion of Healing, a stack's own name,
## the catalogue's, a magic weapon with its base ("Longsword +1"), a scroll with its spell.
static func display_name(gs: Node, what: Variant) -> String:
	var st: Dictionary = what if typeof(what) == TYPE_DICTIONARY else {"key": str(what)}
	var key := str(st.get("key", ""))
	if key == "potion_of_healing" and gs != null and gs.has_method("world") and gs.world() != null:
		return gs.world().potion_name
	if st.has("name"):
		return str(st["name"])
	var e := GameData.item(key)
	var name := str(e.get("name", key.capitalize()))
	var m := magic(key)
	if m.has("base") and st.has("base"):
		var b := str(GameData.item(str(st["base"])).get("name", str(st["base"]).capitalize()))
		if key.begins_with("weapon_plus_") or key.begins_with("armor_plus_"):
			return "%s +%s" % [b, key.right(1)]
		if b != "" and str(st["base"]) != str(m.get("default_base", "")):
			return "%s (%s)" % [name, b]
	if st.has("spell") and GameData.spell(str(st["spell"])) != null:
		return "%s: %s" % [name, GameData.spell(str(st["spell"])).name]
	if st.has("damage_type"):
		return "%s (%s)" % [name, str(st["damage_type"])]
	return name


# --- attunement --------------------------------------------------------------------------------

## Why the hero can't attune to `key` now, or "" (SRD 5.2.1 Attunement: an item that requires it,
## carried, not already attuned, at most attunement_max at once; Emberdeep: chosen out of a fight,
## learned on the next short rest).
static func can_attune(hero: Dictionary, key: String) -> String:
	if not has(hero, key):
		return "%s doesn't carry that." % hero.get("name", "?")
	if not magic(key).get("attune", false) and not GameData.item(key).get("attunement", false):
		return "%s needs no attunement." % display_name(null, key)
	if key in hero.get("attuned", []):
		return "%s is already attuned to it." % hero.get("name", "?")
	var spoken := (hero.get("attuned", []) as Array).size() + (hero.get("attune_pending", []) as Array).size()
	if key in hero.get("attune_pending", []):
		return "%s will attune to it on the next short rest." % hero.get("name", "?")
	if spoken >= attunement_max():
		return "%s is attuned to %d items already (no more than %d)." % [hero.get("name", "?"), spoken, attunement_max()]
	return ""


static func attuned(hero: Dictionary, key: String) -> bool:
	return key in hero.get("attuned", [])


## The attunements chosen out of a fight, learned now (the short rest's "short_rest" provider in
## ItemEffects calls this). Returns the keys attuned.
static func learn_attunements(hero: Dictionary) -> Array:
	var done: Array = []
	var before := _numbers(hero)
	var pend: Array = hero.get("attune_pending", [])
	for key in pend.duplicate():
		var att: Array = hero.get("attuned", [])
		if att.size() < attunement_max() and has(hero, key) and not key in att:
			att.append(key)
			hero["attuned"] = att
			done.append(key)
	hero.erase("attune_pending")
	if not done.is_empty():
		_regear(hero, before)
	return done


# --- equipment ---------------------------------------------------------------------------------

## The slot an item goes in by default ("" when it isn't worn in a slot).
static func slot_for(key: String) -> String:
	var m := magic(key)
	var s := str(m.get("slot", ""))
	if s in ["main_hand", "armor", "shield"]:
		return s
	var e := GameData.item(key)
	match str(e.get("category", "")):
		"weapon":
			return "ranged" if "ammunition" in e.get("properties", []) else "main_hand"
		"armor":
			return "armor"
		"shield":
			return "shield"
	return ""


## Why the hero can't put `key` in `slot` now, or "". SRD 5.2.1 Armor Training and Weapon
## Proficiencies (training); a Two-Handed weapon and a Shield don't go together; Emberdeep: no
## armour on or off in a fight (it takes minutes), a Shield in a fight costs the action.
static func equip_problem(gs: Node, hero: Dictionary, key: String, slot: String) -> String:
	sync()
	var name := str(hero.get("name", "?"))
	if not has(hero, key):
		return "%s doesn't carry that." % name
	if slot == "":
		slot = slot_for(key)
	if slot == "off_hand":
		return "Two-weapon fighting isn't played yet: one weapon in hand."
	if not slot in SLOTS:
		return "That isn't something to hold or wear."
	if slot_for(key) != slot:
		return "%s doesn't go there." % display_name(gs, stack_of(hero, key))
	if str(hero.get("equipped", {}).get(slot, "")) == key:
		return "%s already has it ready." % name
	var base := base_of(stack_of(hero, key))
	var e := GameData.item(base)
	var combat: bool = gs != null and gs.mode == "combat"
	match slot:
		"armor":
			if combat:
				return "Armour takes minutes to put on or off: not in a fight."
			if not str(e.get("kind", "")) in _training(hero, "armor"):
				return "%s has no training with %s armour." % [name, str(e.get("kind", "that"))]
		"shield":
			if not "shield" in _training(hero, "armor"):
				return "%s has no training with shields." % name
			if "two_handed" in _props(base_of_slot(hero, "main_hand")):
				return "%s needs both hands for the %s." % [name, display_name(gs, base_of_slot(hero, "main_hand"))]
			if combat and (gs.current_actor() != hero["id"] or not hero.get("has_action", true)):
				return "A shield in a fight takes the action on your turn."
		"main_hand", "ranged":
			if not GameData.weapons.has(base):
				return "%s can't be wielded here." % display_name(gs, stack_of(hero, key))
			if not proficient(hero, base):
				return "%s isn't trained with the %s." % [name, str(e.get("name", base)).to_lower()]
			if slot == "main_hand" and "two_handed" in _props(base) and hero.get("equipped", {}).has("shield"):
				return "The %s needs both hands: take the shield off first." % str(e.get("name", base)).to_lower()
			if combat and gs.current_actor() != hero["id"]:
				return "It isn't %s's turn." % name
	return ""


static func _props(key: String) -> Array:
	return GameData.item(key).get("properties", GameData.tricks.weapon_properties.get(key, []))


static func _training(hero: Dictionary, what: String) -> Array:
	return rules().get("training", {}).get(str(hero.get("class_id", "")), {}).get(what, [])


## Whether the hero is proficient with weapon `base` (SRD 5.2.1 class traits, items.json training;
## Bracers of Archery add the bows while attuned).
static func proficient(hero: Dictionary, base: String) -> bool:
	var t := _training(hero, "weapons")
	var martial: bool = base in rules().get("martial_weapons", [])
	if not martial and "simple" in t:
		return true
	if martial and "martial" in t:
		return true
	var props := _props(base)
	if martial and "martial_light_finesse" in t and ("light" in props or "finesse" in props):
		return true
	for a in active(hero):
		if base in a[2].get("proficient", []):
			return true
	return false


## Character.kit_of() for a hero who carries `equipped`: the class's kit `k` with the gear the hero
## holds and wears in its place (main hand, armour, shield; the ranged slot, else the kit's spell).
static func kit_for(hero: Dictionary, k: GameData.Kit) -> GameData.Kit:
	sync()
	var eq: Dictionary = hero["equipped"]
	var w := base_of_slot(hero, "main_hand")
	w = w if GameData.weapons.has(w) else k.weapon
	var a := base_of_slot(hero, "armor")
	a = a if GameData.armor.has(a) else ""
	var sh: bool = eq.has("shield")
	var r := base_of_slot(hero, "ranged")
	r = r if GameData.weapons.has(r) else (k.ranged if not GameData.weapons.has(k.ranged) else "")
	if w == k.weapon and sh == k.shield and r == k.ranged and (a == k.armor or a == str(_rules.get("kit_keys", _NONE).get(k.armor, k.armor))):
		return k   # the class kit in hand (most heroes): the same numbers, no new Kit
	var out := GameData.Kit.new()
	out.id = k.id
	out.name = k.name
	out.weapon = w
	out.armor = a
	out.shield = sh
	out.ranged = r
	return out


## A new hero's gear: the class kit's weapon, armour, shield and ranged weapon into its pack
## (those it doesn't carry already) and in its hands and on its back; gold_cp 0. Its numbers stay
## those Character.build() gave (the kit is what it was built with).
static func outfit(hero: Dictionary) -> void:
	sync()
	stacks(hero)
	if not hero.has("gold_cp"):
		hero["gold_cp"] = 0
	var cls: GameData.HeroClass = GameData.classes.get(str(hero.get("class_id", "")))
	if cls == null:
		hero["equipped"] = {}
		return
	var saved = hero.get("equipped")
	hero.erase("equipped")
	var k := Character.kit_of(cls, hero)
	var before := _numbers(hero)
	var eq := {}
	var weapon_key := Character.weapon_id_named(str(hero.get("weapon", "")))
	if weapon_key == "":
		weapon_key = k.weapon
	for pair in [["main_hand", weapon_key], ["armor", str(rules().get("kit_keys", {}).get(k.armor, k.armor))],
			["shield", "shield" if k.shield else ""], ["ranged", k.ranged if GameData.weapons.has(k.ranged) else ""]]:
		var key := str(pair[1])
		if key == "":
			continue
		if not has(hero, key):
			stacks(hero).append({"key": key, "n": 1})
		eq[pair[0]] = key
	hero["equipped"] = eq if typeof(saved) != TYPE_DICTIONARY else saved
	_regear(hero, before)


## Fills in what a hero from before 0.11.0 (save format 14 and older) lacks: its old item names
## as stacks (a potion of healing becomes potion_of_healing), gold_cp 0, and its kit in hand
## (outfit()). `world`: the delve's setting id, for the old flavor items' keys.
static func upgrade_hero(h: Dictionary, world: String = "") -> void:
	if h.has("equipped") and h.has("gold_cp"):
		return
	var inv: Array = h.get("inventory", []) if typeof(h.get("inventory")) == TYPE_ARRAY else []
	var out: Array = []
	for it in inv:
		var st: Dictionary = legacy_stack(str(it), world) if typeof(it) == TYPE_STRING else it
		var merged := false
		for o in out:
			if str(o["key"]) == str(st["key"]) and not unique(str(st["key"])) and _same_extra(o, _extra_of(st)):
				o["n"] = int(o["n"]) + int(st.get("n", 1))
				merged = true
				break
		if not merged:
			out.append(st)
	h["inventory"] = out
	outfit(h)


static func _extra_of(st: Dictionary) -> Dictionary:
	var e := st.duplicate()
	e.erase("key")
	e.erase("n")
	return e


## Old floor items ({id, name, pos}: save format 14 and older) get their key and count.
static func upgrade_floor(items: Array, world: String = "") -> void:
	for it in items:
		if typeof(it) == TYPE_DICTIONARY and not it.has("key"):
			var st := legacy_stack(str(it.get("name", "")), world)
			it["key"] = st["key"]
			it["n"] = 1


# --- the gear's numbers ------------------------------------------------------------------------

## The items acting on the hero now: [[key, stack, magic]]: what it holds and wears (attuned if it
## requires attunement), what it carries that acts from the pack or needs no hand (attuned if it
## must be), and its temporary effects (key "temp:<key>").
static func active(hero: Dictionary) -> Array:
	var out: Array = []
	var eq: Dictionary = hero.get("equipped", {})
	var att: Array = hero.get("attuned", [])
	var seen := {}
	for st in hero.get("inventory", []):
		if typeof(st) != TYPE_DICTIONARY:
			continue
		var key := str(st["key"])
		var m := magic(key)
		if m.is_empty() or seen.has(key):
			continue
		var slot := str(m.get("slot", ""))
		if slot == "":
			continue   # a potion, a scroll: only when used
		if slot in ["main_hand", "armor", "shield"] and str(eq.get(slot, "")) != key:
			continue
		if m.get("attune", false) and not key in att:
			continue
		seen[key] = true
		out.append([key, st, m])
	for t in hero.get("item_temp", []):
		out.append(["temp:" + str(t.get("key", "")), t, t])
	return out


## The numbers the gear gives (pure): ac (Armor Class with the worn armour, shield and items),
## mod (the melee weapon's ability modifier), weapon (its id), damage, damage_type, con (the
## Constitution modifier), speed (squares the gear adds or takes).
static func _numbers(hero: Dictionary) -> Dictionary:
	var cls: GameData.HeroClass = GameData.classes.get(str(hero.get("class_id", "")))
	if cls == null or not hero.has("abilities"):
		return {}
	var kit := Character.kit_of(cls, hero)
	var ab: Dictionary = hero["abilities"]
	var ac := Character.armor_class_for(cls, kit, ab, Character.style_of(cls.id, hero))
	var str_need := 0
	var heavy_free := false
	var speed_min := 0
	for a in active(hero):
		ac += int(a[2].get("ac", 0))
		heavy_free = heavy_free or a[2].get("no_str_req", false)
		speed_min = maxi(speed_min, int(a[2].get("speed_min_ft", 0)))
	if kit.armor != "":
		str_need = int(armor_entry(kit.armor).get("str_req", 0))
	var feet := GameData.heroes.feet_per_square
	var speed := 0
	if str_need > 0 and int(ab.get("str", 10)) < str_need and not heavy_free:
		speed -= int(rules().get("str_penalty_ft", 10)) / feet
	var w: GameData.WeaponSpec = GameData.weapon(kit.weapon)
	var mod := Character.attack_mod_for(kit, ab)
	var sp: GameData.SpeciesSpec = GameData.species_of(str(hero.get("species", "")))
	var base_speed: int = (sp.speed / feet) if sp != null else int(GameData.balance.speed_tiles)
	if speed_min > 0:
		speed = maxi(speed, speed_min / feet - base_speed)
	ac -= wear_of(hero, "armor")   # 0.12.0 T5: rust or acid on the armour (Traits.wear_gear)
	return {"ac": ac, "mod": mod, "weapon": kit.weapon, "weapon_name": w.name if w else "", "damage_type": w.damage_type if w else "",
		"damage": (w.damage if w else "1d4") + ("%+d" % mod if mod != 0 else ""), "con": Rules.ability_modifier(int(ab.get("con", 10))), "speed": speed,
		"to_hit": -wear_of(hero, "main_hand")}


## 0.12.0 T5: the penalty the gear in `slot` has taken (a stack's `worn`: a Rust Monster's
## Antennae; Traits.wear_gear), 0 for none: armour offers that much less AC, a weapon that much
## less to hit.
static func wear_of(hero: Dictionary, slot: String) -> int:
	var eq = hero.get("equipped")
	if typeof(eq) != TYPE_DICTIONARY or not eq.has(slot):
		return 0
	return int(stack_of(hero, str(eq[slot])).get("worn", 0))


## Brings the hero's numbers in line with what it holds, wears, is attuned to and has drunk, by
## the difference from `before` (_numbers() taken before the change; as Character.level_up()
## does), so numbers set some other way stay; then the
## passive effects ItemEffects reads (item_fx), the resistances and condition immunities items
## give, and the ability scores they set. Every change of gear goes through it.
static func _regear(hero: Dictionary, before: Dictionary = {}) -> void:
	if not hero.has("abilities") or not hero.has("class_id") or not hero.has("equipped"):
		return
	if before.is_empty():
		before = _numbers(hero)
	_apply_abilities(hero)
	var after := _numbers(hero)
	if before.is_empty() or after.is_empty():
		return
	hero["ac"] = int(hero.get("ac", 10)) + int(after["ac"]) - int(before["ac"])
	hero["attack_bonus"] = int(hero.get("attack_bonus", 0)) + int(after["mod"]) - int(before["mod"]) + int(after.get("to_hit", 0)) - int(before.get("to_hit", 0))
	if after["weapon"] != before["weapon"] or int(after["mod"]) != int(before["mod"]):
		hero["damage"] = after["damage"]
		hero["weapon"] = after["weapon_name"]
		if str(after["damage_type"]) != "":
			hero["damage_type"] = after["damage_type"]
	var dcon := int(after["con"]) - int(before["con"])
	if dcon != 0:
		var dhp := dcon * int(hero.get("level", 1))
		hero["max_hp"] = maxi(1, int(hero["max_hp"]) + dhp)
		if int(hero["hp"]) > 0:
			hero["hp"] = clampi(int(hero["hp"]) + dhp, 1, int(hero["max_hp"]))
	# Speed: the squares the gear adds or takes now, against what it did when last applied
	# (item_speed), so a Strength the hero gained some other way counts too
	var dsp := int(after["speed"]) - int(hero.get("item_speed", 0))
	if dsp != 0:
		hero["speed"] = maxi(1, int(hero.get("speed", 6)) + dsp)
	if int(after["speed"]) != 0:
		hero["item_speed"] = int(after["speed"])
	else:
		hero.erase("item_speed")
	_apply_lists(hero)
	ItemEffects.summarise(hero)


## Ability scores the items set ("Strength 19 unless higher"): the hero keeps the points an item
## adds in item_abilities, so its own score (abilities minus those) is never lost.
static func _apply_abilities(hero: Dictionary) -> void:
	var had: Dictionary = hero.get("item_abilities", {})
	var want := {}
	for a in active(hero):
		var set_: Dictionary = a[2].get("set", {})
		for ab in set_:
			want[ab] = maxi(int(want.get(ab, 0)), int(set_[ab]))
	var now := {}
	var abilities: Dictionary = hero["abilities"]
	for ab in Rules.ABILITIES:
		var own := int(abilities.get(ab, 10)) - int(had.get(ab, 0))
		var add := maxi(0, int(want.get(ab, 0)) - own)
		abilities[ab] = own + add
		if add > 0:
			now[ab] = add
	if now.is_empty():
		hero.erase("item_abilities")
	else:
		hero["item_abilities"] = now


## Resistances and condition immunities from items: added to the hero's lists (Resolve.defense()
## reads them), those an item gave before taken away again; a species' own stay.
static func _apply_lists(hero: Dictionary) -> void:
	var had: Dictionary = hero.get("item_added", {})
	var want := {"resistances": [], "condition_immunities": []}
	for a in active(hero):
		for t in a[2].get("resist", []):
			want["resistances"].append(str(t))
		if a[2].get("resist_type", false) and a[1].has("damage_type"):
			want["resistances"].append(str(a[1]["damage_type"]))
		for c in a[2].get("condition_immune", []):
			want["condition_immunities"].append(str(c))
	var added := {}
	for list in want:
		var cur: Array = hero.get(list, []).duplicate()
		for x in had.get(list, []):
			cur.erase(x)
		var mine: Array = []
		for x in want[list]:
			if not x in cur:
				cur.append(x)
				mine.append(x)
		if cur.is_empty():
			hero.erase(list)
		else:
			hero[list] = cur
		if not mine.is_empty():
			added[list] = mine
	if added.is_empty():
		hero.erase("item_added")
	else:
		hero["item_added"] = added


## Re-reads the hero's gear after something outside the items engine changed its abilities (a
## level's Ability Score Improvement: GameState._check_level_ups calls it).
static func refresh(hero: Dictionary) -> void:
	_regear(hero)


## Whether a short rest would do something for the hero's items: an attunement chosen, waiting.
static func rest_useful(hero: Dictionary) -> bool:
	return not (hero.get("attune_pending", []) as Array).is_empty()


## Ends the potions' temporary effects (a short or long rest: ItemEffects). Returns their keys.
static func end_temp(hero: Dictionary) -> Array:
	var gone: Array = []
	for t in hero.get("item_temp", []):
		gone.append(str(t.get("key", "")))
	if hero.has("item_temp"):
		var before := _numbers(hero)
		hero.erase("item_temp")
		_regear(hero, before)
	return gone


static func add_temp(hero: Dictionary, effect: Dictionary) -> void:
	var before := _numbers(hero)
	var list: Array = hero.get("item_temp", [])
	for i in range(list.size() - 1, -1, -1):
		if str(list[i].get("key", "")) == str(effect.get("key", "")):
			list.remove_at(i)
	list.append(effect)
	hero["item_temp"] = list
	_regear(hero, before)


# --- the floor -------------------------------------------------------------------------------

## A floor item {id, key, n, name, pos} (name: what the view and the old code show), with extra
## fields (base, spell, charges, gold_cp, hazard, cells). Placed by the caller in gs.items.
static func floor_item(gs: Node, key: String, n: int, pos: Vector2i, extra: Dictionary = {}) -> Dictionary:
	var it := {"id": "i%d" % gs._next_id, "key": key, "n": maxi(1, n), "pos": pos}
	gs._next_id += 1
	it.merge(extra, true)
	if not it.has("name"):
		it["name"] = _floor_name(key, it)
	return it


static func _floor_name(key: String, it: Dictionary) -> String:
	if key == GOLD_KEY:
		return gold_text(int(it.get("gold_cp", 0)))
	var legacy := ""
	for nm in rules().get("legacy_names", {}):
		if str(rules()["legacy_names"][nm]) == key:
			legacy = str(nm)
	return legacy if legacy != "" else display_name(null, it)


## Floor items on square p (hazards cover their cells).
static func items_at(gs: Node, p: Vector2i) -> Array:
	var out: Array = []
	for it in gs.items:
		if it["pos"] == p or (it.has("cells") and p in it["cells"]):
			out.append(it)
	return out


## Puts a floor item into the hero's pack: coins as gold, a stack with its fields. Emits
## item_picked_up (and gold). The caller takes it off the floor.
static func take_floor_item(gs: Node, hero: Dictionary, it: Dictionary) -> void:
	var key := str(it.get("key", ""))
	if key == "" and it.has("name"):
		key = legacy_key(str(it["name"]), gs.setting_id)
	if key == GOLD_KEY or int(it.get("gold_cp", 0)) > 0 and key == GOLD_KEY:
		var got := add_gold(hero, int(it.get("gold_cp", 0)))
		gs._emit("gold", {"actor": hero["id"], "cp": got, "from": "floor"})
		gs.add_log("system", "%s picks up %s." % [hero["name"], gold_text(got, true)])
		return
	var extra := {}
	for k in it:
		if not k in ["id", "key", "n", "pos", "hazard", "cells", "by", "gold_cp"] and not (k == "name" and not GameData.item(key).is_empty()):
			extra[k] = it[k]
	add(hero, key, int(it.get("n", 1)), extra)
	var shown := display_name(gs, {"key": key, "name": it["name"]} if extra.has("name") else stack_of(hero, key))
	gs.add_log("system", "%s picks up %s." % [hero["name"], shown if int(it.get("n", 1)) == 1 else "%d × %s" % [int(it["n"]), shown]])
	gs._emit("item_picked_up", {"actor": hero["id"], "key": key, "n": int(it.get("n", 1)), "pos": it["pos"], "item": str(it.get("name", key))})
	gs._emit("item_gained", {"actor": hero["id"], "key": key, "n": int(it.get("n", 1)), "from": "floor"})
	gs._emit("pickup", {"actor": hero["id"], "item": str(it.get("name", key)), "key": key, "pos": it["pos"]})   # 0.7.0's event, still heard


## Walking onto a square: picks up what lies there (not a hazard a hero spread).
static func walk_over(gs: Node, hero: Dictionary) -> void:
	for it in gs.items.duplicate():
		if it["pos"] == hero["pos"] and not it.has("hazard"):
			gs.items.erase(it)
			take_floor_item(gs, hero, it)


# --- intents -----------------------------------------------------------------------------------

## The intents of the items engine (one handle_intent arm: equip, unequip, attune, use_item,
## give, drop, pick_up, throw). The sender owns the hero (GameState checked). A refused intent
## changes nothing but the log.
static func intent(gs: Node, hero: Dictionary, kind: String, i: Dictionary) -> void:
	stacks(hero)
	if not hero.has("equipped"):
		upgrade_hero(hero, gs.setting_id)
	match kind:
		"equip":
			_equip(gs, hero, str(i.get("key", "")), str(i.get("slot", "")))
		"unequip":
			_unequip(gs, hero, str(i.get("slot", "")), str(i.get("key", "")))
		"attune":
			var off = i.get("off", false)
			_attune(gs, hero, str(i.get("key", "")), off is bool and off)
		"use_item":
			ItemEffects.use(gs, hero, i)
		"give":
			_give(gs, hero, i)
		"drop":
			_drop(gs, hero, str(i.get("key", "")), _n(i.get("n", 1)))
		"pick_up":
			_pick_up(gs, hero, i.get("at"))
		"throw":
			ItemEffects.throw(gs, hero, i)


static func _n(v: Variant) -> int:
	return clampi(int(v), 1, 9999) if typeof(v) in [TYPE_INT, TYPE_FLOAT] else 1


## Whether the hero may handle items now (awake; in a fight only on its turn). Logs why not.
static func _may_act(gs: Node, hero: Dictionary, in_combat_ok: bool = true) -> bool:
	if int(hero.get("hp", 0)) <= 0:
		return false
	if gs.mode == "combat":
		if not in_combat_ok:
			gs.add_log("system", "Not in the middle of a fight.")
			return false
		if gs.current_actor() != hero["id"]:
			gs.add_log("system", "It isn't %s's turn." % hero["name"])
			return false
	return true


static func _equip(gs: Node, hero: Dictionary, key: String, slot: String) -> void:
	if int(hero.get("hp", 0)) <= 0:
		return
	if slot == "":
		slot = slot_for(key)
	var why := equip_problem(gs, hero, key, slot)
	if why != "":
		gs.add_log("system", why)
		return
	if slot == "shield" and gs.mode == "combat":
		hero["has_action"] = false
		hero["attacks_left"] = 0
	var eq: Dictionary = hero["equipped"]
	var old := str(eq.get(slot, ""))
	var before := _numbers(hero)
	eq[slot] = key
	_regear(hero, before)
	var shown := display_name(gs, stack_of(hero, key))
	gs.add_log("system", "%s %s %s%s (AC %d, %+d to hit, %s)." % [hero["name"], "wields" if slot in ["main_hand", "ranged"] else ("straps on" if slot == "shield" else "puts on"),
		shown, (" in place of %s" % display_name(gs, stack_of(hero, old))) if old != "" else "", int(hero["ac"]), int(hero["attack_bonus"]), hero["damage"]])
	gs._emit("equipped", {"actor": hero["id"], "key": key, "slot": slot, "was": old, "ac": int(hero["ac"]), "attack_bonus": int(hero["attack_bonus"])})


static func _unequip(gs: Node, hero: Dictionary, slot: String, key: String) -> void:
	if int(hero.get("hp", 0)) <= 0:
		return
	var eq: Dictionary = hero["equipped"]
	if slot == "" and key != "":
		for s in eq:
			if str(eq[s]) == key:
				slot = s
	if not eq.has(slot):
		gs.add_log("system", "%s has nothing there." % hero["name"])
		return
	if slot == "main_hand":
		gs.add_log("system", "%s keeps a weapon in hand: equip another one instead." % hero["name"])
		return
	if slot == "armor" and gs.mode == "combat":
		gs.add_log("system", "Armour takes minutes to put on or off: not in a fight.")
		return
	if gs.mode == "combat" and gs.current_actor() != hero["id"]:
		gs.add_log("system", "It isn't %s's turn." % hero["name"])
		return
	var old := str(eq[slot])
	var before := _numbers(hero)
	eq.erase(slot)
	_regear(hero, before)
	gs.add_log("system", "%s takes off %s (AC %d)." % [hero["name"], display_name(gs, stack_of(hero, old)), int(hero["ac"])])
	gs._emit("equipped", {"actor": hero["id"], "key": "", "slot": slot, "was": old, "ac": int(hero["ac"]), "attack_bonus": int(hero["attack_bonus"])})


## {type: "attune", actor, key, off?}: chooses an item to attune to on the next short rest (out of
## a fight); off: true ends an attunement now.
static func _attune(gs: Node, hero: Dictionary, key: String, off: bool) -> void:
	if int(hero.get("hp", 0)) <= 0:
		return
	if off:
		var att: Array = hero.get("attuned", [])
		var pend: Array = hero.get("attune_pending", [])
		if not key in att and not key in pend:
			gs.add_log("system", "%s isn't attuned to that." % hero["name"])
			return
		var before := _numbers(hero)
		att.erase(key)
		pend.erase(key)
		if att.is_empty():
			hero.erase("attuned")
		if pend.is_empty():
			hero.erase("attune_pending")
		_regear(hero, before)
		gs.add_log("system", "%s lets go of %s's attunement." % [hero["name"], display_name(gs, stack_of(hero, key))])
		gs._emit("attuned", {"actor": hero["id"], "key": key, "on": false, "pending": false})
		return
	if gs.mode == "combat":
		gs.add_log("system", "Attuning takes a short rest: not in the middle of a fight.")
		return
	var why := can_attune(hero, key)
	if why != "":
		gs.add_log("system", why)
		return
	var pend: Array = hero.get("attune_pending", [])
	pend.append(key)
	hero["attune_pending"] = pend
	gs.add_log("system", "%s will attune to %s on the next short rest." % [hero["name"], display_name(gs, stack_of(hero, key))])
	gs._emit("attuned", {"actor": hero["id"], "key": key, "on": true, "pending": true})


## {type: "give", actor, key, n?, to} or {type: "give", actor, gold_cp, to}: to an ally next to you
## (within 5 feet, diagonals too), who is not dead; in a fight on your turn.
static func _give(gs: Node, hero: Dictionary, i: Dictionary) -> void:
	if not _may_act(gs, hero):
		return
	var to := str(i.get("to", ""))
	if not gs.players.has(to) or to == str(hero["id"]):
		gs.add_log("system", "Give it to whom?")
		return
	var ally: Dictionary = gs.players[to]
	if ally.get("dead", false):
		gs.add_log("system", "It is too late for %s." % ally["name"])
		return
	if Rules.squares_between(hero["pos"], ally["pos"]) > 1:
		gs.add_log("system", "%s can't reach %s from here: stand next to them." % [hero["name"], ally["name"]])
		return
	stacks(ally)
	if not ally.has("equipped"):
		upgrade_hero(ally, gs.setting_id)
	if i.has("gold_cp"):
		var cp := clampi(int(i["gold_cp"]) if typeof(i["gold_cp"]) in [TYPE_INT, TYPE_FLOAT] else 0, 0, gold(hero))
		if cp <= 0:
			gs.add_log("system", "%s has no coins to give." % hero["name"])
			return
		add_gold(hero, -cp)
		add_gold(ally, cp)
		gs.add_log("system", "%s gives %s %s." % [hero["name"], ally["name"], gold_text(cp, true)])
		gs._emit("gold", {"actor": hero["id"], "cp": -cp, "from": "give", "to": to})
		gs._emit("gold", {"actor": to, "cp": cp, "from": "give", "by": hero["id"]})
		return
	var key := str(i.get("key", ""))
	var n := _n(i.get("n", 1))
	if count(hero, key) < n:
		gs.add_log("system", "%s doesn't carry that many." % hero["name"])
		return
	if str(hero["equipped"].get("main_hand", "")) == key and count(hero, key) <= n:
		gs.add_log("system", "%s keeps a weapon in hand: equip another one first." % hero["name"])
		return
	var shown := display_name(gs, stack_of(hero, key))
	for part in _take(hero, key, n):
		add(ally, key, int(part["n"]), _extra_of(part))
	gs.add_log("system", "%s gives %s %s." % [hero["name"], ally["name"], shown if n == 1 else "%d × %s" % [n, shown]])
	gs._emit("item_lost", {"actor": hero["id"], "key": key, "n": n, "to": to})
	gs._emit("item_gained", {"actor": to, "key": key, "n": n, "from": hero["id"]})


## {type: "drop", actor, key, n?}: lays it on the hero's square as a floor item (the hero walks
## off and back onto it to pick it up, or sends pick_up).
static func _drop(gs: Node, hero: Dictionary, key: String, n: int) -> void:
	if not _may_act(gs, hero):
		return
	if count(hero, key) < n:
		gs.add_log("system", "%s doesn't carry that many." % hero["name"])
		return
	if str(hero["equipped"].get("main_hand", "")) == key and count(hero, key) <= n:
		gs.add_log("system", "%s keeps a weapon in hand: equip another one first." % hero["name"])
		return
	var shown := display_name(gs, stack_of(hero, key))
	for part in _take(hero, key, n):
		var extra := _extra_of(part)
		gs.items.append(floor_item(gs, key, int(part["n"]), hero["pos"], extra))
	gs.add_log("system", "%s puts down %s." % [hero["name"], shown if n == 1 else "%d × %s" % [n, shown]])
	gs._emit("item_dropped", {"actor": hero["id"], "key": key, "n": n, "pos": hero["pos"]})
	gs._emit("item_lost", {"actor": hero["id"], "key": key, "n": n, "to": "floor"})


## {type: "pick_up", actor, at?}: what lies on the hero's square or one next to it (`at`; absent:
## its own), hazards it spread too (out of a fight: SRD 5.2.1, gathering caltrops takes a minute).
static func _pick_up(gs: Node, hero: Dictionary, at: Variant) -> void:
	if not _may_act(gs, hero):
		return
	var p: Vector2i = hero["pos"] if typeof(at) != TYPE_VECTOR2I else at
	if Rules.squares_between(p, hero["pos"]) > 1:
		gs.add_log("system", "%s can't reach that from here." % hero["name"])
		return
	var any := false
	for it in items_at(gs, p):
		if it.has("hazard") and gs.mode == "combat":
			gs.add_log("system", "Gathering up %s takes a minute: not in a fight." % str(it.get("name", "that")))
			continue
		gs.items.erase(it)
		take_floor_item(gs, hero, it)
		any = true
	if not any:
		gs.add_log("system", "There is nothing to pick up there.")


# --- for bots and the HUD ---------------------------------------------------------------------

## The best upgrade the hero carries and may equip now: {key, slot} (a weapon with more expected
## damage, armour or a shield that gives more AC), or {}. Pure: it tries each on a copy.
static func best_upgrade(gs: Node, hero: Dictionary) -> Dictionary:
	if not hero.has("equipped"):
		return {}
	var best := {}
	var base_score := _gear_score(hero)
	var best_score := base_score
	var tried := {}
	for st in hero.get("inventory", []):
		var key := str(st["key"])
		var slot := slot_for(key)
		if slot == "" or slot == "ranged" or tried.has(key) or str(hero["equipped"].get(slot, "")) == key:
			continue
		tried[key] = true
		if equip_problem(gs, hero, key, slot) != "":
			continue
		var copy: Dictionary = hero.duplicate(true)
		var b := _numbers(copy)
		copy["equipped"][slot] = key
		_regear(copy, b)
		var s := _gear_score(copy)
		if s > best_score + 0.01:
			best_score = s
			best = {"key": key, "slot": slot}
	return best


## AC counts 1.5 a point, the melee weapon's average damage on a hit plus its attack (each +1 to
## hit worth about a point of damage): a rough worth for bots.
static func _gear_score(hero: Dictionary) -> float:
	var dmg := Dice.parse(str(hero.get("damage", "1d4")))
	var avg := 0.0
	if not dmg.is_empty():
		avg = int(dmg["count"]) * (int(dmg["sides"]) + 1) / 2.0 + int(dmg["modifier"])
	for a in active(hero):
		avg += int(a[2].get("damage", 0)) + int(a[2].get("attack", 0))
		var ex: Dictionary = a[2].get("extra", {})
		if ex.has("dice"):
			var e := Dice.parse(str(ex["dice"]))
			if not e.is_empty():
				avg += int(e["count"]) * (int(e["sides"]) + 1) / 2.0
	return int(hero.get("ac", 10)) * 1.5 + avg + int(hero.get("attack_bonus", 0)) + int(hero.get("speed", 6)) * 0.5
