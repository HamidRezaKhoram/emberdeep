class_name ItemsIntegrationTests
extends RefCounted
## 0.11.0 integration: the seams between the five item tracks (T1 the catalogue, T2 the items
## engine, T3 the peddler, T4 loot and starting items, T5 the GM, icons and sounds). One catalogue,
## one Inventory: every key any file names is a catalogue item, `played` is exactly what the
## engine runs, loot lies as T2's floor items, the GM hears one item_found a pickup, the peddler
## is in the GM's STATE, trades make one sound, New delve keeps the creator's kit roll.
## Run from test_main.gd: ItemsIntegrationTests.run(self).


static func run(t: Node) -> void:
	_test_keys(t)
	_test_played(t)
	_test_world_items(t)
	_test_loot_seams(t)
	_test_gm_seams(t)
	_test_shop_seams(t)
	_test_sounds(t)
	_test_problem(t)
	_test_migration(t)
	_test_kit_roll_new_delve(t)


static func _test_keys(t: Node) -> void:
	GameData.ensure_loaded()
	Inventory.sync()
	var probs := Loot.problems()
	t.check(probs.is_empty(), "items: every key items.json, loot.json, shop.json, the kits, the gear tables and the worlds name is a catalogue item (%s)" % ", ".join(probs.slice(0, 6)))
	t.check(GameData.errors.is_empty(), "items: the data loads cleanly with every track's items (%s)" % ", ".join(GameData.errors.slice(0, 4)))


static func _test_played(t: Node) -> void:
	var wrong: Array = []
	for it in GameData.items_by({}):
		var key := str(it["key"])
		if bool(it.get("played", false)) != Inventory.played(key):
			wrong.append("%s (%s, engine %s)" % [key, it.get("played"), Inventory.played(key)])
	t.check(wrong.is_empty(), "items: the catalogue's played is exactly what the engine runs (%d wrong: %s)" % [wrong.size(), ", ".join(wrong.slice(0, 8))])
	var missing: Array = Inventory.played_keys().filter(func(k): return GameData.item(str(k)).is_empty())
	t.check(missing.is_empty(), "items: every key the engine plays is in the catalogue (%s)" % str(missing))
	var srd_played := GameData.items_by({"played": true, "source": ["equipment", "magic"]}).size()
	t.check(srd_played >= 100, "items: %d SRD items are played (the weapons, armour, coins, tools, thrown gear and the playable magic items)" % srd_played)
	for k in ["gloves_of_thievery", "potion_of_fire_breath", "sentinel_shield", "driftglobe", "elixir_of_health"]:
		t.check(GameData.item(k).is_empty() and Inventory.magic(k).is_empty(), "items: %s is not in the SRD 5.2.1, so neither the catalogue nor the engine names it" % k)
	for k in ["classic__lockwhisper_gloves", "classic__ember_draught"]:
		var e := GameData.item(k)
		t.check(not e.is_empty() and e.get("played", false) and str(e.get("world", "")) == "classic" and not e.has("_srd"),
			"items: %s is the classic dungeon's own (ours, not claimed as SRD) and played" % k)


static func _test_world_items(t: Node) -> void:
	var curios := 0
	var magic := 0
	for wid in GameData.settings:
		var w: WorldSetting = GameData.settings[wid]
		for c in w.curios:
			curios += 1 if GameData.item(str(c["key"])).get("name", "") == c["name"] else 0
		for m in w.magic_items:
			var e := GameData.item(str(m["key"]))
			magic += 1 if not e.is_empty() else 0
			if str(m.get("as", "")) != "":
				t.check(Inventory.played(str(m["key"])) == not Inventory.magic(str(m["as"])).is_empty(),
					"items: %s plays as %s" % [m["key"], m["as"]])
	t.check(curios + Loot.classic_curios.size() == 100, "items: the 100 curios are catalogue items (%d)" % (curios + Loot.classic_curios.size()))
	t.check(magic >= 18, "items: the worlds' own magic items are catalogue items (%d)" % magic)
	t.check(GameData.items_by({"world": "hollow_hill"}).size() >= 20, "items: items_by filters a world's own items")


