class_name GameData
extends RefCounted
## Every rules number and piece of content the engine uses, loaded from game/data/
## and checked once at startup. Code reads typed fields (GameData.balance.sight_tiles),
## never raw JSON, so a typo in a data file is reported with its file and key
## instead of failing somewhere in the middle of a game. See docs/DATA.md.
##
## Loads lazily on first use; load_all() re-reads the files (debug builds bind it to F5).

const BALANCE_PATH := "res://data/rules/balance.json"
const DUNGEON_PATH := "res://data/rules/dungeon.json"
const HEROES_PATH := "res://data/rules/heroes.json"
const ITEMS_PATH := "res://data/rules/items.json"
const SKILLS_PATH := "res://data/srd/skills.json"
const MONSTERS_PATH := "res://data/srd/monsters.json"
const INSTINCTS_PATH := "res://data/rules/instincts.json"
const SPELLS_PATH := "res://data/srd/spells.json"
const TRAPS_PATH := "res://data/srd/traps.json"
const CONDITIONS_PATH := "res://data/rules/conditions.json"
const STORYTELLER_PATH := "res://data/rules/storyteller.json"   # Storyteller: event lines, sounds, Heroic Inspiration
const LOOKS_PATH := "res://data/rules/looks.json"   # Looks: skin, hair, marks, cloaks, heights (0.9.0; cosmetic)
const EQUIPMENT_PATH := "res://data/srd/equipment.json"       # 0.11.0 T1: the SRD 5.2.1 equipment (item catalogue)
const MAGIC_ITEMS_PATH := "res://data/srd/magic_items.json"   # 0.11.0 T1: the SRD 5.2.1 magic items (item catalogue)
const SHOP_PATH := "res://data/rules/shop.json"   # Shop: the peddler's stock and prices (0.11.0 T3)
const LOOT_PATH := "res://data/rules/loot.json"   # Loot: loot tables, starting gear, the classic curios (0.11.0 T4)
const BIOMES_PATH := "res://data/rules/biomes.json"   # Biomes: the shared biomes and which level is which (0.12.0 T1)
const ALL_PATHS: Array[String] = [BALANCE_PATH, DUNGEON_PATH, SKILLS_PATH, SPELLS_PATH, HEROES_PATH, ITEMS_PATH, MONSTERS_PATH, INSTINCTS_PATH, TRAPS_PATH, CONDITIONS_PATH,
	STORYTELLER_PATH, LOOKS_PATH, EQUIPMENT_PATH, MAGIC_ITEMS_PATH, SHOP_PATH, LOOT_PATH, BIOMES_PATH]
## One file per setting ("world"): <id>.json (docs/settings/README.md). Every file here is read.
const SETTINGS_DIR := "res://data/settings/"

static var balance: Balance
static var dungeon: DungeonRules
static var classes: Dictionary = {}        # class id -> HeroClass, in file order
static var default_class := ""
static var species: Dictionary = {}        # species id -> SpeciesSpec, in file order
static var backgrounds: Dictionary = {}    # background id -> BackgroundSpec, in file order
static var feats: Dictionary = {}          # feat id -> FeatSpec
static var weapons: Dictionary = {}        # weapon id -> WeaponSpec
static var armor: Dictionary = {}          # armor id -> ArmorSpec
static var heroes: HeroRules               # character-creation rules (standard array, ...)
static var skills: Dictionary = {}         # skill id -> SkillSpec
static var spells: Dictionary = {}         # spell id -> SpellSpec (cantrips and the curated level 1-3 spells)
static var casters: Dictionary = {}        # class id -> CasterSpec (spells.json casters: slots, prepared, picks)
static var monsters: Dictionary = {}       # monster key -> MonsterSpec, in file order
static var flavor_items: Array[String] = []
static var consumables: Dictionary = {}    # consumable id -> ConsumableSpec, in file order
static var _consumable_by_name: Dictionary = {}   # item name -> consumable id
static var instincts: Dictionary = {}      # monster key -> what it wants, when no setting says otherwise
static var settings: Dictionary = {}       # setting id -> WorldSetting, sorted by id
static var levels: LevelRules              # levels 1-5: XP thresholds, features, per-class tables (heroes.json levels)
static var traps: Dictionary = {}          # trap id -> TrapSpec, in file order (data/srd/traps.json)
static var thieves_tools: ToolSpec         # who picks locks and disarms traps with the kit
static var conditions: Dictionary = {}     # condition id -> ConditionSpec, in file order (data/rules/conditions.json)
static var sight_checks: Array[String] = []   # skills whose checks need sight (Blinded fails them)
## SRD 5.2.1 Rules Glossary, Damage Types: every damage type a weapon, spell, trap or stat block may name.
const DAMAGE_TYPES: Array[String] = ["acid", "bludgeoning", "cold", "fire", "force", "lightning", "necrotic", "piercing",
	"poison", "psychic", "radiant", "slashing", "thunder"]
## Conditions a stat block may be immune to that Emberdeep doesn't play (cut in DESIGN_NOTES 8.4); kept in the data.
const UNPLAYED_CONDITIONS: Array[String] = ["charmed", "deafened", "exhaustion", "petrified", "stunned"]
static var tricks: TrickRules              # Weapon Mastery, Fighting Styles, Divine Orders, sizes (heroes.json; 0.8.0 T3)
## The item catalogue (0.11.0 T1; ItemCatalogue, docs/DATA.md Items): item key -> read-only entry,
## in file order (equipment, magic items, then the items worlds register). Read it with item() / items_by().
static var catalogue: Dictionary = {}
static var catalogue_order: Array = []
static var catalogue_counts: Dictionary = {}   # {mundane, magic, played, registered} as last loaded
static var _catalogue_line := ""
## Problems found by the last load, as "file: key: what is wrong". Empty when all is well.
static var errors: Array[String] = []
## SHA-256 of every data file. Saves and replays record it, so a game is only
## replayed against the rules it was played with.
static var fingerprint := ""
static var _loaded := false


static func ensure_loaded() -> void:
	if not _loaded:
		load_all()


## Re-reads every data file. Returns the problems found (also in `errors`).
## On errors, the values that did parse are still used, with defaults for the rest.
static func load_all() -> Array[String]:
	errors = []
	var ctx := HashingContext.new()
	ctx.start(HashingContext.HASH_SHA256)
	var raw := {}
	for path in ALL_PATHS:
		var text := FileAccess.get_file_as_string(path)
		ctx.update(text.to_utf8_buffer())
		var data = JSON.parse_string(text)
		if typeof(data) != TYPE_DICTIONARY:
			errors.append("%s: not a JSON object (missing file or syntax error)" % path)
			data = {}
		raw[path] = data
	var setting_raw := {}
	for file in _setting_files():
		var text := FileAccess.get_file_as_string(SETTINGS_DIR + file)
		ctx.update(file.to_utf8_buffer())
		ctx.update(text.to_utf8_buffer())
		setting_raw[file] = JSON.parse_string(text)
	fingerprint = ctx.finish().hex_encode()
	balance = Balance.new(_Reader.new(raw[BALANCE_PATH], BALANCE_PATH, errors))
	Difficulty.load_from(_Reader.new(raw[BALANCE_PATH], BALANCE_PATH, errors))   # 0.10.0: the presets and sliders (balance.json difficulty)
	dungeon = DungeonRules.new(_Reader.new(raw[DUNGEON_PATH], DUNGEON_PATH, errors))
	_load_skills(_Reader.new(raw[SKILLS_PATH], SKILLS_PATH, errors))
	_load_conditions(_Reader.new(raw[CONDITIONS_PATH], CONDITIONS_PATH, errors))
	_load_spells(_Reader.new(raw[SPELLS_PATH], SPELLS_PATH, errors))
	_load_heroes(_Reader.new(raw[HEROES_PATH], HEROES_PATH, errors))
	levels = LevelRules.new(_Reader.new(raw[HEROES_PATH], HEROES_PATH, errors).child("levels"))
	tricks = TrickRules.new(_Reader.new(raw[HEROES_PATH], HEROES_PATH, errors))   # 0.8.0 T3: after the classes and species
	Looks.load_from(_Reader.new(raw[LOOKS_PATH], LOOKS_PATH, errors))   # 0.9.0 T5: after the species (their own skin tones)
	_load_items(_Reader.new(raw[ITEMS_PATH], ITEMS_PATH, errors))
	_load_monsters(_Reader.new(raw[MONSTERS_PATH], MONSTERS_PATH, errors))
	_load_instincts(_Reader.new(raw[INSTINCTS_PATH], INSTINCTS_PATH, errors))
	Parley.load_from(_Reader.new(raw[INSTINCTS_PATH], INSTINCTS_PATH, errors))   # 0.10.0: who talks (instincts.json talks)
	_load_traps(_Reader.new(raw[TRAPS_PATH], TRAPS_PATH, errors))
	_load_catalogue(raw[EQUIPMENT_PATH], raw[MAGIC_ITEMS_PATH])   # 0.11.0 T1: before the settings, which may register their own items
	Shop.load_from(_Reader.new(raw[SHOP_PATH], SHOP_PATH, errors))   # 0.11.0 T3: the peddler (shop.json), after the catalogue
	Storyteller.load_from(_Reader.new(raw[STORYTELLER_PATH], STORYTELLER_PATH, errors))   # before the settings: they use its families
	_load_settings(setting_raw)
	Biomes.load_from(_Reader.new(raw[BIOMES_PATH], BIOMES_PATH, errors), setting_raw)   # 0.12.0 T1: after the monsters, traps and worlds
	Loot.load_from(_Reader.new(raw[LOOT_PATH], LOOT_PATH, errors))   # 0.11.0 T4: loot tables, starting gear, classic curios
	Loot.register_catalogue()   # 0.11.0: the curios and world magic items join T1's catalogue (GameData.register_items)
	_check_goal()   # 0.10.0 T1: the lairs name monsters and room kinds that exist
	for e in errors:
		push_error("Game data: " + e)
	_loaded = true
	return errors


static func hero_class(id: String) -> HeroClass:
	ensure_loaded()
	return classes.get(id, classes.get(default_class))


static func species_of(id: String) -> SpeciesSpec:
	ensure_loaded()
	return species.get(id)


static func background_of(id: String) -> BackgroundSpec:
	ensure_loaded()
	return backgrounds.get(id)


static func feat(id: String) -> FeatSpec:
	ensure_loaded()
	return feats.get(id)


static func weapon(id: String) -> WeaponSpec:
	ensure_loaded()
	return weapons.get(id)


static func armor_of(id: String) -> ArmorSpec:
	ensure_loaded()
	return armor.get(id)


static func skill(id: String) -> SkillSpec:
	ensure_loaded()
	return skills.get(id)


static func trap(id: String) -> TrapSpec:
	ensure_loaded()
	return traps.get(id)


## The trap ids a door on a room at `depth` may carry, in file order (min_depth <= depth).
static func traps_at(depth: int) -> Array[String]:
	ensure_loaded()
	var out: Array[String] = []
	for id in traps:
		if traps[id].min_depth <= depth:
			out.append(id)
	return out


static func _load_traps(r: _Reader) -> void:
	traps.clear()
	thieves_tools = ToolSpec.new(r.child("thieves_tools"))
	var section := r.child("traps")
	for id in section.keys():
		var t := TrapSpec.new(section.child(id))
		t.id = id
		traps[id] = t
	if traps.is_empty():
		r.fail("traps", "must not be empty")


## The condition `id` (conditions.json), or null.
static func condition(id: String) -> ConditionSpec:
	ensure_loaded()
	return conditions.get(id)


static func _load_conditions(r: _Reader) -> void:
	conditions.clear()
	sight_checks = r.skill_list("sight_checks")
	var section := r.child("conditions")
	for id in section.keys():
		var c := ConditionSpec.new(section.child(id))
		c.id = id
		conditions[id] = c
	for id in conditions:   # includes and leaves name other conditions
		var c: ConditionSpec = conditions[id]
		var cr := section.child(id)
		for list_name in ["includes", "leaves"]:
			var ok: Array[String] = []
			for other in c.get(list_name):
				if conditions.has(other) and other != id:
					ok.append(other)
				else:
					cr.fail(list_name, "'%s' is not another condition" % other)
			c.set(list_name, ok)
	if conditions.is_empty():
		r.fail("conditions", "must not be empty")


static func monster(key: String) -> MonsterSpec:
	ensure_loaded()
	return monsters.get(key)


static func spell(id: String) -> SpellSpec:
	ensure_loaded()
	return spells.get(id)


## A class's spellcasting tables (spells.json casters), or null for a class without them.
static func caster(class_id: String) -> CasterSpec:
	ensure_loaded()
	return casters.get(class_id)


static func _load_spells(r: _Reader) -> void:
	spells.clear()
	casters.clear()
	var section := r.child("spells")
	for id in section.keys():
		var sp := SpellSpec.new(section.child(id))
		sp.id = id
		spells[id] = sp
	# The levels' max isn't read yet (heroes.json comes next): the tables cover levels 1-5.
	var cs := r.child("casters")
	for cid in cs.keys():
		var c := CasterSpec.new(cs.child(cid), 5)
		c.id = cid
		for list in [c.cantrip_picks, c.spell_picks]:
			for sid in list:
				var sp: SpellSpec = spells.get(sid)
				if sp == null:
					cs.child(cid).fail("picks", "'%s' is not a spell in spells.json" % sid)
				elif not (cid in sp.classes):
					cs.child(cid).fail("picks", "'%s' is not on the %s list (its classes)" % [sid, cid])
				elif (sp.level == 0) != is_same(list, c.cantrip_picks):
					cs.child(cid).fail("picks", "'%s' is %s" % [sid, "a cantrip: it goes in cantrip_picks" if sp.level == 0 else "not a cantrip: it goes in spell_picks"])
		casters[cid] = c


static func _load_skills(r: _Reader) -> void:
	skills.clear()
	var section := r.child("skills")
	for id in section.keys():
		skills[id] = SkillSpec.new(section.child(id))
	if skills.is_empty():
		r.fail("skills", "must not be empty")


