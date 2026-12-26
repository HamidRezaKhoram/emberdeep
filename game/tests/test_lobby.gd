class_name LobbyTests
extends RefCounted
## Tests for the lobby, reconnect and saves with friends (0.10.0 track T2; docs/NETWORKING.md
## "Lobby", "Reconnect", docs/SAVES.md "Saves with friends"): the client id and its seat key,
## GameState.seat() (away, back, claimed; recorded and replayed), who may act for an away hero,
## the host's claim rules (the same install and name takes a hero back, another install never
## does), passing and playing an away hero's turn, seats that time out, the seats a save keeps
## and the list of saves, the lobby's view, readiness, party and options, continuing a save with
## friends, and the lobby screen and the title's Continue with friends. End to end over the
## network: scripts/net-scenarios.sh lobby, reconnect, save_resume. Run from test_main.gd:
## await LobbyTests.run(self).

const ANN := "a1a1a1a1a1a1a1a1a1a1a1a1a1a1a1a1"
const MAL := "e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5"


static func run(t: Node) -> void:
	_test_client_id(t)
	_test_seat(t)
	_test_claims(t)
	_test_drive_away(t)
	_test_expire(t)
	_test_save_seats(t)
	_test_lobby_view(t)
	_test_resume(t)
	await _test_screen(t)
	await _test_title_saves(t)
	Net.leave()


## A friend's game in a fight: host Hal (peer 1), Ann (peer 2), Eve (peer 3), two goblins.
static func _fight(seed_value: int) -> void:
	GameState.new_game(seed_value, ["Hal"], 1)
	GameState.add_player("Ann", 2)
	GameState.add_player("Eve", 3)
	var ev := {"kind": "player_action", "text": "", "actor": GameState.player_order[0], "chain": 0}
	GameState.apply_gm_response({"narration": "", "actions": [{"type": "spawn_monster", "ability": "", "dc": 0, "monster": "goblin", "count": 2, "item": "", "reason": ""}]}, ev)


static func _hero_of(owner: int) -> String:
	for id in GameState.player_order:
		if int(GameState.players[id]["owner"]) == owner:
			return id
	return ""


static func _test_client_id(t: Node) -> void:
	t.check(Net.valid_client_id(ANN) and not Net.valid_client_id("short") and not Net.valid_client_id(12345) and not Net.valid_client_id("z".repeat(32))
		and not Net.valid_client_id("a".repeat(65)), "lobby: a client id is 16-64 hex digits")
	var key := Net.seat_key({"client": ANN})
	t.check(key == ANN.sha256_text() and key != ANN and key.length() == 64, "lobby: the host keeps a client id's SHA-256, never the id")
	t.check(Net.seat_key({"client": "nope"}) == "" and Net.seat_key({}) == "" and Net.seat_key("Ann") == "", "lobby: no id, no seat key")
	t.check(Net.seat_key({"client": ANN.to_upper()}) == key, "lobby: the id's case doesn't matter")
	var path := "user://test_client_id"
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	var a := Net.load_client_id(path)
	var b := Net.load_client_id(path)
	t.check(Net.valid_client_id(a) and a == b, "lobby: the client id is made once and kept in user:// (%s)" % a)
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string("not an id")
	f.close()
	t.check(Net.load_client_id(path) != a and Net.valid_client_id(Net.load_client_id(path)), "lobby: a broken id file gets a new id")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	Net.client_id_override = MAL
	t.check(Net.client_id() == MAL, "lobby: --client-id stands in for another install")
	Net.client_id_override = ""


