class_name UiShots
extends RefCounted
## `-- --ui-shots=DIR [--ui-scale=S]` (debug builds, needs a window): opens every screen
## in turn and saves a picture of each to DIR, then quits. For judging the layout at a
## window size (Godot's own `--resolution 1920x1080`) and UI scale without clicking
## through by hand. Nothing is saved to settings. docs/DEBUG.md.
##   title, play, host, join, creator (hand-picked hero: point buy), creator-bottom,
##   play-custom (the hero card after Done), settings, settings-display (sound, display and hints),
##   settings-bottom, credits, credits-bottom (the engine's components), game (hint showing), combat,
##   pause, pause-leave (the confirm), title-after-leave, hosting (4 heroes; on --port or
##   24860), hosting-leave


static func run(main: Node, dir: String, scale: float) -> void:
	main.save_choices = false
	DirAccess.make_dir_recursive_absolute(dir)
	if scale > 0:
		main.ui_scale = scale
		main._apply_ui_scale()
	var tree: SceneTree = main.get_tree()
	var shot := func(name: String) -> void:
		await tree.create_timer(0.35).timeout
		await RenderingServer.frame_post_draw
		var path := dir.path_join(name + ".png")
		main.get_viewport().get_texture().get_image().save_png(path)
		print("UISHOT %s" % path)
	main.title.show_main()
	await shot.call("title")
	for mode in ["play", "host", "join"]:
		main.title.show_sub(mode)
		if mode == "join":
			main.title.add_lan_game({"address": "192.168.1.20", "name": "Ann", "players": 2, "max": 6})
			main.title.add_lan_game({"address": "192.168.1.31:24600", "name": "Bartholomew the Unready", "players": 5, "max": 6})
		await shot.call(mode)
	# character creation by hand: a point-buy Human Fighter with kit B, then its skills
	main.title.show_sub("play")
	main.title.select_choice({"class": "fighter", "species": "human", "background": "soldier"})
	main.title.open_creator()
	var c: HeroCreator = main.title.creator
	c.method_option.select(2)
	c._on_method()
	c._on_score("str", 13)
	c._on_score("dex", 15)
	c.skill_checks["perception"].button_pressed = true
	c.equipment_option.select(1)
	c._changed()
	await shot.call("creator")
	c.scroll.scroll_vertical = 100000
	await shot.call("creator-bottom")
	c._done()
	await shot.call("play-custom")
	main.title.select_choice(Character.suggested("fighter"))
	main.title.show_main()
	main._open_settings(false)
	await shot.call("settings")
	main.settings_screen.scroll.ensure_control_visible(main.settings_screen.reduce_motion_check)
	await shot.call("settings-display")
	main.settings_screen.scroll.scroll_vertical = 100000
	await shot.call("settings-bottom")
	main.settings_screen.close()
	main._open_credits(false)
	await shot.call("credits")
	main.credits_screen.scroll.scroll_vertical = 100000
	await shot.call("credits-bottom")
	main.credits_screen.close()
	# a game, with a fresh set of hints (in memory only)
	main.hints.reset()
	main.seed_edit.text = "4242"
	main.heroes_spin.value = 3
	main.provider_option.select(0)
	main._start_local()
	await shot.call("game")
	for i in 6:
		main._smoke_press(KEY_D if i % 2 == 0 else KEY_S)
		await tree.process_frame
	if main.debug:
		main.debug.run("/spawn goblin 2")
	var until := Time.get_ticks_msec() + 3000
	while GameState.mode != "combat" and Time.get_ticks_msec() < until:
		await tree.process_frame
	# wait (a little) for the first roll, so the picture shows the dice roller too
	until = Time.get_ticks_msec() + 3000
	while main.dice_roller and not main.dice_roller.showing() and Time.get_ticks_msec() < until:
		await tree.process_frame
	await shot.call("combat")
	main._open_pause()
	await shot.call("pause")
	main.pause_menu._on_leave()
	await shot.call("pause-leave")
	main.pause_menu._cancel_confirm()
	main._close_pause()
	main._leave_game()
	await shot.call("title-after-leave")
	# hosting (on a test port, away from the game's own 24565): the hosting line and its leave confirm
	if main.port_override == 0:
		main.port_override = 24860
	main.heroes_spin.value = 4
	main._host_lan()
	if Net.is_hosting():
		await shot.call("hosting")
		main._open_pause()
		main.pause_menu._on_leave()
		await shot.call("hosting-leave")
		main._leave_game()
	tree.quit(0)
