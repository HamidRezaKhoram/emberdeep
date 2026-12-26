class_name SpeciesTests
extends RefCounted
## Tests for the 0.9.0 species (track T5; SRD 5.2.1 Character Origins: Gnome, Goliath, Orc;
## 0.10.0 S2: Dragonborn, Tiefling;
## scripts/core/species_traits.gd, data/rules/heroes.json species): every trait the data
## marks played has a test here (TESTED lists them; the data check below fails for a played
## trait missing from it), the rest are listed played false; Temporary Hit Points; the
## Giant Ancestry choice; each world's line for each species; the bots' species mix;
## replays and saves. Run from test_main.gd: SpeciesTests.run(self).

const FAR := CombatTests.FAR
## Every played trait of every species, and the test that shows it working.
const TESTED := {
	"dwarven_resilience": "test_conditions (Poisoned) and Resolve's resistance", "dwarven_toughness": "test_levels (HP per level)",
	"keen_senses": "test_chargen (species skills)", "brave": "test_conditions (Frightened)", "luck": "test_combat / test_readability (Halfling Luck)",
	"resourceful": "test_story (Heroic Inspiration on a long rest)", "skillful": "test_chargen", "versatile": "test_chargen (Origin feats)",
	"gnomish_cunning": "_test_gnomish_cunning", "giant_ancestry": "_test_stone_endurance, _test_fire_burn, _test_hill_tumble",
	"powerful_build": "_test_powerful_build", "adrenaline_rush": "_test_adrenaline_rush", "relentless_endurance": "_test_relentless_endurance",
	"draconic_ancestry": "_test_new_choices, _test_draconic_resistance", "damage_resistance": "_test_draconic_resistance",
	"breath_weapon": "_test_breath_weapon, _test_breath_line_and_allies", "fiendish_legacy": "_test_fiendish_legacy, _test_legacy_spells",
}


static func run(t: Node) -> void:
	Hooks.reset()
	_test_data(t)
	_test_bad_data(t)
	_test_choice(t)
	_test_gnomish_cunning(t)
	_test_powerful_build(t)
	_test_stone_endurance(t)
	_test_fire_burn(t)
	_test_hill_tumble(t)
	_test_adrenaline_rush(t)
	_test_temp_hp(t)
	_test_relentless_endurance(t)
	_test_rests(t)
	_test_new_data(t)
	_test_new_choices(t)
	_test_draconic_resistance(t)
	_test_breath_weapon(t)
	_test_breath_line_and_allies(t)
	_test_fiendish_legacy(t)
	_test_legacy_spells(t)
	_test_words(t)
	_test_worlds(t)
	_test_bot_mix(t)
	_test_replays_and_saves(t)
	Hooks.reset()


# --- the arena: heroes of the given choices at FAR (CombatTests' hall) --------------------------

static func _arena(choices: Array) -> void:
	var names: Array = []
	for i in choices.size():
		names.append("S%d" % (i + 1))
	GameState.new_game(4141, names, 1, choices, "")
	var g := DungeonGenerator.new(4141)
	for x in range(-1, 41):
		for y in range(-1, 16):
			g.tiles[FAR + Vector2i(x, y)] = DungeonGenerator.Tile.WALL if x < 0 or x > 39 or y < 0 or y > 14 else DungeonGenerator.Tile.FLOOR
	GameState.dungeon = g
	for i in GameState.player_order.size():
		GameState.players[GameState.player_order[i]]["pos"] = FAR + Vector2i(2 + 2 * i, 12)


static func _hero(i: int) -> Dictionary:
	return CombatTests._hero(i)


static func _last(type: String) -> Dictionary:
	return CombatTests._last(type)


static func _log_has(text: String, last_n: int = 12) -> bool:
	for e in GameState.log_entries.slice(maxi(0, GameState.log_entries.size() - last_n)):
		if text in str(e["text"]):
			return true
	return false


## Every attack roll hits (a test "d20" provider; _unforce() removes it).
static func _force_hits() -> void:
	Hooks.add("d20", "test_species_hit", func(_gs, tt):
		if tt["test"] == "attack":
			tt["bonuses"].append({"amount": 100, "why": "test"}), 1)


static func _unforce() -> void:
	Hooks.remove("d20", "test_species_hit")


# --- data --------------------------------------------------------------------------------------

static func _test_data(t: Node) -> void:
	t.check(GameData.errors.is_empty(), "species: game data loads without errors (%s)" % str(GameData.errors))
	for id in ["gnome", "goliath", "orc"]:
		t.check(GameData.species.has(id), "species: %s is playable (SRD 5.2.1 Character Origins)" % id)
	t.check(GameData.species.size() == 9, "species: nine to choose from (0.10.0: the Dragonborn and the Tiefling; %s)" % str(GameData.species.keys()))
	var gn: GameData.SpeciesSpec = GameData.species["gnome"]
	var go: GameData.SpeciesSpec = GameData.species["goliath"]
	var orc: GameData.SpeciesSpec = GameData.species["orc"]
	t.check(gn.speed == 30 and GameData.tricks.species_size["gnome"] == "small", "Gnome: Speed 30 ft, Small")
	t.check(go.speed == 35 and GameData.tricks.species_size["goliath"] == "medium" and int(Character.build({"class": "fighter", "species": "goliath"})["speed"]) == 7,
		"Goliath: Speed 35 ft (7 squares), Medium (Large Form cut)")
	t.check(orc.speed == 30 and GameData.tricks.species_size["orc"] == "medium", "Orc: Speed 30 ft, Medium")
	t.check(gn.save_advantage_abilities == ["int", "wis", "cha"], "Gnomish Cunning: Intelligence, Wisdom and Charisma saves")
	t.check(go.powerful_build and go.ancestry_default == "stone_endurance" and SpeciesTraits.ancestry_choices("goliath") == ["stone_endurance", "fire_burn", "hill_tumble"],
		"Goliath: Powerful Build; three Giant Ancestries played, Stone's Endurance by default (%s)" % str(SpeciesTraits.ancestry_choices("goliath")))
	t.check(go.ancestries.size() == 6 and not go.ancestries["cloud_jaunt"]["played"] and not go.ancestries["frost_chill"]["played"] and not go.ancestries["storm_thunder"]["played"],
		"Goliath: the other three ancestries are listed, not played")
	t.check(orc.adrenaline_rush and orc.relentless_hp == 1, "Orc: Adrenaline Rush, Relentless Endurance (1 HP)")
	# every trait of every species is listed; a played one has a test here or names the test that has it
	var untested: Array = []
	var bad: Array = []
	for sid in GameData.species:
		var sp: GameData.SpeciesSpec = GameData.species[sid]
		if sp.traits.is_empty():
			bad.append(sid)
		for tr in sp.traits:
			if tr["played"] and not TESTED.has(str(tr["id"])):
				untested.append("%s.%s" % [sid, tr["id"]])
	t.check(bad.is_empty(), "species: every species lists its SRD traits (%s)" % str(bad))
	t.check(untested.is_empty(), "species: every played trait has a test (TESTED), the rest are played: false (%s)" % str(untested))
	for sid in ["gnome", "orc", "dwarf", "elf", "dragonborn", "tiefling"]:
		var dv: Array = GameData.species[sid].traits.filter(func(tr): return str(tr["id"]) == "darkvision")
		t.check(dv.size() == 1 and not dv[0]["played"], "%s: Darkvision is listed, not played (no light and obscurement yet)" % sid)
	var lf: Array = go.traits.filter(func(tr): return str(tr["id"]) == "large_form")
	t.check(lf.size() == 1 and not lf[0]["played"], "Goliath: Large Form is listed, not played (cut: a Large hero needs a bigger footprint)")
	var lin: Array = gn.traits.filter(func(tr): return str(tr["id"]) == "gnomish_lineage")
	t.check(lin.size() == 1 and not lin[0]["played"], "Gnome: Gnomish Lineage is listed, not played (its spells are not in the curated list)")
	t.check(Hooks.listing().get("damaged", []).has("species") and Hooks.listing().get("d20", []).has("species"), "species: the module installs its providers (one Hooks.install() line)")