## heroes.json: the character-creation rules, then the pieces classes refer to
## (weapons, armor, feats), species and backgrounds, then the classes themselves.
## A reference to something that isn't there is an error and falls back to a safe
## choice, so a typo can't leave a hero half-built.
static func _load_heroes(r: _Reader) -> void:
	heroes = HeroRules.new(r)
	weapons.clear()
	var ws := r.child("weapons")
	for id in ws.keys():
		weapons[id] = WeaponSpec.new(ws.child(id))
	if r.data.has("extra_weapons"):   # 0.8.0 T3: weapons no kit carries (dev mode, Weapon Mastery)
		var xw := r.child("extra_weapons")
		for id in xw.keys():
			if weapons.has(id):
				xw.fail(id, "is already one of the weapons")
			else:
				weapons[id] = WeaponSpec.new(xw.child(id))
	if weapons.is_empty():
		r.fail("weapons", "must not be empty")
		weapons["fists"] = WeaponSpec.new(_Reader.new({"name": "fists", "damage": "1d4", "finesse": false}, r.path + ": weapons.fists", _scratch()))
	armor.clear()
	var arm := r.child("armor")
	for id in arm.keys():
		armor[id] = ArmorSpec.new(arm.child(id))
	feats.clear()
	var fs := r.child("feats")
	for id in fs.keys():
		feats[id] = FeatSpec.new(fs.child(id))
	species.clear()
	var sp := r.child("species")
	for id in sp.keys():
		species[id] = SpeciesSpec.new(sp.child(id))
	backgrounds.clear()
	var bg := r.child("backgrounds")
	for id in bg.keys():
		backgrounds[id] = BackgroundSpec.new(bg.child(id))
	classes.clear()
	var section := r.child("classes")
	for id in section.keys():
		classes[id] = HeroClass.new(section.child(id))
	default_class = r.str_("default_class", "fighter")
	if not classes.has(default_class):
		r.fail("default_class", "'%s' is not one of the classes" % default_class)
		if classes.is_empty():
			classes[default_class] = HeroClass.new(_Reader.new({}, r.path + ": classes." + default_class, r.errors))
		else:
			default_class = classes.keys()[0]
	if species.is_empty():
		r.fail("species", "must not be empty")
		species["human"] = SpeciesSpec.new(_Reader.new({"name": "Human", "speed": 30, "hp_per_level": 0, "skill_choices": [], "skill_count": 0, "feat": "", "lucky": false}, r.path + ": species.human", _scratch()))
	if backgrounds.is_empty():
		r.fail("backgrounds", "must not be empty")
		backgrounds["none"] = BackgroundSpec.new(_Reader.new({"name": "Wanderer", "abilities": ["str", "dex", "con"], "skills": [], "feat": ""}, r.path + ": backgrounds.none", _scratch()))
	# Cross-references, checked once everything is loaded.
	for id in species:
		var s: SpeciesSpec = species[id]
		if s.feat != "" and not feats.has(s.feat):
			sp.child(id).fail("feat", "'%s' is not one of the feats" % s.feat)
			s.feat = ""
		var ok_feats: Array[String] = []
		for f in s.feat_choices:
			if feats.has(f) and not f in ok_feats:
				ok_feats.append(f)
			else:
				sp.child(id).fail("feat_choices", "'%s' is not one of the feats (or is repeated)" % f)
		s.feat_choices = ok_feats
		s.id = id
	for id in backgrounds:
		var b: BackgroundSpec = backgrounds[id]
		if b.feat != "" and not feats.has(b.feat):
			bg.child(id).fail("feat", "'%s' is not one of the feats" % b.feat)
			b.feat = ""
		b.id = id
	for id in classes:
		var c: HeroClass = classes[id]
		var cr := _Reader.new(section.data.get(id, {}), section.path + "." + id, r.errors)
		c.id = id
		if not weapons.has(c.weapon):
			cr.fail("weapon", "'%s' is not one of the weapons" % c.weapon)
			c.weapon = weapons.keys()[0]
		if c.armor != "" and not armor.has(c.armor):
			cr.fail("armor", "'%s' is not one of the armor (use \"\" for none)" % c.armor)
			c.armor = ""
		if c.ranged != "" and not (weapons.has(c.ranged) and GameData.weapons[c.ranged].is_ranged()) and not spells.has(c.ranged):
			cr.fail("ranged", "'%s' is neither a ranged weapon (one with a range) nor a spell in spells.json (use \"\" for none)" % c.ranged)
			c.ranged = ""
		if spells.has(c.ranged) and c.spellcasting == "":
			cr.fail("spellcasting", "a class that casts '%s' needs a spellcasting ability" % c.ranged)
			c.spellcasting = "int"
		if not species.has(c.suggested_species):
			cr.fail("suggested_species", "'%s' is not one of the species" % c.suggested_species)
			c.suggested_species = species.keys()[0]
		if not backgrounds.has(c.suggested_background):
			cr.fail("suggested_background", "'%s' is not one of the backgrounds" % c.suggested_background)
			c.suggested_background = backgrounds.keys()[0]
		c.kit_a()
		for kid in c.kits:
			if kid == "a":
				continue
			var k: Kit = c.kits[kid]
			var kr := _Reader.new({}, section.path + "." + id + ".equipment_options." + kid, r.errors)
			if not weapons.has(k.weapon):
				kr.fail("weapon", "'%s' is not one of the weapons" % k.weapon)
				k.weapon = c.weapon
			if k.armor != "" and not armor.has(k.armor):
				kr.fail("armor", "'%s' is not one of the armor (use \"\" for none)" % k.armor)
				k.armor = ""
			if k.ranged != "" and not (weapons.has(k.ranged) and weapons[k.ranged].is_ranged()) and not (spells.has(k.ranged) and c.spellcasting != ""):
				kr.fail("ranged", "'%s' is neither a ranged weapon nor a spell this class casts (use \"\" for none)" % k.ranged)
				k.ranged = ""
		var array := c.abilities.values()
		array.sort()
		var want := heroes.standard_array.duplicate()
		want.sort()
		if array != want:
			cr.fail("abilities", "must use the standard array %s once each, got %s" % [str(heroes.standard_array), str(c.abilities.values())])


## The consumable an inventory entry (an item name) is, or null for a flavor item.
static func consumable_named(item_name: String) -> ConsumableSpec:
	ensure_loaded()
	var id: String = _consumable_by_name.get(item_name, "")
	return consumables.get(id)




static func _load_items(r: _Reader) -> void:
	flavor_items = r.strings("flavor_items", ["something"])
	consumables.clear()
	_consumable_by_name.clear()
	var section := r.child("consumables")
	for id in section.keys():
		var spec := ConsumableSpec.new(section.child(id))
		spec.id = id
		if spec.name.is_empty() or _consumable_by_name.has(spec.name):
			section.fail(id, "name '%s' is empty or used by another consumable" % spec.name)
			continue
		consumables[id] = spec
		_consumable_by_name[spec.name] = id


static func _load_monsters(r: _Reader) -> void:
	monsters.clear()
	var list: Array = r.array("monsters")
	for i in list.size():
		var spec := MonsterSpec.new(_Reader.new(list[i], "%s: monsters[%d]" % [r.path, i], errors))
		if spec.key.is_empty() or monsters.has(spec.key):
			errors.append("%s: monsters[%d]: key '%s' is empty or repeated" % [r.path, i, spec.key])
			continue
		spec.xp = balance.xp_for_cr(spec.cr) if balance != null else -1
		if spec.xp < 0:
			errors.append("%s: monsters[%d]: cr: %s has no XP in %s encounters.xp_by_cr" % [r.path, i, str(spec.cr), BALANCE_PATH])
			spec.xp = maxi(1, roundi(200.0 * spec.cr))   # the SRD's 200 XP per CR below CR 2, as a fallback
		monsters[spec.key] = spec
	var defenses := r.child("defenses")
	for key in defenses.keys():
		if not monsters.has(key):
			defenses.fail(key, "is not one of the monsters")
	for key in monsters:
		if not defenses.data.has(key):
			defenses.fail(key, "missing: every monster needs its saves and defenses")
			continue
		monsters[key].read_defenses(defenses.child(key))
	_load_monster_traits(r)


## monsters.json `traits` (0.8.0 T3, docs/DATA.md Creature traits): every creature's type,
## size, the traits Traits plays, its attacks and its Multiattack. Read after the stat lines.
static func _load_monster_traits(r: _Reader) -> void:
	var section := r.child("traits")
	for key in section.keys():
		if not monsters.has(key):
			section.fail(key, "is not one of the monsters")
	for key in monsters:
		if not section.data.has(key):
			section.fail(key, "missing: every monster needs its type and size")
			continue
		monsters[key].read_traits(section.child(key))


## A Challenge Rating as the SRD writes it ("1/8", "1/2", "3") as a number, or -1.
static func parse_cr(text: String) -> float:
	var t := text.strip_edges()
	if t.is_valid_int():
		return float(t.to_int()) if t.to_int() >= 0 else -1.0
	var parts := t.split("/")
	if parts.size() == 2 and parts[0].is_valid_int() and parts[1].is_valid_int() and parts[1].to_int() > 0 and parts[0].to_int() >= 0:
		return float(parts[0].to_int()) / float(parts[1].to_int())
	if t.is_valid_float() and t.to_float() >= 0.0:
		return t.to_float()
	return -1.0


# --- 0.11.0 T1: the item catalogue (data/srd/equipment.json, magic_items.json; ItemCatalogue) ---

## Any item by key: SRD equipment, SRD magic item, or a world's or the classic dungeon's own
## ("<world>__<key>", "classic__<key>"). Every entry has key, name, category, rarity ("mundane"
## for equipment), value_cp, weight_lb, played, source ("equipment" | "magic" | the world id),
## world ("" for the SRD's) and its file's own fields. {} for an unknown key. Read-only.
static func item(key: String) -> Dictionary:
	ensure_loaded()
	return catalogue.get(key, {})


## The items that pass `filter`, in catalogue order (read-only entries). Filter keys:
## category, rarity, source, world (each a value or a list of values; world "" is the SRD's),
## played, consumable, priceless, cursed, attunement (needs attunement), magic (bool), and
## min_value_cp / max_value_cp. An unknown key matches nothing. {} gives every item.
static func items_by(filter: Dictionary = {}) -> Array:
	ensure_loaded()
	var out: Array = []
	for k in catalogue_order:
		if ItemCatalogue.matches(catalogue[k], filter):
			out.append(catalogue[k])
	return out


## The item whose name is `item_name` (any case; a leading "a ", "an " or "the " ignored), or {}.
static func item_named(item_name: String) -> Dictionary:
	ensure_loaded()
	var want := item_name.strip_edges().to_lower()
	for article in ["a ", "an ", "the "]:
		if want.begins_with(article):
			want = want.substr(article.length())
	for k in catalogue_order:
		if str(catalogue[k]["name"]).to_lower() == want:
			return catalogue[k]
	return {}


## Adds a world's (or the classic dungeon's, source "classic") own items to the catalogue, each
## keyed "<source>__<key>" in the SRD's shape (ItemCatalogue.read_extra). Call it while the data
## loads (load_all clears them first: a setting's reader, or a loader called from load_all after
## the catalogue). Returns the problems found, also added to `errors`.
static func register_items(source: String, entries: Array, where: String = "") -> Array[String]:
	var errs: Array[String] = []
	var got := ItemCatalogue.read_extra(source, entries, where if where != "" else "%s items" % source, catalogue, errs)
	for k in got["order"]:
		catalogue[k] = got["items"][k]
		catalogue_order.append(k)
	catalogue_counts["registered"] = int(catalogue_counts.get("registered", 0)) + got["order"].size()
	errors.append_array(errs)
	return errs


static func _load_catalogue(equipment, magic) -> void:
	var got := ItemCatalogue.read(equipment if typeof(equipment) == TYPE_DICTIONARY else {}, magic if typeof(magic) == TYPE_DICTIONARY else {}, errors, EQUIPMENT_PATH, MAGIC_ITEMS_PATH)
	catalogue = got["items"]
	catalogue_order = got["order"]
	catalogue_counts = got["counts"]
	catalogue_counts["registered"] = 0
	errors.append_array(ItemCatalogue.check_engine(catalogue, EQUIPMENT_PATH))
	var line := "Item catalogue: %d mundane, %d magic items (%d played)" % [catalogue_counts["mundane"], catalogue_counts["magic"], catalogue_counts["played"]]
	if line != _catalogue_line:   # printed once, and again only when a reload changes it
		print(line)
		_catalogue_line = line


## A setting by id, or null for "" (the classic dungeon) and unknown ids.
static func setting(id: String) -> WorldSetting:
	ensure_loaded()
	return settings.get(id)


## 0.12.0 T5: the playtest's --new-creatures switch (a test tool's, never set in play): the
## creatures met only in their biomes join the even pick too (in_common_pool()).
static var pool_all := false


## Whether creature `key` may be picked by an ordinary room's encounter roll when no biome weights
## say otherwise (GameState.roll_monster_group): never a lair's dread creature (0.10.0), and a
## creature met only in its biomes (`biome_only`, 0.12.0 T5) only when a biome's monster_weights
## name it (T1) or the playtest's --new-creatures puts it in the mix (pool_all).
static func in_common_pool(key: String) -> bool:
	var sp: MonsterSpec = monsters.get(key)
	return sp != null and not sp.lair and (pool_all or not sp.biome_only)


## What a creature wants, for the GM: the setting's instinct, else the default one, else "".
static func instinct(key: String, world: WorldSetting = null) -> String:
	ensure_loaded()
	if world != null and world.instinct(key) != "":
		return world.instinct(key)
	return str(instincts.get(key, ""))


## The JSON files in SETTINGS_DIR, sorted (so a random pick by index is stable).
static func _setting_files() -> Array:
	var files: Array = []
	for f in DirAccess.get_files_at(SETTINGS_DIR):
		if f.ends_with(".json"):
			files.append(f)
	files.sort()
	return files


static func _load_settings(raw: Dictionary) -> void:
	settings.clear()
	for file in raw:
		var path: String = SETTINGS_DIR + file
		var s := WorldSetting.from_data(raw[file], path, str(file).get_basename(), errors)
		if s != null:
			settings[s.id] = s


## The lairs' creatures (dungeon.json goal.classic_lair, each world's lair) are monsters with
## lair: true, and their escorts are monsters (0.10.0 T1). A bad key: no lair creature (Run
## then places none) or that escort left out.
static func _check_goal() -> void:
	var lairs: Array = [["%s: goal.classic_lair" % DUNGEON_PATH, dungeon.classic_lair]]
	for id in settings:
		lairs.append(["%s%s.json: lair" % [SETTINGS_DIR, id], settings[id].lair])
	for pair in lairs:
		var spec: Dictionary = pair[1]
		var key := str(spec.get("creature", ""))
		if key != "" and (not monsters.has(key) or not monsters[key].lair):
			errors.append("%s: creature '%s' is not a monster with lair: true in %s" % [pair[0], key, MONSTERS_PATH])
			spec["creature"] = ""
		var kept: Array = []
		for e in spec.get("escort", []):
			if monsters.has(str(e)) and not monsters[str(e)].lair:
				kept.append(str(e))
			else:
				errors.append("%s: escort '%s' is not an ordinary monster in %s" % [pair[0], str(e), MONSTERS_PATH])
		spec["escort"] = kept


static func _load_instincts(r: _Reader) -> void:
	instincts.clear()
	var section := r.child("instincts")
	for key in section.keys():
		if not monsters.has(key):
			section.fail(key, "is not a monster key in monsters.json")
		elif typeof(section.data[key]) != TYPE_STRING or str(section.data[key]).strip_edges().is_empty():
			section.fail(key, "expected text: what the creature wants")
		else:
			instincts[key] = str(section.data[key]).strip_edges()


## An error list for built-in fallbacks, whose own defaults needn't be reported.
static func _scratch() -> Array[String]:
	var out: Array[String] = []
	return out


# --- typed rules -----------------------------------------------------------------

