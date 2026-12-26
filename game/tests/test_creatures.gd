class_name CreatureTests
extends RefCounted
## Tests for the biomes' creatures (ROADMAP 0.12.0 track T5; docs/DATA.md "Monsters" and
## "Creature traits"): the new SRD 5.2.1 stat blocks (checked against the SRD's numbers), their
## defenses and traits (each played trait at work, each unplayed one listed with a reason), the
## stand-in tokens, instincts and every world's names for them, `biome_only` (out of the common
## pool unless the playtest's --new-creatures or a biome's weights bring them in), and that an
## encounter holding each one can be built within the SRD XP budget at its CR. Run from
## test_main.gd: CreatureTests.run(self). Uses CombatTests' arena.

## The creatures 0.12.0 adds (T1's biomes.json monster_weights may name these).
const NEW := ["violet_fungus", "swarm_of_bats", "swarm_of_rats", "swarm_of_insects", "rust_monster", "specter",
	"giant_crab", "sahuagin", "ice_mephit", "steam_mephit"]
## The SRD 5.2.1 numbers of each: [cr, ac, hp, speed squares, dex, attack bonus, damage, type, size].
const SRD := {
	"violet_fungus": [0.25, 5, "4d8", 1, 1, 2, "1d8", "plant", "medium"],
	"swarm_of_bats": [0.25, 12, "2d10", 6, 15, 4, "2d4", "beast", "large"],
	"swarm_of_rats": [0.25, 10, "4d8-4", 6, 11, 2, "2d4", "beast", "medium"],
	"swarm_of_insects": [0.5, 11, "3d8+6", 4, 13, 3, "2d4+1", "beast", "medium"],
	"rust_monster": [0.5, 14, "6d8+6", 8, 12, 3, "1d8+1", "monstrosity", "medium"],
	"specter": [1.0, 12, "5d8", 10, 14, 4, "2d6", "undead", "medium"],
	"giant_crab": [0.125, 15, "3d8", 6, 13, 3, "1d6+1", "beast", "medium"],
	"sahuagin": [0.5, 12, "4d8+4", 6, 11, 3, "1d6+1", "fiend", "medium"],
	"ice_mephit": [0.5, 11, "6d6", 6, 13, 3, "1d4+1", "elemental", "small"],
	"steam_mephit": [0.25, 10, "5d6", 6, 11, 2, "1d4", "elemental", "small"],
}


static func run(t: Node) -> void:
	Hooks.reset()
	_test_data(t)
	_test_names_art_instincts(t)
	_test_pool(t)
	_test_encounters(t)
	_test_swarm(t)
	_test_multiattacks_and_grab(t)
	_test_rust_monster(t)
	_test_rust_on_gear(t)
	_test_life_drain(t)
	_test_blood_frenzy(t)
	_test_blurred_form(t)
	_test_death_burst(t)
	_test_breath(t)
	_test_replay_and_save(t)
	GameData.pool_all = false
	Hooks.reset()


static func _hero(i: int) -> Dictionary:
	return CombatTests._hero(i)


static func _since(type: String, seq: int) -> Array:
	return GameState.recent_events.filter(func(e): return e["type"] == type and int(e["seq"]) > seq)


static func _tough(h: Dictionary) -> void:
	h["hp"] = 500
	h["max_hp"] = 500


# --- data -----------------------------------------------------------------------------------