static func _test_bad_data(t: Node) -> void:
	var errs: Array[String] = []
	var sp := GameData.SpeciesSpec.new(GameData._Reader.new({"name": "X", "speed": 30, "hp_per_level": 0, "skill_choices": [], "skill_count": 0,
		"feat": "", "lucky": false, "save_advantage_abilities": ["luck"], "traits": [{"id": "a", "name": "A"}],
		"giant_ancestry": {"default": "nope", "choices": {"x": {"name": "X", "played": true, "dice": "zz"}}}}, "t.json", errs))
	var text := "\n".join(errs)
	t.check("not an ability" in text and "each trait is" in text and "not a played choice" in text and "dice expression" in text,
		"species: bad trait data is reported (%s)" % text)
	t.check(sp.ancestry_default == "x" and sp.traits.is_empty(), "species: a bad default falls back to a played ancestry; a bad trait is dropped")


# --- the choice: Giant Ancestry ------------------------------------------------------------------

static func _test_choice(t: Node) -> void:
	var ch := Character.choice({"class": "fighter", "species": "goliath", "ancestry": "fire_burn"})
	t.check(ch.get("ancestry") == "fire_burn" and Character.is_custom(ch), "a Goliath may pick Fire's Burn (a hand-picked part)")
	t.check(not Character.choice({"class": "fighter", "species": "goliath", "ancestry": "stone_endurance"}).has("ancestry"), "the default ancestry is left out of the choice")
	t.check(not Character.choice({"class": "fighter", "species": "goliath", "ancestry": "cloud_jaunt"}).has("ancestry"), "an ancestry not played is dropped")
	t.check(not Character.choice({"class": "fighter", "species": "goliath", "ancestry": 42}).has("ancestry"), "a malformed ancestry is dropped")
	t.check(not Character.choice({"class": "fighter", "species": "elf", "ancestry": "fire_burn"}).has("ancestry"), "only a Goliath has a Giant Ancestry")
	t.check(Character.choice(ch) == ch, "choice(choice(x)) == choice(x) with an ancestry")
	var h := Character.build(ch)
	t.check(SpeciesTraits.ancestry_of(h) == "fire_burn" and int(h["ancestry_used"]) == 0, "the hero carries its ancestry (in its choice) and its uses")
	var plain := Character.build({"class": "rogue", "species": "halfling"})
	for k in ["ancestry_used", "rush_used", "relentless_used", "temp_hp"]:
		t.check(not plain.has(k), "an older species' hero carries no %s (hashes stay)" % k)
	var orc := Character.build({"class": "fighter", "species": "orc"})
	t.check(int(orc["rush_used"]) == 0 and orc["relentless_used"] == false and SpeciesTraits.ancestry_of(orc) == "", "an Orc carries Adrenaline Rush and Relentless Endurance, no ancestry")


# --- Gnomish Cunning, Powerful Build ---------------------------------------------------------------

static func _test_gnomish_cunning(t: Node) -> void:
	_arena([{"class": "wizard", "species": "gnome"}, {"class": "wizard", "species": "elf"}])
	var gnome := _hero(0)
	var elf := _hero(1)
	for a in ["int", "wis", "cha"]:
		var test := Resolve.save_test(GameState, gnome, a, 12)
		t.check("Gnomish Cunning" in test["advantage"] and int(test["mode"]) == 1, "Gnomish Cunning: Advantage on a %s save" % a)
		t.check(not "Gnomish Cunning" in Resolve.save_test(GameState, elf, a, 12)["advantage"], "an Elf has no Gnomish Cunning (%s)" % a)
	for a in ["str", "dex", "con"]:
		t.check(not "Gnomish Cunning" in Resolve.save_test(GameState, gnome, a, 12)["advantage"], "Gnomish Cunning: no Advantage on a %s save" % a)
	t.check(not "Gnomish Cunning" in Resolve.check_test(GameState, gnome, "int", "arcana", 12)["advantage"], "Gnomish Cunning is for saves, not checks")
	var r := Resolve.saving_throw(GameState, gnome, "wis", 12)
	t.check(int(r["mode"]) == 1 and (r["rolls"] as Array).size() == 2, "a Gnome's Wisdom save is rolled with Advantage (two d20s)")


static func _test_powerful_build(t: Node) -> void:
	_arena([{"class": "fighter", "species": "goliath"}, {"class": "fighter", "species": "human"}])
	var go := _hero(0)
	var hu := _hero(1)
	t.check(not "Powerful Build" in Resolve.check_test(GameState, go, "str", "athletics", 12)["advantage"], "Powerful Build: nothing while not grappled")
	var src := {"id": "m0", "name": "Bugbear"}
	Conditions.apply(GameState, go, "grappled", src, {"until": "permanent"})
	Conditions.apply(GameState, hu, "grappled", src, {"until": "permanent"})
	t.check("Powerful Build" in Resolve.check_test(GameState, go, "str", "athletics", 12)["advantage"]
		and "Powerful Build" in Resolve.check_test(GameState, go, "dex", "acrobatics", 12)["advantage"], "Powerful Build: Advantage on the checks that end the Grappled condition")
	t.check(not "Powerful Build" in Resolve.check_test(GameState, go, "wis", "perception", 12)["advantage"], "Powerful Build: not on other checks")
	t.check(not "Powerful Build" in Resolve.check_test(GameState, hu, "str", "athletics", 12)["advantage"], "a Human has no Powerful Build")
	# the real escape (Traits.escape) is rolled with it
	CombatTests._fight(str(go["id"]))
	var b := CombatTests._creature("bugbear_warrior", Vector2i(3, 12))
	go["conditions"] = []
	Conditions.apply(GameState, go, "grappled", {"id": b, "name": "Bugbear"}, {"until": "permanent", "owner": b})
	GameState.monsters[b]["grappling"] = go["id"]
	var seq := GameState.event_seq
	GameState.handle_intent(1, {"type": "escape", "actor": go["id"]})
	var ev := {}
	for e in GameState.recent_events:
		if int(e["seq"]) > seq and str(e["type"]) in ["check_success", "check_fail"] and str(e.get("actor", "")) == str(go["id"]):
			ev = e
	t.check(str(ev.get("mode", "")) == "advantage", "a Goliath struggling free of a grapple rolls with Advantage (%s)" % str(ev))