class Balance:
	## The SRD 5.2.1 encounter difficulties, in the column order of xp_budget_per_character.
	const DIFFICULTIES: Array[String] = ["low", "moderate", "high"]
	var speed_tiles: int
	var sight_tiles: int
	var lose_track_turns: int
	var path_budget: int
	var chase_range: int     # beyond this grid distance a creature doesn't even search for a path
	var stabilize_dc: int
	var max_log: int
	var max_party: int       # heroes in one game, hot-seat and online together; joins beyond it are refused
	var starting_items: Array[String] = []   # item names every new hero carries
	var gm_max_spawns_per_room: int
	var gm_max_actions_per_turn: int
	var gm_max_chain: int
	var gm_dc_min: int
	var gm_dc_max: int
	var gm_max_spawn_count: int
	var threat_max: int               # the threat clock's size (worlds only)
	var threat_doors_per_step: int    # doors opened per step of the clock
	var threat_long_fight_rounds: int # a fight this long or longer fills a step
	var monster_chance: float
	var item_chance: float
	# Encounter building (SRD 5.2.1 Gameplay Toolbox, Combat Encounter Difficulty; docs/DATA.md)
	var max_cr_base: float       # strongest creature a room at depth d may hold: max_cr_base + max_cr_per_depth x d
	var max_cr_per_depth: float
	var max_group: int
	var max_per_character: int   # at most this many creatures per hero in one group
	var xp_by_cr: Array = []     # [[cr, xp], ...] by CR: SRD 5.2.1 Experience Points by Challenge Rating
	var xp_budget: Array = []    # index level - 1 -> [low, moderate, high]: SRD 5.2.1 XP Budget per Character
	var difficulty_bands: Array = []   # [{from_depth, difficulty, share}], from_depth rising, the first 0
	var breather_chance: float   # share of monster rooms that spend only breather_share of the budget
	var breather_share: float
	var max_cr_by_level: Array = []   # index party level - 1 -> the CR cap a party of that level allows (never dropping); [] for depth alone
	var share_by_level: Array = []   # index party level - 1 -> the room's budget share is multiplied by this; [] for 1
	var share_by_party_size: Array = []   # index heroes - 1 -> the room's budget share is multiplied by this; [] for 1
	var min_spend_by_level: Array = []   # index party level - 1 -> a kind is picked only if its group spends at least this share of the budget (when any can); [] for 0
	var leader_from_level: int   # mixed groups (a leader and its minions) from this party level; 0: never
	var leader_chance: float     # share of such rooms (not breathers) led by a leader
	var leader_share: float      # the leader costs at most this share of the budget
	var rest_safe_tiles: int     # no short rest with a creature this close (grid steps) to a standing hero
	var long_rest_interrupt_chance: float = 0.2   # a long rest's wandering-creature roll (long_rest)
	var monsters_shoot: bool     # creatures with a ranged attack use it (combat.monsters_shoot)
	var xp_multiplier: float     # a fallen creature's XP x this is shared by the party (advancement)

	func _init(r: _Reader) -> void:
		speed_tiles = r.int_("speed_tiles", 6, 1, 40)
		sight_tiles = r.int_("sight_tiles", 8, 1, 40)
		lose_track_turns = r.int_("lose_track_turns", 2, 1, 20)
		path_budget = r.int_("path_budget", 512, 16, 100000)
		chase_range = r.int_("chase_range", 30, 2, 1000)
		stabilize_dc = r.int_("stabilize_dc", 10, 1, 30)
		max_log = r.int_("max_log", 200, 10, 10000)
		max_party = r.int_("max_party", 6, 1, 8)
		for v in r.array("starting_items"):
			if typeof(v) == TYPE_STRING and not str(v).strip_edges().is_empty() and str(v).length() <= 48:
				starting_items.append(str(v))
			else:
				r.fail("starting_items", "every entry must be an item name (text, 1-48 characters)")
		if starting_items.size() > 10:
			r.fail("starting_items", "at most 10 items")
			starting_items.resize(10)
		var gm := r.child("gm")
		gm_max_spawns_per_room = gm.int_("max_spawns_per_room", 3, 0, 20)
		gm_max_actions_per_turn = gm.int_("max_actions_per_turn", 4, 0, 20)
		gm_max_chain = gm.int_("max_chain", 2, 0, 10)
		gm_dc_min = gm.int_("dc_min", 5, 1, 30)
		gm_dc_max = gm.int_("dc_max", 30, gm_dc_min, 40)
		gm_max_spawn_count = gm.int_("max_spawn_count", 3, 1, 20)
		threat_max = gm.int_("threat_max", 6, 1, 30)
		threat_doors_per_step = gm.int_("threat_doors_per_step", 3, 1, 100)
		threat_long_fight_rounds = gm.int_("threat_long_fight_rounds", 6, 1, 100)
		var enc := r.child("encounters")
		monster_chance = enc.float_("monster_chance", 0.45, 0.0, 1.0)
		item_chance = enc.float_("item_chance", 0.3, 0.0, 1.0)
		max_cr_base = enc.float_("max_cr_base", 0.125, 0.0, 30.0)
		max_cr_per_depth = enc.float_("max_cr_per_depth", 0.09375, 0.0, 30.0)
		max_group = enc.int_("max_group", 4, 1, 20)
		max_per_character = enc.int_("max_per_character", 2, 1, 20)
		breather_chance = enc.float_("breather_chance", 0.0, 0.0, 1.0)
		breather_share = enc.float_("breather_share", 0.5, 0.0, 1.0)
		_read_xp_by_cr(enc)
		_read_xp_budget(enc)
		_read_difficulty_bands(enc)
		_read_max_cr_by_level(enc)
		min_spend_by_level = _read_by_level(enc, "min_spend_by_level", false)
		share_by_level = _read_by_level(enc, "share_by_level", false, 4.0)
		share_by_party_size = _read_by_level(enc, "share_by_party_size", false, 4.0)
		var lead := enc.child("leaders") if enc.data.has("leaders") else _Reader.new({}, enc.path + ".leaders", enc.errors)
		leader_from_level = lead.int_("from_level", 0, 0, 20)
		leader_chance = lead.float_("chance", 0.0, 0.0, 1.0)
		leader_share = lead.float_("share", 0.5, 0.05, 1.0)
		var rest := r.child("rest")
		rest_safe_tiles = rest.int_("safe_tiles", 8, 0, 100)
		if r.data.has("long_rest"):
			long_rest_interrupt_chance = r.child("long_rest").float_("interrupt_chance", 0.2, 0.0, 1.0)
		var combat := r.child("combat")
		monsters_shoot = combat.bool_("monsters_shoot", true)
		xp_multiplier = r.child("advancement").float_("xp_multiplier", 1.0, 0.0, 100.0)

	## The XP a creature of Challenge Rating `cr` is worth, or -1 if the table has no such CR.
	func xp_for_cr(cr: float) -> int:
		for row in xp_by_cr:
			if absf(float(row[0]) - cr) < 0.0001:
				return int(row[1])
		return -1

	## SRD 5.2.1 XP Budget per Character for one hero of `level` at `difficulty`
	## ("low", "moderate" or "high"). Levels past the table use its last row.
	func xp_budget_per_character(level: int, difficulty: String) -> int:
		var row: Array = xp_budget[clampi(level, 1, xp_budget.size()) - 1]
		return int(row[maxi(0, DIFFICULTIES.find(difficulty))])

	## The strongest creature (CR) a room at `depth` may hold for a party whose lowest level
	## is `party_level`: the depth's cap, or the party level's (max_cr_by_level) if higher
	## (SRD 5.2.1 Gameplay Toolbox, Troubleshooting: Powerful Creatures). Levels past the
	## table use its last row; an empty table leaves depth alone.
	func share_for(party_level: int) -> float:
		if share_by_level.is_empty() or party_level < 1:
			return 1.0
		return float(share_by_level[clampi(party_level, 1, share_by_level.size()) - 1])

	func share_for_size(heroes: int) -> float:
		if share_by_party_size.is_empty() or heroes < 1:
			return 1.0
		return float(share_by_party_size[clampi(heroes, 1, share_by_party_size.size()) - 1])

	func min_spend_for(party_level: int) -> float:
		if min_spend_by_level.is_empty() or party_level < 1:
			return 0.0
		return float(min_spend_by_level[clampi(party_level, 1, min_spend_by_level.size()) - 1])

	func max_cr_for(depth: int, party_level: int) -> float:
		var cap := max_cr_base + max_cr_per_depth * depth
		if max_cr_by_level.is_empty() or party_level < 1:
			return cap
		return maxf(cap, float(max_cr_by_level[clampi(party_level, 1, max_cr_by_level.size()) - 1]))

	## The difficulty band a room at `depth` belongs to: {from_depth, difficulty, share}.
	func band_for(depth: int) -> Dictionary:
		var out: Dictionary = difficulty_bands[0]
		for band in difficulty_bands:
			if depth >= int(band["from_depth"]):
				out = band
		return out

	## xp_by_cr: {"1/8": 25, "1": 200, ...}; keys are CRs as the SRD writes them, values
	## whole XP that never drop as CR rises.
	func _read_xp_by_cr(enc: _Reader) -> void:
		var table := enc.child("xp_by_cr")
		for k in table.keys():
			var cr := GameData.parse_cr(str(k))
			var v = table.data[k]
			if cr < 0.0:
				table.fail(str(k), "is not a Challenge Rating like 1/8, 1/2 or 3")
			elif typeof(v) not in [TYPE_INT, TYPE_FLOAT] or float(v) != floorf(float(v)) or int(v) < 0:
				table.fail(str(k), "expected whole XP (0 or more), got %s" % str(v))
			else:
				xp_by_cr.append([cr, int(v)])
		xp_by_cr.sort_custom(func(a, b): return a[0] < b[0])
		for i in range(1, xp_by_cr.size()):
			if int(xp_by_cr[i][1]) < int(xp_by_cr[i - 1][1]):
				table.fail("", "XP must not drop as CR rises (CR %s is worth less than CR %s)" % [xp_by_cr[i][0], xp_by_cr[i - 1][0]])
				break
		if xp_by_cr.is_empty():
			table.fail("", "must not be empty")

	## xp_budget_per_character: {"1": [low, moderate, high], "2": ...}: every level from 1
	## up, each row low <= moderate <= high, no column dropping as level rises.
	func _read_xp_budget(enc: _Reader) -> void:
		var table := enc.child("xp_budget_per_character")
		var level := 1
		while table.data.has(str(level)):
			var row = table.data[str(level)]
			var ok: bool = typeof(row) == TYPE_ARRAY and row.size() == 3
			if ok:
				for v in row:
					ok = ok and typeof(v) in [TYPE_INT, TYPE_FLOAT] and float(v) == floorf(float(v)) and int(v) > 0
			if ok:
				ok = int(row[0]) <= int(row[1]) and int(row[1]) <= int(row[2])
			if ok and not xp_budget.is_empty():
				for c in 3:
					ok = ok and int(row[c]) >= int(xp_budget[-1][c])
			if not ok:
				table.fail(str(level), "expected [low, moderate, high]: whole XP above 0, low <= moderate <= high, none below level %d's" % (level - 1))
				row = xp_budget[-1] if not xp_budget.is_empty() else [50, 75, 100]
			xp_budget.append([int(row[0]), int(row[1]), int(row[2])])
			level += 1
		for k in table.keys():
			if not str(k).is_valid_int() or int(str(k)) < 1 or int(str(k)) > xp_budget.size():
				table.fail(str(k), "is not a level in an unbroken run from 1")
		if xp_budget.is_empty():
			table.fail("1", "missing: the table must start at level 1")
			xp_budget.append([50, 75, 100])

	## max_cr_by_level: {"1": "1/8", "2": "1/2", ...}: an unbroken run of party levels from 1,
	## each a Challenge Rating as the SRD writes it (or a number), never dropping as the
	## level rises. Absent: depth alone caps a room's creatures.
	func _read_max_cr_by_level(enc: _Reader) -> void:
		max_cr_by_level = _read_by_level(enc, "max_cr_by_level", true)

	## A table by party level ({"1": v, "2": v, ...}, an unbroken run from 1; absent: []).
	## cr: each value a Challenge Rating (0-30) that never drops as the level rises; else a
	## number from 0 to `most`.
	func _read_by_level(enc: _Reader, key: String, cr: bool, most: float = 1.0) -> Array:
		var out: Array = []
		if not enc.data.has(key):
			return out
		var table := enc.child(key)
		var level := 1
		while table.data.has(str(level)):
			var v = table.data[str(level)]
			var x := -1.0
			if typeof(v) == TYPE_STRING and cr:
				x = GameData.parse_cr(str(v))
			elif typeof(v) in [TYPE_INT, TYPE_FLOAT]:
				x = float(v)
			var top := 30.0 if cr else most
			var fallback := float(out[-1]) if not out.is_empty() else 0.0
			if x < 0.0 or x > top:
				table.fail(str(level), ("expected a Challenge Rating like 1/8, 1/2 or 2, got %s" % str(v)) if cr else ("expected a number from 0 to %s, got %s" % [str(most), str(v)]))
				x = fallback
			elif cr and not out.is_empty() and x < float(out[-1]):
				table.fail(str(level), "CR %s is below level %d's (the cap must not drop as the party levels)" % [str(v), level - 1])
				x = fallback
			out.append(x)
			level += 1
		for k in table.keys():
			if not str(k).is_valid_int() or int(str(k)) < 1 or int(str(k)) > out.size():
				table.fail(str(k), "is not a level in an unbroken run from 1")
		return out

	## difficulty_by_depth: [{from_depth, difficulty, share}], the first from depth 0,
	## from_depth rising; difficulty names a column of the XP budget table.
	func _read_difficulty_bands(enc: _Reader) -> void:
		var list := enc.array("difficulty_by_depth")
		for i in list.size():
			var band := _Reader.new(list[i], "%s.difficulty_by_depth[%d]" % [enc.path, i], enc.errors)
			var from := band.int_("from_depth", 0, 0, 100000)
			var difficulty := band.str_("difficulty", "low")
			if not (difficulty in DIFFICULTIES):
				band.fail("difficulty", "'%s' is not one of %s" % [difficulty, ", ".join(DIFFICULTIES)])
				difficulty = "low"
			var share := band.float_("share", 1.0, 0.0, 10.0)
			if difficulty_bands.is_empty() and from != 0:
				band.fail("from_depth", "the first band must start at depth 0")
				from = 0
			elif not difficulty_bands.is_empty() and from <= int(difficulty_bands[-1]["from_depth"]):
				band.fail("from_depth", "%d does not come after the band before (%d)" % [from, difficulty_bands[-1]["from_depth"]])
				continue
			difficulty_bands.append({"from_depth": from, "difficulty": difficulty, "share": share})
		if difficulty_bands.is_empty():
			enc.fail("difficulty_by_depth", "must not be empty")
			difficulty_bands.append({"from_depth": 0, "difficulty": "low", "share": 1.0})


