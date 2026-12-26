extends Node
## Headless test suite. Run from the repo root: scripts/run-tests.sh
## Exits with code 0 when everything passes, 1 otherwise.

var passes := 0
var failures := 0


func _ready() -> void:
	UiTheme.set_ui_font("opensans")   # the game's default UI font (0.10.0), as main.gd sets it from [ui] font
	_test_game_data()
	_test_monster_stat_blocks()
	_test_encounter_budget()
	_test_encounter_sampling()
	_test_encounters_scale_with_party()
	_test_input_bindings()
	_test_move_repeater()
	_test_dice()
	_test_rules()
	_test_generator_determinism()
	_test_generator_layout()
	_test_movement_and_ownership()
	_test_gm_validation()
	_test_gm_roll_modes()
	_test_skill_checks()
	_test_combat_terminates()
	_test_kill_keeps_turn()
	_test_snapshot_roundtrip()
	_test_pathfinder()
	_test_line_of_sight()
	_test_room_index()
	_test_encounters_are_local()
	_test_lose_track_ends_combat()
	_test_many_monsters_in_initiative()
	_test_initiative_ties()
	_test_death_saves()
	_test_stabilize()
	_test_potions()
	_test_potion_replay()
	_test_short_rest()
	_test_short_rest_saves_and_replays()
	_test_playtest_tool()
	_test_replay_determinism()
	_test_event_stream_complete()
	_test_presenter_playback()
	_test_sound_mapping()
	_test_audio_looping()
	_test_asset_library()
	_test_map_tiles()
	_test_save_roundtrip()
	_test_save_files_and_versions()
	_test_replay_files()
	_test_debug_commands()
	_test_net_addresses()
	_test_net_handshake()
	_test_party_restart()
	_test_snapshot_keeps_owners()
	_test_character_data()
	_test_character_builds()
	_test_character_choice_is_clamped()
	_test_character_features()
	_test_character_party_and_replay()
	_test_character_saves()
	_test_leave_and_join_in_combat()
	_test_intent_spam()
	WorldTests.run(self)   # settings ("worlds"), secrets, story so far: tests/test_worlds.gd
	CombatTests.run(self)  # ranged attacks, opportunity attacks, Disengage, Second Wind: tests/test_combat.gd
	LevelTests.run(self)   # XP, levels 1-5 and the class features of levels 2-5: tests/test_levels.gd
	DoorTests.run(self)    # locked, trapped and secret doors, searching, stairs and levels: tests/test_doors.gd
	RunTests.run(self)     # the delve's shape: run lengths, the lair, the end screen's numbers, the chronicle (0.10.0 T1): tests/test_run.gd
	CatalogueTests.run(self)   # the item catalogue: SRD 5.2.1 equipment and magic items, GameData.item/items_by (0.11.0 T1): tests/test_catalogue.gd
	ReplayFixtures.run(self)   # rules regression: recorded bot games replay to the same state, events and log: tests/replay_fixtures.gd
	ResolveTests.run(self)   # the rules' resolution and its hook points (0.8.0 T0): tests/test_resolve.gd
	ConditionTests.run(self)   # conditions, saving-throw proficiencies, damage types (0.8.0 T1): tests/test_conditions.gd
	TraitTests.run(self)   # creature traits, Weapon Mastery, styles, orders, Turn Undead, Help, Shove (0.8.0 T3): tests/test_traits.gd
	CreatureTests.run(self)   # the biomes' creatures: stat blocks, traits, tokens, names, the pool (0.12.0 T5): tests/test_creatures.gd
	SpellTests.run(self)   # spells, slots, Concentration, long rests, Arcane Recovery (0.8.0 T2): tests/test_spells.gd
	StoryTests.run(self)   # Heroic Inspiration, the GM's inspire, world lines, STATE, sounds (0.8.0 T5): tests/test_story.gd
	IntentTests.run(self)   # intent preview and icons, the honesty check (0.9.0 T3): tests/test_intents.gd
	SpeciesTests.run(self)   # the Gnome, Goliath and Orc, Temporary Hit Points, folk lines, the bots' mix (0.9.0 T5): tests/test_species.gd
	ItemTests.run(self)   # the items engine: inventory, equip, attune, give, drop, throw, the magic items (0.11.0 T2): tests/test_items.gd
	await LobbyTests.run(self)   # the lobby, reconnect, saves with friends (0.10.0 T2): tests/test_lobby.gd
	await LooksTests.run(self)   # looks: data, hello checks, saves, replays, the paper doll, the picker (0.9.0 T5): tests/test_looks.gd
	await ShopTests.run(self)   # gold and the peddler: prices, the stock, buy and sell, refusals, replays, the inventory and shop panels (0.11.0 T3): tests/test_shop.gd
	DifficultyTests.run(self)   # difficulty presets, the GM's mercy, talking instead of fighting, delve_over (0.10.0 T4): tests/test_difficulty.gd
	GMItemTests.run(self)   # items and the GM: give_item, STATE, item_found, the peddler, icons, item sounds, the dev panel's items (0.11.0 T5): tests/test_gm_items.gd
	IntegrationTests.run(self)   # the 0.8.0 tracks together (conditions, spells, traits, the spell UI, the storyteller): tests/test_integration.gd
	await GMTests.run(self)   # world memory, providers' retries and fallback, the GM eval: tests/test_gm.gd
	await BiomeWordTests.run(self)   # the biomes' words: names, lines, rooms, STATE location.biome, the stairs' narration, the chapter heading (0.12.0 T2): tests/test_biome_words.gd
	await ChargenTests.run(self)   # character creation by hand: rules, clamping, replays, hellos, the creator: tests/test_chargen.gd
	await MenuTests.run(self)   # the menus: play card, creator steps, settings sections, the sheet that fits, pause (0.9.0 T4): tests/test_menus.gd
	_test_hints()
	_test_hud_party_text()
	_test_theme_check_icons()
	_test_settings_roundtrip()
	await _test_ui_screens()
	await _test_hud_layout()
	await HudTests.run(self)   # the HUD at the edges: layout, coverage, words, the bar, the story page (0.9.0 T2): tests/test_hud.gd
	await ChatTests.run(self)   # chat, pings, spectate: rate limits, the GM never hears, replays unchanged (0.10.0 T3): tests/test_chat.gd
	LootTests.run(self)   # loot tables, curios and world items, rolled starting items, the hoard (0.11.0 T4): tests/test_loot.gd
	BiomeTests.run(self)   # biomes: which level is which, the weights, a v2 map rebuilt, encounters in budget, biome_changed (0.12.0 T1): tests/test_biomes.gd
	ItemsIntegrationTests.run(self)   # the seams between the 0.11.0 item tracks (one catalogue, one Inventory): tests/test_items_integration.gd
	Seams10Tests.run(self)   # 0.10.0 integration: delve_over to the GM and the end screen, the goal, the lobby's options, its chat, spectate beside away seats, keys: tests/test_seams10.gd
	await _test_keyboard_only()
	await MouseTests.run(self)   # mouse play and the character sheet: tests/test_mouse.gd
	await ControlsTests.run(self)   # palette, button pictures, rebinding: tests/test_controls.gd
	await BoardViewTests.run(self)   # the board seam: the BoardView contract, callers through it, picking round trips (0.13.0 T0): tests/test_board_view.gd
	await Board3DTests.run(self)   # the 2.5D board: contract, picking, whole pixels, meshes, a door's chunks, the swap (0.13.0 T1): tests/test_board_3d.gd
	await Light3DTests.run(self)   # the 2.5D view's light and fog: seen sets and texels as the top-down view's, incremental updates, torches, 8 lights a chunk (0.13.0 T3): tests/test_light_3d.gd
	await Tokens3DTests.run(self)   # the 2.5D tokens: billboards, anchors, the Presenter's moves, marks without nodes (0.13.0 T2): tests/test_tokens_3d.gd
	await ViewSettingTests.run(self)   # Settings > Display > View, --view, the live switch both ways, nothing leaks or is recorded (0.13.0 T6): tests/test_view_setting.gd
	await ScreenMovesTests.run(self)   # the move keys follow the screen on the turned 2.5D board: keys, pairs, chords, the recorded grid moves replay (0.13.0): tests/test_screen_moves.gd
	BiomeLookTests.run(self)   # how biomes look: palettes, stand-in tiles, the floors told apart, the contrast ladder, dressing, tints (0.12.0 T3): tests/test_biome_look.gd
	Assets25dTests.run(self)   # the 2.5D art names: faces, standing tokens, normal maps, stand-ins and fallbacks (0.13.0 T5): tests/test_assets_25d.gd
	ThemeTests.run(self)   # type scale, fonts, contrast, state colours, damage numbers, hit stop (0.9.0 T1): tests/test_theme.gd
	_test_lighting_classification()
	_test_light_overlay()
	_test_presenter_feedback()
	_test_dice_roller()
	_test_narration_log()
	_test_reduce_motion_setting()
	await DevTests.run(self)   # the dev mode: every dev op, its replay, the gallery, the panel: tests/test_dev.gd
	await ReadyTests.run(self)   # credits, long-session caps, soak: tests/test_ready.gd
	await SoundTests.run(self)   # sound names, the manifest, levels, credits, menu sounds, buses: tests/test_sound.gd
	await BiomeSoundTests.run(self)   # the biomes' music and ambience chain, the crossfade on the stairs, the beds (0.12.0 T4): tests/test_biome_sound.gd
	await ReadabilityTests.run(self)   # hit chance, odds, turn bar, Bloodied, enemy speed, risky moves: tests/test_readability.gd
	await KeywordTests.run(self)   # keywords, the glossary, the two tooltip sizes (0.9.0 T3): tests/test_keywords.gd
	await TargetingTests.run(self)   # areas, cover, the spell bar and radial, cast mode, examine, status icons (0.8.0 T4): tests/test_targeting.gd
	await PerfCounterTests.run(self)   # the gauges' numbers: monitors, frames, RSS, CSV, net and GM counts (0.8.1 T2): tests/test_perf_counters.gd
	await PerfTests.run(self)   # the performance overlay: numbers, F1's steps, Show FPS, layout, cost (0.8.1 T1): tests/test_perf.gd
	print("\n%d passed, %d failed" % [passes, failures])
	get_tree().quit(1 if failures > 0 else 0)


func check(cond: bool, what: String) -> void:
	if cond:
		passes += 1
	else:
		failures += 1
		printerr("FAIL: " + what)


func _test_dice() -> void:
	check(Dice.parse("2d6+3") == {"count": 2, "sides": 6, "modifier": 3}, "parse 2d6+3")
	check(Dice.parse("d20") == {"count": 1, "sides": 20, "modifier": 0}, "parse d20")
	check(Dice.parse("1d8 - 1")["modifier"] == -1, "parse negative modifier")
	check(Dice.parse("3d7").is_empty(), "reject d7")
	check(Dice.parse("banana").is_empty(), "reject garbage")
	var d := Dice.new(99)
	var lo := 999
	var hi := -999
	for i in 500:
		var t: int = d.roll("2d6+1")["total"]
		lo = mini(lo, t)
		hi = maxi(hi, t)
	check(lo >= 3 and hi <= 13, "2d6+1 stays in 3..13 (got %d..%d)" % [lo, hi])
	var a := Dice.new(5)
	var b := Dice.new(5)
	check(a.roll("4d20")["rolls"] == b.roll("4d20")["rolls"], "same seed, same rolls")


func _test_rules() -> void:
	check(Rules.ability_modifier(10) == 0, "mod(10) = 0")
	check(Rules.ability_modifier(15) == 2, "mod(15) = +2")
	check(Rules.ability_modifier(8) == -1, "mod(8) = -1")
	check(Rules.ability_modifier(1) == -5, "mod(1) = -5")
	check(Rules.proficiency_bonus(1) == 2 and Rules.proficiency_bonus(5) == 3 and Rules.proficiency_bonus(17) == 6, "proficiency bonus")
	var trainee := {"level": 5, "abilities": {"wis": 12}, "skills": ["perception"]}
	check(Rules.check_modifier(trainee, "wis", "perception") == 4, "trained skill check adds ability modifier and level-based proficiency")
	check(Rules.check_modifier(trainee, "wis", "medicine") == 1 and Rules.check_modifier(trainee, "wis") == 1, "untrained and plain ability checks add only the ability modifier")
	for roll_mode in [0, 1, -1]:
		var twin := Dice.new(42)
		var expected := twin.d20(roll_mode)
		var r := Rules.ability_check(Dice.new(42), 2, 10, roll_mode)
		check(r["rolls"] == expected["rolls"] and r["natural"] == expected["natural"], "ability check preserves d20 rolls for mode %d" % roll_mode)
		if roll_mode != 0:
			var picked: int = maxi(expected["rolls"][0], expected["rolls"][1]) if roll_mode > 0 else mini(expected["rolls"][0], expected["rolls"][1])
			check(r["natural"] == picked and r["rolls"].size() == 2, "ability check keeps the correct die for mode %d" % roll_mode)
	var d := Dice.new(1)
	for i in 300:
		var r := Rules.attack_roll(d, 0, 30)
		if r["natural"] == 20:
			check(r["hit"] and r["crit"], "natural 20 always hits")
		elif r["natural"] == 1:
			check(not r["hit"], "natural 1 always misses")
		else:
			check(not r["hit"], "cannot hit AC 30 with +0 except on a 20")


func _open_doors(gen: DungeonGenerator, n: int) -> void:
	for i in n:
		if gen.doors.is_empty():
			return
		var keys: Array = gen.doors.keys()
		keys.sort()
		gen.open_door(keys[0])


func _test_generator_determinism() -> void:
	var a := DungeonGenerator.new(7)
	var b := DungeonGenerator.new(7)
	a.create_start_room()
	b.create_start_room()
	_open_doors(a, 25)
	_open_doors(b, 25)
	check(a.tiles == b.tiles, "same seed + same doors = same map")
	var c := DungeonGenerator.new(8)
	c.create_start_room()
	_open_doors(c, 25)
	check(a.tiles != c.tiles, "different seed = different map")


func _test_generator_layout() -> void:
	for s in [1, 2, 3, 42, 1234]:
		var g := DungeonGenerator.new(s)
		g.create_start_room()
		_open_doors(g, 40)
		check(g.rooms.size() > 5, "seed %d grew more than 5 rooms (%d)" % [s, g.rooms.size()])
		var overlap := false
		for i in g.rooms.size():
			for j in range(i + 1, g.rooms.size()):
				var ri: Rect2i = g.rooms[i]["rect"]
				var rj: Rect2i = g.rooms[j]["rect"]
				if ri.intersects(rj):
					overlap = true
		check(not overlap, "seed %d: no overlapping rooms" % s)
		check(not g.doors.is_empty(), "seed %d: an unexplored door always remains" % s)
		# every room is reachable from the start room
		var start: Vector2i = g.rooms[0]["center"]
		var seen := {start: true}
		var frontier: Array = [start]
		while not frontier.is_empty():
			var p: Vector2i = frontier.pop_back()
			for d in DungeonGenerator.DIRS:
				var q: Vector2i = p + d
				if not seen.has(q) and g.is_walkable(q):
					seen[q] = true
					frontier.append(q)
		var unreachable := 0
		for room in g.rooms:
			if not seen.has(room["center"]):
				unreachable += 1
		check(unreachable == 0, "seed %d: all rooms reachable (%d unreachable)" % [s, unreachable])


func _test_movement_and_ownership() -> void:
	GameState.new_game(123, ["Ava", "Bo"], 1)
	check(GameState.player_order.size() == 2, "two heroes")
	var id: String = GameState.player_order[0]
	var start: Vector2i = GameState.players[id]["pos"]
	var moved := false
	for d in DungeonGenerator.DIRS:
		var q: Vector2i = start + d
		if GameState.dungeon.get_tile(q) == DungeonGenerator.Tile.FLOOR and GameState.player_at(q).is_empty():
			GameState.handle_intent(2, {"type": "move", "dir": d, "actor": id})
			check(GameState.players[id]["pos"] == start, "a peer cannot move a hero it does not own")
			GameState.handle_intent(1, {"type": "move", "dir": d, "actor": id})
			check(GameState.players[id]["pos"] == q, "owner can move hero")
			moved = true
			break
	check(moved, "found a floor tile to move onto")
	GameState.handle_intent(1, {"type": "move", "dir": Vector2i(1, 1), "actor": id})
	check(GameState.players[id]["pos"] != start + Vector2i(1, 1) or not moved, "diagonal / malformed moves rejected")


func _test_gm_validation() -> void:
	GameState.new_game(321, ["Cy"], 1)
	var id: String = GameState.player_order[0]
	var ev := {"kind": "player_action", "text": "", "actor": id, "chain": 0}
	var blank := {"type": "none", "ability": "", "dc": 0, "monster": "", "count": 0, "item": "", "reason": ""}
	var bad := blank.duplicate()
	bad["type"] = "spawn_monster"
	bad["monster"] = "ancient_red_dragon"
	bad["count"] = 9
	GameState.apply_gm_response({"narration": "A roar!", "actions": [bad]}, ev)
	check(GameState.monsters.is_empty(), "GM cannot spawn monsters outside the table")
	check(GameState.log_entries.back()["kind"] == "gm", "narration is logged")
	var good := blank.duplicate()
	good["type"] = "spawn_monster"
	good["monster"] = "goblin"
	good["count"] = 9
	GameState.apply_gm_response({"narration": "", "actions": [good, good]}, ev)
	check(GameState.monsters.size() <= GameData.balance.gm_max_spawns_per_room, "GM spawns capped per room (%d)" % GameState.monsters.size())
	check(GameState.monsters.size() > 0 and GameState.mode == "combat", "a GM spawn starts combat")
	var before := GameState.log_entries.size()
	var chk := blank.duplicate()
	chk["type"] = "ability_check"
	chk["ability"] = "dex"
	chk["dc"] = 99
	GameState.apply_gm_response({"narration": "", "actions": [chk]}, ev)
	var last: Dictionary = GameState.log_entries.back()
	check(GameState.log_entries.size() == before + 1 and last["kind"] == "roll", "ability check is rolled by the engine")
	check("DC 30" in str(last["text"]), "DC is clamped to 30")
	GameState.apply_gm_response({"narration": 42, "actions": "not a list"}, ev)
	check(true, "malformed GM reply does not crash")


func _test_gm_roll_modes() -> void:
	var gm := GameMaster.new()
	var action_schema: Dictionary = gm.build_schema()["properties"]["actions"]["items"]
	check("mode" in action_schema["required"], "GM schema requires a roll mode on every action")
	check(action_schema["properties"]["mode"]["enum"] == ["", "normal", "advantage", "disadvantage"], "GM schema exposes only valid roll modes")
	gm.free()
	GameState.new_game(654, ["Roll"], 1)
	var id: String = GameState.player_order[0]
	var ev := {"kind": "player_action", "text": "", "actor": id, "chain": 0}
	for roll_mode in ["advantage", "disadvantage"]:
		GameState.dice = Dice.new(94)
		var twin := Dice.new(94)
		var d20_mode := 1 if roll_mode == "advantage" else -1
		var expected := twin.d20(d20_mode)
		var chk := {"type": "ability_check", "ability": "dex", "dc": 10, "mode": roll_mode, "reason": "a test of the dice"}
		GameState.apply_gm_response({"narration": "", "actions": [chk]}, ev)
		var emitted: Dictionary = GameState.recent_events.back()
		check(emitted["mode"] == roll_mode and emitted["natural"] == expected["natural"] and emitted["rolls"] == expected["rolls"], "GM %s uses the correct die and emits every roll" % roll_mode)
		check(GameState.dice.rng.state == twin.rng.state, "GM %s advances the seeded RNG exactly once" % roll_mode)
		check("with " + roll_mode in str(GameState.log_entries.back()["text"]) and str(expected["rolls"]) in str(GameState.log_entries.back()["text"]), "GM %s is explained in the roll log" % roll_mode)
	var rng_before: int = GameState.dice.rng.state
	var logs_before: int = GameState.log_entries.size()
	GameState.apply_gm_response({"narration": "", "actions": [{"type": "ability_check", "ability": "dex", "dc": 10, "mode": "double", "reason": "invalid"}]}, ev)
	check(GameState.dice.rng.state == rng_before and GameState.log_entries.size() == logs_before, "an unknown GM roll mode is rejected without rolling")
	GameState.dice = Dice.new(95)
	var normal_twin := Dice.new(95)
	var normal := normal_twin.d20()
	GameState.apply_gm_response({"narration": "", "actions": [{"type": "ability_check", "ability": "dex", "dc": 10, "reason": "older reply"}]}, ev)
	var normal_event: Dictionary = GameState.recent_events.back()
	check(normal_event["mode"] == "normal" and normal_event["natural"] == normal["natural"] and GameState.dice.rng.state == normal_twin.rng.state, "a missing mode stays compatible with older GM replies")
	GameState.new_game(655, ["Replay"], 1)
	id = GameState.player_order[0]
	ev["actor"] = id
	GameState.apply_gm_response({"narration": "", "actions": [{"type": "ability_check", "ability": "wis", "dc": 12, "mode": "advantage", "reason": "replay the roll"}]}, ev)
	var rec := GameState.recording.duplicate(true)
	rec["final_hash"] = GameState.state_hash()
	var replayed := Replay.run(rec)
	check(replayed["error"] == "" and replayed["matches"], "an advantage check replays to the identical state (%s)" % replayed["error"])


func _test_skill_checks() -> void:
	var gm := GameMaster.new()
	var action_schema: Dictionary = gm.build_schema()["properties"]["actions"]["items"]
	check("skill" in action_schema["required"], "GM schema requires a skill field on every action")
	check(action_schema["properties"]["skill"]["enum"].size() == 19 and "perception" in action_schema["properties"]["skill"]["enum"], "GM schema exposes every SRD skill plus an empty value")
	gm.free()
	GameState.new_game(656, ["Scout"], 1)
	var id: String = GameState.player_order[0]
	var hero: Dictionary = GameState.players[id]
	check(hero["skills"] == Character.build({})["skills"] and "athletics" in hero["skills"], "new heroes receive their class, background and species skill proficiencies")
	# The numbers below are the pregenerated Fighter's (Str 15, Dex 14, Wis 12).
	hero["abilities"] = {"str": 15, "dex": 14, "con": 13, "int": 10, "wis": 12, "cha": 8}
	hero["skills"] = ["athletics", "perception"]
	hero["expertise"] = []
	check(GameState.summary_for_gm(id)["party"][0]["skills"] == hero["skills"], "the GM can see the acting hero's skill proficiencies")
	var ev := {"kind": "player_action", "text": "", "actor": id, "chain": 0}
	var cases := [
		{"skill": "perception", "ability": "wis", "modifier": 3, "proficient": true, "label": "Wisdom (Perception)"},
		{"skill": "athletics", "ability": "str", "modifier": 4, "proficient": true, "label": "Strength (Athletics)"},
		{"skill": "stealth", "ability": "dex", "modifier": 2, "proficient": false, "label": "Dexterity (Stealth)"},
	]
	for c in cases:
		GameState.dice = Dice.new(96)
		var twin := Dice.new(96)
		var expected := twin.d20()
		hero["equipped"].erase("armor")   # 0.11.0: Chain Mail would give Stealth Disadvantage; the cases are about proficiency
		Inventory.refresh(hero)
		var chk := {"type": "ability_check", "ability": "cha", "skill": c["skill"], "dc": 10, "mode": "normal", "reason": "use the right training"}
		GameState.apply_gm_response({"narration": "", "actions": [chk]}, ev)
		var emitted: Dictionary = GameState.recent_events.back()
		var proficiency := 2 if c["proficient"] else 0
		check(emitted["ability"] == c["ability"] and emitted["skill"] == c["skill"], "%s derives its ability from skill data, not GM input" % c["skill"])
		check(emitted["modifier"] == c["modifier"] and emitted["proficient"] == c["proficient"] and emitted["proficiency"] == proficiency, "%s applies the correct proficiency modifier" % c["skill"])
		check(emitted["natural"] == expected["natural"] and emitted["total"] == int(expected["natural"]) + int(c["modifier"]) and GameState.dice.rng.state == twin.rng.state, "%s rolls and totals deterministically" % c["skill"])
		check(c["label"] in str(GameState.log_entries.back()["text"]) and ("(proficient)" in str(GameState.log_entries.back()["text"])) == c["proficient"], "%s is named accurately in the roll log" % c["skill"])
	var rng_before: int = GameState.dice.rng.state
	var logs_before: int = GameState.log_entries.size()
	GameState.apply_gm_response({"narration": "", "actions": [{"type": "ability_check", "ability": "", "skill": "luck", "dc": 10, "mode": "normal", "reason": "invented skill"}]}, ev)
	check(GameState.dice.rng.state == rng_before and GameState.log_entries.size() == logs_before, "an unknown GM skill is rejected without rolling")
	GameState.new_game(657, ["Replay"], 1)
	id = GameState.player_order[0]
	ev["actor"] = id
	GameState.apply_gm_response({"narration": "", "actions": [{"type": "ability_check", "ability": "", "skill": "perception", "dc": 12, "mode": "disadvantage", "reason": "replay training"}]}, ev)
	var rec := GameState.recording.duplicate(true)
	rec["final_hash"] = GameState.state_hash()
	var replayed := Replay.run(rec)
	check(replayed["error"] == "" and replayed["matches"], "a proficient skill check with disadvantage replays identically (%s)" % replayed["error"])


