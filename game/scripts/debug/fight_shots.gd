class_name FightShots
extends RefCounted
## The readable fight's pictures for `--ui-shots` (debug builds; docs/DEBUG.md): a set-piece
## fight of 12 (four heroes, eight foes, some Bloodied, a friend dying) on an open floor,
## built the way the tests build their arenas, then:
##   turnbar (the turn order of 12), odds-melee (a foe next to the Fighter hovered: hit
##   chance, damage, its chance to hit back), odds-ranged (the Rogue aiming: the same
##   numbers in the banner and the tooltip, Disadvantage named), dice-sum (a real blow: the
##   dice roller's sum against AC and the "why" lines), bloodied (a Bloodied foe hovered),
##   damage-numbers (0.9.0 T1: a hit, a critical hit, a heal and a miss in the damage style),
##   confirm (a step that gives a free swing asks first).
## A picture tool only: the arena is set up directly, as tests do, and thrown away after.

const AT := Vector2i(2000, 2000)


## Sets up the arena and takes the pictures with `shot` ((name) -> awaitable).
static func run(main: Node, shot: Callable) -> void:
	var tree: SceneTree = main.get_tree()
	var fighter := stage(main)
	var foes := foes_by_place()
	var next_to: String = foes[Vector2i(6, 7)]
	await shot.call("turnbar")
	UiShots.hover(main, GameState.monsters[next_to]["pos"])
	await shot.call("odds-melee")
	# the Rogue's turn: aim the shortbow at a foe across the floor (a foe within 5 ft: Disadvantage)
	var rogue := str(GameState.player_order[1])
	GameState.turn_index = GameState.initiative.find(rogue)
	GameState.players[rogue]["moves_left"] = 6
	GameState.players[rogue]["has_action"] = true
	main._on_state_changed()
	main._start_aim_at(str(foes[Vector2i(4, 10)]))
	if main.aim_target() != "":
		UiShots.hover(main, GameState.monsters[main.aim_target()]["pos"])
	await shot.call("odds-ranged")
	main._end_aim()
	# back to the Fighter: a real blow through the intent, so the dice roller shows the sum
	GameState.turn_index = GameState.initiative.find(fighter)
	main._on_state_changed()
	var ev := InputEventMouseMotion.new()
	ev.position = Vector2(4, 4)
	main.get_viewport().push_input(ev, true)
	Net.send_intent({"type": "move", "dir": GameState.monsters[next_to]["pos"] - GameState.players[fighter]["pos"], "actor": fighter})
	var until := Time.get_ticks_msec() + 2500
	while not main.dice_roller.showing() and Time.get_ticks_msec() < until:
		await tree.process_frame
	await tree.create_timer(0.8).timeout   # landed
	await shot.call("dice-sum")
	var bloodied := ""
	for mid in GameState.monsters:
		var m: Dictionary = GameState.monsters[mid]
		if Rules.is_bloodied(int(m["hp"]), int(m["max_hp"])):
			bloodied = mid
	if bloodied != "":
		UiShots.hover(main, GameState.monsters[bloodied]["pos"])
		await shot.call("bloodied")
	# damage numbers (0.9.0 T1): a hit, a critical hit, a heal and a miss over the party, held still
	var pr: Presenter = main.map_view.presenter
	var hero_at := Vector2(GameState.players[fighter]["pos"])
	var away := InputEventMouseMotion.new()   # no tooltip over the numbers
	away.position = Vector2(4, 4)
	main.get_viewport().push_input(away, true)
	for f in [{"text": "7", "color": Presenter.damage_color({}), "size": Presenter.DAMAGE_PX, "at": Vector2(2, -1)},
			{"text": "CRIT 14", "color": Presenter.HIT_COLOR, "size": Presenter.CRIT_PX, "at": Vector2(3, -3)},
			{"text": "+5", "color": Presenter.HEAL_COLOR, "size": Presenter.DAMAGE_PX, "at": Vector2(-1, -2)},
			{"text": "miss", "color": Presenter.MISS_COLOR, "size": 15, "at": Vector2(-3, -1)}]:
		pr._float({"pos": hero_at + f["at"], "text": f["text"], "color": f["color"], "t": 3.0, "size": f["size"]})
	await shot.call("damage-numbers")
	pr.floaters.clear()
	# a step away from the goblin beside the Fighter: the question first
	fighter = stage(main)
	await tree.create_timer(0.3).timeout
	main.fight.guard.enabled = true
	main._send_move(Vector2i(-1, 0))
	await shot.call("confirm")
	main.fight.cancel()