class DungeonRules:
	var generator_version: int
	var start_rect: Rect2i
	var start_kind: String
	var max_attempts: int
	var shrink_after: int
	var corridor_length: Vector2i   # x = min, y = max (inclusive)
	var room_depth: Vector2i
	var room_width: Vector2i
	var small_room: Vector2i
	var exit_chance: float
	var exit_chance_deep: float
	var deep_after: int
	var room_kinds: Array[String]
	# Doors (docs/MAP_GENERATION.md#doors): [{from_depth, locked, trapped, secret}], ascending
	var door_bands: Array = []
	var lock_dc: int
	var force_dc: int
	var secret_dc: int
	var noise_tiles: int
	var gm_max_per_room: int   # locks and traps the GM may add (secure_door) per room
	var secret_item: bool
	# Stairs and levels
	var stairs_min_depth: int
	var stairs_chance: float
	var stairs_guarantee_after: int
	var depth_per_level: int
	var landing_kind: String
	# The delve's goal (0.10.0 T1, `goal`; scripts/core/run.gd): run lengths, the lair, havens
	var run_lengths: Dictionary = {}   # "short" | "standard" | "long" -> levels
	var default_length: String
	var lair_kind: String
	var lair_min_depth: int
	var lair_chance: float
	var lair_guarantee_after: int
	var classic_lair: Dictionary = {}   # {creature, escort: [keys]}
	var escort_difficulty: String
	var escort_share: float
	var escort_max: int
	var escort_min_spend: float
	var haven_interrupt_chance: float

	## The door odds for a door on a room at `depth`: {from_depth, locked, trapped, secret}.
	func door_band(depth: int) -> Dictionary:
		var out: Dictionary = door_bands[0]
		for b in door_bands:
			if int(b["from_depth"]) <= depth:
				out = b
		return out

	func _init(r: _Reader) -> void:
		generator_version = r.int_("generator_version", 1, 1, 1000000)
		var start := r.child("start_room")
		start_rect = Rect2i(start.vec2i("position", Vector2i(-3, -3)), start.vec2i("size", Vector2i(7, 6), 3, 30))
		start_kind = start.str_("kind", "entrance hall")
		max_attempts = r.int_("max_attempts", 8, 1, 100)
		shrink_after = r.int_("shrink_after", 4, 0, max_attempts)
		corridor_length = r.range_("corridor_length", Vector2i(1, 4), 1, 30)
		room_depth = r.range_("room_depth", Vector2i(4, 9), 2, 60)
		room_width = r.range_("room_width", Vector2i(4, 8), 2, 60)
		small_room = r.range_("small_room", Vector2i(3, 4), 2, 60)
		exit_chance = r.float_("exit_chance", 0.6, 0.0, 1.0)
		exit_chance_deep = r.float_("exit_chance_deep", 0.4, 0.0, 1.0)
		deep_after = r.int_("deep_after", 6, 0, 1000)
		room_kinds = r.strings("room_kinds", ["chamber"])
		var doors := r.child("doors")
		var list := doors.array("kinds_by_depth")
		for i in list.size():
			var band := _Reader.new(list[i], "%s.kinds_by_depth[%d]" % [doors.path, i], doors.errors)
			var from := band.int_("from_depth", 0, 0, 100000)
			var b := {"from_depth": from, "locked": band.float_("locked", 0.0, 0.0, 1.0),
				"trapped": band.float_("trapped", 0.0, 0.0, 1.0), "secret": band.float_("secret", 0.0, 0.0, 1.0)}
			if float(b["locked"]) + float(b["trapped"]) + float(b["secret"]) > 1.0001:
				band.fail("", "locked + trapped + secret is more than 1")
				continue
			if door_bands.is_empty() and from != 0:
				band.fail("from_depth", "the first band must start at depth 0")
				b["from_depth"] = 0
			elif not door_bands.is_empty() and from <= int(door_bands[-1]["from_depth"]):
				band.fail("from_depth", "%d does not come after the band before (%d)" % [from, door_bands[-1]["from_depth"]])
				continue
			door_bands.append(b)
		if door_bands.is_empty():
			door_bands.append({"from_depth": 0, "locked": 0.0, "trapped": 0.0, "secret": 0.0})
		lock_dc = doors.int_("lock_dc", 15, 1, 30)
		force_dc = doors.int_("force_dc", 15, 1, 30)
		secret_dc = doors.int_("secret_dc", 15, 1, 30)
		noise_tiles = doors.int_("noise_tiles", 8, 0, 40)
		gm_max_per_room = doors.int_("gm_max_per_room", 1, 0, 10)
		secret_item = doors.bool_("secret_item", true)
		var st := r.child("stairs")
		stairs_min_depth = st.int_("min_depth", 4, 1, 1000)
		stairs_chance = st.float_("chance", 0.15, 0.0, 1.0)
		stairs_guarantee_after = st.int_("guarantee_after_rooms", 14, 1, 100000)
		var lv := r.child("levels")
		depth_per_level = lv.int_("depth_per_level", 4, 0, 1000)
		landing_kind = lv.str_("landing_kind", "stair landing")
		_read_goal(r.child("goal"))

	## dungeon.json `goal` (0.10.0 T1). The creature keys are checked once the monsters are
	## loaded (GameData._check_goal()).
	func _read_goal(g: _Reader) -> void:
		var lengths := g.child("run_lengths")
		for k in ["short", "standard", "long"]:
			run_lengths[k] = lengths.int_(k, {"short": 2, "standard": 3, "long": 5}[k], 1, 50)
		default_length = g.str_("default_length", "standard")
		if not run_lengths.has(default_length):
			g.fail("default_length", "'%s' is not one of %s" % [default_length, ", ".join(run_lengths.keys())])
			default_length = "standard"
		lair_kind = g.str_("lair_kind", "lair")
		lair_min_depth = g.int_("lair_min_depth", 5, 1, 1000)
		lair_chance = g.float_("lair_chance", 0.2, 0.0, 1.0)
		lair_guarantee_after = g.int_("lair_guarantee_after_rooms", 12, 1, 100000)
		var cl := g.child("classic_lair")
		classic_lair = {"creature": cl.str_("creature", ""), "escort": Array(cl.strings("escort", []))}
		escort_difficulty = g.str_("escort_difficulty", "high")
		if not escort_difficulty in Balance.DIFFICULTIES:
			g.fail("escort_difficulty", "'%s' is not one of %s" % [escort_difficulty, ", ".join(Balance.DIFFICULTIES)])
			escort_difficulty = "high"
		escort_share = g.float_("escort_share", 1.0, 0.0, 10.0)
		escort_max = g.int_("escort_max", 4, 0, 20)
		escort_min_spend = g.float_("escort_min_spend", 0.0, 0.0, 1.0)
		haven_interrupt_chance = g.float_("haven_interrupt_chance", 0.05, 0.0, 1.0)


## Thieves' Tools (SRD 5.2.1 Equipment, Tools): who is proficient, and the Utilize DCs.
class ToolSpec:
	var name: String
	var ability: String
	var skill: String          # a skill whose proficiency also gives Advantage (Tool Proficiency)
	var pick_lock_dc: int
	var disarm_dc: int
	var classes: Array[String] = []
	var backgrounds: Array[String] = []

	func _init(r: _Reader) -> void:
		name = r.str_("name", "Thieves' Tools")
		ability = r.str_("ability", "dex")
		if not ability in Rules.ABILITIES:
			r.fail("ability", "'%s' is not one of the six abilities" % ability)
			ability = "dex"
		skill = r.str_("skill", "")
		if skill != "" and not GameData.skills.has(skill):
			r.fail("skill", "'%s' is not a known skill" % skill)
			skill = ""
		pick_lock_dc = r.int_("pick_lock_dc", 15, 1, 30)
		disarm_dc = r.int_("disarm_dc", 15, 1, 30)
		for v in r.array("classes"):
			if typeof(v) == TYPE_STRING and GameData.classes.has(str(v)):
				classes.append(str(v))
			else:
				r.fail("classes", "'%s' is not a class id in heroes.json" % str(v))
		for v in r.array("backgrounds"):
			if typeof(v) == TYPE_STRING and GameData.backgrounds.has(str(v)):
				backgrounds.append(str(v))
			else:
				r.fail("backgrounds", "'%s' is not a background id in heroes.json" % str(v))


## One trap from SRD 5.2.1's Gameplay Toolbox, as it sits on a door (data/srd/traps.json).
class TrapSpec:
	var id: String
	var name: String
	var severity: String
	var min_depth: int
	var on_lock: bool
	var detect_skill: String      # "perception" (Search, passive) or "investigation" (Study)
	var detect_dc: int
	var disarm_skill: String      # "" with disarm_dc 0: no check once found
	var disarm_dc: int
	var disarm_fail_triggers: bool
	var save: String              # an ability, or "" for none
	var save_dc: int
	var damage: String
	var extra_damage: String      # "" or more dice (the spikes)
	var damage_type: String
	var count: String             # "" or dice for how many times damage is rolled (darts)
	var half_on_save: bool
	var by_level: Array = []      # [{from_level, dc?, damage?, extra_damage?}], ascending

	func _init(r: _Reader) -> void:
		name = r.str_("name", "trap")
		severity = r.str_("severity", "nuisance")
		if not severity in ["nuisance", "deadly"]:
			r.fail("severity", "'%s' is not nuisance or deadly" % severity)
			severity = "nuisance"
		min_depth = r.int_("min_depth", 1, 1, 100000)
		on_lock = r.bool_("on_lock", false)
		var det := r.child("detect")
		detect_skill = det.str_("skill", "perception")
		if not detect_skill in ["perception", "investigation"]:
			det.fail("skill", "'%s' is not perception or investigation" % detect_skill)
			detect_skill = "perception"
		detect_dc = det.int_("dc", 15, 1, 30)
		var dis := r.child("disarm")
		disarm_skill = dis.str_("skill", "")
		if disarm_skill != "" and not GameData.skills.has(disarm_skill):
			dis.fail("skill", "'%s' is not a known skill" % disarm_skill)
			disarm_skill = ""
		disarm_dc = dis.int_("dc", 0, 0, 30)
		disarm_fail_triggers = dis.bool_("fail_triggers", false)
		var ef := r.child("effect")
		save = ef.str_("save", "")
		if save != "" and not save in Rules.ABILITIES:
			ef.fail("save", "'%s' is not an ability (or \"\" for none)" % save)
			save = ""
		save_dc = ef.int_("dc", 0, 0, 30)
		damage = ef.dice("damage", "1d6")
		extra_damage = ef.dice("extra_damage", "1d6") if ef.data.has("extra_damage") else ""
		damage_type = ef.str_("damage_type", "bludgeoning")
		count = ef.dice("count", "1d1") if ef.data.has("count") else ""
		half_on_save = ef.bool_("half_on_save", false)
		if r.data.has("by_level"):
			var last := 0
			var list := r.array("by_level")
			for i in list.size():
				var t := _Reader.new(list[i], "%s.by_level[%d]" % [r.path, i], r.errors)
				var from := t.int_("from_level", 5, 2, 20)
				if from <= last:
					t.fail("from_level", "%d does not come after the tier before (%d)" % [from, last])
					continue
				last = from
				var tier := {"from_level": from}
				if t.data.has("dc"):
					tier["dc"] = t.int_("dc", save_dc, 1, 30)
				if t.data.has("damage"):
					tier["damage"] = t.dice("damage", damage)
				if t.data.has("extra_damage"):
					tier["extra_damage"] = t.dice("extra_damage", extra_damage)
				by_level.append(tier)

	## {dc, damage, extra_damage} for a party whose highest level is `level`.
	func at_level(level: int) -> Dictionary:
		var out := {"dc": save_dc, "damage": damage, "extra_damage": extra_damage}
		for tier in by_level:
			if int(tier["from_level"]) <= level:
				for k in ["dc", "damage", "extra_damage"]:
					if tier.has(k):
						out[k] = tier[k]
		return out


class SkillSpec:
	var name: String
	var ability: String

	func _init(r: _Reader) -> void:
		name = r.str_("name", "Skill")
		ability = r.str_("ability", "str")
		if not (ability in Rules.ABILITIES):
			r.fail("ability", "'%s' is not one of the six abilities" % ability)
			ability = "str"


