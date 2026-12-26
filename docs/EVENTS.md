# Events: how the rules talk to the screen and speakers

The rules (`GameState`) resolve every action **instantly and deterministically**. Each atomic thing
that happens is also emitted as an **event**, in order, on `GameState.game_event`:

```
input → GameState (rules, instant) ──game_event──► Presenter (timing) ──began──► DiceRoller, AudioDirector (dice)
                                    │                                 └─played─► AudioDirector (and later: rumble)
                                    ├─changed────► HUD, MapView.refresh() (tiles, light)
                                    └─log_added──► NarrationLog (GM lines typed out), AudioDirector (gm_speak; refusals ui_error, news ui_ping)
```

- **Presenter** (`scripts/view/presenter.gd`) queues events and plays them back over time:
  tokens slide, attackers lunge, hits flash, damage floats up, the camera shakes on a crit, and
  dead monsters fade out. When more than 6 events are waiting, playback speeds up so the screen
  never falls behind (`speed()`, `catching_up()`). When nothing is queued, every token snaps to the
  true state. `began` fires as an event starts playing, `played` as it finishes.
  Creatures' events (`Presenter.actor_of()`: the mover, attacker or caster is a creature) play at
  the player's enemy turn speed (`enemy_speed`: normal, fast, instant; `duration_of()`), and
  `hurry()` (any key or click while one plays) lands the rest of that creature's part at once.
  `shown_actor` is whoever's events are playing: the turn bar lights it and the camera follows it.
