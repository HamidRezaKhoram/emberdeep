class_name PerfOverlay
extends CanvasLayer
## The performance overlay (0.8.1 "The gauges", docs/DEBUG.md): three steps on F1, off,
## compact (FPS, frame ms and memory MB in a corner of the map) and full (every number of
## PerfCounters.snapshot() with a frame-time graph). The compact step is also Settings >
## Display > "Show FPS" and works in release builds; the full step only where the dev mode
## does (a debug build: full_allowed_for(OS.is_debug_build())). main.gd adds one in every
## build; DebugTools (debug builds) turns F1 into cycle().
##
## View only: it reads PerfCounters (the counters live there, T2) four times a second and
## never touches the game. A key missing from the snapshot shows as "n/a", so a newer or
## older PerfCounters never breaks it. The compact readout keeps clear of the HUD: each frame
## it checks that its spot is still free of the HUD's blocks and, if not, takes the first
## free one (top of the map area first, then below each block).

enum { OFF, COMPACT, FULL }
const STEP_NAMES := ["off", "compact", "full"]
const REFRESH := 0.25          # seconds between text updates (4 a second)
const LAYER := 45              # over the HUD (1) and the dev mode (40)
## The widest compact text, so the readout keeps one size and doesn't jitter.
const COMPACT_SAMPLE := "9999 fps  99.9 ms  9999 MB"
const COMPACT_SAMPLE_STACKED := "9999 fps"
## How each kind of number is written (fmt()).
const KINDS := ["int", "ms", "mb", "pct", "rate", "kb", "bytes", "text"]

var mode := OFF
var allow_full := full_allowed_for(OS.is_debug_build())
var hud: Hud                   # the readout keeps clear of its blocks (null: a corner)
var dice: Control              # the dice roller (DiceRoller), also kept clear of
var counters: Object           # PerfCounters by default; tests may give another
var ui_scale := 1.0
## What the last refresh put on screen: path in the snapshot ("fps", "net.peers.0.rtt_ms")
## -> {"text": the number as written, "piece": "label number unit" as it appears in the text,
## "kind": how it was written (fmt())}.
var shown: Dictionary = {}
var snap: Dictionary = {}      # the snapshot (or compact dict) those came from
var refreshes := 0

var root: Control
var compact_panel: PanelContainer
var compact_label: Label
var full_panel: PanelContainer
var header_label: Label
var graph: PerfGraph
var flow: HFlowContainer
var section_titles: Dictionary = {}   # section name -> Label
var section_bodies: Dictionary = {}   # section name -> Label
var _clock := 0.0
var _full_scale := 1.0
## The compact readout on three lines instead of one, where one line finds no free spot
## (a short window at a big UI scale).
var stacked := false
## The compact readout's own scale: the UI scale, stepped down (never under 1.0, or the UI
## scale when that is smaller) where no free spot fits it, as the dice roller shrinks.
var compact_scale := 1.0
var _retry := true             # search for a spot (after a refresh: the full size and one line again)
var _themes := {}              # scale -> Theme (UiTheme.build is not free)


## Whether the full step may be shown: as the dev mode, only in a debug build.
static func full_allowed_for(debug_build: bool) -> bool:
	return debug_build


func _ready() -> void:
	layer = LAYER
	if counters == null:
		counters = get_node_or_null("/root/PerfCounters")
	root = Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)
	_build_compact()
	_build_full()
	set_ui_scale(ui_scale)
	_apply_visibility()


func _build_compact() -> void:
	compact_panel = PanelContainer.new()
	compact_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(compact_panel)
	compact_label = Label.new()
	compact_label.theme_type_variation = "Status"
	compact_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	compact_label.add_theme_color_override("font_color", UiTheme.INK)
	compact_panel.add_child(compact_label)


