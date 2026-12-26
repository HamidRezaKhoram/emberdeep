class_name BoardView
extends Node2D
## The board: whatever draws the dungeon, its creatures and items, the light and the overlays
## (0.13.0 T0, DESIGN_NOTES 9.8). Everything outside the view (main.gd, the HUD's glue, the dev
## tools, the shot runners, the tests and bots) talks to the map only through this class, so
## the top-down MapView (scripts/world/map_view.gd) and the 2.5D board (scripts/view3d/, 0.13.0
## T1-T4) can stand in for each other, switched live by Settings > Display > View.
##
## What lives here, shared by every board (view only: it reads GameState and never changes it):
## - the state callers set: focus_id, hud_width, top_reserve, reduce_motion, targeting,
##   casting, path_preview, highlight_id, follow_turns, zoom_level, fog_visible;
## - the Presenter (animated positions, floaters, rings, flashes, projectiles) and the art;
## - who the camera follows (camera_subject(), peek()), what the party sees (shows_creature()),
##   the pictures of tokens and items, the biome's floor colour, the overlays' squares.
## What every board must implement (the "virtual" methods below push an error and record the
## call in `unimplemented` until a subclass overrides them; tests/test_board_view.gd checks):
## drawing (refresh, reload_art, redraw, redraw_tokens, refresh_intents, update_light),
## coordinates (tile_to_screen, screen_to_tile, point_to_screen, point_to_local,
## local_to_point, token_anchor, visible_tiles), the camera (camera_focus) and the light
## (seen_tiles, attach_overlay, _fog_visible_changed).
##
## Coordinates (both views): a map square is Vector2i(x, y), the rules' own. A board point is a
## Vector2 in squares whose integer values are the squares' CENTRES: square (x, y) spans
## (x - 0.5 .. x + 0.5, y - 0.5 .. y + 0.5) and the Presenter's sliding positions are such points.
## A height is in squares above the floor (a 2D board draws it straight up the screen). The 2.5D
## board maps point (x, y) at height h to the 3D position (x, h, y). Screen points are in the
## root viewport's coordinates (what InputEventMouse.position and Control.position use).

const TILE := 32            # one map square in art pixels (the tile PNGs are 32x32)
const ART_DIR := "res://art/"
## zoom_level: screen pixels per art pixel (a square is TILE * zoom_level pixels across in
## the top-down view; the 2.5D board keeps the same meaning for the floor's width).
const ZOOM_MIN := 0.75
const ZOOM_MAX := 4.0
## Each tile kind's art name (tiles/<name>.png, regions/<biome>/tiles/<name>.png): both views.
const TILE_NAMES := {
	DungeonGenerator.Tile.FLOOR: "floor",
	DungeonGenerator.Tile.WALL: "wall",
	DungeonGenerator.Tile.DOOR_UNEXPLORED: "door_closed",
	DungeonGenerator.Tile.DOOR_OPEN: "door_open",
	DungeonGenerator.Tile.RUBBLE: "rubble",
	DungeonGenerator.Tile.DOOR_LOCKED: "door_locked",
	DungeonGenerator.Tile.DOOR_TRAPPED: "door_trapped",
	DungeonGenerator.Tile.DOOR_SECRET: "door_secret",
	DungeonGenerator.Tile.STAIRS_DOWN: "stairs_down",
}
const NEIGHBOURS_8 := [Vector2i(-1, -1), Vector2i(0, -1), Vector2i(1, -1), Vector2i(-1, 0),
	Vector2i(1, 0), Vector2i(-1, 1), Vector2i(0, 1), Vector2i(1, 1)]