static func _test_data(t: Node) -> void:
	t.check(GameData.errors.is_empty(), "creatures: game data loads without errors (%s)" % str(GameData.errors))
	var raw: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(GameData.MONSTERS_PATH))
	var entries := {}
	for e in raw["monsters"]:
		entries[str(e["key"])] = e
	for key in NEW:
		var sp := GameData.monster(key)
		t.check(sp != null, "creatures: %s loads" % key)
		if sp == null:
			continue
		var n: Array = SRD[key]
		t.check(sp.cr == float(n[0]) and sp.ac == int(n[1]) and sp.hp == str(n[2]) and sp.speed == int(n[3]) and sp.dex == int(n[4])
			and sp.attack_bonus == int(n[5]) and sp.damage == str(n[6]) and sp.ctype == str(n[7]) and sp.size == str(n[8]),
			"creatures: %s's stat block matches the SRD 5.2.1 (CR %s, AC %d, HP %s, %d squares, Dex %d, %+d, %s, %s %s)" % [key, n[0], n[1], n[2], n[3], n[4], n[5], n[6], n[8], n[7]])
		t.check(sp.cr >= 0.125 and sp.cr <= 2.0 and not sp.lair, "creatures: %s is CR 1/8 to 2, within the depth caps" % key)
		t.check(sp.biome_only, "creatures: %s is met only in its biomes (biome_only)" % key)
		t.check(str(entries[key].get("_srd", "")).contains("SRD 5.2.1") or str(entries[key].get("_srd", "")).begins_with("p. "), "creatures: %s cites the SRD page" % key)
		t.check(entries[key].get("_check", false), "creatures: %s's estimated page is flagged _check" % key)
		t.check(sp.saves.size() == 6 and sp.damage_type != "", "creatures: %s has its six saves and its attack's damage type" % key)
		# every trait the stat block has is played (a Traits id) or listed as not played, with a reason
		for u in sp.unplayed:
			t.check(str(u["id"]) != "" and str(u["name"]) != "" and str(u["why"]) != "", "creatures: %s's unplayed %s says why" % [key, u["id"]])
		for tr in sp.traits:
			t.check(str(tr["id"]) in GameData.TrickRules.TRAITS, "creatures: %s's trait %s is one the engine plays" % [key, tr["id"]])
	t.check(not GameData.monsters.has("shrieker_fungus"), "creatures: no Shrieker Fungus (CR 0, below the depth caps' 1/8)")
	t.check(not GameData.monsters.has("winter_wolf_pup"), "creatures: no Winter Wolf pup (not in the SRD 5.2.1)")
	# numbers spot-checked against the SRD 5.2.1 stat blocks
	var sw := GameData.monster("swarm_of_rats")
	t.check(sw.trait_ids["swarm"]["bloodied_damage"] == "1d4" and sw.resistances == ["bludgeoning", "piercing", "slashing"]
		and "grappled" in sw.condition_immunities and "prone" in sw.condition_immunities and sw.saves["dex"] == 2,
		"creatures: Swarm of Rats: Bites 1d4 while Bloodied; resists B/P/S; can't be Grappled or knocked Prone; Dex save +2")
	t.check(GameData.monster("swarm_of_insects").damage_type == "poison" and GameData.monster("swarm_of_insects").trait_ids["swarm"]["bloodied_damage"] == "1d4+1",
		"creatures: Swarm of Insects bites with poison, 1d4+1 while Bloodied")
	var rm: Dictionary = GameData.monster("rust_monster").trait_ids["rust_metal"]
	t.check(int(rm["dc"]) == 11 and rm["ability"] == "dex" and int(rm["uses"]) == 2 and int(rm["armor_floor"]) == 10 and int(rm["weapon_floor"]) == -5,
		"creatures: Rust Monster: Antennae twice, DC 11 Dexterity; armour destroyed at AC 10, a weapon at -5")
	for a in rm["metal_armor"]:
		t.check(GameData.item(str(a)).get("category", "") == "armor", "creatures: metal armour %s is a catalogue armour" % a)
	for w in rm["nonmetal_weapons"]:
		t.check(GameData.item(str(w)).get("category", "") == "weapon", "creatures: wooden weapon %s is a catalogue weapon" % w)
	var spc := GameData.monster("specter")
	t.check("necrotic" in spc.immunities and "poison" in spc.immunities and "slashing" in spc.resistances and spc.has_trait("life_drain") and spc.ctype == "undead",
		"creatures: Specter: Undead, immune to necrotic and poison, resists slashing; Life Drain")
	var crab := GameData.monster("giant_crab")
	t.check(crab.attack("claw")["rider"]["condition"] == "grappled" and crab.attack("claw")["rider"]["escape_dc"] == 11 and not "large" in crab.attack("claw")["rider"]["sizes"],
		"creatures: Giant Crab's Claw grapples a Medium or smaller target (escape DC 11)")
	t.check(GameData.monster("sahuagin").multiattack == ["claw", "claw"] and GameData.monster("sahuagin").has_trait("blood_frenzy") and GameData.monster("sahuagin").resistances == ["acid", "cold"],
		"creatures: Sahuagin Warrior: two Claws, Blood Frenzy, resists acid and cold")
	t.check(GameData.monster("violet_fungus").multiattack == ["rotting_touch", "rotting_touch"] and GameData.monster("violet_fungus").damage_type == "necrotic",
		"creatures: Violet Fungus: two necrotic Rotting Touches")
	var ice := GameData.monster("ice_mephit")
	t.check(ice.trait_ids["death_burst"]["damage_type"] == "cold" and ice.trait_ids["death_burst"]["ability"] == "con" and ice.trait_ids["breath"]["dice"] == "3d4"
		and int(ice.trait_ids["breath"]["recharge"]) == 6 and int(ice.trait_ids["breath"]["feet"]) == 15 and "fire" in ice.vulnerabilities and "cold" in ice.immunities
		and ice.attack("claw")["plus"][0] == {"dice": "1d4", "type": "cold"},
		"creatures: Ice Mephit: Frost Breath 3d4 cold (recharge 6, 15-ft cone), Death Burst 2d4 cold (Con), fire-vulnerable, cold-immune, Claw plus 1d4 cold")
	var steam := GameData.monster("steam_mephit")
	t.check(steam.has_trait("blurred_form") and steam.trait_ids["death_burst"]["ability"] == "dex" and steam.trait_ids["death_burst"]["damage_type"] == "fire"
		and steam.trait_ids["breath"]["dice"] == "2d4" and "fire" in steam.immunities, "creatures: Steam Mephit: Blurred Form, Death Burst 2d4 fire (Dex), Steam Breath 2d4")
	# undead and the trait names the player sees
	for id in ["swarm", "rust_metal", "life_drain", "blood_frenzy", "blurred_form", "death_burst", "breath"]:
		t.check(Traits.TRAIT_NAMES.has(id), "creatures: trait %s has a name" % id)


