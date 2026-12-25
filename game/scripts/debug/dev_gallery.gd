class_name DevGallery
extends RefCounted
## The dev panel's gallery (docs/DEBUG.md, "Dev mode"): view only, it never touches the
## rules. What it lists:
## - a sample of every event type in docs/EVENTS.md (and the named effects: a natural 20,
##   a natural 1, Advantage dice, Sacred Flame's column, a level-up, every door kind), played
##   through the map's Presenter on a stage next to the acting hero (a test checks the list
##   against EVENTS.md);
## - every sound name AudioDirector can ask for, with its file and whether that file is a
##   generated stand-in (scripts/make-placeholders.py), a downloaded stand-in (listed in
##   `<root>/STANDINS.json`), the owner's own, or missing;
## - every tile, token and item picture with its file name and the same status;
## - the palette, each colour beside its look under protanopia, deuteranopia and tritanopia.
##
## Sample events use placeholders: "@hero", "@ally", "@foe" (actor ids), and positions as
## offsets from the hero ("@h" the hero's square, "@f" the foe's, "@d" a door beside them).

const FOE := "dev_gallery_foe"
const FOE_KEY := "goblin"
const FOE_OFFSET := Vector2i(2, 0)
const DOOR_OFFSET := Vector2i(1, -2)
const GENERATED_PATH := "res://data/dev/generated.json"
const CVD := ["protanopia", "deuteranopia", "tritanopia"]
const MapViewScript := preload("res://scripts/world/map_view.gd")

static var _generated: Dictionary = {}
static var _standins: Dictionary = {}   # root -> {path: entry}


# --- effects (event samples) --------------------------------------------------------------

