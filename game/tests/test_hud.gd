class_name HudTests
extends RefCounted
## Tests for the HUD at the edges (ROADMAP 0.9.0 T2; scripts/ui/hud.gd and scripts/ui/hud/):
## the pass criteria (nothing overlaps at four window sizes and five UI scales; the share of
## the window the HUD covers in a fight; no text under 12 px at 1280x720 and 1.0, nor under 9 px
## at 0.75; at most 25 words in the combat picture outside the story page and tooltips; every
## play action in bindings.json on the bar with an icon and a glyph, reachable by mouse, pad and
## key; every refusal reason the rules give, in the dimmed button's words, a table), and the
## parts: duplicates' letters, the story page (chapters, the filter, the fold and its dot),
## hint callouts over their buttons, the pad's walk along the bar, hot-seat and online turns.
## Run from test_main.gd: await HudTests.run(self).

const FAR := CombatTests.FAR
const SIZES := [Vector2(1280, 720), Vector2(1280, 800), Vector2(1600, 900), Vector2(1920, 1080)]
const SCALES := [0.75, 1.0, 1.25, 1.5, 2.0]
const COVER_OPEN := 0.25     # of the window, in a fight at 1280x720 and 1.0, the story page open
const COVER_FOLDED := 0.15   # and folded
const MAX_WORDS := 25


static func run(t: Node) -> void:
	Hooks.reset()
	InputBindings.apply(null)
	Glyphs._set_device("keyboard", "xbox")
	_test_letters(t)
	_test_refusal_table(t)
	_test_bar_covers_bindings(t)
	_test_story_page(t)
	_test_hints_point_at_buttons(t)
	await _test_layout_matrix(t)
	await _test_coverage_and_text(t)
	await _test_in_the_game(t)
	Hooks.reset()


static func _hero(i: int) -> Dictionary:
	return CombatTests._hero(i)


# --- an arena for the HUD: four heroes (a level 5 Wizard with nine spells), eight foes --------

static func _arena() -> void:
	CombatTests._arena(["fighter", "rogue", "cleric", "wizard"])
	SpellShots.make_caster(_hero(3))
	for i in 4:
		_hero(i)["pos"] = FAR + Vector2i(4 + 2 * i, 8)
	for spec in [["goblin", Vector2i(5, 8)], ["goblin", Vector2i(12, 4)], ["goblin", Vector2i(13, 4)], ["bandit", Vector2i(14, 5)],
			["skeleton", Vector2i(15, 6)], ["wolf", Vector2i(16, 7)], ["giant_rat", Vector2i(17, 8)], ["cultist", Vector2i(18, 9)]]:
		CombatTests._creature(spec[0], spec[1])
	CombatTests._fight(_hero(3)["id"])


## The party entries main.gd builds for the HUD (main._on_state_changed), from the rules state.
static func _party(acting: String) -> Array:
	var out: Array = []
	for id in GameState.player_order:
		var h: Dictionary = GameState.players[id]
		out.append({"id": id, "name": h["name"], "title": Character.title(h), "hp": h["hp"], "max_hp": h["max_hp"], "ac": h["ac"],
			"potions": GameState.potion_count(h), "potion_name": "a potion of healing", "hit_dice": int(h.get("hit_dice", -1)), "cond": GameState.hero_condition(h),
			"acting": id == acting, "color": int(h.get("color", 0)), "statuses": StatusIcons.of(h), "mine": true, "token": HeroLooks.token(h),
			"temp_hp": int(h.get("temp_hp", 0)), "inspiration": Inspiration.has(h), "concentrating": StatusIcons.concentrating(h.get("concentration", null)),
			"dying": {"successes": 1, "failures": 1} if GameState.is_dying(h) else {}})
	return out


## A HUD in a frame of `size` at `scale`, filled as main.gd fills it in a fight.
static func _fight_hud(t: Node, size: Vector2, scale: float, acting: int = 3) -> Array:
	var hud := Hud.new()
	var frame: Control = t._ui_frame(hud, size, scale)
	var dcfg := ConfigFile.new()
	dcfg.set_value("ui", "scale", scale)
	var dice := DiceRoller.create(frame, Presenter.new(), dcfg)
	hud.attach_dice(dice)
	var id := str(_hero(acting)["id"])
	GameState.turn_index = GameState.initiative.find(id)
	hud.show_where("The Hollow Hill  ·  Level 2")
	hud.show_party(_party(id))
	hud.turn_bar.show_entries(TurnBar.entries_from_state(id, func(_m): return true, 1, func(i): return Palette.hero(i)), 2)
	hud.show_banner("Your turn  ·  %s" % _hero(acting)["name"], true)
	hud.show_actions(_hero(acting), {"own_heroes": 4})
	for i in 40:
		hud.log_label.add_entry({"kind": ["gm", "roll", "combat", "system"][i % 4], "text": "Line %d of the story so far, long enough to wrap on the page." % i})
	hud.log_label.finish()
	return [frame, hud, dice]


