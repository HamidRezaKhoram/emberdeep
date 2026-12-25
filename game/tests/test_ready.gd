class_name ReadyTests
extends RefCounted
## Tests for "ready to hand out" (docs/ROADMAP.md G9): the Credits screen says what
## docs/LEGAL.md requires and matches the docs, the long-session memory caps hold, and
## the soak bot's switches. Run from test_main.gd: await ReadyTests.run(self).

const DOCS := ["docs/LEGAL.md", "CREDITS.md", "README.md"]
const UI_SIZES := [Vector2(1280, 720), Vector2(1706, 720), Vector2(1280, 1024), Vector2(1600, 900)]
const UI_SCALES := [0.75, 1.0, 1.5, 2.0]


static func run(t: Node) -> void:
	_test_credits_text(t)
	_test_credits_match_docs(t)
	await _test_credits_screen(t)
	_test_log_caps(t)
	_test_soak_switches(t)


## The repository's own file (tests run from source), "" if it can't be read.
static func _repo_file(rel: String) -> String:
	var path := ProjectSettings.globalize_path("res://").path_join("..").path_join(rel).simplify_path()
	var f := FileAccess.open(path, FileAccess.READ)
	return f.get_as_text() if f else ""


## Markdown to plain words: quote marks, emphasis and line breaks gone, spaces single.
static func _flat(md: String) -> String:
	var out := PackedStringArray()
	for line in md.split("\n"):
		out.append(line.trim_prefix(">").strip_edges())
	var s := " ".join(out).replace("*", "").replace("`", "")
	while "  " in s:
		s = s.replace("  ", " ")
	return s


static func _credits() -> String:
	var lines := PackedStringArray()
	for e in CreditsScreen.entries():
		lines.append(e[1])
	return "\n".join(lines)


static func _test_credits_text(t: Node) -> void:
	var data := CreditsScreen._read_json(CreditsScreen.DATA)
	var text := _credits()
	var srd := str(data.get("srd_attribution", ""))
	t.check(srd.begins_with("This work includes material from the System Reference Document 5.2.1 (\"SRD 5.2.1\") by Wizards of the Coast LLC")
		and srd.ends_with("https://creativecommons.org/licenses/by/4.0/legalcode."), "credits: the SRD 5.2.1 attribution statement, whole")
	t.check(srd in text, "credits: the screen shows the SRD 5.2.1 attribution")
	t.check("Emberdeep is not affiliated with or endorsed by Wizards of the Coast." in text, "credits: not affiliated with or endorsed by Wizards of the Coast")
	t.check("IM FELL English" in text and "Igino Marini" in text and "SIL Open Font License 1.1" in text, "credits: the IM FELL fonts, their author and the OFL")
	t.check("Open Sans" in text, "credits: Godot's built-in font (Open Sans, OFL) is named")
	for guide in ["The Lazy GM's Resource Document", "Dungeon World", "Fate Core System", "Blades in the Dark", "Ironsworn", "Cairn"]:
		t.check(guide in text, "credits: the open GM guide %s" % guide)
	# every world, and every public-domain work it borrows from
	for id in GameData.settings:
		var w: WorldSetting = GameData.settings[id]
		t.check(w.name in text, "credits: the world %s" % w.name)
	var raw := CreditsScreen._read_json(GameData.SETTINGS_DIR + "hollow_hill.json")
	for s in raw.get("sources", []):
		t.check(str(s["title"]) in text and str(s["author"]) in text, "credits: hollow_hill's source %s" % s["title"])
	# Godot: its MIT notice word for word, the FreeType credit, every component
	var godot := Engine.get_license_text().strip_edges()
	t.check(godot.length() > 900 and "Copyright (c) 2014-present Godot Engine contributors" in godot, "credits: the engine reports its license text")
	t.check("This game uses Godot Engine, available under the following license:\n" + godot in text, "credits: Godot's notice, as 'Complying with licenses' gives it")
	t.check("Portions of this software are copyright © " in text and "The FreeType Project (www.freetype.org). All rights reserved." in text, "credits: the FreeType credit its license (FTL) asks for")
	var missing: Array = []
	for c in Engine.get_copyright_info():
		if str(c["name"]) != "Godot Engine" and not str(c["name"]) + "  ·  © " in text:
			missing.append(c["name"])
	t.check(missing.is_empty() and Engine.get_copyright_info().size() > 50, "credits: every third-party component of the engine is listed %s" % str(missing))
	var licenses := CreditsScreen.license_texts()
	t.check(licenses.size() == Engine.get_license_info().size() and licenses.size() > 10, "credits: the full text of every license (%d)" % licenses.size())
	for bad in WorldSetting.FORBIDDEN:
		t.check(not bad in text.to_lower(), "credits: never the trademark '%s'" % bad)
	var plain := CreditsScreen.plain_text()
	t.check(srd in plain and godot in plain and "--- FTL ---" in plain and "--- Expat ---" in plain, "credits: the packaged licenses.txt has the attribution, Godot's notice and the license texts")