func _test_combat_terminates() -> void:
	for s in [11, 12, 13]:
		GameState.new_game(s, ["Dee", "Eli"], 1)
		var ev := {"kind": "player_action", "text": "", "actor": GameState.player_order[0], "chain": 0}
		GameState.apply_gm_response({"narration": "", "actions": [{"type": "spawn_monster", "ability": "", "dc": 0, "monster": "goblin", "count": 2, "item": "", "reason": ""}]}, ev)
		var steps := 0
		while GameState.mode == "combat" and not GameState.game_over and steps < 2000:
			steps += 1
			var cur := GameState.current_actor()
			var hero: Dictionary = GameState.players[cur]
			var attacked := false
			for d in DungeonGenerator.DIRS:
				if hero["has_action"] and not GameState.monster_at(hero["pos"] + d).is_empty():
					GameState.handle_intent(1, {"type": "move", "dir": d, "actor": cur})
					attacked = true
					break
			if not attacked and GameState.current_actor() == cur:
				GameState.handle_intent(1, {"type": "end_turn", "actor": cur})
		check(steps < 2000, "seed %d: combat ends (%d steps, %s)" % [s, steps, "party lost" if GameState.game_over else "party won"])


## Regression: killing a monster that acts earlier in initiative used to hand the
## turn to the next monster without it acting, stalling combat.
func _test_kill_keeps_turn() -> void:
	GameState.new_game(55, ["Gil"], 1)
	var hid: String = GameState.player_order[0]
	var hero: Dictionary = GameState.players[hid]
	var ev := {"kind": "player_action", "text": "", "actor": hid, "chain": 0}
	GameState.apply_gm_response({"narration": "", "actions": [{"type": "spawn_monster", "ability": "", "dc": 0, "monster": "zombie", "count": 2, "item": "", "reason": ""}]}, ev)
	var mids: Array = GameState.monsters.keys()
	check(mids.size() == 2, "two zombies spawned")
	if mids.size() != 2:
		return
	var victim: Dictionary = GameState.monsters[mids[0]]
	# put the victim next to the hero, before the hero in initiative, and make it easy to kill
	var spot := Vector2i.ZERO
	for d in DungeonGenerator.DIRS:
		var q: Vector2i = hero["pos"] + d
		if GameState.dungeon.is_open_floor(q) and GameState.monster_at(q).is_empty():
			spot = d
			break
	check(spot != Vector2i.ZERO, "free tile next to hero")
	GameState.move_monster(mids[0], hero["pos"] + spot)
	victim["hp"] = 1
	victim["ac"] = -50
	GameState.initiative = [mids[0], hid, mids[1]]
	GameState.turn_index = 1
	for _try in 20:
		if not GameState.monsters.has(mids[0]):
			break
		hero["has_action"] = true
		GameState.handle_intent(1, {"type": "move", "dir": spot, "actor": hid})
	check(not GameState.monsters.has(mids[0]), "victim died")
	check(GameState.current_actor() == hid, "still the hero's turn after the kill (got %s)" % GameState.current_actor())


func _test_snapshot_roundtrip() -> void:
	GameState.new_game(77, ["Fen"], 1)
	var snap := GameState.to_snapshot(true)
	var tiles_before: Dictionary = GameState.dungeon.tiles.duplicate()
	GameState.dungeon = null
	GameState.apply_snapshot(snap)
	check(GameState.dungeon != null and GameState.dungeon.tiles == tiles_before, "snapshot restores the map")
	check(GameState.player_order.size() == 1, "snapshot restores the party")


# --- Phase A: pathfinding, awareness, death saves, replay ----------------------------

## A 10x5 field with a wall at x=5 that has one gap at the bottom.
func _field_passable(p: Vector2i) -> bool:
	if p.x < 0 or p.y < 0 or p.x > 9 or p.y > 4:
		return false
	return not (p.x == 5 and p.y < 4)


func _test_pathfinder() -> void:
	var path := Pathfinder.find_path(Vector2i(0, 0), Vector2i(9, 0), _field_passable)
	check(path.size() == 17, "A* detours through the gap: 17 steps (got %d)" % path.size())
	check(not path.is_empty() and path[-1] == Vector2i(9, 0), "path ends at the goal")
	var ok := true
	var prev := Vector2i(0, 0)
	for p in path:
		if absi(p.x - prev.x) + absi(p.y - prev.y) != 1 or not _field_passable(p):
			ok = false
		prev = p
	check(ok, "every step is one tile and passable")
	check(path == Pathfinder.find_path(Vector2i(0, 0), Vector2i(9, 0), _field_passable), "A* is deterministic")
	var sealed := func(p: Vector2i) -> bool: return _field_passable(p) and p != Vector2i(5, 4)
	check(Pathfinder.find_path(Vector2i(0, 0), Vector2i(9, 0), sealed).is_empty(), "no path through a sealed wall")
	check(Pathfinder.find_path(Vector2i(0, 0), Vector2i(9, 0), _field_passable, 5).is_empty(), "search stops at its budget")
	check(Pathfinder.find_path(Vector2i(2, 2), Vector2i(2, 2), _field_passable).is_empty(), "start == goal: empty path")


func _test_line_of_sight() -> void:
	var g := DungeonGenerator.new(1)
	for x in 10:
		for y in 5:
			g.tiles[Vector2i(x, y)] = DungeonGenerator.Tile.FLOOR
	for y in 4:
		g.tiles[Vector2i(5, y)] = DungeonGenerator.Tile.WALL
	check(g.has_line_of_sight(Vector2i(0, 4), Vector2i(9, 4)), "clear row: can see")
	check(not g.has_line_of_sight(Vector2i(0, 1), Vector2i(9, 1)), "wall in the way: cannot see")
	check(g.has_line_of_sight(Vector2i(1, 0), Vector2i(4, 3)) == g.has_line_of_sight(Vector2i(4, 3), Vector2i(1, 0)), "line of sight is symmetric")


func _test_room_index() -> void:
	var g := DungeonGenerator.new(9)
	g.create_start_room()
	_open_doors(g, 30)
	var g2 := DungeonGenerator.new(9)
	g2.from_dict(g.to_dict())
	var mismatches := 0
	for p in g.tiles:
		var scan := -1
		for room in g.rooms:
			if (room["rect"] as Rect2i).has_point(p):
				scan = int(room["id"])
		if g.room_at(p) != scan or g2.room_at(p) != scan:
			mismatches += 1
	check(mismatches == 0, "room index matches a full scan, also after from_dict (%d mismatches)" % mismatches)


## The farthest room from the start, for placing creatures out of sight.
func _far_room() -> Dictionary:
	var start: Vector2i = GameState.dungeon.rooms[0]["center"]
	var best: Dictionary = {}
	var best_d := -1
	for room in GameState.dungeon.rooms:
		var c: Vector2i = room["center"]
		var dist := absi(c.x - start.x) + absi(c.y - start.y)
		if dist > best_d:
			best = room
			best_d = dist
	return best


func _grow(n: int) -> void:
	for i in n:
		if GameState.dungeon.doors.is_empty():
			return
		var keys: Array = GameState.dungeon.doors.keys()
		keys.sort()
		GameState.dungeon.open_door(keys[0])


## Steps the first hero onto any free floor tile next to it.
func _step_somewhere(id: String) -> void:
	var p: Vector2i = GameState.players[id]["pos"]
	for d in DungeonGenerator.DIRS:
		var q: Vector2i = p + d
		if GameState.dungeon.get_tile(q) == DungeonGenerator.Tile.FLOOR and GameState.player_at(q).is_empty() and GameState.monster_at(q).is_empty():
			GameState.handle_intent(1, {"type": "move", "dir": d, "actor": id})
			return


func _test_encounters_are_local() -> void:
	GameState.new_game(404, ["Ira"], 1)
	var hid: String = GameState.player_order[0]
	_grow(30)
	var far := _far_room()
	var rng := RandomNumberGenerator.new()
	rng.seed = 1
	check(GameState._spawn_monster("goblin", far, rng, false), "spawned a sleeping goblin far away")
	_step_somewhere(hid)
	check(GameState.mode == "explore", "a sleeping creature out of sight does not start a fight")
	check(GameState._spawn_monster("giant_rat", GameState.dungeon.rooms[0], rng, false), "spawned a sleeping rat in the hero's room")
	_step_somewhere(hid)
	check(GameState.mode == "combat", "a creature in the hero's room wakes and starts a fight")
	var far_in_fight := false
	for id in GameState.initiative:
		if GameState.monsters.has(id) and int(GameState.monsters[id]["room"]) == int(far["id"]):
			far_in_fight = true
	check(not far_in_fight, "the far goblin stays out of the fight")
	check(GameState.initiative.size() == 2, "initiative = the hero and the rat (got %d)" % GameState.initiative.size())


## An awake creature with no route to the party gives up, and the fight ends.
func _test_lose_track_ends_combat() -> void:
	GameState.new_game(505, ["Jo"], 1)
	var hid: String = GameState.player_order[0]
	var pocket := Vector2i(400, 400)
	GameState.dungeon.tiles[pocket] = DungeonGenerator.Tile.FLOOR
	var fake_room := {"id": -7, "rect": Rect2i(pocket, Vector2i.ONE), "entry": Vector2i.ZERO}
	var rng := RandomNumberGenerator.new()
	check(GameState._spawn_monster("hobgoblin_warrior", fake_room, rng, true), "spawned an awake hobgoblin in a sealed pocket")
	GameState._update_awareness()
	check(GameState.mode == "combat", "an awake creature starts a fight")
	for i in 6:
		if GameState.mode != "combat":
			break
		GameState.handle_intent(1, {"type": "end_turn", "actor": hid})
	check(GameState.mode == "explore", "the hobgoblin loses track and the fight ends")
	check(GameState.monsters.size() == 1 and not GameState.monsters.values()[0]["awake"], "the hobgoblin is asleep again")


## Initiative used to stop after 64 entries; big fights must still reach a hero's turn.
func _test_many_monsters_in_initiative() -> void:
	GameState.new_game(606, ["Kai"], 1)
	var hid: String = GameState.player_order[0]
	var rng := RandomNumberGenerator.new()
	for i in 100:
		var p := Vector2i(1000 + i * 3, 1000)
		GameState.dungeon.tiles[p] = DungeonGenerator.Tile.FLOOR
		GameState._spawn_monster("giant_rat", {"id": -100 - i, "rect": Rect2i(p, Vector2i.ONE), "entry": Vector2i.ZERO}, rng, true)
	var t0 := Time.get_ticks_msec()
	GameState._update_awareness()
	check(GameState.mode == "combat" and GameState.initiative.size() == 101, "101 actors in initiative")
	check(GameState.current_actor() == hid, "the hero gets a turn despite 100 monsters")
	for i in 4:
		if GameState.mode != "combat":
			break
		GameState.handle_intent(1, {"type": "end_turn", "actor": hid})
	check(GameState.mode == "explore", "all 100 lose track and the fight ends")
	check(Time.get_ticks_msec() - t0 < 2000, "100-monster fight resolves in under 2 s (%d ms)" % (Time.get_ticks_msec() - t0))


func _test_initiative_ties() -> void:
	GameState.new_game(707, ["Lu", "Mo"], 1)
	var a: String = GameState.player_order[0]
	var b: String = GameState.player_order[1]
	GameState._init_order = {a: [12, 10], b: [12, 16], "m50": [12, 16], "m7": [15, 8]}
	var ids: Array = [a, "m50", b, "m7"]
	ids.sort_custom(GameState._goes_before)
	check(ids == ["m7", b, "m50", a], "initiative: total, then Dexterity, then heroes first (got %s)" % str(ids))
	GameState._init_order.clear()


## Checks every death-save outcome against an independent roll of the same die.
func _test_death_saves() -> void:
	GameState.new_game(808, ["Nia"], 1)
	var hero: Dictionary = GameState.players[GameState.player_order[0]]
	var seen := {}
	for s in range(1, 200):
		GameState.dice = Dice.new(s)
		var twin := Dice.new(s)
		hero["hp"] = 0
		hero["death_successes"] = 0
		hero["death_failures"] = 0
		hero["stable"] = false
		hero["dead"] = false
		var n := int(twin.d20()["natural"])
		GameState._death_save(hero)
		var ok := true
		if n == 20:
			ok = hero["hp"] == 1 and hero["death_failures"] == 0
			seen["20"] = true
		elif n == 1:
			ok = hero["death_failures"] == 2
			seen["1"] = true
		elif n >= 10:
			ok = hero["death_successes"] == 1 and hero["hp"] == 0
			seen["hi"] = true
		else:
			ok = hero["death_failures"] == 1
			seen["lo"] = true
		if not ok:
			check(false, "death save with natural %d (seed %d)" % [n, s])
			return
		# play it out: always resolved within 4 more saves
		var rolls := 1
		while GameState.is_dying(hero) and rolls < 6:
			GameState._death_save(hero)
			rolls += 1
		if GameState.is_dying(hero):
			check(false, "death saves resolve within 5 rolls (seed %d)" % s)
			return
		if hero["dead"] and int(hero["death_failures"]) < 3:
			check(false, "dead only after 3 failures (seed %d)" % s)
			return
	check(seen.size() == 4, "saw natural 1, 20, a success and a failure (%s)" % str(seen.keys()))
	check(true, "death saves follow the SRD over 199 seeds")


func _test_stabilize() -> void:
	GameState.new_game(909, ["Oz", "Pia"], 1)
	var a: Dictionary = GameState.players[GameState.player_order[0]]
	var b: Dictionary = GameState.players[GameState.player_order[1]]
	var dir := Vector2i.ZERO
	for d in DungeonGenerator.DIRS:
		if GameState.dungeon.get_tile(a["pos"] + d) == DungeonGenerator.Tile.FLOOR:
			dir = d
			break
	b["pos"] = a["pos"] + dir
	b["hp"] = 0
	var start: Vector2i = a["pos"]
	for i in 50:
		if not GameState.is_dying(b):
			break
		GameState.handle_intent(1, {"type": "move", "dir": dir, "actor": a["id"]})
	check(a["pos"] == start, "tending a dying ally does not step onto them")
	check(int(b["hp"]) == 1 and not b["stable"], "stabilized out of combat, the ally comes to with 1 HP")
	b["hp"] = 0
	b["stable"] = false
	a["abilities"]["wis"] = 12
	a["skills"].append("medicine")
	GameState._try_stabilize(a, b)
	var medicine_event := {}
	for e in GameState.recent_events:
		if e.get("skill", "") == "medicine":
			medicine_event = e
	check(medicine_event.get("proficient", false) and int(medicine_event.get("proficiency", 0)) == 2 and int(medicine_event.get("modifier", 0)) == 3, "Medicine proficiency applies to stabilizing")
	check(int(b["hp"]) == 1 and not b["stable"], "a trained Medicine check stabilizes and revives the ally")


## Puts hero b on a floor tile next to hero a (out of combat). Returns the direction.
func _place_next_to(a: Dictionary, b: Dictionary) -> Vector2i:
	for d in DungeonGenerator.DIRS:
		if GameState.dungeon.get_tile(a["pos"] + d) == DungeonGenerator.Tile.FLOOR and GameState.monster_at(a["pos"] + d).is_empty():
			b["pos"] = a["pos"] + d
			return d
	return Vector2i.ZERO


func _last_event(type: String) -> Dictionary:
	for i in range(GameState.recent_events.size() - 1, -1, -1):
		if GameState.recent_events[i]["type"] == type:
			return GameState.recent_events[i]
	return {}


func _test_potions() -> void:
	# data: SRD 5.2.1 Potion of Healing, validated
	var spec := GameData.consumable_named("a potion of healing")
	check(spec != null and spec.id == "potion_of_healing" and spec.effect == "heal" and spec.amount == "2d4+2", "Potion of Healing heals 2d4+2 (SRD 5.2.1)")
	check(GameData.consumable_named("a rusted key") == null, "flavor items are not consumables")
	check("a potion of healing" in GameData.balance.starting_items, "heroes start with a potion")
	var bad: Array[String] = []
	var c := GameData.ConsumableSpec.new(GameData._Reader.new({"name": "x", "effect": "explode", "amount": "lots"}, "items.json: consumables.x", bad))
	check(c.effect == "heal" and c.amount == "1d4" and bad.size() == 2, "bad consumable effect and dice are reported (%s)" % str(bad))
	var bad_b: Array[String] = []
	var bb := GameData.Balance.new(GameData._Reader.new({"starting_items": ["", 5, "a rope"]}, "b.json", bad_b))
	check(bb.starting_items == ["a rope"] and "starting_items: every entry" in "\n".join(bad_b), "bad starting items are reported and skipped")
	var dup: Array[String] = []
	var saved_consumables := GameData.consumables.duplicate()
	GameData._load_items(GameData._Reader.new({"flavor_items": ["a"], "consumables": {"p": {"name": "a", "effect": "heal", "amount": "1d4"}, "q": {"name": "a", "effect": "heal", "amount": "1d4"}}}, "i.json", dup))
	check(GameData.consumables.size() == 1 and "used by another consumable" in "\n".join(dup), "two consumables with one name are refused")
	GameData.load_all()
	check(GameData.consumables.size() == saved_consumables.size(), "shipped consumables reload")

	GameState.new_game(1212, ["Ava", "Bo"], 1)
	var a: Dictionary = GameState.players[GameState.player_order[0]]
	var b: Dictionary = GameState.players[GameState.player_order[1]]
	var starting: Array = Array(GameData.balance.starting_items)
	var rolled_potions := 0   # 0.11.0 T4: a rolled trinket and gear come after the kit (the gear may be a potion)
	for e in a.get("rolled", []):
		if str(e["key"]) == "potion_of_healing":
			rolled_potions += int(e["n"])
		check(Inventory.count(a, str(e["key"])) >= int(e["n"]), "a new hero carries what was rolled for them: %s" % str(e))
	check(a.get("rolled", []).size() == 2, "a new hero rolls a trinket and a piece of gear (0.11.0 T4)")
	check(Inventory.count(a, "potion_of_healing") - rolled_potions == starting.count("a potion of healing") and GameState.potion_count(a) >= 1,
		"a new hero carries the starting items, potions among them, as stacks (0.11.0) (%s)" % str(a["inventory"]))
	b["inventory"] = ["a potion of healing"]   # one each from here on, whatever the starting items are
	# heal amount: always 2d4+2 (4..10), checked against a twin of the dice, capped at max HP
	var seen := {}
	for s in range(1, 120):
		GameState.dice = Dice.new(s)
		var twin := Dice.new(s)
		var expect := int(twin.roll("2d4+2")["total"])
		a["inventory"] = ["a potion of healing"]
		a["hp"] = 1   # 1 + up to 10 never passes 11 (max HP)
		var before := int(a["hp"])
		GameState.handle_intent(1, {"type": "use_item", "actor": a["id"]})
		var gained := int(a["hp"]) - before
		if gained != expect or gained < 4 or gained > 10 or not a["inventory"].is_empty():
			check(false, "potion heals 2d4+2 = %d (seed %d, gained %d)" % [expect, s, gained])
			return
		seen[gained] = true
	check(seen.size() >= 6 and seen.has(4) and seen.has(10), "heals span 4..10 over 119 seeds (%s)" % str(seen.keys()))
	var ev := _last_event("healed")
	check(ev.get("actor") == a["id"] and ev.get("by") == a["id"] and ev.get("item_id") == "potion_of_healing" and int(ev.get("hp", 0)) == int(a["hp"]), "a healed event names who, by whom, the potion and the new HP")
	a["hp"] = int(a["max_hp"]) - 1
	a["inventory"] = ["a bent tin whistle", "a potion of healing"]
	GameState.handle_intent(1, {"type": "use_item", "actor": a["id"], "item": 1})
	check(int(a["hp"]) == int(a["max_hp"]) and a["inventory"].size() == 1 and a["inventory"][0].get("name") == "a bent tin whistle", "healing is capped at max HP; item by inventory index")
	check(int(_last_event("healed")["amount"]) == 1, "the event reports HP actually regained")
	# no-ops: nothing to drink, not hurt, a flavor item, bad indexes
	var hash_before := GameState.state_hash()
	a["hp"] = 3
	GameState.handle_intent(1, {"type": "use_item", "actor": a["id"]})
	GameState.handle_intent(1, {"type": "use_item", "actor": a["id"], "item": 0})
	GameState.handle_intent(1, {"type": "use_item", "actor": a["id"], "item": 7})
	GameState.handle_intent(1, {"type": "use_item", "actor": a["id"], "item": -1})
	GameState.handle_intent(1, {"type": "use_item", "actor": a["id"], "item": 0.5})
	GameState.handle_intent(1, {"type": "use_item", "actor": a["id"], "item": [1]})
	check(int(a["hp"]) == 3 and a["inventory"].size() == 1 and a["inventory"][0].get("name") == "a bent tin whistle", "no potion: nothing happens (only a log line)")
	check(hash_before != GameState.state_hash(), "a refused use still says why in the log")
	a["hp"] = int(a["max_hp"])
	a["inventory"] = ["a potion of healing"]
	GameState.handle_intent(1, {"type": "use_item", "actor": a["id"], "item": "potion_of_healing"})
	check(a["inventory"].size() == 1, "a hero at full HP keeps the potion; item by id")
	# ownership: a peer can't make someone else's hero drink
	a["hp"] = 2
	GameState.handle_intent(2, {"type": "use_item", "actor": a["id"]})
	check(int(a["hp"]) == 2 and a["inventory"].size() == 1, "a peer can't use an item for a hero it does not own")
	GameState.handle_intent(1, {"type": "use_item", "actor": a["id"], "item": "a potion of healing"})
	check(int(a["hp"]) > 2 and a["inventory"].is_empty(), "item by name")
	# giving a potion to a dying ally revives them; the ally must be next to you
	a["inventory"] = ["a potion of healing"]
	var dir := _place_next_to(a, b)
	check(dir != Vector2i.ZERO, "found a tile next to the hero")
	b["hp"] = 0
	b["death_successes"] = 2
	b["death_failures"] = 2
	check(GameState.is_dying(b) and GameState.dying_ally_next_to(a["pos"]) == b["id"], "the UI finds the dying ally next to the hero")
	GameState.handle_intent(1, {"type": "use_item", "actor": b["id"]})
	check(int(b["hp"]) == 0 and GameState.potion_count(b) == 1, "a dying hero can't drink by themselves")
	GameState.handle_intent(1, {"type": "use_item", "actor": a["id"], "target": "h999"})
	GameState.handle_intent(1, {"type": "use_item", "actor": a["id"], "target": 5})
	check(a["inventory"].size() == 1, "an unknown target is refused")
	GameState.handle_intent(1, {"type": "use_item", "actor": a["id"], "target": b["id"]})
	check(int(b["hp"]) >= 4 and int(b["hp"]) <= 10 and not GameState.is_dying(b), "a potion given to a dying ally revives them")
	check(int(b["death_successes"]) == 0 and int(b["death_failures"]) == 0 and not b["stable"], "being healed resets death saves")
	check(a["inventory"].is_empty() and GameState.potion_count(b) == 1, "the giver's potion is used, the ally keeps theirs")
	check(not _last_event("revived").is_empty() and _last_event("healed").get("by") == a["id"], "revived and healed events are emitted")
	b["hp"] = 0
	b["dead"] = true
	a["inventory"] = ["a potion of healing"]
	GameState.handle_intent(1, {"type": "use_item", "actor": a["id"], "target": b["id"]})
	check(int(b["hp"]) == 0 and a["inventory"].size() == 1, "a potion can't bring back the dead")
	b["dead"] = false
	b["pos"] = a["pos"] + dir * 3
	GameState.handle_intent(1, {"type": "use_item", "actor": a["id"], "target": b["id"]})
	check(int(b["hp"]) == 0 and a["inventory"].size() == 1, "a potion can only be given to an ally next to you")

	# combat: on your turn only, and it uses your Bonus Action (SRD 5.2.1 Potion of Healing)
	GameState.new_game(1313, ["Cy", "Di"], 1)
	var cy: Dictionary = GameState.players[GameState.player_order[0]]
	var di: Dictionary = GameState.players[GameState.player_order[1]]
	cy["inventory"] = ["a potion of healing"]
	di["inventory"] = ["a potion of healing"]
	GameState.apply_gm_response({"narration": "", "actions": [{"type": "spawn_monster", "ability": "", "dc": 0, "monster": "zombie", "count": 1, "item": "", "reason": ""}]}, {"kind": "player_action", "text": "", "actor": cy["id"], "chain": 0})
	check(GameState.mode == "combat", "a fight started")
	var mid: String = GameState.monsters.keys()[0]
	GameState.initiative = [cy["id"], di["id"], mid]
	GameState.turn_index = 0
	cy["has_action"] = true
	cy["moves_left"] = 3
	cy["hp"] = 2
	di["hp"] = 2
	GameState.handle_intent(1, {"type": "use_item", "actor": di["id"]})
	check(int(di["hp"]) == 2 and GameState.potion_count(di) == 1, "in combat, not your turn: no potion")
	GameState.handle_intent(1, {"type": "use_item", "actor": cy["id"]})
	check(int(cy["hp"]) > 2 and cy["has_action"] and not cy["has_bonus_action"] and GameState.potion_count(cy) == 0, "drinking in combat uses the bonus action, not the action")
	check(GameState.current_actor() == cy["id"], "with moves left, the turn goes on after drinking")
	cy["inventory"] = ["a potion of healing"]
	var hp_now := int(cy["hp"])
	GameState.handle_intent(1, {"type": "use_item", "actor": cy["id"]})
	check(int(cy["hp"]) == hp_now and GameState.potion_count(cy) == 1, "no second potion once the bonus action is spent")
	cy["has_action"] = false
	cy["has_bonus_action"] = true
	cy["moves_left"] = 0
	cy["hp"] = 2
	GameState.handle_intent(1, {"type": "use_item", "actor": cy["id"]})
	check(GameState.current_actor() != cy["id"], "with no moves, no action and no bonus action left, the turn ends")
	check(_invariant_error().is_empty(), "invariants hold after potions (%s)" % _invariant_error())
	# presentation hooks
	var pr := Presenter.new()
	pr.push({"seq": 1, "type": "spawned", "actor": "h1", "pos": Vector2i(2, 2)})
	pr.push({"seq": 2, "type": "healed", "actor": "h1", "by": "h1", "item": "a potion of healing", "item_id": "potion_of_healing", "amount": 7, "rolled": 7, "hp": 9})
	var tf := func() -> Dictionary: return {"h1": Vector2i(2, 2)}
	for i in 10:
		pr.advance(0.05, tf)
	var texts: Array = pr.floaters.map(func(f): return f["text"])
	check("+7" in texts, "a heal floats +7 over the hero (%s)" % str(texts))
	check(AudioDirector.sound_for({"type": "healed", "item_id": "potion_of_healing"}, true) == ["healed_potion_of_healing", "healed"], "potion sound: item-specific first, then healed")
	check(AudioDirector.sound_for({"type": "healed"}, true) == ["healed"], "heal sound without an item id")


