class_name UiTheme
extends RefCounted
## The one Theme every menu and HUD control uses, built in code so the player's UI scale
## (settings [ui] scale) and UI font ([ui] font) can rebuild it live. "A storybook at a
## table": dark wood panels, parchment ink, candle-coloured highlights and focus rings
## (docs/DESIGN_NOTES.md 9.3). Screens ask for a look by *style*, never by colour or size
## overrides of their own.
##
## ## The theme API (0.9.0 T1; the HUD, menus and tooltips build on it)
##
## Type scale at 1280x720 and UI scale 1.0 (each size times the UI scale, 0.75 to 2.0):
##
## | style      | px | family                  | colour  | for                                       |
## |------------|----|-------------------------|---------|-------------------------------------------|
## | caption    | 12 | sans                    | MUTED   | captions, key-glyph labels, bar numbers   |
## | secondary  | 14 | sans                    | MUTED   | notes, explanations, tooltips' second line |
## | body       | 16 | sans                    | INK     | everything else (the default font size)   |
## | story      | 18 | IM FELL italic          | INK     | the game master's voice                   |
## | label      | 20 | sans bold               | INK     | numbers that matter, banners, big buttons |
## | heading    | 28 | IM FELL small caps      | CANDLE  | headings of screens and cards             |
## | title      | 48 | IM FELL small caps      | CANDLE  | screen titles                             |
## | display    | 72 | IM FELL small caps      | CANDLE  | the game's name on the title screen       |
## | damage     | 20 | sans bold, dark outline | (state) | damage and heal numbers over the map      |
##
## Plus a few named looks kept from 0.7.0 that are styles in a colour: `subheading` (20, sans
## bold, candle), `status` (14, sans, ember), `tagline` (22, IM FELL roman: part of the title's
## lock-up). The sans is the player's choice, Settings > Display > UI font: Open Sans
## (default since 0.10.0; SIL OFL 1.1) or Atkinson Hyperlegible (Braille Institute, SIL OFL 1.1). IM FELL
## (SIL OFL 1.1) is only for titles, headings of 28 px or more and the GM's voice.
##
##     UiTheme.theme(scale) -> Theme                 the shared Theme at that scale, built once
##                                                    (cached per scale and font; main.gd gives it
##                                                    to every screen and sets UiTheme.scale)
##     UiTheme.build(scale) -> Theme                 a fresh one (tests; the cache uses it)
##     UiTheme.apply_label(control, style) -> void   a Label, RichTextLabel, Button or LineEdit
##                                                    takes the style's type variation, so it
##                                                    follows every rebuild (scale, font) live
##     UiTheme.variation(style, rich := false)       the type variation name ("Caption", ...)
##     UiTheme.size(style, scale := UiTheme.scale)   the style's font size in px at that scale
##     UiTheme.font(style) -> Font                   the style's font (also takes a res:// path)
##     UiTheme.color(style) -> Color                 the style's text colour
##     UiTheme.draw_text(ci, pos, text, style, width, color, align, outline := 0)
##                                                    for _draw() code: the style's font and size
##                                                    (damage numbers pass an outline)
##     UiTheme.set_ui_font(id) / UiTheme.apply(cfg)  "opensans" | "atkinson" ([ui] font); also
##                                                    makes it ThemeDB.fallback_font, so draw
##                                                    code using the fallback font follows
##     UiTheme.contrast(a, b) -> float               the WCAG 2 contrast ratio of two colours
##     UiTheme.PANELS / UiTheme.STYLES               the panels text sits on and the styles
##                                                    (tests/test_theme.gd checks every pair)
##
## Colours by meaning live in Palette (Palette.meaning(name), Palette.cue(name)): HP, Bloodied,
## temporary HP, arcane and divine slots, warning, friend and foe, hit and heal... each with a
## second cue. Disabled controls: Palette.DISABLED_ALPHA with the reason in the tooltip.
## See docs/ARCHITECTURE.md "UI theme".

