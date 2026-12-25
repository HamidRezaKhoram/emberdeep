class_name PerfTests
extends RefCounted
## Tests for the performance overlay (roadmap 0.8.1 "The gauges", track T1;
## scripts/debug/perf_overlay.gd): every number on screen equals the snapshot (and its
## Performance monitor) read in the same frame, F1's three steps, the full step refused
## where the dev mode is (release builds), Settings > Display > "Show FPS" saved and showing
## the compact readout, the readout never over the HUD at every window size and UI scale,
## text never under the HUD's smallest size, a missing key shown as "n/a", the network
## section only online, "Copy numbers", and the overlay's cost a frame.
## Run from test_main.gd: PerfTests.run(self). `t` is the test node.

const SIZES := [Vector2(1280, 720), Vector2(1280, 800), Vector2(1920, 1080), Vector2(1600, 900), Vector2(1706, 720), Vector2(1280, 1024)]
const SCALES := [0.75, 1.0, 1.25, 1.5, 2.0]
## Snapshot keys read straight from a Performance monitor, and how to turn the monitor into
## the snapshot's unit (1.0: as is; 1000: seconds to ms; 1/MiB: bytes to MB).
const MONITORS := {
	"fps": [Performance.TIME_FPS, 1.0],
	"process_ms": [Performance.TIME_PROCESS, 1000.0],
	"physics_ms": [Performance.TIME_PHYSICS_PROCESS, 1000.0],
	"objects": [Performance.OBJECT_COUNT, 1.0],
	"resources": [Performance.OBJECT_RESOURCE_COUNT, 1.0],
	"nodes": [Performance.OBJECT_NODE_COUNT, 1.0],
	"orphan_nodes": [Performance.OBJECT_ORPHAN_NODE_COUNT, 1.0],
	"draw_calls": [Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME, 1.0],
	"render_objects": [Performance.RENDER_TOTAL_OBJECTS_IN_FRAME, 1.0],
	"primitives": [Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME, 1.0],
	"physics_active": [Performance.PHYSICS_2D_ACTIVE_OBJECTS, 1.0],
	"video_mb": [Performance.RENDER_VIDEO_MEM_USED, 1.0 / 1048576.0],
	"texture_mb": [Performance.RENDER_TEXTURE_MEM_USED, 1.0 / 1048576.0],
	"buffer_mb": [Performance.RENDER_BUFFER_MEM_USED, 1.0 / 1048576.0],
}


## A stand-in for PerfCounters with fixed numbers.
class FakeCounters extends RefCounted:
	var snap: Dictionary = {}
	var small: Dictionary = {}
	func snapshot() -> Dictionary:
		return snap.duplicate(true)
	func compact() -> Dictionary:
		return small.duplicate(true)


static func run(t: Node) -> void:
	_test_format(t)
	_test_sections(t)
	await _test_numbers_match(t)
	await _test_compact_matches(t)
	await _test_steps(t)
	await _test_f1(t)
	await _test_show_fps(t)
	await _test_show_fps_in_game(t)
	await _test_no_overlap(t)
	await _test_font_sizes(t)
	await _test_copy_numbers(t)
	_test_cost(t)


static func _overlay(t: Node, counters: Object = null) -> PerfOverlay:
	var o := PerfOverlay.new()
	if counters != null:
		o.counters = counters
	t.add_child(o)
	return o


# --- numbers ------------------------------------------------------------------------

static func _test_format(t: Node) -> void:
	var d := {"a": 1, "net": {"peers": [{"rtt_ms": 12.5}]}}
	t.check(PerfOverlay.value_at(d, "a") == 1 and PerfOverlay.value_at(d, "net.peers.0.rtt_ms") == 12.5, "perf: value_at walks dictionaries and arrays")
	t.check(PerfOverlay.value_at(d, "b") == null and PerfOverlay.value_at(d, "net.peers.3.rtt_ms") == null and PerfOverlay.value_at(d, "a.x") == null, "perf: a missing key is null, never an error")
	t.check(PerfOverlay.fmt(null, "ms") == "n/a" and PerfOverlay.fmt("x", "int") == "n/a" and PerfOverlay.fmt(-1.0, "mb") == "n/a", "perf: missing, not a number, and memory of -1 (release) are n/a")
	t.check(PerfOverlay.fmt(16.66, "ms") == "16.7" and PerfOverlay.fmt(59.6, "int") == "60" and PerfOverlay.fmt(2048, "kb") == "2.0" and PerfOverlay.fmt(312.25, "mb") == "312.2", "perf: numbers written as ms, whole numbers, KB and MB")
	# an empty snapshot (an older or broken PerfCounters): every number n/a, nothing breaks
	var fake := FakeCounters.new()
	var o := _overlay(t, fake)
	o.set_mode(PerfOverlay.FULL)
	var all_na := not o.shown.is_empty()
	for path in o.shown:
		all_na = all_na and o.shown[path]["text"] == "n/a"
	o.set_mode(PerfOverlay.COMPACT)
	all_na = all_na and Array(o.compact_label.text.replace("\n", " ").split(" ", false)) == ["n/a", "n/a", "n/a"]
	t.check(all_na, "perf: with an empty snapshot every number reads n/a (%s)" % o.compact_label.text)
	o.queue_free()


