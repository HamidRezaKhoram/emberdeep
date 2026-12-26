class_name FightSettings
extends RefCounted
## The readable-fight settings (roadmap 0.7.0, T3), built into the Settings screen by two
## calls so that screen stays small (0.9.0 T4: as its rows, each with its one line): Display >
## "Follow turns"; Controls > "Enemy turns"
## (normal, fast, instant) and "Ask before a risky move". Values live in settings.cfg
## (Settings.DEFAULTS: ui.follow_turns, controls.enemy_speed, controls.confirm_risky).

const SPEED_NAMES := {"normal": "Normal", "fast": "Fast", "instant": "Instant"}

var follow_check: CheckBox
var speed_option: OptionButton
var confirm_check: CheckBox


## Under Display: the camera in a fight.
func add_display(screen: SettingsScreen, box: Control, put: Callable) -> void:
	follow_check = CheckBox.new()
	follow_check.text = "Follow turns"
	follow_check.toggled.connect(func(on: bool): put.call("ui", "follow_turns", on))
	box.add_child(follow_check)
	screen.describe(box, "In a fight the view eases to whoever acts, then back to your hero.",
		"In a fight the view eases to whoever acts, then back to your hero (with reduce motion it cuts instead).", [follow_check])


## Under Controls: how long creatures' turns take, and the question before a risky move.
func add_controls(screen: SettingsScreen, box: Control, put: Callable) -> void:
	speed_option = screen._row(box, "Enemy turns", OptionButton.new(), "How fast creatures' moves play back; any key or click skips one.",
		"How fast creatures' moves play back. Any key or click skips the one playing (the key still does its job).")
	for id in Presenter.ENEMY_SPEEDS:
		speed_option.add_item(SPEED_NAMES[id])
		speed_option.set_item_metadata(speed_option.item_count - 1, id)
	speed_option.item_selected.connect(func(i: int): put.call("controls", "enemy_speed", str(speed_option.get_item_metadata(i))))
	confirm_check = screen._check(box, "Ask before a risky move", "A free swing for a foe, leaving a dying friend or a turn unspent asks once.",
		"A move that gives a foe a free swing, walking away from a dying friend, or ending a turn with moves and the action left asks once; the same key or click again goes.")
	confirm_check.toggled.connect(func(on: bool): put.call("controls", "confirm_risky", on))


func load_values(cfg: ConfigFile) -> void:
	follow_check.set_pressed_no_signal(Settings.follow_turns(cfg))
	confirm_check.set_pressed_no_signal(Settings.confirm_risky(cfg))
	speed_option.select(maxi(0, Presenter.ENEMY_SPEEDS.find(Settings.enemy_speed(cfg))))
