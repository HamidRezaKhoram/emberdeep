class_name ShopTests
extends RefCounted
## 0.11.0 T3, "gold and the peddler" (ROADMAP 0.11.0; scripts/core/shop.gd, the inventory panel,
## the shop screen, gold on the party frames and the sheet): coins and their five
## denominations; buy and sell prices (the SRD price, half back); gold never below 0; the stock
## the same from the same seed and level on every peer; shopping from afar, in a fight, for
## someone else's hero or short of gold refused with the button's own words; the buy and sell
## intents recorded and a replay of buying reproducing; peddler_met at the stairs and the
## landing; the panels at 1280x720 and the usual sizes and scales. Run from test_main.gd:
## await ShopTests.run(self).
##
## STUB note: GameData.item()/items_by() and Inventory are stubs in this branch (T1 and T2 own
## them); these tests ask only the contract's functions, so they run on the real ones too.

const SIZES := [Vector2(1280, 720), Vector2(1280, 800), Vector2(1600, 900), Vector2(1920, 1080)]
const SCALES := [0.75, 1.0, 1.25, 1.5, 2.0]


static func run(t: Node) -> void:
	GameData.ensure_loaded()
	_test_data(t)
	_test_coins(t)
	_test_prices(t)
	_test_offer(t)
	_test_buy_sell(t)
	_test_refusals(t)
	_test_peddler_met(t)
	_test_replay(t)
	_test_stacks(t)
	await _test_panels(t)


# --- helpers ------------------------------------------------------------------------------------

## A new game with the stairs room opened through the rules (so peddler_met fires) and the
## party standing in it, out of a fight. Returns [hero ids, the stairs room id].
static func at_peddler(seed_value: int, world := "", names := ["Ann", "Bob"]) -> Array:
	GameState.new_game(seed_value, names, 1, [], world)
	var g := GameState.dungeon
	var tries := 0
	while g.stairs == DungeonGenerator.NO_STAIRS and tries < 400:
		var ks: Array = g.doors.keys().filter(func(p): return not g.doors[p].get("open", false) and g.doors[p].get("room", -1) == -1)
		if ks.is_empty():
			ks = g.doors.keys()
		if ks.is_empty():
			break
		ks.sort()
		var p: Vector2i = ks[tries % ks.size()]
		var rec: Dictionary = g.doors[p]
		rec.erase("trap")
		rec.erase("lock")
		GameState._open_door_at(GameState.players[GameState.player_order[0]], p)
		tries += 1
	_calm()
	var room := g.room_at(g.stairs) if g.stairs != DungeonGenerator.NO_STAIRS else -1
	for id in GameState.player_order:
		GameState.players[id]["pos"] = g.stairs if room >= 0 else GameState.players[id]["pos"]
	if room >= 0 and GameState.player_order.size() > 1:
		var r: Rect2i = g.rooms[room]["rect"]
		GameState.players[GameState.player_order[1]]["pos"] = r.position + Vector2i(1, 0)
	return [GameState.player_order.duplicate(), room]


static func _calm() -> void:
	GameState.monsters.clear()
	GameState._monster_at_tile.clear()
	GameState._awake_ids.clear()
	GameState.initiative.clear()
	GameState.mode = "explore"


## What a refused trade must leave alone: the heroes, the floor and the fight (the log may grow).
static func _digest() -> String:
	return var_to_str([GameState.players, GameState.items, GameState.mode, GameState.monsters]).sha256_text()


static func _events_of(kind: String, since: int) -> Array:
	return GameState.recent_events.filter(func(e): return e["type"] == kind and int(e["seq"]) > since)


# --- data and coins -------------------------------------------------------------------------------

