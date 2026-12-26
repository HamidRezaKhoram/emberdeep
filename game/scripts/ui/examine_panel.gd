class_name ExaminePanel
extends PanelContainer
## The examine panel (roadmap 0.8.0 T4): a closer look at a creature or a hero, free (it
## takes no action and sends nothing). Opened by a right-click on a creature or hero, or the
## examine input (L; pad right stick right) on the creature the aim or the cast is on, else
## the nearest one in sight; the move keys (D-pad) step to the next, Cancel (Esc, pad B)
## closes it. View only.
##
## A creature shows what the party knows: its name in the world's words, how hurt it looks
## (Bloodied), its conditions with a one-line rule each, the tricks the party has seen it use
## (its traits, as the creature traits engine names them: each the first time it floats over
## the creature), the damage it shrugged off or took double (seen on screen: "resisted",
## "vulnerable", "immune"), and how many tricks are still unknown. A hero shows a summary: class
## and level, HP, AC, conditions, Concentration, spell slots, Hit Point Dice and potions.
##
## The party's knowledge is kept here, per kind of creature, from the game's events (view only,
## like the turn bar's "seen"): an event that carries `trait` names a trait used by its
## `actor` or `attacker`; an event that carries `adjust` names a damage type the `target`
## resists, is vulnerable to or ignores. A new delve (the `reset` event) forgets it.

var ui_scale := 1.0
var subject := ""            # the creature or hero id shown, "" when closed
var title_label: Label
var sub_label: Label
var icons: StatusIcons.Row
var body: RichTextLabel
var scroll: ScrollContainer
var col: VBoxContainer
## Set by the HUD: the room it has (the map area less the banner, the bottom bar and margins).
var max_size := Vector2(360, 400)
## Creature kind (monster key) -> {traits: {id: true}, adjust: {"type": word}}.
var known: Dictionary = {}
## (pos, awake) -> bool: what the party sees (BoardView.shows_creature); unseen creatures aren't shown.
var shows: Callable


func _init() -> void:
	theme_type_variation = "Banner"
	mouse_filter = Control.MOUSE_FILTER_STOP
	scroll = ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.focus_mode = Control.FOCUS_NONE
	add_child(scroll)
	col = VBoxContainer.new()
	col.add_theme_constant_override("separation", 4)
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(col)
	title_label = Label.new()
	title_label.theme_type_variation = "Heading"
	col.add_child(title_label)
	sub_label = Label.new()
	sub_label.theme_type_variation = "Note"
	sub_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(sub_label)
	icons = StatusIcons.Row.new()
	icons.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	col.add_child(icons)
	body = RichTextLabel.new()
	body.bbcode_enabled = true
	body.fit_content = true
	body.scroll_active = false
	body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.focus_mode = Control.FOCUS_NONE
	body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_child(body)
	visible = false


## What the party learns from an event (GameState.game_event): traits seen, damage adjusted.
func note_event(ev: Dictionary) -> void:
	match str(ev.get("type", "")):
		"reset":
			known.clear()
			return
	if ev.has("trait"):
		var who := str(ev.get("actor", ev.get("attacker", "")))
		var key := _key_of(who, ev)
		if key != "":
			_kind(key)["traits"][str(ev["trait"])] = true
	if str(ev.get("adjust", "")) != "":
		var target := str(ev.get("target", ev.get("actor", "")))
		var key := _key_of(target, ev, "target_key")
		if key != "":
			var type := str(ev.get("damage_type", ev.get("type_of_damage", "")))
			_kind(key)["adjust"][type if type != "" else "?"] = str(ev["adjust"])


func _kind(key: String) -> Dictionary:
	if not known.has(key):
		known[key] = {"traits": {}, "adjust": {}}
	return known[key]


static func _key_of(id: String, ev: Dictionary, field: String = "attacker_key") -> String:
	if GameState.monsters.has(id):
		return str(GameState.monsters[id]["key"])
	return str(ev.get(field, ev.get("actor_key", ev.get("key", ""))))


func open(id: String) -> bool:
	if not GameState.monsters.has(id) and not GameState.players.has(id):
		return false
	subject = id
	visible = true
	refresh()
	return true


func close() -> void:
	subject = ""
	visible = false


