class_name Glyphs
extends RefCounted
## Button pictures: the key or pad button bound to an action, drawn as the device the player
## used last (the keyboard, or a pad: Xbox, PlayStation, Switch or Steam Deck, told apart by
## Input.get_joy_name()). Hints, the help line, the turn banner, the rebinding screen and any
## "press X" text use them (docs/INPUT.md "Button pictures").
##
## Pictures are found by file name first: game/art/ui/glyphs/<family>/<name>.png (Kenney Input
## Prompts, CC0, fetched by scripts/fetch-glyphs.py; docs/ASSETS.md). A missing file falls back
## to a glyph drawn here from a small pixel font (a key cap, a round face button, a shoulder pill,
## a D-pad, a stick), and where no picture can be made at all, to the button's name as text.
##
## Text with glyphs is written with tags: "{{end_turn}} ends your turn". rich() turns the tags
## into RichTextLabel BBCode images (and escapes everything else), plain() into words.

const DIR := "res://art/ui/glyphs/"
const FAMILIES := ["keyboard", "xbox", "playstation", "switch", "steamdeck"]
const PADS := ["xbox", "playstation", "switch", "steamdeck"]
const FAMILY_LABELS := {"keyboard": "Keyboard", "xbox": "Xbox", "playstation": "PlayStation",
	"switch": "Nintendo Switch", "steamdeck": "Steam Deck"}
## Settings > Controls > "Button pictures" ([controls] glyphs): auto follows the pad's name.
const OVERRIDES := [["auto", "Follow the pad you use"], ["xbox", "Xbox"], ["playstation", "PlayStation"],
	["switch", "Nintendo Switch"], ["steamdeck", "Steam Deck"]]

## Pad buttons by family, as each family prints them. Godot's buttons are by position (a is
## the bottom face button, b the right one), so a Switch's bottom button is its "B".
const PAD_LABELS := {
	"xbox": {"a": "A", "b": "B", "x": "X", "y": "Y", "back": "View", "start": "Menu", "left_shoulder": "LB",
		"right_shoulder": "RB", "left_trigger": "LT", "right_trigger": "RT", "left_stick": "LS", "right_stick": "RS", "guide": "Xbox"},
	"playstation": {"a": "Cross", "b": "Circle", "x": "Square", "y": "Triangle", "back": "Create", "start": "Options",
		"left_shoulder": "L1", "right_shoulder": "R1", "left_trigger": "L2", "right_trigger": "R2", "left_stick": "L3", "right_stick": "R3", "guide": "PS"},
	"switch": {"a": "B", "b": "A", "x": "Y", "y": "X", "back": "-", "start": "+", "left_shoulder": "L",
		"right_shoulder": "R", "left_trigger": "ZL", "right_trigger": "ZR", "left_stick": "LS", "right_stick": "RS", "guide": "Home"},
	"steamdeck": {"a": "A", "b": "B", "x": "X", "y": "Y", "back": "View", "start": "Menu", "left_shoulder": "L1",
		"right_shoulder": "R1", "left_trigger": "L2", "right_trigger": "R2", "left_stick": "L3", "right_stick": "R3", "guide": "Steam"},
}
const DPAD_WORDS := {"dpad_up": "D-pad up", "dpad_down": "D-pad down", "dpad_left": "D-pad left", "dpad_right": "D-pad right"}
## Short key names for pictures and words ("Escape" is "Esc" on most keyboards).
const KEY_SHORT := {"Escape": "Esc", "Kp Enter": "Enter", "Up": "↑", "Down": "↓", "Left": "←", "Right": "→",
	"Backspace": "Bksp", "Delete": "Del", "Shift": "Shift", "Ctrl": "Ctrl", "Alt": "Alt", "PageUp": "PgUp", "PageDown": "PgDn",
	"Minus": "-", "Equal": "="}

## The device used last: "keyboard" (keys and mouse) or a pad family.
static var device := "keyboard"
## The family of the last pad used (or the one Settings names), shown on the rebinding screen's
## pad column even while the keyboard is in use.
static var pad_family := "xbox"
static var override := "auto"
## Emits `changed` when the device or family changes, so text with pictures can be redrawn.
static var notifier := Notifier.new()
static var _cache := {}


class Notifier:
	extends RefCounted
	signal changed


