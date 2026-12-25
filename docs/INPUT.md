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
| `rest` (short rest: spend Hit Point Dice; out of a fight, with no creature near) | Z | LB (`left_shoulder`) |
| `fire` (aim the ranged weapon or cantrip: the targeting mode, below) | F | right trigger (`joy_axis:right_trigger+`) |
| `class_action` (the class feature: a Fighter's Second Wind, a bonus action; a Rogue's Steady Aim from level 3; a Cleric's Divine Spark from level 2, on the most hurt ally in reach) | C | left trigger (`joy_axis:left_trigger+`) |
| `class_action_2` (the second: a Fighter's Action Surge from level 2; otherwise Dash, the action, or a Rogue's bonus action with Cunning Action) | V | left stick click (`left_stick`) |
| `disengage` (your action, or a Rogue's bonus action with Cunning Action from level 2: step away from foes without opportunity attacks this turn) | X | right stick click (`right_stick`) |
| `sheet` (the character sheet and inventory; also a click on your own hero) | I | right stick up (`joy_axis:right_y-`) |
| `search` (search the room you stand in for hidden doors and traps, each hero once, your action in a fight; on the stairs: take the party down, and press again within 4 s to lead everyone down when someone is elsewhere: only the host's counts) | E | right stick down (`joy_axis:right_y+`) |
| `talk` (open the text box to the GM) | Enter | Y |
| `cancel` (leave the text box) | Escape | B |
| `pause` (the in-game menu: Resume, Settings, Credits, Leave game) | Escape | Back / View |
| `restart` (new delve after a loss) | R | Start |
| `quick_save` / `quick_load` | F5 / F9 | |
| `save_replay` (for bug reports, see [SAVES.md](SAVES.md)) | F12 | |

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

The HUD's side panel, the banner, the hint box, the character sheet and every menu stop the mouse
(`MOUSE_FILTER_STOP`), and anything a control merely passes on (the wheel over the log) is dropped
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

## Menus

Every screen works with the keyboard or a controller alone: the arrow keys, D-pad or stick move
between buttons (a candle-coloured ring shows where you are), Enter / Space / A press, and
Escape / B goes back (Godot's built-in `ui_*` actions). Each screen puts the focus on its first
button when it opens. In a game nothing takes the focus but the text box, so game keys always
reach the game.

The hero creator (hero card > Customize...) is the same: arrows move between the method, the
six scores, the increase, the skill checkboxes and pickers, the kit and the buttons; Enter / A
opens a list (arrows and Enter pick a score or a skill; scores you can't afford are greyed out)
or ticks a checkbox; Escape / B closes an open list first, then leaves the creator without
keeping the edits (back to the hero card, not the title). Done keeps them.

## Remapping

The Settings screen lists every binding; there is no rebinding screen yet, so changes go in
`settings.cfg` (the Settings screen's "Open the settings folder" button opens its folder).

Add an `[input]` section to `settings.cfg` (macOS: `~/Library/Application Support/Godot/app_userdata/Emberdeep/`,
Linux: `~/.local/share/godot/app_userdata/Emberdeep/`). Each line replaces all bindings of one action:

```ini
[input]
end_turn="key:Enter, joy_button:start"
move_up="key:I, key:Up, joy_button:dpad_up, joy_axis:left_y-"
```

| Format | Examples |
|---|---|
| `key:<name>` | `key:W`, `key:Space`, `key:Enter`, `key:Kp Enter`, `key:F5` (Godot key names) |
| `joy_button:<name or number>` | `a b x y back start left_shoulder right_shoulder left_stick right_stick dpad_up dpad_down dpad_left dpad_right`, or `0`–`20` |
| `joy_axis:<axis><+ or ->` | `left_x+`, `left_y-`, `right_x-`, `left_trigger+`, `right_trigger+` |

A binding that can't be read is skipped with a warning; the action's other bindings still work.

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
2. Handle it in `main.gd` with `event.is_action_pressed("<action>")`, never with a keycode.
   If new players need to learn it, give it a first-run hint in `game/scripts/ui/hints.gd`.
3. Add it to the list in `_test_input_bindings()`.
4. If the mouse should do it too, give `MouseController.plan()` a kind for it and `main.gd`
   `_map_click()` a branch; keep the intent the same as the key's.
