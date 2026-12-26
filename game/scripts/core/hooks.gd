class_name Hooks
extends RefCounted
## The rules' extension points (docs/ARCHITECTURE.md, "Resolution and hooks"). Resolve
## (scripts/core/resolve.gd) runs every point at a fixed place in the order of play; rules
## modules (conditions, spells, creature traits, class features) plug in by adding a
## provider to a point. With no provider the game plays exactly as without the hooks (the
## replay fixtures in tests/replay_fixtures/ check that).
##
## A provider is a Callable `func(gs: Node, ctx: Dictionary) -> void` that reads ctx and
## writes the keys its point documents (POINTS). Providers run in (order, id) order, so the
## result never depends on load order. Rules for providers (they keep replays exact):
## - never roll dice: ask for dice in ctx (a bonus's `dice`, an extra damage's `dice`) and
##   Resolve rolls them, after the d20 or the damage, in list order;
## - at the points marked "pure", change nothing: the odds on screen and the bots ask them too
##   (ctx.preview is then true);
## - at the other points a provider may change state, as rules code called by GameState does,
##   through GameState's functions (_emit, add_log, Resolve.take_damage ...), never a
##   monster's `pos` directly (GameState.move_monster).
## Data belongs in game/data/; a provider reads it, it doesn't hold numbers.

## Every point, where Resolve runs it, and what ctx holds (in) and what a provider may write (out).
const POINTS := {
	"d20": "pure. Every d20 Test before it is rolled, and its odds on screen. in: test (attack, save, check, initiative, "
		+ "death_save), roller, target ({} if none), attack (melee, ranged, spell), opportunity, from, ability, skill, dc, preview. "
		+ "out: append to advantage / disadvantage (reasons, shown to players), bonuses ({amount, dice, why}), ac_bonus "
		+ "({amount, why}, attacks), set auto_fail (saves and checks) or auto_crit (attacks) to a reason, set reroll to a reason "
		+ "(if the roll fails, Resolve rolls its lowest d20 again once and uses it, then runs d20_rerolled; never in a preview).",
	"d20_rerolled": "A d20 Test (attack, save, check, death save) failed and its lowest d20 was rolled again because a d20 "
		+ "provider set reroll; the new roll stands. in: test (the finished test), why (the reroll's reason), before (the "
		+ "natural that failed), natural (the new one), success (hit or success now). May change state (spend Heroic Inspiration).",
	"damage_in": "pure. Damage about to be dealt, after resistance, vulnerability and immunity from the target's data. "
		+ "in: target, type, raw, amount, adjust, source. out: amount (never below 0), adjust (a word for the floater).",
	"damaged": "After a creature lost HP (before a hero drops or a creature falls). in: target, amount, type, source, crit, "
		+ "hero, was_up, hp_before. May change state (a concentration save, Undead Fortitude's 1 HP).",
	"attack_hit": "An attack hit, its damage dice rolled (Sneak Attack included). in: attacker, target, attack, crit, mode, "
		+ "with. out: append to extra ({dice, type, why}); rolled in order, doubled on a crit. May mark a once-a-turn use.",
	"attack_after": "An attack was resolved and its damage applied (a felled creature is gone: check gs.monsters). in: "
		+ "attacker, target, attack, hit, crit, damage, with. May change state (riders: Prone, Grappled, a save against poison).",
	"healing": "pure. HP about to be regained. in: target, by, item_id, rolled, amount, slot_level (a spell's slot, 0 for none). out: amount.",
	"check_after": "An ability check was rolled (Resolve.ability_check). in: roller, ability, skill, test (its sources), result. "
		+ "May change state (Help on a check is used up).",
	"turn_start": "A creature's turn begins: a hero after its turn's resources are reset (before turn_start is emitted), "
		+ "a dying hero before its death save (acting false), a creature before it acts. in: actor, creature, hero, acting. "
		+ "out: skip (a reason: the turn passes without acting). May change state (a condition ends, a save to end it).",
	"turn_end": "A creature's turn ends (the hero ends it or it ends by itself; a creature after it acted). in: actor, "
		+ "creature, hero. May change state (save-ends conditions, until-the-end-of-the-turn effects).",
	"combat_end": "The fight is over, before the heroes recover (stable heroes wake). in: round. May change state.",
	"short_rest": "Each standing hero on a short rest, after Second Wind and feature uses come back. in: hero, told "
		+ "(append words for the GM's line). May change state (Arcane Recovery).",
	"attack_rolled": "An attack roll was rolled, before its hit is final (not for the odds on screen). in: attacker, target, "
		+ "attack, hit, crit, natural, total, ac. out: append to ac_bonus ({amount, why}): the target's AC rises for this attack "
		+ "(a Reaction like Shield); Resolve then decides the hit again (a Critical Hit still hits). May change state (the Reaction, a slot).",
	"long_rest": "Each standing hero at the end of a long rest, after its HP, Hit Point Dice, slots and feature uses are back. "
		+ "in: hero, told (append words for the GM's line). May change state (Heroic Inspiration, conditions ending).",
}

static var _points := {}          # point -> Array of [order, id, Callable, needs], sorted


static func _static_init() -> void:
	install()


