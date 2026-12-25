class_name HeroCreator
extends UiScreen
## Character creation by hand (roadmap M1; SRD 5.2.1 Character Creation, level 1),
## opened from the title's "Your hero" card with Customize. The card picks class,
## species and background; this screen picks the rest:
##
##   Ability scores  the class's suggestion, the standard array in your own order, or
##                   point buy (27 points, 8 to 15) with the points left shown live;
##                   then the background's increase (+2/+1 or +1/+1/+1 of its three)
##   Skills          the class's picks (checkboxes, at most its count), the species'
##                   pick (Keen Senses, Skillful), Versatile's Origin feat and, with
##                   Skilled, its three skills; a Rogue's two Expertise skills
##   Gear            the class's starting-equipment options (gold buys nothing yet)
##   Preview         HP, AC, attacks, skills, from Character.build() of the choice
##
## Every widget writes a raw choice that goes through Character.choice(), the same
## clamp a friend's hello gets, and the widgets are then set from what it kept: what
## you see is always what you get. Anything left on "picked for you" is the suggested
## build's pick. Done hands the choice back (`done`); Back and Esc (or B) drop the edits
## (`closed`); "Quick build" hands back {class, species, background} alone. The looks
## (0.9.0: LooksPicker, the "Looks" card) ride along in what Done and Quick build hand back
## (`looks`); `current` holds the rules' choice only.

signal done(choice: Dictionary)
signal closed

const PICKED := "Picked for you"
const METHOD_LABELS := [["", "Class suggestion (standard array)"], ["array", "Standard array, your order"], ["pointbuy", "Point buy (27 points)"]]

var current: Dictionary = {}   # the clamped choice being edited
var panel: PanelContainer
var scroll: ScrollContainer
var flow: HFlowContainer
var heading: Label
var subheading: Label
var method_option: OptionButton
var points_label: Label
var score_options := {}     # ability -> OptionButton
var final_labels := {}      # ability -> Label ("+2 = 17 (+3)")
var increase_option: OptionButton
var skills_note: Label
var skill_checks := {}      # skill id -> CheckBox (the class's list)
var skill_count_label: Label
var skill_grid: GridContainer
var species_box: VBoxContainer
var species_pickers: Array = []   # OptionButtons
var feat_box: VBoxContainer
var feat_option: OptionButton
var feat_skill_pickers: Array = []
var expertise_box: VBoxContainer
var expertise_pickers: Array = []
var equipment_option: OptionButton
var equipment_note: Label
## 0.8.0 T3: a Fighter's Fighting Style or a Cleric's Divine Order (hidden for other classes)
var calling_label: Label
var calling_option: OptionButton
var calling_key := ""   # "style", "order" or ""
var spells_card: Control                 # a Cleric's or Wizard's spells (0.8.0); hidden for others
var spells_box: VBoxContainer
var spell_checks := {"cantrips": {}, "spellbook": {}, "spells": {}}   # part -> spell id -> CheckBox
var looks_picker: LooksPicker           # 0.9.0 T5: how the hero looks (T4 moves it to the Looks step)
var ancestry_box: VBoxContainer          # a Goliath's Giant Ancestry (hidden for other species)
var ancestry_option: OptionButton
var preview_label: Label
var quick_button: Button
var back_button: Button
var done_button: Button
var cards: Array = []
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
	subheading = note(header, "")
	subheading.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	subheading.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	scroll = ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	outer.add_child(scroll)
	flow = HFlowContainer.new()
	flow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(flow)
	_build_looks(flow)
	_build_scores(flow)
	_build_skills(flow)
	_build_spells(flow)
	_build_gear(flow)
	_build_preview(flow)
	var footer := HBoxContainer.new()
	footer.alignment = BoxContainer.ALIGNMENT_END
	outer.add_child(footer)
	quick_button = button(footer, "Quick build", _quick)
	quick_button.tooltip_text = "Forget the hand-picked parts: the class's suggested build."
	back_button = button(footer, "Back", close)
	done_button = button(footer, "Done", _done, "Primary")
	sized(quick_button, Vector2(150, 40))
	sized(back_button, Vector2(120, 40))
	sized(done_button, Vector2(160, 40))
	resized.connect(_fit)
	ui_scale_changed.connect(func(_s): _fit())
	visible = false


