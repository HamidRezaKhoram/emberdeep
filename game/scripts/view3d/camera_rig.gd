class_name CameraRig
extends Camera3D
## The 2.5D board's camera (0.13.0 T1, DESIGN_NOTES 9.8, view-contract.md 4): an orthographic
## Camera3D looking down at PITCH_DEG, turned YAW_DEG round, that follows BoardView's
## camera_subject() as the top-down board's Camera2D does (ease onto the hero, keep another
## creature's turn inside the middle of the map area, cut on a new level), zooms in whole steps
## (a square is TILE * zoom screen pixels wide, so the art's pixels stay whole), shakes from the
## Presenter, and snaps its position to the screen's pixel grid so floors, walls and sprites
## don't shimmer as it moves. View only: it reads the board and the Presenter.
##
## The owner picks the pitch from 50 / 55 / 60 and the yaw from 0 / 45 (ROADMAP 0.13.0 "Needs
## the owner"): change PITCH_DEG / YAW_DEG here and only here; wall heights, sprite scales and
## picking all follow from them.

const PITCH_DEG := 50.0
const YAW_DEG := 45.0
## How far back the camera sits along its view (an orthographic camera's distance changes
## nothing on screen; it only has to clear the tallest wall).
const DISTANCE := 40.0
const CAMERA_SHARPNESS := 12.0   # higher = catches up faster on the followed hero
const TURN_SHARPNESS := 5.0      # easing onto another creature's turn
## The part of the map area (each side) a creature whose turn plays may stand in without the
## view moving (the top-down board's MapView.DEADZONE).
const DEADZONE := 0.22
const SHAKE_PX := 24.0           # the Presenter's shake, in art pixels (MapView's 24 world px)

## The board point (squares) the camera follows, eased: camera_focus().
var focus := Vector2.ZERO
## The zoom drawn now (eases to the board's zoom_level; whole when it settles).
var zoom_shown := 2.0
## Screen pixels the followed point sits left of and below the screen's centre: half the
## HUD's width (the hero in the middle of what the HUD leaves) and half the top reserve.
var hud_px := 0.0
var top_px := 0.0
var _top_shown := 0.0
var _clock := 0.0
var _has_focus := false


func _init() -> void:
	projection = PROJECTION_ORTHOGONAL
	keep_aspect = KEEP_HEIGHT
	near = 0.05
	far = DISTANCE * 3.0
	basis = view_basis()


static func pitch() -> float:
	return deg_to_rad(PITCH_DEG)


static func yaw() -> float:
	return deg_to_rad(YAW_DEG)


## How tall a standing square is (world units = squares) so its 32x48 face shows as 48 whole
## screen pixels per 32 of width: an upright quad of height h shows h * cos(pitch) tall.
static func wall_height() -> float:
	return 1.5 / cos(pitch())


## The vertical scale of a standing sprite (Sprite3D, pixel_size 1/32) so its art shows at its
## own pixel height: 1 / cos(pitch).
static func sprite_scale_y() -> float:
	return 1.0 / cos(pitch())


## From the target toward the camera (unit length).
static func back_dir() -> Vector3:
	return Vector3(sin(yaw()) * cos(pitch()), sin(pitch()), cos(yaw()) * cos(pitch()))


## The camera's orientation: looking along -back_dir(), +Y up.
static func view_basis() -> Basis:
	return Basis.looking_at(-back_dir(), Vector3.UP)


## Screen pixels per world unit at zoom z (a square's width on screen).
static func pixels_per_unit(z: float) -> float:
	return BoardView.TILE * z


## The camera's place for looking at board point `at` with the HUD offsets, before snapping.
func place_for(at: Vector2, z: float, offset_px: Vector2) -> Vector3:
	var ppu := pixels_per_unit(z)
	var b := basis
	# a point `offset_px` left of / below the centre is the target: the centre is right of / above it
	var pos := Vector3(at.x, 0.0, at.y) + back_dir() * DISTANCE
	pos += b.x * (offset_px.x / ppu) + b.y * (offset_px.y / ppu)
	return pos


