class_name PerfCounterTests
extends RefCounted
## 0.8.1 T2/T3, "the gauges": PerfCounters (scripts/core/perf_counters.gd), the numbers the
## dev overlay and --perf-log show. The contract's keys and types; each built-in number equal
## to its Performance monitor read in the same frame; the frame ring, average, percentiles and
## the worst frame of ten seconds; RSS against /proc/self/status VmRSS; the custom monitors
## added once and removed on exit; the CSV; Net's payload counts (a snapshot's size survives
## the trip); the GameMaster's request times, failures and fallbacks; the Presenter's queue;
## the light and path accumulators; and that reading changes no state hash.
## Run from test_main.gd: await PerfCounterTests.run(self). `t.check(cond, what)`.

const SCRIPT := "res://scripts/core/perf_counters.gd"
const TOP_KEYS := {
	"fps": TYPE_FLOAT, "frame_ms": TYPE_FLOAT, "frame_avg_ms": TYPE_FLOAT, "frame_p95_ms": TYPE_FLOAT,
	"frame_p99_ms": TYPE_FLOAT, "worst_10s_ms": TYPE_FLOAT, "process_ms": TYPE_FLOAT, "physics_ms": TYPE_FLOAT,
	"frame_history": TYPE_PACKED_FLOAT32_ARRAY, "mem_static_mb": TYPE_FLOAT, "mem_static_peak_mb": TYPE_FLOAT,
	"rss_mb": TYPE_FLOAT, "rss_source": TYPE_STRING, "video_mb": TYPE_FLOAT, "texture_mb": TYPE_FLOAT,
	"buffer_mb": TYPE_FLOAT, "objects": TYPE_INT, "resources": TYPE_INT, "nodes": TYPE_INT,
	"orphan_nodes": TYPE_INT, "draw_calls": TYPE_INT, "render_objects": TYPE_INT, "primitives": TYPE_INT,
	"physics_active": TYPE_INT, "net": TYPE_DICTIONARY, "gm": TYPE_DICTIONARY, "game": TYPE_DICTIONARY,
}
const NET_KEYS := {
	"role": TYPE_STRING, "protocol": TYPE_STRING, "peers": TYPE_ARRAY, "bytes_in_total": TYPE_INT,
	"bytes_out_total": TYPE_INT, "snapshot_last_bytes": TYPE_INT, "snapshot_avg_bytes": TYPE_FLOAT,
	"intents_in_s": TYPE_FLOAT, "intents_out_s": TYPE_FLOAT,
}
const GM_KEYS := {"provider": TYPE_STRING, "last_ms": TYPE_FLOAT, "avg_ms": TYPE_FLOAT, "pending": TYPE_INT,
	"failures": TYPE_INT, "fallbacks": TYPE_INT}
const GAME_KEYS := {"events_queued": TYPE_INT, "presenter_queue": TYPE_INT, "lighting_ms": TYPE_FLOAT,
	"path_ms": TYPE_FLOAT, "hash_ms": TYPE_FLOAT}


class FailingProvider extends GMProvider:
	func display_name() -> String:
		return "failing"

	func request_turn(_s: String, _m: Array, _schema: Dictionary, _e: Dictionary) -> void:
		_finish_error("test: no answer")


static func run(t: Node) -> void:
	GameData.ensure_loaded()
	GameState.new_game(81, ["Ann", "Bob"], 1)
	await t.get_tree().process_frame
	await t.get_tree().process_frame
	_test_contract(t)
	_test_equals_monitors(t)
	_test_frames(t)
	_test_rss(t)
	await _test_monitors(t)
	_test_csv(t)
	_test_net_counts(t)
	await _test_gm(t)
	_test_presenter_and_costs(t)
	_test_reading_changes_nothing(t)


static func _keys_typed(t: Node, d: Dictionary, keys: Dictionary, where: String) -> void:
	for k in keys:
		t.check(d.has(k), "perf: %s has %s" % [where, k])
		if d.has(k):
			t.check(typeof(d[k]) == keys[k], "perf: %s.%s is of type %s (got %s)" % [where, k, type_string(keys[k]), type_string(typeof(d[k]))])


