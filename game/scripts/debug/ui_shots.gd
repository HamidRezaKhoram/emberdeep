class_name UiShots
extends RefCounted
## `-- --ui-shots=DIR [--ui-scale=S]` (debug builds, needs a window): opens every screen
## in turn and saves a picture of each to DIR, then quits. For judging the layout at a
## window size (Godot's own `--resolution 1920x1080`) and UI scale without clicking
## through by hand. Nothing is saved to settings. docs/DEBUG.md. In either view: `--view=top_down|2.5d`
## (0.13.0; scripts/view-shots.sh takes both, and a 2.5D run in a build without the 2.5D board
## takes none: main.gd prints `VIEWSHOTS skipped`).
##   title, play, host, join, creator (hand-picked hero: point buy), creator-bottom,
##   play-custom (the hero card after Done), settings, settings-display (sound, display and hints),
##   settings-bottom, credits, credits-bottom (the engine's components), game (hint showing),
##   mouse-path (a hovered path and its tooltip), sheet, sheet-bottom, doors (the start room's
##   doors locked, trapped and secret, and stairs: /doors), mouse-doors (a hovered locked door),
##   combat, mouse-foe (a hovered creature), mouse-combat-path (moves left in a fight),
##   turnbar, odds-melee, odds-ranged, dice-sum, bloodied, confirm (scripts/debug/fight_shots.gd),
##   pause, pause-leave (the confirm), title-after-leave, hosting (4 heroes; on --port or
##   24860), hosting-leave; controls: settings-colours, settings-controls, rebind (the rebinding screen),
##   rebind-capture, rebind-conflict, rebind-pad (Xbox pictures), glyphs-pad (the game as a
##   PlayStation pad shows it), palette-cb (the game in the deuteranopia colour set);
##   0.8.0 T1: conditions-live (status icons in a real fight, a hovered creature's conditions and
##   their rules in the tooltip), sheet-conditions (the sheet's saves and conditions)
##   0.8.0 T4 (scripts/debug/spell_shots.gd): spellbar, radial, aoe-cone, aoe-allies, aoe-line,
##   cast-creature, cover, conditions, examine, examine-hero, sheet-spells, long-rest
##   (`--ui-shots-only=spells`: just these)
##   0.9.0 T3 (scripts/debug/intent_shots.gd): intents (the foes' intent icons and a short
##   tooltip), tooltip-keyword (the long tooltip, its keywords and their rules)
##   (`--ui-shots-only=intents`: just these)
##   0.9.0 T2 (scripts/debug/hud_shots.gd): hud-explore, hud-combat, actionbar, actionbar-pad,
##   story-folded (`--ui-shots-only=hud`: just these)
##   0.10.0 T3 (scripts/debug/chat_shots.gd): chat, pings, spectate (`--ui-shots-only=chat`: just these)
##   0.9.0 T4 (scripts/debug/menu_shots.gd): play-card, host-card, creator-steps-<n>-<step> (one
##   per step), settings-sections-<id> (one per section), sheet-fit, pause-menu
##   (`--ui-shots-only=menus`: just these)
##   0.9.0 T5 (scripts/debug/looks_shots.gd): creator-looks, party-looks, looks-gallery,
##   sheet-looks (`--ui-shots-only=looks`: just these)
##   0.10.0 T2 (scripts/debug/lobby_shots.gd): host-continue, lobby (two bot friends, ready marks),
##   lobby-friend, lobby-resume (`--ui-shots-only=lobby`: just these)
##   0.8.1 T1 (the performance overlay, perf_shots()): perf-compact (Show FPS's corner readout
##   over the game), perf-full (F1's full step), perf-net (the full step while hosting, with two
##   headless bot friends started for it; if they can't join in 30 s, a faked net section,
##   and the line says so)
##   0.10.0 T1 (scripts/debug/run_shots.gd): omens, end-win, end-wipe (`--ui-shots-only=run`)
##   0.11.0 T3 (scripts/debug/shop_shots.gd): peddler, shop, inventory, item-card (`--ui-shots-only=shop`)
##   0.11.0 T4 (scripts/debug/loot_shots.gd): starting-items, starting-log, loot-new (`--ui-shots-only=loot`)