static func _test_sections(t: Node) -> void:
	var s := {"net": {"role": "off"}}
	var names: Array = PerfOverlay.sections(s).map(func(x): return x[0])
	t.check(names == ["Frame", "Memory", "Scene", "Game master", "Game costs"], "perf: no Network section when not online (%s)" % str(names))
	s = {"net": {"role": "host", "protocol": "emberdeep/7", "bytes_in_total": 4096, "bytes_out_total": 8192, "snapshot_last_bytes": 3000, "snapshot_avg_bytes": 2900,
		"intents_in_s": 2.0, "intents_out_s": 0.5,
		"peers": [{"id": 11, "bytes_in_s": 1024.0, "bytes_out_s": 2048.0, "rtt_ms": 12.0, "loss_pct": 0.5}, {"id": 12, "bytes_in_s": 512.0, "bytes_out_s": 1536.0, "rtt_ms": 30.0, "loss_pct": 0.0}]}}
	names = PerfOverlay.sections(s).map(func(x): return x[0])
	t.check(names.has("Network"), "perf: a Network section when hosting")
	var fake := FakeCounters.new()
	fake.snap = s
	var o := _overlay(t, fake)
	o.set_mode(PerfOverlay.FULL)
	var net: String = o.section_bodies["Network"].text
	t.check(o.section_bodies["Network"].get_parent().visible and "peer 12" in net and "rtt 30.0 ms" in net and "in 1.0 KB/s" in net and "protocol emberdeep/7" in net and "snapshot last 3000 B" in net,
		"perf: the Network section has a line per friend: bytes in and out, rtt, loss, snapshot sizes, protocol (%s)" % net.replace("\n", " | "))
	fake.snap = {"net": {"role": "off"}}
	o.refresh()
	t.check(not o.section_bodies["Network"].get_parent().visible, "perf: the Network section hides when the game is offline again")
	var text := PerfOverlay.as_text(s)
	t.check("Frame\n" in text and "Memory\n" in text and "Network\n" in text and "peer 11" in text and "static n/a" in text, "perf: Copy numbers writes every section as text, n/a where missing")
	o.queue_free()


