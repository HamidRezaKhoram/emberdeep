class_name SoundTests
extends RefCounted
## Tests for sound (roadmap 0.7.0 T5; docs/ASSETS.md): every sound name AudioDirector can
## play maps to a file or is a documented optional one; the manifest (audio/STANDINS.json)
## lists every audio file with an allowed licence and the right levels; no sound clips; the
## credits name every stand-in's source; menu sounds fire on focus, press and screens; the
## UI bus and its volume; pitch jitter; the turn cue for your own hero; log sounds.
## Run from test_main.gd: SoundTests.run(self).

const SFX := "res://audio/sfx/"


static func run(t: Node) -> void:
	_test_names_have_files(t)
	_test_event_names_are_known(t)
	_test_manifest(t)
	_test_levels(t)
	_test_credits(t)
	_test_buses_and_volumes(t)
	_test_jitter(t)
	_test_turn_cue_and_log(t)
	await _test_ui_sounds(t)


static func _test_names_have_files(t: Node) -> void:
	var lib := AssetLibrary.new(AudioDirector.AUDIO_DIR, true)
	var missing: Array = []
	for n in AudioDirector.sound_names():
		if lib.sounds("sfx/" + n).is_empty() and not n in AudioDirector.OPTIONAL:
			missing.append(n)
	t.check(missing.is_empty(), "sound: every name AudioDirector plays has a file or is listed as optional (missing %s)" % str(missing))
	var stray: Array = AudioDirector.OPTIONAL.filter(func(n): return not n in AudioDirector.sound_names())
	t.check(stray.is_empty(), "sound: every optional name is a known name %s" % str(stray))
	# every generated or stand-in sfx file belongs to a known name (no orphans after a rename)
	var known := AudioDirector.sound_names()
	var orphans: Array = []
	for f in DirAccess.get_files_at(SFX):
		if f.get_extension() in AssetLibrary.SOUND_EXTENSIONS and not _base(f.get_basename()) in known:
			orphans.append(f)
	t.check(orphans.is_empty(), "sound: every file in sfx/ is a name AudioDirector knows %s" % str(orphans))
	for top in ["step", "turn_start", "dice_roll", "attack_hit", "monster_hit", "monster_miss", "door_open", "woke"]:
		t.check(lib.sounds("sfx/" + top).size() >= 2 or top == "turn_start", "sound: %s, one of the most heard, has variants (%d)" % [top, lib.sounds("sfx/" + top).size()])


static func _base(stem: String) -> String:
	var i := stem.rfind("_")
	if i > 0 and stem.substr(i + 1).is_valid_int() and int(stem.substr(i + 1)) >= 2:
		return stem.left(i)
	return stem


## A sample of every event type sound_for() knows; every name it gives is known.
static func _test_event_names_are_known(t: Node) -> void:
	var samples: Array = [
		{"type": "moved", "actor": "h1"}, {"type": "ranged_attack", "with": "fire bolt", "hit": true, "crit": false, "spell": true},
		{"type": "save", "with": "sacred_flame", "success": false}, {"type": "level_up", "level": 3},
		{"type": "feature_back", "feature": "action_surge"},
		{"type": "attack", "hit": false, "crit": false, "natural": 1}, {"type": "attack", "hit": true, "crit": true, "natural": 20},
		{"type": "attack", "hit": true, "crit": false, "attacker_key": "goblin"}, {"type": "monster_die", "key": "goblin"},
		{"type": "death_save", "success": true}, {"type": "healed", "item_id": "potion_of_healing"}, {"type": "turn_start"},
		{"type": "trap_triggered", "trap": "hidden_pit"}]
	for type in ["opportunity_attack", "second_wind", "second_wind_back", "disengage", "action_surge", "dash", "steady_aim",
			"divine_spark", "uncanny_dodge", "door_open", "door_blocked", "combat_start", "combat_end", "hero_down", "hero_die",
			"check_success", "check_fail", "pickup", "woke", "lost_track", "stabilized", "revived", "secret_revealed",
			"short_rest", "door_locked", "lock_picked", "door_forced", "trap_found", "trap_disarmed", "secret_found", "search", "descend"]:
		samples.append({"type": type})
	var known := AudioDirector.sound_names()
	var unknown: Array = []
	for ev in samples:
		for by_hero in [true, false]:
			var names := AudioDirector.sound_for(ev, by_hero)
			names.append_array(AudioDirector.launch_sound_for(ev))
			# the generic (last) name of each list must be known; the specific ones match a pattern
			if not names.is_empty() and not names[names.size() - 1] in known:
				unknown.append(names[names.size() - 1])
	t.check(unknown.is_empty(), "sound: every event's generic sound is in sound_names() %s" % str(unknown))
	t.check(AudioDirector.sound_patterns().size() >= 10 and "monster_hit_<key>" in AudioDirector.sound_patterns(), "sound: the per-creature, per-weapon names are listed as patterns")
	var sorted_names := known.duplicate()
	sorted_names.sort()
	t.check(sorted_names == known, "sound: sound_names() is sorted (the gallery lists it as is)")


