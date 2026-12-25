class_name Character
extends RefCounted
## Character creation (SRD 5.2.1, level 1): a player's choice of class, species and
## background becomes a hero's numbers. Pure functions over GameData; the hero dict
## itself is made by GameState.add_player(). See docs/DATA.md ("Character creation").
##
## A choice is {class, species, background} of ids from data/rules/heroes.json. It
## comes from the menu, from settings and from friends' hellos, so choice() treats it
## as untrusted: anything unknown falls back to the class default or its suggestion.

## The pregenerated Fighter that saves of formats 1 and 2 hold: its skills, for
## saves and replays from before character creation (see SaveGame._migrate()).
const LEGACY_SKILLS := ["athletics", "perception"]
const MAX_ID_LENGTH := 32
## What a hero's turn keeps besides moves_left and has_action (GameState resets them):
## has_bonus_action (one per turn; Second Wind, potions), has_reaction (one per round;
## opportunity attacks), disengaged (Disengage this turn: moving away provokes no
## opportunity attacks), sneak_used (Sneak Attack is once per turn, anyone's turn).
const TURN_DEFAULTS := {"has_bonus_action": true, "has_reaction": true, "disengaged": false, "sneak_used": false}


## A known {class, species, background}. Unknown or missing ids fall back: the class to
## the default class, species and background to what that class suggests.
static func choice(raw: Variant) -> Dictionary:
	GameData.ensure_loaded()
	var d: Dictionary = raw if typeof(raw) == TYPE_DICTIONARY else {}
	var cls := _id(d.get("class", ""))
	if not GameData.classes.has(cls):
		cls = GameData.default_class
	var c: GameData.HeroClass = GameData.classes[cls]
	var sp := _id(d.get("species", ""))
	if not GameData.species.has(sp):
		sp = c.suggested_species
	var bg := _id(d.get("background", ""))
	if not GameData.backgrounds.has(bg):
		bg = c.suggested_background
	return {"class": cls, "species": sp, "background": bg}


## What a class suggests: its own species and background.
static func suggested(class_id: String) -> Dictionary:
	return choice({"class": class_id})


## Choices for `count` heroes on one screen: the player's own first, then hot-seat
## companions, each the next class in file order (so a party of four has one of
## each), with that class's suggested species and background.
static func party_choices(first: Variant, count: int) -> Array:
	var own := choice(first)
	var ids: Array = GameData.classes.keys()
	var start := ids.find(own["class"])
	var out: Array = [own]
	for i in range(1, count):
		out.append(suggested(str(ids[(start + i) % ids.size()])))
	return out