## The pass criterion: each number the full overlay shows equals the snapshot value and its
## Performance monitor read in the same frame, and appears in the text on screen.
static func _test_numbers_match(t: Node) -> void:
	var o := _overlay(t)
	t.check(o.counters != null and o.counters.has_method("snapshot") and o.counters.has_method("compact"), "perf: the overlay reads the PerfCounters autoload")
	o.set_mode(PerfOverlay.FULL)
	for i in 3:
		await t.get_tree().process_frame
	o.refresh()
	# the same frame: the snapshot and the monitors, read right after
	var s: Dictionary = PerfCounters.snapshot()
	var mons := {}
	for k in MONITORS:
		mons[k] = Performance.get_monitor(MONITORS[k][0]) * MONITORS[k][1]
	var screen := o.header_label.text
	for name in o.section_bodies:
		screen += "\n" + o.section_bodies[name].text
	var bad: Array = []
	for path in o.shown:
		var e: Dictionary = o.shown[path]
		# static memory is live (below): the overlay's read and this snapshot are two reads with
		# allocations between, so their text may round apart; it is checked within 1 MB instead
		var live: bool = path in ["mem_static_mb", "mem_static_peak_mb"]
		if not live and e["text"] != PerfOverlay.fmt(PerfOverlay.value_at(s, path), e["kind"]):
			bad.append("%s shows %s, snapshot %s" % [path, e["text"], str(PerfOverlay.value_at(s, path))])
		if not str(e["piece"]) in screen:
			bad.append("%s: '%s' not on screen" % [path, e["piece"]])
		if mons.has(path) and e["text"] != PerfOverlay.fmt(mons[path], e["kind"]):
			bad.append("%s shows %s, monitor %s" % [path, e["text"], str(mons[path])])
	# static memory is live (not a frame's figure): every allocation moves it, so within 1 MB
	if OS.is_debug_build() and o.shown.has("mem_static_mb"):
		var st := Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0
		if absf(o.shown["mem_static_mb"]["text"].to_float() - st) > 1.0:
			bad.append("mem_static_mb shows %s, monitor %.1f" % [o.shown["mem_static_mb"]["text"], st])
	var want := ["fps", "frame_ms", "frame_avg_ms", "frame_p95_ms", "frame_p99_ms", "worst_10s_ms", "process_ms", "physics_ms", "mem_static_mb", "mem_static_peak_mb", "rss_mb",
		"video_mb", "texture_mb", "buffer_mb", "objects", "resources", "nodes", "orphan_nodes", "draw_calls", "render_objects", "primitives", "physics_active",
		"gm.provider", "gm.last_ms", "gm.avg_ms", "gm.pending", "gm.failures", "gm.fallbacks", "game.events_queued", "game.presenter_queue", "game.lighting_ms", "game.path_ms", "game.hash_ms"]
	var missing := want.filter(func(k): return not o.shown.has(k))
	t.check(missing.is_empty(), "perf: the full overlay shows every number of the snapshot (missing %s)" % str(missing))
	t.check(bad.is_empty() and o.shown.size() >= want.size(), "perf: each of the full overlay's %d numbers equals the snapshot and its monitor read in the same frame: %s" % [o.shown.size(), str(bad.slice(0, 6))])
	var hist: PackedFloat32Array = s["frame_history"]
	t.check(o.graph.hist.size() == hist.size() and hist.size() > 0 and is_equal_approx(o.graph.hist[-1], hist[-1]), "perf: the graph draws the snapshot's frame history (%d frames)" % hist.size())
	o.queue_free()


static func _test_compact_matches(t: Node) -> void:
	var o := _overlay(t)
	o.set_mode(PerfOverlay.COMPACT)
	await t.get_tree().process_frame
	o.refresh()
	var c: Dictionary = PerfCounters.compact()
	var fps := PerfOverlay.fmt(Performance.get_monitor(Performance.TIME_FPS), "int")
	var ok: bool = o.shown["fps"]["text"] == PerfOverlay.fmt(c["fps"], "int") and o.shown["fps"]["text"] == fps \
		and o.shown["frame_ms"]["text"] == PerfOverlay.fmt(c["frame_ms"], "ms") and o.shown["mem_mb"]["text"] == PerfOverlay.fmt(c["mem_mb"], "mb")
	for k in ["fps", "frame_ms", "mem_mb"]:
		ok = ok and str(o.shown[k]["piece"]) in o.compact_label.text
	t.check(ok, "perf: the compact readout's FPS, ms and MB equal compact() and TIME_FPS in the same frame ('%s', %s)" % [o.compact_label.text, str(c)])
	o.queue_free()


# --- steps --------------------------------------------------------------------------

static func _test_steps(t: Node) -> void:
	var o := _overlay(t)
	o.allow_full = PerfOverlay.full_allowed_for(true)
	var seen: Array = [o.mode]
	for i in 4:
		seen.append(o.cycle())
	t.check(seen == [PerfOverlay.OFF, PerfOverlay.COMPACT, PerfOverlay.FULL, PerfOverlay.OFF, PerfOverlay.COMPACT], "perf: F1 goes off -> compact -> full -> off (%s)" % str(seen))
	o.set_mode(PerfOverlay.FULL)
	await t.get_tree().process_frame
	t.check(o.root.visible and o.full_panel.visible and not o.compact_panel.visible, "perf: full shows the full panel only")
	o.set_mode(PerfOverlay.COMPACT)
	t.check(o.root.visible and o.compact_panel.visible and not o.full_panel.visible, "perf: compact shows the corner readout only")
	o.set_mode(PerfOverlay.OFF)
	t.check(not o.root.visible, "perf: off shows nothing")
	# a release build, through the same check the dev mode makes (DevMode.probe_line)
	t.check(PerfOverlay.full_allowed_for(OS.is_debug_build()) == (DevMode.probe_line(OS.is_debug_build()) != "DEV=off") and not PerfOverlay.full_allowed_for(false)
		and DevMode.probe_line(false) == "DEV=off", "perf: the full step is allowed exactly where the dev mode is")
	o.allow_full = PerfOverlay.full_allowed_for(false)
	seen = [o.mode]
	for i in 4:
		seen.append(o.cycle())
	var refused := not o.set_mode(PerfOverlay.FULL)
	t.check(seen == [PerfOverlay.OFF, PerfOverlay.COMPACT, PerfOverlay.OFF, PerfOverlay.COMPACT, PerfOverlay.OFF] and refused and o.mode == PerfOverlay.OFF and not o.full_panel.visible,
		"perf: in a release build F1's steps are off and compact only, and full is refused (%s)" % str(seen))
	o.queue_free()