static func _test_manifest(t: Node) -> void:
	var m := SoundManifest.open()
	t.check(not m.files.is_empty() and m.sources.has("generated"), "manifest: audio/STANDINS.json reads, with the generated source")
	var unlisted: Array = []
	var bad_licence: Array = []
	var bad_status: Array = []
	var changed: Array = []
	for rel in m.audio_files():
		if not m.files.has(rel):
			unlisted.append(rel)
			continue
		var e: Dictionary = m.files[rel]
		if not str(e.get("license", "")) in SoundManifest.LICENSES:
			bad_licence.append(rel)
		if not str(e.get("status", "")) in SoundManifest.STATUSES or not m.sources.has(str(e.get("source", ""))):
			bad_status.append(rel)
		if m.status_of(rel) != str(e.get("status")):
			changed.append(rel)
	t.check(unlisted.is_empty(), "manifest: lists every audio file (run scripts/make-placeholders.py after adding one) %s" % str(unlisted))
	t.check(bad_licence.is_empty(), "manifest: every file's licence is CC0, CC-BY, OFL or own %s" % str(bad_licence))
	t.check(bad_status.is_empty(), "manifest: every entry has a known status and source %s" % str(bad_status))
	t.check(changed.is_empty(), "manifest: every generated or stand-in file still has the bytes recorded (else run make-placeholders.py) %s" % str(changed))
	var stale: Array = m.files.keys().filter(func(rel): return not FileAccess.file_exists(m.root + str(rel)))
	t.check(stale.is_empty(), "manifest: no entry for a file that is gone %s" % str(stale))
	for rel in m.files:
		var e: Dictionary = m.files[rel]
		if e.get("status") == "standin":
			var src: Dictionary = m.sources.get(str(e.get("source")), {})
			t.check(str(src.get("url", "")).begins_with("https://") and str(src.get("author", "")) != "" and str(e.get("original", "")) != "",
				"manifest: stand-in %s records its source page, author and original file" % rel)
			t.check(not "NC" in str(e.get("license")) and not "SA" in str(e.get("license")), "manifest: stand-in %s is never NC or SA" % rel)
	var step := m.sound("step")
	t.check(step["status"] in ["generated", "standin", "owner"] and step["files"].size() >= 2, "manifest: the gallery's view of a sound: its variants and status (%s)" % str(step))
	t.check(m.sound("no_such_sound")["status"] == "missing", "manifest: a name with no file is missing")
	# the owner's file: bytes that differ from the entry make it theirs
	var tmp := "user://test_manifest/"
	DirAccess.make_dir_recursive_absolute(tmp + "sfx")
	var f := FileAccess.open(tmp + "sfx/x.wav", FileAccess.WRITE)
	f.store_string("RIFF fake")
	f.close()
	var fake := FileAccess.open(tmp + "STANDINS.json", FileAccess.WRITE)
	fake.store_string(JSON.stringify({"sources": {"generated": {}}, "files": {"sfx/x.wav": {"status": "generated", "source": "generated", "license": "own", "sha256": "0"}}}))
	fake.close()
	var mm := SoundManifest.open(tmp + "STANDINS.json")
	t.check(mm.status_of("sfx/x.wav") == "owner" and mm.sound("x")["files"][0]["license"] == "own", "manifest: a file saved over a generated one counts as the owner's")
	t.check(mm.status_of("sfx/y.wav") == "missing", "manifest: no file, missing")