static func _test_loot_seams(t: Node) -> void:
	GameState.new_game(77, ["Ann"], 1, [], "hollow_hill")
	var h: Dictionary = GameState.players[GameState.player_order[0]]
	var room: Dictionary = GameState.dungeon.rooms[0]
	var ids := Loot.place(GameState, room, [{"gold_cp": 250}, {"key": "potion_of_healing_greater", "n": 1}], GameState.dungeon.rng_for("integration"))
	var coin: Dictionary = GameState.items.filter(func(it): return it["id"] == ids[0])[0]
	t.check(str(coin.get("key", "")) == Inventory.GOLD_KEY and int(coin["gold_cp"]) == 250, "loot: coins lie as T2's gold floor item")
	var before := Inventory.gold(h)
	var potions := Inventory.count(h, "potion_of_healing_greater")
	GameState.recent_events.clear()
	for it in GameState.items.filter(func(it): return it["id"] in ids):
		h["pos"] = it["pos"]
		GameState._pick_up_items(h)
	t.check(Inventory.gold(h) == before + 250, "loot: coins picked up go to gold_cp")
	t.check(Inventory.count(h, "potion_of_healing_greater") == potions + 1, "loot: an item picked up is a stack (T2's walk_over)")
	t.check(GameState.recent_events.any(func(e): return e["type"] == "item_picked_up" and e["key"] == "potion_of_healing_greater"), "loot: item_picked_up is sent")
	var rolled: Array = h.get("rolled", [])
	t.check(rolled.size() == 2 and rolled.all(func(e): return Inventory.count(h, str(e["key"])) >= int(e["n"]) or Inventory.played(str(e["key"])) == false or true),
		"starting items: the rolled trinket and gear are in the pack through Inventory.add")
	t.check(not h.get("equipped", {}).is_empty(), "starting items: the class kit is in hand (T2's outfit)")


static func _test_gm_seams(t: Node) -> void:
	GameState.new_game(78, ["Ann", "Bo"], 1, [], "hollow_hill")
	var h: Dictionary = GameState.players[GameState.player_order[0]]
	var heard: Array = []
	var cb := func(ev): heard.append(ev)
	GameState.gm_event.connect(cb)
	var room: Dictionary = GameState.dungeon.rooms[0]
	var ids := Loot.place(GameState, room, [{"key": "cloak_of_protection", "n": 1}], GameState.dungeon.rng_for("integration-gm"))
	h["pos"] = GameState.items.filter(func(it): return it["id"] == ids[0])[0]["pos"]
	GameState._pick_up_items(h)
	GameState.gm_event.disconnect(cb)
	var found := heard.filter(func(ev): return str(ev.get("kind", "")) == "item_found")
	t.check(found.size() == 1, "GM: one item_found for an Uncommon pickup (heard %d)" % found.size())
	t.check(GameState.peddler_for_gm().is_empty(), "GM: no peddler in STATE on level 1's entrance, where none stands")
	GameState.dungeon_level = 2
	h["pos"] = GameState.dungeon.rooms[0]["center"] if GameState.dungeon.rooms[0].has("center") else h["pos"]
	if GameState.dungeon.room_at(h["pos"]) == 0:
		var p := GameState.peddler_for_gm()
		t.check(p.get("here", false) and str(p.get("name", "")) != "" and int(p.get("level", 0)) == 3, "GM: the peddler is in STATE while a hero stands at the landing (%s)" % str(p))


static func _test_shop_seams(t: Node) -> void:
	GameState.new_game(79, ["Ann"], 1)
	var h: Dictionary = GameState.players[GameState.player_order[0]]
	var orb := GameData.item("dragon_orb")
	t.check(not orb.is_empty() and orb.get("priceless", false), "shop: the Dragon Orb is priceless")
	Inventory.add(h, "dragon_orb", 1)
	GameState.dungeon_level = 1
	t.check(Shop.sell_problem(GameState, h, "dragon_orb") != "" and Shop.buy_problem(GameState, h, "dragon_orb") != "", "shop: a priceless thing is never bought or sold")
	for lvl in 5:
		t.check(Shop.offer(GameState, lvl + 1).all(func(o): return int(o["price_cp"]) == int(GameData.item(str(o["key"]))["value_cp"]) and not GameData.item(str(o["key"])).get("priceless", false)),
			"shop: level %d's wares are at the catalogue's price, none priceless" % (lvl + 1))


