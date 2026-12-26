extends Node
## Balance playtest: bots play many seeded games and print a table (roadmap G3).
## Whole runs (0.10.0): --runs=short|standard|long plays each game until the delve is won or lost.
## Run: scripts/playtest.sh [--seeds=N] [--first-seed=S] [--sizes=2,3,4] [--bot=sensible|naive]
##      [--no-rest] [--rooms=12] [--survive=8] [--games] [--log] [--species=suggested] [--set=encounters.monster_chance=0.4 ...]
##      [--new-creatures] (0.12.0: the biomes' creatures in every room's mix; a per-biome table is always printed)
## The bots' heroes rotate over every species (Playtest.bot_choice()); --species=suggested plays each class's own.
## --set tries a balance.json value without editing the file (dotted path = JSON value).
## Deterministic: the same flags and data give the same table. See docs/TESTING.md.


func _ready() -> void:
	GameData.ensure_loaded()
	GameState.debug_enabled = false
	var seeds := 20
	var first := 1
	var sizes: Array = [2, 3, 4]
	var bot := Playtest.new()
	var survive := 8
	var per_game := false
	var show_log := false
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--seeds="):
			seeds = maxi(1, a.trim_prefix("--seeds=").to_int())
		elif a.begins_with("--first-seed="):
			first = a.trim_prefix("--first-seed=").to_int()
		elif a.begins_with("--sizes="):
			sizes = Array(a.trim_prefix("--sizes=").split(",")).map(func(s): return clampi(int(s), 1, 6))
		elif a.begins_with("--bot="):
			bot.style = a.trim_prefix("--bot=")
		elif a == "--no-rest":
			bot.rest = false
		elif a.begins_with("--rooms="):
			bot.room_goal = maxi(1, a.trim_prefix("--rooms=").to_int())
		elif a.begins_with("--survive="):
			survive = a.trim_prefix("--survive=").to_int()
		elif a == "--games":
			per_game = true
		elif a == "--log":
			show_log = true
		elif a.begins_with("--runs="):   # 0.10.0 T1: whole runs to the lair (short | standard | long)
			bot.run_length = Run.clamp_length(a.trim_prefix("--runs="))
			bot.room_goal = 100000
			if bot.world == "":
				bot.world = "random"   # every world's lair (--world= picks one)
		elif a.begins_with("--world="):
			bot.world = a.trim_prefix("--world=")
		elif a == "--species=suggested":
			bot.species_mix = false   # each class's suggested species (0.8.0's bots)
		elif a == "--new-creatures":
			GameData.pool_all = true   # 0.12.0 T5: the biomes' creatures join every room's even pick (biome_only)
		elif a.begins_with("--difficulty="):
			bot.difficulty = Playtest.parse_difficulty(a.trim_prefix("--difficulty="))   # 0.10.0: story, standard, grim, custom:knob=v,...
	var overrides: Array = []
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--set="):
			overrides.append(a.trim_prefix("--set="))
	if not overrides.is_empty():
		_override_balance(overrides)
	var t := Time.get_ticks_msec()
	var games: Array = []
	for size in sizes:
		for mix in Playtest.mixes(size):
			for s in range(first, first + seeds):
				var g := bot.play_game(s, mix)
				games.append(g)
				if per_game:
					print("GAME seed=%d mix=%s rooms=%d stuck=%s wiped=%s depth=%d fights=%d potions=%d rests=%d deaths=%s steps=%d won=%s lair=%s lair_rounds=%d levels=%d" % [
						s, g["mix"], g["rooms"], g["stuck"], g["wiped"], g["wipe_depth"], g["fights"].size(), g["potions"], g["rests"], g["deaths"], g["steps"],
						g["won"], g["lair_key"], g["lair_rounds"], g["dungeon_levels"]])
				if show_log:
					for e in GameState.log_entries:
						print("  [%s] %s" % [e["kind"], e["text"]])
	print("PLAYTEST bot=%s rest=%s species=%s difficulty=%s seeds=%d..%d sizes=%s goal=%d rooms data=%s%s (%.1f s)" % [
		bot.style, bot.rest, "mix" if bot.species_mix else "suggested", Difficulty.describe(Difficulty.resolve(bot.difficulty)), first, first + seeds - 1, sizes, bot.room_goal, GameData.fingerprint.left(12),
		("" if overrides.is_empty() else " set=" + " ".join(overrides)) + (" new-creatures" if GameData.pool_all else ""), (Time.get_ticks_msec() - t) / 1000.0])
	print(Playtest.table(games, survive))
	print("BIOMES (each fight's room region; Biomes.of() for the level where a room has none)")
	print(Playtest.biome_table(games))
	if bot.run_length != "":
		print("RUNS length=%s (%d levels)" % [bot.run_length, Run.levels_of(bot.run_length)])
		print(Playtest.run_table(games))
	get_tree().quit(0)


## Rebuilds GameData.balance from balance.json with `path=value` overrides (value is JSON).
func _override_balance(overrides: Array) -> void:
	var raw = JSON.parse_string(FileAccess.get_file_as_string(GameData.BALANCE_PATH))
	for o in overrides:
		var eq := str(o).find("=")
		var keys := str(o).left(eq).split(".")
		var node: Dictionary = raw
		for i in keys.size() - 1:
			node = node[keys[i]]
		node[keys[keys.size() - 1]] = JSON.parse_string(str(o).substr(eq + 1))
	var errors: Array[String] = []
	GameData.balance = GameData.Balance.new(GameData._Reader.new(raw, GameData.BALANCE_PATH, errors))
	Difficulty.load_from(GameData._Reader.new(raw, GameData.BALANCE_PATH, errors))   # --set=difficulty.presets.story.values.mercy=4 too
	for e in errors:
		printerr("PLAYTEST bad --set: " + e)
