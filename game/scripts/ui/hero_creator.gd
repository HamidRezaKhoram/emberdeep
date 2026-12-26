class_name HeroCreator
extends UiScreen
## Character creation by hand, in steps (roadmap M1; 0.9.0 T4, DESIGN_NOTES 9.3 "Menus";
## SRD 5.2.1 Character Creation, level 1), opened from the play and host page's hero card.
##
##   steps (along the top; LB/RB on a pad, PgUp/PgDn on keys, a click, or Back and Next):
##     Looks       LooksPicker (T5): skin, hair, beard, mark, cloak, height; Randomise
##     Species     a card per species (its Speed and traits); a Goliath's Giant Ancestry
##     Class       a card per class; the Fighting Style or Divine Order; the starting kit
##     Background  a card per background (its skills, the abilities it raises, its feat)
##     Abilities   the class's suggestion, the standard array or point buy (27 points, 8 to
##                 15) as minus and plus buttons with their cost; the background's increase
##     Skills      the class's picks, the species' pick, Versatile's Origin feat, Skilled's
##                 skills, a Rogue's Expertise
##     Spells      a Cleric's or Wizard's cantrips, spellbook and prepared spells (skipped,
##                 and dimmed in the steps, for a class without spells)
##     Done        everything the hero will be, in words (preview())
##   the hero card (HeroCard) on the left on every step: the doll, the key numbers, the
##   abilities, live; Quick build (the class's suggested build, the looks kept) and Done on
##   every step.
##
## Every widget writes a raw choice that goes through Character.choice(), the same clamp a
## friend's hello gets, and the widgets are then set from what it kept: what you see is always
## what you get. Anything left on "picked for you" is the suggested build's pick. A new class
## starts from its suggestion (its skills and kits differ) with the species and background
## kept; a new species or background keeps what still fits. Done hands the choice back
## (`done`, with `looks`); Cancel, Esc or B drop the edits (`closed`); Quick build hands back
## {class, species, background, looks}. `current` holds the rules' choice only.

signal done(choice: Dictionary)
signal closed

const PICKED := "Picked for you"
## [id, label, the one line under the steps]
const STEPS := [
	["looks", "Looks", "How your hero looks to the table. Only looks: never a number."],
	["species", "Species", "Your people: their Speed and traits."],
	["class", "Class", "What you do in a fight, and what you carry into the deep."],
	["background", "Background", "Who you were before the delve: two skills, three abilities to raise, a feat."],
	["abilities", "Abilities", "Your six ability scores, then your background's increase."],
	["skills", "Skills", "Your trained skills: each adds your Proficiency Bonus to its checks."],
	["spells", "Spells", "Cantrips you cast at will and the level 1 spells you prepare."],
	["done", "Done", "Your hero, all of it. Done keeps them; Back changes something."],
]
const METHODS := [["", "Suggested"], ["array", "Standard array"], ["pointbuy", "Point buy"]]
const METHOD_TIPS := {"": "The class's own assignment of the standard array (15, 14, 13, 12, 10, 8).",
	"array": "Give each ability one of 15, 14, 13, 12, 10, 8 in your own order: minus and plus swap with the ability that has the next score.",
	"pointbuy": "27 points to spend, every score from 8 to 15: 8 costs nothing, 13 costs 5, 14 costs 7, 15 costs 9."}
const HERO_WIDTH := 300.0
const CARD_MIN := 210.0   # a species, class or background card's least width at scale 1

var current: Dictionary = {}   # the clamped choice being edited
var step := 0
var hero_name := ""
var hero_color := 0
var panel: PanelContainer
var scroll: ScrollContainer
var heading: Label
var subheading: Label          # the step's one line
var step_row: HFlowContainer
var step_buttons: Array[Button] = []
var pages: Array[Control] = []
var hero_card: HeroCard
var hero_scroll: ScrollContainer
# species, class, background
var species_cards := {}        # id -> ChoiceCard
var class_cards := {}
var background_cards := {}
var card_grids: Array[GridContainer] = []
# abilities
var method_buttons := {}       # method id -> Button
var points_label: Label
var score_labels := {}         # ability -> Label (the base score)
var minus_buttons := {}        # ability -> Button
var plus_buttons := {}         # ability -> Button
var final_labels := {}         # ability -> Label ("+2 = 17 (+3)")
var increase_option: OptionButton
# skills
var skills_note: Label
var skill_checks := {}         # skill id -> CheckBox (the class's list)
var skill_count_label: Label
var skill_grid: GridContainer
var skills_row: GridContainer
var species_box: VBoxContainer
var species_pickers: Array = []   # OptionButtons
var feat_box: VBoxContainer
var feat_option: OptionButton
var feat_skill_pickers: Array = []
var expertise_box: VBoxContainer
var expertise_pickers: Array = []
# class step: kit and calling
var equipment_option: OptionButton
var equipment_note: Label
## 0.8.0 T3: a Fighter's Fighting Style or a Cleric's Divine Order (hidden for other classes)
var calling_label: Label
var calling_option: OptionButton
var calling_key := ""   # "style", "order" or ""
var spells_card: Control                 # the Spells page (0.8.0)
var spells_box: VBoxContainer
var spells_none: Label                   # "Fighters cast no spells" (the step is skipped)
var spell_checks := {"cantrips": {}, "spellbook": {}, "spells": {}}   # part -> spell id -> CheckBox
var looks_picker: LooksPicker           # 0.9.0 T5, on the Looks step
var ancestry_box: VBoxContainer          # a Goliath's Giant Ancestry, a Dragonborn's Draconic Ancestry, a Tiefling's Fiendish Legacy (Species step; hidden for other species)
var ancestry_option: OptionButton
var ancestry_title: Label
var ancestry_note: Label
## The words under each species' choice (0.10.0: one section, titled by the species' trait).
const ANCESTRY_NOTES := {
	"giant_ancestry": "A boon from your giant forebears, used a few times between long rests.",
	"draconic_ancestry": "The dragon in your blood: the kind of your Breath Weapon and the damage you resist.",
	"fiendish_legacy": "The fiend in your past: a damage you resist and a cantrip (more spells at levels 3 and 5 where the game has them).",
}
var preview_label: Label
var rolled_label: Label        # 0.11.0 T4: the rolled trinket and gear (Loot.choice_line)
var reroll_button: Button
## 0.11.0 T4: the world the rolled trinket is shown in (the play page's pick; "random" until known).
var world_id := "random":
	set(v):
		world_id = v
		if hero_card != null:
			hero_card.world_id = v