# --- Giant Ancestry ---------------------------------------------------------------------------------

static func _test_stone_endurance(t: Node) -> void:
	_arena([{"class": "fighter", "species": "goliath"}])
	var h := _hero(0)
	var m := CombatTests._creature("goblin", Vector2i(3, 12))
	var foe: Dictionary = GameState.monsters[m]
	h["hp"] = 10
	h["max_hp"] = 12
	h["abilities"]["con"] = 14   # +2
	var seq := GameState.event_seq
	Resolve.take_damage(GameState, h, 9, "slashing", foe)
	var ev := _last("species_trait")
	var cut := 9 - (10 - int(h["hp"]))   # what was taken off the 9
	t.check(int(ev.get("seq", 0)) > seq and ev["trait"] == "stone_endurance" and int(ev["amount"]) == cut and cut >= 3 and cut <= 9,
		"Stone's Endurance: a Reaction takes 1d12 + Con (+2) off a blow (9 damage, %d taken off; %s)" % [cut, str(ev)])
	t.check(not h["has_reaction"] and int(h["ancestry_used"]) == 1 and SpeciesTraits.ancestry_left(h) == 1, "Stone's Endurance spends the Reaction and one use of two (Proficiency Bonus)")
	t.check(_log_has("Stone's Endurance"), "the log says Stone's Endurance took the blow")
	var before := int(h["hp"])
	Resolve.take_damage(GameState, h, 4, "slashing", foe)
	t.check(int(h["hp"]) == maxi(0, before - 4) and int(h["ancestry_used"]) == 1, "no Reaction left: the next blow lands whole")
	h["has_reaction"] = true
	h["hp"] = 12
	Resolve.take_damage(GameState, h, 2, "slashing", foe)
	t.check(int(h["hp"]) == 10 and int(h["ancestry_used"]) == 1, "a blow under a quarter of the HP maximum is left alone (min_share)")
	Resolve.take_damage(GameState, h, 5, "slashing", foe)
	t.check(int(h["ancestry_used"]) == 2 and SpeciesTraits.ancestry_left(h) == 0, "the second use")
	h["has_reaction"] = true
	h["hp"] = 12
	Resolve.take_damage(GameState, h, 8, "slashing", foe)
	t.check(int(h["hp"]) == 4 and int(h["ancestry_used"]) == 2, "no uses left: nothing taken off")
	# a hero already down can't react
	h["ancestry_used"] = 0
	h["hp"] = 0
	h["has_reaction"] = true
	Resolve.take_damage(GameState, h, 5, "slashing", foe)
	t.check(int(h["ancestry_used"]) == 0, "a hero at 0 HP takes no Reaction")
	# level 5: three uses (Proficiency Bonus +3)
	h["level"] = 5
	t.check(SpeciesTraits.uses_max(h) == 3 and SpeciesTraits.ancestry_left(h) == 3, "Giant Ancestry: as many uses as the Proficiency Bonus (3 at level 5)")


static func _test_fire_burn(t: Node) -> void:
	_arena([{"class": "fighter", "species": "goliath", "ancestry": "fire_burn"}])
	var h := _hero(0)
	var m := CombatTests._creature("goblin", Vector2i(3, 12))
	h["pos"] = FAR + Vector2i(2, 12)
	CombatTests._fight(str(h["id"]))
	_force_hits()
	Resolve.hero_melee(GameState, h, GameState.monsters[m])
	_unforce()
	var ev := _last("species_trait")
	t.check(ev.get("trait") == "fire_burn" and ev.get("target") == m and int(h["ancestry_used"]) == 1, "Fire's Burn: a hit spends a use (%s)" % str(ev))
	t.check(_log_has("from Fire's Burn"), "the hit's damage includes the 1d10 fire of Fire's Burn (the log says how much)")
	var lost := 500 - int(GameState.monsters[m]["hp"])
	t.check(lost >= 1 + 2 + 1, "the hit dealt the greatsword and the fire (%d)" % lost)
	_force_hits()
	Resolve.hero_melee(GameState, h, GameState.monsters[m])
	h["attacks_left"] = 1
	Resolve.hero_melee(GameState, h, GameState.monsters[m])
	_unforce()
	t.check(int(h["ancestry_used"]) == 2, "no uses left after two: the third hit has no fire")


static func _test_hill_tumble(t: Node) -> void:
	_arena([{"class": "fighter", "species": "goliath", "ancestry": "hill_tumble", "equipment": "b"}])   # B: a scimitar and a longbow
	var h := _hero(0)
	var m := CombatTests._creature("goblin", Vector2i(3, 12))
	CombatTests._fight(str(h["id"]))
	_force_hits()
	Resolve.hero_melee(GameState, h, GameState.monsters[m])
	t.check(Conditions.has(GameState.monsters[m], "prone") and int(h["ancestry_used"]) == 1 and _last("species_trait").get("trait") == "hill_tumble",
		"Hill's Tumble: a melee hit that deals damage knocks the creature Prone")
	Resolve.hero_melee(GameState, h, GameState.monsters[m])
	t.check(int(h["ancestry_used"]) == 1, "a creature already Prone is not knocked down again (no use spent)")
	var spec: Dictionary = GameData.species["goliath"].ancestries["hill_tumble"]
	spec["max_size"] = "tiny"   # a Small goblin is now too big
	var m2 := CombatTests._creature("goblin", Vector2i(3, 11))
	Resolve.hero_melee(GameState, h, GameState.monsters[m2])
	spec["max_size"] = "large"
	t.check(not Conditions.has(GameState.monsters[m2], "prone"), "a creature larger than max_size keeps its feet")
	var m3 := CombatTests._creature("goblin", Vector2i(10, 12))
	var used := int(h["ancestry_used"])
	Resolve.hero_ranged(GameState, h, GameState.monsters[m3], Character.ranged_option(h))
	_unforce()
	t.check(int(h["ancestry_used"]) == used, "a shot spends no use of Hill's Tumble")
	t.check(not Conditions.has(GameState.monsters[m3], "prone"), "Hill's Tumble is for melee hits (a shot leaves the target standing for the archers)")


# --- Adrenaline Rush, Temporary Hit Points, Relentless Endurance -----------------------------------

