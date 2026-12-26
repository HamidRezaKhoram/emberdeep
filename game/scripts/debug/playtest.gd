class_name Playtest
extends RefCounted
## Bot playtests for balance (roadmap G3; `scripts/playtest.sh`, docs/TESTING.md).
## A test tool, not game logic: the bot plays only through GameState.handle_intent(),
## like a player would, and the games are deterministic per seed.
##
## Two bots:
## - "naive": the old test bot. Only the first hero explores (the rest stay behind
##   until a fight pulls them in), drinks a potion below half HP, never rests.
## - "sensible": plays like a careful human. The party walks together and gathers
##   before opening a door; it fights only creatures that are awake. On its turn a hero
##   first takes its bonus action if it needs one (gives a potion to a dying ally next to
##   it, drinks below 1/3 HP, or a Fighter's Second Wind below 1/2 HP), then attacks with
##   whatever is best from where it stands: a blow, a shot or a cantrip, picked by expected
##   damage (to-hit odds with any Disadvantage, Sneak Attack, a save's odds), finishing a
##   foe it can fell. A hero with a ranged option and no shot walks to a square with a clear
##   shot and no foe within 5 feet; one next to a foe never steps away (that would provoke
##   an opportunity attack). Out of a fight it drinks below 40 %, walks over to stabilize
##   the dying, takes a short rest when someone is hurt and has Hit Point Dice (or a Second
##   Wind) to get back, and picks up items in the room it stands in. The sturdiest hero
##   (Armor Class, then HP) opens doors. It does not retreat or flee.
##   Doors (docs/MAP_GENERATION.md#doors): it walks into locked doors (the engine picks or
##   forces the lock) and into doors with a trap it found (the engine disarms it); in each
##   new room the hero with the best Perception searches once; when no door is left to
##   reach it searches the rooms nobody has searched; once `descend_after` rooms are open on
##   a level and the stairs are known, the party gathers on them and goes down.
##
## play_game() returns one game's numbers; table() turns many into the text table.

const DIRS := [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT]

## What the bot does; tune by hand when comparing bots.
var style := "sensible"
var rest := true               # the sensible bot takes short rests (when the rules allow)
var rest_below := 0.75         # ... when a hero with Hit Point Dice is below this share of max HP
var potion_below_combat := 1.0 / 3.0
var potion_below_explore := 0.4
var second_wind_below := 0.5   # a Fighter catches its Second Wind below this share of max HP
var room_goal := 12            # stop once this many rooms past the entrance are open (all levels)
var descend_after := 6         # rooms opened on a level before the party takes known stairs
var search_rooms := true       # the best Perception searches each new room once
var max_steps := 20000
var species_mix := true        # heroes' species rotate over every species (bot_choice()); false: each class's suggestion
var hero_names: Array = []     # names for the heroes ("Bot 1" ... when empty)
var world := ""                # the world (a setting id, "random" or "" for the classic dungeon)
var run_length := ""           # 0.10.0 T1: "short" | "standard" | "long": a whole run to the lair (play_run); "" no goal
var start_level := 1           # > 1: every hero starts at this level (recorded dev-mode set_level inputs;
                               # needs GameState.debug_enabled, as the replay fixtures use it)
## 0.10.0: the delve's difficulty (Difficulty.resolve(): "story", "standard", "grim" or
## {id: "custom", values}); --difficulty= in scripts/playtest.sh. The bots' GM is the offline
## storyteller, and only its answer to `hero_down` (the GM's mercy) is applied: that is the one
## event whose reply changes the rules (every other offline reply is narration).
var difficulty: Variant = "standard"
var _gm_events: Array = []


## "story", "grim", "custom:encounter_share=0.8,mercy=2" -> a Difficulty choice (Difficulty.parse).
static func parse_difficulty(text: String) -> Variant:
	return Difficulty.parse(text)

# one game's tallies, filled from GameState.game_event
var _stats: Dictionary = {}
var _fight: Dictionary = {}
var _last_hit_by: Dictionary = {}   # hero id -> monster key that last hit it
var _no_gather: Dictionary = {}     # followers that couldn't move closer since the last door
var _leader := ""                   # who walks to the next door (sensible bot)
var _seen: Dictionary = {}          # party positions seen since the last door
var _gather_off := false            # the party went round in circles: no gathering until the next door
var _gear_dirty := true             # 0.11.0 T2: the party's gear changed since the bot last looked (gear_intent)


## The hero a bot plays: the class's suggested build, with its species from the species
## mix (0.9.0): hero `index` of the game with seed `seed_value` is the species at
## (seed + index) in heroes.json's order, so every species (the Gnome, Goliath and Orc too)
## plays every class across the seeds (a Goliath's Giant Ancestry by the seed); with
## species_mix off, the class's suggested species.
func bot_choice(class_id: String, seed_value: int, index: int) -> Dictionary:
	var ch := Character.suggested(class_id)
	if species_mix:
		var ids: Array = GameData.species.keys()
		ch["species"] = str(ids[posmod(seed_value + index, ids.size())])
		var boons := SpeciesTraits.ancestry_choices(str(ch["species"]))
		if not boons.is_empty():   # a Goliath's Giant Ancestry, a Dragonborn's Draconic Ancestry and a Tiefling's Fiendish Legacy rotate too
			ch["ancestry"] = boons[posmod(seed_value, boons.size())]
	return Character.choice(ch)


## Plays one seeded game. `classes`: one class id per hero, in party order.
## Returns {seed, size, mix, rooms, wiped, wipe_depth, stuck, fights: [{rounds, damage,
## downs, kinds, foes, xp}], potions, rests, hit_dice, downs, deaths: [monster key], wipe_kinds, steps}.
func play_game(seed_value: int, classes: Array) -> Dictionary:
	var names: Array = []
	var choices: Array = []
	for i in classes.size():
		names.append(str(hero_names[i]) if i < hero_names.size() else "Bot %d" % (i + 1))
		choices.append(bot_choice(str(classes[i]), seed_value, i))
	_stats = {"seed": seed_value, "size": classes.size(), "mix": "+".join(classes), "species": choices.map(func(c): return str(c["species"])), "rooms": 0, "wiped": false,
		"wipe_depth": -1, "stuck": false, "fights": [], "potions": 0, "rests": 0, "hit_dice": 0, "downs": 0,
		"deaths": [], "wipe_kinds": [], "steps": 0, "max_depth": 0, "death_biomes": [], "wipe_biome": "",
		"shots": 0, "cantrips": 0, "second_winds": 0, "disengages": 0, "oa_by_heroes": 0, "oa_by_creatures": 0, "creature_shots": 0,
		"level_ups": 0, "levels_at_room": [], "xp": 0, "action_surges": 0, "divine_sparks": 0, "steady_aims": 0, "uncanny_dodges": 0, "final_level": 1,
		"dungeon_levels": 1, "searches": 0, "secrets": 0, "traps_found": 0, "traps_hit": 0, "trap_damage": 0, "disarmed": 0,
		"locks_picked": 0, "doors_forced": 0, "lock_fails": 0, "noise_fights": 0,
		"traits": 0, "trait_kinds": {}, "species_kinds": {}, "masteries": 0, "mastery_kinds": {}, "helps": 0, "shoves": 0, "turn_undeads": 0, "preserve_lives": 0,
		"escapes": 0, "surprised": 0, "hero_conditions": 0,
		"uncommon_found": 0, "magic_found": 0, "rare_found": 0, "rare_early": 0, "gold_found": 0,
		"spells": 0, "casters": classes.filter(func(c): return GameData.caster(str(c)) != null).size(), "long_rests": 0, "long_rests_broken": 0, "spell_kinds": {}}
	_fight = {}
	_gear_dirty = true
	_last_hit_by = {}
	_no_gather = {}
	_leader = ""
	_seen = {}
	_gather_off = false
	_stairs_off = false
	GameState.game_event.connect(_on_event)
	_gm_events = []
	GameState.gm_event.connect(_on_gm_event)
	GameState.difficulty_choice = difficulty
	_run_begin()
	GameState.new_game(seed_value, names, 1, choices, world)
	if start_level > 1 and GameState.debug_enabled:
		for id in GameState.player_order.duplicate():
			GameState.handle_intent(1, {"type": "debug", "op": "set_level", "actor": id, "level": start_level})
	var idle := 0
	for step in max_steps:
		_stats["steps"] = step
		if GameState.game_over or int(_stats["rooms"]) >= room_goal:
			break
		var intent := next_intent()
		if intent.is_empty():
			_stats["stuck"] = true
			break
		var before := [GameState.event_seq, GameState.log_seq]
		GameState.handle_intent(1, intent)
		_answer_gm()
		if [GameState.event_seq, GameState.log_seq] == before:
			# nothing happened: in a fight, end the turn; exploring, stop trying that
			idle += 1
			if GameState.mode == "combat" and GameState.players.has(GameState.current_actor()):
				GameState.handle_intent(1, {"type": "end_turn", "actor": GameState.current_actor()})
			elif str(intent.get("type")) == "move" and intent.get("_gather", false):
				_no_gather[intent["actor"]] = true
			if idle > 50:
				_stats["stuck"] = true
				break
		else:
			idle = 0
	GameState.game_event.disconnect(_on_event)
	_run_end()
	GameState.gm_event.disconnect(_on_gm_event)
	_stats["final_level"] = _party_level()
	if int(_stats["steps"]) >= max_steps - 1:
		var tail: Array = GameState.recording["inputs"].slice(-12)
		var where: Array = []
		for id in GameState.player_order:
			where.append("%s@%s hp%d" % [id, GameState.players[id]["pos"], GameState.players[id]["hp"]])
		print("PLAYTEST loop seed=%d mode=%s %s %s" % [seed_value, GameState.mode, where, tail])
	if not _fight.is_empty():
		_close_fight()
	return _stats.duplicate(true)