## No sound clips, and the effects sit in one loudness band (scripts/audio_levels.py).
static func _test_levels(t: Node) -> void:
	var m := SoundManifest.open()
	var clipping: Array = []
	var off_band: Array = []
	var off_record: Array = []
	for f in DirAccess.get_files_at(SFX):
		var rel := "sfx/" + f
		var e: Dictionary = m.files.get(rel, {})
		if f.get_extension() == "wav":
			var lv := wav_levels(SFX + f)
			if lv.is_empty():
				continue
			if lv[0] > -0.95:
				clipping.append("%s %.1f dB" % [f, lv[0]])
			if lv[1] < -34.0 or lv[1] > -10.0:
				off_band.append("%s %.1f dB" % [f, lv[1]])
			if e.has("peak_db") and (absf(lv[0] - float(e["peak_db"])) > 0.3 or absf(lv[1] - float(e["loudness_db"])) > 0.3):
				off_record.append("%s %s vs %s" % [f, lv, [e["peak_db"], e["loudness_db"]]])
		elif f.get_extension() == "ogg" and e.get("status") == "standin":
			if float(e.get("peak_db", 0.0)) > -1.0:
				clipping.append("%s %s dB (recorded)" % [f, e.get("peak_db")])
	t.check(clipping.is_empty(), "levels: no sound effect peaks above -1 dBFS (no clipping) %s" % str(clipping))
	t.check(off_band.is_empty(), "levels: every sound effect's loudness is between -34 and -10 dB %s" % str(off_band))
	t.check(off_record.is_empty(), "levels: the manifest's peak and loudness match the files %s" % str(off_record))
	var hover := wav_levels(SFX + "ui_hover.wav")
	var hit := wav_levels(SFX + "attack_hit.wav")
	t.check(not hover.is_empty() and not hit.is_empty() and hover[1] < hit[1] - 4.0, "levels: a hover is quieter than a blow (%s vs %s)" % [hover, hit])


## [peak dB, loudness dB] of a 16-bit WAV (loudness: the loudest 50 ms window's RMS); [] if unreadable.
static func wav_levels(path: String) -> Array:
	var s := AudioStreamWAV.load_from_buffer(FileAccess.get_file_as_bytes(path))
	if s == null or s.format != AudioStreamWAV.FORMAT_16_BITS:
		return []
	var d := s.data
	var n := d.size() / 2
	var sq := PackedFloat64Array()
	sq.resize(n + 1)
	var peak := 0.0
	var acc := 0.0
	for i in n:
		var v := d.decode_s16(i * 2) / 32768.0
		peak = maxf(peak, absf(v))
		acc += v * v
		sq[i + 1] = acc
	var win := maxi(1, int(0.05 * s.mix_rate))
	var hop := maxi(1, win / 5)
	var best := sq[mini(win, n)] / mini(win, n)
	var i := hop
	while i + win <= n:
		best = maxf(best, (sq[i + win] - sq[i]) / win)
		i += hop
	return [linear_to_db(maxf(peak, 1e-9)), linear_to_db(sqrt(maxf(best, 1e-18)))]


## Every stand-in's source is credited (author and title) in CREDITS.md and credits.json;
## every CC-BY file's author too.
static func _test_credits(t: Node) -> void:
	var m := SoundManifest.open()
	var md := FileAccess.get_file_as_string(ProjectSettings.globalize_path("res://").path_join("..").path_join("CREDITS.md").simplify_path())
	var screen := ""
	for e in CreditsScreen.entries():
		screen += str(e[1]) + "\n"
	var needed := {}
	for rel in m.files:
		var e: Dictionary = m.files[rel]
		var src: Dictionary = m.sources.get(str(e.get("source")), {})
		if e.get("status") == "standin" or str(e.get("license")).begins_with("CC-BY"):
			needed[str(src.get("title", e.get("source")))] = str(e.get("author", src.get("author", "")))
	for title in needed:
		t.check(title in md and needed[title] in md, "credits: CREDITS.md names the stand-in source %s by %s" % [title, needed[title]])
		t.check(title in screen and needed[title] in screen, "credits: the Credits screen names the stand-in source %s by %s" % [title, needed[title]])
	t.check(md.contains("STANDINS.json") or needed.is_empty(), "credits: CREDITS.md points to the sound manifest")
	t.check("make-placeholders.py" in md, "credits: CREDITS.md says the generated sounds are stand-ins")


