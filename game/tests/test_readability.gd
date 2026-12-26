class_name ReadabilityTests
extends RefCounted
## Tests for the readable fight (roadmap 0.7.0, track T3; DESIGN_NOTES B3-B6, B12, B15, B18):
## Rules.hit_chance() against 200,000 seeded rolls per case, the odds on screen (Odds), the
## dice roller's sum and "why" lines, Bloodied, the turn bar's entries and its fit with 12
## combatants at every window size and UI scale, HUD text never too small, fast and instant
## enemy turns, the risky-move question, the camera following turns, and the settings.
## Run from test_main.gd: ReadabilityTests.run(self). `t` is the test node.

const FAR := Vector2i(3000, 3000)
const SIZES := [Vector2(1280, 720), Vector2(1280, 800), Vector2(1920, 1080), Vector2(1600, 900)]
const SCALES := [0.75, 1.0, 1.25, 1.5, 2.0]
const ROLLS := 200000
const TOLERANCE := 0.005


static func run(t: Node) -> void:
	_test_hit_chance_exact(t)
	_test_hit_chance_matches_rolls(t)
	_test_bloodied(t)
	_test_odds(t)
	_test_event_sums(t)
	_test_turn_bar_entries(t)
	_test_presenter_speed(t)
	_test_risk_guard(t)
	_test_fight_settings(t)
	await _test_turn_bar_layout(t)
	await _test_font_sizes(t)
	await _test_in_the_game(t)


# --- Rules.hit_chance -------------------------------------------------------------------

static func _test_hit_chance_exact(t: Node) -> void:
	var c := Rules.hit_chance(5, 15)
	t.check(is_equal_approx(c["hit"], 0.55) and is_equal_approx(c["crit"], 0.05) and c["need"] == 10, "+5 vs AC 15: 55%% to hit, 5%% crit, needs 10 (%s)" % str(c))
	t.check(is_equal_approx(Rules.hit_chance(5, 15, 1)["hit"], 1.0 - 0.45 * 0.45), "Advantage: 1 - 0.45² to hit")
	t.check(is_equal_approx(Rules.hit_chance(5, 15, -1)["hit"], 0.55 * 0.55), "Disadvantage: 0.55² to hit")
	t.check(is_equal_approx(Rules.hit_chance(0, 40)["hit"], 0.05) and is_equal_approx(Rules.hit_chance(20, 2)["hit"], 0.95), "a natural 20 always hits, a natural 1 always misses")
	t.check(is_equal_approx(Rules.hit_chance(0, 40, 0, false, 19)["hit"], 0.10) and is_equal_approx(Rules.hit_chance(5, 15, 0, false, 19)["crit"], 0.10), "Improved Critical: 19-20 hit and crit")
	t.check(is_equal_approx(Rules.hit_chance(20, 2, 0, true)["hit"], 0.95 + 0.05 * 0.95), "Halfling Luck rerolls the 1: 0.95 + 0.05 × 0.95")
	t.check(Rules.hit_chance(5, 15, 3)["mode"] == 1 and Rules.hit_chance(5, 15, -3)["mode"] == -1, "mode is clamped to one Advantage or Disadvantage")
	var sum := 0.0
	for p in Rules.d20_distribution(-1, true):
		sum += p
	t.check(is_equal_approx(sum, 1.0), "the d20 distribution sums to 1 (Disadvantage, lucky)")
	t.check(is_equal_approx(Rules.fail_chance(2, 13), 0.5) and is_equal_approx(Rules.fail_chance(0, 1), 0.0) and is_equal_approx(Rules.fail_chance(0, 25), 1.0),
		"a save: no automatic success or failure (+2 vs DC 13 fails half the time)")
	t.check(Rules.percent(0.55) == "55%" and Rules.percent(0.999) == ">99%" and Rules.percent(0.002) == "<1%" and Rules.percent(1.0) == "100%" and Rules.percent(0.0) == "0%",
		"percentages never promise a sure thing that isn't one")


## The pass criterion: the odds agree with 200,000 seeded rolls of the real dice within
## 0.5 % for normal, Advantage and Disadvantage rolls, natural 1 and 20, Halfling Luck and
## the Champion's 19-20 (hit and crit both).
static func _test_hit_chance_matches_rolls(t: Node) -> void:
	var cases := [
		[5, 15, 0, false, 20], [5, 15, 1, false, 20], [5, 15, -1, false, 20],
		[0, 30, 0, false, 20], [12, 3, -1, false, 20],          # only a natural 20 hits; all but a natural 1
		[3, 14, 0, true, 20], [3, 14, 1, true, 20], [3, 14, -1, true, 20],   # Halfling Luck
		[5, 16, 0, false, 19], [5, 16, 1, false, 19], [4, 18, -1, true, 19],   # Improved Critical
	]
	var worst := 0.0
	var bad: Array = []
	var dice := Dice.new(20261225)
	for c in cases:
		var hits := 0
		var crits := 0
		for i in ROLLS:
			var r := Rules.attack_roll(dice, c[0], c[1], c[2], c[3], c[4])
			if r["hit"]:
				hits += 1
			if r["crit"]:
				crits += 1
		var want := Rules.hit_chance(c[0], c[1], c[2], c[3], c[4])
		var dh := absf(float(hits) / ROLLS - float(want["hit"]))
		var dc := absf(float(crits) / ROLLS - float(want["crit"]))
		worst = maxf(worst, maxf(dh, dc))
		if dh > TOLERANCE or dc > TOLERANCE:
			bad.append("%s: rolled %.4f/%.4f, said %.4f/%.4f" % [str(c), float(hits) / ROLLS, float(crits) / ROLLS, want["hit"], want["crit"]])
	for c in [[2, 13, 0, false], [1, 12, 0, true], [0, 15, 1, false], [3, 18, -1, true]]:
		var fails := 0
		for i in ROLLS:
			if not Rules.ability_check(dice, c[0], c[1], c[2], c[3])["success"]:
				fails += 1
		var d := absf(float(fails) / ROLLS - Rules.fail_chance(c[0], c[1], c[2], c[3]))
		worst = maxf(worst, d)
		if d > TOLERANCE:
			bad.append("save %s: %.4f vs %.4f" % [str(c), float(fails) / ROLLS, Rules.fail_chance(c[0], c[1], c[2], c[3])])
	print("HITCHANCE %d cases x %d rolls: worst difference %.4f (%.2f%%)" % [cases.size() + 4, ROLLS, worst, worst * 100.0])
	t.check(bad.is_empty(), "Rules.hit_chance and fail_chance agree with %d seeded rolls within 0.5%% (worst %.3f%%): %s" % [ROLLS, worst * 100.0, str(bad)])


