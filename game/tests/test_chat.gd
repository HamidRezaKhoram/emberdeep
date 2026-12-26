class_name ChatTests
extends RefCounted
## 0.10.0 T3, "chat, pings, spectate": Chatter's checks and rate limits (scripts/net/chatter.gd),
## the GM never hearing table talk, replays unchanged by chat and pings, the chat panel and the
## story page's Story / Chat tabs, the ping markers and mode (scripts/view/pings.gd), and
## spectating (scripts/core/spectate.gd: the host refuses a downed hero's rules intents, the
## client doesn't send them; the camera follows a living hero). Run from test_main.gd:
## await ChatTests.run(self). `t.check(cond, what)`.


static func run(t: Node) -> void:
	GameData.ensure_loaded()
	_test_clean_and_window(t)
	_test_offline_note_never_reaches_gm(t)
	_test_host_rate_limits(t)
	_test_replay_unchanged(t)
	_test_spectate_rules(t)
	_test_chat_panel(t)
	_test_story_tabs(t)
	_test_pings_view(t)
	_test_bindings_and_bar(t)
	await _test_in_game(t)
	_reset()


static func _reset() -> void:
	Chatter.reset()
	Chatter.peer_allowed = Callable()
	Chatter.recipients = Callable()
	Chatter.name_of = Callable()
	Chatter.color_of = Callable()
	Chatter.now_ms = Callable()


static func _new(n: int = 2, seed_value: int = 4242) -> void:
	var names := ["Ann", "Bob", "Cid", "Dee"].slice(0, n)
	GameState.new_game(seed_value, names, 1)


# --- Chatter's pure parts --------------------------------------------------------------------

static func _test_clean_and_window(t: Node) -> void:
	t.check(Chatter.clean("  hi\tthere\n ") == "hi there", "chat: control characters become spaces, the ends are trimmed")
	t.check(Chatter.clean("x".repeat(5000)).length() == Chatter.MAX_LEN, "chat: a line keeps at most %d characters" % Chatter.MAX_LEN)
	t.check(Chatter.clean(42) == "" and Chatter.clean(null) == "" and Chatter.clean({"a": 1}) == "", "chat: anything but a string is nothing")
	var stamps: Array = []
	var ok := 0
	for i in 8:
		if Chatter.allow(stamps, 1000 + i * 100, 5, 10000):
			ok += 1
	t.check(ok == 5, "rate window: 5 of 8 quick lines pass (got %d)" % ok)
	t.check(not Chatter.allow(stamps, 10999, 5, 10000) and Chatter.allow(stamps, 11000, 5, 10000), "rate window: a line passes again once the oldest left the 10 s window")


# --- the GM never hears the table ---------------------------------------------------------

static func _test_offline_note_never_reaches_gm(t: Node) -> void:
	_reset()
	_new(2)
	var inputs: int = GameState.recording["inputs"].size()
	var log_n: int = GameState.log_entries.size()
	var gm_heard: Array = []
	var changed := [0]
	var on_gm := func(ev: Dictionary): gm_heard.append(ev)
	var on_changed := func(): changed[0] += 1
	GameState.gm_event.connect(on_gm)
	GameState.changed.connect(on_changed)
	var got: Array = []
	var on_msg := func(m: Dictionary): got.append(m)
	Chatter.message.connect(on_msg)
	var before := GameState.state_hash()
	t.check(Chatter.say("Ann, the [b]door[/b] on the left!", "Ann") == "", "hot-seat: a chat line is said")
	t.check(Chatter.ping("careful", GameState.players[GameState.player_order[0]]["pos"], "Ann") == "", "hot-seat: a ping is made")
	Chatter.message.disconnect(on_msg)
	GameState.gm_event.disconnect(on_gm)
	GameState.changed.disconnect(on_changed)
	t.check(got.size() == 1 and got[0]["kind"] == "note" and got[0]["name"] == "Ann" and int(got[0]["color"]) == int(GameState.players[GameState.player_order[0]]["color"]),
		"hot-seat: the line is a note on this screen, in Ann's name and colour (%s)" % str(got))
	t.check(gm_heard.is_empty(), "the GM hears no chat and no ping (no gm_event)")
	t.check(GameState.recording["inputs"].size() == inputs, "chat and pings are not recorded (inputs %d -> %d)" % [inputs, GameState.recording["inputs"].size()])
	t.check(GameState.log_entries.size() == log_n, "chat is not in the game's log (the GM's prompt and the storyteller read that)")
	t.check(changed[0] == 0 and GameState.state_hash() == before, "chat and pings change nothing in the game")
	t.check(Chatter.say("   ") == "empty" and Chatter.ping("dance", Vector2i.ZERO) == "kind" and Chatter.ping("go", Vector2i(-9999, -9999)) == "unseen",
		"an empty line, an unknown kind and an unseen square are not sent")
	t.check(Chatter.history.size() == 1, "the chat keeps its lines (history %d)" % Chatter.history.size())


