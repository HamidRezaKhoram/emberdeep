class_name ChatShots
extends RefCounted
## 0.10.0 T3's pictures for `--ui-shots` (debug builds; docs/DEBUG.md), talking and watching:
##   chat      the story page's Chat tab: four players' lines in their heroes' colours, a
##             refusal (too fast), the box switched to the table (the GM / Table chip)
##   pings     the fight of twelve with a ping of each kind from different players (this foe,
##             open here, go here, help me, careful; one off the screen as an edge arrow) and the
##             ping mode open on a square, its banner naming the kinds and keys
##   spectate  the same fight with this player's hero dead: the banner says whom they watch and
##             how to watch another, the turn bar and the story page stay
## `--ui-shots-only=chat` takes only these. A picture tool only: the scene is set up directly.


static func run(main: Node, shot: Callable) -> void:
	var tree: SceneTree = main.get_tree()
	main.hints.reset()
	for id in Hints.ORDER:
		main.hints.mark_done(id)
	main.seed_edit.text = "4242"
	main.heroes_spin.value = 3
	main.provider_option.select(0)
	main._start_local()
	await tree.create_timer(0.5).timeout
	FightShots.stage(main)
	Chatter.reset()
	var order: Array = GameState.player_order
	var said := [
		[0, "Rats on the left. I'll hold the door."],
		[1, "I can sneak round the back, wait for my turn"],
		[3, "Fireball in two turns, stay out of the middle!"],
		[2, "I'm down... someone, a potion please"],
		[0, "On my way, Wren."],
		[3, "Pinging the cultist: it's the one healing them"],
	]
	for s in said:
		var h: Dictionary = GameState.players[order[s[0]]]
		Chatter._show({"peer": 2 + int(s[0]), "name": h["name"], "color": int(h.get("color", 0)), "text": s[1], "kind": "chat"})
	Chatter._show({"peer": 0, "name": "", "color": -1, "text": "Slow down: at most 5 lines in 10 seconds.", "kind": "system"})
	var page: StoryPage = main.hud.story_page
	page.set_folded(false)
	page.set_channel("table")
	main.input_line.text = "Tobin, the door on the right?"
	main._on_state_changed()
	await _take(main, shot, "chat")
	main.input_line.text = ""
	page.set_channel("gm")
	# pings of every kind, from four players
	var foes := FightShots.foes_by_place()
	var t: TableView = main.table
	t.pings.clear_markers()
	var cultist: Vector2i = GameState.monsters[foes[Vector2i(11, 9)]]["pos"]
	var wolf: Vector2i = GameState.monsters[foes[Vector2i(11, 6)]]["pos"]
	var wren: Dictionary = GameState.players[order[2]]
	var pings := [
		["foe", cultist, 3], ["careful", wolf + Vector2i(1, 0), 1], ["help", Vector2i(wren["pos"]), 2],
		["go", FightShots.AT + Vector2i(8, 9), 0], ["open", FightShots.AT + Vector2i(30, 9), 1],
	]
	for p in pings:
		var h: Dictionary = GameState.players[order[p[2]]]
		t.pings.add({"kind": p[0], "pos": p[1], "name": h["name"], "color": int(h.get("color", 0)), "level": GameState.dungeon_level})
	for m in t.pings.markers:
		m["age"] = 0.9   # past the opening wave: the steady marker
	HudShots._away(main)   # first: the pointer would move the ping cursor
	await tree.process_frame
	var door := FightShots.AT + Vector2i(-1, 4)
	GameState.dungeon.tiles[door] = DungeonGenerator.Tile.DOOR_UNEXPLORED
	GameState.dungeon._changed[door] = true
	main.map_view.refresh()
	t.pings.open(door, t.context_kind(door))
	main.table.refresh(main._acting_id())
	main.hud.log_label.finish()
	await tree.process_frame
	await shot.call("pings")
	GameState.dungeon.tiles[door] = DungeonGenerator.Tile.WALL
	GameState.dungeon._changed[door] = true
	t.pings.close()
	t.pings.clear_markers()
	# spectate: Mara (this player's) is dead; the others are friends'
	var mara: Dictionary = GameState.players[order[0]]
	mara["hp"] = 0
	mara["dead"] = true
	for i in range(1, order.size()):
		GameState.players[order[i]]["owner"] = 2 + i
	GameState.turn_index = 3   # Tobin's turn
	main._on_state_changed()
	await tree.create_timer(0.6).timeout
	await _take(main, shot, "spectate")
	for i in range(1, order.size()):
		GameState.players[order[i]]["owner"] = 1
	mara["dead"] = false
	mara["hp"] = int(mara["max_hp"])
	main._on_state_changed()


static func _take(main: Node, shot: Callable, name: String) -> void:
	HudShots._away(main)
	main.hud.log_label.finish()
	await main.get_tree().process_frame
	await shot.call(name)