func _build_full() -> void:
	full_panel = PanelContainer.new()
	full_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	full_panel.clip_contents = true
	root.add_child(full_panel)
	var box := VBoxContainer.new()
	full_panel.add_child(box)
	header_label = Label.new()
	header_label.theme_type_variation = "Status"
	header_label.add_theme_color_override("font_color", UiTheme.CANDLE)
	header_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(header_label)
	graph = PerfGraph.new()
	box.add_child(graph)
	flow = HFlowContainer.new()
	box.add_child(flow)
	for name in ["Frame", "Memory", "Scene", "Network", "Game master", "Game costs"]:
		var col := VBoxContainer.new()
		col.add_theme_constant_override("separation", 0)
		flow.add_child(col)
		var t := Label.new()
		t.text = name
		t.theme_type_variation = "Status"
		t.add_theme_color_override("font_color", UiTheme.CANDLE)
		col.add_child(t)
		var b := Label.new()
		b.theme_type_variation = "Note"
		b.add_theme_color_override("font_color", UiTheme.INK)
		col.add_child(b)
		section_titles[name] = t
		section_bodies[name] = b


## The UI scale (Settings > Display): the theme's fonts and the panels' sizes follow it.
func set_ui_scale(s: float) -> void:
	ui_scale = s
	_full_scale = s
	if root == null:
		return
	_apply_theme()


func _theme(sc: float) -> Theme:
	if not _themes.has(sc):
		_themes[sc] = UiTheme.build(sc)
	return _themes[sc]


func _apply_theme() -> void:
	_set_compact_form(ui_scale, false)
	var fs := _full_scale
	full_panel.theme = _theme(fs)
	full_panel.add_theme_stylebox_override("panel", UiTheme.box(Color(UiTheme.WOOD, 0.86), UiTheme.EDGE, 1, UiTheme.px(6, fs), UiTheme.px(10, fs)))
	flow.add_theme_constant_override("h_separation", UiTheme.px(22, fs))
	flow.add_theme_constant_override("v_separation", UiTheme.px(8, fs))
	graph.ui_scale = fs
	graph.custom_minimum_size = Vector2(UiTheme.px(420, fs), UiTheme.px(84, fs))
	_clock = REFRESH   # refresh on the next frame, at the new size
	_retry = true


## The compact readout at scale `sc`, on one line or three (`st`).
func _set_compact_form(sc: float, st: bool) -> void:
	if sc != compact_scale or compact_panel.theme == null:
		compact_scale = sc
		compact_panel.theme = _theme(sc)
		compact_panel.add_theme_stylebox_override("panel", UiTheme.box(Color(UiTheme.WOOD, 0.82), Color(UiTheme.EDGE, 0.8), 1, UiTheme.px(4, sc), UiTheme.px(5, sc)))
	stacked = st
	var f := compact_label.get_theme_font("font")
	var sample := COMPACT_SAMPLE_STACKED if stacked else COMPACT_SAMPLE
	compact_label.custom_minimum_size.x = ceilf(f.get_string_size(sample, HORIZONTAL_ALIGNMENT_LEFT, -1, compact_label.get_theme_font_size("font_size")).x) + 2.0
	compact_label.text = ("\n" if stacked else "  ").join(_compact_pieces())
	compact_panel.reset_size()


func _compact_pieces() -> Array[String]:
	var out: Array[String] = []
	for k in ["fps", "frame_ms", "mem_mb"]:
		if shown.has(k):
			out.append(str(shown[k]["piece"]))
	return out


# --- the three steps ----------------------------------------------------------------

## The steps F1 goes through here: off, compact, full (full only where allowed).
func steps() -> Array:
	return [OFF, COMPACT, FULL] if allow_full else [OFF, COMPACT]


## F1: the next step (off -> compact -> full -> off). Returns the step now shown.
func cycle() -> int:
	var s := steps()
	var i := s.find(mode)
	set_mode(s[(i + 1) % s.size()])
	return mode


## Shows step `m`; full is refused (false) where it isn't allowed.
func set_mode(m: int) -> bool:
	if m == FULL and not allow_full:
		return false
	mode = clampi(m, OFF, FULL)
	_retry = true
	shown = {}
	snap = {}
	_apply_visibility()
	if mode != OFF and root != null:
		refresh()
	return true


## Settings > Display > "Show FPS" (ui.show_fps): the compact readout on, or off.
func apply_settings(cfg: ConfigFile) -> void:
	set_mode(COMPACT if Settings.show_fps(cfg) else OFF)