# --- the host's checks ---------------------------------------------------------------------

static func _test_host_rate_limits(t: Node) -> void:
	_reset()
	_new(2)
	var clock := [100000]
	Chatter.now_ms = func() -> int: return clock[0]
	Chatter.peer_allowed = func(id: int) -> bool: return id == 1 or id == 7
	Chatter.recipients = func() -> Array: return []
	Chatter.name_of = func(id: int) -> String: return "Cid" if id == 7 else "Host"
	Chatter.color_of = func(id: int) -> int: return 2 if id == 7 else 0
	var got: Array = []
	var on_msg := func(m: Dictionary): got.append(m)
	Chatter.message.connect(on_msg)
	var results: Array = []
	for i in 7:
		results.append(Chatter._host_say(7, "line %d" % i))
		clock[0] += 300
	t.check(results.slice(0, 5).all(func(r): return r == "") and results[5] == "rate" and results[6] == "rate",
		"host: a friend's 6th and 7th line within 10 s are refused (%s)" % str(results))
	t.check(Chatter.stats["chat_sent"] == 5 and Chatter.stats["chat_refused"] == 2, "host: counts 5 sent, 2 refused (%s)" % str(Chatter.stats))
	var lines := got.filter(func(m): return m["kind"] == "chat")
	t.check(lines.size() == 5 and lines[0]["name"] == "Cid" and int(lines[0]["color"]) == 2, "host: the lines carry the sender's name and colour from the host, not the sender")
	t.check(got.any(func(m): return m["kind"] == "system") == false, "host: a friend's refusal goes back to that friend, not on the host's screen")
	clock[0] += 10001
	t.check(Chatter._host_say(7, "again") == "", "host: after the window, the friend may talk again")
	t.check(Chatter._host_say(9, "who am I") != "", "host: a peer that isn't in the game can't chat")
	t.check(Chatter._host_say(7, "") == "empty", "host: an empty line is refused")
	# the host's own lines go through the same limit, and its refusal shows on its screen
	for i in 6:
		Chatter._host_say(1, "host %d" % i)
	t.check(got.any(func(m): return m["kind"] == "system" and "Slow down" in str(m["text"])), "host: its own 6th quick line is refused, with a line saying why")
	# pings: 3 per 5 s per player; only known kinds, squares the party has seen, whole numbers
	var at: Vector2i = GameState.players[GameState.player_order[0]]["pos"]
	var pinged: Array = []
	var on_ping := func(p: Dictionary): pinged.append(p)
	Chatter.pinged.connect(on_ping)
	var pr: Array = []
	for i in 5:
		pr.append(Chatter._host_ping(7, "go", at.x, at.y))
		clock[0] += 200
	t.check(pr.slice(0, 3).all(func(r): return r == "") and pr[3] == "rate" and pr[4] == "rate", "host: a friend's 4th and 5th ping within 5 s are refused (%s)" % str(pr))
	t.check(pinged.size() == 3 and pinged[0]["pos"] == at and pinged[0]["name"] == "Cid" and int(pinged[0]["level"]) == GameState.dungeon_level,
		"host: the pings it lets through carry the square, the sender and the level")
	clock[0] += 5001
	t.check(Chatter._host_ping(7, "careful", at.x, at.y) == "", "host: after 5 s a ping passes again")
	t.check(Chatter._host_ping(7, "dance", at.x, at.y) != "" and Chatter._host_ping(7, "go", float(at.x), at.y) != "" and Chatter._host_ping(7, "go", -9999, -9999) != "",
		"host: an unknown kind, a non-integer square and an unseen square are refused")
	Chatter.pinged.disconnect(on_ping)
	Chatter.message.disconnect(on_msg)
	_reset()