static func run(main: Node, dir: String, scale: float) -> void:
	main.save_choices = false
	DirAccess.make_dir_recursive_absolute(dir)
	print("UISHOTS view=%s" % ViewSetting.view_of(main.board))   # 0.13.0 T6: --view=top_down|2.5d picks the board (scripts/view-shots.sh)
	for arg in OS.get_cmdline_user_args():   # --ui-font=atkinson|opensans: the shots in that UI font (0.9.0 T1)
		if arg.begins_with("--ui-font="):
			main.cfg.set_value("ui", "font", arg.trim_prefix("--ui-font="))   # in memory only: nothing is saved
			main._apply_ui_scale()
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
	if "--ui-shots-only=menus" in OS.get_cmdline_user_args():   # only play-card ... pause-menu (MenuShots, 0.9.0 T4)
		await MenuShots.run(main, shot)
		main.seed_edit.text = "4242"
		main.heroes_spin.value = 3
		main.provider_option.select(0)
		main._start_local()
		await tree.create_timer(0.5).timeout
		await MenuShots.run_game(main, shot)
		tree.quit(0)
		return
	if "--ui-shots-only=lobby" in OS.get_cmdline_user_args():   # only host-continue ... lobby-resume (LobbyShots, 0.10.0 T2)
		await LobbyShots.run(main, shot)
		tree.quit(0)
		return
	if "--ui-shots-only=looks" in OS.get_cmdline_user_args():   # only creator-looks ... sheet-looks (LooksShots, 0.9.0 T5)
		await LooksShots.run(main, shot)
		tree.quit(0)
		return
	if "--ui-shots-only=chat" in OS.get_cmdline_user_args():   # only chat, pings, spectate (ChatShots, 0.10.0 T3)
		await ChatShots.run(main, shot)
		tree.quit(0)
		return
	if "--ui-shots-only=hud" in OS.get_cmdline_user_args():   # only hud-explore ... story-folded (HudShots, 0.9.0 T2)
		await HudShots.run(main, shot)
		tree.quit(0)
		return
	if "--ui-shots-only=spells" in OS.get_cmdline_user_args():   # only spellbar ... examine-hero (SpellShots)
		main.seed_edit.text = "4242"
		main.provider_option.select(0)
		main._start_local()
		await tree.create_timer(0.5).timeout
		await SpellShots.run(main, shot)
		tree.quit(0)
		return
	if "--ui-shots-only=shop" in OS.get_cmdline_user_args():   # only peddler, shop, inventory, item-card (ShopShots, 0.11.0 T3)
		await ShopShots.run(main, shot)
		tree.quit(0)
		return
	if "--ui-shots-only=loot" in OS.get_cmdline_user_args():   # only starting-items, starting-log, loot-new (LootShots, 0.11.0 T4)
		await LootShots.run(main, shot)
		tree.quit(0)
		return
	if "--ui-shots-only=run" in OS.get_cmdline_user_args():   # only omens, end-win, end-wipe (RunShots, 0.10.0 T1)
		await RunShots.run(main, shot)
		tree.quit(0)
		return
	if "--ui-shots-only=parley" in OS.get_cmdline_user_args():   # only parley-tooltip, parley-tooltip-long (ParleyShots, 0.10.0 T4)
		main.seed_edit.text = "4242"
		main.provider_option.select(0)
		main._start_local()
		await tree.create_timer(0.5).timeout
		await ParleyShots.run(main, shot)
		tree.quit(0)
		return
	if "--ui-shots-only=intents" in OS.get_cmdline_user_args():   # only intents, tooltip-keyword (IntentShots)
		main.seed_edit.text = "4242"
		main.provider_option.select(0)
		main._start_local()
		await tree.create_timer(0.5).timeout
		await IntentShots.run(main, shot)
		tree.quit(0)
		return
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
	c.set_method("pointbuy")
	c._on_score("str", 13)
	c._on_score("dex", 15)
	c.skill_checks["perception"].button_pressed = true
	c.equipment_option.select(1)
	c._changed()
	c.show_step(HeroCreator._index("abilities"))
	await shot.call("creator")
	c.show_step(HeroCreator._index("skills"))
	await shot.call("creator-bottom")
	c._done()
	await shot.call("play-custom")
	main.title.select_choice(Character.suggested("fighter"))
	main.title.show_main()
	await MenuShots.run(main, shot)   # 0.9.0 T4: play-card, host-card, creator-steps-*, settings-sections-*
	await LooksShots.run(main, shot)   # 0.9.0 T5: creator-looks, party-looks, looks-gallery, sheet-looks
	main._leave_game()
	main.title.show_main()
	main._open_settings(false)
	await shot.call("settings")
	main.settings_screen.show_section("display")
	await shot.call("settings-display")
	main.settings_screen.show_section("network")
	await shot.call("settings-bottom")
	await controls_shots(main, shot)
	main.settings_screen.close()
	main._open_credits(false)
	await shot.call("credits")
	main.credits_screen.scroll.scroll_vertical = 100000
	await shot.call("credits-bottom")
	main.credits_screen.close()
	await LootShots.run(main, shot)   # starting-items, starting-log, loot-new (0.11.0 T4)
	main._leave_game()
	main.title.show_main()
	# a game, with a fresh set of hints (in memory only)
	main.hints.reset()
	main.seed_edit.text = "4242"
	main.heroes_spin.value = 3
	main.provider_option.select(0)
	main._start_local()
	await shot.call("game")
	await game_glyph_shots(main, shot)
	# the mouse: a path preview with its tooltip, then the character sheet
	await tree.create_timer(0.4).timeout
	var far := far_floor(main._acting_id(), 7)
	hover(main, far)
	await shot.call("mouse-path")
	hover(main, GameState.players[main._acting_id()]["pos"])
	main._open_sheet(main._acting_id())
	await shot.call("sheet")
	main.sheet.scroll.scroll_vertical = 100000   # 0.9.0: the sheet fits; at big UI scales it scrolls
	await shot.call("sheet-bottom")
	main.sheet.close()
	if main.debug:
		main.debug.run("/doors")   # every door look (locked, found trap, found secret) and stairs
		await shot.call("doors")
		# the tooltip over a found trap (or else a locked door): what it is and the warning
		var goal := MouseController.NO_TILE
		for want in [DungeonGenerator.Tile.DOOR_TRAPPED, DungeonGenerator.Tile.DOOR_LOCKED]:
			for p in GameState.dungeon.doors:
				if goal == MouseController.NO_TILE and GameState.dungeon.get_tile(p) == want:
					goal = p
		if goal != MouseController.NO_TILE:
			hover(main, goal)
			await shot.call("mouse-doors")
		hover(main, GameState.players[main._acting_id()]["pos"])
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
	var foe := ""
	for mid in GameState.monsters:
		if main.mouse.visible_monster_at(GameState.monsters[mid]["pos"]) != "":
			foe = mid
	if foe != "":
		hover(main, GameState.monsters[foe]["pos"])
		await shot.call("mouse-foe")
	hover(main, far_floor(main._acting_id(), 9))
	await shot.call("mouse-combat-path")
	await FightShots.run(main, shot)   # turnbar, odds-melee, odds-ranged, dice-sum, bloodied, confirm (T3)
	await condition_shots(main, shot)   # conditions-live, sheet-conditions (0.8.0 T1)
	await SpellShots.run(main, shot)   # spellbar, radial, aoe-cone, aoe-allies, aoe-line, cast-creature, cover, conditions, examine, examine-hero (0.8.0 T4)
	await IntentShots.run(main, shot)   # intents, tooltip-keyword (0.9.0 T3)
	await ParleyShots.run(main, shot)   # parley-tooltip, parley-tooltip-long (0.10.0 T4)
	await HudShots.run(main, shot)   # hud-explore, hud-combat, actionbar, actionbar-pad, story-folded (0.9.0 T2)
	await ChatShots.run(main, shot)   # chat, pings, spectate (0.10.0 T3)
	await perf_shots(main, shot)   # perf-compact, perf-full (0.8.1 T1)
	await MenuShots.run_game(main, shot)   # sheet-fit, pause-menu (0.9.0 T4)
	await RunShots.run(main, shot)   # omens, end-win, end-wipe (0.10.0 T1)
	await ShopShots.run(main, shot)   # peddler, shop, inventory, item-card (0.11.0 T3)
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
		main.pause_menu._cancel_confirm()
		main._close_pause()
		await perf_net_shot(main, shot)   # perf-net (0.8.1 T1)
		main._leave_game()
	await LobbyShots.run(main, shot)   # host-continue, lobby, lobby-friend, lobby-resume (0.10.0 T2)
	tree.quit(0)


