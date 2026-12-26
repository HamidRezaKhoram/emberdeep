class_name GMItems
extends RefCounted
## Items and the game master (0.11.0 T5; docs/AI_GAME_MASTER.md, "Items, gold and the
## peddler"): what STATE says of the party's things, the GM's one item action (`give_item`,
## validated here: Common or mundane things and this world's curios only, never coins, never a
## Rare thing or a +3 sword), the GM events for treasure found (`item_found`) and the peddler met
## (`peddler_met`), and the offline storyteller's lines for them. Limits and lines are data:
## data/rules/storyteller.json `gm_items` and `item_lines` (read by Storyteller.load_from()).
##
## The catalogue and the inventory are read through ItemLookup (T1's GameData.item(), T2's
## Inventory).

const STATE_ITEMS := 6         # notable things per hero in STATE
const EVENT_PREFIX_FOUND := "Treasure found: "
const EVENT_PREFIX_PEDDLER := "The peddler: "

static var rarities: Array[String] = ["mundane", "common"]
static var max_value_cp := 5000
static var max_count := 3
static var single: Array[String] = ["weapon", "armor", "shield"]
static var per_room := 1
static var per_delve := 6
static var events: Array[String] = ["player_action", "check_result"]
static var refuse_words: Array[String] = []
static var found_min_rarity := "common"
static var found_min_value_cp := 2500
static var found_from: Array[String] = ["loot", "floor", "pickup", "search", "hoard", "lair", "chest"]
## world id ("classic" for the classic dungeon) -> {treasure|peddler|grant_refused: [lines]}
static var lines: Dictionary = {}
const LINE_FAMILIES := {"treasure": ["name", "item"], "peddler": ["peddler", "name"], "grant_refused": ["name"]}


## Reads `gm_items` and `item_lines` from the storyteller's table (Storyteller.load_from).
static func load_from(r: GameData._Reader, line_r: GameData._Reader) -> void:
	rarities = []
	for k in r.strings("rarities", ["mundane", "common"]):
		if ItemLookup.rarity_rank(k) >= 0:
			rarities.append(k)
		else:
			r.fail("rarities", "'%s' is not a rarity (%s)" % [k, ", ".join(ItemLookup.RARITIES)])
	max_value_cp = r.int_("max_value_cp", 5000, 0, 10000000)
	max_count = r.int_("max_count", 3, 1, 20)
	single = r.strings("single", ["weapon", "armor", "shield"])
	per_room = r.int_("per_room", 1, 0, 20)
	per_delve = r.int_("per_delve", 6, 0, 200)
	events = r.strings("events", ["player_action", "check_result"])
	refuse_words = []
	for w in r.array("refuse_when_asked"):
		if typeof(w) == TYPE_STRING and not str(w).strip_edges().is_empty():
			refuse_words.append(str(w).strip_edges().to_lower())
		else:
			r.fail("refuse_when_asked", "every entry must be non-empty text")
	found_min_rarity = r.str_("found_min_rarity", "common")
	if ItemLookup.rarity_rank(found_min_rarity) < 0:
		r.fail("found_min_rarity", "'%s' is not a rarity" % found_min_rarity)
		found_min_rarity = "common"
	found_min_value_cp = r.int_("found_min_value_cp", 2500, 0, 100000000)
	found_from = r.strings("found_from", found_from)
	lines = {}
	for world in line_r.keys():
		var w := line_r.child(str(world))
		var fams := {}
		for fam in w.keys():
			if not LINE_FAMILIES.has(str(fam)):
				w.fail(str(fam), "not an item line family (%s)" % ", ".join(LINE_FAMILIES.keys()))
				continue
			var keep: Array[String] = []
			for t in w.strings(str(fam), []):
				var bad := Storyteller.placeholder_problem(t.strip_edges(), LINE_FAMILIES[fam])
				if bad != "" or t.strip_edges().length() > Storyteller.MAX_LINE:
					w.fail(str(fam), bad if bad != "" else "a line is over %d characters" % Storyteller.MAX_LINE)
					continue
				keep.append(t.strip_edges())
			if not keep.is_empty():
				fams[str(fam)] = keep
		lines[str(world)] = fams


## The offline storyteller's lines of `family` for this world, else the classic dungeon's.
static func lines_for(family: String, world: WorldSetting) -> Array:
	var own: Dictionary = lines.get(world.id if world != null else "classic", {})
	if not (own.get(family, []) as Array).is_empty():
		return own[family]
	return lines.get("classic", {}).get(family, [])


# --- STATE ---------------------------------------------------------------------------------

