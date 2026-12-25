extends Node
## Sound census: bots play seeded games (the balance bot, Playtest) and every event is
## run through AudioDirector's mapping, counting which sound file would play. It ranks the
## most-heard sounds, so stand-ins and the owner's work go where the ear spends its time
## (roadmap 0.7.0 T5). A test tool: it plays only through GameState.handle_intent().
## Run: scripts/sound-census.sh [--seeds=N] [--sizes=2,3,4] [--top=10]
## Counts a name even when its file is missing (marked), so the ranking doesn't depend on
## which files exist.

var _counts: Dictionary = {}     # sound name -> times
var _assets := AssetLibrary.new(AudioDirector.AUDIO_DIR, true)


func _ready() -> void:
	GameData.ensure_loaded()
	GameState.debug_enabled = false
	var seeds := 5
	var sizes: Array = [2, 3, 4]
	var top := 10
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--seeds="):
			seeds = maxi(1, a.trim_prefix("--seeds=").to_int())
		elif a.begins_with("--sizes="):
			sizes = Array(a.trim_prefix("--sizes=").split(",")).map(func(s): return clampi(int(s), 1, 6))
		elif a.begins_with("--top="):
			top = maxi(1, a.trim_prefix("--top=").to_int())
	GameState.game_event.connect(_on_event)
	GameState.log_added.connect(_on_log)
	var bot := Playtest.new()
	var games := 0
	for size in sizes:
		for mix in Playtest.mixes(size):
			for s in range(1, 1 + seeds):
				bot.play_game(s, mix)
				games += 1
	var names := _counts.keys()
	names.sort_custom(func(a, b): return _counts[a] > _counts[b] or (_counts[a] == _counts[b] and str(a) < str(b)))
	var total := 0
	for n in names:
		total += int(_counts[n])
	print("SOUND CENSUS games=%d seeds=1..%d sizes=%s sounds=%d plays=%d" % [games, seeds, sizes, names.size(), total])
	for i in names.size():
		var n: String = names[i]
		var mark := "" if not _assets.sounds("sfx/" + n).is_empty() else "  (no file)"
		print("%s%3d  %-22s %7d  %5.1f%%%s" % ["*" if i < top else " ", i + 1, n, _counts[n], 100.0 * _counts[n] / maxf(1.0, total), mark])
	get_tree().quit(0)


func _on_event(ev: Dictionary) -> void:
	var by_hero := GameState.players.has(str(ev.get("actor", ev.get("attacker", ""))))
	_count(AudioDirector.sound_for(ev, by_hero))
	_count(AudioDirector.roll_sound_for(ev))
	_count(AudioDirector.launch_sound_for(ev))


func _on_log(entry: Dictionary) -> void:
	if entry.get("kind") == "gm":
		_count(["gm_speak"] as Array[String])


## The name that would play: the first with a file, else the last (the generic fallback).
func _count(names: Array[String]) -> void:
	if names.is_empty():
		return
	var pick := names[names.size() - 1]
	for n in names:
		if not _assets.sounds("sfx/" + n).is_empty():
			pick = n
			break
	_counts[pick] = int(_counts.get(pick, 0)) + 1
