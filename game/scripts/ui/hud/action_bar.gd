class_name ActionBar
extends VBoxContainer
## The action bar (roadmap 0.9.0 T2; DESIGN_NOTES 9.3, as BG3's hotbar and Stardew's): every
## play action as an icon button with its key or pad glyph in a corner, the acting hero's
## spells as slots of the same bar (0.8.0's SpellBar, folded in), End turn set apart and
## bigger, and under it the turn's resources as pips (ResourcePips). A button that can't be
## used now is dimmed and its tooltip says why, in the rules' own reasons (model()). It
## replaces the old help line: what you can do is what the bar shows.
##
## Mouse: a click on a button does what its key does (main.gd `_on_bar_action`). Pad: LB/RB
## (`bar_prev` / `bar_next`) walk a focus along the bar, A presses the focused button, B or any
## move leaves it; the 0.8.0 wheel stays for spells. Keys: each button's own key.
## View only: a button sends nothing itself; main.gd turns its action into the key's intent.
##
## Fits any width: buttons keep BUTTON px (at the UI scale) while they fit, shrink to MIN_BUTTON,
## and past that the groups wrap onto a second row (HFlowContainer), never off screen.

signal pressed(action: String)
## The pad's focus moved (index into buttons(), -1: none): the HUD redraws the callout.
signal focus_changed(index: int)

const BUTTON := 40.0          # a button's side at UI scale 1.0
const MIN_BUTTON := 30.0      # the smallest before the groups wrap
const END_WIDTH := 104.0       # End turn: set apart and bigger
const GAP := 3.0
const GROUP_GAP := 10.0
const ICON_DIR := "res://art/ui/actions/"

## Play actions in bar order, by group: [group, [actions]]. The spell slots (spell_1..9) sit
## after "fire" in the first group (the SpellBar), End turn is its own control.
const GROUPS := [
	["attack", ["fire", "spells", "spell_menu"]],
	["turn", ["use_item", "use_gear", "class_action", "class_action_2", "class_action_3", "disengage", "help_action", "shove", "parley", "search", "rest", "inspiration"]],
	["look", ["examine", "sheet", "inventory", "trade", "switch_hero", "ping", "talk"]],
]
## Every action in bindings.json that has no button of its own, and why (tests/test_hud.gd
## checks that every other action has one, so a new action can't be forgotten).
const NOT_ON_BAR := {
	"move_up": "the map: walk with the move keys or a click",
	"move_down": "the map", "move_left": "the map", "move_right": "the map",
	"cancel": "leaves a mode (aim, cast, a question): not an action of its own",
	"pause": "the menu", "restart": "after a wipe the banner offers it",
	"quick_save": "a system key", "quick_load": "a system key", "save_replay": "a system key",
	"tooltip_more": "a held modifier for the tooltip",
	"spell_level_down": "only inside the cast mode", "spell_level_up": "only inside the cast mode",
	"bar_prev": "walks the bar itself", "bar_next": "walks the bar itself",
	"chat_channel": "only inside the talk box (the GM / Table chip beside it is its button)",
}
const SPELL_KEYS := ["spell_1", "spell_2", "spell_3", "spell_4", "spell_5", "spell_6", "spell_7", "spell_8", "spell_9"]

var ui_scale := 1.0
## The width the bar may take (set by the HUD on relayout).
var max_width := 800.0
## The model: [{action, icon, name, ok, why, lit}] for the buttons shown now (model()).
var entries: Array = []
## The buttons' area: they are placed by hand (_layout()), wrapping onto more rows only when
## even the smallest buttons don't fit in one.
var grid: Control
var spell_bar: SpellBar
var end_button: Btn
var pips: ResourcePips
## The pad's focus along the bar (index into buttons()), -1 when not walking it.
var focus_index := -1
var _buttons: Dictionary = {}   # action -> Btn
var _group_of: Dictionary = {}  # action -> its group's index in GROUPS
var _side := BUTTON
var _panels: Array = []         # the bar's panel and End turn's
var _walk_glyphs: Array = []    # LB and RB at the bar's ends, on a pad


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_theme_constant_override("separation", 2)
	if _icons.is_empty():
		preload_icons()
	var row := HBoxContainer.new()
	_row = row
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	add_child(row)
	_walk_glyphs.append(_glyph_cap("bar_prev"))
	row.add_child(_walk_glyphs[0])
	var panel := PanelContainer.new()
	panel.mouse_filter = Control.MOUSE_FILTER_STOP   # a click on the bar is not a click on the map
	row.add_child(panel)
	_panels.append(panel)
	grid = Control.new()
	grid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(grid)
	for gi in GROUPS.size():
		for action in GROUPS[gi][1]:
			_group_of[action] = gi
			if action == "spells":
				spell_bar = SpellBar.new()
				spell_bar.in_action_bar = true
				spell_bar.slot_parent = grid   # its slots are buttons of this bar
				grid.add_child(spell_bar)
				continue
			var b := Btn.new()
			b.action = action
			b.pressed.connect(func(): pressed.emit(action))
			grid.add_child(b)
			_buttons[action] = b
	end_button = Btn.new()
	end_button.action = "end_turn"
	end_button.caption = "End turn"
	end_button.big = true
	end_button.pressed.connect(func(): pressed.emit("end_turn"))
	var end_panel := PanelContainer.new()
	_panels.append(end_panel)
	end_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	end_panel.add_child(end_button)
	row.add_child(end_panel)
	_walk_glyphs.append(_glyph_cap("bar_next"))
	row.add_child(_walk_glyphs[1])
	pips = ResourcePips.new()
	pips.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	add_child(pips)


