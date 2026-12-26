class_name Chronicle
extends RefCounted
## The chronicle of past delves (0.10.0 T1, ROADMAP "Chronicle"): every delve with a goal that
## ends on this machine, won or lost, kept in user://chronicle/ as a text page each
## (<when>_<seed>.txt, for reading or sharing) and one line in chronicle.json (what the game
## reads back). Kept by each machine for itself (a friend's game keeps its own), written from
## the `delve_over` event by main.gd: file work only, never state.
##
## What it gives the next delve: one line of those who went before for the world memory
## (legend_line(); Run.add_legend() clamps and validates it as a GM note), and the title a hero
## who lived through a win carries (title_for(); cosmetic only: no power carries over).
##
## The files are the player's own but still untrusted (hand-edited, from another version):
## every entry read back is rebuilt field by field, bounded, and anything else is dropped.

const DIR := "user://chronicle/"
const INDEX := "chronicle.json"
const KEEP := 50               # entries kept in the index (the text pages stay)
const MAX_NAME := 24

## Tests point this elsewhere (a temporary folder); "" is DIR.
static var dir_override := ""


static func dir() -> String:
	return dir_override if dir_override != "" else DIR


## Writes one delve: its text page and its index entry. `ev` is the delve_over event; `closing`
## the closing paragraph shown (the GM's, or the world's offline line). `again`: the file name
## an earlier record() of the same delve returned (the GM's paragraph came later): that page and
## its entry are written over. Returns the text page's path, or "" when nothing could be written.
static func record(ev: Dictionary, closing: String, again: String = "") -> String:
	DirAccess.make_dir_recursive_absolute(dir())
	var when := Time.get_datetime_string_from_system(true).replace(":", "-")
	var file := "%s_%d.txt" % [when, int(ev.get("seed", 0))]
	if again != "" and again.get_file() == again and again.ends_with(".txt"):
		file = again
		when = again.get_basename().rsplit("_", true, 1)[0]
	else:
		var n := 2
		while FileAccess.file_exists(dir() + file):   # two delves in one second: one page each
			file = "%s_%d-%d.txt" % [when, int(ev.get("seed", 0)), n]
			n += 1
	var f := FileAccess.open(dir() + file, FileAccess.WRITE)
	if f == null:
		return ""
	f.store_string(text_of(ev, closing))
	f.close()
	var list := entries().filter(func(e): return str(e["file"]) != file) if again != "" else entries()
	list.append(_entry(ev, when, file))
	while list.size() > KEEP:
		list.pop_front()
	var idx := FileAccess.open(dir() + INDEX, FileAccess.WRITE)
	if idx == null:
		return ""
	idx.store_string(JSON.stringify({"schema": 1, "delves": list}, "  "))
	idx.close()
	return dir() + file


static func _entry(ev: Dictionary, when: String, file: String) -> Dictionary:
	var heroes: Array = []
	for h in ev.get("heroes", []):
		heroes.append({"name": str(h.get("name", "")).left(MAX_NAME), "class": str(h.get("class", "")), "species": str(h.get("species", "")),
			"level": int(h.get("level", 1)), "alive": bool(h.get("alive", false)),
			"title": str(h.get("earned", "")) if str(h.get("earned", "")) != "" else str(h.get("title", ""))})
	var st: Dictionary = ev.get("stats", {})
	return {"when": when, "file": file, "world": str(ev.get("world", "")), "world_name": str(ev.get("world_name", "")),
		"seed": int(ev.get("seed", 0)), "won": bool(ev.get("won", false)), "run_length": str(ev.get("run_length", "")),
		"difficulty": str(ev.get("difficulty", "")).left(80),
		"level": int(ev.get("level", 1)), "levels_total": int(ev.get("levels_total", 0)), "lair": str(ev.get("lair", "")),
		"rooms": int(st.get("rooms", 0)), "rounds": int(st.get("rounds", 0)), "heroes": heroes}


## The index's entries, oldest first, each rebuilt and bounded; [] for a missing or broken file.
static func entries() -> Array:
	var out: Array = []
	if not FileAccess.file_exists(dir() + INDEX):
		return out
	var data = JSON.parse_string(FileAccess.get_file_as_string(dir() + INDEX))
	if typeof(data) != TYPE_DICTIONARY or typeof(data.get("delves")) != TYPE_ARRAY:
		return out
	for e in data["delves"]:
		if typeof(e) != TYPE_DICTIONARY:
			continue
		var heroes: Array = []
		for h in e.get("heroes", []) if typeof(e.get("heroes")) == TYPE_ARRAY else []:
			if typeof(h) == TYPE_DICTIONARY:
				heroes.append({"name": WorldMemory.clean(h.get("name", ""), MAX_NAME), "class": WorldMemory.clean(h.get("class", ""), 24),
					"species": WorldMemory.clean(h.get("species", ""), 24), "level": clampi(_int(h.get("level")), 1, 20),
					"alive": h.get("alive") is bool and h["alive"], "title": Run.clean_title(h.get("title"))})
		out.append({"when": WorldMemory.clean(e.get("when", ""), 32), "file": str(e.get("file", "")).get_file().left(64),
			"world": WorldMemory.clean(e.get("world", ""), 40), "world_name": WorldMemory.clean(e.get("world_name", ""), 40),
			"seed": _int(e.get("seed")), "won": e.get("won") is bool and e["won"], "run_length": WorldMemory.clean(e.get("run_length", ""), 12),
			"difficulty": WorldMemory.clean(e.get("difficulty", ""), 80),
			"level": clampi(_int(e.get("level")), 1, 50), "levels_total": clampi(_int(e.get("levels_total")), 0, 50),
			"lair": WorldMemory.clean(e.get("lair", ""), 40), "rooms": maxi(0, _int(e.get("rooms"))), "rounds": maxi(0, _int(e.get("rounds"))),
			"heroes": heroes.slice(0, 8)})
	return out


