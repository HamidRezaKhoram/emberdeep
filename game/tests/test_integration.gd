class_name IntegrationTests
extends RefCounted
## The 0.8.0 tracks together (T1 conditions, T2 spells, T3 traits, T4 seeing it, T5 the GM and
## the storyteller), where one track's rule meets another's: what no single track's tests could
## check before the merge. Run from test_main.gd: IntegrationTests.run(self). Uses CombatTests'
## arena and SpellTests' helpers.

const FAR := CombatTests.FAR


static func run(t: Node) -> void:
	_test_concentration_ends_when_incapacitated(t)
	_test_storyteller_hears_real_events(t)
	_test_resourceful_long_rest(t)
	_test_creature_steps_compose(t)
	_test_gm_state_of_a_caster(t)
	_test_ghoul_paralysis_and_the_spell_bar(t)
	_test_provider_gates(t)
	Hooks.reset()


static func _h(i: int) -> Dictionary:
	return CombatTests._hero(i)


## Hold Person (T2) on a creature is T1's Paralyzed, which includes Incapacitated; a caster made
## Paralyzed (a Ghoul's claw, T3) loses Concentration at once (SRD 5.2.1 Concentration).
static func _test_concentration_ends_when_incapacitated(t: Node) -> void:
	CombatTests._arena(["cleric", "fighter"])
	var c := _h(0)
	var f := _h(1)
	var gob := CombatTests._creature("goblin", Vector2i(6, 12))
	SpellTests._turn(c)
	SpellTests._cast(c, "bless", {"targets": [c["id"], f["id"]]})
	t.check(str(c.get("concentration", {}).get("spell", "")) == "bless", "integration: the Cleric concentrates on Bless")
	var seq := int(GameState.recent_events[-1]["seq"]) if not GameState.recent_events.is_empty() else 0
	Conditions.apply(GameState, c, "paralyzed", {"id": gob, "name": "Goblin"}, {"until": "save_end", "save": {"ability": "con", "dc": 10}})
	var lost := SpellTests._since("concentration", seq)
	t.check(c.get("concentration", {}).is_empty() and not lost.is_empty() and lost[-1]["on"] == false and str(lost[-1]["why"]) == "is Incapacitated",
		"integration: Paralyzed (T1, through Incapacitated) ends the caster's Concentration at once (T2) %s" % str(lost))
	t.check(Conditions.has(c, "incapacitated") and not Conditions.can_act(c), "integration: Paralyzed is Incapacitated: the turn would pass")
	Conditions.remove(GameState, c, "paralyzed")


## The storyteller's table (T5) names the events T1, T2 and T3 really emit.
static func _test_storyteller_hears_real_events(t: Node) -> void:
	CombatTests._arena(["cleric", "fighter"])
	var c := _h(0)
	var f := _h(1)
	SpellTests._turn(c)
	var seq := int(GameState.recent_events[-1]["seq"]) if not GameState.recent_events.is_empty() else 0
	SpellTests._cast(c, "bless", {"targets": [c["id"], f["id"]]})
	var cast := SpellTests._since("spell_cast", seq)
	t.check(not cast.is_empty() and Storyteller.sounds_for(cast[-1]) == ["cast_bless", "cast_enchantment", "cast"],
		"integration: a real spell_cast gets the storyteller's sounds: the spell's, its school's, any cast's (%s)" % str(Storyteller.sounds_for(cast[-1]) if not cast.is_empty() else []))
	Spellcasting.end_concentration(GameState, c, "lets it go")
	var let_go := SpellTests._since("concentration", seq).filter(func(e): return e["on"] == false)
	t.check(not let_go.is_empty() and Storyteller.sounds_for(let_go[-1]).is_empty(), "integration: letting a spell go is no broken concentration (the table's `when`)")
	t.check(Storyteller.sounds_for({"type": "concentration", "actor": c["id"], "spell": "bless", "on": false, "why": "falls"}) == ["concentration_broken_bless", "concentration_broken"],
		"integration: losing it to a fall is")
	t.check(Storyteller.sounds_for({"type": "concentration", "actor": c["id"], "spell": "bless", "on": true}).is_empty(), "integration: starting to concentrate is silent")
	var gob := CombatTests._creature("goblin", Vector2i(6, 12))
	seq = int(GameState.recent_events[-1]["seq"])
	Conditions.apply(GameState, GameState.monsters[gob], "prone", {"id": f["id"], "name": f["name"]})
	var on := SpellTests._since("condition_on", seq)
	t.check(not on.is_empty() and AudioDirector.sound_for(on[-1], false) == ["condition_on_prone", "condition_on"], "integration: a real condition_on plays the table's condition_on_prone")
	f["hp"] = 1
	seq = int(GameState.recent_events[-1]["seq"])
	Resolve.take_damage(GameState, f, 5, "slashing", GameState.monsters[gob])
	var drop := SpellTests._since("condition_on", seq).filter(func(e): return e["condition"] == "unconscious")
	t.check(not drop.is_empty() and AudioDirector.sound_for(drop[-1], true).is_empty(), "integration: a hero dropping (Unconscious from 0 HP) has no condition sound: hero_down has one")
	t.check(Storyteller.events.has("trait") and Storyteller.sounds_for({"type": "trait", "actor": gob, "trait": "pack_tactics", "first": false}).is_empty()
		and Storyteller.sounds_for({"type": "trait", "actor": gob, "trait": "pack_tactics", "first": true}) == ["trait_pack_tactics", "trait"],
		"integration: a creature's trait (T3) is voiced the first time only")


