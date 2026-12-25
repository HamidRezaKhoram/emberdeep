class_name MapTooltip
extends PanelContainer
## The small note beside the mouse over the map (MouseController.describe()): who stands
## on the square, in the world's words, and what a click would do. It never takes the
## mouse (MOUSE_FILTER_IGNORE), so it can't block a click, and stays inside the map area
## (left of the HUD's side panel).

const GAP := Vector2(18, 20)

var text_label: Label
var area_right := 0.0   # the map area's right edge on screen (the side panel's left edge); 0: the window's
## A screen point to keep clear (the hero): the note goes above the pointer when the hero is below it.
var avoid := Vector2(-1, -1)


func _init() -> void:
	theme_type_variation = "HintPanel"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	text_label = Label.new()
	text_label.theme_type_variation = "Note"
	text_label.add_theme_color_override("font_color", UiTheme.INK)
	text_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(text_label)
	visible = false


## Shows `text` near the screen point `at`, or hides the tooltip when text is "".
func show_at(at: Vector2, text: String) -> void:
	if text == "":
		visible = false
		return
	if text_label.text != text:
		text_label.text = text
		reset_size()
	visible = true
	var screen := get_viewport_rect().size
	var right := area_right if area_right > 0.0 else screen.x
	var s := get_combined_minimum_size()
	var p := at + GAP
	if p.x + s.x > right - 4.0:
		p.x = at.x - GAP.x - s.x
	var above := at.y - GAP.y * 0.5 - s.y
	if (p.y + s.y > screen.y - 4.0 or (avoid.y > at.y and avoid.y < at.y + GAP.y + s.y + 24.0)) and above >= 4.0:
		p.y = above
	position = Vector2(clampf(p.x, 4.0, maxf(4.0, right - s.x - 4.0)), clampf(p.y, 4.0, maxf(4.0, screen.y - s.y - 4.0)))