## The credits and the docs say the same: LEGAL.md, CREDITS.md and the README's Legal
## section carry the lines the screen shows (so editing one without the others fails).
static func _test_credits_match_docs(t: Node) -> void:
	var docs := {}
	for rel in DOCS:
		docs[rel] = _flat(_repo_file(rel))
	if str(docs["docs/LEGAL.md"]) == "":
		t.check(true, "credits vs docs: skipped (not run from the repository)")
		return
	var data := CreditsScreen._read_json(CreditsScreen.DATA)
	var srd := str(data["srd_attribution"])
	var wotc := str(data["not_affiliated"])
	t.check(srd in docs["docs/LEGAL.md"], "docs: LEGAL.md has the credits' SRD attribution word for word")
	t.check(srd in docs["README.md"], "docs: the README's Legal section has the credits' SRD attribution word for word")
	t.check(wotc in docs["README.md"] and wotc in docs["docs/LEGAL.md"], "docs: README and LEGAL.md say Emberdeep is not affiliated with or endorsed by Wizards of the Coast")
	for section in data["sections"]:
		for item in section.get("items", []):
			var title := str(item["title"])
			var by := str(item["by"]).get_slice(" of ", 0)
			t.check(title in docs["docs/LEGAL.md"] and by in docs["docs/LEGAL.md"], "docs: LEGAL.md credits %s by %s" % [title, by])
	t.check("IM FELL English" in docs["CREDITS.md"] and "Igino Marini" in docs["CREDITS.md"] and "Open Sans" in docs["CREDITS.md"], "docs: CREDITS.md lists the fonts the credits name")
	# each world's public-domain works, by the title's main words
	for id in GameData.settings:
		var raw := CreditsScreen._read_json(GameData.SETTINGS_DIR + id + ".json")
		for s in raw.get("sources", []):
			var key := str(s["title"]).get_slice("(", 0).get_slice(":", 0).strip_edges().trim_prefix("The ").to_lower()
			for rel in ["docs/LEGAL.md", "CREDITS.md"]:
				t.check(key in str(docs[rel]).to_lower(), "docs: %s names the world source '%s'" % [rel, key])