# --- replays are the same with or without table talk -----------------------------------------

static func _test_replay_unchanged(t: Node) -> void:
	_reset()
	var hashes: Array = []
	for with_chat in [false, true]:
		_new(2, 17)
		for i in 60:
			var id := str(GameState.player_order[i % 2])
			if GameState.mode == "combat":
				id = GameState.current_actor() if GameState.players.has(GameState.current_actor()) else id
			GameState.handle_intent(1, {"type": "move", "dir": [Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT, Vector2i.UP][(i / 3) % 4], "actor": id})
			if GameState.mode == "combat" and i % 5 == 4:
				GameState.handle_intent(1, {"type": "end_turn", "actor": GameState.current_actor()})
			if with_chat:
				Chatter.say("step %d" % i, "Ann")
				if GameState.players.has(id):
					Chatter.ping(Chatter.KINDS[i % 5], GameState.players[id]["pos"], "Ann")
		hashes.append(GameState.state_hash())
		var rec: Dictionary = GameState.recording.duplicate(true)
		rec["final_hash"] = GameState.state_hash()
		var res := Replay.run(rec)
		t.check(res["matches"], "replay %s chat and pings reproduces the game (%s)" % ["with" if with_chat else "without", str(res)])
	t.check(hashes[0] == hashes[1], "the same inputs with chat and pings between them end in the same state (%s vs %s)" % hashes)
	_reset()


# --- spectating ----------------------------------------------------------------------------

static func _test_spectate_rules(t: Node) -> void:
	_new(2)
	var a: Dictionary = GameState.players[GameState.player_order[0]]
	var b: Dictionary = GameState.players[GameState.player_order[1]]
	a["owner"] = 2   # Ann is a friend's (peer 2); Bob the host's
	t.check(not Spectate.spectating(GameState, 2), "spectate: a standing hero doesn't watch")
	a["hp"] = 0
	a["dead"] = true
	t.check(Spectate.spectating(GameState, 2) and not Spectate.spectating(GameState, 1), "spectate: a friend whose hero is dead watches; the host, standing, doesn't")
	t.check(Spectate.next_watch(GameState, "", 0) == str(b["id"]) and Spectate.next_watch(GameState, str(b["id"]), 1) == str(b["id"]), "spectate: the one standing hero is the one watched")
	for kind in ["move", "end_turn", "use_item", "ranged", "cast", "rest", "search", "descend", "help", "shove", "arm_inspiration", "long_rest", "disengage"]:
		if not Spectate.refuses(a, kind):
			t.check(false, "spectate: a dead hero's %s should be refused" % kind)
	t.check(not Spectate.refuses(a, "say") and not Spectate.refuses(a, "debug"), "spectate: a dead hero may still talk to the GM, the host's dev ops still work")
	a["dead"] = false   # dying
	t.check(not Spectate.refuses(a, "arm_inspiration") and Spectate.refuses(a, "move"), "spectate: a dying hero may ready Heroic Inspiration for its death saves, not move")
	a["dead"] = true
	t.check(not Spectate.client_allows(GameState, {"type": "move", "actor": a["id"], "dir": Vector2i.RIGHT}) and Spectate.client_allows(GameState, {"type": "say", "actor": a["id"], "text": "x"}),
		"spectate: this machine doesn't send a dead hero's move, but does send its words")
	# the host refuses: a dead hero's intents change nothing (recorded, so a replay refuses them too)
	var before := GameState.state_hash()
	var pos: Vector2i = a["pos"]
	for dir in [Vector2i.RIGHT, Vector2i.LEFT, Vector2i.UP, Vector2i.DOWN]:
		GameState.handle_intent(2, {"type": "move", "dir": dir, "actor": a["id"]})
	GameState.handle_intent(2, {"type": "search", "actor": a["id"]})
	GameState.handle_intent(2, {"type": "arm_inspiration", "actor": a["id"], "on": true})
	t.check(GameState.state_hash() == before and a["pos"] == pos, "spectate: the host refuses a dead hero's rules intents (nothing changed)")
	b["hp"] = 0
	t.check(not Spectate.spectating(GameState, 2) or not GameState.game_over, "spectate: with no one standing there is no one to watch")
	t.check(Spectate.next_watch(GameState, str(b["id"]), 1) == "", "spectate: no one standing, no one watched")