## Potions are inputs like any other: a game where heroes drink and share them replays exactly.
func _test_potion_replay() -> void:
	GameState.new_game(2468, ["Eve", "Fin"], 1)
	var e: Dictionary = GameState.players[GameState.player_order[0]]
	var f: Dictionary = GameState.players[GameState.player_order[1]]
	# make the state reachable through inputs only: GM spawns, then the bots fight and drink
	GameState.apply_gm_response({"narration": "", "actions": [{"type": "spawn_monster", "ability": "", "dc": 0, "monster": "hobgoblin_warrior", "count": 2, "item": "", "reason": ""}, {"type": "place_item", "ability": "", "dc": 0, "monster": "", "count": 0, "item": "a potion of healing", "reason": ""}]}, {"kind": "player_action", "text": "", "actor": e["id"], "chain": 0})
	_bot_continue(250)
	var used := 0
	for ev in GameState.recent_events:
		if ev["type"] == "healed":
			used += 1
	var drank := 0
	for op in GameState.recording.get("inputs", []):
		if op[0] == "intent" and str(op[2].get("type", "")) == "use_item":
			drank += 1
	check(drank > 0, "the bot used potions in a fight (%d use_item inputs, %d heals)" % [drank, used])
	var final := GameState.state_hash()
	var rec := GameState.recording.duplicate(true)
	rec["final_hash"] = final
	var r := Replay.run(rec)
	check(r["error"] == "" and r["matches"], "a game with potions replays exactly (%s)" % r["error"])
	check(GameState.potion_count(e) + GameState.potion_count(f) + drank >= 2, "potions are used up, not duplicated")


# --- short rests (SRD 5.2.1 Rules Glossary, Short Rest; Character Creation, Hit Point Dice) ---

## A fresh game whose start room holds no creature, with a hurt hero.
func _rest_game() -> Array:
	GameState.new_game(5150, ["Ria", "Sol"], 1, [{"class": "fighter"}, {"class": "wizard"}])
	var a: Dictionary = GameState.players[GameState.player_order[0]]
	var b: Dictionary = GameState.players[GameState.player_order[1]]
	return [a, b]


func _test_short_rest() -> void:
	check(GameData.heroes.hit_dice_per_level == 1, "one Hit Point Die per level (SRD 5.2.1)")
	check(GameData.balance.rest_safe_tiles == 8, "rest.safe_tiles loads from balance.json")
	var bad: Array[String] = []
	GameData.Balance.new(GameData._Reader.new({"rest": {"safe_tiles": -3}}, "b.json", bad))
	check("rest: safe_tiles" in "\n".join(bad), "a bad rest.safe_tiles is reported (%s)" % str(bad))
	var ab := _rest_game()
	var a: Dictionary = ab[0]
	var b: Dictionary = ab[1]
	check(int(a["hit_die"]) == 10 and int(a["hit_dice"]) == 1 and int(b["hit_die"]) == 6 and int(b["hit_dice"]) == 1, "a level-1 hero has one Hit Point Die of its class (Fighter d10, Wizard d6)")
	check(GameState.rest_problem() != "" and "hurt" in GameState.rest_problem(), "nobody hurt: no rest (%s)" % GameState.rest_problem())
	var h0 := GameState.state_hash()
	GameState.handle_intent(1, {"type": "rest", "actor": a["id"]})
	check(int(a["hit_dice"]) == 1 and _last_event("short_rest").is_empty(), "a refused rest spends nothing")
	check(GameState.state_hash() != h0, "a refused rest says why in the log")
	# the average rule: a hero missing less than one die's average keeps the die
	var con_a := Rules.ability_modifier(int(a["abilities"]["con"]))
	var avg_a := (10 + 1) / 2.0 + con_a
	a["hp"] = int(a["max_hp"]) - int(floor(avg_a - 0.5))
	check(GameState._hit_dice_to_spend(a) == 0, "missing %d HP (< average %.1f) spends no die" % [int(a["max_hp"]) - int(a["hp"]), avg_a])
	a["hp"] = 1
	check(GameState._hit_dice_to_spend(a) == 1, "badly hurt with one die: spends it")
	a["hit_dice"] = 3
	check(GameState._hit_dice_to_spend(a) == mini(3, int(floor((int(a["max_hp"]) - 1) / avg_a))), "several dice: one per average missing")
	a["hit_dice"] = 1
	# ownership: only the owner of a standing hero can call it
	GameState.handle_intent(2, {"type": "rest", "actor": a["id"]})
	check(int(a["hit_dice"]) == 1 and int(a["hp"]) == 1, "a peer can't call a rest for a hero it does not own")
	b["hp"] = 0
	b["stable"] = true
	GameState.handle_intent(1, {"type": "rest", "actor": b["id"]})
	check(int(a["hit_dice"]) == 1, "an unconscious hero can't call a rest")
	b["hp"] = int(b["max_hp"])
	b["stable"] = false
	# a dying ally blocks the rest
	b["hp"] = 0
	check("dying" in GameState.rest_problem(), "no rest while an ally is dying (%s)" % GameState.rest_problem())
	b["hp"] = int(b["max_hp"])
	# the roll: d10 + Con, at least 1, checked against a twin of the dice
	for s in range(1, 60):
		GameState.dice = Dice.new(s)
		var twin := Dice.new(s)
		var r := twin.roll_die(10)
		a["hp"] = 1
		a["hit_dice"] = 1
		GameState.handle_intent(1, {"type": "rest", "actor": a["id"]})
		var expect := mini(int(a["max_hp"]), 1 + maxi(1, r + con_a))
		if int(a["hp"]) != expect or int(a["hit_dice"]) != 0:
			check(false, "rest heals d10 + Con = %d (seed %d, hp %d, dice left %d)" % [expect, s, a["hp"], a["hit_dice"]])
			break
	var ev := _last_event("healed")
	check(ev.get("actor") == a["id"] and ev.get("item_id") == "hit_dice" and int(ev.get("dice", 0)) == 1 and ev.get("rolls", []).size() == 1 and int(ev.get("con", 99)) == con_a and int(ev.get("hit_dice", -1)) == 0, "a healed event from Hit Point Dice names the dice, rolls and Con (%s)" % str(ev))
	check(not _last_event("short_rest").is_empty() and _last_event("short_rest")["actor"] == a["id"], "a short_rest event names who called it")
	# spent dice stay spent: a second rest has nothing to spend
	a["hp"] = 1
	var before := GameState.state_hash()
	GameState.handle_intent(1, {"type": "rest", "actor": a["id"]})
	check(int(a["hp"]) == 1 and "left" in GameState.rest_problem(), "with no dice left, no rest heals (%s)" % GameState.rest_problem())
	check(before != GameState.state_hash(), "... and the log says why")
	# minimum 1 HP per die, even with a terrible Constitution
	a["hit_dice"] = 1
	a["abilities"]["con"] = 1   # modifier -5; the die never gives less than 1
	a["hp"] = 1
	GameState.dice = Dice.new(3)
	var low := Dice.new(3).roll_die(10)
	GameState.handle_intent(1, {"type": "rest", "actor": a["id"]})
	check(int(a["hp"]) == 1 + maxi(1, low - 5) and int(a["hp"]) >= 2, "each die gives at least 1 HP (rolled %d - 5)" % low)
	a["abilities"]["con"] = 13
	# every hurt hero spends, not only the one who called it
	a["hp"] = 1
	a["hit_dice"] = 1
	b["hp"] = 1
	b["hit_dice"] = 1
	GameState.handle_intent(1, {"type": "rest", "actor": a["id"]})
	check(int(a["hit_dice"]) == 0 and int(b["hit_dice"]) == 0 and int(b["hp"]) > 1, "the whole party rests together")
	# not in combat, not with a creature near
	a["hp"] = 1
	a["hit_dice"] = 1
	var rng := GameState.dungeon.rng_for("test-rest")
	check(GameState._spawn_monster("goblin", GameState.dungeon.rooms[0], rng, false), "a sleeping goblin in the start room")
	check("goblin" in GameState.rest_problem().to_lower() or "Goblin" in GameState.rest_problem(), "no rest with a creature close, even asleep (%s)" % GameState.rest_problem())
	GameState._update_awareness()
	check(GameState.mode == "combat" and "fight" in GameState.rest_problem(), "no rest in a fight (%s)" % GameState.rest_problem())
	var cur := GameState.current_actor()
	if GameState.players.has(cur):
		GameState.handle_intent(1, {"type": "rest", "actor": cur})
	check(int(a["hit_dice"]) == 1, "a rest in combat spends nothing")
	# the GM hears about it
	var heard: Array = []
	var cb := func(e): heard.append(e)
	GameState.gm_event.connect(cb)
	var ab2 := _rest_game()
	ab2[0]["hp"] = 2
	GameState.handle_intent(1, {"type": "rest", "actor": ab2[0]["id"]})
	GameState.gm_event.disconnect(cb)
	var kinds: Array = heard.map(func(e): return e["kind"])
	check("short_rest" in kinds and ab2[0]["name"] in str(heard[kinds.find("short_rest")]["text"]), "the GM is told about the rest and who regained what")
	check(int(GameState.summary_for_gm(ab2[0]["id"])["party"][0]["hit_dice"]) == 0, "the GM's STATE shows Hit Point Dice left")
	check("short_rest" in FileAccess.get_file_as_string("res://data/prompts/gm_system.md"), "gm_system.md explains the short_rest event")
	var rest_sound: Array[String] = ["short_rest"]
	var dice_sound: Array[String] = ["healed_hit_dice", "healed"]
	check(AudioDirector.sound_for({"type": "short_rest"}, true) == rest_sound, "a short rest has a sound by file name")
	check(AudioDirector.sound_for({"type": "healed", "item_id": "hit_dice"}, true) == dice_sound, "healing from Hit Point Dice falls back to the heal sound")


func _test_short_rest_saves_and_replays() -> void:
	# a bot game with rests, made only of inputs, replays exactly
	var bot := Playtest.new()
	var found := false
	for s in range(1, 30):
		var g := bot.play_game(s, ["fighter", "rogue"])
		if int(g["rests"]) > 0:
			found = true
			var rec := GameState.recording.duplicate(true)
			rec["final_hash"] = GameState.state_hash()
			var r := Replay.run(rec)
			check(r["error"] == "" and r["matches"], "seed %d: a game with %d short rests replays exactly (%s)" % [s, g["rests"], r["error"]])
			break
	check(found, "the sensible bot takes short rests on some seed")
	# saves keep the spent dice
	var ab := _rest_game()
	ab[0]["hp"] = 1   # (direct: fine for a save check, not for a replay)
	GameState.handle_intent(1, {"type": "rest", "actor": ab[0]["id"]})
	var saved := GameState.to_save().duplicate(true)
	var h := GameState.state_hash()
	GameState.new_game(1, ["X"], 1)
	check(GameState.load_save(saved) == "" and GameState.state_hash() == h and int(GameState.players[ab[0]["id"]]["hit_dice"]) == 0, "spent Hit Point Dice survive a save")
	# a format-3 save (no Hit Point Dice) migrates to a full pool, numbers unchanged
	var old: Dictionary = {"format": 3, "generator_version": GameData.dungeon.generator_version,
		"data_fingerprint": GameData.fingerprint, "state": saved.duplicate(true)}
	for hid in old["state"]["players"]:
		old["state"]["players"][hid].erase("hit_die")
		old["state"]["players"][hid].erase("hit_dice")
	var m := SaveGame.check(old)
	var mh: Dictionary = m["data"]["state"]["players"][ab[0]["id"]]
	var mw: Dictionary = m["data"]["state"]["players"][ab[1]["id"]]
	check(m["error"] == "" and int(m["data"]["format"]) == SaveGame.FORMAT, "a format-3 save migrates through 4 and 5 to the current format (%s)" % m["error"])
	check(m["data"]["state"]["setting"] == "" and m["data"]["state"]["secrets_known"] == [], "the format-3 save also gets format 4's world: the classic dungeon, no secrets known")
	check(int(mh["hit_die"]) == 10 and int(mh["hit_dice"]) == 1 and int(mw["hit_die"]) == 6 and int(mw["hit_dice"]) == 1, "migrated heroes get their class's die and a full pool")
	check(int(mh["hp"]) == int(saved["players"][ab[0]["id"]]["hp"]), "migration keeps HP as it was")
	# a replay that starts from a format-3 save fills them in too (no migration on that path)
	var rec := {"format": Replay.FORMAT, "start": {"kind": "save", "save": old["state"].duplicate(true), "generator_version": GameData.dungeon.generator_version, "debug": false, "data_fingerprint": GameData.fingerprint}, "inputs": []}
	var rr := Replay.run(rec)
	check(rr["error"] == "" and int(GameState.players[ab[0]["id"]].get("hit_dice", -1)) == 1, "a replay from a format-3 save gets Hit Point Dice (%s)" % rr["error"])


func _test_playtest_tool() -> void:
	var bot := Playtest.new()
	bot.room_goal = 6
	var one := bot.play_game(77, ["cleric", "wizard", "fighter"])
	var h1 := GameState.state_hash()
	var two := bot.play_game(77, ["cleric", "wizard", "fighter"])
	check(one == two and GameState.state_hash() == h1, "the playtest bot is deterministic per seed")
	check(int(one["rooms"]) >= 1 and one["fights"].size() >= 0 and int(one["size"]) == 3, "a playtest game reports rooms and fights (%s)" % str(one["rooms"]))
	var naive := Playtest.new()
	naive.style = "naive"
	naive.room_goal = 4
	var n := naive.play_game(5, ["fighter", "rogue"])
	check(int(n["rests"]) == 0 and int(n["steps"]) > 0, "the naive bot plays and never rests")
	check(Playtest.mixes(2).size() == GameData.classes.size() and Playtest.mixes(4)[0].size() == 4, "one mix per class leading")
	var table := Playtest.table([one, two, n])
	check("| all | 3 |" in table and "Wipes by depth" in table, "the table has a row per party size and a total")
	for f in one["fights"]:
		if int(f["rounds"]) < 1:
			check(false, "a fight lasts at least a round")
			break


# --- replay: same seed + same inputs = same game -------------------------------------

func _test_replay_determinism() -> void:
	for s in [3, 17, 4242, 90001]:
		var first := _bot_game(s, 300)
		var invariant_err: String = first["error"]
		check(invariant_err.is_empty(), "seed %d: invariants hold every step (%s)" % [s, invariant_err])
		check(int(first["rooms"]) >= 3, "seed %d: the bot explored (%d rooms)" % [s, first["rooms"]])
		var second := _bot_game(s, 300)
		check(first["hash"] == second["hash"], "seed %d: replay gives the identical final state" % s)


## Plays a seeded 2-hero game through handle_intent only (no UI): walk to doors,
## fight what wakes up, tend dying allies. Returns {hash, rooms, error}.
func _bot_game(seed_value: int, steps: int) -> Dictionary:
	GameState.new_game(seed_value, ["Ann", "Bob"], 1)
	var err := ""
	for i in steps:
		if GameState.game_over:
			break
		var id := _bot_actor()
		if id.is_empty():
			break
		var potion := _bot_potion(id)
		var d := Vector2i.ZERO if not potion.is_empty() else _bot_step(id)
		if not potion.is_empty():
			GameState.handle_intent(1, potion)
		elif d == Vector2i.ZERO:
			if GameState.mode != "combat":
				break
			GameState.handle_intent(1, {"type": "end_turn", "actor": id})
		else:
			GameState.handle_intent(1, {"type": "move", "dir": d, "actor": id})
		if err.is_empty():
			err = _invariant_error()
			if not err.is_empty():
				err = "step %d: %s" % [i, err]
	return {"hash": _state_hash(), "rooms": GameState.dungeon.rooms.size(), "error": err}


## A use_item intent when the bot should use a potion now (give it to a dying ally
## next to it, or drink it below half HP), else {}.
func _bot_potion(id: String) -> Dictionary:
	var hero: Dictionary = GameState.players[id]
	if GameState.potion_count(hero) == 0 or (GameState.mode == "combat" and not hero.get("has_bonus_action", true)):
		return {}
	var ally := GameState.dying_ally_next_to(hero["pos"])
	if not ally.is_empty():
		return {"type": "use_item", "actor": id, "target": ally}
	if int(hero["hp"]) * 2 < int(hero["max_hp"]):
		return {"type": "use_item", "actor": id}
	return {}


func _bot_actor() -> String:
	if GameState.mode == "combat":
		var cur := GameState.current_actor()
		return cur if GameState.players.has(cur) else ""
	var alive := GameState.living_players()
	return alive[0] if not alive.is_empty() else ""


func _bot_step(id: String) -> Vector2i:
	var hero: Dictionary = GameState.players[id]
	var start: Vector2i = hero["pos"]
	var combat := GameState.mode == "combat"
	var can_act: bool = hero["has_action"] or not combat
	for d in DungeonGenerator.DIRS:
		var q: Vector2i = start + d
		if can_act and (not GameState.monster_at(q).is_empty() or not GameState._dying_ally_at(q).is_empty()):
			return d
	if combat and int(hero["moves_left"]) <= 0:
		return Vector2i.ZERO
	if combat:
		for d in DungeonGenerator.DIRS:
			if not GameState.monster_at(start + d).is_empty():
				return Vector2i.ZERO   # stepping away would provoke an opportunity attack: stay
	var first := {start: Vector2i.ZERO}
	var queue: Array = [start]
	while not queue.is_empty():
		var p: Vector2i = queue.pop_front()
		if p != start:
			var goal := false
			for d in DungeonGenerator.DIRS:
				if not GameState._dying_ally_at(p + d).is_empty() or (combat and not GameState.monster_at(p + d).is_empty()):
					goal = true
			if not combat and DungeonGenerator.is_closed_door(GameState.dungeon.get_tile(p)):
				goal = true
			if goal:
				return first[p]
		if DungeonGenerator.is_closed_door(GameState.dungeon.get_tile(p)):
			continue
		for d in DungeonGenerator.DIRS:
			var q: Vector2i = p + d
			if first.has(q) or not GameState.dungeon.is_walkable(q):
				continue
			if not GameState.player_at(q).is_empty() or not GameState.monster_at(q).is_empty() or not GameState._dying_ally_at(q).is_empty():
				continue
			first[q] = d if p == start else first[p]
			queue.append(q)
	return Vector2i.ZERO


## Rules that must hold after every input. Returns "" or what broke.
func _invariant_error() -> String:
	var gs := GameState
	if gs._monster_at_tile.size() != gs.monsters.size():
		return "tile index has %d entries for %d monsters" % [gs._monster_at_tile.size(), gs.monsters.size()]
	var awake := 0
	for id in gs.monsters:
		var m: Dictionary = gs.monsters[id]
		if gs._monster_at_tile.get(m["pos"]) != id:
			return "tile index wrong for %s" % id
		if m["awake"] != gs._awake_ids.has(id):
			return "awake index wrong for %s" % id
		if m["awake"]:
			awake += 1
			if gs.mode == "combat" and not gs.initiative.has(id):
				return "awake %s is not in initiative" % id
		elif gs.initiative.has(id):
			return "sleeping %s is in initiative" % id
		if not gs.player_at(m["pos"]).is_empty():
			return "%s shares a tile with a hero" % id
	if gs.mode == "explore" and (awake > 0 or not gs.initiative.is_empty()) and not gs.game_over:
		return "exploring with %d awake monsters" % awake
	if gs.mode == "combat":
		if gs.turn_index < 0 or gs.turn_index >= gs.initiative.size():
			return "turn_index %d out of range" % gs.turn_index
		for id in gs.initiative:
			if not gs.players.has(id) and not gs.monsters.has(id):
				return "initiative holds unknown %s" % id
	var tiles := {}
	for id in gs.player_order:
		var h: Dictionary = gs.players[id]
		if int(h["hp"]) < 0 or int(h["hp"]) > int(h["max_hp"]):
			return "%s has %d HP" % [id, h["hp"]]
		if h["dead"] and int(h["hp"]) != 0:
			return "%s is dead with HP" % id
		if int(h["hp"]) > 0:
			if tiles.has(h["pos"]):
				return "two heroes on one tile"
			tiles[h["pos"]] = true
	return ""


func _state_hash() -> String:
	return GameState.state_hash()


# --- data files ----------------------------------------------------------------------

func _test_game_data() -> void:
	var errs := GameData.load_all()
	check(errs.is_empty(), "shipped data files load without errors %s" % str(errs))
	check(GameData.monsters.size() >= 6 and GameData.monsters.has("goblin"), "monsters loaded")
	check(GameData.skills.size() == 18 and GameData.skill("perception").ability == "wis" and GameData.skill("athletics").ability == "str", "all 18 SRD skills loaded with their abilities")
	check(GameData.hero_class("fighter").hit_die == 10 and GameData.hero_class("fighter").weapon == "greatsword", "fighter class loaded")
	check(GameData.fingerprint.length() == 64, "data fingerprint is a SHA-256")
	# the validator reports precise problems and falls back to safe values
	var bad: Array[String] = []
	var b := GameData.Balance.new(GameData._Reader.new({"speed_tiles": "fast", "sight_tiles": 2.5, "path_budget": 1}, "test.json", bad))
	check(b.speed_tiles == 6 and b.sight_tiles == 8 and b.path_budget == 16, "bad values fall back to defaults or clamp")
	var joined := "\n".join(bad)
	check("speed_tiles: expected a number" in joined, "reports a wrong type")
	check("sight_tiles: expected a whole number" in joined, "reports a fraction where a whole number is needed")
	check("path_budget: 1 is outside" in joined, "reports an out-of-range value")
	check("gm: missing" in joined, "reports a missing section")
	var bad2: Array[String] = []
	var m := GameData.MonsterSpec.new(GameData._Reader.new({"key": "x", "hp": "lots", "damage": "2d7"}, "m.json", bad2))
	check(m.hp == "1d6" and m.damage == "1d4", "bad dice fall back")
	check(bad2.size() >= 2 and "hp: 'lots' is not a dice expression" in "\n".join(bad2), "reports bad dice")


## Average of a dice expression ("2d8+4" -> 13.0).
func _dice_avg(expr: String) -> float:
	var d := Dice.parse(expr)
	return float(d["count"]) * (float(d["sides"]) + 1.0) / 2.0 + float(d["modifier"])


## monsters.json holds SRD 5.2.1 stat blocks (docs/LEGAL.md): every entry has every field,
## a source page, and numbers in the range the SRD gives creatures of CR 0-2.
func _test_monster_stat_blocks() -> void:
	var raw: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(GameData.MONSTERS_PATH))
	check(str(raw.get("_note", "")).contains("SRD 5.2.1") and str(raw.get("_note", "")).contains("CC-BY-4.0"), "monsters.json says it is SRD 5.2.1 (CC-BY-4.0) derived")
	var list: Array = raw.get("monsters", [])
	check(list.size() >= 20, "about 20 monsters (%d)" % list.size())
	check(GameData.monsters.size() == list.size(), "every monster loads")
	var required := ["key", "name", "cr", "ac", "hp", "speed", "dex", "attack_bonus", "damage", "_srd"]
	var page_re := RegEx.new()
	page_re.compile("^p\\. (\\d{3});")
	var key_re := RegEx.new()
	key_re.compile("^[a-z][a-z_]*$")
	var names := {}
	var problems: Array[String] = []
	for entry in list:
		var e: Dictionary = entry
		var k := str(e.get("key", "?"))
		var missing := required.filter(func(f): return not e.has(f))
		if not missing.is_empty():
			problems.append("%s: missing %s" % [k, str(missing)])
			continue
		if key_re.search(k) == null:
			problems.append("%s: key is not lower_case (art file names use it)" % k)
		if names.has(e["name"]):
			problems.append("%s: name repeated" % k)
		names[e["name"]] = true
		var page := page_re.search(str(e["_srd"]))
		if page == null or page.get_string(1).to_int() < 258 or page.get_string(1).to_int() > 364:
			problems.append("%s: _srd must start with the SRD 5.2.1 page (\"p. 258;\" to \"p. 364;\"), got '%s'" % [k, e["_srd"]])
		var cr := float(e["cr"])
		if not (cr in [0.0, 0.125, 0.25, 0.5, 1.0, 2.0]) and not (e.get("lair", false) and cr in [3.0, 4.0]):   # 0.10.0: lair creatures are CR 3-4
			problems.append("%s: CR %s is not an SRD CR of 0 to 2" % [k, cr])
		if int(e["ac"]) < 5 or int(e["ac"]) > 19:
			problems.append("%s: AC %d outside 5..19" % [k, e["ac"]])
		var hp := _dice_avg(str(e["hp"]))
		if hp < 1.0 or hp > 90.0:
			problems.append("%s: average HP %.1f outside 1..90" % [k, hp])
		if int(e["speed"]) < 1 or int(e["speed"]) > 12:
			problems.append("%s: speed %d squares outside 1..12 (5-60 ft)" % [k, e["speed"]])
		if int(e["dex"]) < 1 or int(e["dex"]) > 20:
			problems.append("%s: Dex %d outside 1..20" % [k, e["dex"]])
		# CR 0-4 creatures have proficiency +2 and an attack ability modifier of -5..+5
		if int(e["attack_bonus"]) < 0 or int(e["attack_bonus"]) > 7:
			problems.append("%s: attack bonus %+d outside +0..+7" % [k, e["attack_bonus"]])
		var dmg := _dice_avg(str(e["damage"]))
		if dmg < 1.0 or dmg > 20.0:
			problems.append("%s: average damage %.1f outside 1..20" % [k, dmg])
	check(problems.is_empty(), "every monster has all fields and SRD-sane numbers %s" % str(problems))
	check(not GameData.monsters.has("orc"), "no creature that the SRD 5.2.1 leaves out (it has no Orc stat block)")
	# spot checks against the SRD 5.2.1 stat blocks (fixed in M1: the rat had 5.1-era numbers)
	var rat := GameData.monster("giant_rat")
	check(rat.ac == 13 and rat.hp == "2d6" and rat.dex == 16 and rat.attack_bonus == 5 and rat.damage == "1d4+3" and rat.cr == 0.125, "Giant Rat matches SRD 5.2.1 p. 353")
	var sk := GameData.monster("skeleton")
	check(sk.ac == 14 and sk.hp == "2d8+4" and sk.speed == 6 and sk.attack_bonus == 5 and sk.damage == "1d6+3", "Skeleton matches SRD 5.2.1 p. 325")
	var og := GameData.monster("ogre")
	check(og != null and og.ac == 11 and og.hp == "8d10+24" and og.speed == 8 and og.attack_bonus == 6 and og.damage == "2d8+4" and og.cr == 2.0, "Ogre matches SRD 5.2.1 p. 312")


