class_name KeywordTests
extends RefCounted
## Tests for game words in tooltips and the two tooltip sizes (ROADMAP 0.9.0 T3;
## scripts/ui/keywords.gd, data/rules/glossary.json, scripts/ui/map_tooltip.gd): the
## glossary loads, the roadmap's words and every condition are keywords, every [[Name]] in a
## rule resolves, colours read on the panel, matching is whole-word and longest-first, every
## keyword in any tooltip of a sweep over real fights resolves to a glossary or condition
## entry, the short tooltip puts the number first and the long one adds the rules, and the
## "more" key is bound. Run from test_main.gd: await KeywordTests.run(self).

const FAR := CombatTests.FAR
const ROADMAP_WORDS := ["Bloodied", "Prone", "Advantage", "Disadvantage", "Cover", "Concentration", "Heroic Inspiration",
	"Opportunity Attack", "Reaction", "Bonus Action", "Saving Throw"]


static func run(t: Node) -> void:
	Keywords.reload()
	_test_glossary(t)
	_test_matching(t)
	_test_tooltip_sweep(t)
	_test_two_sizes(t)
	await _test_tooltip_control(t)


static func _test_glossary(t: Node) -> void:
	t.check(Keywords.errors.is_empty(), "the glossary and the conditions load as keywords without problems (%s)" % str(Keywords.errors))
	var missing: Array = []
	for w in ROADMAP_WORDS:
		if Keywords.lookup(w).is_empty():
			missing.append(w)
	for id in GameData.conditions:
		var e := Keywords.lookup(GameData.conditions[id].name)
		if e.is_empty() or e["kind"] != "condition" or str(e["rule"]) != GameData.conditions[id].rule:
			missing.append(id)
	t.check(missing.is_empty(), "keywords: the roadmap's words and every condition in conditions.json are keywords, conditions with their own rule (%s)" % str(missing))
	var bad_refs: Array = []
	var bad_colour: Array = []
	var empty: Array = []
	for id in Keywords.ids():
		var e := Keywords.entry(id)
		if str(e["rule"]).strip_edges() == "" or str(e["short"]).strip_edges() == "":
			empty.append(id)
		for r in Keywords.refs(str(e["rule"])):
			var target := Keywords.lookup(str(r))
			if target.is_empty():
				target = Keywords.lookup(str(r).trim_suffix("s"))
			if target.is_empty():
				bad_refs.append("%s -> %s" % [id, r])
		if Keywords.contrast(Keywords.color(id), Keywords.PANEL) < 4.5:
			bad_colour.append(id)
	t.check(empty.is_empty(), "keywords: every entry has a short line and a rule (%s)" % str(empty))
	t.check(bad_refs.is_empty(), "keywords: every [[Name]] in a rule names a keyword (%s)" % str(bad_refs))
	t.check(bad_colour.is_empty(), "keywords: every keyword colour reads at 4.5:1 or more on the tooltip panel (%s)" % str(bad_colour))
	t.check(Keywords.contrast(Keywords.PANEL, UiTheme.build(1.0).get_stylebox("panel", "HintPanel").bg_color) < 1.05,
		"keywords: the panel colour checked against is the tooltip's own")
	var text := FileAccess.get_file_as_string(Keywords.GLOSSARY_PATH)
	t.check("SRD 5.2.1" in text and "CC-BY-4.0" in text and not "D&D" in text, "glossary: credits the SRD 5.2.1 (CC-BY-4.0), no trademark")
	var credits := FileAccess.get_file_as_string("res://data/credits.json")
	t.check("glossary" in credits.to_lower(), "data/credits.json names the glossary's source")


static func _test_matching(t: Node) -> void:
	var found := Keywords.find("Use your Bonus Action; Prone, then Advantage. An action in a sentence.")
	var ids := found.map(func(k): return k["id"])
	t.check(ids == ["bonus_action", "prone", "advantage"], "keywords: whole words, longest first, case as written (%s)" % str(ids))
	t.check(Keywords.find("Proneness Advantageous").is_empty(), "keywords: no match inside a longer word")
	var mk := Keywords.markup("Bloodied [x]")
	t.check("[u]Bloodied[/u]" in mk and "[lb]x]" in mk and "[color=#" in mk, "keywords: markup colours and underlines a keyword and escapes brackets (%s)" % mk)
	var rules := Keywords.rules("Prone and Prone again, with Advantage")
	t.check(rules.size() == 2 and rules[0].begins_with("Prone: ") and not "[[" in rules[1], "keywords: rules() gives each keyword's rule once, without [[ ]] (%s)" % str(rules))