## Reads [controls] glyphs.
static func apply(cfg: ConfigFile) -> void:
	var o := str(cfg.get_value("controls", "glyphs", "auto")) if cfg else "auto"
	override = o if PADS.has(o) else "auto"
	if override != "auto":
		_set_device(device if device == "keyboard" else override, override)
	else:
		for pad in Input.get_connected_joypads():
			pad_family = family_for_name(Input.get_joy_name(pad))
			break


static func overrides_index(id: String) -> int:
	for i in OVERRIDES.size():
		if OVERRIDES[i][0] == id:
			return i
	return 0


## "keyboard" or a pad family: what the pictures show now.
static func current() -> String:
	return device


## The pad family a controller's name belongs to (anything unknown reads as Xbox, which is
## also how Steam Input presents most pads).
static func family_for_name(joy_name: String) -> String:
	var n := joy_name.to_lower()
	if "steam deck" in n or "steamdeck" in n or "steam virtual" in n and "deck" in n:
		return "steamdeck"
	for word in ["playstation", "dualsense", "dualshock", "ps3", "ps4", "ps5", "sony", "wireless controller"]:
		if word in n:
			return "playstation"
	for word in ["nintendo", "switch", "joy-con", "joycon", "pro controller"]:
		if word in n:
			return "switch"
	return "xbox"


## Notes the device of an input event. Returns true when the pictures change.
static func note_event(event: InputEvent) -> bool:
	if event is InputEventKey and event.pressed:
		return _set_device("keyboard", pad_family)
	if event is InputEventMouseButton and event.pressed:
		return _set_device("keyboard", pad_family)
	if (event is InputEventJoypadButton and event.pressed) or (event is InputEventJoypadMotion and absf(event.axis_value) > 0.5):
		var fam := override if override != "auto" else family_for_name(Input.get_joy_name(event.device))
		return _set_device(fam, fam)
	return false


static func _set_device(dev: String, fam: String) -> bool:
	if dev == device and fam == pad_family:
		return false
	device = dev
	pad_family = fam
	notifier.changed.emit()
	return true


# --- bindings to names ------------------------------------------------------------------

static func is_pad_binding(binding: String) -> bool:
	return binding.begins_with("joy_")


## The binding of `action` this device shows: the first key on a keyboard, the first pad
## input on a pad; the other kind when the action has none of this kind (F5 on a pad).
static func binding_for(action: String, dev: String = "") -> String:
	var want_pad := (dev if dev != "" else device) != "keyboard"
	var other := ""
	for b in InputBindings.bindings.get(action, []):
		var s := str(b)
		if is_pad_binding(s) == want_pad:
			return s
		if other == "":
			other = s
	return other


## A binding as its device prints it: "Space", "Esc", "A", "Cross", "LB", "L2", "D-pad up",
## "left stick up". `family` is the pad family for pad bindings.
static func label(binding: String, family: String = "") -> String:
	var parts := binding.split(":", true, 1)
	if parts.size() != 2:
		return "?"
	var fam := family if PADS.has(family) else pad_family
	var value := parts[1].strip_edges()
	match parts[0]:
		"key":
			return KEY_SHORT.get(value, value)
		"joy_button":
			if DPAD_WORDS.has(value):
				return DPAD_WORDS[value]
			if value == "dpad":
				return "D-pad"
			return PAD_LABELS[fam].get(value, "button " + value)
		"joy_axis":
			if "trigger" in value:
				return PAD_LABELS[fam][value.left(-1)]
			if value.ends_with("_stick"):
				return value.replace("_", " ")
			return InputBindings.axis_name(value)
	return "?"


## The name of `action`'s button on the device in use ("Space" or "Cross"), "(unbound)" when none.
static func name_for(action: String) -> String:
	var b := binding_for(action)
	return "(unbound)" if b == "" else label(b, pad_family)


# --- tagged text ------------------------------------------------------------------------

static func tag(action: String) -> String:
	return "{{%s}}" % action


## Tagged text as words: each tag becomes the button's name on the device in use.
static func plain(text: String) -> String:
	var out := ""
	var rest := text
	while true:
		var i := rest.find("{{")
		var j := rest.find("}}", i + 2) if i >= 0 else -1
		if i < 0 or j < 0:
			return out + rest
		out += rest.left(i) + _plain_tag(rest.substr(i + 2, j - i - 2))
		rest = rest.substr(j + 2)
	return out


