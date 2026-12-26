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
## What a hand-picked choice may add to {class, species, background} (docs/DATA.md,
## "Character creation by hand"): method ("array" | "pointbuy"; absent: the class's
## suggested assignment) with scores {str..cha} before the background's increase;
## increase {ability: points} (absent: the best for the class); skills (the class's
## picks), species_skills (Keen Senses, Skillful), feat (Versatile), feat_skills
## (Skilled), expertise (Rogue), equipment (a starting-equipment option id; absent: "a"),
## style (a Fighter's Fighting Style) and order (a Cleric's Divine Order; absent: the class's default);
## cantrips, spellbook (Wizard), spells (level 1 spells prepared): Spellcasting.clamp_choice().
const CUSTOM_KEYS := ["method", "scores", "increase", "skills", "species_skills", "feat", "feat_skills", "expertise", "equipment",
	"style", "order", "cantrips", "spellbook", "spells",   # the last three: a caster's spells (Spellcasting.clamp_choice)
	"ancestry"]   # a Goliath's Giant Ancestry (SpeciesTraits.clamp_choice; 0.9.0), a Dragonborn's Draconic Ancestry or a Tiefling's Fiendish Legacy (0.10.0)
const METHODS := ["array", "pointbuy"]
## How many entries of a list in a choice are looked at (hellos are untrusted).
const MAX_LIST := 32


## A known {class, species, background}, plus the hand-picked parts the raw choice
## carries and gets right (docs/DATA.md, "Character creation by hand"). Unknown or
## missing ids fall back: the class to the default class, species and background to
## what that class suggests. Each hand-picked part is checked on its own and dropped
## when it breaks a rule, so build() falls back to the suggested build for that part
## alone. A choice with none of them is exactly {class, species, background}, as
## before hand-picking (replays, saves and hellos from then build the same heroes).
## `looks` (0.9.0) is kept when every part is known (Looks.problem()), else dropped: the hero
## then gets its default looks. choice(choice(x)) == choice(x).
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
	var out := {"class": cls, "species": sp, "background": bg}
	for k in CUSTOM_KEYS:
		if d.has(k):
			_clamp_custom(d, out)
			break
	if d.has("looks") and Looks.problem(d["looks"]) == "":
		out["looks"] = (d["looks"] as Dictionary).duplicate()   # 0.9.0: cosmetic; kept whole or not at all (GameState.add_player fills it)
	var title := Run.clean_title(d.get("title"))   # 0.10.0 T1: cosmetic, only a lair's own title
	if title != "":
		out["title"] = title
	var kit_roll := Loot.clean_kit_roll(d.get("kit_roll"))   # 0.11.0 T4: the creator's roll for the rolled starting items
	if kit_roll > 0:
		out["kit_roll"] = kit_roll
	return out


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
	var abilities := final_abilities(ch)
	var skills := _skills_for(ch, cls, sp, bg)
	var expertise: Array[String] = []
	for s in ch.get("expertise", []):
		_add(expertise, s)
	_pick(expertise, skills, cls.expertise_count - expertise.size(), cls.skill_preference)
	# Armor Class (armor_class_for), attack (attack_mod_for) and Hit Points (max_hp_at)
	# are worked out by the same functions that level the hero up.
	var gear := kit_of(cls, ch)
	var ac := armor_class_for(cls, gear, abilities, style_of(cls.id, ch))
	# Attack: proficiency (every class is proficient with its starting weapon) plus
	# attack_mod_for().
	var w: GameData.WeaponSpec = GameData.weapon(gear.weapon)
	var attack_mod := attack_mod_for(gear, abilities)
	var hp := max_hp_at({"class_id": cls.id, "species": sp.id}, level, abilities)
	var hero := {
		"class": cls.name, "class_id": cls.id, "species": sp.id, "background": bg.id, "level": level,
		"abilities": abilities, "skills": _plain(skills), "expertise": _plain(expertise),
		"hp": hp, "max_hp": hp, "ac": ac, "attack_bonus": prof + attack_mod,
		"damage": w.damage + ("%+d" % attack_mod if attack_mod != 0 else ""), "weapon": w.name,
		"speed": maxi(1, sp.speed / rules.feet_per_square),
		"hit_die": cls.hit_die, "hit_dice": level * rules.hit_dice_per_level,
		"second_wind": cls.second_wind_uses,
	}
	hero.merge(defenses({"class_id": cls.id, "species": sp.id, "choice": ch}))
	if is_custom(ch):
		hero["choice"] = ch   # what feats and kit read in play; left out for a suggested build (older hashes stay)
		hero["choice"].erase("looks")   # the hero carries them as `looks` (GameState.add_player)
	hero.merge(Spellcasting.initial_state(cls.id, ch))   # a caster's cantrips, prepared spells, slots (0.8.0)
	hero.merge(SpeciesTraits.initial_state(sp.id))   # Giant Ancestry, Adrenaline Rush, Relentless Endurance uses (0.9.0)
	return hero


## True when the choice carries hand-picked parts (not just class, species, background).
static func is_custom(ch: Dictionary) -> bool:
	for k in CUSTOM_KEYS:
		if ch.has(k):
			return true
	return false


