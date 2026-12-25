class_name LooksPicker
extends HBoxContainer
## The looks picker (0.9.0 T5; docs/DESIGN_NOTES.md 9.4): a live paper doll on the left and,
## on the right, one row per part of a hero's looks (skin, hair colour, hair style, beard,
## mark, cloak, height) with a list to pick from, then Randomise and "Keep my looks". A
## self-contained Control: it changes no game state; it hands looks to whoever owns it,
## which puts them in the hero's choice (the creator, the play card, the lobby).
##
## API (T4 places it in the stepped creator; tests/test_looks.gd drives it):
##   var picker := LooksPicker.new()
##   picker.set_hero(species_id, class_id, color_index, hero_name)   # whose doll, which tones first
##   picker.set_looks(looks)          # shows them (unknown parts: the hero's defaults); remembered for "Keep my looks"
##   picker.get_looks() -> Dictionary # {skin, hair, hair_style, beard, mark, cloak, height}, every id known
##   picker.randomize_looks(rng := null)   # Randomise (a RandomNumberGenerator, or a fresh one)
##   picker.keep_looks()              # back to what set_looks() last gave
##   picker.set_ui_scale(scale)       # sizes follow the UI scale
##   signal looks_changed(looks)      # after any change by the player or the buttons
##   picker.preview                   # the doll (TextureRect, PREVIEW_PX a tile at scale 1)
##   picker.options[part]             # each part's OptionButton (metadata: the id)
## Colours show as swatches in the lists; skin lists the species' own tones first.

signal looks_changed(looks: Dictionary)

const PREVIEW_PX := 112.0
const PART_LABELS := {"skin": "Skin", "hair": "Hair colour", "hair_style": "Hair style", "beard": "Beard",
	"mark": "Mark", "cloak": "Cloak", "height": "Height"}
const SWATCH := 14

var preview: TextureRect
var description: Label
var options := {}             # part -> OptionButton
var randomize_button: Button
var keep_button: Button
var ui_scale := 1.0

var _looks: Dictionary = {}
var _kept: Dictionary = {}
var _species := "human"
var _class_id := "fighter"
var _color := 0
var _name := ""
var _syncing := false
var _rows: Array = []
var _labels: Array = []


func _init() -> void:
	add_theme_constant_override("separation", 14)
	var left := VBoxContainer.new()
	add_child(left)
	preview = HeroLooks.make_rect(PREVIEW_PX)
	left.add_child(preview)
	description = Label.new()
	description.theme_type_variation = "Note"
	description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	description.custom_minimum_size = Vector2(preview.custom_minimum_size.x, 0)
	left.add_child(description)
	var right := VBoxContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_child(right)
	var grid := GridContainer.new()
	grid.columns = 2
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.add_child(grid)
	for part in Looks.PARTS:
		var l := Label.new()
		l.text = PART_LABELS[part]
		grid.add_child(l)
		_labels.append(l)
		var o := OptionButton.new()
		o.fit_to_longest_item = false
		o.clip_text = true
		o.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		o.custom_minimum_size = Vector2(180, 0)
		o.item_selected.connect(func(_i): _on_pick(part))
		grid.add_child(o)
		options[part] = o
	var buttons := HBoxContainer.new()
	right.add_child(buttons)
	randomize_button = Button.new()
	randomize_button.text = "Randomise"
	randomize_button.tooltip_text = "New looks at random (only how your hero looks: never a number)."
	randomize_button.pressed.connect(func(): randomize_looks())
	buttons.add_child(randomize_button)
	keep_button = Button.new()
	keep_button.text = "Keep my looks"
	keep_button.tooltip_text = "Back to the looks you had when this opened."
	keep_button.pressed.connect(keep_looks)
	buttons.add_child(keep_button)
	_fill_lists()


## Whose doll this is: their species (its own skin tones are listed first, its doll's
## shape), class (the outfit), player colour index (the default cloak) and name (the
## default looks). Keeps the looks shown (a tone that is no longer offered first still counts).
func set_hero(species_id: String, class_id: String, color_index: int, hero_name: String = "") -> void:
	_species = species_id
	_class_id = class_id
	_color = color_index
	_name = hero_name
	_fill_lists()
	if _looks.is_empty():   # the first call: the hero's defaults
		_looks = Looks.default_for(_name, _species)
		_kept = _looks.duplicate()
	_sync()


