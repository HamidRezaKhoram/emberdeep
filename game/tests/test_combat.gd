class_name CombatTests
extends RefCounted
## Tests for combat choices (roadmap G7): ranged attacks with range, line of sight and
## Disadvantage, Sacred Flame's saving throw, opportunity attacks and Reactions,
## Disengage, Second Wind and its short-rest recovery, potions as a Bonus Action,
## Sneak Attack with a bow, creatures' ranged attacks, ownership and turns, replays,
## saves, and the presentation hooks. Every rule cites SRD 5.2.1 in game/data/ and in
## GameState. Run from test_main.gd: CombatTests.run(self). `t` is the test node.

const FAR := Vector2i(1000, 1000)   # the arena: a big open floor far from the real map


static func run(t: Node) -> void:
	_test_combat_data(t)
	_test_squares_and_sight(t)
	_test_ranged_range_and_disadvantage(t)
	_test_ranged_rolls(t)
	_test_ranged_intent(t)
	_test_sacred_flame(t)
	_test_fire_bolt_damage(t)
	_test_sneak_attack_with_a_bow(t)
	_test_turns_and_ownership(t)
	_test_opportunity_attacks(t)
	_test_disengage(t)
	_test_hero_opportunity_attacks(t)
	_test_second_wind(t)
	_test_potion_is_a_bonus_action(t)
	_test_creature_ranged_attacks(t)
	_test_combat_replays(t)
	_test_combat_save_migration(t)
	_test_combat_presentation(t)
	_test_combat_hints_and_hud(t)


# --- the arena ----------------------------------------------------------------------------

## A new game whose heroes (one per class id) stand in a 40 x 15 open hall at FAR, with a
## wall at x = FAR.x + 20 from y = FAR.y + 0 to FAR.y + 9 (a gap below it). No rooms, so
## sight is the sight_tiles rule. Heroes stand at FAR + (2 + 2i, 12).
static func _arena(classes: Array) -> void:
	var names: Array = []
	var choices: Array = []
	for i in classes.size():
		names.append("H%d" % (i + 1))
		choices.append({"class": classes[i]})
	GameState.new_game(4040, names, 1, choices, "")
	var g := DungeonGenerator.new(4040)
	for x in range(-1, 41):
		for y in range(-1, 16):
			var p := FAR + Vector2i(x, y)
			g.tiles[p] = DungeonGenerator.Tile.WALL if x < 0 or x > 39 or y < 0 or y > 14 else DungeonGenerator.Tile.FLOOR
	for y in 10:
		g.tiles[FAR + Vector2i(20, y)] = DungeonGenerator.Tile.WALL
	GameState.dungeon = g
	for i in GameState.player_order.size():
		GameState.players[GameState.player_order[i]]["pos"] = FAR + Vector2i(2 + 2 * i, 12)


## A creature of `key` at p (FAR-relative), awake or asleep, with a lot of HP unless given.
static func _creature(key: String, p: Vector2i, awake: bool = true, hp: int = 500) -> String:
	var spec := GameData.monster(key)
	var id := "m%d" % GameState._next_id
	GameState._next_id += 1
	GameState.monsters[id] = {"id": id, "key": key, "name": spec.name, "pos": FAR + p, "hp": hp, "max_hp": hp, "ac": spec.ac,
		"attack_bonus": spec.attack_bonus, "damage": spec.damage, "speed": spec.speed, "dex": spec.dex, "awake": awake,
		"room": -1, "lost_turns": 0, "has_reaction": true}
	if spec.ranged != null:
		GameState.monsters[id]["ranged"] = spec.ranged.duplicate()
	GameState._rebuild_indexes()
	return id


## A fight with the heroes first in initiative, then the creatures; `first`'s turn.
static func _fight(first: String = "") -> void:
	GameState.mode = "combat"
	GameState.round_num = 1
	GameState.initiative = GameState.player_order.duplicate()
	for id in GameState.monsters:
		if GameState.monsters[id]["awake"]:
			GameState.initiative.append(id)
	GameState._init_order.clear()
	for i in GameState.initiative.size():
		GameState._init_order[GameState.initiative[i]] = [30 - i, 10]
	GameState.turn_index = maxi(0, GameState.initiative.find(first)) if first != "" else 0
	var cur: Dictionary = GameState.players.get(GameState.current_actor(), {})
	if not cur.is_empty():
		cur["moves_left"] = int(cur["speed"])
		cur["has_action"] = true
		cur["has_bonus_action"] = true
		cur["has_reaction"] = true
		cur["disengaged"] = false
	for hid in GameState.players:
		GameState.players[hid]["sneak_used"] = false   # a new turn


static func _hero(i: int) -> Dictionary:
	return GameState.players[GameState.player_order[i]]


static func _last(type: String) -> Dictionary:
	for i in range(GameState.recent_events.size() - 1, -1, -1):
		if GameState.recent_events[i]["type"] == type:
			return GameState.recent_events[i]
	return {}


static func _count(type: String, since_seq: int) -> int:
	return GameState.recent_events.filter(func(e): return e["type"] == type and int(e["seq"]) > since_seq).size()


# --- data -----------------------------------------------------------------------------------

