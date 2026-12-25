extends Node
## PerfCounters (autoload): what the game costs while it runs, for the F1 overlay (T1,
## scripts/debug/perf_overlay.gd), `--perf-log=FILE`, the soak and the benches. See
## docs/PERFORMANCE.md ("Watching it in play") and docs/DEBUG.md.
##
## View-only data. It reads the engine's own `Performance` monitors (preferred over working
## anything out ourselves), `/proc/self/statm` for the resident memory on Linux, Net's
## payload counts and ENet's peer statistics, the GameMaster's request times and a few
## microsecond accumulators (LightOverlay, Pathfinder). It reads GameState but never
## changes it and is never asked by the rules, so replays and state hashes are unchanged.
##
## Cheap when nobody reads: each frame it writes one frame time into a ring of FRAMES and a
## per-second maximum, and reads two accumulators; once a second it samples Net's totals for
## the per-second rates (and writes a CSV row when --perf-log is on). Percentiles, the
## history and the rest are worked out only when snapshot() is called.
##
## The contract the overlay codes against (keys may be added, never renamed or removed):
##   snapshot() -> Dictionary   compact() -> {fps, frame_ms, mem_mb}
##   csv_header() / csv_row() -> PackedStringArray   (flat columns, one row a second)
##   custom monitors "Emberdeep/..." (MONITORS), added once in _ready, removed in _exit_tree

const FRAMES := 600                 # frame times kept for the average, percentiles and the graph
const WORST_WINDOW_S := 10          # "worst frame of the last ten seconds"
const RSS_REFRESH_USEC := 250000    # statm is read at most this often (compact() may be asked every frame)
const HASH_EVERY_USEC := 5000000    # the state hash is timed at most this often, and only while read
const READ_RECENTLY_USEC := 2000000 # "someone is reading": snapshot() or csv_row() within this
const MB := 1048576.0

## Our own numbers in the engine's monitor list (the editor's Debugger > Monitors, under
## "Emberdeep"). id -> [method on this node, Performance.MonitorType].
const MONITORS := {
	"Emberdeep/events_queued": ["_mon_events_queued", Performance.MONITOR_TYPE_QUANTITY],
	"Emberdeep/presenter_queue": ["_mon_presenter_queue", Performance.MONITOR_TYPE_QUANTITY],
	"Emberdeep/lighting": ["_mon_lighting_s", Performance.MONITOR_TYPE_TIME],
	"Emberdeep/pathfinding": ["_mon_path_s", Performance.MONITOR_TYPE_TIME],
	"Emberdeep/state_hash": ["_mon_hash_s", Performance.MONITOR_TYPE_TIME],
	"Emberdeep/frame_p99": ["_mon_p99_s", Performance.MONITOR_TYPE_TIME],
	"Emberdeep/rss": ["_mon_rss_bytes", Performance.MONITOR_TYPE_MEMORY],
	"Emberdeep/net_in_per_s": ["_mon_net_in", Performance.MONITOR_TYPE_MEMORY],
	"Emberdeep/net_out_per_s": ["_mon_net_out", Performance.MONITOR_TYPE_MEMORY],
	"Emberdeep/snapshot_last": ["_mon_snapshot_last", Performance.MONITOR_TYPE_MEMORY],
	"Emberdeep/gm_last_request": ["_mon_gm_last_s", Performance.MONITOR_TYPE_TIME],
}

## The CSV's columns, in order (csv_header()). Each is a snapshot() key; "net_*", "gm_*" and
## the game's costs are flattened from its sub-dictionaries; time_s is seconds since start.
const CSV_COLUMNS: Array[String] = [
	"time_s", "fps", "frame_ms", "frame_avg_ms", "frame_p95_ms", "frame_p99_ms", "worst_10s_ms",
	"process_ms", "physics_ms", "mem_static_mb", "mem_static_peak_mb", "rss_mb", "rss_source",
	"video_mb", "texture_mb", "buffer_mb", "objects", "resources", "nodes", "orphan_nodes",
	"draw_calls", "render_objects", "primitives", "physics_active",
	"net_role", "net_peers", "net_bytes_in_s", "net_bytes_out_s", "net_bytes_in_total",
	"net_bytes_out_total", "net_rtt_ms_max", "net_loss_pct_max", "net_snapshot_last_bytes",
	"net_snapshot_avg_bytes", "net_intents_in_s", "net_intents_out_s",
	"gm_provider", "gm_last_ms", "gm_avg_ms", "gm_pending", "gm_failures", "gm_fallbacks",
	"events_queued", "presenter_queue", "lighting_ms", "path_ms", "hash_ms",
]

