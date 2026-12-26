class_name SaveGame
extends RefCounted
## Save files: user://saves/<slot>.sav. See docs/SAVES.md.
##
## - Versioned: `format` is this file layout's version. Older formats are migrated
##   step by step in _migrate(); newer ones (from a later game) are refused.
## - The map is not stored. It is rebuilt from the seed and the doors opened, then
##   checked against a hash, so a save made with other dungeon rules (another
##   generator_version) is refused instead of loading a wrong map.
## - Safe to share: Godot's binary Variant format, read with objects disallowed, so a
##   save file can hold data but never code. Compressed.
## - Written to a temporary file, then renamed: a crash mid-save can't destroy the old save.

const FORMAT := 16   # 16 (0.12.0 "The deep changes", one bump for all five tracks, chained by the integrator; nothing to migrate): T1 biome rules: the map is generator v3 (rooms carry `region`, their biome; a v2 save is rebuilt as v3 by SaveGame.check, its door records kept); T2 words, T3 look, T4 sound: nothing saved (all of it follows the rooms' region and Biomes.of()); T5 creatures: the ten biome creatures' keys may stand in monsters, heroes may carry `drained` (a Specter's Life Drain on the HP maximum, back on a long rest) and a gear stack may carry `worn` (a Rust Monster's rust on nonmagical metal armour or weapons). 15 (0.11.0 "Treasure", one bump for all five tracks; SaveGame migrates 14 -> 15 in one step): T2 the items engine: a hero's inventory is stacks {key, n, name?, base?, spell?, damage_type?, charges?} (was item names: the potion of healing became potion_of_healing, other names <world>__<words> keeping their name), and heroes carry gold_cp and equipped {main_hand?, armor?, shield?, ranged?} (their class kit, migrated), and may carry attuned, attune_pending, item_abilities, item_fx, item_speed, item_added, item_temp; floor items carry key and n (and may carry hazard, cells, by, gold_cp); monsters may carry burning and oiled; T3 gold and the peddler: nothing new is saved (the stock is drawn from the seed and the level, the purse is T2's gold_cp); T4 loot and starting items: floor items may be loot (T2's {key, n} or {key: "gold", gold_cp}), heroes may carry rolled ([{key, n}] of the trinket and gear rolled for them) and kit_roll (the creator's roll they were rolled with, carried into New delve), run_state may carry hoard ([{id, key, n} | {id, gold_cp}], the lair's finds) and a choice may carry kit_roll (the creator's roll); T5 the GM's items: heroes may carry gm_gifts ["<level>:<room>", ...] (where the GM's give_item gave them a Common or mundane thing). 14 (0.10.0): T1 state carries run_length ("" for no goal), run_state {boss, felled, won, spoke, room}, run_stats, and heroes may carry a lair title; T4 state may carry difficulty {id, values}, parley {group: failed|refused}, mercy_used (all optional: absent is standard, none); S2 (the Dragonborn and the Tiefling) heroes may carry breath_used (a Dragonborn's Breath Weapon uses) and legacy_used ([spell ids] a Tiefling cast without a slot since its long rest), and a choice's ancestry may name a Draconic Ancestry or a Fiendish Legacy (absent for every older hero: nothing to migrate)
const DIR := "user://saves/"
const EXT := ".sav"
const QUICK := "quicksave"
## 0.10.0 T2: the host's save on each new level of a delve with friends (main.gd).
const AUTO := "autosave"


static func path_for(slot: String) -> String:
	return DIR + slot.validate_filename() + EXT


static func exists(slot: String) -> bool:
	return FileAccess.file_exists(path_for(slot))


## Saves the current game. `extra` holds things outside the rules (the GM's
## conversation history). Returns "" or an error.
static func write(slot: String, extra: Dictionary = {}) -> String:
	if GameState.dungeon == null or GameState.player_order.is_empty():
		return "no game to save"
	DirAccess.make_dir_recursive_absolute(DIR)
	var data := {
		"format": FORMAT,
		"game_version": str(ProjectSettings.get_setting("application/config/version", "0")),
		"generator_version": GameData.dungeon.generator_version,
		"data_fingerprint": GameData.fingerprint,
		"saved_at": Time.get_datetime_string_from_system(true),
		"state": GameState.to_save(),
		"extra": extra,
	}
	var path := path_for(slot)
	var tmp := path + ".tmp"
	var f := FileAccess.open_compressed(tmp, FileAccess.WRITE, FileAccess.COMPRESSION_ZSTD)
	if f == null:
		return "can't write %s (%s)" % [tmp, error_string(FileAccess.get_open_error())]
	f.store_var(data, false)
	f.close()
	var err := DirAccess.rename_absolute(tmp, path)
	if err != OK:
		return "can't replace %s (%s)" % [path, error_string(err)]
	return ""


