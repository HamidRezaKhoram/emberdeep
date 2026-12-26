class_name ShopShots
extends RefCounted
## Gold and the peddler in pictures (0.11.0 T3; part of `--ui-shots`, or alone with
## `--ui-shots-only=shop`): `peddler` (level 3's landing with the peddler's figure, the party
## frames with their purses, the bar's Trade button), `shop` (Pip Lanternbag's wares and what
## Ann can sell, a ware's card), `inventory` (Ann's pack after shopping, a weapon's card with
## Equip, Give to Bob, Drop) and `item-card` (a potion's card: its dimmed Use with the
## reason under the buttons, as the pad reads it). Everything through the dev ops and the buy intents, as a
## player would.

static func run(main: Node, shot: Callable) -> void:
	var tree: SceneTree = main.get_tree()
	main.seed_edit.text = "4242"
	main.heroes_spin.value = 3
	main.provider_option.select(0)
	main._select_world("spindlefell")
	main._start_local()
	await tree.create_timer(0.4).timeout
	var was := GameState.debug_enabled
	GameState.debug_enabled = true
	var a: String = GameState.player_order[0]
	var b: String = GameState.player_order[1]
	GameState.handle_intent(1, {"type": "debug", "op": "goto_level", "actor": a, "level": 3})
	GameState.handle_intent(1, {"type": "debug", "op": "clear", "actor": a})
	for id in GameState.player_order:
		GameState.handle_intent(1, {"type": "debug", "op": "gold", "actor": a, "target": id, "cp": 2500 + 1235 * GameState.player_order.find(id)})
	GameState.handle_intent(1, {"type": "debug", "op": "gold", "actor": a, "target": a, "cp": 200000})
	for o in Shop.offer(GameState, GameState.dungeon_level):
		if o["category"] in ["weapon", "armor"] or o["rarity"] == "uncommon":
			GameState.handle_intent(1, {"type": "buy", "actor": a, "key": o["key"]})
	GameState.handle_intent(1, {"type": "buy", "actor": a, "key": "potion_of_healing"})
	var ha: Dictionary = GameState.players[a]
	var next: Vector2i = ha["pos"] + Vector2i(1, 0)
	if GameState.dungeon.is_walkable(next):
		GameState.players[b]["pos"] = next
	GameState.debug_enabled = was
	GameState.changed.emit()
	await shot.call("peddler")
	main._open_shop(a)
	await tree.process_frame
	var shop: ShopScreen = main.shop_screen
	if shop.buy_buttons.size() > 2:
		shop.buy_buttons[2].grab_focus()
		shop._show(str(shop._model["wares"][2]["key"]), "Buy %s for %s." % [shop._model["wares"][2]["name"], shop._model["wares"][2]["price"]])
	await shot.call("shop")
	shop.close()
	main._open_inventory(a)
	await tree.process_frame
	var panel: InventoryPanel = main.inventory_panel
	var stacks: Array = panel._model["stacks"]
	var worn: Array = GameState.players[a].get("equipped", {}).values()
	for i in stacks.size():
		if stacks[i]["category"] == "weapon" and stacks[i]["rarity"] == "mundane" and not stacks[i]["key"] in worn:   # a spare weapon: Equip, Give, Drop
			panel.select(i)
			break
	await tree.process_frame
	if not panel.action_buttons.is_empty():
		panel.action_buttons[0].grab_focus()
	await shot.call("inventory")
	for i in stacks.size():
		if stacks[i]["key"] == "potion_of_healing":
			panel.select(i)
			break
	await tree.process_frame
	for btn in panel.action_buttons:
		if btn.get_meta("action") == "use_item":
			btn.grab_focus()   # dimmed (not hurt): its reason under the buttons
	await tree.process_frame
	await shot.call("item-card")
	panel.close()
	main._open_sheet(a)
	await tree.process_frame
	await shot.call("sheet-purse")
	main.sheet.close()