static func _test_combat_data(t: Node) -> void:
	t.check(GameData.errors.is_empty(), "game data loads without errors (%s)" % str(GameData.errors))
	var fb := GameData.spell("fire_bolt")
	var sf := GameData.spell("sacred_flame")
	t.check(fb != null and fb.range == 120 and fb.kind == "attack" and fb.damage == "1d10" and fb.damage_type == "fire", "Fire Bolt: 120 ft, a ranged spell attack, 1d10 fire (SRD 5.2.1)")
	t.check(sf != null and sf.range == 60 and sf.kind == "save" and sf.save == "dex" and sf.damage == "1d8" and sf.damage_type == "radiant", "Sacred Flame: 60 ft, a Dexterity save, 1d8 radiant (SRD 5.2.1)")
	var bow := GameData.weapon("shortbow")
	t.check(bow != null and bow.is_ranged() and bow.normal_range == 80 and bow.long_range == 320 and bow.damage == "1d6", "Shortbow: 1d6, range 80/320 (SRD 5.2.1)")
	t.check(not GameData.weapon("greatsword").is_ranged(), "a melee weapon has no range")
	var by_class := {}
	for cls in ["fighter", "rogue", "cleric", "wizard"]:
		by_class[cls] = Character.build({"class": cls})
		by_class[cls].merge({"class_id": cls}, true)
	var rogue: Dictionary = by_class["rogue"]
	var ro := Character.ranged_option(rogue)
	var dex := Rules.ability_modifier(int(rogue["abilities"]["dex"]))
	t.check(ro["kind"] == "weapon" and int(ro["bonus"]) == 2 + dex and ro["damage"] == "1d6%+d" % dex and int(ro["normal"]) == 16 and int(ro["long"]) == 64,
		"the Rogue's shortbow: Dexterity + proficiency to hit and to damage, 16/64 squares (%s)" % str(ro))
	var wiz: Dictionary = by_class["wizard"]
	var wo := Character.ranged_option(wiz)
	var int_mod := Rules.ability_modifier(int(wiz["abilities"]["int"]))
	t.check(wo["kind"] == "attack" and int(wo["bonus"]) == 2 + int_mod and wo["damage"] == "1d10" and int(wo["normal"]) == 24 and int(wo["long"]) == 24,
		"the Wizard's Fire Bolt: Intelligence + proficiency, 1d10, 24 squares (%s)" % str(wo))
	var cle: Dictionary = by_class["cleric"]
	var co := Character.ranged_option(cle)
	var wis := Rules.ability_modifier(int(cle["abilities"]["wis"]))
	t.check(co["kind"] == "save" and int(co["dc"]) == 8 + 2 + wis and co["save"] == "dex" and int(co["long"]) == 12,
		"the Cleric's Sacred Flame: save DC 8 + Wisdom + proficiency = %d, 12 squares (%s)" % [8 + 2 + wis, str(co)])
	t.check(Character.ranged_option(by_class["fighter"]).is_empty(), "the Fighter has no ranged option")
	t.check(Character.second_wind_max(by_class["fighter"]) == 2 and int(by_class["fighter"]["second_wind"]) == 2, "a level-1 Fighter has 2 Second Winds (SRD 5.2.1 Fighter table)")
	t.check(Character.second_wind_max(rogue) == 0 and Character.second_wind_max(wiz) == 0, "other classes have none")
	t.check(Character.sneak_attack_dice(rogue, true) == "1d6", "Sneak Attack works with the Rogue's shortbow (a Ranged weapon)")
	var gob := GameData.monster("goblin")
	t.check(gob.ranged != null and int(gob.ranged["attack_bonus"]) == 4 and gob.ranged["damage"] == "1d6+2" and int(gob.ranged["normal"]) == 80 and int(gob.ranged["long"]) == 320, "Goblin Warrior's Shortbow from its SRD stat block")
	t.check(GameData.monster("bandit").ranged["damage"] == "1d8+1" and GameData.monster("kobold_warrior").ranged["normal"] == 20 and GameData.monster("ogre").ranged["normal"] == 30, "Bandit's crossbow, Kobold's thrown dagger, Ogre's javelin")
	t.check(GameData.monster("hobgoblin_warrior").ranged == null and GameData.monster("wolf").ranged == null, "no ranged attack where the stat block has none (or two kinds of dice)")
	# validation: a class naming an unknown ranged option is an error, and falls back to none
	var errs: Array[String] = []
	var raw = JSON.parse_string(FileAccess.get_file_as_string(GameData.SPELLS_PATH))
	raw["spells"]["fire_bolt"]["level"] = 4   # the curated list stops at level 3 (0.8.0)
	raw["spells"]["sacred_flame"]["kind"] = "zap"
	var sp1 := GameData.SpellSpec.new(GameData._Reader.new(raw["spells"]["fire_bolt"], "spells.fire_bolt", errs))
	var sp2 := GameData.SpellSpec.new(GameData._Reader.new(raw["spells"]["sacred_flame"], "spells.sacred_flame", errs))
	t.check(errs.size() == 2 and sp2.kind == "attack" and sp1.range == 120, "spells.json: a spell above level 3 and an unknown kind are reported (%s)" % str(errs))


static func _test_squares_and_sight(t: Node) -> void:
	t.check(Rules.squares_between(Vector2i(0, 0), Vector2i(3, 1)) == 3 and Rules.squares_between(Vector2i(0, 0), Vector2i(-2, -2)) == 2, "range counts squares, a diagonal as one")
	_arena(["rogue"])
	var a := FAR + Vector2i(18, 5)
	t.check(GameState.can_see(a, FAR + Vector2i(14, 5)), "an open line in sight: seen")
	t.check(not GameState.can_see(a, FAR + Vector2i(22, 5)), "a wall in between: not seen")
	t.check(not GameState.can_see(FAR + Vector2i(2, 12), FAR + Vector2i(2 + GameData.balance.sight_tiles + 1, 12)), "beyond sight_tiles in the dark: not seen")


# --- ranged attacks ------------------------------------------------------------------------------