var _ring := PackedFloat32Array()   # frame times in ms, a ring of FRAMES
var _head := 0                      # where the next frame time goes
var _count := 0                     # frame times in the ring (FRAMES once full)
var _sum := 0.0                     # of the ring, for the average
var _last_frame_usec := 0
var _frame_ms := 0.0
var _bucket_max := PackedFloat32Array()   # worst frame per second, WORST_WINDOW_S buckets
var _bucket_sec := PackedInt64Array()

var _light_seen := 0                # LightOverlay.spent_usec at the last frame
var _path_seen := 0                 # Pathfinder.spent_usec at the last frame
var _lighting_ms := 0.0             # spent in the last frame
var _path_ms := 0.0
var _lighting_max_s := 0.0          # the worst frame of the current second (for the CSV)
var _path_max_s := 0.0
var _lighting_row := 0.0            # the worst frame of the last whole second
var _path_row := 0.0

var _hash_ms := 0.0
var _hash_usec := 0                 # when the hash was last timed
var _read_usec := -READ_RECENTLY_USEC   # when snapshot() or csv_row() was last called

var _page_bytes := 4096
var _has_statm := false
var _rss_bytes := -1.0
var _rss_usec := -RSS_REFRESH_USEC

var _second_usec := 0               # start of the current one-second window
var _net_prev: Dictionary = {}      # peer id -> traffic totals at the last sample
var _net_rates: Dictionary = {}     # peer id -> {in, out, intents_in, intents_out} per second

var _start_usec := 0
var _log: FileAccess = null
var _log_path := ""
var log_rows := 0                   # CSV rows written (header not counted)

var _added: Array = []              # the custom monitors this node added (and removes)


func _init() -> void:
	_ring.resize(FRAMES)
	_bucket_max.resize(WORST_WINDOW_S)
	_bucket_sec.resize(WORST_WINDOW_S)
	_bucket_sec.fill(-1)


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS   # paused or not, frames still cost
	process_priority = -1000                  # first in the frame: each tick measures one whole frame
	_start_usec = Time.get_ticks_usec()
	_last_frame_usec = _start_usec
	_second_usec = _start_usec
	_light_seen = LightOverlay.spent_usec
	_path_seen = Pathfinder.spent_usec
	_detect_statm()
	_add_monitors()


func _exit_tree() -> void:
	_remove_monitors()
	stop_log()


func _process(_delta: float) -> void:
	var now := Time.get_ticks_usec()
	push_frame((now - _last_frame_usec) / 1000.0, now)
	_last_frame_usec = now
	var light := LightOverlay.spent_usec
	var path := Pathfinder.spent_usec
	_lighting_ms = (light - _light_seen) / 1000.0
	_path_ms = (path - _path_seen) / 1000.0
	_light_seen = light
	_path_seen = path
	_lighting_max_s = maxf(_lighting_max_s, _lighting_ms)
	_path_max_s = maxf(_path_max_s, _path_ms)
	if now - _second_usec >= 1000000:
		_tick_second(now)


## One frame's time (ms) ending at `now_usec` into the ring and its second's bucket. Called
## by _process; tests feed it frames of their own.
func push_frame(ms: float, now_usec: int) -> void:
	_frame_ms = ms
	if _count == FRAMES:
		_sum -= _ring[_head]
	else:
		_count += 1
	_ring[_head] = ms
	_sum += _ring[_head]   # the stored (32-bit) value, so taking it out again leaves no drift
	_head = (_head + 1) % FRAMES
	var sec := now_usec / 1000000
	var b := sec % WORST_WINDOW_S
	if _bucket_sec[b] != sec:
		_bucket_sec[b] = sec
		_bucket_max[b] = 0.0
	_bucket_max[b] = maxf(_bucket_max[b], ms)


