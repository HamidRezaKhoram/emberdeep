# Debug tools

Available in **debug builds only**: running from the editor, `"$GODOT" --path game`, or a
`--export-debug` build. Release exports don't include them, and the rules ignore debug commands
unless `GameState.debug_enabled` is on.

## Keys

| Key | What |
|---|---|
| F1 | Stats overlay: version, FPS, frame time, memory, seed, rooms/tiles/doors, monsters (awake), mode, initiative, events, animation queue, inputs recorded, data errors, state hash |
| F2 | Spawn an awake monster in your room (cycles through the monster list) |
| F3 | Heal the whole party (also revives the dead) |
| F4 | Remove every awake monster, ending the fight |
| F7 | Slow motion (x0.25) for animations, to tune timing |
| F8 | Reload `game/data/`, the key bindings, art and sound without restarting ([ASSETS.md](ASSETS.md)) |
| F12 | Save a replay (works in every build; see [SAVES.md](SAVES.md)) |

## Commands

Type these in the GM text box (Enter):

| Command | What |
|---|---|
| `/spawn <monster> [count]` | e.g. `/spawn skeleton 3`, in your room (keys: `data/srd/monsters.json`) |
| `/heal`, `/clear` | as F3, F4 |
| `/doors` | dresses the doors of your room in every look (locked, a found trap, a found secret door) and puts stairs in it if the level has none: for screenshots (`--ui-shots` takes a `doors` picture). A save made after it won't load (the map no longer rebuilds) |
| `/slowmo`, `/reload` | as F7, F8 |
| `/hash` | print the state hash (compare two runs; host or local game only) and the view hash (the same on every peer of one online game) |
| `/help` | list commands |

## Launch flags

Put these after `--`, e.g. `"$GODOT" --path game -- --play --seed=42 --heroes=2 --overlay`.