## `pos` snapped so the world's grid falls on whole screen pixels: its components along the
## camera's right and up axes rounded to 1 / (TILE * zoom).
static func snap(pos: Vector3, b: Basis, z: float) -> Vector3:
	var step := 1.0 / pixels_per_unit(z)
	var a := snappedf(pos.dot(b.x), step)
	var u := snappedf(pos.dot(b.y), step)
	var f := pos.dot(b.z)
	return b.x * a + b.y * u + b.z * f


## Places the camera now: size from the zoom, the followed point, the HUD offsets, the shake.
func apply(viewport_size: Vector2, shake_px: Vector2 = Vector2.ZERO) -> void:
	var z := maxf(zoom_shown, 0.25)
	size = maxf(viewport_size.y, 1.0) / pixels_per_unit(z)
	var off := Vector2(hud_px / 2.0, _top_shown / 2.0) + shake_px
	position = snap(place_for(focus, z, off), basis, z)


## The view's floor rectangle half-size in board squares at zoom z (x: across, y: deep).
static func floor_half_extent(viewport_size: Vector2, z: float) -> Vector2:
	var ppu := pixels_per_unit(z)
	return Vector2(viewport_size.x / ppu, viewport_size.y / ppu / sin(pitch())) / 2.0


## One frame of following (MapView._process's camera part, in board points): `target` is the
## followed creature's point or null, `is_focus` whether it is the board's own hero.
func follow(target, is_focus: bool, delta: float, viewport_size: Vector2, zoom_wanted: float,
		reduce_motion: bool, top_reserve: float, shake: float) -> void:
	_clock += delta
	if target != null:
		var t: Vector2 = target
		var view := floor_half_extent(viewport_size, zoom_shown) * 2.0
		if not _has_focus or focus.distance_to(t) > view.length():
			focus = t   # a new delve or level, a load: cut, don't fly across the map
			_has_focus = true
		elif is_focus:
			focus = t if reduce_motion else focus.lerp(t, 1.0 - exp(-CAMERA_SHARPNESS * delta))
		else:
			var goal := keep_in_view(focus, t, viewport_size)
			focus = goal if reduce_motion else focus.lerp(goal, 1.0 - exp(-TURN_SHARPNESS * delta))
	if not is_equal_approx(zoom_shown, zoom_wanted):
		var z := zoom_wanted if reduce_motion else lerpf(zoom_shown, zoom_wanted, 1.0 - exp(-CAMERA_SHARPNESS * delta))
		zoom_shown = zoom_wanted if absf(z - zoom_wanted) < 0.002 else z
	top_px = top_reserve
	_top_shown = top_reserve if reduce_motion else lerpf(_top_shown, top_reserve, 1.0 - exp(-TURN_SHARPNESS * delta))
	var wobble := Vector2.ZERO
	if shake > 0.0 and not reduce_motion:
		# view-only wobble from the clock, never from the game's dice
		wobble = Vector2(sin(_clock * 93.0), cos(_clock * 71.0)) * shake * SHAKE_PX * zoom_shown
	apply(viewport_size, wobble)


## The focus nearest `from` that keeps board point `target` inside the middle of the map area
## (DEADZONE of it left free on each side). Pure arithmetic, for tests.
## The box is the screen's (across and up), so with the camera turned (YAW_DEG 45) it is a
## diamond on the board: the offset is measured along screen_right() and screen_down().
func keep_in_view(from: Vector2, target: Vector2, viewport_size: Vector2) -> Vector2:
	var half := floor_half_extent(Vector2(maxf(1.0, viewport_size.x - hud_px), viewport_size.y), zoom_shown) * (1.0 - 2.0 * DEADZONE)
	var d := target - from
	var r := screen_right()
	var dn := screen_down()
	var a := d.dot(r)
	var v := d.dot(dn)
	return from + r * (a - clampf(a, -half.x, half.x)) + dn * (v - clampf(v, -half.y, half.y))


## The board direction (x, y squares, unit) that goes right on the screen: east at yaw 0.
static func screen_right() -> Vector2:
	return Vector2(cos(yaw()), -sin(yaw()))


## The board direction (unit) that goes down the screen: south at yaw 0, south-east at 45.
static func screen_down() -> Vector2:
	return Vector2(sin(yaw()), cos(yaw()))


## Forget the followed point: the next follow() cuts to its target (a new board, a new map).
func reset() -> void:
	_has_focus = false