# --- the chat panel and the story page's tabs ------------------------------------------------

static func _test_chat_panel(t: Node) -> void:
	_reset()
	var bad := ChatPanel.line_bbcode({"name": "Ann[b]", "text": "[url=x]click[/url] [color=red]hi", "color": 0, "kind": "chat"})
	t.check(not "[url" in bad and not "[color=red]" in bad and "[lb]url=x]" in bad and "Ann[lb]b]" in bad, "chat panel: names and words are escaped (no BBCode from anyone)")
	var low := 0
	for i in 6:
		for mode in Palette.HERO_SETS:
			Palette.set_mode(mode)
			if UiTheme.contrast(ChatPanel.name_color(i), UiTheme.WOOD) < 4.5:
				low += 1
	Palette.set_mode("default")
	t.check(low == 0 and UiTheme.contrast(ChatPanel.name_color(-1), UiTheme.WOOD) >= 4.5, "chat panel: every hero colour, in every colour set, reads at 4.5:1 on the panel")
	var holder := Control.new()
	holder.size = Vector2(300, 200)
	t.add_child(holder)
	_new(2)
	Chatter.say("before the panel", "Ann")
	var panel := ChatPanel.build_into(holder)
	t.check(panel.get_parent() == holder and panel.input != null and "before the panel" in panel.text(), "chat_slot API: build_into() fills the slot, with a box, and shows what was said before")
	Chatter.say("after", "Bob")
	t.check("Bob" in panel.text() and "after" in panel.text() and not panel.empty_label.visible, "chat panel: a new line shows at once")
	panel.input.text = "from the box"
	panel.input.text_submitted.emit(panel.input.text)
	t.check("from the box" in panel.text() and panel.input.text == "", "chat panel: its own box says to the table and clears")
	holder.free()
	_reset()


static func _test_story_tabs(t: Node) -> void:
	_reset()
	var page := StoryPage.new()
	t.add_child(page)
	page.set_ui_scale(1.0)
	t.check(page.channel == "gm" and page.log_label.visible and not page.chat.visible and page.story_tab.button_pressed, "story page: opens on the Story tab, the box to the GM")
	Chatter.say("psst", "Ann")
	t.check(page.chat_unread, "story page: a chat line while on the Story tab lights the Chat tab's dot")
	page.set_channel("table")
	t.check(page.channel == "table" and page.chat.visible and not page.log_label.visible and not page.chat_unread and "table" in page.input_line.placeholder_text,
		"story page: the Chat tab shows the table's talk and the box says so (%s)" % page.input_line.placeholder_text)
	t.check("psst" in page.chat.text(), "story page: the Chat tab has the line said before")
	var tab := InputEventKey.new()
	tab.keycode = KEY_TAB
	tab.physical_keycode = KEY_TAB
	tab.pressed = true
	page._on_box_input(tab)
	t.check(page.channel == "gm" and page.channel_button.text == "GM", "story page: Tab in the box switches back to the GM")
	var pad := InputEventJoypadButton.new()
	pad.button_index = JOY_BUTTON_X
	pad.pressed = true
	page._on_box_input(pad)
	t.check(page.channel == "table", "story page: pad X in the box switches too")
	page.channel_button.pressed.emit()
	t.check(page.channel == "gm", "story page: the GM / Table chip switches by mouse")
	page.set_folded(true)
	Chatter.say("while folded", "Ann")
	t.check(page.unread, "story page: a chat line while folded lights the fold tab's dot")
	page.free()
	_reset()


# --- pings --------------------------------------------------------------------------------

