class_name CharSheet
extends UiScreen
## The character sheet and inventory (I, pad right stick up; or click your own hero): one hero's
## class, species and background, abilities, defences, attacks, skills, features and what
## they carry, with a Use button for potions. Over the game, which goes on underneath
## (at a friend's table nothing waits for you). View only, like every screen: Use asks
## main.gd to send the `use_item` intent (`use_requested`). All the numbers come from
## `model()`, which reads the hero and Character / Rules, so tests check the sheet against
## the rules for every class (tests/test_main.gd `_test_char_sheet`).
##
## Keyboard and controller: the arrow keys / D-pad move between the buttons (Previous and
## Next hero, Close, each Use), Enter / A presses, Esc / B or the sheet key again closes.

signal use_requested(hero_id: String, item_index: int, target: String)
## The Rest card's Long rest button (main.gd sends the long_rest intent).
signal long_rest_requested(hero_id: String)
signal closed

const WIDTH := 980.0       # the panel at UI scale 1, at most (a margin all round)
const CARD_WIDTH := 300.0

var hero_id := ""
var panel: PanelContainer
var scroll: ScrollContainer
var flow: HFlowContainer
var title_label: Label
var portrait: TextureRect   # the paper doll (HeroLooks)
var sub_label: Label
var prev_button: Button
var next_button: Button
var close_button: Button
var use_buttons: Array[Button] = []
## main.gd sets this: which heroes this screen may act for ((id) -> bool).
var is_mine: Callable = func(_id: String) -> bool: return true
var _cards: Array = []
var _stick_down := false   # the sheet's stick binding is pushed (a push that opened the sheet doesn't close it)


func _init() -> void:
	super()
	mouse_filter = Control.MOUSE_FILTER_STOP   # the map underneath never gets these clicks
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.45)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(dim)
	panel = PanelContainer.new()
	add_child(panel)
	var outer := VBoxContainer.new()
	panel.add_child(outer)
	var header := HBoxContainer.new()
	outer.add_child(header)
	portrait = HeroLooks.make_rect(48)   # 0.9.0: the hero's paper doll
	header.add_child(portrait)
	var names := column(header)
	title_label = label(names, "", "Heading")
	title_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	sub_label = note(names, "")
	prev_button = button(header, "‹ Hero", func(): _step(-1), "Small")
	next_button = button(header, "Hero ›", func(): _step(1), "Small")
	close_button = button(header, "Close", close, "Small")
	for b in [prev_button, next_button, close_button]:
		b.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	scroll = ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	outer.add_child(scroll)
	flow = HFlowContainer.new()
	flow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(flow)
	resized.connect(_fit)
	ui_scale_changed.connect(func(_s): _fit())
	visible = false


func _fit() -> void:
	var margin := 24.0 * ui_scale
	var width := minf(WIDTH * ui_scale, size.x - 2 * margin)
	var side := maxf(margin, (size.x - width) / 2.0)
	var top := minf(margin, size.y * 0.04)
	panel.offset_left = side
	panel.offset_right = size.x - side
	panel.offset_top = top
	panel.offset_bottom = size.y - top
	# cards share the width: as many columns as fit, never wider than the panel
	var inner := width - 40.0 * ui_scale
	var cols := maxi(1, floori(inner / (CARD_WIDTH * ui_scale)))
	var w := floorf(inner / cols) - 10.0 * ui_scale
	for c in _cards:
		if is_instance_valid(c):
			c.custom_minimum_size.x = maxf(120.0, w)


func open(id: String) -> void:
	hero_id = id
	_stick_down = InputBindings.axis_held("sheet") if InputMap.has_action("sheet") else false
	visible = true
	refresh()
	_fit()
	focus_first(use_buttons.filter(func(b): return not b.disabled) + [close_button])


func close() -> void:
	if not visible:
		return
	visible = false
	get_viewport().gui_release_focus()   # game keys go back to the game
	closed.emit()