# --- the model: what each button does and whether it can now -----------------------------

## The buttons for `hero` now, in bar order: [{action, icon, name, ok, why, lit}]. Reads the
## rules (GameState and its modules), changes nothing. ctx: own_heroes (int), has_spells
## (bool: the hero's spells fill slots; then the wheel's button shows too), spectating (bool), online (bool: the ping button shows only online). An empty hero: no
## buttons. The words in `why` are the rules' own reasons (tests/test_hud.gd checks each
## against the rules refusing the same intent).
static func model(gs: Node, hero: Dictionary, ctx: Dictionary = {}) -> Array:
	var out: Array = []
	if hero.is_empty() or gs.dungeon == null:
		return out
	for g in GROUPS:
		for action in g[1]:
			if action == "spells":
				continue
			var e := entry(gs, hero, action, ctx)
			if not e.is_empty() and not _hidden(gs, e):
				out.append(e)
	var end := entry(gs, hero, "end_turn", ctx)
	if not end.is_empty():
		out.append(end)
	return out


## One button's model, or {} when the hero has no such button (a Wizard has no Second Wind).
static func entry(gs: Node, h: Dictionary, action: String, ctx: Dictionary = {}) -> Dictionary:
	var e := {"action": action, "icon": action, "name": "", "ok": true, "why": "", "lit": false, "does": ""}
	var combat: bool = gs.mode == "combat"
	var base := _base_problem(gs, h)
	var turn := _turn_problem(gs, h)
	match action:
		"fire":
			var opt := Character.ranged_option(h)
			if opt.is_empty():
				e["name"] = "Shoot or cast"
				e["icon"] = "fire"
				e["does"] = "Attack from a distance."
				return _no(e, "%s has no way to attack from a distance" % h["name"])
			var weapon := str(opt.get("kind", "")) == "weapon"
			e["icon"] = "fire" if weapon else "cast"
			e["name"] = str(opt.get("name", "Shoot"))
			e["does"] = "Aim at a foe in sight and reach, then let fly."
			if base != "" or turn != "":
				return _no(e, base if base != "" else turn)
			if combat and (not gs.can_attack(h) if weapon else not h.get("has_action", true)):
				return _no(e, "action already used")
			if gs.ranged_targets(h).is_empty():
				return _no(e, "no foe in sight and reach")
		"spell_menu":
			if not ctx.get("has_spells", false) and not Inspiration.has(h):
				return {}
			e["name"] = "Spell wheel"
			e["does"] = "Your spells on a ring (and Heroic Inspiration): pick one, then aim."
			if base != "":
				return _no(e, base)
		"use_item":
			e["name"] = _potion_name(gs)
			var ally: String = gs.dying_ally_next_to(h["pos"])
			e["does"] = "Drink a potion (a bonus action), or give it to a dying ally next to you."
			if base != "" or turn != "":
				return _no(e, base if base != "" else turn)
			if gs.potion_count(h) <= 0:
				return _no(e, "no potion left")
			if ally == "" and int(h["hp"]) >= int(h["max_hp"]):
				return _no(e, "not hurt")
			if combat and not h.get("has_bonus_action", true):
				return _no(e, "bonus action used")
		"use_gear":
			# 0.11.0 T2: a scroll, a wand, a flask to throw (ItemEffects.gear_entries); no button without one
			var gear: Array = ItemEffects.gear_entries(gs, h)
			if gear.is_empty():
				return {}
			var first: Dictionary = gear[0]
			for g in gear:
				if str(g.get("why", "")) == "":
					first = g
					break
			e["name"] = "Use or throw: %s" % str(first["name"])
			e["does"] = "Aim an item and use it (%d to choose from; the key again picks the next)." % gear.size()
			if base != "" or turn != "":
				return _no(e, base if base != "" else turn)
			if str(first.get("why", "")) != "":
				return _no(e, str(first["why"]))
		"class_action":
			var it: Dictionary = gs.class_action_intent(h, 1)
			var kind := str(it["type"])
			if kind == "second_wind" and Character.second_wind_max(h) <= 0:
				return {}   # this class has no first class feature
			e["icon"] = kind
			e = _class_feature(gs, h, e, kind, base, turn)
		"class_action_2":
			var it2: Dictionary = gs.class_action_intent(h, 2)
			e["icon"] = str(it2["type"])
			e = _class_feature(gs, h, e, str(it2["type"]), base, turn)
		"class_action_3":
			if not Character.has_feature(h, "preserve_life"):
				return {}
			e["icon"] = "preserve_life"
			e = _class_feature(gs, h, e, "preserve_life", base, turn)
		"disengage":
			e["name"] = "Disengage"
			e["does"] = "Your action: move away from foes this turn without opportunity attacks."
			if base != "":
				return _no(e, base)
			if not combat:
				return _no(e, "only in a fight")
			if turn != "":
				return _no(e, turn)
			if h.get("disengaged", false):
				return _no(e, "already disengaged")
			if not h.get("has_action", true) and not _bonus_way(h, "disengage"):
				return _no(e, "action already used")
		"help_action":
			e["name"] = "Help"
			e["does"] = "Your action: distract a foe within 5 ft, so the next ally's attack on it has Advantage."
			var hp := _traits_problem(gs, h, "help", base, turn)
			if hp != "":
				return _no(e, hp)
		"shove":
			e["name"] = "Shove"
			e["does"] = "One attack: knock the foe next to you Prone (it saves with Strength or Dexterity)."
			var sp := _traits_problem(gs, h, "shove", base, turn)
			if sp != "":
				return _no(e, sp)
		"parley":
			# 0.10.0: only while a creature that talks is in sight and near (Parley); else no button
			var near := Parley.near_talkers(gs, h)
			if near.is_empty():
				return {}
			e["name"] = "Talk them round"
			e["does"] = "Influence (your action in a fight): a willing creature goes its way, a hesitant one may, with a check; you earn its XP."
			var mid := Parley.target_for(gs, h, str(ctx.get("hover_monster", "")) if near.has(str(ctx.get("hover_monster", ""))) else "")
			if mid == "":
				return _no(e, "none near will listen")
			var why := Parley.problem(gs, h, mid)
			if base != "" or why != "":
				return _no(e, base if base != "" else why.trim_suffix("."))
		"search":
			var st: Dictionary = gs.stairs_status(h)
			if st["on"]:
				e["icon"] = "descend"
				e["name"] = "Take the stairs down"
				e["does"] = "Lead the party down to the next level (gather everyone here first)."
				if base != "":
					return _no(e, base)
				if combat:
					return _no(e, "not in a fight")
				if not st["missing"].is_empty():
					e["why_soft"] = "gather the party first: %s" % ", ".join(st["missing"])
				return e
			e["name"] = "Search"
			e["does"] = "Search this room for hidden doors and traps (each hero once; your action in a fight)."
			if base != "" or turn != "":
				return _no(e, base if base != "" else turn)
			if combat and not h.get("has_action", true):
				return _no(e, "action already used")
			var rid: int = gs.dungeon.room_at(h["pos"])
			if rid < 0:
				return _no(e, "not in a room (a passage)")
			if h["id"] in gs.searched.get(rid, []):
				return _no(e, "already searched here")
		"rest":
			e["name"] = "Short rest"
			e["does"] = "Spend Hit Point Dice to heal (out of a fight, nothing near)."
			if base != "":
				return _no(e, base)
			var problem: String = gs.rest_problem()   # the rules' own reason
			if problem != "":
				return _no(e, problem.trim_suffix("."))
		"inspiration":
			if not Inspiration.has(h):
				return {}
			e["name"] = "Heroic Inspiration"
			e["lit"] = Inspiration.armed(h)
			e["does"] = "Ready: your next failed d20 roll is rolled again. Lit while ready; press again to keep it."
		"examine":
			e["name"] = "Look closer"
			e["does"] = "What the party knows of a creature or a hero (free)."
		"sheet":
			e["name"] = "Character sheet"
			e["does"] = "Abilities, attacks, skills and what you carry."
		"inventory":   # 0.11.0 T3 (scripts/ui/inventory_panel.gd)
			e["name"] = "Inventory"
			e["does"] = "What you carry: item cards; equip, attune, use, give to the ally next to you, drop."
		"trade":   # 0.11.0 T3 (scripts/core/shop.gd): out of a fight; dimmed away from the peddler, saying where they wait
			if gs.dungeon == null:
				return {}
			e["name"] = "Trade with %s" % str(Shop.peddler(gs)["name"])
			e["does"] = "Buy at the SRD price, sell for half (out of a fight)."
			var why := Shop.problem(gs, h)
			if base != "" or why != "":
				return _no(e, base if base != "" else why.trim_suffix("."))
		"switch_hero":
			if ctx.get("spectating", false):   # 0.10.0 T3: down or dead, watching another hero
				e["name"] = "Watch the next hero"
				e["does"] = "Your heroes are down: follow another hero's view."
				return e
			if int(ctx.get("own_heroes", 1)) < 2:
				return {}
			e["name"] = "Next hero"
			e["does"] = "Pass the candle to your next hero."
		"ping":   # 0.10.0 T3 (scripts/view/pings.gd): free, any time, even down or dead
			if not ctx.get("online", false):
				return {}   # integration: the button only online (a table to point things out to); P works anywhere
			e["name"] = "Ping the map"
			e["does"] = "Point something out to everyone: this foe, open here, go here, help me, careful."
		"talk":
			e["name"] = "Talk to the GM"
			e["does"] = "Say what you do, or ask what you see."
		"end_turn":
			e["name"] = "End turn"
			e["does"] = "Pass the turn on."
			if base != "":
				return _no(e, base)
			if not combat:
				return _no(e, "only in a fight")
			if turn != "":
				return _no(e, turn)
		_:
			return {}
	return e


