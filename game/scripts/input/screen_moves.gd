class_name ScreenMoves
extends RefCounted
## Movement keys that follow the screen (0.13.0, the owner's "like Hades"): in the 2.5D view the
## camera is turned (CameraRig.YAW_DEG, 45), so "up" on the screen is a diagonal of the grid. In
## that view the four move actions (W A S D, the arrows, the D-pad, the left stick: whatever
## InputBindings binds to move_up/down/left/right) mean screen directions:
## - one key held: the grid direction nearest that screen direction (at yaw 45 a diagonal: up is
##   north-west, right is north-east);
## - two keys held together: the screen direction between them, which at yaw 45 is a straight
##   grid line (up + right is north);
## - a short chord window (CHORD) after the first key: a second key pressed with it counts as
##   one chord, so pressing two at once never sends the diagonal first;
## - the stick: its two axes are the same two actions, so its 8 ways go by the screen's angle.
## View and input only: what is sent is the usual move intent with a grid direction (one of
## Rules.DIRS_8), recorded and replayed as always. Top-down, or a yaw of 0, keeps the old mapping
## exactly (main.gd doesn't use this then: ScreenMoves.applies()). Holding repeats through the
## same MoveRepeater as before (its delay and interval from Settings).

## Seconds the first key waits for a second one to make a chord.
const CHORD := 0.06

var yaw_deg := 45.0
var repeater: MoveRepeater
var _held: Dictionary = {}   # move action -> true while it is down
var _wait := -1.0            # chord time left; < 0: not waiting


func _init(rep: MoveRepeater, yaw: float = CameraRig.YAW_DEG) -> void:
	repeater = rep
	yaw_deg = yaw


## Whether the keys follow the screen for this board: the 2.5D board turned off the grid.
static func applies(board) -> bool:
	return board is Board3D and turned(CameraRig.YAW_DEG)


static func turned(yaw: float) -> bool:
	return absf(wrapf(yaw, -180.0, 180.0)) > 0.01


## The grid direction (one of Rules.DIRS_8, or ZERO) nearest the screen direction `screen`
## (x right, y down) with the camera turned `yaw` degrees: the screen's axes on the board are
## CameraRig's screen_right() and screen_down() at that yaw.
static func to_grid(screen: Vector2, yaw: float = CameraRig.YAW_DEG) -> Vector2i:
	if screen.length() < 0.001:
		return Vector2i.ZERO
	var y := deg_to_rad(yaw)
	var right := Vector2(cos(y), -sin(y))
	var down := Vector2(sin(y), cos(y))
	var b := (right * screen.x + down * screen.y).normalized()
	var best := Vector2i.ZERO
	var best_dot := -INF
	for d in Rules.DIRS_8:
		var k := Vector2(d).normalized().dot(b)
		if k > best_dot + 1e-6:
			best_dot = k
			best = d
	return best


## A grid cursor's step for one move action (the aiming and ping cursors): its screen
## direction's nearest grid direction, the same as a single key's move.
static func cursor_step(action: String, yaw: float = CameraRig.YAW_DEG) -> Vector2i:
	return to_grid(Vector2(InputBindings.MOVES[action]), yaw)


## The screen direction of the keys held now (the sum of their directions).
func screen_vector() -> Vector2:
	var v := Vector2.ZERO
	for a in _held:
		v += Vector2(InputBindings.MOVES[a])
	return v


## The grid direction the held keys mean now.
func direction() -> Vector2i:
	return to_grid(screen_vector(), yaw_deg)


func is_held() -> bool:
	return not _held.is_empty()


## A move action went down: returns a direction to send now (a key added while walking), or
## ZERO (the first key waits CHORD for a second one; tick() sends it).
func press(action: String) -> Vector2i:
	_held[action] = true
	if _wait >= 0.0:
		return Vector2i.ZERO   # inside the chord window: tick() sends the chord
	if repeater.held() == Vector2i.ZERO:
		_wait = CHORD
		return Vector2i.ZERO
	var d := direction()   # walking already: the new keys' direction takes over at once
	if d == Vector2i.ZERO:
		repeater.release(repeater.held())
		return Vector2i.ZERO
	return repeater.press(d)


## A move action came up: the keys still down keep the walk going their way (no extra step);
## none: the walk stops. Returns a direction to send now: a key (or a chord) tapped and let go
## inside the chord window still takes its one step, so a quick tap is never lost.
func release(action: String) -> Vector2i:
	var sent := Vector2i.ZERO
	if _wait >= 0.0 and _held.has(action):
		var tapped := direction()   # the keys of this tap, the released one included
		_wait = -1.0
		if tapped != Vector2i.ZERO:
			sent = repeater.press(tapped)
	_held.erase(action)
	if _held.is_empty():
		_wait = -1.0
		repeater.release(repeater.held())
		return sent
	var d := direction()
	if d == Vector2i.ZERO:
		repeater.release(repeater.held())
	elif repeater.held() != Vector2i.ZERO:
		repeater.retarget(d)
	return sent


## The move actions (one key, or two held together) whose screen direction gives the grid
## direction `d` at `yaw`: what a bot or the smoke test presses to walk the grid way it means.
## Empty for ZERO or a direction no keys give.
static func keys_for(d: Vector2i, yaw: float = CameraRig.YAW_DEG) -> Array:
	if d == Vector2i.ZERO:
		return []
	var actions: Array = InputBindings.MOVES.keys()
	for a in actions:
		if to_grid(Vector2(InputBindings.MOVES[a]), yaw) == d:
			return [a]
	for i in actions.size():
		for j in range(i + 1, actions.size()):
			var v := Vector2(InputBindings.MOVES[actions[i]] + InputBindings.MOVES[actions[j]])
			if v.length() > 0.001 and to_grid(v, yaw) == d:
				return [actions[i], actions[j]]
	return []


## Every frame: the chord's step once its window ends, then the repeater's repeats while keys
## stay down. `still_down` (action -> bool) checks the real input, so a release the game missed
## (focus lost) stops the walk.
func tick(delta: float, still_down: Callable = Callable()) -> Vector2i:
	if still_down.is_valid():
		for a in _held.keys():
			if not bool(still_down.call(a)):
				release(a)
	if _wait >= 0.0:
		_wait -= delta
		if _wait > 0.0:
			return Vector2i.ZERO
		_wait = -1.0
		var d := direction()
		return repeater.press(d) if d != Vector2i.ZERO else Vector2i.ZERO
	return repeater.tick(delta, is_held())


## Forget every key (a new repeater, a menu opened).
func reset(rep: MoveRepeater = null) -> void:
	if rep != null:
		repeater = rep
	_held.clear()
	_wait = -1.0