## Once a second: the per-second rates, the CSV row, the hash timing while someone reads.
func _tick_second(now: int) -> void:
	var dt := (now - _second_usec) / 1000000.0
	# whole seconds on the clock, so N seconds give N rows (after a hitch longer than a
	# second the window starts again from now: one row, not a burst of them)
	_second_usec += 1000000
	if now - _second_usec >= 1000000:
		_second_usec = now
	_lighting_row = _lighting_max_s
	_path_row = _path_max_s
	_lighting_max_s = 0.0
	_path_max_s = 0.0
	_sample_net(dt)
	if _log != null:
		_write_row()
	if now - _read_usec < READ_RECENTLY_USEC and now - _hash_usec >= HASH_EVERY_USEC:
		_time_hash(now)


# --- the readouts ------------------------------------------------------------------------

## The compact readout (F1 once, and Settings > Display > "Show FPS" in release builds).
func compact() -> Dictionary:
	var rss := rss_mb()
	return {
		"fps": Performance.get_monitor(Performance.TIME_FPS),
		"frame_ms": _frame_ms,
		"mem_mb": rss if rss >= 0.0 else static_mb(),
	}


## Every number, read now. The built-in ones are the Performance monitors read in this call
## (in the units below); see the contract at the top of this file.
func snapshot() -> Dictionary:
	_read_usec = Time.get_ticks_usec()
	var sorted := _frames_sorted()
	var debug := OS.is_debug_build()
	return {
		"fps": Performance.get_monitor(Performance.TIME_FPS),
		"frame_ms": _frame_ms,
		"frame_avg_ms": _sum / _count if _count > 0 else 0.0,
		"frame_p95_ms": _percentile(sorted, 0.95),
		"frame_p99_ms": _percentile(sorted, 0.99),
		"worst_10s_ms": worst_10s_ms(),
		"process_ms": Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0,
		"physics_ms": Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0,
		"frame_history": frame_history(),
		"mem_static_mb": Performance.get_monitor(Performance.MEMORY_STATIC) / MB if debug else -1.0,
		"mem_static_peak_mb": Performance.get_monitor(Performance.MEMORY_STATIC_MAX) / MB if debug else -1.0,
		"rss_mb": rss_mb(),
		"rss_source": "statm" if _has_statm else "engine",
		"video_mb": Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / MB,
		"texture_mb": Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED) / MB,
		"buffer_mb": Performance.get_monitor(Performance.RENDER_BUFFER_MEM_USED) / MB,
		"objects": int(Performance.get_monitor(Performance.OBJECT_COUNT)),
		"resources": int(Performance.get_monitor(Performance.OBJECT_RESOURCE_COUNT)),
		"nodes": int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)),
		"orphan_nodes": int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)),
		"draw_calls": int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)),
		"render_objects": int(Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME)),
		"primitives": int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)),
		"physics_active": int(Performance.get_monitor(Performance.PHYSICS_2D_ACTIVE_OBJECTS)),
		"net": net(),
		"gm": gm(),
		"game": game(),
	}


## The last FRAMES frame times in ms, oldest first (fewer just after start).
func frame_history() -> PackedFloat32Array:
	if _count < FRAMES:
		return _ring.slice(0, _count)
	return _ring.slice(_head) + _ring.slice(0, _head)


func worst_10s_ms(now_usec: int = -1) -> float:
	var sec := (Time.get_ticks_usec() if now_usec < 0 else now_usec) / 1000000
	var worst := 0.0
	for i in WORST_WINDOW_S:
		if _bucket_sec[i] > sec - WORST_WINDOW_S:
			worst = maxf(worst, _bucket_max[i])
	return worst


## The engine's static memory in MB (debug builds), else -1.
func static_mb() -> float:
	return OS.get_static_memory_usage() / MB if OS.is_debug_build() else -1.0


## The process's resident memory in MB: /proc/self/statm on Linux (read at most every
## RSS_REFRESH_USEC), else the engine's static memory (debug builds; -1 in release).
func rss_mb() -> float:
	if not _has_statm:
		return static_mb()
	var now := Time.get_ticks_usec()
	if now - _rss_usec >= RSS_REFRESH_USEC:
		_rss_usec = now
		var pages := _statm_resident()
		_rss_bytes = pages * float(_page_bytes) if pages >= 0 else -1.0
	return _rss_bytes / MB if _rss_bytes >= 0.0 else -1.0