## The SRD 5.2.1 numbers the encounter roll is built on (balance.json encounters): the
## XP Budget per Character table (Gameplay Toolbox, Combat Encounter Difficulty, Step 2),
## Experience Points by Challenge Rating (Monsters), the budget sum, and validation.
func _test_encounter_budget() -> void:
	var b := GameData.balance
	check(b.xp_budget.size() == 20, "XP Budget per Character covers levels 1-20")
	check(b.xp_budget_per_character(1, "low") == 50 and b.xp_budget_per_character(1, "moderate") == 75 and b.xp_budget_per_character(1, "high") == 100, "level 1: 50 / 75 / 100 XP (SRD 5.2.1)")
	check(b.xp_budget_per_character(3, "high") == 400 and b.xp_budget_per_character(5, "low") == 500 and b.xp_budget_per_character(5, "high") == 1100, "levels 3 and 5 match the SRD table")
	check(b.xp_budget_per_character(12, "moderate") == 3700 and b.xp_budget_per_character(20, "low") == 6400 and b.xp_budget_per_character(20, "moderate") == 13200 and b.xp_budget_per_character(20, "high") == 22000, "levels 12 and 20 match the SRD table")
	check(b.xp_budget_per_character(25, "high") == 22000 and b.xp_budget_per_character(0, "low") == 50, "levels outside 1-20 use the nearest row")
	var srd_xp := {0.125: 25, 0.25: 50, 0.5: 100, 1.0: 200, 2.0: 450, 3.0: 700, 5.0: 1800, 10.0: 5900, 30.0: 155000}
	var wrong: Array = []
	for cr in srd_xp:
		if b.xp_for_cr(cr) != srd_xp[cr]:
			wrong.append("CR %s: %d" % [cr, b.xp_for_cr(cr)])
	check(wrong.is_empty(), "XP by CR matches the SRD's Experience Points by Challenge Rating %s" % str(wrong))
	var off: Array = GameData.monsters.values().filter(func(m): return m.xp != b.xp_for_cr(m.cr) or m.xp <= 0).map(func(m): return m.key)
	check(off.is_empty(), "every creature is worth the XP for its CR %s" % str(off))
	check(GameData.monster("goblin").xp == 50 and GameData.monster("hobgoblin_warrior").xp == 100 and GameData.monster("ogre").xp == 450, "Goblin Warrior 50 XP, Hobgoblin Warrior 100, Ogre 450")
	check(GameData.parse_cr("1/8") == 0.125 and GameData.parse_cr("1/2") == 0.5 and GameData.parse_cr("3") == 3.0 and GameData.parse_cr("x") < 0.0 and GameData.parse_cr("1/0") < 0.0, "Challenge Ratings parse as the SRD writes them")
	# The budget is the XP Budget per Character summed over the party, times the band's share.
	var keep: Array = b.difficulty_bands
	var keep_shares: Array = [b.share_by_level, b.share_by_party_size]
	b.share_by_level = []
	b.share_by_party_size = []
	b.difficulty_bands = [{"from_depth": 0, "difficulty": "moderate", "share": 1.0}, {"from_depth": 5, "difficulty": "high", "share": 0.5}]
	check(GameState.encounter_budget(0, [1, 1, 1, 1]) == 300.0, "four level-1 heroes, Moderate: 4 x 75 = 300 XP")
	check(GameState.encounter_budget(0, [1, 1]) == 150.0 and GameState.encounter_budget(0, [1]) == 75.0, "the budget scales with the number of heroes")
	check(GameState.encounter_budget(0, [1, 3]) == 300.0, "mixed levels: each hero counts for its own level (75 + 225)")
	check(GameState.encounter_budget(7, [1, 1, 1]) == 150.0, "a deeper band's difficulty and share apply (3 x 100 x 0.5)")
	check(GameState.encounter_budget(0, [1, 1], true) == 150.0 * b.breather_share, "a breather spends breather_share of the budget")
	check(GameState.encounter_budget(0, []) == 0.0, "no heroes, no budget")
	b.share_by_level = [1.0, 0.5]
	b.share_by_party_size = [1.0, 2.0]
	check(GameState.encounter_budget(0, [1, 1]) == 300.0 and GameState.encounter_budget(0, [2, 2]) == 2 * 150 * 0.5 * 2.0 and GameState.encounter_budget(0, [1, 2]) == (75 + 150) * 2.0,
		"share_by_level (by the lowest hero's level) and share_by_party_size multiply the budget")
	check(GameState.encounter_budget(0, [5, 5, 5]) == 3 * 750 * 0.5 * 2.0, "levels and sizes past the tables use their last rows")
	b.share_by_level = keep_shares[0]
	b.share_by_party_size = keep_shares[1]
	b.difficulty_bands = keep
	check(b.band_for(0) == b.difficulty_bands[0] and b.band_for(100000) == b.difficulty_bands[-1], "depth bands cover every depth")
	# validation of the encounter keys
	var bad: Array[String] = []
	var raw := {"encounters": {"xp_by_cr": {"1/8": 25, "1/4": 10, "lots": 3, "1": "x"},
		"xp_budget_per_character": {"1": [50, 75, 100], "2": [100, 50, 200], "4": [1, 2, 3]},
		"difficulty_by_depth": [{"from_depth": 2, "difficulty": "deadly", "share": 1.0}, {"from_depth": 0, "difficulty": "low", "share": 1.0}]}}
	var vb := GameData.Balance.new(GameData._Reader.new(raw, "t.json", bad))
	var joined := "\n".join(bad)
	check("xp_by_cr: lots: is not a Challenge Rating" in joined and "xp_by_cr: 1: expected whole XP" in joined, "reports a bad CR or XP")
	check("XP must not drop as CR rises" in joined, "reports XP that drops as CR rises")
	check("xp_budget_per_character: 2: expected [low, moderate, high]" in joined and "xp_budget_per_character: 4: is not a level in an unbroken run from 1" in joined, "reports a bad or stray budget row")
	check("difficulty: 'deadly' is not one of low, moderate, high" in joined and "the first band must start at depth 0" in joined and "does not come after the band before" in joined, "reports bad difficulty bands")
	check(vb.xp_budget.size() == 2 and vb.xp_budget[1] == [50, 75, 100] and vb.difficulty_bands.size() == 1 and vb.band_for(9)["difficulty"] == "low", "bad rows fall back to safe values")
	# the by-level tables (encounters at higher levels)
	var bad2: Array[String] = []
	var raw2 := {"encounters": {"max_cr_by_level": {"1": "1/8", "2": "1/16x", "3": "1/4", "4": "1/8", "6": 2},
		"min_spend_by_level": {"1": 0, "2": 1.5}, "share_by_level": {"1": 0.5, "2": 9}, "leaders": {"from_level": 3, "chance": 0.5, "share": 2.0}}}
	var vb2 := GameData.Balance.new(GameData._Reader.new(raw2, "t2.json", bad2))
	var joined2 := "\n".join(bad2)
	check("max_cr_by_level: 2: expected a Challenge Rating" in joined2 and "max_cr_by_level: 4: CR 1/8 is below level 3's" in joined2 and "max_cr_by_level: 6: is not a level in an unbroken run from 1" in joined2,
		"reports a bad, dropping or stray CR cap by level")
	check("min_spend_by_level: 2: expected a number from 0 to 1" in joined2 and "share_by_level: 2: expected a number from 0 to 4" in joined2 and "leaders: share" in joined2,
		"reports a bad minimum spend, level share or leader share")
	check(vb2.max_cr_by_level == [0.125, 0.125, 0.25, 0.25] and vb2.min_spend_by_level == [0.0, 0.0] and vb2.share_by_level == [0.5, 0.5],
		"bad by-level rows fall back to the row before (%s)" % str(vb2.max_cr_by_level))
	check(is_equal_approx(vb2.max_cr_for(0, 3), 0.25) and is_equal_approx(vb2.max_cr_for(40, 3), vb2.max_cr_base + vb2.max_cr_per_depth * 40) and is_equal_approx(vb2.max_cr_for(0, 9), 0.25),
		"a room's CR cap is the higher of the depth's and the party level's (the last row past the table)")
	var empty := GameData.Balance.new(GameData._Reader.new({}, "e.json", bad))
	check(empty.xp_budget.size() == 1 and empty.difficulty_bands.size() == 1 and empty.xp_for_cr(1.0) == -1, "missing tables fall back without crashing")
	check(empty.max_cr_by_level.is_empty() and empty.min_spend_for(5) == 0.0 and empty.share_for(5) == 1.0 and empty.share_for_size(4) == 1.0 and empty.leader_from_level == 0,
		"without the by-level tables and leaders, depth alone decides (as before levels)")
	# A creature whose CR the table lacks is reported (and still gets some XP).
	var errs_before := GameData.errors.size()
	GameData._load_monsters(GameData._Reader.new({"monsters": [{"key": "odd", "name": "Odd", "cr": 0.3, "ac": 10, "hp": "1d6", "speed": 6, "dex": 10, "attack_bonus": 0, "damage": "1d4"}],
		"defenses": {"odd": {"saves": {"str": 0, "dex": 0, "con": 0, "int": 0, "wis": 0, "cha": 0}, "damage_type": "slashing"}}, "traits": {"odd": {"type": "beast", "size": "medium"}}}, "m.json", GameData.errors))
	check(GameData.errors.size() == errs_before + 1 and "cr: 0.3 has no XP" in GameData.errors[-1] and GameData.monster("odd").xp > 0, "a CR missing from xp_by_cr is reported")
	GameData.load_all()


## Samples many rooms at several depths and party sizes through the real encounter roll:
## groups stay within the XP budget, the CR cap and the group limits, grow with the party
## and with depth, and draw on the whole list. Prints the table in docs/DATA.md. The heroes are
## level 1 at every depth, so min_spend_by_level (0.8.0: level 1 spends at least 0.6 of the
## budget, which at depth 14 leaves only the strongest kinds) is off here: the variety the
## depth itself offers is checked; test_levels.gd checks min_spend_by_level.
func _test_encounter_sampling() -> void:
	var b := GameData.balance
	var spend_kept: Array = b.min_spend_by_level.duplicate()
	b.min_spend_by_level = []
	var report: Array[String] = ["| depth | difficulty | max CR | party | budget XP | kinds | largest group | mean group XP | mean creatures | breathers |", "|---|---|---|---|---|---|---|---|---|---|"]
	var bad: Array[String] = []
	var kinds_at := {}
	var mean_xp := {}
	for depth: int in [0, 2, 4, 6, 8, 14]:
		var max_cr: float = b.max_cr_base + b.max_cr_per_depth * depth
		var allowed: Array = GameData.monsters.values().filter(func(m): return m.cr <= max_cr + 0.0001)
		var cheapest: int = allowed.map(func(m): return m.xp).min()
		for size: int in [1, 2, 3, 4, 6]:
			var levels: Array = []
			levels.resize(size)
			levels.fill(1)
			var budget := GameState.encounter_budget(depth, levels)
			var rooms := 0
			var kinds := {}
			var most := 0
			var total_xp := 0
			var creatures := 0
			var breathers := 0
			for i in 3000:
				var rng := RandomNumberGenerator.new()
				rng.seed = hash("sample:%d:%d" % [depth, i])
				var g := GameState.roll_monster_group(rng, depth, levels)
				if g.is_empty():
					continue
				rooms += 1
				var spec := GameData.monster(g["key"])
				var n := int(g["count"])
				kinds[g["key"]] = true
				most = maxi(most, n)
				total_xp += spec.xp * n
				creatures += n
				if g["breather"]:
					breathers += 1
				if spec.cr > max_cr + 0.0001:
					bad.append("depth %d: %s CR %s over the cap %s" % [depth, g["key"], spec.cr, max_cr])
				if n < 1 or n > b.max_group or n > b.max_per_character * size:
					bad.append("depth %d, party %d: group of %d" % [depth, size, n])
				if spec.xp * n > float(g["budget"]) + 0.0001 and not (n == 1 and spec.xp == cheapest):
					bad.append("depth %d, party %d: %d x %s = %d XP over the budget %s" % [depth, size, n, g["key"], spec.xp * n, g["budget"]])
				if n < b.max_per_character * size and n < b.max_group and spec.xp * (n + 1) <= float(g["budget"]) + 0.0001:
					bad.append("depth %d, party %d: %d x %s leaves room for one more" % [depth, size, n, g["key"]])
				if int(g["xp"]) != spec.xp * n:
					bad.append("depth %d: the group's xp field is wrong" % depth)
			if size == 4:
				kinds_at[depth] = kinds.size()
			mean_xp[Vector2i(depth, size)] = float(total_xp) / maxf(1.0, rooms)
			report.append("| %d | %s | %s | %d | %s | %d | %d | %.0f | %.1f | %d%% |" % [depth, b.band_for(depth)["difficulty"], _cr_text(max_cr), size, str(budget), kinds.size(), most,
				mean_xp[Vector2i(depth, size)], float(creatures) / maxf(1.0, rooms), roundi(100.0 * breathers / maxf(1.0, rooms))])
			var share := float(rooms) / 3000.0
			if absf(share - b.monster_chance) > 0.05:
				bad.append("depth %d: %.0f%% of rooms have monsters, expected about %.0f%%" % [depth, share * 100.0, b.monster_chance * 100.0])
			if rooms > 0 and absf(float(breathers) / rooms - b.breather_chance) > 0.05:
				bad.append("depth %d: %.0f%% breathers, expected about %.0f%%" % [depth, 100.0 * breathers / rooms, b.breather_chance * 100.0])
	print("  encounter sampling (3000 rooms per row, level-1 heroes):\n    " + "\n    ".join(report))
	check(bad.is_empty(), "sampled encounters fit the XP budget, the CR cap and the group limits %s" % str(bad.slice(0, 5)))
	var grows := true
	for depth: int in [2, 4, 6, 8, 14]:
		grows = grows and mean_xp[Vector2i(depth, 2)] < mean_xp[Vector2i(depth, 3)] and mean_xp[Vector2i(depth, 3)] < mean_xp[Vector2i(depth, 4)]
	check(grows, "from depth 2 a bigger party meets more XP of creatures (2 < 3 < 4 heroes)")
	check(mean_xp[Vector2i(0, 3)] <= mean_xp[Vector2i(4, 3)] and mean_xp[Vector2i(4, 3)] <= mean_xp[Vector2i(14, 3)], "deeper rooms hold more XP of creatures")
	var options := func(d: int) -> int:
		return GameData.monsters.values().filter(func(m): return m.cr <= b.max_cr_base + b.max_cr_per_depth * d + 0.0001 and GameData.in_common_pool(m.key)).size()   # 0.12.0: biome_only creatures come with their biomes' weights
	check(kinds_at[0] == options.call(0) and kinds_at[14] == options.call(14), "every creature within the CR cap turns up for four heroes (%d at depth 0, %d at depth 14)" % [kinds_at[0], kinds_at[14]])
	check(kinds_at[0] < kinds_at[6] and kinds_at[6] <= kinds_at[14], "deeper rooms draw on more kinds of creature")
	b.min_spend_by_level = spend_kept
	for size: int in [1, 4]:
		var levels: Array = []
		levels.resize(size)
		levels.fill(1)
		var r1 := RandomNumberGenerator.new()
		r1.seed = 99
		var r2 := RandomNumberGenerator.new()
		r2.seed = 99
		check(GameState.roll_monster_group(r1, 6, levels) == GameState.roll_monster_group(r2, 6, levels), "the encounter roll is deterministic per seed (%d heroes)" % size)
	# Three draws when a group comes, one when the room stays empty (as before the XP
	# budget: chance, kind, count), so the spawn and item rolls start at the same point.
	var draws_ok := true
	for i in 200:
		var r := RandomNumberGenerator.new()
		r.seed = hash("draws:%d" % i)
		var g := GameState.roll_monster_group(r, 4, [1, 1, 1])
		var expect := RandomNumberGenerator.new()
		expect.seed = r.seed
		expect.randf()   # monster_chance
		if not g.is_empty():
			expect.randf()   # breather
			expect.randi()   # kind
		draws_ok = draws_ok and r.state == expect.state
	check(draws_ok, "the encounter roll takes 3 RNG draws for a group (chance, breather, kind), 1 for an empty room")


## A room is built for the party standing when its door opens: _populate_room reads the
## heroes in the game (not dead), and a hero who joins later changes no room already open.
func _test_encounters_scale_with_party() -> void:
	var bigger := 0
	var smaller := 0
	for s in range(1, 300):
		var counts: Array = []
		for size in [2, 4]:
			var names: Array = []
			for i in size:
				names.append("H%d" % i)
			GameState.new_game(s, names, 1)
			var before := GameState.monsters.size()
			GameState._populate_room(GameState.dungeon.rooms[0])
			counts.append(GameState.monsters.size() - before)
		if counts[1] > counts[0]:
			bigger += 1
		elif counts[1] < counts[0]:
			smaller += 1
	check(bigger > 0 and smaller == 0, "the same room holds more creatures for 4 heroes than for 2 (%d seeds more, %d fewer)" % [bigger, smaller])
	GameState.new_game(4242, ["A", "B"], 1)
	check(GameState.party_levels() == [1, 1], "party_levels: one entry per hero")
	_bot_continue(150)
	var seen := GameState.monsters.duplicate(true)
	var rooms_open := GameState.dungeon.rooms.size()
	GameState.add_player("Late", 3)
	check(GameState.monsters == seen and GameState.dungeon.rooms.size() == rooms_open, "a hero joining mid-delve changes no room already open")
	check(GameState.party_levels().size() == 3, "the next room is built for three")
	GameState.players[GameState.player_order[0]]["dead"] = true
	check(GameState.party_levels().size() == 2, "a dead hero no longer counts")
	GameState.players[GameState.player_order[0]]["dead"] = false
	_bot_continue(150)
	var rec := GameState.recording.duplicate(true)
	rec["final_hash"] = GameState.state_hash()
	var r := Replay.run(rec)
	check(r["error"] == "" and r["matches"], "a delve whose party grew mid-way replays exactly (%s)" % r["error"])


static func _cr_text(cr: float) -> String:
	var whole := int(floor(cr + 0.0001))
	var frac := cr - whole
	if frac < 0.0001:
		return str(whole)
	for d: int in [2, 4, 8, 16, 32]:
		var n := roundi(frac * d)
		if absf(frac * d - n) < 0.0001:
			return ("%d " % whole if whole > 0 else "") + "%d/%d" % [n, d]
	return str(snappedf(cr, 0.01))


# --- input ---------------------------------------------------------------------------

func _test_input_bindings() -> void:
	var errs := InputBindings.apply(null)
	check(errs.is_empty(), "default bindings load without errors %s" % str(errs))
	for action in ["move_up", "move_down", "move_left", "move_right", "end_turn", "switch_hero", "talk", "cancel", "restart"]:
		check(InputMap.has_action(action) and InputMap.action_get_events(action).size() >= 2, "%s has keyboard and controller bindings" % action)
	for action in ["use_item", "use_gear", "rest", "help_action"]:   # 0.9.0: on a pad, the action bar (LB/RB walk it, A presses)
		check(InputMap.has_action(action) and InputBindings.pad_via.get(action, "") == "bar_next", "%s has its key and the bar's way on a pad" % action)
	var w := InputBindings.parse("key:W") as InputEventKey
	check(w != null and w.physical_keycode == KEY_W and w.keycode == KEY_NONE, "letters bind by physical key")
	var sp := InputBindings.parse("key:Space") as InputEventKey
	check(sp != null and sp.keycode == KEY_SPACE, "named keys bind by keycode")
	var pad := InputBindings.parse("joy_button:dpad_up") as InputEventJoypadButton
	check(pad != null and pad.button_index == JOY_BUTTON_DPAD_UP, "controller buttons by name")
	var ax := InputBindings.parse("joy_axis:left_y-") as InputEventJoypadMotion
	check(ax != null and ax.axis == JOY_AXIS_LEFT_Y and ax.axis_value < 0, "stick directions")
	for bad in ["key:NotAKey", "joy_button:z", "joy_axis:left_y", "nonsense", "joy_button:99"]:
		check(InputBindings.parse(bad) == null, "rejects '%s'" % bad)
	# a real key event reaches the action
	var ev := InputEventKey.new()
	ev.keycode = KEY_W
	ev.physical_keycode = KEY_W
	ev.pressed = true
	check(ev.is_action_pressed("move_up"), "pressing W triggers move_up")
	var q := InputEventKey.new()
	q.keycode = KEY_Q
	q.physical_keycode = KEY_Q
	q.pressed = true
	check(q.is_action_pressed("use_item"), "pressing Q triggers use_item")
	# every game action has its own key and its own controller input (InputBindings.SHAREABLE: pairs that never listen at once, like Esc for cancel and pause, may share)
	var owner := {}
	var clashes: Array = []
	var no_pad: Array = []
	for action in InputBindings.bindings:
		if action.begins_with("debug_") or action.begins_with("quick_") or action == "save_replay":
			continue
		var has_pad := false
		for b in InputBindings.bindings[action]:
			has_pad = has_pad or not str(b).begins_with("key:")
			if owner.has(b) and not InputBindings.shareable(owner[b], action):
				clashes.append("%s: %s and %s" % [b, owner[b], action])
			owner[b] = action
		if not has_pad and not (InputBindings.pad_via.has(action) and InputBindings.slots(InputBindings.pad_via[action], "pad").size() > 0):
			no_pad.append(action)   # pad_via: Preserve Life through the second class feature, the spell keys and Inspiration through the wheel
	check(clashes.is_empty(), "no two actions share a key or a pad input %s" % str(clashes))
	check(no_pad.is_empty(), "every game action has a controller input %s" % str(no_pad))
	check(Hints.keys_for("sheet") == "I (right stick up)" and Hints.keys_for("search") == "E (right stick down)" and Hints.keys_for("class_action_2") == "V (pad left stick)",
		"the sheet, search and the second class feature have their own pad inputs (%s, %s, %s)" % [Hints.keys_for("sheet"), Hints.keys_for("search"), Hints.keys_for("class_action_2")])
	check(InputBindings.axis_name("left_y-") == "left stick up" and InputBindings.axis_name("right_trigger+") == "pad right trigger", "stick and trigger names read as players say them")
	var help := InputBindings.help_text()
	var wrapped := InputBindings.help_text_wrapped()
	check(wrapped.replace("\u00a0", " ").replace("   ", "  ") == help and not "X: disengage" in wrapped and "X:\u00a0disengage" in wrapped,
		"the HUD's help line wraps only between pairs (non-breaking spaces inside each)")
	for part in ["E: search", "I: sheet", "C/V: class", "Esc: menu"]:
		check(part in help, "the help line names %s" % part)
	check("Q: potion" in InputBindings.help_text(), "the help line names the potion key")
	check("Z: short rest" in InputBindings.help_text(), "the help line names the rest key")
	# the player's override replaces the defaults for that action only
	var cfg := ConfigFile.new()
	cfg.set_value("input", "end_turn", "key:Enter, joy_button:start")
	cfg.set_value("input", "talk", "key:Bogus")
	errs = InputBindings.apply(cfg)
	check(errs.size() == 1 and "talk" in errs[0], "a bad override is reported (%s)" % str(errs))
	var space := InputEventKey.new()
	space.keycode = KEY_SPACE
	space.pressed = true
	var enter := InputEventKey.new()
	enter.keycode = KEY_ENTER
	enter.pressed = true
	check(enter.is_action_pressed("end_turn") and not space.is_action_pressed("end_turn"), "override rebinds end_turn to Enter")
	check(InputBindings.describe("end_turn") == "Enter / pad start", "describe() reads bindings for players (%s)" % InputBindings.describe("end_turn"))
	InputBindings.apply(null)


func _test_move_repeater() -> void:
	var r := MoveRepeater.new(0.2, 0.1)
	check(r.press(Vector2i.UP) == Vector2i.UP, "a press moves at once")
	check(r.tick(0.15, true) == Vector2i.ZERO, "no repeat before the delay")
	check(r.tick(0.06, true) == Vector2i.UP, "repeats after the delay")
	check(r.tick(0.05, true) == Vector2i.ZERO and r.tick(0.06, true) == Vector2i.UP, "then every interval")
	check(r.tick(5.0, true) == Vector2i.UP and r.tick(0.01, true) == Vector2i.ZERO, "a frame hitch fires one step, not a burst")
	r.press(Vector2i.LEFT)
	r.release(Vector2i.UP)
	check(r.held() == Vector2i.LEFT, "releasing an old direction keeps the new one")
	check(r.tick(1.0, false) == Vector2i.ZERO and r.held() == Vector2i.ZERO, "letting go stops the repeat")


