# Playing with friends

Emberdeep is played together over a **local network (LAN)**: one person hosts, everyone else
joins. The host's computer runs the game and the game master, so only the host needs an AI
model or API key (or none, with the offline storyteller). Nobody needs an account.

## 1. Everyone gets the same version

Friends must run exactly the same version as the host; a different version is turned away with
a message saying which versions met.

- **Download a build** from the repository's Releases page (Linux `.tar.gz`, Windows `.exe`,
  macOS `.zip`). First launch of an unsigned build: see [RELEASING.md](RELEASING.md#first-launch-warnings-for-unsigned-builds)
  (macOS: right-click > Open; Windows: "More info > Run anyway").
- **Or run from source** with Godot 4.6.3: `scripts/fetch-godot.sh`, then `.tools/godot --path game`.

## 2. The host starts a game

1. On the title screen choose **Host for friends**. Type your name, pick your hero (class,
   species, background), optionally a world, a seed and a game master, and how many heroes sit
   at your screen ("Heroes on this screen", for a couch group; each extra hero takes the next class).
2. Click **Open the table**. Your table (the lobby) opens: your hero's card, marked **Host**, and
   on the right the delve's choices, which only you make and everyone sees: the world, the run
   length, the difficulty, the game master, and **If a friend drops** (their turns pass, or your
   game plays them while they're gone).
3. The line under the heading says what friends should type, e.g.
   `Hosting on port 24565 · friends join at 192.168.1.20 (0 friends connected)` (in the game it is
   the hosting line, top-left).
4. Friends sit down at your table with their hero cards and press **I'm ready**. **Start the
   delve** works once everyone is ready (it says whom it waits for). You can start alone; friends
   who come later still join, straight into the game.
4. Allow the game through your firewall if asked. It uses **UDP 24565** (game) and **UDP 24566**
   (so others see the game in their list).

## 3. Friends join

1. On the title screen choose **Join a friend**. Type your name and pick your hero's class,
   species and background.
2. Double-click the host's table under **Games on your network**, or type the host's address in
   **Or type the host's address** (e.g. `192.168.1.20`, or `192.168.1.20:25000` for another port)
   and press Enter (or click **Join**).
3. You sit down at the host's table: everyone's hero cards and the host's choices. Press
   **I'm ready** when you are; the host starts the delve. (If the delve has already started, you
   join it at once.) If nothing happens after about 12 seconds, the menu says what to check: the
   address, that the host's game is open, and the host's firewall.

## Playing

- Out of combat everyone moves freely. In combat the game goes in initiative order and tells
  each player when it's their turn; Space ends your turn.
- Walk into a monster to attack, into a dying ally to help them, Q drinks a potion (or gives it
  to a dying ally next to you). Enter talks to the game master; everyone sees the story.
- If the whole party falls, the **host** presses R and everyone still connected starts a new
  delve together.
- If the host closes the game, friends go back to the menu. Up to 6 heroes in a party (`max_party`
  in `game/data/rules/balance.json`).

## Dropping out and coming back

- **If your game crashes or your connection drops**, your hero waits for you for **10 minutes**,
  marked away: its turns pass, or the host's game plays it (the host's choice in the lobby). Start
  the game again and join **from the same computer under the same name**: you get the same hero
  back, with the same XP, items, hit points and conditions. After 10 minutes it leaves the party
  and you'd join as a new hero.
- Nobody else can take your hero: someone joining under your name from another computer is turned
  away while it waits for you.

## Saving and coming back another evening

- **The host saves** with **F5** (out of a fight), and the game autosaves on each new level.
- Next time, the host chooses **Host for friends** > **Continue with friends**, picks the save
  (each shows its world, level and party) and opens the table. Friends join **from the same
  computer under the same name** and take back their heroes; their cards say which. A hero whose
  friend doesn't come waits (its turns pass, or the host's game plays it), and that friend can
  still join later. A new friend sits down for a new hero.

## If something goes wrong

- **Save a replay at once:** press **F12** (best on the host: its recording is the whole game).
  The log says where the file went; it reproduces the game exactly ([SAVES.md](SAVES.md)).
- **The logs:** every run writes `logs/godot.log` in the game's data folder, in release builds
  too (Godot's `debug/file_logging/enable_file_logging.pc`, on for desktop builds by default),
  and keeps the last few runs beside it with the date in the name. Esc > Settings > **Open the
  settings folder** opens that folder; by hand it is

  | System | Folder |
  |---|---|
  | Windows | `%APPDATA%\Godot\app_userdata\Emberdeep\` |
  | macOS | `~/Library/Application Support/Godot/app_userdata/Emberdeep/` |
  | Linux | `~/.local/share/godot/app_userdata/Emberdeep/` |

  Copy `logs/` and `replays/` from each computer **before** starting the game again a few times
  (old logs are dropped), and attach them to the bug report with what you did and who hosted.
  The full routine for a test session with a friend is [PLAYTEST_CHECKLIST.md](PLAYTEST_CHECKLIST.md).
- **After a crash** the end of the log may hold Godot's crash report (`Program crashed with
  signal …` and a backtrace); if it does, that is the most useful part to send.

## Not on the same network?

Not built in yet (Steam lobbies are on the roadmap). It works today if everyone joins one
virtual LAN such as Tailscale or ZeroTier (then join by the host's virtual-LAN address), or if
the host forwards UDP 24565 on their router and friends join by the host's public address.

## Checking it works (for developers)

`scripts/net-test.sh` starts a headless host with two hot-seat heroes and two bot friends on this
machine, plays two delves, and checks that every copy sees the same party, map and state; that a
wrong version is refused; and that friends return to the menu when the host quits. It runs in CI.
`scripts/net-scenarios.sh` adds a full party of six, a friend whose game crashes on their turn and
who comes back, a friend joining mid-fight, cheating friends, the lobby (start only when everyone
is ready), reconnect (the same hero back after a crash) and save and resume (everyone quits, the
host continues the save and the friends take back their heroes); `scripts/net-soak.sh` runs it all
with lag and packet loss, and `scripts/soak.sh` plays an hour with friends joining, leaving and
crashing (`--stay`: through the lobby, coming back as the same heroes, saving and continuing) ([TESTING.md](TESTING.md)). See [NETWORKING.md](NETWORKING.md) for the protocol.