## The ability scores a (clamped) choice ends with: its scores (hand-picked, or the
## class's suggested assignment of the standard array), then the background's
## increase (hand-picked, or the best for the class).
static func final_abilities(ch: Dictionary) -> Dictionary:
	var cls: GameData.HeroClass = GameData.classes[ch["class"]]
	var bg: GameData.BackgroundSpec = GameData.backgrounds[ch["background"]]
	var base: Dictionary = base_scores(ch)
	if ch.has("increase"):
		var out := base.duplicate()
		for a in ch["increase"]:
			out[a] = mini(int(out[a]) + int(ch["increase"][a]), GameData.heroes.max_ability_score)
		return out
	return _best_increase(base, cls.ability_priority, bg)


## Scores before the background's increase.
static func base_scores(ch: Dictionary) -> Dictionary:
	var cls: GameData.HeroClass = GameData.classes[ch["class"]]
	return (ch["scores"] if ch.has("scores") else cls.abilities).duplicate()


## The background's increase that a choice ends with: {ability: points}.
static func increase_of(ch: Dictionary) -> Dictionary:
	var base := base_scores(ch)
	var fin := final_abilities(ch)
	var out := {}
	for a in Rules.ABILITIES:
		if int(fin[a]) != int(base[a]):
			out[a] = int(fin[a]) - int(base[a])
	return out


## What scores cost under Point Cost (SRD 5.2.1): the sum of each score's cost, or -1
## if a score isn't one the table prices.
static func point_cost(scores: Dictionary) -> int:
	var costs: Dictionary = GameData.heroes.point_costs
	var total := 0
	for a in Rules.ABILITIES:
		var v := int(scores.get(a, -1))
		if not costs.has(v):
			return -1
		total += int(costs[v])
	return total


## Every increase a background allows (SRD: +2 and +1, or +1 to all three of its
## abilities), as {ability: points} in pattern then ability order.
static func increase_options(background_id: String) -> Array:
	var bg: GameData.BackgroundSpec = GameData.background_of(background_id)
	var out: Array = []
	if bg == null:
		return out
	for pattern in GameData.heroes.background_increases:
		for order in _orders(bg.abilities, pattern.size()):
			var inc := {}
			for i in pattern.size():
				inc[order[i]] = int(pattern[i])
			inc = _in_ability_order(inc)
			if not inc in out:   # +1/+1/+1 in any order is one increase
				out.append(inc)
	return out


## The starting-equipment option a hero or a choice carries: a hero keeps its
## hand-picked choice under "choice"; anything unknown is option A.
static func kit(d: Dictionary) -> GameData.Kit:
	var cls: GameData.HeroClass = GameData.classes.get(str(d.get("class_id", d.get("class", ""))), GameData.classes[GameData.default_class])
	return kit_of(cls, d)


static func kit_of(cls: GameData.HeroClass, d: Dictionary) -> GameData.Kit:
	var k := _class_kit(cls, d)
	# 0.11.0 T2: a hero who carries gear fights with what it holds and wears (Inventory.kit_for)
	return Inventory.kit_for(d, k) if typeof(d.get("equipped")) == TYPE_DICTIONARY else k


static func _class_kit(cls: GameData.HeroClass, d: Dictionary) -> GameData.Kit:
	var c := _custom_of(d)
	var id := str(c.get("equipment", "a")) if typeof(c.get("equipment", "a")) == TYPE_STRING else "a"
	var k: GameData.Kit = cls.kits[id] if id != "a" and cls.kits.has(id) else cls.kit_a()
	var order := order_of(cls.id, d)
	var armor := str(GameData.tricks.orders[order]["armor"]) if order != "" else ""
	if armor == "" or armor == k.armor:
		return k
	# Divine Order: Protector (heavy armor training): Chain Mail instead of the kit's armor
	# (an Emberdeep adaptation: no gold to buy it yet; heroes.json divine_orders)
	var worn := GameData.Kit.new()
	worn.id = k.id
	worn.name = k.name
	worn.weapon = k.weapon
	worn.armor = armor
	worn.shield = k.shield
	worn.ranged = k.ranged
	return worn


## The class's standard array after the background's increase (SRD: +2 and +1, or +1
## to all three, of the background's abilities; never above the maximum). Of the
## allowed patterns, the one that raises the most modifiers, weighted by the class's
## ability_priority (its primary first), wins; among equals, the one putting more
## points on the more important abilities; then the earlier pattern.
static func background_increase(cls: GameData.HeroClass, bg: GameData.BackgroundSpec) -> Dictionary:
	return _best_increase(cls.abilities, cls.ability_priority, bg)


