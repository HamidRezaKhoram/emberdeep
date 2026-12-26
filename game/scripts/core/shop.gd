class_name Shop
extends RefCounted
## Gold and the peddler (ROADMAP 0.11.0 "Gold and gear", "The peddler"; data/rules/shop.json,
## docs/DATA.md "The peddler").
##
## The peddler stands in the stairs-down room of every level of the deep (once a door has
## opened onto it) and in the landing (room 0) of every level below the first, where the stairs
## bring the party: the same figure at the foot and the head of each stair. Each world names its
## own (`peddler` in data/settings/<id>.json: {name, line}); the classic dungeon's is shop.json's.
## The GM voices it (T5): this module only emits `peddler_met {level, room, name, pos}`.
##
## Coins are kept as copper (`gold_cp` on a hero, the 0.11.0 item contract) and shown as gold,
## with the SRD 5.2.1's five denominations on hover (1 pp = 10 gp, 1 gp = 2 ep = 10 sp = 100 cp).
##
## The stock (`offer`) is a pure function of the seed and the level (its own RNG, never the dice
## or the generator's), so every peer and every replay sees the same wares; it never runs out
## (nothing about it is stored). The peddler sells at the item's SRD price and buys back at
## half (sell_percent): SRD 5.2.1 Equipment, "Selling Treasure".
##
## Intents (recorded through GameState.handle_intent, host-authoritative; the owner check there
## refuses a friend buying for someone else's hero):
##   {type: "buy", actor, key}    one of the offer's keys, for its price_cp
##   {type: "sell", actor, key}   one carried item the peddler will take, for sell_price()
## Refused, with the reason in the log and on the dimmed button (`buy_problem`, `sell_problem`):
## from afar (not in a peddler's room), in a fight, unconscious, short of gold.
## Events: shop_buy / shop_sell {actor, key, price_cp, level}, with the contract's
## item_gained / item_lost {actor, key, n, from | to: "peddler"} and gold {actor, cp, from}.

const INTENTS := ["buy", "sell"]
## The order wares are listed in (then by price).
const CATEGORY_ORDER := ["weapon", "armor", "shield", "ammunition", "gear", "tool", "potion", "scroll", "wondrous", "ring", "wand", "rod", "staff", "pack"]
## The SRD 5.2.1 coins, biggest first: [id, name, copper pieces each].
const COINS := [["pp", "platinum", 1000], ["gp", "gold", 100], ["ep", "electrum", 50], ["sp", "silver", 10], ["cp", "copper", 1]]

static var sell_percent := 50
static var mundane: Dictionary = {"weapon": 3, "armor": 2, "shield": 1, "ammunition": 1, "tool": 1, "gear": 4}
static var mundane_max_gp: Array[int] = [50, 100, 200, 400, 750]
static var always: Array[String] = ["potion_of_healing"]
static var common: Array[int] = [1]
static var uncommon: Array[int] = [0, 1]
static var magic_categories: Array[String] = ["potion", "scroll", "wondrous", "ring", "wand", "weapon", "armor", "ammunition"]
static var classic_peddler: Dictionary = {"name": "a peddler", "line": ""}


static func load_from(r: GameData._Reader) -> void:
	sell_percent = r.int_("sell_percent", 50, 0, 100)
	mundane = {}
	var m := r.child("mundane")
	for cat in m.keys():
		mundane[str(cat)] = m.int_(cat, 0, 0, 12)
	mundane_max_gp = r.ints("mundane_max_gp", [50] as Array[int], 0, 1000000)
	always = r.strings("always", ["potion_of_healing"] as Array[String])
	common = r.ints("common", [1] as Array[int], 0, 12)
	uncommon = r.ints("uncommon", [0] as Array[int], 0, 12)
	magic_categories = r.strings("magic_categories", ["potion"] as Array[String])
	var p := r.child("peddler")
	classic_peddler = {"name": p.str_("name", "a peddler"), "line": p.str_("line", "")}


# --- coins --------------------------------------------------------------------------------------

## Copper as the fewest coins, biggest first: {pp, gp, ep, sp, cp} (each an int, may be 0).
static func coins(cp: int) -> Dictionary:
	var left := maxi(0, cp)
	var out := {}
	for c in COINS:
		@warning_ignore("integer_division")
		out[c[0]] = left / int(c[2])
		left -= int(out[c[0]]) * int(c[2])
	return out