var quick_button: Button
var cancel_button: Button
var back_button: Button                  # the step before
var next_button: Button                  # the step after
var done_button: Button
var cards: Array = []                    # the pages (layout tests)
var _syncing := false


func _init() -> void:
	super()
	mouse_filter = Control.MOUSE_FILTER_STOP
	var dim := ColorRect.new()
	dim.color = UiTheme.DIM
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(dim)
	panel = PanelContainer.new()
	panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(panel)
	var outer := VBoxContainer.new()
	panel.add_child(outer)
	var header := HBoxContainer.new()
	outer.add_child(header)
	heading = label(header, "Make your hero", "Heading")
	step_row = HFlowContainer.new()
	step_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	step_row.alignment = FlowContainer.ALIGNMENT_CENTER
	step_row.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	step_row.add_theme_constant_override("h_separation", 6)
	step_row.add_theme_constant_override("v_separation", 6)
	header.add_child(step_row)
	for i in STEPS.size():
		var b := Button.new()
		b.text = "%d %s" % [i + 1, STEPS[i][1]]
		b.theme_type_variation = "Step"
		b.toggle_mode = true
		b.focus_mode = Control.FOCUS_NONE   # LB/RB and PgUp/PgDn walk the steps; a click jumps
		b.pressed.connect(func(): show_step(i))
		step_row.add_child(b)
		step_buttons.append(b)
	cancel_button = button(header, "Cancel", close, "Small")
	cancel_button.tooltip_text = "Drop the changes and go back (Esc, or B on a pad)."
	cancel_button.focus_mode = Control.FOCUS_NONE   # Esc or B does the same
	cancel_button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var help_row := HBoxContainer.new()
	outer.add_child(help_row)
	subheading = note(help_row, "")
	var keys := label(help_row, "Steps: LB / RB or PgUp / PgDn", "Caption")
	keys.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var body := HBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 14)
	outer.add_child(body)
	hero_scroll = ScrollContainer.new()   # a short window at a big scale: the card scrolls, the steps stay
	hero_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	hero_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sized(hero_scroll, Vector2(HERO_WIDTH, 0))
	body.add_child(hero_scroll)
	hero_card = HeroCard.new(false)
	hero_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hero_card.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	ui_scale_changed.connect(hero_card.set_ui_scale)
	hero_scroll.add_child(hero_card)
	scroll = ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_child(scroll)
	var stack := VBoxContainer.new()
	stack.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(stack)
	_build_looks(_page(stack))
	_build_species(_page(stack))
	_build_class(_page(stack))
	_build_background(_page(stack))
	_build_scores(_page(stack))
	_build_skills(_page(stack))
	_build_spells(_page(stack))
	_build_done(_page(stack))
	var footer := HBoxContainer.new()
	outer.add_child(footer)
	quick_button = button(footer, "Quick build", _quick)
	quick_button.tooltip_text = "Forget the hand-picked parts: the class's suggested build (your looks stay), and back to the table."
	var gap := Control.new()
	gap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	footer.add_child(gap)
	back_button = button(footer, "‹ Back", func(): show_step(_neighbour(-1)))
	next_button = button(footer, "Next ›", func(): show_step(_neighbour(1)))
	done_button = button(footer, "Done", _done)
	done_button.tooltip_text = "Keep this hero (what you left is picked for you)."
	sized(quick_button, Vector2(130, 44))
	sized(back_button, Vector2(110, 44))
	sized(next_button, Vector2(120, 44))
	sized(done_button, Vector2(120, 44))
	for b in [quick_button, back_button, next_button]:
		b.theme_type_variation = "Large"
	done_button.theme_type_variation = "Large"
	resized.connect(_fit)
	ui_scale_changed.connect(func(_s): _fit())
	visible = false


# --- building -------------------------------------------------------------------------

## One step's page: a bare panel (no frame: the step is the page) in the scrolling stack.
func _page(stack: Control) -> VBoxContainer:
	var p := PanelContainer.new()
	p.theme_type_variation = "Bare"
	p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	stack.add_child(p)
	pages.append(p)
	cards.append(p)
	var box := VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	p.add_child(box)
	return box


## A section heading inside a page.
func _section(parent: Control, text: String) -> Label:
	return label(parent, text, "Subheading")


func _option(parent: Control) -> OptionButton:
	var o := OptionButton.new()
	o.fit_to_longest_item = false
	o.clip_text = true
	o.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(o)
	return o


func _grid(parent: Control) -> GridContainer:
	var g := GridContainer.new()
	g.columns = 3
	g.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	g.add_theme_constant_override("h_separation", 10)
	g.add_theme_constant_override("v_separation", 10)
	parent.add_child(g)
	card_grids.append(g)
	return g


## A card per entry [id, title, [lines], tooltip] in `grid`, one picked at a time.
func _choice_cards(grid: GridContainer, entries: Array, on_pick: Callable) -> Dictionary:
	var group := ButtonGroup.new()
	var out := {}
	for e in entries:
		var c := ChoiceCard.new(str(e[0]), str(e[1]), e[2], group)
		c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		c.tooltip_text = str(e[3]) if e.size() > 3 else ""
		c.picked.connect(func(id: String):
			if not _syncing:
				on_pick.call(id))
		grid.add_child(c)
		out[str(e[0])] = c
	return out


## 0.9.0 T5: the looks picker; the hero card beside it shows the doll and the looks line,
## so the picker's own preview is hidden here.
func _build_looks(box: VBoxContainer) -> void:
	looks_picker = LooksPicker.new()
	looks_picker.preview.visible = false
	looks_picker.description.visible = false
	box.add_child(looks_picker)
	ui_scale_changed.connect(looks_picker.set_ui_scale)
	looks_picker.looks_changed.connect(func(_l): _show_hero())