func _step(by: int) -> void:
	var order: Array = GameState.player_order
	if order.is_empty():
		return
	hero_id = str(order[posmod(order.find(hero_id) + by, order.size())])
	refresh()
	_fit()


func _unhandled_input(event: InputEvent) -> void:
	if not is_visible_in_tree():
		return
	if event is InputEventJoypadMotion:
		# the stick that opened the sheet (right stick up) closes it on a new push only
		if InputMap.has_action("sheet") and InputMap.event_is_action(event, "sheet"):
			var pushed := event.is_action_pressed("sheet")
			if pushed and not _stick_down:
				close()
			_stick_down = pushed
			get_viewport().set_input_as_handled()
		return
	if UiScreen.is_back(event) or event.is_action_pressed("sheet") or (InputMap.has_action("pause") and event.is_action_pressed("pause")):
		close()
		get_viewport().set_input_as_handled()
	elif event is InputEventKey or event is InputEventJoypadButton:
		get_viewport().set_input_as_handled()   # other game keys wait until the sheet is closed


func _gui_input(event: InputEvent) -> void:
	# a click beside the panel closes the sheet
	if event is InputEventMouseButton and event.pressed and not panel.get_global_rect().has_point(event.global_position):
		close()
		accept_event()


## Rebuilds the cards from the hero as it is now (main.gd calls it on every state change).
func refresh() -> void:
	if not GameState.players.has(hero_id):
		if GameState.player_order.is_empty():
			close()
			return
		hero_id = str(GameState.player_order[0])
	var had_focus := get_viewport().gui_get_focus_owner() if is_inside_tree() else null
	var focus_index := use_buttons.find(had_focus)
	var m := model(GameState.players[hero_id])
	title_label.text = m["title"]
	sub_label.text = m["subtitle"] + ("\n" + m["looks"] if m.get("looks", "") != "" else "")
	portrait.texture = HeroLooks.token(GameState.players[hero_id]) if GameState.players[hero_id].has("looks") else null
	prev_button.visible = GameState.player_order.size() > 1
	next_button.visible = prev_button.visible
	for c in flow.get_children():
		flow.remove_child(c)
		c.queue_free()
	_cards.clear()
	use_buttons.clear()
	_abilities_card(m)
	_defence_card(m)
	_attacks_card(m)
	_features_card(m)
	_spells_card(m)
	_inventory_card(m)
	_skills_card(m)
	_rest_card(m)
	_fit()
	if focus_index >= 0:
		var usable := use_buttons.filter(func(b): return not b.disabled)
		if not usable.is_empty():
			usable[mini(focus_index, usable.size() - 1)].grab_focus.call_deferred()
		else:
			close_button.grab_focus.call_deferred()


func _card(heading: String) -> VBoxContainer:
	var c := PanelContainer.new()
	c.theme_type_variation = "Card"
	flow.add_child(c)
	_cards.append(c)
	var box := VBoxContainer.new()
	c.add_child(box)
	label(box, heading, "Subheading")
	return box


func _pair(parent: Control, left: String, right: String, left_variation: String = "") -> void:
	var row := HBoxContainer.new()
	parent.add_child(row)
	var l := label(row, left, left_variation)
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var r := label(row, right)
	r.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	if right.length() > 18:   # a long value ("6500 XP (the highest level played)") wraps beside its name, never the name letter by letter
		r.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		r.size_flags_stretch_ratio = 1.6
		r.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART


func _abilities_card(m: Dictionary) -> void:
	var box := _card("Abilities")
	for a in m["abilities"]:
		var sv: Dictionary = m["saves"][a["id"]]
		_pair(box, "%s  %d" % [a["name"], a["score"]], "%+d   save %+d%s" % [a["mod"], sv["bonus"], " ●" if sv["proficient"] else "  "])
	note(box, "Proficiency Bonus %+d  ·  ● proficient saving throw" % m["proficiency"])