## Copper shown as gold: "12 gp", "12.5 gp", "0.35 gp"; under a gold piece the silver or copper
## it is ("5 sp", "1 cp"), as the SRD's price list writes small prices.
static func gold_text(cp: int) -> String:
	cp = maxi(0, cp)
	if cp >= 100 or cp == 0:
		if cp % 100 == 0:
			@warning_ignore("integer_division")
			return "%s gp" % _thousands(cp / 100)
		@warning_ignore("integer_division")
		var whole := cp / 100
		var frac := "%02d" % (cp % 100)
		return "%s.%s gp" % [_thousands(whole), frac.trim_suffix("0")]
	if cp % 10 == 0:
		@warning_ignore("integer_division")
		return "%d sp" % (cp / 10)
	return "%d cp" % cp


## The purse in a few characters, for the party frames: whole gold pieces ("37"), thousands as
## "1.5k" / "12k", "<1" under a gold piece (the coin beside it says gold; the tooltip has the sum).
static func gold_short(cp: int) -> String:
	@warning_ignore("integer_division")
	var gp := maxi(0, cp) / 100
	if gp >= 10000:
		@warning_ignore("integer_division")
		return "%dk" % (gp / 1000)
	if gp >= 1000:
		@warning_ignore("integer_division")
		return "%d.%dk" % [gp / 1000, (gp % 1000) / 100]
	if gp >= 1:
		return str(gp)
	return "<1" if cp > 0 else "0"


## The hover text: the five coins ("1 pp · 2 gp · 1 ep · 3 sp · 5 cp") and the gold it makes.
static func coins_text(cp: int) -> String:
	var c := coins(cp)
	var parts: Array = []
	for coin in COINS:
		parts.append("%d %s" % [int(c[coin[0]]), coin[0]])
	return "%s\n%s in all (%s copper). 1 pp = 10 gp; 1 gp = 2 ep = 10 sp = 100 cp." % [" · ".join(parts), gold_text(cp), _thousands(maxi(0, cp))]


static func _thousands(n: int) -> String:
	var s := str(absi(n))
	var out := ""
	while s.length() > 3:
		out = "," + s.right(3) + out
		s = s.left(s.length() - 3)
	return ("-" if n < 0 else "") + s + out


# --- prices -------------------------------------------------------------------------------------

## What the peddler asks: the item's SRD price (value_cp), 0 for an unknown key.
static func buy_price(key: String) -> int:
	return maxi(0, int(GameData.item(key).get("value_cp", 0)))


## What the peddler pays: sell_percent of the price, rounded down (half: SRD "Selling Treasure").
static func sell_price(key: String) -> int:
	@warning_ignore("integer_division")
	return buy_price(key) * sell_percent / 100


static func _at(list: Array, level: int) -> int:
	if list.is_empty():
		return 0
	return int(list[clampi(level, 0, list.size() - 1)])


# --- the stock ----------------------------------------------------------------------------------