static func _test_seat(t: Node) -> void:
	_fight(21)
	var plain := GameState.state_hash()
	t.check(not GameState.players[_hero_of(2)].has("away"), "seat: a hero is not away unless its player is (no key: older hashes stay)")
	var ann := _hero_of(2)
	var hp: int = GameState.players[ann]["hp"]
	GameState.seat(ann, 2, true)
	t.check(GameState.players[ann].get("away", false) and int(GameState.players[ann]["owner"]) == 2 and int(GameState.players[ann]["hp"]) == hp, "seat: an away hero keeps its owner and everything else")
	t.check(GameState.state_hash() != plain and str(GameState.log_entries[-1]["text"]).contains("away"), "seat: away is part of the state and the log says so")
	t.check(GameState.recording["inputs"][-1] == ["seat", ann, 2, true], "seat: a recorded input")
	# who may act for it: the host (peer 1) only; not its old owner, not another friend
	var pos: Vector2i = GameState.players[ann]["pos"]
	for sender in [2, 3]:
		var n := GameState.log_seq
		GameState.handle_intent(sender, {"type": "say", "actor": ann, "text": "hi"})
		t.check(GameState.log_seq == n, "seat: peer %d can't act for an away hero" % sender)
	var n1 := GameState.log_seq
	GameState.handle_intent(1, {"type": "say", "actor": ann, "text": "(the host speaks for Ann)"})
	t.check(GameState.log_seq > n1, "seat: the host may act for an away hero (to pass or play its turn)")
	GameState.seat(ann, 7, false)
	t.check(not GameState.players[ann].has("away") and int(GameState.players[ann]["owner"]) == 7 and GameState.players[ann]["pos"] == pos,
		"seat: back, under the friend's new connection, where it stood")
	var n2 := GameState.log_seq
	GameState.handle_intent(1, {"type": "say", "actor": ann, "text": "no"})
	t.check(GameState.log_seq == n2, "seat: once back, the host can't act for it any more")
	GameState.seat("h9999", 3, true)   # unknown hero: recorded, nothing changes
	var rec: Dictionary = GameState.recording.duplicate(true)
	rec["final_hash"] = GameState.state_hash()
	var r := Replay.run(rec)
	t.check(r["matches"], "seat: a game with seats replays to the same state (%s)" % str(r))
	# the stairs don't wait for an away hero
	GameState.new_game(5, ["Hal"], 1)
	GameState.add_player("Ann", 2)
	var hal: String = GameState.player_order[0]
	var a2: String = GameState.player_order[1]
	GameState.dungeon.stairs = GameState.players[hal]["pos"]
	GameState.players[a2]["pos"] = Vector2i(-500, -500)   # anywhere but the stairs' room
	t.check(GameState.stairs_status(GameState.players[hal])["missing"].size() == 1, "seat: a hero who is here but elsewhere holds up the stairs")
	GameState.seat(a2, 2, true)
	t.check(GameState.stairs_status(GameState.players[hal])["missing"].is_empty(), "seat: an away hero doesn't hold the party up at the stairs")
	# a load gives no seats: every hero the loader's, none away
	var saved := GameState.to_save()
	t.check(saved["players"][a2].get("away", false), "seat: a save keeps the away mark as it was")
	t.check(GameState.load_save(saved, 1) == "" and not GameState.players[a2].has("away") and int(GameState.players[a2]["owner"]) == 1, "seat: a loaded save's heroes are all the loader's, none away")


