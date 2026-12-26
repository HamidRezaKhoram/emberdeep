# Architecture

```
                 HOST (or single-player machine)                              CLIENTS
 ┌──────────────────────────────────────────────────────────────┐      ┌──────────────────┐
 │  input ──► Net.send_intent ──► GameState.handle_intent ◄──────┼──────┤ Net._rpc_intent  │
 │                                    │   (validates owner,       │      │                  │
 │                                    │    rules, dice)           │      │                  │
 │                     DungeonGenerator◄─┤ open_door             │      │                  │
 │                                    │                           │      │                  │
 │                         gm_event ──┼──► GameMaster ──► GMProvider ──► Claude / local LLM / offline
 │                                    │        ▲                  │      │                  │
 │       GameState.apply_gm_response ◄┼────────┘ JSON {narration, │      │                  │
 │          (validates every action)  │                 actions}  │      │                  │
 │                                    ▼                           │      │                  │
 │                        changed ──► Net._process ──snapshot─────┼─────►│ apply_snapshot   │
 │                           └──► main.gd HUD + board redraw      │      │  └► HUD + map    │
 └──────────────────────────────────────────────────────────────┘      └──────────────────┘
```

## Principles

1. **One source of truth.** `GameState` (autoload) on the host. Clients never change it;
   they send intents and render snapshots.
2. **Everything is an intent.** Local keyboard, hot-seat, LAN peers all go through
   `Net.send_intent()` → `GameState.handle_intent(sender, intent)`. The sender's peer id must
   own the hero. This is why single-player and multiplayer share one code path.
3. **The AI is an untrusted input.** Its reply is parsed, then every action is validated like a
   player intent. A broken or hostile reply can at worst produce odd narration.
4. **Determinism.** Dice and generation are seeded. The map behind a door depends only on
   (seed, door position). Tests rely on this; so will saves and replays.
5. **Data over code.** Every rules number, monster, class, item and prompt is a file in `game/data/`,
   loaded and validated by `GameData` ([DATA.md](DATA.md)). Code holds no balance constants.
6. **Rules resolve, the view replays.** `GameState` resolves every action instantly and emits
   ordered events; the `Presenter` decides when the player *sees* them. Rules never wait on
   animation, and animation can't change the rules ([EVENTS.md](EVENTS.md)).

## Resolution and hooks

`GameState` owns the state and the order of play; `Resolve` (`scripts/core/resolve.gd`) says how
each roll and each blow resolves, and `Hooks` (`scripts/core/hooks.gd`) is where rules modules
plug in. One way only: `GameState` calls `Resolve` with itself as `gs`; `Resolve`'s functions that
change state (attacks, `take_damage`, `heal`, turns) are called only from `GameState`'s
resolution, and the pure ones (`attack_test`, `save_test`, `check_test`, `adjust_damage`,
`save_modifier`) only read and return. All dice come from `gs.dice` in a fixed order; events and
log lines are emitted by the same code as before (`tests/replay_fixtures/` proves it, below).

### The API

```gdscript
# d20 Tests: the modifier pipeline (pure). A test is a Dictionary: test kind, roller, target,
# attack / ability / skill / dc, preview; then advantage, disadvantage (reasons), bonuses
# ({amount, dice, why}), ac_bonus, auto_fail, auto_crit; finished: mode, flat, bonus_dice, ac_plus.
Resolve.attack_test(gs, attacker, target, attack: "melee"|"ranged"|"spell", extra := {}) -> Dictionary
Resolve.save_test(gs, creature, ability, dc, extra := {}) -> Dictionary
Resolve.check_test(gs, creature, ability, skill, dc, base_mode := 0, base_why := "") -> Dictionary
Resolve.d20_test(gs, test) -> Dictionary          # finishes any test: runs the "d20" hook
Resolve.mode_of(advantage, disadvantage) -> int  # SRD: they cancel out
# rolling
Resolve.roll_attack(gs, bonus, armor_class, test, lucky := false, crit_on := 20) -> Dictionary
Resolve.saving_throw(gs, creature, ability, dc, extra := {}) -> Dictionary   # natural, rolls, modifier, total, success, mode, auto_fail
Resolve.ability_check(gs, hero, ability, skill, modifier, dc, base_mode := 0, base_why := "") -> Dictionary
Resolve.save_modifier(gs, creature, ability) -> int   # hero: ability + save_proficiency(); creature: saves{} or its score
Resolve.save_proficiency(gs, hero, ability) -> int    # PB when ability in hero.save_proficiencies
Resolve.initiative(gs, id) -> [total, dex score]
Resolve.death_save(gs, hero)
# damage
Resolve.adjust_damage(gs, target, amount, type, source := {}) -> {amount, raw, type, adjust}
Resolve.take_damage(gs, target, amount, type := "", source := {}, crit := false)
Resolve.extra_damage(gs, attacker, target, attack, roll, with) -> {total, parts}   # the "attack_hit" hook
# the whole flows (log lines, events, damage, the "attack_after" hook)
Resolve.hero_melee(gs, hero, m, opportunity := false)      Resolve.monster_melee(gs, m, hero, opportunity := false)
Resolve.hero_ranged(gs, hero, m, option)                   Resolve.monster_ranged(gs, m, hero)
Resolve.hero_save_spell(gs, hero, m, option)               Resolve.spring_trap(gs, hero, pos, trap_id, trap, tier, door_line)
# healing and turns
Resolve.heal(gs, target, rolled, by, item, item_id, extra := {}) -> int   # emits healed; revives a hero at 0 HP
Resolve.start_hero_turn(gs, hero) -> bool        # death save or reset; "turn_start" hook; turn_start event
Resolve.turn_start(gs, id, creature) -> String   # "" or why the turn is skipped
Resolve.turn_end(gs, id, creature)
Resolve.combat_end(gs)
# the registry
Hooks.add(point, id, fn: Callable(gs, ctx), order := 100, needs: String or Callable gate := "")   Hooks.remove(point, id)
Hooks.run(point, gs, ctx) -> ctx    Hooks.any(point) -> bool    Hooks.any_for(point, roller) -> bool
Hooks.d20_providers(kind, roller, target, attack, more) -> Array   Hooks.run_these(providers, gs, ctx)
Hooks.wants(point, kind, roller, target, attack, more) -> bool     # gates asked; wants_d20() for "d20"
Hooks.listing()    Hooks.reset()    Hooks.clear()   # clear: no providers at all (tests)
Resolve.reroll_d20(gs, rolls, mode) -> [before, natural, rolls]   # a failed test's lowest d20 again
```

`GameState` keeps thin wrappers that tests and tools call (`_hero_attacks`, `_monster_attacks`,
`_hero_takes`, `_uncanny_dodge`, `_death_save`, `_roll_initiative`).

### Hook points

Each point runs at one fixed place; `Hooks.POINTS` documents its context (what a provider reads
and may write). "Pure" points are also asked by the odds on screen and the bots (`preview` true)
and must change nothing.

| Point | Runs | A provider may |
|---|---|---|
| `d20` (pure) | before every attack roll, save, ability check, Initiative and death save is rolled, and for its odds | append reasons to `advantage` / `disadvantage`; add `bonuses` (`{amount}` or `{dice: "1d4"}` with a `why`), `ac_bonus` (attacks); set `auto_fail` (saves, checks) or `auto_crit` (attacks) to a reason; set `reroll` to a reason (a failure is rolled again: below) |
| `d20_rerolled` | a d20 Test failed and its lowest d20 was rolled again because a provider set `reroll` (never in a preview) | change state: spend Heroic Inspiration (`Inspiration`), log it, emit |
| `damage_in` (pure) | damage about to land, after the target's `immunities`, `resistances`, `vulnerabilities` | change `amount` (never below 0) and `adjust` (the floater's word) |
| `damaged` | right after HP is lost, before a hero drops or a creature falls (`hp_before` the HP it had) | change state: a concentration save, Undead Fortitude's 1 HP, and (0.9.0 `SpeciesTraits`, order 30) Temporary Hit Points, Stone's Endurance and Relentless Endurance |
| `attack_hit` | an attack hit, its dice and Sneak Attack rolled | append `extra` damage `{dice, amount, type, why}` (rolled in order, dice doubled on a crit); mark a once-a-turn use |
| `attack_rolled` | an attack roll hit and is no Critical Hit, before its damage (0.8.0 T2) | append `ac_bonus` `{amount, why}`: a Reaction that raises the AC against this attack (Shield); Resolve decides the hit again |
| `attack_after` | the attack is over, its damage applied (a felled creature is gone) | riders: Prone, Grappled, a save against poison or paralysis |
| `healing` (pure) | HP about to be regained (potions, Second Wind, Divine Spark, Hit Point Dice) | change `amount` (Disciple of Life) |
| `turn_start` | a hero's turn after its resources reset, before `turn_start` is emitted; a creature's before it acts | set `skip` to a reason (Incapacitated: the turn passes); change state (Speed 0, a condition ending) |
| `turn_end` | the hero ends its turn (or it ends by itself); a creature after it acted | save-ends conditions, "until the end of its turn" effects |
| `combat_end` | the fight is over, before stable heroes wake | end effects that last a fight |
| `check_after` | an ability check was rolled (`Resolve.ability_check`) | consume a one-use effect (Help on a check) |
| `short_rest` | each standing hero, after Second Wind and feature uses come back | Arcane Recovery; append words to `told` for the GM |
| `long_rest` | each standing hero, after a long rest restored HP, Hit Point Dice and slots (0.8.0 T2) | what else a long rest gives (Heroic Inspiration, T5); append words to `told` |

