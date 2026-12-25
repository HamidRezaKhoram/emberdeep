class_name Palette
extends RefCounted
## Every colour that carries meaning, defined once: the six hero colours and the UI's states
## (friend and foe, hit and heal, a path you can walk now and one past your moves, a clear shot
## and one with Disadvantage). Built on the Okabe-Ito set (Okabe and Ito, "Color Universal
## Design", 2002: #E69F00 #56B4E9 #009E73 #F0E442 #0072B2 #D55E00 #CC79A7), chosen so colour-blind
## players can tell them apart, and never alone: each meaning also has a second cue (SECOND_CUE).
##
## Settings > Display > Colours ([ui] colours=default|deuteranopia|protanopia|tritanopia) picks
## a hero set tuned for one kind of colour vision; every set keeps all six heroes apart under
## all three simulations (tests/test_controls.gd: CIEDE2000 distance of 10 or more under the
## Machado 2009 matrices). simulate() and delta_e() are here so the dev gallery can show it too.
## See docs/DESIGN_NOTES.md 8.5 and docs/INPUT.md "Colours".

# --- Okabe-Ito -----------------------------------------------------------------------
const ORANGE := Color("e69f00")
const SKY_BLUE := Color("56b4e9")
const BLUISH_GREEN := Color("009e73")
const YELLOW := Color("f0e442")
const BLUE := Color("0072b2")
const VERMILLION := Color("d55e00")
const REDDISH_PURPLE := Color("cc79a7")
const OKABE_ITO := [ORANGE, SKY_BLUE, BLUISH_GREEN, YELLOW, BLUE, VERMILLION, REDDISH_PURPLE]

# --- states (the same in every colour-vision mode; tested in pairs below) --------------
const FRIEND := SKY_BLUE            # heroes' rings: a circle
const FOE := VERMILLION             # foes' rings: a square
const ACTIVE := YELLOW              # the creature whose turn it is (thick ring, its own shape)
const HIT := Color("e8743a")        # damage numbers: vermillion lightened to read on the dark map
const HEAL := Color("3fc79a")       # healing numbers ("+N"): bluish green lightened
const CRIT := YELLOW                # critical hits (bigger, "!")
const MISS := Color("b8b8c8")       # misses ("miss")
const GOOD := SKY_BLUE              # a save made, a check passed
const BAD := HIT                    # a save failed
const HP := VERMILLION              # HP bars
const PATH_OK := ORANGE             # the walk preview inside this turn's moves: filled dots
const PATH_FAR := Color("b04a2a")   # past this turn's moves: small hollow dots
const TARGET := YELLOW              # the chosen target, a clear shot: solid brackets
const TARGET_DISADV := REDDISH_PURPLE   # with Disadvantage: the target hatched, the line dotted
const BLOODIED := HIT               # at half HP or less (SRD 5.2.1): a crack and an open ring
const DOWN := VERMILLION            # down or dead in the turn bar: a cross over a dimmed token
const AREA := ORANGE                # a spell's area of effect (0.8.0): filled squares with a solid edge
const AREA_ALLY := SKY_BLUE         # an ally inside an area: hatched, a "!" over it, the banner names them
const COVER := Color("c8c0a8")      # the shield mark on a target behind cover (its shape is the cue)
# the HUD's meanings (0.9.0 T1; the party frames, action bar and pips use them)
const HP_BLOODIED := Color("a8261b")   # an HP bar at half or less: it steps to dark red, cracked
const TEMP_HP := Color("e0f6f2")       # temporary HP: a pale ward past the bar's end, with a shield
const SLOT_ARCANE := Color("4f8fe0")   # arcane spell slots (Wizard): pips with a star
const SLOT_DIVINE := Color("d8a626")   # divine spell slots (Cleric): pips with a sun
const WARNING := YELLOW                # a warning: always with a "!" mark
## A control that can't be used now: drawn at this opacity, and its tooltip says why.
const DISABLED_ALPHA := 0.4

