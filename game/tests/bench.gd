extends Node
## Performance budgets: grows a big dungeon, times the hot paths and fails (exit 1)
## when one is over its budget in budgets.json. Run: scripts/bench.sh
## The point is to catch cost that grows with the size of the world.

var budgets: Dictionary
var failures := 0


func _ready() -> void:
	budgets = JSON.parse_string(FileAccess.get_file_as_string("res://tests/budgets.json"))
	GameState.debug_enabled = false
	if ViewSetting.from_args(OS.get_cmdline_user_args()) == ViewSetting.VIEW_25D:
		await Bench25D.run(self)   # 0.13.0 T6: the 2.5D view's budgets, in a window (scripts/bench.sh --view=2.5d)
		print("\nbench 2.5d: %d over budget" % failures)
		get_tree().quit(1 if failures > 0 else 0)
		return
	GameState.new_game(4242, ["Ann", "Bob"], 1)
	var hid: String = GameState.player_order[0]
	var d: DungeonGenerator = GameState.dungeon

	# grow the map, filling rooms like play does
	var opened := 0
	var t := Time.get_ticks_usec()
	while d.rooms.size() < int(budgets["rooms"]) and not d.doors.is_empty():
		var keys: Array = d.doors.keys()
		keys.sort()
		var room := d.open_door(keys[0])
		if not room.is_empty():
			GameState._populate_room(room)
		opened += 1
	report("open_door_ms", _ms(t) / maxi(opened, 1), "per door, %d doors" % opened)
	# make sure there are enough sleeping monsters spread around
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var i := 0
	while GameState.monsters.size() < int(budgets["monsters"]) and i < 5000:
		GameState._spawn_monster("giant_rat", d.rooms[1 + rng.randi() % (d.rooms.size() - 1)], rng, false)
		i += 1
	var far: Vector2i = d.rooms[-1]["center"]

	t = Time.get_ticks_usec()
	for k in 10000:
		d.room_at(far)
	report("room_at_ms", _ms(t) / 10000.0, "")
	t = Time.get_ticks_usec()
	for k in 10000:
		GameState.monster_at(far)
	report("monster_at_ms", _ms(t) / 10000.0, "")
	t = Time.get_ticks_usec()
	for k in 100:
		GameState._update_awareness()
	report("awareness_ms", _ms(t) / 100.0, "%d monsters in the dungeon" % GameState.monsters.size())

	# a hero step while exploring (the most frequent input)
	var hero: Dictionary = GameState.players[hid]
	t = Time.get_ticks_usec()
	var steps := 0
	for k in 50:
		for dir in DungeonGenerator.DIRS:
			var q: Vector2i = hero["pos"] + dir
			if d.get_tile(q) == DungeonGenerator.Tile.FLOOR and GameState.mode == "explore":
				GameState.handle_intent(1, {"type": "move", "dir": dir, "actor": hid})
				steps += 1
				break
	report("hero_step_ms", _ms(t) / maxi(steps, 1), "%d steps" % steps)

	# a search of the room a hero stands in (looks at the room's doors among all of them)
	var room_of := d.room_at(hero["pos"])
	t = Time.get_ticks_usec()
	for k in 100:
		GameState.searched.clear()
		if GameState.mode == "explore" and room_of >= 0:
			GameState.handle_intent(1, {"type": "search", "actor": hid})
	report("search_ms", _ms(t) / 100.0, "%d unexplored doors on the level" % d.doors.size())

	# taking the stairs: the next level is generated and the party moved (once per level)
	t = Time.get_ticks_usec()
	if d.stairs != DungeonGenerator.NO_STAIRS:
		GameState._descend(hero)
	report("descend_ms", _ms(t), "a new level from a %d-room one" % budgets["rooms"])

	# a full round of a 20-monster fight (every monster pathfinds and acts)
	GameState.new_game(77, ["Cy"], 1)
	d = GameState.dungeon
	for k in 60:
		if d.doors.is_empty():
			break
		var keys: Array = d.doors.keys()
		keys.sort()
		d.open_door(keys[0])
	hid = GameState.player_order[0]
	GameState.players[hid]["hp"] = 100000
	GameState.players[hid]["max_hp"] = 100000
	for k in 20:
		GameState._spawn_monster("goblin", d.rooms[1 + k % (d.rooms.size() - 1)], rng, true)
	GameState._update_awareness()
	t = Time.get_ticks_usec()
	var rounds := 0
	for k in 5:
		if GameState.mode != "combat":
			break
		GameState.handle_intent(1, {"type": "end_turn", "actor": hid})
		rounds += 1
	report("fight_round_ms", _ms(t) / maxi(rounds, 1), "%d monsters, %d rounds" % [GameState.initiative.size() - 1, rounds])

	# creature turns in a close fight: 8 creatures around a sturdy hero shoot and strike
	# (attack rolls, damage, Uncanny Dodge checks, the turn order): the rules' hot path
	GameState.new_game(78, ["Di"], 1, [{"class": "rogue"}])
	hid = GameState.player_order[0]
	GameState.players[hid]["hp"] = 1000000
	GameState.players[hid]["max_hp"] = 1000000
	var arena_room: Dictionary = GameState.dungeon.rooms[0]
	for k in 8:
		GameState._spawn_monster("goblin" if k % 2 == 0 else "skeleton", arena_room, rng, true)
	GameState._update_awareness()
	var turns := 0
	var blows := [0]
	var count_blows := func(ev: Dictionary) -> void:
		if str(ev["type"]) in ["attack", "ranged_attack"]:
			blows[0] += 1
	GameState.game_event.connect(count_blows)
	t = Time.get_ticks_usec()
	for k in 40:
		if GameState.mode != "combat":
			break
		turns += GameState.initiative.size() - 1
		GameState.handle_intent(1, {"type": "end_turn", "actor": hid})
	var elapsed := _ms(t)
	GameState.game_event.disconnect(count_blows)
	report("creature_turn_ms", elapsed / maxi(turns, 1), "%d creature turns, %d creatures, %d attacks" % [turns, GameState.initiative.size() - 1, blows[0]])
	# 0.9.0 T3: the intent icons' preview of every creature in that fight (once per state change)
	var previews := 0
	t = Time.get_ticks_usec()
	for k in 20:
		previews = IntentPreview.all(GameState).size()
	report("intent_preview_ms", _ms(t) / 20.0, "every creature's intent in a fight of %d (IntentPreview.all, once per state change)" % previews)

	# saves and network snapshots at the big size
	GameState.new_game(4242, ["Ann", "Bob"], 1)
	d = GameState.dungeon
	while d.rooms.size() < int(budgets["rooms"]) and not d.doors.is_empty():
		var keys: Array = d.doors.keys()
		keys.sort()
		var room := d.open_door(keys[0])
		if not room.is_empty():
			GameState._populate_room(room)
	t = Time.get_ticks_usec()
	var err := SaveGame.write("bench")
	report("save_write_ms", _ms(t), err)
	var before := GameState.state_hash()
	t = Time.get_ticks_usec()
	var r := SaveGame.load_slot("bench")
	report("save_load_ms", _ms(t), "identical" if GameState.state_hash() == before else "MISMATCH " + str(r["error"]))
	DirAccess.remove_absolute(SaveGame.path_for("bench"))
	report("snapshot_kb_no_map", var_to_bytes(GameState.to_snapshot(false, -1)).size() / 1024.0, "%d monsters" % GameState.monsters.size())

	# drawing the map: a full repaint (loading a game) and one door opening at 300 rooms
	var mv = load("res://scripts/world/map_view.gd").new()
	add_child(mv)
	t = Time.get_ticks_usec()
	mv.refresh()
	report("map_full_paint_ms", _ms(t), "%d tiles" % d.revealed.size())
	# 0.12.0 T3: the biome's floor dressing alone (part of the full paint above): a sprite on some
	# floor tiles of a 300-room level, on its own layer
	t = Time.get_ticks_usec()
	mv.dressing_layer.clear()
	var dressed := 0
	for p in d.revealed:
		var src: int = mv.dressing_cell(d, p)
		if src >= 0:
			mv.dressing_layer.set_cell(p, src, Vector2i.ZERO)
			dressed += 1
	report("dressing_paint_ms", _ms(t), "%d of %d tiles dressed (%s)" % [dressed, d.revealed.size(), mv.level_biome])
	t = Time.get_ticks_usec()
	var painted := 0
	for k in 20:
		if d.doors.is_empty():
			break
		var keys: Array = d.doors.keys()
		keys.sort()
		d.open_door(keys[0])
		mv.refresh()
		painted += 1
	report("map_door_paint_ms", _ms(t) / maxi(painted, 1), "per door, incl. generation")
	# light: a party of 4 changes tile (sight recomputed, the camera's window repainted)
	var lights := {}
	var spot: Vector2i = d.rooms[d.rooms.size() / 2]["center"]
	for k in 4:
		lights["h%d" % k] = Vector2(spot + Vector2i(k - 2, k % 2))
	var window := Rect2i(spot - Vector2i(22, 13), Vector2i(44, 27))
	t = Time.get_ticks_usec()
	for k in 20:
		mv.light.mark_dirty()
		mv.light.update(d, lights, window, GameData.balance.sight_tiles, 0.016)
	report("light_update_ms", _ms(t) / 20.0, "4 heroes, %d tiles seen, %dx%d window" % [mv.light.seen.size(), window.size.x, window.size.y])
	t = Time.get_ticks_usec()
	for k in 200:
		mv.light.update(d, lights, window, GameData.balance.sight_tiles, 0.016)
	report("light_quiet_frame_ms", _ms(t) / 200.0, "nothing changed: torch flicker only")
	# the mouse: a path preview and its tooltip for a new hovered square (MouseController),
	# every explored square on a widest-zoom screen around a hero, and the slowest of them
	var hero_b: Dictionary = GameState.players[GameState.player_order[0]]
	hero_b["pos"] = spot
	var mc := MouseController.new(func(_i): pass, mv.shows_creature)
	var goals: Array = []
	for x in range(spot.x - 26, spot.x + 27):
		for y in range(spot.y - 15, spot.y + 16):
			if d.revealed.has(Vector2i(x, y)):
				goals.append(Vector2i(x, y))
	mc.plan(str(hero_b["id"]), goals[0])   # the flood, made once per state change (below)
	t = Time.get_ticks_usec()
	for g in goals:
		mc.plan(str(hero_b["id"]), g)
		mc.describe(str(hero_b["id"]), g)
	report("path_preview_ms", _ms(t) / maxi(goals.size(), 1), "per newly hovered square, %d explored squares on a widest-zoom screen" % goals.size())
	t = Time.get_ticks_usec()
	for k in 20:
		mc.invalidate()
		mc.plan(str(hero_b["id"]), goals[-1])
	report("path_preview_flood_ms", _ms(t) / 20.0, "the first square after a state change: the flood (%d squares, cap %d)" % [mc._dist.size(), MouseController.PATH_BUDGET])
	t = Time.get_ticks_usec()
	for k in 1000:
		mc.plan(str(hero_b["id"]), goals[0])
	report("path_preview_cached_ms", _ms(t) / 1000.0, "the same square again (a mouse move within it)")
	# the readable fight (T3): the turn bar's entries and a hovered foe's odds, on every state
	# change and hover in a fight of 12 (heroes and creatures in initiative)
	var was_mode := GameState.mode
	var was_init := GameState.initiative.duplicate()
	var fight_ids: Array = GameState.player_order.duplicate()
	for mid in GameState.monsters.keys().slice(0, 10):
		fight_ids.append(mid)
	GameState.mode = "combat"
	GameState.initiative = fight_ids
	t = Time.get_ticks_usec()
	for k in 200:
		TurnBar.entries_from_state(str(fight_ids[1]), func(_id): return true, 1, func(_i): return Color.WHITE)
	report("turn_bar_entries_ms", _ms(t) / 200.0, "%d in the fight" % fight_ids.size())
	var foe: String = fight_ids[-1]
	t = Time.get_ticks_usec()
	for k in 200:
		Odds.melee(hero_b, foe)
		Odds.ranged(hero_b, foe)
		Odds.foe_hits(GameState.monsters[foe], hero_b)
	report("odds_hover_ms", _ms(t) / 200.0, "melee, ranged and the foe's odds for one hovered creature")
	# 0.8.0 T4: an area preview (the squares, who is inside, each one's odds and expected
	# damage) for a Fireball, a Lightning Bolt and Burning Hands aimed at the foe; and cover
	SpellShots.use_fixtures()
	var caster: Dictionary = hero_b.duplicate()
	caster["class_id"] = "wizard"
	var aim: Vector2i = GameState.monsters[foe]["pos"]
	var cm := CastMode.new()
	cm.shows = mv.shows_creature
	var worst := 0.0
	for idx in [7, 8, 2]:
		var e: Dictionary = SpellUi.normalised(SpellShots.FIXTURES[idx], caster)
		t = Time.get_ticks_usec()
		for k in 50:
			SpellUi.preview(caster, e, int(e["level"]), aim, "", mv.shows_creature)
		worst = maxf(worst, _ms(t) / 50.0)
	report("area_preview_ms", worst, "the slowest of a Fireball, a Lightning Bolt and Burning Hands: squares, who is inside, odds")
	SpellShots.off()
	var pairs: Array = []
	for mid in GameState.monsters.keys().slice(0, 40):
		pairs.append([hero_b["pos"], GameState.monsters[mid]["pos"]])
	t = Time.get_ticks_usec()
	for k in 5:
		for pr in pairs:
			Cover.between(GameState, pr[0], pr[1])
	report("cover_ms", _ms(t) / (5.0 * pairs.size()), "one attacker and target, the corner test (Rules.cover)")
	GameState.mode = was_mode
	GameState.initiative = was_init
	# 0.8.1 the gauges (PerfCounters): what the counters cost. Every frame, read or not: one
	# frame time into the ring and two accumulators. The compact readout (FPS, ms, MB) and the
	# full snapshot are what the overlay asks. Once someone reads the network numbers, Net
	# counts each snapshot's payload once per broadcast (var_to_bytes of the same snapshot the
	# bench measures above; Net.count_payload).
	t = Time.get_ticks_usec()
	for k in 2000:
		PerfCounters._process(0.016)
	report("perf_counters_ms", _ms(t) / 2000.0, "the counters' work in a frame nobody reads")
	t = Time.get_ticks_usec()
	for k in 2000:
		PerfCounters.compact()
	report("perf_compact_ms", _ms(t) / 2000.0, "compact(): FPS, frame ms, memory MB (statm at most every 0.25 s)")
	t = Time.get_ticks_usec()
	for k in 50:
		PerfCounters._rss_usec = -PerfCounters.RSS_REFRESH_USEC
		PerfCounters.rss_mb()
	report("perf_rss_read_ms", _ms(t) / 50.0, "one read of /proc/self/statm (rss_source %s)" % PerfCounters.snapshot()["rss_source"])
	t = Time.get_ticks_usec()
	for k in 200:
		PerfCounters.snapshot()
	report("perf_snapshot_ms", _ms(t) / 200.0, "snapshot(): every number, the 600-frame percentiles and history")
	var snap_now := GameState.to_snapshot(false, -1)
	t = Time.get_ticks_usec()
	for k in 20:
		var _n := var_to_bytes(snap_now).size()
	report("perf_net_count_ms", _ms(t) / 20.0, "Net counting one snapshot's payload, %d monsters (once per broadcast, only while counted)" % GameState.monsters.size())
	GameState.game_event.disconnect(mv.presenter.push)
	mv.free()

	# 0.8.1 T1: the performance overlay's own work a frame, full and compact (tests/test_perf.gd)
	var po := PerfTests.overlay_cost(self)
	report("perf_overlay_ms.full", po["full"], "the full overlay: text 4 times a second, the graph, a busy HUD")
	report("perf_overlay_ms.compact", po["compact"], "the compact readout (Show FPS): text 4 times a second, its place every frame")

	await _board3d()   # 0.13.0 T1: the 2.5D board's build, a door, its nodes and draw calls

	print("\nbench: %d over budget" % failures)
	get_tree().quit(1 if failures > 0 else 0)