## The peddler's wares on `level` (0-based, as GameState.dungeon_level): [{key, price_cp, name,
## category, rarity}], listed by category and price. Pure: the seed and the level only (and the
## world, for its own items).
static func offer(gs: Node, level: int) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("%d|shop|L%d" % [int(gs.world_seed), level])
	var keys: Array = []
	var cap := _at(mundane_max_gp, level) * 100
	var cats: Array = mundane.keys()
	cats.sort_custom(func(a, b): return _cat_rank(a) < _cat_rank(b) or (_cat_rank(a) == _cat_rank(b) and str(a) < str(b)))
	for cat in cats:
		var pool: Array = GameData.items_by({"category": cat, "rarity": "mundane"}).filter(func(it): return int(it.get("value_cp", 0)) > 0 and int(it.get("value_cp", 0)) <= cap)
		keys.append_array(_draw(rng, pool, int(mundane[cat]), keys))
	for k in always:
		if not k in keys and not GameData.item(k).is_empty():
			keys.append(k)
	var world := str(gs.get("setting_id")) if gs.get("setting_id") != null else ""
	for pair in [["common", _at(common, level)], ["uncommon", _at(uncommon, level)]]:
		var pool: Array = GameData.items_by({"rarity": pair[0]}).filter(func(it): return str(it.get("category", "")) in magic_categories \
			and int(it.get("value_cp", 0)) > 0 and _world_ok(it, world))
		keys.append_array(_draw(rng, pool, int(pair[1]), keys))
	var out: Array = []
	for k in keys:
		var it := GameData.item(k)
		out.append({"key": k, "price_cp": buy_price(k), "name": str(it.get("name", k)), "category": str(it.get("category", "")), "rarity": str(it.get("rarity", "mundane"))})
	out.sort_custom(func(a, b):
		var ra := _rarity_rank(a["rarity"])
		var rb := _rarity_rank(b["rarity"])
		if ra != rb:
			return ra < rb
		if _cat_rank(a["category"]) != _cat_rank(b["category"]):
			return _cat_rank(a["category"]) < _cat_rank(b["category"])
		return int(a["price_cp"]) < int(b["price_cp"]) or (int(a["price_cp"]) == int(b["price_cp"]) and str(a["key"]) < str(b["key"])))
	return out


## n keys from pool not already in `taken`, drawn with rng from the pool sorted by key.
static func _draw(rng: RandomNumberGenerator, pool: Array, n: int, taken: Array) -> Array:
	var ks: Array = pool.map(func(it): return str(it["key"])).filter(func(k): return not k in taken)
	ks.sort()
	var out: Array = []
	while out.size() < n and not ks.is_empty():
		out.append(ks.pop_at(rng.randi_range(0, ks.size() - 1)))
	return out


## An item belongs to every world (no `world`), or only to its own (`<world>__key`; the classic
## dungeon's are `classic__`).
static func _world_ok(it: Dictionary, world: String) -> bool:
	var w := str(it.get("world", ""))
	if w == "" and "__" in str(it["key"]):
		w = str(it["key"]).get_slice("__", 0)
	return w == "" or w == (world if world != "" else "classic")


static func _cat_rank(c: String) -> int:
	var i := CATEGORY_ORDER.find(c)
	return i if i >= 0 else CATEGORY_ORDER.size()


static func _rarity_rank(r: String) -> int:
	var i := ["mundane", "common", "uncommon", "rare", "very_rare", "legendary", "artifact"].find(r)
	return i if i >= 0 else 9


## Whether `key` is in the peddler's stock on this level.
static func sells(gs: Node, key: String) -> bool:
	for o in offer(gs, int(gs.dungeon_level)):
		if str(o["key"]) == key:
			return true
	return false


# --- where the peddler stands -------------------------------------------------------------------

## The rooms of this level where the peddler stands: the landing (room 0) below the first level,
## and the stairs-down room once a door has opened onto it.
static func peddler_rooms(gs: Node) -> Array:
	var out: Array = []
	if gs.dungeon == null:
		return out
	if int(gs.dungeon_level) > 0 and gs.dungeon.rooms.size() > 0:
		out.append(0)
	if gs.dungeon.stairs != DungeonGenerator.NO_STAIRS:
		var r: int = gs.dungeon.room_at(gs.dungeon.stairs)
		if r >= 0 and not r in out:
			out.append(r)
	return out


## The square the peddler is drawn on in a room: its first corner (view only: the peddler is no
## creature and blocks nothing).
static func peddler_tile(gs: Node, room_id: int) -> Vector2i:
	if gs.dungeon == null or room_id < 0 or room_id >= gs.dungeon.rooms.size():
		return Vector2i(-1, -1)
	var rect: Rect2i = gs.dungeon.rooms[room_id]["rect"]
	return rect.position


## {name, line}: the world's peddler (`peddler` in its file), or the classic dungeon's.
static func peddler(gs: Node) -> Dictionary:
	var w: WorldSetting = gs.world() if gs.has_method("world") else null
	if w != null and not w.peddler.is_empty():
		return w.peddler
	return classic_peddler


## The peddler's name as the start of a sentence ("A peddler", "Pip Lanternbag").
static func peddler_title(gs: Node) -> String:
	var n := str(peddler(gs)["name"])
	return n.left(1).to_upper() + n.substr(1)