func step_name() -> String:
	return STEP_NAMES[mode]


func _apply_visibility() -> void:
	if root == null:
		return
	root.visible = mode != OFF and _host_visible()
	compact_panel.visible = mode == COMPACT
	full_panel.visible = mode == FULL


## Shown while the HUD is (in a game), or always when there is no HUD (tests).
func _host_visible() -> bool:
	return hud == null or hud.is_visible_in_tree()


func _process(delta: float) -> void:
	if mode == OFF:
		return
	var vis := _host_visible()
	if root.visible != vis:
		root.visible = vis
	if not vis:
		return
	_clock += delta
	if _clock >= REFRESH:
		_clock = 0.0
		refresh()
	if mode == COMPACT:
		place_compact()
	elif mode == FULL:
		_place_full()


# --- numbers ------------------------------------------------------------------------

## The value at `path` in `d` ("net.peers.0.rtt_ms"), or null when any part is missing.
static func value_at(d: Dictionary, path: String) -> Variant:
	var cur: Variant = d
	for part in path.split("."):
		if cur is Dictionary:
			if not (cur as Dictionary).has(part):
				return null
			cur = cur[part]
		elif cur is Array:
			var i := part.to_int()
			if not part.is_valid_int() or i < 0 or i >= (cur as Array).size():
				return null
			cur = cur[i]
		else:
			return null
	return cur


## A number as the overlay writes it; "n/a" when it is missing or not a number, and for
## memory figures of -1 (not measured in this build).
static func fmt(v: Variant, kind: String) -> String:
	if kind == "text":
		return "n/a" if v == null or str(v) == "" else str(v)
	if not (v is int or v is float):
		return "n/a"
	var x := float(v)
	match kind:
		"int":
			return str(roundi(x))
		"ms":
			return "%.1f" % x
		"mb":
			return "n/a" if x < 0.0 else "%.1f" % x
		"pct":
			return "%.1f" % x
		"rate":
			return "%.1f" % x
		"kb":
			return "%.1f" % (x / 1024.0)
		"bytes":
			return str(roundi(x))
	return str(x)


## The full overlay's sections as [name, lines]; each line is an Array of parts
## [label, path, kind, unit]. Network is left out when the game isn't online.
static func sections(s: Dictionary) -> Array:
	var out: Array = []
	out.append(["Frame", [
		[["FPS", "fps", "int", ""], ["now", "frame_ms", "ms", " ms"], ["avg", "frame_avg_ms", "ms", " ms"]],
		[["p95", "frame_p95_ms", "ms", " ms"], ["p99", "frame_p99_ms", "ms", " ms"], ["worst 10 s", "worst_10s_ms", "ms", " ms"]],
		[["process", "process_ms", "ms", " ms"], ["physics", "physics_ms", "ms", " ms"]],
	]])
	var rss_label := "resident (statm)" if str(value_at(s, "rss_source")) == "statm" else "resident (engine figure)"
	out.append(["Memory", [
		[["static", "mem_static_mb", "mb", " MB"], ["peak", "mem_static_peak_mb", "mb", " MB"]],
		[[rss_label, "rss_mb", "mb", " MB"]],
		[["video", "video_mb", "mb", " MB"], ["texture", "texture_mb", "mb", " MB"], ["buffer", "buffer_mb", "mb", " MB"]],
	]])
	out.append(["Scene", [
		[["objects", "objects", "int", ""], ["resources", "resources", "int", ""]],
		[["nodes", "nodes", "int", ""], ["orphans", "orphan_nodes", "int", ""]],
		[["draw calls", "draw_calls", "int", ""], ["objects drawn", "render_objects", "int", ""]],
		[["primitives", "primitives", "int", ""], ["physics active", "physics_active", "int", ""]],
	]])
	var role := str(value_at(s, "net.role"))
	if role in ["host", "client"]:
		var lines: Array = [[["role", "net.role", "text", ""], ["protocol", "net.protocol", "text", ""]]]
		var peers: Variant = value_at(s, "net.peers")
		if peers is Array:
			for i in (peers as Array).size():
				var p := "net.peers.%d." % i
				lines.append([["peer", p + "id", "int", ""], ["in", p + "bytes_in_s", "kb", " KB/s"], ["out", p + "bytes_out_s", "kb", " KB/s"]])
				lines.append([["  rtt", p + "rtt_ms", "ms", " ms"], ["loss", p + "loss_pct", "pct", " %"]])
		lines.append([["total in", "net.bytes_in_total", "kb", " KB"], ["out", "net.bytes_out_total", "kb", " KB"]])
		lines.append([["snapshot last", "net.snapshot_last_bytes", "bytes", " B"], ["avg", "net.snapshot_avg_bytes", "bytes", " B"]])
		lines.append([["intents in", "net.intents_in_s", "rate", "/s"], ["out", "net.intents_out_s", "rate", "/s"]])
		out.append(["Network", lines])
	out.append(["Game master", [
		[["provider", "gm.provider", "text", ""]],
		[["last", "gm.last_ms", "ms", " ms"], ["avg", "gm.avg_ms", "ms", " ms"]],
		[["waiting", "gm.pending", "int", ""], ["failures", "gm.failures", "int", ""], ["fallbacks", "gm.fallbacks", "int", ""]],
	]])
	out.append(["Game costs", [
		[["events queued", "game.events_queued", "int", ""], ["presenter", "game.presenter_queue", "int", ""]],
		[["lighting", "game.lighting_ms", "ms", " ms"], ["paths", "game.path_ms", "ms", " ms"]],
		[["state hash", "game.hash_ms", "ms", " ms"]],
	]])
	return out


