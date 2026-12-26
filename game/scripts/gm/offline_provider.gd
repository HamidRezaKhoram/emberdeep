class_name OfflineProvider
extends GMProvider
## No AI at all: short canned narration so the game is playable (and testable)
## without a network or a model. Also the fallback when another provider fails.
##
## With a setting ("world"), the lines come from its data: a room's line is picked by
## the room's own RNG (DungeonGenerator.rng_for("room_text:<id>")), other lines by an
## RNG keyed on the event, so the same game tells the same story. Never randi().

## The classic dungeon's room lines (no setting).
const ROOM_LINES := {
	"entrance hall": "Cold air spills down worn stone steps into a vaulted entrance hall. Doors lead off in every direction.",
	"chamber": "A plain stone chamber, its floor scuffed by old boots.",
	"hall": "A long hall stretches ahead, pillars marching into the gloom.",
	"shrine": "Candle stubs ring a cracked altar. Something was worshipped here once.",
	"crypt": "Niches line the walls, each holding bones wrapped in rotted cloth.",
	"storeroom": "Broken crates and split barrels fill this musty storeroom.",
	"cavern": "The worked stone gives way to a damp natural cavern.",
	"library": "Shelves sag under swollen, mould-spotted books.",
	"barracks": "Rows of rotten bunks. Someone left in a hurry.",
	"well room": "A round well sits in the centre of the room; you hear water far below.",
	"kennel": "Iron rings in the wall and gnawed bones. Something was kept here.",
	"stair landing": "The stair ends on a cold landing. Above, the level you left; ahead, doors into the deeper dark.",
}
const CLASSIC_LINES := {
	"check_result": ["The dice have spoken."],
	"combat_over": ["Silence returns. You catch your breath."],
	"short_rest": ["You rest a while by a guttering light. The dark keeps its distance, for now."],
	"level_up": ["Something settles in you, old and sure: the deep has taught you a little of its trade."],
	"idle": [],
	# 0.10.0 T4: the end of a delve, the GM's mercy, a talk, the lair (each world may have its own)
	"delve_won": ["Whatever ruled the deep has fallen, and the long stair up smells of rain and open air. You carry the quiet out with you, like a lantern.",
		"The heart of the deep is still. Somewhere far above, a door stands open on daylight, and it is yours to walk through."],
	"delve_wiped": ["The dark keeps what it takes. One day other hands will open these doors, and find your names scratched by the stair.",
		"The last light gutters out, and the deep goes back to its long patience. It will wait for the next ones, as it waited for you."],
	"delve_mourn": ["Remember {names}, who went down and did not come back."],
	"mercy": ["The blow should have ended it, but the deep is not done with {name}. They rise."],
	"parley_talked": ["Words win where steel might not: they let you pass."],
	"parley_failed": ["Words fail. Steel it is."],
	"lair": ["The last door opens on the heart of the deep, and something old is waiting there."],
}
const HINT := "(The offline storyteller only describes the world. Pick a Local LLM or Claude in the menu for a game master who answers.)"


func display_name() -> String:
	return "Offline storyteller"


func answers_players() -> bool:
	return false


func request_turn(_system_prompt: String, _messages: Array, _schema: Dictionary, event: Dictionary) -> void:
	# The log length tells apart events with the same text (every fight ends "The party won").
	_finish_json(JSON.stringify(reply(event, GameState.world(), GameState.dungeon, GameState.log_entries.size())))


## The whole reply for one event: the narration, and the one action the offline storyteller
## takes: on `hero_down` (only raised while the difficulty allows mercy), `mercy`. Pure like
## narrate(); the bot playtests answer `hero_down` with it too (scripts/debug/playtest.gd).
static func reply(event: Dictionary, world: WorldSetting, gen: DungeonGenerator, salt: int = 0) -> Dictionary:
	var actions: Array = []
	if str(event.get("kind", "")) == "hero_down":
		actions.append(action("mercy"))
	return {"narration": narrate(event, world, gen, salt), "actions": actions}