static func _blocks_problems(t: Node, hud: Hud, dice: DiceRoller, size: Vector2, where: String) -> Array:
	var problems: Array = []
	var area := Rect2(Vector2.ZERO, size)
	dice.set_top_limit(hud.dice_top_limit())   # as FightView does every frame
	if hud.hint_holder.visible and not dice.fits_with(hud.hint_height()):
		hud.yield_hint(true)   # as FightView does while a roll shows: the hint steps aside
	dice.yielding = not dice.fits_with(hud.dice_lift(false))   # as FightView: no room at all, it steps aside
	var rects: Dictionary = hud.blocks()
	if dice.footprint().size != Vector2.ZERO:
		rects["dice"] = dice.footprint()
	var keys := rects.keys()
	for i in keys.size():
		var a: Rect2 = rects[keys[i]]
		if a.size.x <= 0.0 or a.size.y <= 0.0:
			continue
		if not t._inside(a, area):
			problems.append("%s %s off screen at %s" % [keys[i], a, where])
		for j in range(i + 1, keys.size()):
			var b: Rect2 = rects[keys[j]]
			if b.size.x > 0.0 and b.size.y > 0.0 and a.grow(-0.5).intersects(b.grow(-0.5)):
				problems.append("%s %s overlaps %s %s at %s" % [keys[i], a, keys[j], b, where])
	# every button inside its bar, every chip inside the turn bar
	var bar_rect: Rect2 = rects.get("action bar", Rect2())
	for b in hud.action_bar.buttons():
		if b == hud.action_bar.end_button:
			continue
		if not bar_rect.grow(1.0).encloses(b.get_global_rect()):
			problems.append("button %s outside the bar at %s" % [hud.action_bar.action_of(b), where])
			break
	if hud.turn_bar.visible:
		var tb := hud.turn_bar.get_global_rect().grow(1.0)
		for e in hud.turn_bar.entries:
			var c := hud.turn_bar.chip_of(str(e["id"]))
			if c == null or not tb.encloses(c.get_global_rect()):
				problems.append("chip %s outside the turn bar at %s" % [e["id"], where])
				break
	return problems


## Pass criterion: at 1280x720, 1280x800, 1600x900 and 1920x1080 and UI scales 0.75-2.0
## nothing overlaps: in a fight of twelve with the Wizard's nine spells, the question and the
## dice; exploring with six heroes, a hosting line and a hint; with the story page folded; with
## the examine panel open.
static func _test_layout_matrix(t: Node) -> void:
	var problems: Array = []
	var checked := 0
	for size in SIZES:
		for scale in SCALES:
			_arena()
			var parts := await _laid_out(t, size, scale)
			var hud: Hud = parts[1]
			var dice: DiceRoller = parts[2]
			var where := "%dx%d scale %.2f" % [size.x, size.y, scale]
			hud.show_confirm("Leaving the eyeless reveller's reach gives it a free swing (an opportunity attack). {{disengage}}: Disengage first.")
			await t._settle()
			problems.append_array(_blocks_problems(t, hud, dice, size, where + " fight, question"))
			hud.show_confirm("")
			hud.show_hint("end_turn", Hints.text("end_turn"))
			await t._settle()
			problems.append_array(_blocks_problems(t, hud, dice, size, where + " fight, hint"))
			hud.show_hint("", "")
			hud.show_examine(str(_hero(3)["id"]))
			await t._settle()
			problems.append_array(_blocks_problems(t, hud, dice, size, where + " examine"))
			hud.examine.close()
			hud.story_page.set_folded(true)
			await t._settle()
			problems.append_array(_blocks_problems(t, hud, dice, size, where + " folded"))
			parts[0].queue_free()
			# exploring: six heroes with long names, a hosting line, the first hint
			CombatTests._arena(["fighter", "rogue", "cleric", "wizard", "fighter", "rogue"])
			for i in 6:
				_hero(i)["name"] = "Bartholomew Underhill %d" % i
			var hud2 := Hud.new()
			var frame2: Control = t._ui_frame(hud2, size, scale)
			var dcfg := ConfigFile.new()
			dcfg.set_value("ui", "scale", scale)
			var dice2 := DiceRoller.create(frame2, Presenter.new(), dcfg)
			hud2.attach_dice(dice2)
			hud2.show_where("The Saltmill of the North  ·  Level 12")
			hud2.show_host("Hosting on port 24565 · friends join at 192.168.1.20 or 10.0.0.7 (5 friends connected)")
			hud2.show_party(_party(str(_hero(1)["id"])))
			hud2.show_banner("Exploring  ·  Bartholomew Underhill 1", false)
			hud2.show_actions(_hero(1), {"own_heroes": 6})
			hud2.show_hint("move", Hints.text("move"))
			await t._settle()
			hud2._relayout()
			await t._settle()
			problems.append_array(_blocks_problems(t, hud2, dice2, size, where + " exploring, six"))
			frame2.queue_free()
			checked += 1
	t.check(checked == SIZES.size() * SCALES.size() and problems.is_empty(),
		"HUD: nothing overlaps or leaves the screen at 4 sizes and 5 UI scales (%d layouts): %s" % [checked * 5, str(problems.slice(0, 6))])


static func _laid_out(t: Node, size: Vector2, scale: float, acting: int = 3) -> Array:
	var parts := _fight_hud(t, size, scale, acting)
	await t._settle()
	parts[1]._relayout()
	await t._settle()
	return parts


