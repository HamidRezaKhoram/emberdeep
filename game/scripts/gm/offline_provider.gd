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
}
const HINT := "(The offline storyteller only describes the world. Pick a Local LLM or Claude in the menu for a game master who answers.)"


func display_name() -> String:
	return "Offline storyteller"


func answers_players() -> bool:
	return false


func request_turn(_system_prompt: String, _messages: Array, _schema: Dictionary, event: Dictionary) -> void:
	# The log length tells apart events with the same text (every fight ends "The party won").
	_finish_json(JSON.stringify({"narration": narrate(event, GameState.world(), GameState.dungeon, GameState.log_entries.size()), "actions": []}))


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
			return room_line(facts, world, gen) + creatures_line(facts.get("creatures", []))
		"check_result", "combat_over", "short_rest", "level_up":
			return pick(_lines(kind, world), _event_rng(gen, kind, text, salt))
		_:
			var idle := _lines("idle", world)
			if idle.is_empty():
				return HINT
			return pick(idle, _event_rng(gen, kind, text, salt)) + " " + HINT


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