static func _test_names_art_instincts(t: Node) -> void:
	for key in NEW:
		t.check(ResourceLoader.exists("res://art/monsters/%s.png" % key), "creatures: %s has a stand-in token (art/monsters/%s.png)" % [key, key])
		t.check(GameData.instinct(key) != "", "creatures: %s has an instinct (instincts.json)" % key)
		for w in GameData.settings:
			var ws: WorldSetting = GameData.settings[w]
			t.check(ws.monster_name(key) != "", "creatures: %s names %s" % [w, key])
	# the GM's and the log's name in a world
	GameState.new_game(77, ["A"], 1, [{"class": "fighter"}], "saltmill")
	t.check(GameState.monster_display_name("ice_mephit") == GameData.settings["saltmill"].monster_name("ice_mephit"), "creatures: a world's name for its creature is the one shown")
	# who talks: the Sahuagin and the mephits speak, the rest don't
	t.check(Parley.talks("sahuagin") and Parley.talks("ice_mephit") and Parley.talks("steam_mephit"), "creatures: the Sahuagin and the mephits can be talked to (instincts.json talks)")
	t.check(not Parley.talks("swarm_of_rats") and not Parley.talks("specter") and not Parley.talks("violet_fungus"), "creatures: swarms, fungi and the Specter (it can't speak) don't talk")