## Adds each hero's gold and notable things to STATE `party` (only what they have), and
## `give_item` (allowed, why_not) for the events the GM may answer with it.
static func add_state(gs: Node, summary: Dictionary, event: Dictionary) -> void:
	for entry in summary.get("party", []):
		var id := str(entry.get("id", ""))
		if not gs.players.has(id):
			continue
		var h: Dictionary = gs.players[id]
		if ItemLookup.gold(h) > 0:   # every hero carries gold_cp (T2): a purse at 0 says nothing
			entry["gold"] = ItemLookup.gold_text(ItemLookup.gold(h))
		var things := notable(h)
		if not things.is_empty():
			entry["items"] = things
	if str(event.get("kind", "")) in events:
		var why := why_not(gs, event)
		summary["give_item"] = {"allowed": why == "", "rarities": rarities.duplicate()}
		if why != "":
			summary["give_item"]["why_not"] = why


## One hero's notable things for STATE, at most STATE_ITEMS lines, the rarest first:
## "Cloak of Protection (uncommon, attuned)", "Potion of Healing x2", "Longsword (in hand)".
static func notable(h: Dictionary) -> Array:
	var rows: Array = []   # [rank, order, text]
	var equipped: Dictionary = h.get("equipped", {}) if typeof(h.get("equipped")) == TYPE_DICTIONARY else {}
	var attuned: Array = h.get("attuned", []) if typeof(h.get("attuned")) == TYPE_ARRAY else []
	var i := 0
	for s in ItemLookup.stacks(h):
		i += 1
		var key := str(s.get("key", ""))
		var n := int(s.get("n", 1))
		var text := str(s.get("name", "")) if key == "" else ItemLookup.name_of(key)
		var rank := 0
		var notes: Array = []
		if key != "":
			var it := ItemLookup.item(key)
			rank = maxi(0, ItemLookup.rarity_rank(str(it.get("rarity", "mundane"))))
			if rank > 0:
				notes.append(str(it.get("rarity", "")).replace("_", " "))
			if ItemLookup.world_of(key) != "":
				rank = maxi(rank, 1)
			if key in attuned:
				notes.append("attuned")
			for slot in equipped:
				if str(equipped[slot]) == key:
					notes.append("worn" if slot in ["armor", "shield"] else "in hand")
					rank = maxi(rank, 1)
					break
			if str(it.get("category", "")) == "coin":
				continue   # coins are the gold line
		if n > 1:
			text += " x%d" % n
		if not notes.is_empty():
			text += " (%s)" % ", ".join(notes)
		rows.append([rank, i, text.left(60)])
	rows.sort_custom(func(a, b): return a[0] > b[0] or (a[0] == b[0] and a[1] < b[1]))
	var out: Array = []
	for r in rows.slice(0, STATE_ITEMS):
		out.append(r[2])
	return out


# --- give_item -------------------------------------------------------------------------------

## Why the GM may not give anything this turn ("" when it may): the event, the hero, the limits.
static func why_not(gs: Node, event: Dictionary) -> String:
	if not str(event.get("kind", "")) in events:
		return "only in reply to a hero's own deed (%s)" % ", ".join(events)
	var actor := str(event.get("actor", ""))
	if not gs.players.has(actor) or int(gs.players[actor].get("hp", 0)) <= 0 or gs.players[actor].get("dead", false):
		return "the acting hero can't take it"
	if str(event.get("kind", "")) == "player_action" and asks_for_it(str(event.get("text", ""))):
		return "the player asked for it (treasure is found, not asked for)"
	var given := gifts(gs)
	if given.size() >= per_delve:
		return "the delve's gifts are all given"
	if given.count(room_key(gs, actor)) >= per_room:
		return "already given in this room"
	return ""


## The player's own words ask for an item (data `refuse_when_asked`).
static func asks_for_it(text: String) -> bool:
	var said := text.to_lower()
	if " says/does: " in said:
		said = said.get_slice(" says/does: ", 1)
	return refuse_words.any(func(w): return w in said)


## Why this item can't be a GM's gift ("" when it can): the catalogue's facts alone.
static func item_problem(key: String, world_id: String) -> String:
	var it := ItemLookup.item(key)
	if it.is_empty():
		return "unknown item '%s'" % key.left(40)
	if str(it.get("category", "")) == "coin":
		return "coins come from loot, not from the game master"
	if not str(it.get("rarity", "")) in rarities:
		return "%s is %s (the game master gives only %s)" % [str(it.get("name", key)), str(it.get("rarity", "?")).replace("_", " "), " or ".join(rarities)]
	var w := ItemLookup.world_of(key)
	if w != "" and w != (world_id if world_id != "" else "classic"):
		return "%s belongs to another world" % str(it.get("name", key))
	if int(it.get("value_cp", 0)) > max_value_cp:
		return "%s is worth more than the game master may give" % str(it.get("name", key))
	return ""