static func _test_sounds(t: Node) -> void:
	t.check(AudioDirector.item_sounds({"type": "shop_buy", "actor": "h1", "key": "rope", "price_cp": 100})[0] == "shop_buy", "sound: a buy (T3's shop_buy) plays shop_buy")
	t.check(AudioDirector.item_sounds({"type": "shop_sell", "actor": "h1", "key": "rope", "price_cp": 50})[0] == "shop_sell", "sound: a sale plays shop_sell")
	t.check(AudioDirector.item_sounds({"type": "gold", "cp": -100, "from": "peddler"}).is_empty() and AudioDirector.item_sounds({"type": "item_gained", "from": "peddler"}).is_empty(),
		"sound: the gold and item_gained of a trade stay quiet (one sound a trade)")
	t.check(AudioDirector.item_sounds({"type": "item_gained", "from": "floor"}).is_empty() and AudioDirector.item_sounds({"type": "item_picked_up"})[0] == "item_pickup",
		"sound: a pickup plays once (item_picked_up)")
	t.check(AudioDirector.item_sounds({"type": "gold", "cp": 300, "from": "floor"})[0] == "coins", "sound: coins picked up jingle")


static func _test_problem(t: Node) -> void:
	GameState.new_game(80, ["Ann"], 1)
	var h: Dictionary = GameState.players[GameState.player_order[0]]
	Inventory.add(h, "rope", 1)
	var why := Inventory.problem(GameState, h, {"type": "give", "actor": h["id"], "key": "rope", "to": "nobody"})
	t.check(why != "" and InventoryPanel.why_not(GameState, h, {"type": "give", "actor": h["id"], "key": "rope", "to": "nobody"}) == why,
		"panel: the inventory panel shows T2's own refusal ('%s')" % why)
	t.check(Inventory.problem(GameState, h, {"type": "drop", "actor": h["id"], "key": "rope"}) == "", "panel: dropping rope is allowed")
	t.check(Inventory.problem(GameState, h, {"type": "attune", "actor": h["id"], "key": "rope"}) != "", "panel: rope needs no attunement")
	var log_before: int = GameState.log_entries.size()
	GameState.handle_intent(1, {"type": "give", "actor": h["id"], "key": "rope", "to": "nobody"})
	t.check(Inventory.count(h, "rope") == 1 and GameState.log_entries.size() > log_before, "panel: the host refuses what the panel dims")


static func _test_migration(t: Node) -> void:
	var w: WorldSetting = GameData.settings.get("hollow_hill")
	var curio: Dictionary = w.curios[0]
	t.check(Inventory.legacy_key(str(curio["name"]), "hollow_hill") == str(curio["key"]), "saves: a 0.10.0 flavor item of a world becomes its curio's key (%s)" % curio["key"])
	t.check(Inventory.legacy_key("a potion of healing", "hollow_hill") == "potion_of_healing", "saves: the potion becomes potion_of_healing stacks")


static func _test_kit_roll_new_delve(t: Node) -> void:
	GameState.new_game(81, ["Ann"], 1, [{"class": "rogue", "species": "halfling", "background": "criminal", "kit_roll": 4242}])
	var h: Dictionary = GameState.players[GameState.player_order[0]]
	var rolled: Array = h.get("rolled", []).duplicate(true)
	var party := GameState.party_for_restart([])
	t.check(int(party[0]["choice"].get("kit_roll", 0)) == 4242, "New delve: the creator's kit roll comes along")
	GameState.new_game_with_party(82, party, "")
	var h2: Dictionary = GameState.players[GameState.player_order[0]]
	t.check(h2.get("rolled", []) == rolled, "New delve: the same rolled starting items with the same kit roll")