## [{name, group, event, pre?: [events]}], every EVENTS.md type at least once.
static func event_samples() -> Array:
	var out: Array = []
	var add := func(group: String, name: String, ev: Dictionary, pre: Array = []) -> void:
		out.append({"group": group, "name": name, "event": ev, "pre": pre})
	# a new game, tokens, steps
	add.call("Basics", "A new game (reset)", {"type": "reset"})
	add.call("Basics", "A creature appears (spawned)", {"type": "spawned", "actor": "@foe", "key": FOE_KEY, "pos": "@f"})
	add.call("Basics", "A step (moved)", {"type": "moved", "actor": "@hero", "from": "@h", "to": Vector2i(0, 1)})
	add.call("Basics", "A creature notices you (woke)", {"type": "woke", "actor": "@foe"})
	add.call("Basics", "A creature gives up (lost_track)", {"type": "lost_track", "actor": "@foe"})
	add.call("Basics", "A fight begins (combat_start)", {"type": "combat_start"})
	add.call("Basics", "A fight ends (combat_end)", {"type": "combat_end"})
	add.call("Basics", "Your turn (turn_start)", {"type": "turn_start", "actor": "@hero", "round": 2})
	# doors
	add.call("Doors", "A door opens (door_open)", {"type": "door_open", "actor": "@hero", "pos": "@d", "room": 1, "kind": "library", "name": "Library"})
	add.call("Doors", "Rubble (door_blocked)", {"type": "door_blocked", "actor": "@hero", "pos": "@d"})
	add.call("Doors", "Still locked (door_locked)", {"type": "door_locked", "actor": "@hero", "pos": "@d", "method": "pick"},
		[{"type": "check_fail", "actor": "@hero", "ability": "dex", "skill": "", "method": "pick", "door": "@d", "natural": 6, "rolls": [6], "modifier": 5, "total": 11, "dc": 15}])
	add.call("Doors", "A lock picked (lock_picked)", {"type": "lock_picked", "actor": "@hero", "pos": "@d"},
		[{"type": "check_success", "actor": "@hero", "ability": "dex", "skill": "", "method": "pick", "door": "@d", "natural": 14, "rolls": [14], "modifier": 5, "total": 19, "dc": 15}])
	add.call("Doors", "A door forced (door_forced)", {"type": "door_forced", "actor": "@hero", "pos": "@d"})
	add.call("Doors", "A loud try (noise)", {"type": "noise", "actor": "@hero", "pos": "@d"})
	add.call("Doors", "A trap goes off (trap_triggered)", {"type": "trap_triggered", "actor": "@hero", "pos": "@d", "trap": "poisoned_darts", "name": "Poisoned darts", "save": "dex", "damage": 4, "success": false, "natural": 7, "rolls": [7], "modifier": 2, "total": 9, "dc": 13})
	add.call("Doors", "A pit, no save (trap_triggered)", {"type": "trap_triggered", "actor": "@hero", "pos": "@d", "trap": "hidden_pit", "name": "Hidden pit", "save": "", "damage": 3, "success": false})
	add.call("Doors", "A trap spotted (trap_found)", {"type": "trap_found", "actor": "@hero", "pos": "@d", "trap": "poisoned_darts", "name": "Poisoned darts"})
	add.call("Doors", "A trap made safe (trap_disarmed)", {"type": "trap_disarmed", "actor": "@hero", "pos": "@d", "trap": "poisoned_darts", "name": "Poisoned darts"})
	add.call("Doors", "A hidden door found (secret_found)", {"type": "secret_found", "actor": "@hero", "pos": "@d"})
	add.call("Doors", "The GM hints at a secret (secret_hinted)", {"type": "secret_hinted", "actor": "@hero", "room": 0})
	add.call("Doors", "A search, nothing (search)", {"type": "search", "actor": "@hero", "room": 0, "natural": 9, "rolls": [9], "mode": 0, "perception": 3, "investigation": 1, "found": 0})
	add.call("Doors", "A search with Advantage, a find (search)", {"type": "search", "actor": "@hero", "room": 0, "natural": 18, "rolls": [18, 5], "mode": 1, "perception": 3, "investigation": 1, "found": 1})
	add.call("Doors", "Gather first (descend_wait)", {"type": "descend_wait", "actor": "@hero", "missing": 1})
	add.call("Doors", "Down the stairs (descend; clears the screen)", {"type": "descend", "actor": "@hero", "level": 2, "depth": 4, "pos": "@h"})
	# blows
	add.call("Attacks", "A hit (attack)", {"type": "attack", "attacker": "@hero", "target": "@foe", "hit": true, "crit": false, "damage": 7, "natural": 15, "sneak_attack": 0})
	add.call("Attacks", "A miss (attack)", {"type": "attack", "attacker": "@hero", "target": "@foe", "hit": false, "crit": false, "damage": 0, "natural": 8, "sneak_attack": 0})
	add.call("Attacks", "A natural 20: critical hit (attack)", {"type": "attack", "attacker": "@hero", "target": "@foe", "hit": true, "crit": true, "damage": 16, "natural": 20, "sneak_attack": 0})
	add.call("Attacks", "A natural 1: fumble (attack)", {"type": "attack", "attacker": "@hero", "target": "@foe", "hit": false, "crit": false, "damage": 0, "natural": 1, "sneak_attack": 0})
	add.call("Attacks", "Advantage dice: Steady Aim (attack)", {"type": "attack", "attacker": "@hero", "target": "@foe", "hit": true, "crit": false, "damage": 9, "natural": 17, "rolls": [17, 6], "mode": 1, "sneak_attack": 4},
		[{"type": "steady_aim", "actor": "@hero"}])
	add.call("Attacks", "Sneak Attack (attack)", {"type": "attack", "attacker": "@hero", "target": "@foe", "hit": true, "crit": false, "damage": 11, "natural": 13, "sneak_attack": 7})
	add.call("Attacks", "Halfling Luck rerolls a 1 (attack)", {"type": "attack", "attacker": "@hero", "target": "@foe", "hit": true, "crit": false, "damage": 6, "natural": 12, "lucky": true, "sneak_attack": 0})
	add.call("Attacks", "A creature hits you (attack)", {"type": "attack", "attacker": "@foe", "attacker_key": FOE_KEY, "target": "@hero", "hit": true, "crit": false, "damage": 5, "natural": 16})
	add.call("Attacks", "A creature misses (attack)", {"type": "attack", "attacker": "@foe", "attacker_key": FOE_KEY, "target": "@hero", "hit": false, "crit": false, "damage": 0, "natural": 4})
	add.call("Attacks", "An opportunity attack (opportunity_attack)", {"type": "opportunity_attack", "attacker": "@foe", "attacker_key": FOE_KEY, "target": "@hero", "from": "@h", "to": Vector2i(-1, 0)},
		[], )
	add.call("Attacks", "A shot (ranged_attack, shortbow)", {"type": "ranged_attack", "attacker": "@hero", "target": "@foe", "from": "@h", "to": "@f", "hit": true, "crit": false, "damage": 5, "natural": 14, "rolls": [14], "mode": 0, "reasons": [], "with": "shortbow", "spell": false})
	add.call("Attacks", "Fire Bolt (ranged_attack, a spell)", {"type": "ranged_attack", "attacker": "@hero", "target": "@foe", "from": "@h", "to": "@f", "hit": true, "crit": false, "damage": 8, "natural": 16, "rolls": [16], "mode": 0, "reasons": [], "with": "fire_bolt", "spell": true})
	add.call("Attacks", "Disadvantage dice: beyond range (ranged_attack)", {"type": "ranged_attack", "attacker": "@hero", "target": "@foe", "from": "@h", "to": "@f", "hit": false, "crit": false, "damage": 0, "natural": 4, "rolls": [4, 15], "mode": -1, "reasons": ["beyond 80 ft"], "with": "shortbow", "spell": false})
	add.call("Attacks", "A creature shoots (ranged_attack)", {"type": "ranged_attack", "attacker": "@foe", "attacker_key": FOE_KEY, "target": "@hero", "from": "@f", "to": "@h", "hit": true, "crit": false, "damage": 4, "natural": 13, "rolls": [13], "mode": 0, "reasons": [], "with": "shortbow", "spell": false})
	add.call("Attacks", "Sacred Flame: the column of light (save, failed)", {"type": "save", "actor": "@foe", "actor_key": FOE_KEY, "by": "@hero", "from": "@h", "to": "@f", "ability": "dex", "dc": 13, "natural": 6, "modifier": 2, "total": 8, "success": false, "damage": 6, "with": "sacred_flame"})
	add.call("Attacks", "Sacred Flame, saved (save)", {"type": "save", "actor": "@foe", "actor_key": FOE_KEY, "by": "@hero", "from": "@h", "to": "@f", "ability": "dex", "dc": 13, "natural": 17, "modifier": 2, "total": 19, "success": true, "damage": 0, "with": "sacred_flame"})
	# class features
	add.call("Features", "Disengage (disengage)", {"type": "disengage", "actor": "@hero", "bonus": false})
	add.call("Features", "Dash (dash)", {"type": "dash", "actor": "@hero", "bonus": true, "moves": 12})
	add.call("Features", "Steady Aim (steady_aim)", {"type": "steady_aim", "actor": "@hero"})
	add.call("Features", "Action Surge (action_surge)", {"type": "action_surge", "actor": "@hero", "uses": 0, "of": 1})
	add.call("Features", "Divine Spark (divine_spark)", {"type": "divine_spark", "actor": "@hero", "target": "@ally", "heal": 6, "from": "@h", "to": "@h", "uses": 0, "of": 1},
		[], )
	add.call("Features", "Uncanny Dodge (uncanny_dodge)", {"type": "uncanny_dodge", "actor": "@hero", "attacker": "@foe", "before": 8, "damage": 4})
	add.call("Features", "A use back after a rest (feature_back)", {"type": "feature_back", "actor": "@hero", "feature": "action_surge", "uses": 1})
	add.call("Features", "Second Wind (second_wind)", {"type": "second_wind", "actor": "@hero", "uses": 1, "of": 2},
		[], )
	add.call("Features", "A Second Wind back (second_wind_back)", {"type": "second_wind_back", "actor": "@hero", "uses": 2})
	add.call("Features", "XP shared (xp)", {"type": "xp", "actor": "@foe", "key": FOE_KEY, "xp": 50, "shares": {}})
	add.call("Features", "A level up: the flourish (level_up)", {"type": "level_up", "actor": "@hero", "level": 2, "hp_gain": 7, "max_hp": 19, "hit_dice": 2, "proficiency": 2, "asi": {}, "features": ["Action Surge"], "later": [], "expertise": [], "xp": 300, "next": 900})
	# life and death
	add.call("Life and death", "A creature falls (monster_die)", {"type": "monster_die", "actor": "@foe", "key": FOE_KEY, "name": "Goblin", "pos": "@f"})
	add.call("Life and death", "A hero drops (hero_down)", {"type": "hero_down", "actor": "@hero"})
	add.call("Life and death", "A death save, a success (death_save)", {"type": "death_save", "actor": "@hero", "natural": 13, "success": true})
	add.call("Life and death", "A death save, a natural 1 (death_save)", {"type": "death_save", "actor": "@hero", "natural": 1, "success": false})
	add.call("Life and death", "Stable (stabilized)", {"type": "stabilized", "actor": "@hero"})
	add.call("Life and death", "A hero dies (hero_die)", {"type": "hero_die", "actor": "@hero"})
	add.call("Life and death", "Back on their feet (revived)", {"type": "revived", "actor": "@hero"})
	add.call("Life and death", "A potion (healed)", {"type": "healed", "actor": "@hero", "by": "@hero", "item": "a potion of healing", "item_id": "potion_of_healing", "amount": 7, "rolled": 7, "hp": 12})
	add.call("Life and death", "A short rest (short_rest)", {"type": "short_rest", "actor": "@hero"})
	add.call("Life and death", "Hit Point Dice (healed)", {"type": "healed", "actor": "@hero", "by": "@hero", "item": "", "item_id": "hit_dice", "amount": 8, "rolled": 8, "hp": 15, "dice": 1, "rolls": [6], "con": 2, "hit_dice": 0},
		[{"type": "short_rest", "actor": "@hero"}])
	add.call("Life and death", "The party has fallen (party_fallen)", {"type": "party_fallen"})
	# checks and the story
	add.call("Checks and story", "A check succeeds (check_success)", {"type": "check_success", "actor": "@hero", "ability": "wis", "skill": "perception", "modifier": 3, "proficient": true, "natural": 15, "rolls": [15], "dc": 12, "total": 18})
	add.call("Checks and story", "A natural 1 on a check (check_fail)", {"type": "check_fail", "actor": "@hero", "ability": "str", "skill": "athletics", "modifier": 4, "natural": 1, "rolls": [1], "dc": 10, "total": 5})
	add.call("Checks and story", "A check with Advantage (check_success)", {"type": "check_success", "actor": "@hero", "ability": "int", "skill": "investigation", "modifier": 2, "mode": 1, "natural": 19, "rolls": [19, 3], "dc": 15, "total": 21})
	add.call("Checks and story", "An item picked up (pickup)", {"type": "pickup", "actor": "@hero", "item": "a potion of healing", "pos": "@h"})
	add.call("Checks and story", "A secret comes to light (secret_revealed)", {"type": "secret_revealed", "actor": "@hero", "index": 0, "text": "The mill wheel turns at night.", "known": 1, "of": 6})
	add.call("Checks and story", "The GM remembers (remembered)", {"type": "remembered", "actor": "@hero", "kind": "npc", "name": "Old Wenna"})
	add.call("Checks and story", "The threat clock, a portent (threat)", {"type": "threat", "clock": 2, "of": 6, "why": "doors", "portent": 0, "text": "Somewhere below, a bell rings once."})
	return out