## 0.8.1 T1: the performance overlay's compact readout (Show FPS) and its full step (F1),
## over the game as it is; then back to the step the settings say.
static func perf_shots(main: Node, shot: Callable) -> void:
	var perf: PerfOverlay = main.perf
	if perf == null:
		return
	perf.set_mode(PerfOverlay.COMPACT)
	await shot.call("perf-compact")
	if perf.set_mode(PerfOverlay.FULL):
		await shot.call("perf-full")
	perf.apply_settings(main.cfg)


## perf-net: the full overlay while hosting, with two headless bot friends joined for it
## (this Godot, this project, `--join` on the hosting port); they are stopped after the shot.
## If they aren't in within 30 s the Network section is filled with made-up numbers
## (FakeNet) and the line says so.
static func perf_net_shot(main: Node, shot: Callable) -> void:
	var perf: PerfOverlay = main.perf
	if perf == null or not perf.allow_full:
		return
	var tree: SceneTree = main.get_tree()
	var port := Settings.net_port(main.cfg) if main.port_override == 0 else int(main.port_override)
	var pids: Array = []
	for name in ["Ann", "Bob"]:
		var args := ["--headless", "--path", ProjectSettings.globalize_path("res://"), "--", "--join=127.0.0.1:%d" % port, "--name=%s" % name, "--bot=60"]
		var pid := OS.create_process(OS.get_executable_path(), PackedStringArray(args))
		if pid > 0:
			pids.append(pid)
	var until := Time.get_ticks_msec() + 30000
	while Net.accepted_peers().size() < 2 and Time.get_ticks_msec() < until:
		await tree.create_timer(0.25).timeout
	var joined := Net.accepted_peers().size()
	var real_counters: Object = perf.counters
	if joined < 2:
		perf.counters = FakeNet.new(real_counters)
	else:
		await tree.create_timer(3.0).timeout   # the friends move: intents and snapshots flow
	perf.set_mode(PerfOverlay.FULL)
	await shot.call("perf-net")
	print("PERFNET friends=%d%s" % [joined, "" if joined >= 2 else " faked=net (the bot friends did not join)"])
	perf.counters = real_counters
	perf.apply_settings(main.cfg)
	for pid in pids:
		OS.kill(pid)