static func _test_bloodied(t: Node) -> void:
	t.check(Rules.is_bloodied(5, 10) and Rules.is_bloodied(1, 10) and not Rules.is_bloodied(6, 10) and not Rules.is_bloodied(0, 10) and Rules.is_bloodied(3, 7) and not Rules.is_bloodied(4, 7),
		"Bloodied (SRD 5.2.1): half its Hit Points or fewer, and still up")
	t.check(Rules.health_word(10, 10) == "unhurt" and Rules.health_word(6, 10) == "wounded" and Rules.health_word(5, 10) == "Bloodied" and Rules.health_word(0, 10) == "down", "health in words")


# --- the arena -----------------------------------------------------------------------

static func _arena(classes: Array, species: Array = []) -> void:
	var names: Array = []
	var choices: Array = []
	for i in classes.size():
		names.append("H%d" % (i + 1))
		var ch := {"class": classes[i]}
		if i < species.size():
			ch["species"] = species[i]
		choices.append(ch)
	GameState.new_game(5151, names, 1, choices, "")
	var g := DungeonGenerator.new(5151)
	for x in range(-1, 31):
		for y in range(-1, 16):
			g.tiles[FAR + Vector2i(x, y)] = DungeonGenerator.Tile.WALL if x < 0 or x > 29 or y < 0 or y > 14 else DungeonGenerator.Tile.FLOOR
			g.revealed[FAR + Vector2i(x, y)] = true
	GameState.dungeon = g
	GameState.monsters.clear()
	GameState.items.clear()
	for i in GameState.player_order.size():
		GameState.players[GameState.player_order[i]]["pos"] = FAR + Vector2i(2 + 2 * i, 10)
	GameState._rebuild_indexes()


static func _creature(key: String, p: Vector2i, hp: int = 50) -> String:
	return CombatTests._creature(key, p - CombatTests.FAR, true, hp)


static func _fight(first: String = "") -> void:
	CombatTests._fight(first)


static func _hero(i: int) -> Dictionary:
	return GameState.players[GameState.player_order[i]]


# --- the odds on screen ------------------------------------------------------------------