- **Feedback** (Presenter, drawn by `MapView`): each event the player should notice has a picture
  and a sound (by file name, silent when the file is missing):

  | event | picture | sound |
  |---|---|---|
  | `attack` hit | target knocked back, flashes, damage floats up, small red impact ring | `attack_hit`, `monster_hit[_<key>]` |
  | `attack` crit | as a hit, bigger number, gold burst, camera nudge | `attack_crit` → `attack_hit` |
  | `attack` miss | target sidesteps, "miss" floats up | `attack_miss` (a hero's natural 1: `attack_fumble` first), `monster_miss[_<key>]` |
  | `healed` | green flash, green ring, "+N" | `healed_<item_id>` → `healed` |
  | `door_open` | warm ring at the door, the room's name floats up over it | `door_open` |
  | `door_blocked` | grey ring, "blocked" | `door_blocked` |
  | `door_locked` | grey ring, "locked" | `door_locked` |
  | `lock_picked` | warm ring, "click" | `lock_picked` |
  | `door_forced` | orange ring, "crash!", a small shake | `door_forced` |
  | `noise` | a faint wide ring at the door | (the `door_forced` / `door_locked` sound) |
  | `trap_triggered` | red ring, the trap's name, the hero flashes, damage floats up | `trap_<trap id>` → `trap_triggered` |
  | `trap_found` | red ring, "trap: <name>" | `trap_found` |
  | `trap_disarmed` | green ring closing in, "disarmed" | `trap_disarmed` |
  | `secret_found` | gold ring, "hidden door!" | `secret_found` |
  | `search` | a ring spreading from the hero, "nothing" when nothing turns up | `search` |
  | `descend` | the screen clears; "Level N" over the landing | `descend` (and the explore music) |
  | `descend_wait` | "gather first" over the hero | |
  | `turn_start` | a pulse closing in on the hero whose turn it is | `your_turn` for your own hero (hot-seat: every hero), else `turn_start` |
  | `ranged_attack` | the shot flies from `from` to `to` (an arrow, or a fire bolt for a spell), then lands as an `attack` | `launch_<with>` → `launch_shot` / `launch_spell` as it leaves; then `<with>_hit` / `<with>_miss`, then as an `attack` |
  | `save` (a hero's spell) | a column of light falls on the creature; radiant flash, ring and damage, or "saved" | `launch_<with>` → `launch_spell`; then `<with>_fail` / `<with>_success` → `attack_hit` / `attack_miss` |
  | `opportunity_attack` | the attacker jabs, an orange ring and "opportunity!" over it; its `attack` follows | `opportunity_attack` |
  | `disengage` | a ring closing in, "disengage" | `disengage` |
  | `second_wind` | "Second Wind" over the Fighter; the `healed` after it shows the heal | `second_wind`, then `healed_second_wind` → `healed` |
  | `level_up` | the flourish: the hero flashes gold, two gold rings swell, "Level N!" floats up and holds like a room's name | `level_up_<level>` → `level_up` |
  | `action_surge` | an orange ring and "Action Surge" over the Fighter | `action_surge` |
  | `dash`, `steady_aim`, `uncanny_dodge` | "dash", "steady aim" (a ring closing in), "dodge" over the hero | `dash`, `steady_aim`, `uncanny_dodge` |
  | `divine_spark` | a ring of light and "Divine Spark" over the Cleric; a `healed` or a `save` (the column of light on a foe) follows | `divine_spark`, then `healed_divine_spark` → `healed` or as a `save` |
  | `condition_on` (0.8.0 T1) | a ring in the condition's colour closing in, its name floats up in that colour (none for a hero dropping: `hero_down` shows that); the status icon appears on the turn bar and in tooltips | `condition_<id>` → `condition_on` (both optional) |
  | `condition_off` | "<Name> ends", or "gets up" for a Prone creature standing | `condition_<id>_off` → `condition_off` (optional) |
  | `condition_save` | "shakes off <Name>" or "still <Name>" | `condition_saved` on a success (optional) |
  | `condition_immune` | "immune" over the creature | `condition_immune` → `attack_miss` |
  | damage with a type (`attack`, `ranged_attack`, `save`, `trap_triggered` with `damage_type`) | the number in its type's colour (`Presenter.DAMAGE_COLORS`: fire orange, cold pale blue, radiant gold, necrotic violet...; physical types the plain colour), and "resisted", "vulnerable!" or "immune" beside it when `adjust` is set | |
  | `trait` (the first time this delve) | an orange ring and the trait's name over the creature ("Pack Tactics", "Bite: Prone"), held like a room's name | `trait_<trait>` → `trait` |
  | `mastery` | the mastery's name over the target ("graze", "vex", "topple") | `mastery_<mastery>` → `mastery` |
  | `help` | a green ring and "help" over the foe (or the ally) | `help` |
  | `shove` | "prone" or "shoved" over the creature when it failed its save | `shove` |
  | `turn_undead`, `preserve_life` | a wide ring of light and the feature's name over the Cleric; the `save`s (or `healed`s) follow | `turn_undead`, `preserve_life` |
  | `escape` | "free!" or "held" over the hero | `escape` |
  | `surprised` | "surprised!" over the creature | |
  | `lair_woke` (0.10.0) | a red ring and the dread creature's name over it, held like a room's | |
  | `lair_felled` | a gold ring and "<name> falls!" where it fell | |
  | `haven` | a green ring and "a haven" over the hero who opened it | |
  | `rider_save` | the dice roller, as a `save` | `<with>_success` / `<with>_fail` → `check_success` / `check_fail` |
  | any roll (`attack`, `ranged_attack`, `save`, `rider_save`, `death_save`, `check_*` with `natural`, `healed`, `search`, `trap_triggered` with a save) | the dice roller (below) | `dice_roll` as a hero's die starts (creatures roll quietly) |

- **DiceRoller** (`scripts/view/dice_roller.gd`): a d20 in the map's bottom-left corner tumbles
  when a roll starts playing and lands on the event's `natural` (a heal shows its `rolled` total);
  natural 20s glow gold, natural 1s crack red; advantage shows the die not kept, small. Bone for
  the heroes, bloodstone for the creatures. `DiceRoller.roll_of(ev)` is the mapping. A key press
  lands it at once; so does a backlog (`catching_up()`). It follows the UI scale and sits above a
  first-run hint when one shows (`Hud.bottom_reserve_changed`), so the two never overlap (tested).
- **NarrationLog** (`scripts/view/narration_log.gd`): the GM's lines are typed out (a tween on
  `visible_characters`, 60 characters a second, at most 4 s a line); other lines appear whole. A
  key press, or any new line arriving, shows the line being typed at once.
- **Light** (`scripts/view/lighting.gd`, `light_overlay.gd`): see "Light and fog" in
  [ASSETS.md](ASSETS.md). Creatures that are awake and out of the party's sight are not drawn.
- **Reduce motion** (`[ui] reduce_motion`, [INPUT.md](INPUT.md)): no shake, nudges or growing
  rings, dice land at once, steady torches, narration whole. The rules are untouched either way.
- **Input never waits.** A key press changes the rules at once; its animation queues after
  whatever is still playing (the input buffer). Nothing is dropped.
- **AudioDirector** (`scripts/view/audio_director.gd`) plays sounds when an event *finishes playing*,
  so the sound lines up with the picture.
- **Network:** snapshots carry the events a client hasn't seen, so clients animate the same way.
- A test rebuilds every token's position from the events alone and checks it matches the rules
  exactly, so the presentation can't drift from the game.

## Event types

Every event has `seq` (gapless, counting up across games) and `type`.

| type | fields | when |
|---|---|---|
| `reset` | | a new game starts |
| `spawned` | `actor, pos, key?` | a hero joins, or a monster is placed |
| `moved` | `actor, from, to, pushed?` | one step by a hero or monster; `pushed: true`: Thunderwave pushed it 10 feet away from the caster (0.8.0 T2) |
| `door_open` | `actor, pos, room, kind, name, lair?` | an unexplored door opens onto a new room (`lair: true`, 0.10.0: the delve's heart); `name` is the room's name in this delve's world ("Feasting Hall"), or its kind in the classic dungeon |
| `door_blocked` | `actor, pos` | the door turns out to be rubble |
| `door_locked` | `actor, pos, method?, by?` | a try at a locked door failed (`method` `pick` or `force`; a `check_fail` with `door` and `method` came first), or the GM locked it (`by: gm`, `actor` "") |
| `lock_picked` / `door_forced` | `actor, pos` | the lock gave way (a `check_success` with `door` and `method` came first); the door opens next (`door_open`) |
| `noise` | `actor, pos` | a loud try at a door: sleeping creatures within `noise_tiles` wake (`woke` events follow) |
| `trap_triggered` | `actor, pos, trap, name, save, damage, success, natural?, rolls?, modifier?, total?, dc?, mode?, auto_fail?, adjust?` | a trap went off on the hero opening its door (or failing to disarm the needle); with a save, the roll; `damage` taken (the hero's `hero_down` may follow); `mode`, `auto_fail` and `adjust` as for `save`; `damage_type` the trap's |
| `trap_found` | `actor, pos, trap, name` | a trap on a door was found (passive Perception or a search); the tile becomes `DOOR_TRAPPED` |
| `trap_disarmed` | `actor, pos, trap, name` | the trap is made safe |
| `secret_found` | `actor, pos` | a hidden door was found; the tile becomes `DOOR_SECRET` |
| `peddler_met` | `level, room, name, pos, where` | 0.11.0 T3: the peddler is there (`where` `stairs`: a door opened onto the stairs-down room; `landing`: the party arrived on a new level); `name` the world's peddler (`data/settings/<id>.json` `peddler`), `pos` the square the figure is drawn on; the GM voices it (T5) |
| `shop_buy` / `shop_sell` | `actor, key, price_cp, level` | 0.11.0 T3: a hero bought from or sold to the peddler (`scripts/core/shop.gd`); with the item contract's `gold {actor, cp, from: "peddler"}` and `item_gained {actor, key, n, from: "peddler"}` / `item_lost {actor, key, n, to: "peddler"}` |
| `secret_hinted` | `actor, room` | the GM hinted at a secret door here (`hint_secret`): searches here have Advantage |
| `search` | `actor, room, natural, rolls, mode, perception, investigation, found` | a hero searched its room (`found`: how many things turned up; their `secret_found` / `trap_found` events come just before it) |
| `descend` | `actor, level, depth, pos` | the party went down the stairs: `level` counts from 1, `pos` is the landing's center; the old level is gone (the Presenter clears the screen), `spawned` for every hero follows |
| `descend_wait` | `actor, missing` | a hero on the stairs tried to go down with `missing` living heroes elsewhere |
| `biome_changed` | `from, to, level` | 0.12.0 T1: the party arrived (by the stairs, or a dev jump) on level `level` (from 1) whose biome `to` differs from the level above's `from` (biome ids: `scripts/world/biomes.gd`, `data/rules/biomes.json`); right after its `descend`. T2 narrates it, T4 crossfades the music |
| `woke` | `actor` | a monster notices the party |
| `lost_track` | `actor` | a monster gives up and goes back to sleep |
| `combat_start` / `combat_end` | | |
| `turn_start` | `actor, round` | a hero's turn begins |
| `attack` | `attacker, attacker_key?, target, hit, crit, damage, natural, bonus, total, ac, why?, sneak_attack?, lucky?, opportunity?, mode?, rolls?` | a melee attack roll; `bonus` + `natural` = `total` against the target's `ac` (the dice roller shows the sum), a hero's `why` names the bonus's parts ("+3 Str, +2 prof"); a hero's carries `sneak_attack` (extra damage, 0 if none, included in `damage`) and `lucky` (Halfling Luck rerolled a 1); `opportunity: true` when it is an opportunity attack (an `opportunity_attack` comes first); `mode: 1` and both d20s in `rolls` with Steady Aim's Advantage (`mode` -1 or 1 from any other source of the `d20` hook too; a creature's attack then also has `reasons`); `adjust` ("resisted", "vulnerable", "immune") when the target's damage type data changed the damage (`Resolve.adjust_damage`; never in 0.7.0); `damage_type` the blow's type ("slashing"; 0.8.0 T1: from the hero's weapon, the creature's attack or its stat block); a creature's attack other than its stat line's carries `with` (the attack id: "claw", "grab", "slam"); a Cleave's second attack is an `attack` after a `mastery` |
| `ranged_attack` | `attacker, attacker_key?, target, from, to, hit, crit, damage, natural, rolls, mode, reasons, with, spell, bonus, total, ac, why?, sneak_attack?, lucky?, potent?` | a shot or a spell attack (Fire Bolt) by a hero, or a creature's ranged attack; `from`/`to` are the tiles (for the projectile), `mode` -1 with Disadvantage (`rolls` holds both d20s, `reasons` why: "beyond 80 ft", "a foe within 5 ft"), `with` the weapon or spell id ("shortbow", "fire_bolt", a creature's "light crossbow"), `spell` true for a cantrip; `mode` 1 with Steady Aim (its reason "Steady Aim"; with a Disadvantage too they cancel to 0); `bonus`, `total`, `ac` and `why` as for `attack`; `potent: true` when a miss still dealt half (Potent Cantrip); `adjust` and `damage_type` as for `attack`; `reasons` lists the Disadvantage reasons, then the Advantage ones |
| `save` | `actor, actor_key, by, from, to, ability, dc, natural, modifier, total, success, damage, with` | a creature (`actor`) makes a saving throw against a hero's (`by`) spell or feature (`with`: "sacred_flame", "divine_spark" with `ability` "con"; from 0.8.0 also "turn_undead" (`damage` from Sear Undead), "topple" and "shove" (`damage` 0), and "undead_fortitude": the Zombie's own save, `actor` the Zombie, `by` the hero who dropped it, `success` it stands with 1 HP); `damage` taken (0 on a success, half for Divine Spark and with Potent Cantrip); only when they apply (never in 0.7.0): `mode` (1 or -1) and both d20s in `rolls`, `auto_fail` (the reason: nothing was rolled, `natural` 0; a Paralyzed creature's Dex save), `adjust` and `damage_type` as for `attack` |
| `opportunity_attack` | `attacker, attacker_key?, target, from, to` | `target` leaves `attacker`'s reach and `attacker` takes its Reaction; the `attack` event (with `opportunity: true`) follows |
| `disengage` | `actor, bonus` | the hero took the Disengage action: no opportunity attacks this turn; `bonus` with Cunning Action (a bonus action) |
| `dash` | `actor, bonus, moves` | the hero dashed: a Speed more of moves (`moves` left now); `bonus` with Cunning Action |
| `steady_aim` | `actor` | a Rogue's Steady Aim: Advantage on its next attack this turn, its moves gone |
| `action_surge` | `actor, uses, of` | a Fighter's Action Surge: its action is back (`uses` left of `of`) |
| `divine_spark` | `actor, target, heal, from, to, uses, of` | a Cleric's Channel Divinity: Divine Spark at `target`; a `healed` (`heal`) or a `save` follows |
| `uncanny_dodge` | `actor, attacker, before, damage` | a Rogue's Reaction halved a hit (`before` to `damage`); the `attack` or `ranged_attack` after it carries the halved damage |
| `feature_back` | `actor, feature, uses` | a short rest gave back Action Surge (`feature` `action_surge`) or a Channel Divinity use (`channel_divinity`). Sound: `<feature>_back`, else `second_wind_back` |
| `trait` | `actor, key, trait, name, first, target?` | a creature's trait took effect (0.8.0 T3): `trait` the id ("pack_tactics", "nimble_escape", "undead_fortitude", "stench", "multiattack", "advantage_damage"; 0.12.0: "swarm", "rust_metal", "life_drain", "blood_frenzy", "blurred_form", "death_burst", "breath", or `rider_<attack>` for an attack's condition), `name` its words ("Bite: Prone"), `first` the first time the party has seen this creature do it this delve (`GameState.traits_seen`); `target` the hero it fell on |
| `species_trait` | `actor, trait, name, amount?, hp?, temp_hp?, target?` | a hero's species trait took effect (0.9.0, `SpeciesTraits`): `trait` "stone_endurance" (`amount` taken off the blow), "fire_burn" (on `target`; the hit's damage carries its 1d10), "hill_tumble" (`target` knocked Prone; a `condition_on` follows), "adrenaline_rush" (with a `dash`; `temp_hp` now), "relentless_endurance" (the hero stays up at `hp`). Floats `name` over the hero; sound `trait` |
| `rider_save` | `actor, by, attacker_key, ability, dc, natural, modifier, total, success, condition, with, mode?, rolls?, auto_fail?` | a hero's saving throw against a creature's rider (`with` the attack id: "claw" against Paralyzed) or the Ghast's `with: "stench"`; on a failure the `condition` follows. 0.12.0: also the Rust Monster's `with: "antennae"` (`item`: the gear it went for; `condition` ""), and a mephit's `with: "breath"` or `"death_burst"` with `damage` and `damage_type` (half on a success; `condition` "") |
| `condition` | `actor, condition, on, source?` | a condition began (`on: true`) or ended on a creature or hero. Track T1 owns conditions; the 0.8.0 T3 branch carries a stub with this event until T1's lands |
| `mastery` | `actor, target, mastery, damage?, squares?` | a hero's Weapon Mastery took effect: "graze" (`damage` on a miss), "vex", "sap", "slow", "topple" (after its `save`, when the target fell Prone), "push" (`squares` moved), "cleave" (an `attack` on the second creature follows) |
| `help` | `actor, target, kind` | the Help action: `kind` "attack" (`target` the foe: an ally's next attack on it has Advantage) or "check" (`target` the ally) |
| `shove` | `actor, target, how, success` | a Shove (`how` "push" or "prone"); its `save` comes first; `success` when the creature failed it |
| `turn_undead` | `actor, targets, dc, from, sear, uses, of` | a Cleric's Turn Undead at `targets` (creature ids, Wisdom save against `dc`); a `save` per creature follows (`damage` from Sear Undead when `sear`) |
| `preserve_life` | `actor, targets, pool, from, uses, of` | a Cleric's Preserve Life: `pool` HP divided among `targets` (hero ids); a `healed` (`item_id` "preserve_life") per hero follows |
| `escape` | `actor, by, success` | a Grappled hero tried to break free of `by` (a `check_success` / `check_fail` with skill Athletics or Acrobatics comes first) |
| `surprised` | `actor` | a creature was caught unaware by the party's opening blow: Disadvantage on its Initiative |
| `xp` | `actor, key, xp, shares` | a creature (`actor`, its `key`) fell and its `xp` (times `advancement.xp_multiplier`) was shared: `shares` is hero id -> XP |
| `level_up` | `actor, level, hp_gain, max_hp, hit_dice, proficiency, asi, features, later, expertise, xp, next` | a hero reached `level` (out of a fight: right after it ends): `asi` {ability: +n} at level 4, `features` the names played, `later` those not played yet, `expertise` new Expertise skills, `next` the XP for the next level (-1 at 5) |
| `second_wind` | `actor, uses, of` | a Fighter's Second Wind (`uses` left of `of`); a `healed` (`item_id` `second_wind`) follows |
| `second_wind_back` | `actor, uses` | a short rest gave a Second Wind use back |
| `monster_die` | `actor, key, name, pos` | |
| `hero_down` | `actor` | a hero drops to 0 HP |
| `death_save` | `actor, natural, success, damage?` | `damage: true` (natural 0) when the failure came from damage taken at 0 HP (SRD 5.2.1: one failure, two from a critical hit) |
| `stabilized` | `actor` | 3 death-save successes, or an ally's Medicine check |
| `hero_die` | `actor` | 3 death-save failures |
| `revived` | `actor` | back to 1+ HP |
| `healed` | `actor, by, item, item_id, amount, rolled, hp, dice?, rolls?, con?, hit_dice?` | `actor` regains `amount` HP (the roll was `rolled`, capped at max HP) from a consumable `by` used, or from Hit Point Dice on a short rest (`item_id` `hit_dice`, `by` the hero who called the rest; `dice` spent, their `rolls`, the `con` modifier added to each, `hit_dice` left); a hero at 0 HP gets `revived` first. Sound: `healed_<item_id>`, else `healed` |
| `short_rest` | `actor` | the party takes a short rest that `actor` called; a `healed` per hero who spends Hit Point Dice follows. Sound: `short_rest` |
| `check_success` / `check_fail` | `actor, ability, skill?, target?, modifier?, proficient?, proficiency?, mode?, natural?, rolls?, dc?, total?` | an ability or skill check (GM-requested, or Medicine); roll details are included; `mode` is "normal", "advantage" or "disadvantage" (the situation's and the `d20` hook's sources together) |
| `pickup` | `actor, item, pos, key?` | `item` is the real name (a potion stays "a potion of healing"); show it with `GameState.item_display_name()`; 0.11.0: `key` the item's key (`gold` for coins), and an `item_picked_up` (or a `gold`) comes with it: loot (T4) lies as T2's floor items, so a pickup of loot is heard there |
| `item_gained` | `actor, key, n, from` | 0.11.0 T2 (`Inventory`): `actor` gained `n` of `key`; `from` "floor", "peddler" (T3), "gm" (T5), "rolled" never (a new hero's rolled items are part of the hero), or the hero id who gave it |
| `item_lost` | `actor, key, n, to` | `actor` no longer carries `n` of `key`: given (`to` a hero id) or put down (`to` "floor") |
| `item_used` | `actor, key, n, left, target?, spell?, charges?, gone?, at?, failed?, breaths?, slot?, ends?` | an item was used: a potion drunk or given (`target`), a scroll read (`spell`; `failed`: an Arcana check lost it), a wand or circlet cast (`charges` left; `gone`: it crumbled), a flask thrown (`at`, `target`), +1 Ammunition shot; `left` how many the hero still carries |
| `equipped` | `actor, key, slot, was, ac, attack_bonus, worn?, destroyed?` | `key` is now in `slot` (main_hand, armor, shield, ranged) in place of `was`; `key` "" when the slot was emptied; the hero's new AC and attack bonus. 0.12.0: a Rust Monster's Antennae wore the gear down (`worn`: its penalty now; `destroyed` true: it crumbled, `key` "") |
| `attuned` | `actor, key, on, pending` | `pending: true`: chosen, learned on the next short rest; `pending: false, on: true`: attuned (the short rest); `on: false`: ended |
| `gold` | `actor, cp, from, to?, by?` | `actor`'s coins changed by `cp` copper (negative: spent or given); `from` "floor", "give" (the shop's track adds "shop") |
| `item_dropped` | `actor, key, n, pos` | put down on `pos` (a floor item) |
| `item_picked_up` | `actor, key, n, pos, item` | taken from the floor (walked onto, or the pick_up intent) |
| `item_effect` | `actor, effect, ...` | what an item did that the view may draw: `throw` (`key, from, to, cells`), `spread` (caltrops, ball bearings: `key, cells, pos`), `hazard` (a creature stepped on them: `key, pos`), `bolt` (the Javelin of Lightning: `cells, from, to`), `dust` (`cells, from`), `burning` (`damage`: Alchemist's Fire at the start of its turn) |
| `item_charges` | `actor, key, charges` | a long rest gave charges back (a wand's 1d6 + 1, a once-a-dawn item) |
| `secret_revealed` | `actor, index, text, known, of` | the GM revealed one of the world's secrets (`reveal_secret`); `known` of `of` are known now |
| `remembered` | `actor, kind, name` | the GM noted a person, promise or place in the world memory (`remember`; kind `npc`, `quest` or `place`); nothing on screen yet (a journal later) |
| `threat` | `clock, of, why, portent, text` | the threat clock (worlds only) filled a step (`why`: doors, a long fight, a natural 1); on a portent step `portent` is the index of the world's portent and `text` its words, else -1 and "" |
| `party_fallen` | | no hero is conscious |
| `lair_woke` | `actor, name, key` | 0.10.0 T1: the dread creature (`actor`, `key` its stat block) first saw the party; its words (the world's `lair.words`) are in the log as a GM line |
| `lair_felled` | `actor, key, name, pos` | the dread creature fell (after its `monster_die`); `GameState.run_state.felled` |
| `delve_won` | `name, key` | the dread creature has fallen and no fight goes on: the delve is won, `game_over` with `run_state.won` (a `delve_over` follows) |
| `delve_over` | `won, world, world_name, seed, run_length, levels_total, level, lair, heroes, stats, closing, hoard` | (0.11.0 T4: `hoard` the lair's finds, `Loot.hoard_facts()`: [{name, key, n, rarity, taken} or {name, gold_cp, rarity, taken}], [] when the lair was never opened; the end screen lists it) | a run with a goal ended (a win, or `party_fallen` first): `heroes` [{id, name, class, species, level, alive, standing, title, earned}] (`earned` the lair's title for those who lived through a win), `stats` RunStats' numbers counted from every event since `reset` (scripts/core/run_stats.gd: rooms, levels, fights, rounds, felled by kind, dealt / taken / crits / ones / downs / potions / spells per hero, revives [[by, whom]], the threat clock and its portents, secrets, the fallen), `closing` the world's offline closing paragraph. The end screen shows it on every peer; the GM's `delve_over` turn gets the facts |
| `delve_closing` | `text, won` | the GM's answer to the `delve_over` turn (`GameState.apply_gm_response()`): the closing paragraph the end screen shows in place of `closing` (the offline storyteller's idle turn, ending with its hint, is ignored) |
| `haven` | `actor, room, name` | in a run with a goal, a door opened onto a haven (the world's `havens.kinds`): a long rest is safest there; the world's warm line is in the log |
| `condition_on` | `actor, condition, source, until` | `actor` (hero or creature) now has `condition` (an id in `data/rules/conditions.json`) from `source` (an actor id, "dying" for a hero at 0 HP, "debug", ""); `until` the duration's kind (`Conditions.UNTIL`). Only when it didn't have it already (a second source adds no event) |
| `condition_off` | `actor, condition, source, stood?` | `actor` no longer has `condition` (its last entry ended: a duration, a save, a fight's end, the source gone, healing for Unconscious); `stood: true` when a Prone creature got up (half its Speed in a fight) |
| `condition_save` | `actor, condition, ability, dc, natural, modifier, total, success, mode?, rolls?, auto_fail?` | at the end of its turn a creature saves against a condition whose duration has a save; a success ends it (`condition_off` follows); `mode`, `rolls`, `auto_fail` as for `save` |
| `condition_immune` | `actor, condition, source` | a condition was refused: the creature's stat block is immune to it (a Skeleton can't be Poisoned) |
| `spell_cast` | `actor, spell, name, level, slot, slots, targets, from, point?, cells?, recast?` | a hero cast a spell (0.8.0, `Spellcasting.cast()`): `level` is the level it was cast at, `slot` the slot spent (0 for a cantrip), `slots` the slots left per level, `cells` the area's squares, `recast` a Spiritual Weapon moved again. The spell's own events follow (`ranged_attack` with `spell: true`, `save`, `spell_hit`, `healed`, `spell_effect`, ...). |
| `spell_hit` | `attacker, target, from, to, damage, with, damage_type, adjust?` | a spell that hits without a roll struck `target` (each Magic Missile dart) |
| `spell_effect` | `actor, spell, by, on` | an effect of a hero's (`by`) spell started (`on: true`) or ended on `actor`: Bless, Shield of Faith, Mage Armor, Guiding Bolt's mark, Hold Person, Sleep, Web ... A condition it gives has its own `condition_on` / `condition_off` (T1) |
| `concentration` | `actor, spell, on, why?` | a hero began (`on: true`) or lost Concentration on `spell` (`why`: "falls", "casts another", "fails a save", "lets go", "rests") |
| `concentration_save` | `actor, spell, dc, natural, modifier, total, success, damage, mode?, rolls?` | a concentrating hero took `damage` and saved with Constitution against DC max(10, half the damage, round down) (*Rules Glossary, Concentration*); on a failure `concentration` (`on: false`) follows |
| `teleported` | `actor, from, to, with` | Misty Step: the hero is at `to` with no steps between (the Presenter jumps the token) |
| `spirit_weapon` | `actor, from, to` | a Spiritual Weapon moved; it lives in the caster's `concentration.weapon` |
| `prepared` | `actor, spells` | a hero changed its prepared spells (`prepare`, out of a fight and only after a long rest, except a Wizard's first choice) |
| `arcane_recovery` | `actor, levels, slots` | a Wizard's Arcane Recovery on a short rest gave back the slots in `levels` |
| `long_rest` | `actor, interrupted, roll` | the party tried a long rest (`long_rest` intent, once per dungeon level): `roll` is the d100 against `long_rest.interrupt_chance`; interrupted, creatures come out of the dark and a fight begins (`spawned`, `woke`, `combat_start` follow), else every hero has full HP, Hit Point Dice and slots |
| `inspired` | `actor, by, reason, armed` | a hero gained Heroic Inspiration (`by` `gm`: the GM's `inspire`, `reason` its words; `rest`: Resourceful on a long rest; `dev`: the dev panel); `armed` when it is ready for the next failed d20 roll (`auto_arm`). Sound: `inspired` |
| `parley` | `actor, target, key, attitude, result, by, skill, dc, natural?, total?, gone?` | 0.10.0: a hero urged a group of `key` (`Parley.attempt()`): `attitude` willing, hesitant or unwilling; `result` `talked` (the group in `gone` left the map; an `xp` event per creature came first), `failed` (the Influence check, `natural` and `total` against `dc` with `skill`) or `refused`; `by` `player` (the intent) or `gm` (its `parley`). A failed or refused group wakes (`woke`) and fights |
| `mercy` | `actor, used, of` | 0.10.0: the GM's `mercy` set a dropped hero back up with 1 HP (`revived` came first); `used` of `of` this delve (the difficulty's `mercy`) |
| `inspiration_armed` | `actor, armed` | the owner readied it (`armed` true) or kept it for later (H, intent `arm_inspiration`). Sound: `inspiration_armed` |
| `inspiration_used` | `actor, test, before, natural, success` | a failed d20 Test (`test` `attack`, `save`, `check` or `death_save`) was rolled again: `before` the natural that failed, `natural` the new one, `success` whether it hits or succeeds now; the roll's own event (`attack`, `check_fail` ...) comes after with the new natural. Sound: `inspiration_used` |


**What the view learns from events (0.8.0 T4).** The examine panel keeps what the party has seen,
per kind of creature, from the events alone (view only, like the turn bar's "seen"): an event with
a `trait` field (a trait id, the creature in `actor` or `attacker`) marks that trait seen; an event
with `adjust` (`resisted`, `vulnerable`, `immune`) and `damage_type` marks how the `target` takes
that damage. The creature traits engine (T3) and damage types (T1) emit those fields; `reset`
forgets it all. No new event types.

The 0.8.0 tracks' events `condition_on`, `condition_off`, `spell_cast`, `concentration` (when a
spell is lost: its `when`) and `trait` (the first time) are also voiced by the storyteller: each a
`data/rules/storyteller.json` entry keyed by its type, naming the fields that refine its world
line and its sound ([AI_GAME_MASTER.md](AI_GAME_MASTER.md#the-storytellers-lines)). An event
type with an entry there gets its sound from the table when `AudioDirector.sound_for()` has no
case of its own.

## Adding an event

1. `_emit("<type>", {...})` in `GameState`, right where the state changes. Positions as `Vector2i`.
2. If it should take screen time, add it to `Presenter.DURATIONS` and animate it in `_begin`, `_animate` and `_finish`.
   Give it feedback the player notices (a floater, a ring, a flash: the table above); respect `reduce_motion`.
3. If it should make a sound, map it in `AudioDirector.sound_for()`. If it rolls a die, map it in `DiceRoller.roll_of()`.
4. Add it to the table above. If it moves or removes a token, `_test_event_stream_complete` must still pass.
