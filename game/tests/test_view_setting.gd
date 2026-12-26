class_name ViewSettingTests
extends RefCounted
## 0.13.0 T6: Settings > Display > View (scripts/ui/view_setting.gd) and main.gd's live switch.
## The value's spellings and default; the row in Settings > Display, its line, its options and
## the 2.5D one disabled while this build has no 2.5D board; the choice written to the
## ConfigFile as [ui] view and read back after a save; `--view=`; main.gd's apply_view()
## switching a running game both ways (2.5D and back) through the Settings screen, with the
## fight, spells and pings glue following, the 3D nodes in the tree while it shows and none left
## (in the tree or orphaned) after switching back; and the view never in the recorded inputs,
## the state hash, a snapshot or a hello. Where scripts/view3d/board_3d.gd is missing (before
## T1 merges) the 2.5D side runs against tests/stub_board_3d_t6.gd (a STUB, marked so), and
## with the real board present against it. Run from test_main.gd: await ViewSettingTests.run(self).

const STUB := "res://tests/stub_board_3d_t6.gd"


static func run(t: Node) -> void:
	_test_values(t)
	await _test_settings_row(t)
	await _test_live_switch(t)


## The 2.5D board's script the tests use: the real one when this build has it, else the STUB.
static func board_3d_for_tests() -> String:
	return ViewSetting.BOARD_3D_PATH if ResourceLoader.exists(ViewSetting.BOARD_3D_PATH) else STUB


static func _test_values(t: Node) -> void:
	t.check(ViewSetting.normalised("2.5D") == "2.5d" and ViewSetting.normalised("top-down") == "top_down" and ViewSetting.normalised("Top_Down") == "top_down"
		and ViewSetting.normalised("sideways") == "" and ViewSetting.normalised(null) == "", "view setting: the values' spellings (2.5d, top_down; anything else is none)")
	var cfg := ConfigFile.new()
	t.check(ViewSetting.from_cfg(cfg) == ViewSetting.DEFAULT, "view setting: no [ui] view in settings.cfg is the default (%s)" % ViewSetting.DEFAULT)
	cfg.set_value("ui", "view", "nonsense")
	t.check(ViewSetting.from_cfg(cfg) == ViewSetting.DEFAULT, "view setting: an unknown [ui] view is the default")
	cfg.set_value("ui", "view", "2.5d")
	t.check(ViewSetting.from_cfg(cfg) == "2.5d", "view setting: [ui] view = \"2.5d\" reads as 2.5D")
	t.check(ViewSetting.from_args(PackedStringArray(["--seed=4", "--view=top_down"])) == "top_down" and ViewSetting.from_args(PackedStringArray(["--view=2.5d"])) == "2.5d"
		and ViewSetting.from_args(PackedStringArray(["--play"])) == "", "view setting: --view=top_down|2.5d on the command line, none without it")
	var saved := ViewSetting.board_3d_path
	ViewSetting.board_3d_path = "res://scripts/view3d/no_such_board.gd"
	t.check(not ViewSetting.available("2.5d") and ViewSetting.available("top_down") and ViewSetting.usable("2.5d") == "top_down",
		"view setting: without a 2.5D board in the build, 2.5D falls back to top-down")
	ViewSetting.board_3d_path = STUB
	t.check(ViewSetting.available("2.5d") and ViewSetting.usable("2.5d") == "2.5d", "view setting: with a 2.5D board, 2.5D is offered")
	var b := ViewSetting.new_board("2.5d")
	var flat := ViewSetting.new_board("top_down")
	t.check(ViewSetting.view_of(b) == "2.5d" and ViewSetting.view_of(flat) == "top_down", "view setting: new_board() makes the board of each view")
	b.free()
	flat.free()
	ViewSetting.board_3d_path = saved
	t.check(ViewSetting.BOARD_3D_PATH == "res://scripts/view3d/board_3d.gd" and ViewSetting.BOARD_3D_PATH == ViewSetting.board_3d_path,
		"view setting: the game looks for the 2.5D board at scripts/view3d/board_3d.gd (view-contract)")