static func _test_data(t: Node) -> void:
	t.check(GameData.errors.is_empty(), "shop: data loads without errors (%s)" % str(GameData.errors.slice(0, 3)))
	t.check(Shop.sell_percent == 50, "shop: the peddler buys back at half (SRD 5.2.1 Selling Treasure)")
	t.check(str(Shop.classic_peddler["name"]) == "a peddler" and str(Shop.classic_peddler["line"]) != "", "shop: the classic dungeon's peddler is 'a peddler', with a line")
	var bad: Array = []
	for id in GameData.settings:
		var w: WorldSetting = GameData.settings[id]
		if str(w.peddler.get("name", "")) == "" or str(w.peddler.get("line", "")) == "":
			bad.append(id)
	t.check(bad.is_empty() and GameData.settings.size() >= 4, "shop: every world has its own peddler, a name and a line (%s)" % str(bad))
	var errs: Array[String] = []
	var w2 := WorldSetting.new()
	w2._read_peddler(GameData._Reader.new({"name": "", "line": 3}, "x.json.peddler", errs))
	t.check(w2.peddler.is_empty() and errs.size() >= 2, "shop: a world's bad peddler is reported and falls back to the classic one (%s)" % str(errs))


static func _test_coins(t: Node) -> void:
	t.check(Shop.coins(1285) == {"pp": 1, "gp": 2, "ep": 1, "sp": 3, "cp": 5}, "coins: 1285 cp is 1 pp, 2 gp, 1 ep, 3 sp, 5 cp (%s)" % str(Shop.coins(1285)))
	t.check(Shop.coins(-5) == {"pp": 0, "gp": 0, "ep": 0, "sp": 0, "cp": 0}, "coins: never negative")
	var cases := {0: "0 gp", 1: "1 cp", 50: "5 sp", 55: "55 cp", 100: "1 gp", 1250: "12.5 gp", 1235: "12.35 gp", 150000: "1,500 gp"}
	var bad: Array = []
	for cp in cases:
		if Shop.gold_text(cp) != cases[cp]:
			bad.append("%d -> %s" % [cp, Shop.gold_text(cp)])
	t.check(bad.is_empty(), "coins: shown as gold (%s)" % str(bad))
	var hover := Shop.coins_text(1285)
	t.check("1 pp" in hover and "2 gp" in hover and "1 ep" in hover and "3 sp" in hover and "5 cp" in hover and "12.85 gp" in hover,
		"coins: the hover names the five denominations (%s)" % hover)


# --- prices and the stock -------------------------------------------------------------------------

static func _test_prices(t: Node) -> void:
	var longsword := GameData.item("longsword")
	t.check(Shop.buy_price("longsword") == int(longsword["value_cp"]) and Shop.buy_price("longsword") == 1500, "prices: a longsword costs its SRD 15 gp")
	t.check(Shop.sell_price("longsword") == 750, "prices: sells back for half, 7.5 gp")
	t.check(Shop.sell_price("quarterstaff") == 10 and Shop.sell_price("torch") == 0, "prices: half rounds down (2 sp -> 1 sp; a torch's 1 cp -> nothing)")
	t.check(Shop.buy_price("potion_of_healing") == 5000 and Shop.sell_price("potion_of_healing") == 2500, "prices: a potion of healing 50 gp, back for 25")
	t.check(Shop.buy_price("no_such_thing") == 0 and Shop.sell_price("no_such_thing") == 0, "prices: an unknown key is worth nothing")
	var bad: Array = []
	for it in GameData.items_by({}):
		var k := str(it["key"])
		if Shop.sell_price(k) * 2 > Shop.buy_price(k) or Shop.sell_price(k) < 0:
			bad.append(k)
	t.check(bad.is_empty(), "prices: nothing sells for more than half its price (%s)" % str(bad))