# --- events and presentation ---------------------------------------------------------

## Rebuilding every token's position from the event stream alone must land exactly
## where the rules put it: the presentation can't drift from the game.
func _test_event_stream_complete() -> void:
	for s in [3, 4242]:
		var pos := {}
		var dead := {}
		var seqs: Array = []
		var on_event := func(ev: Dictionary) -> void:
			seqs.append(ev["seq"])
			match ev["type"]:
				"reset":
					pos.clear()
					dead.clear()
				"spawned":
					pos[ev["actor"]] = ev["pos"]
				"moved":
					pos[ev["actor"]] = ev["to"]
				"monster_die":
					dead[ev["actor"]] = true
					pos.erase(ev["actor"])
				"descend":
					pos.clear()   # a new level: everything above is gone; the heroes are spawned below
		GameState.game_event.connect(on_event)
		var result := _bot_game(s, 300)
		GameState.game_event.disconnect(on_event)
		var wrong := 0
		for id in GameState.players:
			if pos.get(id) != GameState.players[id]["pos"]:
				wrong += 1
		for id in GameState.monsters:
			if pos.get(id) != GameState.monsters[id]["pos"]:
				wrong += 1
		var extra := pos.size() - GameState.players.size() - GameState.monsters.size()
		check(wrong == 0 and extra == 0, "seed %d: events alone reproduce every position (%d wrong, %d extra)" % [s, wrong, extra])
		var ordered := true
		for i in range(1, seqs.size()):
			if int(seqs[i]) != int(seqs[i - 1]) + 1:
				ordered = false
		check(ordered and seqs.size() > 50, "seed %d: event seq numbers are gapless (%d events)" % [s, seqs.size()])
		check(result["error"].is_empty(), "seed %d: still no invariant errors" % s)


func _test_presenter_playback() -> void:
	var pr := Presenter.new()
	var truth := {"h1": Vector2i(3, 0), "m1": Vector2i(5, 0)}
	var tf := func() -> Dictionary: return truth
	pr.push({"seq": 1, "type": "spawned", "actor": "h1", "pos": Vector2i(0, 0)})
	pr.push({"seq": 2, "type": "spawned", "actor": "m1", "pos": Vector2i(5, 0)})
	for i in 3:
		pr.push({"seq": 3 + i, "type": "moved", "actor": "h1", "from": Vector2i(i, 0), "to": Vector2i(i + 1, 0)})
	var played: Array = []
	pr.played.connect(func(ev): played.append(ev["seq"]))
	pr.advance(0.0, tf)
	check(pr.visual["h1"] == Vector2(0, 0), "a move doesn't show before time passes")
	pr.advance(0.045, tf)
	var mid: Vector2 = pr.visual["h1"]
	check(mid.x > 0.0 and mid.x < 1.0, "mid-move the token is between tiles (%s)" % str(mid))
	for i in 20:
		pr.advance(0.05, tf)
	check(pr.visual["h1"] == Vector2(3, 0) and not pr.busy(), "playback ends where the rules are")
	check(played == [1, 2, 3, 4, 5], "events play in order (%s)" % str(played))
	# a long queue catches up: 30 moves (2.7 s at normal speed) finish well under that
	for i in 30:
		pr.push({"seq": 10 + i, "type": "moved", "actor": "m1", "from": Vector2i(5, i), "to": Vector2i(5, i + 1)})
	truth["m1"] = Vector2i(5, 30)
	var t := 0.0
	while pr.busy() and t < 5.0:
		pr.advance(1.0 / 60.0, tf)
		t += 1.0 / 60.0
	check(t < 1.5, "a backlog of 30 moves catches up in %.2f s (< 1.5 s)" % t)
	# kills keep the dead monster on screen until its death plays
	pr.push({"seq": 50, "type": "attack", "attacker": "h1", "target": "m1", "hit": true, "crit": true, "damage": 9, "natural": 20})
	pr.push({"seq": 51, "type": "monster_die", "actor": "m1", "key": "hobgoblin_warrior", "name": "Hobgoblin Warrior", "pos": Vector2i(5, 30)})
	truth.erase("m1")
	check(pr.ghosts.has("m1"), "a dying monster is kept as a ghost")
	for i in 30:
		pr.advance(0.05, tf)
	check(not pr.ghosts.has("m1") and not pr.visual.has("m1"), "the ghost is gone after its death plays")
	check(pr.floaters.is_empty() or pr.floaters[0]["text"] == "CRIT 9", "a crit shows its damage")
	pr.push({"seq": 60, "type": "reset"})
	check(pr.visual.is_empty() and not pr.busy(), "reset clears the view")


const TEST_ART := "user://test_art/"


func _write_png(path: String, size: Vector2i, color: Color) -> void:
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var img := Image.create_empty(size.x, size.y, false, Image.FORMAT_RGBA8)
	img.fill(color)
	img.save_png(path)


func _remove_tree(dir: String) -> void:
	var da := DirAccess.open(dir)
	if da == null:
		return
	for f in da.get_files():
		da.remove(f)
	for sub in da.get_directories():
		_remove_tree(dir.path_join(sub))
	DirAccess.remove_absolute(dir)


func _test_audio_looping() -> void:
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = 1000
	var data := PackedByteArray()
	data.resize(2000)
	wav.data = data
	AudioDirector.set_looping(wav, true)
	check(wav.loop_mode == AudioStreamWAV.LOOP_FORWARD and wav.loop_end == 1000, "wav loops over its whole length")
	AudioDirector.set_looping(wav, false)
	check(wav.loop_mode == AudioStreamWAV.LOOP_DISABLED, "wav looping can be turned off")
	var ogg := AudioStreamOggVorbis.new()
	AudioDirector.set_looping(ogg, true)
	check(ogg.loop, "ogg loops")


func _test_asset_library() -> void:
	_remove_tree(TEST_ART)
	_write_png(TEST_ART + "tiles/floor.png", Vector2i(32, 32), Color.RED)
	_write_png(TEST_ART + "tiles/floor_2.png", Vector2i(32, 32), Color.GREEN)
	_write_png(TEST_ART + "tiles/floor_4.png", Vector2i(32, 32), Color.BLUE)   # after a gap: ignored
	_write_png(TEST_ART + "tiles/wall.png", Vector2i(32, 32), Color.GRAY)
	_write_png(TEST_ART + "regions/sewers/tiles/wall.png", Vector2i(32, 32), Color.DARK_GREEN)
	var lib := AssetLibrary.new(TEST_ART, true)
	var floors := lib.textures("tiles/floor")
	check(floors.size() == 2, "variants stop at the first gap (got %d)" % floors.size())
	check(floors.size() == 2 and (floors[0] as Texture2D).get_image().get_pixel(0, 0) == Color.RED, "base file is variant 1")
	check(lib.textures("tiles/nothing_here").is_empty(), "a missing file gives no textures")
	check(lib.textures("tiles/floor")[0] == floors[0], "lookups are cached")
	var wall := lib.first_textures(["regions/sewers/tiles/wall", "tiles/wall"])
	check(not wall.is_empty() and (wall[0] as Texture2D).get_image().get_pixel(0, 0) == Color.DARK_GREEN, "region art wins over the default")
	wall = lib.first_textures(["regions/caverns/tiles/wall", "tiles/wall"])
	check(not wall.is_empty() and (wall[0] as Texture2D).get_image().get_pixel(0, 0) == Color.GRAY, "regions without art use the default")
	check(lib.sounds("sfx/step").is_empty(), "a missing sound is silence")
	_write_png(TEST_ART + "tiles/floor_3.png", Vector2i(32, 32), Color.YELLOW)
	check(lib.textures("tiles/floor").size() == 2, "cache holds until cleared")
	lib.clear()
	check(lib.textures("tiles/floor").size() == 4, "clear() picks up new files (floor_3 fills the gap)")
	var exported := AssetLibrary.new(TEST_ART, false)
	check(exported.textures("tiles/floor").is_empty(), "export mode ignores raw, unimported files")
	var seen := {}
	var stable := true
	for x in 20:
		for y in 20:
			var v := AssetLibrary.pick_variant(3, Vector2i(x, y), 42)
			seen[v] = true
			stable = stable and v == AssetLibrary.pick_variant(3, Vector2i(x, y), 42) and v >= 0 and v < 3
	check(stable and seen.size() == 3, "variant choice is stable, in range and uses every variant")
	check(AssetLibrary.pick_variant(3, Vector2i(-7, -900), -5) in [0, 1, 2], "negative positions and seeds stay in range")


func _cells(layer: TileMapLayer) -> Dictionary:
	var out := {}
	for p in layer.get_used_cells():
		out[p] = [layer.get_cell_source_id(p), layer.get_cell_atlas_coords(p)]
	return out


func _test_map_tiles() -> void:
	var mv = load("res://scripts/world/map_view.gd").new()
	mv.art = AssetLibrary.new(TEST_ART, true)
	add_child(mv)
	GameState.new_game(321, ["Ann"], 1)
	var d: DungeonGenerator = GameState.dungeon
	mv.refresh()
	var layer: TileMapLayer = mv.tile_layer
	check(layer.get_used_cells().size() == d.revealed.size(), "every revealed tile is drawn (%d of %d)" % [layer.get_used_cells().size(), d.revealed.size()])
	var floor_p: Vector2i = d.rooms[0]["center"]
	var src := layer.tile_set.get_source(layer.get_cell_source_id(floor_p)) as TileSetAtlasSource
	check(src != null and mv.art.textures("tiles/floor").has(src.texture), "floors use the floor art")
	# grow the map, repainting only what changed, then compare with a full repaint
	for k in 12:
		if d.doors.is_empty():
			break
		var keys: Array = d.doors.keys()
		keys.sort()
		d.open_door(keys[0])
		mv.refresh()
	var incremental := _cells(layer)
	check(incremental.size() == d.revealed.size(), "new rooms are drawn as they open")
	mv._drawn_dungeon = null
	mv.refresh()
	check(_cells(layer) == incremental, "repainting only the changes gives the same map as a full repaint")
	# wall autotiles: the piece follows the neighbours
	_write_png(TEST_ART + "tiles/wall_autotile.png", Vector2i(128, 128), Color.WHITE)
	mv.reload_art()
	var ok := true
	var walls := 0
	for p in d.revealed:
		if d.get_tile(p) == DungeonGenerator.Tile.WALL:
			walls += 1
			var m: int = mv.wall_mask(d, p)
			ok = ok and layer.get_cell_atlas_coords(p) == Vector2i(m % 4, m / 4)
	check(walls > 0 and ok, "each wall shows the autotile piece for its neighbours (%d walls)" % walls)
	var corner := Vector2i(d.rooms[0]["rect"].position) - Vector2i.ONE
	check(mv.wall_mask(d, corner) & 6 == 6, "a room's top-left corner joins right and down")
	# tokens
	check(mv.hero_texture("Fighter")[0] == null, "no hero art: drawn as a shape")
	_write_png(TEST_ART + "tokens/hero.png", Vector2i(32, 32), Color.WHITE)
	_write_png(TEST_ART + "tokens/hero_wizard.png", Vector2i(32, 32), Color.WHITE)
	_write_png(TEST_ART + "monsters/goblin.png", Vector2i(32, 32), Color.WHITE)
	_write_png(TEST_ART + "items/item.png", Vector2i(32, 32), Color.WHITE)
	mv.reload_art()
	check(mv.hero_texture("Fighter")[1] == true and mv.hero_texture("Fighter")[0] != null, "grey hero.png, tinted per player")
	check(mv.hero_texture("Wizard")[1] == false, "a class sprite is drawn as is")
	check(mv.monster_texture("goblin", "m1") != null and mv.monster_texture("ogre", "m2") == null, "monster sprites by key")
	check(mv.item_texture("Old Coin") != null, "items fall back to the generic icon")
	# too-small art is refused, and the fallback color is used
	_write_png(TEST_ART + "tiles/door_closed.png", Vector2i(8, 8), Color.WHITE)
	mv.reload_art()
	var door: Vector2i = d.doors.keys()[0]
	var dsrc := layer.tile_set.get_source(layer.get_cell_source_id(door)) as TileSetAtlasSource
	check(dsrc != null and dsrc.texture == mv._fallback(DungeonGenerator.Tile.DOOR_UNEXPLORED), "art smaller than a tile is refused; the color is drawn instead")
	GameState.game_event.disconnect(mv.presenter.push)
	mv.free()
	_remove_tree(TEST_ART)


func _test_sound_mapping() -> void:
	var hit := {"type": "attack", "hit": true, "crit": false, "damage": 5}
	check(AudioDirector.sound_for(hit, true) == ["attack_hit"], "hero hit")
	var crit := {"type": "attack", "hit": true, "crit": true, "damage": 9}
	check(AudioDirector.sound_for(crit, true) == ["attack_crit", "attack_hit"], "crit falls back to hit")
	var mhit := {"type": "attack", "hit": true, "crit": false, "attacker_key": "goblin"}
	check(AudioDirector.sound_for(mhit, false) == ["monster_hit_goblin", "monster_hit"], "monster-specific sound first")
	check(AudioDirector.sound_for({"type": "moved"}, false).is_empty(), "monsters' steps are silent")
	check(AudioDirector.sound_for({"type": "moved"}, true) == ["step"], "heroes' steps")
	check(AudioDirector.sound_for({"type": "death_save", "success": false}, true) == ["death_save_fail"], "death save sounds")


# --- saves and replays ----------------------------------------------------------------

## Continue a bot game for `steps` more inputs from the current state.
func _bot_continue(steps: int) -> void:
	for i in steps:
		if GameState.game_over:
			return
		var id := _bot_actor()
		if id.is_empty():
			return
		var potion := _bot_potion(id)
		if not potion.is_empty():
			GameState.handle_intent(1, potion)
			continue
		var d := _bot_step(id)
		if d == Vector2i.ZERO:
			if GameState.mode != "combat":
				return
			GameState.handle_intent(1, {"type": "end_turn", "actor": id})
		else:
			GameState.handle_intent(1, {"type": "move", "dir": d, "actor": id})


func _test_save_roundtrip() -> void:
	for s in [3, 4242]:
		_bot_game(s, 120)
		var saved := GameState.to_save().duplicate(true)
		var at_save := GameState.state_hash()
		_bot_continue(150)
		var straight := GameState.state_hash()
		GameState.new_game(999, ["Zed"], 1)   # wipe
		var err := GameState.load_save(saved)
		check(err.is_empty(), "seed %d: save loads (%s)" % [s, err])
		check(GameState.state_hash() == at_save, "seed %d: loaded state is identical to the saved one" % s)
		check(_invariant_error().is_empty(), "seed %d: loaded state passes the invariants (%s)" % [s, _invariant_error()])
		_bot_continue(150)
		check(GameState.state_hash() == straight, "seed %d: playing on from the save gives the same game as never stopping" % s)


func _test_save_files_and_versions() -> void:
	_bot_game(17, 80)
	var slot := "test_roundtrip"
	check(SaveGame.write(slot, {"gm_history": [{"role": "user", "content": "hi"}]}).is_empty(), "save file written")
	var h := GameState.state_hash()
	GameState.new_game(1, ["X"], 1)
	var r := SaveGame.load_slot(slot)
	check(r["error"] == "" and GameState.state_hash() == h, "save file loads back identically (%s)" % r["error"])
	check(r["extra"].get("gm_history", []).size() == 1, "extra data (GM history) survives")
	DirAccess.remove_absolute(SaveGame.path_for(slot))
	var good: Dictionary = {"format": SaveGame.FORMAT, "generator_version": GameData.dungeon.generator_version,
		"data_fingerprint": GameData.fingerprint, "state": GameState.to_save()}
	check(SaveGame.check(good)["error"] == "", "a current save passes the checks")
	var old := good.duplicate(true)
	old["format"] = 1
	var old_id: String = old["state"]["player_order"][0]
	for hid in old["state"]["players"]:
		old["state"]["players"][hid].erase("skills")
	var migrated := SaveGame.check(old)
	check(migrated["error"] == "" and int(migrated["data"]["format"]) == SaveGame.FORMAT and migrated["data"]["state"]["players"][old_id]["skills"] == ["athletics", "perception"], "format-1 saves gain the Fighter's skill proficiencies")
	var old_load_error := GameState.load_save(migrated["data"]["state"])
	check(old_load_error == "" and GameState.players[old_id]["skills"] == ["athletics", "perception"], "a migrated format-1 save loads into the game (%s)" % old_load_error)
	var damaged_old := good.duplicate(true)
	damaged_old["format"] = 1
	damaged_old["state"] = "damaged"
	check("no game state" in SaveGame.check(damaged_old)["error"], "a damaged format-1 save is refused safely during migration")
	var newer := good.duplicate(true)
	newer["format"] = SaveGame.FORMAT + 1
	check("newer version" in SaveGame.check(newer)["error"], "a save from a newer game is refused")
	var other_gen := good.duplicate(true)
	other_gen["generator_version"] = 999
	check("generator" in SaveGame.check(other_gen)["error"], "a save from other dungeon rules is refused")
	var tweaked := good.duplicate(true)
	tweaked["data_fingerprint"] = "different"
	var tw := SaveGame.check(tweaked)
	check(tw["error"] == "" and tw["warnings"].size() == 1, "changed balance data loads with a warning")
	check(SaveGame.check("garbage")["error"] != "", "garbage is refused")
	var broken := good.duplicate(true)
	broken["state"]["players"] = 5
	check("damaged" in SaveGame.check(broken)["error"], "a damaged field is refused")
	var wrong_map := GameState.to_save()
	wrong_map["map_hash"] = "0000"
	var before := GameState.state_hash()
	check("map" in GameState.load_save(wrong_map), "a map that doesn't rebuild is refused")
	check(GameState.state_hash() == before, "a refused load changes nothing")


func _test_replay_files() -> void:
	_bot_game(90002, 200)   # a seed whose game lasts all 200 steps (90001's naive pair now falls early)
	var final := GameState.state_hash()
	var path := "user://test.replay"
	check(Replay.save(path) == path, "replay written")
	GameState.new_game(5, ["Q"], 1)
	var r := Replay.run(Replay.read(path))
	check(r["error"] == "" and r["matches"] and r["hash"] == final, "replay file reproduces the game (%s)" % r["error"])
	check(int(r["inputs"]) > 50, "the replay holds the inputs (%d)" % r["inputs"])
	# a replay can start from a save, and GM replies are part of it
	var hid: String = GameState.player_order[0]
	GameState.load_save(GameState.to_save())
	GameState.apply_gm_response({"narration": "A rat!", "actions": [{"type": "spawn_monster", "ability": "", "dc": 0, "monster": "giant_rat", "count": 2, "item": "", "reason": ""}]}, {"kind": "player_action", "text": "", "actor": hid, "chain": 0})
	_bot_continue(60)
	var final2 := GameState.state_hash()
	Replay.save(path)
	GameState.new_game(6, ["R"], 1)
	var r2 := Replay.run(Replay.read(path))
	check(r2["error"] == "" and r2["hash"] == final2, "a replay that starts from a save, with a GM reply, reproduces (%s)" % r2["error"])
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


# --- debug commands -------------------------------------------------------------------

func _test_debug_commands() -> void:
	GameState.debug_enabled = false
	GameState.new_game(321, ["Dev", "Two"], 1)
	var hid: String = GameState.player_order[0]
	GameState.handle_intent(1, {"type": "debug", "op": "spawn", "key": "hobgoblin_warrior", "count": 2, "actor": hid})
	check(GameState.monsters.is_empty(), "debug commands do nothing unless enabled")
	GameState.debug_enabled = true
	GameState.new_game(321, ["Dev", "Two"], 1)
	hid = GameState.player_order[0]
	var other: String = GameState.add_player("Peer", 2)   # a LAN player's hero (recorded join)
	GameState.handle_intent(2, {"type": "debug", "op": "spawn", "key": "hobgoblin_warrior", "count": 2, "actor": other})
	check(GameState.monsters.is_empty(), "only the host's own player may use debug commands")
	GameState.handle_intent(1, {"type": "debug", "op": "spawn", "key": "hobgoblin_warrior", "count": 2, "actor": hid})
	check(GameState.monsters.size() == 2 and GameState.mode == "combat", "debug spawn adds awake monsters and starts a fight")
	GameState.handle_intent(1, {"type": "debug", "op": "spawn", "key": "dragon", "count": 1, "actor": hid})
	check(GameState.monsters.size() == 2, "unknown monsters are refused")
	GameState.players[hid]["hp"] = 3
	GameState.handle_intent(1, {"type": "debug", "op": "heal", "actor": GameState.current_actor() if GameState.players.has(GameState.current_actor()) else hid})
	check(int(GameState.players[hid]["hp"]) == int(GameState.players[hid]["max_hp"]), "debug heal")
	var actor: String = GameState.current_actor() if GameState.players.has(GameState.current_actor()) else hid
	GameState.handle_intent(1, {"type": "debug", "op": "clear", "actor": actor})
	check(GameState.monsters.is_empty() and GameState.mode == "explore", "debug clear ends the fight")
	check(_invariant_error().is_empty(), "invariants hold after debug commands (%s)" % _invariant_error())
	var final := GameState.state_hash()
	var rec := GameState.recording.duplicate(true)
	rec["final_hash"] = final
	GameState.debug_enabled = false
	var r := Replay.run(rec)
	check(r["matches"], "debug commands are recorded and replay exactly")
	GameState.debug_enabled = false


# --- online play (no sockets; scripts/net-test.sh covers the real thing) --------------

func _test_net_addresses() -> void:
	var cases := [
		# typed, default port -> host, port ("" host = refused)
		["192.168.1.20", 24565, "192.168.1.20", 24565],
		["  192.168.1.20  ", 24565, "192.168.1.20", 24565],
		["192.168.1.20:25000", 24565, "192.168.1.20", 25000],
		["pc-anna.local", 30000, "pc-anna.local", 30000],
		["localhost:24570", 24565, "localhost", 24570],
		["fe80::1", 24565, "fe80::1", 24565],
		["::1", 24565, "::1", 24565],
		["[::1]", 24565, "::1", 24565],
		["[2001:db8::7]:25000", 24565, "2001:db8::7", 25000],
		["", 24565, "", 0],
		["192.168.1.20:", 24565, "", 0],
		["192.168.1.20:99999", 24565, "", 0],
		["192.168.1.20:port", 24565, "", 0],
		[":24565", 24565, "", 0],
		["[::1", 24565, "", 0],
		["[::1]x", 24565, "", 0],
		["[pc.local]:24565", 24565, "", 0],
		["fe80::1:24565:x", 24565, "", 0],
		["my host", 24565, "", 0],
		["http://pc.local", 24565, "", 0],
	]
	for c in cases:
		var r: Dictionary = Net.parse_address(c[0], c[1])
		if c[2] == "":
			check(r["error"] != "", "address '%s' is refused with a reason" % c[0])
		else:
			check(r["error"] == "" and r["host"] == c[2] and r["port"] == c[3], "address '%s' -> %s port %d (got %s)" % [c[0], c[2], c[3], str(r)])
	check(Net.format_address("10.0.0.5", 24565) == "10.0.0.5:24565" and Net.format_address("fe80::1", 7) == "[fe80::1]:7", "addresses are written back with a port, IPv6 in brackets")
	for a in ["10.0.0.5", "fe80::1", "pc.local"]:
		var back: Dictionary = Net.parse_address(Net.format_address(a, 25001))
		check(back["host"] == a and back["port"] == 25001, "format_address round-trips through parse_address (%s)" % a)
	var mine := Net.lan_addresses()
	check(not mine.has("127.0.0.1") and not mine.has("::1"), "the host's join addresses leave out loopback")
	var seen_v6 := false
	var ordered := true
	for a in mine:
		if ":" in str(a):
			seen_v6 = true
		elif seen_v6:
			ordered = false
	check(ordered, "IPv4 join addresses come before IPv6 ones")
	var cfg := ConfigFile.new()
	check(Settings.net_port(cfg) == 24565, "default port 24565")
	cfg.set_value("net", "port", 25000)
	check(Settings.net_port(cfg) == 25000, "port from settings")
	cfg.set_value("net", "port", 80)
	check(Settings.net_port(cfg) == 24565, "a privileged or bad port falls back to 24565")
	check(Settings.DEFAULTS["net"]["port"] == 24565, "settings default [net] port")


func _test_net_handshake() -> void:
	var ok := {"name": "Ann", "proto": "emberdeep/2", "version": "0.1.0", "hero": {"class": "fighter", "looks": Looks.default_for("Ann", "human")}}
	check(Net.PROTOCOL == "emberdeep/11", "protocol is emberdeep/11 (0.12.0: rooms' biome region, biome_changed, the biome creatures, drained and worn; 0.11.0: the items engine's intents, stacks, gold and gear (T2), buy and sell (T3), loot on the floor, rolled starting items, the hoard, the hello's kit_roll (T4), the GM's gifts (T5); 0.10.0: the delve's shape, the lobby, chat and pings, parley and difficulty)")
	check(Net.hello_problem(ok, "emberdeep/2", "0.1.0", 2, 6) == "", "a matching hello is let in")
	check("older" in Net.hello_problem("Ann", "emberdeep/2", "0.1.0", 2, 6), "an old copy (hello with only a name) is told to update")
	check("network" in Net.hello_problem({"name": "A", "proto": "emberdeep/1", "version": "0.1.0"}, "emberdeep/2", "0.1.0", 2, 6), "another protocol is refused")
	var v := Net.hello_problem({"name": "A", "proto": "emberdeep/2", "version": "0.0.9"}, "emberdeep/2", "0.1.0", 2, 6)
	check("0.1.0" in v and "0.0.9" in v, "a version mismatch names both versions (%s)" % v)
	check("full" in Net.hello_problem(ok, "emberdeep/2", "0.1.0", 6, 6), "a full party refuses more")
	check(Net.hello_problem(ok, "emberdeep/2", "0.1.0", 5, 6) == "", "the last seat can be taken")
	check(Net.MAX_CONNECTIONS > 8, "more connection slots than the largest party, so refusals can be delivered")
	# max_party: data, default, range
	check(GameData.balance.max_party == 6, "max_party is 6 in balance.json")
	var errs: Array[String] = []
	check(GameData.Balance.new(GameData._Reader.new({}, "t.json", errs)).max_party == 6, "max_party defaults to 6")
	errs = []
	check(GameData.Balance.new(GameData._Reader.new({"max_party": 20}, "t.json", errs)).max_party == 8, "max_party is at most 8")
	check("max_party: 20 is outside" in "\n".join(errs), "an out-of-range max_party is reported")
	errs = []
	check(GameData.Balance.new(GameData._Reader.new({"max_party": 0}, "t.json", errs)).max_party == 1, "max_party is at least 1")