func _on_gm_event(ev: Dictionary) -> void:
	if str(ev.get("kind", "")) == "hero_down":
		_gm_events.append(ev.duplicate())


## The offline storyteller's answers to the GM events that change the rules (the GM's mercy),
## after the input that raised them, as a GM's reply arrives after the turn in play. Recorded
## like any reply, so a bot game still replays.
func _answer_gm() -> void:
	while not _gm_events.is_empty():
		var ev: Dictionary = _gm_events.pop_front()
		GameState.apply_gm_response(OfflineProvider.reply(ev, GameState.world(), GameState.dungeon, GameState.log_entries.size()), ev)
		if GameState.last_gm_result.get("applied", []).has("mercy"):
			_stats["mercies"] = int(_stats.get("mercies", 0)) + 1


## The bot's next input, or {} when it has nothing left to do.
func next_intent() -> Dictionary:
	if GameState.mode == "combat":
		var cur := GameState.current_actor()
		if not GameState.players.has(cur):
			return {}
		return _combat_intent(GameState.players[cur])
	return _explore_naive() if style == "naive" else _explore_sensible()


# --- combat ----------------------------------------------------------------------------

func _combat_intent(h: Dictionary) -> Dictionary:
	var id := str(h["id"])
	var end := {"type": "end_turn", "actor": id}
	var hp := int(h["hp"])
	var max_hp := int(h["max_hp"])
	var potions := GameState.potion_count(h)
	if style == "naive":
		if h.get("has_bonus_action", true) and potions > 0:
			var ally := GameState.dying_ally_next_to(h["pos"])
			if not ally.is_empty():
				return {"type": "use_item", "actor": id, "target": ally}
			if hp * 2 < max_hp:
				return {"type": "use_item", "actor": id}
		if h["has_action"]:
			for dir in DIRS:
				if not GameState.monster_at(h["pos"] + dir).is_empty():
					return {"type": "move", "dir": dir, "actor": id}
		if int(h["moves_left"]) <= 0:
			return end
		var d := _step(h["pos"], _around_monsters(false), false)
		return end if d == Vector2i.ZERO else {"type": "move", "dir": d, "actor": id}
	var ally := GameState.dying_ally_next_to(h["pos"])
	if h.get("has_bonus_action", true):
		if not ally.is_empty() and potions > 0:
			return {"type": "use_item", "actor": id, "target": ally}
		if potions > 0 and hp < max_hp * potion_below_combat:
			return {"type": "use_item", "actor": id}
		if int(h.get("second_wind", 0)) > 0 and hp < max_hp * second_wind_below:
			return {"type": "second_wind", "actor": id}
		var bonus_spell := SpellBot.bonus_cast(GameState, h)   # Healing Word, Spiritual Weapon (scripts/debug/spell_bot.gd)
		if not bonus_spell.is_empty():
			return bonus_spell
	var trick := _trick_intent(h)   # 0.8.0 T3: Preserve Life, Turn Undead, escaping a grapple, Shove, Help
	if not trick.is_empty():
		return trick
	# Divine Spark (Cleric level 2, the action): a dying ally in reach, or one below a third
	if h["has_action"] and int(h.get("channel_divinity", 0)) > 0:
		var t := GameState.divine_spark_target(h)
		if t != "" and (GameState.is_dying(GameState.players[t]) or int(GameState.players[t]["hp"]) < int(GameState.players[t]["max_hp"]) * potion_below_combat):
			return {"type": "divine_spark", "actor": id, "target": t}
	if h["has_action"]:
		_best_value = 0.0
		var plain := _best_attack(h)
		var spell := SpellBot.action_cast(GameState, h, _best_value if not plain.is_empty() else 0.0)
		if not spell.is_empty():
			return spell
	if GameState.can_attack(h):
		var best := _best_attack(h)
		var breath := SpellBot.breath_intent(GameState, h, _best_value if not best.is_empty() else 0.0)   # a Dragonborn (0.10.0)
		if not breath.is_empty():
			return breath
		if not best.is_empty():
			# Steady Aim (Rogue level 3): before the first attack, standing still, when nothing else needs the bonus action
			if h["has_action"] and h.get("has_bonus_action", true) and Character.has_feature(h, "steady_aim") and not h.get("steady_aim", false) \
					and int(h["moves_left"]) >= int(h["speed"]):
				return {"type": "steady_aim", "actor": id}
			return best
		if not ally.is_empty() and h["has_action"]:
			return {"type": "move", "dir": GameState.players[ally]["pos"] - h["pos"], "actor": id}   # stabilize
	elif int(h.get("action_surge", 0)) > 0 and not _best_attack(h, true).is_empty():
		return {"type": "action_surge", "actor": id}   # Action Surge (Fighter level 2): another action, a foe in reach
	if int(h["moves_left"]) <= 0 or _next_to_awake_foe(h["pos"]):
		return end   # out of moves, or a step away would provoke an opportunity attack
	var d := Vector2i.ZERO
	if h.get("has_bonus_action", true) and potions > 0 and _anyone_dying():
		d = _step(h["pos"], _around_dying(), false)   # a potion for them is a bonus action away
	if d == Vector2i.ZERO and GameState.can_attack(h) and not Character.ranged_option(h).is_empty():
		d = _step(h["pos"], _shooting_spots(h), false)
	if d == Vector2i.ZERO:
		d = _step(h["pos"], _around_monsters(true), false)
	return end if d == Vector2i.ZERO else {"type": "move", "dir": d, "actor": id}


# --- tricks (0.8.0 T3) -------------------------------------------------------------------

## The sensible bot's use of the creature-and-class-feature actions, or {}: a Life Cleric's
## Preserve Life when someone is dying or two are Bloodied; a Cleric's Turn Undead on two or
## more Undead (or one tough one); a caster held by a grapple struggles free; Shove (Prone)
## when its likely failure lets the shover's next attack or allies next to the foe strike with
## Advantage; Help when the hero has no worthwhile attack but an ally stands by the foe.
func _trick_intent(h: Dictionary) -> Dictionary:
	var id := str(h["id"])
	if not h["has_action"]:
		return {}
	if int(h.get("channel_divinity", 0)) > 0 and Character.has_feature(h, "preserve_life"):
		var pt := Traits.preserve_targets(GameState, h)
		if pt.size() >= 2 or pt.any(func(hid): return GameState.is_dying(GameState.players[hid])):
			return {"type": "preserve_life", "actor": id}
	if int(h.get("channel_divinity", 0)) > 0 and Character.has_feature(h, "turn_undead"):
		var tt: Array = Traits.turn_targets(GameState, h).filter(func(mid): return GameState.monsters[mid]["awake"])
		if tt.size() >= 2 or (tt.size() == 1 and int(GameState.monsters[tt[0]]["hp"]) >= 15):
			return {"type": "turn_undead", "actor": id}
	if Conditions.has(h, "grappled") and str(GameData.classes[str(h["class_id"])].spellcasting) != "":
		return {"type": "escape", "actor": id}
	var st := Traits.shove_target(GameState, h)
	if st != "":
		var m: Dictionary = GameState.monsters[st]
		var others := 0
		for hid in GameState.living_players():
			if hid != id and GameState._manhattan(GameState.players[hid]["pos"], m["pos"]) == 1:
				others += 1
		var p_fail := clampf(float(Traits.shove_dc(h) - 1 - maxi(Resolve.save_modifier(GameState, m, "str"), Resolve.save_modifier(GameState, m, "dex"))) / 20.0, 0.0, 1.0)
		var follow := Character.attacks_per_action(h) >= 2 or others >= 2
		if follow and p_fail >= 0.55 and not Conditions.has(m, "prone") and int(m["hp"]) > _avg(str(h["damage"])) * 2 \
				and Traits.size_rank(Traits.size_of(GameState, m)) <= Traits.size_rank(Character.size_of(h)) + 1:
			return {"type": "shove", "actor": id, "target": st, "how": "prone"}
	var helped := Traits.help_target(GameState, h)
	if helped != "" and _best_attack(h).is_empty() and not GameState.monsters[helped].has("helped"):
		for hid in GameState.living_players():
			if hid != id and Rules.squares_between(GameState.players[hid]["pos"], GameState.monsters[helped]["pos"]) <= 1:
				return {"type": "help", "actor": id, "target": helped}
	return {}


# --- choosing an attack ------------------------------------------------------------------