## 0.10.0 T2 (Host > Continue with friends): every save in `dir`, newest first, as
## {slot, saved_at, level (1 = the first), world (a setting id or ""), rooms, party: [{id, name,
## title, level, friend}], friends (how many heroes a friend may come back for), error}. A save
## that can't be loaded is listed with its error (and no party). Friends' seats: Net.saved_seats().
static func list_saves(dir: String = DIR) -> Array:
	var out: Array = []
	var d := DirAccess.open(dir)
	if d == null:
		return out
	for f in d.get_files():
		if not f.ends_with(EXT):
			continue
		var slot := f.trim_suffix(EXT)
		var r := read_path(dir.path_join(f))
		var e := {"slot": slot, "saved_at": "", "level": 0, "world": "", "rooms": 0, "party": [], "friends": 0, "error": str(r["error"])}
		if r["error"] == "":
			var data: Dictionary = r["data"]
			var st: Dictionary = data["state"]
			var seats := Net.saved_seats(data)
			e["saved_at"] = str(data.get("saved_at", ""))
			e["level"] = int(st.get("level", 0)) + 1 if typeof(st.get("level")) in [TYPE_INT, TYPE_FLOAT] else 1
			e["world"] = str(st.get("setting", ""))
			e["rooms"] = (st.get("opened_doors", []) as Array).size() + 1
			for id in st["player_order"]:
				var h = st["players"].get(id)
				if typeof(h) != TYPE_DICTIONARY:
					continue
				e["party"].append({"id": str(id), "name": str(h.get("name", "?")).left(24), "title": Character.title(h),
					"level": int(h.get("level", 1)), "friend": seats.has(id)})
			e["friends"] = seats.size()
		out.append(e)
	out.sort_custom(func(a, b): return str(a["saved_at"]) > str(b["saved_at"]) if a["saved_at"] != b["saved_at"] else str(a["slot"]) < str(b["slot"]))
	return out


## Reads and checks a save without touching the game.
## Returns {error: String, warnings: Array[String], data: Dictionary}.
static func read(slot: String) -> Dictionary:
	return read_path(path_for(slot), slot)


## read() of the file at `path` (list_saves() reads every file of a folder).
static func read_path(path: String, slot: String = "") -> Dictionary:
	var out := {"error": "", "warnings": [] as Array[String], "data": {}}
	if not FileAccess.file_exists(path):
		out["error"] = "no save named '%s'" % (slot if slot != "" else path.get_file().trim_suffix(EXT))
		return out
	var f := FileAccess.open_compressed(path, FileAccess.READ, FileAccess.COMPRESSION_ZSTD)
	if f == null:
		out["error"] = "can't open %s" % path
		return out
	var data = f.get_var(false)   # false: never decode objects
	f.close()
	return check(data)