static func _test_claims(t: Node) -> void:
	Net.leave()
	_fight(22)
	var ann := _hero_of(2)
	var key := Net.seat_key({"client": ANN})
	Net._peer_keys = {2: key, 3: Net.seat_key({"client": MAL})}
	t.check(Net.hero_key(ann) == key and Net.hero_key(GameState.player_order[0]) == "", "claims: a friend's hero has its friend's key; the host's heroes have none")
	t.check(Net._claim_for(key, "Ann") == ann, "claims: the same install and name finds the hero (its old connection still open)")
	t.check(Net._claim_for(Net.seat_key({"client": MAL}), "Ann") == "", "claims: another install with that name, while Ann plays: a new hero, as before 0.10.0")
	GameState.seat(ann, 2, true)
	t.check(Net._claim_for(key, "Ann") == ann, "claims: the same install and name takes back an away hero")
	t.check(Net._claim_for(Net.seat_key({"client": MAL}), "Ann") == Net.HELD, "claims: another install can't take an away hero under its name (refused)")
	t.check(Net._claim_for("", "Ann") == Net.HELD, "claims: nor a hello without a client id")
	t.check(Net._claim_for(key, "Annie") == "", "claims: the same install under another name is a new hero (the seat waits)")
	t.check(Net._claim_for(key, "Hal") == "", "claims: never the host's hero")
	# the zombie: Ann's old connection (peer 2) is still accepted when she comes back as peer 9
	Net._accepted = {2: "Ann"}
	Net._away_since = {ann: 0}
	Net._reclaim(ann, 9)
	t.check(int(GameState.players[ann]["owner"]) == 9 and not GameState.players[ann].has("away") and not Net._accepted.has(2) and not Net._away_since.has(ann),
		"claims: taking it back closes the old connection and keeps the hero")
	# _drop_seat: a friend with a key stays away; with away_minutes 0 or no key, leaves at once
	Net._peer_keys[9] = key
	Net._drop_seat(9)
	t.check(GameState.players.has(ann) and GameState.players[ann].get("away", false) and Net._away_since.has(ann), "claims: a dropped friend's hero stays, away")
	var eve := _hero_of(3)
	Net._peer_keys.erase(3)
	Net._drop_seat(3)
	t.check(not GameState.players.has(eve), "claims: a friend without a client id leaves the party at once")
	GameState.add_player("Bo", 4)
	Net._peer_keys[4] = key
	Net.away_minutes = 0.0
	var bo := _hero_of(4)
	Net._drop_seat(4)
	t.check(not GameState.players.has(bo), "claims: with --away-minutes=0 a dropped friend leaves at once (before 0.10.0)")
	Net.away_minutes = Net.AWAY_MINUTES
	Net.leave()


static func _test_drive_away(t: Node) -> void:
	for mode in ["pass", "bot"]:
		var done := false
		for s in [21, 22, 23, 24, 25, 26, 27]:
			Net.leave()
			_fight(s)
			if GameState.mode != "combat":
				continue
			var ann := _hero_of(2)
			GameState.seat(ann, 2, true)
			Net.away_mode = mode
			var steps := 0
			while GameState.mode == "combat" and not GameState.game_over and GameState.current_actor() != ann and steps < 60:
				var cur := GameState.current_actor()
				steps += 1
				if steps == 1:
					t.check(not Net.drive_away(), "away (%s): nothing to do on another's turn" % mode)
				GameState.handle_intent(int(GameState.players[cur]["owner"]), {"type": "end_turn", "actor": cur})
			if GameState.current_actor() != ann:
				continue
			var round_now := GameState.round_num
			var n: int = GameState.recording["inputs"].size()
			var guard := 0
			while GameState.mode == "combat" and GameState.current_actor() == ann and GameState.round_num == round_now and guard < Net.AWAY_STEPS_MAX + 5:
				guard += 1
				Net.drive_away()
			t.check(GameState.current_actor() != ann or GameState.mode != "combat", "away (%s): the away hero's turn ends (%d steps)" % [mode, guard])
			var sent: Array = GameState.recording["inputs"].slice(n).filter(func(op): return op[0] == "intent")
			t.check(not sent.is_empty() and sent.all(func(op): return int(op[1]) == 1 and str(op[2].get("actor")) == ann), "away (%s): sent by the host, for the away hero" % mode)
			if mode == "pass":
				t.check(sent.size() == 1 and sent[0][2]["type"] == "end_turn", "away (pass): their turn simply passes")
			else:
				t.check(sent.size() >= 1 and guard <= Net.AWAY_STEPS_MAX + 1, "away (bot): the host's bot plays it (%d intents)" % sent.size())
			var rec: Dictionary = GameState.recording.duplicate(true)
			rec["final_hash"] = GameState.state_hash()
			t.check(Replay.run(rec)["matches"], "away (%s): the turns played for an away hero replay" % mode)
			done = true
			break
		t.check(done, "away (%s): a fight with the away hero's turn came up" % mode)
	Net.away_mode = "pass"
	Net.leave()