## The best attack from where the hero stands, or {}: a blow on an awake foe next to it, or
## a shot or cantrip at one in sight and reach, by expected damage capped at the foe's HP
## (so a likely kill counts), plus a little for felling it outright.
## any_action: as if the action were free (to judge Action Surge). A cantrip needs the
## action itself (the Magic action); Extra Attack's further attacks are blows or shots.
func _best_attack(h: Dictionary, any_action: bool = false) -> Dictionary:
	var id := str(h["id"])
	var action_free: bool = h["has_action"] or any_action
	var best := {}
	var best_value := 0.0
	_best_value = 0.0
	for dir in DIRS:
		var mid := GameState.monster_at(h["pos"] + dir)
		if mid.is_empty() or not GameState.monsters[mid]["awake"]:
			continue
		var m: Dictionary = GameState.monsters[mid]
		var avg := _avg(str(h["damage"]))
		if Character.sneak_attack_dice(h) != "" and not h.get("sneak_used", false) and _ally_beside(m["pos"], id):
			avg += _avg(Character.sneak_attack_dice(h))
		var v := _value(_hit_chance(int(h["attack_bonus"]), int(m["ac"]), 0), avg, int(m["hp"]))
		if v > best_value:
			best_value = v
			best = {"type": "move", "dir": dir, "actor": id}
	var opt := Character.ranged_option(h)
	if not opt.is_empty() and (action_free or str(opt["kind"]) == "weapon"):
		for mid in GameState.ranged_targets(h):
			var m: Dictionary = GameState.monsters[mid]
			if not m["awake"]:
				continue
			var chk := GameState.ranged_check(h, mid)
			var p := 0.0
			var avg := _avg(str(opt["damage"]))
			if str(opt["kind"]) == "save":
				var mod := Rules.ability_modifier(int(m.get("dex", 10)))
				p = clampf(float(int(opt["dc"]) - mod - 1) / 20.0, 0.0, 1.0)
			else:
				p = _hit_chance(int(opt["bonus"]), int(m["ac"]), int(chk["mode"]))
				if str(opt["kind"]) == "weapon" and int(chk["mode"]) >= 0 and not h.get("sneak_used", false) \
						and Character.sneak_attack_dice(h, true) != "" and _ally_beside(m["pos"], id):
					avg += _avg(Character.sneak_attack_dice(h, true))
			var v := _value(p, avg, int(m["hp"]))
			if v > best_value:
				best_value = v
				best = {"type": "ranged", "actor": id, "target": mid}
	_best_value = best_value
	return best


var _best_value := 0.0   # what the last _best_attack() was worth (SpellBot weighs a slot against it)


## Expected damage capped at the foe's HP, plus half a point per likely kill.
func _value(p: float, avg: float, hp: int) -> float:
	return p * minf(avg, float(hp)) + (0.5 * p if avg >= hp else 0.0)


## The chance a d20 + bonus meets the AC (a 1 always misses, a 20 always hits);
## Disadvantage squares it.
func _hit_chance(bonus: int, ac: int, roll_mode: int) -> float:
	var p := clampf(float(21 - (ac - bonus)) / 20.0, 0.05, 0.95)
	return p * p if roll_mode < 0 else p


## Average of a dice expression ("2d6+3" = 10).
func _avg(expr: String) -> float:
	var s := Dice.parse(expr)
	return 0.0 if s.is_empty() else int(s["count"]) * (int(s["sides"]) + 1) / 2.0 + int(s["modifier"])


## Another conscious hero within 5 feet of p (Sneak Attack's condition).
func _ally_beside(p: Vector2i, except_id: String) -> bool:
	for hid in GameState.player_order:
		var o: Dictionary = GameState.players[hid]
		if hid != except_id and int(o["hp"]) > 0 and Rules.squares_between(o["pos"], p) == 1:
			return true
	return false


## An awake creature in one of the four squares next to p (its reach).
func _next_to_awake_foe(p: Vector2i) -> bool:
	for dir in DIRS:
		var mid := GameState.monster_at(p + dir)
		if not mid.is_empty() and GameState.monsters[mid]["awake"]:
			return true
	return false


## Squares within a few steps from which the hero has a shot or cantrip without
## Disadvantage at an awake foe, and no foe within 5 feet.
func _shooting_spots(h: Dictionary) -> Dictionary:
	var out := {}
	var reach := mini(int(h["moves_left"]), 6)
	for p in _around(h["pos"], reach):
		if not GameState.dungeon.is_open_floor(p) or not GameState.player_at(p).is_empty() or not GameState.monster_at(p).is_empty():
			continue
		if GameState.foe_within_5ft(p) != "":
			continue
		for mid in GameState.ranged_targets(h, p):
			if GameState.monsters[mid]["awake"] and int(GameState.ranged_check(h, mid, p)["mode"]) == 0:
				out[p] = true
				break
	return out


# --- exploring ---------------------------------------------------------------------------

## The old test bot: the first standing hero walks to the nearest door alone.
func _explore_naive() -> Dictionary:
	var alive := GameState.living_players()
	if alive.is_empty():
		return {}
	var h: Dictionary = GameState.players[alive[0]]
	var id := str(h["id"])
	if GameState.potion_count(h) > 0:
		var ally := GameState.dying_ally_next_to(h["pos"])
		if not ally.is_empty():
			return {"type": "use_item", "actor": id, "target": ally}
		if int(h["hp"]) * 2 < int(h["max_hp"]):
			return {"type": "use_item", "actor": id}
	var dying := GameState.dying_ally_next_to(h["pos"])
	if not dying.is_empty():
		return {"type": "move", "dir": GameState.players[dying]["pos"] - h["pos"], "actor": id}   # stabilize
	var d := _step(h["pos"], _around_dying(), true)
	return {} if d == Vector2i.ZERO else {"type": "move", "dir": d, "actor": id}


## 0.11.0 T2: what a bot does with its gear out of a fight: equip the best upgrade it carries
## (Inventory.best_upgrade: more AC, more damage), else attune to a carried item that wants it.
static func gear_intent(h: Dictionary) -> Dictionary:
	var up := Inventory.best_upgrade(GameState, h)
	if not up.is_empty():
		return {"type": "equip", "actor": h["id"], "key": up["key"], "slot": up["slot"]}
	for st in h.get("inventory", []):
		var key := str(st.get("key", "")) if typeof(st) == TYPE_DICTIONARY else ""
		if key != "" and Inventory.magic(key).get("attune", false) and Inventory.can_attune(h, key) == "":
			return {"type": "attune", "actor": h["id"], "key": key}
	return {}


func _explore_sensible() -> Dictionary:
	var alive := GameState.living_players()
	if alive.is_empty():
		return {}
	# 1. a dying ally: the nearest standing hero walks over and tends them (free retries)
	for did in GameState.player_order:
		if GameState.is_dying(GameState.players[did]):
			var helper := _nearest(alive, GameState.players[did]["pos"])
			var hh: Dictionary = GameState.players[helper]
			var dp: Vector2i = GameState.players[did]["pos"]
			if _manhattan(hh["pos"], dp) == 1:
				return {"type": "move", "dir": dp - hh["pos"], "actor": helper}
			var d := _step(hh["pos"], _around(dp, 1), false)
			if d != Vector2i.ZERO:
				return {"type": "move", "dir": d, "actor": helper}
	# 2. a short rest when someone is hurt and can still spend Hit Point Dice
	if rest and GameState.rest_problem() == "":
		for id in alive:
			var h: Dictionary = GameState.players[id]
			if int(h.get("hit_dice", 0)) > 0 and int(h["hp"]) < int(h["max_hp"]) * rest_below:
				return {"type": "rest", "actor": alive[0]}
	# 3. potions for the badly hurt, before the next door
	for id in alive:
		var h: Dictionary = GameState.players[id]
		if GameState.potion_count(h) > 0 and int(h["hp"]) < int(h["max_hp"]) * potion_below_explore:
			return {"type": "use_item", "actor": id}
	# 3a. 0.11.0 T2: better gear the hero carries goes on; an item that wants attunement is chosen (a short rest learns it)
	if _gear_dirty:
		for id in alive:
			var gi := gear_intent(GameState.players[id])
			if not gi.is_empty():
				return gi
		_gear_dirty = false
	# 3b. spells out of a fight (Mage Armor once a long rest)
	for id in alive:
		var cast := SpellBot.explore_cast(GameState, GameState.players[id])
		if not cast.is_empty():
			return cast
	# 4. pick up what lies in the room a hero stands in (a potion may be among it)
	var best := ""
	var best_r: Array = [Vector2i.ZERO, 0]
	for id in alive:
		var rid := GameState.dungeon.room_at(GameState.players[id]["pos"])
		var loot := {}
		for it in GameState.items:
			if rid >= 0 and not it.has("hazard") and GameState.dungeon.room_at(it["pos"]) == rid:   # not caltrops a hero spread
				loot[it["pos"]] = true
		if not loot.is_empty():
			var r := _route(GameState.players[id]["pos"], loot, false)
			if r[0] != Vector2i.ZERO and (best.is_empty() or int(r[1]) < int(best_r[1])):
				best = id
				best_r = r
	if not best.is_empty():
		return {"type": "move", "dir": best_r[0], "actor": best}
	# 5. the stairs, once enough of this level is open: everyone walks into the stairs' room,
	#    then the first hero there steps on them and leads the party down
	var stairs := _stairs_intent(alive)
	if not stairs.is_empty():
		return stairs
	# 5a. a haven (0.10.0): when a long rest would help, the party gathers there and sleeps
	var camp := _haven_rest(alive)
	if not camp.is_empty():
		return camp
	# 5b. the sturdiest hero (Armor Class, then HP) leads to the nearest unexplored door,
	#    so the front line opens it; the others gather within 2 squares of them first.
	var field := _door_field()
	var order := alive.duplicate()
	order.sort_custom(func(x, y):
		var hx: Dictionary = GameState.players[x]
		var hy: Dictionary = GameState.players[y]
		if int(hx["ac"]) != int(hy["ac"]):
			return int(hx["ac"]) > int(hy["ac"])
		return int(hx["hp"]) > int(hy["hp"]) if int(hx["hp"]) != int(hy["hp"]) else alive.find(x) < alive.find(y))
	# The leader stays the same until the next door opens, so the party doesn't dither.
	if not _leader in alive:
		_leader = str(order[0])
	var lead_dir := _downhill(_leader, field)
	if lead_dir == Vector2i.ZERO:
		for id in order:   # someone in the way: whoever can move on leads instead
			if _downhill(id, field) != Vector2i.ZERO:
				_leader = str(id)
				lead_dir = _downhill(id, field)
				break
	var leader := _leader if lead_dir != Vector2i.ZERO else ""
	if leader.is_empty():
		return _search_for_a_way(alive)   # no door to reach: look for a hidden one
	var lp: Vector2i = GameState.players[leader]["pos"]
	# Crowded rooms and corridors can make the party shuffle in circles: the first time the
	# same positions come round again, stop gathering until the next door (only downhill
	# steps are left, so the walk always ends).
	var key := str(alive.map(func(i): return GameState.players[i]["pos"]))
	if _seen.has(key):
		_gather_off = true
	_seen[key] = true
	for id in alive if not _gather_off else []:
		var f: Dictionary = GameState.players[id]
		if id == leader or _no_gather.has(id) or _manhattan(f["pos"], lp) <= 2:
			continue
		var d := _step(f["pos"], _around(lp, 2), false)
		if d != Vector2i.ZERO:
			return {"type": "move", "dir": d, "actor": id, "_gather": true}
	# 6. a new room: whoever sees best searches it once (free out of a fight)
	if search_rooms:
		var sr := GameState.dungeon.room_at(lp)
		if sr > 0 and not GameState.searched.has(sr):
			var eye := ""
			for id in alive:
				if GameState.dungeon.room_at(GameState.players[id]["pos"]) == sr and (eye == "" or
						Rules.check_modifier(GameState.players[id], "wis", "perception") > Rules.check_modifier(GameState.players[eye], "wis", "perception")):
					eye = id
			if eye != "":
				return {"type": "search", "actor": eye}
	# 7. the leader walks on
	return {"type": "move", "dir": lead_dir, "actor": leader}


