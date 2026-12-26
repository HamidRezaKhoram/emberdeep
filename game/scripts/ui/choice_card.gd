class_name ChoiceCard
extends Button
## A card to pick (0.9.0 T4, DESIGN_NOTES 9.3 "Menus"): a toggle button drawn as a small card
## with a title and a line or two under it, for the hero creator's species, classes and
## backgrounds and the play card's worlds. Picked shows the theme's "Choice" pressed look (a
## lighter wood and a candle edge: two cues, not colour alone). Cards of one list share a
## ButtonGroup, so exactly one is picked; keyboard and pad move between them with the arrows /
## D-pad and pick with Enter / A, like any button.
##
##   var c := ChoiceCard.new("orc", "Orc", ["Adrenaline Rush · Relentless Endurance", "Speed 30 ft"], group)
##   c.picked.connect(func(id): ...)       # the player picked this card (not when set by code)
##   c.set_picked(true)                    # shows it picked, quietly
##   c.id, c.title_label, c.lines          # the labels, for tests and shots

signal picked(id: String)

var id := ""
var title_label: Label
var lines: Array[Label] = []
var _box: VBoxContainer
var _margin: MarginContainer


func _init(card_id: String = "", title: String = "", text_lines: Array = [], group: ButtonGroup = null) -> void:
	id = card_id
	toggle_mode = true
	theme_type_variation = "Choice"
	focus_mode = Control.FOCUS_ALL
	clip_contents = true
	if group:
		button_group = group
	_margin = MarginContainer.new()
	_margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	_margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for side in ["margin_left", "margin_right", "margin_top", "margin_bottom"]:
		_margin.add_theme_constant_override(side, 0)
	add_child(_margin)
	_box = VBoxContainer.new()
	_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_box.add_theme_constant_override("separation", 2)
	_margin.add_child(_box)
	title_label = Label.new()
	title_label.theme_type_variation = "BannerLabel"
	title_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	title_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	title_label.text = title
	_box.add_child(title_label)
	for t in text_lines:
		add_line(str(t))
	_margin.minimum_size_changed.connect(_fit)
	toggled.connect(func(on: bool):
		if on:
			picked.emit(id))
	_fit()


## One more line under the title (secondary text, wrapping).
func add_line(text: String, style: String = "Note") -> Label:
	var l := Label.new()
	l.theme_type_variation = style
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.text = text
	_box.add_child(l)
	lines.append(l)
	return l


func set_picked(on: bool) -> void:
	set_pressed_no_signal(on)


func _notification(what: int) -> void:
	if what == NOTIFICATION_THEME_CHANGED or what == NOTIFICATION_RESIZED:
		_place()


## The labels sit inside the card's style margins; the card is as tall as they need.
func _place() -> void:
	var sb := get_theme_stylebox("normal")
	if sb == null or _margin == null:
		return
	_margin.add_theme_constant_override("margin_left", int(sb.content_margin_left))
	_margin.add_theme_constant_override("margin_right", int(sb.content_margin_right))
	_margin.add_theme_constant_override("margin_top", int(sb.content_margin_top))
	_margin.add_theme_constant_override("margin_bottom", int(sb.content_margin_bottom))


func _fit() -> void:
	if _margin == null:
		return
	var want := _margin.get_combined_minimum_size().y
	if absf(custom_minimum_size.y - want) > 0.5:
		custom_minimum_size.y = want