static func _plain_tag(action: String) -> String:
	if action == "move":
		if device != "keyboard":
			return "the D-pad or left stick"
		return " ".join(move_bindings().map(func(b): return label(str(b))))
	return name_for(action)


## Tagged text as RichTextLabel BBCode: tags become pictures `height` pixels tall (a
## button's name in bold where no picture can be made), the rest is escaped.
static func rich(text: String, height: int = 22) -> String:
	var out := ""
	var rest := text
	while true:
		var i := rest.find("{{")
		var j := rest.find("}}", i + 2) if i >= 0 else -1
		if i < 0 or j < 0:
			return out + rest.replace("[", "[lb]")
		out += rest.left(i).replace("[", "[lb]") + _rich_tag(rest.substr(i + 2, j - i - 2), height)
		rest = rest.substr(j + 2)
	return out


static func _rich_tag(action: String, height: int) -> String:
	if action == "move":
		var keys: Array[String] = []
		for b in move_bindings():
			keys.append(binding_bbcode(b, "keyboard" if not is_pad_binding(b) else pad_family, height))
		return " ".join(keys)
	var b := binding_for(action)
	if b == "":
		return "[b](unbound)[/b]"
	return binding_bbcode(b, "keyboard" if not is_pad_binding(b) else pad_family, height)


## One binding as an inline picture (or its name in bold).
static func binding_bbcode(binding: String, family: String, height: int = 22) -> String:
	var tex := texture(binding, family, height)
	if tex == null:
		return "[b]%s[/b]" % label(binding, family).replace("[", "[lb]")
	var w := roundi(float(tex.get_width()) * height / maxf(1.0, tex.get_height()))
	return "[img=%dx%d]%s[/img]" % [w, height, tex.resource_path]