## Rooms opened on this level (the entrance not counted).
func _rooms_this_level() -> int:
	return GameState.dungeon.rooms.size() - 1


## Takes the stairs once `descend_after` rooms are open on this level: walk everyone into
## the stairs' room, then step on the stairs and go down; when the others can't get there,
## the host leads the whole party down (confirm). {} when not (yet), or when the stairs
## can't be reached at all (then the party explores on until the next door opens).
var _stairs_off := false
func _stairs_intent(alive: Array) -> Dictionary:
	var d: DungeonGenerator = GameState.dungeon
	if _stairs_off or d.stairs == DungeonGenerator.NO_STAIRS or _rooms_this_level() < descend_after:
		return {}
	var rid := d.room_at(d.stairs)
	var room_tiles := {}
	for p in d.room_floor_tiles(d.rooms[rid]):
		room_tiles[p] = true
	var on := ""
	for id in alive:
		if GameState.players[id]["pos"] == d.stairs:
			on = id
	for id in alive:   # the others walk into the stairs' room
		var h: Dictionary = GameState.players[id]
		if d.room_at(h["pos"]) != rid:
			var step := _step(h["pos"], room_tiles, false)
			if step != Vector2i.ZERO:
				return {"type": "move", "dir": step, "actor": id}
	if on != "":
		var camp := SpellBot.long_rest_intent(GameState, alive)   # a long rest by the stairs first, when it helps
		if not camp.is_empty():
			return camp
		return {"type": "descend", "actor": on, "confirm": true}   # all here, or the rest can't come: the host leads
	for id in alive:   # someone steps on the stairs
		if d.room_at(GameState.players[id]["pos"]) == rid:
			var step := _step(GameState.players[id]["pos"], {d.stairs: true}, false)
			if step != Vector2i.ZERO:
				return {"type": "move", "dir": step, "actor": id}
	_stairs_off = true   # no way to them now
	return {}


## No door left to reach: a hero searches the room it stands in if it hasn't, else walks
## to a room it hasn't searched. {} when every room has been searched by everyone.
func _search_for_a_way(alive: Array) -> Dictionary:
	var d: DungeonGenerator = GameState.dungeon
	for id in alive:
		var rid := d.room_at(GameState.players[id]["pos"])
		if rid >= 0 and not id in GameState.searched.get(rid, []):
			return {"type": "search", "actor": id}
	for id in alive:
		var goals := {}
		for room in d.rooms:
			if not id in GameState.searched.get(int(room["id"]), []):
				for p in d.room_floor_tiles(room):
					goals[p] = true
		var step := _step(GameState.players[id]["pos"], goals, false)
		if step != Vector2i.ZERO:
			return {"type": "move", "dir": step, "actor": id}
	return {}


# --- path helpers --------------------------------------------------------------------------

## First step of a shortest walk from `start` to a tile in `goals` (not `start`
## itself), or ZERO. Unexplored doors are never walked through; with `doors` the walk
## may end on one (stepping on it opens it).
func _step(start: Vector2i, goals: Dictionary, doors: bool) -> Vector2i:
	return _route(start, goals, doors)[0]


## [first step, length] of that walk, or [ZERO, 0].
func _route(start: Vector2i, goals: Dictionary, doors: bool) -> Array:
	var blocked := {}
	for id in GameState.player_order:
		var h: Dictionary = GameState.players[id]
		if int(h["hp"]) > 0 or GameState.is_dying(h):
			blocked[h["pos"]] = true
	var dungeon: DungeonGenerator = GameState.dungeon
	var first := {start: Vector2i.ZERO}
	var dist := {start: 0}
	var queue: Array = [start]
	var head := 0
	while head < queue.size() and head < 4000:
		var p: Vector2i = queue[head]
		head += 1
		var door := DungeonGenerator.is_closed_door(dungeon.get_tile(p))
		if p != start and (goals.has(p) or (doors and door)):
			return [first[p], dist[p]]
		if door:
			continue
		for d in DIRS:
			var q: Vector2i = p + d
			if first.has(q) or blocked.has(q) or not GameState.monster_at(q).is_empty():
				continue
			if DungeonGenerator.is_closed_door(dungeon.get_tile(q)):
				if not doors:
					continue
			elif not dungeon.is_walkable(q):
				continue
			first[q] = d if p == start else first[p]
			dist[q] = int(dist[p]) + 1
			queue.append(q)
	return [Vector2i.ZERO, 0]


## A step for hero `id` that gets it closer to a door on `field`, onto a free tile, or ZERO.
func _downhill(id: String, field: Dictionary) -> Vector2i:
	var hp: Vector2i = GameState.players[id]["pos"]
	if not field.has(hp):
		return Vector2i.ZERO
	for d in DIRS:
		var q: Vector2i = hp + d
		if field.has(q) and int(field[q]) < int(field[hp]) and GameState.player_at(q).is_empty() and GameState.monster_at(q).is_empty():
			return d
	return Vector2i.ZERO


## Steps from every reachable tile to the nearest unexplored door (doors are 0),
## walking around sleeping creatures. Cached until a door opens or a creature moves.
var _field_key := []
var _field := {}
func _door_field() -> Dictionary:
	var key := [GameState.map_version, GameState.event_seq if GameState.mode == "combat" else GameState.monsters.size(), GameState.monsters.size(), GameState.dungeon]
	if key == _field_key:
		return _field
	var dungeon: DungeonGenerator = GameState.dungeon
	var dist := {}
	var queue: Array = []
	for p in dungeon.doors:
		if dungeon.is_known_door(p):   # locked and trapped ones too: walking in works on them
			dist[p] = 0
			queue.append(p)
	var head := 0
	while head < queue.size():
		var p: Vector2i = queue[head]
		head += 1
		for d in DIRS:
			var q: Vector2i = p + d
			if dist.has(q) or not dungeon.is_open_floor(q) or not GameState.monster_at(q).is_empty():
				continue
			dist[q] = int(dist[p]) + 1
			queue.append(q)
	_field_key = key
	_field = dist
	return dist


## Tiles next to a monster (awake ones only, or any).
func _around_monsters(awake_only: bool) -> Dictionary:
	var out := {}
	for id in GameState.monsters:
		var m: Dictionary = GameState.monsters[id]
		if not awake_only or m["awake"]:
			out.merge(_around(m["pos"], 1))
	return out


## Tiles next to a dying hero.
func _around_dying() -> Dictionary:
	var out := {}
	for id in GameState.player_order:
		if GameState.is_dying(GameState.players[id]):
			out.merge(_around(GameState.players[id]["pos"], 1))
	return out


## Tiles within `r` steps (grid distance) of p, p itself left out.
func _around(p: Vector2i, r: int) -> Dictionary:
	var out := {}
	for x in range(-r, r + 1):
		for y in range(-r, r + 1):
			if absi(x) + absi(y) <= r and (x != 0 or y != 0):
				out[p + Vector2i(x, y)] = true
	return out


func _is_door(p: Vector2i) -> bool:
	return DungeonGenerator.is_closed_door(GameState.dungeon.get_tile(p))


func _anyone_dying() -> bool:
	for id in GameState.player_order:
		if GameState.is_dying(GameState.players[id]):
			return true
	return false