## Re-reads the subject (after any change); closes when it is gone (fell, left).
func refresh() -> void:
	if subject == "":
		return
	if not GameState.monsters.has(subject) and not GameState.players.has(subject):
		close()
		return
	var m := model(subject)
	title_label.text = m["title"]
	sub_label.text = m["subtitle"]
	icons.show_items(m["statuses"], roundf(18.0 * ui_scale))
	body.text = "\n".join(PackedStringArray(m["lines"])) + "\n[color=#b3a68c]%s: close  ·  %s: the next one[/color]" % [_esc(Glyphs.plain(Glyphs.tag("cancel"))), _esc(Glyphs.plain(Glyphs.tag("move")))]
	fit()
	fit.call_deferred()   # again once the words have wrapped at the panel's width


## Sizes the panel to its words, within max_size (it scrolls past that).
func fit() -> void:
	var pad := get_theme_stylebox("panel").get_minimum_size() if has_theme_stylebox("panel") else Vector2.ZERO
	var w := maxf(80.0, max_size.x - pad.x)
	col.custom_minimum_size.x = w
	scroll.custom_minimum_size = Vector2(w, minf(col.get_combined_minimum_size().y, maxf(40.0, max_size.y - pad.y)))
	reset_size()


func set_ui_scale(s: float) -> void:
	ui_scale = s
	if visible:
		refresh()


## Everything the panel shows about `id`, as data (tests read it): {title, subtitle, statuses
## (StatusIcons.of), lines (BBCode), hero: bool, traits_seen, traits_unknown}.
func model(id: String) -> Dictionary:
	if GameState.players.has(id):
		return _hero_model(GameState.players[id])
	var c: Dictionary = GameState.monsters[id]
	var key := str(c.get("key", ""))
	var k: Dictionary = known.get(key, {"traits": {}, "adjust": {}})
	var lines: Array = []
	var statuses := StatusIcons.of(c)
	for it in statuses:
		lines.append("[color=#f0c070]%s[/color]  %s%s" % [_esc(str(it["name"])), _esc(str(it["rule"])), (" [color=#b3a68c](%s)[/color]" % _esc(str(it["duration"]))) if str(it["duration"]) != "" else ""])
	var all_traits := traits_of(key)
	var seen := 0
	for tr in all_traits:
		if k["traits"].has(tr["id"]):
			seen += 1
			lines.append("[color=#f0c070]%s[/color]  %s" % [_esc(tr["name"]), _esc(tr["summary"])])
	for type in k["adjust"]:
		var word := str(k["adjust"][type])
		var what: String = {"resisted": "takes half from", "resist": "takes half from", "vulnerable": "takes double from", "immune": "ignores"}.get(word, word)
		lines.append("%s %s" % [what.left(1).to_upper() + what.substr(1), ("%s damage" % type) if type != "?" else "some damage"])
	var unknown := all_traits.size() - seen
	if unknown > 0:
		lines.append("[color=#b3a68c]%s[/color]" % ("One trick not seen yet." if unknown == 1 else "%d tricks not seen yet." % unknown))
	elif all_traits.is_empty() and k["adjust"].is_empty():
		lines.append("[color=#b3a68c]Nothing out of the ordinary seen yet.[/color]")
	var acting := GameState.current_actor()
	var hero: Dictionary = GameState.players.get(acting, {})
	if not hero.is_empty() and int(hero.get("hp", 0)) > 0:
		var o := Odds.melee(hero, id) if Rules.squares_between(hero["pos"], c["pos"]) <= 1 else Odds.ranged(hero, id)
		if o.get("ok", false):
			lines.append("[color=#b3a68c]%s: %s[/color]" % [_esc(str(hero["name"])), _esc(Odds.line(o).replace("\n", "  ·  "))])
	var health := Rules.health_word(int(c["hp"]), int(c["max_hp"]))
	var sub := "%s  ·  AC %d" % [health.capitalize() if health != "Bloodied" else health, int(c.get("ac", 10))]
	if not c.get("awake", true):
		sub += "  ·  asleep"
	return {"title": str(c["name"]).capitalize(), "subtitle": sub, "statuses": statuses, "lines": lines, "hero": false,
		"traits_seen": seen, "traits_unknown": unknown}