## Hosting or joined: per peer bytes and intents per second (the last whole second), ENet's
## round-trip time and packet loss; byte totals since the session started (or since counting
## began: Net.count_payload, turned on by this call); snapshot sizes of the snapshots counted.
func net() -> Dictionary:
	Net.count_payload = true   # someone looks: count bytes from now on (Net.count_payload)
	var role := "off"
	var ids: Array = []
	if Net.is_online():
		role = "host" if Net.is_hosting() else "client"
		ids = Net.accepted_peers() if Net.is_hosting() else [1]
	var peers: Array = []
	var intents_in := 0.0
	var intents_out := 0.0
	var enet := multiplayer.multiplayer_peer as ENetMultiplayerPeer if Net.is_online() else null
	for id in ids:
		var r: Dictionary = _net_rates.get(id, {})
		var rtt := -1.0
		var loss := -1.0
		var p: ENetPacketPeer = enet.get_peer(id) if enet != null else null
		if p != null:
			rtt = p.get_statistic(ENetPacketPeer.PEER_ROUND_TRIP_TIME)
			loss = p.get_statistic(ENetPacketPeer.PEER_PACKET_LOSS) * 100.0 / ENetPacketPeer.PACKET_LOSS_SCALE
		peers.append({"id": int(id), "bytes_in_s": float(r.get("in", 0.0)), "bytes_out_s": float(r.get("out", 0.0)),
			"rtt_ms": rtt, "loss_pct": loss})
		intents_in += float(r.get("intents_in", 0.0))
		intents_out += float(r.get("intents_out", 0.0))
	var total_in := 0
	var total_out := 0
	for id in Net.traffic:
		total_in += int(Net.traffic[id]["in"])
		total_out += int(Net.traffic[id]["out"])
	return {
		"role": role,
		"protocol": Net.PROTOCOL,
		"peers": peers,
		"bytes_in_total": total_in,
		"bytes_out_total": total_out,
		"snapshot_last_bytes": Net.snapshot_last_bytes,
		"snapshot_avg_bytes": float(Net.snapshot_bytes_total) / Net.snapshot_count if Net.snapshot_count > 0 else 0.0,
		"intents_in_s": intents_in,
		"intents_out_s": intents_out,
	}


## The game master (host or local game): provider, request times, waiting, failures.
func gm() -> Dictionary:
	var g := GameMaster.active()
	if g == null:
		return {"provider": "", "last_ms": 0.0, "avg_ms": 0.0, "pending": 0, "failures": 0, "fallbacks": 0}
	var turns := int(g.perf["turns"])
	return {
		"provider": g.provider.display_name() if g.provider != null else "",
		"last_ms": float(g.perf["last_ms"]),
		"avg_ms": float(g.perf["total_ms"]) / turns if turns > 0 else 0.0,
		"pending": g.pending(),
		"failures": int(g.perf["failures"]),
		"fallbacks": int(g.perf["fallbacks"]),
	}


## The game's own costs: events held for snapshots (GameState.recent_events), the
## Presenter's queue, Lighting and pathfinding ms in the last frame, the last state hash's ms.
func game() -> Dictionary:
	return {
		"events_queued": GameState.recent_events.size(),
		"presenter_queue": Presenter.live_queue_size(),
		"lighting_ms": _lighting_ms,
		"path_ms": _path_ms,
		"hash_ms": _hash_ms,
	}


# --- the CSV (--perf-log=FILE) -----------------------------------------------------------

func csv_header() -> PackedStringArray:
	return PackedStringArray(CSV_COLUMNS)