static func _test_expire(t: Node) -> void:
	Net.leave()
	_fight(23)
	var ann := _hero_of(2)
	Net._peer_keys = {2: Net.seat_key({"client": ANN})}
	Net._drop_seat(2)
	var since: int = Net._away_since[ann]
	t.check(Net.expire_away(since + int(Net.AWAY_MINUTES * 60000) - 1) == 0 and GameState.players.has(ann), "expire: the seat is kept for 10 minutes")
	t.check(Net.expire_away(since + int(Net.AWAY_MINUTES * 60000)) == 1 and not GameState.players.has(ann) and Net._away_since.is_empty(), "expire: then the hero leaves the party")
	t.check(GameState.recording["inputs"][-1] == ["leave", 2], "expire: as a recorded leave")
	# a saved hero no one claimed (owner 0) waits for good
	GameState.add_player("Bo", 4)
	var bo := _hero_of(4)
	GameState.seat(bo, 0, true)
	Net._away_since = {bo: 0}
	t.check(Net.expire_away(1 << 40) == 0 and GameState.players.has(bo), "expire: a saved hero waits for its friend however long")
	Net.leave()


static func _test_save_seats(t: Node) -> void:
	Net.leave()
	_fight(24)
	var ann := _hero_of(2)
	var eve := _hero_of(3)
	Net._peer_keys = {2: Net.seat_key({"client": ANN}), 3: ""}
	var seats := Net.save_seats()
	t.check(seats.keys() == [ann] and seats[ann]["key"] == Net.seat_key({"client": ANN}) and seats[ann]["name"] == "Ann", "saves: the seats a save keeps: a key and a name for each friend's hero (%s)" % str(seats))
	t.check(not str(seats).contains(ANN), "saves: never the client id itself")
	var data := {"extra": {"seats": seats.merged({"h77": {"key": "short"}, "h78": "junk", 5: {"key": "x".repeat(64)}})}}
	t.check(Net.saved_seats(data).keys() == [ann], "saves: malformed seats are dropped")
	t.check(Net.saved_seats({}).is_empty() and Net.saved_seats({"extra": "junk"}).is_empty(), "saves: a save without seats (before 0.10.0) has none")
	# the list of saves (Host > Continue with friends), from a folder of its own
	var dir := "user://test_saves_t2/"
	DirAccess.make_dir_recursive_absolute(dir)
	for f in DirAccess.get_files_at(dir):
		DirAccess.remove_absolute(dir.path_join(f))
	t.check(SaveGame.list_saves(dir).is_empty(), "saves: an empty folder lists nothing")
	var wrote := SaveGame.write("t2a", {"seats": seats})
	DirAccess.rename_absolute(SaveGame.path_for("t2a"), dir.path_join("t2a.sav"))
	var junk := FileAccess.open(dir.path_join("broken.sav"), FileAccess.WRITE)
	junk.store_string("junk")
	junk.close()
	var list := SaveGame.list_saves(dir)
	t.check(wrote == "" and list.size() == 2, "saves: two files listed (%s)" % str(list.map(func(e): return e["slot"])))
	var good: Array = list.filter(func(e): return e["slot"] == "t2a")
	var bad: Array = list.filter(func(e): return e["slot"] == "broken")
	t.check(good.size() == 1 and good[0]["error"] == "" and good[0]["party"].size() == 3 and good[0]["friends"] == 1 and good[0]["level"] == 1,
		"saves: a save lists its party (3), the heroes friends may take back (1) and the level")
	t.check(good[0]["party"].map(func(p): return p["name"]) == ["Hal", "Ann", "Eve"] and good[0]["party"][1]["friend"] and not good[0]["party"][0]["friend"], "saves: the party in order, Ann marked a friend's")
	t.check(bad.size() == 1 and bad[0]["error"] != "" and bad[0]["party"].is_empty(), "saves: a broken file is listed with why")
	for f in DirAccess.get_files_at(dir):
		DirAccess.remove_absolute(dir.path_join(f))
	Net.leave()