static func _test_odds(t: Node) -> void:
	_arena(["fighter", "rogue", "wizard", "cleric"], ["human", "halfling"])
	var fighter := _hero(0)
	var gob := _creature("goblin", fighter["pos"] + Vector2i(1, 0))
	_fight(str(fighter["id"]))
	var m: Dictionary = GameState.monsters[gob]
	var o := Odds.melee(fighter, gob)
	var want := Rules.hit_chance(int(fighter["attack_bonus"]), int(m["ac"]), 0, false, Character.crit_on(fighter))
	t.check(o["ok"] and is_equal_approx(o["chance"], want["hit"]) and o["ac"] == int(m["ac"]) and o["mode"] == 0, "melee odds come from Rules.hit_chance (%s)" % str(o))
	var spec := Dice.parse(str(fighter["damage"]))
	t.check(int(o["min"]) == int(spec["count"]) + int(spec["modifier"]) and int(o["max"]) == int(spec["count"]) * int(spec["sides"]) + int(spec["modifier"]), "the damage range from the dice (%s)" % str(o))
	t.check("Str" in str(o["why"]) and "prof" in str(o["why"]), "the bonus's parts: %s" % o["why"])
	t.check("% to hit" in Odds.line(o) and str(fighter["damage"]) in Odds.line(o), "the tooltip line: %s" % Odds.line(o))
	var f := Odds.foe_hits(m, fighter)
	t.check(is_equal_approx(f["chance"], Rules.hit_chance(int(m["attack_bonus"]), int(fighter["ac"]))["hit"]), "a foe's chance to hit the hero")
	# the Rogue: Halfling Luck, Steady Aim's Advantage, a foe within 5 ft for a shot
	var rogue := _hero(1)
	rogue["pos"] = FAR + Vector2i(10, 10)
	var far_one := _creature("goblin", FAR + Vector2i(16, 10))
	var near_one := _creature("kobold_warrior", FAR + Vector2i(11, 11))
	GameState._rebuild_indexes()
	_fight(str(rogue["id"]))
	var shot := Odds.ranged(rogue, far_one)
	var fm: Dictionary = GameState.monsters[far_one]
	var opt := Character.ranged_option(rogue)
	t.check(shot["ok"] and shot["mode"] == -1 and "a foe within 5 ft" in shot["disadvantage"]
		and is_equal_approx(shot["chance"], Rules.hit_chance(int(opt["bonus"]), int(fm["ac"]), -1, true, Character.crit_on(rogue))["hit"]),
		"a shot with a foe within 5 ft: Disadvantage, Halfling Luck, the same odds (%s)" % str(shot))
	t.check("Disadvantage: a foe within 5 ft" in Odds.line(shot), "Disadvantage named: %s" % Odds.line(shot))
	rogue["steady_aim"] = true
	var aimed := Odds.ranged(rogue, far_one)
	t.check(aimed["mode"] == 0 and "cancel out" in Odds.line(aimed), "Steady Aim and a foe within 5 ft cancel out: %s" % Odds.line(aimed))
	GameState._remove_monster(near_one)
	aimed = Odds.ranged(rogue, far_one)
	t.check(aimed["mode"] == 1 and "Steady Aim" in aimed["advantage"], "Steady Aim alone: Advantage")
	rogue["steady_aim"] = false
	# a sneak attack shows in the damage when an ally stands by the target
	fighter["pos"] = fm["pos"] + Vector2i(0, 1)
	GameState._rebuild_indexes()
	var sneaky := Odds.ranged(rogue, far_one)
	t.check(str(sneaky["sneak"]) != "" and "Sneak Attack" in Odds.line(sneaky), "Sneak Attack's dice in the damage when it would apply: %s" % Odds.line(sneaky))
	t.check(not Odds.ranged(rogue, "nobody")["ok"], "no odds for nothing")
	# a saving-throw cantrip: the chance the target fails
	var cleric := _hero(3)
	cleric["pos"] = FAR + Vector2i(14, 8)
	GameState._rebuild_indexes()
	var flame := Odds.ranged(cleric, far_one)
	var copt := Character.ranged_option(cleric)
	t.check(flame["ok"], "the Cleric sees the goblin (%s)" % str(flame))
	if str(copt.get("kind", "")) == "save" and flame["ok"]:
		t.check(flame["ok"] and flame["kind"] == "save" and is_equal_approx(flame["chance"], Rules.fail_chance(Rules.ability_modifier(int(fm["dex"])), int(copt["dc"]))) and "fails its" in Odds.line(flame),
			"a save spell shows the chance the target fails: %s" % Odds.line(flame))
	# the tooltip carries them
	var mc := MouseController.new(func(_i): pass, func(_p, _a): return true)
	_fight(str(fighter["id"]))
	var near_gob := _creature("goblin", fighter["pos"] + Vector2i(-1, 0), 6)
	GameState.monsters[near_gob]["max_hp"] = 12
	var words := mc.describe(str(fighter["id"]), GameState.monsters[near_gob]["pos"])
	t.check("Bloodied" in words and "to hit" in words and "Its attack" in words, "the tooltip: Bloodied, the hero's odds and the foe's (%s)" % words)


## Attack events carry the numbers the dice roller sums; the roller shows them.
static func _test_event_sums(t: Node) -> void:
	_arena(["fighter", "rogue"])
	var fighter := _hero(0)
	var gob := _creature("goblin", fighter["pos"] + Vector2i(1, 0), 500)
	_fight(str(fighter["id"]))
	GameState.handle_intent(1, {"type": "move", "dir": Vector2i(1, 0), "actor": fighter["id"]})
	var ev := CombatTests._last("attack")
	t.check(ev.has("bonus") and int(ev["total"]) == int(ev["natural"]) + int(ev["bonus"]) and int(ev["ac"]) == int(GameState.monsters[gob]["ac"]) and str(ev.get("why", "")) != "",
		"a hero's attack event carries bonus, total, AC and why (%s)" % str(ev))
	var r := DiceRoller.roll_of(ev)
	t.check(r["sum"] == "%d + %d = %d vs AC %d" % [ev["natural"], ev["bonus"], ev["total"], ev["ac"]] and str(ev["why"]) in r["why"], "the dice roller's sum and why: %s %s" % [r["sum"], str(r["why"])])
	var dis := DiceRoller.roll_of({"type": "ranged_attack", "attacker": "h1", "target": "m1", "natural": 1, "rolls": [1, 14], "mode": -1, "reasons": ["beyond 80 ft"],
		"hit": false, "crit": false, "bonus": 5, "total": 6, "ac": 13, "why": "+3 Dex, +2 prof", "lucky": false})
	t.check(dis["sum"] == "1 + 5 = 6 vs AC 13" and "Disadvantage: beyond 80 ft" in dis["why"] and "a natural 1 always misses" in dis["why"], "Disadvantage and a natural 1 explained: %s" % str(dis["why"]))
	var save := DiceRoller.roll_of({"type": "save", "actor": "m1", "by": "h1", "natural": 8, "modifier": 2, "total": 10, "dc": 13, "success": false, "ability": "dex"})
	t.check(save["sum"] == "8 + 2 = 10 vs DC 13", "a save's sum against the DC: %s" % save["sum"])
	t.check(DiceRoller.roll_of({"type": "attack", "attacker": "h1", "target": "m1", "natural": 9, "hit": false})["sum"] == "", "an older host's event: no sum, no error")
	var luck := DiceRoller.roll_of({"type": "attack", "attacker": "h1", "target": "m1", "natural": 20, "hit": true, "crit": true, "bonus": 4, "total": 24, "ac": 12, "lucky": true, "mode": 1, "rolls": [20, 3]})
	t.check("Halfling Luck: a 1 rolled again" in luck["why"] and "a natural 20 always hits" in luck["why"] and "Advantage: Steady Aim" in luck["why"], "luck, Advantage and a natural 20: %s" % str(luck["why"]))
	var check_ev := DiceRoller.roll_of({"type": "check_success", "actor": "h1", "ability": "wis", "skill": "medicine", "modifier": 4, "proficiency": 2, "natural": 9, "total": 13, "dc": 10, "mode": "advantage", "rolls": [9, 3]})
	t.check(check_ev["sum"] == "9 + 4 = 13 vs DC 10" and "Advantage" in check_ev["why"] and "+2 medicine" in ", ".join(check_ev["why"]), "a check: sum, parts and Advantage: %s" % str(check_ev["why"]))