## Version and shape checks (used by read(), and by tests on hand-made data).
static func check(data) -> Dictionary:
	var out := {"error": "", "warnings": [] as Array[String], "data": {}}
	if typeof(data) != TYPE_DICTIONARY or typeof(data.get("format")) != TYPE_INT:
		out["error"] = "not an Emberdeep save, or the file is damaged"
		return out
	if int(data["format"]) > FORMAT:
		out["error"] = "this save is from a newer version of the game (format %d, this game reads up to %d)" % [data["format"], FORMAT]
		return out
	data = _migrate(data)
	if int(data.get("generator_version", -1)) == 2 and GameData.dungeon.generator_version == 3:
		# 0.12.0 T1: a v3 map is a v2 map with biomes: the same tiles and secret doors (the biome
		# only relabels rooms, weighs traps and shares out locked and trapped odds), and the saved
		# door records are put back over the rebuilt ones, so the map hash still checks it.
		data["generator_version"] = 3
	if int(data.get("generator_version", -1)) != GameData.dungeon.generator_version:
		out["error"] = "this save was made with dungeon generator v%s; this game uses v%d, so its map can't be rebuilt" % [
			str(data.get("generator_version", "?")), GameData.dungeon.generator_version]
		return out
	if typeof(data.get("state")) != TYPE_DICTIONARY:
		out["error"] = "the save has no game state"
		return out
	for key in ["players", "monsters", "gm_spawned", "init_order"]:
		if typeof(data["state"].get(key)) != TYPE_DICTIONARY:
			out["error"] = "the save's '%s' is damaged" % key
			return out
	for key in ["opened_doors", "player_order", "items", "initiative", "log"]:
		if typeof(data["state"].get(key)) != TYPE_ARRAY:
			out["error"] = "the save's '%s' is damaged" % key
			return out
	if str(data.get("data_fingerprint", "")) != GameData.fingerprint:
		out["warnings"].append("The game's rules data changed since this save was made; numbers may play differently.")
	out["data"] = data
	return out


## Reads a save and loads it into the game. Returns {error, warnings, extra}.
static func load_slot(slot: String) -> Dictionary:
	var r := read(slot)
	if r["error"] != "":
		return {"error": r["error"], "warnings": r["warnings"], "extra": {}}
	var err := GameState.load_save(r["data"]["state"])
	for w in r["warnings"]:
		GameState.add_log("system", w)
	return {"error": err, "warnings": r["warnings"], "extra": r["data"].get("extra", {})}