## How many pixels wide rich() text is on one line, for labels that size to their text.
static func measure(text: String, font: Font, font_size: int, height: int = 22) -> float:
	var w := font.get_string_size(_strip_tags(text), HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	var rest := text
	while true:
		var i := rest.find("{{")
		var j := rest.find("}}", i + 2) if i >= 0 else -1
		if i < 0 or j < 0:
			break
		var action := rest.substr(i + 2, j - i - 2)
		var list: Array = move_bindings() if action == "move" else [binding_for(action)]
		for b in list:
			var tex := texture(str(b), pad_family, height)
			w += (tex.get_width() * float(height) / maxf(1.0, tex.get_height())) if tex else font.get_string_size(label(str(b)), HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
		w += font.get_string_size(" ", HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x * (list.size() - 1)
		rest = rest.substr(j + 2)
	return ceilf(w) + 2.0


## The pictures that stand for "move": W A S D on a keyboard, the D-pad and left stick on a pad.
static func move_bindings() -> Array:
	if device == "keyboard":
		var out := []
		for a in ["move_up", "move_left", "move_down", "move_right"]:
			out.append(binding_for(a, "keyboard"))
		return out
	return ["joy_button:dpad", "joy_axis:left_stick"]


static func _strip_tags(text: String) -> String:
	var out := ""
	var rest := text
	while true:
		var i := rest.find("{{")
		var j := rest.find("}}", i + 2) if i >= 0 else -1
		if i < 0 or j < 0:
			return out + rest
		out += rest.left(i)
		rest = rest.substr(j + 2)
	return out


# --- pictures -------------------------------------------------------------------------

## The file name (without .png) of a binding's picture: "key_space", "a", "lb", "rt",
## "dpad_up", "lstick_up", "rstick_click".
static func file_name(binding: String) -> String:
	var parts := binding.split(":", true, 1)
	if parts.size() != 2:
		return ""
	var value := parts[1].strip_edges()
	match parts[0]:
		"key":
			return "key_" + value.to_lower().replace(" ", "_")
		"joy_button":
			var short := {"left_shoulder": "lb", "right_shoulder": "rb", "left_stick": "lstick_click", "right_stick": "rstick_click"}
			return short.get(value, value)
		"joy_axis":
			if value.begins_with("left_trigger"):
				return "lt"
			if value.begins_with("right_trigger"):
				return "rt"
			if value.ends_with("_stick"):
				return "lstick" if value.begins_with("left") else "rstick"
			var stick := "lstick_" if value.begins_with("left") else "rstick_"
			return stick + {"x-": "left", "x+": "right", "y-": "up", "y+": "down"}.get(value.right(2), "")
	return ""


## The picture of a binding: the file in game/art/ui/glyphs/<family>/ if there is one, else a
## drawn one `height` pixels tall (whole multiples of its pixel art, so it stays crisp).
## null for a binding that can't be read.
static func texture(binding: String, family: String, height: int = 22) -> Texture2D:
	var name := file_name(binding)
	if name == "":
		return null
	var fam := "keyboard" if not is_pad_binding(binding) else (family if PADS.has(family) else pad_family)
	var path := "%s%s/%s.png" % [DIR, fam, name]
	if ResourceLoader.exists(path):
		return load(path)
	var scale := maxi(1, roundi(height / float(BASE_H)))
	var key := "res://__glyphs/%s/%s@%d.tex" % [fam, name, scale]
	if _cache.has(key):
		return _cache[key]
	var img := draw(binding, fam)
	if img == null:
		return null
	img.resize(img.get_width() * scale, img.get_height() * scale, Image.INTERPOLATE_NEAREST)
	var tex := ImageTexture.create_from_image(img)
	tex.take_over_path(key)   # so RichTextLabel's [img] finds it by this path
	_cache[key] = tex
	return tex


## True when a real picture file (not a drawn stand-in) exists for this binding.
static func has_file(binding: String, family: String) -> bool:
	var fam := "keyboard" if not is_pad_binding(binding) else family
	return ResourceLoader.exists("%s%s/%s.png" % [DIR, fam, file_name(binding)])


# --- drawn glyphs (stand-ins until the Kenney files are fetched) -----------------------

const BASE_H := 13   # pixel rows of a drawn glyph
const INK := Color("1a1410")
const CAP := Color("e8dcc0")
const CAP_SHADE := Color("a8946e")
const PAD := Color("2b2520")
const PAD_EDGE := Color("8a7a5c")
const PAD_INK := Color("f3ead6")
const FACE_TINTS := {   # the face buttons' own letter colours, as printed on the pads
	"xbox": {"a": Color("6fd08c"), "b": Color("f07a6a"), "x": Color("6fb0f0"), "y": Color("f0d860")},
	"playstation": {"a": Color("8fb6f0"), "b": Color("f0868a"), "x": Color("e8a0d0"), "y": Color("7fd8b8")},
}

## A drawn glyph as a small Image (BASE_H rows), or null.
static func draw(binding: String, family: String) -> Image:
	var parts := binding.split(":", true, 1)
	if parts.size() != 2:
		return null
	var value := parts[1].strip_edges()
	if parts[0] == "key":
		return _keycap(_glyph_text(KEY_SHORT.get(value, value)))
	if family == "keyboard" or not PADS.has(family):
		family = "xbox"
	if parts[0] == "joy_button":
		if value in ["a", "b", "x", "y"]:
			return _face(family, value)
		if DPAD_WORDS.has(value) or value == "dpad":
			return _dpad(value.trim_prefix("dpad").trim_prefix("_"))
		if value in ["left_stick", "right_stick"]:
			return _stick("L" if value == "left_stick" else "R", "click")
		return _pill(_glyph_text(PAD_LABELS[family].get(value, value)), false)
	if parts[0] == "joy_axis":
		if "trigger" in value:
			return _pill(_glyph_text(PAD_LABELS[family][value.left(-1)]), true)
		var way: String = "" if value.ends_with("_stick") else {"x-": "left", "x+": "right", "y-": "up", "y+": "down"}.get(value.right(2), "")
		return _stick("L" if value.begins_with("left") else "R", way)
	return null


## Upper case, with words the pixel font has no room for shortened.
static func _glyph_text(t: String) -> String:
	var short := {"Options": "OPTIONS", "Create": "CREATE", "Space": "SPACE", "Enter": "ENTER", "View": "VIEW", "Menu": "MENU",
		"Shift": "SHIFT", "Bksp": "BKSP", "Steam": "STM", "Home": "HOME", "Xbox": "XBOX"}
	return short.get(t, t).to_upper()


static func _keycap(text: String) -> Image:
	var tw := _text_width(text)
	var w := maxi(BASE_H, tw + 6)
	var img := Image.create(w, BASE_H, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	for y in BASE_H:
		for x in w:
			var corner := (x == 0 or x == w - 1) and (y == 0 or y == BASE_H - 1)
			if corner:
				continue
			var edge := x == 0 or x == w - 1 or y == 0 or y == BASE_H - 1
			img.set_pixel(x, y, INK if edge else (CAP_SHADE if y >= BASE_H - 3 else CAP))
	_text(img, text, (w - tw) / 2, 2, INK)
	return img


static func _pill(text: String, trigger: bool) -> Image:
	var tw := _text_width(text)
	var w := maxi(BASE_H + 2, tw + 7)
	var img := Image.create(w, BASE_H, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	for y in BASE_H:
		for x in w:
			# shoulders: round ends; triggers: round top, square bottom
			var r := 3.5
			var cx := clampf(x + 0.5, r, w - r)
			var cy := clampf(y + 0.5, r, BASE_H - r) if not trigger or y < BASE_H / 2 else y + 0.5
			var d := Vector2(x + 0.5 - cx, y + 0.5 - cy).length()
			if d > r:
				continue
			img.set_pixel(x, y, PAD_EDGE if d > r - 1.0 or x == 0 or x == w - 1 or y == 0 or y == BASE_H - 1 else PAD)
	_text(img, text, (w - tw) / 2, 3, PAD_INK)
	return img


static func _circle(img: Image, ink_edge: Color, fill: Color) -> void:
	var c := (BASE_H - 1) / 2.0
	for y in BASE_H:
		for x in BASE_H:
			var d := Vector2(x - c, y - c).length()
			if d <= c + 0.3:
				img.set_pixel(x, y, ink_edge if d > c - 0.9 else fill)


static func _face(family: String, button: String) -> Image:
	var img := Image.create(BASE_H, BASE_H, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	_circle(img, PAD_EDGE, PAD)
	var tint: Color = FACE_TINTS.get(family, {}).get(button, PAD_INK)
	if family == "playstation":
		var shapes := {"a": "cross", "b": "circle", "x": "square", "y": "triangle"}
		_text(img, "<%s>" % shapes[button], 3, 3, tint)
	else:
		var letter: String = PAD_LABELS[family][button]
		_text(img, letter, (BASE_H - _text_width(letter)) / 2, 3, tint)
	return img


static func _dpad(way: String) -> Image:
	var img := Image.create(BASE_H, BASE_H, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	for y in BASE_H:
		for x in BASE_H:
			var arm := (x >= 4 and x <= 8) or (y >= 4 and y <= 8)
			if not arm:
				continue
			var edge := x == 0 or y == 0 or x == BASE_H - 1 or y == BASE_H - 1 or ((x == 4 or x == 8) and (y < 4 or y > 8)) or ((y == 4 or y == 8) and (x < 4 or x > 8))
			var lit := (way == "up" and y < 4) or (way == "down" and y > 8) or (way == "left" and x < 4) or (way == "right" and x > 8) or way == ""
			img.set_pixel(x, y, PAD_EDGE if edge else (Palette.YELLOW if lit and way != "" else (CAP if lit else PAD)))
	return img


static func _stick(side: String, way: String) -> Image:
	var img := Image.create(BASE_H, BASE_H, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	_circle(img, PAD_EDGE, PAD)
	_text(img, side, (BASE_H - _text_width(side)) / 2, 3, PAD_INK)
	var marks := {"up": [Vector2i(6, 1), Vector2i(5, 2), Vector2i(6, 2), Vector2i(7, 2)],
		"down": [Vector2i(6, 11), Vector2i(5, 10), Vector2i(6, 10), Vector2i(7, 10)],
		"left": [Vector2i(1, 6), Vector2i(2, 5), Vector2i(2, 6), Vector2i(2, 7)],
		"right": [Vector2i(11, 6), Vector2i(10, 5), Vector2i(10, 6), Vector2i(10, 7)]}
	if marks.has(way):
		for p in marks[way]:
			img.set_pixelv(p, Palette.YELLOW)
	elif way == "click":
		for p in [Vector2i(1, 6), Vector2i(11, 6), Vector2i(6, 1), Vector2i(6, 11)]:
			img.set_pixelv(p, Palette.YELLOW)
	return img


# --- a 5x7 pixel font (upper case, digits, a few signs and the four face shapes) --------

const FONT := {
	"A": ["01110", "10001", "10001", "11111", "10001", "10001", "10001"],
	"B": ["11110", "10001", "10001", "11110", "10001", "10001", "11110"],
	"C": ["01110", "10001", "10000", "10000", "10000", "10001", "01110"],
	"D": ["11110", "10001", "10001", "10001", "10001", "10001", "11110"],
	"E": ["11111", "10000", "10000", "11110", "10000", "10000", "11111"],
	"F": ["11111", "10000", "10000", "11110", "10000", "10000", "10000"],
	"G": ["01110", "10001", "10000", "10111", "10001", "10001", "01111"],
	"H": ["10001", "10001", "10001", "11111", "10001", "10001", "10001"],
	"I": ["01110", "00100", "00100", "00100", "00100", "00100", "01110"],
	"J": ["00111", "00010", "00010", "00010", "00010", "10010", "01100"],
	"K": ["10001", "10010", "10100", "11000", "10100", "10010", "10001"],
	"L": ["10000", "10000", "10000", "10000", "10000", "10000", "11111"],
	"M": ["10001", "11011", "10101", "10101", "10001", "10001", "10001"],
	"N": ["10001", "10001", "11001", "10101", "10011", "10001", "10001"],
	"O": ["01110", "10001", "10001", "10001", "10001", "10001", "01110"],
	"P": ["11110", "10001", "10001", "11110", "10000", "10000", "10000"],
	"Q": ["01110", "10001", "10001", "10001", "10101", "10010", "01101"],
	"R": ["11110", "10001", "10001", "11110", "10100", "10010", "10001"],
	"S": ["01111", "10000", "10000", "01110", "00001", "00001", "11110"],
	"T": ["11111", "00100", "00100", "00100", "00100", "00100", "00100"],
	"U": ["10001", "10001", "10001", "10001", "10001", "10001", "01110"],
	"V": ["10001", "10001", "10001", "10001", "10001", "01010", "00100"],
	"W": ["10001", "10001", "10001", "10101", "10101", "10101", "01010"],
	"X": ["10001", "10001", "01010", "00100", "01010", "10001", "10001"],
	"Y": ["10001", "10001", "01010", "00100", "00100", "00100", "00100"],
	"Z": ["11111", "00001", "00010", "00100", "01000", "10000", "11111"],
	"0": ["01110", "10001", "10011", "10101", "11001", "10001", "01110"],
	"1": ["00100", "01100", "00100", "00100", "00100", "00100", "01110"],
	"2": ["01110", "10001", "00001", "00010", "00100", "01000", "11111"],
	"3": ["11111", "00010", "00100", "00010", "00001", "10001", "01110"],
	"4": ["00010", "00110", "01010", "10010", "11111", "00010", "00010"],
	"5": ["11111", "10000", "11110", "00001", "00001", "10001", "01110"],
	"6": ["00110", "01000", "10000", "11110", "10001", "10001", "01110"],
	"7": ["11111", "00001", "00010", "00100", "01000", "01000", "01000"],
	"8": ["01110", "10001", "10001", "01110", "10001", "10001", "01110"],
	"9": ["01110", "10001", "10001", "01111", "00001", "00010", "01100"],
	"+": ["00000", "00100", "00100", "11111", "00100", "00100", "00000"],
	"-": ["00000", "00000", "00000", "11111", "00000", "00000", "00000"],
	"=": ["00000", "00000", "11111", "00000", "11111", "00000", "00000"],
	".": ["00000", "00000", "00000", "00000", "00000", "01100", "01100"],
	",": ["00000", "00000", "00000", "00000", "01100", "00100", "01000"],
	"/": ["00001", "00010", "00010", "00100", "01000", "01000", "10000"],
	";": ["00000", "01100", "01100", "00000", "01100", "00100", "01000"],
	"'": ["00100", "00100", "01000", "00000", "00000", "00000", "00000"],
	"[": ["01110", "01000", "01000", "01000", "01000", "01000", "01110"],
	"]": ["01110", "00010", "00010", "00010", "00010", "00010", "01110"],
	"`": ["01000", "00100", "00000", "00000", "00000", "00000", "00000"],
	"\\": ["10000", "01000", "01000", "00100", "00010", "00010", "00001"],
	"*": ["00000", "10101", "01110", "11111", "01110", "10101", "00000"],
	"↑": ["00100", "01110", "10101", "00100", "00100", "00100", "00100"],
	"↓": ["00100", "00100", "00100", "00100", "10101", "01110", "00100"],
	"←": ["00000", "00100", "01000", "11111", "01000", "00100", "00000"],
	"→": ["00000", "00100", "00010", "11111", "00010", "00100", "00000"],
	"<cross>": ["1000001", "0100010", "0010100", "0001000", "0010100", "0100010", "1000001"],
	"<circle>": ["0011100", "0100010", "1000001", "1000001", "1000001", "0100010", "0011100"],
	"<square>": ["1111111", "1000001", "1000001", "1000001", "1000001", "1000001", "1111111"],
	"<triangle>": ["0001000", "0001000", "0010100", "0010100", "0100010", "0100010", "1111111"],
}


## Splits text into font symbols ("<cross>" is one).
static func _symbols(text: String) -> Array[String]:
	var out: Array[String] = []
	var i := 0
	while i < text.length():
		if text[i] == "<" and text.find(">", i) > i:
			var j := text.find(">", i)
			out.append(text.substr(i, j - i + 1))
			i = j + 1
		else:
			out.append(text[i])
			i += 1
	return out


static func _text_width(text: String) -> int:
	var w := 0
	for s in _symbols(text):
		w += (FONT[s][0].length() if FONT.has(s) else 3) + 1
	return maxi(0, w - 1)


static func _text(img: Image, text: String, x0: int, y0: int, color: Color) -> void:
	var x := x0
	for s in _symbols(text):
		if not FONT.has(s):
			x += 4   # a space, or a sign the font lacks
			continue
		var rows: Array = FONT[s]
		for y in rows.size():
			var row: String = rows[y]
			for dx in row.length():
				if row[dx] == "1" and x + dx >= 0 and x + dx < img.get_width() and y0 + y < img.get_height():
					img.set_pixel(x + dx, y0 + y, color)
		x += rows[0].length() + 1


# --- the help line ----------------------------------------------------------------------

## The keys as one line of tagged text: only what you can do now. The HUD showed it until
## 0.9.0 (the action bar took its place); kept for plain-text readers. `ctx`: in_game, combat, game_over, ranged (the acting hero can shoot or cast),
## heroes (how many this player controls). An empty ctx lists everything.
static func help_line(ctx: Dictionary) -> String:
	var all: bool = not ctx.get("in_game", false)
	var combat: bool = ctx.get("combat", false)
	var pairs: Array[String] = []
	var add := func(t: String, what: String): pairs.append(t + "\u00a0" + what.replace(" ", "\u00a0"))
	if ctx.get("game_over", false):
		add.call(tag("restart"), "new delve")
		add.call(tag("pause"), "menu")
		return "   ".join(pairs)
	add.call(tag("move"), "move or attack")
	if all or ctx.get("ranged", false):
		add.call(tag("fire"), "shoot/cast")
	if all or ctx.get("spells", false):   # 0.8.0: the spell bar's keys, or the pad's wheel
		add.call(tag("spell_1") + "\u2060-\u2060" + tag("spell_9") if device == "keyboard" else tag("spell_menu"), "spells")   # no line break inside "1-9"
	if all or combat:
		add.call(tag("examine"), "look")
	add.call(tag("class_action") + " " + tag("class_action_2"), "class")
	if all or ctx.get("third", false):
		add.call(tag("class_action_3"), "preserve life")
	if all or combat:
		add.call(tag("disengage"), "disengage")
		add.call(tag("help_action") + " " + tag("shove"), "help/shove")
		add.call(tag("end_turn"), "end turn")
	if all or int(ctx.get("heroes", 1)) > 1:
		add.call(tag("switch_hero"), "hero")
	add.call(tag("use_item"), "potion")
	if all or ctx.get("gear", false):
		add.call(tag("use_gear"), "use/throw")   # 0.11.0 T2
	if all or not combat:
		add.call(tag("rest"), "short rest")
		add.call(tag("search"), "search")
	add.call(tag("sheet"), "sheet")
	if all or not combat:
		add.call(tag("talk"), "talk")
	add.call(tag("pause"), "menu")
	return "   ".join(pairs)