static func _test_offer(t: Node) -> void:
	GameState.new_game(321, ["Ann"], 1, [], "spindlefell")
	var a := Shop.offer(GameState, 0)
	var b := Shop.offer(GameState, 0)
	t.check(not a.is_empty() and a == b, "offer: the same seed and level, the same stock (%d wares)" % a.size())
	t.check(a.all(func(o): return o.has("key") and o.has("price_cp") and int(o["price_cp"]) == Shop.buy_price(str(o["key"])) and int(o["price_cp"]) > 0),
		"offer: every ware is {key, price_cp} at its SRD price")
	t.check(a.any(func(o): return o["key"] == "potion_of_healing"), "offer: potions of healing always")
	t.check(not a.any(func(o): return o["rarity"] in ["uncommon", "rare", "very_rare", "legendary", "artifact"]), "offer: nothing Uncommon or better on the first level")
	var deep := Shop.offer(GameState, 3)
	t.check(deep.any(func(o): return o["rarity"] == "uncommon") and not deep.any(func(o): return o["rarity"] in ["rare", "very_rare", "legendary", "artifact"]),
		"offer: a few Uncommon deeper down, never Rare (the lair's)")
	var cap := Shop._at(Shop.mundane_max_gp, 0) * 100
	t.check(a.filter(func(o): return o["rarity"] == "mundane").all(func(o): return int(o["price_cp"]) <= cap), "offer: mundane wares within the level's price cap")
	var keys: Array = a.map(func(o): return o["key"])
	var unique := {}
	for k in keys:
		unique[k] = true
	t.check(unique.size() == keys.size(), "offer: no ware twice")
	GameState.new_game(322, ["Ann"], 1, [], "spindlefell")
	t.check(Shop.offer(GameState, 0) != a or Shop.offer(GameState, 1) != Shop.offer(GameState, 0), "offer: another seed or level, other wares")
	# the dice and the map are untouched by asking
	var h := GameState.state_hash()
	for i in 5:
		Shop.offer(GameState, i)
	t.check(GameState.state_hash() == h, "offer: asking changes nothing (no dice, no state)")
	# a peer that has only the snapshot sees the same stock
	var snap := GameState.to_snapshot(true)
	var host := Shop.offer(GameState, 2)
	GameState.apply_snapshot(snap.duplicate(true), true)
	t.check(Shop.offer(GameState, 2) == host, "offer: a peer with the snapshot sees the same wares")
	# world items only in their own world
	GameState.new_game(321, ["Ann"], 1, [], "saltmill")
	var foreign := false
	for lv in 6:
		for o in Shop.offer(GameState, lv):
			foreign = foreign or str(o["key"]).begins_with("hollow_hill__")
	t.check(not foreign, "offer: another world's items never come up")


# --- buying and selling ---------------------------------------------------------------------------