## The pairs a player must tell apart, each with its second cue (besides colour). The palette
## test checks every pair under the three simulations; the dev gallery draws them.
const PAIRS := [
	["hit", "heal", "a heal floats up as \"+N\", damage as a bare number"],
	["friend", "foe", "a hero's ring is a circle with a number badge, a foe's ring is a square"],
	["path_ok", "path_far", "dots inside your moves are filled and large, past them small and hollow"],
	["target", "target_disadv", "Disadvantage hatches the target square and dots the line of fire"],
	["good", "bad", "the floater says \"save\" or \"failed\", the dice roller says made or missed"],
	["hp", "heal", "the HP bar fills from the left; healing floats up as \"+N\""],
	["crit", "hit", "a critical hit is bigger and has \"!\" after the number"],
	["area", "area_ally", "an ally inside a spell's area is hatched, has a \"!\" over it and is named in the banner"],
]

## The HUD's bars and pips sit side by side, so every pair of these must stay apart (CIEDE2000
## 10 or more as seen, and under each of the three simulations: tests/test_theme.gd).
const HUD_STATES := ["hp", "hp_bloodied", "temp_hp", "slot_arcane", "slot_divine", "warning"]

## The second cue for meanings that colour alone would carry (the palette test checks each
## state above has an entry, and each hero a badge).
const SECOND_CUE := {
	"hero": "a player number badge (1-6) on the token, the party row and the turn bar",
	"friend": "a circle ring", "foe": "a square ring", "active": "a thicker ring in the creature's own shape",
	"hit": "a bare number", "heal": "\"+N\"", "crit": "bigger, with \"!\"", "miss": "the word \"miss\"",
	"good": "\"save\"", "bad": "\"failed\"", "hp": "the bar's length and \"HP n/m\"",
	"path_ok": "filled dots", "path_far": "small hollow dots",
	"target": "solid brackets", "target_disadv": "a hatched square and a dotted line, and the banner says why",
	"bloodied": "a crack across the token, an open (broken) ring, and \"Bloodied\" in the tooltip",
	"down": "a cross over a dimmed token, and \"down\" or \"dead\" in the tooltip",
	"area": "filled squares inside one solid outline", "area_ally": "hatching and a \"!\" over the ally, and the banner names them",
	"cover": "a shield mark with \"+2\" or \"+5\", and the odds say Half or Three-Quarters Cover",
	"hp_bloodied": "the bar's length, a crack mark on the bar and \"Bloodied\" in the tooltip",
	"temp_hp": "a shield mark and \"+N\" past the end of the HP bar",
	"slot_arcane": "a star in each pip (the arcane mark)", "slot_divine": "a sun in each pip (the divine mark)",
	"warning": "a \"!\" mark beside it",
}

# --- heroes ----------------------------------------------------------------------------
## Colour-vision modes, in menu order: [id, label].
const MODES := [
	["default", "Okabe-Ito (suits most colour vision)"],
	["deuteranopia", "Tuned for deuteranopia (green-weak)"],
	["protanopia", "Tuned for protanopia (red-weak)"],
	["tritanopia", "Tuned for tritanopia (blue-weak)"],
]
## The six hero colours per mode. "default" is Okabe-Ito itself (orange left out: it sits too
## near yellow under deuteranopia); the others are the same hues with their lightness moved to
## spread them further apart for that kind of colour vision (found by a search over lightness,
## keeping every set apart under all three simulations and from the floor).
const HERO_SETS := {
	"default": [SKY_BLUE, BLUISH_GREEN, REDDISH_PURPLE, YELLOW, BLUE, VERMILLION],
	"deuteranopia": [Color("46ade7"), Color("00956d"), Color("eac7db"), Color("f6ef91"), Color("0068a2"), Color("e46500")],
	"protanopia": [Color("b9e0f6"), Color("00c992"), Color("bd538e"), Color("f0e33c"), Color("009af1"), Color("f46c00")],
	"tritanopia": [Color("c6e6f8"), Color("00a477"), Color("d693b8"), Color("f3e962"), Color("00659e"), Color("c15500")],
}
## The map's floor, which every hero colour must stand out from.
const FLOOR := Color("3a3442")

static var mode := "default"


static func mode_index(id: String) -> int:
	for i in MODES.size():
		if MODES[i][0] == id:
			return i
	return 0