# --- building -------------------------------------------------------------------------

func _card(parent: Control, title: String) -> VBoxContainer:
	var box := card(parent, title, 360)
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.get_parent().size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cards.append(box.get_parent())
	return box


func _option(parent: Control) -> OptionButton:
	var o := OptionButton.new()
	o.fit_to_longest_item = false
	o.clip_text = true
	o.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(o)
	return o


## 0.9.0 T5: the looks picker (LooksPicker) in a card of its own, and the species' choice
## (a Goliath's Giant Ancestry) under it.
func _build_looks(parent: Control) -> void:
	var box := _card(parent, "Looks")
	box.get_parent().custom_minimum_size.x = 0
	looks_picker = LooksPicker.new()
	box.add_child(looks_picker)
	ui_scale_changed.connect(looks_picker.set_ui_scale)
	ancestry_box = VBoxContainer.new()
	box.add_child(ancestry_box)
	label(ancestry_box, "Giant Ancestry (Goliath)")
	ancestry_option = _option(ancestry_box)
	ancestry_option.item_selected.connect(func(_i): _changed())


func _build_scores(parent: Control) -> void:
	var box := _card(parent, "Ability scores")
	label(box, "Method")
	method_option = _option(box)
	for m in METHOD_LABELS:
		method_option.add_item(m[1])
		method_option.set_item_metadata(method_option.item_count - 1, m[0])
	method_option.item_selected.connect(func(_i): _on_method())
	points_label = note(box, "")
	var grid := GridContainer.new()
	grid.columns = 3
	box.add_child(grid)
	for a in Rules.ABILITIES:
		var l := label(grid, Rules.ABILITY_NAMES[a])
		sized(l, Vector2(110, 0))
		var o := _option(grid)
		sized(o, Vector2(96, 0))
		o.item_selected.connect(func(i): _on_score(a, int(o.get_item_metadata(i))))
		score_options[a] = o
		final_labels[a] = label(grid, "")
		final_labels[a].size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label(box, "Background increase")
	increase_option = _option(box)
	increase_option.item_selected.connect(func(_i): _changed())
	note(box, "Your background raises one of its three abilities by 2 and another by 1, or all three by 1 (never above 20).")


func _build_skills(parent: Control) -> void:
	var box := _card(parent, "Skills")
	skills_note = note(box, "")
	skill_count_label = label(box, "")
	skill_grid = GridContainer.new()
	skill_grid.columns = 2
	box.add_child(skill_grid)
	species_box = VBoxContainer.new()
	box.add_child(species_box)
	feat_box = VBoxContainer.new()
	box.add_child(feat_box)
	expertise_box = VBoxContainer.new()
	box.add_child(expertise_box)


func _build_spells(parent: Control) -> void:
	spells_box = _card(parent, "Spells")
	spells_card = spells_box.get_parent()


## The spell checkboxes for the class (Spellcasting.clamp_choice() keeps what is allowed):
## cantrips, a Wizard's spellbook, the level 1 spells prepared.
func _rebuild_spells(ch: Dictionary) -> void:
	for c in spells_box.get_children():
		if c is Label and c.text == "Spells":
			continue
		c.queue_free()
		spells_box.remove_child(c)
	for part in spell_checks:
		spell_checks[part] = {}
	var c := GameData.caster(str(ch["class"]))
	spells_card.visible = c != null
	if c == null:
		return
	var first: Array = Spellcasting.class_list(c.id, false).filter(func(id): return GameData.spell(id).level <= c.max_spell_level(1))
	var parts := [["cantrips", "Cantrips: %d (cast at will)" % (c.cantrips_at(1) + Spellcasting.extra_cantrips(c.id, ch)), Spellcasting.class_list(c.id, true)]]
	if c.spellbook > 0:
		parts.append(["spellbook", "Spellbook: %d level 1 spells" % c.spellbook, first])
	parts.append(["spells", "Prepared: %d level 1 spells (%d slots; a long rest brings them back)" % [c.prepared_at(1), c.slots_at(1)[0]], first])
	for p in parts:
		label(spells_box, p[1])
		var grid := GridContainer.new()
		grid.columns = 2
		spells_box.add_child(grid)
		for id in p[2]:
			var cb := CheckBox.new()
			cb.text = GameData.spell(id).name
			cb.tooltip_text = Spellcasting.describe(Character.build(ch), id)
			cb.toggled.connect(func(_on): _changed())
			grid.add_child(cb)
			spell_checks[p[0]][id] = cb