static func _test_adrenaline_rush(t: Node) -> void:
	_arena([{"class": "fighter", "species": "orc"}, {"class": "rogue", "species": "human"}])
	var orc := _hero(0)
	CombatTests._fight(str(orc["id"]))
	var moves := int(orc["moves_left"])
	GameState.handle_intent(1, {"type": "dash", "actor": orc["id"]})
	t.check(int(orc["moves_left"]) == moves + int(orc["speed"]) and orc["has_action"] and not orc["has_bonus_action"],
		"Adrenaline Rush: the Dash as a Bonus Action (the action is kept)")
	t.check(SpeciesTraits.temp_hp(orc) == 2 and int(orc["rush_used"]) == 1, "Adrenaline Rush: Temporary Hit Points equal to the Proficiency Bonus (2), one use spent")
	t.check(_last("species_trait").get("trait") == "adrenaline_rush" and _last("dash").get("bonus") == true, "a species_trait event, then the dash (bonus)")
	GameState.handle_intent(1, {"type": "dash", "actor": orc["id"]})
	t.check(not orc["has_action"] and int(orc["rush_used"]) == 1, "with the Bonus Action spent, the next Dash takes the action")
	CombatTests._fight(str(orc["id"]))
	GameState.handle_intent(1, {"type": "dash", "actor": orc["id"], "with": "action"})
	t.check(not orc["has_action"] and orc["has_bonus_action"] and int(orc["rush_used"]) == 1, "a Dash that asks for the action is no Adrenaline Rush")
	CombatTests._fight(str(orc["id"]))
	GameState.handle_intent(1, {"type": "dash", "actor": orc["id"]})
	t.check(int(orc["rush_used"]) == 2 and SpeciesTraits.rush_left(orc) == 0, "the second use")
	CombatTests._fight(str(orc["id"]))
	GameState.handle_intent(1, {"type": "dash", "actor": orc["id"]})
	t.check(not orc["has_action"] and orc["has_bonus_action"], "no uses left: the Dash is the action again")
	var rogue := _hero(1)
	CombatTests._fight(str(rogue["id"]))
	GameState.handle_intent(1, {"type": "dash", "actor": rogue["id"]})
	t.check(not rogue["has_action"] and not rogue.has("rush_used"), "a level-1 Human Rogue has no Adrenaline Rush (nor Cunning Action yet)")


static func _test_temp_hp(t: Node) -> void:
	_arena([{"class": "fighter", "species": "orc"}])
	var h := _hero(0)
	h["hp"] = 10
	t.check(SpeciesTraits.grant_temp_hp(h, 3) and SpeciesTraits.temp_hp(h) == 3, "Temporary Hit Points granted")
	t.check(not SpeciesTraits.grant_temp_hp(h, 2) and SpeciesTraits.temp_hp(h) == 3, "they don't stack: the higher amount stays")
	Resolve.take_damage(GameState, h, 2, "slashing", {})
	t.check(int(h["hp"]) == 10 and SpeciesTraits.temp_hp(h) == 1, "damage takes Temporary Hit Points first")
	Resolve.take_damage(GameState, h, 4, "slashing", {})
	t.check(int(h["hp"]) == 7 and not h.has("temp_hp"), "the rest carries over to HP, and the key goes when they're gone")
	Resolve.heal(GameState, h, 3, "test", "", "")
	t.check(SpeciesTraits.temp_hp(h) == 0, "healing restores no Temporary Hit Points")


static func _test_relentless_endurance(t: Node) -> void:
	_arena([{"class": "fighter", "species": "orc"}])
	var h := _hero(0)
	h["hp"] = 5
	var seq := GameState.event_seq
	Resolve.take_damage(GameState, h, 20, "slashing", {})
	t.check(int(h["hp"]) == 1 and h["relentless_used"] and _last("species_trait").get("trait") == "relentless_endurance", "Relentless Endurance: an Orc reduced to 0 HP drops to 1 instead")
	t.check(CombatTests._count("hero_down", seq) == 0 and not Conditions.has(h, "unconscious"), "the Orc stays on their feet")
	Resolve.take_damage(GameState, h, 5, "slashing", {})
	t.check(int(h["hp"]) == 0 and Conditions.has(h, "unconscious"), "once per Long Rest: the next drop is a drop")
	_arena([{"class": "fighter", "species": "orc"}])
	h = _hero(0)
	h["hp"] = 4
	SpeciesTraits.grant_temp_hp(h, 2)
	Resolve.take_damage(GameState, h, 5, "slashing", {})
	t.check(int(h["hp"]) == 1 and not h["relentless_used"], "Temporary Hit Points first: 5 damage on 4 HP and 2 temporary leaves 1 HP, no Relentless Endurance needed")


static func _test_rests(t: Node) -> void:
	_arena([{"class": "fighter", "species": "orc"}, {"class": "fighter", "species": "goliath"}])
	var orc := _hero(0)
	var go := _hero(1)
	orc["rush_used"] = 2
	orc["relentless_used"] = true
	orc["temp_hp"] = 2
	go["ancestry_used"] = 2
	var told: Array = []
	SpeciesTraits._short_rest(GameState, {"hero": orc, "told": told})
	SpeciesTraits._short_rest(GameState, {"hero": go, "told": told})
	t.check(int(orc["rush_used"]) == 0 and orc["relentless_used"] and int(go["ancestry_used"]) == 2 and "Adrenaline Rush" in str(told),
		"a short rest gives back Adrenaline Rush only")
	SpeciesTraits._long_rest(GameState, {"hero": orc, "told": told})
	SpeciesTraits._long_rest(GameState, {"hero": go, "told": told})
	t.check(not orc["relentless_used"] and not orc.has("temp_hp") and int(go["ancestry_used"]) == 0, "a long rest gives back Relentless Endurance and Giant Ancestry and ends Temporary Hit Points")
	t.check(Hooks.listing().get("short_rest", []).has("species") and Hooks.listing().get("long_rest", []).has("species"), "the rests' hook points carry the species module")