func _defence_card(m: Dictionary) -> void:
	var box := _card("Defence")
	for pair in m["defence"]:
		_pair(box, pair[0], pair[1])
	for line in m.get("conditions", []):
		note(box, line).autowrap_mode = TextServer.AUTOWRAP_WORD_SMART


func _attacks_card(m: Dictionary) -> void:
	var box := _card("Attacks")
	for a in m["attacks"]:
		_pair(box, a["name"], a["odds"])
		note(box, a["detail"])


func _features_card(m: Dictionary) -> void:
	var box := _card("Features")
	for f in m["features"]:
		note(box, f, "Label").autowrap_mode = TextServer.AUTOWRAP_WORD_SMART


## A caster's spells (0.8.0): slots, Concentration, cantrips and prepared spells with their numbers.
func _spells_card(m: Dictionary) -> void:
	if m["spells"].is_empty():
		return
	var sp: Dictionary = m["spells"]
	var box := _card("Spells")
	_pair(box, "Spell slots", sp["slots"])
	_pair(box, "Save DC, attack", "%d, %+d" % [sp["dc"], sp["attack"]])
	if sp["concentration"] != "":
		note(box, "Concentrating on %s" % sp["concentration"], "Label")
	for e in sp["list"]:
		note(box, e, "Note").autowrap_mode = TextServer.AUTOWRAP_WORD_SMART


## A long rest for the party (once per level of the deep, at the landing or the stairs down).
func _rest_card(m: Dictionary) -> void:
	var box := _card("Rest")
	note(box, "A long rest brings back all HP, Hit Point Dice and spell slots: once per level of the deep, at the landing or by the stairs down; something may come out of the dark.").autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	if m["mine"]:
		var b := button(box, "Long rest", func(): long_rest_requested.emit(hero_id), "Small")
		b.disabled = m["long_rest"] != ""
		b.tooltip_text = m["long_rest"]
		use_buttons.append(b)
		if m["long_rest"] != "":
			note(box, m["long_rest"]).autowrap_mode = TextServer.AUTOWRAP_WORD_SMART


func _skills_card(m: Dictionary) -> void:
	var box := _card("Skills")
	for s in m["skills"]:
		var mark := "  (expert)" if s["expert"] else ("  (trained)" if s["trained"] else "")
		_pair(box, s["name"] + mark, "%+d" % s["bonus"], "" if s["trained"] else "Note")
	note(box, "Trained: + Proficiency Bonus; expert: twice that.")


func _inventory_card(m: Dictionary) -> void:
	var box := _card("Carried")
	if m["inventory"].is_empty():
		note(box, "Nothing yet.")
	for it in m["inventory"]:
		var row := HBoxContainer.new()
		box.add_child(row)
		var l := label(row, it["name"])
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		if it["usable"] and m["mine"]:
			var b := button(row, it["use_label"], func(): use_requested.emit(hero_id, int(it["index"]), str(it["target"])), "Small")
			b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			b.disabled = it["why_not"] != ""
			b.tooltip_text = it["why_not"]
			use_buttons.append(b)
		if it["usable"] and it["why_not"] != "" and m["mine"]:
			note(box, it["why_not"])


# --- the numbers ----------------------------------------------------------------------