func _build_species(box: VBoxContainer) -> void:
	var entries: Array = []
	for id in GameData.species:
		var sp: GameData.SpeciesSpec = GameData.species[id]
		var played: Array = sp.traits.filter(func(t): return t["played"]).map(func(t): return str(t["name"]))
		entries.append([id, sp.name, ["Speed %d ft" % sp.speed, " · ".join(played)], SpeciesTraits.traits_line({"species": id})])
	species_cards = _choice_cards(_grid(box), entries, _pick_species)
	ancestry_box = VBoxContainer.new()
	box.add_child(ancestry_box)
	ancestry_title = _section(ancestry_box, "Giant Ancestry")
	ancestry_note = note(ancestry_box, ANCESTRY_NOTES["giant_ancestry"])
	ancestry_option = _option(ancestry_box)
	ancestry_option.item_selected.connect(func(_i): _changed())


func _build_class(box: VBoxContainer) -> void:
	var entries: Array = []
	for id in GameData.classes:
		var c: GameData.HeroClass = GameData.classes[id]
		var best: Array = c.ability_priority.slice(0, 2).map(func(a): return str(Rules.ABILITY_NAMES[a]))
		entries.append([id, c.name, ["Hit die d%d · %s" % [c.hit_die, " and ".join(best)], _first_sentence(c.note)], c.note])
	class_cards = _choice_cards(_grid(box), entries, _pick_class)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)
	box.add_child(row)
	var left := column(row)
	calling_label = _section(left, "")
	calling_option = _option(left)
	calling_option.item_selected.connect(func(_i): _changed())
	var right := column(row)
	_section(right, "Starting equipment")
	equipment_option = _option(right)
	equipment_option.item_selected.connect(func(_i): _changed())
	equipment_note = note(box, "")


func _build_background(box: VBoxContainer) -> void:
	var entries: Array = []
	for id in GameData.backgrounds:
		var bg: GameData.BackgroundSpec = GameData.backgrounds[id]
		var feat: String = GameData.feats[bg.feat].name if GameData.feats.has(bg.feat) else ""
		entries.append([id, bg.name, [", ".join(bg.skills.map(func(s): return GameData.skill(s).name)),
			"Raises %s" % ", ".join(bg.abilities.map(func(a): return str(Rules.ABILITY_NAMES[a]).left(3))),
			"Feat: %s" % feat]])
	background_cards = _choice_cards(_grid(box), entries, _pick_background)


func _build_scores(box: VBoxContainer) -> void:
	var methods := HBoxContainer.new()
	box.add_child(methods)
	var group := ButtonGroup.new()
	for m in METHODS:
		var b := Button.new()
		b.text = m[1]
		b.toggle_mode = true
		b.button_group = group
		b.theme_type_variation = "Step"
		b.focus_mode = Control.FOCUS_ALL
		b.tooltip_text = METHOD_TIPS[m[0]]
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sized(b, Vector2(0, 40))
		var mid: String = m[0]
		b.toggled.connect(func(on: bool):
			if on and not _syncing:
				set_method(mid))
		methods.add_child(b)
		method_buttons[mid] = b
	points_label = note(box, "", "Body")
	var grid := GridContainer.new()
	grid.columns = 5
	box.add_child(grid)
	for a in Rules.ABILITIES:
		var l := label(grid, Rules.ABILITY_NAMES[a])
		sized(l, Vector2(120, 0))
		var minus := button(grid, "−", func(): _step_score(a, -1))
		var value := label(grid, "", "BannerLabel")
		value.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		sized(value, Vector2(44, 0))
		var plus := button(grid, "+", func(): _step_score(a, 1))
		for b in [minus, plus]:
			sized(b, Vector2(96, 36))
		minus_buttons[a] = minus
		plus_buttons[a] = plus
		score_labels[a] = value
		final_labels[a] = label(grid, "")
		final_labels[a].size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_section(box, "Background increase")
	increase_option = _option(box)
	increase_option.item_selected.connect(func(_i): _changed())
	# the focus walks the grid as it reads: the methods, then down each column of minus and plus
	for i in Rules.ABILITIES.size():
		var a: String = Rules.ABILITIES[i]
		for pair in [[minus_buttons, method_buttons[""]], [plus_buttons, method_buttons["pointbuy"]]]:
			var b: Button = pair[0][a]
			var up: Control = pair[1] if i == 0 else pair[0][Rules.ABILITIES[i - 1]]
			var down: Control = increase_option if i == Rules.ABILITIES.size() - 1 else pair[0][Rules.ABILITIES[i + 1]]
			b.focus_neighbor_top = b.get_path_to(up)
			b.focus_neighbor_bottom = b.get_path_to(down)
		minus_buttons[a].focus_neighbor_right = minus_buttons[a].get_path_to(plus_buttons[a])
		plus_buttons[a].focus_neighbor_left = plus_buttons[a].get_path_to(minus_buttons[a])
	for m in method_buttons:
		method_buttons[m].focus_neighbor_bottom = method_buttons[m].get_path_to(minus_buttons[Rules.ABILITIES[0]] if m != "pointbuy" else plus_buttons[Rules.ABILITIES[0]])
	note(box, "Your background raises one of its three abilities by 2 and another by 1, or all three by 1 (never above 20).")


func _build_skills(box: VBoxContainer) -> void:
	var row := GridContainer.new()   # two columns when they fit (_fit), else one
	row.columns = 2
	row.add_theme_constant_override("h_separation", 24)
	box.add_child(row)
	skills_row = row
	var left := column(row)
	skill_count_label = _section(left, "")
	skills_note = note(left, "")
	skill_grid = GridContainer.new()
	skill_grid.columns = 2
	left.add_child(skill_grid)
	var right := column(row)
	species_box = VBoxContainer.new()
	right.add_child(species_box)
	feat_box = VBoxContainer.new()
	right.add_child(feat_box)
	expertise_box = VBoxContainer.new()
	right.add_child(expertise_box)


func _build_spells(box: VBoxContainer) -> void:
	spells_box = box
	spells_card = box.get_parent()
	spells_none = note(box, "")


func _build_done(box: VBoxContainer) -> void:
	_section(box, "Your hero")
	preview_label = note(box, "", "Body")
	_build_rolled(box)
	note(box, "Done keeps this hero for the table; you can come back and change them before you begin.")