static func _test_pool(t: Node) -> void:
	GameData.pool_all = false
	for key in NEW:
		t.check(not GameData.in_common_pool(key), "creatures: %s stays out of the common pool (only its biomes' weights bring it)" % key)
	t.check(GameData.in_common_pool("goblin") and not GameData.in_common_pool("owlbear"), "creatures: an ordinary creature is in the pool, a lair creature isn't")
	GameData.pool_all = true
	t.check(NEW.all(func(k): return GameData.in_common_pool(k)) and not GameData.in_common_pool("owlbear"), "creatures: --new-creatures puts them in the mix (never a lair creature)")
	GameData.pool_all = false
	# many rolls at depth 20, level 5: none of the new creatures without the switch; each with it
	GameState.new_game(91, ["A", "B", "C"], 1, [{"class": "fighter"}, {"class": "rogue"}, {"class": "cleric"}], "")
	var seen_off := {}
	var seen_on := {}
	for pass_ in 2:
		GameData.pool_all = pass_ == 1
		for i in 2000:
			var rng := RandomNumberGenerator.new()
			rng.seed = 1000 + i
			var g := GameState.roll_monster_group(rng, 1 + i % 21, [1 + int(i / 21.0) % 5, 1 + int(i / 21.0) % 5, 1 + int(i / 21.0) % 5])
			if g.is_empty():
				continue
			for k in [str(g["key"]), str(g.get("leader", ""))]:
				if k in NEW:
					(seen_on if pass_ == 1 else seen_off)[k] = true
	GameData.pool_all = false
	t.check(seen_off.is_empty(), "creatures: without biome weights no ordinary room rolls a new creature in 2000 rooms (%s)" % str(seen_off.keys()))
	t.check(seen_on.size() == NEW.size(), "creatures: with --new-creatures every one turns up in 2000 rooms (%s of %d: missing %s)" % [seen_on.size(), NEW.size(), str(NEW.filter(func(k): return not seen_on.has(k)))])


## For every new creature and party level 1-5 whose CR cap reaches it: an encounter of it is
## built within the XP budget (the SRD's Step 3), at every depth band.
static func _test_encounters(t: Node) -> void:
	var b := GameData.balance
	var problems: Array = []
	var built := {}
	for key in NEW:
		var sp := GameData.monster(key)
		for size in [2, 3, 4]:
			for lv in range(1, 6):
				for depth in [1, 5, 10, 20]:
					if b.max_cr_for(depth, lv) + 0.0001 < sp.cr:
						continue
					var levels: Array = []
					for i in size:
						levels.append(lv)
					var budget := GameState.encounter_budget(depth, levels, false)
					var most := clampi(b.max_per_character * size, 1, b.max_group)
					var count := GameState._count_for(sp.xp, budget, most)
					if sp.xp * count > budget + 0.0001:
						problems.append("%s lv%d x%d depth %d: %d x %d XP over %.0f" % [key, lv, size, depth, count, sp.xp, budget])
					else:
						built[key] = true
	t.check(problems.is_empty(), "creatures: each group fits the SRD XP budget wherever its CR is allowed %s" % str(problems.slice(0, 5)))
	t.check(built.size() == NEW.size(), "creatures: an encounter of each can be built within the budget at its CR (%d of %d)" % [built.size(), NEW.size()])
	# and the encounter roll itself picks one when it is the only kind allowed: within budget
	GameState.new_game(92, ["A", "B"], 1, [{"class": "fighter"}, {"class": "rogue"}], "")
	for key in NEW:
		var sp := GameData.monster(key)
		var lv := 1
		while lv < 5 and b.max_cr_for(1, lv) + 0.0001 < sp.cr:
			lv += 1
		var rng := RandomNumberGenerator.new()
		rng.seed = 5
		var budget := GameState.encounter_budget(1, [lv, lv], false)
		var pick := GameState._pick_kind(rng, [key], budget, 4, b.min_spend_for(lv))
		var count := GameState._count_for(sp.xp, budget, 4)
		t.check(pick == key and (sp.xp * count <= budget + 0.0001), "creatures: a level-%d pair meets %d %s (%d XP of %.0f)" % [lv, count, key, sp.xp * count, budget])


# --- traits at work -------------------------------------------------------------------------