## One flat row in csv_header()'s order: snapshot() now, except lighting_ms and path_ms,
## which are the worst frame of the last whole second (a row a second would miss a spike).
func csv_row() -> PackedStringArray:
	var s := snapshot()
	var n: Dictionary = s["net"]
	var g: Dictionary = s["gm"]
	var game_costs: Dictionary = s["game"]
	var in_s := 0.0
	var out_s := 0.0
	var rtt := -1.0
	var loss := -1.0
	for p in n["peers"]:
		in_s += float(p["bytes_in_s"])
		out_s += float(p["bytes_out_s"])
		rtt = maxf(rtt, float(p["rtt_ms"]))
		loss = maxf(loss, float(p["loss_pct"]))
	var flat := {
		"time_s": (Time.get_ticks_usec() - _start_usec) / 1000000.0,
		"net_role": n["role"], "net_peers": n["peers"].size(), "net_bytes_in_s": in_s, "net_bytes_out_s": out_s,
		"net_bytes_in_total": n["bytes_in_total"], "net_bytes_out_total": n["bytes_out_total"],
		"net_rtt_ms_max": rtt, "net_loss_pct_max": loss, "net_snapshot_last_bytes": n["snapshot_last_bytes"],
		"net_snapshot_avg_bytes": n["snapshot_avg_bytes"], "net_intents_in_s": n["intents_in_s"],
		"net_intents_out_s": n["intents_out_s"],
		"gm_provider": g["provider"], "gm_last_ms": g["last_ms"], "gm_avg_ms": g["avg_ms"], "gm_pending": g["pending"],
		"gm_failures": g["failures"], "gm_fallbacks": g["fallbacks"],
		"events_queued": game_costs["events_queued"], "presenter_queue": game_costs["presenter_queue"],
		"lighting_ms": _lighting_row, "path_ms": _path_row, "hash_ms": game_costs["hash_ms"],
	}
	var row := PackedStringArray()
	for c in CSV_COLUMNS:
		var v: Variant = flat[c] if flat.has(c) else s[c]
		row.append(_cell(v))
	return row


## `--perf-log=FILE` (main.gd's hook): one CSV row a second from now until the game quits.
## The bots (--bot, scripts/net-test.sh and the soak) count payload bytes from the start too.
func apply_args(args: PackedStringArray) -> void:
	for a in args:
		if a.begins_with("--perf-log="):
			Net.count_payload = true
			start_log(a.trim_prefix("--perf-log="))
		elif a == "--bot" or a.begins_with("--bot="):
			Net.count_payload = true


## Starts writing the CSV (header first); a relative path is relative to game/ (Godot's
## --path). Returns false (and says why) when the file can't be written.
func start_log(path: String) -> bool:
	stop_log()
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		push_warning("--perf-log: can't write %s (%s)" % [path, error_string(FileAccess.get_open_error())])
		return false
	_log = f
	_log_path = path
	log_rows = 0
	_log.store_line(",".join(csv_header()))
	_log.flush()
	print("PERFLOG file=%s" % ProjectSettings.globalize_path(path))
	return true


func stop_log() -> void:
	if _log != null:
		_log.close()
		_log = null


func _write_row() -> void:
	_log.store_line(",".join(csv_row()))
	_log.flush()   # a kill -9 keeps every row written so far
	log_rows += 1


static func _cell(v: Variant) -> String:
	match typeof(v):
		TYPE_FLOAT:
			return "%.3f" % v
		TYPE_STRING, TYPE_STRING_NAME:
			var t := str(v)
			return "\"%s\"" % t.replace("\"", "\"\"") if t.contains(",") or t.contains("\"") else t
	return str(v)


# --- bots and checks ---------------------------------------------------------------------

## NETBYTES lines for scripts/net-test.sh: one per peer counted this session, so the host's
## "out" to a friend can be compared with that friend's "in", byte for byte.
func netbytes_lines() -> PackedStringArray:
	var out := PackedStringArray()
	var role := "host" if Net.my_peer_id == 1 else "client"
	var avg := float(Net.snapshot_bytes_total) / Net.snapshot_count if Net.snapshot_count > 0 else 0.0
	var ids: Array = Net.traffic.keys()
	ids.sort()
	for id in ids:
		var t: Dictionary = Net.traffic[id]
		out.append("NETBYTES role=%s me=%d peer=%d out=%d in=%d intents_out=%d intents_in=%d snapshots=%d snapshot_last=%d snapshot_avg=%.1f" % [
			role, Net.my_peer_id, id, t["out"], t["in"], t["intents_out"], t["intents_in"], t["snapshots"],
			Net.snapshot_last_bytes, avg])
	return out


# --- inside ------------------------------------------------------------------------------

func _frames_sorted() -> PackedFloat32Array:
	var a := _ring.slice(0, _count)
	a.sort()
	return a