## 0.11.0 T4: the rolled starting items on the Done step, and a Reroll (outside a game: the
## choice's kit_roll, Loot.reroll()). The hero card's line shows the same words.
func _build_rolled(box: VBoxContainer) -> void:
	_section(box, "Rolled for you")
	rolled_label = note(box, "", "Body")
	reroll_button = button(box, "Reroll", reroll)
	reroll_button.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	reroll_button.tooltip_text = "Roll your trinket and gear again (a trinket from the world's d20 table, a piece of useful gear)."


func reroll() -> void:
	current = Character.choice(Loot.reroll(current))
	_sync()


## The spell checkboxes for the class (Spellcasting.clamp_choice() keeps what is allowed):
## cantrips, a Wizard's spellbook, the level 1 spells prepared.
func _rebuild_spells(ch: Dictionary) -> void:
	for c in spells_box.get_children():
		if c == spells_none:
			continue
		c.queue_free()
		spells_box.remove_child(c)
	for part in spell_checks:
		spell_checks[part] = {}
	var c := GameData.caster(str(ch["class"]))
	var cname: String = GameData.classes[ch["class"]].name
	spells_none.visible = c == null
	spells_none.text = "%ss cast no spells, so this step is skipped." % cname
	var chip := step_buttons[_index("spells")]
	chip.disabled = c == null
	chip.tooltip_text = "" if c != null else "%ss cast no spells." % cname
	if c == null:
		return
	var first: Array = Spellcasting.class_list(c.id, false).filter(func(id): return GameData.spell(id).level <= c.max_spell_level(1))
	var parts := [["cantrips", "Cantrips: %d (cast at will)" % (c.cantrips_at(1) + Spellcasting.extra_cantrips(c.id, ch)), Spellcasting.class_list(c.id, true)]]
	if c.spellbook > 0:
		parts.append(["spellbook", "Spellbook: %d level 1 spells" % c.spellbook, first])
	parts.append(["spells", "Prepared: %d level 1 spells (%d slots; a long rest brings them back)" % [c.prepared_at(1), c.slots_at(1)[0]], first])
	for p in parts:
		_section(spells_box, p[1])
		var grid := GridContainer.new()
		grid.columns = 3
		spells_box.add_child(grid)
		for id in p[2]:
			var cb := CheckBox.new()
			cb.text = GameData.spell(id).name
			cb.tooltip_text = Spellcasting.describe(Character.build(ch), id)
			cb.toggled.connect(func(_on): _changed())
			grid.add_child(cb)
			spell_checks[p[0]][id] = cb


## Widgets that depend on the class, species and background (skill lists, pickers,
## kits), rebuilt when the screen opens and when one of the three changes.
func _rebuild_for(ch: Dictionary) -> void:
	var cls: GameData.HeroClass = GameData.classes[ch["class"]]
	var sp: GameData.SpeciesSpec = GameData.species[ch["species"]]
	var grid := skill_grid
	for c in grid.get_children():
		c.queue_free()
		grid.remove_child(c)
	skill_checks.clear()
	for s in cls.skill_choices:
		var cb := CheckBox.new()
		cb.text = GameData.skill(s).name
		cb.toggled.connect(func(_on): _changed())
		grid.add_child(cb)
		skill_checks[s] = cb
	species_pickers = _pickers(species_box, "%s: choose %d more (%s)" % [sp.name, sp.skill_count, "any skill" if sp.skill_choices.size() >= GameData.skills.size() else ", ".join(sp.skill_choices.map(func(s): return GameData.skill(s).name))], sp.skill_count)
	for c in feat_box.get_children():
		c.queue_free()
		feat_box.remove_child(c)
	feat_option = null
	if not sp.feat_choices.is_empty():
		note(feat_box, "%s: Versatile (an Origin feat)" % sp.name, "Body")
		feat_option = _option(feat_box)
		for f in sp.feat_choices:
			feat_option.add_item(GameData.feats[f].name + (" (suggested)" if f == sp.feat else ""))
			feat_option.set_item_metadata(feat_option.item_count - 1, f)
		feat_option.item_selected.connect(func(_i): _changed())
	looks_picker.set_hero(str(ch["species"]), str(ch["class"]), hero_color, hero_name)
	ancestry_option.clear()
	ancestry_title.text = SpeciesTraits.ancestry_label(sp.id)
	ancestry_note.text = str(ANCESTRY_NOTES.get(sp.ancestry_trait, ""))
	for id in SpeciesTraits.ancestry_choices(str(ch["species"])):
		var a: Dictionary = sp.ancestries[id]
		var what := ""
		if sp.ancestry_trait == "draconic_ancestry":
			what = ": %s" % str(a.get("type", ""))
		elif sp.ancestry_trait == "fiendish_legacy" and GameData.spell(str(a.get("cantrip", ""))) != null:
			what = ": %s, %s" % [str(a.get("resistance", "")), GameData.spell(str(a["cantrip"])).name]
		ancestry_option.add_item("%s%s%s" % [a["name"], what, " (suggested)" if id == sp.ancestry_default else ""])
		ancestry_option.set_item_metadata(ancestry_option.item_count - 1, id)
		ancestry_option.set_item_tooltip(ancestry_option.item_count - 1, str(a.get("rule", "")))
	ancestry_box.visible = ancestry_option.item_count > 0
	feat_skill_pickers = []
	_rebuild_feat_skills(ch)
	_rebuild_spells(ch)
	expertise_pickers = _pickers(expertise_box, "Expertise: %d of your skills count your proficiency twice" % cls.expertise_count, cls.expertise_count)
	equipment_option.clear()
	for id in cls.kits:
		var k: GameData.Kit = cls.kits[id]
		equipment_option.add_item("%s: %s" % [str(id).to_upper(), k.name if k.name != "" else _kit_text(k)])
		equipment_option.set_item_metadata(equipment_option.item_count - 1, id)
	equipment_note.text = "Each class also offers a purse of gold instead; it is left out, because gold buys nothing yet." if cls.kits.size() == 1 \
		else "Each option is one of the SRD's starting kits (the purse of gold is left out: gold buys nothing yet)."
	calling_option.clear()
	calling_key = "style" if GameData.tricks.class_styles.has(cls.id) else ("order" if GameData.tricks.class_orders.has(cls.id) else "")
	if calling_key != "":
		var table: Dictionary = GameData.tricks.class_styles if calling_key == "style" else GameData.tricks.class_orders
		var specs: Dictionary = GameData.tricks.styles if calling_key == "style" else GameData.tricks.orders
		calling_label.text = "Fighting Style" if calling_key == "style" else "Divine Order"
		for id in table[cls.id]["choices"]:
			calling_option.add_item("%s%s" % [specs[id]["name"], " (suggested)" if id == table[cls.id]["default"] else ""])
			calling_option.set_item_metadata(calling_option.item_count - 1, id)
			calling_option.set_item_tooltip(calling_option.item_count - 1, str(specs[id]["rule"]))
	calling_label.get_parent().visible = calling_key != ""