func _weakest_awake_next_to(p: Vector2i) -> String:
	var best := ""
	for d in DIRS:
		var mid := GameState.monster_at(p + d)
		if mid.is_empty() or not GameState.monsters[mid]["awake"]:
			continue
		if best.is_empty() or int(GameState.monsters[mid]["hp"]) < int(GameState.monsters[best]["hp"]):
			best = mid
	return best


func _nearest(ids: Array, p: Vector2i) -> String:
	var best := str(ids[0])
	for id in ids:
		if _manhattan(GameState.players[id]["pos"], p) < _manhattan(GameState.players[best]["pos"], p):
			best = str(id)
	return best


func _manhattan(a: Vector2i, b: Vector2i) -> int:
	return absi(a.x - b.x) + absi(a.y - b.y)


# --- tallies from the event stream ----------------------------------------------------------

func _on_event(ev: Dictionary) -> void:
	if str(ev.get("type", "")) in ["item_gained", "item_lost", "equipped", "attuned", "level_up", "short_rest"]:
		_gear_dirty = true   # 0.11.0 T2: look at the gear again
	_tally_loot(ev)   # 0.11.0 T4
	match str(ev["type"]):
		"door_open":
			_no_gather.clear()
			_stairs_off = false
			_leader = ""
			_seen.clear()
			_gather_off = false
			_stats["rooms"] = int(_stats["rooms"]) + 1
			_stats["levels_at_room"].append(_party_level())
			var room: Dictionary = GameState.dungeon.rooms[int(ev["room"])] if int(ev["room"]) < GameState.dungeon.rooms.size() else {}
			_stats["max_depth"] = maxi(int(_stats["max_depth"]), int(room.get("depth", 0)))
		"combat_start":
			_fight = {"rounds": 1, "damage": 0, "downs": 0, "kinds": {}, "foes": {}, "level": _party_level(), "biome": _biome_here()}
			for id in GameState.monsters:   # everyone awake when it starts (they woke before this event)
				if GameState.monsters[id]["awake"]:
					_note_foe(str(id))
		"turn_start":
			if not _fight.is_empty():
				_fight["rounds"] = maxi(int(_fight["rounds"]), int(ev["round"]))
		"woke", "spawned":
			var id := str(ev.get("actor", ""))
			if not _fight.is_empty() and GameState.monsters.has(id) and GameState.monsters[id]["awake"]:
				_note_foe(id)
		"ranged_attack", "save", "opportunity_attack", "second_wind", "disengage":
			_tally_choice(ev)
			if str(ev["type"]) == "ranged_attack" and GameState.players.has(str(ev["target"])):
				if not _fight.is_empty():
					_fight["damage"] = int(_fight["damage"]) + int(ev["damage"])
				if ev["hit"]:
					_last_hit_by[str(ev["target"])] = str(ev.get("attacker_key", "?"))
			var foe := str(ev.get("actor" if str(ev["type"]) == "save" else "target", ""))
			if not _fight.is_empty() and GameState.monsters.has(foe):
				_note_foe(foe)   # a creature shot at or made to save took part
		"attack":
			if GameState.players.has(str(ev["target"])):
				if not _fight.is_empty():
					_fight["damage"] = int(_fight["damage"]) + int(ev["damage"])
				if ev["hit"]:
					_last_hit_by[str(ev["target"])] = str(ev.get("attacker_key", "?"))
			elif not _fight.is_empty() and GameState.monsters.has(str(ev["target"])):
				_note_foe(str(ev["target"]))
		"hero_down":
			_stats["downs"] = int(_stats["downs"]) + 1
			if not _fight.is_empty():
				_fight["downs"] = int(_fight["downs"]) + 1
		"hero_die":
			_stats["deaths"].append(str(_last_hit_by.get(str(ev["actor"]), "?")))
			_stats["death_biomes"].append(str(_fight.get("biome", _biome_here())))   # 0.12.0 T5: where (deaths[i]'s biome)
		"healed":
			if str(ev.get("item_id", "")) == "hit_dice":
				_stats["hit_dice"] = int(_stats["hit_dice"]) + int(ev.get("dice", 1))
			elif str(ev.get("item_id", "")) == "second_wind" or ev.get("spell", false):
				pass   # counted by its own event
			else:
				_stats["potions"] = int(_stats["potions"]) + 1
		"short_rest":
			_stats["rests"] = int(_stats["rests"]) + 1
		"spell_cast":
			if int(ev.get("slot", 0)) > 0:
				_stats["spells"] = int(_stats["spells"]) + 1
				_stats["spell_kinds"][str(ev["spell"])] = int(_stats["spell_kinds"].get(str(ev["spell"]), 0)) + 1
			if str(ev["spell"]) in ["sleep", "hold_person"] and not _fight.is_empty():
				_fight["control"] = true   # ROADMAP 0.8.0: Sleep or Hold Person must not make fights trivial
		"long_rest":
			_stats["long_rests_broken" if ev.get("interrupted", false) else "long_rests"] = int(_stats["long_rests_broken" if ev.get("interrupted", false) else "long_rests"]) + 1
		"level_up":
			_stats["level_ups"] = int(_stats["level_ups"]) + 1
		"xp":
			_stats["xp"] = int(_stats["xp"]) + int(ev["xp"])
		"action_surge", "divine_spark", "steady_aim", "uncanny_dodge", "help", "shove", "turn_undead", "escape":
			var key := str(ev["type"]) + "s"
			_stats[key] = int(_stats[key]) + 1
		"preserve_life":
			_stats["preserve_lives"] = int(_stats["preserve_lives"]) + 1
		"trait":
			_stats["traits"] = int(_stats["traits"]) + 1
			var tk := "%s %s" % [ev["key"], ev["trait"]]
			_stats["trait_kinds"][tk] = int(_stats["trait_kinds"].get(tk, 0)) + 1
		"species_trait":   # 0.9.0: Giant Ancestry, Adrenaline Rush, Relentless Endurance at work
			_stats["species_kinds"][str(ev["trait"])] = int(_stats["species_kinds"].get(str(ev["trait"]), 0)) + 1
		"mastery":
			_stats["masteries"] = int(_stats["masteries"]) + 1
			_stats["mastery_kinds"][str(ev["mastery"])] = int(_stats["mastery_kinds"].get(str(ev["mastery"]), 0)) + 1
		"surprised":
			_stats["surprised"] = int(_stats["surprised"]) + 1
		"condition_on":   # T1's event; a hero dropping to 0 HP (Unconscious) is counted as a down
			if GameState.players.has(str(ev["actor"])) and str(ev.get("source", "")) != Conditions.DYING["id"]:
				_stats["hero_conditions"] = int(_stats["hero_conditions"]) + 1
		"descend":
			_stats["dungeon_levels"] = int(_stats["dungeon_levels"]) + 1
			_stairs_off = false
			_leader = ""
			_seen.clear()
			_no_gather.clear()
		"search":
			_stats["searches"] = int(_stats["searches"]) + 1
		"secret_found":
			_stats["secrets"] = int(_stats["secrets"]) + 1
		"trap_found":
			_stats["traps_found"] = int(_stats["traps_found"]) + 1
		"trap_triggered":
			_stats["traps_hit"] = int(_stats["traps_hit"]) + 1
			_stats["trap_damage"] = int(_stats["trap_damage"]) + int(ev.get("damage", 0))
		"trap_disarmed":
			_stats["disarmed"] = int(_stats["disarmed"]) + 1
		"lock_picked":
			_stats["locks_picked"] = int(_stats["locks_picked"]) + 1
		"door_forced":
			_stats["doors_forced"] = int(_stats["doors_forced"]) + 1
		"door_locked":
			if str(ev.get("actor", "")) != "":
				_stats["lock_fails"] = int(_stats["lock_fails"]) + 1
		"combat_end":
			_fight["rounds"] = maxi(int(_fight.get("rounds", 1)), GameState.round_num)
			_close_fight()
		"party_fallen":
			_stats["wiped"] = true
			_stats["wipe_depth"] = int(_stats["max_depth"])
			_stats["wipe_biome"] = str(_fight.get("biome", _biome_here()))
			if not _fight.is_empty():
				_fight["rounds"] = maxi(int(_fight["rounds"]), GameState.round_num)
				_stats["wipe_kinds"] = _fight["kinds"].keys()
				_close_fight()


## 0.12.0 T5: the biome the fight is in: the `region` of the room its first awake creature
## stands in (T1's rooms carry it), else of the room the party's first hero stands in, else
## the biome of the level (Biomes.of()).
func _biome_here() -> String:
	var rooms: Array = GameState.dungeon.rooms if GameState.dungeon != null else []
	var ids: Array = []
	for id in GameState.monsters:
		if GameState.monsters[id].get("awake", false):
			ids.append(int(GameState.monsters[id].get("room", -1)))
			break
	if not GameState.player_order.is_empty() and GameState.dungeon != null:
		ids.append(GameState.dungeon.room_at(GameState.players[GameState.player_order[0]]["pos"]))
	for r in ids:
		if int(r) >= 0 and int(r) < rooms.size() and str(rooms[int(r)].get("region", "")) != "":
			return str(rooms[int(r)]["region"])
	return Biomes.of(GameState.setting_id, int(GameState.dungeon_level) + 1, int(GameState.world_seed))