## Everything the sheet shows, from the hero and the rules (no nodes; tests read it):
## {title, subtitle, mine, proficiency, abilities: [{id, name, score, mod}], defence:
## [[label, value]], attacks: [{name, odds, detail, bonus, damage}], skills: [{id, name,
## ability, bonus, trained, expert}], features: [String], inventory: [{index (of the
## first of its kind in the hero's inventory), item, count, name (the world's words),
## usable, use_label, target (a dying ally next to the hero, who gets it), why_not}]}.
func model(h: Dictionary) -> Dictionary:
	var level := int(h.get("level", 1))
	var prof := Rules.proficiency_bonus(level)
	var sp: GameData.SpeciesSpec = GameData.species_of(str(h.get("species", "")))
	var bg: GameData.BackgroundSpec = GameData.background_of(str(h.get("background", "")))
	var cls: GameData.HeroClass = GameData.classes.get(str(h.get("class_id", "")))
	var feet := GameData.heroes.feet_per_square
	var out := {"title": "%s  ·  Level %d %s" % [h["name"], level, Character.title(h)],
		"subtitle": ("Background: %s" % bg.name if bg else "") + ("  ·  " + cls.note if cls and cls.note != "" else ""),
		"mine": is_mine.call(str(h["id"])), "proficiency": prof,
		"looks": Looks.sentence(h["looks"], sp.name if sp else "") if typeof(h.get("looks")) == TYPE_DICTIONARY else ""}
	var abilities: Array = []
	for a in Rules.ABILITIES:
		var score := int(h["abilities"][a])
		abilities.append({"id": a, "name": Rules.ABILITY_NAMES[a], "score": score, "mod": Rules.ability_modifier(score)})
	out["abilities"] = abilities
	# saving throws (0.8.0 T1): the ability modifier, plus the Proficiency Bonus for the class's two
	var saves := {}
	for a in Rules.ABILITIES:
		saves[a] = {"bonus": Resolve.save_modifier(GameState, h, a), "proficient": a in h.get("save_proficiencies", [])}
	out["saves"] = saves
	var hd_max := level * GameData.heroes.hit_dice_per_level
	var defence: Array = [
		["Armor Class", str(int(h["ac"]))],
		["Hit Points", "%d / %d" % [maxi(0, int(h["hp"])), int(h["max_hp"])]],
		["Hit Point Dice", "%d of %d (d%d)" % [int(h.get("hit_dice", 0)), hd_max, int(h.get("hit_die", 8))]],
		["Speed", "%d ft (%d squares)" % [int(h.get("speed", 6)) * feet, int(h.get("speed", 6))]],
		["Initiative", "%+d" % Character.initiative_bonus(h)],
	]
	var next := Character.next_level_xp(h)
	defence.append(["Experience", ("%d of %d XP for level %d" % [int(h.get("xp", 0)), next, level + 1]) if next >= 0 else "%d XP (the highest level played)" % int(h.get("xp", 0))])
	var cond := GameState.hero_condition(h)
	if cond != "ok":
		defence.append(["Condition", cond])
	if not h.get("resistances", []).is_empty():
		defence.append(["Resistance", ", ".join(h["resistances"])])
	for d in Conditions.describe(GameState, h):   # each condition, how long, and its rule (0.8.0 T1)
		defence.append([str(d["name"]), str(d["until"]) if str(d["until"]) != "" else "until it ends"])
	out["conditions"] = Conditions.describe(GameState, h).map(func(d): return "%s: %s" % [d["name"], d["rule"]])
	out["defence"] = defence
	var attacks: Array = [{"name": _cap(str(h["weapon"])),
		"odds": "%+d to hit" % int(h["attack_bonus"]), "bonus": int(h["attack_bonus"]), "damage": str(h["damage"]),
		"detail": "Melee: %s%s damage; walk into a foe (or click it) to strike" % [h["damage"], (" " + str(h["damage_type"])) if str(h.get("damage_type", "")) != "" else ""]}]
	var opt := Character.ranged_option(h)
	if not opt.is_empty():
		var reach := "%d ft" % int(opt["normal_ft"]) if int(opt["normal_ft"]) == int(opt["long_ft"]) else "%d/%d ft" % [opt["normal_ft"], opt["long_ft"]]
		var damage := "%s%s" % [opt["damage"], (" " + str(opt["damage_type"])) if str(opt["damage_type"]) != "" else ""]
		if str(opt["kind"]) == "save":
			attacks.append({"name": _cap(str(opt["name"])), "odds": "DC %d %s save" % [opt["dc"], Rules.ABILITY_NAMES.get(str(opt["save"]), "Dexterity")],
				"bonus": int(opt["dc"]), "damage": str(opt["damage"]), "detail": "Cantrip, %s: %s damage on a failed save (%s to aim)" % [reach, damage, Hints.keys_for("fire").get_slice(" ", 0)]})
		else:
			attacks.append({"name": _cap(str(opt["name"])), "odds": "%+d to hit" % int(opt["bonus"]), "bonus": int(opt["bonus"]), "damage": str(opt["damage"]),
				"detail": "%s, %s: %s damage (%s to aim)" % ["Ranged" if str(opt["kind"]) == "weapon" else "Spell attack", reach, damage, Hints.keys_for("fire").get_slice(" ", 0)]})
	out["attacks"] = attacks
	var skills: Array = []
	var ids: Array = GameData.skills.keys()
	ids.sort_custom(func(x, y): return GameData.skills[x].name < GameData.skills[y].name)
	for s in ids:
		var spec: GameData.SkillSpec = GameData.skills[s]
		skills.append({"id": s, "name": "%s (%s)" % [spec.name, spec.ability.capitalize()], "ability": spec.ability,
			"bonus": Rules.check_modifier(h, spec.ability, s), "trained": s in h.get("skills", []), "expert": s in h.get("expertise", [])})
	out["skills"] = skills
	var features: Array = []
	var key1 := Hints.keys_for("class_action").get_slice(" ", 0)
	var key2 := Hints.keys_for("class_action_2").get_slice(" ", 0)
	var sneak := Character.sneak_attack_dice(h)
	if sneak != "":
		features.append("Sneak Attack: +%s once a turn with a finesse or ranged weapon, with Advantage or when an ally stands next to the target" % sneak)
	if Character.second_wind_max(h) > 0:
		features.append("Second Wind: %d of %d left; a bonus action, regain %s + %d HP (%s)" % [int(h.get("second_wind", 0)), Character.second_wind_max(h),
			Character.second_wind_dice(h), level, key1])
	features.append_array(level_features(h, key1, key2))
	features.append_array(Traits.sheet_lines(h))   # 0.8.0 T3: Fighting Style, Weapon Mastery, Divine Order, Channel Divinity
	if GameState.has_thieves_tools(h):
		var tc := GameState.tool_check(h)
		features.append("%s: pick locks and make traps safe, %+d%s (walk into the door)" % [GameData.thieves_tools.name, int(tc["modifier"]),
			", with Advantage (%s)" % GameData.skill(GameData.thieves_tools.skill).name if int(tc["mode"]) > 0 else ""])
	if Character.is_lucky(h):
		features.append("Luck: a natural 1 on a d20 is rolled again, once")
	if sp and sp.hp_per_level > 0:
		features.append("Toughness: +%d HP a level" % sp.hp_per_level)
	features.append_array(SpeciesTraits.sheet_lines(h))   # 0.9.0: Gnome, Goliath, Orc traits; what isn't played
	for f in Character._feats_of(h):
		features.append("Feat: %s" % f.name)
	if features.is_empty():
		features.append("Nothing special yet: levels bring more")
	out["features"] = features
	var inventory: Array = []
	var inv: Array = h.get("inventory", [])
	var ally := GameState.dying_ally_next_to(h["pos"])
	var by_name := {}   # the same thing twice is one line: "A potion of healing  ×2"
	for i in inv.size():
		var item := str(inv[i])
		if by_name.has(item):
			by_name[item]["count"] += 1
			continue
		var spec := GameData.consumable_named(item)
		var entry := {"index": i, "item": item, "count": 1, "name": _cap(GameState.item_display_name(item)), "usable": spec != null, "use_label": "Use", "target": "", "why_not": ""}
		if spec != null:
			if ally != "":
				entry["use_label"] = "Give to %s" % GameState.players[ally]["name"]
				entry["target"] = ally
			entry["why_not"] = _why_not(h, ally)
		by_name[item] = entry
		inventory.append(entry)
	for entry in inventory:
		if int(entry["count"]) > 1:
			entry["name"] += "  ×%d" % int(entry["count"])
	out["inventory"] = inventory
	out["spells"] = {}
	if Spellcasting.is_caster(h):
		var sum := Spellcasting.summary(h)
		var list: Array = []
		for id in Spellcasting.known(h):
			list.append(Spellcasting.describe(h, id))
		out["spells"] = {"slots": sum["slots"], "concentration": sum["concentration"], "dc": Spellcasting.save_dc(h), "attack": Spellcasting.attack_bonus(h), "list": list}
	out["long_rest"] = Spellcasting.long_rest_problem(GameState) if GameState.dungeon != null else "No delve yet."
	return out