## Actions that only a fight has (Disengage, Help, Shove, Dash, Action Surge, Steady Aim) wait
## off the bar while exploring, and the short rest while fighting: a bar of slashed buttons
## would say nothing. Their keys still work, and the rules still say why not.
const FIGHT_ONLY := ["disengage", "help_action", "shove", "dash", "action_surge", "steady_aim", "end_turn"]
const EXPLORE_ONLY := ["rest", "trade"]


static func _hidden(gs: Node, e: Dictionary) -> bool:
	var what := str(e["icon"]) if str(e["action"]).begins_with("class_action") else str(e["action"])
	if gs.mode == "combat":
		return what in EXPLORE_ONLY
	return what in FIGHT_ONLY and what != "end_turn"


## Why the hero can't do anything now ("" if it can): the party fell, or it is down.
static func _base_problem(gs: Node, h: Dictionary) -> String:
	if gs.game_over:
		return "the party has fallen"
	if int(h["hp"]) <= 0:
		return "%s is down" % h["name"]
	return ""


## In a fight, only the one whose turn it is acts (the rules ignore the rest).
static func _turn_problem(gs: Node, h: Dictionary) -> String:
	if gs.mode == "combat" and gs.current_actor() != str(h["id"]):
		return "not your turn"
	return ""


static func _no(e: Dictionary, why: String) -> Dictionary:
	e["ok"] = false
	e["why"] = why
	return e