## The arena: heroes Mara (Fighter), Tobin (Rogue), Wren (Cleric), Iso (Wizard) and eight
## foes, in initiative order (a mix of heroes and foes); Wren is down and dying. Returns
## the Fighter's id, whose turn it is.
static func stage(main: Node) -> String:
	GameState.new_game(7070, ["Mara", "Tobin", "Wren", "Iso"], 1,
		[{"class": "fighter"}, {"class": "rogue", "species": "halfling"}, {"class": "cleric"}, {"class": "wizard"}], "")
	var g := DungeonGenerator.new(7070)
	for x in range(-1, 21):
		for y in range(-1, 13):
			g.tiles[AT + Vector2i(x, y)] = DungeonGenerator.Tile.WALL if x < 0 or x > 19 or y < 0 or y > 11 else DungeonGenerator.Tile.FLOOR
			g.revealed[AT + Vector2i(x, y)] = true
	GameState.dungeon = g
	GameState.monsters.clear()   # the delve's own creatures sleep far away: not in this picture
	GameState.items.clear()
	var spots := [Vector2i(5, 7), Vector2i(3, 9), Vector2i(4, 5), Vector2i(2, 7)]
	for i in GameState.player_order.size():
		GameState.players[GameState.player_order[i]]["pos"] = AT + spots[i]
	var wren: Dictionary = GameState.players[GameState.player_order[2]]
	wren["hp"] = 0
	wren["death_successes"] = 1
	wren["death_failures"] = 1
	wren["stable"] = false
	var mara: Dictionary = GameState.players[GameState.player_order[0]]
	mara["hp"] = 3   # below a third: the row pulses
	for spec in [["goblin", Vector2i(6, 7), 7, 3], ["goblin", Vector2i(8, 5), 7, 7], ["bandit", Vector2i(10, 4), 11, 5],
			["skeleton", Vector2i(10, 8), 13, 13], ["kobold_warrior", Vector2i(4, 10), 7, 2], ["wolf", Vector2i(11, 6), 11, 11],
			["giant_rat", Vector2i(7, 3), 7, 7], ["cultist", Vector2i(11, 9), 9, 4]]:
		_creature(spec[0], spec[1], spec[2], spec[3])
	GameState.mode = "combat"
	GameState.round_num = 2
	var order: Array = []
	var foes: Array = GameState.monsters.keys()
	# interleave: hero, foe, foe, hero, ...
	var heroes: Array = GameState.player_order.duplicate()
	while not heroes.is_empty() or not foes.is_empty():
		if not heroes.is_empty():
			order.append(heroes.pop_front())
		for k in 2:
			if not foes.is_empty():
				order.append(foes.pop_front())
	GameState.initiative = order
	GameState._init_order.clear()
	for i in order.size():
		GameState._init_order[order[i]] = [30 - i, 10]
	GameState.turn_index = 0
	mara["moves_left"] = int(mara["speed"])
	mara["has_action"] = true
	mara["has_bonus_action"] = true
	mara["has_reaction"] = true
	mara["disengaged"] = false
	GameState._rebuild_indexes()
	main.map_view.presenter.clear()
	main.dice_roller.clear()
	main.controlled_id = ""
	main.map_view.refresh()
	main._on_state_changed()
	return str(GameState.player_order[0])


## {place (arena-relative): creature id}.
static func foes_by_place() -> Dictionary:
	var out := {}
	for mid in GameState.monsters:
		out[Vector2i(GameState.monsters[mid]["pos"]) - AT] = mid
	return out


static func _creature(key: String, p: Vector2i, max_hp: int, hp: int) -> String:
	var spec := GameData.monster(key)
	var id := "m%d" % GameState._next_id
	GameState._next_id += 1
	GameState.monsters[id] = {"id": id, "key": key, "name": GameState.monster_display_name(key), "pos": AT + p, "hp": hp, "max_hp": max_hp,
		"ac": spec.ac, "attack_bonus": spec.attack_bonus, "damage": spec.damage, "speed": spec.speed, "dex": spec.dex, "awake": true,
		"room": -1, "lost_turns": 0, "has_reaction": true}
	if spec.ranged != null:
		GameState.monsters[id]["ranged"] = spec.ranged.duplicate()
	return id
