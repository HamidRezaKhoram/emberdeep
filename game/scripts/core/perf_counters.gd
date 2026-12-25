extends Node
## STUB of PerfCounters (0.8.1 T2 builds the real one; this file is replaced at the merge).
## The overlay (scripts/debug/perf_overlay.gd, T1) codes against this API only:
##   snapshot() -> Dictionary   every number the full overlay shows (keys below)
##   compact() -> Dictionary    {fps, frame_ms, mem_mb}: the corner readout
## Values here are read from Godot's Performance monitors; the net, GM and game-cost parts
## are rough or zero. One snapshot per frame (reads in the same frame agree).

const HISTORY := 600

var _history := PackedFloat32Array()
var _next := 0
var _times := PackedFloat64Array()   # when each frame ended (s), for the worst of 10 s
var _peak := 0.0
var _snap_frame := -1
var _snap: Dictionary = {}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	process_priority = -1000   # before everything else, so a frame's reads see its own sample


func _process(delta: float) -> void:
	var ms := float(delta * 1000.0)
	var now := Time.get_ticks_msec() / 1000.0
	if _history.size() < HISTORY:
		_history.append(ms)
		_times.append(now)
	else:
		_history[_next] = ms
		_times[_next] = now
		_next = (_next + 1) % HISTORY


func _ordered() -> PackedFloat32Array:
	if _history.size() < HISTORY or _next == 0:
		return _history.duplicate()
	return _history.slice(_next) + _history.slice(0, _next)


static func _pct(sorted: PackedFloat32Array, p: float) -> float:
	return 0.0 if sorted.is_empty() else float(sorted[mini(sorted.size() - 1, int(ceil(p * sorted.size())) - 1)])


func _rss_mb() -> Array:
	var f := FileAccess.open("/proc/self/statm", FileAccess.READ) if OS.get_name() == "Linux" else null
	if f != null:   # get_line: /proc files report a length of 0, so get_as_text() reads nothing
		var parts := f.get_line().split(" ", false)
		if parts.size() > 1:
			return [parts[1].to_int() * 4096 / 1048576.0, "statm"]
	return [Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0, "engine"]


func snapshot() -> Dictionary:
	if Engine.get_process_frames() == _snap_frame:
		return _snap.duplicate(true)
	var hist := _ordered()
	var sorted := hist.duplicate()
	sorted.sort()
	var total := 0.0
	for v in hist:
		total += v
	var worst := 0.0
	var cutoff := Time.get_ticks_msec() / 1000.0 - 10.0
	for i in _history.size():
		if _times[i] >= cutoff:
			worst = maxf(worst, _history[i])
	var debug := OS.is_debug_build()
	var static_mb := Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0 if debug else -1.0
	_peak = maxf(_peak, static_mb)
	var rss := _rss_mb()
	var mb := 1.0 / 1048576.0
	_snap = {
		"fps": Performance.get_monitor(Performance.TIME_FPS),
		"frame_ms": hist[-1] if not hist.is_empty() else 0.0,
		"frame_avg_ms": total / hist.size() if not hist.is_empty() else 0.0,
		"frame_p95_ms": _pct(sorted, 0.95),
		"frame_p99_ms": _pct(sorted, 0.99),
		"worst_10s_ms": worst,
		"process_ms": Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0,
		"physics_ms": Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0,
		"frame_history": hist,
		"mem_static_mb": static_mb,
		"mem_static_peak_mb": _peak if debug else -1.0,
		"rss_mb": rss[0],
		"rss_source": rss[1],
		"video_mb": Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) * mb,
		"texture_mb": Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED) * mb,
		"buffer_mb": Performance.get_monitor(Performance.RENDER_BUFFER_MEM_USED) * mb,
		"objects": int(Performance.get_monitor(Performance.OBJECT_COUNT)),
		"resources": int(Performance.get_monitor(Performance.OBJECT_RESOURCE_COUNT)),
		"nodes": int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)),
		"orphan_nodes": int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)),
		"draw_calls": int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)),
		"render_objects": int(Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME)),
		"primitives": int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)),
		"physics_active": int(Performance.get_monitor(Performance.PHYSICS_2D_ACTIVE_OBJECTS)),
		"net": _net(),
		"gm": {"provider": "offline", "last_ms": 0.0, "avg_ms": 0.0, "pending": 0, "failures": 0, "fallbacks": 0},
		"game": {"events_queued": 0, "presenter_queue": 0, "lighting_ms": 0.0, "path_ms": 0.0, "hash_ms": 0.0},
	}
	_snap_frame = Engine.get_process_frames()
	return _snap.duplicate(true)


func _net() -> Dictionary:
	var out := {"role": "off", "protocol": Net.PROTOCOL, "peers": [], "bytes_in_total": 0, "bytes_out_total": 0,
		"snapshot_last_bytes": 0, "snapshot_avg_bytes": 0, "intents_in_s": 0.0, "intents_out_s": 0.0}
	if not Net.is_online():
		return out
	out["role"] = "host" if Net.is_hosting() else "client"
	var enet := multiplayer.multiplayer_peer as ENetMultiplayerPeer
	if enet == null:
		return out
	var ids: Array = Net.accepted_peers() if Net.is_hosting() else [1]
	for id in ids:
		var p := enet.get_peer(int(id))
		if p == null:
			continue
		out["peers"].append({"id": int(id), "bytes_in_s": 0.0, "bytes_out_s": 0.0,
			"rtt_ms": p.get_statistic(ENetPacketPeer.PEER_ROUND_TRIP_TIME),
			"loss_pct": p.get_statistic(ENetPacketPeer.PEER_PACKET_LOSS) / float(ENetPacketPeer.PACKET_LOSS_SCALE) * 100.0})
	return out


func compact() -> Dictionary:
	var s := snapshot()
	return {"fps": s["fps"], "frame_ms": s["frame_ms"], "mem_mb": s["rss_mb"]}


func csv_header() -> String:
	return "fps,frame_ms"


func csv_row() -> String:
	var s := snapshot()
	return "%d,%.2f" % [s["fps"], s["frame_ms"]]
