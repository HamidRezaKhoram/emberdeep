# Controls and input

Gameplay code never reads keys. It reads **actions** (`move_up`, `end_turn`, …) from Godot's
InputMap, which `InputBindings` (`game/scripts/input/input_bindings.gd`) fills at startup.
So keyboard, controller and remapped controls all work the same way.

## Actions and default bindings

Defaults live in `game/data/input/bindings.json`.

| Action | Keyboard | Controller |
|---|---|---|
| `move_up` / `move_down` / `move_left` / `move_right` | W A S D, arrow keys | D-pad, left stick |
| `end_turn` | Space | A |
| `switch_hero` | Tab | X |
| `use_item` (drink a potion; next to a dying ally, give it to them) | Q | RB (`right_shoulder`) |
| `use_gear` (0.11.0: use or throw an item besides the healing potions: a Spell Scroll, a wand, the Circlet of Blasting, a flask of Alchemist's Fire, caltrops. An aimed one opens the cast mode, below: F or Space uses it, M again picks the next item; one used on yourself, a potion of Giant Strength, goes at once. The action bar's button shows only while the hero carries one; dimmed, its tooltip says the rules' reason; M for "magic", as U reads like V in the key pictures) | M | none of its own: the action bar (`pad_via: bar_next`) |
| `rest` (short rest: spend Hit Point Dice; out of a fight, with no creature near) | Z | LB (`left_shoulder`) |
| `fire` (aim the ranged weapon or cantrip: the targeting mode, below) | F | right trigger (`joy_axis:right_trigger+`) |
| `class_action` (the class feature: a Fighter's Second Wind, a bonus action; a Rogue's Steady Aim from level 3; a Cleric's Divine Spark from level 2, on the most hurt ally in reach) | C | left trigger (`joy_axis:left_trigger+`) |
| `class_action_2` (the second: a Fighter's Action Surge from level 2; otherwise Dash, the action, or a Rogue's bonus action with Cunning Action) | V | left stick click (`left_stick`) |
| `class_action_3` (the third: a Life Domain Cleric's Preserve Life from level 3. A Cleric's V is Turn Undead from level 2; on a pad, V gives Preserve Life when no Undead are in range and an ally is Bloodied) | T | through `class_action_2` (`pad_via`) |
| `help_action` (in a fight, your action: Help an ally, Advantage on the next attack on the foe you stand by that the most allies are near) | Y | LB (`left_shoulder`, shared with `rest`, only out of a fight, and `spell_level_down`, only while casting) |
| `shove` (in a fight, one attack: knock the creature next to you Prone, or push it 5 ft from the mouse's radial; it saves with Strength or Dexterity) | G | Start (shared with `restart`: only after a wipe) |
| `disengage` (your action, or a Rogue's bonus action with Cunning Action from level 2: step away from foes without opportunity attacks this turn) | X | right stick click (`right_stick`) |
| `sheet` (the character sheet and inventory; also a click on your own hero) | I | right stick up (`joy_axis:right_y-`) |
| `inventory` (0.11.0 T3: the inventory panel, below: what a hero carries, item cards, Equip, Attune, Use, Give to the ally next to you, Drop; also the sheet's Inventory and the bar's pack button. O, beside the sheet's I) | O | none of its own: the action bar (`pad_via: bar_next`) |
| `trade` (0.11.0 T3: trade with the peddler at a stair landing, out of a fight; also the bar's coin button, shown only where the peddler stands. N: the last free letter once M went to `use_gear` (0.11.0 integration); J and U stay unused, as they read like I and V in the key pictures) | N | none of its own: the action bar (`pad_via: bar_next`) |
| `search` (search the room you stand in for hidden doors and traps, each hero once, your action in a fight; on the stairs: take the party down, and press again within 4 s to lead everyone down when someone is elsewhere: only the host's counts) | E | right stick down (`joy_axis:right_y+`) |
| `spell_1` ... `spell_9` (cast spell 1-9 of the spell bar: the cast mode, below; the same key again casts) | 1 ... 9 | none of its own: the spell wheel (`pad_via: spell_menu`) |
| `spell_menu` (the wheel: your spells on a ring, pick one, then aim; after them the actions a pad has no button for: Heroic Inspiration) | B | right stick left (`joy_axis:right_x-`) |
| `spell_level_down` / `spell_level_up` (while casting: a lower or higher spell slot, to upcast) | - / = | LB / RB (shared with `rest` and `help_action` / `use_item`, which never listen while casting: the cast mode takes every key and button; `SHAREABLE`) |
| `examine` (look closer at a creature or hero: the examine panel, below; also a right-click on it) | L | right stick right (`joy_axis:right_x+`) |
| `tooltip_more` (hold: the map tooltip's long size, every number and the rules of its keywords; 0.9.0 T3) | Alt | Y, only while a tooltip shows (else Y is `talk`: the two share it, `InputBindings.SHAREABLE`) |
| `inspiration` (Heroic Inspiration: ready it for your next failed d20 roll, or keep it for later; free, any time; it is ready as soon as it is gained) | H | none of its own: the wheel (`pad_via: spell_menu`; its last entry, "Inspiration") |
| `talk` (open the text box: to the GM on the Story tab, to the table on the Chat tab) | Enter | Y |
| `chat_channel` (0.10.0, only while typing: speak to the game master or to the table, the players only; the GM / Table chip beside the box does it by mouse) | Tab | X (both shared with `switch_hero`, which never listens while the box has the keys: `SHAREABLE`) |
| `ping` (0.10.0: the ping mode, below; also the action bar's flag button, online only) | P | none of its own: the action bar (`pad_via: bar_next`, LB/RB walk to it) |
| `parley` (0.10.0: talk a creature round, SRD Influence; your action in a fight: the one under the mouse, else the nearest that will listen; also the action bar's Talk button. K (talK), since P is the ping and U reads like V in the key pictures) | K | none of its own: the action bar (`pad_via: bar_next`) |
| `cancel` (leave the text box) | Escape | B |
| `pause` (the in-game menu: Resume, Settings, Credits, Leave game) | Escape | Back / View |
| `restart` (new delve after a loss) | R | Start |
| `quick_save` / `quick_load` | F5 / F9 | |
| `save_replay` (for bug reports, see [SAVES.md](SAVES.md)) | F12 | |

Walking while Grappled tries to break free (an Athletics or Acrobatics check, your action), so
escaping needs no key either. Weapon Mastery, Fighting Styles and creature traits work on their
own.

Doors need no key of their own: walk into a locked door to pick or force its lock, and into a door
with a trap you found to make it safe (see [MAP_GENERATION.md](MAP_GENERATION.md#doors)). The help
line under the log names E; it no longer repeats Escape (the menu), to keep its two lines.

Letters are bound by **physical position**, so WASD stays where it is on AZERTY or Dvorak keyboards.

## Targeting mode

F (right trigger) opens it for the hero whose turn it is (or the one you control while
exploring: a first shot wakes the creature and starts the fight). The map tints the squares the
hero can see within reach (brighter within the normal range, dimmer out to the long range), rings
every foe that can be hit, and draws a dashed line of sight and brackets on the chosen one (orange
when the roll would have Disadvantage). The banner says what, at whom, how far, the odds (the
bonus against its AC and the chance to hit, or for Sacred Flame the save DC and the chance the
target fails), the damage and its range, any Advantage or Disadvantage and why, and the keys;
hovering the chosen foe shows the same numbers. Every chance on screen comes from one function,
`Rules.hit_chance()` (`Rules.fail_chance()` for saves), through `Odds` (`scripts/core/odds.gd`),
with the Advantage, Disadvantage, Halfling Luck and critical range the dice really roll with:

- the move keys, the D-pad or Tab (pad X): the next or previous foe, nearest first;
- F again, Enter or Space (pad A): let fly (`{type: "ranged", actor, target}`);
- Esc (pad B): put it away. Other game keys wait until then.

With no foe in reach the mode still opens and says so, so you can see the range. Triggers act
once per pull (`main.gd` `_just()`), not on every motion event.

A target behind **cover** (0.8.0; SRD 5.2.1 Cover: Half +2 AC, Three-Quarters +5; Total: no
target at all) gets a small shield on its square with its +2 or +5, the banner and the tooltip
say "Half Cover (+2 AC)" or "Half Cover behind a creature", and the hit chance counts it
(`Cover`, a `d20` provider, so the odds and the roll agree). Friends and foes in the way give
Half Cover; walls give Half or Three-Quarters ([DATA.md](DATA.md#combat-choices), the corner test).

## Casting: the spell bar, the spell wheel and the cast mode

A hero with spells has the **spell bar** along the bottom of the map area (0.8.0 T4; the spell
UI contract in [ARCHITECTURE.md](ARCHITECTURE.md#spell-ui-contract)): one slot per spell, cantrips
first, each with its key's picture (1-9), its level (C for a cantrip) and its name; a dimmed,
slashed slot can't be cast now (its tooltip says why: no slot left, the action used, not your
turn). Under the slots, the spell slots left as pips per level, and what the hero concentrates on.
Hovering a slot shows its numbers (level, range, area, the save and DC or the attack bonus, the
damage with its range, Concentration, what upcasting adds) and a tiny picture of its area.

- **Keys:** 1-9 opens the cast mode on that spell. **Pad:** right stick left opens the **spell
  wheel**: the left stick points at a spell (or the D-pad steps round), A (or the right trigger)
  picks it, B closes the wheel; the middle shows the pointed spell's numbers and its area.
  **Mouse:** a click on a slot.
- **The cast mode** shows the spell's area on the map exactly as the rules will use it
  (`Rules.area()`: the preview and the rules call the same function): filled squares inside one
  outline, foes inside bracketed, friends inside (you too) hatched with a "!" over them. The banner
  says the spell, the slot level, the save DC or attack bonus, the damage, how many foes are
  inside, each foe's chance to fail its save (or be hit) and the expected damage, with any cover.
  - the move keys (D-pad, left stick): a spell at a point moves its point a square (never out of
    range); a Cone, Cube or Line from you turns 45 degrees towards the key; a spell at creatures
    steps through the foes in range and sight (the heroes, for a spell meant for allies);
  - Tab (pad X): the next foe (the point or the aim jumps to it);
  - - and = (pad LB, RB): a lower or higher slot (upcast; the numbers update);
  - F, Space or Enter (pad A, right trigger), or a click: cast. When friends are inside, the first
    press asks ("It hits you, Mara too! F again: cast anyway") and the second casts. A spell for
    several creatures (Magic Missile's darts) adds each pick (numbered on the map); its key again
    casts with the picks so far;
  - Esc (pad B), or a right-click: put it away. Other game keys wait until then; the first-run hint
    steps aside while you aim.
  The cast mode sends one intent: `{type: "cast", actor, spell, level, target? | targets? | point?}`.

## Pings and spectating (0.10.0 T3)

**Pings** point something out to everyone at the table (`scripts/view/pings.gd`, carried by
`Chatter`, [NETWORKING.md](NETWORKING.md)). P, or (online) the action bar's flag button (on a pad: LB/RB to
it, then A), opens the **ping mode**: a square cursor under the mouse (or on your hero, on a pad)
with the kind the square suggests: a creature you see "This foe", a closed door or the stairs
"Open here", your own hero "Help me", anything else "Go here"; "Careful" is one Tab away.

- the move keys (D-pad, stick) or the mouse: the square;
- Tab (pad X) or 1-5: another kind;
- P, Space, Enter (pad A) or a left click: ping; Esc (pad B) or a right click: put it away.
  Other game keys wait until then. A square the party hasn't seen can't be pinged.

Every peer sees a pin over the square in the pinger's hero colour, the kind's picture and, under
it, the kind and the name in words (colour is never the only cue), with a short sound
(`ping_<kind>`), for 5 seconds; one off the map area shows as an arrow at its edge. The host lets
through 3 pings per 5 seconds per player. Pings are free, any time, and change nothing in the game.

**Spectating:** when every hero of yours is down or dead and someone else's still stands, the
camera follows a living hero and the banner says whom ("Your heroes are down. Watching Ann");
`switch_hero` (Tab, pad X; the bar's button reads "Watch the next hero") watches the next. The turn
bar, the story page, chat and pings go on; moves, attacks and the other actions are not sent (the
bar's buttons say why: "Mara is down"). It ends when a hero of yours stands again.

## Examine

Right-click a creature or a hero, or press L (pad: right stick right) for the one you aim at, else
the nearest in sight: the **examine panel** opens at the top left of the map area. It is free (no
action) and sends nothing. A creature shows what the party knows: its name in the world's words,
how hurt it looks, its AC, its conditions with a one-line rule each, the tricks the party has seen
it use (its traits), the damage it was seen to shrug off or take double, how many tricks are still
unknown, and your hero's odds against it. A hero shows a summary (class, level, HP, AC, conditions,
Concentration, spell slots, spells, Hit Point Dice, potions). The move keys step to the next one;
Esc, L again or a right-click elsewhere closes it.

## Tooltips in two sizes, keywords and intents (0.9.0 T3)

Hovering a square shows the **short tooltip**: the name and its state (Bloodied, its
conditions), a foe's next turn in a fight ("Next: Strikes Mara"), and what a click does with the
number that matters first ("Click: attack · 55 % to hit · 4-11"). **Hold Alt** (pad Y while a
tooltip shows) for the **long tooltip**: every line (its attack's odds against you, every
Advantage and Disadvantage and why, a free swing's warning), its next turn and what could change
it (a save it still has to make, an opportunity attack on its way), and a "Rules:" part with the
rule of every game word in it. Game words (every condition, Bloodied, Advantage, Disadvantage,
Cover, Concentration, Opportunity Attack, Reaction, Bonus Action, Saving Throw, Heroic
Inspiration...) are **keywords**: coloured and underlined in both sizes; their rules come from
`data/rules/conditions.json` and `data/rules/glossary.json` (`Keywords`).

In a fight each foe the party sees wears an **intent icon** over its token: what it will do on its
turn (a sword: strike; two swords: Multiattack; a sword and a drop: a blow with a rider; a bow:
shoot; an arc and an arrow: slip away and shoot; chevrons: close in; an arrow away: flee; a
barred ring: can't act; a web: tear free; an eye: look for a way to you), with the badge of the
hero it means. It is the creature AI's own choice (`IntentPreview`), so it says what will happen
unless the board changes first (a hero moves, a creature before it acts) or a roll in its turn
does (an opportunity attack fells it). The icons hide while that creature's turn plays.

## Status icons

A creature's or hero's conditions (and Concentration) show as small badges: along the top of its
token on the map, under its chip on the turn bar, on its party row (and in words on the row's
second line), and in the examine panel; the tooltips name each with a one-line rule and how long
it lasts. Each badge is the condition's picture (`art/ui/status/<id>.png`) or, without one, a dark
disc ringed in the condition's colour with its letter (Palette's second cue: the letter and the
name in words).

## Mouse

The mouse plays the same game as the keys: everything it does is one of the intents above,
sent for the hero you act as now (hot-seat: whoever's turn it is; online: only ever your own
hero; the host checks again). `game/scripts/input/mouse_controller.gd` (`MouseController`)
holds the logic; `main.gd` feeds it the pointer and the frame times.

| Mouse | Does |
|---|---|
| hover a square | dots show the path there (warm: walkable now; dim red: past this turn's moves), and a tooltip says what stands there (a door: closed, locked and how this hero gets through, a found trap by name, a found secret door; the stairs) and what a click would do |
| hover a creature or hero | its name in this world's words, a creature's state in words (unhurt, wounded, Bloodied: half its HP or fewer; awake or asleep), a hero's HP and condition; in a fight, the creature's chance to hit your hero and its damage |
| hover a foe you can strike or aim at | the click line adds your chance to hit, the damage and its range (with Sneak Attack's dice when they would apply), and any Advantage or Disadvantage with its reasons; a farther foe: the blow you'd strike once next to it |
| left-click a square | walk there, one `move` per step on the game's clock (the held-move interval, Settings > Controls). In a fight, as far as your moves go |
| left-click a closed door | walk there and open it (a secret door someone found too) |
| left-click a locked door | walk there and work the lock: pick it with Thieves' Tools or force it (loud); in a fight, your action |
| left-click a door with a trap you found | walk there and make it safe (the tooltip warns when a failed try springs it) |
| left-click the stairs down | walk onto them (E or right stick down there takes the party down) |
| left-click a foe next to you | attack it (a `move` into it) |
| left-click a foe in reach of your bow or cantrip | open the targeting mode on it; click it again to let fly (`ranged`), anywhere else to put it away |
| left-click a farther foe or dying ally | walk next to them |
| left-click a dying ally next to you | steady them (a Medicine check, a `move` into them) |
| left-click your own hero | the character sheet |
| right-click, Esc or any key | stop a walk (Esc only stops it; it opens the menu when nothing is walking) |
| wheel | zoom the map in and out (0.75x to 4x; a game starts at the window's default, 2x at 1280x720, so a room fills the map; the camera keeps following your hero, so there is no edge scrolling) |
| hover a chip on the turn bar | lights that creature on the map (its name and state in the chip's tooltip) |
| click a chip on the turn bar | centres the view on that creature for a moment |

What the preview may know: only squares the party has explored, of the kinds anyone can plainly
walk on (floor, open doors, the stairs; a closed, locked, trapped or found secret door only as the
goal, never a way through; a hidden secret door is wall on the map, so the preview never finds
it), and only creatures the map shows.
So a path never runs through unexplored dark, never finds a hidden way and never bends round a
creature you can't see. It is read from one flood from the hero (`PATH_BUDGET` squares, made once
per state change), so hovering a new square costs about 0.03 ms (`scripts/bench.sh`).

A walk stops when anything that matters changes: a door opens (anyone's), a creature wakes, a
fight starts or the turn passes, the hero is hurt, or a step does not land (refused by the host,
or no answer within `STEP_TIMEOUT` on a client, which waits for each step to come back before
sending the next). It also stops before stepping onto a creature it didn't plan for. In a fight
the tooltip warns when a path leaves a foe's reach (an opportunity attack; Disengage first).

Every HUD block (where you are, the turn bar, the banner, the party frames, the action bar and its
pips, the story page or its tab, the hint callout), the character sheet and every menu stop the mouse
(`MOUSE_FILTER_STOP`), and anything a control merely passes on (the wheel over the story) is dropped
when a control is under the pointer, so clicks on panels never move a hero
(`tests/test_mouse.gd`). Settings > Controls > "Click to move" (`[controls] click_to_move`,
default on) turns off walking by click; clicks on creatures and heroes still act.

## Character sheet

I (pad: right stick up), or a click on your own hero, opens the acting hero's sheet over the game (which goes
on underneath): class, species, background and level; abilities with modifiers; Armor Class, HP,
Hit Point Dice, speed, initiative and XP toward the next level; each attack with its odds and damage (melee, and the ranged
weapon or cantrip); features (Sneak Attack, Second Wind uses, Luck, feats; the level features the hero has, with uses
left: Action Surge, Improved Critical, Extra Attack, Cunning Action, Steady Aim, Uncanny Dodge,
Divine Spark's Channel Divinity, Scholar, Potent Cantrip; Thieves' Tools for a Rogue or a Criminal); every skill with its
bonus, trained and expert ones marked; and what the hero carries, in this world's words, with a
Use button on potions (the `use_item` intent; "Give to …" when a dying ally stands next to you).
A disabled Use says why (not your turn, bonus action used, not hurt). ‹ Hero / Hero › show the
rest of the party (Use only for your own heroes). The arrow keys or D-pad move between the
buttons, Enter / A presses, Esc / B or I again closes. The numbers come from `CharSheet.model()`,
which reads the hero and `Character` / `Rules`; a test checks them for every class.

A caster's sheet also has a **Spells** card (0.8.0 T2): the spell attack bonus and save DC, the
slots left per level, Concentration, and every cantrip and prepared spell with its level, range
and what it does (`Spellcasting.describe()`). Under it, **Long rest** (the `long_rest` intent,
once per level of the deep, the party at the landing or by the stairs down, out of a fight); a
disabled button says why. Until T4's spell bar lands, **G** (a debug key, [DEBUG.md](DEBUG.md#keys))
opens the aim with the acting hero's spells: G again picks the next spell, the move keys or Tab
the target, F, Enter or Space casts (`{type: "cast", actor, spell, level, target | targets | point}`).

## Menus

Every screen works with the keyboard or a controller alone: the arrow keys, D-pad or stick move
between buttons (a candle-coloured ring shows where you are), Enter / Space / A press, and
Escape / B goes back (Godot's built-in `ui_*` actions; `InputBindings` adds pad A to `ui_accept`
and pad B to `ui_cancel`, which Godot leaves to keys only). The `ui_*` actions are never rebound,
so a pad can always reach Settings and put a broken binding right. Each screen puts the focus on its first
button when it opens. In a game nothing takes the focus but the text box, so game keys always
reach the game.

The hero creator (hero card > Customize...) is the same: arrows move between the method, the
six scores, the increase, the skill checkboxes and pickers, the kit and the buttons; Enter / A
opens a list (arrows and Enter pick a score or a skill; scores you can't afford are greyed out)
or ticks a checkbox; Escape / B closes an open list first, then leaves the creator without
keeping the edits (back to the hero card, not the title). Done keeps them.

## Rebinding

Settings > Controls > **Change controls…** opens the rebinding screen (`game/scripts/ui/rebind_screen.gd`):
every action of `bindings.json` (debug keys aside: they give way to any game action you bind to
the same input, see [DEBUG.md](DEBUG.md#keys)) with two keyboard
slots and two controller slots, each showing its button's picture.

| Do | Keyboard | Pad | Mouse |
|---|---|---|---|
| change a slot | Enter, then the new key | A, then the new button, stick push or trigger pull | click, then the key or button |
| cancel while listening | Esc (or any pad button on a keyboard slot) | hold any button for a second; or wait 8 s | a click |
| clear a slot | Backspace while listening, or Delete on it | Y on it | right-click it |
| reset a row | its Reset button | X on any of its slots | its Reset button |
| reset everything | Reset all (asks first) | the same | the same |
| leave | Esc | B | Back |

Keys are heard on the press; pad buttons on the release (so holding one can cancel); sticks and
triggers once they come back to rest (so the push doesn't also move the focus). Letters are
captured by position, like the defaults (WASD stays where it is on AZERTY).

**Conflicts.** A key or button another action already uses is named ("Tab already does Switch
hero. Use it for End turn?") with three choices: **Swap them** (the other action gets this slot's
old binding), **Clear it there** (the other action loses it), **Cancel**. Leave text box and the
menu may share Esc; rest, Help and a lower spell slot may share LB, a potion and a higher slot RB
(rest only out of a fight, Help only in one, the slots only while casting, when the cast mode
takes every button); a new delve and Shove may share Start: they never listen at the same time
(`InputBindings.SHAREABLE`, `InputBindings.shareable()`). An action with `pad_via` in
`bindings.json` has no pad button of its own: the pad reaches it through another action's button
(Preserve Life through the second class feature; the spell keys 1-9 and Heroic Inspiration through
the wheel), so the controller test doesn't count it as unbound. The pad is full, so the wheel is
where a rarely used action goes: `SpellView.wheel_actions()` lists them after the spells. Debug keys
aren't conflicts.

Every change goes into `settings.cfg` at once, in the `[input]` format below, and only for actions
that differ from the defaults; a reset removes the line. The InputMap is rebuilt at once, so the
change works in a game that is running. The model is `InputBindings.assign()`, `reset()`,
`conflict()` and `event_to_binding()`; `tests/test_controls.gd` drives both the model and the
screen (by pad events alone, by keys and clicks, at every window size and UI scale).

### settings.cfg

The screen writes, and you may also edit, the `[input]` section of `settings.cfg` (macOS:
`~/Library/Application Support/Godot/app_userdata/Emberdeep/`, Linux:
`~/.local/share/godot/app_userdata/Emberdeep/`). Each line replaces all bindings of one action;
an empty line leaves the action unbound:

```ini
[input]
end_turn="key:Enter, joy_button:start"
move_up="key:I, key:Up, joy_button:dpad_up, joy_axis:left_y-"
rest=""
```

| Format | Examples |
|---|---|
| `key:<name>` | `key:W`, `key:Space`, `key:Enter`, `key:Kp Enter`, `key:F5` (Godot key names) |
| `joy_button:<name or number>` | `a b x y back start left_shoulder right_shoulder left_stick right_stick dpad_up dpad_down dpad_left dpad_right`, or `0`–`20` |
| `joy_axis:<axis><+ or ->` | `left_x+`, `left_y-`, `right_x-`, `left_trigger+`, `right_trigger+` |

A binding that can't be read is skipped with a warning; the action's other bindings still work.

## Button pictures

Hints, the action bar, the turn banner, the aiming banner and the rebinding screen show the
button to press as a picture of the device you used last: any key or click switches to the
keyboard's pictures, any pad button or a full stick push to the pad's (`Glyphs`,
`game/scripts/ui/glyphs.gd`). The pad's family comes from its name (`Input.get_joy_name()`):

| Family | Bottom / right / left / top face button | Shoulders, triggers | Back, Start |
|---|---|---|---|
| Xbox (and any pad it doesn't know) | A / B / X / Y | LB RB, LT RT | View, Menu |
| PlayStation (DualShock, DualSense) | Cross / Circle / Square / Triangle | L1 R1, L2 R2 | Create, Options |
| Nintendo Switch (Pro, Joy-Con) | B / A / Y / X (Godot's buttons go by position) | L R, ZL ZR | −, + |
| Steam Deck | A / B / X / Y | L1 R1, L2 R2 | View, Menu |

Settings > Controls > **Button pictures** (`[controls] glyphs=auto|xbox|playstation|switch|steamdeck`)
names the family when the pad's name misleads (Steam Input shows most pads as Xbox). Words follow
the device too: on a pad, "Done for this round? Cross ends your turn".

## The action bar

0.9.0 T2 replaced the help line with the **action bar** at the bottom of the map (`ActionBar`,
`game/scripts/ui/hud/action_bar.gd`): one icon button for every play action in `bindings.json`,
each with its key's or pad button's picture in a corner, in three groups (attack and the spells;
the turn's other actions: potion, class features, Disengage, Help, Shove, search, rest,
inspiration; looking: examine, the sheet, the next hero, talk) and **End turn** set apart. A hero's
spells are slots of the same bar (1-9). Fight-only buttons hide while exploring and the rest
button hides in a fight. A button that can't be used now is dimmed, and its tooltip says why in
the rules' own words ("Not now: bonus action already used"). Under the bar, pips show what's left
this turn: action, bonus action, reaction, movement squares, spell slots by level.

A click or the key presses a button. On a pad, **LB / RB** (`bar_prev` / `bar_next`) walk the
focus along the bar (a callout over the button names it and what it does), **A** (End turn's
button) presses the focused one and **B** lets go of it. Potion, rest and Help have no pad button
of their own (`"pad_via": "bar_next"` in `bindings.json`): the bar is the way to them. The 0.8.0
spell wheel stays on its button. Hints are callouts over the button they teach, one at a time.

Pictures are found by file name: `game/art/ui/glyphs/<family>/<name>.png` (`keyboard/key_space.png`,
`xbox/a.png`, `playstation/lt.png`, `switch/dpad_up.png`, `steamdeck/lstick_click.png`; the full
list: `python3 -I scripts/fetch-glyphs.py --list`). `scripts/fetch-glyphs.py` copies just these
from Kenney's Input Prompts (CC0, [ASSETS.md](ASSETS.md#button-pictures)). Until then, or for any
file that's missing, the game draws its own: key caps, round face buttons (the PlayStation's
shapes), shoulder pills, a D-pad and sticks, in a small pixel font, at whole multiples of their
pixels so they stay crisp. Where no picture can be made, the button's name shows in bold.

Code writes `{{action}}` in text (`Glyphs.tag("end_turn")`): `Glyphs.rich()` turns tags into
pictures for a RichTextLabel, `Glyphs.plain()` into words (`{{move}}` is W A S D, or the D-pad
and stick). `Hints.template(id)` holds each hint with its tags; `Hints.text(id)` reads it in words.

## Colours

Colour never carries a meaning alone. The six hero colours and the game's states come from one
place, `Palette` (`game/scripts/ui/palette.gd`), built on the Okabe-Ito set, and each has a second
cue:

| Meaning | Colour | Second cue |
|---|---|---|
| a hero | sky blue, bluish green, reddish purple, yellow, blue, vermillion | the player number badge (1-6) on the token and the party row |
| friend / foe | sky blue / vermillion | the acting hero's ring is round, a foe's is square; foes in reach of a shot get a square |
| damage / healing | lightened vermillion / bluish green | a bare number / "+N" |
| a save made / failed | sky blue / vermillion | "save 14" / "failed 7" |
| path within your moves / past them | orange / dark vermillion | filled dots / small hollow dots |
| a clear shot / with Disadvantage | yellow / reddish purple | dashed line and brackets / dotted line and a hatched square, and the banner says why |
| HP | vermillion | the bar's length and "HP n/m" |

Settings > Display > **Colours** (`[ui] colours=default|deuteranopia|protanopia|tritanopia`)
picks a hero set tuned for one kind of colour vision (the same hues, their lightness spread
further for it). `tests/test_controls.gd` simulates protanopia, deuteranopia and tritanopia
(Machado, Oliveira and Fernandes 2009, severity 1) and checks every pair of hero colours, in every
set, and every pair of states stays at least 10 apart in CIEDE2000 (checked against Sharma's
published test pairs), and every hero colour 20 from the floor.

## Movement feel

- A move happens **on the key press itself**, not on the next frame.
- Holding a direction repeats on the game's clock, not the operating system's key repeat, so it
  feels the same everywhere and works on controllers. A frame hitch never fires a burst of moves.
- Tune it under Settings > Controls, or in `settings.cfg`:

```ini
[controls]
move_repeat_delay=0.22      ; seconds before a held move repeats
move_repeat_interval=0.11   ; seconds between repeats
```

## The fight on screen

- **Turn bar** (top of the map, in a fight): every creature in initiative order, left to right,
  foes once the party has seen them, with the round number. The one acting is lit and says "now"
  ("you" in hot-seat when it is a hero at this keyboard), the next hero to act says "next", a
  Bloodied foe has a crack across its token, the down and the dead are crossed out; heroes have
  round tokens and foes square ones (the shape is a second cue beside colour). While a creature's
  turn plays back, its chip is the one lit. Each chip keeps an empty slot for status icons (0.8).
- **Bloodied** (SRD 5.2.1: half its Hit Points or fewer): a cracked red ring on the creature's
  token, the word in its tooltip and on its chip. A hero's party row says "low!" and its bar
  pulses below a third of their HP (steady with reduce motion).
- **The dice roller** shows the full sum against the target, `14 + 5 = 19 vs AC 15 hit` (a
  save's `vs DC`), and under it why: the bonus's parts (`+3 Str, +2 prof`), Advantage or
  Disadvantage and their reasons, Halfling Luck, a natural 20 or 1. On a short window at a big UI
  scale it shrinks to stay below the turn bar (never under 9 px text), and the first-run hint
  steps aside while a roll shows if there is still no room.
- **The camera** follows turns in a fight (Settings > Display > "Follow turns", `[ui]
  follow_turns`, default on): it eases just far enough to keep the creature whose turn is playing
  in the middle of the map area, then comes back to the hero whose turn it is (with reduce motion
  it cuts instead of easing). While you aim, it stays on your hero. A new delve or level cuts to
  the hero instead of flying across the map.
- **Enemy turns** (Settings > Controls > "Enemy turns", `[controls] enemy_speed`): `normal`,
  `fast` (three times quicker) or `instant` (creatures' moves land at once; sounds and dice still
  play). Any key, click or button while a creature's turn plays lands it at once, and the press
  still does its job. Heroes' moves always play at normal speed.
- **Ask before a risky move** (Settings > Controls, `[controls] confirm_risky`, default on): a
  move key, a click-to-move walk or End turn asks once, over the map, before it gives a foe a free
  swing (an opportunity attack: leaving a seen, awake foe's reach without Disengaging), walks away
  from a dying friend nobody else stands beside, or ends a turn with moves and the action unused.
  The same key or click again within 4 seconds (or **Go anyway**) goes; Esc, a right click or
  **Stay** stays; **Don't ask again** turns it off (and saves that). The bots never ask. Known
  traps aren't on the list: traps sit on doors, paths never cross a closed door, and walking into
  a found trap is a try at making it safe, which the tooltip names first.

```ini
[ui]
follow_turns=true        ; in a fight the view eases to whoever acts
[controls]
enemy_speed="normal"     ; normal | fast | instant
confirm_risky=true       ; ask once before a risky move or a wasted turn
```

## Text and HUD size, reduce motion

Settings > Display and hints > "Text and HUD size" changes it live (0.75 to 2.0), and "Reduce motion"
turns the motion below off and on, also live. In `settings.cfg`:

```ini
[ui]
scale=1.25           ; 0.75 to 2.0: text size and HUD width (e.g. 1.25 on a Steam Deck)
reduce_motion=true   ; default false: no camera shake or token nudges, dice show their number
                     ; without tumbling, torches don't flicker, narration appears whole
```

Any key, click or button press also lands a tumbling die and shows narration that is being
typed out, at once; the press still does its job (moves, talks, ends the turn).

No text in the HUD is under 12 px at 1280x800 and UI scale 1.0, nor under 9 px at 0.75 (the Steam
Deck's criteria): `tests/test_readability.gd` walks every Control and checks.

## Adding an action

1. Add it to `data/input/bindings.json` with a label and default bindings (keyboard and controller).
   The pad is full: a pad input may be shared only with an action that never listens at the same
   time (`InputBindings.SHAREABLE`), and an action a pad reaches another way says so (`pad_via`).
2. Handle it in `main.gd` with `event.is_action_pressed("<action>")`, never with a keycode.
   If new players need to learn it, give it a first-run hint in `game/scripts/ui/hints.gd`.
3. Add it to the list in `_test_input_bindings()`. It shows on the rebinding screen by itself.
   A play action gets a button on the action bar: put it in one of `ActionBar.GROUPS`, give it an
   icon (`scripts/make-action-icons.py`) and, in `ActionBar.entry()`, the rules' reason it can't
   be used now; or list it in `ActionBar.NOT_ON_BAR` with why (`tests/test_hud.gd` checks that
   every action is one or the other).
4. If the mouse should do it too, give `MouseController.plan()` a kind for it and `main.gd`
   `_map_click()` a branch; keep the intent the same as the key's.

## The inventory and the peddler (0.11.0 T3)

`InventoryPanel` (O, the sheet's Inventory, the bar's pack) and `ShopScreen` (N, the bar's coin
button where the peddler stands, the inventory's Trade) work like the 0.9.0 screens: the arrow
keys / D-pad move the focus between the rows and the buttons (the inventory's card follows the
row in focus; right goes to its buttons), Enter / A presses, LB / RB or PgUp / PgDn step to the
previous or next hero, Esc / B or the screen's own key closes, a click beside the panel closes it.
A dimmed button keeps the focus, so a pad player reads why in the line under the buttons (the
mouse in its tooltip). While either is open the game's keys wait.