## The peddler's room the hero stands in, or -1.
static func room_of(gs: Node, hero: Dictionary) -> int:
	if gs.dungeon == null:
		return -1
	var r: int = gs.dungeon.room_at(hero["pos"])
	return r if r in peddler_rooms(gs) else -1


# --- what may be done now -----------------------------------------------------------------------

## Why the hero can't trade with the peddler now, or "".
static func problem(gs: Node, hero: Dictionary) -> String:
	if gs.game_over:
		return "The delve is over."
	if int(hero.get("hp", 0)) <= 0:
		return "Unconscious: can't trade."
	if gs.mode == "combat":
		return "Not in a fight: the peddler keeps the pack shut."
	var rooms := peddler_rooms(gs)
	if rooms.is_empty():
		return "No peddler on this level yet: one waits by the stairs down."
	if room_of(gs, hero) < 0:
		return "Too far: the peddler trades only with heroes in %s." % _rooms_text(gs, rooms)
	return ""


static func _rooms_text(gs: Node, rooms: Array) -> String:
	var names: Array = []
	for r in rooms:
		var room: Dictionary = gs.dungeon.rooms[r]
		names.append(("the landing" if r == 0 and int(gs.dungeon_level) > 0 else "the room of the stairs down") + " (%s)" % gs.room_name(room))
	return " or ".join(names)


## Why the hero can't buy `key` now, or "".
static func buy_problem(gs: Node, hero: Dictionary, key: String) -> String:
	var p := problem(gs, hero)
	if p != "":
		return p
	if not sells(gs, key) or GameData.item(key).get("priceless", false):
		return "The peddler doesn't sell that here."
	var price := buy_price(key)
	if Inventory.gold(hero) < price:
		return "Not enough gold: %s, and %s has %s." % [gold_text(price), hero["name"], gold_text(Inventory.gold(hero))]
	return ""


## Why the hero can't sell `key` now, or "".
static func sell_problem(gs: Node, hero: Dictionary, key: String) -> String:
	var p := problem(gs, hero)
	if p != "":
		return p
	if key == "" or Inventory.count(hero, key) <= 0:
		return "Not carried."
	if GameData.item(key).get("priceless", false):
		return "Beyond any price: the peddler won't touch it."   # an artifact (T1: value 0, priceless)
	if sell_price(key) <= 0:
		return "The peddler has no use for that."
	var eq = hero.get("equipped", {})
	if typeof(eq) == TYPE_DICTIONARY and key in eq.values() and Inventory.count(hero, key) <= 1:
		return "Take it off first (it is equipped)."
	if key in hero.get("attuned", []) and Inventory.count(hero, key) <= 1:
		return "Attuned to it: end the bond first."
	return ""


# --- intents ------------------------------------------------------------------------------------

## {type: "buy" | "sell", actor, key}: one item at a time. Invalid requests change nothing but the
## log (the reason, as the dimmed button says it).
static func intent(gs: Node, hero: Dictionary, kind: String, intent: Dictionary) -> void:
	var key = intent.get("key", "")
	if typeof(key) != TYPE_STRING or (key as String).length() > 80:
		return
	if kind == "buy":
		_buy(gs, hero, key)
	elif kind == "sell":
		_sell(gs, hero, key)


static func _buy(gs: Node, hero: Dictionary, key: String) -> void:
	var why := buy_problem(gs, hero, key)
	if why != "":
		gs.add_log("system", "%s can't buy that: %s" % [hero["name"], why])
		return
	var price := buy_price(key)
	var n := maxi(1, int(GameData.item(key).get("quantity", 1)))
	Inventory.add_gold(hero, -price)
	Inventory.add(hero, key, n)
	gs.add_log("system", "%s buys %s from %s for %s." % [hero["name"], _log_name(gs, key), peddler(gs)["name"], gold_text(price)])
	gs._emit("gold", {"actor": hero["id"], "cp": -price, "from": "peddler"})
	gs._emit("item_gained", {"actor": hero["id"], "key": key, "n": n, "from": "peddler"})
	gs._emit("shop_buy", {"actor": hero["id"], "key": key, "price_cp": price, "level": int(gs.dungeon_level) + 1})