static func _test_ranged_range_and_disadvantage(t: Node) -> void:
	_arena(["rogue", "fighter"])
	var rogue := _hero(0)
	var keep := GameData.balance.sight_tiles
	GameData.balance.sight_tiles = 80   # a lit hall: sight is no limit here
	var near := _creature("zombie", Vector2i(10, 12))          # 8 squares: normal range
	var check := GameState.ranged_check(rogue, near)
	t.check(check["ok"] and int(check["mode"]) == 0 and check["reasons"].is_empty(), "within normal range, nothing near: a plain roll (%s)" % str(check))
	GameState.move_monster(near, FAR + Vector2i(2 + 20, 13))   # 20 squares: beyond 80 ft, within 320
	check = GameState.ranged_check(rogue, near)
	t.check(check["ok"] and int(check["mode"]) == -1 and "beyond 80 ft" in check["reasons"], "beyond normal range: Disadvantage (SRD 5.2.1 Ranged Attacks) (%s)" % str(check))
	GameData.balance.sight_tiles = keep
	check = GameState.ranged_check(rogue, near)
	t.check(not check["ok"] and "see" in check["why"], "in the dark beyond sight: no shot (%s)" % check["why"])
	GameData.balance.sight_tiles = 80
	var wizard_like := rogue.duplicate(true)
	wizard_like["class_id"] = "cleric"   # Sacred Flame: 60 ft only
	wizard_like.erase("equipped")   # 0.11.0: not the rogue's shortbow in hand
	t.check(not GameState.ranged_check(wizard_like, near)["ok"], "beyond long range (a spell's only range): refused")
	GameState.move_monster(near, FAR + Vector2i(2 + 6, 12))
	var foe := _creature("goblin", Vector2i(3, 11))              # diagonal: within 5 feet
	check = GameState.ranged_check(rogue, near)
	t.check(int(check["mode"]) == -1 and "a foe within 5 ft" in check["reasons"], "an awake foe within 5 feet (even diagonally): Disadvantage (%s)" % str(check))
	GameState.monsters[foe]["awake"] = false
	GameState._rebuild_indexes()
	check = GameState.ranged_check(rogue, near)
	t.check(int(check["mode"]) == 0, "a sleeping foe next to you can't see you: no Disadvantage")
	t.check(int(GameState.ranged_check(wizard_like, near)["mode"]) == 0, "a saving-throw spell never has Disadvantage")
	# line of sight: the wall at x = 20, rows 0-9
	rogue["pos"] = FAR + Vector2i(18, 5)
	var hidden := _creature("zombie", Vector2i(22, 5))
	check = GameState.ranged_check(rogue, hidden)
	t.check(not check["ok"] and "can't see" in check["why"], "a wall blocks the line of sight: no shot (%s)" % check["why"])
	GameState.move_monster(hidden, FAR + Vector2i(22, 12))
	rogue["pos"] = FAR + Vector2i(18, 12)
	t.check(GameState.ranged_check(rogue, hidden)["ok"], "past the wall's end: a clear shot")
	var targets := GameState.ranged_targets(rogue)
	t.check(targets.size() >= 1 and targets[0] == hidden, "ranged_targets lists who can be hit, nearest first (%s)" % str(targets))
	GameData.balance.sight_tiles = keep


static func _test_ranged_rolls(t: Node) -> void:
	# Disadvantage keeps the lower d20: the same dice, rolled by a twin
	for s in [3, 7, 11]:
		var twin := Dice.new(s)
		var a := twin.roll_die(20)
		var b := twin.roll_die(20)
		var r := Rules.attack_roll(Dice.new(s), 0, 10, -1)
		t.check(r["natural"] == mini(a, b) and r["rolls"] == [a, b], "Disadvantage keeps the lower of two d20s (%s)" % str(r["rolls"]))


static func _test_ranged_intent(t: Node) -> void:
	_arena(["rogue", "fighter"])
	var rogue := _hero(0)
	var foe := _creature("zombie", Vector2i(9, 12), true, 500)
	_fight(rogue["id"])
	var seq := GameState.event_seq
	GameState.handle_intent(1, {"type": "ranged", "actor": rogue["id"], "target": foe})
	var ev := _last("ranged_attack")
	t.check(int(ev.get("seq", 0)) > seq and ev["attacker"] == rogue["id"] and ev["target"] == foe and ev["from"] == rogue["pos"] and ev["to"] == FAR + Vector2i(9, 12),
		"a shot is a ranged_attack event with from and to (%s)" % str(ev))
	t.check(not rogue["has_action"] and ev["with"] == "shortbow" and not ev["spell"], "it uses the action, with the shortbow")
	var hp := int(GameState.monsters[foe]["hp"])
	t.check(hp == 500 - int(ev["damage"]), "the damage lands")
	GameState.handle_intent(1, {"type": "ranged", "actor": rogue["id"], "target": foe})
	t.check(_count("ranged_attack", int(ev["seq"])) == 0 and int(GameState.monsters[foe]["hp"]) == hp, "no second shot once the action is spent")
	# out of range, bad targets: nothing but a log line, the action kept
	_fight(rogue["id"])
	for bad in ["m99999", 7, [foe], null]:
		var before := GameState.event_seq
		GameState.handle_intent(1, {"type": "ranged", "actor": rogue["id"], "target": bad})
		t.check(GameState.event_seq == before and rogue["has_action"], "a bad target changes nothing (%s)" % str(bad))
	# outside a fight: an opening shot wakes the creature and starts the fight
	_arena(["rogue"])
	rogue = _hero(0)
	var sleeper := _creature("zombie", Vector2i(8, 12), false)
	GameState._rebuild_indexes()
	GameState.mode = "explore"
	GameState.handle_intent(1, {"type": "ranged", "actor": rogue["id"], "target": sleeper})
	t.check(GameState.monsters[sleeper]["awake"] and GameState.mode == "combat", "an opening shot wakes the creature and starts a fight")
	# a kill by a shot ends the fight
	_arena(["wizard"])
	var wiz := _hero(0)
	var frail := _creature("giant_rat", Vector2i(8, 12), true, 1)
	GameState.monsters[frail]["ac"] = -50
	_fight(wiz["id"])
	GameState.handle_intent(1, {"type": "ranged", "actor": wiz["id"], "target": frail})
	t.check(not GameState.monsters.has(frail) and GameState.mode == "explore", "a Fire Bolt that fells the last foe ends the fight")
	t.check(t._invariant_error().is_empty(), "invariants hold after shots (%s)" % t._invariant_error())