# --- the turn bar --------------------------------------------------------------------------

static func _test_turn_bar_entries(t: Node) -> void:
	_arena(["fighter", "rogue", "cleric"])
	var a := _creature("goblin", FAR + Vector2i(10, 4), 10)
	var b := _creature("wolf", FAR + Vector2i(12, 4), 11)
	var hidden := _creature("skeleton", FAR + Vector2i(25, 2), 13)
	GameState.monsters[a]["hp"] = 4   # Bloodied
	_fight(str(_hero(0)["id"]))
	_hero(1)["hp"] = 0   # down
	_hero(1)["stable"] = false
	var seen := func(id): return id != hidden
	var list := TurnBar.entries_from_state(GameState.current_actor(), seen, 1, func(i): return Color.WHITE)
	var ids: Array = list.map(func(e): return e["id"])
	t.check(not ids.has(hidden) and ids == GameState.initiative.filter(func(id): return id != hidden), "the bar follows initiative, and shows a foe only once seen (%s)" % str(ids))
	t.check(list[0]["acting"] and list.filter(func(e): return e["acting"]).size() == 1, "one acting entry: the current actor")
	var next: Array = list.filter(func(e): return e["next"])
	t.check(next.size() == 1 and next[0]["id"] == _hero(2)["id"], "the next hero to act is marked, the downed one passes (%s)" % str(next.map(func(e): return e["id"])))
	var ea: Dictionary = list.filter(func(e): return e["id"] == a)[0]
	t.check(ea["bloodied"] and not ea["hero"] and "Bloodied" in TurnBar.chip_words(ea), "a Bloodied foe is marked: %s" % TurnBar.chip_words(ea))
	t.check(list.filter(func(e): return e["id"] == _hero(1)["id"])[0]["down"], "a downed hero is marked down")
	# while a creature's turn plays back, the bar shows it acting
	var shown := TurnBar.entries_from_state(b, seen, 1, func(i): return Color.WHITE)
	t.check(shown.filter(func(e): return e["acting"])[0]["id"] == b, "the creature shown acting is the one lit")
	GameState.mode = "explore"
	t.check(TurnBar.entries_from_state("", seen, 1, func(i): return Color.WHITE).is_empty(), "no bar outside a fight")