func _test_party_restart() -> void:
	GameState.new_game(5, ["Hal", "Companion 2"], 1)
	GameState.add_player("Ann", 101)
	GameState.add_player("Bob", 202)
	GameState.add_player("Bob's spare", 202)   # one hero per friend comes back
	GameState.add_player("Gone", 303)          # disconnected friend: dropped
	for id in GameState.player_order:
		GameState.players[id]["hp"] = 0
		GameState.players[id]["dead"] = true
	var party := GameState.party_for_restart([101, 202])
	var names: Array = party.map(func(p): return "%s/%d" % [p["name"], p["owner"]])
	check(names == ["Hal/1", "Companion 2/1", "Ann/101", "Bob/202"], "restart keeps the host's heroes and one per connected friend (%s)" % str(names))
	var map_before := GameState.map_version
	GameState.new_game_with_party(9, party)
	var got: Array = []
	for id in GameState.player_order:
		var h: Dictionary = GameState.players[id]
		got.append("%s/%d" % [h["name"], h["owner"]])
		check(int(h["hp"]) == int(h["max_hp"]) and not h["dead"], "%s starts the new delve fresh" % h["name"])
	check(got == names, "the new delve has the same party, names and owners (%s)" % str(got))
	check(GameState.map_version > map_before and GameState.dungeon.rooms.size() == 1 and GameState.world_seed == 9, "a new map is made, so clients get it")
	check(not GameState.game_over and GameState.mode == "explore", "the new delve is playable")
	var start: Dictionary = GameState.recording["start"]
	check(start["kind"] == "new" and start["heroes"] == ["Hal", "Companion 2"], "the host's heroes start the recording")
	var joins: Array = GameState.recording["inputs"].filter(func(op): return op[0] == "join")
	check(joins.size() == 2 and joins[0].slice(0, 3) == ["join", "Ann", 101] and joins[1].slice(0, 3) == ["join", "Bob", 202], "friends rejoin as recorded inputs")
	var rejoin: Dictionary = joins[0][3].duplicate()
	check(rejoin.get("looks") == Looks.default_for("Ann", str(rejoin["species"])), "a rejoin keeps the friend's looks (0.9.0)")
	rejoin.erase("looks")
	check(rejoin == Character.choice({}), "a rejoin records the friend's class, species and background")
	var rec := GameState.recording.duplicate(true)
	rec["final_hash"] = GameState.state_hash()
	check(Replay.run(rec)["matches"], "a restarted online game replays exactly")
	GameState.new_game_with_party(10, [{"name": "Solo", "owner": 1}])
	check(GameState.player_order.size() == 1 and GameState.players[GameState.player_order[0]]["name"] == "Solo", "a host alone restarts alone")


func _test_snapshot_keeps_owners() -> void:
	GameState.new_game(77, ["Fen", "Companion 2"], 1)
	var ann := GameState.add_player("Ann", 4242)
	var before := GameState.view_hash()
	var snap := GameState.to_snapshot(true)
	var seqs := [GameState.log_seq, GameState.event_seq]
	# a client: no dice, no recording; a fresh join after an earlier game with higher numbers
	GameState.players = {}
	GameState.player_order = []
	GameState.dungeon = null
	GameState.dice = null
	GameState.log_seq = 999999
	GameState.event_seq = 999999
	GameState.apply_snapshot(snap, true)
	check(GameState.players.has(ann) and int(GameState.players[ann]["owner"]) == 4242, "a snapshot keeps each hero's owner")
	check(int(GameState.players[GameState.player_order[0]]["owner"]) == 1, "the host's heroes stay the host's")
	check(GameState.view_hash() == before, "the view hash matches on a client without dice")
	check(GameState.log_seq > 0 and GameState.log_seq < 999999, "a fresh join takes the host's log, whatever this machine saw before")
	var reordered := {}
	for k in ["owner", "name", "id"]:
		reordered[k] = 1
	var same := {"id": 1, "name": 1, "owner": 1}
	check(var_to_bytes(GameState._canonical(reordered)) == var_to_bytes(GameState._canonical(same)), "the view hash ignores key order")
	GameState.log_seq = maxi(GameState.log_seq, seqs[0])
	GameState.event_seq = maxi(GameState.event_seq, seqs[1])
	GameState.new_game(78, ["After"], 1)
	check(GameState.dice != null, "a new game after a client snapshot works")


# --- character creation ------------------------------------------------------------

func _test_character_data() -> void:
	check(GameData.classes.keys() == ["fighter", "rogue", "cleric", "wizard"], "the four SRD classes, in menu order")
	check(GameData.backgrounds.keys() == ["acolyte", "criminal", "sage", "soldier"], "the four SRD 5.2.1 backgrounds")
	check(GameData.species.has("dwarf") and GameData.species.has("elf") and GameData.species.has("halfling") and GameData.species.has("human"), "four SRD species")
	check(GameData.heroes.standard_array == [15, 14, 13, 12, 10, 8], "SRD standard array")
	for id in GameData.classes:
		var c: GameData.HeroClass = GameData.classes[id]
		var scores: Array = c.abilities.values()
		scores.sort()
		check(scores == [8, 10, 12, 13, 14, 15], "%s uses the standard array once each" % id)
		check(GameData.species.has(c.suggested_species) and GameData.backgrounds.has(c.suggested_background) and GameData.weapons.has(c.weapon), "%s refers only to known data" % id)
	# The validator: bad classes, species and backgrounds are reported and fall back.
	var errs: Array[String] = []
	var bad := GameData.HeroClass.new(GameData._Reader.new({"name": "Bad", "note": "", "hit_die": 7, "abilities": {"str": 99},
		"ability_priority": ["str", "str"], "skill_choices": ["flying"], "skill_count": 3, "skill_preference": [], "expertise_count": 0,
		"weapon": "x", "armor": "", "shield": "yes", "armored_ac_bonus": 0, "sneak_attack": "lots", "suggested_species": "", "suggested_background": ""}, "h.json: classes.bad", errs))
	var joined := "\n".join(errs)
	check(bad.hit_die == 8 and "hit_die: 7 is not a hit die" in joined, "a hit die that isn't d6/d8/d10/d12 is refused")
	check(bad.abilities["str"] == 30 and "str: 99 is outside" in joined, "an out-of-range score is clamped and reported")
	check(bad.ability_priority.size() == 6 and "ability_priority: must list each" in joined, "a broken ability priority falls back")
	check(bad.skill_choices.is_empty() and "'flying' is not a known skill" in joined and bad.skill_count == 0, "unknown skills are dropped and the count clamped")
	check(not bad.shield and "shield: expected true or false" in joined, "a non-boolean shield is reported")
	check(bad.sneak_attack == "" and "sneak_attack: 'lots'" in joined, "bad Sneak Attack dice are refused")
	errs = []
	var bg := GameData.BackgroundSpec.new(GameData._Reader.new({"name": "B", "abilities": ["str", "luck"], "skills": ["stealth"], "feat": ""}, "h.json: backgrounds.b", errs))
	check(bg.abilities.size() == 3 and "exactly three abilities" in "\n".join(errs) and "'luck' is not an ability" in "\n".join(errs), "a background must list three real abilities")
	errs = []
	var sp := GameData.SpeciesSpec.new(GameData._Reader.new({"name": "S", "speed": 33, "hp_per_level": 0, "skill_choices": [], "skill_count": 1, "feat": "", "lucky": false}, "h.json: species.s", errs))
	check(sp.speed == 30 and sp.skill_count == 0 and "not a multiple of 5" in "\n".join(errs), "species speed must be in 5-foot steps; skill count clamped")
	# A heroes file with broken references and empty sections still builds a playable hero.
	errs = []
	GameData._load_heroes(GameData._Reader.new({"default_class": "nope", "standard_array": [15, 14], "background_increases": [[5]],
		"max_ability_score": 20, "unarmored_ac": 10, "feet_per_square": 5, "shield_ac": 2, "weapons": {}, "armor": {}, "feats": {},
		"species": {}, "backgrounds": {}, "classes": {"x": {"name": "X", "note": "", "hit_die": 8,
		"abilities": {"str": 15, "dex": 14, "con": 13, "int": 12, "wis": 10, "cha": 8}, "ability_priority": ["str", "dex", "con", "int", "wis", "cha"],
		"skill_choices": [], "skill_count": 0, "skill_preference": [], "expertise_count": 0, "weapon": "zz", "armor": "plate", "shield": false,
		"armored_ac_bonus": 0, "sneak_attack": "", "suggested_species": "q", "suggested_background": "q"}}}, "h.json", errs))
	joined = "\n".join(errs)
	var fallback := Character.build({"class": "anything"})
	check("weapon: 'zz' is not one of the weapons" in joined and "armor: 'plate'" in joined and "default_class: 'nope'" in joined and "suggested_species: 'q'" in joined, "broken references are reported (%d errors)" % errs.size())
	check(fallback["class_id"] == "x" and fallback["hp"] >= 1 and Dice.parse(fallback["damage"]).size() == 3 and GameData.species.has(fallback["species"]), "and a hero still builds from the fallbacks")
	check(GameData.load_all().is_empty(), "the shipped data reloads cleanly")
	# Cross-references are checked by the loader on the shipped file (no errors above),
	# and Character.choice() never hands out an id that isn't loaded.
	for id in GameData.classes:
		var ch := Character.suggested(id)
		check(GameData.species.has(ch["species"]) and GameData.backgrounds.has(ch["background"]), "%s's suggestion is loadable" % id)


## SRD 5.2.1 level-1 numbers for each class with its suggested origin (see the
## derivations in docs/DATA.md): HP = hit die + Con modifier (+1 Dwarven Toughness),
## AC from the starting armor, attack = +2 proficiency + Str (Dex with finesse).
func _test_character_builds() -> void:
	var want := {
		"fighter": {"title": "Human Fighter", "abilities": {"str": 17, "dex": 14, "con": 14, "int": 8, "wis": 10, "cha": 12},
			"hp": 12, "ac": 17, "attack_bonus": 5, "damage": "2d6+3", "weapon": "greatsword",
			"skills": ["athletics", "intimidation", "perception", "survival", "acrobatics", "insight", "history", "animal_handling"], "expertise": []},
		"rogue": {"title": "Halfling Rogue", "abilities": {"str": 12, "dex": 17, "con": 14, "int": 14, "wis": 10, "cha": 8},
			"hp": 10, "ac": 14, "attack_bonus": 5, "damage": "1d6+3", "weapon": "shortsword",
			"skills": ["sleight_of_hand", "stealth", "perception", "acrobatics", "investigation", "insight"], "expertise": ["stealth", "perception"]},
		"cleric": {"title": "Dwarf Cleric", "abilities": {"str": 14, "dex": 8, "con": 13, "int": 10, "wis": 16, "cha": 14},
			"hp": 10, "ac": 14, "attack_bonus": 4, "damage": "1d6+2", "weapon": "mace",
			"skills": ["insight", "religion", "medicine", "persuasion"], "expertise": []},
		"wizard": {"title": "Elf Wizard", "abilities": {"str": 8, "dex": 12, "con": 14, "int": 17, "wis": 14, "cha": 10},
			"hp": 8, "ac": 11, "attack_bonus": 3, "damage": "1d4+1", "weapon": "dagger",
			"skills": ["arcana", "history", "investigation", "insight", "perception"], "expertise": []},
	}
	for id in want:
		var b := Character.build({"class": id})
		var w: Dictionary = want[id]
		check(Character.title(b) == w["title"], "%s: suggested origin (%s)" % [id, Character.title(b)])
		check(b["abilities"] == w["abilities"], "%s: standard array plus background increase (%s)" % [id, str(b["abilities"])])
		check(b["hp"] == w["hp"] and b["max_hp"] == w["hp"], "%s: level-1 HP %d (got %d)" % [id, w["hp"], b["hp"]])
		check(b["ac"] == w["ac"], "%s: AC %d (got %d)" % [id, w["ac"], b["ac"]])
		check(b["attack_bonus"] == w["attack_bonus"] and b["damage"] == w["damage"] and b["weapon"] == w["weapon"], "%s: %s %+d, %s (got %s %+d, %s)" % [id, w["weapon"], w["attack_bonus"], w["damage"], b["weapon"], b["attack_bonus"], b["damage"]])
		check(b["skills"] == w["skills"] and b["expertise"] == w["expertise"], "%s: skills %s, expertise %s (got %s, %s)" % [id, w["skills"], w["expertise"], b["skills"], b["expertise"]])
		check(b["level"] == 1 and b["speed"] == 6 and b["class_id"] == id, "%s: level 1, 30 ft = 6 squares" % id)
		for s in b["skills"]:
			check(GameData.skills.has(s), "%s: %s is a real skill" % [id, s])
	# Origins change the numbers as the SRD says.
	var dwarf_wizard := Character.build({"class": "wizard", "species": "dwarf", "background": "sage"})
	check(dwarf_wizard["hp"] == 9, "Dwarven Toughness: +1 HP at level 1 (wizard 6 + Con 2 + 1)")
	var soldier_rogue := Character.build({"class": "rogue", "background": "soldier", "species": "human"})
	check(soldier_rogue["abilities"]["dex"] == 17 and soldier_rogue["abilities"]["con"] == 14, "Soldier raises a rogue's Dexterity by 2 and Constitution by 1")
	var str_wizard := Character.build({"class": "wizard", "background": "soldier"})
	check(str_wizard["abilities"]["int"] == 15, "a background that doesn't list Intelligence can't raise it")
	for id in GameData.classes:
		for bgid in GameData.backgrounds:
			var b := Character.build({"class": id, "background": bgid})
			var raised := 0
			for a in Rules.ABILITIES:
				var d: int = int(b["abilities"][a]) - int(GameData.classes[id].abilities[a])
				raised += d
				check(d >= 0 and (d == 0 or a in GameData.backgrounds[bgid].abilities) and int(b["abilities"][a]) <= 20, "%s/%s: %s only rises if the background lists it" % [id, bgid, a])
			check(raised == 3, "%s/%s: a background adds 3 points in all" % [id, bgid])
	# Expertise doubles proficiency in checks.
	var rogue := Character.build({"class": "rogue"})
	check(Rules.check_modifier(rogue, "dex", "stealth") == 3 + 4, "Expertise: Stealth = Dex 3 + twice the proficiency bonus")
	check(Rules.check_modifier(rogue, "dex", "acrobatics") == 3 + 2, "plain proficiency: Acrobatics = Dex 3 + 2")
	check(Rules.skill_proficiency(rogue, "arcana") == 0, "untrained skills add nothing")


func _test_character_choice_is_clamped() -> void:
	var def := Character.choice({})
	check(def == {"class": "fighter", "species": "human", "background": "soldier"}, "no choice: the default class and its suggestions")
	check(Character.choice("wizard") == def and Character.choice(null) == def and Character.choice([1, 2]) == def, "a choice that isn't a dictionary falls back")
	check(Character.choice({"class": "lich", "species": 5, "background": "x".repeat(5000)}) == def, "unknown or mistyped ids fall back")
	check(Character.choice({"class": "wizard"}) == {"class": "wizard", "species": "elf", "background": "sage"}, "a class alone gets its suggested origin")
	check(Character.choice({"class": " cleric ", "species": "halfling", "background": "criminal"}) == {"class": "cleric", "species": "halfling", "background": "criminal"}, "a full valid choice is kept")
	# A friend's hello: what they send is untrusted.
	check(Net.hello_choice({"name": "Ann", "proto": Net.PROTOCOL, "version": "1", "hero": {"class": "rogue", "species": "dwarf", "background": "sage"}}) == {"class": "rogue", "species": "dwarf", "background": "sage"}, "the hello carries the friend's hero choice")
	check(Net.hello_choice({"name": "Ann", "hero": {"class": "dragon", "background": 3}}) == def, "an unknown class in a hello is clamped to the default")
	check(Net.hello_choice({"name": "Ann", "hero": "fighter"}) == def and Net.hello_choice({"name": "Ann"}) == def and Net.hello_choice("Ann") == def, "a hello without a usable choice gets the default hero")
	GameState.new_game(77, ["Host"], 1)
	GameState.add_player("Friend", 5, {"class": "cleric", "species": "<script>", "background": "acolyte"})
	var friend: Dictionary = GameState.players[GameState.player_order[1]]
	check(friend["class"] == "Cleric" and friend["species"] == "dwarf" and friend["owner"] == 5, "a friend's bad species falls back to the class's suggestion")
	check(GameState.recording["inputs"].back() == ["join", "Friend", 5, {"class": "cleric", "species": "dwarf", "background": "acolyte"}], "the join records the clamped choice, so replays rebuild the same hero")


func _test_character_features() -> void:
	# Halfling Luck: a natural 1 is rerolled once, and only then.
	var lucky_rerolls := 0
	for s in range(1, 400):
		var plain := Dice.new(s)
		var lucky := Dice.new(s)
		var a := plain.d20()
		var l := lucky.d20(0, true)
		if a["natural"] == 1:
			lucky_rerolls += 1
			check(l["rerolled"] and l["natural"] == plain.roll_die(20), "seed %d: Luck rerolls a natural 1 and uses the new roll" % s)
		else:
			check(not l["rerolled"] and l["natural"] == a["natural"] and lucky.rng.state == plain.rng.state, "seed %d: Luck leaves other rolls alone" % s)
		var adv := Dice.new(s).d20(1)
		var ladv := Dice.new(s).d20(1, true)
		check(ladv["natural"] == adv["natural"] or (adv["natural"] == 1 and ladv["rerolled"]), "seed %d: with advantage, Luck only acts when both dice show 1" % s)
	check(lucky_rerolls > 5, "the Luck test saw natural 1s (%d)" % lucky_rerolls)
	GameState.new_game(31, ["Fen", "Ash", "Bo"], 1, [{"class": "rogue"}, {"class": "fighter"}, {"class": "cleric"}])
	var rogue: Dictionary = GameState.players[GameState.player_order[0]]
	var fighter: Dictionary = GameState.players[GameState.player_order[1]]
	var cleric: Dictionary = GameState.players[GameState.player_order[2]]
	check(Character.is_lucky(rogue) and not Character.is_lucky(fighter), "only Halflings are lucky")
	check(Character.initiative_bonus(rogue) == 3 + 2 and Character.initiative_bonus(fighter) == 2, "Alert (Criminal) adds the proficiency bonus to Initiative")
	check(Character.rerolls_damage(fighter) and not Character.rerolls_damage(rogue), "Savage Attacker comes with the Soldier background")
	check(Character.sneak_attack_dice(rogue) == "1d6" and Character.sneak_attack_dice(fighter) == "", "only the Rogue has Sneak Attack")
	check(int(rogue["moves_left"]) == 6 and int(rogue["speed"]) == 6, "a hero moves its species' speed")
	# Sneak Attack needs an ally next to the target.
	var target := {"id": "m_test", "key": "dummy", "name": "dummy", "pos": rogue["pos"] + Vector2i(1, 0), "hp": 10000, "max_hp": 10000, "ac": 1}
	fighter["pos"] = target["pos"] + Vector2i(5, 5)
	cleric["pos"] = target["pos"] + Vector2i(6, 6)
	var alone_sneak := 0
	for i in 20:
		GameState._hero_attacks(rogue, target)
		alone_sneak += int(GameState.recent_events.back().get("sneak_attack", 0))
	check(alone_sneak == 0, "no Sneak Attack without an ally next to the target")
	fighter["pos"] = target["pos"] + Vector2i(1, 1)   # diagonal: within 5 feet
	var hits := 0
	var sneaky := 0
	for i in 20:
		rogue["sneak_used"] = false   # a new turn each time (Sneak Attack is once per turn)
		GameState._hero_attacks(rogue, target)
		var ev: Dictionary = GameState.recent_events.back()
		if ev["hit"]:
			hits += 1
			if int(ev["sneak_attack"]) >= 1 and int(ev["sneak_attack"]) <= (12 if ev["crit"] else 6):
				sneaky += 1
	check(hits > 10 and sneaky == hits, "Sneak Attack adds 1d6 to every hit with an ally beside the target (%d of %d)" % [sneaky, hits])
	rogue["sneak_used"] = false
	var sneaks := 0
	var turn_hits := 0
	for i in 20:
		GameState._hero_attacks(rogue, target)   # all in one turn: only the first hit sneaks
		turn_hits += 1 if GameState.recent_events.back()["hit"] else 0
		sneaks += 1 if int(GameState.recent_events.back().get("sneak_attack", 0)) > 0 else 0
	check(turn_hits > 1 and sneaks == 1 and rogue["sneak_used"], "Sneak Attack is once per turn (%d of %d hits)" % [sneaks, turn_hits])
	rogue["sneak_used"] = false
	fighter["hp"] = 0
	GameState._hero_attacks(rogue, target)
	check(int(GameState.recent_events.back().get("sneak_attack", 0)) == 0, "an unconscious ally doesn't enable Sneak Attack")
	fighter["hp"] = fighter["max_hp"]
	# Savage Attacker: the higher of two damage rolls, deterministically.
	for s in [3, 4, 5, 6, 7]:
		GameState.dice = Dice.new(s)
		var twin := Dice.new(s)
		var r := Rules.attack_roll(twin, int(fighter["attack_bonus"]), 1)
		var expected := 0
		if r["hit"]:
			expected = maxi(Rules.damage(twin, str(fighter["damage"]), r["crit"]), Rules.damage(twin, str(fighter["damage"]), r["crit"]))
		GameState._hero_attacks(fighter, target)
		check(int(GameState.recent_events.back()["damage"]) == expected and GameState.dice.rng.state == twin.rng.state, "seed %d: Savage Attacker keeps the higher of two damage rolls" % s)


func _test_character_party_and_replay() -> void:
	var party := Character.party_choices({"class": "cleric", "species": "human", "background": "sage"}, 4)
	var classes: Array = party.map(func(c): return c["class"])
	check(classes == ["cleric", "wizard", "fighter", "rogue"], "hot-seat companions take the next classes in turn (%s)" % str(classes))
	check(party[0] == {"class": "cleric", "species": "human", "background": "sage"} and party[1] == Character.suggested("wizard"), "the player keeps their own origin; companions get their class's suggestion")
	check(Character.party_choices({}, 1).size() == 1, "one hero, one choice")
	GameState.new_game(4242, ["A", "B", "C"], 1, Character.party_choices({"class": "wizard"}, 3))
	var got: Array = GameState.player_order.map(func(id): return GameState.players[id]["class"])
	check(got == ["Wizard", "Fighter", "Rogue"], "new_game builds each hero from its choice (%s)" % str(got))
	check(GameState.recording["start"]["choices"].size() == 3 and GameState.recording["start"]["choices"][0]["class"] == "wizard", "the recording's start holds every hero's choice")
	var summary: Dictionary = GameState.summary_for_gm(GameState.player_order[0])
	check(summary["party"][0]["class"] == "Wizard" and summary["party"][0]["species"] == "Elf" and summary["party"][0]["background"] == "Sage", "the GM sees each hero's class, species and background")
	GameState.add_player("Late", 9, {"class": "cleric"})
	_bot_continue(120)
	var rec := GameState.recording.duplicate(true)
	rec["final_hash"] = GameState.state_hash()
	var r := Replay.run(rec)
	check(r["error"] == "" and r["matches"], "a mixed-class game with a late joiner replays exactly (%s)" % r["error"])
	check(GameState.players[GameState.player_order[3]]["class"] == "Cleric", "the replayed joiner is the class they chose")
	# Restart keeps everyone's choice.
	for id in GameState.player_order:
		GameState.players[id]["dead"] = true
	var restart := GameState.party_for_restart([9])
	var late_choice: Dictionary = restart[3]["choice"].duplicate()
	check(late_choice.get("looks") == GameState.players[GameState.player_order[3]]["looks"], "a new delve keeps each hero's looks (0.9.0)")
	late_choice.erase("looks")
	check(late_choice == {"class": "cleric", "species": "dwarf", "background": "acolyte"} and restart[0]["choice"]["class"] == "wizard", "a new delve keeps each hero's class and origin")
	GameState.new_game_with_party(5, restart)
	got = GameState.player_order.map(func(id): return GameState.players[id]["class"])
	check(got == ["Wizard", "Fighter", "Rogue", "Cleric"], "restarted party has the same classes (%s)" % str(got))
	# A replay recorded before character creation (join without a choice) still runs.
	GameState.new_game(8, ["Old"], 1)
	GameState.add_player("Older", 7)
	var legacy := GameState.recording.duplicate(true)
	legacy["inputs"] = [["join", "Older", 7]]
	legacy["start"].erase("choices")
	var lr := Replay.run(legacy)
	check(lr["error"] == "" and GameState.players.size() == 2 and GameState.players[GameState.player_order[1]]["class"] == "Fighter", "an old-shape recording replays with default heroes")