static func _test_sacred_flame(t: Node) -> void:
	_arena(["cleric", "fighter"])
	var cleric := _hero(0)
	var opt := Character.ranged_option(cleric)
	var foe := _creature("zombie", Vector2i(3, 12), true, 5000)   # right beside the cleric
	var mod := Rules.ability_modifier(int(GameState.monsters[foe]["dex"]))
	var fails := 0
	var saves := 0
	var ok := true
	for i in 40:
		_fight(cleric["id"])
		var hp := int(GameState.monsters[foe]["hp"])
		GameState.handle_intent(1, {"type": "ranged", "actor": cleric["id"], "target": foe})
		var ev := _last("save")
		var dealt := hp - int(GameState.monsters[foe]["hp"])
		if ev.is_empty() or int(ev["dc"]) != int(opt["dc"]) or int(ev["modifier"]) != mod or int(ev["total"]) != int(ev["natural"]) + mod:
			ok = false
		elif ev["success"]:
			saves += 1
			ok = ok and dealt == 0 and int(ev["damage"]) == 0
		else:
			fails += 1
			ok = ok and dealt == int(ev["damage"]) and dealt >= 1 and dealt <= 8
		ok = ok and ev["success"] == (int(ev["total"]) >= int(opt["dc"])) and ev["by"] == cleric["id"] and ev["ability"] == "dex"
	t.check(ok and fails > 0 and saves > 0, "Sacred Flame: a Dexterity save against the spell save DC, 1d8 on a failure, nothing on a success (%d failed, %d saved)" % [fails, saves])
	t.check(_count("ranged_attack", 0) == 0, "Sacred Flame rolls no attack, so a foe within 5 feet doesn't matter")


static func _test_fire_bolt_damage(t: Node) -> void:
	_arena(["wizard"])
	var wiz := _hero(0)
	var foe := _creature("zombie", Vector2i(8, 12), true, 50000)
	GameState.monsters[foe]["ac"] = -50   # every roll but a natural 1 hits
	var ok := true
	var crits := 0
	for i in 200:
		_fight(wiz["id"])
		GameState.handle_intent(1, {"type": "ranged", "actor": wiz["id"], "target": foe})
		var ev := _last("ranged_attack")
		if ev["hit"]:
			var most := 20 if ev["crit"] else 10
			ok = ok and int(ev["damage"]) >= (2 if ev["crit"] else 1) and int(ev["damage"]) <= most
			crits += 1 if ev["crit"] else 0
		ok = ok and ev["spell"] and ev["with"] == "fire_bolt" and int(ev["sneak_attack"]) == 0
	t.check(ok and crits > 0, "Fire Bolt deals 1d10 (2d10 on a critical hit), no Sneak Attack (%d crits)" % crits)


static func _test_sneak_attack_with_a_bow(t: Node) -> void:
	_arena(["rogue", "fighter"])
	var rogue := _hero(0)
	var fighter := _hero(1)
	var foe := _creature("zombie", Vector2i(10, 12), true, 50000)
	GameState.monsters[foe]["ac"] = -50
	fighter["pos"] = FAR + Vector2i(11, 11)   # diagonal to the target: within 5 feet
	var sneaky := 0
	var hits := 0
	for i in 30:
		_fight(rogue["id"])
		GameState.handle_intent(1, {"type": "ranged", "actor": rogue["id"], "target": foe})
		var ev := _last("ranged_attack")
		if ev["hit"]:
			hits += 1
			sneaky += 1 if int(ev["sneak_attack"]) > 0 else 0
	t.check(hits > 20 and sneaky == hits, "a shortbow hit with an ally beside the target adds Sneak Attack (%d of %d)" % [sneaky, hits])
	_creature("goblin", Vector2i(2, 11))   # a foe within 5 feet of the rogue: Disadvantage
	sneaky = 0
	for i in 30:
		_fight(rogue["id"])
		rogue.erase("vex")   # the shortbow's Vex (Weapon Mastery, 0.8.0) would cancel the Disadvantage
		GameState.handle_intent(1, {"type": "ranged", "actor": rogue["id"], "target": foe})
		var ev := _last("ranged_attack")
		if i == 0:
			t.check(int(ev["mode"]) == -1, "the shot has Disadvantage")
		sneaky += int(ev["sneak_attack"])
	t.check(sneaky == 0, "no Sneak Attack on a roll with Disadvantage (SRD 5.2.1 Rogue)")


static func _test_turns_and_ownership(t: Node) -> void:
	_arena(["rogue", "fighter"])
	var rogue := _hero(0)
	var fighter := _hero(1)
	fighter["owner"] = 2   # a friend's hero
	var foe := _creature("zombie", Vector2i(9, 12))
	_fight(rogue["id"])
	fighter["hp"] = 3
	var h := GameState.state_hash()
	GameState.handle_intent(2, {"type": "ranged", "actor": rogue["id"], "target": foe})
	GameState.handle_intent(2, {"type": "disengage", "actor": rogue["id"]})
	GameState.handle_intent(1, {"type": "second_wind", "actor": fighter["id"]})
	t.check(GameState.state_hash() == h, "a peer can't shoot, disengage or Second Wind for a hero it doesn't own")
	GameState.handle_intent(2, {"type": "second_wind", "actor": fighter["id"]})
	GameState.handle_intent(2, {"type": "disengage", "actor": fighter["id"]})
	t.check(GameState.state_hash() == h, "not your turn: no Second Wind, no Disengage")
	_fight(fighter["id"])
	GameState.handle_intent(1, {"type": "ranged", "actor": rogue["id"], "target": foe})
	t.check(rogue["has_action"] == true and _count("ranged_attack", 0) == 0, "not your turn: no shot")
	GameState.game_over = true
	h = GameState.state_hash()
	GameState.handle_intent(2, {"type": "second_wind", "actor": fighter["id"]})
	t.check(GameState.state_hash() == h, "after a wipe nothing but talk")
	GameState.game_over = false


# --- opportunity attacks and Disengage ---------------------------------------------------------