## F1 through DebugTools, as a real key press.
static func _test_f1(t: Node) -> void:
	var was_debug := GameState.debug_enabled
	var o := _overlay(t)
	o.allow_full = true
	var dbg := DebugTools.new()
	dbg.perf = o
	t.add_child(dbg)
	var seen: Array = []
	for i in 3:
		for down in [true, false]:
			var ev := InputEventKey.new()
			ev.keycode = KEY_F1
			ev.physical_keycode = KEY_F1
			ev.pressed = down
			dbg._unhandled_input(ev)
		seen.append(o.step_name())
	t.check(seen == ["compact", "full", "off"], "perf: F1 (debug_overlay) steps the overlay through compact, full, off (%s)" % str(seen))
	dbg.queue_free()
	o.queue_free()
	GameState.debug_enabled = was_debug
	await t.get_tree().process_frame


# --- Show FPS -----------------------------------------------------------------------

static func _test_show_fps(t: Node) -> void:
	var path := "user://test_perf_show_fps.cfg"
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	var cfg := Settings.load_config(path)
	t.check(not Settings.show_fps(cfg), "perf: Show FPS is off by default")
	var screen := SettingsScreen.new(cfg)
	t.add_child(screen)
	var seen: Array = []
	screen.changed.connect(func(section, key): seen.append("%s/%s" % [section, key]))
	screen.open(false)
	t.check(screen.show_fps_check != null and not screen.show_fps_check.button_pressed and screen.show_fps_check.text == "Show FPS", "perf: Settings > Display has a Show FPS box, unticked")
	screen.show_fps_check.button_pressed = true
	t.check(seen.has("ui/show_fps") and Settings.show_fps(cfg), "perf: ticking Show FPS sets ui.show_fps and reports it, so it applies at once")
	Settings.save_config(cfg, path)
	var again := Settings.load_config(path)
	t.check(Settings.show_fps(again), "perf: Show FPS is saved in settings.cfg and read back")
	screen.close()
	screen.open(false)
	t.check(screen.show_fps_check.button_pressed, "perf: the settings screen shows the saved Show FPS")
	for allowed in [true, false]:   # a debug and a release build
		var o := _overlay(t)
		o.allow_full = allowed
		o.apply_settings(again)
		await t.get_tree().process_frame
		var shows := o.mode == PerfOverlay.COMPACT and o.root.visible and o.compact_panel.visible and o.compact_label.text.ends_with(" MB")
		again.set_value("ui", "show_fps", false)
		o.apply_settings(again)
		shows = shows and o.mode == PerfOverlay.OFF and not o.root.visible
		again.set_value("ui", "show_fps", true)
		t.check(shows, "perf: Show FPS shows the compact readout and hides it again (%s build)" % ("debug" if allowed else "release"))
		o.queue_free()
	screen.queue_free()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