## Skilled's picks: one picker per skill a feat gives (the feat may change while open).
func _rebuild_feat_skills(ch: Dictionary) -> void:
	var extra := 0
	for f in Character._feats_of(ch):
		extra += f.extra_skills
	if extra == feat_skill_pickers.size():
		return
	for o in feat_skill_pickers:
		var row: Control = o.get_parent()
		row.queue_free()
		feat_box.remove_child(row)
	feat_skill_pickers = []
	for i in extra:
		var row := HBoxContainer.new()
		feat_box.add_child(row)
		sized(label(row, "Skilled %d" % (i + 1)), Vector2(100, 0))
		var o := _option(row)
		o.item_selected.connect(func(_i): _changed())
		feat_skill_pickers.append(o)


## `count` pickers under a heading in `box`, each "Picked for you" or one skill; the
## skill lists are filled by _sync().
func _pickers(box: VBoxContainer, title: String, count: int) -> Array:
	for c in box.get_children():
		c.queue_free()
		box.remove_child(c)
	var out: Array = []
	if count <= 0:
		return out
	note(box, title, "Body")
	for i in count:
		var o := _option(box)
		o.item_selected.connect(func(_i): _changed())
		out.append(o)
	return out


# --- opening, closing and steps ----------------------------------------------------------

## Opens on `start_step` (an index or a STEPS id) with `choice` (its `looks` too); the hero
## card shows `name` in player colour `color`.
func open(choice: Dictionary, start_step: Variant = 0, name: String = "", color: int = 0) -> void:
	hero_name = name
	hero_color = color
	current = Character.choice(choice)
	looks_picker.set_hero(str(current["species"]), str(current["class"]), hero_color, hero_name)
	looks_picker.set_looks(choice.get("looks"))   # 0.9.0: unknown parts take the defaults; kept beside `current`
	_rebuild_for(current)
	heading.text = "Make your hero"
	_sync()
	visible = true
	_fit()
	show_step(_index(str(start_step)) if typeof(start_step) == TYPE_STRING else int(start_step))


func close() -> void:
	if not visible:
		return
	visible = false
	closed.emit()


func _done() -> void:
	visible = false
	done.emit(current.duplicate(true).merged({"looks": looks_picker.get_looks()}, true))   # the build and the looks


func _quick() -> void:
	visible = false
	var quick := {"class": current["class"], "species": current["species"], "background": current["background"],
		"looks": looks_picker.get_looks()}   # the build is suggested again; the looks stay
	if current.has("kit_roll"):
		quick["kit_roll"] = current["kit_roll"]   # and so does the rolled kit (0.11.0 T4)
	done.emit(quick)


static func _index(id: String) -> int:
	for i in STEPS.size():
		if STEPS[i][0] == id:
			return i
	return 0


func step_id() -> String:
	return str(STEPS[step][0])


## Whether step `i` has anything to pick (Spells only for a caster).
func step_open(i: int) -> bool:
	return not (STEPS[i][0] == "spells" and GameData.caster(str(current.get("class", ""))) == null)


## The open step `by` steps on from this one (skipping closed ones), or this one at an end.
func _neighbour(by: int) -> int:
	var i := step + by
	while i >= 0 and i < STEPS.size() and not step_open(i):
		i += by
	return i if i >= 0 and i < STEPS.size() else step


## Shows step `i` (a closed one shows the next open step) and focuses its first control.
func show_step(i: int) -> void:
	i = clampi(i, 0, STEPS.size() - 1)
	if not step_open(i):
		i = clampi(i + 1, 0, STEPS.size() - 1)
	step = i
	for k in pages.size():
		pages[k].visible = k == i
	_update_steps()
	if not visible:
		return
	_scroll_to_top.call_deferred()
	focus_first(_focusables(pages[i]) + [next_button, done_button])


func _update_steps() -> void:
	for k in step_buttons.size():
		step_buttons[k].set_pressed_no_signal(k == step)
	subheading.text = STEPS[step][2]
	back_button.disabled = _neighbour(-1) == step
	next_button.visible = _neighbour(1) != step
	done_button.theme_type_variation = "LargePrimary" if step_id() == "done" else "Large"


## The focusable controls of a page, in tree order; on a card step the picked card first.
func _focusables(root: Node) -> Array:
	var out: Array = []
	var picked: Array = []
	for n in root.find_children("*", "Control", true, false):
		var c := n as Control
		if c.focus_mode != Control.FOCUS_NONE and c.is_visible_in_tree() and not (c is BaseButton and c.disabled):
			out.append(c)
			if c is ChoiceCard and c.button_pressed:
				picked.append(c)
	return picked + out


func _scroll_to_top() -> void:
	await get_tree().process_frame
	scroll.scroll_vertical = 0


func _unhandled_input(event: InputEvent) -> void:
	if not is_visible_in_tree():
		return
	if UiScreen.is_back(event):
		close()
		get_viewport().set_input_as_handled()
		return
	var by := 0
	if event is InputEventJoypadButton and event.pressed:
		if event.button_index == JOY_BUTTON_LEFT_SHOULDER:
			by = -1
		elif event.button_index == JOY_BUTTON_RIGHT_SHOULDER:
			by = 1
	elif event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_PAGEUP:
			by = -1
		elif event.keycode == KEY_PAGEDOWN:
			by = 1
	if by != 0:
		show_step(_neighbour(by))
		get_viewport().set_input_as_handled()