func _build_gear(parent: Control) -> void:
	var box := _card(parent, "Starting equipment")
	equipment_option = _option(box)
	equipment_option.item_selected.connect(func(_i): _changed())
	equipment_note = note(box, "")
	calling_label = label(box, "")
	calling_option = _option(box)
	calling_option.item_selected.connect(func(_i): _changed())


func _build_preview(parent: Control) -> void:
	var box := _card(parent, "Your hero")
	preview_label = note(box, "", "Label")


## Widgets that depend on the class, species and background (skill lists, pickers,
## kits), rebuilt each time the screen opens.
func _rebuild_for(ch: Dictionary) -> void:
	var cls: GameData.HeroClass = GameData.classes[ch["class"]]
	var sp: GameData.SpeciesSpec = GameData.species[ch["species"]]
	var bg: GameData.BackgroundSpec = GameData.backgrounds[ch["background"]]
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
	skills_note.text = "From your background (%s): %s." % [bg.name, ", ".join(bg.skills.map(func(s): return GameData.skill(s).name))]
	species_pickers = _pickers(species_box, "%s: choose %d more (%s)" % [sp.name, sp.skill_count, "any skill" if sp.skill_choices.size() >= GameData.skills.size() else ", ".join(sp.skill_choices.map(func(s): return GameData.skill(s).name))], sp.skill_count)
	for c in feat_box.get_children():
		c.queue_free()
		feat_box.remove_child(c)
	feat_option = null
	if not sp.feat_choices.is_empty():
		label(feat_box, "%s: Versatile (an Origin feat)" % sp.name)
		feat_option = _option(feat_box)
		for f in sp.feat_choices:
			feat_option.add_item(GameData.feats[f].name + (" (suggested)" if f == sp.feat else ""))
			feat_option.set_item_metadata(feat_option.item_count - 1, f)
		feat_option.item_selected.connect(func(_i): _changed())
	looks_picker.set_hero(str(ch["species"]), str(ch["class"]), 0, "")
	ancestry_option.clear()
	for id in SpeciesTraits.ancestry_choices(str(ch["species"])):
		var a: Dictionary = sp.ancestries[id]
		ancestry_option.add_item("%s%s" % [a["name"], " (suggested)" if id == sp.ancestry_default else ""])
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
		calling_label.text = "Fighting Style (level 1)" if calling_key == "style" else "Divine Order (level 1)"
		for id in table[cls.id]["choices"]:
			calling_option.add_item("%s%s: %s" % [specs[id]["name"], " (suggested)" if id == table[cls.id]["default"] else "", specs[id]["rule"]])
			calling_option.set_item_metadata(calling_option.item_count - 1, id)
	calling_label.visible = calling_key != ""
	calling_option.visible = calling_key != ""
	for o in score_options.values():
		o.clear()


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
		sized(label(row, "Skilled %d" % (i + 1)), Vector2(110, 0))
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
	label(box, title)
	for i in count:
		var o := _option(box)
		o.item_selected.connect(func(_i): _changed())
		out.append(o)
	return out


# --- opening and closing ---------------------------------------------------------------

func open(choice: Dictionary) -> void:
	current = Character.choice(choice)
	_rebuild_for(current)
	looks_picker.set_looks(choice.get("looks"))   # 0.9.0: unknown parts take the defaults; kept beside `current`
	heading.text = "Make your hero"
	_sync()
	visible = true
	_fit()
	focus_first([method_option])
	_scroll_to_top.call_deferred()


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
	done.emit({"class": current["class"], "species": current["species"], "background": current["background"],
		"looks": looks_picker.get_looks()})   # the build is suggested again; the looks stay


func _scroll_to_top() -> void:
	await get_tree().process_frame
	scroll.scroll_vertical = 0