static func _test_lobby_view(t: Node) -> void:
	Net.leave()
	var opts := LobbyScreen.default_options()
	t.check(opts == {"run_length": "standard", "difficulty": "standard"}, "lobby: the option slots default to standard (%s)" % str(opts))
	var cfg := ConfigFile.new()
	cfg.set_value("delve", "run_length", "long")
	cfg.set_value("delve", "difficulty", "nightmare")
	t.check(LobbyScreen.default_options(cfg) == {"run_length": "long", "difficulty": "standard"}, "lobby: [delve] in settings picks a slot's first value when it is a known id")
	t.check(LobbyScreen.option_ids("difficulty") == ["story", "standard", "grim", "custom"] and LobbyScreen.option_ids("run_length") == ["short", "standard", "long"],
		"lobby: run length short/standard/long, difficulty story/standard/grim/custom")
	var heroes := [{"name": "Hal", "hero": Character.suggested("fighter")}]
	Net.open_lobby(heroes, opts.merged({"world": "random", "gm": "offline", "away": "bot"}))
	t.check(Net.lobby_open and Net.away_mode == "bot" and Net.lobby_options["away"] == "bot", "lobby: open, the away rule taken from the options")
	t.check(Net.can_start() and Net.lobby_missing().is_empty(), "lobby: the host alone may start")
	t.check(Net.set_lobby_option("difficulty", "grim") and Net.lobby_options["difficulty"] == "grim", "lobby: the host picks a difficulty")
	t.check(not Net.set_lobby_option("difficulty", "nightmare") and not Net.set_lobby_option("cheats", "on") and not Net.set_lobby_option("away", "kick"),
		"lobby: unknown options and values are refused")
	t.check(Net.set_lobby_option("away", "pass") and Net.away_mode == "pass", "lobby: If a friend drops: their turns pass")
	Net._seats = {5: {"name": "Ann", "hero": Character.choice({"class": "wizard", "species": "dwarf"}), "ready": false, "claim": ""},
		6: {"name": "Bob", "hero": Character.suggested("cleric"), "ready": true, "claim": ""}}
	Net._seat_order = [5, 6]
	t.check(not Net.can_start() and Net.lobby_missing() == ["Ann"], "lobby: no start while Ann isn't ready")
	t.check(Net.party_size() == 3, "lobby: the party counts the host's heroes and the seats")
	var v := Net.lobby_view()
	t.check(v["seats"].map(func(s): return s["name"]) == ["Hal", "Ann", "Bob"] and v["seats"][0]["host"] and v["seats"][0]["ready"] and not v["seats"][1]["ready"],
		"lobby: the view: the host first (always ready), then the seats in order")
	t.check(v["options"]["difficulty"] == "grim" and v["resume"].is_empty(), "lobby: the view carries the options")
	var h1 := Net.lobby_hash(v)
	t.check(h1 == Net.lobby_hash(v.duplicate(true)) and h1.length() == 64, "lobby: the cards' hash is stable")
	Net._seats[5]["ready"] = true
	t.check(Net.can_start() and Net.lobby_hash(Net.lobby_view()) != h1, "lobby: everyone ready, the start is allowed; the hash follows the marks")
	var party := Net.lobby_party()
	t.check(party.map(func(p): return [p["name"], p["owner"]]) == [["Hal", 1], ["Ann", 5], ["Bob", 6]] and party[1]["choice"]["class"] == "wizard",
		"lobby: the party for the delve: the host's heroes, then each seat with its hero")
	GameState.new_game_with_party(3, party, "")
	t.check(GameState.player_order.map(func(id): return GameState.players[id]["name"]) == ["Hal", "Ann", "Bob"], "lobby: new_game_with_party() seats them in that order")
	Net.close_lobby()
	t.check(not Net.lobby_open and Net.lobby.is_empty(), "lobby: closed once the delve starts")
	Net.leave()