## The class features of levels 2-5 the hero has and the engine plays, in words, with
## uses left and keys (docs/DATA.md, Levels). Second Wind and Sneak Attack are listed above.
static func level_features(h: Dictionary, key1: String, key2: String) -> Array:
	var out: Array = []
	if Character.has_feature(h, "action_surge"):
		out.append("Action Surge: %d of %d left; one more action this turn, back on a short rest (%s)" % [int(h.get("action_surge", 0)), Character.action_surge_max(h), key2])
	if Character.has_feature(h, "improved_critical"):
		out.append("Improved Critical: weapon attacks crit on a %d-20" % Character.crit_on(h))
	if Character.has_feature(h, "remarkable_athlete"):
		out.append("Remarkable Athlete: Advantage on Initiative")
	if Character.has_feature(h, "extra_attack"):
		out.append("Extra Attack: %d attacks when you take the Attack action; you may move between them" % Character.attacks_per_action(h))
	if Character.has_feature(h, "cunning_action"):
		out.append("Cunning Action: Dash (%s) or Disengage (%s) as a bonus action" % [key2, Hints.keys_for("disengage").get_slice(" ", 0)])
	if Character.has_feature(h, "steady_aim"):
		out.append("Steady Aim: a bonus action before you move, Advantage on your next attack (%s)" % key1)
	if Character.has_feature(h, "uncanny_dodge"):
		out.append("Uncanny Dodge: your Reaction halves a hit's damage")
	if Character.has_feature(h, "divine_spark"):
		var f := Character.feature("divine_spark")
		out.append("Divine Spark: %d of %d Channel Divinity left; heal %s + Wis within %d ft, or a foe saves against radiant (%s)" % [int(h.get("channel_divinity", 0)),
			Character.channel_divinity_max(h), f.dice, f.range, key1])
	if Character.has_feature(h, "scholar"):
		var picked: Array = Character.feature("scholar").skills.filter(func(sk): return sk in h.get("expertise", []))
		out.append("Scholar: Expertise in %s" % (", ".join(picked.map(func(sk): return GameData.skill(sk).name)) if not picked.is_empty() else "a study"))
	if Character.has_feature(h, "potent_cantrip"):
		out.append("Potent Cantrip: a cantrip that misses or is saved against still deals half")
	return out


## Why the hero can't use a potion now, in words, or "". The host checks again.
static func _why_not(h: Dictionary, ally: String) -> String:
	if int(h["hp"]) <= 0:
		return "Unconscious: can't act."
	if GameState.mode == "combat" and GameState.current_actor() != str(h["id"]):
		return "Only on %s's turn in a fight." % h["name"]
	if GameState.mode == "combat" and not h.get("has_bonus_action", true):
		return "Bonus action already used this turn."
	if ally == "" and int(h["hp"]) >= int(h["max_hp"]):
		return "Not hurt."
	return ""


static func _cap(s: String) -> String:
	return s.left(1).to_upper() + s.substr(1) if s != "" else s