## A spell (data/srd/spells.json; docs/DATA.md, Spells): a cantrip or a level 1-3 spell of
## the curated list, read and checked against the schema below. What each effect kind does is
## scripts/core/spellcasting.gd's; here only the numbers are read and checked.
class SpellSpec:
	const KINDS := ["attack", "save", "auto", "heal", "effect"]
	const CASTINGS := ["action", "bonus", "reaction", "minutes"]
	const TARGETS := ["foe", "ally", "self", "point", "self_area", "dying", "dead", "space"]
	const SHAPES := ["sphere", "cube", "cone", "line", "emanation"]
	const ATTACKS := ["ranged", "melee"]
	## Each effect kind and the keys it needs: "dice", "int" (a whole number >= 0), "num", "text",
	## "list" (of text), "bool". Keys marked "?" are optional.
	const EFFECTS := {
		"d20_bonus": {"dice": "dice", "on": "list", "skill?": "bool"},
		"ac_bonus": {"amount": "int", "until?": "text"},
		"base_ac": {"base": "int"},
		"hp_bonus": {"amount": "int", "per_level": "int"},
		"advantage_against": {"until": "text"},
		"slow": {"feet": "int", "until": "text"},
		"no_reactions": {"until": "text"},
		"condition": {"condition": "text", "until?": "text", "repeat?": "text"},
		"end_condition": {"conditions": "list"},
		"stabilize": {},
		"revive": {"hp": "int", "within": "int"},
		"light": {"bright": "int", "dim": "int"},
		"teleport": {},
		"push": {"feet": "int"},
		"spiritual_weapon": {"move": "int"},
		"spirit_guardians": {"speed": "num"},
		"sleep": {"first": "text", "then": "text", "immune_condition?": "text"},
		"web": {"condition": "text", "escape": "text", "escape_skill": "text"},
		"once_per_long_rest": {},
	}
	const UNTILS := ["caster_turn_start", "caster_turn_end", "own_turn_start", "turn_end"]
	var id: String
	var name: String
	var level: int           # 0: a cantrip
	var school: String
	var classes: Array[String] = []
	var casting: String      # action | bonus | reaction | minutes
	var range: int           # feet: 0 self, 5 touch (or reach)
	var touch: bool
	var target: String
	var count: int           # targets, darts or rays at the spell's own level
	var count_per_level: int # more per slot level above
	var area: Dictionary = {}   # {shape, size (ft), width (ft, a line)} or {}
	var kind: String
	var attack: String       # ranged | melee, for kind attack
	var save: String         # ability of the saving throw, for kind save
	var half: bool           # half damage on a successful save
	var damage: String       # "" for none
	var damage_mod: bool     # plus the spellcasting modifier
	var damage_type: String
	var heal: String
	var heal_mod: bool
	var upcast_damage: String
	var upcast_heal: String
	var concentration: bool
	var duration: int        # rounds; 0 instantaneous
	var effect: Dictionary = {}   # {kind, ...} or {}
	var creature_type: String     # only creatures of this type (Hold Person: humanoid)
	var disadvantage_types: Array[String] = []   # these creature types save with Disadvantage (Shatter)
	var foes_only: bool      # an area that touches only foes (creatures of your choice)
	var unarmored: bool      # only on a creature wearing no armor (Mage Armor)
	var upgrade: Array = []  # [[character level, dice], ...] rising: the Cantrip Upgrade ("upgrade", optional)
	var upgrade_range: Array = []  # [[character level, feet], ...] rising (Spare the Dying)

	func _init(r: _Reader) -> void:
		name = r.str_("name", "Spell")
		level = r.int_("level", 0, 0, 3)
		school = r.str_("school", "evocation") if r.data.has("school") else ""
		if r.data.has("classes"):
			for c in r.array("classes"):
				if typeof(c) == TYPE_STRING:
					classes.append(str(c))
		casting = r.str_("casting", "action") if r.data.has("casting") else "action"
		if not (casting in CASTINGS):
			r.fail("casting", "'%s' is not one of %s" % [casting, str(CASTINGS)])
			casting = "action"
		range = r.int_("range", 30, 0, 2000)
		touch = r.bool_("touch", false) if r.data.has("touch") else false
		target = r.str_("target", "foe") if r.data.has("target") else "foe"
		if not (target in TARGETS):
			r.fail("target", "'%s' is not one of %s" % [target, str(TARGETS)])
			target = "foe"
		count = r.int_("count", 1, 1, 12) if r.data.has("count") else 1
		count_per_level = r.int_("count_per_level", 0, 0, 3) if r.data.has("count_per_level") else 0
		if r.data.has("area"):
			var a := r.child("area")
			var shape := a.str_("shape", "sphere")
			if not (shape in SHAPES):
				a.fail("shape", "'%s' is not one of %s" % [shape, str(SHAPES)])
				shape = "sphere"
			area = {"shape": shape, "size": a.int_("size", 5, 5, 500)}
			if shape == "line":
				area["width"] = a.int_("width", 5, 5, 60) if a.data.has("width") else 5
		if target in ["point", "self_area"] and area.is_empty():
			r.fail("area", "a spell aimed at a %s needs an area" % target)
			area = {"shape": "sphere", "size": 5}
		kind = r.str_("kind", "attack")
		if not (kind in KINDS):
			r.fail("kind", "'%s' is not one of %s" % [kind, str(KINDS)])
			kind = "attack"
		attack = r.str_("attack", "ranged") if r.data.has("attack") else ("ranged" if kind == "attack" else "")
		if kind == "attack" and not (attack in ATTACKS):
			r.fail("attack", "a spell attack is ranged or melee, got '%s'" % attack)
			attack = "ranged"
		save = r.str_("save", "") if r.data.has("save") else ""
		if kind == "save" and not (save in Rules.ABILITIES):
			r.fail("save", "a save spell needs the ability of its saving throw, got '%s'" % save)
			save = "dex"
		half = r.bool_("half", false) if r.data.has("half") else false
		damage = r.dice("damage", "1d6") if r.data.has("damage") else ""
		if kind in ["attack", "auto"] and damage == "":
			r.fail("damage", "an attack or a dart needs its damage dice")
			damage = "1d6"
		damage_mod = r.bool_("damage_mod", false) if r.data.has("damage_mod") else false
		damage_type = r.str_("damage_type", "") if r.data.has("damage_type") else ""
		heal = r.dice("heal", "1d4") if r.data.has("heal") else ""
		if kind == "heal" and heal == "":
			r.fail("heal", "a healing spell needs its dice")
			heal = "1d4"
		heal_mod = r.bool_("heal_mod", false) if r.data.has("heal_mod") else false
		if r.data.has("upcast"):
			var u := r.child("upcast")
			upcast_damage = u.dice("damage", "1d6") if u.data.has("damage") else ""
			upcast_heal = u.dice("heal", "1d4") if u.data.has("heal") else ""
		concentration = r.bool_("concentration", false) if r.data.has("concentration") else false
		duration = r.int_("duration", 0, 0, 14400) if r.data.has("duration") else 0
		if concentration and duration <= 0:
			r.fail("duration", "a Concentration spell needs its duration in rounds")
			duration = 10
		creature_type = r.str_("creature_type", "") if r.data.has("creature_type") else ""
		if r.data.has("disadvantage_types"):
			for t in r.array("disadvantage_types"):
				disadvantage_types.append(str(t))
		foes_only = r.bool_("foes_only", false) if r.data.has("foes_only") else false
		unarmored = r.bool_("unarmored", false) if r.data.has("unarmored") else false
		if r.data.has("effect"):
			_read_effect(r.child("effect"))
		if r.data.has("upgrade"):
			upgrade = _levels(r.child("upgrade"), true)
		if r.data.has("upgrade_range"):
			upgrade_range = _levels(r.child("upgrade_range"), false)

	func _read_effect(e: _Reader) -> void:
		var k := e.str_("kind", "")
		if not EFFECTS.has(k):
			e.fail("kind", "'%s' is not a known effect kind (%s)" % [k, ", ".join(EFFECTS.keys())])
			return
		effect = {"kind": k}
		var spec: Dictionary = EFFECTS[k]
		for key in spec:
			var optional := str(key).ends_with("?")
			var name_ := str(key).trim_suffix("?")
			if optional and not e.data.has(name_):
				continue
			match str(spec[key]):
				"dice": effect[name_] = e.dice(name_, "1d4")
				"int": effect[name_] = e.int_(name_, 0, 0, 1000)
				"num": effect[name_] = e.float_(name_, 1.0, 0.0, 10.0)
				"text": effect[name_] = e.str_(name_, "")
				"bool": effect[name_] = e.bool_(name_, false)
				"list":
					var l: Array = []
					for v in e.array(name_):
						l.append(str(v))
					effect[name_] = l
		if effect.has("until") and not (str(effect["until"]) in UNTILS):
			e.fail("until", "'%s' is not one of %s" % [effect["until"], str(UNTILS)])
			effect["until"] = "caster_turn_start"

	## {"5": x, "11": y} -> [[5, x], [11, y]] rising; dice values or feet.
	static func _levels(up: _Reader, dice_values: bool) -> Array:
		var out: Array = []
		for k in up.keys():
			var lv := str(k).to_int()
			var v = up.data[k]
			var ok := lv >= 1 and lv <= 20 and str(lv) == str(k)
			ok = ok and (typeof(v) == TYPE_STRING and not Dice.parse(v).is_empty() if dice_values else typeof(v) in [TYPE_INT, TYPE_FLOAT])
			if not ok:
				up.fail(str(k), "expected a character level (1-20) and %s, got %s" % ["a dice expression" if dice_values else "feet", str(v)])
			else:
				out.append([lv, str(v) if dice_values else int(v)])
		out.sort_custom(func(a, b): return a[0] < b[0])
		return out

	## The damage dice for a caster of `level` (SRD 5.2.1 Cantrip Upgrade).
	func damage_at(char_level: int) -> String:
		var out := damage
		for row in upgrade:
			if char_level >= int(row[0]):
				out = str(row[1])
		return out

	## The range in feet for a caster of `level` (Spare the Dying's Cantrip Upgrade).
	func range_at(char_level: int) -> int:
		var out := range
		for row in upgrade_range:
			if char_level >= int(row[0]):
				out = int(row[1])
		return out

	## How many targets, darts or rays with a slot of `slot_level`.
	func count_at(slot_level: int) -> int:
		return count + count_per_level * maxi(0, slot_level - level)


## A spellcasting class's tables (spells.json casters; SRD 5.2.1 Cleric and Wizard Features
## tables), one entry per level 1..max_level.
class CasterSpec:
	var id: String
	var cantrips: Array[int] = []      # cantrips known
	var prepared: Array[int] = []      # prepared level 1+ spells
	var slots: Array = []              # per level: [slots of spell level 1, 2, 3]
	var cantrip_picks: Array[String] = []
	var spell_picks: Array[String] = []
	var spellbook: int                 # 0: prepares from the class list (Cleric); else the book's first size
	var spellbook_per_level: int
	var arcane_recovery_share: float   # 0: none
	var arcane_recovery_max: int

	func _init(r: _Reader, max_level: int) -> void:
		cantrips = r.ints("cantrips", [3], 0, 10)
		prepared = r.ints("prepared", [4], 0, 30)
		for row in r.array("slots"):
			var ok: bool = typeof(row) == TYPE_ARRAY and row.size() <= 9
			var out: Array[int] = []
			if ok:
				for v in row:
					if typeof(v) not in [TYPE_INT, TYPE_FLOAT] or int(v) < 0 or int(v) > 9:
						ok = false
					else:
						out.append(int(v))
			if not ok:
				r.fail("slots", "every level is a list of slots per spell level (0-9 each), got %s" % str(row))
			slots.append(out)
		for key in ["cantrips", "prepared"]:
			if (get(key) as Array).size() < max_level:
				r.fail(key, "needs one entry per level up to %d" % max_level)
		if slots.size() < max_level:
			r.fail("slots", "needs one entry per level up to %d" % max_level)
			while slots.size() < max_level:
				slots.append([] as Array[int])
		cantrip_picks = r.strings("cantrip_picks", [] as Array[String])
		spell_picks = r.strings("spell_picks", [] as Array[String])
		spellbook = r.int_("spellbook", 0, 0, 30) if r.data.has("spellbook") else 0
		spellbook_per_level = r.int_("spellbook_per_level", 0, 0, 10) if r.data.has("spellbook_per_level") else 0
		if r.data.has("arcane_recovery"):
			var ar := r.child("arcane_recovery")
			arcane_recovery_share = ar.float_("share", 0.5, 0.0, 1.0)
			arcane_recovery_max = ar.int_("max_slot_level", 5, 1, 9)

	## Spell slots per spell level at character level `lv` (1-based): [n1, n2, n3...].
	func slots_at(lv: int) -> Array[int]:
		var out: Array[int] = []
		if slots.is_empty():
			return out
		out.assign(slots[clampi(lv, 1, slots.size()) - 1])
		return out

	func cantrips_at(lv: int) -> int:
		return cantrips[clampi(lv, 1, cantrips.size()) - 1] if not cantrips.is_empty() else 0

	func prepared_at(lv: int) -> int:
		return prepared[clampi(lv, 1, prepared.size()) - 1] if not prepared.is_empty() else 0

	## The highest spell level with slots at character level `lv` (0: none).
	func max_spell_level(lv: int) -> int:
		var s := slots_at(lv)
		for i in range(s.size() - 1, -1, -1):
			if s[i] > 0:
				return i + 1
		return 0


## Character-creation rules (heroes.json, top level).
class HeroRules:
	var standard_array: Array[int] = []
	var background_increases: Array = []   # patterns like [2, 1] and [1, 1, 1]
	var max_ability_score: int
	var unarmored_ac: int
	var feet_per_square: int
	var shield_ac: int
	var hit_dice_per_level: int   # SRD: one Hit Point Die per level
	var point_buy_budget: int     # SRD Point Cost: 27 points
	var point_costs: Dictionary = {}   # score (int) -> cost (int), ascending scores

	func _init(r: _Reader) -> void:
		hit_dice_per_level = r.int_("hit_dice_per_level", 1, 0, 4)
		# Optional: the Point Cost method (SRD 5.2.1 Character Creation, Step 3).
		point_buy_budget = 27
		point_costs = {8: 0, 9: 1, 10: 2, 11: 3, 12: 4, 13: 5, 14: 7, 15: 9}
		if r.data.has("point_buy"):
			var pb := r.child("point_buy")
			point_buy_budget = pb.int_("budget", 27, 0, 200)
			var costs := pb.child("costs")
			var read := {}
			var last := -1
			var keys: Array = costs.keys()
			keys.sort_custom(func(a, b): return str(a).to_int() < str(b).to_int())
			for k in keys:
				var score := str(k).to_int()
				var cost := costs.int_(str(k), 0, 0, 200)
				if not str(k).is_valid_int() or score < 1 or score > 30 or cost < last:
					costs.fail(str(k), "point costs need whole scores from 1 to 30 and costs that never fall as scores rise")
					continue
				read[score] = cost
				last = cost
			if read.is_empty():
				costs.fail("costs", "must list at least one score")
			else:
				point_costs = read
		standard_array = r.ints("standard_array", [15, 14, 13, 12, 10, 8], 1, 30)
		if standard_array.size() != 6:
			r.fail("standard_array", "needs six scores, one per ability")
			standard_array = [15, 14, 13, 12, 10, 8]
		for p in r.array("background_increases"):
			var ok: bool = typeof(p) == TYPE_ARRAY and p.size() >= 1 and p.size() <= 3
			var pattern: Array[int] = []
			if ok:
				for v in p:
					if typeof(v) not in [TYPE_INT, TYPE_FLOAT] or float(v) != floorf(float(v)) or int(v) < 1 or int(v) > 3:
						ok = false
					else:
						pattern.append(int(v))
			if ok:
				background_increases.append(pattern)
			else:
				r.fail("background_increases", "every pattern must be a list of 1 to 3 whole numbers from 1 to 3, got %s" % str(p))
		if background_increases.is_empty():
			background_increases = [[2, 1], [1, 1, 1]]
		max_ability_score = r.int_("max_ability_score", 20, 1, 30)
		unarmored_ac = r.int_("unarmored_ac", 10, 0, 30)
		feet_per_square = r.int_("feet_per_square", 5, 1, 100)
		shield_ac = r.int_("shield_ac", 2, 0, 10)


## A level-1 class (heroes.json, classes). The numbers a hero ends up with (HP, AC,
## attack, damage) are derived in Character.build(), not stored here.
class HeroClass:
	var id: String
	var name: String
	var note: String                 # one line for the menu: what plays differently, what is missing
	var hit_die: int                 # level-1 HP = hit_die + Constitution modifier
	var abilities: Dictionary = {}   # "str".."cha" -> score: the standard array, assigned
	var ability_priority: Array[String] = []   # all six, most important first
	var skill_choices: Array[String] = []
	var skill_count: int
	var skill_preference: Array[String] = []   # order for every free skill pick
	var expertise_count: int
	var weapon: String               # weapon id
	var armor: String                # armor id, or "" for none
	var shield: bool
	var armored_ac_bonus: int        # Defense fighting style: while wearing armor
	var sneak_attack: String         # extra damage dice with a finesse or ranged weapon, or ""
	var ranged: String               # a ranged weapon id or a cantrip id (spells.json), or ""
	var spellcasting: String         # "int", "wis", ...: the ability its cantrip uses, or ""
	var second_wind_uses: int        # Second Wind uses at level 1 (0: none)
	var second_wind_heal: String     # dice; the hero's level is added
	var save_proficiencies: Array[String] = []   # SRD 5.2.1 Core Traits: Saving Throw Proficiencies (abilities)
	var suggested_species: String
	var suggested_background: String
	## Starting-equipment options (SRD Core Traits, Starting Equipment: "Choose A or B"):
	## id -> Kit, "a" first. "a" is the class's own weapon/armor/shield/ranged above;
	## more come from equipment_options. Character.kit() says which one a hero carries.
	var kits: Dictionary = {}

	func _init(r: _Reader) -> void:
		name = r.str_("name", "Adventurer")
		note = r.str_("note", "")
		hit_die = r.int_("hit_die", 8, 4, 12)
		save_proficiencies = r.abilities("save_proficiencies")
		if not (hit_die in [6, 8, 10, 12]):
			r.fail("hit_die", "%d is not a hit die (6, 8, 10 or 12)" % hit_die)
			hit_die = 8
		var ab := r.child("abilities")
		for a in Rules.ABILITIES:
			abilities[a] = ab.int_(a, 10, 1, 30)
		for v in r.array("ability_priority"):
			if typeof(v) == TYPE_STRING and str(v) in Rules.ABILITIES and not str(v) in ability_priority:
				ability_priority.append(str(v))
		if ability_priority.size() != Rules.ABILITIES.size():
			r.fail("ability_priority", "must list each of the six abilities once")
			ability_priority.assign(Rules.ABILITIES)
		skill_choices = r.skill_list("skill_choices")
		skill_count = r.int_("skill_count", 2, 0, 18)
		if skill_count > skill_choices.size():
			r.fail("skill_count", "%d is more than the %d skill_choices" % [skill_count, skill_choices.size()])
			skill_count = skill_choices.size()
		skill_preference = r.skill_list("skill_preference")
		expertise_count = r.int_("expertise_count", 0, 0, 18)
		weapon = r.str_("weapon", "")
		armor = r.str_("armor", "")
		shield = r.bool_("shield", false)
		armored_ac_bonus = r.int_("armored_ac_bonus", 0, 0, 10)
		sneak_attack = r.str_("sneak_attack", "")
		if sneak_attack != "" and Dice.parse(sneak_attack).is_empty():
			r.fail("sneak_attack", "'%s' is not a dice expression like 1d6 (or \"\" for none)" % sneak_attack)
			sneak_attack = ""
		ranged = r.str_("ranged", "")
		spellcasting = r.str_("spellcasting", "")
		if spellcasting != "" and not (spellcasting in Rules.ABILITIES):
			r.fail("spellcasting", "'%s' is not one of the six abilities (or \"\" for none)" % spellcasting)
			spellcasting = ""
		var sw := r.child("second_wind")
		second_wind_uses = sw.int_("uses", 0, 0, 10)
		second_wind_heal = sw.dice("heal", "1d10")
		suggested_species = r.str_("suggested_species", "")
		suggested_background = r.str_("suggested_background", "")
		var a := Kit.new()
		a.id = "a"
		a.name = str(r.data.get("equipment_name", "")) if typeof(r.data.get("equipment_name")) == TYPE_STRING else ""
		kits["a"] = a   # weapon, armor, shield, ranged: filled in by kit_a() once checked
		if r.data.has("equipment_options"):
			var eo := r.child("equipment_options")
			for id in eo.keys():
				if id == "a" or str(id).length() > 8:
					eo.fail(id, "option ids are short and 'a' is the class's own kit")
					continue
				var kr := eo.child(id)
				var k := Kit.new()
				k.id = id
				k.name = kr.str_("name", "Option " + str(id).to_upper())
				k.weapon = kr.str_("weapon", "")
				k.armor = kr.str_("armor", "")
				k.shield = kr.bool_("shield", false)
				k.ranged = kr.str_("ranged", "")
				kits[id] = k

	## Option A, as the checked weapon/armor/shield/ranged fields hold it.
	func kit_a() -> Kit:
		var a: Kit = kits["a"]
		a.weapon = weapon
		a.armor = armor
		a.shield = shield
		a.ranged = ranged
		return a