## The events to play for a sample: the hero and the stage creature placed first, then the
## sample's own (with placeholders resolved).
static func stage_events(s: Dictionary, hero_id: String = "h_stage", hero_pos: Vector2i = Vector2i.ZERO, ally_id: String = "") -> Array:
	var ally := ally_id if ally_id != "" else hero_id
	var ids := {"@hero": hero_id, "@ally": ally, "@foe": FOE}
	var out: Array = [
		{"type": "spawned", "actor": hero_id, "pos": hero_pos},
		{"type": "spawned", "actor": FOE, "key": FOE_KEY, "pos": hero_pos + FOE_OFFSET},
	]
	for ev in s.get("pre", []) + [s["event"]]:
		out.append(_resolve(ev, ids, hero_pos))
	if s["event"]["type"] == "reset":
		out.push_front(out.pop_back())   # a reset clears the screen: the tokens come back after it
	return out


static func _resolve(v: Variant, ids: Dictionary, at: Vector2i) -> Variant:
	if v is Dictionary:
		var out := {}
		for k in v:
			if k == "to" and v[k] is Vector2i:
				out[k] = at + v[k]   # a step: an offset from the hero
			else:
				out[k] = _resolve(v[k], ids, at)
		return out
	if v is Array:
		return v.map(func(e): return _resolve(e, ids, at))
	if v is String:
		match v:
			"@h":
				return at
			"@f":
				return at + FOE_OFFSET
			"@d":
				return at + DOOR_OFFSET
		if ids.has(v):
			return ids[v]
	return v


