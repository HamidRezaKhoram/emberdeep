class_name SpellShots
extends RefCounted
## Seeing spells and tricks, for `--ui-shots` (debug builds; docs/DEBUG.md; roadmap 0.8.0 T4),
## on FightShots' set-piece fight (Iso the Wizard's turn):
##   spellbar (the bar, a slot's tooltip with its numbers and tiny area), radial (the pad's
##   spell wheel, Xbox pictures), aoe-cone (Burning Hands at two foes), aoe-allies (a Fireball
##   that would catch three friends: hatched, "!", the banner's warning after the first
##   press), aoe-line (Lightning Bolt), cast-creature (Magic Missile, two of three picked),
##   cover (the Rogue's shot past a goblin: the shield mark, Half Cover in the odds),
##   conditions (status icons on tokens, the turn bar and the party rows; a hovered Prone,
##   Poisoned goblin's tooltip), examine (that goblin), examine-hero (Iso).
## The pictures use the spellcasting engine's own spells (0.8.0 T2): Iso is made a level 5
## Wizard with the shots' spells prepared; FIXTURES (the contract's shape) are for tests.
##   sheet-spells (Iso's character sheet: the Spells card) and long-rest (a party's long rest at
##   the landing: the log, the rows and the bar after it) follow.
## `-- --ui-shots=DIR --ui-shots-only=spells` takes only these.

## Wizard spells in the contract's shape (SRD 5.2.1 numbers; docs/ARCHITECTURE.md, "Spell UI
## contract"): for the pictures and the tests, never for play.
const FIXTURES := [
	{"id": "fire_bolt", "name": "Fire Bolt", "level": 0, "range_tiles": 24, "target": "creature", "attack": true, "damage": "1d10", "damage_type": "fire"},
	{"id": "magic_missile", "name": "Magic Missile", "level": 1, "range_tiles": 24, "target": "creature", "count": 3, "count_per_level": 1, "damage": "1d4+1", "damage_type": "force",
		"summary": "Three glowing darts, each hitting a creature you choose for 1d4+1 force: no roll.", "upcast": "one more dart for each slot level above 1st"},
	{"id": "burning_hands", "name": "Burning Hands", "level": 1, "range_tiles": 0, "target": "self", "area": {"shape": "cone", "size_tiles": 3}, "save": "dex", "half_on_save": true,
		"damage": "3d6", "damage_at": {"2": "4d6", "3": "5d6"}, "damage_type": "fire", "upcast": "+1d6 for each slot level above 1st"},
	{"id": "thunderwave", "name": "Thunderwave", "level": 1, "range_tiles": 0, "target": "self", "area": {"shape": "cube", "size_tiles": 3}, "save": "con", "half_on_save": true,
		"damage": "2d8", "damage_at": {"2": "3d8", "3": "4d8"}, "damage_type": "thunder"},
	{"id": "sleep", "name": "Sleep", "level": 1, "range_tiles": 12, "target": "point", "area": {"shape": "sphere", "size_tiles": 1}, "save": "wis", "concentration": true},
	{"id": "misty_step", "name": "Misty Step", "level": 2, "range_tiles": 6, "target": "point", "time": "bonus"},
	{"id": "web", "name": "Web", "level": 2, "range_tiles": 12, "target": "point", "area": {"shape": "cube", "size_tiles": 4}, "save": "dex", "concentration": true},
	{"id": "fireball", "name": "Fireball", "level": 3, "range_tiles": 30, "target": "point", "area": {"shape": "sphere", "size_tiles": 4}, "save": "dex", "half_on_save": true,
		"damage": "8d6", "damage_at": {"4": "9d6", "5": "10d6"}, "damage_type": "fire", "upcast": "+1d6 for each slot level above 3rd"},
	{"id": "lightning_bolt", "name": "Lightning Bolt", "level": 3, "range_tiles": 0, "target": "self", "area": {"shape": "line", "size_tiles": 20}, "save": "dex", "half_on_save": true,
		"damage": "8d6", "damage_type": "lightning"},
]
const FIXTURE_SLOTS := {1: [3, 4], 2: [2, 3], 3: [2, 2]}


## Uses FIXTURES for heroes without spells of their own (pictures, tests); off(): back.
static func use_fixtures() -> void:
	SpellUi.provider = func(hero: Dictionary) -> Array:
		if str(hero.get("class_id", "")) != "wizard":
			return []
		return FIXTURES.duplicate(true)
	SpellUi.slot_provider = func(hero: Dictionary) -> Dictionary:
		return FIXTURE_SLOTS.duplicate(true) if str(hero.get("class_id", "")) == "wizard" else {}


static func off() -> void:
	SpellUi.provider = Callable()
	SpellUi.slot_provider = Callable()