const HEADING_FONT := "res://ui/fonts/IMFeENsc28P.ttf"   # small caps: titles, headings
const STORY_FONT := "res://ui/fonts/IMFeENrm28P.ttf"     # roman: taglines
const STORY_ITALIC_FONT := "res://ui/fonts/IMFeENit28P.ttf"  # italic: GM narration

## The UI fonts the player can pick (Settings > Display > UI font), in menu order: [id, label].
const UI_FONTS := [
	["opensans", "Open Sans"],
	["atkinson", "Atkinson Hyperlegible"],
]
## The UI font when settings name none (or one this build doesn't know): Open Sans since
## 0.10.0 (Atkinson Hyperlegible in 0.9.0; Settings.migrate_font).
const DEFAULT_UI_FONT := "opensans"
const ATKINSON := {
	"regular": "res://ui/fonts/AtkinsonHyperlegible-Regular.ttf",
	"bold": "res://ui/fonts/AtkinsonHyperlegible-Bold.ttf",
	"italic": "res://ui/fonts/AtkinsonHyperlegible-Italic.ttf",
	"bold_italic": "res://ui/fonts/AtkinsonHyperlegible-BoldItalic.ttf",
}
## Open Sans as one variable font (weight and width axes): regular is SemiBold (600), as the
## engine's built-in Open Sans that the game used before 0.9.0, bold is ExtraBold (800).
const OPEN_SANS := "res://ui/fonts/OpenSans-Variable.ttf"
const OPEN_SANS_WEIGHTS := {"regular": 600, "bold": 800, "italic": 600, "bold_italic": 800}
## 0.10.0, Open Sans the default: its line box is 1.36 em (23 px at 16 px, Atkinson's 21), its
## ascent made for accents over capitals. One pixel off the top of every line (FontVariation
## spacing_top) brings 14 px text to Atkinson's 19 px line and leaves every glyph whole, so the
## screens laid out for Atkinson in 0.9.0 keep their fit (tests/test_menus.gd, test_hud.gd).
const OPEN_SANS_TRIM := -1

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
const STATUS := Color("e8b27a")       # a status line's ember text
const DISABLED_INK := Color("a39780")   # a dimmed button's words (still 4.5:1 on its panel)
const PLACEHOLDER := Color("968a72")    # a field's grey example text (4.5:1 on the field)

# Base sizes at UI scale 1.0 (the game's 1280x720 canvas; larger windows scale it up).
# The type scale: 12 / 14 / 16 / 20 / 28 / 48 / 72 (DESIGN_NOTES 9.3).
const CAPTION := 12
const SMALL := 14
const FONT := 16
const STORY := 18
const BANNER := 20
const HEADING := 28
const TITLE := 72
const MIN_PX := 12            # no text under this at 1280x720 and scale 1.0 (XAG 101's 18 px at 1080p)
const MIN_PX_SMALLEST := 9    # nor under this at the smallest UI scale, 0.75

## The panels text sits on, as opaque colours. A translucent panel is composited over white,
## the worst case for light text (tests/test_theme.gd checks every style against each panel
## it is listed on).
static var PANELS := {
	"panel": _over(Color(WOOD, 0.94)),             # PanelContainer, Panel: menus, the side panel
	"card": Color("2a211a"),                       # Card: a lighter panel inside a panel
	"banner": _over(Color(WOOD, 0.88)),            # Banner
	"combat_banner": _over(Color("2b1310", 0.92)), # CombatBanner
	"hint": _over(Color("2a211a", 0.95)),          # HintPanel
	"button": WOOD_LIGHT,
	"button_hover": WOOD_HOVER,
	"button_pressed": Color("5e472f"),
	"button_disabled": Color("2a221b"),
	"primary": Color("6a3d1c"),
	"primary_hover": Color("7f4a22"),
	"field": Color("15110d"),                      # LineEdit, SpinBox, ItemList
	"choice": Color("2a211a"),                     # Choice: a card to pick (a species, a world), 0.9.0 T4
	"choice_on": Color("3b2b1c"),                  # Choice, picked (a candle edge as its second cue)
	"popup": Color("221a14"),                      # PopupMenu, tooltips
}