## A Rogue's Cunning Action (or an Orc's Adrenaline Rush for Dash) does it as a bonus action.
static func _bonus_way(h: Dictionary, _what: String) -> bool:
	if not h.get("has_bonus_action", true):
		return false
	return Character.has_feature(h, "cunning_action") or SpeciesTraits.can_rush(h, {})   # as GameState._cunning() and the Orc's rush


static func _traits_problem(gs: Node, h: Dictionary, id: String, base: String, turn: String) -> String:
	if base != "":
		return base
	if gs.mode != "combat":
		return "only in a fight"
	if turn != "":
		return turn
	if Traits.incapacitated(h):
		return "%s can't act" % h["name"]
	for a in Traits.actions(gs, h):
		if a["id"] == id:
			if a["ok"]:
				return ""
			if str(a["why"]) != "":
				return str(a["why"])
			if id == "shove":
				return "attack already used"
			return "action already used"
	return ""


## The class feature buttons: Second Wind, Steady Aim, Divine Spark, Action Surge, Dash, Turn
## Undead, Preserve Life (GameState.class_action_intent() picks which, as the keys do).
static func _class_feature(gs: Node, h: Dictionary, e: Dictionary, kind: String, base: String, turn: String) -> Dictionary:
	var combat: bool = gs.mode == "combat"
	match kind:
		"second_wind":
			e["name"] = "Second Wind"
			e["does"] = "A bonus action: regain 1d10 + your level in HP. %d of %d left." % [int(h.get("second_wind", 0)), Character.second_wind_max(h)]
			if base != "" or turn != "":
				return _no(e, base if base != "" else turn)
			if int(h.get("second_wind", 0)) <= 0:
				return _no(e, "no Second Wind left (a short rest gives one back)")
			if int(h["hp"]) >= int(h["max_hp"]):
				return _no(e, "not hurt")
			if combat and not h.get("has_bonus_action", true):
				return _no(e, "bonus action used")
		"steady_aim":
			e["name"] = "Steady Aim"
			e["does"] = "A bonus action before you move: Advantage on your next attack this turn."
			if base != "":
				return _no(e, base)
			if not combat:
				return _no(e, "only in a fight")
			if turn != "":
				return _no(e, turn)
			if not Character.has_feature(h, "steady_aim"):
				return _no(e, "a Rogue's feature from level 3")
			if not h.get("has_bonus_action", true):
				return _no(e, "bonus action used")
			if int(h["moves_left"]) < int(h.get("speed", GameData.balance.speed_tiles)) or h.get("steady_aim", false):
				return _no(e, "already moved this turn")
		"divine_spark":
			e["name"] = "Divine Spark"
			e["does"] = "Your action: heal the most hurt ally in 30 ft (Channel Divinity)."
			if base != "" or turn != "":
				return _no(e, base if base != "" else turn)
			if Character.channel_divinity_max(h) <= 0:
				return _no(e, "a Cleric's feature from level 2")
			if int(h.get("channel_divinity", 0)) <= 0:
				return _no(e, "no Channel Divinity left (a short rest gives one back)")
			if gs.divine_spark_target(h) == "":
				return _no(e, "no one hurt within %d ft" % Character.feature("divine_spark").range)
			if combat and not h.get("has_action", true):
				return _no(e, "action already used")
		"action_surge":
			e["name"] = "Action Surge"
			e["does"] = "One more action this turn, once yours is spent. %d left." % int(h.get("action_surge", 0))
			if base != "":
				return _no(e, base)
			if not combat:
				return _no(e, "only in a fight")
			if turn != "":
				return _no(e, turn)
			if int(h.get("action_surge", 0)) <= 0:
				return _no(e, "no Action Surge left (a short rest brings it back)")
			if h.get("has_action", true):
				return _no(e, "your action is still unused")
		"dash":
			e["name"] = "Dash"
			e["does"] = "Your action (a bonus action with Cunning Action): your Speed again in moves."
			if base != "":
				return _no(e, base)
			if not combat:
				return _no(e, "only in a fight")
			if turn != "":
				return _no(e, turn)
			if not h.get("has_action", true) and not _bonus_way(h, "dash"):
				return _no(e, "action already used")
		"turn_undead", "preserve_life":
			e["name"] = "Turn Undead" if kind == "turn_undead" else "Preserve Life"
			e["does"] = "Your action (Channel Divinity): the Undead in 30 ft save or flee." if kind == "turn_undead" \
				else "Your action (Channel Divinity): heal the badly hurt around you."
			var p := _traits_problem(gs, h, kind, base, turn)
			if p == "" and int(h.get("channel_divinity", 0)) <= 0:
				p = "no Channel Divinity left (a short rest gives one back)"
			if p != "":
				return _no(e, p)
	return e