## Where the stage's tokens are when nothing plays (the headless tests have no game).
static func stage_truth() -> Dictionary:
	return {}


# --- sounds --------------------------------------------------------------------------------

## Every sound name the game can play, as "sfx/<name>", "music/<track>",
## "music/<world>/<track>", "ambience/<kind>", "ambience/<world>/<kind>", in groups.
static func sound_names() -> Array:
	var seen := {}
	var out: Array = []
	var add := func(n: String) -> void:
		if not seen.has(n):
			seen[n] = true
			out.append(n)
	for s in event_samples():
		for ev in stage_events(s):
			for by_hero in [true, false]:
				for n in AudioDirector.sound_for(ev, by_hero):
					add.call("sfx/" + n)
			for n in AudioDirector.roll_sound_for(ev) + AudioDirector.launch_sound_for(ev):
				add.call("sfx/" + n)
	add.call("sfx/gm_speak")
	for n in ["ui_hover", "ui_click", "ui_confirm", "ui_back"]:
		add.call("sfx/" + n)
	# the names that follow a key: creatures, traps, items, weapons and spells, levels, features
	for key in GameData.monsters:
		for n in AudioDirector.sound_for({"type": "attack", "attacker_key": key, "hit": true, "crit": false}, false) + \
				AudioDirector.sound_for({"type": "attack", "attacker_key": key, "hit": false, "crit": false}, false) + \
				AudioDirector.sound_for({"type": "monster_die", "key": key}, false):
			add.call("sfx/" + n)
		var spec: GameData.MonsterSpec = GameData.monsters[key]
		if spec.ranged != null:
			var w := str(spec.ranged["name"])
			for hit in [true, false]:
				for n in AudioDirector.sound_for({"type": "ranged_attack", "with": w, "hit": hit, "crit": false, "attacker_key": key}, false):
					add.call("sfx/" + n)
			for n in AudioDirector.launch_sound_for({"type": "ranged_attack", "with": w, "spell": false}):
				add.call("sfx/" + n)
	for id in GameData.traps:
		for n in AudioDirector.sound_for({"type": "trap_triggered", "trap": id}, true):
			add.call("sfx/" + n)
	for item_id in GameData.consumables.keys() + ["second_wind", "hit_dice", "divine_spark"]:
		for n in AudioDirector.sound_for({"type": "healed", "item_id": item_id}, true):
			add.call("sfx/" + n)
	for id in GameData.weapons:
		if (GameData.weapons[id] as GameData.WeaponSpec).is_ranged():
			for hit in [true, false]:
				for n in AudioDirector.sound_for({"type": "ranged_attack", "with": id, "hit": hit, "crit": false}, true):
					add.call("sfx/" + n)
			for n in AudioDirector.launch_sound_for({"type": "ranged_attack", "with": id, "spell": false}):
				add.call("sfx/" + n)
	for id in GameData.spells:
		var sp: GameData.SpellSpec = GameData.spells[id]
		if sp.kind == "save":
			for ok in [true, false]:
				for n in AudioDirector.sound_for({"type": "save", "with": id, "success": ok}, true):
					add.call("sfx/" + n)
			for n in AudioDirector.launch_sound_for({"type": "save", "with": id}):
				add.call("sfx/" + n)
		else:
			for hit in [true, false]:
				for n in AudioDirector.sound_for({"type": "ranged_attack", "with": id, "hit": hit, "crit": false, "spell": true}, true):
					add.call("sfx/" + n)
			for n in AudioDirector.launch_sound_for({"type": "ranged_attack", "with": id, "spell": true}):
				add.call("sfx/" + n)
	for lv in range(2, GameData.levels.max_level + 1):
		for n in AudioDirector.sound_for({"type": "level_up", "level": lv}, true):
			add.call("sfx/" + n)
	for f in ["action_surge", "channel_divinity"]:
		for n in AudioDirector.sound_for({"type": "feature_back", "feature": f}, true):
			add.call("sfx/" + n)
	# music and ambience, plain and per world
	var worlds: Array = [""] + GameData.settings.keys()
	for w in worlds:
		for track in ["explore", "combat", "defeat"]:
			add.call(AudioDirector.music_stems(w, track)[0])
	var kinds: Array = [GameData.dungeon.start_kind, GameData.dungeon.landing_kind] + Array(GameData.dungeon.room_kinds)
	for w in worlds:
		for k in kinds:
			add.call(AudioDirector.ambience_stems(w, k)[0])
	return out