## The party's level: the lowest level among its heroes who are not dead (1 if all are).
func _party_level() -> int:
	var out := 0
	for id in GameState.player_order:
		var h: Dictionary = GameState.players[id]
		if not h.get("dead", false):
			out = int(h.get("level", 1)) if out == 0 else mini(out, int(h.get("level", 1)))
	return maxi(1, out)


## A creature that took part in the current fight: its kind, and its XP once (by id).
func _note_foe(id: String) -> void:
	var key := str(GameState.monsters[id]["key"])
	_fight["kinds"][key] = true
	if not _fight["foes"].has(id):
		var spec := GameData.monster(key)
		_fight["foes"][id] = spec.xp if spec != null else 0


## Counts the combat choices: shots and cantrips by heroes, Second Winds, Disengages,
## opportunity attacks each way, creatures' shots.
func _tally_choice(ev: Dictionary) -> void:
	match str(ev["type"]):
		"ranged_attack":
			if GameState.players.has(str(ev["attacker"])):
				if ev.get("spell", false) and GameData.spell(str(ev.get("with", ""))) != null and GameData.spell(str(ev["with"])).level > 0:
					return   # a levelled spell: counted by spell_cast
				var key := "cantrips" if ev.get("spell", false) else "shots"
				_stats[key] = int(_stats[key]) + 1
			else:
				_stats["creature_shots"] = int(_stats["creature_shots"]) + 1
		"save":
			# a hero's saving-throw cantrip (or Divine Spark), not a creature's save against a trait or a shove
			var sp := GameData.spell(str(ev.get("with", "")))
			if (sp != null and sp.level == 0 and not ev.get("repeat", false)) or str(ev.get("with", "")) == "divine_spark":
				_stats["cantrips"] = int(_stats["cantrips"]) + 1
		"second_wind":
			_stats["second_winds"] = int(_stats["second_winds"]) + 1
		"disengage":
			if GameState.players.has(str(ev["actor"])):   # a Goblin's Nimble Escape is counted with the traits
				_stats["disengages"] = int(_stats["disengages"]) + 1
		"opportunity_attack":
			var k := "oa_by_heroes" if GameState.players.has(str(ev["attacker"])) else "oa_by_creatures"
			_stats[k] = int(_stats[k]) + 1


func _close_fight() -> void:
	if _fight.is_empty():
		return
	var f := _fight.duplicate(true)
	f["kinds"] = f["kinds"].keys()
	f["xp"] = f["foes"].values().reduce(func(a, x): return a + int(x), 0)
	f["foes"] = f["foes"].size()
	_stats["fights"].append(f)
	_fight = {}


# --- whole runs (0.10.0 T1) ----------------------------------------------------------------------

var _lair_fight := -1
var _haven_off := false   # no way into the haven now: explore on until the next door


## A long rest in a haven when one would help (as SpellBot.long_rest_intent judges it): the
## others walk into the haven room a hero stands in, then one calls the rest. {} when not.
func _haven_rest(alive: Array) -> Dictionary:
	if run_length == "" or _haven_off:
		return {}
	var havens := Run.haven_rooms(GameState)
	var d: DungeonGenerator = GameState.dungeon
	var rid := -1
	for id in alive:
		var r := d.room_at(GameState.players[id]["pos"])
		if r in havens:
			rid = r
			break
	if rid < 0 or not _rest_would_help(alive):
		return {}
	for id in GameState.player_order:   # the long rest's own refusals (once a level, foes near...)
		if int(GameState.players[id].get("long_rest_level", -1)) == GameState.dungeon_level and id in alive:
			return {}
	var tiles := {}
	for p in d.room_floor_tiles(d.rooms[rid]):
		tiles[p] = true
	for id in alive:
		if d.room_at(GameState.players[id]["pos"]) != rid:
			var step := _step(GameState.players[id]["pos"], tiles, false)
			if step == Vector2i.ZERO:
				_haven_off = true
				return {}
			return {"type": "move", "dir": step, "actor": id}
	var camp := SpellBot.long_rest_intent(GameState, alive)
	if camp.is_empty():
		_haven_off = true
	return camp


func _rest_would_help(alive: Array) -> bool:
	for id in alive:
		var h: Dictionary = GameState.players[id]
		if Spellcasting.is_caster(h):
			var most := Spellcasting.slots_max(h)
			for k in most.size():
				if int(h["slots"][k]) < most[k]:
					return true
		if int(h["hp"]) < int(h["max_hp"]) * 0.7 or int(h.get("hit_dice", 0)) < int(h.get("level", 1)):
			return true
	return false

## A run with a goal: the run length for new_game(), and the run's own tallies (won, the lair
## reached, the lair fight) from its events.
func _run_begin() -> void:
	_stats.merge({"won": false, "lair_reached": false, "lair_rounds": 0, "run_length": run_length, "lair_key": ""})
	_lair_fight = -1
	if run_length != "":
		GameState.run_options = {"run_length": run_length}
		GameState.game_event.connect(_on_run_event)


func _run_end() -> void:
	if GameState.game_event.is_connected(_on_run_event):
		GameState.game_event.disconnect(_on_run_event)
	if not _fight.is_empty():
		_close_fight()
	if _lair_fight >= 0 and _lair_fight < _stats["fights"].size():
		_stats["lair_rounds"] = int(_stats["fights"][_lair_fight]["rounds"])


func _on_run_event(ev: Dictionary) -> void:
	match str(ev["type"]):
		"door_open":
			_haven_off = false
		"lair_woke":
			_stats["lair_reached"] = true
			_stats["lair_key"] = str(ev.get("key", ""))
			_lair_fight = _stats["fights"].size()   # the fight it starts or joins
		"delve_won":
			_stats["won"] = true


## The whole-run table (scripts/playtest.sh --runs=standard): per party size, wins, rooms
## opened, the lair reached and its fight's rounds, against the 0.10.0 pass criteria (a win in
## 30-60 % of runs, 25-40 rooms, a lair fight of 3-8 rounds).
static func run_table(games: Array) -> String:
	var lines: Array = ["size  runs  won    lair   rooms(med, 25-40)        lair rounds(med, 3-8)   by creature (won/fought)"]
	var by_size := {}
	for g in games:
		by_size.get_or_add(int(g["size"]), []).append(g)
	var keys: Array = by_size.keys()
	keys.sort()
	keys.append("all")
	by_size["all"] = games
	for k in keys:
		var list: Array = by_size[k]
		var won := list.filter(func(g): return g["won"]).size()
		var lair := list.filter(func(g): return g["lair_reached"]).size()
		var rooms: Array = list.map(func(g): return int(g["rooms"]))
		var in_rooms := rooms.filter(func(r): return r >= 25 and r <= 40).size()
		var won_rooms: Array = list.filter(func(g): return g["won"]).map(func(g): return int(g["rooms"]))
		var won_in := won_rooms.filter(func(r): return r >= 25 and r <= 40).size()
		var fought: Array = list.filter(func(g): return g["lair_reached"] and int(g["lair_rounds"]) > 0)
		var lr: Array = fought.map(func(g): return int(g["lair_rounds"]))
		var in_lr := lr.filter(func(r): return r >= 3 and r <= 8).size()
		var kinds := {}
		for g in fought:
			var e: Array = kinds.get_or_add(str(g["lair_key"]), [0, 0])
			e[1] += 1
			if g["won"]:
				e[0] += 1
		var kt: Array = []
		for kk in kinds:
			kt.append("%s %d/%d" % [kk, kinds[kk][0], kinds[kk][1]])
		lines.append("%-5s %4d  %4.0f%%  %4.0f%%  %s (%3.0f%% in)   %s (%3.0f%% in)   %s" % [str(k), list.size(), 100.0 * won / maxi(1, list.size()),
			100.0 * lair / maxi(1, list.size()), _median(rooms).lpad(5) + " [%d-%d]" % [rooms.min() if not rooms.is_empty() else 0, rooms.max() if not rooms.is_empty() else 0],
			100.0 * in_rooms / maxi(1, list.size()), _median(lr).lpad(4), 100.0 * in_lr / maxi(1, fought.size()), ", ".join(kt)])
		lines.append("      won runs: rooms median %s [%d-%d], %.0f%% in 25-40" % [_median(won_rooms), won_rooms.min() if not won_rooms.is_empty() else 0,
			won_rooms.max() if not won_rooms.is_empty() else 0, 100.0 * won_in / maxi(1, won_rooms.size())])
	return "\n".join(lines)


# --- the report --------------------------------------------------------------------------------

## The class mixes for a party of `size`: each class leads once, the others follow in
## file order (as Character.party_choices() fills a hot-seat party).
static func mixes(size: int) -> Array:
	var ids: Array = GameData.classes.keys()
	var out: Array = []
	for start in ids.size():
		var mix: Array = []
		for i in size:
			mix.append(ids[(start + i) % ids.size()])
		out.append(mix)
	return out


## Loot (0.11.0 T4, the pass criteria's bot measure): Uncommon things picked up per hero by the
## end of a game (target: one to three in a Standard run), magic things and gold per hero, and
## Rare things laid in rooms before dungeon level 3 (target: none).
static func loot_line(games: Array) -> String:
	var heroes := 0
	var uncommon := 0
	var magic := 0
	var gold := 0
	var rare_early := 0
	var rare := 0
	for g in games:
		heroes += int(g.get("size", 0))
		uncommon += int(g.get("uncommon_found", 0))
		magic += int(g.get("magic_found", 0))
		gold += int(g.get("gold_found", 0))
		rare_early += int(g.get("rare_early", 0))
		rare += int(g.get("rare_found", 0))
	var per := func(v: int) -> float: return float(v) / maxf(1.0, float(heroes))
	return "Loot per hero: Uncommon per hero %.1f picked up (1-3 in a Standard run), magic %.1f, Rare %.2f, gold %.0f gp; Rare laid before level 3: %d" % [
		per.call(uncommon), per.call(magic), per.call(rare), per.call(gold) / 100.0, rare_early]