## The token parts token_anchor() knows: the feet (on the floor), the middle of the figure,
## its head (where floaters, intent icons and the status row start) and the badge corner.
const ANCHORS := ["feet", "center", "head", "badge"]
## What a board must provide: [name, kind] with kind "method", "property" or "signal".
## The test (tests/test_board_view.gd) checks every implementer against it.
const CONTRACT := [
	["seen_changed", "signal"],
	["presenter", "property"], ["art", "property"], ["focus_id", "property"],
	["hud_width", "property"], ["top_reserve", "property"], ["reduce_motion", "property"],
	["targeting", "property"], ["casting", "property"], ["path_preview", "property"],
	["highlight_id", "property"], ["follow_turns", "property"], ["peek_id", "property"],
	["zoom_level", "property"], ["fog_visible", "property"], ["level_biome", "property"],
	["refresh", "method"], ["reload_art", "method"], ["redraw", "method"],
	["redraw_tokens", "method"], ["refresh_intents", "method"], ["update_light", "method"],
	["tile_to_screen", "method"], ["screen_to_tile", "method"], ["point_to_screen", "method"],
	["point_to_local", "method"], ["local_to_point", "method"], ["token_anchor", "method"],
	["visible_tiles", "method"], ["camera_focus", "method"], ["seen_tiles", "method"],
	["attach_overlay", "method"], ["shows_creature", "method"], ["camera_subject", "method"],
	["peek", "method"], ["zoom_by", "method"], ["fit_zoom", "method"], ["reset_zoom", "method"],
	["hero_token", "method"], ["hero_texture", "method"], ["monster_texture", "method"],
	["floor_item_texture", "method"], ["item_texture", "method"], ["floor_color_at", "method"],
	["overlay_squares", "method"], ["adopt", "method"],
]
## The methods a subclass must override (the base pushes an error).
const VIRTUAL := ["refresh", "reload_art", "redraw", "redraw_tokens", "refresh_intents",
	"update_light", "tile_to_screen", "screen_to_tile", "point_to_screen", "point_to_local",
	"local_to_point", "token_anchor", "visible_tiles", "camera_focus", "seen_tiles",
	"attach_overlay", "_fog_visible_changed"]

## Names of virtual methods called on a board that didn't override them (tests read it).
static var unimplemented: PackedStringArray = []

## What the party sees changed (the light's seen squares): the turn bar adds foes once seen.
signal seen_changed

var presenter := Presenter.new()
var art := AssetLibrary.new(ART_DIR)
## The hero this player acts as (main.gd): the camera follows it, its ring is white.
var focus_id := ""
## Width of the HUD covering the right of the screen; the camera centres on what's left.
var hud_width := 420:
	set(v):
		hud_width = v
		_hud_width_changed()
## Pixels at the top of the map area the HUD covers (the turn bar and banner: Hud.top_reserve()).
var top_reserve := 0.0
## Calmer feedback: no screen shake, no token nudges, steady torches (settings: ui.reduce_motion).
var reduce_motion := false:
	set(v):
		reduce_motion = v
		presenter.reduce_motion = v
		_reduce_motion_changed(v)
## The targeting mode (F), set by main.gd while a hero aims, else {}: {actor, origin: Vector2i,
## normal, long: range in squares, targets: Array of Vector2i (who can be hit), selected:
## Vector2i, mode: -1 with Disadvantage, kind: "weapon" | "attack" | "save", cover: the
## selected target's AC bonus from cover, 0 | 2 | 5 (a shield mark)}. Drawn above the
## shading: the squares in reach that the hero can see (dimmer beyond the normal range), a
## line of sight to the chosen target and brackets around it.
var targeting: Dictionary = {}:
	set(v):
		targeting = v
		_overlays_changed()
## The cast mode (CastMode.overlay()), set by main.gd while a hero aims a spell, else {}:
## the area, who is inside, the aim (AreaPreview draws it, above the shading).
var casting: Dictionary = {}:
	set(v):
		casting = v
		_overlays_changed()
## The mouse's path preview (MouseController.plan()), or {}: drawn under the targeting overlay.
var path_preview: Dictionary = {}:
	set(v):
		path_preview = v
		_overlays_changed()
## A creature lit on the map (the pointer is on its turn-bar chip), "" for none.
var highlight_id := "":
	set(v):
		highlight_id = v
		_tokens_changed()