# --- files and their status ------------------------------------------------------------------

## {file: res:// path or "", status: "owner" | "stand-in" | "generated" | "missing" | "unknown",
## note}: whose file a sound or picture stem under `root` ("res://audio/", "res://art/") is.
## "generated": byte for byte what scripts/make-placeholders.py writes (data/dev/generated.json);
## "stand-in": listed in `<root>STANDINS.json`; "unknown": an exported build (no source file).
static func asset_status(root: String, stem: String) -> Dictionary:
	var exts: Array = AssetLibrary.SOUND_EXTENSIONS if root.contains("audio") else AssetLibrary.IMAGE_EXTENSIONS
	for ext in exts:
		var path: String = root + stem + "." + ext
		var rel := path.trim_prefix("res://")
		var standins := _standins_of(root)
		var short := rel.trim_prefix(root.trim_prefix("res://"))
		if FileAccess.file_exists(path):
			if standins.has(short) or standins.has(rel):
				var e = standins.get(short, standins.get(rel))
				return {"file": path, "status": "stand-in", "note": str(e.get("source", "")) if e is Dictionary else ""}
			var gen := generated_hashes()
			if gen.has(rel) and FileAccess.get_sha256(path) == str(gen[rel]):
				return {"file": path, "status": "generated", "note": "make-placeholders.py"}
			return {"file": path, "status": "owner", "note": ""}
		if FileAccess.file_exists(path + ".import"):
			return {"file": path, "status": "unknown", "note": "imported (no source file in this build)"}
	return {"file": "", "status": "missing", "note": ""}


