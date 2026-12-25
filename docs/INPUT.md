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
| `class_action` (the class feature: a Fighter's Second Wind, a bonus action) | C | left trigger (`joy_axis:left_trigger+`) |
| `disengage` (your action: step away from foes without opportunity attacks this turn) | X | right stick click (`right_stick`) |
| `search` (search the room you stand in for hidden doors and traps, each hero once, your action in a fight; on the stairs: take the party down, and press again within 4 s to lead everyone down when someone is elsewhere: only the host's counts) | E | left stick click (`left_stick`) |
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
when the roll would have Disadvantage). The banner says what, at whom, how far, the odds (to hit
against its AC, or the save DC for Sacred Flame), any Disadvantage and why, and the keys:

- the move keys, the D-pad or Tab (pad X): the next or previous foe, nearest first;
- F again, Enter or Space (pad A): let fly (`{type: "ranged", actor, target}`);
- Esc (pad B): put it away. Other game keys wait until then.

With no foe in reach the mode still opens and says so, so you can see the range. Triggers act
once per pull (`main.gd` `_just()`), not on every motion event.

## Menus

Every screen works with the keyboard or a controller alone: the arrow keys, D-pad or stick move
between buttons (a candle-coloured ring shows where you are), Enter / Space / A press, and
Escape / B goes back (Godot's built-in `ui_*` actions). Each screen puts the focus on its first
button when it opens. In a game nothing takes the focus but the text box, so game keys always
reach the game.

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

## Adding an action

1. Add it to `data/input/bindings.json` with a label and default bindings (keyboard and controller).
2. Handle it in `main.gd` with `event.is_action_pressed("<action>")`, never with a keycode.
   If new players need to learn it, give it a first-run hint in `game/scripts/ui/hints.gd`.
3. Add it to the list in `_test_input_bindings()`.