## Settings > Display > "Follow turns": in a fight the view eases to whoever acts (a
## creature's turn as it plays back, a friend's hero online), then back to yours.
var follow_turns := true
## A creature the camera keeps in view for a moment (a click on its turn-bar chip), and until when.
var peek_id := ""
var _peek_left := 0.0
## Mouse wheel zoom (main.gd): the camera eases to this, within ZOOM_MIN..ZOOM_MAX. It
## starts at fit_zoom() (about 2x at 1280x720: a room fills the map area) and follows the
## window until the player zooms.
var zoom_level := 2.0
var _zoomed_by_hand := false
## The light's shading drawn (the dev panel's "fog off" hides it; view only).
var fog_visible := true:
	set(v):
		fog_visible = v
		_fog_visible_changed(v)
## 0.12.0 T3: the biome of the level on screen (BiomeLook.level_biome), the fallback for a
## square outside any room and for rooms without a `region`.
var level_biome := ""


## The state a board carries for its callers, which adopt() hands to the next board.
const CARRIED := ["focus_id", "hud_width", "top_reserve", "reduce_motion", "targeting", "casting",
	"path_preview", "highlight_id", "follow_turns", "peek_id", "_peek_left", "zoom_level",
	"_zoomed_by_hand", "fog_visible"]


## Takes over from `old` before this board enters the tree (Settings > Display > View switched
## live: main.gd's set_board()): the same Presenter (animations in flight, floaters, its
## GameState.game_event connection), the same art cache and every setting callers made. The
## caller moves the old board's overlays (attach_overlay) and frees it.
func adopt(old: BoardView) -> void:
	presenter = old.presenter
	art = old.art
	level_biome = old.level_biome
	for n in CARRIED:
		set(n, old.get(n))


# --- what every board implements -------------------------------------------------------------

## Call when GameState changed: redraws what depends on it (tiles a door opening changed and
## their neighbours, tokens, overlays, intents). Cheap when nothing changed.
func refresh() -> void:
	_unimplemented("refresh")


## Forgets every loaded file and redraws (debug F8: see new or edited art at once).
func reload_art() -> void:
	_unimplemented("reload_art")


## Redraws the tokens and overlays from the same state (a palette or UI-scale change).
func redraw() -> void:
	_unimplemented("redraw")


## Redraws the tokens only (the Presenter's ghosts changed outside an animation).
func redraw_tokens() -> void:
	_unimplemented("redraw_tokens")


## Recomputes the foes' intent icons; `force` even when the state is the same.
func refresh_intents(_force: bool = false) -> void:
	_unimplemented("refresh_intents")


## Shades the map for what the heroes see now (cheap unless a hero changed square, the map
## changed or the camera crossed a square); emits seen_changed when the seen squares change.
func update_light(_delta: float = 0.0) -> void:
	_unimplemented("update_light")


## The screen point at the centre of map square p (tests and the smoke bot click there, the
## tooltip keeps clear of it).
func tile_to_screen(_p: Vector2i) -> Vector2:
	_unimplemented("tile_to_screen")
	return Vector2.ZERO


## The map square under a screen point (a mouse position). In 2.5D a click on a standing
## figure's upper half picks its square.
func screen_to_tile(_screen: Vector2) -> Vector2i:
	_unimplemented("screen_to_tile")
	return Vector2i.ZERO


## The screen point of board point `at` (squares; centres are whole numbers) at `height`
## squares above the floor: where a floater, the dice or a tooltip is placed.
func point_to_screen(_at: Vector2, _height: float = 0.0) -> Vector2:
	_unimplemented("point_to_screen")
	return Vector2.ZERO


## Board point `at` (and height) in the space of a node given to attach_overlay(): what a 2D
## overlay draws in. The top-down board: world pixels ((at + 0.5) * TILE, up by height * TILE).
func point_to_local(_at: Vector2, _height: float = 0.0) -> Vector2:
	_unimplemented("point_to_local")
	return Vector2.ZERO


## The inverse of point_to_local() on the floor (height 0).
func local_to_point(_local: Vector2) -> Vector2:
	_unimplemented("local_to_point")
	return Vector2.ZERO


## Screen point of a creature's drawn token (ANCHORS: "feet", "center", "head", "badge"), from
## where the Presenter shows it now, or null if it isn't drawn (out of sight, unknown id).
func token_anchor(_id: String, _part: String = "center"):
	_unimplemented("token_anchor")
	return null