## The real main scene: the overlay is there in every build, and Show FPS reaches it live.
static func _test_show_fps_in_game(t: Node) -> void:
	var main: Node = load("res://scenes/main.tscn").instantiate()
	main.set("save_choices", false)
	t.add_child(main)
	for i in 4:
		await t.get_tree().process_frame
	var perf: PerfOverlay = main.perf
	t.check(perf != null and perf.hud == main.hud and perf.mode == (PerfOverlay.COMPACT if Settings.show_fps(main.cfg) else PerfOverlay.OFF), "perf: main.gd adds the overlay, watching the HUD, in the step Show FPS says")
	var was = main.cfg.get_value("ui", "show_fps")
	main._open_settings(false)
	main.settings_screen.show_fps_check.button_pressed = true
	t.check(perf.mode == PerfOverlay.COMPACT, "perf: ticking Show FPS in the game's settings shows the compact readout at once")
	main.settings_screen.show_fps_check.button_pressed = false
	t.check(perf.mode == PerfOverlay.OFF, "perf: unticking it hides it")
	main.cfg.set_value("ui", "show_fps", was)
	main.settings_screen.close()
	if main.debug != null:
		t.check(main.debug.perf == perf, "perf: the debug tools' F1 drives the same overlay")
	main.queue_free()
	await t.get_tree().process_frame


# --- layout -------------------------------------------------------------------------

## A HUD as busy as a fight gets: six heroes, the hosting line, a banner, a hint, the
## turn bar with 12, the dice roller; `fight` false: exploring (no turn bar).
static func _busy_hud(t: Node, size: Vector2, scale: float, fight: bool) -> Array:
	var hud := Hud.new()
	var frame: Control = t._ui_frame(hud, size, scale)
	var dcfg := ConfigFile.new()
	dcfg.set_value("ui", "scale", scale)
	var dice := DiceRoller.create(frame, Presenter.new(), dcfg)
	hud.bottom_reserve_changed.connect(dice.set_lift)
	var party: Array = []
	for i in 6:
		party.append({"name": "Bartholomew Underhill %d" % i, "title": "Halfling Rogue", "hp": 3 + i, "max_hp": 12, "ac": 14,
			"potions": i % 3, "potion_name": "a potion of healing", "hit_dice": i % 2, "cond": "ok", "acting": i == 1, "mine": true})
	hud.show_host("Hosting on port 24565 · friends join at 192.168.1.20 (5 friends connected)")
	hud.show_party(party)
	hud.show_banner("Round 12  ·  Your turn, Bartholomew Underhill: 6 moves, attack ready" if fight else "Exploring  ·  Bartholomew Underhill", fight)
	hud.show_hint("move", Hints.text("move"))
	hud.help_label.text = InputBindings.help_text_wrapped()
	if fight:
		var entries: Array = []
		for i in 12:
			entries.append({"id": "x%d" % i, "name": "Goblin %d" % i, "hero": i < 2, "color": Color.WHITE, "hp": 5, "max_hp": 10, "bloodied": true,
				"down": false, "dead": false, "acting": i == 0, "next": i == 1, "yours": i == 0, "hot_seat": true, "key": "", "cls": ""})
		hud.turn_bar.show_entries(entries, 12)
	return [frame, hud, dice]


static func _test_no_overlap(t: Node) -> void:
	var problems: Array = []
	var checked := 0
	var fake := FakeCounters.new()
	fake.small = {"fps": 9999, "frame_ms": 99.9, "mem_mb": 9999.0}   # the widest it gets
	for size in SIZES:
		for scale in SCALES:
			for fight in [false, true]:
				var parts := _busy_hud(t, size, scale, fight)
				var hud: Hud = parts[1]
				var o := _overlay(t, fake)
				o.hud = hud
				o.dice = parts[2]
				o.set_ui_scale(scale)
				o.set_mode(PerfOverlay.COMPACT)
				for i in 4:
					parts[2].set_top_limit(hud.top_reserve())   # as FightView keeps the roller under the banner
					await t.get_tree().process_frame
				var r := Rect2(o.compact_panel.global_position, o.compact_panel.size)
				var where := "%dx%d scale %.2f %s" % [size.x, size.y, scale, "fight" if fight else "explore"]
				checked += 1
				if r.size.x <= 0 or r.size.y <= 0:
					problems.append("no readout at %s" % where)
				var area := Rect2(Vector2.ZERO, size)
				if not area.encloses(r):
					problems.append("readout %s off screen at %s" % [r, where])
				var blocks := {"side": hud.side, "turn bar": hud.turn_bar, "banner": hud.banner, "question": hud.confirm_panel, "hint": hud.hint_panel, "spell bar": hud.spell_bar, "examine": hud.examine}
				for k in blocks:
					var c: Control = blocks[k]
					if c.is_visible_in_tree():
						var br := c.get_global_rect()
						if br.size.x > 0 and br.size.y > 0 and br.intersects(r.grow(-0.5)):
							problems.append("readout %s over the %s %s at %s" % [r, k, br, where])
				var die: Rect2 = parts[2].footprint()
				if die.size.x > 0 and die.size.y > 0 and die.intersects(r.grow(-0.5)):
					problems.append("readout over the dice roller at %s" % where)
				o.queue_free()
				parts[0].queue_free()
	t.check(problems.is_empty() and checked == SIZES.size() * SCALES.size() * 2, "perf: the compact readout never covers the HUD or leaves the screen (%d layouts): %s" % [checked, str(problems.slice(0, 6))])