## The best increase of `base` scores for a class ranking abilities by `rank`.
static func _best_increase(base_scores_in: Dictionary, rank: Array, bg: GameData.BackgroundSpec) -> Dictionary:
	var base: Dictionary = base_scores_in.duplicate()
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
	var dice := sneak_attack_at_level(hero, cls.sneak_attack)
	var gear := kit_of(cls, hero)
	if ranged:
		var rw: GameData.WeaponSpec = GameData.weapon(gear.ranged)
		return dice if rw and rw.is_ranged() else ""
	var w: GameData.WeaponSpec = GameData.weapon(gear.weapon)
	return dice if w and (w.finesse or w.is_ranged()) else ""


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
	if cls == null:
		return {}
	var ranged_id := kit_of(cls, hero).ranged
	if ranged_id == "":
		return {}
	var prof := Rules.proficiency_bonus(int(hero.get("level", 1)))
	var feet := GameData.heroes.feet_per_square
	var w: GameData.WeaponSpec = GameData.weapon(ranged_id) if GameData.weapons.has(ranged_id) else null
	if w != null and w.is_ranged():
		var dex := Rules.ability_modifier(int(hero["abilities"]["dex"]))
		return {"id": ranged_id, "name": w.name, "kind": "weapon", "bonus": prof + dex,
			"damage": w.damage + ("%+d" % dex if dex != 0 else ""), "normal": w.normal_range / feet, "long": w.long_range / feet,
			"normal_ft": w.normal_range, "long_ft": w.long_range, "dc": 0, "save": "", "damage_type": ""}
	var sp := GameData.spell(ranged_id)
	if sp == null or cls.spellcasting == "":
		return {}
	var mod := Rules.ability_modifier(int(hero["abilities"][cls.spellcasting]))
	return {"id": sp.id, "name": sp.name, "kind": sp.kind, "bonus": prof + mod, "damage": sp.damage_at(int(hero.get("level", 1))),
		"normal": sp.range / feet, "long": sp.range / feet, "normal_ft": sp.range, "long_ft": sp.range,
		"dc": 8 + prof + mod, "save": sp.save, "damage_type": sp.damage_type}


## How many Second Wind uses the hero's class gives (SRD 5.2.1 Fighter: 2 at level 1), 0 for none.
static func second_wind_max(hero: Dictionary) -> int:
	var cls: GameData.HeroClass = GameData.classes.get(str(hero.get("class_id", "")))
	return level_column(hero, "second_wind", cls.second_wind_uses) if cls != null else 0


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
	upgrade_hero_levels(h)
	upgrade_hero_defenses(h)
	Spellcasting.upgrade_hero(h)   # format 11 and older: a caster's spells and full slots
	h["looks"] = Looks.clamped(h.get("looks"), str(h.get("name", "")), str(h.get("species", "")))   # format 12 and older: none yet

# --- Fighting Styles, Divine Orders, Weapon Mastery, sizes (0.8.0 T3; docs/DATA.md) ------

## The Fighting Style id of a hero or choice of class `class_id` (its hand-picked "style", else
## the class's default; "" for a class without Fighting Styles). SRD 5.2.1 Fighter level 1.
static func style_of(class_id: String, d: Dictionary) -> String:
	return _class_pick(GameData.tricks.class_styles, class_id, d, "style")


## The Divine Order id of a hero or choice of class `class_id` ("" for a class without one).
## SRD 5.2.1 Cleric level 1.
static func order_of(class_id: String, d: Dictionary) -> String:
	return _class_pick(GameData.tricks.class_orders, class_id, d, "order")


static func _class_pick(table: Dictionary, class_id: String, d: Dictionary, key: String) -> String:
	var opts = table.get(class_id)
	if opts == null:
		return ""
	var v = _custom_of(d).get(key, "")
	return str(v) if typeof(v) == TYPE_STRING and str(v) in opts["choices"] else str(opts["default"])


## The hero's Fighting Style: {id, name, rule, armored_ac, ranged_attack, min_die}, or {}.
static func fighting_style(hero: Dictionary) -> Dictionary:
	return GameData.tricks.styles.get(style_of(str(hero.get("class_id", "")), hero), {})


## The hero's Divine Order: {id, name, rule, armor, check_skills, extra_cantrips}, or {}.
static func divine_order(hero: Dictionary) -> Dictionary:
	return GameData.tricks.orders.get(order_of(str(hero.get("class_id", "")), hero), {})


## The weapon ids the hero fights with, melee first: its melee weapon (the one it holds,
## found by name, so the dev mode's weapon op counts) and its kit's ranged weapon.
static func weapon_ids(hero: Dictionary) -> Array:
	var out: Array = []
	var melee := weapon_id_named(str(hero.get("weapon", "")))
	if melee != "":
		out.append(melee)
	var cls: GameData.HeroClass = GameData.classes.get(str(hero.get("class_id", "")))
	if cls != null:
		var r := kit_of(cls, hero).ranged
		if GameData.weapons.has(r) and not r in out:
			out.append(r)
	return out


## The weapon id whose name (or id) is `name`, or "".
static func weapon_id_named(name: String) -> String:
	if GameData.weapons.has(name):
		return name
	for id in GameData.weapons:
		if GameData.weapons[id].name == name:
			return id
	return ""