static func _test_words(t: Node) -> void:
	var go := Character.build({"class": "fighter", "species": "goliath", "ancestry": "hill_tumble"})
	var lines := SpeciesTraits.sheet_lines(go)
	t.check(lines.any(func(l): return "Hill's Tumble" in l and "2 of 2" in l) and lines.any(func(l): return "Powerful Build" in l)
		and lines.any(func(l): return "Not played yet" in l and "Large Form" in l), "the sheet lists the Goliath's traits with uses, and what isn't played (%s)" % str(lines))
	var orc := Character.build({"class": "fighter", "species": "orc"})
	orc["temp_hp"] = 2
	var ol := SpeciesTraits.sheet_lines(orc)
	t.check(ol.any(func(l): return "Adrenaline Rush" in l) and ol.any(func(l): return "Relentless Endurance: ready" in l) and ol.any(func(l): return "Temporary Hit Points: 2" in l)
		and ol.any(func(l): return "Darkvision (120 ft)" in l), "the sheet lists the Orc's traits (%s)" % str(ol))
	var dl := SpeciesTraits.sheet_lines(Character.build({"class": "fighter", "species": "dragonborn"}))
	t.check(dl.any(func(l): return "Draconic Ancestry: Red Dragon (fire)" in l) and dl.any(func(l): return l.begins_with("Breath Weapon: 2 of 2 left") and "1d10 fire" in l)
		and dl.any(func(l): return "Damage Resistance: Fire" in l) and dl.any(func(l): return "Not played yet" in l and "Draconic Flight" in l), "the sheet lists the Dragonborn's traits (%s)" % str(dl))
	var tfl := SpeciesTraits.sheet_lines(Character.build({"class": "rogue", "species": "tiefling", "ancestry": "abyssal"}))
	t.check(tfl.any(func(l): return "Fiendish Legacy, Abyssal: Resistance to Poison, Poison Spray (a cantrip)" in l) and tfl.any(func(l): return "Otherworldly Presence" in l),
		"the sheet lists the Tiefling's legacy (%s)" % str(tfl))
	t.check("Draconic Ancestry (Blue Dragon)" in SpeciesTraits.traits_line({"species": "dragonborn", "ancestry": "blue"}), "the creator's line names the picked dragon")
	var tl := SpeciesTraits.traits_line({"species": "gnome"})
	t.check("Gnomish Cunning" in tl and "Darkvision (60 ft)" in tl and "Gnomish Lineage" in tl and "not played" in tl, "the creator's line for a Gnome (%s)" % tl)


static func _test_worlds(t: Node) -> void:
	var missing: Array = []
	for wid in GameData.settings:
		var w: WorldSetting = GameData.settings[wid]
		for sid in GameData.species:
			if str(w.folk.get(sid, "")).length() < 20:
				missing.append("%s.%s" % [wid, sid])
	t.check(missing.is_empty() and GameData.settings.size() >= 4, "every world has a line for every species (%s)" % str(missing))
	var errs: Array[String] = []
	var raw: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/settings/spindlefell.json"))
	raw["folk"]["dragon"] = "a line"
	WorldSetting.from_data(raw, "spindlefell.json", "spindlefell", errs)
	t.check("dragon: is not a species" in "\n".join(errs), "a folk line for an unknown species is reported (%s)" % "\n".join(errs))
	GameState.new_game(77, ["Una"], 1, [{"class": "cleric", "species": "gnome"}], "spindlefell")
	var party: Array = GameState.summary_for_gm(GameState.player_order[0])["party"]
	t.check(str(party[0].get("folk", "")) == GameData.settings["spindlefell"].folk["gnome"], "the GM's STATE says how the world sees the hero's people")


static func _test_bot_mix(t: Node) -> void:
	var bot := Playtest.new()
	var seen := {}
	for s in range(1, GameData.species.size() + 1):
		for i in 2:
			seen[str(bot.bot_choice("fighter", s, i)["species"])] = true
	t.check(seen.size() == GameData.species.size(), "the bots' species mix plays every species, the new ones too (%s)" % str(seen.keys()))
	bot.species_mix = false
	t.check(bot.bot_choice("rogue", 3, 0)["species"] == "halfling", "--species=suggested: each class's own species (0.8.0's bots)")


static func _test_replays_and_saves(t: Node) -> void:
	var bot := Playtest.new()
	bot.room_goal = 6
	var g := bot.play_game(5, ["fighter", "rogue", "wizard"])   # seed 5: an Orc, a Gnome and a Goliath? (the mix)
	var species: Array = GameState.player_order.map(func(id): return str(GameState.players[id]["species"]))
	var rec := GameState.recording.duplicate(true)
	rec["final_hash"] = GameState.state_hash()
	var r := Replay.run(rec)
	t.check(r["error"] == "" and r["matches"], "a bot game with %s replays exactly (%s)" % ["+".join(species), r["error"]])
	t.check(species.any(func(s): return s in ["gnome", "goliath", "orc", "dragonborn", "tiefling"]), "the game had a new species in it (%s; %d rooms)" % [str(species), int(g["rooms"])])
	GameState.new_game(88, ["Orc", "Gol"], 1, [{"class": "fighter", "species": "orc"}, {"class": "fighter", "species": "goliath", "ancestry": "fire_burn"}])
	_hero(0)["rush_used"] = 1
	_hero(0)["temp_hp"] = 2
	_hero(1)["ancestry_used"] = 1
	var h := GameState.state_hash()
	var data := {"format": SaveGame.FORMAT, "generator_version": GameData.dungeon.generator_version, "data_fingerprint": GameData.fingerprint, "state": GameState.to_save()}
	var loaded := SaveGame.check(data.duplicate(true))
	t.check(loaded["error"] == "" and GameState.load_save(loaded["data"]["state"]) == "" and GameState.state_hash() == h, "the new species' uses and Temporary Hit Points survive a save")
	t.check(SpeciesTraits.ancestry_of(_hero(1)) == "fire_burn", "a hand-picked ancestry survives a save")


# --- 0.10.0 S2: the Dragonborn and the Tiefling ---------------------------------------------------

