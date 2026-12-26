class_name Hints
extends RefCounted
## First-run hints: the game's first five minutes, one small note at a time. Each hint
## shows when it becomes useful (the attack hint in your first fight, the potion hint
## the first time you are hurt and carry one) and stays until you do the thing it
## describes, or dismiss it. Then it is marked done in settings ([hints] <id>=true) and
## never comes back for this profile. Settings > "Show hints" turns them all off;
## "Show the hints again" clears the marks. Pure logic, no nodes: tests drive it with a
## ConfigFile and a context dictionary (see `pick()`).

## In the order they are offered when several apply at once.
const ORDER := ["move", "attack", "end_turn", "fire", "cast", "class_action", "potion", "disengage", "grappled", "turn_undead", "help", "stairs", "trap", "door_lock", "talk",
	"search", "switch_hero", "click", "sheet", "examine"]

## The action that completes each hint (an attack is done by walking into a foe).
const DONE_BY := {
	"move": ["move_up", "move_down", "move_left", "move_right"],
	"talk": ["talk"],
	"switch_hero": ["switch_hero"],
	"end_turn": ["end_turn"],
	"potion": ["use_item"],
	"attack": [],
	"fire": ["fire"],
	"cast": ["cast"],          # a spell cast through the spell bar or wheel (SpellView)
	"examine": ["examine"],    # the examine panel opened (the input, a right-click)
	"class_action": ["class_action"],
	"disengage": ["disengage"],
	"click": ["mouse_click"],   # main.gd: a left click on the map
	"sheet": ["sheet"],         # the sheet key, or a click on your own hero
	"search": ["search"],
	"door_lock": [],   # done when one of your heroes works a lock (main.gd, from the events)
	"trap": [],        # ... or a trap
	"stairs": [],      # ... or takes the stairs
	"grappled": ["move_up", "move_down", "move_left", "move_right"],   # walking struggles free (0.8.0 T3)
	"turn_undead": ["class_action_2"],
	"help": ["help_action"],
}

## The button each hint points at (button_for()).
const BUTTONS := {"end_turn": "end_turn", "potion": "use_item", "fire": "fire", "cast": "spell_1", "examine": "examine",
	"class_action": "class_action", "disengage": "disengage", "turn_undead": "class_action_2", "help": "help_action",
	"stairs": "search", "search": "search", "talk": "talk", "switch_hero": "switch_hero", "sheet": "sheet"}

var cfg: ConfigFile


func _init(config: ConfigFile) -> void:
	cfg = config


func enabled() -> bool:
	return bool(cfg.get_value("hints", "enabled", true))


func set_enabled(on: bool) -> void:
	cfg.set_value("hints", "enabled", on)


func is_done(id: String) -> bool:
	return bool(cfg.get_value("hints", id, false))


func mark_done(id: String) -> void:
	if ORDER.has(id):
		cfg.set_value("hints", id, true)


## Every hint shows again (and hints are switched on).
func reset() -> void:
	set_enabled(true)
	for id in ORDER:
		cfg.set_value("hints", id, false)


## The hint an action completes, or "".
static func hint_for_action(action: String) -> String:
	for id in DONE_BY:
		if DONE_BY[id].has(action):
			return id
	return ""


## The hint to show now, or "" for none. `ctx` describes this player's moment:
##   combat (bool), my_turn (bool: one of our heroes acts now), own_heroes (int),
##   steps (int: moves made this session), hurt_with_potion (bool: the acting hero is
##   below half HP and carries a potion), game_over (bool), can_shoot (bool: the acting
##   hero has a ranged option and a foe in sight and range), second_wind (bool: a hurt
##   Fighter with a Second Wind left and a bonus action), caster_in_melee (bool: a hero
##   with a ranged option stands next to an awake foe with its action left), next_to_lock
##   (bool: next to a locked door), next_to_trap (next to a door with a trap you found),
##   on_stairs (on the stairs down), in_room (standing in a room, not a passage), grappled
##   (the acting hero is held), can_turn (a Cleric with Turn Undead and Undead in reach),
##   can_help (another hero stands next to a foe within 5 ft of the acting hero), has_spells
##   (the acting hero has spells on the spell bar).
func pick(ctx: Dictionary) -> String:
	if not enabled() or ctx.get("game_over", false):
		return ""
	for id in ORDER:
		if not is_done(id) and _applies(id, ctx):
			return id
	return ""


static func _applies(id: String, ctx: Dictionary) -> bool:
	var combat: bool = ctx.get("combat", false)
	var my_turn: bool = ctx.get("my_turn", false)
	match id:
		"move":
			return true
		"attack":
			return combat and my_turn
		"end_turn":
			return combat and my_turn
		"potion":
			return ctx.get("hurt_with_potion", false)
		"fire":
			return combat and my_turn and ctx.get("can_shoot", false)
		"cast":
			return my_turn and ctx.get("has_spells", false)
		"examine":
			return combat and my_turn and int(ctx.get("steps", 0)) >= 6
		"class_action":
			return combat and my_turn and ctx.get("second_wind", false)
		"disengage":
			return combat and my_turn and ctx.get("caster_in_melee", false)
		"grappled":
			return combat and my_turn and ctx.get("grappled", false)
		"turn_undead":
			return combat and my_turn and ctx.get("can_turn", false)
		"help":
			return combat and my_turn and ctx.get("can_help", false)
		"door_lock":
			return not combat and ctx.get("next_to_lock", false)
		"trap":
			return not combat and ctx.get("next_to_trap", false)
		"stairs":
			return not combat and ctx.get("on_stairs", false)
		"search":
			return not combat and ctx.get("in_room", false) and int(ctx.get("steps", 0)) >= 30
		"talk":
			return not combat and int(ctx.get("steps", 0)) >= 8
		"switch_hero":
			return not combat and int(ctx.get("own_heroes", 1)) > 1 and int(ctx.get("steps", 0)) >= 4
		"click":
			return not combat and int(ctx.get("steps", 0)) >= 12
		"sheet":
			return not combat and int(ctx.get("steps", 0)) >= 20
	return false