static func _test_buses_and_volumes(t: Node) -> void:
	AudioDirector.ensure_buses()
	for bus in ["Music", "SFX", "Ambience", "UI"]:
		t.check(AudioServer.get_bus_index(bus) >= 0, "buses: the %s bus exists" % bus)
	t.check(Settings.DEFAULTS["audio"].has("ui") and Settings.DEFAULTS["audio"].keys().size() == AudioDirector.VOLUME_KEYS.size(), "volumes: a default for every bus, the UI bus's included")
	t.check(["ui", "Menu sounds"] in SettingsScreen.VOLUMES, "volumes: Settings > Sound has a Menu sounds slider")
	var d := AudioDirector.new()
	var cfg := ConfigFile.new()
	cfg.set_value("audio", "ui", 0.5)
	cfg.set_value("audio", "sfx", 0.25)
	d.apply_volumes(cfg)
	t.check(is_equal_approx(AudioServer.get_bus_volume_db(AudioServer.get_bus_index("UI")), linear_to_db(0.5)), "volumes: the Menu sounds volume sets the UI bus")
	t.check(is_equal_approx(AudioServer.get_bus_volume_db(AudioServer.get_bus_index("SFX")), linear_to_db(0.25)), "volumes: the Sound effects volume sets the SFX bus")
	d.apply_volumes(ConfigFile.new())
	t.check(is_equal_approx(AudioServer.get_bus_volume_db(AudioServer.get_bus_index("UI")), linear_to_db(float(Settings.DEFAULTS["audio"]["ui"]))), "volumes: a missing key uses the default")
	d.free()


static func _test_jitter(t: Node) -> void:
	t.check(AudioDirector.pitch_jitter("step") > 0.05 and AudioDirector.pitch_jitter("turn_start") == 0.0 and AudioDirector.pitch_jitter("your_turn") == 0.0,
		"jitter: steps wander, the turn cues hold their pitch")
	var over: Array = AudioDirector.JITTER.keys().filter(func(k): return AudioDirector.pitch_jitter(k) > 0.1)
	t.check(over.is_empty() and AudioDirector.DEFAULT_JITTER <= 0.05, "jitter: never more than a tenth %s" % str(over))


static func _test_turn_cue_and_log(t: Node) -> void:
	t.check(AudioDirector.log_sound_for({"kind": "gm", "text": "The door groans."}) == ["gm_speak"], "log: the GM's words sound the quill")
	t.check(AudioDirector.log_sound_for({"kind": "system", "text": "Ann has already used their action this turn."}) == ["ui_error"], "log: a refusal sounds ui_error")
	t.check(AudioDirector.log_sound_for({"kind": "system", "text": "Bo can't reach the goblin from here."}) == ["ui_error"], "log: can't reach sounds ui_error")
	t.check(AudioDirector.log_sound_for({"kind": "system", "text": "Cy the Rogue joins the party."}) == ["ui_ping"], "log: a friend joining pings")
	t.check(AudioDirector.log_sound_for({"kind": "system", "text": "[debug] spawned 2 goblin"}).is_empty(), "log: debug lines are quiet")
	t.check(AudioDirector.log_sound_for({"kind": "combat", "text": "Ann hits."}).is_empty(), "log: combat lines leave it to the events")