static func _test_credits_screen(t: Node) -> void:
	InputBindings.apply(null)
	var bad: Array = []
	for size in UI_SIZES:
		for scale in UI_SCALES:
			var screen := CreditsScreen.new()
			var frame: Control = t._ui_frame(screen, size, scale)
			screen.open(false)
			await t._settle()
			var area := Rect2(Vector2.ZERO, size)
			for c in [screen.panel, screen.back_button, screen.licenses_button]:
				if not t._inside(c.get_global_rect(), area):
					bad.append("%s at %sx%s" % [c.name, size, scale])
			if size == UI_SIZES[0] and scale == 1.0:
				t.check(t.get_viewport().gui_get_focus_owner() == screen.back_button, "credits: Back has the focus (keyboard and controller)")
				var max_scroll: float = screen.scroll.get_v_scroll_bar().max_value
				t.check(max_scroll > 2000, "credits: a long, scrollable page (%d px)" % max_scroll)
				Input.action_press("ui_down")
				for i in 10:
					await t.get_tree().process_frame
				Input.action_release("ui_down")
				t.check(screen.scroll.scroll_vertical > 0, "credits: holding down (arrow / d-pad) scrolls")
				t.check(t.get_viewport().gui_get_focus_owner() == screen.back_button, "credits: scrolling doesn't move the focus")
				var ev := InputEventAction.new()
				ev.action = "ui_end"
				ev.pressed = true
				t.get_viewport().push_input(ev)
				await t._settle()
				t.check(screen.scroll.scroll_vertical >= max_scroll - screen.scroll.size.y - 2, "credits: End jumps to the bottom")
				screen._show_licenses()
				await t._settle()
				t.check(screen._licenses_box != null and screen._licenses_box.get_child_count() > 2 * Engine.get_license_info().size(), "credits: Full license texts adds every license")
				t.check(screen.licenses_button.disabled, "credits: the license texts are added once")
				var closed := [false]
				screen.closed.connect(func(): closed[0] = true)
				var back := InputEventAction.new()
				back.action = "ui_cancel"
				back.pressed = true
				t.get_viewport().push_input(back)
				await t._settle()
				t.check(closed[0] and not screen.visible, "credits: Esc / B closes it")
			frame.queue_free()
	t.check(bad.is_empty(), "credits: the screen fits every window size and UI scale %s" % str(bad))
	# reachable: a button on the title and in the pause menu
	var cfg := Settings.load_config("user://test_ui_missing.cfg")
	var title := TitleScreen.new(cfg)
	var got := [0]
	title.credits_requested.connect(func(): got[0] += 1)
	title.credits_button.pressed.emit()
	var pause := PauseMenu.new()
	pause.credits_requested.connect(func(): got[0] += 1)
	pause.credits_button.pressed.emit()
	t.check(got[0] == 2 and title.credits_button.text == "Credits" and pause.credits_button.text == "Credits", "credits: opened from the title and from the pause menu")
	t.check(title.credits_button.get_index() == title.settings_button.get_index() + 1, "credits: the title's Credits button sits under Settings")
	title.free()
	pause.free()


## An hour of play must not grow without end: the narration log keeps its last
## paragraphs, and a client's log keeps the host's cap (both found by scripts/soak.sh).
static func _test_log_caps(t: Node) -> void:
	var nl := NarrationLog.new()
	nl.reduce_motion = true
	nl.size = Vector2(400, 300)
	t.add_child(nl)
	for i in NarrationLog.MAX_PARAGRAPHS + 50:
		nl.add_entry({"kind": "combat", "text": "The goblin hits Ann (%d)." % i})
	var objects := Performance.get_monitor(Performance.OBJECT_COUNT)
	for i in 1500:
		nl.add_entry({"kind": "gm" if i % 3 == 0 else "roll", "text": "Line %d." % i})
	var grew := Performance.get_monitor(Performance.OBJECT_COUNT) - objects
	t.check(nl.get_paragraph_count() <= NarrationLog.MAX_PARAGRAPHS + 3, "narration: keeps at most %d paragraphs (%d)" % [NarrationLog.MAX_PARAGRAPHS, nl.get_paragraph_count()])
	t.check(grew < 100, "narration: 1500 more lines leave the object count flat (+%d)" % grew)
	t.check("Line 1499." in nl.get_parsed_text() and not "(0)." in nl.get_parsed_text(), "narration: the newest lines stay, the oldest go")
	nl.free()
	# a client applying snapshots keeps no more log than the host does
	var cap := GameData.balance.max_log
	GameState.new_game(5, ["Ann"])
	var snap := GameState.to_snapshot(true)
	GameState.apply_snapshot(snap, true)
	var seq := GameState.log_seq   # log numbers keep counting across games
	var first := seq
	for r in 3 * cap / 50 + 2:
		var entries: Array = []
		for i in 50:
			seq += 1
			entries.append({"seq": seq, "kind": "roll", "text": "roll %d" % seq})
		snap["log"] = entries
		snap.erase("map")
		GameState.apply_snapshot(snap)
	t.check(GameState.log_entries.size() == cap and int(GameState.log_entries[-1]["seq"]) == seq, "client log: capped at balance.max_log (%d of %d), newest kept" % [GameState.log_entries.size(), seq - first])
	GameState.new_game(5, ["Ann"])


static func _test_soak_switches(t: Node) -> void:
	t.check(SoakBot.wanted(PackedStringArray(["--host", "--soak=/tmp/x"])), "soak: --soak=DIR turns the soak bot on")
	t.check(not SoakBot.wanted(PackedStringArray(["--host", "--bot=100"])), "soak: off without --soak")
