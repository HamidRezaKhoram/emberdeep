class_name LobbyShots
extends RefCounted
## The 0.10.0 T2 pictures for `--ui-shots` (docs/DEBUG.md; `--ui-shots-only=lobby` takes just
## these): host-continue (Host for friends > Continue with friends: two saved delves with their
## parties, in a folder of their own), lobby (the host's table on --port or 24861 with two
## headless bot friends: Ann, an Orc, marks herself ready, Bob doesn't), lobby-friend (the same
## table as Ann sees it), lobby-resume (the table for a saved delve: who has come back for whom).
## The bot friends are started for the shot and stopped after it; if they can't join within
## 30 s the picture shows the table without them and the LOBBYSHOT line says so.

const ANN_LOOKS := '{"skin":"orc_moss","hair":"ember","hair_style":"braid","beard":"short","mark":"woad","cloak":"teal","height":"tall"}'
const DIR := "user://uishots_saves/"


static func run(main: Node, shot: Callable) -> void:
	var tree: SceneTree = main.get_tree()
	_make_saves()
	var title: TitleScreen = main.title
	title.saves_dir = DIR
	title.visible = true
	title.show_sub("host")
	await tree.process_frame
	await tree.process_frame
	title.scroll.ensure_control_visible(title.continue_friends_button)
	await shot.call("host-continue")
	# the table, with two bot friends
	if main.port_override == 0:
		main.port_override = 24861
	var port: int = main.port_override
	main.heroes_spin.value = 1
	main._open_table()
	if not Net.is_hosting():
		print("LOBBYSHOT error=could not host on %d" % port)
		title.saves_dir = SaveGame.DIR
		return
	var pids: Array = []
	for f in [["Ann", ["--species=orc", "--class=rogue", "--looks=" + ANN_LOOKS, "--ready-after=1"]], ["Bob", ["--class=wizard", "--species=dwarf"]]]:
		var args: Array = ["--headless", "--path", ProjectSettings.globalize_path("res://"), "--", "--join=127.0.0.1:%d" % port, "--name=%s" % f[0], "--bot=10"] + f[1]
		var pid := OS.create_process(OS.get_executable_path(), PackedStringArray(args))
		if pid > 0:
			pids.append(pid)
	var until := Time.get_ticks_msec() + 30000
	while (Net._seat_order.size() < 2 or Net.lobby_missing().size() > 1) and Time.get_ticks_msec() < until:
		await tree.create_timer(0.25).timeout
	print("LOBBYSHOT friends=%d ready=%d" % [Net._seat_order.size(), Net._seat_order.size() - Net.lobby_missing().size()])
	Chatter.say("Pull up a chair. We start once Bob is ready.")   # 0.10.0 integration: the table talk card (T3's chat)
	await tree.create_timer(0.2).timeout
	await shot.call("lobby")
	var ann := 0
	for p in Net._seat_order:
		if str(Net._seats[p]["name"]) == "Ann":
			ann = p
	if ann != 0:   # what Ann's screen shows: the same view, as a friend
		main.lobby_screen.set_address("")
		main.lobby_screen.show_lobby(Net.lobby_view(), false, ann)
		await shot.call("lobby-friend")
	for pid in pids:
		OS.kill(pid)
	main._leave_lobby()
	# the table for a saved delve: the host's heroes, who has come back, who is awaited
	main.title.saves_dir = DIR
	main._open_table("uishots-b")
	if Net.is_hosting():
		await shot.call("lobby-resume")
		main._leave_lobby()
	for f in DirAccess.get_files_at(DIR):
		DirAccess.remove_absolute(DIR.path_join(f))
	title.saves_dir = SaveGame.DIR
	main.port_override = 0 if port == 24861 else port


## Two saves in DIR: a delve with three friends on the first level, and a deeper one with two
## (keys for made-up installs, so friends would come back for them).
static func _make_saves() -> void:
	DirAccess.make_dir_recursive_absolute(DIR)
	var keys := {}
	GameState.run_options = {"run_length": "standard"}   # saves of 0.10.0 delves: the lobby shows their run length
	GameState.new_game(4242, ["Mara"], 1, [Character.suggested("cleric")], "saltmill")
	for f in [["Ann", 2, {"class": "rogue", "species": "orc"}], ["Bob", 3, {"class": "wizard", "species": "dwarf"}], ["Cid", 4, {"class": "fighter", "species": "goliath"}]]:
		GameState.add_player(f[0], f[1], f[2])
		keys[f[1]] = ("%064x" % f[1]).left(64)
	Net._peer_keys = keys
	SaveGame.write("uishots-a", {"seats": Net.save_seats()})
	GameState.run_options = {"run_length": "long"}
	GameState.difficulty_choice = "story"
	GameState.new_game(77, ["Mara", "Companion 2"], 1, [Character.suggested("cleric"), Character.suggested("fighter")], "")
	for f in [["Ann", 2, {"class": "rogue", "species": "orc"}], ["Bob", 3, {"class": "wizard", "species": "dwarf"}]]:
		GameState.add_player(f[0], f[1], f[2])
	SaveGame.write("uishots-b", {"seats": Net.save_seats()})
	Net._peer_keys = {}
	for slot in ["uishots-a", "uishots-b"]:
		DirAccess.rename_absolute(SaveGame.path_for(slot), DIR.path_join(slot + SaveGame.EXT))
