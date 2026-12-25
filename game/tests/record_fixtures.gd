extends Node
## Records the rules regression fixtures (tests/replay_fixtures.gd) again, then checks each
## one replays. Only when a change is meant to change games:
##   .tools/godot --headless --path game res://tests/record_fixtures.tscn
## With `-- --verify` it only replays them and prints the results.


func _ready() -> void:
	GameData.ensure_loaded()
	if not "--verify" in OS.get_cmdline_user_args():
		for line in ReplayFixtures.record_all():
			print("FIXTURE " + str(line))
	var bad := 0
	for p in ReplayFixtures.fixture_paths():
		var v := ReplayFixtures.verify(p)
		var ok: bool = v["error"] == "" and v["matches"] and v["events_match"] and v["log_match"]
		if not ok:
			bad += 1
		print("VERIFY %s %s state=%s events=%s(%d) log=%s %s" % ["ok" if ok else "FAIL", v["name"], v["matches"], v["events_match"], v["events"], v["log_match"], v["error"]])
	get_tree().quit(1 if bad > 0 else 0)