## The text styles: px at scale 1.0, family ("sans", "sans_bold", "serif_caps", "serif",
## "serif_italic"), colour, the Label type variation that carries it, and the panels it may sit on.
static var STYLES := {
	"caption": {"px": CAPTION, "family": "sans", "color": MUTED, "variation": "Caption",
		"on": ["panel", "card", "banner", "hint", "field", "popup", "combat_banner", "choice", "choice_on"]},
	"secondary": {"px": SMALL, "family": "sans", "color": MUTED, "variation": "Note",
		"on": ["panel", "card", "banner", "hint", "field", "popup", "button", "combat_banner", "choice", "choice_on"]},
	"body": {"px": FONT, "family": "sans", "color": INK, "variation": "Body",
		"on": PANELS.keys().filter(func(k): return k != "button_disabled")},
	"story": {"px": STORY, "family": "serif_italic", "color": INK, "variation": "Story",
		"on": ["panel", "card", "banner", "popup"]},
	"label": {"px": BANNER, "family": "sans_bold", "color": INK, "variation": "BannerLabel",
		"on": PANELS.keys().filter(func(k): return k != "button_disabled")},
	"heading": {"px": HEADING, "family": "serif_caps", "color": CANDLE, "variation": "Heading",
		"on": ["panel", "card", "banner", "hint", "popup", "combat_banner"]},
	"title": {"px": 48, "family": "serif_caps", "color": CANDLE, "variation": "TitleSmall",
		"on": ["panel", "card"]},
	"display": {"px": TITLE, "family": "serif_caps", "color": CANDLE, "variation": "Title",
		"on": ["panel", "card"]},
	"damage": {"px": 20, "family": "sans_bold", "color": INK, "variation": "Number",
		"on": ["panel", "card"]},   # over the map it has a dark outline (MapView); as a label, a number
	"subheading": {"px": BANNER, "family": "sans_bold", "color": CANDLE, "variation": "Subheading",
		"on": ["panel", "card", "banner", "hint", "popup", "choice", "choice_on"]},
	"status": {"px": SMALL, "family": "sans", "color": STATUS, "variation": "Status",
		"on": ["panel", "card", "banner", "hint", "popup", "button"]},
	"tagline": {"px": 22, "family": "serif", "color": MUTED, "variation": "Tagline",
		"on": ["panel", "card"]},
	# controls' own text (not a Label variation: the theme sets them on the control types)
	"button_text": {"px": FONT, "family": "sans", "color": INK, "variation": "",
		"on": ["button", "button_hover", "button_pressed", "primary", "primary_hover"]},
	"button_disabled_text": {"px": FONT, "family": "sans", "color": DISABLED_INK, "variation": "",
		"on": ["button_disabled"]},
	"placeholder": {"px": FONT, "family": "sans", "color": PLACEHOLDER, "variation": "", "on": ["field"]},
	"tooltip": {"px": SMALL, "family": "sans", "color": INK, "variation": "", "on": ["popup"]},
}

## The player's UI scale now (main.gd sets it with the theme; size() reads it by default).
static var scale := 1.0
## The player's UI font: "opensans" or "atkinson".
static var ui_font_id := DEFAULT_UI_FONT

static var _fonts: Dictionary = {}
static var _themes: Dictionary = {}   # "font@scale" -> Theme
static var _engine_font: Font = null  # Godot's own default, the last fallback for odd glyphs


## A style's font, or (given a res:// path) that font file; Godot's default font if the file
## is missing. `style` is a STYLES key or a family name ("sans", "sans_bold", "serif_caps",
## "serif", "serif_italic", "sans_italic").
static func font(style: String) -> Font:
	if style.begins_with("res://"):
		if not _fonts.has(style):
			_fonts[style] = load(style) if ResourceLoader.exists(style) else ThemeDB.fallback_font
		return _fonts[style]
	var family := str(STYLES[style]["family"]) if STYLES.has(style) else style
	match family:
		"serif_caps":
			return font(HEADING_FONT)
		"serif":
			return font(STORY_FONT)
		"serif_italic":
			return font(STORY_ITALIC_FONT)
		"sans_bold":
			return sans("bold")
		"sans_italic":
			return sans("italic")
	return sans("regular")