static func _potion_name(gs: Node) -> String:
	for spec in GameData.consumables.values():
		if spec.effect == "heal":
			var n: String = gs.item_display_name(spec.name)
			return n.left(1).to_upper() + n.substr(1)
	return "Potion"


## The tooltip of a button: its name and key, what it does, and why not now.
static func tooltip_for(e: Dictionary) -> String:
	var key := Glyphs.name_for(str(e["action"]))
	var lines := PackedStringArray(["%s  (%s)" % [e["name"], key] if key != "" else str(e["name"])])
	if str(e.get("does", "")) != "":
		lines.append(str(e["does"]))
	if not e["ok"]:
		lines.append("Not now: " + str(e["why"]))
	elif str(e.get("why_soft", "")) != "":
		lines.append(str(e["why_soft"]).capitalize().left(1) + str(e["why_soft"]).substr(1))
	return "\n".join(lines)


# --- the widget -----------------------------------------------------------------------------

## Shows the bar for `hero` (model() and SpellBar.show_hero()); `selected`: the spell slot
## being cast. An empty hero hides the bar.
func show_hero(hero: Dictionary, ctx: Dictionary = {}, selected: int = -1) -> void:
	visible = not hero.is_empty()
	if not visible:
		entries = []
		return
	spell_bar.selected = selected
	spell_bar.show_hero(hero)
	ctx = ctx.duplicate()
	ctx["has_spells"] = not spell_bar.entries.is_empty()
	entries = model(GameState, hero, ctx)
	var shown := {}
	for e in entries:
		shown[e["action"]] = e
	for action in _buttons:
		var b: Btn = _buttons[action]
		b.visible = shown.has(action)
		if b.visible:
			b.set_entry(shown[action])
	end_button.set_entry(shown.get("end_turn", {"action": "end_turn", "icon": "end_turn", "name": "End turn", "ok": false, "why": "", "lit": false}))
	end_button.get_parent().visible = GameState.mode == "combat"
	pips.show_hero(hero, spell_bar.slot_line, slot_kind(hero))
	_layout()
	_apply_focus()


## "arcane" or "divine" (the slot pips' colour and mark), "" for a hero without slots.
static func slot_kind(hero: Dictionary) -> String:
	var cls: GameData.HeroClass = GameData.classes.get(str(hero.get("class_id", "")))
	if cls == null or cls.spellcasting == "":
		return ""
	return "divine" if cls.spellcasting == "wis" else "arcane"


func set_ui_scale(s: float) -> void:
	ui_scale = s
	spell_bar.set_ui_scale(s)
	pips.ui_scale = s
	_layout()


## A pad's LB or RB picture at an end of the bar: they walk it.
var _row: HBoxContainer
var _rows := 0


## How many rows the buttons take now (1 while they fit; more when even MIN_BUTTON wraps).
func rows() -> int:
	return _rows


func _glyph_cap(action: String) -> TextureRect:
	var t := TextureRect.new()
	t.set_meta("action", action)
	t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	t.visible = false
	return t