## Upgrades older save layouts one format at a time. Add a case per format bump:
##   1: initial layout; 2 adds each hero's skill proficiencies; 3 adds character
##   creation (class_id, species, background, expertise, speed per hero); 4 adds the
##   setting ("world") and the secrets the GM revealed; 5 adds Hit Point Dice (hit_die,
##   hit_dice per hero; old heroes get a full pool); 6 adds the GM's world memory
##   (`memory`, WorldMemory entries) and the threat clock (`threat`, `portent_pending`);
##   older saves start with an empty memory and an empty clock; 7 adds combat choices (per
##   hero: has_bonus_action, has_reaction, disengaged, sneak_used, second_wind uses; per
##   creature: has_reaction and its ranged attack from monsters.json); 8 adds levels (per
##   hero: xp, the uses of Action Surge and Channel Divinity, the turn's attacks_left and
##   steady_aim; old heroes are level 1 with 0 XP and keep their numbers); 9 adds doors and
##   dungeon levels (generator v2: `level`, `legacy_openings`, `doors`, `searched`, `hinted`,
##   `gm_doors`): an older save is on the first level and its doors so far stay plain (v1
##   rooms), so its map rebuilds tile for tile; doors opened after it are v2 doors; 10 adds
##   saving throws, damage types and conditions (0.8.0 T1; per hero: save_proficiencies,
##   damage_type, resistances from Character.defenses(); creatures read theirs from
##   monsters.json; `conditions` on any creature, absent when none): a hero at 0 HP who
##   isn't dead becomes Unconscious, as the rules now say; 11
##   (0.8.0 T3) adds creature traits and class features: `traits_seen` (what the party has
##   seen creatures do: none in an older save) and the traits' and features' keys on heroes
##   and creatures (`vex`, `help_check`, `helped`, `sapped`, `slowed`, `surprised`,
##   `turned_by`, `grappling`, `stench_safe`; all optional, absent until used), and the
##   heroes' `choice` may carry `style` and `order` (absent: the class's default); 12 adds
##   spells (0.8.0 T2: per Cleric and Wizard: cantrips, prepared, spellbook, slots,
##   concentration, arcane_recovery, can_prepare; Spellcasting.upgrade_hero()): an older
##   caster gets the spells its class picks and full slots for its level; 13 adds looks
##   (0.9.0 T5: every hero's `looks`, Looks.default_for() its name and species for an older one)
##   and the Gnome, Goliath and Orc (their keys: ancestry_used, rush_used, relentless_used, temp_hp); 14 adds the
##   delve's shape (0.10.0 T1: run_length "" | short | standard | long, run_state {boss, felled,
##   won, spoke, room}, run_stats (RunStats' numbers so far); heroes may carry a cosmetic `title`;
##   an older save is a delve with no goal; 0.10.0 S2: the Dragonborn's breath_used and the
##   Tiefling's legacy_used, absent on older heroes); 15 adds the items engine (0.11.0 T2: inventories of
##   stacks, gold_cp, equipped; Inventory.upgrade_hero() and upgrade_floor()); 16 (0.12.0) adds
##   nothing to migrate (drained and worn are optional; the v2 map's step is check()'s)
static func _migrate(data: Dictionary) -> Dictionary:
	while int(data["format"]) < FORMAT:
		match int(data["format"]):
			1:
				GameData.ensure_loaded()
				var state = data.get("state", {})
				if typeof(state) == TYPE_DICTIONARY:
					var heroes = state.get("players", {})
					if typeof(heroes) == TYPE_DICTIONARY:
						for id in heroes:
							if typeof(heroes[id]) == TYPE_DICTIONARY and not heroes[id].has("skills"):
								# Format 1 had only the pregenerated Fighter.
								heroes[id]["skills"] = Character.LEGACY_SKILLS.duplicate()
				data["format"] = 2
			2:
				GameData.ensure_loaded()
				var state = data.get("state", {})
				if typeof(state) == TYPE_DICTIONARY and typeof(state.get("players")) == TYPE_DICTIONARY:
					for id in state["players"]:
						if typeof(state["players"][id]) == TYPE_DICTIONARY:
							# The pregenerated Fighter keeps its numbers; it has no species or background.
							Character.upgrade_hero(state["players"][id])
				data["format"] = 3
			3:
				var state = data.get("state", {})
				if typeof(state) == TYPE_DICTIONARY:
					# Before worlds, every delve was the classic dungeon.
					state["setting"] = ""
					state["secrets_known"] = []
				data["format"] = 4
			4:
				GameData.ensure_loaded()
				var state = data.get("state", {})
				if typeof(state) == TYPE_DICTIONARY and typeof(state.get("players")) == TYPE_DICTIONARY:
					for id in state["players"]:
						if typeof(state["players"][id]) == TYPE_DICTIONARY:
							Character.upgrade_hero(state["players"][id])   # adds hit_die and a full hit_dice pool
				data["format"] = 5
			5:
				# World memory. Older delves remember nothing yet; the GM's story
				# so far (extra.gm_story) is kept as it was.
				var state = data.get("state", {})
				if typeof(state) == TYPE_DICTIONARY and not state.has("memory"):
					state["memory"] = []
					state["threat"] = 0           # the threat clock starts empty
					state["portent_pending"] = -1
				data["format"] = 6
			6:
				GameData.ensure_loaded()
				var state = data.get("state", {})
				if typeof(state) == TYPE_DICTIONARY:
					if typeof(state.get("players")) == TYPE_DICTIONARY:
						for id in state["players"]:
							if typeof(state["players"][id]) == TYPE_DICTIONARY:
								Character.upgrade_hero(state["players"][id])   # turn flags ready, full Second Wind
					if typeof(state.get("monsters")) == TYPE_DICTIONARY:
						for id in state["monsters"]:
							if typeof(state["monsters"][id]) == TYPE_DICTIONARY:
								GameState.upgrade_monster(state["monsters"][id])
				data["format"] = 7
			7:
				GameData.ensure_loaded()
				var state = data.get("state", {})
				if typeof(state) == TYPE_DICTIONARY and typeof(state.get("players")) == TYPE_DICTIONARY:
					for id in state["players"]:
						if typeof(state["players"][id]) == TYPE_DICTIONARY:
							Character.upgrade_hero_levels(state["players"][id])   # xp for its level, full feature uses
				data["format"] = 8
			8:
				# Doors and dungeon levels (generator v2). A v1 map is a v2 map whose first openings
				# build plain v1 rooms: `legacy_openings` of them (all the doors opened so far).
				var state = data.get("state", {})
				if typeof(state) == TYPE_DICTIONARY and not state.has("level"):
					var opened = state.get("opened_doors", [])
					state["level"] = 0
					state["legacy_openings"] = opened.size() if typeof(opened) == TYPE_ARRAY else 0
					state["searched"] = {}
					state["hinted"] = {}
					state["gm_doors"] = {}
					if int(data.get("generator_version", -1)) == 1:
						data["generator_version"] = 2
				data["format"] = 9
			9:
				# 0.8.0 T1: saving-throw proficiencies, damage types, conditions.
				GameData.ensure_loaded()
				var state = data.get("state", {})
				if typeof(state) == TYPE_DICTIONARY and typeof(state.get("players")) == TYPE_DICTIONARY:
					for id in state["players"]:
						if typeof(state["players"][id]) == TYPE_DICTIONARY:
							Character.upgrade_hero_defenses(state["players"][id])
				data["format"] = 10
			10:
				# Creature traits and class features (0.8.0 T3): nothing seen yet; every new key on a
				# hero or creature is optional, and a Fighter or Cleric without a chosen Fighting Style
				# or Divine Order plays its class's default (Defense: the AC it was built with).
				var state = data.get("state", {})
				if typeof(state) == TYPE_DICTIONARY and not state.has("traits_seen"):
					state["traits_seen"] = {}
				data["format"] = 11
			11:
				# Spells (0.8.0 T2): each Cleric and Wizard gets the spells its class picks and full slots.
				GameData.ensure_loaded()
				var state = data.get("state", {})
				if typeof(state) == TYPE_DICTIONARY and typeof(state.get("players")) == TYPE_DICTIONARY:
					for id in state["players"]:
						if typeof(state["players"][id]) == TYPE_DICTIONARY:
							Spellcasting.upgrade_hero(state["players"][id])   # a caster's spells, full slots
				data["format"] = 12
			12:
				# Looks (0.9.0 T5): each hero gets the looks its name and species pick (Looks.default_for(),
				# as a hero of an older replay gets them); the Gnome, Goliath and Orc came with this format.
				GameData.ensure_loaded()
				var state = data.get("state", {})
				if typeof(state) == TYPE_DICTIONARY and typeof(state.get("players")) == TYPE_DICTIONARY:
					for id in state["players"]:
						var h = state["players"][id]
						if typeof(h) == TYPE_DICTIONARY and not h.has("looks"):
							h["looks"] = Looks.default_for(str(h.get("name", "")), str(h.get("species", "")))
				data["format"] = 13
			13:
				# The delve's shape (0.10.0 T1): a delve saved before it has no goal (run_length ""),
				# no lair and no numbers counted yet; it goes on until a wipe, as it was played.
				var state = data.get("state", {})
				if typeof(state) == TYPE_DICTIONARY:
					if not state.has("run_length"):
						state["run_length"] = ""
					if not state.has("run_state"):
						state["run_state"] = {}
				# Difficulty and talking (0.10.0 T4): an older delve was standard, nobody had been
				# talked to and the GM had shown no mercy; the keys are optional, so nothing to add.
				data["format"] = 14
			14:
				# 0.11.0 "Treasure", every track's step at once.
				# T2 the items engine: item names become stacks (the potion count's potions are
				# potion_of_healing stacks; a world's flavor item its curio's key when T4's table names
				# it, else <world>__<words>), every hero gets gold_cp 0 and its class kit in hand
				# (Inventory.upgrade_hero), floor items their key (Inventory.upgrade_floor).
				GameData.ensure_loaded()
				var state = data.get("state", {})
				if typeof(state) == TYPE_DICTIONARY:
					var world := str(state.get("setting", ""))
					if typeof(state.get("players")) == TYPE_DICTIONARY:
						for id in state["players"]:
							if typeof(state["players"][id]) == TYPE_DICTIONARY:
								Inventory.upgrade_hero(state["players"][id], world)
					if typeof(state.get("items")) == TYPE_ARRAY:
						Inventory.upgrade_floor(state["items"], world)
				# T3 the peddler: nothing saved. T4 loot and starting items: rolled, hoard and kit_roll
				# are optional (a 0.10.0 hero rolled nothing; a lair opened before 0.11.0 has no hoard).
				# T5 the GM's items: gm_gifts is optional (no gifts yet).
				data["format"] = 15
			15:
				# 0.12.0 "The deep changes": every new key is optional (drained, worn) and the map's
				# v2 -> v3 step is SaveGame.check()'s (the generator version), so nothing to add.
				data["format"] = 16
			_:
				break
	return data