## Reads [ui] colours from settings (an unknown value falls back to the default).
static func apply(cfg: ConfigFile) -> void:
	set_mode(str(cfg.get_value("ui", "colours", "default")) if cfg else "default")


static func set_mode(id: String) -> void:
	mode = id if HERO_SETS.has(id) else "default"


static func heroes(for_mode: String = "") -> Array:
	return HERO_SETS.get(for_mode if for_mode != "" else mode, HERO_SETS["default"])


## The colour of hero number `i` (GameState's `color` index), in the current mode.
static func hero(i: int) -> Color:
	var set: Array = heroes()
	return set[posmod(i, set.size())]


## The badge a hero carries beside its colour: its number, 1 to 6.
static func hero_badge(i: int) -> String:
	return str(posmod(i, HERO_SETS["default"].size()) + 1)


## Dark or light ink for text on `bg` (the badge's number).
static func ink_on(bg: Color) -> Color:
	return Color("1a1410") if bg.get_luminance() > 0.45 else Color("fff6e4")


## A state's colour by name ("hit", "path_far"...), for the pairs and the gallery.
static func state(name: String) -> Color:
	match name:
		"friend": return FRIEND
		"foe": return FOE
		"active": return ACTIVE
		"hit": return HIT
		"heal": return HEAL
		"crit": return CRIT
		"miss": return MISS
		"good": return GOOD
		"bad": return BAD
		"hp": return HP
		"path_ok": return PATH_OK
		"path_far": return PATH_FAR
		"target": return TARGET
		"target_disadv": return TARGET_DISADV
		"bloodied": return BLOODIED
		"down": return DOWN
		"area": return AREA
		"area_ally": return AREA_ALLY
		"cover": return COVER
		"hp_bloodied": return HP_BLOODIED
		"temp_hp": return TEMP_HP
		"slot_arcane": return SLOT_ARCANE
		"slot_divine": return SLOT_DIVINE
		"warning": return WARNING
	return Color.MAGENTA


## A meaning's colour by name (the same as state(); the name the theme API documents).
static func meaning(name: String) -> Color:
	return state(name)


## A meaning's second cue, the words that say what besides colour tells it apart.
static func cue(name: String) -> String:
	return str(SECOND_CUE.get(name, ""))


# --- colour-vision simulation and colour distance ---------------------------------------
## Machado, Oliveira and Fernandes (2009), "A Physiologically-based Model for Simulation of
## Color Vision Deficiency", severity 1.0, applied in linear RGB.
const CVD := {
	"protanopia": [Vector3(0.152286, 1.052583, -0.204868), Vector3(0.114503, 0.786281, 0.099216), Vector3(-0.003882, -0.048116, 1.051998)],
	"deuteranopia": [Vector3(0.367322, 0.860646, -0.227968), Vector3(0.280085, 0.672501, 0.047413), Vector3(-0.011820, 0.042940, 0.968881)],
	"tritanopia": [Vector3(1.255528, -0.076749, -0.178779), Vector3(-0.078411, 0.930809, 0.147602), Vector3(0.004733, 0.691367, 0.303900)],
}


## How `c` looks to someone with that colour vision ("protanopia", "deuteranopia",
## "tritanopia"; anything else returns `c`).
static func simulate(c: Color, kind: String) -> Color:
	if not CVD.has(kind):
		return c
	var lin := Vector3(_to_linear(c.r), _to_linear(c.g), _to_linear(c.b))
	var m: Array = CVD[kind]
	return Color(_to_srgb(m[0].dot(lin)), _to_srgb(m[1].dot(lin)), _to_srgb(m[2].dot(lin)), c.a)


static func _to_linear(v: float) -> float:
	return v / 12.92 if v <= 0.04045 else pow((v + 0.055) / 1.055, 2.4)


static func _to_srgb(v: float) -> float:
	v = clampf(v, 0.0, 1.0)
	return v * 12.92 if v <= 0.0031308 else 1.055 * pow(v, 1.0 / 2.4) - 0.055