## The share of the window the HUD covers (a union, on a 4 px grid).
static func covered_share(hud: Hud, size: Vector2, skip: Array = []) -> float:
	var rects: Array = []
	var b: Dictionary = hud.blocks()
	for k in b:
		if not k in skip:
			rects.append(b[k])
	var step := 4.0
	var hit := 0
	var total := 0
	var y := step / 2.0
	while y < size.y:
		var x := step / 2.0
		while x < size.x:
			total += 1
			for r in rects:
				if (r as Rect2).has_point(Vector2(x, y)):
					hit += 1
					break
			x += step
		y += step
	return float(hit) / maxf(1.0, total)


## Pass criteria: in a fight at 1280x720 and scale 1.0 the HUD covers at most 25 % of the window
## with the story page open and 15 % folded (0.7.0: the side panel alone was a third); no text
## under 12 px at 1280x720 and 1.0, nor under 9 px at 0.75 (labels, and the text the HUD draws
## itself: pips, HP numbers, the bar's badges and End turn).
static func _test_coverage_and_text(t: Node) -> void:
	_arena()
	var report := PackedStringArray()
	var worst_open := 0.0
	var worst_folded := 0.0
	for acting in [0, 3]:   # the Fighter (fewest buttons) and the Wizard (nine spells): the worst case
		var parts := await _laid_out(t, Vector2(1280, 720), 1.0, acting)
		var hud: Hud = parts[1]
		var open := covered_share(hud, Vector2(1280, 720))
		hud.story_page.set_folded(true)
		await t._settle()
		var folded := covered_share(hud, Vector2(1280, 720))
		worst_open = maxf(worst_open, open)
		worst_folded = maxf(worst_folded, folded)
		report.append("%s %.1f%% open, %.1f%% folded" % [_hero(acting)["name"], open * 100.0, folded * 100.0])
		t.check(hud.action_bar.rows() == 1, "HUD: %s's bar is one row at 1280x720 (%d)" % [_hero(acting)["name"], hud.action_bar.rows()])
		Glyphs._set_device("xbox", "xbox")
		hud.refresh_glyphs()
		await t._settle()
		var pad_rows := hud.action_bar.rows()
		var caps: bool = hud.action_bar._walk_glyphs[0].visible
		var pad_problems := _blocks_problems(t, hud, parts[2], Vector2(1280, 720), "pad bar")
		Glyphs._set_device("keyboard", "xbox")
		hud.refresh_glyphs()
		await t._settle()
		t.check(pad_rows == 1 and caps, "HUD: on a pad the bar shows LB / RB and stays one row (%d rows, caps %s)" % [pad_rows, caps])
		t.check(pad_problems.is_empty(), "HUD: no overlaps with the pad's bar: %s" % str(pad_problems))
		parts[0].queue_free()
	print("HUDCOVER %s" % " · ".join(report))
	t.check(worst_open <= COVER_OPEN, "HUD: covers at most 25%% of 1280x720 in a fight with the story page open (%s)" % " · ".join(report))
	t.check(worst_folded <= COVER_FOLDED, "HUD: and at most 15%% with it folded (%s)" % " · ".join(report))
	for pair in [[1.0, 12], [0.75, 9]]:
		var parts := await _laid_out(t, Vector2(1280, 720), pair[0])
		var hud: Hud = parts[1]
		hud.show_hint("end_turn", Hints.text("end_turn"))
		hud.show_host("Hosting on port 24565")
		await t._settle()
		var small := text_sizes_below(hud, int(pair[1]))
		t.check(small.is_empty(), "HUD text at 1280x720, scale %.2f is %d px or more: %s" % [pair[0], pair[1], str(small.slice(0, 6))])
		parts[0].queue_free()


## The HUD's visible texts under `least` px: labels, rich text, buttons, fields, and the text it
## draws itself (ResourcePips.text_px(), the HP bars' numbers, the bar's badges and words).
static func text_sizes_below(hud: Hud, least: int) -> Array:
	var small: Array = []
	for c in ReadabilityTests._controls(hud):
		var px := ReadabilityTests._font_px(c)
		if px >= 0 and px < least:
			small.append("%s '%s' %d px" % [c.get_class(), str(c.get("text")).left(24), px])
	var s := hud.ui_scale
	if hud.action_bar.pips.visible and hud.action_bar.pips.text_px() < least:
		small.append("pips %d px" % hud.action_bar.pips.text_px())
	for card in hud.party_frames.cards():
		if card.bar.text_px() < least:
			small.append("HP numbers %d px" % card.bar.text_px())
	if maxi(UiTheme.size("caption", s), 9) < least:
		small.append("bar badges %d px" % maxi(UiTheme.size("caption", s), 9))
	return small


# --- duplicates' letters ---------------------------------------------------------------------