## An action object of `type` with every field the schema asks for, empty.
static func action(type: String) -> Dictionary:
	return {"type": type, "ability": "", "skill": "", "dc": 0, "mode": "", "monster": "", "count": 0, "item": "", "secret": 0,
		"kind": "", "name": "", "note": "", "door": 0, "feature": "", "trap": "", "reason": ""}


## The narration for one event. Pure apart from the RNGs it derives from `gen`, so
## tests can call it directly. `world` null = the classic dungeon. `salt` varies the
## pick between events with the same text.
static func narrate(event: Dictionary, world: WorldSetting, gen: DungeonGenerator, salt: int = 0) -> String:
	var line := _narrate(event, world, gen, salt)
	# A portent the threat clock raised this turn is told as written (the world's own words).
	var p := int(event.get("portent", -1))
	if world != null and p >= 0 and p < world.portents.size():
		line = (world.portents[p] + " " + line).strip_edges()
	return line


static func _narrate(event: Dictionary, world: WorldSetting, gen: DungeonGenerator, salt: int = 0) -> String:
	var kind := str(event.get("kind", ""))
	var text := str(event.get("text", ""))
	match kind:
		"room_revealed":
			var facts = JSON.parse_string(text.trim_prefix("A new area is revealed: "))
			if typeof(facts) != TYPE_DICTIONARY:
				return "You step into the unknown."
			var l = facts.get("lair", false)   # true, or T1's {dread_creature, wants} (0.10.0 integration)
			var in_lair: bool = (typeof(l) == TYPE_BOOL and l) or (typeof(l) == TYPE_DICTIONARY and not l.is_empty())
			var lair := (pick(_lines("lair", world), _event_rng(gen, "lair", text, salt)) + " ") if in_lair else ""
			return lair + room_line(facts, world, gen) + creatures_line(facts.get("creatures", []))
		"check_result", "combat_over", "short_rest", "level_up":
			return pick(_lines(kind, world), _event_rng(gen, kind, text, salt))
		"delve_over":
			return delve_over_line(text, world, gen, salt)
		"hero_down":
			return pick(_lines("mercy", world), _event_rng(gen, kind, text, salt)).replace("{name}", text.get_slice(" drops", 0))
		"parley":
			var talked := str(event.get("result", "")) == "talked"
			return pick(_lines("parley_talked" if talked else "parley_failed", world), _event_rng(gen, kind, text, salt))
		"item_found", "peddler_met":
			return item_line(kind, text, world, gen, salt)
		_:
			if kind == "player_action" and GMItems.asks_for_it(text):   # 0.11.0 T5: treasure is found, not asked for
				var who := text.get_slice(" says/does: ", 0) if " says/does: " in text else "you"
				return pick(GMItems.lines_for("grant_refused", world), _event_rng(gen, "grant_refused", text, salt)).replace("{name}", who) + " " + HINT
			var idle := _lines("idle", world)
			if idle.is_empty():
				return HINT
			return pick(idle, _event_rng(gen, kind, text, salt)) + " " + HINT


## The closing paragraph of a delve (`delve_over`, GameMaster.delve_over_event()): the world's
## line for a win or a wipe, then a line for the fallen, by name.
static func delve_over_line(text: String, world: WorldSetting, gen: DungeonGenerator, salt: int) -> String:
	var facts = JSON.parse_string(text.trim_prefix(GameMaster.DELVE_OVER_PREFIX))
	if typeof(facts) != TYPE_DICTIONARY:
		facts = {}
	var kind := "delve_won" if str(facts.get("result", "")) == "won" else "delve_wiped"
	var line := pick(_lines(kind, world), _event_rng(gen, kind, text, salt))
	var fallen: Array = facts.get("fallen", []) if typeof(facts.get("fallen")) == TYPE_ARRAY else []
	if not fallen.is_empty():
		var names: Array = fallen.map(func(n): return str(n))
		var joined: String = str(names[0]) if names.size() == 1 else ", ".join(names.slice(0, -1)) + " and " + str(names[-1])
		line += " " + pick(_lines("delve_mourn", world), _event_rng(gen, "delve_mourn", text, salt)).replace("{names}", joined)
	return line


