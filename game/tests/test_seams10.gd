class_name Seams10Tests
extends RefCounted
## 0.10.0 integration: where the four tracks meet. The run's delve_over (T1) is the GM's one
## delve_over turn (T4) and its answer the end screen's closing paragraph, offline too; the GM's
## STATE goal from T1's run state; the lobby's (T2) run length and difficulty start the delve
## with T1's and T4's APIs; the chat (T3) at the lobby's table; spectating (T3) beside away
## seats (T2); the difficulty's rest chance beside the havens; the Talk and ping keys.
## Run from test_main.gd: Seams10Tests.run(self).


static func run(t: Node) -> void:
	_test_delve_over_reaches_the_gm(t)
	_test_offline_closing(t)
	_test_goal_for_gm(t)
	_test_lobby_starts_the_delve(t)
	_test_lobby_chat(t)
	_test_spectate_and_away(t)
	_test_haven_rest_and_difficulty(t)
	_test_lair_escort_and_difficulty(t)
	_test_keys(t)
	GameState.run_options = {}
	GameState.difficulty_choice = "standard"


static func _short_run(seed_value: int, setting: String = "hollow_hill") -> void:
	GameState.run_options = {"run_length": "short"}
	GameState.new_game(seed_value, ["Ann", "Bob", "Cy"], 1, [], setting)


## The lair on the last level, its creature felled: the delve is won (as test_run.gd does it).
static func _win(t: Node) -> void:
	GameState.debug_enabled = true
	RunTests._grow_until(func(): return GameState.dungeon.stairs != DungeonGenerator.NO_STAIRS)
	GameState._descend(GameState.players[GameState.player_order[0]])
	RunTests._grow_until(func(): return GameState.dungeon.lair_room >= 0)
	var boss := str(GameState.run_state.get("boss", ""))
	if boss == "":
		t.check(false, "seams: no lair was built")
		return
	GameState._wake(boss, "notices Ann")
	GameState._start_combat()
	GameState.monsters[boss]["hp"] = 0
	GameState._monster_fell_check(GameState.monsters[boss])
	GameState.debug_enabled = false


static func _test_delve_over_reaches_the_gm(t: Node) -> void:
	var gm: Array = []
	var grab := func(ev): gm.append(ev.duplicate(true))
	GameState.gm_event.connect(grab)
	_short_run(11)
	var before := gm.size()
	_win(t)
	GameState.gm_event.disconnect(grab)
	var overs: Array = gm.slice(before).filter(func(e): return str(e.get("kind", "")) == "delve_over")
	t.check(GameState.game_over and overs.size() == 1, "seams: a won run asks the GM for one closing paragraph (%d delve_over turns)" % overs.size())
	if overs.is_empty():
		return
	var facts = JSON.parse_string(str(overs[0]["text"]).trim_prefix(GameMaster.DELVE_OVER_PREFIX))
	t.check(typeof(facts) == TYPE_DICTIONARY and facts.get("result") == "won" and str(facts.get("world", "")) == GameData.setting("hollow_hill").name
		and int(facts.get("levels", 0)) == 2 and int(facts.get("rooms", 0)) > 0 and str(facts.get("lair", "")) != "" and overs[0].get("won", false),
		"seams: the GM's facts come from the run's delve_over (T1's shape read as T4's: %s)" % str(facts))
	# T1's event shape, by hand: the fallen are the heroes who died; felled by name
	var f := GameMaster.gm_facts_of_delve({"won": false, "world_name": "Saltmill", "level": 2, "lair": "the Sump",
		"stats": {"rooms": 9, "felled": {"goblin": 3}, "felled_names": {"goblin": "Goblin Warrior"}},
		"heroes": [{"name": "Ann", "alive": false}, {"name": "Bob", "alive": true}]})
	t.check(f["result"] == "wiped" and f["rooms"] == 9 and f["felled"] == {"Goblin Warrior": 3} and f["fallen"] == ["Ann"] and f["levels"] == 2,
		"seams: gm_facts_of_delve reads T1's delve_over (%s)" % str(f))
	# T1's room facts carry the lair as {dread_creature, wants}: the offline storyteller opens it with the world's lair line
	var w: WorldSetting = GameData.setting("hollow_hill")
	var facts_text := "A new area is revealed: " + JSON.stringify({"room_id": 9, "kind": "hall", "lair": {"dread_creature": "the Hollow Queen", "wants": "x"}, "creatures": [], "items": []})
	var told := OfflineProvider._narrate({"kind": "room_revealed", "text": facts_text}, w, GameState.dungeon)
	t.check(w.offline.get("lair", []).any(func(l): return told.begins_with(str(l))), "seams: the lair's room facts (T1's shape) open with the world's lair line (%s)" % told.left(80))
	var same := {"result": "won", "rooms": 3}
	t.check(GameMaster.gm_facts_of_delve(same) == same, "seams: facts already in T4's shape pass through")