static func run(main: Node, shot: Callable) -> void:
	var tree: SceneTree = main.get_tree()
	FightShots.stage(main)
	var at := FightShots.AT
	var iso := str(GameState.player_order[3])
	make_caster(GameState.players[iso])
	var fixtures := SpellUi.entries(GameState.players[iso]).is_empty()
	if fixtures:
		use_fixtures()
	_turn(main, iso)
	# the bar, with Fireball's tooltip
	var slot := _slot_of(main, "fireball")
	var c: Control = main.hud.spell_bar.slot(slot) if slot >= 0 else null
	if c:
		var ev := InputEventMouseMotion.new()
		ev.position = c.get_global_rect().get_center()
		ev.global_position = ev.position
		main.get_viewport().push_input(ev, true)
		await tree.create_timer(1.0).timeout
	await shot.call("spellbar")
	UiShots.hover(main, GameState.players[iso]["pos"])
	# the pad's wheel
	Glyphs._set_device("xbox", "xbox")
	main.spells.open_radial()
	main.hud.radial.index = maxi(0, slot)
	main.hud.radial.queue_redraw()
	await shot.call("radial")
	main.hud.radial.close()
	Glyphs._set_device("keyboard", "xbox")
	# Burning Hands from (7,7) to the north-east: the goblin and the bandit inside
	GameState.players[iso]["pos"] = at + Vector2i(7, 7)
	GameState._rebuild_indexes()
	_turn(main, iso)
	main.spells.start(_slot_of(main, "burning_hands"))
	main.spells.cast.point = at + Vector2i(10, 4)
	main.spells.refresh()
	await shot.call("aoe-cone")
	main.spells.clear()
	# Fireball beside Mara: three friends inside, the warning after the first press
	GameState.players[iso]["pos"] = at + Vector2i(2, 7)
	GameState._rebuild_indexes()
	_turn(main, iso)
	main.spells.start(_slot_of(main, "fireball"))
	main.spells.cast.point = at + Vector2i(6, 7)
	main.spells.refresh()
	main.spells._confirm(main.spells.cast.confirm())
	await shot.call("aoe-allies")
	main.spells.clear()
	# Lightning Bolt at the wolf
	main.spells.start(_slot_of(main, "lightning_bolt"))
	main.spells.cast.aim_at(at + Vector2i(11, 6))
	main.spells.refresh()
	await shot.call("aoe-line")
	main.spells.clear()
	# Magic Missile: two of three darts placed
	main.spells.start(_slot_of(main, "magic_missile"))
	main.spells._confirm(main.spells.cast.confirm())
	main.spells._confirm(main.spells.cast.confirm())
	await shot.call("cast-creature")
	main.spells.clear()
	# cover: the Rogue's shot at the cultist past a goblin standing in the way
	var tobin := str(GameState.player_order[1])
	var foes := FightShots.foes_by_place()
	GameState.move_monster(str(foes[Vector2i(6, 7)]), at + Vector2i(6, 9))
	GameState.move_monster(str(foes[Vector2i(11, 9)]), at + Vector2i(9, 9))
	_turn(main, tobin)
	main._start_aim_at(str(foes[Vector2i(11, 9)]))
	if main.aim_target() != "":
		UiShots.hover(main, GameState.monsters[main.aim_target()]["pos"])
	await shot.call("cover")
	main._end_aim()
	# conditions: statuses on tokens, the turn bar, the party rows, a hovered goblin's tooltip
	FightShots.stage(main)
	make_caster(GameState.players[iso])
	foes = FightShots.foes_by_place()
	var gob := str(foes[Vector2i(6, 7)])
	var src := {"id": iso, "name": GameState.players[iso]["name"]}
	Conditions.apply(GameState, GameState.monsters[gob], "prone", {"id": tobin, "name": GameState.players[tobin]["name"]})
	Conditions.apply(GameState, GameState.monsters[gob], "poisoned", src, {"until": "save_end", "save": {"ability": "con", "dc": 13}})
	Conditions.apply(GameState, GameState.monsters[str(foes[Vector2i(10, 8)])], "frightened", {"id": str(GameState.player_order[2]), "name": "Turn Undead"}, {"until": "rounds", "rounds": 10})
	GameState.players[iso]["concentration"] = {"spell": "web", "level": 2, "rounds": 600, "targets": [str(foes[Vector2i(8, 5)])]}
	Conditions.apply(GameState, GameState.monsters[str(foes[Vector2i(8, 5)])], "restrained", {"id": iso, "name": "Web", "spell": "web"}, {"until": "concentration", "owner": iso})
	Conditions.apply(GameState, GameState.players[tobin], "poisoned", {"id": gob, "name": "Goblin"}, {"until": "rounds", "rounds": 10})
	Conditions.apply(GameState, GameState.players[str(GameState.player_order[2])], "unconscious", Conditions.DYING, {"until": "permanent"})   # Wren at 0 HP
	main.map_view.presenter.clear()   # the conditions' rings and floaters: the picture is of the state after them
	main.map_view.refresh()
	main._on_state_changed()
	main.fight.refresh()
	UiShots.hover(main, GameState.monsters[gob]["pos"])
	await shot.call("conditions")
	# the examine panel: the goblin (with what the party saw: a trait if any)
	# the skeleton seen to take double from a mace (its real vulnerability, monsters.json defenses)
	main.hud.examine.note_event({"type": "attack", "target": str(foes[Vector2i(10, 8)]), "adjust": "vulnerable", "damage_type": "bludgeoning"})
	var traits := ExaminePanel.traits_of(str(GameState.monsters[gob]["key"]))
	if not traits.is_empty():
		main.hud.examine.note_event({"type": "trait", "actor": gob, "trait": traits[0]["id"]})
	main.hud.show_examine(gob)
	main._refresh_mouse()
	await shot.call("examine")
	main.hud.show_examine(iso)
	await shot.call("examine-hero")
	main.hud.examine.close()
	main.hud.examine.known.clear()
	if fixtures:
		off()
	# the character sheet's Spells card (Iso: slots, prepared, Concentration on Web)
	main._open_sheet(iso)
	for i in 3:
		await tree.process_frame
	for card in main.sheet._cards:   # scroll to the Spells card
		var head = (card as Control).get_child(0).get_child(0) if (card as Control).get_child_count() > 0 else null
		if head is Label and (head as Label).text == "Spells":
			main.sheet.scroll.scroll_vertical = int((card as Control).global_position.y - main.sheet.scroll.global_position.y) + main.sheet.scroll.scroll_vertical - 8
	await tree.process_frame
	await shot.call("sheet-spells")
	main.sheet.close()
	# a long rest: the fight over, the party rests (Iso's slots back), the log and the bar after it
	await long_rest_shot(main, shot, iso)