## The panel is at most 1180 px wide (at scale 1), centred; the hero card on the left, the
## step on the right; cards in as many columns as fit (each at least CARD_MIN).
func _fit() -> void:
	var margin := 16.0 * ui_scale
	var width := minf(1180.0 * ui_scale, size.x - 2 * margin)
	var side := maxf(margin, (size.x - width) / 2.0)
	var top := minf(margin, size.y * 0.03)
	panel.offset_left = side
	panel.offset_right = -side
	panel.offset_top = top
	panel.offset_bottom = -top
	# a narrow window at a big scale: the step keeps its room, the hero card steps aside
	var room := width - 2 * 14.0 * ui_scale
	var hero_w := HERO_WIDTH * ui_scale
	var show_card := room - hero_w >= 560.0 * ui_scale
	hero_scroll.visible = show_card
	var page_w := room - (hero_w + 14.0 * ui_scale if show_card else 0.0) - 14.0 * ui_scale   # a scroll bar
	skills_row.columns = 2 if page_w >= 760.0 * ui_scale else 1
	skill_grid.columns = 2 if page_w >= 520.0 * ui_scale else 1
	# 0.10.0 (Open Sans is wider): when the steps would wrap to a second row beside the title,
	# the title steps aside so a short window keeps the room for the step's cards
	var steps_w := 6.0 * ui_scale * (step_buttons.size() - 1)
	for b in step_buttons:
		steps_w += b.get_combined_minimum_size().x
	var header_sep := 2.0 * float(get_theme_constant("separation", "HBoxContainer"))
	heading.visible = room - cancel_button.get_combined_minimum_size().x - header_sep - heading.get_combined_minimum_size().x >= steps_w
	var gap := 10.0 * ui_scale
	for g in card_grids:
		g.columns = clampi(floori((page_w + gap) / (CARD_MIN * ui_scale + gap)), 1, 4)
		var w := floorf((page_w - gap * (g.columns - 1)) / g.columns) - 1.0
		for c in g.get_children():
			c.custom_minimum_size.x = maxf(0.0, w)


# --- the choice -------------------------------------------------------------------------

func _pick_species(id: String) -> void:
	var raw := current.duplicate(true)
	raw["species"] = id
	raw.erase("ancestry")
	_reset(Character.choice(raw))


func _pick_class(id: String) -> void:
	_reset(Character.choice(Character.suggested(id).merged({"species": current["species"], "background": current["background"]}, true)))


func _pick_background(id: String) -> void:
	var raw := current.duplicate(true)
	raw["background"] = id
	_reset(Character.choice(raw))


## Picks a species, class or background as a click on its card would ("species", "orc").
func pick(kind: String, id: String) -> void:
	match kind:
		"species": _pick_species(id)
		"class": _pick_class(id)
		"background": _pick_background(id)


## The class, species or background changed: rebuild what depends on them, keep the step.
func _reset(ch: Dictionary) -> void:
	current = ch
	_rebuild_for(current)
	_sync()
	_fit()
	_update_steps()


## "" (the class's suggestion), "array" or "pointbuy".
func set_method(m: String) -> void:
	if _syncing:
		return
	if m == "":
		current.erase("method")
		current.erase("scores")
	else:
		# Start from the scores on screen when they fit the new method (the class's
		# assignment is a valid array and costs exactly 27 points), else from the class's.
		var scores := Character.base_scores(current)
		if Character._scores(scores, m).is_empty():
			scores = GameData.classes[current["class"]].abilities.duplicate()
		current["scores"] = scores
		current["method"] = m
	_changed()


## Minus (-1) or plus (+1) on an ability: point buy steps the score by one; the array
## swaps it with the ability that has the next score up or down.
func _step_score(a: String, by: int) -> void:
	var to := next_score(a, by)
	if to >= 0:
		_on_score(a, to)


## The score `a` would take with minus (-1) or plus (+1) now, or -1 when the button does nothing.
func next_score(a: String, by: int) -> int:
	var method := str(current.get("method", ""))
	var base := Character.base_scores(current)
	var v := int(base[a])
	if method == "pointbuy":
		var costs: Dictionary = GameData.heroes.point_costs
		var to := v + by
		if not costs.has(to):
			return -1
		if Character.point_cost(base) - int(costs[v]) + int(costs[to]) > GameData.heroes.point_buy_budget:
			return -1
		return to
	if method == "array":
		var values: Array = GameData.heroes.standard_array.duplicate()
		values.sort()
		var i := values.find(v) + by
		return int(values[i]) if i >= 0 and i < values.size() else -1
	return -1


func _on_score(a: String, value: int) -> void:
	if _syncing or not current.has("scores"):
		return
	var scores: Dictionary = current["scores"].duplicate()
	if current.get("method") == "array":
		for b in scores:   # the array is a permutation: the ability that had this value takes ours
			if b != a and int(scores[b]) == value:
				scores[b] = scores[a]
				break
	scores[a] = value
	if current.get("method") == "pointbuy":
		var cost := Character.point_cost(scores)
		if cost < 0 or cost > GameData.heroes.point_buy_budget:
			_sync()   # over the budget: the score stays (plus is dimmed for such scores)
			return
	current["scores"] = scores
	_changed()


## Reads the widgets into a raw choice, clamps it and shows what it kept.
func _changed() -> void:
	if _syncing:
		return
	var raw := {"class": current["class"], "species": current["species"], "background": current["background"]}
	if current.has("method"):
		raw["method"] = current["method"]
		raw["scores"] = current["scores"]
	var inc = increase_option.get_item_metadata(increase_option.selected) if increase_option.selected >= 0 else null
	if typeof(inc) == TYPE_DICTIONARY:
		raw["increase"] = inc
	var picks: Array = []
	for s in skill_checks:
		if skill_checks[s].button_pressed and not skill_checks[s].disabled:
			picks.append(s)
	raw["skills"] = picks
	raw["species_skills"] = _picked(species_pickers)
	if feat_option and feat_option.selected >= 0:
		raw["feat"] = feat_option.get_item_metadata(feat_option.selected)
	raw["feat_skills"] = _picked(feat_skill_pickers)
	raw["expertise"] = _picked(expertise_pickers)
	if equipment_option.selected >= 0:
		raw["equipment"] = equipment_option.get_item_metadata(equipment_option.selected)
	if calling_key != "" and calling_option.selected >= 0:
		raw[calling_key] = calling_option.get_item_metadata(calling_option.selected)
	if ancestry_box.visible and ancestry_option.selected >= 0:
		raw["ancestry"] = ancestry_option.get_item_metadata(ancestry_option.selected)
	for part in spell_checks:
		var ids: Array = []
		for id in spell_checks[part]:
			var cb: CheckBox = spell_checks[part][id]
			if cb.button_pressed and not cb.disabled:
				ids.append(id)
		if not ids.is_empty():
			raw[part] = ids
	current = Character.choice(raw)
	_rebuild_feat_skills(current)
	_sync()