static func _test_contract(t: Node) -> void:
	t.check(Engine.get_main_loop().root.has_node("PerfCounters"), "perf: the PerfCounters autoload is in the tree")
	t.check(PerfCounters.get_script().resource_path == SCRIPT, "perf: the autoload's script is %s" % SCRIPT)
	var s: Dictionary = PerfCounters.snapshot()
	_keys_typed(t, s, TOP_KEYS, "snapshot")
	_keys_typed(t, s["net"], NET_KEYS, "net")
	_keys_typed(t, s["gm"], GM_KEYS, "gm")
	_keys_typed(t, s["game"], GAME_KEYS, "game")
	t.check(s["net"]["role"] == "off" and s["net"]["peers"].is_empty(), "perf: offline, net role off and no peers")
	t.check(s["net"]["protocol"] == Net.PROTOCOL, "perf: net protocol is Net.PROTOCOL")
	t.check(s["rss_source"] in ["statm", "engine"], "perf: rss_source is statm or engine")
	t.check(s["frame_history"].size() <= PerfCounters.FRAMES and s["frame_history"].size() > 0, "perf: a frame history of at most 600 frames")
	var c: Dictionary = PerfCounters.compact()
	_keys_typed(t, c, {"fps": TYPE_FLOAT, "frame_ms": TYPE_FLOAT, "mem_mb": TYPE_FLOAT}, "compact")
	var want: float = s["rss_mb"] if s["rss_mb"] >= 0.0 else s["mem_static_mb"]
	t.check(absf(c["mem_mb"] - want) < 1.0, "perf: compact mem_mb is the RSS (or static when no RSS) (%.1f vs %.1f)" % [c["mem_mb"], want])
	if OS.is_debug_build():
		t.check(s["mem_static_mb"] > 0.0 and s["mem_static_peak_mb"] >= s["mem_static_mb"] - 0.5, "perf: debug build: static memory and its peak")