## Every keyword in a tooltip resolves: the short and long tooltips over every square near
## the party in real seeded fights (conditions on both sides), and the odds' reasons.
static func _test_tooltip_sweep(t: Node) -> void:
	var unresolved := {}
	var untagged := {}
	var texts := 0
	var used := {}
	var names := []
	for id in GameData.conditions:
		names.append(GameData.conditions[id].name)
	for seed_value in [4242, 77]:
		GameState.new_game(seed_value, ["Ann", "Bo", "Cy"], 1, [{"class": "fighter"}, {"class": "wizard"}, {"class": "rogue"}], "")
		GameState.debug_enabled = true
		var me: String = GameState.player_order[0]
		GameState.handle_intent(1, {"type": "debug", "op": "spawn", "actor": me, "key": "goblin", "count": 2})
		GameState.handle_intent(1, {"type": "debug", "op": "spawn", "actor": me, "key": "skeleton", "count": 1})
		for cid in ["prone", "poisoned"]:
			GameState.handle_intent(1, {"type": "debug", "op": "condition", "actor": me, "target": me, "id": cid, "on": true, "until": "rounds", "rounds": 3})
		for cid in ["paralyzed", "frightened", "restrained"]:
			GameState.handle_intent(1, {"type": "debug", "op": "condition", "actor": me, "creature": true, "id": cid, "on": true})
		var mc := MouseController.new()
		var origin: Vector2i = GameState.players[me]["pos"]
		for x in range(-6, 7):
			for y in range(-6, 7):
				var tile := origin + Vector2i(x, y)
				for text in [MapTooltip.short_text(mc, me, tile), MapTooltip.long_text(mc, me, tile)]:
					if text == "":
						continue
					texts += 1
					for k in Keywords.find(text):
						used[k["id"]] = true
						var e := Keywords.entry(str(k["id"]))
						if e.is_empty() or str(e["rule"]) == "":
							unresolved[k["form"]] = true
					for n in names:
						if n in text and not Keywords.find(text).any(func(k): return k["form"] == n):
							untagged[n] = true
		GameState.debug_enabled = false
	t.check(texts > 100 and used.size() >= 6, "keywords: a sweep over real fights reads %d tooltips with %d different keywords (%s)" % [texts, used.size(), str(used.keys().slice(0, 12))])
	t.check(unresolved.is_empty(), "keywords: every keyword in a tooltip resolves to a glossary or condition entry (%s)" % str(unresolved.keys()))
	t.check(untagged.is_empty(), "keywords: every condition named in a tooltip is a keyword (%s)" % str(untagged.keys()))


static func _test_two_sizes(t: Node) -> void:
	CombatTests._arena(["fighter", "rogue"])
	var f := CombatTests._hero(0)
	var g := CombatTests._creature("goblin", Vector2i(3, 12), true, 7)
	GameState.monsters[g]["max_hp"] = 20
	CombatTests._fight(f["id"])
	Conditions.apply(GameState, GameState.monsters[g], "prone", {"id": f["id"], "name": f["name"]})
	for x in range(-2, 42):
		for y in range(-2, 17):
			GameState.dungeon.revealed[FAR + Vector2i(x, y)] = true
	var mc := MouseController.new()
	var tile: Vector2i = GameState.monsters[g]["pos"]
	var short := MapTooltip.short_text(mc, f["id"], tile)
	var long := MapTooltip.long_text(mc, f["id"], tile)
	var lines := short.split("\n")
	t.check(lines[0].begins_with("Goblin") and "Bloodied" in lines[0] and "Prone" in lines[0], "short tooltip: the name, Bloodied and its conditions first (%s)" % lines[0])
	t.check(short.contains("Next: ") and short.contains("Click: attack  ·  ") and short.contains("% to hit"), "short tooltip: its intent, then the click with the to-hit number (%s)" % short.replace("\n", " | "))
	t.check(lines[-1].ends_with(": more") and lines.size() <= 5, "short tooltip: at most five lines, the last names the more key (%d)" % lines.size())
	var click := ""
	for l in lines:
		if l.begins_with("Click"):
			click = l
	t.check(click.find("%") < 24, "short tooltip: the number that matters comes first on the click line (%s)" % click)
	t.check(long.length() > short.length() and "Rules:" in long and "Prone: " in long and "Bloodied: " in long and long.count(Keywords.entry("prone")["rule"]) == 1 and "Its next turn: " in long,
		"long tooltip: everything describe() says, its next turn and each keyword's rule")
	t.check(InputBindings.bindings.get("tooltip_more", []).has("key:Alt") and InputBindings.bindings.get("tooltip_more", []).has("joy_button:y"),
		"the long tooltip is held on Alt and pad Y (bindings.json tooltip_more)")
	t.check(InputBindings.conflict("tooltip_more", "joy_button:y") == "" and InputBindings.conflict("tooltip_more", "key:Alt") == "",
		"tooltip_more shares pad Y only with talk (it talks only while no tooltip shows)")


## The control: keywords drawn coloured, the plain words unchanged, no text under 12 px at 1.0.
static func _test_tooltip_control(t: Node) -> void:
	var tip := MapTooltip.new()
	tip.theme = UiTheme.build(1.0)
	t.add_child(tip)
	tip.show_at(Vector2(100, 100), "Goblin  ·  Bloodied  ·  Prone\nClick: attack  ·  55 % to hit\nAlt: more")
	await t.get_tree().process_frame
	t.check(tip.visible and tip.text_label.get_parsed_text().replace("\n", "|") == tip.plain.replace("\n", "|"), "tooltip: the words shown are the plain words (%s)" % tip.text_label.get_parsed_text())
	t.check("[u]Bloodied[/u]" in tip.text_label.text and "[u]Prone[/u]" in tip.text_label.text, "tooltip: Bloodied and Prone drawn as keywords")
	t.check(tip.text_label.get_theme_font_size("normal_font_size") >= 12 and tip.size.x > 100 and tip.size.y > 30, "tooltip: 12 px or more and sized to its words (%s)" % str(tip.size))
	tip.queue_free()