## The mastery property id the hero uses with weapon `weapon_id` ("" for none): SRD 5.2.1
## Weapon Mastery (Fighter and Rogue level 1): as many kinds of weapons as the class's
## Weapon Mastery column says, the hero's own weapons first (weapon_ids()); only properties
## the engine plays.
static func mastery_of(hero: Dictionary, weapon_id: String) -> String:
	var col: Array = GameData.tricks.mastery_counts.get(str(hero.get("class_id", "")), [])
	if col.is_empty():
		return ""
	var kinds := int(col[clampi(int(hero.get("level", 1)), 1, col.size()) - 1])
	var idx := weapon_ids(hero).find(weapon_id)
	if idx < 0 or idx >= kinds:
		return ""
	var prop := str(GameData.tricks.weapon_mastery.get(weapon_id, ""))
	return prop if prop != "" and GameData.tricks.masteries[prop]["played"] else ""


## The lowest a damage die of this weapon counts as for the hero: 3 with Great Weapon
## Fighting and a melee weapon that is Two-Handed, or Versatile with no shield (SRD 5.2.1
## Feats, Great Weapon Fighting), else 1.
static func min_damage_die(hero: Dictionary, weapon_id: String) -> int:
	var low := int(fighting_style(hero).get("min_die", 0))
	if low <= 1 or not GameData.weapons.has(weapon_id) or GameData.weapons[weapon_id].is_ranged():
		return 1
	var props: Array = GameData.tricks.weapon_properties.get(weapon_id, [])
	var cls: GameData.HeroClass = GameData.classes.get(str(hero.get("class_id", "")))
	var shield := cls != null and kit_of(cls, hero).shield
	return low if "two_handed" in props or ("versatile" in props and not shield) else 1


## A hero's size (heroes.json sizes; SRD 5.2.1 Character Origins).
static func size_of(hero: Dictionary) -> String:
	return str(GameData.tricks.species_size.get(str(hero.get("species", "")), "medium"))


# --- levels 1-5 (heroes.json `levels`; docs/DATA.md, Levels) -----------------------------

## What a hero's turn keeps for its level features, besides TURN_DEFAULTS (GameState resets
## them at the start of each turn): attacks_left (Extra Attack: attacks still to make in this
## turn's Attack action), steady_aim (Steady Aim: Advantage on the next attack roll this turn).
const LEVEL_TURN_DEFAULTS := {"attacks_left": 0, "steady_aim": false}


## The keys a hero carries for levels: xp (at least what its level needs), the uses its
## level features have (full), and the turn keys. GameState.add_player() merges them into a
## new hero; upgrade_hero_levels() into an older one.
static func level_state(hero: Dictionary) -> Dictionary:
	var out := {"xp": xp_for_level(int(hero.get("level", 1))), "action_surge": action_surge_max(hero),
		"channel_divinity": channel_divinity_max(hero)}
	out.merge(LEVEL_TURN_DEFAULTS)
	return out


## Fills in what heroes from before levels lack (save format 7 and older): XP for the level
## they have (1 for every hero then), full uses, the turn keys. Their numbers stay.
static func upgrade_hero_levels(h: Dictionary) -> void:
	var add := level_state(h)
	for key in add:
		if not h.has(key):
			h[key] = add[key]


# --- saving throws and damage types (0.8.0 T1; docs/DATA.md, Saving throws, Damage types) ------

## What a hero carries for saves and damage: save_proficiencies (its class's Saving Throw
## Proficiencies, SRD 5.2.1 Core Traits), damage_type (its melee weapon's, Equipment,
## Weapons) and, when its species gives any, resistances (Dwarven Resilience: Poison).
## Resolve.save_modifier and Resolve.adjust_damage read them; Conditions reads conditions.
static func defenses(hero: Dictionary) -> Dictionary:
	var cls: GameData.HeroClass = GameData.classes.get(str(hero.get("class_id", "")), GameData.classes[GameData.default_class])
	var w: GameData.WeaponSpec = GameData.weapon(kit_of(cls, hero).weapon)
	var out := {"save_proficiencies": _plain(cls.save_proficiencies), "damage_type": w.damage_type if w != null else ""}
	var res := SpeciesTraits.resistances(hero)   # Dwarven Resilience; a Draconic Ancestry's or Fiendish Legacy's type (0.10.0)
	if not res.is_empty():
		out["resistances"] = _plain(res)
	return out


## Fills in what heroes from before saving-throw proficiencies and damage types lack (save
## format 9 and older): the keys defenses() gives, and the Unconscious condition for a hero
## at 0 HP who is not dead (SRD 5.2.1: Unconscious until it regains any Hit Points).
static func upgrade_hero_defenses(h: Dictionary) -> void:
	var add := defenses(h)
	for key in add:
		if not h.has(key):
			h[key] = add[key]
	if int(h.get("hp", 1)) <= 0 and not h.get("dead", false) and not h.has("conditions"):
		h["conditions"] = [Conditions.entry("unconscious", Conditions.DYING, {})]


## Whether the hero's species gives Advantage on saving throws to avoid or end condition
## `id` (Dwarven Resilience: Poisoned; Brave: Frightened).
static func save_advantage_against(hero: Dictionary, id: String) -> bool:
	var sp: GameData.SpeciesSpec = GameData.species.get(str(hero.get("species", "")))
	return sp != null and id in sp.save_advantage