func _test_character_saves() -> void:
	GameState.new_game(64, ["Sav", "Ed"], 1, [{"class": "rogue"}, {"class": "wizard"}])
	_bot_continue(40)
	var h := GameState.state_hash()
	var good: Dictionary = {"format": SaveGame.FORMAT, "generator_version": GameData.dungeon.generator_version,
		"data_fingerprint": GameData.fingerprint, "state": GameState.to_save()}
	check(SaveGame.FORMAT == 16, "save format 16 holds character creation, the world, Hit Point Dice, the GM's memory, the combat choices, hero levels, the doors and dungeon levels, conditions (10), the creature traits seen (11), spells (12), looks (13), the delve's shape, difficulty and talking (14) and the items engine, loot and rolled starting items and the GM's gifts (15), the biome creatures' drained and worn on generator v3 (16)")
	var loaded := SaveGame.check(good.duplicate(true))
	check(loaded["error"] == "" and GameState.load_save(loaded["data"]["state"]) == "" and GameState.state_hash() == h, "a format-3 save with mixed classes loads back identically")
	var rid: String = GameState.player_order[0]
	check(GameState.players[rid]["species"] == "halfling" and GameState.players[rid]["expertise"] == ["stealth", "perception"], "class, species and expertise survive a save")
	# A format-2 save: the pregenerated Fighter, without character-creation fields.
	var old := good.duplicate(true)
	old["format"] = 2
	for hid in old["state"]["players"]:
		var hero: Dictionary = old["state"]["players"][hid]
		for k in ["class_id", "species", "background", "expertise", "speed"]:
			hero.erase(k)
		hero["class"] = "Fighter"
	var before: Dictionary = old["state"]["players"][rid].duplicate(true)
	var migrated := SaveGame.check(old)
	var mh: Dictionary = migrated["data"]["state"]["players"][rid]
	check(migrated["error"] == "" and int(migrated["data"]["format"]) == SaveGame.FORMAT, "a format-2 save migrates to the current format (%s)" % migrated["error"])
	check(mh["class_id"] == "fighter" and mh["species"] == "" and mh["background"] == "" and mh["expertise"] == [] and mh["speed"] == GameData.balance.speed_tiles, "migrated heroes are the pregenerated Fighter, with no species or background")
	check(mh["hp"] == before["hp"] and mh["ac"] == before["ac"] and mh["damage"] == before["damage"] and mh["skills"] == before["skills"], "migration keeps every number the hero had")
	check(GameState.load_save(migrated["data"]["state"]) == "" and Character.title(GameState.players[rid]) == "Fighter", "a migrated save loads and shows a Fighter")
	check(not Character.is_lucky(GameState.players[rid]) and Character.initiative_bonus(GameState.players[rid]) == Rules.ability_modifier(int(mh["abilities"]["dex"])), "an old hero gains no origin features, so the old game plays on as before")
	# A format-1 save goes through both steps.
	var oldest := old.duplicate(true)
	oldest["format"] = 1
	for hid in oldest["state"]["players"]:
		oldest["state"]["players"][hid].erase("skills")
	var m1 := SaveGame.check(oldest)
	check(m1["error"] == "" and m1["data"]["state"]["players"][rid]["skills"] == ["athletics", "perception"] and m1["data"]["state"]["players"][rid]["class_id"] == "fighter", "format 1 migrates step by step to the current format")
	# A replay that starts from an old save (no migration) still fills the fields.
	var rec := {"format": Replay.FORMAT, "start": {"kind": "save", "save": old["state"].duplicate(true), "generator_version": GameData.dungeon.generator_version, "debug": false, "data_fingerprint": GameData.fingerprint}, "inputs": []}
	var rr := Replay.run(rec)
	check(rr["error"] == "" and GameState.players[rid]["class_id"] == "fighter" and GameState.players[rid].has("speed"), "a replay from a format-2 save fills in the new fields (%s)" % rr["error"])


## A fight with a friend's hero in it: the GM wakes goblins next to the party.
func _fight_with_friends(seed_value: int) -> void:
	GameState.new_game(seed_value, ["Hal"], 1)
	GameState.add_player("Ann", 2)
	GameState.add_player("Eve", 3)
	var ev := {"kind": "player_action", "text": "", "actor": GameState.player_order[0], "chain": 0}
	GameState.apply_gm_response({"narration": "", "actions": [{"type": "spawn_monster", "ability": "", "dc": 0, "monster": "goblin", "count": 2, "item": "", "reason": ""}]}, ev)


## Online play in a fight (scripts/net-scenarios.sh drop and late do this end to end):
## a friend who leaves on their own turn passes it on, and one who joins gets a place
## in the initiative without taking the turn from whoever has it.
func _test_leave_and_join_in_combat() -> void:
	var found := false
	for s in [21, 22, 23, 24, 25]:
		_fight_with_friends(s)
		if GameState.mode != "combat":
			continue
		# play until it is Ann's turn (peer 2)
		var steps := 0
		while GameState.mode == "combat" and not GameState.game_over and steps < 50:
			var cur := GameState.current_actor()
			if GameState.players.has(cur) and int(GameState.players[cur]["owner"]) == 2:
				break
			steps += 1
			GameState.handle_intent(int(GameState.players[cur]["owner"]), {"type": "end_turn", "actor": cur})
		var cur := GameState.current_actor()
		if GameState.mode != "combat" or not GameState.players.has(cur) or int(GameState.players[cur]["owner"]) != 2:
			continue
		found = true
		var round_before := GameState.round_num
		GameState.remove_players_of(2)
		var now := GameState.current_actor()
		check(not GameState.players.has(cur) and not GameState.initiative.has(cur), "seed %d: a friend who leaves takes their hero out of the fight" % s)
		check(GameState.mode != "combat" or (GameState.players.has(now) and int(GameState.players[now]["owner"]) != 2), "seed %d: their turn passes to someone still here (%s)" % [s, now])
		check(GameState.game_over or GameState.round_num >= round_before, "seed %d: the fight goes on" % s)
		if GameState.mode == "combat":
			var turn_before := GameState.current_actor()
			var bob := GameState.add_player("Bob", 4)
			check(GameState.initiative.has(bob), "seed %d: a friend joining mid-fight gets a place in the initiative" % s)
			check(GameState.current_actor() == turn_before, "seed %d: joining doesn't take the turn from %s" % [s, turn_before])
		var rec := GameState.recording.duplicate(true)
		rec["final_hash"] = GameState.state_hash()
		check(Replay.run(rec)["matches"], "seed %d: leaving and joining mid-fight replays exactly" % s)
		break
	check(found, "found a fight where it is a friend's turn")


## Intents a friend must never get away with (NetBot.spam_intents, the `--spam` bot)
## change nothing, in and out of a fight; NetBot.may_change() agrees with the rules.
func _test_intent_spam() -> void:
	GameState.debug_enabled = true   # as on a debug-build host: friends still can't use it
	_fight_with_friends(31)
	check(GameState.mode == "combat", "the spawned goblins start a fight")
	var hal: String = GameState.player_order[0]
	check(NetBot.may_change(1, {"type": "say", "actor": hal, "text": "hi"}), "may_change: the owner may speak")
	check(not NetBot.may_change(3, {"type": "say", "actor": hal, "text": "hi"}), "may_change: nobody speaks for another's hero")
	check(not NetBot.may_change(3, {"type": "debug", "op": "heal", "actor": GameState.player_order[2]}), "may_change: a friend can't send debug ops")
	check(not NetBot.may_change(1, {"type": "move", "actor": hal, "dir": Vector2i(2, 0)}), "may_change: only one-step moves")
	var changed := 0
	var sent := 0
	for round_no in 2:
		for step in 8:
			for peer in [2, 3]:
				for intent in NetBot.spam_intents(peer, step):
					if NetBot.may_change(peer, intent):
						continue
					var before := GameState.state_hash()
					GameState.handle_intent(peer, intent)
					sent += 1
					if GameState.state_hash() != before:
						changed += 1
						if changed == 1:
							check(false, "spam changed the game: peer %d %s" % [peer, str(intent).left(120)])
		GameState.handle_intent(1, {"type": "debug", "op": "clear", "actor": hal})   # out of the fight, again
	check(sent > 100 and changed == 0, "%d spam intents in and out of a fight change nothing" % sent)
	check(GameState.mode == "explore", "the host's own debug op still works (fight cleared)")
	GameState.debug_enabled = false
	check(Net.PEER_TIMEOUT_MS <= Net.CONNECT_TIMEOUT_MS and Net.PEER_TIMEOUT_MIN_MS < Net.PEER_TIMEOUT_MS, "a silent peer is dropped within the connect timeout, on both sides")


# --- UI (scripts/ui/) ----------------------------------------------------------------

func _test_hints() -> void:
	InputBindings.apply(null)
	var cfg := Settings.load_config("user://test_hints_missing.cfg")
	var h := Hints.new(cfg)
	check(h.enabled(), "hints are on for a new profile")
	check(h.pick({}) == "move", "the first hint is how to move")
	check(Hints.hint_for_action("move_left") == "move" and Hints.hint_for_action("use_item") == "potion" and Hints.hint_for_action("quick_save") == "", "actions complete their hints")
	h.mark_done("move")
	check(h.pick({"steps": 1}) == "", "nothing else to say right away")
	check(h.pick({"steps": 8}) == "talk", "after a few steps: talk to the GM")
	check(h.pick({"steps": 4, "own_heroes": 2}) == "switch_hero", "hot-seat: switching heroes")
	check(h.pick({"combat": true, "my_turn": false, "steps": 20}) == "", "no combat hint on someone else's turn (and no talk hint in a fight)")
	check(h.pick({"combat": true, "my_turn": true}) == "attack", "first fight, our turn: attack by walking")
	check(h.pick({"combat": true, "my_turn": true, "hurt_with_potion": true}) == "attack", "attack comes before the potion hint")
	h.mark_done("attack")
	check(h.pick({"combat": true, "my_turn": true}) == "end_turn", "then: end the turn")
	h.mark_done("end_turn")
	check(h.pick({"combat": true, "my_turn": true, "hurt_with_potion": true}) == "potion", "hurt with a potion: drink it")
	check(h.pick({"game_over": true, "hurt_with_potion": true}) == "", "no hints over a fallen party")
	# shown once per profile: the marks survive a save and a load
	cfg.save("user://test_hints.cfg")
	var again := Hints.new(Settings.load_config("user://test_hints.cfg"))
	check(again.is_done("move") and again.is_done("attack") and again.is_done("end_turn") and not again.is_done("potion"), "done hints stay done after a restart")
	check(again.pick({"combat": true, "my_turn": true}) == "", "a done hint never comes back")
	again.set_enabled(false)
	check(again.pick({"hurt_with_potion": true}) == "", "hints switched off in settings show nothing")
	again.reset()
	check(again.enabled() and again.pick({}) == "move", "'show the hints again' starts over")
	check(Hints.keys_for("end_turn") == "Space (pad A)" and "Q" in Hints.text("potion") and "W A S D" in Hints.text("move"), "hints name the player's own keys")
	check(Hints.text("nope") == "", "unknown hints are blank")
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://test_hints.cfg"))


## The party rows show Hit Point Dice left and the potions by this world's name.
func _test_hud_party_text() -> void:
	var e := {"hp": 7, "max_hp": 12, "ac": 14, "potions": 2, "potion_name": "a potion of healing", "hit_dice": 1, "cond": "ok"}
	check(Hud.stats_text(e) == "HP 7/12  ·  AC 14  ·  Hit Dice 1" and Hud.gear_text(e) == "2 × potion of healing", "a party row: HP, AC, Hit Point Dice left; potions under it (%s / %s)" % [Hud.stats_text(e), Hud.gear_text(e)])
	e["hit_dice"] = 0
	e["potions"] = 0
	e["cond"] = "dying"
	check(Hud.stats_text(e) == "HP 7/12  ·  AC 14  ·  Hit Dice 0" and Hud.gear_text(e) == "no potion of healing  ·  dying", "spent dice, no potions and a condition show (%s / %s)" % [Hud.stats_text(e), Hud.gear_text(e)])
	check(Hud.potions_text(1, "an elixir") == "1 × elixir" and Hud.potions_text(3, "") == "3 potions" and Hud.potions_text(0, "") == "no potions", "potion counts read well with and without a name")
	check(not "Hit Dice" in Hud.stats_text({"hp": 1, "max_hp": 1, "ac": 10, "potions": 1}), "no Hit Dice shown when the hero has none to report")
	GameState.new_game(5, ["Ann", "Bo"], 1, [], "merehall")
	var shown := GameState.item_display_name("a potion of healing")
	check(shown == GameData.setting("merehall").potion_name and Hud.potions_text(2, shown) == "2 × " + shown.trim_prefix("a "), "in a world the HUD counts potions by the world's name (%s)" % Hud.potions_text(2, shown))
	var hero: Dictionary = GameState.players[GameState.player_order[0]]
	check(int(hero.get("hit_dice", -1)) >= 1, "a new hero has Hit Point Dice to show")


## Tick boxes read on the dark panels (Godot's default ones are dark grey on dark wood).
func _test_theme_check_icons() -> void:
	for scale in [0.75, 1.0, 2.0]:
		var t := UiTheme.build(scale)
		var off := t.get_icon("unchecked", "CheckBox").get_image()
		var on := t.get_icon("checked", "CheckBox").get_image()
		var edge := off.get_pixel(0, off.get_height() / 2)
		var lum := func(c: Color) -> float: return 0.2126 * c.r + 0.7152 * c.g + 0.0722 * c.b
		check(off.get_width() >= 13 and absf(lum.call(edge) - lum.call(UiTheme.WOOD)) > 0.3 and edge.a > 0.9, "an empty tick box has a light edge on the wood at scale %.2f" % scale)
		check(on.get_pixel(on.get_width() / 2, 2).is_equal_approx(UiTheme.CANDLE) and on.get_pixel(off.get_width() / 2, on.get_height() * 7 / 10) != UiTheme.CANDLE, "a ticked box is candle-lit with a dark tick at scale %.2f" % scale)


func _test_settings_roundtrip() -> void:
	var path := "user://test_settings_roundtrip.cfg"
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	var cfg := Settings.load_config(path)
	check(cfg.get_value("ui", "scale") == 1.0 and cfg.get_value("hints", "enabled") == true and cfg.get_value("gm", "provider") == "offline", "defaults fill a missing settings file")
	cfg.set_value("gm", "claude_api_key", "sk-ant-test-SECRET-1234")
	var screen := SettingsScreen.new(cfg)
	add_child(screen)
	var seen: Array = []
	screen.changed.connect(func(section, key): seen.append("%s/%s" % [section, key]))
	screen.open(false)
	screen.provider_option.select(2)
	screen.provider_option.item_selected.emit(2)
	screen.volume_sliders["music"].value = 0.35
	screen.volume_sliders["master"].value = 0.6
	screen.scale_slider.value = 1.5
	screen.effort_option.select(2)
	screen.effort_option.item_selected.emit(2)
	screen.local_url_edit.text_changed.emit("http://192.168.1.9:8080/v1/chat/completions")
	screen.hints_check.button_pressed = false
	check(not screen.reduce_motion_check.button_pressed, "reduce motion starts off on the settings screen")
	screen.reduce_motion_check.button_pressed = true
	screen.port_spin.value = 24901
	screen.repeat_delay_slider.value = 0.3
	check(seen.has("audio/music") and seen.has("gm/provider") and seen.has("net/port") and seen.has("controls/move_repeat_delay") and seen.has("ui/reduce_motion"), "settings report each change, so it applies live (%s)" % str(seen))
	check("Anthropic" in screen.privacy_label.text and "this computer" in screen.privacy_label.text, "the privacy note says what leaves this computer")
	check(not SettingsScreen.is_local_url("http://192.168.1.9:8080/v1") and SettingsScreen.is_local_url("http://127.0.0.1:11434/v1/chat/completions") and SettingsScreen.is_local_url("http://localhost/v1") and SettingsScreen.is_local_url("http://[::1]:8080/x"), "local URLs are told apart from other machines")
	check("another machine" in screen.local_note.text, "a local model on another machine is called out")
	# a saved key is never displayed: no text anywhere on the screen holds it
	var leaked := false
	for n in screen.find_children("*", "", true, false):
		for prop in ["text", "placeholder_text", "tooltip_text"]:
			if prop in n and "SECRET" in str(n.get(prop)):
				leaked = true
	check(not leaked and "not shown" in screen.key_label.text, "a stored API key is never shown")
	Settings.save_config(cfg, path)
	var back := Settings.load_config(path)
	check(back.get_value("gm", "provider") == "claude" and is_equal_approx(float(back.get_value("audio", "music")), 0.35)
		and is_equal_approx(float(back.get_value("ui", "scale")), 1.5) and back.get_value("gm", "claude_effort") == "high"
		and back.get_value("gm", "local_url") == "http://192.168.1.9:8080/v1/chat/completions" and back.get_value("hints", "enabled") == false
		and int(back.get_value("net", "port")) == 24901 and is_equal_approx(float(back.get_value("controls", "move_repeat_delay")), 0.3)
		and Settings.reduce_motion(back),
		"settings survive a save and a load")
	check(Settings.ui_scale(back) == 1.5 and Settings.net_port(back) == 24901, "the readers clamp nothing that was valid")
	screen.forget_key_button.pressed.emit()
	check(str(cfg.get_value("gm", "claude_api_key")) == "", "the saved key can be forgotten from the screen")
	screen.queue_free()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


## A full-rect frame of `size` holding `screen`, themed at `scale`, laid out.
func _ui_frame(screen: Control, size: Vector2, scale: float) -> Control:
	var frame := Control.new()
	frame.position = Vector2.ZERO
	frame.size = size
	add_child(frame)
	frame.add_child(screen)
	screen.theme = UiTheme.build(scale)
	screen.set_ui_scale(scale)
	return frame


func _settle() -> void:
	for i in 4:
		await get_tree().process_frame


func _inside(r: Rect2, frame: Rect2) -> bool:
	return r.grow(-1.0).position.x >= frame.position.x and r.grow(-1.0).position.y >= frame.position.y and r.grow(-1.0).end.x <= frame.end.x and r.grow(-1.0).end.y <= frame.end.y


const UI_SIZES := [Vector2(1280, 720), Vector2(1706, 720), Vector2(1280, 1024), Vector2(1600, 900)]
const UI_SCALES := [0.75, 1.0, 1.5, 2.0]


func _test_ui_screens() -> void:
	InputBindings.apply(null)
	var cfg := Settings.load_config("user://test_ui_missing.cfg")
	var bad: Array = []
	for size in UI_SIZES:
		for scale in UI_SCALES:
			var title := TitleScreen.new(cfg)
			var frame := _ui_frame(title, size, scale)
			title.show_main()
			title.continue_button.visible = true   # the tallest main page: with a quick save
			title._fit_height()
			await _settle()
			var area := Rect2(Vector2.ZERO, size)
			for b in [title.continue_button, title.play_button, title.host_button, title.join_button, title.settings_button, title.quit_button]:
				if not _inside(b.get_global_rect(), area):
					bad.append("title %s at %sx%s" % [b.text, size, scale])
			if size == UI_SIZES[0] and scale == 1.0:
				check(get_viewport().gui_get_focus_owner() in [title.continue_button, title.play_button], "the title focuses its first button for keyboard and controller")
				title.show_sub("host")
				await _settle()
				check(title.flow.get_global_rect().size.x >= 2 * 400, "Host: the hero and table cards sit side by side at 1280x720")
				var ev := InputEventAction.new()
				ev.action = "ui_cancel"
				ev.pressed = true
				get_viewport().push_input(ev)
				await _settle()
				check(title.mode == "" and title.main_page.visible, "Esc / B goes back to the title's main page")
			var settings := SettingsScreen.new(cfg)
			frame.add_child(settings)
			settings.theme = title.theme
			settings.set_ui_scale(scale)
			settings.open(false)
			await _settle()
			if not _inside(settings.panel.get_global_rect(), area) or not _inside(settings.back_button.get_global_rect(), area):
				bad.append("settings at %sx%s" % [size, scale])
			var pause := PauseMenu.new()
			frame.add_child(pause)
			pause.theme = title.theme
			pause.set_ui_scale(scale)
			pause.open("Hosting", "Leave and close the table?")
			await _settle()
			for b in [pause.resume_button, pause.settings_button, pause.leave_button]:
				if not _inside(b.get_global_rect(), area):
					bad.append("pause %s at %sx%s" % [b.text, size, scale])
			frame.queue_free()
	check(bad.is_empty(), "title, settings and pause menus fit every window size and UI scale %s" % str(bad))


## The HUD's blocks never overlap and stay on screen, at every size and UI scale, with
## a big party, a hosting line, a long banner, a hint and a full story page (0.9.0: the HUD at
## the edges; tests/test_hud.gd holds the pass criteria and the fight of twelve).
func _test_hud_layout() -> void:
	var problems: Array = []
	CombatTests._arena(["fighter", "rogue", "cleric", "wizard", "fighter", "rogue"])
	for i in 6:
		GameState.players[GameState.player_order[i]]["name"] = "Bartholomew Underhill %d" % i
	for size in UI_SIZES:
		for scale in UI_SCALES:
			for party_size in [1, 6]:
				var hud := Hud.new()
				var frame := _ui_frame(hud, size, scale)
				# the dice roller in the map's bottom-left corner, as main.gd places it
				var dcfg := ConfigFile.new()
				dcfg.set_value("ui", "scale", scale)
				var dice := DiceRoller.create(frame, Presenter.new(), dcfg)
				hud.attach_dice(dice)
				hud.show_where("The Saltmill of the North  ·  Level 3")
				hud.show_host("Hosting on port 24565 · friends join at 192.168.1.20 or 10.0.0.7 (5 friends connected)" if party_size > 1 else "")
				hud.show_party(HudTests._party(str(GameState.player_order[1])).slice(0, party_size))
				hud.show_banner("Exploring  ·  Bartholomew Underhill 1", false)
				hud.show_actions(GameState.players[GameState.player_order[1]], {"own_heroes": party_size})
				hud.show_hint("move", Hints.text("move"))
				for i in 60:
					hud.log_label.add_entry({"kind": "system", "text": "Line %d of the story so far, long enough to wrap on the story page." % i})
				await _settle()
				hud._relayout()
				await _settle()
				var where := "%dx%d scale %.2f party %d" % [size.x, size.y, scale, party_size]
				problems.append_array(HudTests._blocks_problems(self, hud, dice, size, where))
				if hud.story_page.size.x > size.x * Hud.STORY_MAX_SHARE + 1.0:
					problems.append("story page too wide at %s" % where)
				if hud.story_page.log_label.size.y < 40.0 * scale:
					problems.append("story squeezed to %d px at %s" % [hud.story_page.log_label.size.y, where])
				frame.queue_free()
	check(problems.is_empty(), "HUD blocks never overlap or leave the screen: %s" % str(problems.slice(0, 6)))


func _press(key: Key) -> void:
	for down in [true, false]:
		var ev := InputEventKey.new()   # like a real keyboard: logical and physical code
		ev.keycode = key
		ev.physical_keycode = key
		ev.pressed = down
		Input.parse_input_event(ev)
		await get_tree().process_frame
	await _settle()


func _focused_text() -> String:
	var f := get_viewport().gui_get_focus_owner()
	return str(f.get("text")) if f else ""


## The real main scene, driven by key presses only: title -> Play -> a game -> the Esc
## menu -> Settings -> back -> the text box -> leave. Menus must never eat game keys.
func _test_keyboard_only() -> void:
	var main: Node = load("res://scenes/main.tscn").instantiate()
	main.set("save_choices", false)   # never touch the player's settings.cfg
	add_child(main)
	await _settle()
	main.title.show_main()
	main.title.continue_button.visible = false
	main.title.focus_first([main.title.play_button])
	await _settle()
	check(_focused_text() == "Play here", "the title opens with Play focused")
	await _press(KEY_ENTER)
	check(main.title.mode == "play" and _focused_text() == "Begin the delve", "Enter opens Play here, focus on its start button")
	await _press(KEY_ESCAPE)
	check(main.title.mode == "", "Esc goes back to the title")
	await _press(KEY_ENTER)
	await _press(KEY_ENTER)
	check(main.in_game and get_viewport().gui_get_focus_owner() == null, "Enter, Enter: in a game, and no button keeps the focus")
	var id: String = main._acting_id()
	var start: Vector2i = GameState.players[id]["pos"]
	await _press(KEY_D)
	await _press(KEY_S)
	check(GameState.players[id]["pos"] != start, "game keys reach the game after the title")
	await _press(KEY_ESCAPE)
	check(main.pause_menu.visible and _focused_text() == "Resume", "Esc opens the in-game menu on Resume")
	var held: Vector2i = GameState.players[id]["pos"]
	await _press(KEY_D)
	check(GameState.players[id]["pos"] == held, "no moves while the menu is open")
	await _press(KEY_DOWN)
	await _press(KEY_ENTER)
	check(main.settings_screen.visible, "Settings opens from the in-game menu")
	await _press(KEY_ESCAPE)
	check(main.pause_menu.visible and not main.settings_screen.visible, "Esc in Settings goes back to the in-game menu")
	await _press(KEY_ESCAPE)
	check(not main.pause_menu.visible, "Esc again resumes")
	await _press(KEY_ENTER)
	check(main.input_line.has_focus(), "Enter opens the text box")
	await _press(KEY_ESCAPE)
	check(not main.input_line.has_focus() and not main.pause_menu.visible, "Esc leaves the text box (and opens no menu)")
	var before: Vector2i = GameState.players[main._acting_id()]["pos"]
	await _press(KEY_A)
	check(GameState.players[main._acting_id()]["pos"] != before, "game keys work again after the text box")
	main.dice_roller.show_event({"type": "attack", "attacker": main._acting_id(), "target": "x", "hit": false, "natural": 7})
	check(main.dice_roller.visible and main.dice_roller.showing(), "in a game the die shows a roll")
	# reduce motion applies live, from the settings screen's change, to map, log and dice
	var was: bool = Settings.reduce_motion(main.cfg)
	main.cfg.set_value("ui", "reduce_motion", true)
	main._on_setting_changed("ui", "reduce_motion")
	check(main.board.reduce_motion and main.log_label.reduce_motion and main.dice_roller.reduce_motion and not main.log_label.typing(), "reduce motion reaches the map, the narration and the dice at once")
	main.cfg.set_value("ui", "reduce_motion", was)
	main._on_setting_changed("ui", "reduce_motion")
	check(main.board.reduce_motion == was and main.dice_roller.reduce_motion == was, "and turns back off")
	# 0.9.0 T4: the worlds are cards above the table card (Random, Classic and every world)
	check(main.title.world_cards.size() == GameData.settings.size() + 2 and main.title.world_card.get_parent() == main.title.table_column
		and main.title.world_card.get_index() < main.title.game_card.get_index() and main.title.world_cards.has("random") and main.title.world_cards.has(""),
		"the World cards sit above the title's table card: Random, Classic and each world")
	await _press(KEY_ESCAPE)
	await _press(KEY_DOWN)
	await _press(KEY_DOWN)
	await _press(KEY_ENTER)
	check(main.credits_screen.visible and not main.pause_menu.visible and _focused_text() == "Back", "Esc > Credits by keyboard: the credits, Back focused")
	await _press(KEY_ESCAPE)
	check(main.pause_menu.visible and not main.credits_screen.visible, "Esc in Credits goes back to the in-game menu")
	await _press(KEY_DOWN)
	await _press(KEY_DOWN)
	await _press(KEY_DOWN)
	await _press(KEY_ENTER)
	check(main.pause_menu.confirm_box.visible and _focused_text() == "Stay", "leaving a local game asks first, focus on Stay")
	await _press(KEY_RIGHT)
	await _press(KEY_ENTER)
	check(main.title.visible and not main.in_game and main.title.mode == "" and _focused_text() != "", "Leave: back on the title's main page, a button focused")
	check(not main.dice_roller.visible and not main.dice_roller.showing(), "the last game's die doesn't show over the title")
	Net.leave()
	main.queue_free()
	await _settle()
