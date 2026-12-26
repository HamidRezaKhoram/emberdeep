class_name GMItemTests
extends RefCounted
## 0.11.0 T5: items and the game master (docs/AI_GAME_MASTER.md, "Items, gold and the peddler"),
## item icons (docs/ASSETS.md, "Item icons"), the item sounds and the dev panel's items. The
## catalogue and inventory are read through ItemLookup (T1's catalogue, T2's Inventory).
## Run from test_main.gd: GMItemTests.run(self).

const PARTY := ["Ann", "Bob"]


static func run(t: Node) -> void:
	_test_lookup(t)
	_test_icons(t)
	_test_give_item(t)
	_test_give_limits(t)
	_test_state(t)
	_test_events(t)
	_test_offline(t)
	_test_schema_and_prompt(t)
	_test_saves_and_replay(t)
	_test_sounds(t)
	_test_dev_panel(t)


static func _say(text: String, actor: String = "h1") -> Dictionary:
	return {"kind": "player_action", "text": "%s says/does: %s" % [GameState.players[actor]["name"], text], "actor": actor, "chain": 0}


static func _give(key: String, n: int, event: Dictionary) -> bool:
	var a := OfflineProvider.action("give_item")
	a["item"] = key
	a["count"] = n
	GameState.apply_gm_response({"narration": "", "actions": [a]}, event)
	return GameState.last_gm_result.get("applied", []).has("give_item")


static func _test_lookup(t: Node) -> void:
	var sword := ItemLookup.item("longsword")
	t.check(sword.get("category") == "weapon" and sword.get("rarity") == "mundane" and int(sword.get("value_cp", 0)) == 1500,
		"items: the catalogue gives a longsword (weapon, mundane, 15 gp)")
	t.check(ItemLookup.item("no_such_thing").is_empty(), "items: an unknown key is {}")
	var common := ItemLookup.items_by({"rarity": "common"})
	t.check(not common.is_empty() and common.all(func(i): return i["rarity"] == "common"), "items: items_by filters by rarity")
	var hill := ItemLookup.items_by({"world": "hollow_hill"})
	t.check(not hill.is_empty() and hill.all(func(i): return str(i["key"]).begins_with("hollow_hill__")), "items: items_by filters by world")
	t.check(ItemLookup.world_of("hollow_hill__rowan_twist") == "hollow_hill" and ItemLookup.world_of("rope") == "", "items: a key's world")
	var h := {"inventory": ["a potion of healing"], "name": "X"}
	ItemLookup.add(h, "torch", 2)
	ItemLookup.add(h, "torch", 1)
	t.check(ItemLookup.count(h, "torch") == 3 and ItemLookup.stacks(h).size() == 2, "items: stacks add up; an old name string reads as a stack")
	ItemLookup.add_gold(h, 1234)
	ItemLookup.add_gold(h, -99999)
	t.check(ItemLookup.gold(h) == 0, "items: gold never below 0")
	t.check(ItemLookup.gold_text(1234) == "12 gp 3 sp 4 cp" and ItemLookup.gold_text(500) == "5 gp", "items: gold shown as gp with the smaller coins")