## The numbers a level-1 hero of this choice has (SRD 5.2.1 Character Creation):
## {class, class_id, species, background, level, abilities, skills, expertise, hp,
## max_hp, ac, attack_bonus, damage, weapon, speed, hit_die, hit_dice}. hit_die is the
## class's die size; hit_dice how many Hit Point Dice are left to spend on short rests.
static func build(raw_choice: Variant) -> Dictionary:
	var ch := choice(raw_choice)
	var cls: GameData.HeroClass = GameData.classes[ch["class"]]
	var sp: GameData.SpeciesSpec = GameData.species[ch["species"]]
	var bg: GameData.BackgroundSpec = GameData.backgrounds[ch["background"]]
	var rules: GameData.HeroRules = GameData.heroes
	var level := 1
	var prof := Rules.proficiency_bonus(level)
	var abilities := background_increase(cls, bg)
	var mods := {}
	for a in Rules.ABILITIES:
		mods[a] = Rules.ability_modifier(int(abilities[a]))
	# Skills: the background's two, then the class's picks from its own list, then the
	# species' (Keen Senses, Skillful), then any feat's (Skilled). The same skill from
	# two sources counts once, so each pick takes the next one the hero lacks.
	var skills: Array[String] = []
	for s in bg.skills:
		_add(skills, s)
	_pick(skills, cls.skill_choices, cls.skill_count, cls.skill_preference)
	_pick(skills, sp.skill_choices, sp.skill_count, cls.skill_preference)
	for f in _feats_of(ch):
		_pick(skills, GameData.skills.keys(), f.extra_skills, cls.skill_preference)
	var expertise: Array[String] = []
	_pick(expertise, skills, cls.expertise_count, cls.skill_preference)
	# Armor Class: armor (or none) + Dexterity up to the armor's limit, a shield, and
	# the Defense fighting style while armored.
	var ac := rules.unarmored_ac + int(mods["dex"])
	var worn: GameData.ArmorSpec = GameData.armor_of(cls.armor)
	if worn:
		var dex := int(mods["dex"])
		if worn.dex_max >= 0:
			dex = mini(dex, worn.dex_max)
		ac = worn.base + dex + cls.armored_ac_bonus
	if cls.shield:
		ac += rules.shield_ac
	# Attack: proficiency (every class is proficient with its starting weapon) plus
	# Strength, or the better of Strength and Dexterity with a finesse weapon.
	var w: GameData.WeaponSpec = GameData.weapon(cls.weapon)
	var attack_mod := int(mods["str"])
	if w.finesse:
		attack_mod = maxi(attack_mod, int(mods["dex"]))
	var hp := maxi(1, cls.hit_die + int(mods["con"]) + sp.hp_per_level * level)
	return {
		"class": cls.name, "class_id": cls.id, "species": sp.id, "background": bg.id, "level": level,
		"abilities": abilities, "skills": _plain(skills), "expertise": _plain(expertise),
		"hp": hp, "max_hp": hp, "ac": ac, "attack_bonus": prof + attack_mod,
		"damage": w.damage + ("%+d" % attack_mod if attack_mod != 0 else ""), "weapon": w.name,
		"speed": maxi(1, sp.speed / rules.feet_per_square),
		"hit_die": cls.hit_die, "hit_dice": level * rules.hit_dice_per_level,
		"second_wind": cls.second_wind_uses,
	}


## The class's standard array after the background's increase (SRD: +2 and +1, or +1
## to all three, of the background's abilities; never above the maximum). Of the
## allowed patterns, the one that raises the most modifiers, weighted by the class's
## ability_priority (its primary first), wins; among equals, the one putting more
## points on the more important abilities; then the earlier pattern.
static func background_increase(cls: GameData.HeroClass, bg: GameData.BackgroundSpec) -> Dictionary:
	var base: Dictionary = cls.abilities.duplicate()
	var rank: Array = cls.ability_priority
	var best := base
	var best_score := -1
	for pattern in GameData.heroes.background_increases:
		for order in _orders(bg.abilities, pattern.size()):
			var trial: Dictionary = base.duplicate()
			for i in pattern.size():
				trial[order[i]] = mini(int(trial[order[i]]) + int(pattern[i]), GameData.heroes.max_ability_score)
			# Modifier gains first; among equals, raw points on the more important ability.
			var score := 0
			for a in Rules.ABILITIES:
				var weight := Rules.ABILITIES.size() - rank.find(a)
				var gain := Rules.ability_modifier(int(trial[a])) - Rules.ability_modifier(int(base[a]))
				score += gain * weight * 100 + (int(trial[a]) - int(base[a])) * weight
			if score > best_score:
				best_score = score
				best = trial
	return best


# --- what a hero's origin does in play -------------------------------------------------

## Initiative modifier: Dexterity, plus the Proficiency Bonus with Alert.
static func initiative_bonus(hero: Dictionary) -> int:
	var bonus := Rules.ability_modifier(int(hero["abilities"]["dex"]))
	for f in _feats_of(hero):
		if f.initiative_proficiency:
			return bonus + Rules.proficiency_bonus(int(hero.get("level", 1)))
	return bonus


## Halfling Luck: a natural 1 on a d20 Test is rerolled once.
static func is_lucky(hero: Dictionary) -> bool:
	var sp: GameData.SpeciesSpec = GameData.species_of(str(hero.get("species", "")))
	return sp != null and sp.lucky


## Savage Attacker: weapon damage dice are rolled twice, the higher kept.
static func rerolls_damage(hero: Dictionary) -> bool:
	for f in _feats_of(hero):
		if f.reroll_weapon_damage:
			return true
	return false