# --- game feel (G6): lighting, feedback, dice, typed narration, reduce motion -----------

func _test_lighting_classification() -> void:
	# a hand-made strip: eye at x=0, floor to x=12, a wall at x=3 on the row below
	var d := DungeonGenerator.new(1)
	d.tiles.clear()
	d.revealed.clear()
	for x in 13:
		d.tiles[Vector2i(x, 0)] = DungeonGenerator.Tile.FLOOR
		d.revealed[Vector2i(x, 0)] = true
	for x in 6:
		d.tiles[Vector2i(x, 1)] = DungeonGenerator.Tile.FLOOR if x != 3 else DungeonGenerator.Tile.WALL
		d.revealed[Vector2i(x, 1)] = true
	d.tiles[Vector2i(4, 2)] = DungeonGenerator.Tile.FLOOR
	d.revealed[Vector2i(4, 2)] = true
	var seen := Lighting.visible_from(d, [Vector2i(0, 0)], 8)
	check(Lighting.classify(d, Vector2i(0, 0), seen) == Lighting.Seen.VISIBLE, "light: the eye's own tile is visible")
	check(Lighting.classify(d, Vector2i(8, 0), seen) == Lighting.Seen.VISIBLE, "light: 8 steps away in the open is visible")
	check(Lighting.classify(d, Vector2i(9, 0), seen) == Lighting.Seen.REMEMBERED, "light: 9 steps (past sight 8) is only remembered")
	check(Lighting.classify(d, Vector2i(3, 1), seen) == Lighting.Seen.VISIBLE, "light: a wall in view is lit")
	check(Lighting.classify(d, Vector2i(50, 50), seen) == Lighting.Seen.UNKNOWN, "light: unexplored stays dark")
	# behind the wall at (3,1), looking from (0,1): (4,1) and (5,1) are hidden
	var low := Lighting.visible_from(d, [Vector2i(0, 1)], 8)
	check(not low.has(Vector2i(4, 1)) and low.has(Vector2i(2, 1)), "light: a wall blocks the line of sight")
	check(Lighting.classify(d, Vector2i(4, 1), low) == Lighting.Seen.REMEMBERED, "light: explored but blocked is remembered")
	check(Lighting.visible_from(null, [Vector2i.ZERO], 8).is_empty(), "light: no map, nothing seen")
	# shading: dark > remembered > far in sight > near a torch
	var near := Lighting.shade(Lighting.Seen.VISIBLE, 0.0, 8)
	var far := Lighting.shade(Lighting.Seen.VISIBLE, 8.0, 8)
	var mem := Lighting.shade(Lighting.Seen.REMEMBERED, 0.0, 8)
	var dark := Lighting.shade(Lighting.Seen.UNKNOWN, 0.0, 8)
	check(near.a < far.a and far.a < mem.a and mem.a < dark.a and dark.a == 1.0, "light: shading darkens near < far < remembered < unknown (%.2f %.2f %.2f %.2f)" % [near.a, far.a, mem.a, dark.a])
	var mono := true
	for i in 16:
		mono = mono and Lighting.shade(Lighting.Seen.VISIBLE, i * 0.5, 8).a <= Lighting.shade(Lighting.Seen.VISIBLE, i * 0.5 + 0.5, 8).a
	check(mono, "light: the falloff never brightens with distance")
	check(Lighting.nearest_light(Vector2(3, 4), [Vector2(0, 0), Vector2(3, 3)]) == 1.0 and Lighting.nearest_light(Vector2.ZERO, []) == INF, "light: distance to the nearest torch")
	var bytes := Lighting.paint(d, Rect2i(-1, 0, 3, 2), seen, [Vector2(0, 0)], 8)
	check(bytes.size() == 3 * 2 * 4, "light: one RGBA pixel per tile")
	check(bytes[3] == 255 and bytes[7] == Lighting.NEAR_COLOR.a8, "light: unknown pixels are opaque, the eye's tile is clear")
	# in a real dungeon: the whole start room is seen, rooms left behind are remembered
	GameState.new_game(321, ["Ann"], 1)
	var gd: DungeonGenerator = GameState.dungeon
	var hp: Vector2i = GameState.players[GameState.player_order[0]]["pos"]
	var room: Dictionary = gd.rooms[gd.room_at(hp)]
	var in_room := Lighting.visible_from(gd, [hp], GameData.balance.sight_tiles)
	var all_room := true
	for p in gd.room_floor_tiles(room):
		all_room = all_room and in_room.has(p)
	var corner: Vector2i = Vector2i(room["rect"].position) - Vector2i.ONE
	check(all_room and in_room.has(corner), "light: a hero sees the whole room they stand in, walls included")
	for k in 6:
		var keys: Array = gd.doors.keys()
		keys.sort()
		gd.open_door(keys[0])
	var remembered := 0
	for p in gd.revealed:
		if Lighting.classify(gd, p, in_room) == Lighting.Seen.REMEMBERED:
			remembered += 1
	check(remembered > 0, "light: explored tiles out of sight are remembered (%d)" % remembered)
	# the view's sight and the rules' awareness agree: every monster the rules would wake
	# by sight from here stands on a tile the view shows as seen
	var agree := true
	var sight := GameData.balance.sight_tiles
	for x in range(hp.x - sight, hp.x + sight + 1):
		for y in range(hp.y - sight, hp.y + sight + 1):
			var p := Vector2i(x, y)
			if gd.revealed.has(p) and absi(p.x - hp.x) + absi(p.y - hp.y) <= sight and gd.has_line_of_sight(hp, p):
				agree = agree and in_room.has(p)
	check(agree, "light: what the rules can see from a hero is lit on screen")


func _test_light_overlay() -> void:
	var mv = load("res://scripts/world/map_view.gd").new()
	add_child(mv)
	check(mv._tokens.light_mask == 0 and mv._effects.light_mask == 0, "torch light doesn't tint the tokens (players' colors stay true) or the numbers")
	GameState.new_game(321, ["Ann"], 1)
	for k in 6:
		var keys: Array = GameState.dungeon.doors.keys()
		keys.sort()
		GameState.dungeon.open_door(keys[0])
	mv.refresh()
	var area := Rect2i(-20, -12, 44, 27)
	var id: String = GameState.player_order[0]
	var hp: Vector2i = GameState.players[id]["pos"]
	var lo: LightOverlay = mv.light
	lo.update(GameState.dungeon, {id: Vector2(hp)}, area, 8, 0.016)
	var after_first: int = lo.repaints
	lo.update(GameState.dungeon, {id: Vector2(hp)}, area, 8, 0.016)
	check(after_first == 1 and lo.repaints == 1, "light: a quiet frame repaints nothing (%d)" % lo.repaints)
	check(lo.seen.has(hp), "light: the hero's tile is seen")
	lo.update(GameState.dungeon, {id: Vector2(hp) + Vector2(0.4, 0)}, area, 8, 0.016)
	check(lo.repaints == 1, "light: moving within a tile only moves the torch")
	lo.update(GameState.dungeon, {id: Vector2(hp)}, area.grow(1), 8, 0.016)
	check(lo.repaints == 2, "light: the camera crossing a tile repaints")
	mv.refresh()
	lo.update(GameState.dungeon, {id: Vector2(hp)}, area.grow(1), 8, 0.016)
	check(lo.repaints == 3, "light: a rules change repaints")
	# creatures: awake and out of sight are hidden; sleeping where seen stay (dimmed)
	var far := Vector2i(9999, 9999)
	for p in GameState.dungeon.revealed:
		if not lo.seen.has(p):
			far = p
			break
	check(far != Vector2i(9999, 9999), "light: some explored tile is out of sight")
	check(mv.shows_creature(hp, true), "light: an awake creature in sight is drawn")
	check(not mv.shows_creature(far, true), "light: an awake creature out of sight is hidden")
	check(mv.shows_creature(far, false), "light: a sleeping creature where it was seen is drawn")
	check(not mv.shows_creature(Vector2i(-5000, -5000), false), "light: nothing is drawn in the unexplored dark")
	mv.reduce_motion = true
	check(mv.presenter.reduce_motion and lo.reduce_motion, "reduce motion reaches the presenter and the torches")
	GameState.game_event.disconnect(mv.presenter.push)
	mv.free()


func _test_presenter_feedback() -> void:
	var pr := Presenter.new()
	var truth := {"h1": Vector2i(0, 0), "m1": Vector2i(1, 0)}
	var tf := func() -> Dictionary: return truth
	var began: Array = []
	pr.began.connect(func(ev): began.append(ev["type"]))
	pr.push({"seq": 1, "type": "spawned", "actor": "h1", "pos": Vector2i(0, 0)})
	pr.push({"seq": 2, "type": "spawned", "actor": "m1", "pos": Vector2i(1, 0)})
	pr.advance(0.0, tf)
	check(began == ["spawned", "spawned"], "presenter: began fires as each event starts (%s)" % str(began))
	var play := func(ev: Dictionary) -> void:
		pr.push(ev)
		for i in 30:
			pr.advance(0.02, tf)
	# a hit: the target is knocked back mid-blow, then flashes, takes a number and an impact ring
	pr.push({"seq": 3, "type": "attack", "attacker": "h1", "target": "m1", "hit": true, "crit": false, "damage": 4, "natural": 14})
	pr.advance(0.13, tf)
	check(pr.offsets.get("m1", Vector2.ZERO).x > 0.0, "presenter: a hit knocks the target back")
	for i in 20:
		pr.advance(0.02, tf)
	check(pr.offsets.is_empty(), "presenter: nudges end with the attack")
	check(pr.rings.size() == 1 and pr.rings[0]["color"] == Presenter.HIT_COLOR, "presenter: a hit leaves an impact ring")
	for i in 60:
		pr.advance(0.02, tf)
	check(pr.rings.is_empty() and pr.floaters.is_empty(), "presenter: rings and numbers fade out")
	# a miss: the target sidesteps, "miss", no ring
	pr.push({"seq": 4, "type": "attack", "attacker": "h1", "target": "m1", "hit": false, "crit": false, "damage": 0, "natural": 1})
	pr.advance(0.13, tf)
	var dodge: Vector2 = pr.offsets.get("m1", Vector2.ZERO)
	check(absf(dodge.y) > 0.0 and is_zero_approx(dodge.x), "presenter: a miss is a sidestep (%s)" % str(dodge))
	for i in 20:
		pr.advance(0.02, tf)
	check(pr.rings.is_empty() and pr.floaters.size() == 1 and pr.floaters[0]["text"] == "miss", "presenter: a miss floats 'miss'")
	# a crit: gold ring, big number, a camera nudge
	play.call({"seq": 5, "type": "attack", "attacker": "h1", "target": "m1", "hit": true, "crit": true, "damage": 9, "natural": 20})
	var crit_ring := pr.rings.filter(func(r): return r["color"] == Presenter.CRIT_COLOR)
	check(crit_ring.size() == 1, "presenter: a crit bursts gold")
	check(pr.floaters.any(func(f): return f["text"] == "CRIT 9" and int(f["size"]) > 15), "presenter: a crit's number is bigger")
	# a heal: green flash, green ring, +N
	play.call({"seq": 6, "type": "healed", "actor": "h1", "amount": 5, "rolled": 5, "item_id": "potion_of_healing"})
	check(pr.flash_colors.get("h1") == Presenter.HEAL_COLOR or not pr.flashes.has("h1"), "presenter: a heal flashes green")
	check(pr.floaters.any(func(f): return f["text"] == "+5" and f["color"] == Presenter.HEAL_COLOR), "presenter: a heal floats +N in green")
	pr.push({"seq": 7, "type": "healed", "actor": "h1", "amount": 3, "rolled": 3})
	pr.advance(0.25, tf)
	check(pr.flash_colors.get("h1") == Presenter.HEAL_COLOR and pr.flashes.has("h1"), "presenter: the heal flash is green while it shows")
	# doors and turns
	play.call({"seq": 8, "type": "door_open", "actor": "h1", "pos": Vector2i(2, 0), "room": 1, "kind": "well room"})
	check(pr.floaters.any(func(f): return f["text"] == "Well Room"), "presenter: an opened door names its room")
	check(pr.rings.any(func(r): return r["color"] == Presenter.DOOR_COLOR), "presenter: an opened door rings")
	play.call({"seq": 9, "type": "door_blocked", "actor": "h1", "pos": Vector2i(2, 0)})
	check(pr.floaters.any(func(f): return f["text"] == "blocked"), "presenter: a blocked door says so")
	pr.push({"seq": 10, "type": "turn_start", "actor": "h1", "round": 1})
	pr.advance(0.1, tf)
	check(pr.rings.any(func(r): return r["color"] == Presenter.TURN_COLOR), "presenter: a hero's turn pulses a ring")
	# floating labels never cover each other: a new one starts above any still rising on
	# its tile or the tile below it (a fight's "miss", "11", "miss" on one spot)
	var stack := Presenter.new()
	stack._float({"pos": Vector2(3, 4), "text": "miss", "color": Color.WHITE, "t": 1.0})
	stack._tick_effects(0.4)
	stack._float({"pos": Vector2(3, 4), "text": "11", "color": Color.WHITE, "t": 1.0})
	stack._float({"pos": Vector2(3, 5), "text": "miss", "color": Color.WHITE, "t": 1.0})
	stack._float({"pos": Vector2(3, 3), "text": "!", "color": Color.WHITE, "t": 1.0})
	var screen_y := func(f: Dictionary) -> float: return float(f["pos"].y) * Presenter.TILE_PX - Presenter.floater_rise(f)
	var ys: Array = stack.floaters.map(func(f): return screen_y.call(f))
	var apart := true
	for i in ys.size():
		for j in ys.size():
			if i < j and absf(float(ys[i]) - float(ys[j])) < Presenter.FLOAT_GAP - 0.01:
				apart = false
	check(apart, "presenter: stacked floating labels stay at least a line apart (%s)" % str(ys))
	stack._tick_effects(0.3)
	var ys2: Array = stack.floaters.map(func(f): return screen_y.call(f))
	check(ys2.size() == ys.size() and range(ys.size()).all(func(i): return is_equal_approx(float(ys[i]) - float(ys2[i]), 0.3 * Presenter.FLOAT_RISE)), "presenter: they rise together, so they stay apart")
	# catching up: a long queue is flagged and plays faster
	for i in 12:
		pr.push({"seq": 20 + i, "type": "moved", "actor": "m1", "from": Vector2i(1, 0), "to": Vector2i(1, 0)})
	check(pr.catching_up() and pr.speed() > 1.0, "presenter: a backlog is flagged as catching up")
	for i in 100:
		pr.advance(0.05, tf)
	check(not pr.catching_up() and pr.speed() == 1.0, "presenter: normal speed once caught up")
	# reduce motion: no shake, no nudges, rings don't grow
	var calm := Presenter.new()
	calm.reduce_motion = true
	calm.push({"seq": 1, "type": "spawned", "actor": "h1", "pos": Vector2i(0, 0)})
	calm.push({"seq": 2, "type": "spawned", "actor": "m1", "pos": Vector2i(1, 0)})
	calm.push({"seq": 3, "type": "attack", "attacker": "h1", "target": "m1", "hit": true, "crit": true, "damage": 9, "natural": 20})
	calm.advance(0.13, tf)
	check(not calm.offsets.has("m1"), "reduce motion: the target isn't nudged")
	for i in 10:
		calm.advance(0.02, tf)
	check(calm.shake == 0.0, "reduce motion: no camera shake on a crit")
	check(calm.rings.size() == 1 and calm.rings[0]["from"] == calm.rings[0]["to"], "reduce motion: rings fade in place")
	check(calm.floaters.any(func(f): return f["text"] == "CRIT 9"), "reduce motion: the crit still reads")


func _test_dice_roller() -> void:
	var hero_crit := DiceRoller.roll_of({"type": "attack", "attacker": "h1", "target": "m1", "hit": true, "crit": true, "damage": 9, "natural": 20})
	check(hero_crit["sides"] == 20 and hero_crit["value"] == 20 and hero_crit["flair"] == "crit" and hero_crit["by_hero"], "dice: a hero's crit")
	var gm_fumble := DiceRoller.roll_of({"type": "attack", "attacker": "m1", "attacker_key": "goblin", "target": "h1", "hit": false, "crit": false, "damage": 0, "natural": 1})
	check(gm_fumble["flair"] == "fumble" and not gm_fumble["by_hero"] and not gm_fumble["success"], "dice: a creature's natural 1 is a fumble on its own die")
	check(DiceRoller.roll_of({"type": "death_save", "actor": "h1", "natural": 20, "success": true})["flair"] == "crit", "dice: a death save of 20 glows")
	check(DiceRoller.roll_of({"type": "death_save", "actor": "h1", "natural": 7, "success": false})["kind"] == "save", "dice: death saves roll")
	var adv := DiceRoller.roll_of({"type": "check_success", "actor": "h1", "ability": "wis", "skill": "animal_handling", "natural": 15, "rolls": [3, 15], "dc": 12, "total": 17})
	check(adv["value"] == 15 and adv["other"] == 3 and adv["label"] == "animal handling", "dice: advantage shows the kept die and the other one")
	check(DiceRoller.roll_of({"type": "check_fail", "actor": "h1", "ability": "str"}).is_empty(), "dice: a check without a roll throws nothing")
	var heal := DiceRoller.roll_of({"type": "healed", "actor": "h1", "item": "Potion of Healing", "amount": 4, "rolled": 7})
	check(heal["kind"] == "heal" and heal["value"] == 7, "dice: a heal shows its rolled total")
	check(DiceRoller.roll_of({"type": "moved"}).is_empty() and DiceRoller.roll_of({"type": "door_open"}).is_empty(), "dice: no roll, no die")
	# tumbling, landing, skipping
	var dr := DiceRoller.new()
	add_child(dr)
	var ev := {"type": "attack", "attacker": "h1", "target": "m1", "hit": true, "crit": false, "damage": 5, "natural": 13}
	dr.show_event(ev)
	check(not dr.landed() and dr.showing(), "dice: a roll starts tumbling")
	var faces := {}
	for i in 6:
		dr.advance(0.06)
		faces[dr.face()] = true
		check(dr.face() >= 1 and dr.face() <= 20, "dice: tumbling faces are d20 faces")
	dr.advance(DiceRoller.TUMBLE_SECONDS)
	check(dr.landed() and dr.face() == 13, "dice: it lands on the rolled number")
	dr.show_event(ev)
	var key := InputEventKey.new()
	key.keycode = KEY_W
	key.pressed = true
	dr._input(key)
	check(dr.landed() and dr.face() == 13, "dice: a key press lands it at once")
	dr.show_event(ev, true)
	check(dr.landed(), "dice: when catching up it lands at once")
	dr.advance(DiceRoller.HOLD_SECONDS + DiceRoller.FADE_SECONDS + 0.1)
	check(not dr.showing() and dr.roll.is_empty(), "dice: it fades away after a while")
	dr.reduce_motion = true
	dr.show_event(ev)
	check(dr.landed() and dr.face() == 13, "reduce motion: the die shows its number without tumbling")
	dr.free()
	# hooked to a presenter: rolls start as their event begins; a backlog lands at once
	var cfg := ConfigFile.new()
	cfg.set_value("ui", "reduce_motion", false)
	var holder := Node.new()
	add_child(holder)
	var pr := Presenter.new()
	var tf := func() -> Dictionary: return {}
	var hooked := DiceRoller.create(holder, pr, cfg)
	pr.push({"seq": 1, "type": "death_save", "actor": "h1", "natural": 4, "success": false})
	pr.advance(0.01, tf)
	check(hooked.roll.get("value") == 4 and not hooked.landed(), "dice: a death save starts the die tumbling")
	for i in 10:
		pr.push({"seq": 2 + i, "type": "moved", "actor": "x", "from": Vector2i.ZERO, "to": Vector2i.ZERO})
	pr.push({"seq": 20, "type": "attack", "attacker": "h1", "target": "m1", "hit": false, "crit": false, "damage": 0, "natural": 2})
	for i in 40:
		pr.advance(0.02, tf)
		if hooked.roll.get("value") == 2:
			break
	check(hooked.roll.get("value") == 2, "dice: the queued attack's die shows")
	holder.free()
	# the dice's sound: the heroes' rolls clatter; creatures' and heal totals don't
	check(AudioDirector.roll_sound_for(ev) == ["dice_roll"], "dice sound: a hero's attack")
	check(AudioDirector.roll_sound_for({"type": "attack", "attacker": "m1", "attacker_key": "goblin", "hit": true, "crit": false, "natural": 9}).is_empty(), "dice sound: creatures roll quietly")
	check(AudioDirector.roll_sound_for({"type": "death_save", "actor": "h1", "natural": 9, "success": false}) == ["dice_roll"], "dice sound: a death save")
	check(AudioDirector.roll_sound_for({"type": "healed", "actor": "h1", "rolled": 5}).is_empty(), "dice sound: none for a heal")
	check(AudioDirector.sound_for({"type": "attack", "hit": false, "crit": false, "natural": 1}, true) == ["attack_fumble", "attack_miss"], "a hero's natural 1: fumble, falling back to the miss")


func _test_narration_log() -> void:
	var log := NarrationLog.new()
	log.size = Vector2(400, 300)
	add_child(log)
	log.add_entry({"kind": "combat", "text": "The goblin hits Ann."})
	check(not log.typing() and log.visible_characters == -1, "narration: combat lines appear at once")
	var before := log.get_total_character_count()
	log.add_entry({"kind": "gm", "text": "Rows of rotten bunks. Someone left in a hurry."})
	var total := log.get_total_character_count()
	check(total > before, "narration: the GM line was added (%d -> %d chars)" % [before, total])
	check(log.typing() and log.visible_characters == before, "narration: a GM line starts hidden and is typed out")
	log._tween.custom_step(0.2)
	var mid := log.visible_characters
	check(mid > before and mid < total, "narration: part of the line shows after a moment (%d of %d)" % [mid, total])
	log._tween.custom_step(10.0)
	check(not log.typing() and log.visible_characters == -1, "narration: the whole line shows once typed")
	# a key press shows it whole
	log.add_entry({"kind": "gm", "text": "A long hall stretches ahead, pillars marching into the gloom."})
	var key := InputEventKey.new()
	key.keycode = KEY_SPACE
	key.pressed = true
	log._input(key)
	check(not log.typing() and log.visible_characters == -1, "narration: a key press shows the line at once")
	# a new line while typing finishes the typing first, so rolls are never held back
	log.add_entry({"kind": "gm", "text": "The air smells of wet stone and old smoke."})
	log.add_entry({"kind": "roll", "text": "Ann rolls 14."})
	check(not log.typing() and log.visible_characters == -1, "narration: a new line finishes the one being typed")
	# a very long line never takes more than MAX_TYPE_SECONDS
	log.add_entry({"kind": "gm", "text": "word ".repeat(200)})
	log._tween.custom_step(NarrationLog.MAX_TYPE_SECONDS + 0.05)
	check(not log.typing(), "narration: a long reply is typed within %.0f s" % NarrationLog.MAX_TYPE_SECONDS)
	# brackets in GM text are shown, not parsed as markup
	log.add_entry({"kind": "gm", "text": "[b]not bold[/b]"})
	log.finish()
	check(log.get_parsed_text().contains("[b]not bold[/b]"), "narration: markup in GM text is shown as text")
	log.reduce_motion = true
	log.add_entry({"kind": "gm", "text": "The torches gutter."})
	check(not log.typing() and log.visible_characters == -1, "reduce motion: narration appears whole")
	log.free()


func _test_reduce_motion_setting() -> void:
	check(Settings.DEFAULTS["ui"].has("reduce_motion") and Settings.DEFAULTS["ui"]["reduce_motion"] == false, "settings: reduce motion exists and is off by default")
	var cfg := ConfigFile.new()
	check(not Settings.reduce_motion(cfg), "settings: reduce motion off when unset")
	cfg.set_value("ui", "reduce_motion", true)
	check(Settings.reduce_motion(cfg), "settings: reduce motion on")
	var holder := Node.new()
	add_child(holder)
	var dr := DiceRoller.create(holder, Presenter.new(), cfg)
	check(dr.reduce_motion, "settings: the dice roller follows reduce motion")
	holder.free()