## The pass criterion: the turn bar with 12 combatants fits and overlaps nothing at
## 1280x720, 1280x800, 1920x1080 (and 1600x900) and UI scales 0.75-2.0.
static func _test_turn_bar_layout(t: Node) -> void:
	var problems: Array = []
	var twelve: Array = []
	for i in 12:
		var hero := i % 3 == 0
		twelve.append({"id": "x%d" % i, "name": "Bartholomew Underhill" if hero else "eyeless reveller of the deep", "hero": hero, "color": Color.SKY_BLUE,
			"hp": 3 + i, "max_hp": 12, "bloodied": i % 4 == 1, "down": i == 5, "dead": false, "acting": i == 2, "next": i == 3,
			"yours": hero, "hot_seat": true, "key": "goblin", "cls": "Fighter"})
	for size in SIZES:
		for scale in SCALES:
			var hud := Hud.new()
			var frame: Control = t._ui_frame(hud, size, scale)
			hud.show_party([{"name": "Mara", "title": "Human Fighter", "hp": 3, "max_hp": 12, "ac": 16, "potions": 1, "potion_name": "a potion of healing", "hit_dice": 1, "cond": "ok", "acting": true, "mine": true}])
			hud.show_banner("Round 12  ·  Your turn, Bartholomew Underhill: 6 moves, attack ready", true)
			hud.show_confirm("Leaving the eyeless reveller's reach gives it a free swing (an opportunity attack). X: Disengage first.")
			hud.show_hint("move", Hints.text("move"))
			hud.turn_bar.show_entries(twelve, 12)
			var dcfg := ConfigFile.new()
			dcfg.set_value("ui", "scale", scale)
			var dice := DiceRoller.create(frame, Presenter.new(), dcfg)
			hud.attach_dice(dice)
			await t._settle()
			hud._relayout()
			await t._settle()
			dice.set_top_limit(hud.dice_top_limit())
			dice.set_lift(hud.bottom_reserve())
			var where := "%dx%d scale %.2f" % [size.x, size.y, scale]
			var area := Rect2(Vector2.ZERO, size)
			var bar := hud.turn_bar.get_global_rect()
			var map_area := Rect2(Vector2.ZERO, Vector2(size.x - hud.side_width, size.y))
			var rects: Dictionary = hud.blocks()   # 0.9.0: the HUD at the edges
			if hud.hint_holder.visible:
				problems.append("the hint shows under the question at %s" % where)   # it waits while the question is up
			dice.yielding = not dice.fits_with(hud.dice_lift(false))   # as FightView does: no room, it steps aside
			if dice.footprint().size != Vector2.ZERO:
				rects["dice"] = dice.footprint()
			if not t._inside(bar, map_area):
				problems.append("bar %s leaves the map area %s at %s" % [bar, map_area, where])
			var keys := rects.keys()
			for i in keys.size():
				if not t._inside(rects[keys[i]], area):
					problems.append("%s %s off screen at %s" % [keys[i], rects[keys[i]], where])
				for j in range(i + 1, keys.size()):
					if rects[keys[i]].grow(-0.5).intersects(rects[keys[j]].grow(-0.5)):
						problems.append("%s overlaps %s at %s" % [keys[i], keys[j], where])
			var chips := 0
			var last_end := -1.0
			for i in 12:
				var c: Control = hud.turn_bar.chip_of("x%d" % i)
				if c == null:
					continue
				chips += 1
				var r := c.get_global_rect()
				if r.position.x < last_end - 0.5 or not t._inside(r, bar.grow(1.0)):
					problems.append("chip %d out of place at %s" % [i, where])
				last_end = r.end.x
			if chips != 12:
				problems.append("%d chips at %s" % [chips, where])
			hud.show_confirm("")
			dice.yielding = not dice.fits_with(hud.dice_lift(false))
			await t._settle()
			var hint := hud.hint_panel.get_global_rect()
			dice.set_top_limit(hud.dice_top_limit())
			dice.set_lift(hud.bottom_reserve())
			for k in hud.blocks():
				if k != "hint" and hud.blocks()[k].grow(-0.5).intersects(hint.grow(-0.5)):
					problems.append("the hint callout overlaps %s at %s" % [k, where])
			if not dice.fits_with(hud.hint_height()):
				hud.yield_hint(true)   # as FightView does while a roll shows: the hint steps aside
				await t._settle()
				dice.set_lift(hud.bottom_reserve())
				if hud.hint_holder.visible:
					problems.append("no room for the roller and the hint shows anyway at %s" % where)
			var die := dice.footprint()
			if (hud.hint_holder.visible and die.intersects(hint)) or die.intersects(bar) or die.intersects(hud.banner.get_global_rect()) or not t._inside(die, area):
				problems.append("the dice roller %s covers the hint %s (%s), bar %s or banner %s at %s" % [die, hint, hud.hint_holder.visible, bar, hud.banner.get_global_rect(), where])
			if roundi(DiceRoller.LINE_PX * dice.scale.x) < 9:
				problems.append("the roller's text under 9 px at %s" % where)
			hud.yield_hint(false)
			if not hud.hint_holder.visible or hint.intersects(bar) or hint.intersects(hud.banner.get_global_rect()) or not t._inside(hint, area):
				problems.append("with the question gone, the hint is back but overlaps or is hidden at %s" % where)
			frame.queue_free()
	t.check(problems.is_empty(), "the turn bar with 12 fits, in order, and nothing overlaps at every size and scale: %s" % str(problems.slice(0, 6)))


## The pass criterion (Steam Deck): no text in the HUD under 12 px at 1280x800 and UI scale
## 1.0, nor under 9 px at 0.75. Walks every visible Control of the HUD, the map's tooltip
## and the dice roller (which draws its own text: DiceRoller.LINE_PX at its scale).
static func _test_font_sizes(t: Node) -> void:
	for pair in [[1.0, 12], [0.75, 9]]:
		var scale: float = pair[0]
		var least: int = pair[1]
		var hud := Hud.new()
		var frame: Control = t._ui_frame(hud, Vector2(1280, 800), scale)
		var tip := MapTooltip.new()
		tip.theme = UiTheme.build(scale)
		frame.add_child(tip)
		tip.show_at(Vector2(200, 200), "Goblin  ·  Bloodied, awake\nClick: attack")
		var dcfg := ConfigFile.new()
		dcfg.set_value("ui", "scale", scale)
		var dice := DiceRoller.create(frame, Presenter.new(), dcfg)
		hud.show_party([{"name": "Mara", "title": "Human Fighter", "hp": 3, "max_hp": 12, "ac": 16, "potions": 1, "potion_name": "a potion of healing", "hit_dice": 1, "cond": "ok", "acting": true, "mine": true, "level": 2, "xp": 300, "xp_next": 900, "second_wind": 1, "second_wind_max": 2}])
		hud.show_banner("Round 3  ·  Your turn, Mara: 6 moves, attack ready", true)
		hud.show_confirm("End the turn with 6 moves and the action unused?")
		hud.show_hint("move", Hints.text("move"))
		hud.show_host("Hosting on port 24565")
		hud.show_where("The Hollow Hill  ·  Level 2")
		var entries: Array = []
		for i in 12:
			entries.append({"id": "x%d" % i, "name": "Goblin %d" % i, "hero": i < 2, "color": Color.WHITE, "hp": 5, "max_hp": 10, "bloodied": true,
				"down": false, "dead": false, "acting": i == 0, "next": i == 1, "yours": i == 0, "hot_seat": true, "key": "", "cls": ""})
		hud.turn_bar.show_entries(entries, 3)
		hud.log_label.add_entry({"kind": "combat", "text": "The goblin hisses."})
		hud.log_label.add_entry({"kind": "gm", "text": "Cold air spills down the stair."})
		await t._settle()
		var small: Array = []
		var seen := 0
		for root in [hud, tip]:
			for c in _controls(root):
				var px := _font_px(c)
				if px < 0:
					continue
				seen += 1
				if px < least:
					small.append("%s '%s' %d px" % [c.get_class(), str(c.get("text")).left(24), px])
		var drawn := roundi(DiceRoller.LINE_PX * dice.scale.x)
		if drawn < least:
			small.append("dice roller lines %d px" % drawn)
		t.check(small.is_empty() and seen > 15, "HUD text at 1280x800, scale %.2f is %d px or more (%d texts): %s" % [scale, least, seen, str(small.slice(0, 6))])
		frame.queue_free()