## Nearest rank: the smallest value with at least q of the frames at or under it.
static func _percentile(sorted: PackedFloat32Array, q: float) -> float:
	if sorted.is_empty():
		return 0.0
	return sorted[clampi(ceili(q * sorted.size()) - 1, 0, sorted.size() - 1)]


func _sample_net(dt: float) -> void:
	if Net.traffic.is_empty():
		_net_prev = {}
		_net_rates = {}
		return
	var rates := {}
	for id in Net.traffic:
		var t: Dictionary = Net.traffic[id]
		var was: Dictionary = _net_prev.get(id, {})
		var r := {}
		for k in ["in", "out", "intents_in", "intents_out"]:
			r[k] = maxf(0.0, (int(t[k]) - int(was.get(k, 0))) / maxf(dt, 0.001))
		rates[id] = r
	_net_rates = rates
	_net_prev = {}
	for id in Net.traffic:
		_net_prev[id] = Net.traffic[id].duplicate()


## Host or local game: how long GameState.state_hash() takes (it only reads).
func _time_hash(now: int) -> void:
	_hash_usec = now
	if not Net.is_authority() or GameState.dice == null or GameState.dungeon == null:
		return
	var t0 := Time.get_ticks_usec()
	GameState.state_hash()
	_hash_ms = (Time.get_ticks_usec() - t0) / 1000.0


## Linux: /proc/self/statm's second field is the resident set in pages. The page size is
## worked out once from /proc/self/status's VmRSS (kB), read in the same moment.
func _detect_statm() -> void:
	_has_statm = false
	if OS.get_name() != "Linux" or not FileAccess.file_exists("/proc/self/statm"):
		return
	var pages := _statm_resident()
	var kb := status_vmrss_kb()
	if pages <= 0 or kb <= 0:
		return
	var guess := kb * 1024.0 / pages
	_page_bytes = 4096
	for size in [4096, 16384, 65536]:
		if absf(guess - size) < absf(guess - _page_bytes):
			_page_bytes = size
	_has_statm = true


static func _statm_resident() -> int:
	var f := FileAccess.open("/proc/self/statm", FileAccess.READ)
	if f == null:
		return -1
	var parts := f.get_line().split(" ", false)
	return parts[1].to_int() if parts.size() > 1 else -1


## /proc/self/status VmRSS in kB (Linux), or -1. For the check that rss_mb() is right.
static func status_vmrss_kb() -> int:
	var f := FileAccess.open("/proc/self/status", FileAccess.READ)
	if f == null:
		return -1
	while not f.eof_reached():
		var line := f.get_line()
		if line.begins_with("VmRSS:"):
			return line.trim_prefix("VmRSS:").strip_edges().split(" ", false)[0].to_int()
	return -1


func _add_monitors() -> void:
	for id in MONITORS:
		if not Performance.has_custom_monitor(id):
			Performance.add_custom_monitor(id, Callable(self, MONITORS[id][0]), [], MONITORS[id][1])
			_added.append(id)


func _remove_monitors() -> void:
	for id in _added:
		if Performance.has_custom_monitor(id):
			Performance.remove_custom_monitor(id)
	_added.clear()


func _mon_events_queued() -> int:
	return GameState.recent_events.size()


func _mon_presenter_queue() -> int:
	return Presenter.live_queue_size()


func _mon_lighting_s() -> float:
	return _lighting_ms / 1000.0


func _mon_path_s() -> float:
	return _path_ms / 1000.0


func _mon_hash_s() -> float:
	return _hash_ms / 1000.0


func _mon_p99_s() -> float:
	return _percentile(_frames_sorted(), 0.99) / 1000.0


func _mon_rss_bytes() -> float:
	return maxf(0.0, rss_mb() * MB)


func _mon_net_in() -> float:
	var s := 0.0
	for id in _net_rates:
		s += float(_net_rates[id]["in"])
	return s


func _mon_net_out() -> float:
	var s := 0.0
	for id in _net_rates:
		s += float(_net_rates[id]["out"])
	return s


func _mon_snapshot_last() -> int:
	return Net.snapshot_last_bytes


func _mon_gm_last_s() -> float:
	var g := GameMaster.active()
	return float(g.perf["last_ms"]) / 1000.0 if g != null else 0.0