static func _test_pings_view(t: Node) -> void:
	_new(2)
	var v := Pings.new()
	t.add_child(v)
	var at: Vector2i = GameState.players[GameState.player_order[0]]["pos"]
	v.add({"kind": "foe", "pos": at, "name": "Ann", "color": 0, "level": GameState.dungeon_level})
	v.add({"kind": "go", "pos": at, "name": "Ann", "color": 0, "level": GameState.dungeon_level + 1})
	t.check(v.markers.size() == 1, "pings: a ping of another level is dropped")
	v._process(Pings.LIFE - 0.1)
	t.check(v.markers.size() == 1 and v._alpha(float(v.markers[0]["age"])) < 0.2, "pings: a marker fades towards the end of its life")
	v._process(0.2)
	t.check(v.markers.is_empty(), "pings: and is gone after %.0f s" % Pings.LIFE)
	for i in Pings.MAX_SHOWN + 4:
		v.add({"kind": "go", "pos": at, "name": "Ann", "color": 0, "level": GameState.dungeon_level})
	t.check(v.markers.size() == Pings.MAX_SHOWN, "pings: at most %d markers at once" % Pings.MAX_SHOWN)
	v.free()
	var actor := str(GameState.player_order[0])
	t.check(Pings.context_kind(GameState, at, actor) == "help", "ping context: your own hero's square asks for help")
	t.check(Pings.context_kind(GameState, at + Vector2i(1, 0), actor, func(_p): return "m1") == "foe", "ping context: a creature you see: this foe")
	var door := Vector2i(-1, -1)
	for p in GameState.dungeon.tiles:
		if DungeonGenerator.is_closed_door(GameState.dungeon.tiles[p]):
			door = p
			break
	t.check(door == Vector2i(-1, -1) or Pings.context_kind(GameState, door, actor) == "open", "ping context: a closed door: open here")
	t.check(Pings.context_kind(GameState, at + Vector2i(1, 1), "nobody") == "go", "ping context: an empty floor: go here")
	for k in Chatter.KINDS:
		t.check(ResourceLoader.exists(Pings.ICON_DIR + k + ".png"), "pings: %s has its picture (scripts/make-ping-icons.py)" % k)
		t.check(ResourceLoader.exists("res://audio/sfx/ping_%s.wav" % k) and AudioDirector.sound_names().has("ping_" + k), "pings: %s has its sound" % k)
	t.check(TableView.sound_for("careful") == ["ping_careful", "ping", "ui_ping"], "pings: a kind's sound falls back to the ping's, then the menus' ping")
	t.check("[3 Go here]" in Pings.banner_text("go") and "1 This foe" in Pings.banner_text("go"), "ping mode: the banner names the kinds, the chosen one marked")


static func _test_bindings_and_bar(t: Node) -> void:
	t.check(InputMap.has_action("ping") and InputBindings.slots("ping", "key") == ["key:P"] and InputBindings.pad_via.get("ping", "") == "bar_next",
		"ping: P, and on a pad the action bar's button (LB/RB)")
	t.check(InputMap.has_action("chat_channel") and InputBindings.shareable("chat_channel", "switch_hero"), "chat_channel: Tab / pad X, shared with switch hero (it listens only in the box)")
	var bar_has := false
	for g in ActionBar.GROUPS:
		bar_has = bar_has or g[1].has("ping")
	t.check(bar_has and ActionBar.NOT_ON_BAR.has("chat_channel"), "ping has a button on the bar; chat_channel is listed off it")
	_new(1)
	var h: Dictionary = GameState.players[GameState.player_order[0]]
	var e := ActionBar.entry(GameState, h, "ping", {"online": true})
	t.check(e.get("ok", false) and e.get("name", "") == "Ping the map" and ResourceLoader.exists(ActionBar.ICON_DIR + "ping.png"), "the bar's ping button: free, any time, with its icon")
	t.check(ActionBar.entry(GameState, h, "ping", {"online": false}).is_empty() and ActionBar.entry(GameState, h, "ping", {"online": true}).get("ok", false),
		"the ping button shows online only (integration: the 1280x720 HUD keeps under 15 %% folded); P pings anywhere")
	var w := ActionBar.entry(GameState, h, "switch_hero", {"own_heroes": 1, "spectating": true})
	t.check(w.get("name", "") == "Watch the next hero", "spectating: the bar's next-hero button watches another hero")