## Path ("audio/sfx/step.wav") -> SHA-256 of every file scripts/make-placeholders.py writes.
## Written by scripts/list-generated.py.
static func generated_hashes() -> Dictionary:
	if _generated.is_empty() and FileAccess.file_exists(GENERATED_PATH):
		var data = JSON.parse_string(FileAccess.get_file_as_string(GENERATED_PATH))
		if data is Dictionary and data.get("files") is Dictionary:
			_generated = data["files"]
	return _generated


static func _standins_of(root: String) -> Dictionary:
	if not _standins.has(root):
		var data = null
		var path := root + "STANDINS.json"
		if FileAccess.file_exists(path):
			data = JSON.parse_string(FileAccess.get_file_as_string(path))
		var files = data.get("files", data) if data is Dictionary else {}
		_standins[root] = files if files is Dictionary else {}
	return _standins[root]


## Forgets the read manifests (debug F8 reload).
static func forget() -> void:
	_generated = {}
	_standins = {}


## Every picture the map can draw: [{stem, group}] (tiles, tokens, creatures, items).
static func art_stems() -> Array:
	var out: Array = []
	for t in MapViewScript.TILE_NAMES.values():
		out.append({"stem": "tiles/" + str(t), "group": "Tiles"})
	out.append({"stem": "tiles/wall_autotile", "group": "Tiles"})
	out.append({"stem": "tokens/hero", "group": "Tokens"})
	for id in GameData.classes:
		out.append({"stem": "tokens/hero_" + str(GameData.classes[id].name).to_lower().replace(" ", "_"), "group": "Tokens"})
	for key in GameData.monsters:
		out.append({"stem": "monsters/" + str(key), "group": "Creatures"})
	var items: Array = ["item"]
	for id in GameData.consumables:
		items.append(GameData.consumables[id].name)
	for n in GameData.flavor_items:
		items.append(n)
	for id in GameData.settings:
		for n in (GameData.settings[id] as WorldSetting).items:
			items.append(n)
	var seen := {}
	for n in items:
		var stem := "items/" + str(n).to_lower().replace(" ", "_")
		if not seen.has(stem):
			seen[stem] = true
			out.append({"stem": stem, "group": "Items"})
	return out