## One starting-equipment option of a class (heroes.json classes.*.equipment_options).
class Kit:
	var id: String
	var name: String
	var weapon: String     # weapon id
	var armor: String      # armor id, or ""
	var shield: bool
	var ranged: String     # a ranged weapon id or a cantrip id, or ""


class SpeciesSpec:
	var id: String
	var name: String
	var speed: int                   # feet
	var hp_per_level: int            # Dwarven Toughness
	var skill_choices: Array[String] = []
	var skill_count: int
	var feat: String                 # feat id, or ""
	var feat_choices: Array[String] = []   # Versatile: Origin feats a hand-picked hero may take instead of `feat`
	var lucky: bool                  # Halfling Luck
	var resistances: Array[String] = []      # damage types (Dwarven Resilience)
	var save_advantage: Array[String] = []   # conditions: Advantage on saves to avoid or end them (Dwarven Resilience, Brave)
	var resourceful := false                 # Heroic Inspiration on every Long Rest (the Human's Resourceful; 0.8.0)
	# 0.9.0 T5 (SpeciesTraits, scripts/core/species_traits.gd; docs/DATA.md, Species):
	var save_advantage_abilities: Array[String] = []   # Gnomish Cunning: Advantage on these saving throws
	var powerful_build := false              # Goliath: Advantage on checks to end the Grappled condition
	var ancestries: Dictionary = {}          # Goliath Giant Ancestry: id -> {name, played, dice?, type?, min_share?, max_size?}
	var ancestry_default := ""               # the boon a hero has unless the choice's `ancestry` picks another
	var adrenaline_rush := false             # Orc: Dash as a Bonus Action with Temporary Hit Points
	var relentless_hp := 0                   # Orc Relentless Endurance: drop to this many HP instead of 0 (0: none)
	var traits: Array = []                   # every SRD trait: [{id, name, played, _srd}] (the sheet, the creator, tests)
	# 0.10.0 S2: the Dragonborn's Draconic Ancestry and the Tiefling's Fiendish Legacy are read into
	# `ancestries` as the Goliath's Giant Ancestry is (one choice, the choice's `ancestry`);
	# ancestry_trait says which ("giant_ancestry", "draconic_ancestry", "fiendish_legacy", or "").
	var ancestry_trait := ""
	var breath: Dictionary = {}              # Dragonborn Breath Weapon: {save, dice, upgrade [[level, dice]], cone, line, line_width (feet)}

	func _init(r: _Reader) -> void:
		name = r.str_("name", "Folk")
		save_advantage_abilities = r.abilities("save_advantage_abilities")
		powerful_build = r.bool_("powerful_build", false) if r.data.has("powerful_build") else false
		adrenaline_rush = r.data.has("adrenaline_rush")
		if r.data.has("relentless_endurance"):
			relentless_hp = r.child("relentless_endurance").int_("hp", 1, 1, 5)
		for key in ["giant_ancestry", "draconic_ancestry", "fiendish_legacy"]:
			if not r.data.has(key):
				continue
			if ancestry_trait != "":
				r.fail(key, "a species has one of giant_ancestry, draconic_ancestry and fiendish_legacy (it has %s)" % ancestry_trait)
				continue
			ancestry_trait = key
			var ga := r.child(key)
			var ch := ga.child("choices")
			for id in ch.keys():
				var c := ch.child(id)
				var spec := {"id": id, "name": c.str_("name", str(id).capitalize()), "played": c.bool_("played", false), "rule": str(c.data.get("_srd", ""))}
				if c.data.has("dice"):
					spec["dice"] = c.dice("dice", "1d6")
				if c.data.has("type"):
					spec["type"] = c.damage_type("type", "")
				if c.data.has("min_share"):
					spec["min_share"] = c.float_("min_share", 0.25, 0.0, 1.0)
				if c.data.has("max_size"):
					spec["max_size"] = c.str_("max_size", "large")
				if c.data.has("resistance"):
					spec["resistance"] = c.damage_type("resistance", "")
				for sk in ["cantrip", "level_3", "level_5"]:   # Fiendish Legacy: spell ids (a curated one is played)
					if c.data.has(sk):
						spec[sk] = c.str_(sk, "")
				if spec.has("cantrip") and not GameData.spells.has(str(spec["cantrip"])):
					c.fail("cantrip", "'%s' is not a spell of data/srd/spells.json" % spec["cantrip"])
					spec.erase("cantrip")
				if key == "draconic_ancestry" and str(spec.get("type", "")) == "":
					c.fail("type", "a Draconic Ancestry names its damage type")
				ancestries[id] = spec
			ancestry_default = ga.str_("default", "")
			if not ancestries.has(ancestry_default) or not ancestries[ancestry_default]["played"]:
				ga.fail("default", "'%s' is not a played choice" % ancestry_default)
				ancestry_default = ""
				for id in ancestries:
					if ancestries[id]["played"] and ancestry_default == "":
						ancestry_default = id
		if r.data.has("breath_weapon"):
			var bw := r.child("breath_weapon")
			breath = {"save": bw.str_("save", "dex"), "dice": bw.dice("dice", "1d10"), "cone": bw.int_("cone", 15, 5, 60),
				"line": bw.int_("line", 30, 5, 120), "line_width": bw.int_("line_width", 5, 5, 30), "upgrade": []}
			if not breath["save"] in Rules.ABILITIES:
				bw.fail("save", "'%s' is not an ability" % breath["save"])
				breath["save"] = "dex"
			if bw.data.has("upgrade"):
				var up := bw.child("upgrade")
				for lv in up.keys():
					breath["upgrade"].append([int(lv), up.dice(lv, breath["dice"])])
				breath["upgrade"].sort_custom(func(a, b): return a[0] < b[0])
			if ancestry_trait != "draconic_ancestry":
				bw.fail("breath_weapon", "needs a draconic_ancestry (its damage type)")
		for t in r.array("traits") if r.data.has("traits") else []:
			if typeof(t) != TYPE_DICTIONARY or typeof(t.get("id")) != TYPE_STRING or typeof(t.get("name")) != TYPE_STRING or typeof(t.get("played")) != TYPE_BOOL:
				r.fail("traits", "each trait is {id, name, played: true|false}")
				continue
			traits.append({"id": str(t["id"]), "name": str(t["name"]), "played": bool(t["played"]), "rule": str(t.get("_srd", ""))})
		resistances = r.damage_types("resistances")
		save_advantage = r.condition_ids("save_advantage")
		resourceful = r.bool_("resourceful", false) if r.data.has("resourceful") else false
		speed = r.int_("speed", 30, 5, 120)
		if speed % 5 != 0:
			r.fail("speed", "%d is not a multiple of 5 feet" % speed)
			speed = 30
		hp_per_level = r.int_("hp_per_level", 0, 0, 5)
		skill_choices = r.skill_list("skill_choices")
		skill_count = r.int_("skill_count", 0, 0, 18)
		if skill_count > skill_choices.size():
			r.fail("skill_count", "%d is more than the %d skill_choices" % [skill_count, skill_choices.size()])
			skill_count = skill_choices.size()
		feat = r.str_("feat", "")
		if r.data.has("feat_choices"):
			feat_choices = r.strings("feat_choices", [])
		lucky = r.bool_("lucky", false)


class BackgroundSpec:
	var id: String
	var name: String
	var abilities: Array[String] = []   # the three the background may raise
	var skills: Array[String] = []
	var feat: String

	func _init(r: _Reader) -> void:
		name = r.str_("name", "Wanderer")
		for v in r.array("abilities"):
			if typeof(v) != TYPE_STRING or not (str(v) in Rules.ABILITIES) or str(v) in abilities:
				r.fail("abilities", "'%s' is not an ability (or is repeated)" % str(v))
			else:
				abilities.append(str(v))
		if abilities.size() != 3:
			r.fail("abilities", "a background lists exactly three abilities, got %d" % abilities.size())
			abilities = ["str", "dex", "con"]
		skills = r.skill_list("skills")
		feat = r.str_("feat", "")


class FeatSpec:
	var name: String
	var initiative_proficiency: bool   # Alert
	var extra_skills: int              # Skilled
	var reroll_weapon_damage: bool     # Savage Attacker
	var repeatable: bool               # SRD: a feat is taken once unless it says Repeatable

	func _init(r: _Reader) -> void:
		name = r.str_("name", "Feat")
		repeatable = r.bool_("repeatable", false) if r.data.has("repeatable") else false
		initiative_proficiency = r.bool_("initiative_proficiency", false)
		extra_skills = r.int_("extra_skills", 0, 0, 18)
		reroll_weapon_damage = r.bool_("reroll_weapon_damage", false)


class WeaponSpec:
	var name: String
	var damage: String
	var finesse: bool
	var normal_range: int    # feet; 0 for a melee weapon
	var long_range: int
	var damage_type: String  # SRD 5.2.1 Equipment, Weapons table

	func _init(r: _Reader) -> void:
		name = r.str_("name", "weapon")
		damage = r.dice("damage", "1d4")
		damage_type = r.damage_type("damage_type", "bludgeoning")
		finesse = r.bool_("finesse", false)
		if r.data.has("range"):
			var rg := r.range_("range", Vector2i(80, 320), 5, 2000)
			normal_range = rg.x
			long_range = rg.y

	func is_ranged() -> bool:
		return normal_range > 0


class ArmorSpec:
	var name: String
	var base: int
	var dex_max: int   # -1: no limit; 0: Dexterity doesn't count

	func _init(r: _Reader) -> void:
		name = r.str_("name", "Armor")
		base = r.int_("base", 10, 0, 30)
		dex_max = r.int_("dex_max", -1, -1, 10)


## A usable item (data/rules/items.json, consumables). Only effect "heal" exists so far.
class ConsumableSpec:
	const EFFECTS := ["heal"]
	var id: String
	var name: String
	var effect: String
	var amount: String      # dice expression: HP regained for "heal"

	func _init(r: _Reader) -> void:
		name = r.str_("name", "")
		effect = r.str_("effect", "heal")
		if not (effect in EFFECTS):
			r.fail("effect", "'%s' is not one of %s" % [effect, str(EFFECTS)])
			effect = "heal"
		amount = r.dice("amount", "1d4")


class MonsterSpec:
	var key: String
	var name: String
	var cr: float
	var ac: int
	var hp: String          # dice expression, rolled per creature
	var speed: int          # 5-ft squares
	var dex: int
	var attack_bonus: int
	var damage: String
	var xp: int             # from its CR (balance.json encounters.xp_by_cr), not from monsters.json
	## The creature's ranged or thrown attack, or null: {name, attack_bonus, damage,
	## normal, long} (feet). Optional in monsters.json ("ranged").
	var ranged = null
	## From monsters.json `defenses` (read_defenses): the stat block's saving throws
	## {ability: bonus}, its melee attack's damage type, damage types it resists, is
	## vulnerable or immune to, and conditions it is immune to.
	var saves: Dictionary = {}
	var damage_type := ""
	var resistances: Array[String] = []
	var vulnerabilities: Array[String] = []
	var immunities: Array[String] = []
	var condition_immunities: Array[String] = []
	## From monsters.json `traits` (read_traits; 0.8.0 T3): creature type ("undead") and size,
	## traits [{id, ...numbers}], melee attacks [{id, name, attack_bonus, damage, damage_type,
	## plus: [{dice, amount, type}], rider: {}}] (the first is the stat line's), multiattack
	## [attack ids]. Validated here; Traits plays them.
	var ctype := ""
	var size := "medium"
	var traits: Array = []
	var trait_ids: Dictionary = {}     # trait id -> its entry
	var attacks: Array = []
	var multiattack: Array[String] = []
	var lair := false          # 0.10.0 T1: a dread creature, met only in a lair (never in an ordinary room)
	## 0.12.0 T5: met only where a biome's monster_weights name it (data/rules/biomes.json): the
	## even pick among every creature under the CR cap (no weights) leaves it out (in_common_pool()).
	var biome_only := false
	## 0.12.0 T5: the stat block's traits the engine doesn't play, [{id, name, why}] (monsters.json
	## traits.<key>.unplayed), so the data says what is left out and why (docs/DATA.md lists them).
	var unplayed: Array = []
	var hit_extras := false    # extra damage on a hit (advantage_damage or an attack's plus): Traits' fast path
	var riders := false        # an attack with a rider

	func _init(r: _Reader) -> void:
		key = r.str_("key", "")
		name = r.str_("name", key.capitalize())
		cr = r.float_("cr", 0.0, 0.0, 30.0)
		ac = r.int_("ac", 10, 0, 40)
		hp = r.dice("hp", "1d6")
		speed = r.int_("speed", 6, 0, 40)
		dex = r.int_("dex", 10, 1, 30)
		attack_bonus = r.int_("attack_bonus", 0, -10, 30)
		damage = r.dice("damage", "1d4")
		lair = r.bool_("lair", false) if r.data.has("lair") else false
		biome_only = r.bool_("biome_only", false) if r.data.has("biome_only") else false
		if r.data.has("ranged"):
			var rr := r.child("ranged")
			var rg := rr.range_("range", Vector2i(80, 320), 5, 2000)
			ranged = {"name": rr.str_("name", "ranged attack"), "attack_bonus": rr.int_("attack_bonus", 0, -10, 30),
				"damage": rr.dice("damage", "1d4"), "normal": rg.x, "long": rg.y}

	func read_defenses(r: _Reader) -> void:
		var sv := r.child("saves")
		for a in Rules.ABILITIES:
			saves[a] = sv.int_(a, 0, -10, 20)
		damage_type = r.damage_type("damage_type", "bludgeoning")
		if ranged != null:
			ranged["damage_type"] = r.damage_type("ranged_damage_type", "piercing")
		elif r.data.has("ranged_damage_type"):
			r.fail("ranged_damage_type", "the creature has no ranged attack")
		resistances = r.damage_types("resistances")
		vulnerabilities = r.damage_types("vulnerabilities")
		immunities = r.damage_types("immunities")
		for v in r.ids("condition_immunities"):
			if GameData.conditions.has(v) or v in GameData.UNPLAYED_CONDITIONS:
				condition_immunities.append(v)
			else:
				r.fail("condition_immunities", "'%s' is not a condition" % v)

	## The list or value `what` of these defenses ("resistances", "saves", ...), for
	## creatures whose own dictionary doesn't carry it (Resolve.defense).
	func defense(what: String) -> Variant:
		match what:
			"saves": return saves
			"damage_type": return damage_type
			"resistances": return resistances
			"vulnerabilities": return vulnerabilities
			"immunities": return immunities
			"condition_immunities": return condition_immunities
		return null

	func read_traits(r: _Reader) -> void:
		ctype = r.str_("type", "beast")
		size = r.str_("size", "medium")
		if not size in TrickRules.SIZES:
			r.fail("size", "'%s' is not a size (%s)" % [size, ", ".join(TrickRules.SIZES)])
			size = "medium"
		if r.data.has("traits"):
			for i in r.array("traits").size():
				var tr := _Reader.new(r.data["traits"][i], "%s.traits[%d]" % [r.path, i], r.errors)
				var id := tr.str_("id", "")
				if not id in TrickRules.TRAITS:
					tr.fail("id", "'%s' is not a trait the engine plays (%s)" % [id, ", ".join(TrickRules.TRAITS)])
					continue
				var t := {"id": id}
				if id == "advantage_damage":
					t["dice"] = tr.dice("dice", "1d4")
				elif id == "undead_fortitude":
					t["dc"] = tr.int_("dc", 5, 0, 30)
					t["except"] = tr.strings("except", ["radiant"]) if tr.data.has("except") else []
				elif id == "stench":
					t["dc"] = tr.int_("dc", 10, 1, 30)
				else:
					TrickRules.read_trait_0_12(tr, id, t)   # 0.12.0 T5: swarm, rust_metal, life_drain, death_burst, breath ...
				traits.append(t)
				trait_ids[id] = t
		if r.data.has("unplayed"):
			for i in r.array("unplayed").size():
				var ur := _Reader.new(r.data["unplayed"][i], "%s.unplayed[%d]" % [r.path, i], r.errors)
				unplayed.append({"id": ur.str_("id", ""), "name": ur.str_("name", ""), "why": ur.str_("why", "")})
		if r.data.has("attacks"):
			var list := r.array("attacks")
			for i in list.size():
				var a := TrickRules.read_attack(_Reader.new(list[i], "%s.attacks[%d]" % [r.path, i], r.errors))
				for other in attacks:
					if other["id"] == a["id"]:
						r.fail("attacks", "id '%s' is repeated" % a["id"])
				attacks.append(a)
			if not attacks.is_empty() and (int(attacks[0]["attack_bonus"]) != attack_bonus or str(attacks[0]["damage"]) != damage):
				r.fail("attacks", "the first attack must be the stat line's (attack_bonus %d, damage %s)" % [attack_bonus, damage])
		hit_extras = trait_ids.has("advantage_damage") or attacks.any(func(a): return not a["plus"].is_empty())
		riders = attacks.any(func(a): return a.has("rider"))
		if r.data.has("multiattack"):
			for v in r.array("multiattack"):
				if typeof(v) == TYPE_STRING and attack(str(v)) != null:
					multiattack.append(str(v))
				else:
					r.fail("multiattack", "'%s' is not one of its attacks" % str(v))

	## The melee attack `id` ({id, name, attack_bonus, damage, ...}), or null.
	func attack(id: String):
		for a in attacks:
			if a["id"] == id:
				return a
		return null

	func has_trait(id: String) -> bool:
		return trait_ids.has(id)