func _picked(pickers: Array) -> Array:
	var out: Array = []
	for o in pickers:
		var v := str(o.get_item_metadata(o.selected)) if o.selected >= 0 else ""
		if v != "":
			out.append(v)
	return out


func _show_hero() -> void:
	hero_card.show_hero(current, hero_name, looks_picker.get_looks(), hero_color)


## Sets every widget from `current` (the clamped choice) and updates the hero card.
func _sync() -> void:
	_syncing = true
	var ch := current
	var cls: GameData.HeroClass = GameData.classes[ch["class"]]
	var sp: GameData.SpeciesSpec = GameData.species[ch["species"]]
	var bg: GameData.BackgroundSpec = GameData.backgrounds[ch["background"]]
	for pair in [[species_cards, "species"], [class_cards, "class"], [background_cards, "background"]]:
		for id in pair[0]:
			pair[0][id].set_picked(id == str(ch[pair[1]]))
	var method := str(ch.get("method", ""))
	for m in method_buttons:
		method_buttons[m].set_pressed_no_signal(m == method)
	# scores
	var base := Character.base_scores(ch)
	var fin := Character.final_abilities(ch)
	var inc := Character.increase_of(ch)
	var costs: Dictionary = GameData.heroes.point_costs
	var spent := Character.point_cost(base)
	for a in Rules.ABILITIES:
		score_labels[a].text = str(int(base[a]))
		for pair in [[minus_buttons[a], -1], [plus_buttons[a], 1]]:
			var b: Button = pair[0]
			var to := next_score(a, pair[1])
			b.disabled = to < 0
			b.focus_mode = Control.FOCUS_NONE if method == "" else Control.FOCUS_ALL
			var sign := "−" if pair[1] < 0 else "+"
			if method == "pointbuy" and to >= 0:
				var delta := absi(int(costs[to]) - int(costs[int(base[a])]))
				b.text = "%s %d pt" % [sign, delta]
				b.tooltip_text = "%d: %d points in all" % [to, int(costs[to])]
			elif method == "array" and to >= 0:
				b.text = "%s %d" % [sign, to]
				b.tooltip_text = "Swap with the ability that has %d" % to
			else:
				b.text = sign
				b.tooltip_text = "Pick Standard array or Point buy to change the scores." if method == "" else ""
		var d := int(inc.get(a, 0))
		final_labels[a].text = "%s= %d (%+d)" % [("+%d " % d) if d > 0 else "", int(fin[a]), Rules.ability_modifier(int(fin[a]))]
	match method:
		"pointbuy":
			points_label.text = "Points left: %d of %d. Scores 8 to 15; 14 costs 7, 15 costs 9." % [GameData.heroes.point_buy_budget - spent, GameData.heroes.point_buy_budget]
		"array":
			points_label.text = "Give each ability one of 15, 14, 13, 12, 10, 8: minus and plus swap two scores."
		_:
			points_label.text = "The %s's suggested scores. Pick Standard array or Point buy to change them." % cls.name
	increase_option.clear()
	increase_option.add_item("Best for a %s (picked for you)" % cls.name)
	increase_option.set_item_metadata(0, null)
	increase_option.select(0)
	for option in Character.increase_options(bg.id):
		var parts: Array = []
		var over := false
		for a in option:
			parts.append("+%d %s" % [option[a], Rules.ABILITY_NAMES[a].left(3)])
			over = over or int(base[a]) + int(option[a]) > GameData.heroes.max_ability_score
		increase_option.add_item(", ".join(parts))
		increase_option.set_item_metadata(increase_option.item_count - 1, option)
		increase_option.set_item_disabled(increase_option.item_count - 1, over)
		if ch.has("increase") and option == ch["increase"]:
			increase_option.select(increase_option.item_count - 1)
	# skills: background, then class picks, species, Skilled (as Character builds them)
	var known: Array = bg.skills.duplicate()
	var picks: Array = ch.get("skills", [])
	for s in skill_checks:
		var cb: CheckBox = skill_checks[s]
		cb.set_pressed_no_signal(s in picks or s in bg.skills)
		cb.disabled = s in bg.skills or (picks.size() >= cls.skill_count and not s in picks)
		cb.focus_mode = Control.FOCUS_NONE if s in bg.skills else Control.FOCUS_ALL
		cb.tooltip_text = "Already yours from your background." if s in bg.skills else ""
		cb.text = GameData.skill(s).name + (" (background)" if s in bg.skills else "")
	known.append_array(picks)
	var left := cls.skill_count - picks.size()
	skill_count_label.text = "%s: choose %d" % [cls.name, cls.skill_count]
	skills_note.text = "From your background (%s): %s.%s" % [bg.name, ", ".join(bg.skills.map(func(s): return GameData.skill(s).name)),
		(" %d left: picked for you if you leave them." % left) if left > 0 else ""]
	known = _fill(species_pickers, ch.get("species_skills", []), sp.skill_choices, known)
	if feat_option:
		var want := str(ch.get("feat", sp.feat))
		for i in feat_option.item_count:
			if str(feat_option.get_item_metadata(i)) == want:
				feat_option.select(i)
			var f := str(feat_option.get_item_metadata(i))
			feat_option.set_item_disabled(i, f != sp.feat and not Character._feat_allowed(sp, bg, f))
	known = _fill(feat_skill_pickers, ch.get("feat_skills", []), GameData.skills.keys(), known)
	var b := Character.build(ch)
	_fill(expertise_pickers, ch.get("expertise", []), b["skills"], [])
	for i in equipment_option.item_count:
		if str(equipment_option.get_item_metadata(i)) == str(ch.get("equipment", "a")):
			equipment_option.select(i)
	if calling_key != "":
		var picked := Character.style_of(cls.id, ch) if calling_key == "style" else Character.order_of(cls.id, ch)
		for i in calling_option.item_count:
			if str(calling_option.get_item_metadata(i)) == picked:
				calling_option.select(i)
	if ancestry_box.visible:
		var a := SpeciesTraits.ancestry_of(ch)
		for i in ancestry_option.item_count:
			if str(ancestry_option.get_item_metadata(i)) == a:
				ancestry_option.select(i)
	_sync_spells(b)
	preview_label.text = preview(ch)
	rolled_label.text = "\n".join(Loot.choice_lines(ch, world_id))
	_syncing = false
	_show_hero()


