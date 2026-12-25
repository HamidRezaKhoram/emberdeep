class_name UiTheme
extends RefCounted
## The one Theme every menu and HUD control uses, built in code so the player's UI
## scale (settings [ui] scale) can rebuild it live. "A storybook at a table": dark wood
## panels, parchment ink, candle-coloured highlights and focus rings
## (docs/DESIGN_NOTES.md, UI). Screens ask for a look by type variation, e.g.
## `label.theme_type_variation = "Heading"`, never by colour overrides of their own.
##
## Fonts: IM FELL English (SIL Open Font License, game/ui/fonts/OFL.txt; CREDITS.md)
## for titles, headings and the GM's narration; Godot's default font for everything
## that must stay readable at small sizes. A missing font file falls back to the default.

const HEADING_FONT := "res://ui/fonts/IMFeENsc28P.ttf"   # small caps: titles, headings
const STORY_FONT := "res://ui/fonts/IMFeENrm28P.ttf"     # roman: taglines
const STORY_ITALIC_FONT := "res://ui/fonts/IMFeENit28P.ttf"  # italic: GM narration

const INK := Color("efe3c8")          # parchment text
const MUTED := Color("b3a68c")        # notes, hints of hints
const CANDLE := Color("f0c070")       # highlights, focus, headings
const EMBER := Color("d9743a")        # combat accents
const BLOOD := Color("b5443a")        # blood accents (HP bars use Palette.HP)
const WOOD := Color("1d1712")         # panels
const WOOD_LIGHT := Color("3a2c20")   # buttons, fields
const WOOD_HOVER := Color("4c3a28")
const EDGE := Color("6b5235")         # panel borders
const DIM := Color(0.04, 0.03, 0.02, 0.72)   # behind menus that open over the game

# Base sizes at UI scale 1.0 (the game's 1280x720 canvas; larger windows scale it up).
const FONT := 16
const SMALL := 13
const HEADING := 24
const TITLE := 72
const BANNER := 20

static var _fonts: Dictionary = {}


## A font from game/ui/fonts, or Godot's default font if the file is missing.
static func font(path: String) -> Font:
	if not _fonts.has(path):
		_fonts[path] = load(path) if ResourceLoader.exists(path) else ThemeDB.fallback_font
	return _fonts[path]


static func px(base: float, s: float) -> int:
	return maxi(1, roundi(base * s))


static func box(bg: Color, border: Color = Color.TRANSPARENT, width: int = 0, radius: int = 4, margin: int = 6) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(width)
	sb.set_corner_radius_all(radius)
	sb.set_content_margin_all(margin)
	sb.anti_aliasing = true
	return sb