## A delve with Ann (peer 2) and Eve (peer 3), saved; the host continues it: Ann's seat claims
## her hero, Eve doesn't come, Cid is new.
static func _test_resume(t: Node) -> void:
	Net.leave()
	_fight(25)
	var ann := _hero_of(2)
	var eve := _hero_of(3)
	GameState.players[ann]["inventory"].append("a potion of healing")   # something to take back besides the start's kit
	Net._peer_keys = {2: Net.seat_key({"client": ANN}), 3: Net.seat_key({"client": MAL})}
	var data := {"state": GameState.to_save(), "extra": {"seats": Net.save_seats()}, "saved_at": "2026-12-26T10:00:00"}
	var ann_before: Dictionary = GameState.players[ann].duplicate(true)
	Net.leave()
	Net.open_lobby([], {"world": "", "gm": "offline", "away": "pass"}, data, "t2")
	t.check(Net.host_seats.map(func(h): return h["name"]) == ["Hal"], "resume: the host's own saved heroes are the host's seats")
	t.check(Net._claim_for(Net.seat_key({"client": ANN}), "Ann") == ann, "resume: Ann's install and name claims her saved hero")
	t.check(Net._claim_for(Net.seat_key({"client": "c3c3c3c3c3c3c3c3c3c3c3c3c3c3c3c3"}), "Ann") == Net.HELD, "resume: another install can't, even before Ann comes")
	t.check(Net._claim_for(Net.seat_key({"client": ANN}), "Cid") == "", "resume: a new name is a new hero")
	Net._seats = {8: {"name": "Ann", "hero": Character.suggested("rogue"), "ready": true, "claim": ann},
		9: {"name": "Cid", "hero": Character.suggested("cleric"), "ready": true, "claim": ""}}
	Net._seat_order = [8, 9]
	t.check(Net.party_size() == 4, "resume: the saved party (3) and Cid (%d)" % Net.party_size())
	var v := Net.lobby_view()
	t.check(v["seats"][1]["claim"]["id"] == ann and v["seats"][1]["hero"]["class"] == str(ann_before["class_id"]), "resume: Ann's card shows the hero she takes back, not the one she asked for")
	var claimed: Array = v["resume"]["party"].map(func(p): return [p["name"], p["claimed"]])
	t.check(claimed == [["Hal", "host"], ["Ann", "Ann"], ["Eve", ""]], "resume: the saved party and who came for whom (%s)" % str(claimed))
	t.check(Net.start_resumed() == "", "resume: the save loads")
	var a: Dictionary = GameState.players[ann]
	t.check(int(a["owner"]) == 8 and not a.has("away") and int(a["xp"]) == int(ann_before["xp"]) and a["inventory"] == ann_before["inventory"] and int(a["hp"]) == int(ann_before["hp"])
		and a.get("conditions", []) == ann_before.get("conditions", []), "resume: Ann takes back her hero (owner, XP, items, HP, conditions)")
	t.check(int(GameState.players[eve]["owner"]) == 0 and GameState.players[eve].get("away", false) and Net.hero_key(eve) == Net.seat_key({"client": MAL}),
		"resume: Eve's hero waits (nobody's, away), kept for Eve's install")
	t.check(int(GameState.players[GameState.player_order[0]]["owner"]) == 1, "resume: the host's hero is the host's")
	var cid: Array = GameState.player_order.filter(func(id): return GameState.players[id]["name"] == "Cid")
	t.check(cid.size() == 1 and int(GameState.players[cid[0]]["owner"]) == 9, "resume: Cid joins as a new hero")
	t.check(Net._claim_for(Net.seat_key({"client": MAL}), "Eve") == eve and Net._claim_for(Net.seat_key({"client": ANN}), "Eve") == Net.HELD,
		"resume: in the game, Eve can still come back for her hero, and only Eve")
	var rec: Dictionary = GameState.recording.duplicate(true)
	rec["final_hash"] = GameState.state_hash()
	t.check(rec["start"]["kind"] == "save" and Replay.run(rec)["matches"], "resume: the continued delve replays (a save start, seats and a join)")
	Net.leave()


