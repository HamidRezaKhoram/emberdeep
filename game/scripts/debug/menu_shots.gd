class_name MenuShots
extends RefCounted
## The 0.9.0 T4 pictures for `--ui-shots` (docs/DEBUG.md; `--ui-shots-only=menus` takes just
## these): play-card (the play page: the hero card with a hand-picked Goliath and the world
## cards), host-card (the same for hosting), creator-steps-<n>-<step> (the stepped hero creator,
## one picture per step, a Human Wizard so every step shows), settings-sections-<id> (each
## section of Settings), sheet-fit (a level 5 Cleric's sheet with two conditions and potions,
## all of it without scrolling) and pause-menu (the Esc menu in the new style).

const LOOKS := {"skin": "stone_slate", "hair": "red", "hair_style": "braid", "beard": "long_braid", "mark": "woad", "cloak": "player", "height": "tall"}


static func run(main: Node, shot: Callable) -> void:
	var tree: SceneTree = main.get_tree()
	var title: TitleScreen = main.title
	title.visible = true
	title.name_edit.text = "Brakka"
	title.select_choice({"class": "fighter", "species": "goliath", "background": "soldier", "looks": LOOKS, "method": "pointbuy",
		"scores": {"str": 15, "dex": 12, "con": 15, "int": 8, "wis": 12, "cha": 8}})
	title.select_world("saltmill")
	title.show_sub("play")
	await shot.call("play-card")
	title.show_sub("host")
	await shot.call("host-card")
	# the creator, step by step: a Human Wizard (spells, Skilled) on point buy
	title.show_sub("play")
	title.select_choice({"class": "wizard", "species": "human", "background": "sage", "looks": {}})
	title.open_creator()
	var c: HeroCreator = title.creator
	c.set_method("pointbuy")
	c._step_score("wis", -1)
	c._step_score("con", 1)
	for i in HeroCreator.STEPS.size():
		c.show_step(i)
		await tree.process_frame
		await shot.call("creator-steps-%d-%s" % [i + 1, HeroCreator.STEPS[i][0]])
	c.close()
	title.looks = {}
	title.select_choice(Character.suggested("fighter"))
	title.name_edit.text = str(main.cfg.get_value("player", "name", "Friend"))
	title.select_world("random")
	title.show_main()
	# settings, a picture per section
	main._open_settings(false)
	var st: SettingsScreen = main.settings_screen
	for pair in SettingsScreen.SECTIONS:
		st.show_section(pair[0])
		await shot.call("settings-sections-%s" % pair[0])
	st.show_section("gm", false)
	st.close()


## sheet-fit and pause-menu, in a game: a level 5 Cleric (Divine Spark, spells), poisoned and
## prone, with potions, the sheet as it fits 1280x720 at scale 1 without scrolling.
static func run_game(main: Node, shot: Callable) -> void:
	var tree: SceneTree = main.get_tree()
	var me := ""
	for id in GameState.player_order:
		if str(GameState.players[id].get("class_id", "")) == "cleric":
			me = str(id)
	if me == "":
		me = str(main._acting_id())
	var h: Dictionary = GameState.players[me]
	while int(h.get("level", 1)) < 5:
		h["xp"] = Character.xp_for_level(int(h["level"]) + 1)
		Character.level_up(h)
	h["xp"] = int(h["xp"]) + 1200
	if GameState.debug_enabled:
		for id in ["poisoned", "prone"]:
			GameState.handle_intent(1, {"type": "debug", "op": "condition", "actor": me, "target": me, "id": id, "on": true, "until": "rounds", "rounds": 3})
	main._open_sheet(me)
	for i in 3:
		await tree.process_frame
	await shot.call("sheet-fit")
	main.sheet.close()
	if GameState.debug_enabled:
		for id in ["poisoned", "prone"]:
			GameState.handle_intent(1, {"type": "debug", "op": "condition", "actor": me, "target": me, "id": id, "on": false})
	main._open_pause()
	await shot.call("pause-menu")
	main._close_pause()