static func _test_opportunity_attacks(t: Node) -> void:
	_arena(["fighter", "rogue"])
	var f := _hero(0)
	f["hp"] = 500
	f["max_hp"] = 500
	var foe := _creature("zombie", Vector2i(3, 12))   # right of the fighter at (2, 12)
	_fight(f["id"])
	var seq := GameState.event_seq
	GameState.handle_intent(1, {"type": "move", "dir": Vector2i.LEFT, "actor": f["id"]})   # leaves its reach
	var oa := _last("opportunity_attack")
	t.check(int(oa.get("seq", 0)) > seq and oa["attacker"] == foe and oa["target"] == f["id"] and oa["to"] == FAR + Vector2i(2, 12),
		"leaving a foe's reach provokes an opportunity attack, made before the hero leaves (%s)" % str(oa))
	var atk := _last("attack")
	t.check(atk.get("opportunity", false) and atk["attacker"] == foe and int(atk["seq"]) > int(oa["seq"]), "an attack event marked opportunity follows")
	t.check(f["pos"] == FAR + Vector2i(1, 12) and not GameState.monsters[foe]["has_reaction"], "the hero still moves; the foe's Reaction is spent")
	GameState.handle_intent(1, {"type": "move", "dir": Vector2i.RIGHT, "actor": f["id"]})   # back next to it
	seq = GameState.event_seq
	GameState.handle_intent(1, {"type": "move", "dir": Vector2i.UP, "actor": f["id"]})      # leaves again
	t.check(_count("opportunity_attack", seq) == 0, "a Reaction is once per round: no second opportunity attack")
	GameState.handle_intent(1, {"type": "move", "dir": Vector2i.UP, "actor": f["id"]})
	seq = GameState.event_seq
	GameState.handle_intent(1, {"type": "move", "dir": Vector2i.LEFT, "actor": f["id"]})    # never next to it: nothing
	t.check(_count("opportunity_attack", seq) == 0, "moving while out of reach provokes nothing")
	# the Reaction comes back at the start of the creature's own turn
	GameState.monsters[foe]["has_reaction"] = false
	GameState.turn_index = GameState.initiative.find(foe) - 1
	GameState._advance_turn()
	t.check(GameState.monsters.has(foe) and GameState.monsters[foe]["has_reaction"], "a creature's Reaction comes back on its turn")
	# a hero dropped by an opportunity attack stays put, and the turn passes
	_arena(["wizard", "fighter"])
	var w := _hero(0)
	var brute := _creature("ogre", Vector2i(3, 12))
	GameState.monsters[brute]["attack_bonus"] = 100
	w["hp"] = 1
	_fight(w["id"])
	GameState.handle_intent(1, {"type": "move", "dir": Vector2i.LEFT, "actor": w["id"]})
	t.check(int(w["hp"]) == 0 and w["pos"] == FAR + Vector2i(2, 12) and GameState.current_actor() != w["id"], "a hero felled pulling away drops where they stood, and the turn passes")
	t.check(t._invariant_error().is_empty(), "invariants hold after opportunity attacks (%s)" % t._invariant_error())


static func _test_disengage(t: Node) -> void:
	_arena(["wizard", "fighter"])
	var w := _hero(0)
	var foe := _creature("zombie", Vector2i(3, 12))
	_fight(w["id"])
	GameState.handle_intent(1, {"type": "disengage", "actor": w["id"]})
	t.check(w["disengaged"] and not w["has_action"] and not _last("disengage").is_empty(), "Disengage takes the action (a disengage event)")
	var seq := GameState.event_seq
	GameState.handle_intent(1, {"type": "move", "dir": Vector2i.LEFT, "actor": w["id"]})
	t.check(_count("opportunity_attack", seq) == 0 and w["pos"] == FAR + Vector2i(1, 12), "after Disengage, stepping away provokes nothing (SRD 5.2.1)")
	t.check(GameState.monsters[foe]["has_reaction"], "the foe keeps its Reaction")
	GameState.handle_intent(1, {"type": "disengage", "actor": w["id"]})
	t.check(_count("disengage", seq) == 0, "no second Disengage with the action spent")
	_fight(w["id"])
	t.check(not w["disengaged"], "Disengage lasts the turn only")
	GameState.mode = "explore"
	seq = GameState.event_seq
	GameState.handle_intent(1, {"type": "disengage", "actor": w["id"]})
	t.check(_count("disengage", seq) == 0 and w["has_action"], "outside a fight there's nothing to disengage from")


static func _test_hero_opportunity_attacks(t: Node) -> void:
	_arena(["fighter", "rogue"])
	var f := _hero(0)
	var r := _hero(1)
	r["pos"] = FAR + Vector2i(30, 12)
	var foe := _creature("zombie", Vector2i(3, 12), true, 500)
	GameState.monsters[foe]["ac"] = -50
	_fight(foe)
	# the zombie chases the rogue... it must leave the fighter's reach: the fighter strikes
	GameState.players[f["id"]]["has_reaction"] = true
	var m: Dictionary = GameState.monsters[foe]
	var alive := GameState._opportunity_attacks_on_monster(m, FAR + Vector2i(4, 12))
	var oa := _last("opportunity_attack")
	t.check(alive and oa["attacker"] == f["id"] and _last("attack").get("opportunity", false) and not f["has_reaction"], "a creature leaving a hero's reach takes the hero's opportunity attack")
	var seq := GameState.event_seq
	GameState._opportunity_attacks_on_monster(m, FAR + Vector2i(4, 12))
	t.check(_count("opportunity_attack", seq) == 0, "once per round for a hero too")
	# A creature felled by an opportunity attack on its own turn: the turn order holds. The
	# zombie goes for the nearest hero (the rogue past the wall's end); its path rounds the
	# wall and passes the fighter, and stepping on from beside the fighter provokes.
	_arena(["rogue", "fighter"])
	var rogue := _hero(0)
	f = _hero(1)
	var frail := _creature("zombie", Vector2i(19, 8), true, 1)
	GameState.monsters[frail]["ac"] = -50
	var other := _creature("zombie", Vector2i(35, 2), true, 500)
	var fell := false
	for i in 20:   # a natural 1 misses: try again from the start
		rogue["pos"] = FAR + Vector2i(21, 8)
		f["pos"] = FAR + Vector2i(18, 10)
		f["has_reaction"] = true
		if not GameState.monsters.has(frail):
			break
		GameState.monsters[frail]["pos"] = FAR + Vector2i(19, 8)
		GameState._rebuild_indexes()
		_fight(rogue["id"])
		GameState.initiative = [rogue["id"], frail, f["id"], other]
		GameState._init_order = {rogue["id"]: [30, 10], frail: [20, 10], f["id"]: [15, 10], other: [5, 10]}
		GameState.turn_index = 0
		GameState._advance_turn()   # the zombie's turn
		fell = not GameState.monsters.has(frail)
	t.check(fell and not _last("opportunity_attack").is_empty() and _last("opportunity_attack")["attacker"] == f["id"], "the zombie fell to the fighter's opportunity attack on its own turn")
	t.check(GameState.mode == "combat" and GameState.current_actor() == f["id"] and t._invariant_error().is_empty(),
		"the turn order holds after a creature falls on its own turn: the fighter is next (now %s; %s)" % [GameState.current_actor(), t._invariant_error()])