func _hero_model(h: Dictionary) -> Dictionary:
	var lines: Array = []
	var statuses := StatusIcons.of(h)
	for it in statuses:
		lines.append("[color=#f0c070]%s[/color]  %s%s" % [_esc(str(it["name"])), _esc(str(it["rule"])), (" [color=#b3a68c](%s)[/color]" % _esc(str(it["duration"]))) if str(it["duration"]) != "" else ""])
	var s := SpellUi.slots(h)
	if not s.is_empty():
		var parts := PackedStringArray()
		for level in s:
			parts.append("%s %d/%d" % [SpellUi.ORDINALS[int(level)], int(s[level][0]), int(s[level][1])])
		lines.append("Spell slots: " + ", ".join(parts))
	var spells := SpellUi.entries(h)
	if not spells.is_empty():
		lines.append("Spells: " + _esc(", ".join(PackedStringArray(spells.map(func(e): return str(e["name"]))))))
	var gear := PackedStringArray()
	if int(h.get("hit_dice", -1)) >= 0:
		gear.append("Hit Point Dice %d" % int(h["hit_dice"]))
	gear.append(Hud.potions_text(GameState.potion_count(h), ""))
	lines.append(", ".join(gear))
	var cond := GameState.hero_condition(h)
	if cond != "ok":
		lines.append("[color=#e8743a]%s[/color]" % _esc(cond))
	var sub := "%s  ·  level %d  ·  HP %d/%d  ·  AC %d" % [Character.title(h), int(h.get("level", 1)), int(h["hp"]), int(h["max_hp"]), int(h["ac"])]
	return {"title": str(h["name"]), "subtitle": sub, "statuses": statuses, "lines": lines, "hero": true, "traits_seen": 0, "traits_unknown": 0}


## A creature kind's traits from its stat block (0.8.0 T3's `traits` in monsters.json): each
## {id, name, summary}; a trait given as a bare id gets its id as its name.
static func traits_of(key: String) -> Array:
	var out: Array = []
	if key == "" or not GameData.monsters.has(key):
		return out
	var spec = GameData.monster(key)
	var list = spec.get("traits") if spec != null else null
	if typeof(list) == TYPE_DICTIONARY:
		var flat: Array = []
		for id in list:
			var v = list[id]
			var d: Dictionary = v.duplicate() if typeof(v) == TYPE_DICTIONARY else {}
			d["id"] = str(id)
			flat.append(d)
		list = flat
	if typeof(list) != TYPE_ARRAY:
		return out
	for t in list:
		if typeof(t) == TYPE_DICTIONARY:
			var id := str(t.get("id", t.get("name", "")))
			out.append({"id": id, "name": str(t.get("name", id.replace("_", " ").capitalize())), "summary": str(t.get("summary", t.get("text", t.get("rule", ""))))})
		elif typeof(t) == TYPE_STRING or typeof(t) == TYPE_STRING_NAME:
			out.append({"id": str(t), "name": str(t).replace("_", " ").capitalize(), "summary": ""})
	return out


## The creatures and heroes the examine input steps through, nearest first from `from`: the
## creatures the party sees, then the heroes.
func subjects(from: Vector2i) -> Array:
	var foes: Array = []
	for mid in GameState.monsters:
		var m: Dictionary = GameState.monsters[mid]
		if shows.is_valid() and not shows.call(m["pos"], m.get("awake", true)):
			continue
		foes.append(mid)
	var by := func(a, b):
		var pa: Vector2i = (GameState.monsters[a] if GameState.monsters.has(a) else GameState.players[a])["pos"]
		var pb: Vector2i = (GameState.monsters[b] if GameState.monsters.has(b) else GameState.players[b])["pos"]
		var da := Rules.squares_between(from, pa)
		var db := Rules.squares_between(from, pb)
		return da < db if da != db else str(a) < str(b)
	foes.sort_custom(by)
	var heroes: Array = GameState.player_order.duplicate()
	heroes.sort_custom(by)
	return foes + heroes


## The next (or previous) subject from the one shown.
func step(by: int, from: Vector2i) -> void:
	var list := subjects(from)
	if list.is_empty():
		return
	var at := list.find(subject)
	open(str(list[posmod(at + by, list.size())] if at >= 0 else list[0]))


static func _esc(t: String) -> String:
	return t.replace("[", "[lb]")