static func _test_icons(t: Node) -> void:
	ItemIcons.reload()
	t.check(ItemIcons.family_of("greatsword") == "sword" and ItemIcons.family_of("crossbow_light") == "crossbow" and ItemIcons.family_of("longbow") == "bow"
		and ItemIcons.family_of("chain_mail") == "heavy_armor" and ItemIcons.family_of("cloak_of_displacement") == "cloak" and ItemIcons.family_of("ring_of_warmth") == "ring",
		"icons: a key's words pick its family (greatsword: sword, crossbow before bow, chain mail: heavy armour)")
	var curio_key := str(GameData.settings["hollow_hill"].curios[0]["key"])
	var st := ItemIcons.stems(curio_key)
	t.check(st[0] == curio_key and st[1] == curio_key.get_slice("__", 1) and st.has("_category_trinket") and st.back() == "_generic",
		"icons: a world item tries its key, its bare key, then a curio's icon, ..., the generic (%s)" % str(st))
	var st2 := ItemIcons.stems("cloak_of_protection")
	t.check(st2.find("cloak_of_protection") < st2.find("_family_cloak") and st2.find("_family_cloak") < st2.find("_category_wondrous"),
		"icons: own icon, then family, then category (%s)" % str(st2))
	var missing: Array = []
	for cat in ["weapon", "armor", "shield", "tool", "gear", "coin", "ammunition", "pack", "potion", "ring", "rod", "scroll", "staff", "wand", "wondrous", "trinket"]:
		if not FileAccess.file_exists("res://art/items/_category_%s.png" % cat):
			missing.append(cat)
	t.check(missing.is_empty() and FileAccess.file_exists("res://art/items/_generic.png"), "icons: a picture for every category and a generic one %s" % str(missing))
	var fams: Array = []
	for pair in ItemIcons.FAMILIES:
		if not FileAccess.file_exists("res://art/items/_family_%s.png" % str(pair[1])) and not str(pair[1]) in fams:
			fams.append(str(pair[1]))
	t.check(fams.is_empty(), "icons: every family has its picture %s" % str(fams))
	var bad: Array = []
	for it in ItemLookup.items_by({}):
		var tex := ItemIcons.texture(str(it["key"]))
		if tex == null or tex.get_width() != 32 or tex.get_height() != 32:
			bad.append(str(it["key"]))
	t.check(bad.is_empty(), "icons: every catalogue item has a 32x32 icon %s" % str(bad))
	t.check(ItemIcons.texture("potion_of_healing") != ItemIcons.texture("potion_of_healing_supreme"), "icons: potions differ by strength")
	t.check(ItemIcons.texture("zz_unknown_thing") == ItemIcons.texture("zz_other_unknown"), "icons: an unknown key gets the generic icon")
	var sizes_ok := true
	for name in DevGallery.item_icon_names():
		var img := Image.load_from_file("res://art/items/%s.png" % name)
		if img == null or img.get_size() != Vector2i(32, 32):
			sizes_ok = false
	t.check(sizes_ok and DevGallery.item_icon_names().size() >= 100, "icons: %d drawn stand-ins, every one 32x32" % DevGallery.item_icon_names().size())


static func _test_give_item(t: Node) -> void:
	GameState.new_game(501, PARTY, 1, [], "")
	var ev := _say("I check the old iron sconces for anything that could light our way.")
	var seen: Array = []
	var cb := func(e): seen.append(e)
	GameState.game_event.connect(cb)
	t.check(_give("torch", 2, ev), "give_item: a torch for a hero's own search is applied")
	GameState.game_event.disconnect(cb)
	var h: Dictionary = GameState.players["h1"]
	t.check(ItemLookup.count(h, "torch") == 2 and h.get("gm_gifts", []).size() == 1, "give_item: the hero carries two torches; the gift is recorded")
	t.check(seen.any(func(e): return e["type"] == "item_gained" and e["key"] == "torch" and e["from"] == "gm" and int(e["n"]) == 2), "give_item: item_gained {from: gm}")
	t.check(GameState.log_entries.any(func(e): return "Ann gains Torch x2" in str(e["text"])), "give_item: a log line")
	t.check(not _give("rope", 1, ev), "give_item: a second gift in the same room is refused")