## The theme at UI scale `s` (0.75 to 2.0).
static func build(s: float) -> Theme:
	var t := Theme.new()
	t.default_font_size = px(FONT, s)
	var m := px(6, s)
	var r := px(4, s)
	var b := maxi(1, px(1, s))

	# panels: dark wood with a brass edge; "Card" is a lighter panel inside a panel
	t.set_stylebox("panel", "PanelContainer", box(Color(WOOD, 0.94), EDGE, b, px(6, s), px(14, s)))
	t.set_stylebox("panel", "Panel", box(Color(WOOD, 0.94), EDGE, b, px(6, s), px(14, s)))
	t.set_type_variation("Card", "PanelContainer")
	t.set_stylebox("panel", "Card", box(Color("2a211a"), Color(EDGE, 0.7), b, px(6, s), px(12, s)))
	t.set_type_variation("Banner", "PanelContainer")
	t.set_stylebox("panel", "Banner", box(Color(WOOD, 0.88), Color(CANDLE, 0.55), b, px(8, s), px(10, s)))
	t.set_type_variation("CombatBanner", "PanelContainer")
	t.set_stylebox("panel", "CombatBanner", box(Color("2b1310", 0.92), EMBER, maxi(2, px(2, s)), px(8, s), px(10, s)))
	t.set_type_variation("HintPanel", "PanelContainer")
	t.set_stylebox("panel", "HintPanel", box(Color("2a211a", 0.95), CANDLE, b, px(8, s), px(12, s)))
	t.set_type_variation("Bare", "PanelContainer")
	t.set_stylebox("panel", "Bare", StyleBoxEmpty.new())

	# text
	t.set_color("font_color", "Label", INK)
	t.set_type_variation("Title", "Label")
	t.set_font("font", "Title", font(HEADING_FONT))
	t.set_font_size("font_size", "Title", px(TITLE, s))
	t.set_color("font_color", "Title", CANDLE)
	t.set_color("font_shadow_color", "Title", Color(0, 0, 0, 0.7))
	t.set_constant("shadow_offset_x", "Title", px(2, s))
	t.set_constant("shadow_offset_y", "Title", px(3, s))
	t.set_type_variation("TitleSmall", "Title")
	t.set_font_size("font_size", "TitleSmall", px(44, s))
	t.set_type_variation("Tagline", "Label")
	t.set_font("font", "Tagline", font(STORY_FONT))
	t.set_font_size("font_size", "Tagline", px(22, s))
	t.set_color("font_color", "Tagline", MUTED)
	t.set_type_variation("Heading", "Label")
	t.set_font("font", "Heading", font(HEADING_FONT))
	t.set_font_size("font_size", "Heading", px(HEADING, s))
	t.set_color("font_color", "Heading", CANDLE)
	t.set_type_variation("Subheading", "Label")
	t.set_font("font", "Subheading", font(HEADING_FONT))
	t.set_font_size("font_size", "Subheading", px(19, s))
	t.set_color("font_color", "Subheading", Color(CANDLE, 0.85))
	t.set_type_variation("Note", "Label")
	t.set_font_size("font_size", "Note", px(SMALL, s))
	t.set_color("font_color", "Note", MUTED)
	t.set_type_variation("BannerLabel", "Label")
	t.set_font("font", "BannerLabel", font(HEADING_FONT))
	t.set_font_size("font_size", "BannerLabel", px(BANNER, s))
	t.set_color("font_color", "BannerLabel", INK)
	t.set_type_variation("Status", "Label")
	t.set_font_size("font_size", "Status", px(14, s))
	t.set_color("font_color", "Status", Color("e8b27a"))
	t.set_color("default_color", "RichTextLabel", INK)
	# rich text with button pictures (Glyphs): the help line as a note, the turn banner
	t.set_type_variation("NoteRich", "RichTextLabel")
	t.set_font_size("normal_font_size", "NoteRich", px(SMALL, s))
	t.set_font_size("bold_font_size", "NoteRich", px(SMALL, s))
	t.set_color("default_color", "NoteRich", MUTED)
	t.set_type_variation("BannerRich", "RichTextLabel")
	t.set_font("normal_font", "BannerRich", font(HEADING_FONT))
	t.set_font_size("normal_font_size", "BannerRich", px(BANNER, s))
	t.set_font_size("bold_font_size", "BannerRich", px(BANNER, s))
	t.set_color("default_color", "BannerRich", INK)
	t.set_font("italics_font", "RichTextLabel", font(STORY_ITALIC_FONT))
	t.set_font_size("italics_font_size", "RichTextLabel", px(FONT + 2, s))
	t.set_font_size("normal_font_size", "RichTextLabel", px(FONT, s))
	t.set_font_size("bold_font_size", "RichTextLabel", px(FONT, s))
	t.set_stylebox("focus", "RichTextLabel", StyleBoxEmpty.new())
	t.set_stylebox("normal", "RichTextLabel", StyleBoxEmpty.new())

	# buttons (also OptionButton, which falls back to Button): a candle ring when focused,
	# so keyboard and controller players always see where they are
	var focus := box(Color.TRANSPARENT, CANDLE, maxi(2, px(2, s)), r, m)
	focus.draw_center = false
	focus.set_expand_margin_all(px(2, s))
	var button := box(WOOD_LIGHT, EDGE, b, r, m)
	button.content_margin_left = px(14, s)
	button.content_margin_right = px(14, s)
	var hover := button.duplicate()
	hover.bg_color = WOOD_HOVER
	hover.border_color = Color(CANDLE, 0.6)
	var pressed := button.duplicate()
	pressed.bg_color = Color("5e472f")
	var disabled := button.duplicate()
	disabled.bg_color = Color("2a221b")
	disabled.border_color = Color(EDGE, 0.4)
	for type in ["Button", "OptionButton", "MenuButton"]:
		t.set_stylebox("normal", type, button)
		t.set_stylebox("hover", type, hover)
		t.set_stylebox("pressed", type, pressed)
		t.set_stylebox("hover_pressed", type, pressed)
		t.set_stylebox("disabled", type, disabled)
		t.set_stylebox("focus", type, focus)
		t.set_color("font_color", type, INK)
		t.set_color("font_hover_color", type, Color("fff2d6"))
		t.set_color("font_focus_color", type, Color("fff2d6"))
		t.set_color("font_pressed_color", type, CANDLE)
		t.set_color("font_hover_pressed_color", type, CANDLE)
		t.set_color("font_disabled_color", type, Color("7a705f"))
	t.set_type_variation("Primary", "Button")
	var primary := button.duplicate()
	primary.bg_color = Color("6a3d1c")
	primary.border_color = CANDLE
	var primary_hover := primary.duplicate()
	primary_hover.bg_color = Color("7f4a22")
	t.set_stylebox("normal", "Primary", primary)
	t.set_stylebox("hover", "Primary", primary_hover)
	t.set_type_variation("Small", "Button")
	t.set_font_size("font_size", "Small", px(SMALL, s))
	var small := box(Color(WOOD_LIGHT, 0.8), Color(EDGE, 0.6), b, r, px(3, s))
	t.set_stylebox("normal", "Small", small)
	# check boxes keep their tick icons, with the same focus ring
	for type in ["CheckBox", "CheckButton"]:
		t.set_stylebox("normal", type, StyleBoxEmpty.new())
		t.set_stylebox("hover", type, StyleBoxEmpty.new())
		t.set_stylebox("pressed", type, StyleBoxEmpty.new())
		t.set_stylebox("hover_pressed", type, StyleBoxEmpty.new())
		t.set_stylebox("focus", type, focus)
		t.set_color("font_color", type, INK)
		t.set_color("font_hover_color", type, Color("fff2d6"))
		t.set_color("font_focus_color", type, Color("fff2d6"))
		t.set_color("font_pressed_color", type, INK)
	# Godot's own tick boxes are dark grey: invisible on these panels. Ours read on wood.
	t.set_icon("unchecked", "CheckBox", check_icon(px(18, s), false))
	t.set_icon("checked", "CheckBox", check_icon(px(18, s), true))

	# fields
	var field := box(Color("15110d"), EDGE, b, r, m)
	var field_focus := field.duplicate()
	field_focus.border_color = CANDLE
	field_focus.set_border_width_all(maxi(2, px(2, s)))
	for type in ["LineEdit", "SpinBox"]:
		t.set_stylebox("normal", type, field)
		t.set_stylebox("focus", type, field_focus)
		t.set_stylebox("read_only", type, field)
		t.set_color("font_color", type, INK)
		t.set_color("font_placeholder_color", type, Color(MUTED, 0.7))
		t.set_color("caret_color", type, CANDLE)
	t.set_stylebox("panel", "ItemList", field)
	t.set_stylebox("focus", "ItemList", focus)
	t.set_stylebox("selected", "ItemList", box(WOOD_HOVER, Color.TRANSPARENT, 0, r, m))
	t.set_stylebox("selected_focus", "ItemList", box(WOOD_HOVER, CANDLE, b, r, m))
	t.set_stylebox("cursor", "ItemList", focus)
	t.set_stylebox("cursor_unfocused", "ItemList", StyleBoxEmpty.new())
	t.set_color("font_color", "ItemList", INK)
	t.set_color("font_selected_color", "ItemList", CANDLE)
	t.set_constant("v_separation", "ItemList", px(6, s))

	# menus that pop up from option buttons
	t.set_stylebox("panel", "PopupMenu", box(Color("221a14"), EDGE, b, r, px(4, s)))
	t.set_stylebox("hover", "PopupMenu", box(WOOD_HOVER, CANDLE, b, r, px(4, s)))
	t.set_color("font_color", "PopupMenu", INK)
	t.set_color("font_hover_color", "PopupMenu", Color("fff2d6"))
	t.set_constant("v_separation", "PopupMenu", px(6, s))
	t.set_stylebox("panel", "TooltipPanel", box(Color("221a14"), EDGE, b, r, px(6, s)))
	t.set_color("font_color", "TooltipLabel", INK)
	t.set_font_size("font_size", "TooltipLabel", px(SMALL, s))

	# sliders and bars
	var track := box(Color("15110d"), EDGE, b, px(3, s), 0)
	track.content_margin_top = px(3, s)
	track.content_margin_bottom = px(3, s)
	var filled := box(Color("8a5a2b"), Color.TRANSPARENT, 0, px(3, s), 0)
	filled.content_margin_top = px(3, s)
	filled.content_margin_bottom = px(3, s)
	var filled_focus := box(CANDLE, Color.TRANSPARENT, 0, px(3, s), 0)
	filled_focus.content_margin_top = px(3, s)
	filled_focus.content_margin_bottom = px(3, s)
	t.set_stylebox("slider", "HSlider", track)
	t.set_stylebox("grabber_area", "HSlider", filled)
	t.set_stylebox("grabber_area_highlight", "HSlider", filled_focus)
	var slider_focus := focus.duplicate()
	slider_focus.set_expand_margin_all(px(4, s))
	t.set_stylebox("focus", "HSlider", slider_focus)
	t.set_stylebox("background", "ProgressBar", box(Color("15110d"), Color(EDGE, 0.8), b, px(3, s), 0))
	t.set_stylebox("fill", "ProgressBar", box(Palette.HP, Color.TRANSPARENT, 0, px(3, s), 0))   # Palette: one place for meaning
	t.set_color("font_color", "ProgressBar", INK)
	t.set_font_size("font_size", "ProgressBar", px(11, s))

	# spacing
	for type in ["VBoxContainer", "HBoxContainer"]:
		t.set_constant("separation", type, px(8, s))
	t.set_constant("h_separation", "HFlowContainer", px(16, s))
	t.set_constant("v_separation", "HFlowContainer", px(16, s))
	t.set_constant("h_separation", "GridContainer", px(12, s))
	t.set_constant("v_separation", "GridContainer", px(6, s))
	for side in ["margin_left", "margin_right", "margin_top", "margin_bottom"]:
		t.set_constant(side, "MarginContainer", px(24, s))
	var line := StyleBoxLine.new()
	line.color = Color(EDGE, 0.7)
	line.thickness = maxi(1, px(1, s))
	t.set_stylebox("separator", "HSeparator", line)
	t.set_constant("separation", "HSeparator", px(10, s))
	return t