## One part as it appears in the text: "p95 17.2 ms".
static func piece(part: Array, s: Dictionary) -> String:
	return "%s %s%s" % [part[0], fmt(value_at(s, part[1]), part[2]), part[3] if fmt(value_at(s, part[1]), part[2]) != "n/a" else ""]


## Every number of a snapshot as plain text (the dev panel's Record > "Copy numbers").
static func as_text(s: Dictionary) -> String:
	var lines: Array[String] = ["Emberdeep %s performance, %s" % [ProjectSettings.get_setting("application/config/version", "?"), Time.get_datetime_string_from_system()]]
	for sec in sections(s):
		lines.append(sec[0])
		for line in sec[1]:
			lines.append("  " + "   ".join((line as Array).map(func(p): return piece(p, s))))
	return "\n".join(lines) + "\n"


## Reads the counters and writes the numbers (4 times a second; tests call it directly).
func refresh() -> void:
	if counters == null or mode == OFF:
		return
	refreshes += 1
	shown = {}
	if mode == COMPACT:
		var c: Variant = counters.call("compact")
		snap = c if c is Dictionary else {}
		var parts := [["", "fps", "int", " fps"], ["", "frame_ms", "ms", " ms"], ["", "mem_mb", "mb", " MB"]]
		for p in parts:
			var t := fmt(value_at(snap, p[1]), p[2])
			var pc: String = t + (str(p[3]) if t != "n/a" else "")
			shown[p[1]] = {"text": t, "piece": pc, "kind": p[2]}
		compact_label.text = ("\n" if stacked else "  ").join(_compact_pieces())
		if stacked or compact_scale < ui_scale:
			_retry = true   # four times a second: the full size on one line again, if it now fits
		return
	var sv: Variant = counters.call("snapshot")
	snap = sv if sv is Dictionary else {}
	header_label.text = world_line()
	var present := {}
	for sec in sections(snap):
		present[sec[0]] = true
		var rows: Array[String] = []
		for line in sec[1]:
			var row: Array[String] = []
			for p in line:
				var pc: String = piece(p, snap)
				shown[p[1]] = {"text": fmt(value_at(snap, p[1]), p[2]), "piece": pc, "kind": p[2]}
				row.append(pc)
			rows.append("   ".join(row))
		section_bodies[sec[0]].text = "\n".join(rows)
	for name in section_bodies:
		section_bodies[name].get_parent().visible = present.has(name)
	var hist: Variant = value_at(snap, "frame_history")
	var pm: Variant = value_at(snap, "process_ms")
	var ph: Variant = value_at(snap, "physics_ms")
	graph.set_data(hist if hist is PackedFloat32Array else PackedFloat32Array(hist if hist is Array else []),
		float(pm) if (pm is int or pm is float) else 0.0, float(ph) if (ph is int or ph is float) else 0.0)