func _update_walk_glyphs() -> void:
	var pad := Glyphs.device != "keyboard"
	for t in _walk_glyphs:
		var b := Glyphs.binding_for(str(t.get_meta("action")))
		t.visible = pad and Glyphs.is_pad_binding(b)
		if t.visible:
			var h := maxi(12, roundi(14 * ui_scale))
			t.texture = Glyphs.texture(b, Glyphs.pad_family, h)
			t.custom_minimum_size = Vector2(roundf(24 * ui_scale), h)


## Sizes the buttons to fit max_width: BUTTON while they fit, down to MIN_BUTTON, then wrap.
func _layout() -> void:
	var s := ui_scale
	var list := _grid_buttons()
	var n := list.size()
	var groups := {}
	for c in list:
		groups[_group(c)] = true
	for p in _panels:
		p.add_theme_stylebox_override("panel", panel_box(s))
	var pad := 2.0 * roundf(5.0 * s)
	_update_walk_glyphs()
	# what the row holds beside the grid's panel: End turn's panel, the LB/RB pictures on a
	# pad, and the row's separation between each (the theme's, scaled)
	var sep := float(_row.get_theme_constant("separation"))
	var end_w := (roundf(END_WIDTH * s) + pad + sep) if end_button.get_parent().visible else 0.0
	for t in _walk_glyphs:
		if t.visible:
			end_w += t.custom_minimum_size.x + sep
	var gap := roundf(GAP * s)
	var group_gap := roundf(GROUP_GAP * s)
	var fixed := pad + group_gap * maxf(0.0, groups.size() - 1) + gap * maxf(0.0, n - groups.size()) + end_w
	var side := floorf(clampf((max_width - fixed) / maxf(1.0, n), MIN_BUTTON * s, BUTTON * s))
	_side = side
	for b in _buttons.values():
		b.ui_scale = s
		b.size = Vector2(side, side)
		b.queue_redraw()
	end_button.ui_scale = s
	end_button.custom_minimum_size = Vector2(roundf(END_WIDTH * s), side)
	spell_bar.slot_side = side
	spell_bar.max_width = max_width
	spell_bar.set_ui_scale(s)
	# place them by hand: in order, a wider gap between groups, a new row when one is full
	var avail := maxf(side, max_width - end_w - pad)
	var x := 0.0
	var y := 0.0
	var widest := 0.0
	var last_group := -1
	for c in list:
		var g := _group(c)
		var step := (group_gap if g != last_group else gap) if x > 0.0 else 0.0
		if x > 0.0 and x + step + side > avail + 0.5:
			x = 0.0
			y += side + gap
			step = 0.0
		x += step
		c.position = Vector2(x, y)
		c.size = Vector2(side, side)
		x += side
		widest = maxf(widest, x)
		last_group = g
	grid.custom_minimum_size = Vector2(widest, (y + side) if n > 0 else 0.0)
	_rows = (roundi(y / (side + gap)) + 1) if n > 0 else 0
	pips.max_width = max_width
	pips.relayout()
	reset_size()


## The buttons in the grid now, in bar order (the spell slots in place; End turn apart).
func _grid_buttons() -> Array:
	var out := buttons()
	out.erase(end_button)
	return out


func _group(c: Control) -> int:
	return int(_group_of.get(c.action if c is Btn else "spells", 0))


## The button of `action` (tests, callouts), or null when it isn't shown.
func button_of(action: String) -> Control:
	if action == "end_turn":
		return end_button if end_button.is_visible_in_tree() else null
	if action in SPELL_KEYS:
		return spell_bar.slot(SPELL_KEYS.find(action))
	var b: Btn = _buttons.get(action)
	return b if b != null and b.visible else null


## Every clickable button now, in the order the pad walks them (the spell slots in place).
func buttons() -> Array:
	var out: Array = []
	for g in GROUPS:
		for action in g[1]:
			if action == "spells":
				if spell_bar.visible:
					for i in spell_bar.entries.size():
						out.append(spell_bar.slot(i))
			elif _buttons.has(action) and _buttons[action].visible:
				out.append(_buttons[action])
	if end_button.is_visible_in_tree():
		out.append(end_button)
	return out.filter(func(c): return c != null)


## The action a button stands for ("spell_3" for the third slot).
func action_of(c: Control) -> String:
	if c is Btn:
		return c.action
	for i in spell_bar.entries.size():
		if spell_bar.slot(i) == c:
			return SPELL_KEYS[i]
	return ""


## Pad: LB/RB walk the focus (by -1 or +1), from nothing to the first or last button.
func walk(by: int) -> void:
	var list := buttons()
	if list.is_empty():
		focus_index = -1
	elif focus_index < 0:
		focus_index = 0 if by > 0 else list.size() - 1
	else:
		focus_index = posmod(focus_index + by, list.size())
	_apply_focus()
	focus_changed.emit(focus_index)


## Leaves the pad's focus (B, a move, a press).
func unfocus() -> void:
	if focus_index >= 0:
		focus_index = -1
		_apply_focus()
		focus_changed.emit(-1)