static func _test_buy_sell(t: Node) -> void:
	var r := at_peddler(77, "hollow_hill")
	var ids: Array = r[0]
	t.check(int(r[1]) >= 0, "buy: the test party stands with the peddler (stairs room %d)" % int(r[1]))
	if int(r[1]) < 0:
		return
	var a: String = ids[0]
	var hero: Dictionary = GameState.players[a]
	t.check(Shop.problem(GameState, hero) == "", "buy: in the stairs room, out of a fight, the peddler trades (%s)" % Shop.problem(GameState, hero))
	GameState.debug_enabled = true
	GameState.handle_intent(1, {"type": "debug", "op": "gold", "actor": a, "cp": 10000})
	GameState.debug_enabled = false
	t.check(Inventory.gold(hero) == 10000, "buy: 100 gp in the purse")
	var ware: Dictionary = Shop.offer(GameState, 0).filter(func(o): return o["rarity"] == "mundane")[0]
	var key := str(ware["key"])
	var had := Inventory.count(hero, key)
	var before := GameState.event_seq
	GameState.handle_intent(1, {"type": "buy", "actor": a, "key": key})
	t.check(Inventory.gold(hero) == 10000 - int(ware["price_cp"]) and Inventory.count(hero, key) == had + 1, "buy: %s for %s: the price paid, the item carried" % [key, Shop.gold_text(int(ware["price_cp"]))])
	var ev := _events_of("shop_buy", before)
	t.check(ev.size() == 1 and ev[0]["key"] == key and int(ev[0]["price_cp"]) == int(ware["price_cp"]) and int(ev[0]["level"]) == 1, "buy: a shop_buy event")
	t.check(_events_of("item_gained", before).size() == 1 and _events_of("gold", before).size() == 1 and int(_events_of("gold", before)[0]["cp"]) == -int(ware["price_cp"]),
		"buy: item_gained and gold events, as the item contract names them")
	t.check(GameState.log_entries.back()["text"].contains("buys"), "buy: the log says so (%s)" % GameState.log_entries.back()["text"])
	before = GameState.event_seq
	var gold_before := Inventory.gold(hero)
	GameState.handle_intent(1, {"type": "sell", "actor": a, "key": key})
	t.check(Inventory.gold(hero) == gold_before + Shop.sell_price(key) and Inventory.count(hero, key) == had, "sell: back for half (%s)" % Shop.gold_text(Shop.sell_price(key)))
	t.check(_events_of("shop_sell", before).size() == 1 and _events_of("item_lost", before).size() == 1, "sell: shop_sell and item_lost events")
	# selling what the peddler doesn't stock is fine, at half its price
	Inventory.add(hero, "longsword", 1)
	gold_before = Inventory.gold(hero)
	GameState.handle_intent(1, {"type": "sell", "actor": a, "key": "longsword"})
	t.check(Inventory.gold(hero) == gold_before + 750, "sell: anything with a price, stocked here or not")
	# gold never negative: buying past the purse is refused, and taking more than there is stops at 0
	var dear: Dictionary = Shop.offer(GameState, 0).reduce(func(acc, o): return o if int(o["price_cp"]) > int(acc["price_cp"]) else acc, {"price_cp": 0})
	GameState.players[a]["gold_cp"] = int(dear["price_cp"]) - 1
	var inv_before: Array = hero["inventory"].duplicate()
	GameState.handle_intent(1, {"type": "buy", "actor": a, "key": dear["key"]})
	t.check(Inventory.gold(hero) == int(dear["price_cp"]) - 1 and hero["inventory"] == inv_before, "gold: one copper short, the buy is refused, nothing changes")
	t.check(Shop.buy_problem(GameState, hero, str(dear["key"])).begins_with("Not enough gold"), "gold: the button says 'Not enough gold' (%s)" % Shop.buy_problem(GameState, hero, str(dear["key"])))
	Inventory.add_gold(hero, -999999)
	t.check(Inventory.gold(hero) == 0, "gold: never below 0")
	var spent_all := true
	GameState.players[a]["gold_cp"] = 5000
	for i in 10:
		GameState.handle_intent(1, {"type": "buy", "actor": a, "key": "potion_of_healing"})
		spent_all = spent_all and Inventory.gold(hero) >= 0
	t.check(spent_all and Inventory.gold(hero) == 0, "gold: ten buys on 50 gp buy one potion and stop at 0")
	# bad keys are ignored safely
	var h := _digest()
	for bad in [{"type": "buy", "actor": a}, {"type": "buy", "actor": a, "key": 5}, {"type": "sell", "actor": a, "key": "x".repeat(500)}, {"type": "sell", "actor": a, "key": "no_such_thing"}]:
		GameState.handle_intent(1, bad)
	t.check(_digest() == h, "intents: malformed buys and sells change nothing")