## XP needed to reach `level` (SRD 5.2.1 Character Advancement: 0, 300, 900, 2700, 6500).
static func xp_for_level(level: int) -> int:
	return GameData.levels.xp_for_level(level)


## The level `xp` reaches, up to the highest played (heroes.json levels.max_level).
static func level_for_xp(xp: int) -> int:
	return GameData.levels.level_for_xp(xp)


## XP the hero needs for its next level, or -1 at the highest level played.
static func next_level_xp(hero: Dictionary) -> int:
	var lv := int(hero.get("level", 1))
	return -1 if lv >= GameData.levels.max_level else xp_for_level(lv + 1)


## The hero has enough XP for another level (and isn't at the highest one yet).
static func can_level_up(hero: Dictionary) -> bool:
	var next := next_level_xp(hero)
	return next >= 0 and int(hero.get("xp", 0)) >= next


## The hero's class's level table, or null.
static func class_levels(hero: Dictionary) -> GameData.ClassLevels:
	return GameData.levels.classes.get(str(hero.get("class_id", "")))


## The feature's numbers (heroes.json levels.features), or null.
static func feature(id: String) -> GameData.FeatureSpec:
	return GameData.levels.features.get(id)


## The hero's class has gained this feature by its level, and the engine plays it.
static func has_feature(hero: Dictionary, id: String) -> bool:
	var cl := class_levels(hero)
	var f := feature(id)
	return cl != null and f != null and f.played and id in cl.features_up_to(int(hero.get("level", 1)))


## A per-level column of the class's features table ("second_wind", "action_surge",
## "channel_divinity") at the hero's level, or `fallback` when the class has no such column.
static func level_column(hero: Dictionary, column: String, fallback: int) -> int:
	var cl := class_levels(hero)
	if cl == null:
		return fallback
	var col: Array[int] = cl.get(column)
	if col.is_empty():
		return fallback
	return col[clampi(int(hero.get("level", 1)), 1, col.size()) - 1]


## Sneak Attack dice at the hero's level (SRD 5.2.1 Rogue: 1d6, 1d6, 2d6, 2d6, 3d6).
static func sneak_attack_at_level(hero: Dictionary, fallback: String) -> String:
	var cl := class_levels(hero)
	if cl == null or cl.sneak_attack.is_empty():
		return fallback
	return cl.sneak_attack[clampi(int(hero.get("level", 1)), 1, cl.sneak_attack.size()) - 1]


## Action Surge uses at the hero's level (Fighter: one from level 2), 0 for none.
static func action_surge_max(hero: Dictionary) -> int:
	return level_column(hero, "action_surge", 0) if has_feature(hero, "action_surge") else 0


## Channel Divinity uses at the hero's level (Cleric: two from level 2), 0 for none.
static func channel_divinity_max(hero: Dictionary) -> int:
	return level_column(hero, "channel_divinity", 0) if has_feature(hero, "divine_spark") else 0


## Attacks in one Attack action: 2 with Extra Attack (Fighter level 5), else 1.
static func attacks_per_action(hero: Dictionary) -> int:
	return feature("extra_attack").attacks if has_feature(hero, "extra_attack") else 1


## The lowest natural d20 that is a Critical Hit with a weapon: 19 with Improved Critical
## (Champion, Fighter level 3), else 20.
static func crit_on(hero: Dictionary) -> int:
	return feature("improved_critical").crit_on if has_feature(hero, "improved_critical") else 20


## The Hit Point maximum a hero of this class and species has at `level` with these
## abilities: level 1 as build() makes it (hit die + Con, Dwarven Toughness), then each level
## the class's fixed value + Con (at least 1) and Dwarven Toughness again (SRD 5.2.1 Gaining
## a Level, Fixed Hit Points by Class). A Constitution increase raises every level's share.
static func max_hp_at(hero: Dictionary, level: int, abilities: Dictionary) -> int:
	var cls: GameData.HeroClass = GameData.classes.get(str(hero.get("class_id", "")), GameData.classes[GameData.default_class])
	var sp: GameData.SpeciesSpec = GameData.species_of(str(hero.get("species", "")))
	var tough := sp.hp_per_level if sp else 0
	var con := Rules.ability_modifier(int(abilities["con"]))
	var cl := class_levels(hero)
	var per := cl.hp_per_level if cl else cls.hit_die / 2 + 1
	var hp := maxi(1, cls.hit_die + con + tough)
	for i in range(1, level):
		hp += maxi(1, per + con) + tough
	return hp