static func _test_new_data(t: Node) -> void:
	var db: GameData.SpeciesSpec = GameData.species["dragonborn"]
	var tf: GameData.SpeciesSpec = GameData.species["tiefling"]
	t.check(db.speed == 30 and tf.speed == 30 and GameData.tricks.species_size["dragonborn"] == "medium" and GameData.tricks.species_size["tiefling"] == "medium",
		"Dragonborn and Tiefling: Speed 30 ft, Medium (a Tiefling may be Small in the SRD: Medium here)")
	t.check(db.ancestry_trait == "draconic_ancestry" and db.ancestries.size() == 10 and db.ancestry_default == "red"
		and SpeciesTraits.ancestry_choices("dragonborn").size() == 10, "Draconic Ancestry: ten dragons, all played, Red by default")
	var types := {}
	for id in db.ancestries:
		types[str(db.ancestries[id]["type"])] = true
	t.check(types.keys().size() == 5 and types.has("acid") and types.has("cold") and types.has("fire") and types.has("lightning") and types.has("poison"),
		"Draconic Ancestors: acid, cold, fire, lightning and poison (%s)" % str(types.keys()))
	t.check(str(db.ancestries["blue"]["type"]) == "lightning" and str(db.ancestries["silver"]["type"]) == "cold" and str(db.ancestries["green"]["type"]) == "poison"
		and str(db.ancestries["copper"]["type"]) == "acid" and str(db.ancestries["gold"]["type"]) == "fire", "each dragon's damage type as the SRD's table gives it")
	t.check(str(db.breath["save"]) == "dex" and str(db.breath["dice"]) == "1d10" and int(db.breath["cone"]) == 15 and int(db.breath["line"]) == 30
		and int(db.breath["line_width"]) == 5, "Breath Weapon: a Dexterity save, 1d10, a 15 ft cone or a 30 ft line 5 ft wide")
	t.check(tf.ancestry_trait == "fiendish_legacy" and SpeciesTraits.ancestry_choices("tiefling") == ["abyssal", "chthonic", "infernal"] and tf.ancestry_default == "infernal",
		"Fiendish Legacy: Abyssal, Chthonic and Infernal, Infernal by default")
	t.check(str(tf.ancestries["abyssal"]["cantrip"]) == "poison_spray" and str(tf.ancestries["chthonic"]["cantrip"]) == "chill_touch"
		and str(tf.ancestries["infernal"]["cantrip"]) == "fire_bolt" and GameData.spell("poison_spray") != null and GameData.spell("chill_touch") != null,
		"each legacy's cantrip is a curated spell (Poison Spray and Chill Touch added in 0.10.0)")
	for pair in [["dragonborn", "draconic_flight"], ["tiefling", "otherworldly_presence"], ["tiefling", "legacy_spells"]]:
		var tr: Array = GameData.species[pair[0]].traits.filter(func(x): return str(x["id"]) == pair[1])
		t.check(tr.size() == 1 and not tr[0]["played"], "%s: %s is listed, not played" % pair)
	var errs: Array[String] = []
	GameData.SpeciesSpec.new(GameData._Reader.new({"name": "X", "speed": 30, "breath_weapon": {"save": "luck"},
		"fiendish_legacy": {"default": "a", "choices": {"a": {"name": "A", "played": true, "cantrip": "nope"}}}, "traits": []}, "t.json", errs))
	GameData.SpeciesSpec.new(GameData._Reader.new({"name": "Y", "speed": 30, "giant_ancestry": {"default": "c", "choices": {"c": {"name": "C", "played": true}}},
		"draconic_ancestry": {"default": "b", "choices": {"b": {"name": "B", "played": true, "type": "fire"}}}, "traits": []}, "t.json", errs))
	var text := "\n".join(errs)
	t.check("not a spell" in text and "a species has one of" in text and "not an ability" in text and "needs a draconic_ancestry" in text,
		"bad Dragonborn and Tiefling data is reported (%s)" % text)


static func _test_new_choices(t: Node) -> void:
	var ch := Character.choice({"class": "fighter", "species": "dragonborn", "ancestry": "blue"})
	t.check(ch.get("ancestry") == "blue" and Character.is_custom(ch), "a Dragonborn may pick a Blue Dragon ancestor")
	t.check(not Character.choice({"class": "fighter", "species": "dragonborn", "ancestry": "red"}).has("ancestry"), "the default ancestry (Red) is left out")
	t.check(not Character.choice({"class": "fighter", "species": "dragonborn", "ancestry": "fire_burn"}).has("ancestry"), "a Goliath's boon is no Dragonborn's ancestry")
	t.check(Character.choice({"class": "rogue", "species": "tiefling", "ancestry": "abyssal"}).get("ancestry") == "abyssal", "a Tiefling may pick the Abyssal legacy")
	var looks := Looks.default_for("Ash", "tiefling")
	t.check(GameState.join_problem({"class": "fighter", "species": "dragonborn", "ancestry": "blue", "looks": looks}) == "", "a hello with a known ancestry is welcome")
	t.check(GameState.join_problem({"class": "fighter", "species": "goliath", "ancestry": "fire_burn", "looks": looks}) == "", "a Goliath's own boon is welcome")
	for bad in [{"species": "dragonborn", "ancestry": "plaid"}, {"species": "tiefling", "ancestry": "red"}, {"species": "dragonborn", "ancestry": 7},
			{"species": "goliath", "ancestry": "cloud_jaunt"}, {"species": "elf", "ancestry": "infernal"}]:
		var raw := {"class": "fighter", "looks": looks}
		raw.merge(bad)
		var why := GameState.join_problem(raw)
		t.check(why != "" and "Install the same version" in why, "a hello with %s %s is refused (%s)" % [bad["species"], str(bad["ancestry"]), why])
	var h := Character.build(ch)
	t.check(int(h["breath_used"]) == 0 and not h.has("ancestry_used") and SpeciesTraits.ancestry_of(h) == "blue", "a Dragonborn carries its Breath Weapon's uses, no Giant Ancestry")
	var tf := Character.build({"class": "rogue", "species": "tiefling"})
	for k in ["breath_used", "ancestry_used", "rush_used", "legacy_used", "temp_hp"]:
		t.check(not tf.has(k), "a new Tiefling carries no %s" % k)


static func _test_draconic_resistance(t: Node) -> void:
	var red := Character.build({"class": "fighter", "species": "dragonborn"})
	var blue := Character.build({"class": "fighter", "species": "dragonborn", "ancestry": "blue"})
	t.check(red.get("resistances", []) == ["fire"] and blue.get("resistances", []) == ["lightning"], "Damage Resistance: the ancestry's type (red: fire, blue: lightning)")
	t.check(int(Resolve.adjust_damage(GameState, blue, 10, "lightning")["amount"]) == 5 and int(Resolve.adjust_damage(GameState, blue, 10, "fire")["amount"]) == 10,
		"a Blue Dragonborn takes half lightning damage, whole fire")
	var ab := Character.build({"class": "rogue", "species": "tiefling", "ancestry": "abyssal"})
	var inf := Character.build({"class": "rogue", "species": "tiefling"})
	var ch := Character.build({"class": "rogue", "species": "tiefling", "ancestry": "chthonic"})
	t.check(ab.get("resistances", []) == ["poison"] and inf.get("resistances", []) == ["fire"] and ch.get("resistances", []) == ["necrotic"],
		"Fiendish Legacy: Resistance to poison (Abyssal), fire (Infernal), necrotic (Chthonic)")
	t.check(Character.build({"class": "fighter", "species": "dwarf"}).get("resistances", []) == ["poison"] and not Character.build({"class": "fighter", "species": "human"}).has("resistances"),
		"the older species keep theirs (a Dwarf's poison, none for a Human)")