static func _test_ui_sounds(t: Node) -> void:
	GameState.new_game(7, ["Ann", "Bo"], 1)
	var d := AudioDirector.new()
	t.add_child(d)
	var ids: Array = GameState.player_order
	d.on_played({"type": "turn_start", "actor": ids[0]})
	t.check(d.played.back() == "your_turn", "turn cue: your own hero's turn plays your_turn (%s)" % str(d.played))
	var p: Dictionary = GameState.players[ids[1]]
	var was := int(p["owner"])
	p["owner"] = 99   # a friend's hero (test only: no intent changes ownership)
	d.on_played({"type": "turn_start", "actor": ids[1]})
	p["owner"] = was
	t.check(d.played.back() == "turn_start", "turn cue: a friend's hero plays the quieter turn_start")
	# pitch jitter stays in its bounds and varies
	var pitches := {}
	for i in 12:
		d.play_sfx(["step"] as Array[String])
		var v: AudioStreamPlayer = d._voices[(d._next_voice - 1 + d._voices.size()) % d._voices.size()]
		pitches[snappedf(v.pitch_scale, 0.001)] = true
		t.check(absf(v.pitch_scale - 1.0) <= AudioDirector.pitch_jitter("step") + 1e-6, "jitter: a step's pitch stays within its jitter")
	t.check(pitches.size() > 3, "jitter: twelve steps are not all the same pitch (%d)" % pitches.size())
	var ui := d.ui
	t.check(ui != null and ui.get_parent() == d and ui._voices[0].bus == "UI", "menu sounds: a UiSounds child on the UI bus")
	var frame := Control.new()
	frame.size = Vector2(1280, 720)
	t.add_child(frame)
	var b := Button.new()
	b.text = "Play"
	frame.add_child(b)
	var primary := Button.new()
	primary.text = "Start the delve"
	primary.theme_type_variation = "Primary"
	frame.add_child(primary)
	var back := Button.new()
	back.text = "Back"
	frame.add_child(back)
	var check := CheckBox.new()
	check.text = "Reduce motion"
	frame.add_child(check)
	var silent := Button.new()
	silent.set_meta("ui_sound", "")
	frame.add_child(silent)
	await t.get_tree().process_frame
	ui._quiet_until = 0
	ui._last_ms.clear()
	b.grab_focus()
	t.check(ui.played.back() == "ui_hover", "menu sounds: focus (keyboard or pad) plays ui_hover (%s)" % str(ui.played))
	b.pressed.emit()
	t.check(ui.played.back() == "ui_click", "menu sounds: a press plays ui_click")
	primary.pressed.emit()
	t.check(ui.played.back() == "ui_confirm", "menu sounds: a Primary button plays ui_confirm")
	back.pressed.emit()
	t.check(ui.played.back() == "ui_back", "menu sounds: Back plays ui_back")
	check.button_pressed = true
	t.check(ui.played.back() == "ui_click", "menu sounds: a check box plays ui_toggle, else ui_click")
	var n := ui.played.size()
	silent.pressed.emit()
	t.check(ui.played.size() == n, "menu sounds: meta ui_sound \"\" keeps a control silent")
	ui._last_ms.clear()
	b.mouse_entered.emit()
	var hovers := ui.played.size()
	b.mouse_entered.emit()
	t.check(ui.played.size() == hovers, "menu sounds: hovers closer than %d ms are dropped" % UiSounds.HOVER_GAP_MS)
	b.disabled = true
	ui._last_ms.clear()
	n = ui.played.size()
	b.mouse_entered.emit()
	t.check(ui.played.size() == n, "menu sounds: a disabled button is quiet")
	# a real screen opening and closing, and its Back button
	var cfg := Settings.load_config("user://test_sound_missing.cfg")
	var settings := SettingsScreen.new(cfg)
	frame.add_child(settings)
	await t.get_tree().process_frame
	n = ui.played.size()
	t.check(not "ui_close" in ui.played.slice(n - 3), "menu sounds: a screen built hidden makes no sound")
	settings.open(false)
	await t.get_tree().process_frame
	t.check("ui_open" in ui.played.slice(n), "menu sounds: a screen opening plays ui_open (%s)" % str(ui.played.slice(n)))
	t.check(UiSounds.names_for(settings.back_button, "press")[0] == "ui_back", "menu sounds: the Settings screen's Back button plays ui_back")
	n = ui.played.size()
	settings.close()
	t.check("ui_close" in ui.played.slice(n), "menu sounds: a screen closing plays ui_close")
	frame.visible = false
	n = ui.played.size()
	frame.visible = true
	t.check(not "ui_open" in ui.played.slice(n), "menu sounds: a hidden screen stays quiet when its parent shows")
	var hud := Hud.new()
	var pause := PauseMenu.new()
	t.check(not UiSounds.is_panel(hud) and UiSounds.is_panel(pause), "menu sounds: the HUD is no panel; the pause menu is")
	hud.free()
	pause.free()
	# a slider moved by code is quiet; one the player moves (focused) ticks
	var slider: HSlider = settings.volume_sliders["ui"]
	n = ui.played.size()
	slider.value = 0.3
	t.check(ui.played.size() == n, "menu sounds: a slider set by code is quiet")
	t.check(UiSounds.names_for(slider, "slide") == (["ui_slide", "ui_hover"] as Array[String]), "menu sounds: a slider ticks ui_slide, else ui_hover")
	frame.queue_free()
	d.queue_free()
	await t.get_tree().process_frame