static func _test_screen(t: Node) -> void:
	var s := LobbyScreen.new()
	t.add_child(s)
	var chat := s.find_child("chat_slot", true, false)
	t.check(chat is VBoxContainer and chat == s.chat_slot, "screen: a container named chat_slot for the chat panel")
	var view := {"seats": [
		{"name": "Hal", "hero": Character.suggested("fighter"), "ready": true, "host": true, "peer": 1, "claim": {}},
		{"name": "Ann", "hero": Character.choice({"class": "wizard", "species": "orc"}), "ready": true, "host": false, "peer": 5, "claim": {}},
		{"name": "Bob", "hero": Character.suggested("cleric"), "ready": false, "host": false, "peer": 6, "claim": {"id": "h2", "name": "Bob", "title": "Dwarf Cleric", "level": 3}}],
		"options": {"world": "", "run_length": "long", "difficulty": "grim", "gm": "offline", "away": "bot"}, "resume": {}, "host_name": "Hal"}
	s.show_lobby(view, true, 1)
	await t.get_tree().process_frame
	t.check(s.visible and s.seat_cards.size() == 3, "screen: a card per seat")
	t.check(s.seat_cards[0]["mark"].text.begins_with("Host") and s.seat_cards[1]["mark"].text.begins_with("Ready") and s.seat_cards[2]["mark"].text.begins_with("Not ready"),
		"screen: ready marks: Host, Ready, Not ready yet")
	t.check(s.seat_cards[1]["card"].title_line.text.begins_with("Orc Wizard"), "screen: the hero card shows the seat's hero (%s)" % s.seat_cards[1]["card"].title_line.text)
	t.check(s.seat_cards[2]["claim"].visible and s.seat_cards[2]["claim"].text.contains("Takes back Bob"), "screen: a seat that takes back a saved hero says so")
	t.check(s.start_button.visible and s.start_button.disabled and s.status_line.text.contains("Bob") and not s.ready_button.visible, "screen: host: Start waits for Bob")
	var opt: OptionButton = s.option_controls["difficulty"]["option"]
	t.check(opt.visible and str(opt.get_item_metadata(opt.selected)) == "grim" and s.option_controls["run_length"]["option"].get_item_metadata(s.option_controls["run_length"]["option"].selected) == "long",
		"screen: host: the options as picked")
	var got := []
	s.option_changed.connect(func(k, v): got.append([k, v]))
	opt.select(0)
	opt.item_selected.emit(0)
	t.check(got == [["difficulty", "story"]], "screen: picking an option asks for it (%s)" % str(got))
	view["seats"][2]["ready"] = true
	s.show_lobby(view, true, 1)
	t.check(not s.start_button.disabled and s.status_line.text.contains("Everyone is ready"), "screen: everyone ready: Start the delve")
	s.show_lobby(view, false, 5)
	t.check(s.ready_button.visible and s.ready_button.button_pressed and not s.start_button.visible, "screen: friend: Ready, pressed (Ann is ready)")
	t.check(not s.option_controls["difficulty"]["option"].visible and s.option_controls["difficulty"]["words"].text == "Grim" and s.option_controls["away"]["words"].text == "My game plays them",
		"screen: friend: the host's choices in words")
	t.check(s.heading.text == "Hal's table" and s.seat_cards[1]["mark"].text.contains("you"), "screen: friend: whose table, and which seat is ours")
	var readies := []
	s.ready_changed.connect(func(on): readies.append(on))
	s.ready_button.button_pressed = false
	s.ready_button.pressed.emit()
	t.check(readies == [false], "screen: friend: Ready toggles (%s)" % str(readies))
	view["resume"] = {"slot": "autosave", "level": 2, "world": "", "saved_at": "2026-12-26T10:00:00", "party": [{"id": "h1", "name": "Hal", "title": "Human Fighter", "level": 3, "claimed": "host"},
		{"id": "h2", "name": "Bob", "title": "Dwarf Cleric", "level": 3, "claimed": "Bob"}, {"id": "h3", "name": "Eve", "title": "Elf Rogue", "level": 2, "claimed": ""}]}
	view["seats"][1]["hero"] = {"class": "dragon", "looks": {"skin": "neon"}}   # untrusted: clamped
	s.show_lobby(view, false, 5)
	t.check(s.resume_card.visible and s.resume_box.get_child_count() >= 5, "screen: continuing a save: its party and who came back")
	t.check(s.seat_cards[1]["card"].name_label.text == "Ann", "screen: a broken hero in a view still shows (clamped)")
	t.check(s.seat_cards.size() == 4 and s.seat_cards[3]["mark"].text.begins_with("Waiting") and s.seat_cards[3]["card"].modulate.a < 1.0,
		"screen: a saved hero whose friend hasn't come: a dim card, waiting")
	view["seats"] = view["seats"].slice(0, 1)
	view["resume"] = {}
	s.show_lobby(view, true, 1)
	t.check(s.seat_cards.size() == 1 and not s.start_button.disabled and s.status_line.text.contains("No friends"), "screen: alone at the table: start alone")
	s.close()
	t.check(not s.visible, "screen: closes")
	s.queue_free()