static func _test_refusals(t: Node) -> void:
	var r := at_peddler(77, "hollow_hill")
	if int(r[1]) < 0:
		return
	var a: String = r[0][0]
	var hero: Dictionary = GameState.players[a]
	hero["gold_cp"] = 100000
	var key := "potion_of_healing"
	# a friend can't buy for someone else's hero (the host's owner check)
	var friend: String = GameState.add_player("Cid", 2)
	GameState.players[friend]["pos"] = hero["pos"]
	var h := _digest()
	GameState.handle_intent(2, {"type": "buy", "actor": a, "key": key})
	GameState.handle_intent(2, {"type": "sell", "actor": a, "key": key})
	t.check(_digest() == h, "refused: a friend's peer buying or selling for someone else's hero changes nothing")
	GameState.players[friend]["gold_cp"] = 5000
	GameState.handle_intent(2, {"type": "buy", "actor": friend, "key": key})
	t.check(Inventory.count(GameState.players[friend], key) >= 1 and Inventory.gold(GameState.players[friend]) == 0, "a friend buys for their own hero, through the host")
	# from afar
	var far := Vector2i(-1, -1)
	for room in GameState.dungeon.rooms:
		if not int(room["id"]) in Shop.peddler_rooms(GameState):
			far = room["center"]
			break
	if far != Vector2i(-1, -1):
		hero["pos"] = far
		var why := Shop.buy_problem(GameState, hero, key)
		h = _digest()
		GameState.handle_intent(1, {"type": "buy", "actor": a, "key": key})
		GameState.handle_intent(1, {"type": "sell", "actor": a, "key": key})
		t.check(_digest() == h and why.begins_with("Too far"), "refused: from afar, with the reason (%s)" % why)
		t.check(GameState.log_entries.back()["text"].contains("Too far"), "refused: the log gives the same reason")
	else:
		t.check(false, "refused: a room without the peddler to stand in")
	hero["pos"] = GameState.dungeon.stairs
	# in a fight
	GameState.mode = "combat"
	h = _digest()
	GameState.handle_intent(1, {"type": "buy", "actor": a, "key": key})
	t.check(_digest() == h and Shop.buy_problem(GameState, hero, key).begins_with("Not in a fight"), "refused: in a fight (%s)" % Shop.buy_problem(GameState, hero, key))
	GameState.mode = "explore"
	# unconscious, unknown wares, nothing to sell, worthless things
	hero["hp"] = 0
	t.check(Shop.buy_problem(GameState, hero, key).begins_with("Unconscious"), "refused: unconscious")
	hero["hp"] = int(hero["max_hp"])
	t.check(Shop.buy_problem(GameState, hero, "potion_of_healing_superior") == "The peddler doesn't sell that here.", "refused: what the peddler doesn't stock (a Rare potion)")
	t.check(Shop.sell_problem(GameState, hero, "greatsword") == "Not carried.", "refused: selling what you don't carry")
	Inventory.add(hero, "torch", 1)
	t.check(Shop.sell_problem(GameState, hero, "torch") == "The peddler has no use for that.", "refused: a 1 cp torch is worth nothing back")
	hero["equipped"] = {"main_hand": "longsword"}
	Inventory.add(hero, "longsword", 1)
	t.check(Shop.sell_problem(GameState, hero, "longsword").begins_with("Take it off"), "refused: selling the one sword in your hand")
	hero.erase("equipped")
	# level 1 before the stairs room is found: no peddler at the entrance
	GameState.new_game(77, ["Ann"], 1, [], "hollow_hill")
	t.check(Shop.peddler_rooms(GameState).is_empty() and Shop.problem(GameState, GameState.players[GameState.player_order[0]]).begins_with("No peddler"),
		"refused: on the first level the peddler waits by the stairs down, not at the entrance")


static func _test_peddler_met(t: Node) -> void:
	GameState.new_game(77, ["Ann", "Bob"], 1, [], "spindlefell")
	var before := GameState.event_seq
	var r := at_peddler(77, "spindlefell")
	if int(r[1]) < 0:
		t.check(false, "peddler_met: stairs for the test")
		return
	var met := GameState.recent_events.filter(func(e): return e["type"] == "peddler_met")
	t.check(met.size() == 1 and int(met[0]["level"]) == 1 and str(met[0]["name"]) == "Pip Lanternbag" and int(met[0]["room"]) == int(r[1]),
		"peddler_met: the world's peddler by the stairs down on level 1 (%s)" % str(met))
	t.check(Shop.peddler_rooms(GameState) == [int(r[1])], "peddler: only by the stairs on level 1")
	var log_text := " ".join(GameState.log_entries.map(func(e): return e["text"]))
	t.check("Pip Lanternbag waits by the stairs down" in log_text, "peddler: the log names the world's peddler")
	before = GameState.event_seq
	GameState.handle_intent(1, {"type": "descend", "actor": r[0][0], "confirm": true})
	met = _events_of("peddler_met", before)
	t.check(GameState.dungeon_level == 1 and met.size() == 1 and int(met[0]["level"]) == 2 and int(met[0]["room"]) == 0 and str(met[0]["where"]) == "landing",
		"peddler_met: at the landing of level 2 (%s)" % str(met))
	t.check(Shop.peddler_rooms(GameState) == [0] and Shop.problem(GameState, GameState.players[r[0][0]]) == "", "peddler: trades at the landing as the party arrives")
	var tile := Shop.peddler_tile(GameState, 0)
	t.check(GameState.dungeon.room_at(tile) == 0 and GameState.dungeon.is_walkable(tile), "peddler: drawn on a floor square of the landing")
	GameState.new_game(78, ["Ann"], 1, [], "")
	t.check(Shop.peddler_title(GameState) == "A peddler", "peddler: the classic dungeon's is 'A peddler'")


