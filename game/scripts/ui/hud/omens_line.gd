class_name OmensLine
extends CenterContainer
## The omens line (0.10.0 T1, ROADMAP "Omens line"; DESIGN_NOTES 8, open question "shared
## tension"): the threat clock and its portents as one small line under the banner, so the
## party sees the deep growing restless instead of the GM keeping it secret. "Omens" and the
## clock as pips (filled: steps taken; the second cue is the count "2/6" beside them), then the
## newest portent in the story's words; the tooltip lists every omen so far and how the clock
## moves. Hidden in the classic dungeon (no clock) and before the first step.
##
##   hud.omens.show_omens(Run.omens(GameState))   # {clock, of, portents, next} or {}
##
## View only: the model is Run.omens(), which every peer can work out from its snapshot.

const PIP := 7.0           # a pip's size at UI scale 1
const GAP := 4.0
const MAX_WIDTH := 560.0   # the portent's line wraps past this (at UI scale 1)

var panel: PanelContainer
var caption: Label
var pips: Control
var count_label: Label
var omen_label: Label
var model: Dictionary = {}
var ui_scale := 1.0


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel = PanelContainer.new()
	panel.theme_type_variation = "Banner"
	panel.mouse_filter = Control.MOUSE_FILTER_PASS   # for the tooltip; clicks fall through to nothing
	add_child(panel)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(row)
	caption = Label.new()
	UiTheme.apply_label(caption, "caption")
	caption.text = "Omens"
	caption.add_theme_color_override("font_color", UiTheme.CANDLE)
	row.add_child(caption)
	pips = Control.new()
	pips.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pips.draw.connect(_draw_pips)
	row.add_child(pips)
	count_label = Label.new()
	UiTheme.apply_label(count_label, "caption")
	row.add_child(count_label)
	omen_label = Label.new()
	UiTheme.apply_label(omen_label, "secondary")
	omen_label.add_theme_color_override("font_color", UiTheme.INK)
	omen_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	row.add_child(omen_label)
	visible = false


func set_ui_scale(s: float) -> void:
	ui_scale = s
	show_omens(model)


## `o`: Run.omens(): {clock, of, portents: [text], next} or {} (none: hidden).
func show_omens(o: Dictionary) -> void:
	model = o
	visible = not o.is_empty() and int(o.get("clock", 0)) > 0
	if not visible:
		return
	var of := maxi(1, int(o.get("of", 6)))
	pips.custom_minimum_size = Vector2(of * (PIP + GAP) - GAP, PIP + 4.0) * ui_scale
	pips.queue_redraw()
	count_label.text = "%d/%d" % [int(o["clock"]), of]
	var told: Array = o.get("portents", [])
	omen_label.text = str(told[-1]) if not told.is_empty() else ("the deep stirs" if int(o.get("next", -1)) != 1 else "an omen is near")
	omen_label.custom_minimum_size = Vector2(0, 0)
	var font := omen_label.get_theme_font("font")
	var px := omen_label.get_theme_font_size("font_size")
	var w := font.get_string_size(omen_label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x if font != null else 0.0
	omen_label.custom_minimum_size.x = minf(w + 2.0, MAX_WIDTH * ui_scale)
	var tip: Array = ["The threat clock: %d of %d." % [int(o["clock"]), of]]
	for i in told.size():
		tip.append("Omen %d: %s" % [i + 1, told[i]])
	tip.append("It moves every 3 doors opened, after a long fight and on a natural 1 at a check; at %s an omen comes." % _steps(of, int(o.get("portents_total", 3))))
	panel.tooltip_text = "\n".join(tip)


static func _steps(of: int, n: int) -> String:
	@warning_ignore("integer_division")
	var every := maxi(1, of / maxi(1, n))
	var out: Array = []
	for i in range(1, n + 1):
		out.append(str(every * i))
	return ", ".join(out)


func _draw_pips() -> void:
	var of := maxi(1, int(model.get("of", 6)))
	var clock := int(model.get("clock", 0))
	var s := PIP * ui_scale
	var g := GAP * ui_scale
	var y := (pips.size.y - s) / 2.0
	var lit := UiTheme.CANDLE
	var dim := Color(UiTheme.MUTED, 0.7)
	for i in of:
		var c := Vector2(i * (s + g) + s / 2.0, y + s / 2.0)
		var pts := PackedVector2Array([c + Vector2(0, -s / 2.0), c + Vector2(s / 2.0, 0), c + Vector2(0, s / 2.0), c + Vector2(-s / 2.0, 0)])
		if i < clock:
			pips.draw_colored_polygon(pts, lit)
		else:
			pts.append(pts[0])
			pips.draw_polyline(pts, dim, maxf(1.0, ui_scale))