static func _test_swarm(t: Node) -> void:
	CombatTests._arena(["fighter"])
	var f := _hero(0)
	_tough(f)
	var mid := CombatTests._creature("swarm_of_rats", Vector2i(3, 12), true, 14)
	var m: Dictionary = GameState.monsters[mid]
	CombatTests._fight(mid)
	Resolve.take_damage(GameState, m, 6, "fire", f)   # 8 of 14: not Bloodied yet
	t.check(m["damage"] == "2d4", "swarm: above half its HP its Bites do 2d4")
	var seq := GameState.event_seq
	Resolve.take_damage(GameState, m, 2, "fire", f)   # 6 of 14: Bloodied
	t.check(m["damage"] == "1d4" and _since("trait", seq).any(func(e): return e["trait"] == "swarm"), "swarm: once Bloodied its Bites do 1d4 (the trait shows)")
	var healed := Resolve.heal(GameState, m, 5, str(f["id"]), "test", "test")
	t.check(int(healed) == 0 and int(m["hp"]) == 6, "swarm: it can't regain Hit Points (%s)" % str(healed))
	var d := Resolve.adjust_damage(GameState, m, 9, "slashing", f)
	t.check(int(d["amount"]) == 4 and d["adjust"] == "resisted", "swarm: resists slashing (9 -> 4)")
	t.check(not Conditions.apply(GameState, m, "prone", {"id": f["id"], "name": f["name"]}, {"until": "permanent"}), "swarm: can't be knocked Prone")


static func _test_multiattacks_and_grab(t: Node) -> void:
	CombatTests._arena(["fighter"])
	var f := _hero(0)
	_tough(f)
	f["ac"] = -50
	var v := CombatTests._creature("violet_fungus", Vector2i(3, 12))
	CombatTests._fight(v)
	var seq := GameState.event_seq
	TraitTests._creature_turn(v)
	var hits := _since("attack", seq)
	t.check(hits.size() == 2 and hits.all(func(e): return e["with"] == "rotting_touch" and e["damage_type"] == "necrotic"), "violet fungus: two necrotic Rotting Touches a turn (%d)" % hits.size())
	GameState._remove_monster(v)
	var s := CombatTests._creature("sahuagin", Vector2i(3, 12))
	CombatTests._fight(s)
	seq = GameState.event_seq
	TraitTests._creature_turn(s)
	t.check(_since("attack", seq).size() == 2, "sahuagin: two Claws a turn")
	GameState._remove_monster(s)
	var c := CombatTests._creature("giant_crab", Vector2i(3, 12))
	CombatTests._fight(c)
	TraitTests._creature_turn(c)
	t.check(Conditions.has(f, "grappled") and str(GameState.monsters[c].get("grappling", "")) == str(f["id"]) and Traits.escape_dc(GameState, f) == 11,
		"giant crab: its Claw grapples (escape DC 11)")
	# a fungus barely moves: one square a turn
	GameState._remove_monster(c)
	Conditions.remove(GameState, f, "grappled")
	var far := CombatTests._creature("violet_fungus", Vector2i(8, 12))
	CombatTests._fight(far)
	var before: Vector2i = GameState.monsters[far]["pos"]
	TraitTests._creature_turn(far)
	t.check(Rules.squares_between(before, GameState.monsters[far]["pos"]) <= 1, "violet fungus: moves 5 feet at most")


static func _gear_hero(class_id: String) -> Dictionary:
	CombatTests._arena([class_id])
	var h := _hero(0)
	_tough(h)
	return h