## Armor Class with this starting kit and these abilities: the kit's armor (or none) +
## Dexterity up to the armor's limit, + the Defense fighting style while armored, + a
## shield. build() and level_up() both use it, so a hand-picked kit levels as it was built.
## style: the hero's Fighting Style (style_of(); "" for the class's default); a class with
## Fighting Styles gets the style's armored_ac (Defense: +1) instead of the class's armored_ac_bonus.
static func armor_class_for(cls: GameData.HeroClass, gear: GameData.Kit, abilities: Dictionary, style: String = "") -> int:
	var rules: GameData.HeroRules = GameData.heroes
	var dex := Rules.ability_modifier(int(abilities["dex"]))
	var ac := rules.unarmored_ac + dex
	var worn: GameData.ArmorSpec = GameData.armor_of(gear.armor)
	var armored := cls.armored_ac_bonus
	if GameData.tricks.class_styles.has(cls.id):
		var st := style if style != "" else str(GameData.tricks.class_styles[cls.id]["default"])
		armored = int(GameData.tricks.styles.get(st, {}).get("armored_ac", 0))
	if worn:
		# dex_max 0 (Heavy armor): Dexterity doesn't count at all, a penalty neither (SRD 5.2.1 Armor table)
		ac = worn.base + ((0 if worn.dex_max == 0 else mini(dex, worn.dex_max)) if worn.dex_max >= 0 else dex) + armored
	if gear.shield:
		ac += rules.shield_ac
	return ac


## The ability modifier the kit's melee weapon attacks with: Strength, or the better of
## Strength and Dexterity with a finesse weapon (build() and level_up()).
static func attack_mod_for(gear: GameData.Kit, abilities: Dictionary) -> int:
	var w: GameData.WeaponSpec = GameData.weapon(gear.weapon)
	var mod := Rules.ability_modifier(int(abilities["str"]))
	if w and w.finesse:
		mod = maxi(mod, Rules.ability_modifier(int(abilities["dex"])))
	return mod


## The Ability Score Improvement for this hero (SRD 5.2.1 Feats: +2 to one score or +1 to
## two, none above 20): of heroes.json levels.asi.patterns over all six abilities, the one
## that raises the most modifiers, weighted by the class's ability_priority; among equals
## the one putting more points on the more important abilities; then the earlier one.
## {ability: increase}, empty when every score is at the maximum.
static func asi_increase(hero: Dictionary) -> Dictionary:
	var cls: GameData.HeroClass = GameData.classes.get(str(hero.get("class_id", "")), GameData.classes[GameData.default_class])
	var base: Dictionary = hero["abilities"]
	var rank: Array = cls.ability_priority
	var top := GameData.heroes.max_ability_score
	var best := {}
	var best_score := 0
	for pattern in GameData.levels.asi_patterns:
		for order in _orders(Rules.ABILITIES, pattern.size()):
			var add := {}
			var score := 0
			for i in pattern.size():
				var a: String = order[i]
				var to := mini(int(base[a]) + int(pattern[i]), top)
				if to <= int(base[a]):
					continue
				add[a] = to - int(base[a])
				var weight := Rules.ABILITIES.size() - rank.find(a)
				score += (Rules.ability_modifier(to) - Rules.ability_modifier(int(base[a]))) * weight * 100 + (to - int(base[a])) * weight
			if score > best_score:
				best_score = score
				best = add
	return best


## Raises the hero one level (it must have the XP: can_level_up()). Deterministic, no dice:
## the fixed Hit Points, one more Hit Point Die, the Proficiency Bonus, the Ability Score
## Improvement at level 4 (and what it changes: AC, attack, damage, HP from Constitution),
## more uses of Second Wind, Action Surge and Channel Divinity (the new uses come ready),
## Scholar's Expertise. Numbers are changed by the difference, so a hero whose numbers were
## set some other way (the pregenerated Fighter of old saves) keeps its own.
## Returns {level, hp_gain, max_hp, hit_dice, proficiency, asi: {ability: +n}, features:
## [names played], later: [names not played yet], expertise: [skill ids]}.
static func level_up(hero: Dictionary) -> Dictionary:
	var cls: GameData.HeroClass = GameData.classes.get(str(hero.get("class_id", "")), GameData.classes[GameData.default_class])
	var cl := class_levels(hero)
	var old_level := int(hero.get("level", 1))
	var old_abilities: Dictionary = hero["abilities"].duplicate()
	var old_hp_max := max_hp_at(hero, old_level, old_abilities)
	var old_prof := Rules.proficiency_bonus(old_level)
	var gear := kit_of(cls, hero)
	var old_mod := attack_mod_for(gear, old_abilities)
	var style := style_of(cls.id, hero)
	var old_ac := armor_class_for(cls, gear, old_abilities, style)
	var old_uses := {"second_wind": second_wind_max(hero), "action_surge": action_surge_max(hero), "channel_divinity": channel_divinity_max(hero)}
	var level := old_level + 1
	hero["level"] = level
	var gained: Array = cl.features.get(level, []) if cl else []
	var asi := {}
	if level in GameData.levels.asi_levels:
		asi = asi_increase(hero)
		for a in asi:
			hero["abilities"][a] = int(hero["abilities"][a]) + int(asi[a])
	var hp_gain := max_hp_at(hero, level, hero["abilities"]) - old_hp_max
	hero["max_hp"] = int(hero["max_hp"]) + hp_gain
	if int(hero["hp"]) > 0:
		hero["hp"] = clampi(int(hero["hp"]) + hp_gain, 1, int(hero["max_hp"]))
	hero["hit_dice"] = int(hero.get("hit_dice", 0)) + GameData.heroes.hit_dice_per_level
	var prof := Rules.proficiency_bonus(level)
	var mod := attack_mod_for(gear, hero["abilities"])
	hero["attack_bonus"] = int(hero["attack_bonus"]) + (prof - old_prof) + (mod - old_mod)
	if mod != old_mod:
		hero["damage"] = GameData.weapon(gear.weapon).damage + ("%+d" % mod if mod != 0 else "")
	hero["ac"] = int(hero["ac"]) + armor_class_for(cls, gear, hero["abilities"], style) - old_ac
	var new_uses := {"second_wind": second_wind_max(hero), "action_surge": action_surge_max(hero), "channel_divinity": channel_divinity_max(hero)}
	for key in new_uses:
		if int(new_uses[key]) > int(old_uses[key]):
			hero[key] = int(hero.get(key, 0)) + int(new_uses[key]) - int(old_uses[key])
	var expertise: Array = []
	var names: Array = []
	var later: Array = []
	for id in gained:
		var f := feature(id)
		if f == null:
			continue
		(names if f.played else later).append(f.name)
		if f.played and f.expertise > 0:
			var known: Array[String] = []
			known.assign(hero.get("expertise", []))
			var before := known.size()
			var pool: Array = f.skills.filter(func(s): return s in hero.get("skills", []))
			_pick(known, pool, f.expertise, cls.skill_preference)
			expertise = known.slice(before)
			hero["expertise"] = _plain(known)
	names.append_array(Spellcasting.level_up(hero, old_level))   # slots, cantrips, prepared spells
	return {"level": level, "hp_gain": hp_gain, "max_hp": int(hero["max_hp"]), "hit_dice": int(hero["hit_dice"]),
		"proficiency": prof, "asi": asi, "features": names, "later": later, "expertise": expertise}