static func _test_offline_closing(t: Node) -> void:
	for won in [true, false]:
		var gm: Array = []
		var events: Array = []
		var grab_gm := func(ev): gm.append(ev.duplicate(true))
		var grab := func(ev): events.append(ev.duplicate(true))
		_short_run(11)
		GameState.gm_event.connect(grab_gm)
		GameState.game_event.connect(grab)
		if won:
			_win(t)
		else:
			for id in GameState.player_order:
				GameState.players[id]["hp"] = 0
				GameState.players[id]["dead"] = id == GameState.player_order[0]
			GameState._check_party_fallen()
		var over: Array = gm.filter(func(e): return str(e.get("kind", "")) == "delve_over")
		if over.is_empty():
			t.check(false, "seams: no delve_over GM turn (won %s)" % won)
			GameState.gm_event.disconnect(grab_gm)
			GameState.game_event.disconnect(grab)
			continue
		var reply := OfflineProvider.reply(over[0], GameState.world(), GameState.dungeon, GameState.log_entries.size())
		GameState.apply_gm_response(reply, over[0])
		GameState.gm_event.disconnect(grab_gm)
		GameState.game_event.disconnect(grab)
		var closing: Array = events.filter(func(e): return e["type"] == "delve_closing")
		var text := str(closing[0].get("text", "")) if not closing.is_empty() else ""
		var lines: Array = GameData.setting("hollow_hill").offline.get("delve_won" if won else "delve_wiped", [])
		t.check(closing.size() == 1 and bool(closing[0].get("won", not won)) == won and lines.any(func(l): return text.begins_with(str(l))) and not text.ends_with(OfflineProvider.HINT),
			"seams: offline, the closing paragraph is the world's %s line (%s)" % ["delve_won" if won else "delve_wiped", text.left(80)])
		if not won:
			t.check("Ann" in text, "seams: offline, a wipe's closing names the fallen (%s)" % text.left(120))
		var es := EndScreen.new()
		var ev: Array = events.filter(func(e): return e["type"] == "delve_over")
		es.show_delve(ev[0] if not ev.is_empty() else {}, true)
		es.set_closing(text)
		t.check(es.gm_closing and es.closing == text, "seams: the end screen shows the storyteller's closing paragraph")
		t.check(str(ev[0].get("difficulty", "")) == "Standard" and "Standard" in es.where_line.text and "Short run" in es.where_line.text if not ev.is_empty() else false,
			"seams: the end screen's line names the run length and the difficulty (%s)" % es.where_line.text)
		es.free()