## 0.11.0 T5: a notable find (`item_found`: the world's `treasure` line with the hero and the
## item) or the peddler met (`peddler_met`: the world's `peddler` line with their name), from
## data/rules/storyteller.json `item_lines` (GMItems.lines_for), first letter capitalized.
static func item_line(kind: String, text: String, world: WorldSetting, gen: DungeonGenerator, salt: int) -> String:
	var facts := GMItems.facts_of(text)
	var family := "treasure" if kind == "item_found" else "peddler"
	var line := pick(GMItems.lines_for(family, world), _event_rng(gen, family, text, salt))
	line = line.replace("{name}", str(facts.get("hero", "you"))).replace("{item}", str(facts.get("item", "something")))
	line = line.replace("{peddler}", str(facts.get("name", "the peddler")))
	return line.left(1).to_upper() + line.substr(1) if line != "" else "You find something worth keeping."


## The room's description: the setting's lines for its kind (one picked by the room's
## RNG), else the classic line.
static func room_line(facts: Dictionary, world: WorldSetting, gen: DungeonGenerator) -> String:
	var kind := str(facts.get("kind", ""))
	if world != null and world.room_lines.has(kind):
		var rng := gen.rng_for("room_text:%d" % int(facts.get("room_id", 0))) if gen != null else RandomNumberGenerator.new()
		return pick(world.room_lines[kind], rng)
	return str(ROOM_LINES.get(kind, "You step into the unknown."))


## " You are not alone: a hill-hound and one more like it, asleep." for creature
## entries like "hill-hound (unhurt, asleep)"; "" when the room is empty.
static func creatures_line(creatures: Array) -> String:
	if creatures.is_empty():
		return ""
	var counts := {}   # "name|state" -> how many, in first-seen order
	for c in creatures:
		var entry := str(c)
		var state := "asleep" if entry.ends_with("asleep)") else ("awake" if entry.ends_with("awake)") else "")
		var key := entry.get_slice(" (", 0) + "|" + state
		counts[key] = int(counts.get(key, 0)) + 1
	var parts := PackedStringArray()
	for key in counts:
		var state: String = key.get_slice("|", 1)
		var n: int = counts[key]
		var part := _with_article(key.get_slice("|", 0))
		if n > 1:
			part += " and %s more like it" % _number_word(n - 1)
		if state != "":
			part += ", " + state
		parts.append(part)
	return " You are not alone: %s." % ("; and ".join(parts) if parts.size() > 1 else parts[0])


## Deterministic pick: `rng` decides, never randi().
static func pick(lines: Array, rng: RandomNumberGenerator) -> String:
	if lines.is_empty():
		return ""
	return str(lines[rng.randi() % lines.size()])


static func _lines(kind: String, world: WorldSetting) -> Array:
	if world != null and not world.offline.get(kind, []).is_empty():
		return world.offline[kind]
	return CLASSIC_LINES.get(kind, [])


## An RNG for a non-room event, keyed on the game's seed and the event itself, so the
## same game picks the same lines and different events vary.
static func _event_rng(gen: DungeonGenerator, kind: String, text: String, salt: int) -> RandomNumberGenerator:
	if gen == null:
		return RandomNumberGenerator.new()
	return gen.rng_for("offline:%s:%s:%d" % [kind, text.md5_text(), salt])


## "a hill-hound", "an ogre"; SRD names are lowered in prose ("a Stirge" -> "a stirge"),
## a setting's own names are kept as written ("a Northwife's wolf").
static func _with_article(creature: String) -> String:
	if GameData.monsters.values().any(func(m): return m.name == creature):
		creature = creature.to_lower()
	return ("an " if creature.to_lower().left(1) in ["a", "e", "i", "o", "u"] else "a ") + creature


static func _number_word(n: int) -> String:
	var words := ["no", "one", "two", "three", "four", "five", "six", "seven", "eight", "nine"]
	return words[n] if n < words.size() else str(n)