static func _test_title_saves(t: Node) -> void:
	var cfg := Settings.load_config()
	var title := TitleScreen.new(cfg)
	t.add_child(title)
	var dir := "user://test_saves_t2b/"
	DirAccess.make_dir_recursive_absolute(dir)
	for f in DirAccess.get_files_at(dir):
		DirAccess.remove_absolute(dir.path_join(f))
	title.saves_dir = dir
	title.show_sub("host")
	t.check(not title.saves_card.visible, "title: no saves, no Continue with friends")
	GameState.new_game(9, ["Hal"], 1)
	GameState.add_player("Ann", 2)
	Net._peer_keys = {2: Net.seat_key({"client": ANN})}
	SaveGame.write("t2b", {"seats": Net.save_seats()})
	DirAccess.rename_absolute(SaveGame.path_for("t2b"), dir.path_join("autosave.sav"))
	title.show_sub("host")
	await t.get_tree().process_frame
	t.check(title.saves_card.visible and title.save_cards.has("autosave") and title.save_slot == "autosave", "title: Host > Continue with friends lists the save, picked")
	var c: ChoiceCard = title.save_cards["autosave"]
	t.check(c.title_label.text.begins_with("Autosave") and c.lines[0].text.contains("Hal") and c.lines[0].text.contains("Ann") and c.lines[1].text.contains("1 hero for friends"),
		"title: each save with its party and the heroes friends may take back (%s / %s)" % [c.title_label.text, c.lines[0].text])
	var got := []
	title.host_continue_requested.connect(func(slot): got.append(slot))
	title.continue_friends_button.pressed.emit()
	t.check(got == ["autosave"], "title: Continue with friends opens the table for it")
	title.show_sub("play")
	t.check(not title.saves_card.visible, "title: only on the Host page")
	for f in DirAccess.get_files_at(dir):
		DirAccess.remove_absolute(dir.path_join(f))
	title.queue_free()
	Net.leave()