## The Human's Resourceful (T5's rule) on the long rest of T2: Heroic Inspiration, armed.
static func _test_resourceful_long_rest(t: Node) -> void:
	var ok := false
	var hero := {}
	for k in 8:
		GameState.new_game(8181 + k, ["Ann", "Bob"], 1, [{"class": "wizard", "species": "human"}, {"class": "fighter", "species": "dwarf"}], "")
		hero = GameState.players[GameState.player_order[0]]
		hero["slots"] = [0]
		GameState.handle_intent(int(hero["owner"]), {"type": "long_rest", "actor": hero["id"]})
		if GameState.mode != "combat":
			ok = true
			break
	var dwarf: Dictionary = GameState.players[GameState.player_order[1]]
	t.check(ok and hero["slots"] == [2] and Inspiration.has(hero) and Inspiration.armed(hero) and not Inspiration.has(dwarf),
		"integration: a long rest (T2) gives the Human Heroic Inspiration, armed (Resourceful, T5), not the Dwarf")


## A creature's steps this turn: T1's Speed 0 and standing up, T3's Slow, T2's Ray of Frost
## and Spirit Guardians, in that order.
static func _test_creature_steps_compose(t: Node) -> void:
	CombatTests._arena(["fighter"])
	var f := _h(0)
	var gob := CombatTests._creature("goblin", Vector2i(6, 12))
	var m: Dictionary = GameState.monsters[gob]
	var speed := int(m["speed"])
	t.check(Spellcasting.monster_steps(GameState, m, Traits.creature_speed(GameState, m)) == speed, "integration: a plain creature walks its Speed")
	m["slowed"] = {"by": f["id"], "squares": 2}
	t.check(Spellcasting.monster_steps(GameState, m, Traits.creature_speed(GameState, m)) == speed - 2, "integration: Slow (T3) takes 10 ft")
	m.erase("slowed")
	Conditions.apply(GameState, m, "grappled", {"id": f["id"], "name": f["name"]})
	t.check(Spellcasting.monster_steps(GameState, m, Traits.creature_speed(GameState, m)) == 0, "integration: Grappled (T1) is Speed 0 through every layer")
	Conditions.remove(GameState, m, "grappled")
	Conditions.apply(GameState, m, "prone", {"id": f["id"], "name": f["name"]})
	@warning_ignore("integer_division")
	var half := speed / 2
	t.check(Spellcasting.monster_steps(GameState, m, Traits.creature_speed(GameState, m)) == speed - half and not Conditions.has(m, "prone"),
		"integration: a Prone creature stands up first (half its Speed, T1) and walks the rest")