## Sneak Attack dice for this hero's class with its melee weapon ("" if none). SRD
## 5.2.1 (Rogue, Sneak Attack): the attack must use a Finesse or a Ranged weapon; the
## other conditions (an ally within 5 feet of the target, no Disadvantage, once per
## turn) are checked by GameState. ranged: the attack uses the class's ranged weapon.
static func sneak_attack_dice(hero: Dictionary, ranged: bool = false) -> String:
	var cls: GameData.HeroClass = GameData.classes.get(str(hero.get("class_id", "")))
	if cls == null or cls.sneak_attack == "":
		return ""
	if ranged:
		var rw: GameData.WeaponSpec = GameData.weapon(cls.ranged)
		return cls.sneak_attack if rw and rw.is_ranged() else ""
	var w: GameData.WeaponSpec = GameData.weapon(cls.weapon)
	return cls.sneak_attack if w and (w.finesse or w.is_ranged()) else ""


## What the hero attacks with from a distance (heroes.json `ranged`), or {} for none:
## {id, name, kind: "weapon" | "attack" (a spell attack) | "save" (a saving-throw
## spell), bonus (attack roll), damage, normal, long (in squares), normal_ft, long_ft,
## dc, save (ability), damage_type}. SRD 5.2.1: a ranged weapon attacks with Dexterity
## plus the Proficiency Bonus (every class here is proficient with its ranged weapon);
## a spell attack adds the spellcasting ability modifier and the Proficiency Bonus; a
## spell save DC is 8 + that modifier + the Proficiency Bonus (Spells, Effects).
## A spell has one range (normal = long).
static func ranged_option(hero: Dictionary) -> Dictionary:
	var cls: GameData.HeroClass = GameData.classes.get(str(hero.get("class_id", "")))
	if cls == null or cls.ranged == "":
		return {}
	var prof := Rules.proficiency_bonus(int(hero.get("level", 1)))
	var feet := GameData.heroes.feet_per_square
	var w: GameData.WeaponSpec = GameData.weapon(cls.ranged)
	if w != null and w.is_ranged():
		var dex := Rules.ability_modifier(int(hero["abilities"]["dex"]))
		return {"id": cls.ranged, "name": w.name, "kind": "weapon", "bonus": prof + dex,
			"damage": w.damage + ("%+d" % dex if dex != 0 else ""), "normal": w.normal_range / feet, "long": w.long_range / feet,
			"normal_ft": w.normal_range, "long_ft": w.long_range, "dc": 0, "save": "", "damage_type": ""}
	var sp := GameData.spell(cls.ranged)
	if sp == null or cls.spellcasting == "":
		return {}
	var mod := Rules.ability_modifier(int(hero["abilities"][cls.spellcasting]))
	return {"id": sp.id, "name": sp.name, "kind": sp.kind, "bonus": prof + mod, "damage": sp.damage,
		"normal": sp.range / feet, "long": sp.range / feet, "normal_ft": sp.range, "long_ft": sp.range,
		"dc": 8 + prof + mod, "save": sp.save, "damage_type": sp.damage_type}


## How many Second Wind uses the hero's class gives (SRD 5.2.1 Fighter: 2 at level 1), 0 for none.
static func second_wind_max(hero: Dictionary) -> int:
	var cls: GameData.HeroClass = GameData.classes.get(str(hero.get("class_id", "")))
	return cls.second_wind_uses if cls != null else 0


## Second Wind heals this many dice plus the Fighter level ("1d10").
static func second_wind_dice(hero: Dictionary) -> String:
	var cls: GameData.HeroClass = GameData.classes.get(str(hero.get("class_id", "")))
	return cls.second_wind_heal if cls != null else "1d10"


## "Dwarf Cleric", or just "Fighter" for a hero from before character creation.
static func title(hero: Dictionary) -> String:
	var sp: GameData.SpeciesSpec = GameData.species_of(str(hero.get("species", "")))
	return ("%s %s" % [sp.name, hero.get("class", "")]) if sp else str(hero.get("class", ""))