## The first line of the full overlay: the version and where the game is (as 0.7.0's F1).
static func world_line() -> String:
	var d: DungeonGenerator = GameState.dungeon
	return "Emberdeep %s   seed %d   rooms %d   doors left %d   monsters %d (awake %d)   %s, round %d   inputs %d   data errors %d" % [
		ProjectSettings.get_setting("application/config/version", "?"), GameState.world_seed,
		d.rooms.size() if d else 0, d.doors.size() if d else 0, GameState.monsters.size(), GameState._awake_ids.size(),
		GameState.mode, GameState.round_num, GameState.recording.get("inputs", []).size(), GameData.errors.size()]


# --- where it goes ------------------------------------------------------------------

## The HUD's blocks the compact readout must keep clear of (screen rectangles).
func blockers() -> Array:
	var out: Array = []
	if hud != null and hud.is_visible_in_tree():
		for c in [hud.side, hud.turn_bar, hud.banner, hud.confirm_panel, hud.hint_panel, hud.spell_bar, hud.examine]:
			if c != null and (c as Control).is_visible_in_tree():
				out.append((c as Control).get_global_rect())
	if dice != null and dice.is_visible_in_tree():
		out.append(dice.call("footprint") if dice.has_method("footprint") else dice.get_global_rect())
	return out


## The map area: the HUD's rectangle (the window, in a game) left of its side panel.
func map_area() -> Rect2:
	if hud != null and hud.is_visible_in_tree():
		var r := hud.get_global_rect()
		r.size.x = maxf(0.0, hud.side.get_global_rect().position.x - r.position.x)
		return r
	return Rect2(Vector2.ZERO, root.size)


static func _free(r: Rect2, area: Rect2, blocks: Array) -> bool:
	if not area.encloses(r):
		return false
	for b in blocks:
		var br: Rect2 = b
		if br.size.x > 0.0 and br.size.y > 0.0 and br.intersects(r.grow(1.0)):
			return false
	return true


## Puts the compact readout in the first free spot: its current one if still free, else the
## map area's edges and the sides of each HUD block, at the top, just below and just above
## each block; on one line if one fits anywhere, else on three, else a step smaller.
func place_compact() -> void:
	var area := map_area()
	var blocks := blockers()
	if not _retry:
		var sz := compact_panel.get_combined_minimum_size()
		if compact_panel.size != sz:
			compact_panel.size = sz
		if _free(Rect2(compact_panel.position, sz), area, blocks):
			return
	_retry = false
	var floor_scale := minf(ui_scale, 1.0)
	var sc := ui_scale
	while true:
		for st in [false, true]:
			_set_compact_form(sc, st)
			if _place_in(area, blocks):
				return
		if sc <= floor_scale + 0.001:
			break
		sc = maxf(floor_scale, sc - 0.25)
	compact_panel.position = area.position + Vector2.ONE * roundf(8.0 * compact_scale)   # nowhere free (a tiny window): the corner


## Tries every spot for the readout at its present size; true if one was free.
func _place_in(area: Rect2, blocks: Array) -> bool:
	var sz := compact_panel.get_combined_minimum_size()
	compact_panel.size = sz
	var edge := roundf(8.0 * ui_scale)
	var ys: Array = [area.position.y + edge, area.end.y - edge - sz.y]
	var xs: Array = [area.position.x + edge, area.end.x - edge - sz.x]
	for b in blocks:
		var br: Rect2 = b
		ys.append(br.end.y + edge)
		ys.append(br.position.y - edge - sz.y)
		xs.append(br.end.x + edge)
		xs.append(br.position.x - edge - sz.x)
	ys.sort()
	for y in ys:
		for x in xs:
			var r := Rect2(Vector2(x, y), sz)
			if _free(r, area, blocks):
				compact_panel.position = r.position
				return true
	return false