## Every visible Control under `root` (itself included).
static func _controls(root: Node) -> Array:
	var out: Array = []
	if root is Control and not (root as Control).is_visible_in_tree():
		return out
	if root is Control:
		out.append(root)
	for c in root.get_children():
		out.append_array(_controls(c))
	return out


## The pixel size of the text a Control shows, or -1 if it shows none (scaled by its
## canvas transform, as the screen draws it).
static func _font_px(c: Control) -> int:
	var px := -1
	if c is Label:
		px = c.get_theme_font_size("font_size") if (c as Label).text != "" else -1
	elif c is RichTextLabel:
		px = c.get_theme_font_size("normal_font_size") if (c as RichTextLabel).get_parsed_text() != "" else -1
	elif c is Button:
		px = c.get_theme_font_size("font_size") if (c as Button).text != "" else -1
	elif c is LineEdit:
		px = c.get_theme_font_size("font_size")
	if px < 0:
		return -1
	return roundi(px * c.get_global_transform_with_canvas().get_scale().y)


# --- fast enemy turns ----------------------------------------------------------------------

static func _test_presenter_speed(t: Node) -> void:
	var p := Presenter.new()
	var step := {"type": "moved", "actor": "m3", "from": Vector2i(0, 0), "to": Vector2i(1, 0)}
	var mine := {"type": "moved", "actor": "h1", "from": Vector2i(0, 0), "to": Vector2i(1, 0)}
	t.check(is_equal_approx(p.duration_of(step), Presenter.DURATIONS["moved"]), "normal: a creature's step takes its time")
	p.enemy_speed = "fast"
	t.check(is_equal_approx(p.duration_of(step), Presenter.DURATIONS["moved"] / Presenter.ENEMY_FAST) and is_equal_approx(p.duration_of(mine), Presenter.DURATIONS["moved"]),
		"fast: creatures' events quicker, heroes' as before")
	p.enemy_speed = "instant"
	t.check(p.duration_of(step) == 0.0 and p.duration_of(mine) > 0.0, "instant: creatures' events take no time")
	# instant playback lands a whole creature turn in one frame, and still plays every event
	var played: Array = []
	p.played.connect(func(ev): played.append(ev["type"]))
	var truth := func(): return {"m3": Vector2i(3, 0), "h1": Vector2i(5, 0)}
	p.visual = {"m3": Vector2(0, 0), "h1": Vector2(5, 0)}
	for i in 3:
		p.push({"type": "moved", "actor": "m3", "from": Vector2i(i, 0), "to": Vector2i(i + 1, 0)})
	p.push({"type": "attack", "attacker": "m3", "attacker_key": "goblin", "target": "h1", "hit": true, "crit": false, "damage": 3, "natural": 14})
	p.advance(0.016, truth)
	t.check(played.size() == 4 and not p.busy(), "instant: a creature's three steps and its blow play in one frame (%s)" % str(played))
	# hurry: a key lands the creatures' part at normal speed too, then heroes play as usual
	p.enemy_speed = "normal"
	played.clear()
	for i in 3:
		p.push({"type": "moved", "actor": "m3", "from": Vector2i(i, 0), "to": Vector2i(i + 1, 0)})
	p.push({"type": "moved", "actor": "h1", "from": Vector2i(5, 0), "to": Vector2i(6, 0)})
	p.advance(0.01, truth)
	t.check(p.creatures_playing() and p.shown_actor == "m3", "while a creature's turn plays, it is the one shown acting")
	p.hurry()
	p.advance(0.01, truth)
	t.check(played.size() == 3 and p.busy() and p.shown_actor == "h1", "a key lands the creature's moves at once; the hero's move then plays (%s)" % str(played))
	p.advance(1.0, truth)
	t.check(not p.busy() and p.shown_actor == "", "idle: nobody shown acting")
	t.check(Presenter.actor_of({"type": "save", "by": "h2", "actor": "m1"}) == "h2" and Presenter.is_creature_event({"type": "ranged_attack", "attacker": "m9"}), "who an event is the doing of")


# --- the risky-move question -------------------------------------------------------------------