## The focused button's action, "" when none.
func focused_action() -> String:
	var list := buttons()
	return action_of(list[focus_index]) if focus_index >= 0 and focus_index < list.size() else ""


func focused_button() -> Control:
	var list := buttons()
	return list[focus_index] if focus_index >= 0 and focus_index < list.size() else null


func _apply_focus() -> void:
	var list := buttons()
	if focus_index >= list.size():
		focus_index = list.size() - 1
	for i in list.size():
		var c: Control = list[i]
		c.set("focused", i == focus_index)
		c.queue_redraw()


## The words the bar shows outside its tooltips (the word count's test): End turn's caption.
func visible_words() -> PackedStringArray:
	var out := PackedStringArray()
	if end_button.is_visible_in_tree():
		out.append_array(end_button.caption.split(" ", false))
	return out


## The bar's panel: the dark wood with a brass edge, tighter than a menu's (UiTheme.box).
static func panel_box(s: float) -> StyleBoxFlat:
	return UiTheme.box(Color(UiTheme.WOOD, 0.9), Color(UiTheme.EDGE, 0.9), maxi(1, roundi(s)), roundi(6 * s), roundi(5 * s))


static var _icons: Dictionary = {}


## The icon picture for `name`, or null (the button draws a stand-in). Every icon is loaded
## once, outside any _draw() (a texture first loaded while drawing shows blank that frame).
static func icon(name: String) -> Texture2D:
	if _icons.is_empty():
		preload_icons()
	return _icons.get(name)


static func preload_icons() -> void:
	var dir := DirAccess.open(ICON_DIR)
	if dir == null:
		_icons["_"] = null
		return
	for f in dir.get_files():
		var file := f.trim_suffix(".import").trim_suffix(".remap")
		if file.ends_with(".png") and not _icons.has(file.get_basename()):
			var path := ICON_DIR + file
			if ResourceLoader.exists(path):
				_icons[file.get_basename()] = load(path)
	_icons["_"] = null


## Drops the loaded icons (F8 reloads art).
static func reload_icons() -> void:
	_icons.clear()
	preload_icons()


## The icon a spell entry shows: by what it does (a heal, a ward, its damage type, control).
static func spell_icon(e: Dictionary) -> String:
	if str(e.get("heal", "")) != "":
		return "spell_heal"
	var t := str(e.get("damage_type", ""))
	if t != "" and icon("spell_" + t) != null:
		return "spell_" + t
	if e.get("ally", false):
		return "spell_ward"
	if str(e.get("save", "")) != "" or e.get("concentration", false):
		return "spell_control"
	return "spell_utility"


