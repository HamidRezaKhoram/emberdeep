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
| `--overlay` | start with the F1 overlay on (handy for performance screenshots) |
| `--smoke [--steps=N] [--shot=file.png] [--record=file.replay]` | a bot plays through real key events |
| `--replay=file [--watch]` | verify or watch a replay |
| `--host [--seed=N] [--heroes=N] [--name=X] [--port=N]` | host an online game at once (`--heroes` = hot-seat heroes on the host) |
| `--join=ADDRESS [--name=X] [--port=N]` | join one; ADDRESS as in the join box (`1.2.3.4`, `host:port`, `[IPv6]:port`, a name); `--port` is the default when ADDRESS has none |
| `--bot[=steps]` | with `--host`/`--join`: the smoke bot plays this machine's heroes (default 300 steps), waits until the game is quiet for 2 s, then prints `NETBOT round=N peer=… authority=… in_game=… rooms=… mode=… game_over=… controls_own=… delves=… view=<view hash> heroes=Species-Class\|… party=[name/owner\|…]` |
| `--wait-friends=N` | host bot: wait (up to 30 s) for N friends before playing |
| `--restart` | bot: a second round; the host starts a new delve as R does after a party wipe, friends follow it |
| `--hold=S` | host bot: stay S seconds (default 3) after the last NETBOT, then leave and quit |
| `--shot=file.png` | bot, in a window: save `file-<round>.png` at each NETBOT |
| `--fake-version=X` | debug builds: report version X in the hello, to test the version check |

A bot that ends up back in the menu (host quit, refused, unreachable) prints
`NETMENU in_game=… menu=… hud=… map=… reason=…` and quits. Command-line sessions don't save the
menu choices to `settings.cfg`. `scripts/net-test.sh` uses all of these.

## Rules for debug commands

Commands that change the game (spawn, heal, clear) are **inputs like any other**: they go through
`GameState.handle_intent` as `{type: "debug", op: ...}`. So:
- they're recorded, and replays reproduce them (the replay remembers that debug was allowed);
- they keep every invariant (indexes, initiative, combat start and end);
- only the host's own player (peer 1) can send them, so LAN guests can't cheat in a debug host.

View-only tools (overlay, slow motion, reload) don't touch the rules.

Adding a command: handle a new `op` in `GameState._intent_debug()`, add a `/word` in
`DebugTools.run()`, and optionally a key in `data/input/bindings.json` (`"debug": true`).