## A number shown beside the budgets, with none of its own.
func info(key: String, value: float, note: String) -> void:
	print("info %-20s %10.4f  %s" % [key, value, note])


## A budget that could not be measured here (and why): it passes, the line says so.
func skip(key: String, note: String) -> void:
	print("skip %-20s %10s  (budget %s)  %s" % [key, "-", str(budgets.get(key, "?")), note])


## `key` may name a budget inside another ("perf_overlay_ms.full").
func report(key: String, value: float, note: String) -> void:
	var b: Variant = budgets
	for part in key.split("."):
		b = b[part]
	var budget := float(b)
	var ok := value <= budget
	if not ok:
		failures += 1
	print("%s %-20s %10.4f  (budget %s)  %s" % ["ok  " if ok else "OVER", key, value, str(budget), note])


func _ms(start_usec: int) -> float:
	return (Time.get_ticks_usec() - start_usec) / 1000.0


## 0.13.0 T1: the 2.5D board (scripts/view3d/board_3d.gd) on the 300-room level, headless: a
## new level's build (in the tree and its first refresh: every chunk), a door's refresh (only
## its chunks; the generation and the room's creatures not timed), the board's nodes, and its
## draw calls in a 1280x720 view at zoom 2: one per mesh node and sprite in the camera's view
## (the Compatibility renderer without shadows; the HUD's own are not counted). T6's
## scripts/bench.sh --view=2.5d measures the renderer's real numbers in a window.
func _board3d() -> void:
	GameState.new_game(4242, ["Ann", "Bob", "Cy", "Di", "Ed", "Flo"], 1)
	var d: DungeonGenerator = GameState.dungeon
	while d.rooms.size() < int(budgets["rooms"]) and not d.doors.is_empty():
		var keys: Array = d.doors.keys()
		keys.sort()
		var room := d.open_door(keys[0])
		if not room.is_empty():
			GameState._populate_room(room)
	var spot: Vector2i = d.rooms[d.rooms.size() / 2]["center"]
	var k := 0
	for id in GameState.player_order:
		GameState.players[id]["pos"] = spot + Vector2i(k % 3 - 1, k / 3)
		k += 1
	var sv := SubViewport.new()
	sv.size = Vector2i(1280, 720)
	sv.own_world_3d = true
	sv.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(sv)
	var b := Board3D.new()
	b.focus_id = GameState.player_order[0]
	b.reduce_motion = true
	var t := Time.get_ticks_usec()
	sv.add_child(b)
	b.refresh()
	report("board3d_build_ms", _ms(t), "%d squares, %d quads in %d chunks (add_child + the first refresh)" % [d.revealed.size(), b.meshes.quad_count(), b.meshes.chunks.size()])
	for i in 4:
		await get_tree().process_frame
	var nodes := b.find_children("*", "", true, false).size() + 1
	report("board3d_nodes", nodes, "every node of the board (%d mesh chunks' nodes, its lights and sprites, the overlay)" % b.meshes.mesh_nodes().size())
	var v := b.drawn_in_view()
	report("board3d_draw_calls", v["meshes"] + v["sprites"], "estimated headless: %d mesh nodes and %d sprites in a 1280x720 view at zoom %.0f, six heroes (the HUD not counted)" % [v["meshes"], v["sprites"], b.zoom_level])
	var times: Array = []
	var chunks := 0
	for n in 20:
		if d.doors.is_empty():
			break
		var keys: Array = d.doors.keys()
		keys.sort()
		var room := d.open_door(keys[0])
		if not room.is_empty():
			GameState._populate_room(room)
		t = Time.get_ticks_usec()
		b.refresh()
		times.append(_ms(t))
		chunks += b.meshes.last_rebuilt
	times.sort()
	var sum := 0.0
	for x in times:
		sum += x
	report("board3d_door_ms", sum / maxi(times.size(), 1), "the board's refresh after a door, average of %d (median %.2f, max %.2f; %.1f chunks rebuilt each)" % [
		times.size(), times[times.size() / 2], times[-1], float(chunks) / maxi(times.size(), 1)])
	if GameState.game_event.is_connected(b.presenter.push):
		GameState.game_event.disconnect(b.presenter.push)
	sv.queue_free()
	await get_tree().process_frame