| Flag | What |
|---|---|
| `--play` | skip the menu: start a local game at once |
| `--seed=N`, `--heroes=N` | with `--play` |
| `--class=ID`, `--species=ID`, `--background=ID` | pick the menu's hero (ids from `data/rules/heroes.json`; unknown ones fall back), e.g. `--play --class=rogue`; also with `--host` / `--join` |
| `--build=JSON` | add a hand-picked build to that hero (the parts in [DATA.md](DATA.md#character-creation-by-hand), clamped like a friend's hello), e.g. `--build='{"method":"pointbuy","scores":{"str":15,"dex":15,"con":15,"int":8,"wis":8,"cha":8},"equipment":"b"}'`; `scripts/net-test.sh` joins a friend this way |
| `--world=ID` | pick the menu's world: a setting id from `data/settings/` (`hollow_hill`, `merehall`, `saltmill`, `spindlefell`), `random` or `classic`; e.g. `--play --seed=42 --world=saltmill`; also with `--host` and `--smoke` (which otherwise uses Random) |
| `--overlay` | start with the F1 overlay on (handy for performance screenshots) |
| `--ui-shots=DIR [--ui-scale=S]` | debug builds, in a window: open every screen in turn (title, play, host, join, the hero creator top and bottom and the hero card after it, settings top and bottom, credits top and bottom, a 3-hero game with its first hint, a hovered path and its tooltip, the character sheet top and bottom, a fight, a hovered creature, a hovered path past the moves left, the Esc menu and its leave confirm, the title after leaving, a hosted game on `--port` or 24860 and its leave confirm; and for controls and colour: Settings > Display > Colours, Settings > Controls, the rebinding screen, listening for a key, a conflict, the screen with Xbox pictures, the game as a PlayStation pad shows it, and the game in the deuteranopia colour set), save `DIR/<screen>.png` for each, then quit. Nothing is saved to settings. Pick the window with Godot's `--resolution`, e.g. `xvfb-run -a "$GODOT" --path game --resolution 1920x1080 -- --ui-shots=$PWD/build/shots --ui-scale=1.5` |
| `--smoke [--steps=N] [--shot=file.png] [--record=file.replay]` | a bot plays through real key events: walks, fights, drinks (Q), catches a Second Wind (C) and shoots through the targeting mode (F, F); the first time it aims it also saves `<shot>-targeting.png` and prints the banner (`SMOKE targeting_shot=...`), and the summary counts `potions_used`, `shots` and `second_winds`. With `--mouse` it walks to doors and strikes foes by clicking (real mouse events; `scripts/smoke.sh <shot> <steps> --mouse`) and prints `SMOKE mouse_walks=… mouse_steps=… mouse_attacks=… last_stop=…` |
| `--replay=file [--watch]` | verify or watch a replay |
| `--host [--seed=N] [--heroes=N] [--name=X] [--port=N]` | host an online game at once (`--heroes` = hot-seat heroes on the host) |
| `--join=ADDRESS [--name=X] [--port=N]` | join one; ADDRESS as in the join box (`1.2.3.4`, `host:port`, `[IPv6]:port`, a name); `--port` is the default when ADDRESS has none |
| `--bot[=steps]` | with `--host`/`--join`: the smoke bot plays this machine's heroes (default 300 steps), waits until the game is quiet for 2 s, then prints `NETBOT round=N peer=… authority=… in_game=… rooms=… mode=… game_over=… controls_own=… delves=… view=<view hash> heroes=Species-Class\|… party=[name/owner\|…]` |
| `--wait-friends=N` | host bot: wait (up to 30 s) for N friends before playing |
| `--restart` | bot: a second round; the host starts a new delve as R does after a party wipe, friends follow it |
| `--hold=S` | host bot: stay S seconds (default 3) after the last NETBOT, then leave and quit |
| `--shot=file.png` | bot, in a window: save `file-<round>.png` at each NETBOT |
| `--fake-version=X` | debug builds: report version X in the hello, to test the version check |
| `--replay=file --spam-check` | debug builds: replay a host recording and prove every intent a `--spam` bot sent that the rules must refuse left the state hash unchanged; prints `SPAMCHECK error=… spam=… allowed=… violations=… matches=… hash=… first=…`, exit 0 only with no violations |

Scenario flags for the bots (debug builds only; `scripts/net-scenarios.sh`, [TESTING.md](TESTING.md)):

| Flag | What |
|---|---|
| `--rounds=N` | bot: play N rounds, a NETBOT line each (with `--restart` each round after the first is a new delve; `--restart` alone means 2) |
| `--gate=PATH` | host bot: before round r ≥ 2, wait (up to 120 s) for the file `PATH-r`, so the test script decides when the next round starts |
| `--record=PATH` | host bot: save the recording as `PATH-<round>.replay` at each NETBOT and print `NETREPLAY round=… file=… state=<state hash>` |
| `--drop-on-turn` | friend bot: on its first turn in a fight print `NETDROP peer=… actor=… round=… how=…` and hang up; `=crash` kills its own process instead (no goodbye packet, like a crash or a pulled cable) |
| `--await-drop` | host bot: until a friend has left, a friend's turn in a fight spends none of `--bot`'s steps; it waits for the turn to pass (once per turn, at most `Net.PEER_TIMEOUT_MS` + 5 s), so a crashed friend's turn can't use up the steps before the host notices. `NETPEER left` prints `bot_steps_left` |
| `--bot-mouse` | with `--bot`: the bot clicks (through `main.gd`'s own click handling) to walk to the nearest closed door and to strike a foe next to it, so click-to-move crosses the network a step at a time; prints `NETMOUSE round=N clicks=… steps=… last_stop=…` after each NETBOT line. `scripts/net-test.sh` runs Ann this way |
| `--hold-combat-for=N` | host bot: in the first fight, stop acting (printing `NETHOLD`) until N friends are in, so one can join mid-fight |
| `--spam` | friend bot: with every step also send a burst of intents it must not get away with (tagged `_spam`), and once the host-only RPCs |
| `--soak=DIR [--soak-from=K]` | host or friend bot: the long soak's checkpoints instead of rounds (`SoakBot`, `scripts/debug/soak_bot.gd`; driven by `scripts/soak.sh` through files in DIR: `go-K`, `restart-K`, `check-K`, `NAME.leave`, `stop`). Prints `SOAKREADY name=… peer=… k=…` once in the game, then at each checkpoint `SOAK k=… name=… peer=… in_game=… rooms=… mode=… game_over=… map=… inputs=… view=… state=… mem=<static bytes> objects=… nodes=… orphans=… resources=… party=[…]`; the host also saves `DIR/host-K.replay` and prints `SOAKREPLAY k=… file=… state=…`. A friend started later passes the first checkpoint it plays in as `--soak-from` |

With `--bot` the host also prints `NETPEER joined peer=… hero=… name=… hp=… mode=… in_initiative=… party=…`
for every hero added and `NETPEER left peer=… heroes_left=… mode=… turn=… turn_owner=… round=… party=… view=…`
for every friend who leaves, after the rules have dealt with it. NETBOT lines carry `state=<state hash>`
on the host (`-` on friends).

A bot that ends up back in the menu (host quit, refused, unreachable) prints
`NETMENU in_game=… menu=… hud=… map=… reason=…` and quits. Command-line sessions don't save the
menu choices to `settings.cfg`. `scripts/net-test.sh` and `scripts/net-scenarios.sh` use these.

## Rules for debug commands

Commands that change the game (spawn, heal, clear) are **inputs like any other**: they go through
`GameState.handle_intent` as `{type: "debug", op: ...}`. So:
- they're recorded, and replays reproduce them (the replay remembers that debug was allowed);
- they keep every invariant (indexes, initiative, combat start and end);
- only the host's own player (peer 1) can send them, so LAN guests can't cheat in a debug host.

View-only tools (overlay, slow motion, reload) don't touch the rules.

Adding a command: handle a new `op` in `GameState._intent_debug()`, add a `/word` in
`DebugTools.run()`, and optionally a key in `data/input/bindings.json` (`"debug": true`).