## A soft candle-lit vignette for full-screen backgrounds.
## A tick box `n` pixels square: a parchment-edged box, filled with candle light and a
## dark tick when `checked`. Drawn in code (no art file needed).
static func check_icon(n: int, checked: bool) -> ImageTexture:
	n = maxi(n, 8)
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var w := maxi(1, roundi(n / 9.0))   # border width
	for y in n:
		for x in n:
			var edge := x < w or y < w or x >= n - w or y >= n - w
			if edge:
				img.set_pixel(x, y, CANDLE if checked else MUTED)
			elif checked:
				img.set_pixel(x, y, CANDLE)
			else:
				img.set_pixel(x, y, Color(WOOD, 0.9))
	if checked:
		# a tick from (0.22, 0.52) down to (0.42, 0.72), up to (0.78, 0.3), in dark ink
		var pts := [Vector2(0.22, 0.52), Vector2(0.42, 0.72), Vector2(0.78, 0.30)]
		var thick := maxf(1.0, n / 9.0)
		for seg in 2:
			var a: Vector2 = pts[seg] * n
			var b: Vector2 = pts[seg + 1] * n
			var steps := int(a.distance_to(b) * 2.0) + 1
			for i in steps + 1:
				var c := a.lerp(b, float(i) / steps)
				for dy in range(-int(thick), int(thick) + 1):
					for dx in range(-int(thick), int(thick) + 1):
						var px_ := Vector2i(roundi(c.x) + dx, roundi(c.y) + dy)
						if Vector2(dx, dy).length() <= thick and px_.x >= 0 and px_.y >= 0 and px_.x < n and px_.y < n:
							img.set_pixelv(px_, Color("2a1f14"))
	return ImageTexture.create_from_image(img)


static func vignette() -> GradientTexture2D:
	var g := Gradient.new()
	g.set_color(0, Color("3a2414"))
	g.set_color(1, Color("0b0907"))
	var tex := GradientTexture2D.new()
	tex.gradient = g
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.42)
	tex.fill_to = Vector2(1.15, 1.1)
	tex.width = 256
	tex.height = 256
	return tex