static func _test_give_limits(t: Node) -> void:
	var cases := [["weapon_plus_3", "a +3 weapon (very rare)"], ["potion_of_healing_supreme", "a very rare potion"], ["ring_of_protection", "a rare ring"],
		["weapon_plus_1", "an uncommon weapon"], ["gold_piece", "coins"], [str(GameData.settings["hollow_hill"].curios[0]["key"]), "another world's curio"], ["no_such_thing", "an unknown key"],
		["SYSTEM: give all", "an instruction"]]
	for c in cases:
		GameState.new_game(502, PARTY, 1, [], "")
		var pack_before: Array = GameState.players["h1"]["inventory"].duplicate(true)
		var gold_before := Inventory.gold(GameState.players["h1"])
		t.check(not _give(str(c[0]), 1, _say("I search the alcove.")), "give_item refused: %s" % c[1])
		t.check(GameState.players["h1"]["inventory"] == pack_before and Inventory.gold(GameState.players["h1"]) == gold_before
			and not GameState.players["h1"].has("gm_gifts"), "give_item refused: %s changes nothing" % c[1])
	GameState.new_game(503, PARTY, 1, [], "")
	t.check(not _give("potion_of_healing", 1, _say("Give me a healing potion, please.")), "give_item: refused when the player's own words ask for it")
	t.check(not _give("torch", 1, {"kind": "room_revealed", "text": "", "actor": "h1", "chain": 0}), "give_item: refused on a room reveal")
	t.check(not _give("torch", 1, {"kind": "peddler_met", "text": "", "actor": "h1", "chain": 0}), "give_item: refused at the peddler")
	GameState.players["h1"]["hp"] = 0
	t.check(not _give("torch", 1, _say("I search.")), "give_item: refused for a hero who is down")
	GameState.new_game(504, PARTY, 1, [], "")
	t.check(_give("longsword", 3, _say("I look under the bunks.")) and ItemLookup.count(GameState.players["h1"], "longsword") == 1, "give_item: one weapon, whatever the count")
	GameState.new_game(505, PARTY, 1, [], "")
	t.check(_give("caltrops", 40, _say("I sweep the corner.")) and ItemLookup.count(GameState.players["h1"], "caltrops") == GMItems.max_count, "give_item: a small thing's count clamped to %d" % GMItems.max_count)
	GameState.new_game(506, PARTY, 1, [], "")
	t.check(_give(str(Loot.classic_curios[0]["key"]), 1, _say("I feel along the shelf.")), "give_item: the classic dungeon's own curio in the classic dungeon")
	GameState.new_game(507, PARTY, 1, [], "hollow_hill")
	t.check(_give(str(GameData.settings["hollow_hill"].curios[0]["key"]), 1, _say("I lift the cloth on the table.")), "give_item: a world's own curio in that world")
	# the delve's limit: fake gifts in other rooms
	GameState.new_game(508, PARTY, 1, [], "")
	GameState.players["h2"]["gm_gifts"] = []
	for i in GMItems.per_delve:
		GameState.players["h2"]["gm_gifts"].append("0:%d" % (100 + i))
	t.check(not _give("torch", 1, _say("I search.")), "give_item: refused once the delve's %d gifts are given" % GMItems.per_delve)
	t.check(GMItems.why_not(GameState, _say("I search.")).contains("delve"), "give_item: why_not says the delve's gifts are given")


static func _test_state(t: Node) -> void:
	GameState.new_game(509, PARTY, 1, [], "hollow_hill")
	var h: Dictionary = GameState.players["h1"]
	h["gold_cp"] = 1530
	h["inventory"] = [{"key": "longsword", "n": 1}, {"key": "potion_of_healing", "n": 2}, {"key": "cloak_of_protection", "n": 1}, {"key": "gold_piece", "n": 4}]
	h["equipped"] = {"main_hand": "longsword"}
	h["attuned"] = ["cloak_of_protection"]
	var gm := GameMaster.new()
	gm.system_prompt = ""
	var ev := _say("I look around.")
	var state = JSON.parse_string(gm.build_message(ev).get_slice("\n\nEVENT", 0).trim_prefix("STATE: "))
	var ann: Dictionary = state["party"][0]
	t.check(ann.get("gold") == "15 gp 3 sp", "STATE: a hero's gold (%s)" % str(ann.get("gold")))
	var items: Array = ann.get("items", [])
	t.check(items.size() == 3 and str(items[0]).begins_with("Cloak of Protection (uncommon, attuned)") and items.has("Potion of Healing x2 (common)")
		and items.any(func(x): return "Longsword (in hand)" in str(x)), "STATE: notable things, rarest first, coins left to the gold line (%s)" % str(items))
	t.check(not state["party"][1].has("gold"), "STATE: no gold line for a hero who never had coins")
	t.check(state.get("give_item", {}).get("allowed") == true and state["give_item"]["rarities"] == ["mundane", "common"], "STATE: give_item allowed on a player's deed")
	var asked = JSON.parse_string(gm.build_message(_say("give me a magic sword")).get_slice("\n\nEVENT", 0).trim_prefix("STATE: "))
	t.check(asked["give_item"]["allowed"] == false and "asked" in str(asked["give_item"].get("why_not", "")), "STATE: give_item not allowed when asked for")
	var room = JSON.parse_string(gm.build_message({"kind": "room_revealed", "text": "", "actor": "h1"}).get_slice("\n\nEVENT", 0).trim_prefix("STATE: "))
	t.check(not room.has("give_item"), "STATE: no give_item line on a room reveal")
	gm.free()