static func _test_letters(t: Node) -> void:
	CombatTests._arena(["fighter"])
	var a := CombatTests._creature("goblin", Vector2i(5, 5))
	var b := CombatTests._creature("goblin", Vector2i(6, 5))
	var w := CombatTests._creature("wolf", Vector2i(7, 5))
	GameState.event_seq += 1
	t.check(TurnBar.letter_of(a) == "A" and TurnBar.letter_of(b) == "B" and TurnBar.letter_of(w) == "", "letters: two goblins are A and B, a lone wolf has none")
	GameState.monsters[a]["hp"] = 0
	GameState.event_seq += 1
	var c := CombatTests._creature("goblin", Vector2i(8, 5))
	GameState.event_seq += 1
	t.check(TurnBar.letter_of(b) == "B" and TurnBar.letter_of(c) == "A" and TurnBar.letter_of(a) == "", "letters: B keeps its letter when A falls; a newcomer takes the first free one")
	CombatTests._fight(_hero(0)["id"])
	var list := TurnBar.entries_from_state(_hero(0)["id"], func(_m): return true, 1, func(i): return Palette.hero(i))
	var eb: Dictionary = list.filter(func(e): return e["id"] == b)[0]
	t.check(eb["letter"] == "B" and TurnBar.chip_words(eb).begins_with(str(GameState.monsters[b]["name"]).capitalize() + " B"), "letters: the chip's words name the letter (%s)" % TurnBar.chip_words(eb))
	var bar := TurnBar.new()
	bar.show_entries(list, 1)
	bar.max_width = 2000
	bar.set_ui_scale(1.0)
	var chip: Control = bar.chip_of(b)
	t.check(chip != null and roundi(chip.custom_minimum_size.x) == 40, "turn bar: chips are 40 px at scale 1.0 (%s)" % (chip.custom_minimum_size if chip else "none"))
	t.check(bar.visible_words() == PackedStringArray(["Round", "1"]), "turn bar: no names on the chips, only the round (%s)" % str(bar.visible_words()))
	bar.free()


# --- the refusal table: every reason the rules give, in the dimmed button's words ------------

## Each case: the arena set up so the rules refuse `intent`; the bar's button for `action` must
## be dimmed with `words` in its reason, and the rules must leave the heroes and creatures as they
## were when the same intent is sent.
static func _test_refusal_table(t: Node) -> void:
	var cases := [
		["not your turn", "use_item", {"type": "use_item"}, "not your turn", func(): _setup(["fighter", "rogue"], 1); _hero(0)["hp"] = 3],
		["down", "use_item", {"type": "use_item"}, "is down", func(): _setup(["fighter", "rogue"]); _hero(0)["hp"] = 0],
		["the party fell", "end_turn", {"type": "end_turn"}, "the party has fallen", func(): _setup(["fighter"]); GameState.game_over = true],
		["no potion", "use_item", {"type": "use_item"}, "no potion left", func(): _setup(["fighter"]); _hero(0)["hp"] = 3; _hero(0)["inventory"] = []],
		["potion, not hurt", "use_item", {"type": "use_item"}, "not hurt", func(): _setup(["fighter"])],
		["potion, bonus used", "use_item", {"type": "use_item"}, "bonus action used", func(): _setup(["fighter"]); _hero(0)["hp"] = 3; _hero(0)["has_bonus_action"] = false],
		["no ranged attack", "fire", {"type": "ranged", "target": "@foe"}, "no way to attack from a distance", func(): _setup(["fighter"]); _no_ranged(_hero(0))],
		["no foe in reach", "fire", {"type": "ranged", "target": "@far"}, "no foe in sight and reach", func(): _setup(["rogue"], 0, false, true)],
		["shot, action used", "fire", {"type": "ranged", "target": "@foe"}, "action already used", func(): _setup(["wizard"]); _hero(0)["has_action"] = false],
		["no Second Wind left", "class_action", {"type": "second_wind"}, "no Second Wind left", func(): _setup(["fighter"]); _hero(0)["hp"] = 3; _hero(0)["second_wind"] = 0],
		["Second Wind, not hurt", "class_action", {"type": "second_wind"}, "not hurt", func(): _setup(["fighter"])],
		["Second Wind, bonus used", "class_action", {"type": "second_wind"}, "bonus action used", func(): _setup(["fighter"]); _hero(0)["hp"] = 3; _hero(0)["has_bonus_action"] = false],
		["Action Surge, explore", "class_action_2", {"type": "action_surge"}, "only in a fight", func(): _setup(["fighter"], 0, true, false, 2)],
		["Action Surge, action unused", "class_action_2", {"type": "action_surge"}, "your action is still unused", func(): _setup(["fighter"], 0, false, false, 2)],
		["Action Surge, none left", "class_action_2", {"type": "action_surge"}, "no Action Surge left", func(): _setup(["fighter"], 0, false, false, 2); _hero(0)["has_action"] = false; _hero(0)["action_surge"] = 0],
		["Dash, explore", "class_action_2", {"type": "dash"}, "only in a fight", func(): _setup(["wizard"], 0, true)],
		["Dash, action used", "class_action_2", {"type": "dash"}, "action already used", func(): _setup(["wizard"]); _hero(0)["has_action"] = false],
		["Disengage, explore", "disengage", {"type": "disengage"}, "only in a fight", func(): _setup(["fighter"], 0, true)],
		["Disengage twice", "disengage", {"type": "disengage"}, "already disengaged", func(): _setup(["fighter"]); _hero(0)["disengaged"] = true],
		["Disengage, action used", "disengage", {"type": "disengage"}, "action already used", func(): _setup(["fighter"]); _hero(0)["has_action"] = false],
		["Steady Aim, moved", "class_action", {"type": "steady_aim"}, "already moved this turn", func(): _setup(["rogue"], 0, false, false, 3); _hero(0)["moves_left"] = 2],
		["Steady Aim, bonus used", "class_action", {"type": "steady_aim"}, "bonus action used", func(): _setup(["rogue"], 0, false, false, 3); _hero(0)["has_bonus_action"] = false],
		["Divine Spark, none left", "class_action", {"type": "divine_spark"}, "no Channel Divinity left", func(): _setup(["cleric"], 0, false, false, 2); _hero(0)["hp"] = 3; _hero(0)["channel_divinity"] = 0],
		["Divine Spark, no one hurt", "class_action", {"type": "divine_spark"}, "no one hurt within", func(): _setup(["cleric"], 0, false, false, 2)],
		["Help, no foe near", "help_action", {"type": "help"}, "no foe within 5 feet", func(): _setup(["fighter", "rogue"], 0, false, true)],
		["Help, explore", "help_action", {"type": "help"}, "only in a fight", func(): _setup(["fighter"], 0, true)],
		["Help, can't act", "help_action", {"type": "help"}, "can't act", func(): _setup(["fighter", "rogue"]); Conditions.apply(GameState, _hero(0), "incapacitated", {"id": "x", "name": "x"})],
		["Shove, no foe near", "shove", {"type": "shove"}, "no foe in reach", func(): _setup(["fighter"], 0, false, true)],
		["Shove, attack used", "shove", {"type": "shove"}, "attack already used", func(): _setup(["fighter"]); _hero(0)["has_action"] = false; _hero(0)["attacks_left"] = 0],
		["Turn Undead, none near", "class_action_2", {"type": "turn_undead"}, "no Undead in sight", func(): _setup(["cleric"], 0, false, false, 2)],
		["Preserve Life, no one hurt", "class_action_3", {"type": "preserve_life"}, "no one badly hurt", func(): _setup(["cleric"], 0, false, false, 3)],
		["Search, a passage", "search", {"type": "search"}, "not in a room", func(): _setup(["fighter"], 0, true)],
		["Search, action used", "search", {"type": "search"}, "action already used", func(): _setup(["fighter"]); _hero(0)["has_action"] = false],
		["Rest in a fight", "rest", {"type": "rest"}, "can't rest in the middle of a fight", func(): _setup(["fighter"]); _hero(0)["hp"] = 3],
		["Rest, a foe near", "rest", {"type": "rest"}, "isn't safe to rest", func(): _setup(["fighter"], 0, true); _hero(0)["hp"] = 3],
		["Rest, nothing to rest for", "rest", {"type": "rest"}, "No one is hurt enough", func(): _setup(["wizard"], 0, true, true)],
		["Rest, a friend dying", "rest", {"type": "rest"}, "is dying; tend to them first", func(): _setup(["fighter", "rogue"], 0, true, true); _hero(1)["hp"] = 0],
		["End turn, explore", "end_turn", {"type": "end_turn"}, "only in a fight", func(): _setup(["fighter"], 0, true)],
	]
	var bad: Array = []
	for c in cases:
		(c[4] as Callable).call()
		var h := _hero(0)
		var e := ActionBar.entry(GameState, h, str(c[1]), {"own_heroes": GameState.player_order.size()})
		var words := str(c[3])
		if e.is_empty() or e["ok"] or not words.to_lower() in str(e["why"]).to_lower():
			bad.append("%s: the button says %s" % [c[0], "nothing" if e.is_empty() else ("ok" if e["ok"] else "'%s'" % e["why"])])
			continue
		if not "Not now: " + str(e["why"]) in ActionBar.tooltip_for(e):
			bad.append("%s: the tooltip doesn't say why" % c[0])
		var intent: Dictionary = (c[2] as Dictionary).duplicate()
		intent["actor"] = h["id"]
		if str(intent.get("target", "")) == "@foe" or str(intent.get("target", "")) == "@far":
			intent["target"] = _first_foe()
		var before := _rules_state()
		GameState.handle_intent(int(h["owner"]), intent)
		if _rules_state() != before:
			bad.append("%s: the rules did it anyway" % c[0])
	t.check(bad.is_empty(), "the bar's refusal table: %d reasons, each the dimmed button's words and refused by the rules: %s" % [cases.size(), str(bad)])
	# and a button that can be used is not dimmed
	_setup(["fighter"])
	_hero(0)["hp"] = 3
	var ok := ["use_item", "class_action", "disengage", "end_turn"].all(func(a): return ActionBar.entry(GameState, _hero(0), a)["ok"])
	t.check(ok, "the bar: a hurt Fighter on its turn can drink, Second Wind, Disengage and end the turn")