## Levels 1-5 (heroes.json `levels`, docs/DATA.md Levels): the XP to reach each level,
## the Ability Score Improvement, the class features of levels 2-5 and each class's
## per-level tables. Read after the classes, so it can check their ids.
class LevelRules:
	var max_level: int
	var xp_thresholds: Array[int] = []    # index level - 1 -> XP needed to reach that level
	var asi_levels: Array[int] = []
	var asi_patterns: Array = []          # [[2], [1, 1]]
	var features: Dictionary = {}         # feature id -> FeatureSpec
	var classes: Dictionary = {}          # class id -> ClassLevels (every class in GameData.classes)

	func _init(r: _Reader) -> void:
		max_level = r.int_("max_level", 5, 1, 20)
		xp_thresholds = r.ints("xp_thresholds", [0, 300, 900, 2700, 6500], 0, 10000000)
		var ok := xp_thresholds.size() >= max_level and xp_thresholds[0] == 0
		for i in range(1, xp_thresholds.size()):
			ok = ok and xp_thresholds[i] > xp_thresholds[i - 1]
		if not ok:
			r.fail("xp_thresholds", "needs one rising entry per level up to max_level, starting at 0")
			xp_thresholds = [0, 300, 900, 2700, 6500]
			max_level = mini(max_level, 5)
		var asi := r.child("asi")
		asi_levels = asi.ints("levels", [4], 1, 20)
		for p in asi.array("patterns"):
			var good: bool = typeof(p) == TYPE_ARRAY and p.size() >= 1 and p.size() <= 3
			var pattern: Array[int] = []
			if good:
				for v in p:
					if typeof(v) not in [TYPE_INT, TYPE_FLOAT] or int(v) < 1 or int(v) > 3:
						good = false
					else:
						pattern.append(int(v))
			if good:
				asi_patterns.append(pattern)
			else:
				asi.fail("patterns", "every pattern must be a list of 1 to 3 whole numbers from 1 to 3, got %s" % str(p))
		if asi_patterns.is_empty():
			asi_patterns = [[2], [1, 1]]
		var fs := r.child("features")
		for id in fs.keys():
			features[id] = FeatureSpec.new(fs.child(id))
		var cs := r.child("classes")
		for id in GameData.classes:
			if not cs.data.has(id):
				cs.fail(id, "missing: every class needs its level table")
			var cl := ClassLevels.new(cs.child(id) if cs.data.has(id) else _Reader.new({"hp_per_level": GameData.classes[id].hit_die / 2 + 1, "features": {}}, cs.path + "." + id, GameData._scratch()), max_level)
			for lv in cl.features:
				for f in cl.features[lv]:
					if not features.has(f):
						cs.child(id).fail("features", "'%s' is not one of the features" % f)
			classes[id] = cl
		for id in cs.keys():
			if not GameData.classes.has(id):
				cs.fail(id, "is not one of the classes")

	## The level `xp` reaches (1..max_level).
	func level_for_xp(xp: int) -> int:
		var lv := 1
		for i in range(1, max_level):
			if xp >= xp_thresholds[i]:
				lv = i + 1
		return lv

	## XP needed to reach `level` (0 for level 1; the last threshold past max_level).
	func xp_for_level(level: int) -> int:
		return xp_thresholds[clampi(level, 1, max_level) - 1]


class FeatureSpec:
	var name: String
	var played: bool
	var crit_on: int        # improved_critical
	var attacks: int        # extra_attack
	var dice: String        # divine_spark
	var range: int          # divine_spark, feet
	var expertise: int      # scholar
	var skills: Array[String] = []   # scholar
	var rounds: int         # turn_undead (0.8.0 T3)
	var amount: int         # preserve_life (HP per Cleric level), disciple_of_life (HP plus the slot's level)

	func _init(r: _Reader) -> void:
		name = r.str_("name", "Feature")
		played = r.bool_("played", false)
		crit_on = r.int_("crit_on", 20, 2, 20) if r.data.has("crit_on") else 20
		attacks = r.int_("attacks", 1, 1, 4) if r.data.has("attacks") else 1
		dice = r.dice("dice", "1d8") if r.data.has("dice") else ""
		range = r.int_("range", 30, 5, 2000) if r.data.has("range") else 0
		expertise = r.int_("expertise", 1, 0, 18) if r.data.has("expertise") else 0
		if r.data.has("skills"):
			skills = r.skill_list("skills")
		rounds = r.int_("rounds", 10, 1, 100) if r.data.has("rounds") else 0
		amount = r.int_("amount", 1, 0, 100) if r.data.has("amount") else 0


## One class's levels: Fixed Hit Points per level, features by level, and the columns of
## its features table that change with level (one entry per level from 1, or empty).
class ClassLevels:
	var hp_per_level: int
	var features: Dictionary = {}          # level (int) -> Array[String] of feature ids
	var second_wind: Array[int] = []
	var action_surge: Array[int] = []
	var channel_divinity: Array[int] = []
	var sneak_attack: Array[String] = []

	func _init(r: _Reader, max_level: int) -> void:
		hp_per_level = r.int_("hp_per_level", 5, 1, 12)
		var fs := r.child("features")
		for k in fs.keys():
			var lv := str(k).to_int()
			if lv < 2 or lv > 20 or str(lv) != str(k) or typeof(fs.data[k]) != TYPE_ARRAY:
				fs.fail(str(k), "expected a level (2-20) and a list of feature ids")
				continue
			var ids: Array[String] = []
			for v in fs.data[k]:
				if typeof(v) == TYPE_STRING:
					ids.append(str(v))
			features[lv] = ids
		second_wind = _column(r, "second_wind", max_level)
		action_surge = _column(r, "action_surge", max_level)
		channel_divinity = _column(r, "channel_divinity", max_level)
		if r.data.has("sneak_attack"):
			for v in r.array("sneak_attack"):
				if typeof(v) == TYPE_STRING and not Dice.parse(v).is_empty():
					sneak_attack.append(str(v))
				else:
					r.fail("sneak_attack", "every entry must be a dice expression like 2d6, got %s" % str(v))
			if sneak_attack.size() < max_level:
				r.fail("sneak_attack", "needs one entry per level up to %d" % max_level)
				sneak_attack.clear()

	static func _column(r: _Reader, key: String, max_level: int) -> Array[int]:
		var out: Array[int] = []
		if not r.data.has(key):
			return out
		out = r.ints(key, [], 0, 20)
		if out.size() < max_level:
			r.fail(key, "needs one entry per level up to %d" % max_level)
			out.clear()
		return out

	## Feature ids gained at this level or below.
	func features_up_to(level: int) -> Array[String]:
		var out: Array[String] = []
		for lv in features:
			if int(lv) <= level:
				out.append_array(features[lv])
		return out


# --- 0.8.0 T3: creature traits, Weapon Mastery, Fighting Styles, Divine Orders -----------