## The player's UI font in a weight: "regular", "bold", "italic", "bold_italic" (or of `id`).
static func sans(weight: String = "regular", id: String = "") -> Font:
	id = id if id != "" else ui_font_id
	var key := "sans:%s:%s" % [id, weight]
	if _fonts.has(key):
		return _fonts[key]
	if _engine_font == null:
		_engine_font = ThemeDB.fallback_font
	var fv := FontVariation.new()
	if id == "opensans":
		fv.base_font = font(OPEN_SANS)
		var ts := TextServerManager.get_primary_interface()
		fv.variation_opentype = {ts.name_to_tag("wght"): int(OPEN_SANS_WEIGHTS.get(weight, 600))}
		if weight.ends_with("italic"):
			fv.variation_transform = Transform2D(Vector2(1, 0), Vector2(0.2, 1), Vector2.ZERO)   # Open Sans has no italic axis: a slant
		fv.fallbacks = [_engine_font]
		fv.spacing_top = OPEN_SANS_TRIM   # 0.10.0: Open Sans' tall line box trimmed to Atkinson's (see OPEN_SANS_TRIM)
	else:
		fv.base_font = font(str(ATKINSON.get(weight, ATKINSON["regular"])))
		fv.fallbacks = [sans(weight, "opensans"), _engine_font]   # arrows, dots and symbols Atkinson lacks
	_fonts[key] = fv
	return fv


## A style's font size in px at UI scale `s` (default: the current scale).
static func size(style: String, s: float = -1.0) -> int:
	return px(float(STYLES[style]["px"]), scale if s < 0.0 else s)


static func color(style: String) -> Color:
	return STYLES[style]["color"]


## The theme type variation a style uses (for RichTextLabel: its "...Rich" twin).
static func variation(style: String, rich: bool = false) -> String:
	var v := str(STYLES[style]["variation"])
	return v + "Rich" if rich and v != "" else v


## Gives `c` a text style. It keeps following the shared theme (scale, font) when rebuilt.
static func apply_label(c: Control, style: String) -> void:
	assert(STYLES.has(style), "UiTheme: no style " + style)
	if c is RichTextLabel:
		c.theme_type_variation = variation(style, true)
	elif c is Label:
		c.theme_type_variation = variation(style)
	else:   # buttons, fields: the size and font of the style on the control's own look
		c.add_theme_font_override("font", font(style))
		c.add_theme_font_size_override("font_size", size(style))


## Draws `text` in a style from a _draw() function. `outline` > 0 puts a dark outline under it
## (damage numbers over the map). Returns nothing; `width` -1 means no wrapping box.
static func draw_text(ci: CanvasItem, pos: Vector2, text: String, style: String, width: float = -1.0,
		col: Color = Color(0, 0, 0, 0), align: HorizontalAlignment = HORIZONTAL_ALIGNMENT_LEFT,
		outline: int = 0, font_px: int = -1) -> void:
	var f := font(style)
	var fs := font_px if font_px > 0 else size(style)
	var c := col if col.a > 0.0 else color(style)
	if outline > 0:
		ci.draw_string_outline(f, pos, text, align, width, fs, outline, Color(0.05, 0.03, 0.04, c.a * 0.9))
	ci.draw_string(f, pos, text, align, width, fs, c)


## Picks the UI font ("opensans" or "atkinson"; anything else: Open Sans) and makes
## it the engine's fallback font, so code that draws with ThemeDB.fallback_font follows too.
## Themes from theme() are rebuilt on the next call.
static func set_ui_font(id: String) -> void:
	if _engine_font == null:
		_engine_font = ThemeDB.fallback_font
	ui_font_id = id if font_index(id) >= 0 else DEFAULT_UI_FONT
	ThemeDB.fallback_font = sans("regular")