## The spell checkboxes from the hero the choice builds: what it knows is ticked; a full list
## greys out the rest; the class's own ranged cantrip (F) is always known; a Wizard prepares
## only from its spellbook.
func _sync_spells(b: Dictionary) -> void:
	var c := GameData.caster(str(b["class_id"]))
	if c == null:
		return
	var have := {"cantrips": b.get("cantrips", []), "spellbook": b.get("spellbook", []), "spells": b.get("prepared", [])}
	var most := {"cantrips": c.cantrips_at(1) + Spellcasting.extra_cantrips(c.id, b), "spellbook": c.spellbook, "spells": c.prepared_at(1)}
	var fixed := Character.kit(b).ranged
	for part in spell_checks:
		for id in spell_checks[part]:
			var cb: CheckBox = spell_checks[part][id]
			var on: bool = id in have[part]
			cb.set_pressed_no_signal(on)
			cb.disabled = (part == "cantrips" and id == fixed) or (not on and have[part].size() >= int(most[part])) \
				or (part == "spells" and c.spellbook > 0 and not (id in have["spellbook"]))
			if part == "cantrips" and id == fixed:
				cb.tooltip_text = "Always known: your class's ranged option (F). " + Spellcasting.describe(b, id)


## Fills each picker with "Picked for you" and the skills of `from` not in `known`,
## selects the hand-picked ones in order; returns `known` plus those picks.
func _fill(pickers: Array, picks: Array, from: Array, known: Array) -> Array:
	var out := known.duplicate()
	out.append_array(picks)
	for i in pickers.size():
		var o: OptionButton = pickers[i]
		o.clear()
		o.add_item(PICKED)
		o.set_item_metadata(0, "")
		o.select(0)
		var mine := str(picks[i]) if i < picks.size() else ""
		for s in from:
			if s in known or (s in picks and s != mine):
				continue
			o.add_item(GameData.skill(s).name)
			o.set_item_metadata(o.item_count - 1, s)
			if s == mine:
				o.select(o.item_count - 1)
	return out


static func _first_sentence(text: String) -> String:
	var i := text.find(". ")
	return text.left(i + 1) if i > 0 else text


static func _kit_text(k: GameData.Kit) -> String:
	var parts: Array = []
	if k.armor != "":
		parts.append(GameData.armor[k.armor].name)
	if k.shield:
		parts.append("Shield")
	parts.append(GameData.weapons[k.weapon].name.capitalize())
	if GameData.weapons.has(k.ranged):
		parts.append(GameData.weapons[k.ranged].name.capitalize())
	return ", ".join(parts)


## What the hero will be, in a few lines: the numbers Character.build() gives.
static func preview(ch: Dictionary) -> String:
	var b := Character.build(ch)
	var bg: GameData.BackgroundSpec = GameData.backgrounds[b["background"]]
	var gear := Character.kit(b)
	var armor_name: String = GameData.armor[gear.armor].name if gear.armor != "" else "no armor"
	var lines: Array = []
	lines.append("%s, %s" % [Character.title(b), bg.name])
	lines.append("HP %d · AC %d (%s%s) · Speed %d ft · Initiative %+d" % [b["hp"], b["ac"], armor_name, ", shield" if gear.shield else "",
		int(b["speed"]) * GameData.heroes.feet_per_square, Character.initiative_bonus(b)])
	var attacks := "%s %+d (%s)" % [str(b["weapon"]).capitalize(), b["attack_bonus"], b["damage"]]
	var r := Character.ranged_option(b)
	if not r.is_empty():
		if r["kind"] == "save":
			attacks += " · %s: DC %d %s save, %s (%d ft)" % [r["name"], r["dc"], Rules.ABILITY_NAMES.get(r["save"], r["save"]), r["damage"], r["normal_ft"]]
		else:
			var reach := "%d ft" % r["normal_ft"] if r["normal_ft"] == r["long_ft"] else "%d/%d ft" % [r["normal_ft"], r["long_ft"]]
			attacks += " · %s %+d (%s, %s)" % [str(r["name"]).capitalize(), r["bonus"], r["damage"], reach]
	if Character.sneak_attack_dice(b) != "":
		attacks += " · Sneak Attack %s" % Character.sneak_attack_dice(b)
	lines.append(attacks)
	var scores: Array = []
	for a in Rules.ABILITIES:
		scores.append("%s %d" % [Rules.ABILITY_NAMES[a].left(3), b["abilities"][a]])
	lines.append(" ".join(scores))
	var names: Array = []
	for s in b["skills"]:
		names.append(GameData.skill(s).name + (" (expert)" if s in b["expertise"] else ""))
	lines.append("Skills: " + ", ".join(names))
	var feats: Array = Character._feats_of(ch).map(func(f): return f.name)
	lines.append("Feats: " + ", ".join(feats) + (" · Second Wind ×%d" % b["second_wind"] if int(b["second_wind"]) > 0 else ""))
	if b.has("slots"):
		lines.append("Spells (%d slots, DC %d, %+d): %s" % [int(b["slots"][0]), Spellcasting.save_dc(b), Spellcasting.attack_bonus(b),
			", ".join(Spellcasting.known(b).map(func(id): return GameData.spell(id).name))])
	var traits := SpeciesTraits.traits_line(ch)   # 0.9.0: what the species gives, played or listed
	if traits != "":
		lines.append(traits)
	return "\n".join(lines)