static func _test_goal_for_gm(t: Node) -> void:
	GameState.run_options = {}
	GameState.new_game(5, ["Ann"], 1, [], "hollow_hill")
	t.check(GameState.goal_for_gm().is_empty(), "seams: a delve with no goal tells the GM none")
	_short_run(11)
	var g := GameState.goal_for_gm()
	t.check(g.get("levels") == 2 and g.get("level") == 1 and g.get("found") == false and g.get("here") == false and str(g.get("creature", "")) != ""
		and str(g.get("lair", "")) == "the heart of the delve", "seams: the goal before the lair is found (%s)" % str(g))
	var summary := GameState.summary_for_gm(GameState.player_order[0])
	GameMaster.add_run_state(summary)
	t.check(summary.has("goal") and summary["goal"]["levels"] == 2, "seams: GameMaster.add_run_state() puts the goal in STATE")
	GameState.debug_enabled = true
	RunTests._grow_until(func(): return GameState.dungeon.stairs != DungeonGenerator.NO_STAIRS)
	GameState._descend(GameState.players[GameState.player_order[0]])
	RunTests._grow_until(func(): return GameState.dungeon.lair_room >= 0)
	GameState.debug_enabled = false
	g = GameState.goal_for_gm()
	t.check(g.get("level") == 2 and g.get("found") == true and str(g.get("lair", "")) != "the heart of the delve" and g.get("felled") == false,
		"seams: once its door is open the goal names the lair (%s)" % str(g))
	var rid := GameState.dungeon.lair_room
	var hero: Dictionary = GameState.players[GameState.player_order[0]]
	var old: Vector2i = hero["pos"]
	hero["pos"] = GameState.dungeon.rooms[rid]["center"]
	t.check(GameState.goal_for_gm().get("here") == true, "seams: a hero in the lair: here")
	hero["pos"] = old


static func _test_lobby_starts_the_delve(t: Node) -> void:
	# new_game_with_party with the lobby's difficulty, and the run options the lobby set
	GameState.run_options = {"run_length": "long"}
	var party := [{"name": "Ann", "owner": 1, "choice": {}}, {"name": "Bob", "owner": 1, "choice": {}}]
	GameState.new_game_with_party(3, party, "saltmill", "grim")
	t.check(GameState.run_length == "long" and Run.levels_of(GameState.run_length) == 5 and GameState.difficulty.get("id") == "grim",
		"seams: the lobby's run length (T1) and difficulty (T4) start the delve (%s, %s)" % [GameState.run_length, GameState.difficulty.get("id")])
	t.check(GameState.recording["start"].get("run_length") == "long" and GameState.recording["start"].get("difficulty", {}).get("id") == "grim",
		"seams: both are in the recording's start, so the delve replays")
	GameState.run_options = {"run_length": "short"}
	GameState.new_game_with_party(4, party, "saltmill")
	t.check(GameState.difficulty.get("id") == "grim" and GameState.run_length == "short", "seams: New delve (no pick) keeps the delve's own difficulty")
	var custom := {"id": "custom", "values": {"encounter_share": 0.8, "mercy": 2}}
	GameState.new_game_with_party(5, party, "saltmill", custom)
	t.check(GameState.difficulty.get("id") == "custom" and is_equal_approx(float(GameState.difficulty["values"]["encounter_share"]), 0.8),
		"seams: the lobby's Custom carries the host's values")
	t.check(Difficulty.describe(GameState.difficulty).begins_with("Custom (") and LobbyScreen.option_ids("difficulty") == ["story", "standard", "grim", "custom"]
		and LobbyScreen.option_ids("run_length") == Run.LENGTH_IDS, "seams: the lobby's options are T1's run lengths and T4's difficulties")
	GameState.new_game_with_party(6, party, "saltmill", "standard")
	t.check(Difficulty.is_standard(GameState.difficulty), "seams: back to standard when the lobby says so")
	# the lobby shows a save's own run length and difficulty
	var ls := LobbyScreen.new()
	ls.show_lobby({"seats": [], "options": {"run_length": "long", "difficulty": "story", "difficulty_note": "Story"},
		"resume": {"world": "saltmill", "level": 2, "party": [], "run_length": "short", "difficulty": "grim", "difficulty_note": "Grim"}}, true, 1)
	t.check(ls.option_controls["run_length"]["words"].text.begins_with("Short") and ls.option_controls["difficulty"]["words"].text.begins_with("Grim")
		and not ls.option_controls["difficulty"]["option"].visible, "seams: a continued save's run length and difficulty are its own, fixed in the lobby")
	ls.show_lobby({"seats": [], "options": {"run_length": "long", "difficulty": "custom", "difficulty_note": "Custom (Foes per room x0.8)"}, "resume": {}}, false, 2)
	t.check(ls.option_controls["difficulty"]["words"].text == "Custom (Foes per room x0.8)" and ls.option_controls["run_length"]["words"].text == "Long",
		"seams: friends read the host's difficulty in words (%s)" % ls.option_controls["difficulty"]["words"].text)
	ls.free()