## heroes.json weapon_mastery, fighting_styles, divine_orders and sizes (docs/DATA.md),
## and the readers of monsters.json attacks. Plain dictionaries, checked here.
class TrickRules:
	const SIZES: Array[String] = ["tiny", "small", "medium", "large", "huge", "gargantuan"]
	const TRAITS: Array[String] = ["pack_tactics", "nimble_escape", "advantage_damage", "undead_fortitude", "stench",
		"swarm", "rust_metal", "life_drain", "blood_frenzy", "blurred_form", "death_burst", "breath"]   # 0.12.0 T5: the biomes' creatures
	const MASTERIES: Array[String] = ["cleave", "graze", "nick", "push", "sap", "slow", "topple", "vex"]
	## Conditions a creature's rider may give (the ones the conditions engine plays).
	const RIDER_CONDITIONS: Array[String] = ["prone", "poisoned", "paralyzed", "grappled", "restrained", "frightened", "incapacitated", "blinded"]
	const UNTIL: Array[String] = ["permanent", "turn_start", "turn_end", "save_end", "rounds"]
	var masteries: Dictionary = {}        # property id -> {name, played, rule, feet?, max_size?}
	var weapon_mastery: Dictionary = {}   # weapon id -> property id
	var weapon_properties: Dictionary = {}   # weapon id -> Array of property words ("light", "two_handed" ...)
	var mastery_counts: Dictionary = {}   # class id -> Array[int], one entry per level
	var styles: Dictionary = {}           # style id -> {name, rule, armored_ac, ranged_attack, min_die}
	var class_styles: Dictionary = {}     # class id -> {default, choices}
	var orders: Dictionary = {}           # order id -> {name, rule, armor, check_skills, extra_cantrips}
	var class_orders: Dictionary = {}     # class id -> {default, choices}
	var species_size: Dictionary = {}     # species id -> size

	func _init(r: _Reader) -> void:
		var wm := r.child("weapon_mastery")
		var props := wm.child("properties")
		for id in props.keys():
			if not id in MASTERIES:
				props.fail(id, "is not a mastery property (%s)" % ", ".join(MASTERIES))
				continue
			var pr := props.child(id)
			var m := {"id": id, "name": pr.str_("name", id.capitalize()), "played": pr.bool_("played", false), "rule": pr.str_("rule", "")}
			if pr.data.has("feet"):
				m["feet"] = pr.int_("feet", 10, 5, 60)
			if pr.data.has("max_size"):
				m["max_size"] = pr.str_("max_size", "large")
			masteries[id] = m
		var ww := wm.child("weapons")
		for w in ww.keys():
			var prop := ww.str_(w, "")
			if not GameData.weapons.has(w):
				ww.fail(w, "is not one of the weapons")
			elif not masteries.has(prop):
				ww.fail(w, "'%s' is not one of the mastery properties" % prop)
			else:
				weapon_mastery[w] = prop
		for w in GameData.weapons:
			if not weapon_mastery.has(w):
				ww.fail(w, "missing: every weapon has a mastery property (SRD 5.2.1 Weapons table)")
		var wp := wm.child("weapon_properties")
		for w in wp.keys():
			if GameData.weapons.has(w):
				weapon_properties[w] = Array(wp.data[w]) if typeof(wp.data[w]) == TYPE_ARRAY else []
			else:
				wp.fail(w, "is not one of the weapons")
		var mc := wm.child("classes")
		for c in mc.keys():
			if not GameData.classes.has(c):
				mc.fail(c, "is not one of the classes")
				continue
			var col := mc.ints(c, [], 0, 10)
			if col.size() < GameData.levels.max_level:
				mc.fail(c, "needs one entry per level up to %d" % GameData.levels.max_level)
			mastery_counts[c] = col
		var fs := r.child("fighting_styles")
		var ss := fs.child("styles")
		for id in ss.keys():
			var sr := ss.child(id)
			styles[id] = {"id": id, "name": sr.str_("name", id.capitalize()), "rule": sr.str_("rule", ""),
				"armored_ac": sr.int_("armored_ac", 0, 0, 5) if sr.data.has("armored_ac") else 0,
				"ranged_attack": sr.int_("ranged_attack", 0, 0, 5) if sr.data.has("ranged_attack") else 0,
				"min_die": sr.int_("min_die", 0, 0, 6) if sr.data.has("min_die") else 0}
		class_styles = _class_choices(fs.child("classes"), styles)
		var dv := r.child("divine_orders")
		var os := dv.child("orders")
		for id in os.keys():
			var orr := os.child(id)
			var o := {"id": id, "name": orr.str_("name", id.capitalize()), "rule": orr.str_("rule", ""), "armor": "", "check_skills": [], "extra_cantrips": 0}
			if orr.data.has("armor"):
				o["armor"] = orr.str_("armor", "")
				if not GameData.armor.has(o["armor"]):
					orr.fail("armor", "'%s' is not one of the armor" % o["armor"])
					o["armor"] = ""
			if orr.data.has("check_skills"):
				o["check_skills"] = Array(orr.skill_list("check_skills"))
			if orr.data.has("extra_cantrips"):
				o["extra_cantrips"] = orr.int_("extra_cantrips", 0, 0, 5)
			orders[id] = o
		class_orders = _class_choices(dv.child("classes"), orders)
		var sz := r.child("sizes")
		var sp := sz.child("species")
		for id in GameData.species:
			var v := sp.str_(id, "medium")
			if not v in SIZES:
				sp.fail(id, "'%s' is not a size" % v)
				v = "medium"
			species_size[id] = v

	## {class id: {default, choices}} from a `classes` section, every id one of `known`.
	static func _class_choices(r: _Reader, known: Dictionary) -> Dictionary:
		var out := {}
		for c in r.keys():
			if not GameData.classes.has(c):
				r.fail(c, "is not one of the classes")
				continue
			var cr := r.child(c)
			var choices: Array = []
			for v in cr.array("choices"):
				if typeof(v) == TYPE_STRING and known.has(str(v)) and not str(v) in choices:
					choices.append(str(v))
				else:
					cr.fail("choices", "'%s' is not one of them (or is repeated)" % str(v))
			var def := cr.str_("default", "")
			if not def in choices:
				cr.fail("default", "'%s' is not one of the choices" % def)
				def = choices[0] if not choices.is_empty() else ""
			out[c] = {"default": def, "choices": choices}
		return out

	## One creature attack of monsters.json `traits.<key>.attacks`, checked.
	## 0.12.0 T5: the numbers of the biomes' creatures' traits (monsters.json traits; docs/DATA.md
	## "Creature traits"), read into `t` ({id}). Played by Traits (scripts/core/traits.gd).
	static func read_trait_0_12(tr: _Reader, id: String, t: Dictionary) -> void:
		match id:
			"swarm":
				t["bloodied_damage"] = tr.dice("bloodied_damage", "1d4")
			"rust_metal":
				t["dc"] = tr.int_("dc", 11, 1, 30)
				t["ability"] = tr.str_("ability", "dex")
				t["uses"] = tr.int_("uses", 2, 0, 4)
				t["reaction"] = tr.bool_("reaction", true) if tr.data.has("reaction") else true
				t["armor_floor"] = tr.int_("armor_floor", 10, 0, 20)
				t["weapon_floor"] = tr.int_("weapon_floor", -5, -20, 0)
				t["metal_armor"] = tr.strings("metal_armor", []) if tr.data.has("metal_armor") else []
				t["nonmetal_weapons"] = tr.strings("nonmetal_weapons", []) if tr.data.has("nonmetal_weapons") else []
				# (each key is a catalogue armour or weapon: tests/test_creatures.gd checks it)
				if not t["ability"] in Rules.ABILITIES:
					tr.fail("ability", "'%s' is not an ability" % t["ability"])
					t["ability"] = "dex"
			"life_drain":
				t["attack"] = tr.str_("attack", "attack") if tr.data.has("attack") else "attack"
			"death_burst", "breath":
				t["ability"] = tr.str_("ability", "con")
				if not t["ability"] in Rules.ABILITIES:
					tr.fail("ability", "'%s' is not an ability" % t["ability"])
					t["ability"] = "con"
				t["dc"] = tr.int_("dc", 10, 1, 30)
				t["dice"] = tr.dice("dice", "2d4")
				t["damage_type"] = tr.damage_type("damage_type", "fire")
				if id == "breath":
					t["name"] = tr.str_("name", "Breath")
					t["feet"] = tr.int_("feet", 15, 5, 120)
					t["recharge"] = tr.int_("recharge", 6, 2, 6)
					if tr.data.has("slow_feet"):
						t["slow_feet"] = tr.int_("slow_feet", 10, 5, 60)

	static func read_attack(r: _Reader) -> Dictionary:
		var a := {"id": r.str_("id", "attack"), "name": r.str_("name", "attack"), "attack_bonus": r.int_("attack_bonus", 0, -10, 30),
			"damage": r.dice("damage", "1d4"), "damage_type": r.str_("damage_type", "")}
		var plus: Array = []
		if r.data.has("plus"):
			for i in r.array("plus").size():
				var pr := _Reader.new(r.data["plus"][i], "%s.plus[%d]" % [r.path, i], r.errors)
				var p := {"type": pr.str_("type", "")}
				if pr.data.has("dice"):
					p["dice"] = pr.dice("dice", "1d4")
				if pr.data.has("amount"):
					p["amount"] = pr.int_("amount", 1, 1, 100)
				if not p.has("dice") and not p.has("amount"):
					pr.fail("", "needs dice or amount")
					continue
				plus.append(p)
		a["plus"] = plus
		if r.data.has("rider"):
			var rr := r.child("rider")
			var rider := {"condition": rr.str_("condition", "prone"), "until": rr.str_("until", "permanent") if rr.data.has("until") else "permanent",
				"owner": rr.str_("owner", "target") if rr.data.has("owner") else "target"}
			if not rider["condition"] in RIDER_CONDITIONS:
				rr.fail("condition", "'%s' is not a condition a rider may give (%s)" % [rider["condition"], ", ".join(RIDER_CONDITIONS)])
				rider["condition"] = "prone"
			if not rider["until"] in UNTIL:
				rr.fail("until", "'%s' is not one of %s" % [rider["until"], ", ".join(UNTIL)])
				rider["until"] = "permanent"
			if not rider["owner"] in ["self", "target"]:
				rr.fail("owner", "expected self or target")
				rider["owner"] = "target"
			if rr.data.has("save"):
				var sv := rr.child("save")
				var ab := sv.str_("ability", "con")
				if not ab in Rules.ABILITIES:
					sv.fail("ability", "'%s' is not an ability" % ab)
					ab = "con"
				rider["save"] = {"ability": ab, "dc": sv.int_("dc", 10, 1, 30)}
			if rr.data.has("escape_dc"):
				rider["escape_dc"] = rr.int_("escape_dc", 10, 1, 30)
			for list_key in ["sizes", "not_types", "not_species"]:
				if rr.data.has(list_key):
					var vals: Array = []
					for v in rr.array(list_key):
						if typeof(v) != TYPE_STRING or (list_key == "sizes" and not str(v) in SIZES) \
								or (list_key == "not_species" and not GameData.species.has(str(v))):
							rr.fail(list_key, "'%s' is not known" % str(v))
						else:
							vals.append(str(v))
					rider[list_key] = vals
			a["rider"] = rider
		return a


# --- validation -----------------------------------------------------------------

## One condition (data/rules/conditions.json; docs/DATA.md, Conditions). Its effects are
## flags Conditions reads; the engine holds no condition of its own.
class ConditionSpec:
	var id: String
	var name: String
	var icon: String          # art/ui/status/<icon>.png (StatusIcons draws a stand-in without it)
	var color: Color          # the stand-in icon's and the floater's colour
	var rule: String          # one line for tooltips
	var includes: Array[String] = []   # conditions it gives as well (Paralyzed: Incapacitated)
	var leaves: Array[String] = []     # conditions that remain when it ends (Unconscious: Prone)
	var effects: Dictionary = {}       # flag -> value (KNOWN)

	## Every flag and the kind of value it takes.
	const KNOWN := {"attacks_by": "mode", "attacks_against": "mode", "against_within_5ft": "mode", "against_beyond_5ft": "mode",
		"crit_within_5ft": "bool", "while_source_seen": "bool", "except_against_source": "bool", "auto_fail_saves": "abilities",
		"save_disadvantage": "abilities", "checks": "mode", "auto_fail_sight_checks": "bool", "initiative": "mode", "speed_zero": "bool",
		"no_actions": "bool", "no_bonus_actions": "bool", "no_reactions": "bool", "breaks_concentration": "bool", "cant_see": "bool",
		"unseen": "bool", "cant_approach_source": "bool", "stand_up": "bool", "ends_if_source_incapacitated": "bool",
		"ends_beyond_squares": "squares"}

	func _init(r: _Reader) -> void:
		name = r.str_("name", "Condition")
		icon = r.str_("icon", "")
		rule = r.str_("rule", "")
		var hex := r.str_("color", "c0c0c0")
		if not Color.html_is_valid(hex):
			r.fail("color", "expected a colour like \"c98a5a\"")
			hex = "c0c0c0"
		color = Color.html(hex)
		includes = r.ids("includes")
		leaves = r.ids("leaves")
		var er := r.child("effects")
		for flag in er.keys():
			if not KNOWN.has(flag):
				er.fail(flag, "is not an effect the engine knows (%s)" % ", ".join(KNOWN.keys()))
				continue
			var v = er.data[flag]
			match KNOWN[flag]:
				"mode":
					if not str(v) in ["advantage", "disadvantage"]:
						er.fail(flag, "expected \"advantage\" or \"disadvantage\"")
						continue
					effects[flag] = str(v)
				"bool":
					effects[flag] = er.bool_(flag, false)
				"abilities":
					effects[flag] = er.abilities(flag)
				"squares":
					effects[flag] = er.int_(flag, 1, 1, 20)

	## Whether the flag is set (true, or a non-empty value).
	func has(flag: String) -> bool:
		var v = effects.get(flag)
		return v != null and v != false and not (v is Array and v.is_empty())


## Reads typed values out of one JSON object, recording a precise error and
## returning the default for anything missing, mistyped or out of range.
class _Reader:
	var data: Dictionary
	var path: String
	var errors: Array[String]   # shared with GameData.errors (Arrays are passed by reference)

	func _init(d, where: String, errs: Array[String]) -> void:
		data = d if typeof(d) == TYPE_DICTIONARY else {}
		path = where
		errors = errs
		if typeof(d) != TYPE_DICTIONARY:
			fail("", "expected an object")

	func fail(key: String, what: String) -> void:
		errors.append("%s: %s%s" % [path, key + ": " if key != "" else "", what])

	func keys() -> Array:
		return data.keys().filter(func(k): return not str(k).begins_with("_"))

	func child(key: String) -> _Reader:
		if not data.has(key):
			fail(key, "missing")
			return _Reader.new({}, path + "." + key, errors)
		return _Reader.new(data[key], path + "." + key, errors)

	func _num(key: String):
		if not data.has(key):
			fail(key, "missing")
			return null
		var v = data[key]
		if typeof(v) != TYPE_FLOAT and typeof(v) != TYPE_INT:
			fail(key, "expected a number, got %s" % type_string(typeof(v)))
			return null
		return v

	func int_(key: String, default: int, lo: int, hi: int) -> int:
		var v = _num(key)
		if v == null:
			return default
		if float(v) != floorf(float(v)):
			fail(key, "expected a whole number, got %s" % str(v))
			return default
		if int(v) < lo or int(v) > hi:
			fail(key, "%d is outside %d..%d" % [int(v), lo, hi])
			return clampi(int(v), lo, hi)
		return int(v)

	func float_(key: String, default: float, lo: float, hi: float) -> float:
		var v = _num(key)
		if v == null:
			return default
		if float(v) < lo or float(v) > hi:
			fail(key, "%s is outside %s..%s" % [str(v), str(lo), str(hi)])
			return clampf(float(v), lo, hi)
		return float(v)

	func str_(key: String, default: String) -> String:
		if not data.has(key) or typeof(data[key]) != TYPE_STRING:
			fail(key, "expected text")
			return default
		return data[key]

	func dice(key: String, default: String) -> String:
		var s := str_(key, default)
		if Dice.parse(s).is_empty():
			fail(key, "'%s' is not a dice expression like 1d8+2" % s)
			return default
		return s

	func bool_(key: String, default: bool) -> bool:
		if not data.has(key) or typeof(data[key]) != TYPE_BOOL:
			fail(key, "expected true or false")
			return default
		return data[key]

	## A list of whole numbers in lo..hi.
	func ints(key: String, default: Array[int], lo: int, hi: int) -> Array[int]:
		var out: Array[int] = []
		for v in array(key):
			if typeof(v) not in [TYPE_INT, TYPE_FLOAT] or float(v) != floorf(float(v)) or int(v) < lo or int(v) > hi:
				fail(key, "every entry must be a whole number in %d..%d, got %s" % [lo, hi, str(v)])
			else:
				out.append(int(v))
		if out.is_empty():
			return default
		return out

	## A list of known skill ids (data/srd/skills.json), without repeats. May be empty.
	func skill_list(key: String) -> Array[String]:
		var out: Array[String] = []
		for value in array(key):
			var id := str(value)
			if typeof(value) != TYPE_STRING or not GameData.skills.has(id):
				fail(key, "'%s' is not a known skill" % id)
			elif id in out:
				fail(key, "'%s' is repeated" % id)
			else:
				out.append(id)
		return out

	func array(key: String) -> Array:
		if not data.has(key) or typeof(data[key]) != TYPE_ARRAY:
			fail(key, "expected a list")
			return []
		return data[key]

	func strings(key: String, default: Array[String]) -> Array[String]:
		var out: Array[String] = []
		for v in array(key):
			if typeof(v) == TYPE_STRING and not v.is_empty():
				out.append(v)
			else:
				fail(key, "every entry must be non-empty text")
		if out.is_empty():
			fail(key, "must not be empty")
			return default
		return out

	func vec2i(key: String, default: Vector2i, lo: int = -1000000, hi: int = 1000000) -> Vector2i:
		var a := array(key)
		if a.size() != 2 or typeof(a[0]) not in [TYPE_INT, TYPE_FLOAT] or typeof(a[1]) not in [TYPE_INT, TYPE_FLOAT]:
			fail(key, "expected [x, y]")
			return default
		var v := Vector2i(int(a[0]), int(a[1]))
		if v.x < lo or v.y < lo or v.x > hi or v.y > hi:
			fail(key, "%s is outside %d..%d" % [str(v), lo, hi])
			return default
		return v

	## An optional list of short ids (absent: empty), without repeats.
	func ids(key: String) -> Array[String]:
		var out: Array[String] = []
		if not data.has(key):
			return out
		for v in array(key):
			if typeof(v) != TYPE_STRING or str(v) == "" or str(v) in out:
				fail(key, "'%s' is not an id (or is repeated)" % str(v))
			else:
				out.append(str(v))
		return out

	## An optional list of damage types (GameData.DAMAGE_TYPES).
	func damage_types(key: String) -> Array[String]:
		var out: Array[String] = []
		for v in ids(key):
			if v in GameData.DAMAGE_TYPES:
				out.append(v)
			else:
				fail(key, "'%s' is not a damage type (%s)" % [v, ", ".join(GameData.DAMAGE_TYPES)])
		return out

	## One damage type (GameData.DAMAGE_TYPES).
	func damage_type(key: String, default: String) -> String:
		var v := str_(key, default)
		if not v in GameData.DAMAGE_TYPES:
			fail(key, "'%s' is not a damage type" % v)
			return default
		return v

	## An optional list of ability ids.
	func abilities(key: String) -> Array[String]:
		var out: Array[String] = []
		for v in ids(key):
			if v in Rules.ABILITIES:
				out.append(v)
			else:
				fail(key, "'%s' is not an ability" % v)
		return out

	## An optional list of condition ids (conditions.json, loaded first).
	func condition_ids(key: String) -> Array[String]:
		var out: Array[String] = []
		for v in ids(key):
			if GameData.conditions.has(v):
				out.append(v)
			else:
				fail(key, "'%s' is not a condition" % v)
		return out

	## [min, max], inclusive, min <= max.
	func range_(key: String, default: Vector2i, lo: int, hi: int) -> Vector2i:
		var v := vec2i(key, default, lo, hi)
		if v.x > v.y:
			fail(key, "min %d is above max %d" % [v.x, v.y])
			return default
		return v