## The squares the camera shows, with a margin (what the board draws and lights).
func visible_tiles() -> Rect2i:
	_unimplemented("visible_tiles")
	return Rect2i()


## The board point the camera looks at now (squares, fractional while it moves).
func camera_focus() -> Vector2:
	_unimplemented("camera_focus")
	return Vector2.ZERO


## The squares the party sees now ({Vector2i: true}, Lighting.visible_from).
func seen_tiles() -> Dictionary:
	_unimplemented("seen_tiles")
	return {}


## Adds a 2D overlay (pings) that draws in point_to_local() space, unlit, above the tokens.
func attach_overlay(_node: CanvasItem) -> void:
	_unimplemented("attach_overlay")


## fog_visible changed: show or hide the light's shading.
func _fog_visible_changed(_on: bool) -> void:
	_unimplemented("_fog_visible_changed")


# --- hooks a board may override --------------------------------------------------------------

## targeting, casting or path_preview changed.
func _overlays_changed() -> void:
	pass


## highlight_id changed.
func _tokens_changed() -> void:
	pass


func _hud_width_changed() -> void:
	pass


func _reduce_motion_changed(_on: bool) -> void:
	pass


# --- shared: the camera's subject, zoom ------------------------------------------------------

## Whom the camera follows now: the creature clicked on the turn bar (for a moment); the
## hero aiming (targeting mode); in a fight with "Follow turns" on, the creature whose turn is
## playing on screen, or the hero whose turn it is; else the hero this player controls (focus_id).
func camera_subject() -> String:
	if peek_id != "" and _peek_left > 0.0 and _subject_pos(peek_id) != null:
		return peek_id
	if not targeting.is_empty() and GameState.players.has(str(targeting.get("actor", ""))):
		return str(targeting["actor"])   # aiming: the shooter and its targets stay in view
	if not casting.is_empty() and GameState.players.has(str(casting.get("actor", ""))):
		return str(casting["actor"])   # casting: the caster and the area stay in view
	if follow_turns and GameState.mode == "combat":
		var shown := presenter.shown_actor
		if presenter.busy() and shown != "" and _subject_pos(shown) != null:
			return shown
		var cur := GameState.current_actor()
		if GameState.players.has(cur) and not presenter.busy():
			return cur
	return focus_id


## Centre the view on creature `id` for `seconds` (a click on its turn-bar chip). View only.
func peek(id: String, seconds: float = 1.6) -> void:
	peek_id = id
	_peek_left = seconds


## Counts the peek down (a board calls it every frame).
func _tick_peek(delta: float) -> void:
	_peek_left = maxf(0.0, _peek_left - delta)


## Where a creature is drawn (board point), or null if it isn't on screen to the party.
func _subject_pos(id: String):
	if GameState.players.has(id):
		return presenter.position_of(id, GameState.players[id]["pos"])
	if GameState.monsters.has(id):
		var m: Dictionary = GameState.monsters[id]
		var at = presenter.position_of(id, m["pos"])
		if at != null and shows_creature(Vector2i(Vector2(at).round()), m.get("awake", true)):
			return at
	return null


## A creature on p is drawn: it stands where the party sees, or it sleeps where it was seen.
func shows_creature(p: Vector2i, awake: bool) -> bool:
	return seen_tiles().has(p) or (not awake and GameState.dungeon != null and GameState.dungeon.revealed.has(p))


## Every creature's square in the rules (what the Presenter eases toward).
func _truth() -> Dictionary:
	var t := {}
	for id in GameState.players:
		t[id] = GameState.players[id]["pos"]
	for id in GameState.monsters:
		t[id] = GameState.monsters[id]["pos"]
	return t


## Mouse wheel: zoom in (steps > 0) or out, within ZOOM_MIN..ZOOM_MAX. View only.
func zoom_by(steps: float) -> void:
	_zoomed_by_hand = true
	zoom_level = clampf(snappedf(zoom_level * pow(1.15, steps), 0.01), ZOOM_MIN, ZOOM_MAX)


