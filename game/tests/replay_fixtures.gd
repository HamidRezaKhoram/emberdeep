class_name ReplayFixtures
extends RefCounted
## Rules regression fixtures (ROADMAP 0.8.0 T0): seeded bot games recorded once, kept in
## tests/replay_fixtures/, and replayed by every test run. Each file is a replay (Replay.save
## format) with three more keys: the hash of every event the game emitted (without its
## `seq`, which keeps counting across games), the hash of every log line, and their counts.
## A replay that still reaches its final state hash, with the same events and the same log
## text, shows that a refactor of the rules changed nothing a player or a peer can see.
##
## When a rules change is *meant* to change games (a new feature, a balance change), record
## the fixtures again on purpose and say so in the commit:
##   .tools/godot --headless --path game res://tests/record_fixtures.tscn
## A data change alone shows as `data_changed` in the result, like any replay.

const DIR := "res://tests/replay_fixtures/"

## The games: parties of 2-6, every class, levels 1, 3 and 5 (dev-mode set_level inputs at
## the start), long enough for doors, traps, searches, stairs, rests, potions, ranged
## attacks, cantrips, Second Wind, Action Surge, Divine Spark, Steady Aim, Uncanny Dodge,
## opportunity attacks, death saves and wipes.
const GAMES := [
	{"name": "l1_fr_s3", "seed": 3, "mix": ["fighter", "rogue"], "level": 1, "rooms": 10},
	{"name": "l1_cw_s5", "seed": 5, "mix": ["cleric", "wizard"], "level": 1, "rooms": 10},
	{"name": "l1_fcw_s8", "seed": 8, "mix": ["fighter", "cleric", "wizard"], "level": 1, "rooms": 12},
	{"name": "l1_rwcf_s11", "seed": 11, "mix": ["rogue", "wizard", "cleric", "fighter"], "level": 1, "rooms": 12},
	{"name": "l1_ww_s14", "seed": 14, "mix": ["wizard", "wizard"], "level": 1, "rooms": 10},
	{"name": "l1_rr_s2", "seed": 2, "mix": ["rogue", "rogue"], "level": 1, "rooms": 10},
	{"name": "l1_naive_s4", "seed": 4, "mix": ["fighter", "wizard", "rogue"], "level": 1, "rooms": 8, "bot": "naive"},
	{"name": "l1_six_s21", "seed": 21, "mix": ["fighter", "rogue", "cleric", "wizard", "fighter", "cleric"], "level": 1, "rooms": 10},
	{"name": "l2_fc_s9", "seed": 9, "mix": ["fighter", "cleric"], "level": 2, "rooms": 10},
	{"name": "l2_rw_s12", "seed": 12, "mix": ["rogue", "wizard"], "level": 2, "rooms": 10},
	{"name": "l3_fr_s6", "seed": 6, "mix": ["fighter", "rogue"], "level": 3, "rooms": 12},
	{"name": "l3_cw_s7", "seed": 7, "mix": ["cleric", "wizard"], "level": 3, "rooms": 12},
	{"name": "l3_rcw_s15", "seed": 15, "mix": ["rogue", "cleric", "wizard"], "level": 3, "rooms": 12},
	{"name": "l3_fwrc_s17", "seed": 17, "mix": ["fighter", "wizard", "rogue", "cleric"], "level": 3, "rooms": 14},
	{"name": "l4_fw_s10", "seed": 10, "mix": ["fighter", "wizard"], "level": 4, "rooms": 12},
	{"name": "l5_fr_s1", "seed": 1, "mix": ["fighter", "rogue"], "level": 5, "rooms": 14},
	{"name": "l5_cw_s13", "seed": 13, "mix": ["cleric", "wizard"], "level": 5, "rooms": 14},
	{"name": "l5_rcwf_s19", "seed": 19, "mix": ["rogue", "cleric", "wizard", "fighter"], "level": 5, "rooms": 16},
	{"name": "l5_rr_s23", "seed": 23, "mix": ["rogue", "rogue", "fighter"], "level": 5, "rooms": 14},
	{"name": "l1_norest_s16", "seed": 16, "mix": ["cleric", "rogue"], "level": 1, "rooms": 12, "rest": false},
	{"name": "l1_long_s18", "seed": 18, "mix": ["fighter", "wizard", "cleric"], "level": 1, "rooms": 24},
	{"name": "l3_long_s20", "seed": 20, "mix": ["rogue", "fighter", "wizard"], "level": 3, "rooms": 24},
	# 0.10.0 T1: a whole Short run played to its lair and won (the run length in the start); seed 3 since the 0.11.0 integration (with all the loot and the gear, seeds 1, 2 and 8 wipe)
	{"name": "run_short_won_s3", "seed": 3, "mix": ["fighter", "rogue", "cleric"], "level": 1, "rooms": 100000, "run": "short", "world": "random"},
]