## Settings > Display > View: a row with its one line; picking writes [ui] view and a save
## keeps it; the 2.5D item is disabled when the build has no 2.5D board.
static func _test_settings_row(t: Node) -> void:
	var saved := ViewSetting.board_3d_path
	var saved_active := ViewSetting.active
	ViewSetting.active = ""
	var cfg := Settings.load_config("user://test_view_missing.cfg")
	var st := SettingsScreen.new(cfg)
	t.add_child(st)
	st.open(false)
	await t._settle()
	st.show_section("display")
	var opt: OptionButton = st.view.option
	t.check(opt != null and opt.is_visible_in_tree() and opt.item_count == 2 and opt.get_item_text(0) == "2.5D" and opt.get_item_text(1) == "Top-down",
		"view setting: Settings > Display shows View with 2.5D and Top-down")
	t.check(st.view.line != null and st.view.line.text != "" and st.descriptions.has(st.view.line) and st.pages["display"].get_child(1) == opt.get_parent() and (opt.get_parent().get_child(0) as Label).text == "View",
		"view setting: the View row has its one-line description and is the Display page's first row")
	t.check(str(opt.get_item_metadata(opt.selected)) == ViewSetting.usable(ViewSetting.DEFAULT), "view setting: a new settings file shows the default view")
	ViewSetting.board_3d_path = "res://scripts/view3d/no_such_board.gd"
	st.view.load_values(cfg)
	t.check(opt.is_item_disabled(0) and not opt.is_item_disabled(1) and st.view.line.text == ViewSetting.LINE_NO_3D,
		"view setting: without a 2.5D board the 2.5D item is disabled and the line says it isn't in this build")
	ViewSetting.board_3d_path = STUB
	st.view.load_values(cfg)
	t.check(not opt.is_item_disabled(0) and st.view.line.text == ViewSetting.LINE, "view setting: with a 2.5D board both items can be picked")
	var heard := []
	st.changed.connect(func(s: String, k: String): heard.append([s, k]))
	opt.select(0)
	opt.item_selected.emit(0)
	t.check(str(cfg.get_value("ui", "view", "")) == "2.5d" and heard.has(["ui", "view"]), "view setting: picking 2.5D writes [ui] view = \"2.5d\" and tells main.gd")
	var path := "user://test_view.cfg"
	Settings.save_config(cfg, path)
	var back := Settings.load_config(path)
	t.check(ViewSetting.from_cfg(back) == "2.5d", "view setting: the pick survives a save and a load of settings.cfg")
	opt.select(1)
	opt.item_selected.emit(1)
	Settings.save_config(cfg, path)
	t.check(ViewSetting.from_cfg(Settings.load_config(path)) == "top_down", "view setting: picking Top-down writes [ui] view = \"top_down\"")
	DirAccess.remove_absolute(path)
	st.queue_free()
	ViewSetting.board_3d_path = saved
	ViewSetting.active = saved_active
	await t._settle()