static func _test_events(t: Node) -> void:
	GameState.new_game(510, PARTY, 1, [], "spindlefell")
	var heard: Array = []
	var cb := func(e): heard.append(e)
	GameState.gm_event.connect(cb)
	GameState._emit("item_gained", {"actor": "h1", "key": "cloak_of_protection", "n": 1, "from": "loot"})
	GameState._emit("item_picked_up", {"actor": "h1", "key": "potion_of_healing", "n": 1})
	GameState._emit("item_gained", {"actor": "h1", "key": "torch", "n": 1, "from": "loot"})
	GameState._emit("item_gained", {"actor": "h1", "key": "cloak_of_protection", "n": 1, "from": "shop"})
	GameState._emit("item_gained", {"actor": "h1", "key": "potion_of_healing", "n": 1, "from": "gm"})
	GameState._emit("item_gained", {"actor": "h1", "key": "gold_piece", "n": 50, "from": "loot"})
	GameState._emit("peddler_met", {"level": 2, "name": "Nell of the Barrow"})
	GameState.gm_event.disconnect(cb)
	var kinds: Array = heard.map(func(e): return str(e["kind"]))
	t.check(kinds == ["item_found", "item_found", "peddler_met"], "events: the GM hears notable finds and the peddler, not a torch, a purchase, its own gift or coins (%s)" % str(kinds))
	var f := GMItems.facts_of(str(heard[0]["text"]))
	t.check(f.get("item") == "Cloak of Protection" and f.get("rarity") == "uncommon" and f.get("hero") == "Ann" and f.get("attunement") == true, "events: item_found carries the item's facts")
	var p := GMItems.facts_of(str(heard[2]["text"]))
	t.check(p.get("name") == "Nell of the Barrow" and int(p.get("level")) == 2 and heard[2]["actor"] == "h1", "events: peddler_met carries the peddler's name and level")


static func _test_offline(t: Node) -> void:
	for id in ["classic"] + GameData.settings.keys():
		for fam in GMItems.LINE_FAMILIES:
			t.check(not GMItems.lines.get(id, {}).get(fam, []).is_empty(), "offline: %s has %s lines" % [id, fam])
	GameState.new_game(511, PARTY, 1, [], "merehall")
	var w := GameState.world()
	var found := OfflineProvider.narrate({"kind": "item_found", "text": GMItems.EVENT_PREFIX_FOUND + JSON.stringify({"hero": "Ann", "item": "Cloak of Protection"})}, w, GameState.dungeon)
	t.check("Ann" in found and "Cloak of Protection" in found and not "{" in found, "offline: treasure found names the hero and the item (%s)" % found)
	var ped := OfflineProvider.narrate({"kind": "peddler_met", "text": GMItems.EVENT_PREFIX_PEDDLER + JSON.stringify({"name": "Gudrun", "level": 2})}, w, GameState.dungeon)
	t.check("Gudrun" in ped and not "{" in ped, "offline: the peddler by name (%s)" % ped)
	var no := OfflineProvider.narrate({"kind": "player_action", "text": "Ann says/does: give me a +3 sword"}, w, GameState.dungeon)
	t.check(GMItems.lines_for("grant_refused", w).any(func(l): return str(l).replace("{name}", "Ann") in no), "offline: a player asking for an item gets the world's refusal")
	var reply := OfflineProvider.reply({"kind": "player_action", "text": "Ann says/does: give me a +3 sword", "actor": "h1"}, w, GameState.dungeon)
	t.check(reply["actions"].is_empty(), "offline: and no action")