## The default zoom for the window: 2x at 720 (and 800) lines, in quarter steps as the
## window grows, so a room of the dungeon fills the map area (DESIGN_NOTES 8.1).
func fit_zoom() -> float:
	var h := get_viewport_rect().size.y if is_inside_tree() else 720.0
	return clampf(floorf(h / 360.0 * 4.0) / 4.0, 1.0, 3.0)


## Back to the window's default zoom (a new game).
func reset_zoom() -> void:
	_zoomed_by_hand = false
	zoom_level = fit_zoom()


# --- shared: pictures --------------------------------------------------------------------

## A monster's sprite, or null: art/monsters/<key>.png (variants picked per creature).
func monster_texture(key: String, id: String) -> Texture2D:
	var v := art.textures("monsters/" + key)
	return null if v.is_empty() else v[posmod(hash(id), v.size())]


## A hero's token (0.9.0): the paper doll of its looks (HeroLooks: layers found by file name
## under tokens/layers/, tinted, cached per look; drawn stand-ins when a layer is missing).
## It is a HeroLooks.CANVAS-sized picture whose 32x32 tile is HeroLooks.TILE_RECT (a tall
## hero stands over the tile's top). A hero without looks (none in play) falls back to
## hero_texture().
func hero_token(h: Dictionary) -> Texture2D:
	if typeof(h.get("looks")) != TYPE_DICTIONARY or (h["looks"] as Dictionary).is_empty():
		return null
	HeroLooks.use_art(art)
	return HeroLooks.token(h)


## A hero's sprite and whether to tint it: hero_<class>.png as drawn, else the grey
## hero.png tinted with the player's color. [null, false] if neither exists. Heroes with
## looks (every hero from 0.9.0) are drawn as their paper doll instead (hero_token()).
func hero_texture(cls: String) -> Array:
	var v := art.textures("tokens/hero_" + cls.to_lower().replace(" ", "_"))
	if not v.is_empty():
		return [v[0], false]
	v = art.textures("tokens/hero")
	return [null, false] if v.is_empty() else [v[0], true]


## A floor item's picture (0.11.0): coins a gold coin, a catalogue item T5's icon by its key
## (ItemIcons), an old named item the art by its name.
func floor_item_texture(it: Dictionary) -> Texture2D:
	var key := str(it.get("key", ""))
	if key == Inventory.GOLD_KEY:
		return InventoryPanel.coin_texture(32)
	if key != "" and not GameData.item(key).is_empty():
		return ItemIcons.texture(key)
	return item_texture(str(it.get("name", "")))


func item_texture(item_name: String) -> Texture2D:
	var v := art.first_textures(["items/" + item_name.to_lower().replace(" ", "_"), "items/item"])
	return null if v.is_empty() else v[0]


# --- shared: the biome under a square ------------------------------------------------------

## The region of the room at p, or of a room next to it (walls and doors belong to the
## room they border): its biome (0.12.0), else `fallback` (the level's biome).
static func _region_at(d: DungeonGenerator, p: Vector2i, fallback: String = "") -> String:
	var rid := d.room_at(p)
	if rid < 0:
		for n in NEIGHBOURS_8:
			rid = d.room_at(p + n)
			if rid >= 0:
				break
	if rid < 0:
		return fallback
	var r := str(d.rooms[rid].get("region", ""))
	return r if r != "" else fallback


## The floor colour under square p as a torch lights it (its biome's BiomeLook.lit_floor()),
## for the contrast ladder of what stands there.
func floor_color_at(p: Vector2i) -> Color:
	var d: DungeonGenerator = GameState.dungeon
	if d == null:
		return BiomeLook.lit_floor("")
	return BiomeLook.lit_floor(_region_at(d, p, level_biome), GameState.setting_id)


# --- shared: the overlays' squares -------------------------------------------------------------