## Counts a pickup and a new room's finds for loot_line().
func _tally_loot(ev: Dictionary) -> void:
	match str(ev["type"]):
		"gold":   # T2: coins picked up from the floor
			if str(ev.get("from", "")) == "floor":
				_stats["gold_found"] = int(_stats.get("gold_found", 0)) + maxi(0, int(ev.get("cp", 0)))
		"item_picked_up":   # T2's pickup (its old "pickup" event comes beside it)
			var key := str(ev.get("key", ""))
			if key == "":
				return
			var r := Loot.rarity_of(key)
			if r == "uncommon":
				_stats["uncommon_found"] = int(_stats.get("uncommon_found", 0)) + 1
			if Loot.rarities.find(r) >= Loot.rarities.find("common") and key != "potion_of_healing" and r != "mundane":
				_stats["magic_found"] = int(_stats.get("magic_found", 0)) + 1
			if Loot.is_rare(key):
				_stats["rare_found"] = int(_stats.get("rare_found", 0)) + 1
		"door_open":
			if int(GameState.dungeon_level) >= Loot.rare_from_level - 1:
				return
			for it in GameState.items:
				if GameState.dungeon.room_at(it["pos"]) == int(ev["room"]) and it.has("key") and Loot.is_rare(str(it["key"])):
					_stats["rare_early"] = int(_stats.get("rare_early", 0)) + 1


## Text table, one row per party size plus a total: what G3's checks read.
static func table(games: Array, survive_rooms: int = 8) -> String:
	var by_size := {}
	for g in games:
		var k := int(g["size"])
		if not by_size.has(k):
			by_size[k] = []
		by_size[k].append(g)
	var keys: Array = by_size.keys()
	keys.sort()
	var lines: Array = []
	lines.append("| party | games | survive %d rooms | rooms (median) | wipes | fights/game | rounds/fight median, p90 | fights in 2-6 rounds | foes/fight median, max | foe XP/fight median, p90 | damage taken/fight median | potions/game | rests/game | hit dice/game | downs/game | deaths/game |" % survive_rooms)
	lines.append("|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|")
	for k in keys + ["all"]:
		var list: Array = games if str(k) == "all" else by_size[k]
		lines.append(_row(str(k), list, survive_rooms))
	lines.append("")
	lines.append("Wipes by depth: " + _histogram(games.filter(func(g): return g["wiped"]).map(func(g): return int(g["wipe_depth"]))))
	var causes := {}
	for g in games:
		for c in g["deaths"]:
			causes[c] = int(causes.get(c, 0)) + 1
	lines.append("Deaths by creature: " + _top(causes))
	var wipes := {}
	for g in games:
		for c in g["wipe_kinds"]:
			wipes[c] = int(wipes.get(c, 0)) + 1
	lines.append("Creatures in the wiping fight: " + _top(wipes))
	var long := {}
	for g in games:
		for f in g["fights"]:
			if int(f["rounds"]) > 6:
				for c in f["kinds"]:
					long[c] = int(long.get(c, 0)) + 1
	lines.append("Creatures in fights of 7+ rounds: " + _top(long))
	var mix_rows: Array = []
	var by_mix := {}
	for g in games:
		var mk := str(g["mix"])
		if not by_mix.has(mk):
			by_mix[mk] = []
		by_mix[mk].append(g)
	for mk in by_mix:
		var list: Array = by_mix[mk]
		var ok := list.filter(func(g): return _survived(g, survive_rooms)).size()
		mix_rows.append("%s %d/%d" % [mk, ok, list.size()])
	lines.append("Survived %d rooms by mix: %s" % [survive_rooms, ", ".join(mix_rows)])
	var n := float(maxi(1, games.size()))
	var choice := func(key: String) -> float: return games.reduce(func(a, g): return a + int(g.get(key, 0)), 0) / n
	lines.append("Combat choices per game: shots %.1f, cantrips %.1f, Second Winds %.2f, Disengages %.2f, opportunity attacks by heroes %.2f / by creatures %.2f, creatures' shots %.1f" % [
		choice.call("shots"), choice.call("cantrips"), choice.call("second_winds"), choice.call("disengages"),
		choice.call("oa_by_heroes"), choice.call("oa_by_creatures"), choice.call("creature_shots")])
	lines.append("Levels per game: level-ups %.1f, party XP %.0f; class features: Action Surges %.2f, Divine Sparks %.2f, Steady Aims %.2f, Uncanny Dodges %.2f" % [
		choice.call("level_ups"), choice.call("xp"), choice.call("action_surges"), choice.call("divine_sparks"), choice.call("steady_aims"), choice.call("uncanny_dodges")])
	if games.any(func(g): return int(g.get("mercies", 0)) > 0):
		lines.append("The GM's mercy per game (0.10.0 difficulty): %.2f" % choice.call("mercies"))
	var kinds := {}
	var mkinds := {}
	for g in games:
		for k in g.get("trait_kinds", {}):
			kinds[k] = int(kinds.get(k, 0)) + int(g["trait_kinds"][k])
		for k in g.get("mastery_kinds", {}):
			mkinds[k] = int(mkinds.get(k, 0)) + int(g["mastery_kinds"][k])
	lines.append("Tricks per game (0.8.0 T3): creature traits at work %.1f, Weapon Masteries %.1f, Helps %.2f, Shoves %.2f, Turn Undead %.2f, Preserve Life %.2f, escapes %.2f, creatures surprised %.2f, conditions on heroes %.2f" % [
		choice.call("traits"), choice.call("masteries"), choice.call("helps"), choice.call("shoves"), choice.call("turn_undeads"), choice.call("preserve_lives"),
		choice.call("escapes"), choice.call("surprised"), choice.call("hero_conditions")])
	lines.append("Traits seen: " + _top(kinds) + "; masteries: " + _top(mkinds))
	var sp_kinds := {}
	var sp_heroes := {}
	for g in games:
		for k in g.get("species_kinds", {}):
			sp_kinds[k] = int(sp_kinds.get(k, 0)) + int(g["species_kinds"][k])
		for sid in g.get("species", []):
			sp_heroes[sid] = int(sp_heroes.get(sid, 0)) + 1
	lines.append("Species (0.9.0): heroes %s; traits at work: %s" % [_top(sp_heroes), _top(sp_kinds) if not sp_kinds.is_empty() else "none"])
	var casters := games.filter(func(g): return int(g.get("casters", 0)) > 0)
	var per_caster: Array = casters.map(func(g): return float(g.get("spells", 0)) / float(g["casters"]))
	var skinds := {}
	for g in casters:
		for k in g.get("spell_kinds", {}):
			skinds[k] = int(skinds.get(k, 0)) + int(g["spell_kinds"][k])
	lines.append("Spells: levelled spells per caster per game %s (median %s; %d of %d caster games at 3 or more), long rests per game %.2f (broken %.2f); most cast: %s" % [
		"%.1f" % (per_caster.reduce(func(a, x): return a + x, 0.0) / maxf(1.0, per_caster.size())), _median(per_caster),
		per_caster.filter(func(x): return x >= 3.0).size(), per_caster.size(), choice.call("long_rests"), choice.call("long_rests_broken"), _top(skinds)])
	var ctl: Array = []
	var other: Array = []
	for g in games:
		for f in g["fights"]:
			if int(f.get("level", 1)) <= 3:
				(ctl if f.get("control", false) else other).append(int(f["rounds"]))
	lines.append("Sleep or Hold Person at party levels 1-3: %d fights, rounds median %s (the others: %d, median %s)" % [ctl.size(), _median(ctl), other.size(), _median(other)])
	lines.append(levels_table(games, survive_rooms))
	lines.append(fights_by_level(games))
	var deeper := games.filter(func(g): return int(g.get("dungeon_levels", 1)) > 1).size()
	lines.append("Doors per game: searches %.1f, secret doors found %.2f, traps found %.2f / disarmed %.2f / sprung %.2f (damage %.1f), locks picked %.2f, doors forced %.2f, failed tries %.2f; games that took the stairs: %d of %d" % [
		choice.call("searches"), choice.call("secrets"), choice.call("traps_found"), choice.call("disarmed"), choice.call("traps_hit"),
		choice.call("trap_damage"), choice.call("locks_picked"), choice.call("doors_forced"), choice.call("lock_fails"), deeper, games.size()])
	lines.append(loot_line(games))   # 0.11.0 T4
	var stuck := games.filter(func(g): return g["stuck"] and not g["wiped"]).size()
	if stuck > 0:
		lines.append("Games that ran out of doors or got stuck before the goal: %d" % stuck)
	return "\n".join(lines)


