class_name HeroCard
extends PanelContainer
## The live hero card (0.9.0 T4, DESIGN_NOTES 9.3 "Menus"): the hero as they will be, on the
## play and host page and beside every step of the hero creator. The paper doll (HeroLooks),
## the name, "Human Fighter · Soldier", the key numbers as tiles (HP, AC, Speed, Initiative),
## the attacks in a line each and the six abilities as a strip. Every number comes from
## Character.build() of the choice, the same as the game builds, so what the card shows is
## what you get. View only.
##
##   var card := HeroCard.new()
##   card.show_hero(choice, "Mara", looks, color_index)   # looks {}: the hero's defaults
##   card.set_ui_scale(scale)
##   card.numbers   # {"hp": Label, "ac": ..., "speed": ..., "init": ...}, for tests

const DOLL_PX := 72.0   # the doll's tile at UI scale 1 (its canvas is a little bigger)

var doll: TextureRect
var name_label: Label
var title_line: Label
var looks_line: Label
var numbers := {}          # key -> the value Label of its tile
var attack_lines: Array[Label] = []
var attacks_box: VBoxContainer
var ability_labels := {}   # ability -> Label ("17 +3")
var traits_line: Label
## 0.11.0 T4: "Rolled for you: ..." (Loot.choice_line), the rolled trinket and gear in `world_id`
## ("random" until the world is known); hidden on a compact card.
var rolled_line: Label
var world_id := "random"
var ui_scale := 1.0
var _tiles: Array = []     # the tiles' PanelContainers (sized by the scale)
var compact := false       # true: no looks line or traits
## The card's column: callers may add rows under the hero (the play page's name and buttons).
var body: VBoxContainer


func _init(is_compact: bool = false) -> void:
	compact = is_compact
	theme_type_variation = "Card"
	var col := VBoxContainer.new()
	add_child(col)
	body = col
	var top := HBoxContainer.new()
	col.add_child(top)
	doll = HeroLooks.make_rect(DOLL_PX)
	top.add_child(doll)
	var names := VBoxContainer.new()
	names.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	names.alignment = BoxContainer.ALIGNMENT_CENTER
	top.add_child(names)
	name_label = Label.new()
	name_label.theme_type_variation = "Subheading"
	name_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	names.add_child(name_label)
	title_line = Label.new()
	title_line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	names.add_child(title_line)
	looks_line = Label.new()
	looks_line.theme_type_variation = "Note"
	looks_line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	looks_line.visible = not compact
	names.add_child(looks_line)
	var tiles := HBoxContainer.new()
	col.add_child(tiles)
	for pair in [["hp", "HP"], ["ac", "AC"], ["speed", "Speed"], ["init", "Init"]]:
		var tile := PanelContainer.new()
		tile.theme_type_variation = "Banner"
		tile.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tiles.add_child(tile)
		_tiles.append(tile)
		var tb := VBoxContainer.new()
		tb.add_theme_constant_override("separation", 0)
		tile.add_child(tb)
		var cap := Label.new()
		cap.theme_type_variation = "Caption"
		cap.text = pair[1]
		cap.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		tb.add_child(cap)
		var v := Label.new()
		v.theme_type_variation = "BannerLabel"
		v.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		tb.add_child(v)
		numbers[pair[0]] = v
	attacks_box = VBoxContainer.new()
	attacks_box.add_theme_constant_override("separation", 2)
	col.add_child(attacks_box)
	var strip := GridContainer.new()
	strip.columns = 6
	strip.add_theme_constant_override("h_separation", 4)
	col.add_child(strip)
	for a in Rules.ABILITIES:
		var cell := VBoxContainer.new()
		cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cell.add_theme_constant_override("separation", 0)
		strip.add_child(cell)
		var cap := Label.new()
		cap.theme_type_variation = "Caption"
		cap.text = str(Rules.ABILITY_NAMES[a]).left(3).to_upper()
		cap.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		cell.add_child(cap)
		var v := Label.new()
		v.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		cell.add_child(v)
		ability_labels[a] = v
	traits_line = Label.new()
	traits_line.theme_type_variation = "Note"
	traits_line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	traits_line.visible = not compact
	col.add_child(traits_line)
	rolled_line = Label.new()
	rolled_line.theme_type_variation = "Note"
	rolled_line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	rolled_line.visible = not compact
	col.add_child(rolled_line)


func set_ui_scale(s: float) -> void:
	ui_scale = s
	doll.custom_minimum_size = Vector2(DOLL_PX, DOLL_PX) * float(HeroLooks.CANVAS) / float(HeroLooks.SIZE) * s


## Shows the hero `choice` builds, named `hero_name`, with `looks` ({}: the defaults for
## that name and species) in player colour `color`.
func show_hero(choice: Dictionary, hero_name: String, looks: Dictionary = {}, color: int = 0) -> void:
	var ch := Character.choice(choice)
	var b := Character.build(ch)
	var sp: GameData.SpeciesSpec = GameData.species[ch["species"]]
	var bg: GameData.BackgroundSpec = GameData.backgrounds[ch["background"]]
	var shown := looks if not looks.is_empty() else Looks.default_for(hero_name, str(ch["species"]))
	doll.texture = HeroLooks.token({"looks": shown, "species": ch["species"], "class_id": ch["class"], "color": color, "name": hero_name})
	name_label.text = hero_name if hero_name.strip_edges() != "" else "Your hero"
	title_line.text = "%s · %s" % [Character.title(b), bg.name]
	looks_line.text = Looks.sentence(shown, sp.name)
	numbers["hp"].text = str(int(b["hp"]))
	numbers["ac"].text = str(int(b["ac"]))
	numbers["speed"].text = "%d ft" % (int(b["speed"]) * GameData.heroes.feet_per_square)
	numbers["init"].text = "%+d" % Character.initiative_bonus(b)
	for l in attack_lines:
		attacks_box.remove_child(l)
		l.queue_free()
	attack_lines.clear()
	_attack("%s %+d · %s" % [str(b["weapon"]).capitalize(), int(b["attack_bonus"]), b["damage"]])
	var r := Character.ranged_option(b)
	if not r.is_empty():
		if str(r["kind"]) == "save":
			_attack("%s · DC %d · %s" % [str(r["name"]).capitalize(), int(r["dc"]), r["damage"]])
		else:
			_attack("%s %+d · %s" % [str(r["name"]).capitalize(), int(r["bonus"]), r["damage"]])
	for a in Rules.ABILITIES:
		var score := int(b["abilities"][a])
		ability_labels[a].text = "%d %+d" % [score, Rules.ability_modifier(score)]
	traits_line.text = ", ".join(sp.traits.filter(func(t): return t["played"]).map(func(t): return str(t["name"])))
	rolled_line.text = Loot.choice_line(ch, world_id)   # 0.11.0 T4


func _attack(text: String) -> void:
	var l := Label.new()
	l.text = text
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	attacks_box.add_child(l)
	attack_lines.append(l)