## The squares every overlay marks now, from the same squares the rules return, so both views
## draw the same ones (0.13.0 T4's test compares them with Rules.area() and the path):
## {path: [Vector2i] (the mouse's plan, shown when neither aiming nor casting), path_reach:
## steps walkable now, path_goal, path_kind; reach_near / reach_far: the targeting mode's
## squares in sight within the normal / long range; targets: who can be hit or picked;
## selected: the chosen target or null; area: the spell's area (Rules.area() via CastMode);
## area_range: the cast's squares in reach; foes_in_area / allies_in_area; cover: 0 | 2 | 5}.
func overlay_squares() -> Dictionary:
	var out := {"path": [], "path_reach": 0, "path_goal": null, "path_kind": "", "reach_near": [],
		"reach_far": [], "targets": [], "selected": null, "area": [], "area_range": [],
		"foes_in_area": [], "allies_in_area": [], "cover": 0}
	var seen := seen_tiles()
	if not path_preview.is_empty() and targeting.is_empty() and casting.is_empty():
		out["path"] = (path_preview.get("path", []) as Array).duplicate()
		out["path_reach"] = int(path_preview.get("reach", 0))
		out["path_goal"] = path_preview.get("goal")
		out["path_kind"] = str(path_preview.get("kind", ""))
	if not casting.is_empty():
		var origin: Vector2i = casting["origin"]
		var reach := int(casting.get("range", 0))
		if str(casting.get("target", "")) != "self" and reach > 1 and GameState.dungeon != null:
			for p in seen:
				var d := Rules.squares_between(origin, p)
				if d > 0 and d <= reach and GameState.dungeon.is_transparent(p):
					out["area_range"].append(p)
		out["area"] = (casting.get("tiles", []) as Array).duplicate()
		out["targets"] = (casting.get("target_tiles", []) as Array).duplicate()
		out["foes_in_area"] = (casting.get("foe_tiles", []) as Array).duplicate()
		out["allies_in_area"] = (casting.get("ally_tiles", []) as Array).duplicate()
		out["selected"] = casting.get("selected")
	if not targeting.is_empty() and GameState.dungeon != null:
		var t := targeting_squares(targeting, seen)
		out["reach_near"] = t[0]
		out["reach_far"] = t[1]
		out["targets"] = (targeting.get("targets", []) as Array).duplicate()
		out["selected"] = targeting.get("selected")
		out["cover"] = int(targeting.get("cover", 0))
	return out


## The targeting mode's squares, in `seen`'s order: [near (within the normal range), far
## (beyond it, within the long range)]: floor squares in sight of the origin, not the origin.
static func targeting_squares(t: Dictionary, seen: Dictionary) -> Array:
	var near: Array = []
	var far: Array = []
	var origin: Vector2i = t["origin"]
	var normal := int(t["normal"])
	var long := int(t["long"])
	for p in seen:
		var d := Rules.squares_between(origin, p)
		if d == 0 or d > long or GameState.dungeon.get_tile(p) != DungeonGenerator.Tile.FLOOR:
			continue
		if not GameState.dungeon.has_line_of_sight(origin, p):
			continue
		if d <= normal:
			near.append(p)
		else:
			far.append(p)
	return [near, far]


# --- the contract ----------------------------------------------------------------------------

func _unimplemented(what: String) -> void:
	if not unimplemented.has(what):
		unimplemented.append(what)
	push_error("BoardView: %s does not implement %s()" % [get_script().resource_path, what])


## What `board` lacks of CONTRACT, and which VIRTUAL methods its own scripts don't define
## (empty: it is a complete board). For tests/test_board_view.gd and a new board's own test.
static func conformance(board: Object) -> PackedStringArray:
	var problems: PackedStringArray = []
	if not board is BoardView:
		problems.append("not a BoardView")
	var props := {}
	for p in board.get_property_list():
		props[str(p["name"])] = true
	for entry in CONTRACT:
		var n: String = entry[0]
		match str(entry[1]):
			"method":
				if not board.has_method(n):
					problems.append("method " + n)
			"property":
				if not props.has(n):
					problems.append("property " + n)
			"signal":
				if not board.has_signal(n):
					problems.append("signal " + n)
	var own := {}
	var s: Script = board.get_script()
	while s != null and s.resource_path != "res://scripts/view/board_view.gd":
		for line in s.source_code.split("\n"):
			if line.begins_with("func "):
				own[line.substr(5).get_slice("(", 0).strip_edges()] = true
		s = s.get_base_script()
	for n in VIRTUAL:
		if not own.has(n):
			problems.append("override " + n)
	return problems