# --- Second Wind and potions ---------------------------------------------------------------------

static func _test_second_wind(t: Node) -> void:
	_arena(["fighter", "rogue"])
	var f := _hero(0)
	var rogue := _hero(1)
	var foe := _creature("zombie", Vector2i(20, 12))
	_fight(f["id"])
	f["hp"] = 1
	GameState.handle_intent(1, {"type": "second_wind", "actor": f["id"]})
	var ev := _last("healed")
	var sw := _last("second_wind")
	t.check(not sw.is_empty() and ev["item_id"] == "second_wind" and int(ev["rolled"]) >= 2 and int(ev["rolled"]) <= 11 and int(f["hp"]) == mini(int(f["max_hp"]), 1 + int(ev["rolled"])),
		"Second Wind heals 1d10 + Fighter level (%s)" % str(ev))
	t.check(int(f["second_wind"]) == 1 and int(sw["uses"]) == 1 and not f["has_bonus_action"] and f["has_action"], "it spends a use and the bonus action, not the action")
	f["hp"] = 1
	GameState.handle_intent(1, {"type": "second_wind", "actor": f["id"]})
	t.check(int(f["second_wind"]) == 1 and int(f["hp"]) == 1, "one bonus action per turn")
	_fight(f["id"])
	GameState.handle_intent(1, {"type": "second_wind", "actor": f["id"]})
	t.check(int(f["second_wind"]) == 0, "the second use, next turn")
	_fight(f["id"])
	f["hp"] = 1
	GameState.handle_intent(1, {"type": "second_wind", "actor": f["id"]})
	t.check(int(f["hp"]) == 1, "no uses left: nothing")
	_fight(rogue["id"])
	rogue["hp"] = 1
	GameState.handle_intent(1, {"type": "second_wind", "actor": rogue["id"]})
	t.check(int(rogue["hp"]) == 1, "a Rogue has no Second Wind")
	# a short rest gives one use back (SRD 5.2.1), never more than the class's number
	GameState.monsters.clear()
	GameState._rebuild_indexes()
	GameState.mode = "explore"
	GameState.initiative.clear()
	f["hp"] = f["max_hp"]
	rogue["hp"] = rogue["max_hp"]
	t.check(GameState.rest_problem() == "", "a spent Second Wind is reason enough to rest (%s)" % GameState.rest_problem())
	GameState.handle_intent(1, {"type": "rest", "actor": f["id"]})
	t.check(int(f["second_wind"]) == 1 and not _last("second_wind_back").is_empty(), "a short rest gives one Second Wind back")
	GameState.handle_intent(1, {"type": "rest", "actor": f["id"]})
	GameState.handle_intent(1, {"type": "rest", "actor": f["id"]})
	t.check(int(f["second_wind"]) == 2, "never more than 2")
	f["hp"] = 3
	var hp_before := int(f["hp"])
	GameState.handle_intent(1, {"type": "second_wind", "actor": f["id"]})
	t.check(int(f["hp"]) > hp_before and int(f["second_wind"]) == 1, "outside a fight Second Wind needs no bonus action")
	f["hp"] = f["max_hp"]
	GameState.handle_intent(1, {"type": "second_wind", "actor": f["id"]})
	t.check(int(f["second_wind"]) == 1, "not when unhurt")


static func _test_potion_is_a_bonus_action(t: Node) -> void:
	_arena(["fighter", "rogue"])
	var f := _hero(0)
	var foe := _creature("zombie", Vector2i(3, 12), true, 500)
	_fight(f["id"])
	f["hp"] = 2
	GameState.handle_intent(1, {"type": "use_item", "actor": f["id"]})
	t.check(int(f["hp"]) > 2 and f["has_action"] and not f["has_bonus_action"], "a potion is a Bonus Action (SRD 5.2.1 Potion of Healing)")
	var seq := GameState.event_seq
	GameState.handle_intent(1, {"type": "move", "dir": Vector2i.RIGHT, "actor": f["id"]})
	t.check(_count("attack", seq) == 1, "and the hero still attacks the same turn")
	f["hp"] = 2
	GameState.handle_intent(1, {"type": "second_wind", "actor": f["id"]})
	t.check(int(f["hp"]) == 2, "a potion and a Second Wind share the one bonus action")
	# the turn stays open while a bonus action is worth taking, then ends by itself
	_fight(f["id"])
	f["moves_left"] = 0
	f["hp"] = 3
	GameState.handle_intent(1, {"type": "move", "dir": Vector2i.RIGHT, "actor": f["id"]})
	t.check(GameState.current_actor() == f["id"] and GameState.bonus_action_useful(f), "hurt, with a potion left: the turn waits after the attack")
	GameState.handle_intent(1, {"type": "use_item", "actor": f["id"]})
	t.check(GameState.current_actor() != f["id"], "once the bonus action is used, the turn ends by itself")


# --- creatures shoot -------------------------------------------------------------------------------