## The real counters with a made-up net section (perf-net when no friends could join).
class FakeNet extends RefCounted:
	var real: Object
	func _init(r: Object) -> void:
		real = r
	func compact() -> Dictionary:
		return real.call("compact")
	func snapshot() -> Dictionary:
		var s: Dictionary = real.call("snapshot")
		s["net"] = {"role": "host", "protocol": Net.PROTOCOL, "bytes_in_total": 182000, "bytes_out_total": 951000,
			"snapshot_last_bytes": 3120, "snapshot_avg_bytes": 2980, "intents_in_s": 2.5, "intents_out_s": 0.0,
			"peers": [{"id": 1938221, "bytes_in_s": 610.0, "bytes_out_s": 3900.0, "rtt_ms": 2.0, "loss_pct": 0.0},
				{"id": 77120034, "bytes_in_s": 540.0, "bytes_out_s": 3900.0, "rtt_ms": 3.0, "loss_pct": 0.0}]}
		return s


## Moves the pointer over map square p, as a real mouse would.
static func hover(main: Node, p: Vector2i) -> void:
	var ev := InputEventMouseMotion.new()
	ev.position = main.board.tile_to_screen(p)
	ev.global_position = ev.position
	main.get_viewport().push_input(ev, true)   # viewport coordinates, whatever the window's stretch


## An explored floor square about `steps` steps from the hero (fewer if the room is small).
static func far_floor(hero_id: String, steps: int) -> Vector2i:
	var start: Vector2i = GameState.players[hero_id]["pos"]
	var dist := {start: 0}
	var queue: Array = [start]
	var best := start
	while not queue.is_empty():
		var p: Vector2i = queue.pop_front()
		if dist[p] > dist[best]:
			best = p
		if dist[p] >= steps:
			break
		for d in DungeonGenerator.DIRS:
			var q: Vector2i = p + d
			if not dist.has(q) and GameState.dungeon.revealed.has(q) and GameState.dungeon.get_tile(q) == DungeonGenerator.Tile.FLOOR \
					and GameState.monster_at(q) == "" and GameState.player_at(q) == "":
				dist[q] = dist[p] + 1
				queue.append(q)
	return best