static func _test_risk_guard(t: Node) -> void:
	var g := RiskGuard.new()
	t.check(not g.ask("move:1,0", "", 1000), "a safe move goes at once")
	t.check(g.ask("move:1,0", "risky", 1000) and g.question(1500) == "risky", "a risky one asks first")
	t.check(not g.ask("move:1,0", "risky", 2000) and g.pending.is_empty(), "the same action again within a few seconds goes")
	t.check(g.ask("move:1,0", "risky", 3000) and g.ask("move:0,1", "risky", 3100), "another action is asked about on its own")
	t.check(g.ask("move:0,1", "risky", 3100 + RiskGuard.CONFIRM_MS + 1) and g.question(3100 + RiskGuard.CONFIRM_MS + 2) == "risky", "a late second press asks again")
	g.enabled = false
	t.check(not g.ask("move:0,1", "risky", 9000), "off (Settings, or Don't ask again, or a bot): never asks")
	_arena(["fighter", "rogue"])
	var hero := _hero(0)
	var gob := _creature("goblin", hero["pos"] + Vector2i(1, 0))
	_fight(str(hero["id"]))
	var away: Array = [Vector2i(hero["pos"]) + Vector2i(-1, 0)]
	t.check("free swing" in RiskGuard.path_risk(hero, away), "stepping out of a foe's reach: asks (%s)" % RiskGuard.path_risk(hero, away))
	t.check(Glyphs.tag("disengage") in RiskGuard.path_risk(hero, away), "the question names Disengage's button by its glyph tag (the device's own picture)")
	GameState.move_monster(gob, Vector2i(hero["pos"]) + Vector2i(3, 0))
	var toward: Array = [Vector2i(hero["pos"]) + Vector2i(1, 0), Vector2i(hero["pos"]) + Vector2i(2, 0)]
	t.check(RiskGuard.path_risk(hero, toward) == "", "walking up to a foe leaves nobody's reach: no question (as the rules: no opportunity attack)")
	GameState.move_monster(gob, Vector2i(hero["pos"]) + Vector2i(1, 0))
	t.check(RiskGuard.path_risk(hero, away, func(_p, _a): return false) == "", "a foe the party can't see is no reason to ask")
	GameState.monsters[gob]["has_reaction"] = false
	t.check(RiskGuard.path_risk(hero, away) == "", "a foe with its Reaction spent can't swing: no question")
	GameState.monsters[gob]["has_reaction"] = true
	hero["disengaged"] = true
	t.check(RiskGuard.path_risk(hero, away) == "", "Disengaged: no question")
	hero["disengaged"] = false
	GameState._remove_monster(gob)
	var friend := _hero(1)
	friend["pos"] = Vector2i(hero["pos"]) + Vector2i(1, 1)
	friend["hp"] = 0
	friend["stable"] = false
	GameState._rebuild_indexes()
	var leave: Array = [Vector2i(hero["pos"]) + Vector2i(-1, 0), Vector2i(hero["pos"]) + Vector2i(-2, 0)]
	t.check("dying" in RiskGuard.path_risk(hero, leave), "walking away from a dying friend nobody else stands by: asks")
	t.check(RiskGuard.path_risk(hero, [Vector2i(hero["pos"]) + Vector2i(0, 1)]) == "", "staying beside them: no question")
	friend["stable"] = true
	t.check(RiskGuard.path_risk(hero, leave) == "", "a stable friend: no question")
	t.check("End the turn" in RiskGuard.end_turn_risk(hero), "ending a turn with moves and the action left: asks")
	hero["has_action"] = false
	t.check(RiskGuard.end_turn_risk(hero) == "", "the action used: ends at once")
	GameState.mode = "explore"
	t.check(RiskGuard.path_risk(hero, leave) == "" and RiskGuard.end_turn_risk(hero) == "", "outside a fight: never asks")


static func _test_fight_settings(t: Node) -> void:
	var path := "user://test_fight_settings.cfg"
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	var cfg := Settings.load_config(path)
	t.check(Settings.follow_turns(cfg) and Settings.confirm_risky(cfg) and Settings.enemy_speed(cfg) == "normal", "defaults: follow turns, ask before a risky move, normal enemy turns")
	cfg.set_value("controls", "enemy_speed", "ludicrous")
	t.check(Settings.enemy_speed(cfg) == "normal", "an unknown enemy speed reads as normal")
	cfg.set_value("controls", "enemy_speed", "normal")
	var screen := SettingsScreen.new(cfg)
	t.add_child(screen)
	var seen: Array = []
	screen.changed.connect(func(section, key): seen.append("%s/%s" % [section, key]))
	screen.open(false)
	t.check(screen.fight.follow_check.button_pressed and screen.fight.confirm_check.button_pressed and screen.fight.speed_option.selected == 0, "the screen shows the fight settings")
	screen.fight.speed_option.select(2)
	screen.fight.speed_option.item_selected.emit(2)
	screen.fight.follow_check.button_pressed = false
	screen.fight.confirm_check.button_pressed = false
	t.check(Settings.enemy_speed(cfg) == "instant" and not Settings.follow_turns(cfg) and not Settings.confirm_risky(cfg)
		and seen.has("controls/enemy_speed") and seen.has("ui/follow_turns") and seen.has("controls/confirm_risky"), "changes are saved and reported so they apply live (%s)" % str(seen))
	Settings.save_config(cfg, path)
	var again := Settings.load_config(path)
	t.check(Settings.enemy_speed(again) == "instant" and not Settings.follow_turns(again), "and survive a reload")
	screen.queue_free()


# --- in the game ----------------------------------------------------------------------------