## The full overlay: the map area's left side, under the turn bar and banner. If it would
## run off the bottom it steps its text down (never under the HUD's smallest size).
func _place_full() -> void:
	var area := map_area()
	var edge := roundf(8.0 * ui_scale)
	var top := (hud.top_reserve() if hud != null and hud.is_visible_in_tree() else 0.0) + edge
	var width := maxf(120.0, area.size.x - 2.0 * edge)
	full_panel.position = Vector2(area.position.x + edge, top)
	full_panel.custom_minimum_size.x = width
	var want := full_panel.get_combined_minimum_size()
	if full_panel.size != want:
		full_panel.size = want
	var floor_scale := minf(ui_scale, 1.0)
	if top + want.y > area.end.y and _full_scale > floor_scale + 0.01:
		_full_scale = maxf(floor_scale, _full_scale - 0.25)
		_apply_theme()


## Drawn once per refresh: the last 600 frame times (oldest on the left), lines at 16.7 ms
## (60 fps) and 33.3 ms (30 fps), and this frame's process and physics time as a bar.
class PerfGraph extends Control:
	const FRAMES := 600
	const GOOD := Color("009E73")    # Okabe-Ito green: the 60 fps line
	const PHYSICS := Color("56B4E9") # Okabe-Ito sky blue: physics on the bar
	var ui_scale := 1.0
	var hist := PackedFloat32Array()
	var process_ms := 0.0
	var physics_ms := 0.0
	var top_ms := 40.0
	var _points := PackedVector2Array()

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func set_data(h: PackedFloat32Array, proc: float, phys: float) -> void:
		hist = h
		process_ms = proc
		physics_ms = phys
		var hi := 40.0
		for v in h:
			hi = maxf(hi, v)
		top_ms = minf(ceilf(hi * 1.1 / 10.0) * 10.0, 200.0)
		queue_redraw()

	func _y(ms: float) -> float:
		return size.y - clampf(ms / top_ms, 0.0, 1.0) * size.y

	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO, size), Color(0, 0, 0, 0.45))
		var font := get_theme_font("font", "Label")
		var fs := UiTheme.px(12, ui_scale)
		var bar := roundf(14.0 * ui_scale)
		var w := maxf(1.0, size.x - bar - roundf(4.0 * ui_scale))
		var lx := 4.0 * ui_scale
		for line in [[33.3, UiTheme.EMBER, "33.3 ms"], [16.7, GOOD, "16.7 ms"]]:   # side by side: close together on a tall scale
			var y := _y(line[0])
			draw_line(Vector2(0, y), Vector2(w, y), line[1], 1.0)
			draw_string(font, Vector2(lx, y - 3.0 * ui_scale), line[2], HORIZONTAL_ALIGNMENT_LEFT, -1, fs, line[1])
			lx += font.get_string_size(line[2], HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x + 10.0 * ui_scale
		var n := hist.size()
		if _points.size() != n:
			_points.resize(n)
		var step := w / float(FRAMES - 1)
		var x0 := w - step * float(n - 1)   # the newest frame at the right edge
		for i in n:
			_points[i] = Vector2(x0 + step * i, _y(hist[i]))
		if n > 1:
			draw_polyline(_points, UiTheme.INK, 1.0)
		var x := size.x - bar
		var yp := _y(process_ms)
		draw_rect(Rect2(x, yp, bar, size.y - yp), UiTheme.CANDLE)
		var yq := _y(process_ms + physics_ms)
		draw_rect(Rect2(x, yq, bar, yp - yq), PHYSICS)
		var note := "process / physics"
		var nw := font.get_string_size(note, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		draw_string(font, Vector2(x - nw - 4.0 * ui_scale, fs + 2.0), note, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, UiTheme.MUTED)
		draw_string(font, Vector2(4.0 * ui_scale, fs + 2.0), "%d ms" % roundi(top_ms), HORIZONTAL_ALIGNMENT_LEFT, -1, fs, UiTheme.MUTED)