## Plays every game in GAMES and writes its fixture. Returns one summary line per game.
## `only`: the names to record (the others are left as they are); [] records them all.
static func record_all(only: Array = []) -> Array:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(DIR))
	var lines: Array = []
	for spec in GAMES:
		if not only.is_empty() and not str(spec["name"]) in only:
			continue
		var tally := _Tally.new()
		tally.listen()
		var bot := Playtest.new()
		bot.room_goal = int(spec["rooms"])
		bot.start_level = int(spec["level"])
		bot.style = str(spec.get("bot", "sensible"))
		bot.rest = bool(spec.get("rest", true))
		bot.run_length = str(spec.get("run", ""))   # 0.10.0 T1: a whole run to the lair
		bot.world = str(spec.get("world", ""))
		var was_debug := GameState.debug_enabled
		GameState.debug_enabled = bot.start_level > 1
		var g := bot.play_game(int(spec["seed"]), spec["mix"])
		GameState.debug_enabled = was_debug
		tally.stop()
		var data := GameState.recording.duplicate(true)
		data["format"] = Replay.FORMAT
		data["final_hash"] = GameState.state_hash()
		data["event_hash"] = tally.event_hash()
		data["log_hash"] = tally.log_hash()
		data["events"] = tally.events
		data["logs"] = tally.logs
		data["kinds"] = tally.kinds.keys()
		var path := DIR + str(spec["name"]) + Replay.EXT
		var f := FileAccess.open_compressed(path, FileAccess.WRITE, FileAccess.COMPRESSION_ZSTD)
		f.store_var(data, false)
		f.close()
		lines.append("%s: %d inputs, %d events, %d log lines, rooms %d, wiped %s, level %d, kinds %s" % [
			spec["name"], data["inputs"].size(), tally.events, tally.logs, int(g["rooms"]), g["wiped"], int(g["final_level"]), ",".join(tally.kinds.keys())])
	return lines


## Replays one fixture: {name, error, matches (state hash), events_match, log_match,
## data_changed, events, inputs}.
static func verify(path: String) -> Dictionary:
	var rec := Replay.read(path)
	var out := {"name": path.get_file(), "error": "", "matches": false, "events_match": false, "log_match": false, "data_changed": false, "events": 0, "inputs": 0}
	if rec.is_empty():
		out["error"] = "unreadable"
		return out
	var tally := _Tally.new()
	tally.listen()
	var r := Replay.run(rec)
	tally.stop()
	out["error"] = r["error"]
	out["matches"] = r["matches"]
	out["data_changed"] = r["data_changed"]
	out["inputs"] = r["inputs"]
	out["events"] = tally.events
	out["events_match"] = tally.event_hash() == str(rec.get("event_hash", "")) and tally.events == int(rec.get("events", -1))
	out["log_match"] = tally.log_hash() == str(rec.get("log_hash", "")) and tally.logs == int(rec.get("logs", -1))
	return out


static func fixture_paths() -> Array:
	var out: Array = []
	var d := DirAccess.open(DIR)
	if d == null:
		return out
	for f in d.get_files():
		if f.ends_with(Replay.EXT):
			out.append(DIR + f)
	out.sort()
	return out


## The test module (tests/test_main.gd): every fixture replays to the same state, events and log.
static func run(t: Node) -> void:
	var paths := fixture_paths()
	t.check(paths.size() >= 20, "rules regression: %d replay fixtures in %s" % [paths.size(), DIR])
	var was_debug := GameState.debug_enabled
	for p in paths:
		var v := verify(p)
		t.check(v["error"] == "" and v["matches"] and v["events_match"] and v["log_match"],
			"rules regression %s: state %s, events %s (%d), log %s%s%s" % [v["name"], v["matches"], v["events_match"], v["events"], v["log_match"],
			" (data changed since it was recorded)" if v["data_changed"] else "", (", " + str(v["error"])) if str(v["error"]) != "" else ""])
	GameState.debug_enabled = was_debug


## Counts and hashes what a game shows: every event (minus `seq`) and every log line.
class _Tally:
	var events := 0
	var logs := 0
	var kinds := {}
	var _ev := HashingContext.new()
	var _log := HashingContext.new()

	func _init() -> void:
		_ev.start(HashingContext.HASH_SHA256)
		_log.start(HashingContext.HASH_SHA256)

	func listen() -> void:
		GameState.game_event.connect(_on_event)
		GameState.log_added.connect(_on_log)

	func stop() -> void:
		GameState.game_event.disconnect(_on_event)
		GameState.log_added.disconnect(_on_log)

	func _on_event(ev: Dictionary) -> void:
		var e := ev.duplicate(true)
		e.erase("seq")
		events += 1
		kinds[str(e.get("type", ""))] = true
		_ev.update(var_to_bytes(e))

	func _on_log(entry: Dictionary) -> void:
		logs += 1
		_log.update(var_to_bytes([entry["kind"], entry["text"]]))

	func event_hash() -> String:
		return _ev.finish().hex_encode()

	func log_hash() -> String:
		return _log.finish().hex_encode()