## The hint's words, naming the player's own bindings ("Space (pad A)" on a keyboard, the
## pad's own button on a pad): for plain labels and tests.
static func text(id: String) -> String:
	var t := template(id)
	var seen := {}
	var out := ""
	while true:
		var i := t.find("{{")
		var j := t.find("}}", i + 2) if i >= 0 else -1
		if i < 0 or j < 0:
			return out + t
		var action := t.substr(i + 2, j - i - 2)
		var words := _moves() if action == "move" and Glyphs.device == "keyboard" else (keys_for(action) if not seen.has(action) else Glyphs.name_for(action))
		if action == "move" and Glyphs.device != "keyboard":
			words = "the D-pad or left stick"
		seen[action] = true
		out += t.left(i) + words
		t = t.substr(j + 2)
	return out


## The hint as RichTextLabel BBCode, with the buttons as pictures of the device in use.
static func rich(id: String, height: int = 22) -> String:
	return Glyphs.rich(template(id), height)


## The hint's words with {{action}} tags where its buttons go (Glyphs).
static func template(id: String) -> String:
	match id:
		"move":
			if Glyphs.device != "keyboard":
				return "Walk with {{move}}. Walk through a closed door to open it."
			return "Walk with {{move}} (or the arrow keys, or a click). Walk through a closed door to open it."
		"attack":
			return "A fight! On your turn, walk into a foe to strike it, or into a fallen friend to help them up."
		"end_turn":
			return "Done for this round? {{end_turn}} ends your turn."
		"potion":
			return "You're hurt. {{use_item}} drinks a potion (a bonus action); next to a fallen friend, it gives it to them."
		"fire":
			return "A foe in sight! {{fire}} aims; {{fire}} again lets fly, {{cancel}} puts it away."
		"cast":
			if Glyphs.device != "keyboard":
				return "{{spell_menu}} opens your spells: {{end_turn}} picks one, {{move}} aims, {{fire}} casts."
			return "Spells: {{spell_1}} to {{spell_9}} (or a click) picks one; {{fire}} casts it where you aim."
		"examine":
			return "{{examine}} (or a right-click) looks closer: how hurt a creature is, and its tricks."
		"class_action":
			return "Hard pressed? {{class_action}}: Second Wind, a bonus action, gives back 1d10 + your level in HP."
		"disengage":
			return "Stepping away gives a foe a free swing. {{disengage}} Disengages first (your action)."
		"grappled":
			return "You're Grappled (Speed 0). Walk away with {{move}} to struggle free (your action)."
		"turn_undead":
			return "The dead walk! {{class_action_2}}: Turn Undead makes them save or flee."
		"help":
			return "{{help_action}} Helps: your friend's next attack on that foe has Advantage. {{shove}} shoves it Prone."
		"door_lock":
			return "A locked door: walk into it to pick the lock (Thieves' Tools) or force it (loud)."
		"trap":
			return "You found a trap on that door: walk into it to make it safe."
		"stairs":
			return "Stairs down! Gather the party here, then {{search}} takes everyone deeper."
		"search":
			return "{{search}} searches this room for hidden doors and traps (each hero once)."
		"talk":
			return "{{talk}}: tell the game master what you do, or ask what you see."
		"switch_hero":
			return "{{switch_hero}} passes the candle to your next hero."
		"click":
			return "You can play with the mouse too: click a square to walk, a foe to strike; right-click stops."
		"sheet":
			return "{{sheet}} (or a click on your card) opens your character sheet."
	return ""


## The action bar's button a hint teaches (0.9.0 T2: hints are callouts over it), "" for a hint
## about the map (walking, a door) that sits over the bar's middle.
static func button_for(id: String) -> String:
	return str(BUTTONS.get(id, ""))


## "Space (pad A)": the first key and first controller button of an action, while the
## keyboard is in use; the pad's own name for its button ("Cross", "LB") while a pad is.
static func keys_for(action: String) -> String:
	if Glyphs.device != "keyboard":
		return Glyphs.name_for(action)
	var key := ""
	var pad := ""
	for b in InputBindings.bindings.get(action, []):
		var s := str(b)
		if key == "" and s.begins_with("key:"):
			key = s.trim_prefix("key:")
		elif pad == "" and s.begins_with("joy_button:"):
			var button := s.trim_prefix("joy_button:").replace("_", " ")
			pad = "pad " + (button.to_upper() if button.length() == 1 else button)
		elif pad == "" and s.begins_with("joy_axis:"):
			pad = InputBindings.axis_name(s.trim_prefix("joy_axis:"))   # "pad left trigger", "right stick up"
	if key == "" and pad == "":
		return "(unbound)"
	if pad == "":
		return key
	if key == "":
		return pad
	return "%s (%s)" % [key, pad]


static func _moves() -> String:
	var out: Array[String] = []
	for action in ["move_up", "move_left", "move_down", "move_right"]:
		for b in InputBindings.bindings.get(action, []):
			if str(b).begins_with("key:"):
				out.append(str(b).trim_prefix("key:"))
				break
	return " ".join(out) if out.size() == 4 else "the move keys"