static func _test_rust_monster(t: Node) -> void:
	var f := _gear_hero("fighter")   # Chain Mail and a Longsword (the class kit)
	var armor := str(f["equipped"].get("armor", ""))
	t.check(armor == "chain_mail", "rust: the arena's Fighter wears Chain Mail (%s)" % armor)
	var ac0 := int(f["ac"])
	var rm := CombatTests._creature("rust_monster", Vector2i(3, 12))
	var m: Dictionary = GameState.monsters[rm]
	CombatTests._fight(rm)
	TraitTests._force("fail_saves")
	var seq := GameState.event_seq
	var out := Traits.antennae(GameState, m, f)
	t.check(out == "worn" and int(f["ac"]) == ac0 - 1 and Inventory.wear_of(f, "armor") == 1, "rust: a failed Dex save rusts the Chain Mail (-1 AC: %d -> %d)" % [ac0, f["ac"]])
	t.check(_since("rider_save", seq).any(func(e): return e["with"] == "antennae") and _since("equipped", seq).any(func(e): return int(e.get("worn", 0)) == 1), "rust: the save and the worn gear are events (rider_save, equipped with worn)")
	# Multiattack: a Bite, then Antennae twice
	seq = GameState.event_seq
	TraitTests._creature_turn(rm)
	t.check(_since("attack", seq).size() == 1 and _since("rider_save", seq).filter(func(e): return e["with"] == "antennae").size() == 2 and Inventory.wear_of(f, "armor") == 3,
		"rust: its turn is one Bite and Antennae twice (armour now -%d)" % Inventory.wear_of(f, "armor"))
	# Chain Mail offers AC 16: destroyed when the penalty brings it to 10 (six failures)
	for i in 3:
		Traits.antennae(GameState, m, f)
	var bare := 10 + Rules.ability_modifier(int(f["abilities"]["dex"])) + (2 if f["equipped"].has("shield") else 0)
	t.check(not f["equipped"].has("armor") and not Inventory.has(f, "chain_mail") and int(f["ac"]) == bare,
		"rust: at AC 10 the Chain Mail crumbles: the Fighter is unarmoured (AC %d)" % f["ac"])
	# then the sword: -1 to hit a failure, destroyed at -5
	var ab0 := int(f["attack_bonus"])
	Traits.antennae(GameState, m, f)
	t.check(int(f["attack_bonus"]) == ab0 - 1 and Inventory.wear_of(f, "main_hand") == 1, "rust: then the Longsword rusts (-1 to hit)")
	TraitTests._unforce()
	TraitTests._force("pass_saves")
	t.check(Traits.antennae(GameState, m, f) == "saved" and Inventory.wear_of(f, "main_hand") == 1, "rust: a passed save keeps the gear whole")
	TraitTests._unforce()
	# Reflexive Antennae: when a hero hits it, its Reaction goes for the attacker's metal
	TraitTests._force("fail_saves")
	TraitTests._force("hit")
	m["has_reaction"] = true
	f["pos"] = m["pos"] + Vector2i.LEFT
	GameState._rebuild_indexes()
	CombatTests._fight(str(f["id"]))
	seq = GameState.event_seq
	Resolve.hero_melee(GameState, f, m)
	TraitTests._unforce()
	var reflex := _since("trait", seq).filter(func(e): return e["name"] == "Reflexive Antennae")
	t.check(reflex.size() == 1 and not m["has_reaction"], "rust: Reflexive Antennae when a hero's attack hits it (its Reaction)")
	# a wizard with a quarterstaff and no armour has nothing for it
	var w := _gear_hero("wizard")
	GameState.mode = "explore"
	Inventory.add(w, "quarterstaff", 1)
	GameState.handle_intent(int(w["owner"]), {"type": "equip", "actor": w["id"], "key": "quarterstaff", "slot": "main_hand"})
	t.check(str(w["equipped"]["main_hand"]) == "quarterstaff" and not w["equipped"].has("armor"), "rust: the Wizard holds a Quarterstaff, no armour")
	var rm2 := CombatTests._creature("rust_monster", Vector2i(3, 12))
	t.check(Traits.metal_target(w, GameData.monster("rust_monster").trait_ids["rust_metal"]).is_empty() and Traits.antennae(GameState, GameState.monsters[rm2], w) == "",
		"rust: no metal (a Quarterstaff, no armour): the Antennae find nothing")


static func _test_rust_on_gear(t: Node) -> void:
	# a worn penalty follows the armour: taken off (out of a fight), the hero's AC loses the whole
	# armour; put back on, the rusted armour's lower AC
	var f := _gear_hero("fighter")
	GameState.mode = "explore"
	var ac0 := int(f["ac"])
	var m := CombatTests._creature("rust_monster", Vector2i(30, 12), false)
	TraitTests._force("fail_saves")
	Traits.antennae(GameState, GameState.monsters[m], f)
	Traits.antennae(GameState, GameState.monsters[m], f)
	TraitTests._unforce()
	t.check(int(f["ac"]) == ac0 - 2, "rust on gear: two failures, AC -2")
	GameState.handle_intent(int(f["owner"]), {"type": "unequip", "actor": f["id"], "slot": "armor"})
	var bare := int(f["ac"])
	GameState.handle_intent(int(f["owner"]), {"type": "equip", "actor": f["id"], "key": "chain_mail", "slot": "armor"})
	t.check(bare < ac0 - 2 and f["equipped"].has("armor") and int(f["ac"]) == ac0 - 2, "rust on gear: off and on again, the rusted Chain Mail still gives AC %d (bare %d, now %d)" % [ac0 - 2, bare, f["ac"]])
	# one of a stack of mundane weapons rusts alone
	var r := _gear_hero("fighter")
	var sword := str(r["equipped"]["main_hand"])
	Inventory.add(r, sword, 1)
	var n0 := Inventory.count(r, sword)
	t.check(Traits.wear_gear(GameState, r, "main_hand", 1, -5) == "worn" and Inventory.count(r, sword) == n0 and Inventory.wear_of(r, "main_hand") == 1
		and Inventory.stacks(r).filter(func(st): return str(st["key"]) == sword).size() == 2, "rust on gear: one sword of a stack of %d is split off and rusts" % n0)