static func _int(v: Variant) -> int:
	return int(v) if typeof(v) in [TYPE_INT, TYPE_FLOAT] else 0


## One line of those who went before, for the next delve's world memory: the newest delve's
## heroes, where and how it ended. "" with no chronicle. Clamped and validated again by
## Run.add_legend() (it is a file anyone can edit).
static func legend_line(list: Array = []) -> String:
	if list.is_empty():
		list = entries()
	if list.is_empty():
		return ""
	var e: Dictionary = list[-1]
	var names: Array = []
	for h in e["heroes"]:
		names.append(str(h["name"]) + (" the %s" % h["title"] if str(h["title"]) != "" else ""))
	var who := _join(names) if not names.is_empty() else "a party"
	var where := str(e["world_name"]) if str(e["world_name"]) != "" else "the deep"
	var line := ""
	if e["won"]:
		line = "%s went down into %s and felled the %s." % [who, where, e["lair"]] if str(e["lair"]) != "" else "%s went down into %s and won." % [who, where]
	else:
		line = "%s went down into %s and fell on level %d." % [who, where, int(e["level"])]
	return line.left(WorldMemory.MAX_NOTE)


static func _join(names: Array) -> String:
	if names.size() <= 1:
		return "".join(names)
	return ", ".join(names.slice(0, names.size() - 1)) + " and " + str(names[-1])


## The title the chronicle gives a hero of this name (the newest win it lived through), or "".
static func title_for(hero_name: String, list: Array = []) -> String:
	if list.is_empty():
		list = entries()
	var want := hero_name.strip_edges().to_lower()
	for i in range(list.size() - 1, -1, -1):
		var e: Dictionary = list[i]
		if not e["won"]:
			continue
		for h in e["heroes"]:
			if str(h["name"]).to_lower() == want and h["alive"] and str(h["title"]) != "":
				return str(h["title"])
	return ""


## The chronicle page for a delve: plain text, every number from the delve_over event (the
## end screen's numbers, RunStats). `closing`: the closing paragraph.
static func text_of(ev: Dictionary, closing: String) -> String:
	var st: Dictionary = ev.get("stats", {})
	var names := {}
	for h in ev.get("heroes", []):
		names[str(h.get("id", ""))] = str(h.get("name", ""))
	var lines: Array = []
	lines.append("Emberdeep: a delve %s" % ("won" if ev.get("won", false) else "lost"))
	lines.append("%s, seed %d, %s run%s: level %d of %d" % [ev.get("world_name", ""), int(ev.get("seed", 0)),
		str(Run.LENGTH_NAMES.get(str(ev.get("run_length", "")), ev.get("run_length", ""))),
		(", %s" % str(ev["difficulty"]).left(80)) if str(ev.get("difficulty", "")) != "" else "", int(ev.get("level", 1)), int(ev.get("levels_total", 0))])
	lines.append("")
	if closing != "":
		lines.append(closing)
		lines.append("")
	lines.append("Rooms %d, fights %d, rounds %d, creatures felled %d" % [int(st.get("rooms", 0)), int(st.get("fights", 0)), int(st.get("rounds", 0)), int(st.get("felled_total", 0))])
	var felled: Array = []
	for k in st.get("felled", {}):
		felled.append("%s %d" % [str(st["felled_names"].get(k, k)), int(st["felled"][k])])
	if not felled.is_empty():
		lines.append("Felled: " + ", ".join(felled))
	lines.append("")
	lines.append("The party:")
	for h in ev.get("heroes", []):
		var id := str(h.get("id", ""))
		lines.append("  %s%s, %s %s level %d: %s. Dealt %d, took %d; %d critical hits, %d natural 1s; down %d times; %d potions, %d spells" % [
			h.get("name", ""), (" the " + str(h["earned"] if str(h.get("earned", "")) != "" else h.get("title", ""))) if str(h.get("earned", "")) + str(h.get("title", "")) != "" else "",
			h.get("species", ""), h.get("class", ""), int(h.get("level", 1)), "lived" if h.get("alive", false) else "fell",
			int(st.get("dealt", {}).get(id, 0)), int(st.get("taken", {}).get(id, 0)), int(st.get("crits", {}).get(id, 0)), int(st.get("ones", {}).get(id, 0)),
			int(st.get("downs", {}).get(id, 0)), int(st.get("potions", {}).get(id, 0)), int(st.get("spells", {}).get(id, 0))])
	for pair in st.get("revives", []):
		if str(pair[0]) != str(pair[1]):
			lines.append("  %s got %s back up." % [names.get(str(pair[0]), pair[0]), names.get(str(pair[1]), pair[1])])
	lines.append("")
	lines.append("Threat clock %d of %d; secrets known %d of %d" % [int(st.get("threat", 0)), int(st.get("threat_of", 0)), int(st.get("secrets", 0)), int(st.get("secrets_of", 0))])
	for p in st.get("portents", []):
		lines.append("  Omen: " + str(p))
	if not st.get("fallen", []).is_empty():
		lines.append("The fallen: " + ", ".join(st["fallen"].map(func(id): return names.get(str(id), str(id)))))
	return "\n".join(lines) + "\n"