static func _sell(gs: Node, hero: Dictionary, key: String) -> void:
	var why := sell_problem(gs, hero, key)
	if why != "":
		gs.add_log("system", "%s can't sell that: %s" % [hero["name"], why])
		return
	var price := sell_price(key)
	if not Inventory.remove(hero, key, 1):
		return
	Inventory.add_gold(hero, price)
	gs.add_log("system", "%s sells %s to %s for %s." % [hero["name"], _log_name(gs, key), peddler(gs)["name"], gold_text(price)])
	gs._emit("item_lost", {"actor": hero["id"], "key": key, "n": 1, "to": "peddler"})
	gs._emit("gold", {"actor": hero["id"], "cp": price, "from": "peddler"})
	gs._emit("shop_sell", {"actor": hero["id"], "key": key, "price_cp": price, "level": int(gs.dungeon_level) + 1})


# --- meeting the peddler (GameState calls these) ------------------------------------------------

## The party reached a new level's landing (GameState._descend).
static func on_landing(gs: Node) -> void:
	if int(gs.dungeon_level) > 0:
		_met(gs, 0, "landing")


## A door opened onto `room` (GameState._open_door_at): the stairs room has the peddler.
static func on_room_opened(gs: Node, room: Dictionary) -> void:
	if room.has("stairs"):
		_met(gs, int(room["id"]), "stairs")


static func _met(gs: Node, room_id: int, where: String) -> void:
	var p := peddler(gs)
	var line := str(p.get("line", ""))
	gs.add_log("system", "%s waits %s, wares spread out.%s" % [peddler_title(gs), "at the landing" if where == "landing" else "by the stairs down",
		(" " + line) if line != "" else ""])
	gs._emit("peddler_met", {"level": int(gs.dungeon_level) + 1, "room": room_id, "name": str(p["name"]), "pos": peddler_tile(gs, room_id), "where": where})


# --- carried things, as the panels show them ----------------------------------------------------

## A hero's inventory as stacks [{key, n, name, index (of its first entry in the list)}], from
## either shape: T2's stacks ({key, n, id?}) or 0.10.0's names (a potion's name is its
## consumable's key; a flavor item keeps its words as the name and key ""). Stacks of one key
## are merged unless they carry an id (a unique thing).
static func stacks(hero: Dictionary) -> Array:
	var out: Array = []
	var at := {}
	var inv: Array = hero.get("inventory", [])
	for i in inv.size():
		var e = inv[i]
		var key := ""
		var n := 1
		var flavor := ""
		var uid = null
		if typeof(e) == TYPE_DICTIONARY:
			key = str(e.get("key", ""))
			n = maxi(1, int(e.get("n", 1)))
			uid = e.get("id")
		else:
			var s := str(e)
			var spec := GameData.consumable_named(s)
			if spec != null:
				key = spec.id
			elif not GameData.item(s).is_empty():
				key = s
			else:
				flavor = s
		var merge_key := key if key != "" else "flavor:" + flavor
		if uid == null and at.has(merge_key):
			out[at[merge_key]]["n"] += n
			continue
		var st := {"key": key, "n": n, "index": i, "flavor": flavor}
		if uid != null:
			st["id"] = uid
		else:
			at[merge_key] = out.size()
		out.append(st)
	return out


## An item's name inside a log sentence: a potion in the world's words as they stand ("a flask
## of the old woman's nettle tonic"), else the catalogue's name ("Light Crossbow").
static func _log_name(gs: Node, key: String) -> String:
	var spec: GameData.ConsumableSpec = GameData.consumables.get(key)
	if spec != null and gs.has_method("item_display_name"):
		return str(gs.item_display_name(spec.name))
	return str(GameData.item(key).get("name", key))


## How an item is called in this delve: a healing potion by the world's word for it, else the
## catalogue's name (a flavor item: its own words).
static func item_name(gs: Node, key: String, flavor := "") -> String:
	if key == "":
		return flavor.left(1).to_upper() + flavor.substr(1)
	var spec: GameData.ConsumableSpec = GameData.consumables.get(key)
	if spec != null and gs.has_method("item_display_name"):
		var n: String = gs.item_display_name(spec.name)
		return n.left(1).to_upper() + n.substr(1)
	return str(GameData.item(key).get("name", key))