## The real main scene: the default zoom, the turn bar in a fight, the camera following a
## creature's turn and back, the risky step asked about by keys and gone through on the
## second press, "Don't ask again", and the settings applied live.
static func _test_in_the_game(t: Node) -> void:
	var main: Node = load("res://scenes/main.tscn").instantiate()
	main.set("save_choices", false)
	t.add_child(main)
	await t._settle()
	main.seed_edit.text = "4242"
	main.heroes_spin.value = 2
	main._start_local()
	await t._settle()
	var mv: Node2D = main.map_view
	t.check(is_equal_approx(mv.zoom_level, mv.fit_zoom()) and mv.fit_zoom() >= 1.0, "a new game starts at the window's default zoom (%.2f)" % mv.zoom_level)
	_arena(["fighter", "rogue"])
	var hero := _hero(0)
	var gob := _creature("goblin", hero["pos"] + Vector2i(1, 0))
	_fight(str(hero["id"]))
	main.fight.guard.enabled = true
	main.map_view.presenter.clear()
	main.controlled_id = ""
	main._on_state_changed()
	for i in 6:
		await t.get_tree().process_frame
	t.check(main.hud.turn_bar.visible and main.hud.turn_bar.chip_of(gob) != null and main.hud.turn_bar.chip_of(str(hero["id"])) != null, "in a fight the turn bar shows the heroes and the seen foe")
	t.check(main.hud.top_reserve() > 0.0 and mv.top_reserve > 0.0, "the camera keeps the hero below the turn bar")
	# a step out of the goblin's reach: asked first, nothing sent; the same key again goes
	var start: Vector2i = hero["pos"]
	await t._press(KEY_A)
	t.check(GameState.players[hero["id"]]["pos"] == start and main.hud.confirm_panel.visible and "free swing" in main.hud.confirm_label.text, "a risky step asks first and sends nothing")
	t.check(not "{{" in main.hud.confirm_label.text and ("[img" in main.hud.confirm_label.text or "[b]" in main.hud.confirm_label.text),
		"the question shows Disengage's button as a picture, not a tag")
	await t._press(KEY_A)
	t.check(GameState.players[hero["id"]]["pos"] == start + Vector2i(-1, 0) and not main.hud.confirm_panel.visible, "the same key again goes")
	# Esc answers "stay"
	hero["pos"] = start
	hero["moves_left"] = 6
	GameState.monsters[gob]["has_reaction"] = true
	GameState._rebuild_indexes()
	main._on_state_changed()
	await t._press(KEY_A)
	t.check(main.hud.confirm_panel.visible, "asked again")
	await t._press(KEY_ESCAPE)
	t.check(not main.hud.confirm_panel.visible and not main.pause_menu.visible and GameState.players[hero["id"]]["pos"] == start, "Esc stays (and opens no menu)")
	# "Don't ask again" turns the question off and saves it in the settings
	await t._press(KEY_A)
	main.hud.confirm_never.button_pressed = true
	t.check(not main.fight.guard.enabled and not Settings.confirm_risky(main.cfg), "Don't ask again: off, in settings too")
	main.cfg.set_value("controls", "confirm_risky", true)
	main._on_setting_changed("controls", "enemy_speed")
	t.check(main.fight.guard.enabled, "and back on from the settings")
	main.fight.cancel()
	await t._settle()
	# the camera eases to a creature whose turn plays back, and back to the hero after
	var far_one := _creature("wolf", start + Vector2i(14, -6))
	GameState._rebuild_indexes()
	mv.presenter.clear()
	await t._settle()
	mv.presenter.visual[far_one] = Vector2(GameState.monsters[far_one]["pos"])
	mv.presenter.push({"type": "moved", "actor": far_one, "from": GameState.monsters[far_one]["pos"], "to": GameState.monsters[far_one]["pos"] + Vector2i(-1, 0)})
	mv.presenter.push({"type": "moved", "actor": far_one, "from": GameState.monsters[far_one]["pos"] + Vector2i(-1, 0), "to": GameState.monsters[far_one]["pos"]})
	mv.presenter.advance(0.01, mv._truth)
	if mv.shows_creature(GameState.monsters[far_one]["pos"], true):
		t.check(mv.camera_subject() == far_one, "a creature's turn on screen: the camera follows it")
	mv.follow_turns = false
	t.check(mv.camera_subject() == mv.focus_id, "Follow turns off: the camera stays on your hero")
	mv.follow_turns = true
	mv.presenter.advance(5.0, mv._truth)
	t.check(mv.camera_subject() == GameState.current_actor(), "after it, back to the hero whose turn it is")
	var cam := Vector2(100, 100)
	t.check(mv.keep_in_view(cam, cam + Vector2(10, 10)) == cam, "a creature already in the middle of the view: the camera stays")
	t.check(mv.keep_in_view(cam, cam + Vector2(5000, 0)).x > cam.x, "one far off: the camera moves toward it")
	mv.peek(gob)
	t.check(mv.camera_subject() == gob, "a click on a chip centres the view on that creature for a moment")
	main.hud.turn_bar.hovered.emit(gob)
	t.check(mv.highlight_id == gob, "hovering a chip lights its creature on the map")
	main.hud.turn_bar.hovered.emit("")
	# enemy speed applies live
	main.cfg.set_value("controls", "enemy_speed", "fast")
	main._on_setting_changed("controls", "enemy_speed")
	t.check(mv.presenter.enemy_speed == "fast", "the enemy turn speed applies at once")
	main.cfg.set_value("controls", "enemy_speed", "normal")
	main._on_setting_changed("controls", "enemy_speed")
	mv.zoom_by(1.0)
	t.check(mv.zoom_level > mv.fit_zoom() - 0.01, "the wheel still zooms")
	main._leave_game()
	main.queue_free()
	for i in 20:   # let its sounds stop before the suite quits (no leaked playbacks)
		await t.get_tree().process_frame
