class_name IntentIcons
extends Node2D
## The intent icons over the foes (ROADMAP 0.9.0 T3, DESIGN_NOTES 9.3; the idea is Slay the
## Spire's, the art our own: art/ui/intents/, scripts/make-intent-icons.py): in a fight, over
## each awake creature the party sees, a small icon of what it will do on its turn and, when
## the deed has a target, that hero's badge beside it. The intent is IntentPreview's (the
## creature AI's own choice, read-only). A layer of the map (MapView adds it above the
## tokens); it only reads. Hidden over a creature whose turn is playing on screen.

const ART_DIR := "res://art/ui/intents/"
const SIDE := 16.0          # the icon, in map units (a tile is 32)
const LIFT := 15.0          # above the token's top edge, over the status row
## The drawn stand-in for each icon when its file is missing: a few strokes in map units.
const SHAPES := {
	"strike": [[Vector2(-5, 5), Vector2(5, -5)], [Vector2(-5, -1), Vector2(-1, 5)]],
	"strike_multi": [[Vector2(-5, 5), Vector2(5, -5)], [Vector2(5, 5), Vector2(-5, -5)]],
	"strike_rider": [[Vector2(-5, 5), Vector2(4, -4)], [Vector2(5, -6), Vector2(6, -3)]],
	"shoot": [[Vector2(-5, 0), Vector2(6, 0)], [Vector2(3, -3), Vector2(6, 0), Vector2(3, 3)], [Vector2(-2, -6), Vector2(-5, 0), Vector2(-2, 6)]],
	"escape": [[Vector2(-1, -5), Vector2(-5, 0), Vector2(-1, 5)], [Vector2(-2, 0), Vector2(6, 0)]],
	"advance": [[Vector2(-5, -5), Vector2(0, 0), Vector2(-5, 5)], [Vector2(0, -5), Vector2(5, 0), Vector2(0, 5)]],
	"flee": [[Vector2(5, 0), Vector2(-5, 0)], [Vector2(-2, -3), Vector2(-5, 0), Vector2(-2, 3)]],
	"skip": [[Vector2(-4, 4), Vector2(4, -4)]],
	"tear_free": [[Vector2(-5, -5), Vector2(5, 5)], [Vector2(5, -5), Vector2(-5, 5)], [Vector2(0, -6), Vector2(0, 6)]],
	"search": [[Vector2(-6, 0), Vector2(0, -4), Vector2(6, 0), Vector2(0, 4), Vector2(-6, 0)]],
}

## the map (MapView): positions from its Presenter, which creatures the party sees
var view
## Optional stand-in for view.shows_creature(pos, awake) (tests).
var sees: Callable
## creature id -> its intent, as last refreshed (IntentPreview)
var shown: Dictionary = {}
var _art := AssetLibrary.new("res://art/")
var _key := []


## Recomputes the intents (on every state change; a quiet frame costs nothing; `force`: even
## when the state is the same, as after the party's sight changed).
func refresh(force: bool = false) -> void:
	var key := [GameState.event_seq, GameState.log_seq, GameState.turn_index, GameState.mode]
	if key == _key and not force:
		queue_redraw()
		return
	_key = key
	shown.clear()
	if GameState.mode == "combat" and not GameState.game_over and GameState.dungeon != null:
		for id in GameState._sorted_awake_ids():
			var m: Dictionary = GameState.monsters[id]
			if not _sees(m["pos"]):
				continue
			var it := IntentPreview.of(GameState, id)
			if not it.is_empty():
				shown[id] = it
	queue_redraw()


## Forgets the loaded icons (debug F8: see new or edited art at once).
func reload_art() -> void:
	_art.clear()
	queue_redraw()


func _sees(p: Vector2i) -> bool:
	if sees.is_valid():
		return sees.call(p, true)
	return view != null and view.shows_creature(p, true)


func _draw() -> void:
	if shown.is_empty() or view == null:
		return
	var pr: Presenter = view.presenter
	var tile := 32.0   # BoardView.TILE
	for id in shown:
		if not GameState.monsters.has(id) or (pr.busy() and pr.shown_actor == id):
			continue
		var at = pr.position_of(id, GameState.monsters[id]["pos"])
		if at == null:
			continue
		var it: Dictionary = shown[id]
		var center := Vector2(at) * tile + Vector2(tile / 2.0, -LIFT + SIDE / 2.0)
		var hero: Dictionary = GameState.players.get(str(it.get("target", "")), {})
		if not hero.is_empty():
			center.x -= 6.0   # room for the target's badge
		draw_icon(self, IntentPreview.icon(it), center, SIDE, _art)
		if not hero.is_empty():
			var r := Rect2(center + Vector2(SIDE / 2.0 + 1.0, -1.0), Vector2(11, 11))
			var c := Palette.hero(int(hero["color"]))
			draw_rect(r.grow(1), Color(0.05, 0.03, 0.04, 0.9))
			draw_rect(r, c)
			draw_string(ThemeDB.fallback_font, r.position + Vector2(0, 9.5), Palette.hero_badge(int(hero["color"])), HORIZONTAL_ALIGNMENT_CENTER, 11, 10, Palette.ink_on(c))


## Draws icon `name` centred on `center`, `side` units wide, on `ci` (in its _draw): a dark
## disc with a vermilion edge (a foe's), the picture from art/ui/intents/ or the stand-in
## strokes. T2's turn bar may draw the same icon under a chip.
static func draw_icon(ci: CanvasItem, name: String, center: Vector2, side: float, art: AssetLibrary = null) -> void:
	var rad := side / 2.0
	ci.draw_circle(center, rad, Color(0.06, 0.04, 0.05, 0.92))
	var tex: Texture2D = null
	if art != null and name != "":
		var list := art.textures("ui/intents/" + name)
		tex = list[0] if not list.is_empty() else null
	if tex != null:
		ci.draw_texture_rect(tex, Rect2(center - Vector2(rad, rad), Vector2(side, side)).grow(-rad * 0.14), false)
	else:
		var k := side / 16.0
		for stroke in SHAPES.get(name, []):
			var pts := PackedVector2Array()
			for p in stroke:
				pts.append(center + p * k)
			ci.draw_polyline(pts, UiTheme.INK, maxf(1.0, 1.6 * k), true)
	ci.draw_arc(center, rad, 0, TAU, 20, Color(Palette.FOE, 0.95), maxf(1.0, rad * 0.16), true)