## The GM's STATE (T5) reads T1's conditions and T2's slots and Concentration from a real hero.
static func _test_gm_state_of_a_caster(t: Node) -> void:
	CombatTests._arena(["cleric", "fighter"])
	var c := _h(0)
	var f := _h(1)
	SpellTests._turn(c)
	SpellTests._cast(c, "bless", {"targets": [c["id"], f["id"]]})
	Conditions.apply(GameState, c, "poisoned", {"id": "trap", "name": "a needle"}, {"until": "rounds", "rounds": 3})
	var st := Storyteller.hero_state(c)
	t.check(st.get("slots", "") == "1st 1/2" and st.get("concentrating", "") == "Bless" and st.get("conditions", []) == ["Poisoned"],
		"integration: STATE says '1st 1/2', concentrating on Bless, Poisoned %s" % str(st))


## The Ghoul's paralysing Claw (T3) gives T1's Paralyzed, and the spell bar (T4) of the
## paralysed caster greys every spell: it can't act.
static func _test_ghoul_paralysis_and_the_spell_bar(t: Node) -> void:
	CombatTests._arena(["wizard", "fighter"])
	var w := _h(0)
	SpellTests._turn(w)
	var entries := SpellUi.entries(w)
	t.check(not entries.is_empty() and entries.all(func(e): return Spellcasting.knows(w, str(e["id"]))), "integration: the spell bar reads the engine's spells")
	var ghoul := CombatTests._creature("ghoul", Vector2i(3, 12))
	Conditions.apply(GameState, w, "paralyzed", {"id": ghoul, "name": "Ghoul"}, {"until": "save_end", "save": {"ability": "con", "dc": 10}})
	var mm: Dictionary = entries.filter(func(e): return e["id"] == "magic_missile")[0]
	var can := SpellUi.can_cast(w, mm, 1)
	t.check(not can["ok"], "integration: a Paralyzed Wizard can't cast Magic Missile from the bar (%s)" % str(can))
	t.check(StatusIcons.ids_of(w) == ["paralyzed"] and StatusIcons.names(w).begins_with("Paralyzed"), "integration: its status icon is T1's Paralyzed")
	Conditions.remove(GameState, w, "paralyzed")


## The "d20" providers' gates (Hooks.add needs): a roll no provider would change keeps
## Resolve's fast path, and a roll asks exactly the providers that apply.
static func _test_provider_gates(t: Node) -> void:
	CombatTests._arena(["fighter", "wizard"])
	var f := _h(0)
	var w := _h(1)
	var gob := CombatTests._creature("goblin", Vector2i(6, 12))
	var g: Dictionary = GameState.monsters[gob]
	g["pos"] = f["pos"] + Vector2i(1, 0)
	GameState._rebuild_indexes()
	# the shared plain test (Resolve._PLAIN_ATTACK) carries no roller
	var ids := func(ps: Array) -> Array: return ps.map(func(p): return str(p[1]))
	t.check(not Resolve.attack_test(GameState, g, f, "melee").has("roller"), "gates: a goblin's blade at a plain Fighter builds no test")
	t.check(ids.call(Hooks.d20_providers("attack", g, f, "ranged", {})) == ["cover"], "gates: its arrow asks Cover alone")
	t.check(Resolve.attack_test(GameState, g, w, "melee").has("roller"), "gates: a Wizard who can cast Shield keeps the full test (attack_rolled)")
	Conditions.apply(GameState, f, "prone", {"id": gob, "name": g["name"]})
	t.check(ids.call(Hooks.d20_providers("attack", g, f, "melee", {})) == ["conditions"] and int(Resolve.attack_test(GameState, g, f, "melee")["mode"]) == 1,
		"gates: a Prone Fighter asks Conditions, and the goblin has Advantage")
	f["inspiration_armed"] = true
	t.check("inspiration" in ids.call(Hooks.d20_providers("save", f, {}, "", {"ability": "dex"})), "gates: an armed hero's save asks Inspiration")
	f.erase("inspiration_armed")
	t.check(ids.call(Hooks.d20_providers("save", f, {}, "", {"ability": "dex", "origin": Vector2i.ZERO})) == ["cover", "conditions"],
		"gates: a Dexterity save from a point asks Cover (and Conditions for the Prone hero), in provider order")
