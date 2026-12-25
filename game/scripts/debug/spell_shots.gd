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
## Until the spellcasting engine (0.8.0 T2) gives heroes spells, the pictures use FIXTURES
## (the spell UI contract's shape, docs/ARCHITECTURE.md); with it, the hero's own.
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
	foes = FightShots.foes_by_place()
	var gob := str(foes[Vector2i(6, 7)])
	GameState.monsters[gob]["conditions"] = [{"id": "prone", "source": "", "duration": ""}, {"id": "poisoned", "source": "", "duration": {"kind": "save_ends", "save": "con"}}]
	GameState.monsters[str(foes[Vector2i(10, 8)])]["conditions"] = [{"id": "frightened", "source": "", "duration": {"kind": "rounds", "rounds": 1}}]
	GameState.monsters[str(foes[Vector2i(8, 5)])]["conditions"] = [{"id": "restrained", "source": "web", "duration": "concentration"}]
	GameState.players[iso]["concentration"] = "web"
	GameState.players[str(GameState.player_order[2])]["conditions"] = [{"id": "unconscious"}, {"id": "prone"}]
	GameState.players[tobin]["conditions"] = [{"id": "poisoned", "duration": {"kind": "rounds", "rounds": 10}}]
	main._on_state_changed()
	main.fight.refresh()
	UiShots.hover(main, GameState.monsters[gob]["pos"])
	await shot.call("conditions")
	# the examine panel: the goblin (with what the party saw: resisting nothing, a trait if any)
	main.hud.examine.note_event({"type": "attack", "target": gob, "adjust": "resisted", "damage_type": "poison"})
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
