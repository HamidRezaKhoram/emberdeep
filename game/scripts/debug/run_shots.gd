class_name RunShots
extends RefCounted
## The delve's end and the omens line in pictures (0.10.0 T1; part of `--ui-shots`, or alone
## with `--ui-shots-only=run`): omens (the threat clock under the banner, two portents in),
## end-win (a Short run the bot plays to its lair and wins: every number real), end-wipe (one
## it loses). The bot plays through GameState like a player; the chronicle goes to a scratch
## folder.

const NAMES := ["Mara", "Tobin", "Ysolde", "Kell"]


static func run(main: Node, shot: Callable) -> void:
	var tree: SceneTree = main.get_tree()
	Chronicle.dir_override = "user://shots_chronicle/"
	var was := bool(main.chronicle_enabled)
	main.chronicle_enabled = true
	# omens: a Standard run in Hearthmere, the clock four steps in
	main.seed_edit.text = "4242"
	main.heroes_spin.value = 3
	main.provider_option.select(0)
	main._select_world("merehall")
	main.run_length_choice = "standard"
	main._start_local()
	await tree.create_timer(0.4).timeout
	for i in 4:
		GameState._advance_threat("doors")
	GameState.changed.emit()
	await shot.call("omens")
	# end-win and end-wipe: whole Short runs by the bot, shown as the game shows them
	for pair in [["end-win", 8, ["fighter", "rogue", "cleric"]], ["end-wipe", 5, ["fighter", "cleric", "wizard"]]]:   # seed 8 wins since 0.11.0 T4's loot (1 did before)
		var bot := Playtest.new()
		bot.run_length = "short"
		bot.room_goal = 100000
		bot.world = "random"
		bot.hero_names = NAMES
		bot.play_game(int(pair[1]), pair[2])
		await tree.create_timer(0.3).timeout
		main.end_screen.set_closing("")   # (the offline line stays: the shot shows the world's own)
		await shot.call(str(pair[0]))
	main.end_screen.visible = false
	main.chronicle_enabled = was
	Chronicle.dir_override = ""
	main.run_length_choice = ""