static func _test_lobby_chat(t: Node) -> void:
	var keep := [Net.lobby_open, Net._seat_order.duplicate(), Net._seats.duplicate(true), Net.host_seats.duplicate(true)]
	Net.lobby_open = true
	Net._seat_order = [7]
	Net._seats = {7: {"name": "Ann", "hero": {}, "ready": false, "claim": ""}}
	Net.host_seats = [{"name": "Hal", "hero": {}}]
	var hooks := [Chatter.peer_allowed, Chatter.recipients, Chatter.name_of]
	Chatter.peer_allowed = Callable()
	Chatter.recipients = Callable()
	Chatter.name_of = Callable()
	GameState.players.clear()   # no game yet: the lobby
	GameState.player_order.clear()
	t.check(Chatter._may(7) and Chatter._recipients().has(7) and Chatter._name(7) == "Ann" and Chatter._name(1) == "Hal" and not Chatter._may(9),
		"seams: friends seated in the lobby may chat, hear it, under their seats' names (%s %s %s %s %s)" % [Chatter._may(7), Chatter._recipients(), Chatter._name(7), Chatter._name(1), Chatter._may(9)])
	Chatter.peer_allowed = hooks[0]
	Chatter.recipients = hooks[1]
	Chatter.name_of = hooks[2]
	Net.lobby_open = false
	t.check(not Chatter._recipients().has(7) and Net.lobby_peers().is_empty(), "seams: once the lobby closes only accepted peers hear the table")
	Net.lobby_open = keep[0]
	Net._seat_order = keep[1]
	Net._seats = keep[2]
	Net.host_seats = keep[3]
	# the lobby's panel and the game's chat tab read the same history
	var slot := VBoxContainer.new()
	var before := Chatter.history.size()
	Chatter.history.append({"peer": 7, "name": "Ann", "color": -1, "text": "ready when you are", "kind": "chat", "seq": 1})
	var panel := ChatPanel.build_into(slot)
	t.check("ready when you are" in panel.text(), "seams: the chat said in the lobby is there in a panel made later (the game's chat tab)")
	Chatter.history.resize(before)
	slot.free()


static func _test_spectate_and_away(t: Node) -> void:
	GameState.run_options = {}
	GameState.new_game(8, ["Host"], 1, [], "")
	GameState.add_player("Ann", 7, {})
	var ann := str(GameState.player_order[-1])
	var host := str(GameState.player_order[0])
	GameState.seat(ann, 7, true)   # Ann's game dropped: her hero is away, standing
	GameState.players[host]["hp"] = 0
	t.check(Spectate.spectating(GameState, 1) and not Spectate.spectating(GameState, 7) and Spectate.watchable(GameState) == [ann],
		"seams: the host whose heroes are down watches the away hero; the away hero's player is not spectating")
	GameState.players[host]["hp"] = 5
	GameState.players[ann]["hp"] = 0
	t.check(not Spectate.spectating(GameState, 1) and Spectate.spectating(GameState, 7), "seams: an away hero at 0 HP: its player (back) would watch; the host does not")
	GameState.seat(ann, 9, false)   # Ann is back on a new connection
	t.check(int(GameState.players[ann]["owner"]) == 9 and Spectate.spectating(GameState, 9) and not Spectate.spectating(GameState, 7),
		"seams: back as peer 9 she spectates under her new peer, the old one owns nothing")
	GameState.players[ann]["hp"] = 4
	t.check(not Spectate.spectating(GameState, 9), "seams: on her feet again she plays")