static func _test_creature_ranged_attacks(t: Node) -> void:
	_arena(["fighter"])
	var f := _hero(0)
	f["hp"] = 500
	f["max_hp"] = 500
	var archer := _creature("skeleton", Vector2i(8, 12))   # 6 squares: within its 80 ft (a Goblin would slip away: Nimble Escape, tests/test_traits.gd)
	_fight(archer)
	GameState.initiative = [archer, f["id"]]
	GameState._init_order = {archer: [30, 10], f["id"]: [5, 10]}
	GameState.turn_index = -1
	var seq := GameState.event_seq
	GameState._advance_turn()
	var shot := _last("ranged_attack")
	t.check(int(shot.get("seq", 0)) > seq and shot["attacker"] == archer and shot["target"] == f["id"] and shot["with"] == "shortbow"
		and GameState.monsters[archer]["pos"] == FAR + Vector2i(8, 12), "a Skeleton with a hero in sight shoots from where it stands (%s)" % str(shot))
	# with a hero within 5 feet it fights hand to hand
	GameState.move_monster(archer, FAR + Vector2i(3, 12))
	GameState.turn_index = GameState.initiative.find(f["id"])
	seq = GameState.event_seq
	GameState._advance_turn()
	t.check(_count("ranged_attack", seq) == 0 and _count("attack", seq) == 1, "a hero next to it: a melee attack instead")
	# the balance switch
	GameData.balance.monsters_shoot = false
	GameState.move_monster(archer, FAR + Vector2i(8, 12))
	GameState.turn_index = GameState.initiative.find(f["id"])
	seq = GameState.event_seq
	GameState._advance_turn()
	t.check(_count("ranged_attack", seq) == 0, "combat.monsters_shoot = false: creatures only close in")
	GameData.balance.monsters_shoot = true
	t.check(t._invariant_error().is_empty(), "invariants hold after creatures shoot (%s)" % t._invariant_error())


# --- replays, saves, the screen ---------------------------------------------------------------------

static func _test_combat_replays(t: Node) -> void:
	for mix in [["rogue", "wizard"], ["cleric", "fighter", "wizard"]]:
		var bot := Playtest.new()
		bot.room_goal = 6
		var g := bot.play_game(7, mix)
		var inputs: Array = GameState.recording["inputs"]
		var kinds := {}
		for op in inputs:
			if op[0] == "intent":
				kinds[str(op[2].get("type", ""))] = true
		var rec := GameState.recording.duplicate(true)
		rec["final_hash"] = GameState.state_hash()
		var r := Replay.run(rec)
		t.check(r["error"] == "" and r["matches"], "a bot game with %s replays exactly (%s)" % ["+".join(mix), r["error"]])
		t.check(kinds.has("ranged") and int(g["shots"]) + int(g["cantrips"]) > 0, "the bot shot or cast in it (%s)" % str(kinds.keys()))


static func _test_combat_save_migration(t: Node) -> void:
	_arena(["fighter", "rogue"])
	var f := _hero(0)
	f["second_wind"] = 1
	var archer := _creature("goblin", Vector2i(10, 12), false)
	var saved := GameState.to_save().duplicate(true)
	# a format-5 save: no turn flags, no Second Wind, creatures without a Reaction or ranged attack
	var old: Dictionary = {"format": 5, "generator_version": GameData.dungeon.generator_version, "data_fingerprint": GameData.fingerprint, "state": saved.duplicate(true)}
	for hid in old["state"]["players"]:
		for k in ["has_bonus_action", "has_reaction", "disengaged", "sneak_used", "second_wind"]:
			old["state"]["players"][hid].erase(k)
	for mid in old["state"]["monsters"]:
		old["state"]["monsters"][mid].erase("has_reaction")
		old["state"]["monsters"][mid].erase("ranged")
	var m := SaveGame.check(old)
	t.check(m["error"] == "" and int(m["data"]["format"]) == SaveGame.FORMAT, "a format-5 save migrates (%s)" % m["error"])
	var mh: Dictionary = m["data"]["state"]["players"][f["id"]]
	var mm: Dictionary = m["data"]["state"]["monsters"][archer]
	t.check(int(mh["second_wind"]) == 2 and mh["has_bonus_action"] and mh["has_reaction"] and not mh["disengaged"] and not mh["sneak_used"], "migrated heroes: a full Second Wind and fresh turn flags")
	t.check(mm["has_reaction"] and typeof(mm.get("ranged")) == TYPE_DICTIONARY and mm["ranged"]["name"] == "shortbow", "migrated creatures: a Reaction and their stat block's ranged attack")
	t.check(int(m["data"]["state"]["players"][_hero(1)["id"]]["second_wind"]) == 0, "a migrated Rogue has no Second Wind")
	t.check(m["data"]["state"].get("memory") == [] and int(m["data"]["state"].get("threat", -1)) == 0, "the format-5 save also gets format 6's empty world memory and threat clock")
	# a format-6 save (world memory, no combat choices yet) migrates to format 7, its memory kept
	var six: Dictionary = old.duplicate(true)
	six["format"] = 6
	six["state"]["memory"] = [{"kind": "npc", "name": "Aile", "note": "owes a favour", "room": 0, "by": "gm"}]
	six["state"]["threat"] = 2
	six["state"]["portent_pending"] = -1
	var m6 := SaveGame.check(six)
	var m6h: Dictionary = m6["data"]["state"]["players"][f["id"]] if m6["error"] == "" else {}
	t.check(m6["error"] == "" and int(m6["data"]["format"]) == SaveGame.FORMAT and m6["data"]["state"]["memory"].size() == 1 and int(m6["data"]["state"]["threat"]) == 2
		and int(m6h.get("second_wind", 0)) == 2 and m6h.get("has_reaction", false) and m6["data"]["state"]["monsters"][archer].get("has_reaction", false),
		"a format-6 save migrates to 7: combat flags added, memory and threat kept (%s)" % m6["error"])
	# a real game's save, current format, round-trips exactly (the arena's map can't be rebuilt)
	GameState.new_game(5150, ["A", "B"], 1, [{"class": "fighter"}, {"class": "rogue"}])
	_hero(0)["second_wind"] = 1
	_hero(1)["has_reaction"] = false
	var real := GameState.to_save().duplicate(true)
	var h := GameState.state_hash()
	GameState.new_game(1, ["X"], 1)
	var err := GameState.load_save(real)
	t.check(err == "" and GameState.state_hash() == h and int(_hero(0)["second_wind"]) == 1, "turn flags and Second Wind survive a save (%s)" % err)