# --- palette --------------------------------------------------------------------------------

## The colours that carry meaning: [{name, color}].
static func palette() -> Array:
	var out: Array = []
	for i in MapViewScript.HERO_COLORS.size():
		out.append({"name": "hero %d" % (i + 1), "color": MapViewScript.HERO_COLORS[i]})
	var feedback := {"hit": Presenter.HIT_COLOR, "crit": Presenter.CRIT_COLOR, "miss": Presenter.MISS_COLOR, "heal": Presenter.HEAL_COLOR,
		"door": Presenter.DOOR_COLOR, "turn": Presenter.TURN_COLOR, "fire": Presenter.FIRE_COLOR, "radiant": Presenter.RADIANT_COLOR,
		"opportunity": Presenter.OPPORTUNITY_COLOR, "level": Presenter.LEVEL_COLOR, "trap": Presenter.TRAP_COLOR}
	for n in feedback:
		out.append({"name": n, "color": feedback[n]})
	var ui := {"ui ink": UiTheme.INK, "ui muted": UiTheme.MUTED, "ui candle": UiTheme.CANDLE, "ui ember": UiTheme.EMBER,
		"ui blood": UiTheme.BLOOD, "ui wood": UiTheme.WOOD_LIGHT, "ui edge": UiTheme.EDGE}
	for n in ui:
		out.append({"name": n, "color": ui[n]})
	return out


## `c` as someone with full protanopia, deuteranopia or tritanopia sees it (Machado,
## Oliveira and Fernandes 2009, severity 1.0, applied in linear RGB).
static func simulate(c: Color, kind: String) -> Color:
	var m: Array
	match kind:
		"protanopia":
			m = [[0.152286, 1.052583, -0.204868], [0.114503, 0.786281, 0.099216], [-0.003882, -0.048116, 1.051998]]
		"deuteranopia":
			m = [[0.367322, 0.860646, -0.227968], [0.280085, 0.672501, 0.047413], [-0.011820, 0.042940, 0.968881]]
		"tritanopia":
			m = [[1.255528, -0.076749, -0.178779], [-0.078411, 0.930809, 0.147602], [0.004733, 0.691367, 0.303900]]
		_:
			return c
	var lin := c.srgb_to_linear()
	var r: float = m[0][0] * lin.r + m[0][1] * lin.g + m[0][2] * lin.b
	var g: float = m[1][0] * lin.r + m[1][1] * lin.g + m[1][2] * lin.b
	var b: float = m[2][0] * lin.r + m[2][1] * lin.g + m[2][2] * lin.b
	return Color(clampf(r, 0, 1), clampf(g, 0, 1), clampf(b, 0, 1), c.a).linear_to_srgb()


# --- screens ----------------------------------------------------------------------------------

## The screens the gallery opens (the --ui-shots list as a menu): [id, label].
const SCREENS := [
	["title", "Title"], ["play", "Title: Play here"], ["host", "Title: Host"], ["join", "Title: Join (two LAN games)"],
	["creator", "Hero creator"], ["settings", "Settings"], ["credits", "Credits"], ["sheet", "Character sheet"],
	["pause", "Esc menu"], ["pause-leave", "Esc menu: leave confirm"],
]