static func _test_haven_rest_and_difficulty(t: Node) -> void:
	for diff in ["grim", "story", "standard"]:
		GameState.debug_enabled = true
		GameState.difficulty_choice = diff
		GameState.run_options = {"run_length": "standard"}
		GameState.new_game(21, ["Ann", "Bob"], 1, [], "saltmill")
		var base := Difficulty.long_rest_interrupt(GameState)
		t.check(is_equal_approx(Run.rest_interrupt_chance(GameState), base), "seams: %s: out of a haven a long rest is broken at the difficulty's chance (%.2f)" % [diff, base])
		RunTests._grow_until(func(): return not Run.haven_rooms(GameState).is_empty(), 40)
		var havens := Run.haven_rooms(GameState)
		if havens.is_empty():
			t.check(false, "seams: no haven grew in the Saltmill")
			GameState.debug_enabled = false
			continue
		var room: Dictionary = GameState.dungeon.rooms[havens[0]]
		for id in GameState.player_order:
			GameState.players[id]["pos"] = GameState._free_tile_near(room["center"])
		var want := minf(base, GameData.dungeon.haven_interrupt_chance)
		t.check(is_equal_approx(Run.rest_interrupt_chance(GameState), want) and Run.rest_interrupt_chance(GameState) <= base,
			"seams: %s: in a haven the lower of the haven's and the difficulty's chance (%.2f)" % [diff, Run.rest_interrupt_chance(GameState)])
		GameState.debug_enabled = false
	t.check(is_equal_approx(Difficulty.long_rest_interrupt(GameState), GameData.balance.long_rest_interrupt_chance), "seams: Standard's rest chance is balance.json's")


## T4's foes per room scales T1's lair escort too (Standard: the same budget as before).
static func _test_lair_escort_and_difficulty(t: Node) -> void:
	var budgets := {}
	for diff in ["story", "standard", "grim"]:
		GameState.difficulty_choice = diff
		_short_run(11)
		for id in GameState.player_order:
			GameState.players[id]["level"] = 3
		var rng := RandomNumberGenerator.new()
		rng.seed = 5
		budgets[diff] = float(Run.escort(GameState, 20, "green_hag", ["goblin", "bandit"], rng).get("budget", 0.0))
	GameState.difficulty_choice = "standard"
	var std := float(budgets["standard"])
	var total := 0
	for lv in [3, 3, 3]:
		total += GameData.balance.xp_budget_per_character(lv, GameData.dungeon.escort_difficulty)
	t.check(is_equal_approx(std, float(total) * GameData.dungeon.escort_share - float(GameData.monster("green_hag").xp)),
		"seams: Standard's lair escort budget is T1's (%.0f)" % std)
	t.check(budgets["story"] < std and budgets["grim"] > std, "seams: the difficulty's foes per room scale the lair's escort (%s)" % str(budgets))


static func _test_keys(t: Node) -> void:
	t.check(InputBindings.slots("ping", "key") == ["key:P"] and InputBindings.slots("parley", "key") == ["key:K"], "seams: P pings (T3), K talks (T4)")
	var on_u: Array = []
	var on_p: Array = []
	for a in InputMap.get_actions():
		if str(a).begins_with("ui_"):
			continue
		if InputBindings.slots(str(a), "key").has("key:K"):
			on_u.append(str(a))
		if InputBindings.slots(str(a), "key").has("key:P"):
			on_p.append(str(a))
	t.check(on_u == ["parley"] and on_p == ["ping"], "seams: nothing else on K or P (%s / %s)" % [str(on_u), str(on_p)])