# --- in the game: the talk box's channel, the ping mode, spectating's camera -------------------

static func _test_in_game(t: Node) -> void:
	_reset()
	var main: Node = load("res://scenes/main.tscn").instantiate()
	main.set("save_choices", false)
	t.add_child(main)
	await t._settle()
	main.seed_edit.text = "4242"
	main.heroes_spin.value = 2
	main.provider_option.select(0)
	main._start_local()
	await t._settle()
	var table: TableView = main.table
	var page: StoryPage = main.hud.story_page
	var inputs: int = GameState.recording["inputs"].size()
	page.set_channel("table")
	main._on_say("we should rest soon")
	t.check(GameState.recording["inputs"].size() == inputs and "we should rest soon" in page.chat.text() and not main.log_label.get_parsed_text().contains("we should rest soon"),
		"in the game: the talk box on the Chat tab says to the table, not to the GM (no say intent, not in the story)")
	page.set_channel("gm")
	main._on_say("I look around")
	t.check(GameState.recording["inputs"].size() == inputs + 1, "in the game: on the Story tab the box speaks to the GM (a say intent)")
	# the ping mode by keys: P, a move, Tab for the kind, P again
	var ev := InputEventAction.new()
	ev.action = "ping"
	ev.pressed = true
	t.check(table.on_input(ev) and table.pings.is_open(), "ping mode: P opens it")
	var start: Vector2i = table.pings.mode["cursor"]
	t.check(str(table.pings.mode["kind"]) == "help" or Glyphs.device != "keyboard", "ping mode: on your own hero the suggested kind is help (%s)" % table.pings.mode["kind"])
	t.check(main.hud.banner_text.begins_with("Ping:"), "ping mode: the banner names the kinds and keys")
	var right := InputEventAction.new()
	right.action = "move_right"
	right.pressed = true
	table.on_input(right)
	t.check(table.pings.mode["cursor"] == start + Vector2i.RIGHT and GameState.players[main._acting_id()]["pos"] == start, "ping mode: a move key moves the cursor, not the hero")
	var tab := InputEventAction.new()
	tab.action = "switch_hero"
	tab.pressed = true
	var k0 := str(table.pings.mode["kind"])
	table.on_input(tab)
	t.check(str(table.pings.mode["kind"]) != k0, "ping mode: Tab picks another kind")
	table.pings.move_cursor(start)
	table.on_input(ev)   # P again: ping
	t.check(not table.pings.is_open() and table.pings.markers.size() == 1 and table.pings.markers[0]["pos"] == start and GameState.recording["inputs"].size() == inputs + 1,
		"ping mode: P again pings that square (a marker, nothing recorded)")
	# spectating: the first hero is a friend's and dead; the camera follows the living one
	var a: Dictionary = GameState.players[GameState.player_order[0]]
	var b: Dictionary = GameState.players[GameState.player_order[1]]
	a["hp"] = 0
	a["dead"] = true
	b["owner"] = 5   # Bob belongs to someone else
	main._on_state_changed()
	t.check(table.spectating and table.watch_id == str(b["id"]) and main.map_view.focus_id == str(b["id"]),
		"spectate: the camera follows the living hero (%s, focus %s)" % [table.watch_id, main.map_view.focus_id])
	t.check(main.hud.banner_text.begins_with("Your heroes are down. Watching %s" % b["name"]), "spectate: the banner says whom you watch: %s" % main.hud.banner_text)
	var pos: Vector2i = a["pos"]
	var sent: int = GameState.recording["inputs"].size()
	main._send_move(Vector2i.RIGHT)
	main._end_turn()
	t.check(GameState.recording["inputs"].size() == sent and a["pos"] == pos, "spectate: no rules intent leaves this machine (none recorded)")
	t.check(table.on_input(ev) and table.pings.is_open(), "spectate: pings still work")
	table.close_ping()
	b["owner"] = 1
	a["hp"] = int(a["max_hp"])
	a["dead"] = false
	main._on_state_changed()
	t.check(not table.spectating, "spectate: ends when a hero of yours stands again")
	main.queue_free()
	await t._settle()
	_reset()