static func _test_breath_weapon(t: Node) -> void:
	_arena([{"class": "fighter", "species": "dragonborn"}])
	var h := _hero(0)
	h["abilities"]["con"] = 14   # +2: DC 8 + 2 + 2
	t.check(SpeciesTraits.breath_dc(h) == 12 and SpeciesTraits.breath_dice(h) == "1d10" and SpeciesTraits.breath_left(h) == 2, "Breath Weapon: DC 12 (8 + Con +2 + PB 2), 1d10, two uses at level 1")
	# three goblins in front (east), one behind
	var a := CombatTests._creature("goblin", Vector2i(3, 12))
	var b := CombatTests._creature("goblin", Vector2i(4, 11))
	var c := CombatTests._creature("goblin", Vector2i(4, 13))
	var d := CombatTests._creature("goblin", Vector2i(0, 12))
	CombatTests._fight(str(h["id"]))
	var seq := GameState.event_seq
	GameState.handle_intent(1, {"type": "cast", "actor": h["id"], "spell": SpeciesTraits.BREATH_CONE, "point": FAR + Vector2i(5, 12)})
	var saves: Array = GameState.recent_events.filter(func(e): return int(e["seq"]) > seq and e["type"] == "save" and str(e.get("by", "")) == str(h["id"]))
	var hit := saves.map(func(e): return str(e["actor"]))
	t.check(hit.size() == 3 and a in hit and b in hit and c in hit and not d in hit, "a 15 ft cone east catches the three goblins in front, not the one behind (%s)" % str(hit))
	t.check(saves.all(func(e): return str(e["ability"]) == "dex" and int(e["dc"]) == 12), "each makes a Dexterity save against DC 12")
	var dmg := saves.map(func(e): return int(e["damage"]))
	var full := 0
	for e in saves:
		if not e["success"]:
			full = int(e["damage"])
	for e in saves:
		if e["success"] and full > 0:
			t.check(int(e["damage"]) == full / 2, "a success halves the same roll (%d of %d)" % [int(e["damage"]), full])
	t.check(dmg.all(func(x): return x >= 0 and x <= 10), "1d10 fire at level 1 (%s)" % str(dmg))
	t.check(not h["has_action"] and int(h["breath_used"]) == 1 and _last("species_trait").get("trait") == "breath_weapon", "it takes the Attack action's attack and a use")
	t.check(GameState.monsters[a]["hp"] < 500 or GameState.monsters[b]["hp"] < 500 or GameState.monsters[c]["hp"] < 500 or dmg.all(func(x): return x == 0), "the damage lands")
	GameState.handle_intent(1, {"type": "cast", "actor": h["id"], "spell": SpeciesTraits.BREATH_CONE, "point": FAR + Vector2i(5, 12)})
	t.check(int(h["breath_used"]) == 1, "no attack left this turn: no second breath")
	# level 5 Fighter: Extra Attack, 2d10, three uses; the breath replaces one of the two attacks
	h["level"] = 5
	h["breath_used"] = 0
	CombatTests._fight(str(h["id"]))
	t.check(SpeciesTraits.breath_dice(h) == "2d10" and SpeciesTraits.breath_left(h) == 3 and SpeciesTraits.breath_dc(h) == 13, "level 5: 2d10, three uses, DC 13")
	GameState.handle_intent(1, {"type": "cast", "actor": h["id"], "spell": SpeciesTraits.BREATH_CONE, "point": FAR + Vector2i(5, 12)})
	t.check(not h["has_action"] and int(h.get("attacks_left", 0)) == Character.attacks_per_action(h) - 1 and int(h["breath_used"]) == 1,
		"with Extra Attack the breath is one attack and the other is left (%d)" % int(h.get("attacks_left", 0)))
	h["breath_used"] = 3
	CombatTests._fight(str(h["id"]))
	var p := Spellcasting.plan(GameState, h, {"spell": SpeciesTraits.BREATH_LINE, "point": FAR + Vector2i(5, 12)})
	t.check(not p["ok"] and "long rest" in p["why"], "no uses left: refused (%s)" % p["why"])
	var told: Array = []
	SpeciesTraits._long_rest(GameState, {"hero": h, "told": told})
	t.check(int(h["breath_used"]) == 0 and "Breath Weapon" in str(told), "a long rest gives the Breath Weapon back")
	# outside a fight it costs nothing and opens one
	_arena([{"class": "fighter", "species": "dragonborn", "ancestry": "white"}])
	h = _hero(0)
	var m := CombatTests._creature("goblin", Vector2i(3, 12), false)
	GameState.mode = "explore"
	GameState.handle_intent(1, {"type": "cast", "actor": h["id"], "spell": SpeciesTraits.BREATH_LINE, "point": FAR + Vector2i(8, 12)})
	var sv := _last("save")
	t.check(str(sv.get("actor", "")) == m and int(h["breath_used"]) == 1 and GameState.monsters[m].get("awake", false) and GameState.mode == "combat",
		"outside a fight the breath wakes what it catches and opens the fight (%s)" % GameState.mode)
	t.check(str(_last("species_trait").get("damage_type", "")) == "cold", "a White Dragonborn breathes cold")
	# the UI entries: both shapes, aimed like a cone or line from the hero
	var es := Spellcasting.ui_entries(h)
	var ids := es.map(func(e): return str(e["id"]))
	t.check(SpeciesTraits.BREATH_CONE in ids and SpeciesTraits.BREATH_LINE in ids, "the spell bar offers the Breath Weapon's cone and line (%s)" % str(ids))
	var cone: Dictionary = es[ids.find(SpeciesTraits.BREATH_CONE)]
	t.check(cone["area"] == {"shape": "cone", "size_tiles": 3} and int(cone["dc"]) == SpeciesTraits.breath_dc(h) and str(cone["time"]) == "attack", "the cone entry: 3 squares, the breath's DC, in place of an attack")
	cone["uses_left"] = 0
	t.check(not SpellUi.can_cast(h, SpellUi.normalised(cone, h), 0)["ok"], "no uses left: the bar dims it")
	var human := Character.build({"class": "fighter", "species": "human"})
	human["id"] = "x"
	t.check(not Spellcasting.plan(GameState, human, {"spell": SpeciesTraits.BREATH_CONE, "point": [1, 1]})["ok"], "a Human has no Breath Weapon")


static func _test_breath_line_and_allies(t: Node) -> void:
	_arena([{"class": "fighter", "species": "dragonborn"}, {"class": "rogue", "species": "human"}])
	var h := _hero(0)
	var friend := _hero(1)
	friend["pos"] = FAR + Vector2i(4, 12)   # two squares east, in the line
	var far := CombatTests._creature("goblin", Vector2i(8, 12))
	var past := CombatTests._creature("goblin", Vector2i(9, 12))   # 7 squares: past 30 ft
	CombatTests._fight(str(h["id"]))
	var p := Spellcasting.plan(GameState, h, {"spell": SpeciesTraits.BREATH_LINE, "point": FAR + Vector2i(12, 12)})
	t.check(p["ok"] and (p["cells"] as Array).size() == 6 and FAR + Vector2i(8, 12) in p["cells"] and not (FAR + Vector2i(9, 12) in p["cells"]),
		"a 30 ft line: six squares straight out (%s)" % str(p.get("cells", [])))
	var seq := GameState.event_seq
	GameState.handle_intent(1, {"type": "cast", "actor": h["id"], "spell": SpeciesTraits.BREATH_LINE, "point": FAR + Vector2i(12, 12)})
	var hit: Array = GameState.recent_events.filter(func(e): return int(e["seq"]) > seq and e["type"] == "save").map(func(e): return str(e["actor"]))
	t.check(friend["id"] in hit and far in hit and not past in hit and not h["id"] in hit, "the line catches a friend in it too, never the breather (%s)" % str(hit))
	var bot := SpellBot.breath_intent(GameState, h, 1.0)
	t.check(bot.is_empty(), "no attack left: the bot doesn't breathe")
	CombatTests._fight(str(h["id"]))
	h["breath_used"] = 0
	var aim := SpellBot.breath_intent(GameState, h, 1.0)
	var cells: Array = SpeciesTraits.breath_plan(GameState, h, aim)["cells"] if not aim.is_empty() else []
	t.check(aim.is_empty() or not (friend["pos"] in cells), "the bot never breathes over a friend (%s)" % str(aim))