## Reads [ui] font from settings (missing or unknown: Open Sans).
static func apply(cfg: ConfigFile) -> void:
	set_ui_font(str(cfg.get_value("ui", "font", DEFAULT_UI_FONT)) if cfg else DEFAULT_UI_FONT)


static func font_index(id: String) -> int:
	for i in UI_FONTS.size():
		if UI_FONTS[i][0] == id:
			return i
	return -1


## The shared theme at UI scale `s`, built once per scale and font (every screen gets the
## same Theme object, so a rebuild is one assignment per screen).
static func theme(s: float) -> Theme:
	var key := "%s@%.3f" % [ui_font_id, s]
	if not _themes.has(key):
		if _themes.size() > 8:
			_themes.clear()   # a slider dragged through many scales: keep only what's in use
		_themes[key] = build(s)
	return _themes[key]


static func px(base: float, s: float) -> int:
	return maxi(1, roundi(base * s))


## WCAG 2 relative luminance of an sRGB colour (alpha ignored).
static func luminance(c: Color) -> float:
	var f := func(v: float) -> float: return v / 12.92 if v <= 0.04045 else pow((v + 0.055) / 1.055, 2.4)
	return 0.2126 * f.call(c.r) + 0.7152 * f.call(c.g) + 0.0722 * f.call(c.b)


## WCAG 2 contrast ratio of two colours, 1 to 21 (AA for normal text: 4.5).
static func contrast(a: Color, b: Color) -> float:
	var la := luminance(a)
	var lb := luminance(b)
	return (maxf(la, lb) + 0.05) / (minf(la, lb) + 0.05)