## Draws one bar button in `r` on `ci` (the action buttons and the spell slots share it): the
## icon, the key or pad glyph at the lower right, a badge text at the upper right (a spell's
## level), dimmed with a slash when it can't be used, a candle ring when lit or focused.
static func draw_button(ci: CanvasItem, r: Rect2, tex: Texture2D, icon_name: String, binding: String, ok: bool, lit: bool, focused: bool,
		hovered: bool, s: float, badge: String = "") -> void:
	var bg := Color("2e241c") if ok else Color("1a1410")
	if hovered and ok:
		bg = UiTheme.WOOD_HOVER
	ci.draw_rect(r, bg)
	var edge := UiTheme.CANDLE if (lit or focused) else Color(UiTheme.EDGE, 0.95)
	ci.draw_rect(r.grow(-0.5), edge, false, maxf(1.0, 2.0 * s) if (lit or focused) else maxf(1.0, s))
	var a := 1.0 if ok else Palette.DISABLED_ALPHA
	var pad := r.size.y * 0.14
	var icon_side := r.size.y - 2.0 * pad
	var ir := Rect2(r.position + Vector2((r.size.x - icon_side) / 2.0, pad * 0.7), Vector2(icon_side, icon_side))
	if tex:
		ci.draw_texture_rect(tex, ir, false, Color(1, 1, 1, a))
	elif icon_name != "":
		ci.draw_circle(ir.get_center(), icon_side * 0.36, Color(UiTheme.INK, a * 0.85))
		UiTheme.draw_text(ci, ir.position + Vector2(0, icon_side * 0.62), icon_name.left(2).capitalize(), "caption", ir.size.x, Color(UiTheme.WOOD, a), HORIZONTAL_ALIGNMENT_CENTER)
	if badge != "":
		var fs := maxi(UiTheme.size("caption", s), 9)
		var font := UiTheme.font("label")
		var bw := font.get_string_size(badge, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x + 4.0 * s
		var br := Rect2(r.position + Vector2(r.size.x - bw - 1.0, 1.0), Vector2(bw, fs + 2.0 * s))
		ci.draw_rect(br, Color(0.05, 0.03, 0.03, 0.85))
		ci.draw_string(font, br.position + Vector2(2.0 * s, fs * 0.92), badge, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, UiTheme.CANDLE)
	if binding != "":
		var fam := "keyboard" if not Glyphs.is_pad_binding(binding) else Glyphs.pad_family
		var gh := maxf(12.0, roundf(13.0 * s))
		var g := Glyphs.texture(binding, fam, int(gh))
		if g:
			var gw := g.get_width() * gh / maxf(1.0, g.get_height())
			gw = minf(gw, r.size.x * 0.9)
			var gr := Rect2(r.end - Vector2(gw + 1.0, gh + 1.0), Vector2(gw, gh))
			ci.draw_texture_rect(g, gr, false, Color(1, 1, 1, 1.0 if ok else 0.75))
	if lit:
		ci.draw_rect(Rect2(r.position, Vector2(r.size.x, maxf(2.0, 3.0 * s))), UiTheme.CANDLE)


## The binding a button shows for this device: its own key or pad input; on a pad an action
## with no pad input of its own shows none (LB/RB reach it).
static func glyph_binding(action: String) -> String:
	var b := Glyphs.binding_for(action)
	if Glyphs.device != "keyboard" and b != "" and not Glyphs.is_pad_binding(b):
		return ""
	return b


## One action's button.
class Btn:
	extends Control
	signal pressed
	var action := ""
	var entry: Dictionary = {}
	var caption := ""     # End turn's words beside its icon
	var big := false
	var focused := false
	var ui_scale := 1.0
	var _hover := false
	var _tex: Texture2D
	var _icon_name := ""

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_STOP
		focus_mode = Control.FOCUS_NONE   # game keys keep working
		mouse_entered.connect(func(): _hover = true; queue_redraw())
		mouse_exited.connect(func(): _hover = false; queue_redraw())

	func set_entry(e: Dictionary) -> void:
		entry = e
		var name := str(e.get("icon", action))
		if name != _icon_name:
			_icon_name = name
			_tex = ActionBar.icon(name)
		tooltip_text = ActionBar.tooltip_for(e) if not e.is_empty() and str(e.get("name", "")) != "" else ""
		queue_redraw()

	func ok() -> bool:
		return entry.get("ok", false)

	func _gui_input(ev: InputEvent) -> void:
		if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
			accept_event()
			pressed.emit()

	func _draw() -> void:
		if entry.is_empty():
			return
		var r := Rect2(Vector2.ZERO, size)
		if _hover and ok():
			r = r.grow(size.y * 0.015)   # buttons grow a little on hover (DESIGN_NOTES 9.3)
		if big:
			# End turn: its icon at the left, the words and the key's picture beside it
			ActionBar.draw_button(self, r, null, "", "", ok(), false, focused, _hover, ui_scale)
			var a := 1.0 if ok() else Palette.DISABLED_ALPHA
			var side := minf(size.y, ActionBar.BUTTON * ui_scale) * 0.72
			if _tex:
				draw_texture_rect(_tex, Rect2(Vector2(side * 0.2, (size.y - side) / 2.0), Vector2(side, side)), false, Color(1, 1, 1, a))
			var fs := UiTheme.size("caption", ui_scale) + roundi(2 * ui_scale)
			var col := UiTheme.INK if ok() else UiTheme.DISABLED_INK
			var font := UiTheme.font("label")
			var x0 := side * 0.2 + side + 3.0 * ui_scale
			var gb := ActionBar.glyph_binding(action)
			var g := Glyphs.texture(gb, "keyboard" if not Glyphs.is_pad_binding(gb) else Glyphs.pad_family, int(maxf(12.0, roundf(13.0 * ui_scale)))) if gb != "" else null
			var gh := maxf(12.0, roundf(13.0 * ui_scale)) if g else 0.0
			var block := fs + (gh + 2.0 * ui_scale if g else 0.0)
			var y := (size.y - block) / 2.0
			draw_string(font, Vector2(x0, y + fs * 0.85), caption, HORIZONTAL_ALIGNMENT_CENTER, size.x - x0 - 3.0 * ui_scale, fs, col)
			if g:
				var gw := minf(g.get_width() * gh / maxf(1.0, g.get_height()), size.x - x0 - 4.0)
				draw_texture_rect(g, Rect2(Vector2(x0 + (size.x - x0 - gw) / 2.0 - 1.5 * ui_scale, y + fs + 2.0 * ui_scale), Vector2(gw, gh)), false, Color(1, 1, 1, 0.75 + 0.25 * a))
			if focused:
				draw_rect(r.grow(-0.5), UiTheme.CANDLE, false, maxf(1.0, 2.0 * ui_scale))
			return
		ActionBar.draw_button(self, r, _tex, _icon_name, ActionBar.glyph_binding(action), ok(), entry.get("lit", false), focused, _hover, ui_scale)

	func _make_custom_tooltip(for_text: String) -> Object:
		if for_text == "":
			return null
		var l := Label.new()
		l.text = for_text
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.custom_minimum_size = Vector2(300.0 * ui_scale, 0)
		return l