func set_looks(looks: Variant) -> void:
	_looks = Looks.clamped(looks, _name, _species)
	_kept = _looks.duplicate()
	_sync()


func get_looks() -> Dictionary:
	if _looks.is_empty():
		return Looks.default_for(_name, _species)
	return _looks.duplicate()


func randomize_looks(rng: RandomNumberGenerator = null) -> void:
	if rng == null:
		rng = RandomNumberGenerator.new()
		rng.randomize()
	_looks = Looks.randomized(rng, _species)
	_sync()
	looks_changed.emit(get_looks())


func keep_looks() -> void:
	_looks = _kept.duplicate()
	_sync()
	looks_changed.emit(get_looks())


func set_ui_scale(s: float) -> void:
	ui_scale = s
	preview.custom_minimum_size = Vector2(PREVIEW_PX, PREVIEW_PX) * float(HeroLooks.CANVAS) / float(HeroLooks.SIZE) * s
	description.custom_minimum_size.x = preview.custom_minimum_size.x
	for part in options:
		options[part].custom_minimum_size.x = 180.0 * s
	_fill_lists()
	_sync()


## The hero the doll shows: the looks on this species, class and colour.
func hero_for_preview() -> Dictionary:
	return {"looks": _looks, "species": _species, "class_id": _class_id, "color": _color, "name": _name}


func _on_pick(part: String) -> void:
	if _syncing:
		return
	var o: OptionButton = options[part]
	if o.selected < 0:
		return
	_looks[part] = str(o.get_item_metadata(o.selected))
	_sync()
	looks_changed.emit(get_looks())


func _fill_lists() -> void:
	_syncing = true
	for part in Looks.PARTS:
		var o: OptionButton = options[part]
		o.clear()
		var own: Array = Looks.species_skin(_species) if part == "skin" else []
		var folk := str(GameData.species[_species].name) if GameData.species.has(_species) else ""
		for e in Looks.choices(part, _species):
			var name := str(e["name"])
			if e in own and folk != "":
				name += " (%s)" % folk
			if part == "cloak" and str(e["id"]) == Looks.PLAYER_CLOAK:
				o.add_icon_item(_swatch(Palette.hero(_color)), name)
			elif e.has("color"):
				o.add_icon_item(_swatch(Color.html(str(e["color"]))), name)
			else:
				o.add_item(name)
			o.set_item_metadata(o.item_count - 1, str(e["id"]))
	_syncing = false


func _swatch(c: Color) -> ImageTexture:
	var px := maxi(8, roundi(SWATCH * ui_scale))
	var img := Image.create_empty(px, px, false, Image.FORMAT_RGBA8)
	img.fill(Color(0.06, 0.04, 0.03))
	img.fill_rect(Rect2i(1, 1, px - 2, px - 2), c)
	return ImageTexture.create_from_image(img)


func _sync() -> void:
	if _looks.is_empty():
		return
	_syncing = true
	for part in Looks.PARTS:
		var o: OptionButton = options[part]
		var want := str(_looks.get(part, ""))
		var found := false
		for i in o.item_count:
			if str(o.get_item_metadata(i)) == want:
				o.select(i)
				found = true
		if not found and part == "skin" and Looks.has("skin", want):
			# another species' own tone (kept from before a species change): listed at the end
			var e := Looks.entry("skin", want)
			o.add_icon_item(_swatch(Color.html(str(e.get("color", "#a07e56")))), str(e["name"]))
			o.set_item_metadata(o.item_count - 1, want)
			o.select(o.item_count - 1)
	_syncing = false
	var h := hero_for_preview()
	preview.texture = HeroLooks.token(h)
	var sp: GameData.SpeciesSpec = GameData.species.get(_species)
	description.text = Looks.sentence(_looks, sp.name if sp else "")