## The party's level (its lowest hero's) when rooms 4, 8, 12, 16 and 20 opened, by party
## size: the median, and the share at level 3 or more, of the games that got that far.
static func levels_table(games: Array, survive_rooms: int) -> String:
	var marks: Array = [4, 8, 12, 16, 20]
	var lines: Array = ["| party | " + " | ".join(marks.map(func(r): return "level at room %d (median, >=3)" % r)) + " | final level (median, max) |",
		"|---|" + "---|".repeat(marks.size() + 1)]
	var by_size := {}
	for g in games:
		var k := str(g["size"])
		if not by_size.has(k):
			by_size[k] = []
		by_size[k].append(g)
	var keys: Array = by_size.keys()
	keys.sort()
	for k in keys + ["all"]:
		var list: Array = games if k == "all" else by_size[k]
		var cells: Array = []
		for r in marks:
			var at: Array = list.filter(func(g): return g["levels_at_room"].size() >= r).map(func(g): return int(g["levels_at_room"][r - 1]))
			if at.is_empty():
				cells.append("-")
				continue
			at.sort()
			cells.append("%d (%d%%, n=%d)" % [at[at.size() / 2], roundi(100.0 * at.filter(func(v): return v >= 3).size() / at.size()), at.size()])
		var fin: Array = list.map(func(g): return int(g["final_level"]))
		fin.sort()
		lines.append("| %s | %s | %d, %d |" % [k, " | ".join(cells), fin[fin.size() / 2], fin.max()])
	return "\n".join(lines)


## Fights by the party's level when they started (is the encounter budget fair at levels
## 2-5?): how many, rounds (median), one-round fights, 2-6 rounds, downs per fight, wipes.
static func fights_by_level(games: Array) -> String:
	var lines: Array = ["| party level | fights | rounds median | 1 round | 2-6 rounds | foes median | foe XP median | downs/fight | wiping fights |", "|---|---|---|---|---|---|---|---|---|"]
	var by := {}
	for g in games:
		for f in g["fights"]:
			var lv := int(f.get("level", 1))
			if not by.has(lv):
				by[lv] = []
			by[lv].append(f)
	var wipes := {}
	for g in games:
		if g["wiped"] and not g["fights"].is_empty():
			var lv := int(g["fights"][-1].get("level", 1))
			wipes[lv] = int(wipes.get(lv, 0)) + 1
	var keys: Array = by.keys()
	keys.sort()
	for lv in keys:
		var fs: Array = by[lv]
		var rounds: Array = fs.map(func(f): return int(f["rounds"]))
		rounds.sort()
		var foes: Array = fs.map(func(f): return int(f["foes"]))
		foes.sort()
		var xp: Array = fs.map(func(f): return int(f["xp"]))
		xp.sort()
		var n := float(fs.size())
		lines.append("| %d | %d | %d | %d%% | %d%% | %d | %d | %.2f | %d |" % [lv, fs.size(), rounds[rounds.size() / 2],
			roundi(100.0 * rounds.filter(func(r): return r == 1).size() / n), roundi(100.0 * rounds.filter(func(r): return r >= 2 and r <= 6).size() / n),
			foes[foes.size() / 2], xp[xp.size() / 2], fs.reduce(func(a, f): return a + int(f["downs"]), 0) / n, int(wipes.get(lv, 0))])
	return "\n".join(lines)


## 0.12.0: the per-biome table (ROADMAP 0.12.0 pass criteria: median fight 2-4 rounds in every
## biome), one table merged from T1's and T5's: fights by the biome they were fought in (the
## region of the fight's room, the level's biome where a room has none): how many, rounds (median,
## p90, in 2-4, in 2-6), downs per fight, wipes, deaths and the creatures that killed there, and
## the three creatures met most. One row per biome in the order first met (cellars first).
static func biome_table(games: Array) -> String:
	var rows := {}
	var order: Array = []
	var row := func(b: String) -> Dictionary:
		if not rows.has(b):
			rows[b] = {"rounds": [], "downs": 0, "wipes": 0, "deaths": {}, "kinds": {}}
			order.append(b)
		return rows[b]
	for g in games:
		for f in g["fights"]:
			var r: Dictionary = row.call(str(f.get("biome", "?")))
			r["rounds"].append(int(f["rounds"]))
			r["downs"] = int(r["downs"]) + int(f.get("downs", 0))
			for k in f["kinds"]:
				r["kinds"][k] = int(r["kinds"].get(k, 0)) + 1
		if g["wiped"]:
			var wb := str(g.get("wipe_biome", ""))
			if wb == "" and not g["fights"].is_empty():
				wb = str(g["fights"][-1].get("biome", "?"))
			var r: Dictionary = row.call(wb if wb != "" else "?")
			r["wipes"] = int(r["wipes"]) + 1
		var where: Array = g.get("death_biomes", [])
		for i in g["deaths"].size():
			var r: Dictionary = row.call(str(where[i]) if i < where.size() else "?")
			r["deaths"][g["deaths"][i]] = int(r["deaths"].get(g["deaths"][i], 0)) + 1
	var lines: Array = ["| biome | fights | rounds median | rounds p90 | in 2-4 rounds | in 2-6 rounds | downs/fight | wipes | deaths | deaths by creature | creatures met most |",
		"|---|---|---|---|---|---|---|---|---|---|---|"]
	for b in order:
		var r: Dictionary = rows[b]
		var rounds: Array = r["rounds"]
		var n := float(rounds.size())
		var pct := func(lo: int, hi: int) -> String:
			return ("%d%%" % roundi(100.0 * rounds.filter(func(x): return x >= lo and x <= hi).size() / n)) if n > 0 else "-"
		var deaths: int = r["deaths"].values().reduce(func(a, x): return a + int(x), 0)
		lines.append("| %s | %d | %s | %s | %s | %s | %s | %d | %d | %s | %s |" % [b, rounds.size(),
			_median(rounds) if n > 0 else "-", _pct(rounds, 0.9) if n > 0 else "-", pct.call(2, 4), pct.call(2, 6),
			("%.2f" % (int(r["downs"]) / n)) if n > 0 else "-", r["wipes"], deaths, _top(r["deaths"]), _top3(r["kinds"])])
	return "\n".join(lines)


static func _top3(counts: Dictionary) -> String:
	var ks: Array = counts.keys()
	ks.sort_custom(func(a, b): return int(counts[a]) > int(counts[b]) or (int(counts[a]) == int(counts[b]) and str(a) < str(b)))
	return ", ".join(ks.slice(0, 3).map(func(k): return "%s %d" % [k, counts[k]]))


## Survived `n` rooms: still standing at the end, or wiped only after opening more than n.
static func _survived(g: Dictionary, n: int) -> bool:
	return int(g["rooms"]) > n if g["wiped"] else (int(g["rooms"]) >= n or g["stuck"])


static func _row(label: String, list: Array, n: int) -> String:
	var fights: Array = []
	for g in list:
		fights.append_array(g["fights"])
	var rounds: Array = fights.map(func(f): return int(f["rounds"]))
	var dmg: Array = fights.map(func(f): return int(f["damage"]))
	var foes: Array = fights.map(func(f): return int(f.get("foes", 0)))
	var xp: Array = fights.map(func(f): return int(f.get("xp", 0)))
	var in_range := fights.filter(func(f): return int(f["rounds"]) >= 2 and int(f["rounds"]) <= 6).size()
	var short := fights.filter(func(f): return int(f["rounds"]) < 2).size()
	var games := maxi(1, list.size())
	var ok := list.filter(func(g): return _survived(g, n)).size()
	return "| %s | %d | %d%% | %s | %d | %.1f | %s, %s | %d%% (1: %d%%, 7+: %d%%) | %s, %s | %s, %s | %s | %.2f | %.2f | %.2f | %.2f | %.2f |" % [
		label, list.size(), roundi(100.0 * ok / games), _median(list.map(func(g): return int(g["rooms"]))),
		list.filter(func(g): return g["wiped"]).size(), float(fights.size()) / games,
		_median(rounds), _pct(rounds, 0.9), roundi(100.0 * in_range / maxi(1, fights.size())),
		roundi(100.0 * short / maxi(1, fights.size())), roundi(100.0 * (fights.size() - in_range - short) / maxi(1, fights.size())),
		_median(foes), _pct(foes, 1.0), _median(xp), _pct(xp, 0.9), _median(dmg),
		_sum(list, "potions") / games, _sum(list, "rests") / games, _sum(list, "hit_dice") / games,
		_sum(list, "downs") / games, list.reduce(func(a, g): return a + g["deaths"].size(), 0) / float(games)]


static func _sum(list: Array, key: String) -> float:
	return float(list.reduce(func(a, g): return a + int(g[key]), 0))


static func _median(values: Array) -> String:
	return _pct(values, 0.5)


static func _pct(values: Array, q: float) -> String:
	if values.is_empty():
		return "-"
	var v := values.duplicate()
	v.sort()
	return str(v[clampi(int(ceil(q * v.size())) - 1, 0, v.size() - 1)])


static func _histogram(values: Array) -> String:
	if values.is_empty():
		return "none"
	var h := {}
	for v in values:
		h[v] = int(h.get(v, 0)) + 1
	var keys: Array = h.keys()
	keys.sort()
	return ", ".join(keys.map(func(k): return "depth %d: %d" % [k, h[k]]))


static func _top(counts: Dictionary) -> String:
	if counts.is_empty():
		return "none"
	var keys: Array = counts.keys()
	keys.sort_custom(func(a, b): return counts[a] > counts[b] if counts[a] != counts[b] else str(a) < str(b))
	return ", ".join(keys.slice(0, 8).map(func(k): return "%s %d" % [k, counts[k]]))