## CIE L*a*b* (D65) of an sRGB colour.
static func to_lab(c: Color) -> Vector3:
	var r := _to_linear(c.r)
	var g := _to_linear(c.g)
	var b := _to_linear(c.b)
	var x := (0.4124564 * r + 0.3575761 * g + 0.1804375 * b) / 0.95047
	var y := 0.2126729 * r + 0.7151522 * g + 0.0721750 * b
	var z := (0.0193339 * r + 0.1191920 * g + 0.9503041 * b) / 1.08883
	var f := func(t: float) -> float: return pow(t, 1.0 / 3.0) if t > 216.0 / 24389.0 else (24389.0 / 27.0 * t + 16.0) / 116.0
	var fx: float = f.call(x)
	var fy: float = f.call(y)
	var fz: float = f.call(z)
	return Vector3(116.0 * fy - 16.0, 500.0 * (fx - fy), 200.0 * (fy - fz))


## CIEDE2000 colour difference between two L*a*b* colours (Sharma, Wu and Dalal, 2005).
static func ciede2000(lab1: Vector3, lab2: Vector3) -> float:
	var c1 := Vector2(lab1.y, lab1.z).length()
	var c2 := Vector2(lab2.y, lab2.z).length()
	var cb := (c1 + c2) / 2.0
	var g := 0.5 * (1.0 - sqrt(pow(cb, 7) / (pow(cb, 7) + pow(25.0, 7))))
	var a1 := (1.0 + g) * lab1.y
	var a2 := (1.0 + g) * lab2.y
	var c1p := Vector2(a1, lab1.z).length()
	var c2p := Vector2(a2, lab2.z).length()
	var h1 := fposmod(rad_to_deg(atan2(lab1.z, a1)), 360.0) if c1p != 0.0 else 0.0
	var h2 := fposmod(rad_to_deg(atan2(lab2.z, a2)), 360.0) if c2p != 0.0 else 0.0
	var dl := lab2.x - lab1.x
	var dc := c2p - c1p
	var dh := 0.0
	if c1p * c2p != 0.0:
		dh = h2 - h1
		if dh > 180.0:
			dh -= 360.0
		elif dh < -180.0:
			dh += 360.0
	var dhh := 2.0 * sqrt(c1p * c2p) * sin(deg_to_rad(dh / 2.0))
	var lb := (lab1.x + lab2.x) / 2.0
	var cbp := (c1p + c2p) / 2.0
	var hb := h1 + h2
	if c1p * c2p != 0.0:
		if absf(h1 - h2) <= 180.0:
			hb = (h1 + h2) / 2.0
		elif h1 + h2 < 360.0:
			hb = (h1 + h2 + 360.0) / 2.0
		else:
			hb = (h1 + h2 - 360.0) / 2.0
	var t := 1.0 - 0.17 * cos(deg_to_rad(hb - 30.0)) + 0.24 * cos(deg_to_rad(2.0 * hb)) \
		+ 0.32 * cos(deg_to_rad(3.0 * hb + 6.0)) - 0.20 * cos(deg_to_rad(4.0 * hb - 63.0))
	var dt := 30.0 * exp(-pow((hb - 275.0) / 25.0, 2))
	var rc := 2.0 * sqrt(pow(cbp, 7) / (pow(cbp, 7) + pow(25.0, 7)))
	var sl := 1.0 + 0.015 * pow(lb - 50.0, 2) / sqrt(20.0 + pow(lb - 50.0, 2))
	var sc := 1.0 + 0.045 * cbp
	var sh := 1.0 + 0.015 * cbp * t
	var rt := -sin(deg_to_rad(2.0 * dt)) * rc
	return sqrt(pow(dl / sl, 2) + pow(dc / sc, 2) + pow(dhh / sh, 2) + rt * (dc / sc) * (dhh / sh))


## The CIEDE2000 distance between two colours as seen with that colour vision ("" or
## "normal": as they are).
static func delta_e(a: Color, b: Color, kind: String = "") -> float:
	return ciede2000(to_lab(simulate(a, kind)), to_lab(simulate(b, kind)))


## The closest two of `colours` under `kind`: [distance, i, j].
static func closest_pair(colours: Array, kind: String = "") -> Array:
	var best := [INF, -1, -1]
	for i in colours.size():
		for j in range(i + 1, colours.size()):
			var d := delta_e(colours[i], colours[j], kind)
			if d < best[0]:
				best = [d, i, j]
	return best