## `-- --dev-shots=DIR [--ui-scale=S]` (debug builds, in a window): the dev mode's sandbox,
## then a picture of every dev panel tab (dev-<tab>.png), every gallery page
## (dev-gallery-<page>.png), every gallery effect played on the map (fx-<nn>-<name>.png),
## the room labels and fog-off views (dev-map-labels.png), then quits. docs/DEBUG.md.
static func run_dev(dev: DevMode, dir: String) -> void:
	var main: Node = dev.main
	DirAccess.make_dir_recursive_absolute(dir)
	print("DEVSHOTS view=%s" % ViewSetting.view_of(main.board))   # 0.13.0 T6: --view= (scripts/view-shots.sh)
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--ui-scale="):
			main.ui_scale = clampf(a.trim_prefix("--ui-scale=").to_float(), 0.75, 2.0)
			main._apply_ui_scale()
			dev.apply_ui_scale()
	var tree: SceneTree = main.get_tree()
	var count := [0]
	var shot := func(name: String, wait: float = 0.35) -> void:
		await tree.create_timer(wait).timeout
		await RenderingServer.frame_post_draw
		var path := dir.path_join(name + ".png")
		main.get_viewport().get_texture().get_image().save_png(path)
		count[0] += 1
		print("DEVSHOT %s" % path)
	await tree.create_timer(0.6).timeout
	var p: DevPanel = dev.panel
	p.open()
	for i in DevPanel.TABS.size():
		p.show_tab(i)
		if DevPanel.TABS[i] == "Record":
			p._update_hash()
		await shot.call("dev-%s" % DevPanel.TABS[i].to_lower())
	await dev_items_shot(p, shot)
	p.show_tab(DevPanel.TABS.find("Gallery"))
	for page in DevPanel.GALLERY_PAGES:
		if page == "2.5D":
			continue   # taken last (below), so the shots after the gallery keep 0.12.0's timing
		p.show_gallery(page)
		await shot.call("dev-gallery-%s" % page.to_lower())
	# the map views: room labels and fog off
	p.close()
	p.labels_check.button_pressed = true
	p.fog_check.button_pressed = true
	await shot.call("dev-map-labels", 0.5)
	p.labels_check.button_pressed = false
	p.fog_check.button_pressed = false
	# every effect, on the map, caught mid-play
	var samples := DevGallery.event_samples()
	for i in samples.size():
		var s: Dictionary = samples[i]
		var until := Time.get_ticks_msec() + 3000
		while main.board.presenter.busy() and Time.get_ticks_msec() < until:
			await tree.process_frame
		dev.play_sample(s)
		var slug := str(s["name"]).to_lower().split("(")[0].strip_edges().replace(" ", "-").replace(":", "").replace(",", "")
		# caught mid-flight for a shot or a spell, else as the effect lands
		var wait := 0.15 if str(s["event"]["type"]) in ["ranged_attack", "save"] else 0.3
		await shot.call("fx-%02d-%s" % [i + 1, slug], wait)
	await biome_shots(dev, shot)
	# 0.13.0 T5's 2.5D gallery page, last: a new page in the middle moved every later shot's frames
	p.open()
	p.show_tab(DevPanel.TABS.find("Gallery"))
	p.show_gallery("2.5D")
	await shot.call("dev-gallery-2.5d")
	p.close()
	print("DEVSHOTS count=%d dir=%s" % [count[0], dir])
	tree.quit(0)
## 0.12.0 T3: biome-<world>-<id>.png for every biome: the classic dungeon's five and each world's
## own three, each its level of a delve on seed 42 (Jump: new delve, go to level), three rooms
## opened around the party, with the torchlight and the remembered tiles in the biome's tints.
static func biome_shots(dev: DevMode, shot: Callable) -> void:
	var p: DevPanel = dev.panel
	var main: Node = dev.main
	for w in ["", "hollow_hill", "merehall", "saltmill", "spindlefell"]:
		var own: Array = Biomes.all_for(w).slice(0, 5 if w == "" else 3)
		p.send("new_delve", {"seed": 42, "world": w if w != "" else "classic"})
		await main.get_tree().create_timer(0.3).timeout
		for i in own.size():
			if i > 0:
				p.send("goto_level", {"level": i + 1})
				await main.get_tree().create_timer(0.3).timeout
			p.send("reveal", {"rooms": 3})
			main.board.reset_zoom()
			await shot.call("biome-%s-%s" % ["classic" if w == "" else w, own[i]], 0.9)
			if w == "" and own[i] in ["overgrown", "crypt"]:
				# the contrast ladder at work: dark creatures (rimmed) and dark items on the lit floor
				for key in ["shadow", "giant_bat", "darkmantle"]:
					p.send("spawn", {"key": key, "count": 1, "awake": key != "darkmantle"})
				for key in ["wand_of_magic_missiles", "caltrops", "potion_of_healing"]:
					p.send("spawn_item", {"key": key, "floor": true})
				await shot.call("biome-classic-%s-ladder" % own[i], 0.9)
				p.send("clear")