## An arena for one refusal: heroes of `classes` (level `level`), a goblin next to the first
## (unless `no_foe_near`: far away, out of reach and sight), in a fight on hero `turn`'s turn
## (or exploring).
static func _setup(classes: Array, turn: int = 0, explore: bool = false, no_foe_near: bool = false, level: int = 1) -> void:
	GameState.game_over = false
	CombatTests._arena(classes)
	if level > 1:
		for id in GameState.player_order:
			LevelTests._raise(GameState.players[id], level)
	if not no_foe_near:
		CombatTests._creature("goblin", Vector2i(3, 12))   # next to the first hero (FAR + (2, 12))
	else:
		CombatTests._creature("goblin", Vector2i(38, 1))   # far out of sight (balance.json sight_tiles)
	for i in GameState.player_order.size():
		_hero(i)["pos"] = FAR + Vector2i(2 + 12 * i if no_foe_near else 2 + 2 * i, 12)
	GameState._rebuild_indexes()
	if explore:
		GameState.mode = "explore"
		GameState.initiative = []
	else:
		CombatTests._fight(_hero(turn)["id"])


static func _no_ranged(h: Dictionary) -> void:
	assert(Character.ranged_option(h).is_empty(), "a Fighter's kit has no ranged attack")


static func _first_foe() -> String:
	for mid in GameState.monsters:
		return str(mid)
	return ""