static func _test_combat_presentation(t: Node) -> void:
	# the dice roller shows a shot's d20, the die not kept small; a creature's save its own die
	var shot := {"type": "ranged_attack", "attacker": "h1", "target": "m2", "hit": false, "crit": false, "natural": 4, "rolls": [17, 4], "with": "fire_bolt", "spell": true}
	var r := DiceRoller.roll_of(shot)
	t.check(r["kind"] == "attack" and r["value"] == 4 and r["other"] == 17 and r["label"] == "fire bolt" and r["by_hero"], "a Fire Bolt with Disadvantage shows 4, the 17 small (%s)" % str(r))
	var save := {"type": "save", "actor": "m2", "actor_key": "goblin", "by": "h1", "ability": "dex", "dc": 13, "natural": 15, "modifier": 2, "total": 17, "success": true, "damage": 0, "with": "sacred_flame"}
	r = DiceRoller.roll_of(save)
	t.check(r["kind"] == "save" and r["value"] == 15 and not r["by_hero"] and r["success"], "a creature's save is its own die (%s)" % str(r))
	t.check(DiceRoller.roll_of({"type": "attack", "attacker": "h1", "natural": 9, "hit": true, "opportunity": true})["label"] == "opportunity attack", "an opportunity attack says so on the die")
	# sounds by file name, most specific first
	t.check(AudioDirector.launch_sound_for(shot) == ["launch_fire_bolt", "launch_spell"], "launching a Fire Bolt: launch_fire_bolt, then launch_spell")
	t.check(AudioDirector.launch_sound_for({"type": "ranged_attack", "with": "light crossbow", "spell": false}) == ["launch_light_crossbow", "launch_shot"], "a crossbow: launch_light_crossbow, then launch_shot")
	t.check(AudioDirector.sound_for(shot, true) == ["fire_bolt_miss", "attack_miss"], "a Fire Bolt's miss: fire_bolt_miss, then attack_miss (%s)" % str(AudioDirector.sound_for(shot, true)))
	t.check(AudioDirector.sound_for(save, false) == ["sacred_flame_success", "attack_miss"], "a saved Sacred Flame: sacred_flame_success, then attack_miss")
	for type in ["opportunity_attack", "second_wind", "disengage"]:
		t.check(AudioDirector.sound_for({"type": type, "actor": "h1"}, true) == [type], "%s has its own sound" % type)
	# the presenter flies the shot from `from` to `to`, then shows the miss on the target
	var pr := Presenter.new()
	pr.push({"seq": 1, "type": "spawned", "actor": "h1", "pos": Vector2i(0, 0)})
	pr.push({"seq": 2, "type": "spawned", "actor": "m2", "pos": Vector2i(6, 0)})
	var s2 := shot.duplicate()
	s2.merge({"seq": 3, "from": Vector2i(0, 0), "to": Vector2i(6, 0)})
	pr.push(s2)
	var tf := func() -> Dictionary: return {"h1": Vector2i(0, 0), "m2": Vector2i(6, 0)}
	pr.advance(0.01, tf)
	pr.advance(0.12, tf)
	t.check(pr.projectiles.size() == 1 and pr.projectiles[0]["kind"] == "bolt" and float(pr.projectiles[0]["k"]) > 0.2 and float(pr.projectiles[0]["k"]) < 0.9,
		"a Fire Bolt is in flight between the two tiles (%s)" % str(pr.projectiles))
	for i in 20:
		pr.advance(0.05, tf)
	t.check(pr.projectiles.is_empty() and pr.floaters.any(func(f): return f["text"] == "miss"), "it lands: no projectile left, a miss shown on the target")
	t.check(Presenter.projectile_kind({"type": "save"}) == "flame" and Presenter.projectile_kind({"type": "ranged_attack", "spell": false}) == "arrow", "a save spell falls as a flame, a bow shoots an arrow")
	pr.push({"seq": 4, "type": "opportunity_attack", "attacker": "m2", "target": "h1", "from": Vector2i(6, 0), "to": Vector2i(0, 0)})
	for i in 10:
		pr.advance(0.05, tf)
	t.check(pr.floaters.any(func(f): return f["text"] == "opportunity!"), "an opportunity attack is called out over the attacker")
	# every token rebuilt from events alone still matches the rules after a fight with shots
	_arena(["rogue", "wizard"])
	var bot := Playtest.new()
	bot.room_goal = 4
	bot.play_game(9, ["rogue", "wizard"])
	t.check(t._invariant_error().is_empty(), "invariants hold after a bot game with shots (%s)" % t._invariant_error())


static func _test_combat_hints_and_hud(t: Node) -> void:
	var cfg := ConfigFile.new()
	var hints := Hints.new(cfg)
	for id in ["move", "attack", "end_turn"]:
		hints.mark_done(id)
	t.check(hints.pick({"combat": true, "my_turn": true, "can_shoot": true}) == "fire", "in a fight with a foe in reach: the fire hint")
	t.check(hints.pick({"combat": true, "my_turn": true, "second_wind": true}) == "class_action", "a hurt Fighter: the Second Wind hint")
	t.check(hints.pick({"combat": true, "my_turn": true, "caster_in_melee": true}) == "disengage", "a caster next to a foe: the Disengage hint")
	t.check(Hints.hint_for_action("fire") == "fire" and Hints.hint_for_action("class_action") == "class_action" and Hints.hint_for_action("disengage") == "disengage", "doing it completes the hint")
	for id in ["fire", "class_action", "disengage"]:
		t.check(Hints.text(id) != "" and not ("(unbound)" in Hints.text(id)), "%s hint names the keys (%s)" % [id, Hints.text(id)])
	t.check("F: shoot/cast" in InputBindings.help_text() and "C/V: class" in InputBindings.help_text() and "X: disengage" in InputBindings.help_text(), "the help line names F, C/V and X")
	t.check(Hints.keys_for("fire") == "F (pad right trigger)", "a trigger shows as a pad button (%s)" % Hints.keys_for("fire"))
	var e := {"hp": 7, "max_hp": 12, "ac": 17, "potions": 1, "potion_name": "a potion of healing", "second_wind": 1, "second_wind_max": 2}
	t.check(Hud.gear_text(e) == "1 × potion of healing  ·  Second Wind 1/2", "a Fighter's row shows Second Wind uses (%s)" % Hud.gear_text(e))
	t.check(not "Second Wind" in Hud.gear_text({"potions": 0, "second_wind": -1}), "other classes' rows don't")