## The GM's give_item: `item` (a catalogue key) for the event's acting hero, `count` clamped.
## Every limit above; on success the hero carries it (ItemLookup.add), the hero's `gm_gifts`
## records the room, a log line and `item_gained {actor, key, n, from: "gm"}`.
static func gm_give(gs: Node, a: Dictionary, event: Dictionary) -> bool:
	if why_not(gs, event) != "":
		return false
	var key := str(a.get("item", "")).strip_edges().to_lower()
	if key.length() > 64 or item_problem(key, gs.setting_id) != "":
		return false
	var it := ItemLookup.item(key)
	var v = a.get("count", 1)
	var n := clampi(int(v) if typeof(v) in [TYPE_INT, TYPE_FLOAT] else 1, 1, max_count)
	if str(it.get("category", "")) in single:
		n = 1
	var actor := str(event.get("actor", ""))
	var hero: Dictionary = gs.players[actor]
	ItemLookup.add(hero, key, n)
	var mine: Array = hero.get("gm_gifts", [])
	mine.append(room_key(gs, actor))
	hero["gm_gifts"] = mine
	gs.add_log("system", "%s gains %s%s." % [hero["name"], str(it.get("name", key)), " x%d" % n if n > 1 else ""])
	gs._emit("item_gained", {"actor": actor, "key": key, "n": n, "from": "gm"})
	return true


## Every gift of this delve, as the room keys where they were given ("<level>:<room>").
static func gifts(gs: Node) -> Array:
	var out: Array = []
	for id in gs.player_order:
		var g = gs.players[id].get("gm_gifts", [])
		if typeof(g) == TYPE_ARRAY:
			out.append_array(g)
	return out


static func room_key(gs: Node, actor: String) -> String:
	var rid: int = gs.dungeon.room_at(gs.players[actor]["pos"]) if gs.players.has(actor) and gs.dungeon != null else -1
	return "%d:%d" % [gs.dungeon_level, rid]


# --- GM events ----------------------------------------------------------------------------------

## The GM event for a notable find (T2's item_gained or item_picked_up): {} for anything else
## (a mundane thing, a purchase, the starting kit, the GM's own gift). Notable: at least
## `found_min_rarity`, or worth `found_min_value_cp`.
static func found_event(gs: Node, ev: Dictionary) -> Dictionary:
	var actor := str(ev.get("actor", ""))
	var key := str(ev.get("key", ""))
	if not gs.players.has(actor) or key == "" or not str(ev.get("from", "loot")) in found_from:
		return {}
	var it := ItemLookup.item(key)
	if it.is_empty() or str(it.get("category", "")) == "coin":
		return {}
	var rank := ItemLookup.rarity_rank(str(it.get("rarity", "mundane")))
	if rank < ItemLookup.rarity_rank(found_min_rarity) and int(it.get("value_cp", 0)) < found_min_value_cp:
		return {}
	var facts := {"hero": str(gs.players[actor]["name"]), "item": str(it.get("name", key)), "key": key,
		"rarity": str(it.get("rarity", "")), "category": str(it.get("category", ""))}
	if it.has("attunement") and (typeof(it["attunement"]) == TYPE_STRING or it["attunement"] == true):
		facts["attunement"] = true
	if int(ev.get("n", 1)) > 1:
		facts["n"] = int(ev["n"])
	return {"kind": "item_found", "text": EVENT_PREFIX_FOUND + JSON.stringify(facts), "actor": actor, "chain": 0}


## The GM event for T3's peddler_met {level, name}: the peddler's facts as JSON, for the first
## hero standing.
static func peddler_event(gs: Node, ev: Dictionary) -> Dictionary:
	var alive: Array = gs.living_players()
	var actor := str(alive[0]) if not alive.is_empty() else (str(gs.player_order[0]) if not gs.player_order.is_empty() else "")
	var facts := {"name": str(ev.get("name", "the peddler")).strip_edges().left(60), "level": maxi(1, int(ev.get("level", 1))) if typeof(ev.get("level")) in [TYPE_INT, TYPE_FLOAT] else 1,
		"buys_at": "the book price", "sells_at": "half the book price"}
	return {"kind": "peddler_met", "text": EVENT_PREFIX_PEDDLER + JSON.stringify(facts), "actor": actor, "chain": 0}


## The facts of an item_found or peddler_met event's text ({} if it carries none).
static func facts_of(text: String) -> Dictionary:
	for prefix in [EVENT_PREFIX_FOUND, EVENT_PREFIX_PEDDLER]:
		if text.begins_with(prefix):
			var f = JSON.parse_string(text.trim_prefix(prefix))
			return f if typeof(f) == TYPE_DICTIONARY else {}
	return {}