## Iso for the pictures: a level 5 Wizard (the engine's own level-ups: slots 4, 3, 2) with the
## shots' spells prepared and one cantrip, so all nine fit on the bar.
static func make_caster(h: Dictionary) -> void:
	while int(h.get("level", 1)) < 5:
		h["xp"] = Character.xp_for_level(int(h["level"]) + 1)
		Character.level_up(h)
	h["cantrips"] = ["fire_bolt"]
	h["prepared"] = ["magic_missile", "burning_hands", "thunderwave", "shield", "web", "misty_step", "fireball", "lightning_bolt"]
	h["slots"] = Spellcasting.slots_max(h).duplicate()
	h["slots"][0] = 3   # one 1st-level slot spent: the pips show it


## long-rest: a new delve of a Wizard and three friends at the landing (room 0, where a long rest
## is allowed), everyone hurt and the Wizard's slots spent, then the party's long rest through the
## real intent (Spellcasting.long_rest; balance.json's seeded roll may bring something out of the
## dark: the next seed is tried, at most six). The log, the party rows and the spell bar after it.
static func long_rest_shot(main: Node, shot: Callable, _iso: String) -> void:
	var tree: SceneTree = main.get_tree()
	var opt: OptionButton = main.title.class_option
	for i in opt.item_count:
		if str(opt.get_item_metadata(i)) == "wizard":
			opt.select(i)
	main.heroes_spin.value = 4
	var id := ""
	for k in 6:
		main.seed_edit.text = str(7171 + k)
		main._start_local()
		for i in 4:
			await tree.process_frame
		id = str(GameState.player_order[0])
		var h: Dictionary = GameState.players[id]
		h["slots"] = Spellcasting.slots_max(h).map(func(_n): return 0)
		for hid in GameState.player_order:
			var p: Dictionary = GameState.players[hid]
			@warning_ignore("integer_division")
			p["hp"] = maxi(1, int(p["max_hp"]) / 3)
		main._on_state_changed()
		GameState.handle_intent(int(h["owner"]), {"type": "long_rest", "actor": id})
		if GameState.mode != "combat" and int(h.get("long_rest_level", -1)) == GameState.dungeon_level:
			break
	main._on_state_changed()
	for i in 4:
		await tree.process_frame
	await shot.call("long-rest")   # the log's long rest, everyone whole, the bar's slots back


## Makes it `id`'s turn in the staged fight, with its action, bonus action and moves.
static func _turn(main: Node, id: String) -> void:
	GameState.turn_index = GameState.initiative.find(id)
	var h: Dictionary = GameState.players[id]
	h["moves_left"] = int(h["speed"])
	h["has_action"] = true
	h["has_bonus_action"] = true
	main.controlled_id = id
	main._on_state_changed()


static func _slot_of(main: Node, id: String) -> int:
	var list: Array = main.hud.spell_bar.entries
	for i in list.size():
		if str(list[i]["id"]) == id:
			return i
	return -1
