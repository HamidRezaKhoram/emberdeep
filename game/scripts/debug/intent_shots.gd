class_name IntentShots
extends RefCounted
## 0.9.0 T3's pictures for `--ui-shots` (debug builds; docs/DEBUG.md), on FightShots' set-piece
## fight of twelve:
##   intents          every foe in sight with its intent icon and its target's badge, and the
##                    short tooltip over one (its next turn, the click's number first)
##   tooltip-keyword  the long tooltip (tooltip_more held) over a Prone, Bloodied foe: every
##                    line, its next turn, and the rules of the keywords in it
## A picture tool only: the arena is set up directly, as tests do, and thrown away after.


static func run(main: Node, shot: Callable) -> void:
	FightShots.stage(main)
	var foes := FightShots.foes_by_place()
	var near: String = foes[Vector2i(6, 7)]   # the goblin beside the Fighter
	main._on_state_changed()
	await main.get_tree().create_timer(0.8).timeout   # the camera and the light settle on the new board
	main.map_view.update_light()
	main.map_view.intents.refresh(true)
	UiShots.hover(main, GameState.monsters[near]["pos"])
	await main.get_tree().process_frame
	await shot.call("intents")
	var prone: String = foes[Vector2i(10, 8)]   # the skeleton: knocked Prone, Bloodied
	GameState.monsters[prone]["hp"] = 5
	Conditions.apply(GameState, GameState.monsters[prone], "prone", {"id": GameState.player_order[0], "name": "Mara"})
	main._on_state_changed()
	await main.get_tree().create_timer(1.2).timeout   # the "Prone" floater fades
	Input.action_press("tooltip_more")   # held, as a player holds Alt
	UiShots.hover(main, GameState.monsters[prone]["pos"])
	await shot.call("tooltip-keyword")
	Input.action_release("tooltip_more")