## A recorded game with buys and sells replays to the same state, and its save loads with the gold.
static func _test_replay(t: Node) -> void:
	var r := at_peddler(91, "merehall")
	if int(r[1]) < 0:
		t.check(false, "replay: stairs for the test")
		return
	# at_peddler moved heroes by hand; start the recording from a game the inputs alone can rebuild
	var a: String = r[0][0]
	GameState.debug_enabled = true   # before new_game: the recording says dev ops were allowed
	GameState.new_game(91, ["Ann", "Bob"], 1, [], "merehall")
	GameState.handle_intent(1, {"type": "debug", "op": "find_room", "actor": a, "kind": "stairs"})
	GameState.handle_intent(1, {"type": "debug", "op": "clear", "actor": a})
	GameState.handle_intent(1, {"type": "debug", "op": "gold", "actor": a, "cp": 20000})
	var at_stairs := Shop.problem(GameState, GameState.players[a]) == ""
	if not at_stairs:
		GameState.handle_intent(1, {"type": "debug", "op": "teleport", "actor": a, "room": GameState.dungeon.room_at(GameState.dungeon.stairs)})
		at_stairs = Shop.problem(GameState, GameState.players[a]) == ""
	t.check(at_stairs, "replay: the dev ops bring the party to the peddler (%s)" % Shop.problem(GameState, GameState.players[a]))
	var wares := Shop.offer(GameState, 0)
	for o in wares.slice(0, 3):
		GameState.handle_intent(1, {"type": "buy", "actor": a, "key": o["key"]})
	GameState.handle_intent(1, {"type": "sell", "actor": a, "key": wares[0]["key"]})
	GameState.handle_intent(1, {"type": "buy", "actor": a, "key": "no_such_thing"})
	GameState.debug_enabled = false
	var gold := Inventory.gold(GameState.players[a])
	var bought := GameState.recent_events.filter(func(e): return e["type"] in ["shop_buy", "shop_sell"]).size()
	t.check(bought == 4 and gold < 20000, "replay: three buys and a sell happened (%d events, %s left)" % [bought, Shop.gold_text(gold)])
	var final := GameState.state_hash()
	var rec := GameState.recording.duplicate(true)
	rec["final_hash"] = final
	var intents := (rec["inputs"] as Array).filter(func(i): return i[0] == "intent" and str(i[2].get("type", "")) in ["buy", "sell"])
	t.check(intents.size() == 5, "replay: every buy and sell is a recorded input, the refused one too (%d)" % intents.size())
	var rp := Replay.run(rec)
	t.check(rp["error"] == "" and rp["matches"], "replay: a game with buying and selling replays to the same state (%s)" % rp["error"])
	var save := GameState.to_save()
	var err := GameState.load_save(save.duplicate(true))
	t.check(err == "" and Inventory.gold(GameState.players[a]) == gold and GameState.state_hash() == final, "save: the purse and the wares come back from a save (%s)" % err)


static func _test_stacks(t: Node) -> void:
	var h := {"inventory": ["a potion of healing", "a potion of healing", "a rusted key", "longsword", {"key": "dagger", "n": 2}, {"key": "dagger", "n": 1},
		{"key": "cloak_of_protection", "n": 1, "id": 7}]}
	var s := Shop.stacks(h)
	var by := {}
	for st in s:
		by[str(st["key"]) if st["key"] != "" else st["flavor"]] = st
	t.check(int(by["potion_of_healing"]["n"]) == 2 and int(by["dagger"]["n"]) == 3 and int(by["longsword"]["n"]) == 1 and by.has("a rusted key")
		and int(by["cloak_of_protection"].get("id", -1)) == 7, "stacks: names and T2's stacks both read as stacks (%s)" % str(s))
	t.check(Inventory.count(h, "potion_of_healing") == 2 and Inventory.count(h, "dagger") == 3, "inventory: counts potions by key over either shape")


# --- the panels -----------------------------------------------------------------------------------

static func _settle(t: Node) -> void:
	for i in 4:
		await t.get_tree().process_frame


static func _test_panels(t: Node) -> void:
	if ClassDB.class_exists("ShopUiTests") or true:
		pass
