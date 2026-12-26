class_name LootShots
extends RefCounted
## Loot and starting items in pictures (0.11.0 T4; part of `--ui-shots`, or alone with
## `--ui-shots-only=loot`):
##   starting-items   the hero creator's Done step in Spindlefell after a Reroll: the hero card's
##                    "Rolled for you" line and the step's own section with its Reroll button
##   starting-log     a new delve in Spindlefell: the log says what was rolled for each hero
##   loot-new         a room's loot on the floor (coins, a curio, a world's magic item, a potion),
##                    the hover tooltip naming one, the log after a hero picks up the coins
## Without T3's inventory panel and T5's icons the items show as the map's plain gold marks; the
## integrator's shots add the icons and the "new!" mark.

static func run(main: Node, shot: Callable) -> void:
	var tree: SceneTree = main.get_tree()
	# starting-items: the creator, Done step, a fixed roll so the picture is the same each time
	main.title.show_sub("play")
	main.title.select_world("spindlefell")
	main.title.select_choice({"class": "rogue", "species": "halfling", "background": "criminal", "kit_roll": 4242})
	main.title.open_creator("done")
	var c: HeroCreator = main.title.creator
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	c.current = Character.choice(Loot.reroll(c.current, rng))   # what the Reroll button does, on a fixed roll
	c._sync()
	await shot.call("starting-items")
	c._done()
	main.title.show_main()
	# starting-log and loot-new: a delve in Spindlefell
	main.seed_edit.text = "4242"
	main.heroes_spin.value = 3
	main.provider_option.select(0)
	main._select_world("spindlefell")
	main._start_local()
	await tree.create_timer(0.5).timeout
	await shot.call("starting-log")
	var id: String = main._acting_id()
	var hero: Dictionary = GameState.players[id]
	var room: Dictionary = GameState.dungeon.rooms[GameState.dungeon.room_at(hero["pos"])]
	var finds := [{"gold_cp": 1450}, {"key": "spindlefell__oilless_lamp", "n": 1}, {"key": "spindlefell__sugar_mouse", "n": 1},
		{"key": "potion_of_healing", "n": 1}, {"key": "caltrops", "n": 1}]
	var ids := Loot.place(GameState, room, finds, GameState.dungeon.rng_for("shots-loot"))
	GameState.changed.emit()
	await tree.create_timer(0.3).timeout
	var coin: Dictionary = {}
	var lamp: Dictionary = {}
	for it in GameState.items:
		if it["id"] == ids[0]:
			coin = it
		elif it["id"] == ids[1]:
			lamp = it
	if not coin.is_empty():   # a hero walks onto the coins (as a pickup does), so the log shows it
		hero["pos"] = coin["pos"]
		GameState._pick_up_items(hero)
		GameState.changed.emit()
	await tree.create_timer(0.3).timeout
	if not lamp.is_empty():
		UiShots.hover(main, lamp["pos"])
	await shot.call("loot-new")