## Every built-in number is its Performance monitor read in the same frame, in our units.
static func _test_equals_monitors(t: Node) -> void:
	var before_static := Performance.get_monitor(Performance.MEMORY_STATIC)
	var s: Dictionary = PerfCounters.snapshot()
	var m := func(id: int) -> float: return Performance.get_monitor(id)
	var same := {
		"fps": m.call(Performance.TIME_FPS),
		"process_ms": m.call(Performance.TIME_PROCESS) * 1000.0,
		"physics_ms": m.call(Performance.TIME_PHYSICS_PROCESS) * 1000.0,
		"video_mb": m.call(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0,
		"texture_mb": m.call(Performance.RENDER_TEXTURE_MEM_USED) / 1048576.0,
		"buffer_mb": m.call(Performance.RENDER_BUFFER_MEM_USED) / 1048576.0,
		"objects": m.call(Performance.OBJECT_COUNT),
		"resources": m.call(Performance.OBJECT_RESOURCE_COUNT),
		"nodes": m.call(Performance.OBJECT_NODE_COUNT),
		"orphan_nodes": m.call(Performance.OBJECT_ORPHAN_NODE_COUNT),
		"draw_calls": m.call(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
		"render_objects": m.call(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME),
		"primitives": m.call(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME),
		"physics_active": m.call(Performance.PHYSICS_2D_ACTIVE_OBJECTS),
	}
	for k in same:
		t.check(is_equal_approx(float(s[k]), float(same[k])), "perf: %s equals its monitor in the same frame (%s vs %s)" % [k, s[k], same[k]])
	if OS.is_debug_build():
		# static memory moves with every allocation: between the reads before and after
		var after_static := Performance.get_monitor(Performance.MEMORY_STATIC)
		var got: float = s["mem_static_mb"] * 1048576.0
		t.check(got >= minf(before_static, after_static) - 65536 and got <= maxf(before_static, after_static) + 65536,
			"perf: mem_static_mb is MEMORY_STATIC read in the same frame (%.0f in %.0f..%.0f)" % [got, before_static, after_static])
		t.check(is_equal_approx(s["mem_static_peak_mb"], Performance.get_monitor(Performance.MEMORY_STATIC_MAX) / 1048576.0) or
			Performance.get_monitor(Performance.MEMORY_STATIC_MAX) / 1048576.0 >= s["mem_static_peak_mb"],
			"perf: mem_static_peak_mb is MEMORY_STATIC_MAX")
	var c: Dictionary = PerfCounters.compact()
	t.check(is_equal_approx(c["fps"], Performance.get_monitor(Performance.TIME_FPS)), "perf: compact fps is TIME_FPS")


## The ring: 600 frames, oldest first; the average, nearest-rank p95/p99; the worst of 10 s.
static func _test_frames(t: Node) -> void:
	var pc: Node = load(SCRIPT).new()
	var t0 := 50_000_000_000   # usec: any clock
	for i in 700:   # 700 frames of 1..700 ms, 16 ms apart on the clock
		pc.push_frame(float(i + 1), t0 + i * 16000)
	var h: PackedFloat32Array = pc.frame_history()
	t.check(h.size() == 600, "perf: the history keeps 600 frames (got %d)" % h.size())
	t.check(h[0] == 101.0 and h[599] == 700.0, "perf: the history is oldest first (%s .. %s)" % [h[0], h[-1]])
	var s: Dictionary = pc.snapshot()
	t.check(is_equal_approx(s["frame_avg_ms"], 400.5), "perf: the average of the last 600 (%s)" % s["frame_avg_ms"])
	t.check(s["frame_p95_ms"] == 670.0 and s["frame_p99_ms"] == 694.0, "perf: p95 and p99 by nearest rank (%s, %s)" % [s["frame_p95_ms"], s["frame_p99_ms"]])
	t.check(s["frame_ms"] == 700.0, "perf: frame_ms is the last frame")
	var end := t0 + 699 * 16000
	t.check(pc.worst_10s_ms(end) == 700.0, "perf: the worst frame of the last ten seconds")
	# a spike 12 s ago is forgotten; one 9 s ago is not
	var pc2: Node = load(SCRIPT).new()
	pc2.push_frame(90.0, t0)
	pc2.push_frame(40.0, t0 + 3_000_000)
	for i in 60:
		pc2.push_frame(5.0, t0 + 12_000_000 + i * 16000)
	t.check(pc2.worst_10s_ms(t0 + 12_100_000) == 40.0, "perf: a spike over ten seconds old is forgotten (%s)" % pc2.worst_10s_ms(t0 + 12_100_000))
	# fewer than 600 frames: only those
	var pc3: Node = load(SCRIPT).new()
	for i in 10:
		pc3.push_frame(2.0, t0 + i)
	t.check(pc3.frame_history().size() == 10 and is_equal_approx(pc3.snapshot()["frame_avg_ms"], 2.0), "perf: a short history and its average")
	# a long run leaves no drift in the running sum
	var pc4: Node = load(SCRIPT).new()
	for i in 20000:
		pc4.push_frame(16.6667 + (i % 7) * 0.13, t0 + i * 16000)
	var exact := 0.0
	for v in pc4.frame_history():
		exact += v
	t.check(absf(pc4.snapshot()["frame_avg_ms"] - exact / 600.0) < 1e-6, "perf: the running average doesn't drift")
	pc.free()
	pc2.free()
	pc3.free()
	pc4.free()


static func _test_rss(t: Node) -> void:
	if OS.get_name() != "Linux":
		t.check(PerfCounters.snapshot()["rss_source"] == "engine", "perf: off Linux the RSS is the engine's figure")
		return
	var s: Dictionary = PerfCounters.snapshot()
	t.check(s["rss_source"] == "statm", "perf: on Linux the RSS comes from /proc/self/statm")
	PerfCounters._rss_usec = -PerfCounters.RSS_REFRESH_USEC * 10   # read it now
	var rss: float = PerfCounters.rss_mb()
	var vm := PerfCounters.status_vmrss_kb() / 1024.0
	t.check(vm > 0.0 and absf(rss - vm) <= 0.05 * vm, "perf: RSS within 5%% of VmRSS (%.1f MB vs %.1f MB)" % [rss, vm])


static func _test_monitors(t: Node) -> void:
	var ids: Array = PerfCounters.MONITORS.keys()
	var mine := func() -> Array:
		return Array(Performance.get_custom_monitor_names()).filter(func(n): return str(n).begins_with("Emberdeep/"))
	for id in ids:
		t.check(Performance.has_custom_monitor(id), "perf: custom monitor %s is there" % id)
		t.check(str(id).count("/") == 1, "perf: %s has one slash (its own category)" % id)
	t.check(mine.call().size() == ids.size(), "perf: each Emberdeep monitor once (%d)" % mine.call().size())
	for id in ids:
		var v = Performance.get_custom_monitor(id)
		t.check(typeof(v) in [TYPE_INT, TYPE_FLOAT], "perf: %s answers a number" % id)
	# a second copy adds none and, leaving, removes none of the autoload's
	var other: Node = load(SCRIPT).new()
	t.get_tree().root.add_child(other)
	t.check(mine.call().size() == ids.size(), "perf: a second PerfCounters adds no monitor twice")
	other.queue_free()
	await t.get_tree().process_frame
	t.check(mine.call().size() == ids.size(), "perf: the second one leaving keeps the autoload's monitors")
	# leaving removes them; coming back adds them again, once
	PerfCounters._remove_monitors()
	t.check(mine.call().is_empty(), "perf: _exit_tree's removal takes every Emberdeep monitor away")
	PerfCounters._add_monitors()
	PerfCounters._add_monitors()
	t.check(mine.call().size() == ids.size(), "perf: added again, still once each")


static func _test_csv(t: Node) -> void:
	var head: PackedStringArray = PerfCounters.csv_header()
	var row: PackedStringArray = PerfCounters.csv_row()
	t.check(head.size() == row.size(), "perf: a CSV row has a cell per column (%d / %d)" % [row.size(), head.size()])
	var seen := {}
	for c in head:
		seen[c] = true
	t.check(seen.size() == head.size(), "perf: CSV columns are unique")
	for k in TOP_KEYS:
		if TOP_KEYS[k] in [TYPE_FLOAT, TYPE_INT, TYPE_STRING]:
			t.check(seen.has(k), "perf: the CSV has %s" % k)
	for k in GAME_KEYS:
		t.check(seen.has(k), "perf: the CSV has %s" % k)
	for k in GM_KEYS:
		t.check(seen.has("gm_" + k), "perf: the CSV has gm_%s" % k)
	for c in row:
		t.check(not "," in c or c.begins_with("\""), "perf: cell %s is one CSV field" % c)
	var path := "user://perf_counters_test.csv"
	var pc: Node = load(SCRIPT).new()
	t.check(pc.start_log(path), "perf: --perf-log opens its file")
	pc._write_row()
	pc._write_row()
	pc.stop_log()
	var lines := FileAccess.get_file_as_string(path).strip_edges().split("\n")
	t.check(lines.size() == 3 and lines[0] == ",".join(head), "perf: the log is the header and a line per row (%d lines)" % lines.size())
	t.check(lines.size() == 3 and lines[2].split(",").size() == head.size(), "perf: each logged row has every column")
	t.check(pc.log_rows == 2, "perf: log_rows counts the rows")
	pc.apply_args(PackedStringArray(["--perf-log=" + path]))
	t.check(pc._log != null, "perf: apply_args starts the log from --perf-log=FILE")
	pc.stop_log()
	pc.apply_args(PackedStringArray(["--play"]))
	t.check(pc._log == null, "perf: no --perf-log, no log")
	t.check(not pc.start_log("/nonexistent-dir/x/perf.csv"), "perf: an unwritable log path is refused")
	pc.free()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	t.check(PerfCounters._cell("a,b") == "\"a,b\"" and PerfCounters._cell(1.23456) == "1.235" and PerfCounters._cell(7) == "7", "perf: CSV cells")


static func _test_net_counts(t: Node) -> void:
	# The host's "out" and a friend's "in" are var_to_bytes() sizes of the same RPC argument:
	# the friend's copy is decoded from the host's bytes, so it must encode to as many.
	GameState.new_game(82, ["Ann", "Bob"], 1)
	for k in 6:
		if GameState.dungeon.doors.is_empty():
			break
		var keys: Array = GameState.dungeon.doors.keys()
		keys.sort()
		var room := GameState.dungeon.open_door(keys[0])
		if not room.is_empty():
			GameState._populate_room(room)
	for with_map in [true, false]:
		var snap := GameState.to_snapshot(with_map, 0)
		var bytes := var_to_bytes(snap)
		var back: Dictionary = bytes_to_var(bytes)
		t.check(var_to_bytes(back).size() == bytes.size(), "perf: a snapshot (map %s) decoded and encoded again is as many bytes (%d)" % [with_map, bytes.size()])
	var intent := {"type": "move", "actor": "h1", "dir": Vector2i.UP}
	t.check(var_to_bytes(bytes_to_var(var_to_bytes(intent))).size() == var_to_bytes(intent).size(), "perf: so is an intent")
	# the counters themselves
	var keep := [Net.traffic, Net.snapshot_last_bytes, Net.snapshot_bytes_total, Net.snapshot_count, Net.my_peer_id, Net.count_payload]
	Net._reset_traffic(1)
	Net.count_payload = false
	t.check(Net._size(intent) == 0, "perf: while nobody reads, no payload is encoded to count it")
	Net._count_snapshot(999)
	t.check(Net.snapshot_count == 0 and Net.snapshot_last_bytes == 0, "perf: nor are snapshot sizes kept")
	PerfCounters.net()
	t.check(Net.count_payload, "perf: reading the network numbers turns byte counting on")
	t.check(Net._size(intent) == var_to_bytes(intent).size(), "perf: then a payload counts its var_to_bytes() size")
	var pc: Node = load(SCRIPT).new()
	Net.count_payload = false
	pc.apply_args(PackedStringArray(["--host", "--bot=40"]))
	t.check(Net.count_payload, "perf: a bot counts bytes from the start")
	pc.free()
	t.check(Net.traffic.is_empty() and Net.snapshot_count == 0 and Net.my_peer_id == 1, "perf: hosting starts the counts afresh")
	Net._count(5, "out", 100)
	Net._count(5, "out", 20)
	Net._count(5, "in", 7)
	Net._count(5, "intents_in", 1)
	Net._count_snapshot(100)
	Net._count_snapshot(300)
	t.check(Net.traffic[5]["out"] == 120 and Net.traffic[5]["in"] == 7 and Net.traffic[5]["intents_in"] == 1, "perf: per-peer counts add up")
	var lines: PackedStringArray = PerfCounters.netbytes_lines()
	t.check(lines.size() == 1 and lines[0].begins_with("NETBYTES role=host me=1 peer=5 out=120 in=7 ") and "snapshots=0" in lines[0] and "snapshot_last=300 snapshot_avg=200.0" in lines[0],
		"perf: the NETBYTES line (%s)" % (lines[0] if lines.size() > 0 else ""))
	PerfCounters._sample_net(1.0)
	Net._count(5, "out", 50)
	PerfCounters._sample_net(0.5)
	t.check(is_equal_approx(PerfCounters._net_rates[5]["out"], 100.0) and PerfCounters._net_rates[5]["in"] == 0.0, "perf: per-second rates from the totals")
	var n: Dictionary = PerfCounters.net()
	t.check(n["bytes_out_total"] == 170 and n["bytes_in_total"] == 7 and n["snapshot_last_bytes"] == 300 and is_equal_approx(n["snapshot_avg_bytes"], 200.0), "perf: net totals and snapshot sizes")
	Net.traffic = keep[0]
	Net.snapshot_last_bytes = keep[1]
	Net.snapshot_bytes_total = keep[2]
	Net.snapshot_count = keep[3]
	Net.my_peer_id = keep[4]
	Net.count_payload = keep[5]
	PerfCounters._sample_net(1.0)


static func _test_gm(t: Node) -> void:
	GameState.new_game(83, ["Ann"], 1)
	var gm := GameMaster.new()
	t.add_child(gm)
	gm.setup(OfflineProvider.new())
	t.check(GameMaster.active() == gm, "perf: the listening GameMaster is the active one")
	gm.handle_event({"kind": "combat_over", "text": "The fight is over.", "actor": GameState.player_order[0]})
	t.check(PerfCounters.gm()["pending"] >= 1, "perf: a request waiting is pending")
	for i in 20:
		if not gm.busy:
			break
		await t.get_tree().process_frame
	var g: Dictionary = PerfCounters.gm()
	t.check(g["provider"] == gm.provider.display_name(), "perf: the GM provider's name (%s)" % g["provider"])
	t.check(gm.perf["turns"] == 1 and g["pending"] == 0 and g["last_ms"] >= 0.0 and is_equal_approx(g["avg_ms"], g["last_ms"]), "perf: one turn timed (%s)" % g)
	t.check(g["failures"] == 0 and g["fallbacks"] == 0, "perf: no failures yet")
	gm.queue_free()
	await t.get_tree().process_frame
	# a provider that never answers: a failure and the offline storyteller's turn
	var bad := GameMaster.new()
	t.add_child(bad)
	bad.setup(FailingProvider.new())
	bad.handle_event({"kind": "combat_over", "text": "The fight is over.", "actor": GameState.player_order[0]})
	for i in 20:
		if not bad.busy:
			break
		await t.get_tree().process_frame
	g = PerfCounters.gm()
	t.check(g["provider"] == "failing" and g["failures"] == 1 and g["fallbacks"] == 1 and bad.perf["turns"] == 1, "perf: a failure and its fallback counted (%s)" % g)
	bad.queue_free()
	await t.get_tree().process_frame
	t.check(GameMaster.active() == null and PerfCounters.gm()["provider"] == "", "perf: no GameMaster, an empty gm block")
	var eval_gm := GameMaster.new()
	t.add_child(eval_gm)
	eval_gm.setup(OfflineProvider.new(), false)
	t.check(GameMaster.active() == null, "perf: the eval harness's GameMaster (not listening) isn't the game's")
	eval_gm.queue_free()


static func _test_presenter_and_costs(t: Node) -> void:
	var pr := Presenter.new()
	pr.push({"type": "move", "actor": "x", "from": Vector2i.ZERO, "to": Vector2i.ONE})
	pr.push({"type": "move", "actor": "x", "from": Vector2i.ONE, "to": Vector2i(2, 2)})
	t.check(pr.queue_size() == 2 and Presenter.live_queue_size() == 2, "perf: the Presenter's queue size")
	t.check(PerfCounters.game()["presenter_queue"] == 2 and Performance.get_custom_monitor("Emberdeep/presenter_queue") == 2, "perf: presenter_queue and its monitor")
	t.check(PerfCounters.game()["events_queued"] == GameState.recent_events.size(), "perf: events_queued is GameState.recent_events")
	var before := Pathfinder.spent_usec
	for i in 20:
		Pathfinder.find_path(Vector2i.ZERO, Vector2i(30, 30), func(_p): return true, 4000)
	t.check(Pathfinder.spent_usec > before, "perf: Pathfinder counts its time")
	var lb := LightOverlay.spent_usec
	var lo := LightOverlay.new()
	t.get_tree().root.add_child(lo)
	var d := GameState.dungeon
	var spot: Vector2i = d.rooms[0]["center"]
	for i in 5:
		lo.mark_dirty()
		lo.update(d, {"a": Vector2(spot)}, Rect2i(spot - Vector2i(10, 10), Vector2i(20, 20)), 8, 0.016)
	t.check(LightOverlay.spent_usec > lb, "perf: LightOverlay counts its time")
	lo.queue_free()
	# what the frame saw: the accumulators' growth between two ticks
	PerfCounters._light_seen = LightOverlay.spent_usec - 2500
	PerfCounters._path_seen = Pathfinder.spent_usec - 1500
	PerfCounters._process(0.016)
	t.check(is_equal_approx(PerfCounters.game()["lighting_ms"], 2.5) and is_equal_approx(PerfCounters.game()["path_ms"], 1.5), "perf: lighting and path ms in the frame")


## Reading every number (and timing the hash) leaves the game as it was.
static func _test_reading_changes_nothing(t: Node) -> void:
	GameState.new_game(84, ["Ann", "Bob"], 1)
	var h := GameState.state_hash()
	var v := GameState.view_hash()
	var inputs: int = GameState.recording.get("inputs", []).size()
	PerfCounters.snapshot()
	PerfCounters.csv_row()
	PerfCounters.compact()
	PerfCounters._time_hash(Time.get_ticks_usec())
	for id in PerfCounters.MONITORS:
		Performance.get_custom_monitor(id)
	t.check(GameState.state_hash() == h and GameState.view_hash() == v, "perf: reading changes no state or view hash")
	t.check(GameState.recording.get("inputs", []).size() == inputs, "perf: reading records no input")
	t.check(PerfCounters.game()["hash_ms"] > 0.0, "perf: the state hash was timed (%.3f ms)" % PerfCounters.game()["hash_ms"])