## main.gd switches a running game both ways from the Settings screen; nothing leaks and
## nothing about the view reaches the rules, the recording, a snapshot or a hello.
static func _test_live_switch(t: Node) -> void:
	var saved := ViewSetting.board_3d_path
	ViewSetting.board_3d_path = board_3d_for_tests()
	var main: Node = load("res://scenes/main.tscn").instantiate()
	main.set("save_choices", false)   # never touch the player's settings.cfg
	t.add_child(main)
	await t._settle()
	t.check(ViewSetting.view_of(main.board) == "top_down", "view switch: a test's main starts top-down whatever settings.cfg says")
	var was_view = main.cfg.get_value("ui", "view") if main.cfg.has_section_key("ui", "view") else null
	main.seed_edit.text = "4242"
	main.heroes_spin.value = 2
	main._start_local()
	await t._settle()
	Net.send_intent({"type": "search", "actor": GameState.player_order[0]})   # an input, so the recording has one
	await t._settle()
	var inputs: int = GameState.recording.get("inputs", []).size()
	var hash_before := GameState.state_hash()
	var rec_before := var_to_str(GameState.recording)
	var tree: SceneTree = t.get_tree()
	var nodes0 := tree.get_node_count()
	var orphans0 := int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	var st: SettingsScreen = main.settings_screen
	main._open_settings(true)
	await t._settle()
	st.show_section("display")
	var opt: OptionButton = st.view.option
	var counts: Array = []
	var ok_3d := true
	var ok_back := true
	for round in 3:   # the first trip warms up: the top-down board it brings back pools a torch per hero of this game only
		opt.select(0)
		opt.item_selected.emit(0)   # 2.5D
		await t._settle()
		var b: BoardView = main.board
		var has_3d := false
		for n in b.find_children("*", "Node3D", true, false):
			has_3d = true
			break
		ok_3d = ok_3d and ViewSetting.view_of(b) == "2.5d" and has_3d and b.is_inside_tree() and main.fight.board == b and main.spells.board == b \
			and main.table.pings.get_parent() != null and b.is_ancestor_of(main.table.pings) and ViewSetting.active == "2.5d" and BoardView.conformance(b).is_empty()
		var gone: WeakRef = weakref(b)
		b = null
		opt.select(1)
		opt.item_selected.emit(1)   # back to top-down
		await t._settle()
		# the pings must survive the 2.5D board (it keeps them in a child node: set_board moves them)
		ok_back = ok_back and is_instance_valid(main.table.pings) and ViewSetting.view_of(main.board) == "top_down" and main.fight.board == main.board and main.table.pings.get_parent() == main.board \
			and gone.get_ref() == null and ViewSetting.active == "top_down"
		counts.append(tree.get_node_count())
	t.check(ok_3d, "view switch: picking 2.5D in Settings puts a 2.5D board (%s) in the running game, the fight and spells glue and the pings on it" % ViewSetting.board_3d_path.get_file())
	t.check(ok_back, "view switch: picking Top-down puts the top-down map back, the pings on it (they outlive the 2.5D board), and frees the 2.5D board")
	var orphans1 := int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	t.check(counts[1] == counts[0] and counts[2] == counts[0] and absi(counts[0] - nodes0) <= GameData.balance.max_party and orphans1 <= orphans0,
		"view switch: no node leaks across two round trips after the first (tree %d -> %s, orphans %d -> %d)" % [nodes0, str(counts), orphans0, orphans1])
	t.check(GameState.recording.get("inputs", []).size() == inputs and GameState.state_hash() == hash_before and var_to_str(GameState.recording) == rec_before,
		"view switch: switching records no input and changes no state (%d inputs, the hash and the recording the same)" % inputs)
	var snap := var_to_str(GameState.to_snapshot(true, -1))
	var hello := var_to_str(main._my_choice())
	t.check(not _mentions_view(GameState.to_snapshot(true, -1)) and not _mentions_view(GameState.recording) and not _mentions_view(main._my_choice())
		and not ("2.5d" in snap) and not ("2.5d" in hello) and not ("top_down" in snap) and not ("top_down" in hello),
		"view switch: the view is in no snapshot, recording or hello (local only)")
	st.close()
	# --view= at start (shots, bots, tests): this run only, nothing written to settings.cfg
	main.cfg.erase_section_key("ui", "view")
	var args: PackedStringArray = main._apply_view_args(PackedStringArray(["--view=2.5d", "--seed=4"]))
	await t._settle()
	var flag_3d := ViewSetting.view_of(main.board) == "2.5d" and args.has("--seed=4")
	main._apply_view_args(PackedStringArray(["--view=top_down"]))
	await t._settle()
	t.check(flag_3d and ViewSetting.view_of(main.board) == "top_down" and is_instance_valid(main.table.pings) and not main.cfg.has_section_key("ui", "view"),
		"view switch: --view=2.5d and --view=top_down pick the board for the run and write nothing to the settings")
	if was_view == null:
		main.cfg.erase_section_key("ui", "view")
	else:
		main.cfg.set_value("ui", "view", was_view)
	main._leave_game()
	main.queue_free()
	ViewSetting.board_3d_path = saved
	ViewSetting.active = ""
	await t._settle()


## True when any dictionary key under `v` is "view" (the setting's name).
static func _mentions_view(v: Variant) -> bool:
	if v is Dictionary:
		for k in v:
			if str(k) == "view" or _mentions_view(v[k]):
				return true
	elif v is Array:
		for x in v:
			if _mentions_view(x):
				return true
	return false
