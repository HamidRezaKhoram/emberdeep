class_name HudShots
extends RefCounted
## 0.9.0 T2's pictures for `--ui-shots` (debug builds; docs/DEBUG.md), the HUD at the edges:
##   hud-explore    a 3-hero game in its first room: where you are, the party frames, the bar,
##                  the story page, the first hint as a callout over the map's bottom
##   hud-combat     FightShots' set-piece fight of twelve on the Fighter's turn: the turn bar of
##                  40 px chips with letters and HP bars, the banner, the pips, no hint
##   actionbar      the level 5 Wizard's turn: spells as slots of the bar, a dimmed button's
##                  tooltip saying why (the rules' reason)
##   actionbar-pad  the same bar as an Xbox pad shows it, LB/RB walking the focus to a button
##   story-folded   the story page folded to its tab, with the new-words dot
##   throw-aim      0.11.0 T2: the same fight, the Fighter aiming a flask of Alchemist's Fire (the
##                  action bar's Use or throw, M): the cast mode's preview on the foe, the DC
##   throw-spread   caltrops aimed at the floor next to the Fighter: the square they cover
##   biome-stairs   0.12.0 T2: down the stairs to level 2: the story page's "Level 2 · <biome>"
##                  heading and the narration naming the change of biome
## `--ui-shots-only=hud` takes only these. A picture tool only: the arena is set up directly.


static func run(main: Node, shot: Callable) -> void:
	var tree: SceneTree = main.get_tree()
	main.hints.reset()
	main.seed_edit.text = "4242"
	main.heroes_spin.value = 3
	main.provider_option.select(0)
	main._start_local()
	await tree.create_timer(0.6).timeout
	_away(main)
	await _take(main, shot, "hud-explore")
	# the fight of twelve, the Fighter's turn, the hints done (a player who knows the game)
	for id in Hints.ORDER:
		main.hints.mark_done(id)
	FightShots.stage(main)
	main._on_state_changed()
	await tree.create_timer(0.8).timeout
	_away(main)
	await _take(main, shot, "hud-combat")
	await _throw_shots(main, shot)
	# the Wizard's turn: spells in the bar; a dimmed button's tooltip (Help: no foe within 5 ft)
	var iso := str(GameState.player_order[3])
	SpellShots.make_caster(GameState.players[iso])
	SpellShots._turn(main, iso)
	await tree.create_timer(0.4).timeout
	var bar: ActionBar = main.hud.action_bar
	var dim: Control = null
	for action in ["help_action", "shove", "rest", "use_item"]:
		var b := bar.button_of(action) as ActionBar.Btn
		if b != null and not b.ok():
			dim = b
			break
	if dim != null:
		var ev := InputEventMouseMotion.new()
		ev.position = dim.get_global_rect().get_center()
		ev.global_position = ev.position
		main.get_viewport().push_input(ev, true)
		await tree.create_timer(1.1).timeout
	await _take(main, shot, "actionbar")
	_away(main)
	# the pad: Xbox pictures, the focus walked onto the potion with RB
	Glyphs._set_device("xbox", "xbox")
	main.hud.refresh_glyphs()
	main._on_state_changed()
	var list := bar.buttons()
	var to := list.find(bar.button_of("use_item"))
	for i in maxi(1, to + 1):
		bar.walk(1)
	await _take(main, shot, "actionbar-pad")
	bar.unfocus()
	Glyphs._set_device("keyboard", "xbox")
	main.hud.refresh_glyphs()
	# the story page folded, something said since: the dot
	main.hud.story_page.set_folded(true)
	GameState.add_log("gm", "Somewhere below, a door slams, and the goblins laugh.")
	main._on_state_changed()
	await _take(main, shot, "story-folded")
	main.hud.story_page.set_folded(false)
	await _biome_shot(main, shot)


## 0.12.0 T2: `biome-stairs`: down the stairs to level 2 (the dev mode's goto_level, as a replay
## allows it): the story page's heading "Level 2 · <the biome>" and the offline storyteller naming
## the change.
static func _biome_shot(main: Node, shot: Callable) -> void:
	var tree: SceneTree = main.get_tree()
	var was := GameState.debug_enabled
	GameState.debug_enabled = true
	GameState.handle_intent(1, {"type": "debug", "op": "goto_level", "actor": str(GameState.player_order[0]), "level": 2})
	GameState.debug_enabled = was
	main._on_state_changed()
	await tree.create_timer(0.8).timeout
	_away(main)
	await _take(main, shot, "biome-stairs")


## 0.11.0 T2: the Fighter's Use or throw in the fight of twelve (main._use_gear(), the cast mode).
static func _throw_shots(main: Node, shot: Callable) -> void:
	var tree: SceneTree = main.get_tree()
	var fid := GameState.current_actor()
	if not GameState.players.has(fid):
		return
	var f: Dictionary = GameState.players[fid]
	Inventory.add(f, "alchemists_fire", 2)
	Inventory.add(f, "caltrops")
	main._on_state_changed()
	main._use_gear()
	await tree.create_timer(0.4).timeout
	_away(main)
	await _take(main, shot, "throw-aim")
	main._use_gear()   # M again: the next item, the caltrops
	await tree.create_timer(0.3).timeout
	await _take(main, shot, "throw-spread")
	main.spells.clear()
	main._on_state_changed()


## The picture with the story's line typed whole (not caught mid-word).
static func _take(main: Node, shot: Callable, name: String) -> void:
	main.hud.log_label.finish()
	await main.get_tree().process_frame
	await shot.call(name)


## Moves the pointer off the HUD and the map's creatures (no tooltip in the picture).
static func _away(main: Node) -> void:
	var ev := InputEventMouseMotion.new()
	ev.position = Vector2(4, main.get_viewport().get_visible_rect().size.y * 0.45)
	ev.global_position = ev.position
	main.get_viewport().push_input(ev, true)