## What a refused intent must leave as it was: the heroes, the creatures, the rooms searched.
static func _rules_state() -> String:
	return JSON.stringify([GameState.players, GameState.monsters, GameState.searched, GameState.mode, GameState.turn_index])


# --- every play action in bindings.json is on the bar -------------------------------------

## Pass criterion: every play action in bindings.json has an action-bar button with an icon
## and a glyph, reachable by mouse (a click on it), by pad (its own pad input, or the bar's
## walk with LB/RB, which visits every button) and by key; the rest are listed, with why, in
## ActionBar.NOT_ON_BAR.
static func _test_bar_covers_bindings(t: Node) -> void:
	var seen := {}
	var problems: Array = []
	var bar := ActionBar.new()
	t.add_child(bar)
	bar.max_width = 4000
	# a Fighter, a Rogue and a Life Cleric at level 3 and a Wizard at 5, exploring and fighting
	CombatTests._arena(["fighter", "rogue", "cleric", "wizard"])
	for i in 3:
		LevelTests._raise(_hero(i), 3)
	SpellShots.make_caster(_hero(3))
	Inspiration.grant(GameState, _hero(1), "gm", "a test")
	Inventory.add(_hero(0), "alchemists_fire")   # 0.11.0: the Use or throw button shows with an item to use
	for mode in ["explore", "combat"]:
		if mode == "combat":
			CombatTests._creature("goblin", Vector2i(6, 6))
			CombatTests._fight(_hero(0)["id"])
		for i in 4:
			var h := _hero(i)
			if mode == "combat":
				GameState.turn_index = GameState.initiative.find(h["id"])
			bar.show_hero(h, {"own_heroes": 4, "online": true})   # online: the ping button too
			for b in bar.buttons():
				var action := bar.action_of(b)
				seen[action] = true
				var icon_name := str(b.entry.get("icon", action)) if b is ActionBar.Btn else ActionBar.spell_icon(b.entry)
				if ActionBar.icon(icon_name) == null:
					problems.append("%s: no icon %s" % [action, icon_name])
				if Glyphs.binding_for(action, "keyboard") == "" or not Glyphs.binding_for(action, "keyboard").begins_with("key:"):
					problems.append("%s: no key" % action)
			var walked := {}
			bar.unfocus()
			for k in bar.buttons().size():
				bar.walk(1)
				walked[bar.focused_action()] = true
			if walked.size() != bar.buttons().size():
				problems.append("the pad's walk visits %d of %d buttons" % [walked.size(), bar.buttons().size()])
	var missing: Array = []
	for action in InputBindings.bindings:
		if InputBindings.debug_actions.has(action) or ActionBar.NOT_ON_BAR.has(action):
			continue
		if not seen.has(action):
			missing.append(action)
		var pad_ok := InputBindings.slots(action, "pad").size() > 0 or InputBindings.pad_via.has(action) or seen.has(action)
		if not pad_ok:
			problems.append("%s: no way on a pad" % action)
	t.check(missing.is_empty() and problems.is_empty(), "every play action in bindings.json has a bar button with an icon and a key, and a pad's way to it: missing %s, %s" % [str(missing), str(problems.slice(0, 6))])
	for action in ActionBar.NOT_ON_BAR:
		if not InputBindings.bindings.has(action):
			problems.append("NOT_ON_BAR lists %s, which bindings.json lacks" % action)
	t.check(problems.is_empty(), "the bar's list of actions without a button names only real actions")
	t.check(InputBindings.slots("bar_prev", "pad") == ["joy_button:left_shoulder"] and InputBindings.slots("bar_next", "pad") == ["joy_button:right_shoulder"],
		"LB and RB walk the bar")
	bar.free()


# --- the story page ---------------------------------------------------------------------------

static func _test_story_page(t: Node) -> void:
	var page := StoryPage.new()
	t.add_child(page)
	page.set_ui_scale(1.0)
	var log := page.log_label
	log.reduce_motion = true
	log.chapter("Feasting Hall")
	log.add_entry({"kind": "gm", "text": "The tables are set for no one."})
	log.add_entry({"kind": "roll", "text": "Mara rolls 14 for Perception."})
	log.add_entry({"kind": "combat", "text": "The goblin hits Mara for 3."})
	log.chapter("Feasting Hall")   # the same room again with nothing said: no new heading
	var text := log.get_parsed_text()
	t.check(text.count("Feasting Hall") == 1 and "tables are set" in text and "rolls 14" in text, "story page: a chapter heading per room, the GM's words and the rows")
	t.check("[img" in log._bbcode({"kind": "roll", "text": "x"}) and "[img" in log._bbcode({"kind": "combat", "text": "x"}) and not "[img" in log._bbcode({"kind": "gm", "text": "x"}),
		"story page: rows carry an icon, the GM's words none")
	page.set_story_only(true)
	text = log.get_parsed_text()
	t.check("tables are set" in text and not "rolls 14" in text and not "hits Mara" in text and "Feasting Hall" in text, "story page: 'story only' keeps the GM and the chapters, hides the rolls")
	page.set_story_only(false)
	t.check("rolls 14" in log.get_parsed_text(), "story page: and every row comes back")
	# passing through rooms with nothing said: the headings don't stack
	log.chapter("Hound Run")
	log.chapter("Honey Cellar")
	log.chapter("Hound Run")
	text = log.get_parsed_text()
	t.check(text.count("Hound Run") == 1 and not "Honey Cellar" in text and "tables are set" in text,
		"story page: a room passed through with nothing said leaves no empty heading: %s" % text.replace("\n", " | "))
	page.set_folded(true)
	t.check(not page.unread and page.tab.visible and not page.panel.visible, "story page: folds to a tab")
	log.add_entry({"kind": "system", "text": "Mara opens a door."})
	t.check(not page.unread, "story page: a system note lights no dot")
	log.add_entry({"kind": "gm", "text": "A cold draught."})
	t.check(page.unread, "story page: new words light the tab's dot")
	page.set_folded(false)
	t.check(not page.unread and page.panel.visible, "story page: unfolding clears the dot")
	page.free()