static func _test_life_drain(t: Node) -> void:
	CombatTests._arena(["fighter"])
	var f := _hero(0)
	f["hp"] = 40
	f["max_hp"] = 40
	f["ac"] = -50
	var s := CombatTests._creature("specter", Vector2i(3, 12))
	CombatTests._fight(s)
	TraitTests._creature_turn(s)
	var lost := 40 - int(f["hp"])
	t.check(lost > 0 and int(f["max_hp"]) == 40 - lost and int(f.get("drained", 0)) == lost, "life drain: the Specter's hit lowers the HP maximum by the damage (%d: max %d)" % [lost, f["max_hp"]])
	t.check(GameState.traits_seen.get("specter", []).has("life_drain"), "life drain: the party has seen it")
	Hooks.run("long_rest", GameState, {"hero": f, "told": []})
	t.check(int(f["max_hp"]) == 40 and int(f["hp"]) == 40 and not f.has("drained"), "life drain: a long rest gives the maximum back")
	var d := Resolve.adjust_damage(GameState, GameState.monsters[s], 10, "necrotic", f)
	t.check(int(d["amount"]) == 0, "life drain: the Specter takes no necrotic damage")


static func _test_blood_frenzy(t: Node) -> void:
	CombatTests._arena(["fighter"])
	var f := _hero(0)
	_tough(f)
	var s := CombatTests._creature("sahuagin", Vector2i(3, 12))
	var m: Dictionary = GameState.monsters[s]
	var full := Resolve.attack_test(GameState, m, f, "melee")
	f["hp"] = 499
	var hurt := Resolve.attack_test(GameState, m, f, "melee")
	t.check(int(full["mode"]) == 0 and int(hurt["mode"]) == 1 and "Blood Frenzy" in hurt["advantage"], "blood frenzy: Advantage only on a hero who has lost Hit Points (%s / %s)" % [full["mode"], hurt["mode"]])


static func _test_blurred_form(t: Node) -> void:
	CombatTests._arena(["fighter"])
	var f := _hero(0)
	var s := CombatTests._creature("steam_mephit", Vector2i(3, 12))
	var m: Dictionary = GameState.monsters[s]
	var test := Resolve.attack_test(GameState, f, m, "melee")
	t.check(int(test["mode"]) == -1 and "Blurred Form" in test["disadvantage"], "blurred form: attacks against the Steam Mephit have Disadvantage")
	Conditions.apply(GameState, m, "incapacitated", {"id": f["id"], "name": f["name"]}, {"until": "permanent"})
	t.check(int(Resolve.attack_test(GameState, f, m, "melee")["mode"]) == 0, "blurred form: not while it is Incapacitated")