## `c` (with alpha) over `under` (default white, the worst case for light text), opaque.
static func _over(c: Color, under: Color = Color.WHITE) -> Color:
	return Color(lerpf(under.r, c.r, c.a), lerpf(under.g, c.g, c.a), lerpf(under.b, c.b, c.a), 1.0)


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
	t.default_font = sans("regular")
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

	# text: every style a Label variation (and a RichTextLabel twin, "<variation>Rich")
	t.set_color("font_color", "Label", INK)
	t.set_color("default_color", "RichTextLabel", INK)
	t.set_font("normal_font", "RichTextLabel", sans("regular"))
	t.set_font("bold_font", "RichTextLabel", sans("bold"))
	t.set_font("bold_italics_font", "RichTextLabel", sans("bold_italic"))
	t.set_font("italics_font", "RichTextLabel", font(STORY_ITALIC_FONT))   # [i]: the GM's voice
	t.set_font_size("italics_font_size", "RichTextLabel", px(STORY, s))
	t.set_font_size("normal_font_size", "RichTextLabel", px(FONT, s))
	t.set_font_size("bold_font_size", "RichTextLabel", px(FONT, s))
	t.set_font_size("bold_italics_font_size", "RichTextLabel", px(FONT, s))
	for style in STYLES:
		var v := str(STYLES[style]["variation"])
		if v == "":
			continue
		var f := font(style)
		var fs := px(float(STYLES[style]["px"]), s)
		var col: Color = STYLES[style]["color"]
		t.set_type_variation(v, "Label")
		t.set_font("font", v, f)
		t.set_font_size("font_size", v, fs)
		t.set_color("font_color", v, col)
		var rv := v + "Rich"
		t.set_type_variation(rv, "RichTextLabel")
		t.set_font("normal_font", rv, f)
		t.set_font("bold_font", rv, sans("bold") if not str(STYLES[style]["family"]).begins_with("serif") else f)
		t.set_font_size("normal_font_size", rv, fs)
		t.set_font_size("bold_font_size", rv, fs)
		t.set_color("default_color", rv, col)
	# the title's shadow, as 0.7.0
	for v in ["Title", "TitleSmall"]:
		t.set_color("font_shadow_color", v, Color(0, 0, 0, 0.7))
		t.set_constant("shadow_offset_x", v, px(2, s))
		t.set_constant("shadow_offset_y", v, px(3, s))
	# a damage number as a label (the dice roller's total): a dark outline as over the map
	t.set_color("font_outline_color", "Number", Color(0.05, 0.03, 0.04, 0.9))
	t.set_constant("outline_size", "Number", maxi(2, px(4, s)))
	# 0.7.0's rich-text names: the help line as a note, the turn banner as a label
	t.set_type_variation("BannerRich", "BannerLabelRich")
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
		t.set_color("font_disabled_color", type, DISABLED_INK)
	t.set_type_variation("Primary", "Button")
	var primary := button.duplicate()
	primary.bg_color = Color("6a3d1c")
	primary.border_color = CANDLE
	var primary_hover := primary.duplicate()
	primary_hover.bg_color = Color("7f4a22")
	t.set_stylebox("normal", "Primary", primary)
	t.set_stylebox("hover", "Primary", primary_hover)
	# 0.9.0 T4: "Large" buttons in the 20 px label style (the title's and the pause menu's
	# ways in); "Choice" cards to pick from (a toggle: picked shows a candle edge and a lighter
	# wood); "Step" chips for the hero creator's steps (the step you are on is pressed)
	t.set_type_variation("Large", "Button")
	t.set_font("font", "Large", sans("bold"))
	t.set_font_size("font_size", "Large", px(BANNER, s))
	t.set_type_variation("LargePrimary", "Primary")
	t.set_font("font", "LargePrimary", sans("bold"))
	t.set_font_size("font_size", "LargePrimary", px(BANNER, s))
	t.set_type_variation("Choice", "Button")
	var choice := box(PANELS["choice"], Color(EDGE, 0.8), b, px(6, s), px(10, s))
	var choice_hover := choice.duplicate()
	choice_hover.border_color = Color(CANDLE, 0.6)
	var choice_on := box(PANELS["choice_on"], CANDLE, maxi(2, px(2, s)), px(6, s), px(10, s))
	t.set_stylebox("normal", "Choice", choice)
	t.set_stylebox("hover", "Choice", choice_hover)
	t.set_stylebox("pressed", "Choice", choice_on)
	t.set_stylebox("hover_pressed", "Choice", choice_on)
	t.set_stylebox("disabled", "Choice", choice)
	t.set_type_variation("Step", "Button")
	t.set_font_size("font_size", "Step", px(SMALL, s))
	var step := box(Color(WOOD_LIGHT, 0.6), Color(EDGE, 0.6), b, px(12, s), px(4, s))
	step.content_margin_left = px(12, s)
	step.content_margin_right = px(12, s)
	var step_on := box(PANELS["choice_on"], CANDLE, maxi(2, px(2, s)), px(12, s), px(4, s))
	step_on.content_margin_left = px(12, s)
	step_on.content_margin_right = px(12, s)
	var step_hover := step.duplicate()
	step_hover.border_color = Color(CANDLE, 0.6)
	t.set_stylebox("normal", "Step", step)
	t.set_stylebox("hover", "Step", step_hover)
	t.set_stylebox("pressed", "Step", step_on)
	t.set_stylebox("hover_pressed", "Step", step_on)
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
	# 0.9.0 T4: a box that can't be changed now keeps its look, faded (Godot's own is a dark
	# grey square on a button's disabled panel)
	t.set_icon("unchecked_disabled", "CheckBox", check_icon(px(18, s), false, true))
	t.set_icon("checked_disabled", "CheckBox", check_icon(px(18, s), true, true))
	t.set_stylebox("disabled", "CheckBox", StyleBoxEmpty.new())
	t.set_color("font_disabled_color", "CheckBox", DISABLED_INK)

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
		t.set_color("font_placeholder_color", type, PLACEHOLDER)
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
	t.set_font_size("font_size", "ProgressBar", px(CAPTION, s))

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
static func check_icon(n: int, checked: bool, faded: bool = false) -> ImageTexture:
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
	if faded:   # a box that can't be changed now (0.9.0 T4): the same box at DISABLED_ALPHA
		for y in n:
			for x in n:
				var c := img.get_pixel(x, y)
				img.set_pixel(x, y, Color(c, c.a * Palette.DISABLED_ALPHA * 1.5))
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
