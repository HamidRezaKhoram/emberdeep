class_name ParleyShots
extends RefCounted
## 0.10.0 T4's pictures for `--ui-shots` (debug builds; docs/DEBUG.md), on FightShots' set-piece
## fight of twelve:
##   parley-tooltip       the short tooltip over an unhurt goblin that is Hesitant to fight (its
##                        attitude, the skill and DC that may talk it round), with the action bar's
##                        Talk button lit
##   parley-tooltip-long  the long tooltip (tooltip_more held): what talking does, and Influence's rule
## A picture tool only: the arena is set up directly, as tests do, and the goblins' attitude is
## set for the picture (instincts.json's weights are restored after).


static func run(main: Node, shot: Callable) -> void:
	FightShots.stage(main)
	var foes := FightShots.foes_by_place()
	var calm: String = foes[Vector2i(8, 5)]   # an unhurt goblin, five squares from the Fighter
	var other: String = foes[Vector2i(6, 7)]   # its fellow, healed for the picture (a hurt group is less willing)
	GameState.monsters[other]["hp"] = int(GameState.monsters[other]["max_hp"])
	var old: Dictionary = Parley.creatures["goblin"].duplicate(true)
	Parley.creatures["goblin"]["weights"] = {"willing": 0, "hesitant": 1, "unwilling": 0}
	main._on_state_changed()
	await main.get_tree().create_timer(0.8).timeout   # the camera and the light settle on the new board
	main.map_view.update_light()
	UiShots.hover(main, GameState.monsters[calm]["pos"])
	await main.get_tree().process_frame
	await shot.call("parley-tooltip")
	Input.action_press("tooltip_more")
	UiShots.hover(main, GameState.monsters[calm]["pos"])
	await shot.call("parley-tooltip-long")
	Input.action_release("tooltip_more")
	Parley.creatures["goblin"] = old