static func _test_death_burst(t: Node) -> void:
	CombatTests._arena(["fighter", "rogue"])
	var f := _hero(0)
	var r := _hero(1)
	_tough(f)
	_tough(r)
	var mid := CombatTests._creature("ice_mephit", Vector2i(3, 12), true, 5)
	var m: Dictionary = GameState.monsters[mid]
	f["pos"] = m["pos"] + Vector2i.LEFT     # within 5 ft
	r["pos"] = m["pos"] + Vector2i(4, 0)     # 20 ft away
	var other := CombatTests._creature("steam_mephit", Vector2i(3, 11))   # a creature in the burst too (not cold-immune)
	GameState._rebuild_indexes()
	CombatTests._fight(str(f["id"]))
	TraitTests._force("fail_saves")
	var seq := GameState.event_seq
	Resolve.take_damage(GameState, m, 10, "slashing", f)
	GameState._monster_fell_check(m)
	TraitTests._unforce()
	var saves := _since("rider_save", seq).filter(func(e): return e["with"] == "death_burst")
	t.check(saves.size() == 1 and str(saves[0]["actor"]) == str(f["id"]) and int(saves[0]["damage"]) >= 2 and str(saves[0]["damage_type"]) == "cold" and int(f["hp"]) < 500 and int(r["hp"]) == 500,
		"death burst: the Ice Mephit bursts as it dies: the hero beside it takes cold damage, the one 20 ft away none")
	t.check(_since("save", seq).any(func(e): return e["with"] == "death_burst" and str(e["actor"]) == other), "death burst: another creature beside it saves too")
	t.check(not GameState.monsters.has(mid), "death burst: the mephit is gone")


static func _test_breath(t: Node) -> void:
	CombatTests._arena(["fighter", "rogue"])
	var f := _hero(0)
	var r := _hero(1)
	_tough(f)
	_tough(r)
	var mid := CombatTests._creature("ice_mephit", Vector2i(3, 12))
	var m: Dictionary = GameState.monsters[mid]
	f["pos"] = m["pos"] + Vector2i.LEFT
	r["pos"] = m["pos"] + Vector2i(-2, 0)    # behind the first, in the 15-ft cone
	GameState._rebuild_indexes()
	CombatTests._fight(mid)
	t.check(Traits.breath_victims(GameState, m, f["pos"]).size() == 2, "breath: both heroes stand in the 15-ft cone")
	t.check(str(Traits.melee_choice(GameState, m, f)["kind"]) == "breath", "breath: charged, the mephit chooses its Frost Breath")
	TraitTests._force("fail_saves")
	var seq := GameState.event_seq
	TraitTests._creature_turn(mid)
	TraitTests._unforce()
	var saves := _since("rider_save", seq).filter(func(e): return e["with"] == "breath")
	t.check(saves.size() == 2 and saves.all(func(e): return int(e["damage"]) >= 3 and int(e["damage"]) <= 12 and e["damage_type"] == "cold") and saves[0]["damage"] == saves[1]["damage"],
		"breath: each hero in the cone saves; one roll of 3d4 cold for both (%s)" % str(saves.map(func(e): return e["damage"])))
	t.check(m.get("breath_spent", false) and str(Traits.melee_choice(GameState, m, f)["kind"]) != "breath", "breath: spent, it claws until the breath recharges")
	# recharge: a 6 on a d6 at the start of its turn
	var back := 0
	for i in 60:
		m["breath_spent"] = true
		Resolve.turn_start(GameState, mid, m)
		if not m.get("breath_spent", false):
			back += 1
	t.check(back > 2 and back < 25, "breath: recharge 6: about 1 turn in 6 (%d of 60)" % back)
	# a fight's end brings it back
	m["breath_spent"] = true
	Hooks.run("combat_end", GameState, {"round": 1})
	t.check(not m.has("breath_spent"), "breath: back after the fight")
	# preview and turn agree
	m.erase("breath_spent")
	CombatTests._fight(mid)
	var intent := IntentPreview.of(GameState, mid)
	t.check(str(intent.get("attack", "")) == "Frost Breath", "breath: the intent preview names the Frost Breath (%s)" % str(intent))


static func _test_replay_and_save(t: Node) -> void:
	# a drained hero and a rusted stack survive a save's round trip (they are plain hero keys)
	CombatTests._arena(["fighter"])
	var f := _hero(0)
	f["drained"] = 3
	var st := Inventory.stack_of(f, str(f["equipped"]["armor"]))
	st["worn"] = 2
	var snap: Dictionary = GameState.to_snapshot(false)
	var round_trip = JSON.parse_string(JSON.stringify(snap))
	t.check(typeof(round_trip) == TYPE_DICTIONARY and str(round_trip).contains("\"drained\"") and str(round_trip).contains("\"worn\""), "save: drained and worn are in the saved state")