## The Origin feats of a choice or a hero: the background's, then the species' (a
## Versatile pick from feat_choices replaces the species' own, if the rules allow it).
static func _feats_of(d: Dictionary) -> Array:
	var out: Array = []
	var sp: GameData.SpeciesSpec = GameData.species_of(str(d.get("species", "")))
	var bg: GameData.BackgroundSpec = GameData.background_of(str(d.get("background", "")))
	var species_feat := sp.feat if sp else ""
	var picked = _custom_of(d).get("feat", "")
	if sp and typeof(picked) == TYPE_STRING and _feat_allowed(sp, bg, picked):
		species_feat = picked
	for id in [bg.feat if bg else "", species_feat]:
		if GameData.feats.has(id):
			out.append(GameData.feats[id])
	return out


## A hero keeps its hand-picked choice under "choice"; a choice is its own.
static func _custom_of(d: Dictionary) -> Dictionary:
	var c = d.get("choice")
	return c if typeof(c) == TYPE_DICTIONARY else d


## Versatile: one of the species' feat_choices, and not the background's own feat
## unless the feat is Repeatable (SRD 5.2.1 Feats, Parts of a Feat).
static func _feat_allowed(sp: GameData.SpeciesSpec, bg: GameData.BackgroundSpec, feat_id: String) -> bool:
	if not feat_id in sp.feat_choices or not GameData.feats.has(feat_id):
		return false
	return bg == null or bg.feat != feat_id or GameData.feats[feat_id].repeatable


## Adds `count` skills from `from` that `known` lacks, in `preference` order, then
## in `from`'s own order for any the preference doesn't list.
static func _pick(known: Array[String], from: Array, count: int, preference: Array) -> int:
	var order: Array = preference.filter(func(s): return s in from)
	for s in from:
		if not s in order:
			order.append(s)
	var added := 0
	for s in order:
		if added >= count:
			break
		if not s in known:
			known.append(s)
			added += 1
	return added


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


# --- hand-picked choices ------------------------------------------------------------

## Skills, in the order the SRD hands them out: the background's two, then every
## hand-picked skill (class picks, species, Skilled), then what each source still owes,
## taking the next skill in the class's skill_preference the hero lacks. The same skill
## from two sources counts once. Without hand-picked skills this is the suggested build.
static func _skills_for(ch: Dictionary, cls: GameData.HeroClass, sp: GameData.SpeciesSpec, bg: GameData.BackgroundSpec) -> Array[String]:
	var skills: Array[String] = []
	for s in bg.skills:
		_add(skills, s)
	for key in ["skills", "species_skills", "feat_skills"]:
		for s in ch.get(key, []):
			_add(skills, s)
	# A source whose own list earlier picks have used up (an Elf Acolyte Fighter who took
	# Perception and Survival leaves Keen Senses nothing) takes any other skill instead,
	# so every hero has its full count of proficiencies.
	for src in [[cls.skill_choices, cls.skill_count - ch.get("skills", []).size()],
			[sp.skill_choices, sp.skill_count - ch.get("species_skills", []).size()]]:
		var owed: int = src[1]
		var got := _pick(skills, src[0], owed, cls.skill_preference)
		if got < owed:
			_pick(skills, GameData.skills.keys(), owed - got, cls.skill_preference)
	var extra := 0
	for f in _feats_of(ch):
		extra += f.extra_skills
	_pick(skills, GameData.skills.keys(), extra - ch.get("feat_skills", []).size(), cls.skill_preference)
	return skills