static func _test_fiendish_legacy(t: Node) -> void:
	_arena([{"class": "fighter", "species": "tiefling"}, {"class": "wizard", "species": "tiefling"}])
	var f := _hero(0)
	var w := _hero(1)
	f["abilities"]["int"] = 10
	f["abilities"]["wis"] = 12
	f["abilities"]["cha"] = 14
	t.check(SpeciesTraits.cantrips_of(f) == ["fire_bolt"] and Spellcasting.knows(f, "fire_bolt") and "fire_bolt" in Spellcasting.known(f), "an Infernal Tiefling Fighter knows Fire Bolt")
	t.check(Spellcasting.ability(f) == "cha" and Spellcasting.attack_bonus(f) == 2 + 2, "a Fighter casts it with the best of Int, Wis and Cha (Charisma +2, PB 2: +4)")
	f["abilities"]["wis"] = 14
	t.check(Spellcasting.ability(f) == "cha", "a tie goes to Charisma")
	f["abilities"]["wis"] = 16
	t.check(Spellcasting.ability(f) == "wis", "a wiser Fighter casts with Wisdom")
	t.check(Spellcasting.ability(w) == "int", "a Wizard casts its legacy cantrip with Intelligence, the class's")
	var wc: Array = w["cantrips"]
	var distinct := {}
	for id in Spellcasting.known(w):
		if GameData.spell(id).level == 0:
			distinct[id] = true
	t.check(not "fire_bolt" in wc and distinct.size() == wc.size() + 1, "a Wizard with the Infernal legacy takes another class cantrip instead of a second Fire Bolt (%s)" % str(wc))
	var m := CombatTests._creature("goblin", Vector2i(8, 12))
	CombatTests._fight(str(f["id"]))
	var seq := GameState.event_seq
	GameState.handle_intent(1, {"type": "cast", "actor": f["id"], "spell": "fire_bolt", "target": m})
	var cast: Array = GameState.recent_events.filter(func(e): return int(e["seq"]) > seq and e["type"] == "spell_cast")
	t.check(cast.size() == 1 and not f["has_action"], "a Tiefling Fighter casts Fire Bolt with its action")
	var es := Spellcasting.ui_entries(f).map(func(e): return str(e["id"]))
	t.check("fire_bolt" in es, "the spell bar shows the legacy cantrip to a Fighter (%s)" % str(es))
	var ab := Character.build({"class": "rogue", "species": "tiefling", "ancestry": "abyssal"})
	var ct := Character.build({"class": "rogue", "species": "tiefling", "ancestry": "chthonic"})
	t.check(Spellcasting.known(ab) == ["poison_spray"] and Spellcasting.known(ct) == ["chill_touch"], "Abyssal: Poison Spray; Chthonic: Chill Touch")


static func _test_legacy_spells(t: Node) -> void:
	_arena([{"class": "rogue", "species": "tiefling", "ancestry": "abyssal"}, {"class": "rogue", "species": "tiefling"}])
	var h := _hero(0)
	var inf := _hero(1)
	t.check(SpeciesTraits.legacy_spells(h).is_empty(), "level 1: no legacy spell yet")
	h["level"] = 3
	inf["level"] = 5
	t.check(SpeciesTraits.legacy_spells(h) == ["ray_of_sickness"] and SpeciesTraits.legacy_spells(inf).is_empty(),
		"level 3: the Abyssal legacy's Ray of Sickness; the Infernal's Hellish Rebuke and Darkness aren't curated (none)")
	var m := CombatTests._creature("goblin", Vector2i(6, 12))
	CombatTests._fight(str(h["id"]))
	var p := Spellcasting.plan(GameState, h, {"spell": "ray_of_sickness", "target": m})
	t.check(p["ok"] and p.get("free", false) and int(p["slot"]) == 0, "a Rogue with no slots may cast it without one (%s)" % p.get("why", ""))
	var es: Array = Spellcasting.ui_entries(h).filter(func(e): return str(e["id"]) == "ray_of_sickness")
	t.check(es.size() == 1 and es[0].get("free", false) and SpellUi.can_cast(h, SpellUi.normalised(es[0], h), SpellUi.default_level(h, SpellUi.normalised(es[0], h)))["ok"],
		"the spell bar offers it at its own level, no slot needed")
	GameState.handle_intent(1, {"type": "cast", "actor": h["id"], "spell": "ray_of_sickness", "target": m})
	t.check(h.get("legacy_used", []) == ["ray_of_sickness"] and not h["has_action"] and _log_has("Fiendish Legacy"), "cast once: spent until a long rest")
	CombatTests._fight(str(h["id"]))
	p = Spellcasting.plan(GameState, h, {"spell": "ray_of_sickness", "target": m})
	t.check(not p["ok"] and "slot" in p["why"], "the second needs a slot a Rogue doesn't have (%s)" % p["why"])
	h["level"] = 5
	t.check(SpeciesTraits.legacy_spells(h) == ["ray_of_sickness", "hold_person"] and SpeciesTraits.free_left(h, "hold_person"), "level 5: Hold Person too")
	var told: Array = []
	SpeciesTraits._long_rest(GameState, {"hero": h, "told": told})
	t.check(not h.has("legacy_used") and SpeciesTraits.free_left(h, "ray_of_sickness"), "a long rest brings the free casts back")
	# saves: the uses survive
	GameState.new_game(89, ["Dra", "Tie"], 1, [{"class": "fighter", "species": "dragonborn", "ancestry": "green"}, {"class": "rogue", "species": "tiefling", "ancestry": "abyssal"}])
	_hero(0)["breath_used"] = 1
	_hero(1)["level"] = 3
	_hero(1)["legacy_used"] = ["ray_of_sickness"]
	var hash := GameState.state_hash()
	var data := {"format": SaveGame.FORMAT, "generator_version": GameData.dungeon.generator_version, "data_fingerprint": GameData.fingerprint, "state": GameState.to_save()}
	var loaded := SaveGame.check(data.duplicate(true))
	t.check(loaded["error"] == "" and GameState.load_save(loaded["data"]["state"]) == "" and GameState.state_hash() == hash
		and SpeciesTraits.ancestry_of(_hero(0)) == "green" and _hero(1)["legacy_used"] == ["ray_of_sickness"], "a Dragonborn's breath and a Tiefling's legacy casts survive a save")