## Adds (or replaces) provider `id` at `point`. Lower `order` runs first; ties by id.
## needs (the "d20" point): when the provider has anything to do, so a roll nothing changes
## keeps Resolve's fast path that builds no test (wants_d20()): "" for every roll; a String,
## a key the roller must have ("inspiration_armed"); or a Callable gate
## `func(kind: String, roller: Dictionary, target: Dictionary, attack: String, more: Dictionary) -> bool`
## (more: the test itself, or attack_test's extra) that must be true whenever the provider would
## change the test. A gate is a speed-up only: it never changes a roll the provider would leave alone.
static func add(point: String, id: String, fn: Callable, order: int = 100, needs: Variant = "") -> void:
	assert(POINTS.has(point), "unknown hook point '%s'" % point)
	remove(point, id)
	var list: Array = _points.get(point, [])
	list.append([order, id, fn, needs])
	list.sort_custom(func(a, b): return a[0] < b[0] if a[0] != b[0] else str(a[1]) < str(b[1]))
	_points[point] = list


static func remove(point: String, id: String) -> void:
	var list: Array = _points.get(point, [])
	for i in range(list.size() - 1, -1, -1):
		if list[i][1] == id:
			list.remove_at(i)
	if list.is_empty():
		_points.erase(point)


## Runs every provider of `point` on ctx (changed in place) and returns ctx.
static func run(point: String, gs: Node, ctx: Dictionary) -> Dictionary:
	var list = _points.get(point)
	if list == null:
		return ctx
	if point == "d20":
		return run_these(d20_providers(str(ctx.get("test", "")), ctx.get("roller", _NO_ONE), ctx.get("target", _NO_ONE), str(ctx.get("attack", "")), ctx), gs, ctx)
	for p in list:
		(p[2] as Callable).call(gs, ctx)
	return ctx


## Runs the given providers (entries of d20_providers()) on ctx, in their order; returns ctx.
static func run_these(providers: Array, gs: Node, ctx: Dictionary) -> Dictionary:
	for p in providers:
		(p[2] as Callable).call(gs, ctx)
	return ctx


## The "d20" providers that would change this roll (their `needs`, add(), asked once), in
## order: Resolve runs exactly these (run_these()), and takes its fast path when there are
## none. The empty answer is shared and read-only.
static func d20_providers(kind: String, roller: Dictionary, target: Dictionary, attack: String, more: Dictionary) -> Array:
	var list = _points.get("d20")
	if list == null:
		return _NOBODY
	var out := _NOBODY
	for p in list:
		if _gated(p[3], kind, roller, target, attack, more):
			if out.is_empty():
				out = []
			out.append(p)
	return out


const _NO_ONE := {}
const _NOBODY: Array = []


static func _gated(needs: Variant, kind: String, roller: Dictionary, target: Dictionary, attack: String, more: Dictionary) -> bool:
	if needs is Callable:
		return (needs as Callable).call(kind, roller, target, attack, more)
	return needs == "" or roller.has(needs)


## Whether any "d20" provider would change this roll (Resolve's fast path when none would):
## each provider's `needs` (add()) asked with the roll's kind, roller, target and attack.
static func wants_d20(kind: String, roller: Dictionary, target: Dictionary, attack: String, more: Dictionary) -> bool:
	return wants("d20", kind, roller, target, attack, more)


## wants_d20() for any point whose providers give `needs` gates: "attack_rolled" too (a
## Reaction to a hit, like Shield: its gate is asked with the attack's roller and target).
static func wants(point: String, kind: String, roller: Dictionary, target: Dictionary, attack: String, more: Dictionary) -> bool:
	var list = _points.get(point)
	if list == null:
		return false
	for p in list:
		if _gated(p[3], kind, roller, target, attack, more):
			return true
	return false


## Whether `point` has any provider (Resolve skips building a ctx when it has none).
static func any(point: String) -> bool:
	return _points.has(point)


## Whether any provider of `point` would run for a roll by `roller` (one with no `needs`, or
## whose `needs` key the roller has). Resolve's fast path for rolls nothing changes.
static func any_for(point: String, roller: Variant) -> bool:
	var list = _points.get(point)
	if list == null:
		return false
	for p in list:
		if p[3] is Callable or p[3] == "" or (typeof(roller) == TYPE_DICTIONARY and roller.has(p[3])):
			return true
	return false


## The providers' ids at each point, in order (for tests and the dev panel).
static func listing() -> Dictionary:
	var out := {}
	for point in _points:
		out[point] = _points[point].map(func(p): return p[1])
	return out


## Every provider gone, the modules' own installed again (tests that add their own
## providers call this when done).
static func reset() -> void:
	_points.clear()
	install()


## Every provider gone, the modules' own too (tests of the bare pipeline; reset() after).
static func clear() -> void:
	_points.clear()


## The rules modules' providers. Each module adds its own in one install() call; keep one
## line per module, a comment line between them, so the 0.8.0 tracks merge without conflicts.
static func install() -> void:
	pass
	Conditions.install()   # T1 conditions, saving-throw proficiencies, damage types
	#
	# T2 spells, concentration, long rests, Heroic Inspiration: Spellcasting.install()
	Spellcasting.install()
	#
	# T3 creature traits, Weapon Mastery, Fighting Styles, Help: Traits.install()
	Traits.install()
	#
	# T4 cover (+2 / +5 to AC against ranged and spell attacks, and to Dexterity saves from a point):
	Cover.install()
	#
	# T5 Heroic Inspiration, the armed reroll of a failed d20 (the GM's inspire):
	Inspiration.install()
	#
	# 0.9.0 T5 species traits (Gnomish Cunning, Giant Ancestry, Powerful Build, Adrenaline Rush, Relentless Endurance):
	SpeciesTraits.install()
	#
	# 0.11.0 T2 magic items and thrown gear (Cloak of Protection, a +1 weapon, Burning, Oil, attunement on a short rest):
	ItemEffects.install()
	#
