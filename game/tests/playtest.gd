extends Node
## Balance playtest: bots play many seeded games and print a table (roadmap G3).
## Run: scripts/playtest.sh [--seeds=N] [--first-seed=S] [--sizes=2,3,4] [--bot=sensible|naive]
##      [--no-rest] [--rooms=12] [--survive=8] [--games] [--log]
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
	var t := Time.get_ticks_msec()
	var games: Array = []
	for size in sizes:
		for mix in Playtest.mixes(size):
			for s in range(first, first + seeds):
				var g := bot.play_game(s, mix)
				games.append(g)
				if per_game:
					print("GAME seed=%d mix=%s rooms=%d stuck=%s wiped=%s depth=%d fights=%d potions=%d rests=%d deaths=%s steps=%d" % [
						s, g["mix"], g["rooms"], g["stuck"], g["wiped"], g["wipe_depth"], g["fights"].size(), g["potions"], g["rests"], g["deaths"], g["steps"]])
				if show_log:
					for e in GameState.log_entries:
						print("  [%s] %s" % [e["kind"], e["text"]])
	print("PLAYTEST bot=%s rest=%s seeds=%d..%d sizes=%s goal=%d rooms data=%s (%.1f s)" % [
		bot.style, bot.rest, first, first + seeds - 1, sizes, bot.room_goal, GameData.fingerprint.left(12), (Time.get_ticks_msec() - t) / 1000.0])
	print(Playtest.table(games, survive))
	get_tree().quit(0)