## One line for the menu about a choice: what the hero will be.
static func describe(raw_choice: Variant) -> String:
	var ch := choice(raw_choice)
	var b := build(ch)
	var names: Array = []
	for s in b["skills"]:
		names.append(GameData.skill(s).name + (" (expert)" if s in b["expertise"] else ""))
	var bg: GameData.BackgroundSpec = GameData.backgrounds[ch["background"]]
	var line := "%s, %s: HP %d · AC %d · %s %+d (%s) · Str %d Dex %d Con %d Int %d Wis %d Cha %d\nSkills: %s" % [
		title(b), bg.name, b["hp"], b["ac"], b["weapon"], b["attack_bonus"], b["damage"],
		b["abilities"]["str"], b["abilities"]["dex"], b["abilities"]["con"], b["abilities"]["int"], b["abilities"]["wis"], b["abilities"]["cha"],
		", ".join(names)]
	var note: String = GameData.classes[ch["class"]].note
	return line + ("\n" + note if note != "" else "")


## Fills in what heroes from older saves lack (formats 1 and 2: the pregenerated
## Fighter, before species and backgrounds; format 3: Hit Point Dice; format 5: the
## turn's Bonus Action and Reaction, Disengage, Second Wind). Their numbers stay as
## they were, so an old game plays on exactly as before (save for the new choices).
static func upgrade_hero(h: Dictionary) -> void:
	if not h.has("skills"):
		h["skills"] = _plain(LEGACY_SKILLS)
	if not h.has("class_id"):
		var id := GameData.default_class
		for c in GameData.classes:
			if GameData.classes[c].name == str(h.get("class", "")):
				id = c
		h["class_id"] = id
	if not h.has("species"):
		h["species"] = ""      # none: the pregenerated hero had no species
	if not h.has("background"):
		h["background"] = ""
	if not h.has("expertise"):
		h["expertise"] = []
	if not h.has("speed"):
		h["speed"] = GameData.balance.speed_tiles
	if not h.has("hit_die"):   # format 3 and older: a full pool of Hit Point Dice
		var cls: GameData.HeroClass = GameData.classes.get(str(h["class_id"]), GameData.classes[GameData.default_class])
		h["hit_die"] = cls.hit_die
		h["hit_dice"] = int(h.get("level", 1)) * GameData.heroes.hit_dice_per_level
	if not h.has("second_wind"):   # format 5 and older: a full set of uses, bonus action and reaction ready
		h["second_wind"] = second_wind_max(h)
	for key in TURN_DEFAULTS:
		if not h.has(key):
			h[key] = TURN_DEFAULTS[key]

static func _feats_of(d: Dictionary) -> Array:
	var out: Array = []
	var sp: GameData.SpeciesSpec = GameData.species_of(str(d.get("species", "")))
	var bg: GameData.BackgroundSpec = GameData.background_of(str(d.get("background", "")))
	for id in [bg.feat if bg else "", sp.feat if sp else ""]:
		if GameData.feats.has(id):
			out.append(GameData.feats[id])
	return out


## Adds `count` skills from `from` that `known` lacks, in `preference` order, then
## in `from`'s own order for any the preference doesn't list.
static func _pick(known: Array[String], from: Array, count: int, preference: Array) -> void:
	var order: Array = preference.filter(func(s): return s in from)
	for s in from:
		if not s in order:
			order.append(s)
	var added := 0
	for s in order:
		if added >= count:
			return
		if not s in known:
			known.append(s)
			added += 1


## An untyped copy: hero dicts hold plain arrays (as saves and snapshots carry them).
static func _plain(list: Array) -> Array:
	var out: Array = []
	out.assign(list)
	return out


static func _add(list: Array[String], s: String) -> void:
	if not s in list:
		list.append(s)


## Every ordered selection of n distinct entries of `items`.
static func _orders(items: Array, n: int) -> Array:
	if n <= 0:
		return [[]]
	var out: Array = []
	for i in items.size():
		var rest := items.duplicate()
		rest.remove_at(i)
		for tail in _orders(rest, n - 1):
			out.append([items[i]] + tail)
	return out


static func _id(v: Variant) -> String:
	return str(v).strip_edges().left(MAX_ID_LENGTH) if typeof(v) == TYPE_STRING else ""
