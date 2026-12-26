class_name ViewSetting
extends RefCounted
## 0.13.0 T6: Settings > Display > View, the board the game is seen through: the 2.5D board
## (scripts/view3d/board_3d.gd, Board3D) or the top-down map (scripts/world/map_view.gd,
## MapView), both BoardViews (docs/ARCHITECTURE.md "The two views"). The choice is the
## ConfigFile key [ui] view, "2.5d" or "top_down", read straight from the file (no accessor in
## core settings.gd: 0.13.0 is view only). It is local only: never recorded, synced, sent in a
## hello or saved in a game, so friends at one table may each use their own view.
## `--view=top_down|2.5d` on the command line picks it for one run (shots, bots, tests) and is
## never written to settings.cfg. main.gd swaps the board live with set_board() (apply_view).
## Built into the Settings screen by two calls, as FightSettings is (add_display, load_values).

const TOP_DOWN := "top_down"
const VIEW_25D := "2.5d"
## [value, label] in the option's order.
const VIEWS := [[VIEW_25D, "2.5D"], [TOP_DOWN, "Top-down"]]
## The view when settings.cfg has none: "2.5d" from 0.13.0 (the board passed its checks at
## integration); top-down stays as the option and the fallback (a build without the 2.5D board).
const DEFAULT := VIEW_25D
const BOARD_3D_PATH := "res://scripts/view3d/board_3d.gd"
const TOP_DOWN_PATH := "res://scripts/world/map_view.gd"
const LINE := "2.5D: walls stand and figures stand in the room. Top-down: the flat map, seen from above."
const LINE_NO_3D := "Top-down: the flat map, seen from above. The 2.5D board isn't in this build yet."
const MORE := "2.5D shows the same squares at a three-quarter angle: walls and doors stand up, torchlight pools on the floor, the heroes and creatures stand on their squares. Top-down is the flat map seen from straight above. The rules, the squares and every click are the same in both; in 2.5D the move keys follow the screen (up goes up the screen, two keys together go between). It switches at once, even in a game. Only this computer: friends each pick their own."

## Where the 2.5D board's script is looked for (a test may point it at a stand-in).
static var board_3d_path := BOARD_3D_PATH
## The view on screen now (main.gd sets it), "" before a board is chosen; the option shows it.
static var active := ""

var option: OptionButton
var line: Label


## "2.5d" or "top_down" for a value from settings.cfg or the command line, "" if it is neither.
static func normalised(v: Variant) -> String:
	var s := str(v).strip_edges().to_lower().replace("-", "_")
	if s in ["2.5d", "25d", "2_5d", "3d"]:
		return VIEW_25D
	if s in ["top_down", "topdown", "2d", "top"]:
		return TOP_DOWN
	return ""


## The view settings.cfg asks for (DEFAULT when it has none or an unknown one).
static func from_cfg(cfg: ConfigFile) -> String:
	var v := normalised(cfg.get_value("ui", "view", DEFAULT))
	return v if v != "" else DEFAULT


## The view `--view=` asks for, "" when none is given (an unknown value is reported and ignored).
static func from_args(args: PackedStringArray) -> String:
	for a in args:
		if a.begins_with("--view="):
			var v := normalised(a.trim_prefix("--view="))
			if v == "":
				print("VIEW unknown --view=%s (top_down or 2.5d)" % a.trim_prefix("--view="))
			return v
	return ""


## True when this build has the board for view `v` (the top-down one always).
static func available(v: String) -> bool:
	return v == TOP_DOWN or (v == VIEW_25D and ResourceLoader.exists(board_3d_path))


## The view `v` if this build has it, else the top-down one.
static func usable(v: String) -> String:
	return v if available(v) else TOP_DOWN


## A new board for view `v` (not in the tree yet; main.gd's set_board() takes it).
static func new_board(v: String) -> BoardView:
	return load(board_3d_path if usable(v) == VIEW_25D else TOP_DOWN_PATH).new()


## Which view board `b` is ("2.5d" for the 2.5D board's script, else "top_down").
static func view_of(b: Object) -> String:
	if b != null and b.get_script() != null and b.get_script().resource_path == board_3d_path:
		return VIEW_25D
	return TOP_DOWN


## Under Display: the View option and its line.
func add_display(screen: SettingsScreen, box: Control, put: Callable) -> void:
	option = screen._row(box, "View", OptionButton.new())
	for v in VIEWS:
		option.add_item(v[1])
		option.set_item_metadata(option.item_count - 1, v[0])
	option.item_selected.connect(func(i: int): put.call("ui", "view", str(option.get_item_metadata(i))))
	line = screen.describe(box, LINE, MORE, [option])


func load_values(cfg: ConfigFile) -> void:
	var on_screen := active if active != "" else usable(from_cfg(cfg))
	for i in option.item_count:
		var v := str(option.get_item_metadata(i))
		option.set_item_disabled(i, not available(v))
		if v == on_screen:
			option.select(i)
	line.text = LINE if available(VIEW_25D) else LINE_NO_3D