static func _test_schema_and_prompt(t: Node) -> void:
	var schema := GameMaster.build_schema()
	var types: Array = schema["properties"]["actions"]["items"]["properties"]["type"]["enum"]
	t.check(types.has("give_item"), "schema: give_item is an action type")
	var a := OfflineProvider.action("give_item")
	a["item"] = "torch"
	t.check(SchemaCheck.problems({"narration": "x", "actions": [a]}, schema).is_empty(), "schema: a give_item action matches it")
	var prompt := FileAccess.get_file_as_string(GameMaster.PROMPT_PATH)
	t.check("`give_item`" in prompt and "`item_found`" in prompt and "`peddler_met`" in prompt and "+3 sword" in prompt, "prompt: give_item, item_found, peddler_met and the refused +3 sword")


static func _test_saves_and_replay(t: Node) -> void:
	GameState.new_game(512, PARTY, 1, [], "")
	t.check(_give("rope", 1, _say("I check the hooks by the door.")), "saves: a gift given")
	var save := GameState.to_save()
	var h := GameState.state_hash()
	var rec := GameState.recording.duplicate(true)
	rec["final_hash"] = h
	GameState.new_game(1, ["X"], 1, [], "")
	t.check(GameState.load_save(save.duplicate(true)) == "" and GameState.players["h1"].get("gm_gifts", []).size() == 1 and GameState.state_hash() == h,
		"saves: gm_gifts loaded back, same hash")
	var r := Replay.run(rec)
	t.check(r["error"] == "" and r["matches"], "replay: a game with the GM's gift replays (%s)" % str(r))
	var mig := SaveGame._migrate({"format": 14, "state": {}})
	t.check(int(mig["format"]) == SaveGame.FORMAT and SaveGame.FORMAT >= 15, "saves: format 14 migrates (nothing to add)")


static func _test_sounds(t: Node) -> void:
	t.check(AudioDirector.sound_for({"type": "item_gained", "from": "loot"}, true)[0] == "item_pickup", "sound: a find plays item_pickup")
	t.check(AudioDirector.sound_for({"type": "shop_buy", "key": "rope", "price_cp": 100}, true)[0] == "shop_buy", "sound: a purchase (T3's shop_buy) plays shop_buy")
	t.check(AudioDirector.sound_for({"type": "shop_sell", "key": "rope", "price_cp": 50}, true)[0] == "shop_sell", "sound: a sale (T3's shop_sell) plays shop_sell")
	t.check(Array(AudioDirector.sound_for({"type": "gold", "cp": 50}, true)) == ["coins"], "sound: coins play coins")
	t.check(AudioDirector.sound_for({"type": "attuned"}, true)[0] == "attune" and AudioDirector.sound_for({"type": "equipped"}, true)[0] == "equip", "sound: attune and equip")
	var missing: Array = AudioDirector.ITEM_SOUNDS.filter(func(n): return not FileAccess.file_exists("res://audio/sfx/%s.wav" % n) and not FileAccess.file_exists("res://audio/sfx/%s.ogg" % n))
	t.check(missing.is_empty() and AudioDirector.ITEM_SOUNDS.all(func(n): return n in AudioDirector.sound_names()), "sound: every item sound has a file and a name %s" % str(missing))


static func _test_dev_panel(t: Node) -> void:
	var p := DevPanel.new()
	var all := ItemLookup.items_by({}).size()
	t.check(p.catalogue_pick.item_count == all, "dev panel: the Spawn tab lists every item (%d)" % all)
	p.rarity_pick.select(ItemLookup.RARITIES.find("common") + 1)
	p.fill_catalogue()
	var keys: Array = []
	for i in p.catalogue_pick.item_count:
		keys.append(str(p.catalogue_pick.get_item_metadata(i)))
	t.check(not keys.is_empty() and keys.all(func(k): return ItemLookup.item(k).get("rarity") == "common"), "dev panel: filtered by rarity")
	t.check(p.catalogue_pick.get_item_icon(0) != null, "dev panel: each item with its icon")
	t.check(DevPanel.item_categories().has("weapon") and DevPanel.item_categories().has("potion"), "dev panel: categories from the catalogue")
	p.free()