# --- hints as callouts over the button they teach -------------------------------------------

static func _test_hints_point_at_buttons(t: Node) -> void:
	for id in Hints.BUTTONS:
		var action := Hints.button_for(id)
		if not (action in ActionBar.SPELL_KEYS) and not InputBindings.bindings.has(action):
			t.check(false, "hint %s points at %s, not an action" % [id, action])
			return
		if not ("{{%s}}" % action in Hints.template(id)) and id != "cast":
			t.check(false, "hint %s names its button's key ({{%s}}) in its words" % [id, action])
			return
	var long := 0
	for id in Hints.ORDER:
		long = maxi(long, Hints.text(id).split(" ").size())
	t.check(long <= 22, "hints are short enough for a callout (at most %d words)" % long)


# --- in the game ------------------------------------------------------------------------------

## The combat picture's words (pass criterion: at most 25 outside the story page and
## tooltips), the callout over its button and clear of the map's middle, the bar by mouse and
## pad, the party frames' click, the chapters, hot-seat and online turns, the map's camera.
static func _test_in_the_game(t: Node) -> void:
	var main: Node = load("res://scenes/main.tscn").instantiate()
	main.set("save_choices", false)
	t.add_child(main)
	await t._settle()
	main.seed_edit.text = "4242"
	main.heroes_spin.value = 2
	main.provider_option.select(0)
	main._start_local()
	await t._settle()
	var hud: Hud = main.hud
	var size: Vector2 = hud.size
	# fifty changes in one frame: one refresh then and one at its end, showing the last (a host
	# used to rebuild the HUD once per intent, so a flooding friend starved its network:
	# scripts/net-scenarios.sh spam; main._on_game_changed)
	var first: Dictionary = GameState.players[GameState.player_order[0]]
	var hp0 := int(first["hp"])
	var before: int = main.state_refreshes
	for i in 50:
		first["hp"] = hp0 - 1 - i % 3
		GameState.changed.emit()
	var now: int = main.state_refreshes - before
	await t.get_tree().process_frame
	var after: int = main.state_refreshes - before
	var shown := -1
	for c in hud.party_frames.cards():
		if str(c.entry.get("id", "")) == str(first["id"]):
			shown = int(c.entry["hp"])
	t.check(now <= 1 and after >= 1 and after <= 2 and shown == hp0 - 1 - 49 % 3,
		"50 changes in a frame: %d refresh(es) at once, %d by its end (at most 1 and 2), the party shows HP %d (want %d)" % [now, after, shown, hp0 - 1 - 49 % 3])
	first["hp"] = hp0
	GameState.changed.emit()
	await t._settle()
	t.check(hud.where_label.text.contains("Level 1") and hud.where_panel.visible, "where you are: %s" % hud.where_label.text)
	t.check(main.log_label.entries().any(func(e): return e["kind"] == "chapter"), "the story page opened a chapter for the first room")
	# exploring: the first hint, a callout above the bar, clear of the map's middle
	main.hints.reset()
	main._update_hint()
	await t._settle()
	var hint := hud.hint_panel.get_global_rect()
	var middle := Rect2(size * Vector2(0.25, 0.25), size * 0.5)
	t.check(hud.hint_holder.visible and hint.end.y <= hud.action_bar.get_global_rect().position.y + 0.5 and not hint.intersects(middle),
		"the first hint is a callout over the bar, never over the map's middle (%s)" % hint)
	# a fight: the set piece of twelve, every hint done
	for id in Hints.ORDER:
		main.hints.mark_done(id)
	FightShots.stage(main)
	main._on_state_changed()
	await t._settle()
	var words := visible_words(hud)
	print("HUDWORDS %d: %s" % [words.size(), " ".join(words)])
	t.check(words.size() <= MAX_WORDS, "the combat picture shows %d words outside the story page and tooltips (at most %d): %s" % [words.size(), MAX_WORDS, " ".join(words)])
	t.check(hud.banner_text == "Your turn  ·  Mara", "the banner is short: %s" % hud.banner_text)
	# a hint about a button sits above that button
	main.hints.cfg.set_value("hints", "end_turn", false)
	hud.show_hint("end_turn", Hints.template("end_turn"))
	await t._settle()
	var end_b := hud.action_bar.button_of("end_turn").get_global_rect()
	hint = hud.hint_panel.get_global_rect()
	t.check(hint.end.y <= end_b.position.y and absf(hud.hint_arrow.get_global_rect().get_center().x - end_b.get_center().x) < end_b.size.x, "the End turn hint points at End turn (%s over %s)" % [hint, end_b])
	hud.show_hint("", "")
	main.hints.mark_done("end_turn")
	# the mouse: a click on the potion's button drinks (Mara is hurt)
	var mara: Dictionary = GameState.players[GameState.player_order[0]]
	var potions := GameState.potion_count(mara)
	var b := hud.action_bar.button_of("use_item")
	await MouseTests._click_at(t, b.get_global_rect().get_center())
	await t._settle()
	t.check(GameState.potion_count(mara) == potions - 1, "the mouse: a click on the potion's button drinks it (%d -> %d)" % [potions, GameState.potion_count(mara)])
	# the pad: RB walks onto a button, A presses it, B leaves the bar
	Glyphs._set_device("xbox", "xbox")
	var bar: ActionBar = hud.action_bar
	var list := bar.buttons()
	var to := list.find(bar.button_of("disengage"))
	for i in to + 1:
		await _pad(t, JOY_BUTTON_RIGHT_SHOULDER)
	t.check(bar.focused_action() == "disengage" and hud.focus_panel.visible and "Disengage" in hud.focus_label.text, "the pad: RB walks the bar, the focused button's name shows over it (%s)" % bar.focused_action())
	await _pad(t, JOY_BUTTON_A)
	t.check(mara.get("disengaged", false) and bar.focus_index == -1, "the pad: A presses the focused button (Disengage) and leaves the bar")
	await _pad(t, JOY_BUTTON_LEFT_SHOULDER)
	t.check(bar.focus_index == bar.buttons().size() - 1, "the pad: LB walks from the end")
	await _pad(t, JOY_BUTTON_B)
	t.check(bar.focus_index == -1 and not main.pause_menu.visible, "the pad: B leaves the bar (and opens no menu)")
	Glyphs._set_device("keyboard", "xbox")
	# a click on a party frame opens that hero's sheet
	var tobin := str(GameState.player_order[1])
	await MouseTests._click_at(t, hud.party_frames.card_of(tobin).get_global_rect().get_center())
	await t._settle()
	t.check(main.sheet.visible and main.sheet.hero_id == tobin, "a click on a party frame opens that hero's sheet")
	main.sheet.close()
	# online: a friend's turn. The bar shows our hero, dimmed: "not your turn"
	GameState.players[tobin]["owner"] = 7
	GameState.turn_index = GameState.initiative.find(tobin)
	main._on_state_changed()
	await t._settle()
	var e: Dictionary = bar.entries.filter(func(x): return x["action"] == "use_item")[0] if not bar.entries.is_empty() else {}
	t.check(hud.banner_text == "Tobin's turn" and not e.is_empty() and not e["ok"] and e["why"] == "not your turn", "online: a friend's turn: their name in the banner, our bar says not your turn")
	GameState.players[tobin]["owner"] = 1
	# hot-seat: the bar follows whoever's turn it is
	main._on_state_changed()
	await t._settle()
	var shown_name := str(bar.entries[0].get("name", "")) if not bar.entries.is_empty() else ""
	t.check(hud.banner_text == "Your turn  ·  Tobin" and main._acting_id() == tobin and shown_name.to_lower() == "shortbow", "hot-seat: the bar is the acting hero's (%s, %s)" % [hud.banner_text, shown_name])
	# the camera keeps the hero between the top band and the bar, left of the story page
	t.check(main.map_view.hud_width == roundi(hud.side_width) and hud.side_width > 0.0, "the map keeps the hero clear of the story page (%d)" % main.map_view.hud_width)
	hud.story_page.set_folded(true)
	await t._settle()
	t.check(main.map_view.hud_width == 0, "folded, the map is the whole screen")
	hud.story_page.set_folded(false)
	main._leave_game()
	await t._settle()
	main.queue_free()
	await t._settle()