**Rerolls** (0.8.0 T5, Heroic Inspiration): when a finished test carries `reroll` and the roll
fails (an attack misses, a save or check fails, a death save comes under 10), `Resolve` rolls the
lowest of its d20s again (`Resolve.reroll_d20`: one `gs.dice` draw after every other die of the
roll; with Advantage that is the die worth rerolling, with Disadvantage the one that counts),
totals again with the same bonuses and bonus dice, marks the result `inspired`, and runs
`d20_rerolled` with `before`, `natural` and `success`. Initiative is never rerolled.

**Gated providers:** `Hooks.add(point, id, fn, order, needs)` says when a "d20" (or
"attack_rolled") provider has anything to do: `""` always, a key the roller must have
("inspiration_armed"), or a gate `func(kind, roller, target, attack, more) -> bool` (`more`: the
test itself, or `attack_test`'s `extra`) that is true whenever the provider would change the
roll. `Resolve` asks the gates once per roll (`Hooks.d20_providers`), runs exactly those
providers (`Hooks.run_these`), and keeps its fast path (no test built, `_PLAIN_ATTACK`) when no
"d20" provider and no "attack_rolled" provider wants the roll, so a rule that applies to few
creatures costs the others little (bench `creature_turn_ms`). A gate is a speed-up only: it may
answer true for a roll the provider leaves alone, never false for one it would change. The
0.8.0 gates: Conditions (the roller or target has conditions, or a save against a condition),
Spellcasting (a spell effect on the roller or an attack's target; a save against a spell;
Shield's "attack_rolled": a target with slots), Traits (a creature's Pack Tactics or Sapped; a
hero's attack with Help, Vex or a ranged weapon; a hero's check; a Surprised Initiative), Cover
(a ranged or spell attack at a placed target, a Dexterity save from a point; never with
`ignores_cover`), Inspiration (`inspiration_armed`), and 0.9.0's SpeciesTraits (a Gnome's save, a
Goliath's check: `species_traits.gd`; also on "damaged", "attack_hit", "attack_after" and the rests;
0.10.0's Dragonborn Breath Weapon and Tiefling Fiendish Legacy go through the cast intent instead:
`Spellcasting.cast()`/`plan()` hand `breath_cone`/`breath_line` to `SpeciesTraits.breathe()`, and
`Spellcasting.known()`/`ability()` add a legacy's cantrip and spells).

Rules for providers: never roll dice (ask for them in the context: Resolve rolls them after the
d20 or the damage, in list order), except through `Resolve` itself at the provider's own fixed
place (Spellcasting's concentration save in `damaged`, a repeated save or Spirit Guardians'
damage in `turn_end`), so the order of rolls is still fixed; never set a creature's `pos` (use `move_monster`); read numbers
from `game/data/`; emit an event for anything the player sees. A provider runs in
`(order, id)` order, so results never depend on load order. A dying hero who stays down only
rolls its death save: no `turn_start` or `turn_end` for that turn. A skipped turn emits no
`turn_start` event; the provider says why in the log.

The data the built-in rules read (all optional, absent in 0.7.0): on a hero or creature
`resistances`, `vulnerabilities`, `immunities` (damage type ids); on a hero `save_proficiencies`
(ability ids) and `damage_type` (its melee weapon's); on a creature `saves` (`{ability: bonus}`,
from its stat block), `damage_type` and its `ranged.damage_type`.

### How to add ...

- **A condition** (done in T1: [Conditions](#conditions) below): a new entry in
  `data/rules/conditions.json` made of the effect flags the engine knows ([DATA.md](DATA.md#conditions));
  a new kind of effect is a flag in `GameData.ConditionSpec.KNOWN` and its few lines in
  `Conditions` (a `d20` reason, a turn rule).
- **A creature trait** (T3, `scripts/core/traits.gd`, `traits` in `monsters.json`): Pack Tactics
  is a `d20` provider (`advantage` when an ally of the attacker stands within 5 ft of the target);
  the Goblin's extra damage an `attack_hit` provider (`ctx.mode > 0`); Undead Fortitude a
  `damaged` provider (a Constitution save with `Resolve.saving_throw`, then 1 HP); the Wolf's
  Prone bite and the Ghoul's paralysing claw `attack_after` providers (an attack's `rider` in the
  data). Multiattack and the choice of attack are `Traits.creature_melee()`, which
  `GameState._monster_turn` calls in place of one `Resolve.monster_melee` (the choice itself is
  the pure `Traits.melee_choice()`); Nimble Escape is the pure `Traits.escape_plan()` and
  `play_escape()`, and `Traits.creature_speed()` is the squares it may walk.
- **What a creature does with its turn** (0.9.0 T3): `GameState.monster_decide(m, preview)` is
  its choice (escape, shoot, chase or lost), pure; `_monster_turn` plays it, walking with
  `chase_step_blocked()` and shooting late with `monster_shot_from()`. A turned creature's
  flight is `Traits.turned_from()`, a webbed one's lost turn `Spellcasting.tears_at_webs()`.
  `IntentPreview` (`scripts/core/intent_preview.gd`) asks these same functions on a copy of the
  creature as its turn's start leaves it, never rolls, and pictures the creatures before it in
  the round on their squares (`GameState.set_what_if()`, read by `monster_at()` alone), so the
  intent icon can't drift from the turn. A new tactic goes into `monster_decide()` (or a pure
  function it asks) and a kind in `IntentPreview.KINDS` with its words and icon; the honesty
  check (`scripts/intent-check.sh`) then says whether the icon still names the deed.
  A trait that takes effect calls `Traits.show_trait()` (the `trait` event, `traits_seen`).
- **A class feature or an action for everyone** (T3, `Traits`): its intent goes through
  `Traits.intent()` (one `handle_intent` arm: `help`, `shove`, `turn_undead`, `preserve_life`,
  `escape`), which checks the turn, the hero able to act and the action, then resolves; its
  passive part is a provider (Archery and Thaumaturge `d20` bonuses, Great Weapon Fighting through
  `Resolve.weapon_damage(..., weapon_id)`, Weapon Mastery in `attack_after`, Disciple of Life in
  `healing`). `Traits.actions(gs, hero)` lists what the hero can do now (for the radial and the
  hints), `Traits.sheet_lines(hero)` the character sheet's lines.
- **A damage type**: put the type on the source (a weapon's `damage_type`, a spell's, a creature's
  attack's) and the creature's or hero's `resistances` / `vulnerabilities` / `immunities` in its
  data; `Resolve.adjust_damage` does the rest, and every event of a blow that was adjusted gets
  `adjust` ("resisted", "vulnerable", "immune") for the floater. A rule that is not a list
  (Heavy Armor Master, a Shield of Faith) is a `damage_in` provider.
- **A spell** (T2): its attack roll is `Resolve.attack_test(..., "spell")` + `roll_attack`; its
  save `Resolve.saving_throw`; its damage `adjust_damage` + `take_damage`; concentration a
  `damaged` provider (Constitution save DC 10 or half the damage, at most 30). Who an area spell
  catches is `Rules.spell_area()` (below, the same squares the preview draws); pass the area's
  point of origin as `origin` in the save's extra so Cover gives its +2 / +5 to Dexterity saves,
  and `ignores_cover: true` for a spell that ignores it (Sacred Flame).
- **Cover** (T4, `scripts/core/cover.gd`, installed in `Hooks.install()`): a `d20` provider. For a
  ranged weapon or spell attack it appends `ac_bonus` `{amount: 2 | 5, why: "Half Cover (+2 AC)",
  cover: "half" | "three_quarters"}`; for a Dexterity save with `origin` it appends `bonuses` the
  same way. The degree is `Rules.cover(from, to, map, occupied)` (the corner test, DATA.md);
  `Cover.between(gs, from, to)` passes the creature index and the heroes' squares. `Odds` reports it
  as `cover` and `cover_words`.

### Conditions

`Conditions` (`scripts/core/conditions.gd`, 0.8.0 T1) is the engine every later track uses
(spells, creature traits, Turn Undead, Shove). Its data is `data/rules/conditions.json`
([DATA.md](DATA.md#conditions)); it plugs into `d20`, `turn_start`, `turn_end` and `combat_end`
(`Conditions.install()`, one line in `Hooks.install()`).

```gdscript
# The agreed API (other tracks code against it)
Conditions.apply(gs, creature, id, source := {}, duration := {}) -> bool
Conditions.remove(gs, creature, id, source_id := "") -> void
Conditions.has(creature, id) -> bool         # also through another: Paralyzed is Incapacitated
Conditions.active(creature) -> Array         # copies of its own entries: [{id, source: {id, name}, duration}]
Conditions.install()                         # its hook providers; Hooks.install() calls it
# duration: {until: "turn_end" | "turn_start" | "save_end" | "rounds" | "concentration" | "permanent",
#            rounds?, save?: {ability, dc}, owner?: actor id, this_turn?: bool}
# more
Conditions.entry(id, source, duration, creature := {}) -> Dictionary   # the stored shape, checked
Conditions.remove_from_source(gs, source_id, until := "")   # a spell ends: until "concentration"
Conditions.source_gone(gs, id)               # GameState calls it when a creature or hero leaves
Conditions.watch(id, fn: Callable(gs, creature, condition_id, on: bool), order := 100)   Conditions.unwatch(id)
Conditions.effective(creature) -> {id: entry}   Conditions.flag(creature, flag) -> bool   Conditions.why(creature, flag) -> String
Conditions.speed_zero(c)  Conditions.speed(c)  Conditions.can_act(c)  Conditions.can_react(c)  Conditions.sees(watcher, target)
Conditions.before_move(gs, c, to) -> bool    Conditions.may_step(gs, c, to) -> bool    Conditions.steps_for_turn(c) -> int
Conditions.stand_up(gs, c)                   Conditions.immunities(c) -> Array
Conditions.describe(gs, c) -> [{id, name, rule, icon, color, source, until}]   Conditions.duration_text(gs, c, duration) -> String
Conditions.DYING                             # {id: "dying", name}: the source of a dropped hero's Unconscious
```

- **The shape.** `creature["conditions"]` is a list of entries `{id, source: {id, name},
  duration}`, absent when empty (so older snapshots and hashes stay as they were). A condition
  doesn't stack with itself: each source keeps its own entry and duration, the creature has the
  condition while one is left; the same source again replaces its entry. `condition_on` /
  `condition_off` fire only when the creature gains or loses the condition itself.
- **Owners.** `turn_end` / `turn_start` count the owner's turns (the creature itself unless
  `owner` is given: the Giant Centipede's poison is `{until: "turn_start", owner: <centipede>}`);
  "until the end of its next turn" given on the owner's own turn skips this turn's end (`wait`;
  `this_turn: true` for "the current turn"). `rounds` count down at the start of the owner's turns
  (the source creature, else the creature itself). Any duration with a `save` rolls it at the end
  of each of the creature's turns (`Resolve.saving_throw` with `against`, so Dwarven Resilience and
  Brave apply): Hold Person is `{until: "concentration", save: {ability: "wis", dc: 13}}`.
- **What the engine does with the flags**: the `d20` provider adds the reasons ("Prone target",
  "Poisoned"), `auto_fail` and `auto_crit` (pure: the odds on screen and the bots ask it too);
  `turn_start` ends durations, skips an Incapacitated creature's turn (`skip`), takes a hero's
  movement under Speed 0 and stands a Prone creature up for half its Speed (`stood_up` on a
  creature for that turn, read by `steps_for_turn()`); `turn_end` ends durations and rolls the saves
  (`condition_save`); `combat_end` ends turn-based durations. `GameState` asks it in a few lines:
  `before_move()` in the hero's move, `steps_for_turn()` and `may_step()` in a creature's walk,
  `can_react()` and `sees()` for Opportunity Attacks (and `Resolve.uncanny_dodge`), `speed()` for
  Dash, Incapacitated and Blinded foes in `foe_within_5ft()`, `source_gone()` when a creature or
  hero leaves; `Resolve.take_damage` makes a hero at 0 HP Unconscious (source `DYING`) and
  `GameState._revive` ends it.
- **Watchers** hear every gain and loss, also through another (Paralyzed brings Incapacitated):
  Spellcasting watches `incapacitated` to end Concentration (`breaks_concentration`).
- **Pure helpers** (`has`, `effective`, `flag`, `sees`, `speed`, `describe`) read only the creature
  and `GameData`; the view uses them (`StatusIcons`, the turn bar, the tooltip, the sheet).

### Proof of no change

`tests/replay_fixtures/` holds 22 bot games recorded on 0.7.0 before the move (parties of 2-6,
every class, levels 1-5); `run-tests.sh` replays each to the same state hash, the same event
stream and the same log text ([TESTING.md](TESTING.md#rules-regression-fixtures)). A change that is
meant to change games records them again, on purpose.

## The board (0.13.0 T0): `BoardView`

Everything that draws the dungeon sits behind one interface, `BoardView`
(`game/scripts/view/board_view.gd`, a base class that extends `Node2D`), so the top-down
`MapView` (`game/scripts/world/map_view.gd`, `extends BoardView`) and the 2.5D board of 0.13.0
(`game/scripts/view3d/`, T1-T4) stand in for each other. `main.gd` holds the board as `board`
(never `map_view`); `FightView`, `SpellView`, `TableView`, `DebugTools`, the dev mode, the shot
runners and the tests call `board.<name>` with the contract's names only
(`tests/test_board_view.gd` greps the sources for it and checks every script that extends
`BoardView` against `BoardView.CONTRACT`).

- **Shared (in `BoardView`):** the state callers set (`focus_id`, `hud_width`, `top_reserve`,
  `reduce_motion`, `targeting`, `casting`, `path_preview`, `highlight_id`, `follow_turns`,
  `peek_id`, `zoom_level`, `fog_visible`, `level_biome`), the `Presenter` and the art, who the
  camera follows (`camera_subject()`, `peek()`), `shows_creature()`, the zoom steps
  (`zoom_by()`, `fit_zoom()`, `reset_zoom()`), the pictures (`hero_token()`, `hero_texture()`,
  `monster_texture()`, `floor_item_texture()`, `item_texture()`), `floor_color_at()` and the
  overlays' squares (`overlay_squares()`, `targeting_squares()`).
- **Each board implements:** `refresh()`, `reload_art()`, `redraw()`, `redraw_tokens()`,
  `refresh_intents(force)`, `update_light(delta)`, `tile_to_screen()`, `screen_to_tile()`,
  `point_to_screen(at, height)`, `point_to_local()`, `local_to_point()`, `token_anchor(id, part)`,
  `visible_tiles()`, `camera_focus()`, `seen_tiles()`, `attach_overlay(node)` and
  `_fog_visible_changed()`; the base pushes an error (and records the name in
  `BoardView.unimplemented`) for any it doesn't.
- **Coordinates:** a square is the rules' `Vector2i(x, y)`; a board point is a `Vector2` whose
  whole numbers are square centres (the Presenter's sliding positions are board points); a
  height is in squares above the floor; screen points are the root viewport's. The top-down
  board draws point `p` at world pixel `(p + 0.5) * BoardView.TILE`; the 2.5D board at 3D
  `(p.x, height, p.y)`.
- **Proof of no change:** `scripts/compare-shots.py` compares `--ui-shots` and `--dev-shots`
  taken with Godot's `--fixed-fps 60` before and after, byte for byte (`--learn` / `--known`
  for the few pictures that vary run to run on the same code: the rolling die's face, dates,
  the performance overlay's numbers).

## Items (0.11.0 T2)

`Inventory` (`scripts/core/inventory.gd`) is what a hero carries and wears; `ItemEffects`
(`scripts/core/item_effects.gd`, one `Hooks.install()` line) is what the items do in play. The
numbers are `data/rules/items.json`'s ([DATA.md](DATA.md#item-effects-0110-t2-datarulesitemsjson)); the
items are T1's catalogue's (`GameData.item(key)`, `GameData.items_by(filter)`), the worlds' curios
and magic items included (registered by `Loot.register_catalogue()` while the data loads).
`Inventory.problem(gs, hero, intent)` gives the refusal the host would log, for the panels.

```gdscript
# a hero: inventory [{key, n, name?, base?, spell?, damage_type?, charges?}], gold_cp, equipped
# {main_hand?, armor?, shield?, ranged?}, attuned [key] (3 at most), attune_pending
Inventory.add(hero, key, n := 1, extra := {}) -> Array   # stacks added; coins go to gold_cp; a unique item a stack each
Inventory.remove(hero, key, n := 1) -> bool               # false: fewer carried, or the last weapon in hand
Inventory.count(hero, key) -> int        Inventory.has(hero, key)       Inventory.stack_of(hero, key) -> Dictionary
Inventory.gold(hero) -> int              Inventory.add_gold(hero, cp) -> int (the change; never below 0)
Inventory.gold_text(cp, coins := false)  # "12 gp" / "12 gp 3 sp 4 cp"
Inventory.can_attune(hero, key) -> String   # "" or why not
Inventory.display_name(gs, key_or_stack) -> String   # the world's potion name, "Longsword +1", "Spell Scroll (Level 1): Magic Missile"
Inventory.slot_for(key)  Inventory.equip_problem(gs, hero, key, slot) -> String  Inventory.proficient(hero, base)
Inventory.base_of(stack)  Inventory.base_of_slot(hero, slot)   # the catalogue weapon or armour a magic one is
Inventory.kit_for(hero, kit) -> GameData.Kit   # Character.kit_of() for a hero with `equipped`
Inventory.outfit(hero)  Inventory.upgrade_hero(h, world)  Inventory.upgrade_floor(items, world)
Inventory.refresh(hero)                  # after abilities changed outside the engine (a level's ASI)
Inventory.floor_item(gs, key, n, pos, extra) -> Dictionary   Inventory.items_at(gs, pos)   Inventory.walk_over(gs, hero)
Inventory.best_upgrade(gs, hero) -> {key, slot} or {}   # for bots
Inventory.played_keys() -> Array        # what the engine plays (T1's `played` flags)
ItemEffects.use(gs, hero, intent)  ItemEffects.throw(gs, hero, intent)  ItemEffects.plan_throw(gs, hero, key, at)
ItemEffects.gear_entries(gs, hero) -> Array   # the Use or throw button's: spell-UI entries with throw_key / item_key
ItemEffects.throw_entry(hero, key)  ItemEffects.light_feet(hero)  ItemEffects.passive_advantage(hero, skill)
ItemEffects.stepped_on(gs, creature, pos) -> bool   # caltrops, ball bearings (GameState's chase walk)
```

**Intents** (one `handle_intent` arm, `Inventory.intent()`): `equip {actor, key, slot?}`, `unequip
{actor, slot | key}`, `attune {actor, key, off?}` (out of a fight; learned on the next short rest,
the "short_rest" provider), `use_item {actor, key?, item?, target?, targets?, at? / point?, level?}`
(0.10.0's `item`, an index, id or name, still read; no key: the first healing potion), `give
{actor, key, n?, to}` or `{actor, gold_cp, to}` (an ally within 5 feet), `drop {actor, key, n?}`,
`pick_up {actor, at?}` (the hero's square or one next to it), `throw {actor, key, at}`. In a fight
only on the hero's turn: a potion is a Bonus Action, a spell from an item its spell's time, a throw
one attack of the Attack action, armour not at all, a shield the action, a weapon swap free.

**The gear's numbers.** `Character.kit_of()` follows `equipped`, so AC (`armor_class_for`: the SRD
5.2.1 Armor table, Defense), the melee weapon's attack and damage (`attack_mod_for`), Weapon
Mastery, Great Weapon Fighting and Sneak Attack are the worn gear's; the catalogue's weapons and
armour join `GameData.weapons` / `armor` (`Inventory.sync()`). Every change of gear goes through
`Inventory._regear(hero, before)`, which changes `ac`, `attack_bonus`, `damage`, `max_hp` (a
Constitution an item sets) by the difference, as `Character.level_up()` does, and keeps `speed`
(Strength requirements, Boots of Striding) against `item_speed`, ability scores an item sets
against `item_abilities` (the hero's own score is never lost), resistances and condition
immunities against `item_added`, and the passive effects in `item_fx` (`ItemEffects.summarise()`).

**Hooks** (`ItemEffects.install()`, id `items`): `d20` (gated on `item_fx`: saves, checks,
Advantage, Initiative, a magic weapon's, +1 Ammunition's and a spell attack's bonus, Bless from a
Potion of Heroism, Stealth Disadvantage in armour, `no_crit` on an attack against Adamantine Armor:
`Resolve.roll_attack()` turns that Critical Hit into a hit), `attack_hit` (a magic weapon's damage,
Flame Tongue's fire, Bracers of Archery, +1 Ammunition), `attack_after` (a piece of ammunition
used), `healing` (the Periapt doubles Hit Point Dice), `damage_in` / `damaged` (Oil),
`turn_start` / `turn_end` / `combat_end` (Burning), `short_rest` (attunements learned, potions end),
`long_rest` (charges back). Two direct asks: `Resolve.death_save()` asks
`ItemEffects.wound_closure()` first (the Periapt), `GameState.passive_perception()` asks
`passive_advantage()`.

**Spells from items** (a Spell Scroll, a wand, the Circlet of Blasting, a Necklace of Fireballs):
`ItemEffects.cast_from()` sets `item_cast` {spell, level, dc, bonus, name} on the hero for one
`Spellcasting.cast()`: `knows()`, `plan()` (no slot, the item's level), `attack_bonus()` and
`save_dc()` read it.

## Spell UI contract

What the spell bar, the pad's spell wheel and the cast mode (0.8.0 T4) read, and the one intent they
send; the spellcasting engine (T2) implements the other side. UI code never changes state.

**A spell entry** (one per spell the hero can cast now, in bar order: cantrips first, then by level
and name; at most 9):

```
{id, name, level (0: cantrip), range_tiles (0: self, 1: touch), target: "creature" | "self" | "point",
 count? (creatures it may target, default 1), count_per_level? (one more per slot level above),
 ally? (picks heroes: heals, Bless), area?: {shape: "sphere" | "cube" | "cone" | "line" | "emanation",
 size_tiles}, save?: ability id, half_on_save?, attack?: true, dc?, bonus? (the caster's; worked out
 from the class's spellcasting ability when absent), damage? ("8d6"), damage_at? ({"4": "9d6"}),
 damage_type?, heal?, concentration?, foes_only? (an area that spares the caster's allies: Spirit
 Guardians), ignores_cover?, time? ("action" | "bonus" | "reaction"), upcast? (words), summary?}
```

`SpellUi.entries(hero)` asks, first that answers: `SpellUi.provider` (tests, pictures), the engine's
`Spellcasting.ui_entries(hero)` (and `ui_slots(hero)`) when that class exists, else the hero's own
`cantrips` / `spells` / `prepared` lists (entries, or ids in `data/srd/spells.json`, read by
`SpellUi.from_data()`: ranges and sizes in feet; target `foe` | `ally` | `self` | `self_area` |
`point` | `space` | `dying` | `dead`; kind `attack` | `save` | `auto` | `heal` | `effect`; `half`;
`casting`; `count`, `count_per_level`; `upcast` `{damage | heal}` per slot level; `foes_only`).
**Slots:** `SpellUi.slots(hero)` -> `{level: [left, max]}`, from `ui_slots`, else the hero's
`slots` / `slots_max` (`{level: n}` or an array indexed by level). **Concentration:** the hero's
`concentration` (a spell id or `{spell}`) shows on the bar and as a status.

**The cast intent:**

```
{type: "cast", actor: hero id, spell: spell id, level: slot level (0 for a cantrip),
 target?: creature or hero id (count 1), targets?: [ids] (count > 1),
 point?: Vector2i (a point spell's point, or the aim of a Cone / Cube / Line from the caster)}
```

**Areas** (`Rules.area(shape, origin, size, toward, map)`, `Rules.spell_area(entry, caster,
point, map)`; pure, the preview and the rules use the same squares): SRD 5.2.1 Areas of Effect put
on the grid with the game's one distance rule (a diagonal step is one square, as range counts it):

| Shape | Squares (size n) | Origin |
|---|---|---|
| sphere (a point spell; also a cylinder) | every square within n of the point: (2n+1)² | included |
| emanation (from the caster) | as a sphere round the caster | the caster left out |
| cube at a point (`square`) | n x n centred on the point (even n: one more right and down) | included |
| cube from the caster | n x n beside the caster, its near face touching the caster's square, towards the aim (8 directions; diagonally off the corner) | left out |
| cone | n rows towards the aim (8 directions); row k holds 2*floor(k/2)+1 squares (1, 3, 3, 5, 5...): as wide as far, at its far edge; 15 ft = 7 squares in every direction | left out |
| line | n squares towards the aim in any direction, 1 wide, one square a step | left out |

With a map, a square is in only if light passes through it (no wall, no closed door) and the
origin has a line of sight to it (`DungeonGenerator.has_line_of_sight`): SRD 5.2.1, a location all
of whose lines from the origin are blocked by Total Cover is not in the area. A line stops at the
first square it can't enter, or where it would slip between two blocked squares meeting at a
corner. The cast mode (`CastMode`) aims within range and sight; `SpellUi.preview()` gives the area,
the foes and allies inside (only creatures the party sees), each one's odds through Resolve's
pipeline (conditions, cover from the area's origin) and the expected damage.

## UI theme

Every screen reads type and colour from two places (0.9.0 T1, DESIGN_NOTES 9.3): `UiTheme`
(`game/scripts/ui/ui_theme.gd`: fonts, the type scale, panels, the shared Godot `Theme`) and
`Palette` (`game/scripts/ui/palette.gd`: one colour per meaning, each with a second cue). Screens
ask for a **style**, never set a font, size or colour of their own; a rebuild (UI scale, UI font)
then reaches them with one theme assignment.

**Type scale** at 1280x720, UI scale 1.0 (every size times the scale, 0.75-2.0):

| Style | px | Family | Colour | For |
|---|---|---|---|---|
| `caption` | 12 | sans | `MUTED` | captions, key-glyph labels, bar numbers (the minimum) |
| `secondary` | 14 | sans | `MUTED` | notes, explanations, a tooltip's second line (variation `Note`) |
| `body` | 16 | sans | `INK` | everything else; the theme's default size |
| `story` | 18 | IM FELL italic | `INK` | the GM's voice (also `[i]` in any RichTextLabel) |
| `label` | 20 | sans bold | `INK` | numbers that matter, banners, big buttons (variation `BannerLabel`) |
| `heading` | 28 | IM FELL small caps | `CANDLE` | headings |
| `title` | 48 | IM FELL small caps | `CANDLE` | screen titles (variation `TitleSmall`) |
| `display` | 72 | IM FELL small caps | `CANDLE` | the game's name (variation `Title`) |
| `damage` | 20 | sans bold, outlined | the event's | damage and heal numbers over the map (crits 26) |
| `subheading`, `status`, `tagline` | 20, 14, 22 | sans bold, sans, IM FELL roman | `CANDLE`, ember, `MUTED` | 0.7.0's looks, kept |

The sans is the player's pick, Settings > Display > UI font (`[ui] font`): `opensans` (Open Sans at
SemiBold, as the engine's built-in font before 0.9.0; the default since 0.10.0,
`UiTheme.DEFAULT_UI_FONT`) or `atkinson` (Atkinson Hyperlegible, the default in 0.9.0). Open Sans'
line box is trimmed by one pixel at the top (`UiTheme.OPEN_SANS_TRIM`, FontVariation
`spacing_top`), so its lines stand as tall as Atkinson's and the screens laid out in 0.9.0 still
fit. A settings file from before 0.10.0 holding `font = "atkinson"` switches to Open Sans once
(`Settings.migrate_font()`: the game wrote every key on save, so its default and a pick can't be
told apart); files since carry `font_chosen`, true once the player picks in Settings, and are
never migrated again. Atkinson falls back to Open Sans, then the engine's font, for symbols it lacks.
`UiTheme.set_ui_font()` also makes it `ThemeDB.fallback_font`, so `_draw()` code that uses the
fallback font follows the choice. IM FELL only for titles, headings of 28 px or more and the GM's
voice (plus the title screen's tagline, part of the title).

**The API** (static, on `UiTheme`):

```gdscript
UiTheme.theme(scale: float) -> Theme            # the shared Theme, built once per scale and font (cached)
UiTheme.build(scale: float) -> Theme            # a fresh one (tests; theme() uses it)
UiTheme.scale: float                            # the player's UI scale now (main.gd sets it)
UiTheme.apply_label(c: Control, style: String)  # Label / RichTextLabel: the style's type variation
                                                # (follows rebuilds); Button, LineEdit...: font + size overrides
UiTheme.variation(style: String, rich := false) -> String   # "Caption", "CaptionRich", "Note", "Body"...
UiTheme.size(style: String, s := UiTheme.scale) -> int      # px at that scale
UiTheme.font(style_or_path: String) -> Font     # a style's font, a family ("sans_bold"...) or a res:// file
UiTheme.sans(weight := "regular", id := "") -> Font         # regular, bold, italic, bold_italic
UiTheme.color(style: String) -> Color
UiTheme.draw_text(ci: CanvasItem, pos: Vector2, text: String, style: String, width := -1.0,
    col := Color(0, 0, 0, 0), align := HORIZONTAL_ALIGNMENT_LEFT, outline := 0, font_px := -1)
UiTheme.set_ui_font(id: String) / UiTheme.apply(cfg: ConfigFile)   # "atkinson" | "opensans"
UiTheme.contrast(a: Color, b: Color) -> float   # WCAG 2 contrast ratio; luminance(c) too
UiTheme.STYLES, UiTheme.PANELS, UiTheme.UI_FONTS   # the tables the theme test walks
Palette.meaning(name: String) -> Color          # "hp", "hp_bloodied", "temp_hp", "slot_arcane",
Palette.cue(name: String) -> String             # "slot_divine", "warning", "friend", "foe", "hit", "heal"...
Palette.DISABLED_ALPHA                          # 0.4: a control that can't be used now; the tooltip says why
```

Panels and their text: panels are the theme's type variations `Card`, `Banner`, `CombatBanner`,
`HintPanel`, `Bare` (and `PanelContainer` itself); buttons `Primary` and `Small`, and (0.9.0 T4)
`Large` and `LargePrimary` (the 20 px label style: the title's, the pause menu's and the
creator's footer), `Choice` (a card to pick: picked is the lighter `choice_on` wood with a candle
edge) and `Step` (the creator's step chips and the ability methods). A new panel or
text style goes into `PANELS` or `STYLES` with the panels it sits on, and `tests/test_theme.gd`
then holds it to 4.5:1 (WCAG 2 AA) against each, reading the colours from the built theme. A new
meaning colour goes into `Palette` with its `SECOND_CUE`; if it sits beside the others in the HUD,
into `HUD_STATES`, where every pair must stay 10 or more apart (CIEDE2000) as seen and under the
Machado 2009 protanopia, deuteranopia and tritanopia simulations. State colours are the same in
every colour set (`[ui] colours` changes only the heroes'). Damage numbers (`Presenter.DAMAGE_PX`,
20; crits `CRIT_PX`, 26) are drawn with `UiTheme.draw_text(..., "damage", ..., outline)`; a crit
also holds the picture for `Presenter.HIT_STOP_SECONDS` (60 ms) and shakes the camera a little,
both off with reduce motion and both view only (the presenter only reads events).

## The two views and the View setting (0.13.0 T6)

The dungeon is drawn by one of two boards, both `BoardView`s ([above](#the-board-0130-t0-boardview)):

| View | `[ui] view` | Board | What it is |
|---|---|---|---|
| 2.5D | `"2.5d"` | `Board3D` (`game/scripts/view3d/board_3d.gd`, 0.13.0 T1-T4) | an orthographic `Camera3D` pitched about 55° down over floor and wall quads in 16x16 MultiMesh chunks, billboard figures, torch `OmniLight3D`s, the fog texture; its 2D overlay (floaters, pings) in screen space |
| Top-down | `"top_down"` | `MapView` (`game/scripts/world/map_view.gd`) | the flat map of 0.1-0.12: a `TileMapLayer`, drawn tokens, a `Camera2D`; kept through 0.13.0 as the fallback and the reference |

- **The setting:** Settings > Display > **View** (the first row of Display, with its one line),
  built by `ViewSetting` (`game/scripts/ui/view_setting.gd`, two calls from `settings_screen.gd`
  as `FightSettings` is). The value is the ConfigFile key `[ui] view`, `"2.5d"` or
  `"top_down"`, read straight from the file (`ViewSetting.from_cfg()`; no accessor in core
  `settings.gd`, which 0.13.0 doesn't touch); a file without it gets `ViewSetting.DEFAULT`
  (`"top_down"` until the 2.5D board is merged and passes, then `"2.5d"`: one constant). A build
  without `board_3d.gd` shows the 2.5D item disabled and says so in the line.
- **Live:** a pick calls `main.gd`'s `apply_view(v)`, which builds the other board
  (`ViewSetting.new_board()`) and hands it to `set_board()` (the new board adopts the old one's
  Presenter, art and every `BoardView.CARRIED` setting; the fight, spells and debug glue, the
  mouse's lambdas and the pings follow; the old board is freed). In a game, on the title screen,
  hosting or as a friend: the same squares, the same keys and clicks, nothing else changes.
  `tests/test_view_setting.gd` switches a running game both ways twice through the Settings
  screen and checks the node count comes back to the same number, with no new orphan nodes.
- **Local only:** the view is never an intent, never recorded (`GameState.recording`), never in
  the state hash, a snapshot, a save or a hello; friends at one table each use their own
  (the same test checks every one of these).
- **On the command line:** `--view=top_down|2.5d` picks it for that run only and is never
  written to `settings.cfg`: for `--ui-shots`, `--dev-shots` (`scripts/view-shots.sh` takes both
  views), the smoke bot and the bots, and tests. A `--view=2.5d` picture run in a build without
  the 2.5D board prints `VIEWSHOTS skipped view=2.5d` and quits 0; any other run falls back to
  top-down with a `VIEW` line. A test scene's `main` starts top-down whatever the player's
  `settings.cfg` says, so the suite never depends on it.
- **Checks:** `scripts/check-view-only.sh` (CI) fails on any change since 0.12.0 under
  `scripts/core/`, `scripts/net/`, `scripts/gm/`, `data/`, the generator's files or the recorded
  replays; `scripts/bench.sh --view=2.5d` measures the 2.5D board's budgets in a window
  ([PERFORMANCE.md](PERFORMANCE.md#the-25d-views-budgets-0130-t0s-spike)).

## Files

| Path | Role |
|---|---|
| `game/scripts/core/game_state.gd` | Autoload `GameState`. Heroes, monsters, items, modes, initiative, log. Intent handling, turn order, creature turns (where they go), room population, GM action validation, snapshots. How an attack, save, damage, healing or a turn's start resolves is `Resolve`'s. |
| `game/scripts/core/resolve.gd` | `Resolve`: how the rules resolve, called by `GameState` with itself as `gs`: d20 Tests through one modifier pipeline, attacks, saving throws, damage with a type (resistance, vulnerability, immunity), healing, turn start and end, death saves, traps. See [Resolution and hooks](#resolution-and-hooks). |
| `game/scripts/core/spellcasting.gd` | `Spellcasting` (0.8.0 T2): spells as data-driven effects, spell slots, prepared spells, Concentration, upcasting, the long rest and Arcane Recovery; the `cast`, `long_rest`, `prepare`, `end_concentration`, `break_free` and `spell_options` intents (`GameState.handle_intent()` hands them over), its hook providers, and the UI contract (`ui_entries()`, `ui_slots()`, `options()`, `describe()`). See [DATA.md](DATA.md#spells). |
| `game/scripts/core/conditions.gd` | `Conditions`: a stub until 0.8.0 T1 merges (the same API: `apply`, `remove`, `has`, `active`, `install`), so T2's Hold Person, Sleep, Ray of Sickness and Web have conditions to give. |
| `game/scripts/core/hooks.gd` | `Hooks`: the rules' extension points (`POINTS`), where conditions, spells, creature traits and class features plug in; one `install()` line per rules module. |
| `game/scripts/core/conditions.gd` | `Conditions`: the conditions engine (data in `data/rules/conditions.json`): apply, remove, durations, the `d20` reasons, turns skipped, Speed 0, standing up; the API in [Conditions](#conditions). |
| `game/scripts/ui/status_icons.gd` | `StatusIcons`: a condition's icon (`art/ui/status/<icon>.png`, or a stand-in drawn in code) and its words, for the turn bar, tooltips and the sheet. |
| `game/scripts/core/traits.gd` | `Traits` (0.8.0 T3): creature traits (Pack Tactics, Nimble Escape, Undead Fortitude, Multiattack, riders, Stench), Weapon Mastery, Fighting Styles, Divine Order, Turn and Sear Undead, Life Domain, Help, Shove, escaping a grapple, surprise; providers on the hook points and the intents. See [DATA.md](DATA.md#creature-traits). |
| `game/scripts/core/intent_preview.gd` | `IntentPreview` (0.9.0 T3): what each creature will do on its next turn (strike, shoot, escape, close in, flee, can't act, tear free, look for you), from the creature AI's own pure choices, read-only (no dice, no state). `of()`, `all()`, `words()`, `icon()`. |
| `game/scripts/view/intent_icons.gd` | `IntentIcons` (0.9.0 T3): the map layer that draws each seen foe's intent icon (`art/ui/intents/`, or drawn strokes) and its target's badge. |
| `game/scripts/ui/keywords.gd`, `map_tooltip.gd` | `Keywords` (0.9.0 T3): game words from `conditions.json` and `data/rules/glossary.json`, found in text, coloured and underlined, with their rules. `MapTooltip`: the map's note in two sizes (`short_text()`, `long_text()` while `tooltip_more` is held). |
| `game/scripts/core/odds.gd` | `Odds`: the odds on screen (hover, targeting, the sheet), from the same pipeline as the rolls (`Resolve.attack_test`, `save_test`, preview on). |
| `game/scripts/core/game_data.gd` | `GameData`: loads and validates every file in `game/data/` into typed rules (balance, dungeon, classes, monsters, items); data fingerprint. See [DATA.md](DATA.md). |
| `game/scripts/core/dice.gd` | `Dice`: seeded roller, `NdM+K` parser, d20 with advantage. |
| `game/scripts/core/rules.gd` | `Rules`: SRD math (modifiers, checks, attacks, damage), areas of effect on the grid (`area()`, `spell_area()`, `direction_8()`) and cover (`cover()`). Pure functions. |
| `game/scripts/core/cover.gd` | `Cover`: the `d20` provider that gives cover's +2 / +5 to AC against ranged and spell attacks and to Dexterity saves from a point; `between()`, `words()`. |
| `game/scripts/core/character.gd` | `Character`: character creation. Clamps an untrusted {class, species, background} choice, builds a level-1 hero's numbers from it, hot-seat defaults, and the origin features played at the table (Luck, Alert, Savage Attacker, Sneak Attack). See [DATA.md](DATA.md#character-creation). |
| `game/scripts/core/save_game.gd` | `SaveGame`: versioned save files, checks, migrations. See [SAVES.md](SAVES.md). |
| `game/scripts/core/replay.gd` | `Replay`: write, read, run and verify recordings of every input. |
| `game/scripts/core/settings.gd` | `Settings`: `user://settings.cfg`, API key from env. |
| `game/scripts/core/world_setting.gd` | `WorldSetting`: one setting ("world") from `game/data/settings/`, checked against the engine; names rooms, creatures, items and the potion, and carries the GM's tone. `GameState.setting_id` says which one a delve uses. See [settings/README.md](settings/README.md). |
| `game/scripts/world/dungeon_generator.gd` | `DungeonGenerator`: door-driven room accretion, door kinds (locked, trapped, secret) and the stairs, one dungeon level per instance, fog of war, line of sight, O(1) `room_at()` through a tile → room index; each level's biome (`biome()`, `world_id`) on every room as its `region` (generator v3). |
| `game/scripts/world/biomes.gd` | `Biomes` (0.12.0 T1), pure: which biome a level is (`of(world, level, seed)`), every biome's merged entry (`info()`: name, line, palette, room / monster / trap / door weights, music, ambience, dressing), `all_for()`, `level_of()`, the one-draw weighted `pick()`, `door_odds()`; loads `data/rules/biomes.json` and the worlds' `biomes` (after the monsters, traps and settings). |
| `game/scripts/input/mouse_controller.gd` | `MouseController`: mouse play. `plan()` says what a click on a square would do (walk, open a door, work a lock or a found trap, take the stairs, attack, aim, help, the sheet) from what the party knows only (explored squares, found doors, creatures the map shows), read from one bounded flood per state change; `click()` sends the intent or starts a walk that `tick()` paces on the game clock, one `move` per step, stopping when the state changes; `describe()` is the tooltip; `draw_preview()` is drawn by the map's effects layer. Sends intents only, through the `send` callable (`Net.send_intent` in the game). See [INPUT.md](INPUT.md#mouse). |
| `game/scripts/world/pathfinder.gd` | `Pathfinder`: A* on the tile grid with a cap on tiles expanded, so cost doesn't grow with the map. Deterministic tie-breaking. |
| `game/scripts/view/board_view.gd` | `BoardView` (0.13.0 T0): the board's interface, what every view of the dungeon shares and must implement ([above](#the-board-0130-t0-boardview)). |
| `game/scripts/view3d/picking.gd`, `overlays_3d.gd`, `occlusion.gd` | The 2.5D board's parts from 0.13.0 T4 (Board3D attaches each with `attach(board, world, camera, overlay)`): `Picking3D` (a ray to the floor plane; a point on a standing figure's upper half picks its square, the front figure first; `tile_to_screen` / `point_to_screen` by `Camera3D.unproject_position`), `Overlays3D` (the overlays' squares from `BoardView.overlay_squares()`, drawn by the top-down view's own 2D code on a canvas in world pixels inside a SubViewport, laid on the floor as one unshaded quad; the pings draw there too), `Occlusion3D` ("nothing hides": rays toward the camera from points on each hero and the hovered square pick the standing squares to sink to a stub, `game/shaders/cutaway.gdshaderinc` reading its fade texture; any figure a wall covers gets `outline.gdshader` as its `material_overlay`, drawn only where the wall covers it). |
| `game/scripts/ui/view_setting.gd` | `ViewSetting` (0.13.0 T6): Settings > Display > View (`[ui] view`: `"2.5d"` / `"top_down"`), `--view=`, which views this build has, a new board for a view; `main.gd`'s `apply_view()` switches live ([above](#the-two-views-and-the-view-setting-0130-t6)). |
| `game/scripts/world/map_view.gd` | The top-down board (`extends BoardView`). Wheel zoom (`zoom_by()`, 0.75x-2x), `screen_to_tile()` / `tile_to_screen()` for the mouse, the path preview (`path_preview`) and the targeting overlay on the effects layer. Two layers: tiles in a `TileMapLayer` (only tiles a door opening changed are repainted, autotiled walls, art by file name) and tokens (sprites or shapes, animated, culled to the camera). Frame-rate-independent camera. See [ASSETS.md](ASSETS.md). |
| `game/scripts/debug/debug_tools.gd` | `DebugTools` (debug builds only): F1 (the performance overlay's next step), spawn/heal/clear as recorded debug intents, slow motion, data hot reload, `/commands`. See [DEBUG.md](DEBUG.md). |
| `game/scripts/debug/perf_overlay.gd` | `PerfOverlay` (every build, view only): the performance overlay, off / compact / full, reading the `PerfCounters` autoload four times a second; the compact readout is Settings > Display > Show FPS and keeps clear of the HUD's blocks; the full step only in debug builds. See [DEBUG.md](DEBUG.md). |
| `game/scripts/core/debug_ops.gd` | `DebugOps`: every dev op (jumps, spawns, heroes, map, story) run by `GameState._intent_debug()` for a recorded `debug` intent from peer 1 with `debug_enabled`. See [DEBUG.md](DEBUG.md#dev-mode-see-every-feature-without-playing). |
| `game/scripts/debug/dev_mode.gd`, `dev_panel.gd`, `dev_gallery.gd` | The dev mode (debug builds only): `--dev`'s sandbox, the F10 panel's eight tabs, and the view-only gallery (event samples played through the Presenter, sound and art lists with their files' status, the palette under colour-blind simulation). |
| `game/scripts/debug/net_bot.gd` | `NetBot` (debug builds only): bad intents for the `--spam` bot and the replay check that proves they changed nothing. See [TESTING.md](TESTING.md). |
| `game/scripts/debug/soak_bot.gd` | `SoakBot` (debug builds only): `--soak=DIR`, the lockstep checkpoints of the long bot soak (`scripts/soak.sh`). See [TESTING.md](TESTING.md#the-long-soak). |
| `game/scripts/view/presenter.gd` | `Presenter`: plays `GameState.game_event`s back over time (slides, lunges, flashes, floating numbers), catches up when behind, snaps to the truth when idle. See [EVENTS.md](EVENTS.md). |
| `game/scripts/view/asset_library.gd` | `AssetLibrary`: finds art and sound files by name, variants, region overrides, cached; reads raw files in editor builds so new files need no import. |
| `game/scripts/view/audio_director.gd` | `AudioDirector`: sound effects on played events, music crossfade (explore/combat), ambience by room kind (a world's own first), 0.12.0 a biome's music and ambience bed (most specific first, a 2 s crossfade on the stairs and on load); files by name, missing = silent. |
| `game/scripts/core/perf_counters.gd` | Autoload `PerfCounters` (0.8.1): the numbers the dev overlay, `--perf-log` and the benches read: the engine's `Performance` monitors, frame-time ring and percentiles, RSS, Net's payload counts and ENet's peer statistics, the game master's request times, the game's own costs; its `Emberdeep/…` custom monitors. View only. See [PERFORMANCE.md](PERFORMANCE.md#the-counters-perfcounters-081). |
| `game/scripts/net/network.gd` | Autoload `Net`: ENet host/join, address parsing, version handshake and party cap, intents, snapshots, LAN beacon, timeouts and disconnects. See [NETWORKING.md](NETWORKING.md). |
| `game/scripts/gm/game_master.gd` | `GameMaster`: event queue, prompt (+ the world's section) + history, the rolling story so far, schema, provider fallback. |
| `game/scripts/gm/*_provider.gd` | `GMProvider` base (timeouts, one retry on busy servers) + Anthropic, local OpenAI-compatible, offline (tells each world in its own lines). |
| `game/scripts/gm/world_memory.gd` | `WorldMemory`: the GM's bounded world memory (people, promises, places, secrets, the fallen), stored in `GameState.memory`. |
| `game/scripts/main.gd` | The coordinator: builds the screens below, menu choices → new game / host / join, input actions → intents, game state → HUD. Keeps the old menu field names (`name_edit`, `heroes_spin`, `seed_edit`, `provider_option`, `ip_edit`, `lan_list`, `menu_status`) pointing into the title screen (the hero and the world are the title's: `title.select_choice()`, `title.select_world()`). |
| `game/scripts/ui/ui_theme.gd` | `UiTheme`: the one `Theme` for every screen, built in code from the UI scale and UI font (the type scale, fonts, colours, panels, focus rings), shared and cached; screens pick looks by style (`UiTheme.apply_label`, type variations `Caption`, `Note`, `Body`, `Heading`, `Card`, `Banner`, `Primary`…). See [UI theme](#ui-theme). |
| `game/scripts/ui/ui_screen.gd` | `UiScreen`: base of the screens (full rect, sizes that follow the UI scale, label/button/card builders, `focus_first`, Esc/B as back). |
| `game/scripts/ui/title_screen.gd` | `TitleScreen`: name, tagline, Continue / Play here / Host / Join / Settings and Credits (one row) / Quit in the 20 px label style; the play, host and join page (0.9.0 T4): the live hero card (`HeroCard`, a button per part that opens the creator on that step, Make your hero, Quick build) shared by all three, the world cards (`world_cards`: Random, Classic and each world's name, tone and "based on"; `select_world()` / `world_choice()`) and "The table" (`game_options`: new-game options go here) for Play and Host, "Find a table" for Join. The hero: `select_choice()`, `pick_class()`, `pick_species()`, `pick_background()`, `my_choice()`, `my_hero()`. Host also lists the saved delves, "Continue with friends" (0.10.0 T2: `SaveGame.list_saves()`, `host_continue_requested(slot)`). |
| `game/scripts/ui/lobby_screen.gd` | `LobbyScreen` (0.10.0 T2): the table before the delve, for the host and friends: a compact `HeroCard` per seat with its ready mark (and the saved hero it takes back), the delve's options (the world, the generic slots of `LobbyScreen.OPTIONS`: run length, difficulty, the game master, If a friend drops), `chat_slot` (an empty container for the chat panel), Continuing (a saved delve), Leave and Ready / Start the delve. View only: `show_lobby(Net.lobby_view(), is_host, peer)`; signals `start_requested`, `leave_requested`, `ready_changed`, `option_changed` (docs/NETWORKING.md "Lobby"). |
| `game/scripts/ui/hero_creator.gd` | `HeroCreator`: character creation by hand in steps (0.9.0 T4: Looks, Species, Class, Background, Abilities, Skills, Spells, Done; `STEPS`, `show_step()`, Next/Back, LB/RB or PgUp/PgDn), the live hero card beside every step, Quick build and Done on every step; species, classes and backgrounds as `ChoiceCard`s, point buy and the array as minus and plus buttons with their cost, T5's `LooksPicker` on Looks and the Giant Ancestry on Species; every edit goes through `Character.choice()`. See [DATA.md](DATA.md#character-creation-by-hand). |
| `game/scripts/ui/hero_card.gd`, `choice_card.gd` | `HeroCard` (0.9.0 T4): the hero as they will be (the paper doll, name, species, class, background, HP / AC / Speed / Initiative tiles, attacks, abilities) from `Character.build()`, on the play page and in the creator. `ChoiceCard`: a toggle button drawn as a card (a title and a line or two; the theme's `Choice` look) for species, classes, backgrounds and worlds; one per `ButtonGroup` is picked. |
| `game/scripts/ui/settings_screen.gd` | `SettingsScreen`: sections in a column (0.9.0 T4, `SECTIONS`: Game master, Privacy, Display, Accessibility, Sound, Controls, Network; `show_section()`, the focus along the column or LB/RB shows one), each option a row with a one-line description under it (`describe()`, the long text in its tooltip): GM provider and per-provider privacy notes, Claude model and effort, local URL and model, where the key comes from (a stored key is never shown), volumes, UI scale, UI font, reduce motion, Show FPS, colours, hints, move repeat, the rebinding screen, port. Writes `cfg` live, emits `changed`. |
| `game/scripts/ui/pause_menu.gd` | `PauseMenu`: Esc in a game: Resume, Settings, Credits, Leave game (asks first when hosting or in a local game), big buttons in the 20 px label style. Stops only this player's input; the shared game goes on. |
| `game/scripts/ui/credits_screen.gd` | `CreditsScreen`: the attributions [LEGAL.md](LEGAL.md) requires, built from `data/credits.json`, the worlds' `sources` and the engine's own license and copyright info; scrolls by keyboard, d-pad and right stick. `plain_text()` is also written next to release builds (`scripts/debug/write_credits.gd`). |
| `game/scripts/ui/hud.gd` | `Hud` (0.9.0 T2): the frame that puts the HUD at the window's edges and leaves the map the middle: where you are (top-left), the turn bar and the short banner (top), the story page (right), the party frames (bottom-left), the action bar (bottom-centre), the hint as a callout over the button it teaches, the pad's focus callout, the question box and the examine panel. Lays them out by hand at any window size and UI scale (`_layout_all`, re-run when a block's minimum size changes); `blocks()` names every block's rectangle (tests, the F1 overlay), `covers(p)`, `top_reserve()` / `bottom_band()` for the map, `dice_lift()` / `dice_top_limit()` / `attach_dice()` for the dice roller's corner. Signals `action_pressed(action)` (a bar button) and `party_picked(id)` (a party frame: the sheet). Never takes focus but in the talk box. |
| `game/scripts/ui/hud/action_bar.gd` | `ActionBar`: every play action in `bindings.json` as an icon button with its key's or pad button's picture, grouped (attack and spells, the turn's other actions, looking), End turn set apart; spells are slots of the same bar (`SpellBar.in_action_bar`). `model(gs, hero, ctx)` reads the rules and gives each button `{action, icon, name, ok, why, lit}`, where `why` is the rules' own refusal words (`tests/test_hud.gd` checks each against the rules refusing the same intent); a dimmed button's tooltip says it. On a pad LB/RB walk the focus along it. Icons: `game/art/ui/actions/` (`scripts/make-action-icons.py`). |
| `game/scripts/ui/hud/resource_pips.gd` | `ResourcePips`: under the bar, the turn's action (disc), bonus action (triangle), reaction (diamond), movement squares and spell slots by level. |
| `game/scripts/ui/hud/party_frames.gd` | `PartyFrames`: a card per hero, bottom-left: paper doll, badge, name, the HP bar with its numbers (dark red and cracked at Bloodied, temporary HP past the end, death saves while dying), condition icons, Concentration and Heroic Inspiration marks; the acting hero's card raised. Compact (half tokens) when six don't fit. A click opens the sheet. 0.11.0 T3: a small coin and the purse in whole gold (`Shop.gold_short`, the entry's `gold_cp`) after the name; the exact sum in the tooltip. |
| `game/scripts/ui/hud/story_page.gd` | `StoryPage`: the story on a narrow right panel (`NarrationLog`) with a chapter heading per room, a Story-only filter and the talk box; folds to a tab with a dot for new words. 0.10.0: two tabs, Story and Chat (a `ChatPanel`); `channel` ("gm" / "table") says who the talk box speaks to, `set_channel()`, `channel_changed`; Tab or pad X in the box (`chat_channel`) and the GM / Table chip switch it; a dot on the Chat tab for lines said while it was hidden. |
| `game/scripts/ui/chat_panel.gd` | `ChatPanel` (0.10.0 T3): the players' table talk from `Chatter`, names in their heroes' colours (lightened to 4.5:1), words escaped. `ChatPanel.build_into(slot, with_input := true) -> ChatPanel` fills any Control (T2's lobby `chat_slot`) with the panel and its own box; it shows the lines said so far (`Chatter.history`), so the lobby's talk carries into the game. `set_ui_scale(s)`, `text()`, signal `shown(msg)`. |
| `game/scripts/net/chatter.gd` | autoload `Chatter` (0.10.0 T3): chat lines and pings between players, its own RPCs (NETWORKING.md "Chat and pings"); `say(text, as_name := "")`, `ping(kind, pos, as_name := "")` (return "" or why not), signals `message(msg)` and `pinged(ping)`, `history`; the host's checks and rate limits (`CHAT_BURST`, `PING_BURST`); hooks for the lobby: `peer_allowed`, `recipients`, `name_of`, `color_of` (Callables). Never an intent: nothing recorded, nothing to the GM. |
| `game/scripts/view/pings.gd`, `table_view.gd` | `Pings` (0.10.0 T3): the ping markers on the map (a pin in the pinger's colour, the kind's picture `art/ui/pings/<kind>.png` from `scripts/make-ping-icons.py`, the kind and name in words, 5 s, an edge arrow off-screen) and the ping mode's cursor; `Pings.context_kind()`. `TableView`: main.gd's few hooks for the talk box's channel, the ping mode's input and spectating (the camera follows `watch_id`). |
| `game/scripts/core/spectate.gd` | `Spectate` (0.10.0 T3): whether a peer is watching (all its heroes at 0 HP, someone else's standing), whom to watch next, and the rule that a hero at 0 HP sends no rules intents (`refuses()`; `host_refuses()` in `GameState.handle_intent()`, `client_allows()` in `Net.send_intent()`). |
| `game/scripts/ui/char_sheet.gd` | `CharSheet`: the character sheet and inventory (I, pad right stick up, a click on your hero); 0.9.0 T4: fits 1280x720 at scale 1 without scrolling: a header (doll, name, level, background, looks, the XP bar, conditions and resistances in one line, Long rest), the abilities, Proficiency, AC, HP, Initiative and Speed as one strip of tiles, then three columns (attacks and spells; features with uses left; carried with Use, and skills, trained first); one column on a narrow window at a big scale. `model()` computes every number from the hero and `Character` / `Rules`; Use emits `use_requested` and `main.gd` sends `use_item` (0.11.0 T3: by key). 0.11.0 T3: the Carried card reads stacks (`Shop.stacks`), shows the purse on its heading line (the five coins on hover), an icon per row and at most `CARRIED_ROWS` (usable first, "…and N more"); the header's Inventory button (`inventory_requested`) opens `InventoryPanel`. |
| `game/scripts/core/shop.gd` | `Shop` (0.11.0 T3): the peddler and gold. `offer(gs, level)` (the stock from the seed and the level), `buy_price` / `sell_price` (the SRD price, half back), `peddler_rooms` / `peddler_tile` / `peddler` / `room_of`, `problem` / `buy_problem` / `sell_problem` (the refusals' words, for the dimmed buttons), the `buy` / `sell` intents (`intent()`, one `handle_intent` arm), `on_landing` / `on_room_opened` (`peddler_met`), the coins (`gold_text`, `coins`, `coins_text`) and `stacks(hero)` (an inventory as stacks from either shape). Data: `data/rules/shop.json`, each world's `peddler`. [DATA.md](DATA.md#the-peddler) |
| `game/scripts/ui/inventory_panel.gd` | `InventoryPanel` (0.11.0 T3): the pack: stacks with icons, the purse (the five coins on hover), equipped and attuned, the item card (`build_card`, shared with the shop) and Equip / Unequip / Attune / Use / Give / Drop with their reasons (`why_not`: T2's `Inventory.problem` when it exists). `model()` / `card_model()` pure; `intent_requested`, `trade_requested`; `icon(key)` (T5's `ItemIcons.texture` when present, else a stand-in square); `RARITY_COLORS` (4.5:1 on the cards). View only. |
| `game/scripts/ui/shop_screen.gd` | `ShopScreen` (0.11.0 T3): trading with the peddler: wares with Buy and their price, the pack with Sell, a ware's card, the status line (from afar, in a fight); `model()` pure, `intent_requested` ({type: buy / sell, actor, key}); `draw_peddlers()` draws the figure on the map (view only, map_view.gd's token layer). |
| `game/scripts/ui/spell_ui.gd` | `SpellUi`: the [spell UI contract](#spell-ui-contract): entries, slots, levels, can-cast, the cast intent, the numbers line, the preview (who is inside, odds, expected damage). Read-only. |
| `game/scripts/ui/cast_mode.gd` | `CastMode`: aiming a spell (point, direction, creatures, picks, slot level), the ally question, the banner, the map overlay. View state only. |
| `game/scripts/ui/spell_bar.gd`, `spell_radial.gd` | `SpellBar`: the spells (keys 1-9, levels, slot pips, Concentration, tooltips with a tiny area picture); since 0.9.0 its slots sit in the action bar. `SpellRadial`: the pad's spell wheel. |
| `game/scripts/ui/spell_view.gd` | `SpellView`: wires the bar, the wheel, the cast mode, the area preview and the examine panel to the game (main.gd calls `on_input`, `on_mouse`, `refresh`); sends only the cast intent. |
| `game/scripts/ui/examine_panel.gd` | `ExaminePanel`: a closer look at a creature (what the party has seen: conditions, traits, damage it resists) or a hero (a summary); the party's knowledge per kind of creature, from events. |
| `game/scripts/ui/status_icons.gd` | `StatusIcons`: conditions and Concentration as badges (tokens, turn bar, party rows, examine) with names and one-line rules; `Row`, a control that shows them. |
| `game/scripts/view/area_preview.gd` | `AreaPreview`: draws the cast mode on the map's effects layer (range, area, foes and allies inside, the aim), the cover shield, and the tiny area pictures. |
| `game/scripts/ui/map_tooltip.gd` | `MapTooltip`: the note beside the pointer over the map (never takes the mouse, stays clear of the story page). |
| `game/scripts/ui/hints.gd` | `Hints`: first-run hints (move, attack, end turn, potion, talk, switch hero): which one applies now, done once per profile (`[hints]` in `settings.cfg`). Pure logic, tested headless. |
| `game/scripts/debug/ui_shots.gd` | `UiShots` (debug builds): `--ui-shots=DIR` saves a picture of every screen. See [DEBUG.md](DEBUG.md). |
| `game/ui/fonts/` | Open Sans (variable, the default) and Atkinson Hyperlegible (4 weights): all UI text, the player's pick; IM FELL English: titles, headings, GM narration. All SIL Open Font License 1.1 (`OFL-AtkinsonHyperlegible.txt`, `OFL-OpenSans.txt`, `OFL.txt` for IM FELL). |
| `game/scripts/input/` | `InputBindings` (actions from `data/input/bindings.json` + player overrides), `MoveRepeater` (held-move repeat on the game clock). See [INPUT.md](INPUT.md). |
| `game/data/rules/*.json` | Balance, dungeon generation, hero classes, items. |
| `game/data/srd/monsters.json` | Stat blocks from SRD 5.2.1, simplified to one attack each ([DATA.md](DATA.md#monsters)). |
| `game/data/prompts/gm_system.md` | The GM system prompt. |
| `game/tests/` | Headless test scene (`scripts/run-tests.sh`). Multiplayer tests: [TESTING.md](TESTING.md). |

## State shapes

Hero: `{id, name, owner, class (display name), class_id, species, background, level,
abilities{str..cha}, skills[], expertise[], hp, max_hp, ac, attack_bonus, damage, weapon, speed
(squares), pos: Vector2i, moves_left, has_action, inventory[] (item names), color,
death_successes, death_failures, stable, dead}` (made by `Character.build()`; `species` and
`background` are "" for heroes from saves before character creation)

Monster: `{id, key, name, pos, hp, max_hp, ac, attack_bonus, damage, speed, dex, awake, room, lost_turns}`

Both may carry what `Resolve` reads ([Resolution and hooks](#resolution-and-hooks)): `resistances`,
`vulnerabilities`, `immunities`, `damage_type`; a hero `save_proficiencies`, a creature `saves`.
Since 0.8.0 T1 every hero carries `save_proficiencies` and `damage_type` (and `resistances` when
its species gives some: `Character.defenses()`); a creature reads its own from its kind
(`Resolve.defense()`: `monsters.json` `defenses`), and its `ranged` carries `damage_type`. Either
may carry `conditions` ([Conditions](#conditions)); a creature that stood up this turn carries
`stood_up` until its turn ends.

## Scaling rules

The dungeon has no size limit, so per-action costs must not grow with it:

- **Indexes for lookups.** `GameState._monster_at_tile` (tile → monster) and `_awake_ids`, and
  `DungeonGenerator._room_of` (tile → room) make `monster_at()` and `room_at()` O(1). They are
  derived data: kept in step by the functions that move, spawn, remove, wake and sleep creatures
  (`move_monster`, `_spawn_monster`, `_remove_monster`, `_wake`, `_sleep`), rebuilt after a
  snapshot, and never sent over the network. Never assign `monster["pos"]` directly.
- **Local work only.** Awareness scans the tiles around each hero, not every creature.
  Path searches stop after `PATH_BUDGET` tiles. Only awake creatures enter initiative.
- **Measured** at 300 rooms / 21k tiles / 300 creatures: opening a door 0.06 ms, `room_at` and
  `monster_at` 0.2 µs each.

Room: `{id, rect: Rect2i, depth, kind, center, entry, stairs?: Vector2i, secret?: true}`

Unexplored door (`DungeonGenerator.doors`): `{room, dir, lock?, trap?: trap id, trap_found?, secret?, found?}`;
the tile shows what the party knows (`door_tile()`). See [MAP_GENERATION.md](MAP_GENERATION.md#doors).

Intent: `{type: "move"|"end_turn"|"say"|"use_item"|"rest"|"ranged"|"second_wind"|"disengage"|"search"|"descend"|"cast" (0.8.0, [above](#spell-ui-contract)), actor: hero id,
dir?: Vector2i, text?: String, item?: inventory index | consumable id | item name (default: first consumable),
target?: hero id (use_item: an adjacent ally) | creature id (ranged: who to shoot or cast at)}`. Every one
checks that the sender owns the hero, and in a fight that it is that hero's turn.

GM event: `{kind: "room_revealed"|"player_action"|"check_result"|"combat_over", text, actor, chain}`

## Known shortcuts (fine for a skeleton, fix as we grow)

- Snapshots send the whole state; the map only when it changed. Switch to deltas when rooms number in the hundreds.
- UI is built in code, one file per screen under `game/scripts/ui/`, with one Theme built in code
  (`UiTheme`) so the UI scale can rebuild it live. Move screens to `.tscn` scenes (and the Theme to
  a `.tres`) if the editor's layout tools start to pay for themselves; the tests in `_test_ui_screens`
  and `_test_hud_layout` check sizes either way.
- The map view redraws every revealed tile on each change; move to `TileMapLayer` (chunked, cached).