func _unhandled_input(event: InputEvent) -> void:
	if is_visible_in_tree() and UiScreen.is_back(event):
		close()
		get_viewport().set_input_as_handled()


## The panel is at most 1100 px wide (at scale 1), centred; the cards sit two (or
## more) to a row when each gets 360 px, else one above the other.
func _fit() -> void:
	var margin := 20.0 * ui_scale
	var width := minf(1100.0 * ui_scale, size.x - 2 * margin)
	var side := maxf(margin, (size.x - width) / 2.0)
	var top := minf(margin, size.y * 0.03)
	panel.offset_left = side
	panel.offset_right = -side
	panel.offset_top = top
	panel.offset_bottom = -top
	var room := size.x - 2 * side - 2 * 14.0 * ui_scale - 16.0 * ui_scale   # panel margins and a scroll bar
	var gap := float(flow.get_theme_constant("h_separation"))
	var per_row := clampi(floori((room + gap) / (360.0 * ui_scale + gap)), 1, 2)
	var w := floorf((room - gap * (per_row - 1)) / per_row) - 2.0
	for c in cards:
		c.custom_minimum_size.x = maxf(0.0, w)


# --- the choice -------------------------------------------------------------------------

func _on_method() -> void:
	if _syncing:
		return
	var m := str(method_option.get_item_metadata(method_option.selected))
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
			_sync()   # over the budget: the score stays (the menu greys such scores out)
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


## Sets every widget from `current` (the clamped choice) and updates the preview.
func _sync() -> void:
	_syncing = true
	var ch := current
	var cls: GameData.HeroClass = GameData.classes[ch["class"]]
	var sp: GameData.SpeciesSpec = GameData.species[ch["species"]]
	var bg: GameData.BackgroundSpec = GameData.backgrounds[ch["background"]]
	var method := str(ch.get("method", ""))
	for i in method_option.item_count:
		if str(method_option.get_item_metadata(i)) == method:
			method_option.select(i)
	# scores
	var base := Character.base_scores(ch)
	var fin := Character.final_abilities(ch)
	var inc := Character.increase_of(ch)
	var costs: Dictionary = GameData.heroes.point_costs
	var spent := Character.point_cost(base)
	for a in Rules.ABILITIES:
		var o: OptionButton = score_options[a]
		o.clear()
		var values: Array = []
		if method == "pointbuy":
			values = costs.keys()
			values.sort()
			values.reverse()
		else:
			values = GameData.heroes.standard_array.duplicate()
			values.sort()
			values.reverse()
		for v in values:
			o.add_item(("%d (%d pt)" % [v, int(costs[v])]) if method == "pointbuy" else str(v))
			o.set_item_metadata(o.item_count - 1, int(v))
			if method == "pointbuy" and spent - int(costs.get(int(base[a]), 0)) + int(costs[v]) > GameData.heroes.point_buy_budget:
				o.set_item_disabled(o.item_count - 1, true)
			if int(v) == int(base[a]):
				o.select(o.item_count - 1)
		o.disabled = method == ""
		o.focus_mode = Control.FOCUS_NONE if o.disabled else Control.FOCUS_ALL
		var d := int(inc.get(a, 0))
		final_labels[a].text = "%s= %d (%+d)" % [("+%d " % d) if d > 0 else "", int(fin[a]), Rules.ability_modifier(int(fin[a]))]
	match method:
		"pointbuy":
			points_label.text = "Points left: %d of %d. Scores 8 to 15; 14 costs 7, 15 costs 9." % [GameData.heroes.point_buy_budget - spent, GameData.heroes.point_buy_budget]
		"array":
			points_label.text = "Give each ability one of 15, 14, 13, 12, 10, 8; picking a taken score swaps the two."
		_:
			points_label.text = "The %s's suggested assignment of the standard array." % cls.name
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
	skill_count_label.text = "%s: choose %d%s" % [cls.name, cls.skill_count, (" (%d left: picked for you if you leave them)" % left) if left > 0 else ""]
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
	# the header keeps the key numbers in view while the cards scroll
	subheading.text = "%s, %s · HP %d · AC %d · %s %+d" % [Character.title(b), bg.name, b["hp"], b["ac"], str(b["weapon"]).capitalize(), b["attack_bonus"]]
	_syncing = false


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