static func _pad(t: Node, button: JoyButton) -> void:
	for down in [true, false]:
		var ev := InputEventJoypadButton.new()
		ev.button_index = button
		ev.pressed = down
		Input.parse_input_event(ev)
		await t.get_tree().process_frame
	await t.get_tree().process_frame


## The words the HUD shows outside the story page and tooltips: every visible label, rich text,
## button and field, and the words the HUD draws itself (party names, End turn, the round).
static func visible_words(hud: Hud) -> PackedStringArray:
	var out := PackedStringArray()
	for c in ReadabilityTests._controls(hud):
		if hud.story_page.is_ancestor_of(c) or c == hud.story_page:
			continue
		var text := ""
		if c is Label:
			text = (c as Label).text
		elif c is RichTextLabel:
			text = (c as RichTextLabel).get_parsed_text()
		elif c is Button:
			text = (c as Button).text
		elif c is LineEdit:
			text = (c as LineEdit).text if (c as LineEdit).text != "" else (c as LineEdit).placeholder_text
		out.append_array(_words_in(text))
	out.append_array(hud.action_bar.visible_words())
	return out


static func _words_in(text: String) -> PackedStringArray:
	var out := PackedStringArray()
	for w in text.replace("\n", " ").replace("\u00a0", " ").replace("\t", " ").split(" ", false):
		var letters := false
		for ch in w:
			if (ch >= "a" and ch <= "z") or (ch >= "A" and ch <= "Z"):
				letters = true
				break
		if letters:
			out.append(w)
	return out
