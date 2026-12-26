class_name Picking3D
extends RefCounted
## The 2.5D board's picking (0.13.0 T4, DESIGN_NOTES 9.8): which map square is under a screen
## point, and where a square or a board point is on the screen. View only.
##
## - A screen point picks the square under it on the floor: a ray from the orthographic
##   camera through the point to the floor plane (y = 0); square (x, y) spans x +- 0.5,
##   z = y +- 0.5 (view-contract.md section 4).
## - A standing figure covers the squares behind it on the screen (its head is about a square
##   and a half up the screen from its feet), so a point on a figure's UPPER half picks the
##   figure's own square: what the player sees there is the figure, not the floor behind it.
##   The lower half keeps the floor's square, so a square right behind a figure stays
##   reachable. Where figures overlap, the front one (nearest the camera) wins. Figures are
##   found through the board's own contract: token_anchor(id, "feet") and (id, "head"), so it
##   works with whatever draws the tokens (T2's billboards, a test stub).
##
## Board3D (T1) makes one in its _ready and delegates (see attach()):
##   picking.attach(self, world, camera, overlay)
##   func screen_to_tile(s): return picking.screen_to_tile(s)
##   func tile_to_screen(p): return picking.tile_to_screen(p)
##   func point_to_screen(at, h := 0.0): return picking.point_to_screen(at, h)

## The part of a figure, from its head down, whose points pick the figure's square.
const UPPER := 0.5
## Half a figure's width in squares (a square is 1.0 wide): its outer columns stay the floor's.
const HALF_WIDTH := 0.45
## What floor_tile() gives when the ray misses the floor (a camera looking up: never in play).
const NO_TILE := Vector2i(-99999, -99999)

var board: BoardView
var camera: Camera3D


## Called once by the board: `world` (the 3D root) and `overlay` (the screen-space 2D layer)
## are not needed by picking but kept in the signature every T4 part shares.
func attach(b: BoardView, _world: Node3D, cam: Camera3D, _overlay: Node2D = null) -> void:
	board = b
	camera = cam


# --- the board's coordinates ---------------------------------------------------------------

## The screen point of square p's centre on the floor.
func tile_to_screen(p: Vector2i) -> Vector2:
	return camera.unproject_position(Vector3(p.x, 0.0, p.y))


## The screen point of board point `at` at `height` squares above the floor.
func point_to_screen(at: Vector2, height: float = 0.0) -> Vector2:
	return camera.unproject_position(Vector3(at.x, height, at.y))


## The floor point (3D, y = 0) under a screen point, or null if the ray misses the floor.
func floor_point(screen: Vector2):
	var from := camera.project_ray_origin(screen)
	var dir := camera.project_ray_normal(screen)
	return Plane(Vector3.UP, 0.0).intersects_ray(from, dir)


## The board point (squares, fractional) on the floor under a screen point.
func screen_to_point(screen: Vector2) -> Vector2:
	var hit = floor_point(screen)
	return Vector2(hit.x, hit.z) if hit != null else Vector2(NO_TILE)


## The floor's square under a screen point (no figures): what the round trip inverts.
func floor_tile(screen: Vector2) -> Vector2i:
	var hit = floor_point(screen)
	if hit == null:
		return NO_TILE
	return Vector2i(floori(hit.x + 0.5), floori(hit.z + 0.5))


## The map square under a screen point: a standing figure's square when the point is on the
## figure's upper half, else the floor's.
func screen_to_tile(screen: Vector2) -> Vector2i:
	var id := figure_at(screen)
	if id != "":
		return figure_square(id)
	return floor_tile(screen)


# --- figures ---------------------------------------------------------------------------------

## The creatures the board may draw: every hero, then every creature (token_anchor says null
## for one out of sight).
static func figure_ids() -> Array:
	var ids: Array = []
	ids.append_array(GameState.player_order)
	ids.append_array(GameState.monsters.keys())
	return ids


## A creature's square in the rules (what a click on it means), or NO_TILE.
static func figure_square(id: String) -> Vector2i:
	if GameState.players.has(id):
		return GameState.players[id]["pos"]
	if GameState.monsters.has(id):
		return GameState.monsters[id]["pos"]
	return NO_TILE


## Screen pixels per square across (along the camera's right, on the floor).
func square_px() -> float:
	var o := camera.unproject_position(Vector3.ZERO)
	return (camera.unproject_position(camera.global_transform.basis.x) - o).length()


## A drawn figure's screen rectangle (feet at the bottom centre, head at the top), or null.
func figure_rect(id: String):
	var feet = board.token_anchor(id, "feet")
	var head = board.token_anchor(id, "head")
	if feet == null or head == null:
		return null
	var half := HALF_WIDTH * square_px()
	var top := minf(head.y, feet.y)
	return Rect2(Vector2(feet.x - half, top), Vector2(half * 2.0, absf(feet.y - head.y)))


## The id of the front-most figure whose upper half holds the screen point, or "".
func figure_at(screen: Vector2) -> String:
	var best := ""
	var best_depth := -INF
	for id in figure_ids():
		var r = figure_rect(id)
		if r == null:
			continue
		var rect: Rect2 = r
		if screen.x < rect.position.x or screen.x > rect.end.x or screen.y < rect.position.y \
				or screen.y > rect.position.y + rect.size.y * UPPER:
			continue
		# an orthographic camera without roll: the lower the feet on the screen, the nearer
		var depth := rect.end.y
		if depth > best_depth:
			best_depth = depth
			best = str(id)
	return best