## Checks each hand-picked part of `d` against the rules and copies the good ones into
## `out` (which holds the clamped class, species and background).
static func _clamp_custom(d: Dictionary, out: Dictionary) -> void:
	var cls: GameData.HeroClass = GameData.classes[out["class"]]
	var sp: GameData.SpeciesSpec = GameData.species[out["species"]]
	var bg: GameData.BackgroundSpec = GameData.backgrounds[out["background"]]
	# Ability scores: the standard array in any order, or Point Cost.
	var method := _id(d.get("method", ""))
	if method in METHODS:
		var scores := _scores(d.get("scores"), method)
		if not scores.is_empty():
			out["method"] = method
			out["scores"] = scores
	var inc := _increase(d.get("increase"), bg, base_scores(out))
	if not inc.is_empty():
		out["increase"] = inc
	# Feat first (Skilled's picks depend on it), then skills in build order.
	var feat := _id(d.get("feat", ""))
	if feat != "" and feat != sp.feat and _feat_allowed(sp, bg, feat):
		out["feat"] = feat
	var known: Array[String] = []
	for s in bg.skills:
		_add(known, s)
	var extra := 0
	for f in _feats_of(out):
		extra += f.extra_skills
	for part in [["skills", cls.skill_choices, cls.skill_count], ["species_skills", sp.skill_choices, sp.skill_count],
			["feat_skills", GameData.skills.keys(), extra]]:
		var picks := _given(d.get(part[0]), part[1], int(part[2]), known)
		if not picks.is_empty():
			out[part[0]] = picks
	var gear := _id(d.get("equipment", ""))
	if gear != "a" and cls.kits.has(gear):
		out["equipment"] = gear
	# Fighting Style (Fighter) and Divine Order (Cleric): one of the class's choices; the default is left out
	for part in [["style", GameData.tricks.class_styles], ["order", GameData.tricks.class_orders]]:
		var pick := _id(d.get(part[0], ""))
		var opts = part[1].get(cls.id)
		if opts != null and pick in opts["choices"] and pick != opts["default"]:
			out[part[0]] = pick
	if cls.expertise_count > 0:
		var none: Array[String] = []
		var ex := _given(d.get("expertise"), _skills_for(out, cls, sp, bg), cls.expertise_count, none)
		if not ex.is_empty():
			out["expertise"] = ex
	Spellcasting.clamp_choice(d, out)
	SpeciesTraits.clamp_choice(d, out)


## Six whole scores {str..cha}: a permutation of the standard array ("array"), or
## scores the Point Cost table prices within the budget ("pointbuy"); {} otherwise.
static func _scores(raw: Variant, method: String) -> Dictionary:
	if typeof(raw) != TYPE_DICTIONARY:
		return {}
	var out := {}
	for a in Rules.ABILITIES:
		var v = raw.get(a)
		if typeof(v) not in [TYPE_INT, TYPE_FLOAT] or not is_finite(float(v)) or float(v) != floorf(float(v)) or absf(float(v)) > 1000.0:
			return {}
		out[a] = int(v)
	if method == "array":
		var got: Array = out.values()
		got.sort()
		var want: Array = GameData.heroes.standard_array.duplicate()
		want.sort()
		return out if got == want else {}
	var cost := point_cost(out)
	return out if cost >= 0 and cost <= GameData.heroes.point_buy_budget else {}


## A background increase {ability: points} that matches one of the SRD's patterns on
## the background's own abilities and keeps every score at or under the maximum; {} otherwise.
static func _increase(raw: Variant, bg: GameData.BackgroundSpec, base: Dictionary) -> Dictionary:
	if typeof(raw) != TYPE_DICTIONARY or raw.size() > 3:
		return {}
	var inc := {}
	for k in raw:
		var v = raw[k]
		var a := str(k)
		if typeof(k) != TYPE_STRING or not a in bg.abilities or typeof(v) not in [TYPE_INT, TYPE_FLOAT] or float(v) != floorf(float(v)):
			return {}
		if int(v) < 1 or int(base.get(a, 0)) + int(v) > GameData.heroes.max_ability_score:
			return {}
		inc[a] = int(v)
	var got: Array = inc.values()
	got.sort()
	for pattern in GameData.heroes.background_increases:
		var want: Array = pattern.duplicate()
		want.sort()
		if got == want:
			return _in_ability_order(inc)
	return {}


## The valid picks of `raw` (a list of skill ids): each in `allowed`, not in `known`
## (which gains them), at most `count`. Anything else in the list is skipped.
static func _given(raw: Variant, allowed: Array, count: int, known: Array[String]) -> Array:
	var out: Array = []
	if typeof(raw) != TYPE_ARRAY or count <= 0:
		return out
	for v in raw.slice(0, MAX_LIST):
		if out.size() >= count:
			break
		var s := _id(v)
		if s != "" and s in allowed and not s in known:
			known.append(s)
			out.append(s)
	return out


static func _in_ability_order(inc: Dictionary) -> Dictionary:
	var out := {}
	for a in Rules.ABILITIES:
		if inc.has(a):
			out[a] = inc[a]
	return out