## The overlay's text is never smaller than the HUD's (12 px at scale 1, 9 px at 0.75).
static func _test_font_sizes(t: Node) -> void:
	var small: Array = []
	for pair in [[1.0, 12], [0.75, 9], [2.0, 12]]:
		var scale: float = pair[0]
		var least: int = pair[1]
		var o := _overlay(t)
		o.set_ui_scale(scale)
		for m in [PerfOverlay.COMPACT, PerfOverlay.FULL]:
			o.set_mode(m)
			await t.get_tree().process_frame
			for c in o.root.find_children("*", "Label", true, false):
				var l: Label = c
				if l.is_visible_in_tree() and l.text != "" and l.get_theme_font_size("font_size") < least:
					small.append("%s '%s' %d px at %.2f" % [PerfOverlay.STEP_NAMES[m], l.text.left(16), l.get_theme_font_size("font_size"), scale])
			if m == PerfOverlay.FULL and UiTheme.px(12, o.graph.ui_scale) < least:
				small.append("graph labels at %.2f" % scale)
		o.queue_free()
	t.check(small.is_empty(), "perf: the overlay's text is never under the HUD's smallest size: %s" % str(small.slice(0, 6)))


## The dev panel's Record tab: "Copy numbers" copies the snapshot as text.
static func _test_copy_numbers(t: Node) -> void:
	var panel := DevPanel.new()
	var frame: Control = t._ui_frame(panel, Vector2(1280, 720), 1.0)
	panel.open()
	panel.show_tab(DevPanel.TABS.find("Record"))
	await t._settle()
	var found := false
	for b in panel.find_children("*", "Button", true, false):
		found = found or (b as Button).text == "Copy numbers"
	var text := panel.copy_numbers()
	var s: Dictionary = PerfCounters.snapshot()
	t.check(found and "Frame\n" in text and "Game costs\n" in text and ("objects %s" % PerfOverlay.fmt(s["objects"], "int")).get_slice(" ", 0) in text and "Copied" in panel.perf_label.text,
		"perf: Record > Copy numbers puts every section of the snapshot on the clipboard as text (%s)" % panel.perf_label.text)
	frame.queue_free()


# --- cost ---------------------------------------------------------------------------

## The overlay's own work a frame (ms), full and compact, over `frames` frames of 1/60 s
## with a busy HUD: the text four times a second and the readout's place every frame.
## Used by the test and by the bench (scripts/bench.sh: perf_overlay_ms).
static func overlay_cost(host: Node, frames: int = 600) -> Dictionary:
	var hud := Hud.new()
	var frame := Control.new()
	frame.size = Vector2(1280, 720)
	host.add_child(frame)
	frame.add_child(hud)
	hud.theme = UiTheme.build(1.0)
	hud.set_ui_scale(1.0)
	hud.show_banner("Round 3  ·  Your turn, Mara", true)
	var o := PerfOverlay.new()
	o.hud = hud
	host.add_child(o)
	var out := {}
	for m in [PerfOverlay.FULL, PerfOverlay.COMPACT]:
		o.set_mode(m)
		for i in 30:   # warm up: fonts shaped, layout settled
			o._process(1.0 / 60.0)
		var t0 := Time.get_ticks_usec()
		for i in frames:
			o._process(1.0 / 60.0)
		out["full" if m == PerfOverlay.FULL else "compact"] = (Time.get_ticks_usec() - t0) / 1000.0 / frames
	o.free()
	frame.free()
	return out


static func _test_cost(t: Node) -> void:
	var c := overlay_cost(t)
	print("perf overlay cost: full %.4f ms/frame, compact %.4f ms/frame" % [c["full"], c["compact"]])
	t.check(c["full"] <= 0.3 and c["compact"] <= 0.05, "perf: the overlay costs at most 0.3 ms a frame full and 0.05 ms compact (%.4f, %.4f)" % [c["full"], c["compact"]])