## 0.11.0 T5: dev-items.png: the Spawn tab's Items, its catalogue list open (every item with
## its icon, by rarity), after two potions went into the hero's pack and 25 gp were given.
static func dev_items_shot(p: DevPanel, shot: Callable) -> void:
	p.show_tab(DevPanel.TABS.find("Spawn"))
	for i in p.catalogue_pick.item_count:
		if str(p.catalogue_pick.get_item_metadata(i)) == "potion_of_healing":
			p.catalogue_pick.select(i)
	p.item_count_spin.value = 2
	p.spawn_selected_item()
	p.gold_spin.value = 25
	p.send("gold", {"cp": 2500})
	p.refresh()
	var scroll := p.catalogue_pick.get_parent()
	while scroll != null and not scroll is ScrollContainer:
		scroll = scroll.get_parent()
	if scroll != null:
		(scroll as ScrollContainer).ensure_control_visible(p.items_info)
	await shot.call("dev-items-tab", 0.3)
	p.catalogue_pick.show_popup()
	await shot.call("dev-items", 0.4)
	p.catalogue_pick.get_popup().hide()


## Settings > Controls, the rebinding screen (capture, a conflict, a pad's pictures).
static func controls_shots(main: Node, shot: Callable) -> void:
	var st: SettingsScreen = main.settings_screen
	st.show_section("access")
	await shot.call("settings-colours")
	st.show_section("controls")
	await shot.call("settings-controls")
	st.open_rebind()
	await shot.call("rebind")
	st.rebind.start_capture("end_turn", "key", 0)
	await shot.call("rebind-capture")
	st.rebind.capture = {}
	var saved: Dictionary = InputBindings.bindings.duplicate(true)
	var scratch := ConfigFile.new()   # nothing reaches settings.cfg
	st.rebind.cfg = scratch
	st.rebind.start_capture("end_turn", "key", 0)
	st.rebind._offer("key:Tab")   # Tab is Switch hero: the conflict question
	await shot.call("rebind-conflict")
	st.rebind._close_overlay()
	Glyphs._set_device("xbox", "xbox")
	st.rebind.refresh()
	await shot.call("rebind-pad")
	Glyphs._set_device("keyboard", "xbox")
	st.rebind.cfg = main.cfg
	InputBindings._register(saved)
	st.rebind.close()


## The game as a pad player sees it (PlayStation pictures), and in a colour-blind set.
static func game_glyph_shots(main: Node, shot: Callable) -> void:
	Glyphs._set_device("playstation", "playstation")
	await shot.call("glyphs-pad")
	Glyphs._set_device("keyboard", "playstation")
	Palette.set_mode("deuteranopia")
	main.board.redraw()
	main._on_state_changed()
	await shot.call("palette-cb")
	Palette.apply(main.cfg)
	main.board.redraw()
	main._on_state_changed()


## 0.8.0 T1: conditions on both sides through the dev mode's recorded `condition` op, then a
## hovered creature with them and the acting hero's sheet.
static func condition_shots(main: Node, shot: Callable) -> void:
	if GameState.mode != "combat" or not GameState.debug_enabled:
		return
	var me: String = main._acting_id()
	for id in ["poisoned", "prone"]:
		GameState.handle_intent(1, {"type": "debug", "op": "condition", "actor": me, "target": me, "id": id, "on": true, "until": "rounds", "rounds": 3})
	for id in ["paralyzed", "frightened"]:
		GameState.handle_intent(1, {"type": "debug", "op": "condition", "actor": me, "creature": true, "id": id, "on": true})
	var foe := ""
	for mid in GameState.monsters:
		if GameState.monsters[mid].has("conditions") and main.mouse.visible_monster_at(GameState.monsters[mid]["pos"]) != "":
			foe = mid
	if foe != "":
		hover(main, GameState.monsters[foe]["pos"])
	await shot.call("conditions-live")
	main._open_sheet(me)
	for i in 3:
		await main.get_tree().process_frame
		main.sheet.scroll.scroll_vertical = 0
	await shot.call("sheet-conditions")
	main.sheet.close()
	for id in ["poisoned", "prone"]:
		GameState.handle_intent(1, {"type": "debug", "op": "condition", "actor": me, "target": me, "id": id, "on": false})
