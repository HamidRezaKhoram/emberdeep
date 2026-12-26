# Two-machine playtest checklist

The last check of [ROADMAP.md](ROADMAP.md) G9 ("Ready to hand out") that a bot can't do: the
owner and a friend play a LAN game on **two real computers** and go through the list below.
Everything here is also covered by bots on one machine (`scripts/net-test.sh`,
`net-scenarios.sh`, `soak.sh`; [TESTING.md](TESTING.md)), but only real machines show real
firewalls, Wi-Fi, two operating systems and two people reading the screen.

Plan about an hour. Keep this page open on a phone or a third screen and tick as you go. Write
down anything odd straight away, with the time, so the logs can be matched later.

## Before you start (both computers)

1. **Same network.** Both computers on the same home network (same Wi-Fi or router). Guest
   Wi-Fi and some office networks keep devices apart: if so, use a wired connection or a phone
   hotspot for both.
2. **Same build.** Download the same release from the repository's Releases page:
   `Emberdeep-<version>-linux-x86_64.tar.gz`, `…-windows-x86_64.exe` or `…-macos-universal.zip`.
   Check the download against `SHA256SUMS` from the same release (optional, but it rules out a
   broken download):
   - Linux: `sha256sum -c SHA256SUMS --ignore-missing`
   - macOS: `shasum -a 256 -c SHA256SUMS --ignore-missing`
   - Windows (PowerShell): `Get-FileHash .\Emberdeep-<version>-windows-x86_64.exe` and compare
     with the line in `SHA256SUMS`.
3. **First launch.** The builds aren't code-signed, so the first launch warns
   ([RELEASING.md](RELEASING.md#first-launch-warnings-for-unsigned-builds)): macOS right-click >
   Open > Open; Windows "More info" > "Run anyway"; Linux `tar xzf …` then `./emberdeep.x86_64`.
4. **Same version on screen.** The title screen shows `v<version>` under the buttons, and the
   window's title bar says `Emberdeep <version>`. Both computers must show the same.
5. **Write down** each computer's operating system, CPU/GPU if known, and how it is connected
   (Wi-Fi or cable).

Who is who below: **Host** is the computer that opens the table (start with the owner's), **Friend**
the other one.

## 1. Host and join

| # | Who | Do | Expect | ✓ |
|---|---|---|---|---|
| 1.1 | Host | Title > **Host for friends**. Name, a class (Fighter), keep the world on Random, game master **Offline storyteller**, 1 hero on this screen. **Open the table**. | The table (the lobby) opens: your hero card marked **Host**, the delve's options on the right, and under the heading `Hosting on port 24565 · friends join at <address> (0 friends connected)`. | |
| 1.2 | Host | If the system asks about the firewall (Windows always does the first time; macOS if its firewall is on), **allow on private networks**. | No more questions. | |
| 1.3 | Friend | Title > **Join a friend**. Name, a class (Wizard). | Within a second or two the host's table shows under **Games on your network**: `<host name>'s table · 1/6 heroes · <address>`. | |
| 1.4 | Friend | Pick it from the list (double-click, or select it and **Join**). | The Friend sits down at the host's table: both screens show both hero cards (the Friend's with its looks), the Friend's marked **Not ready yet**. The host's **Start the delve** is greyed and says it waits for the Friend. | |
| 1.4a | Host | Change **Difficulty**, **Run length** and **If a friend drops** in the lobby. | The Friend's screen shows the new choices in words at once. | |
| 1.4b | Friend | Press **I'm ready**. | Both screens mark the Friend **Ready**; the host's **Start the delve** lights up. | |
| 1.4c | Host | **Start the delve**. | Both games start together, in the same room. The host's line says `(1 friend connected)`. | |
| 1.5 | Both | Walk around a little each. | Each sees the other move, the same rooms open, the same narration. | |
| 1.6 | Friend | Esc > **Leave game** > Leave. Then **Join a friend**, and this time type the address from the host's hosting line (top-left) into **Or type the host's address** and press Enter. | Joins again by IP, under the same name: the **same hero** comes back (same XP, items and HP), straight into the game (no lobby once the delve has started). | |

If the list stays empty in 1.3 but joining by address works, the network blocks broadcasts (UDP
24566): note it, that's fine. If neither works, check the host's firewall (UDP 24565 in) and that
both are on the same network ([NETWORKING.md](NETWORKING.md)).

## 2. Wrong version (optional; needs an older build)

| # | Who | Do | Expect | ✓ |
|---|---|---|---|---|
| 2.1 | Friend | Start an older release (e.g. the previous one) and join the host. | Turned away with a message naming both versions, back on the Join page. Nothing breaks on the host. | |

## 3. Play together

Go through each of these at least once. Swap who hosts halfway (section 7) so both computers
host once.

| # | Who | Do | Expect | ✓ |
|---|---|---|---|---|
| 3.1 | Both | Open doors until a fight starts. | A banner says whose turn it is. Only the hero whose turn it is can act; the other player's keys do nothing until their turn comes. Space ends a turn. | |
| 3.2 | Both | Fight it out: walk into a creature to attack. | The dice roller shows each roll on both screens; hits, misses and damage match on both. | |
| 3.3 | Friend | **Join mid-fight**: the Friend joins again **under another name** while a fight goes on. | The new hero joins the fight and gets a turn in the order (the old one waits, away, and leaves the party after 10 minutes). | |
| 3.4 | Friend | **Drop and rejoin**: during a fight, on the Friend's own turn, pull the network cable or turn Wi-Fi off for 20 seconds, then back on. | Within about 15 s the host's game marks the Friend's hero away (the log says so), passes its turns and plays on. The Friend's game goes back to the title saying the connection dropped. The Friend joins again under the same name and gets **the same hero** back: same XP, level, items, HP and conditions. | |
| 3.5 | Friend | Kill the game outright on its turn (Windows: Task Manager > End task; macOS: Force Quit; Linux: `kill -9`). Restart it and join (same name). | Same as 3.4. Rejoining before the host has noticed works too: the hero comes back at once. | |
| 3.5a | Host | Set **If a friend drops** to **My game plays them** (before starting), then repeat 3.4 and wait a few turns before the Friend comes back. | While away, the Friend's hero fights on its own on the host's game (moves, attacks, drinks a potion when hurt). | |
| 3.5b | Friend | While away, ask someone at the Friend's computer to start a second copy (or use another computer) and join under the **Friend's name**. | Refused: "A hero named … is kept for the friend who played them on another computer." | |
| 3.6 | Either | When a hero is hurt: **Q** drinks a potion (controller RB). Next to a dying ally, Q gives it to them. | Hit points go up on both screens; the potion count goes down. | |
| 3.7 | Either | Out of a fight, with no creature near: **Z** takes a short rest (controller LB). | Hit Point Dice are spent and hit points come back, on both screens. Refused (with a line saying why) in a fight or with a creature near. | |
| 3.8 | Either | **Enter** and type something to the game master. | Both see the line and the answer. | |
| 3.9 | Both | Lose on purpose (walk into a big fight). When the whole party is down, the **host** presses **R** (controller Start). | A new delve starts for both; each still has a hero (the same class, species and background). | |
| 3.10 | Both | Over the session, play each class once: **Fighter, Rogue, Wizard, Cleric** (pick it before joining or hosting). | Each class's attack and numbers look right; nothing odd in the party frames or the action bar. | |
| 3.11 | Host | Raise **Heroes on this screen** to 2 or 3 before opening the table (hot-seat on the host). Tab switches heroes. | The friend still joins; up to 6 heroes in all; a 7th is refused with "The party is full". | |
| 3.12 | Either | Esc > **Settings** and change the text size and a volume mid-game; Esc > **Credits** and scroll to the end. | Applies at once; the game goes on behind the menu for the other player. | |

## 3b. Save and come back (0.10.0)

| # | Who | Do | Expect | ✓ |
|---|---|---|---|---|
| 3b.1 | Host | Out of a fight, press **F5**. In a fight, press F5 again. | "Saved." out of a fight; in a fight "With friends, saves are made out of a fight". | |
| 3b.2 | Both | Take the stairs down. | On the host, an autosave is made (no line in the story; the console says `AUTOSAVE level=2 ok`). | |
| 3b.3 | Both | Both quit the game. The host starts again: **Host for friends** > **Continue with friends**. | The saved delves are listed with their world, level and party (each hero's class and level) and how many heroes friends can take back. | |
| 3b.4 | Host | Pick the save, **Continue with friends**. | The table opens: the host's heroes as cards, a dim card per friend's hero saying "Waiting for their friend", and the save under **Continuing**. The world is the save's. | |
| 3b.5 | Friend | Join under the same name as before. | The Friend's card says "Takes back <hero>, level N …"; **Continuing** says who is back. | |
| 3b.6 | Friend | **I'm ready**; the host starts. | The delve goes on where it was saved: the same room, the Friend's hero with the same XP, items, HP and conditions. Both screens agree. | |
| 3b.7 | Host | Continue a save again, but start without the Friend. | The Friend's hero waits (its turns pass, or the host's game plays it); the Friend can join later and takes it back. | |

## 4. What to look at while playing

- **Same picture.** Every few minutes, both look at the same spot: the same rooms opened, the
  same creatures where they are, the same hit points in the party frames. Any difference is a bug,
  even a small one.
- **Turns.** Is it always clear whose turn it is? Does a turn ever get stuck (nobody can act)?
- **Lag.** Does the friend's movement feel slow or jumpy? Roughly how much (a quarter second, a
  second)?
- **Text.** Is any text cut off, overlapping or too small on either screen? Note the screen size.
- **Sound.** Is anything too loud or missing on one machine?
- **Crashes and freezes.** Note the time and what you just did.

## 5. Filing a bug

Right after something goes wrong, **before** starting the game again:

1. Press **F12** in the game (on the host if you can, since the host's recording is the whole
   game). It saves a replay, and a line in the game's log says where ("Replay saved to …"); this file reproduces the game exactly.
2. Copy that machine's **logs** and **replays**. Esc > Settings > **Open the settings folder**
   opens the folder, or go there by hand:

   | System | Folder |
   |---|---|
   | Windows | `%APPDATA%\Godot\app_userdata\Emberdeep\` (paste into Explorer's address bar) |
   | macOS | `~/Library/Application Support/Godot/app_userdata/Emberdeep/` (Finder > Go > Go to Folder) |
   | Linux | `~/.local/share/godot/app_userdata/Emberdeep/` |

   In it: `logs/godot.log` (this run; the last few runs are kept beside it with a date in the
   name, and the oldest are dropped, so copy them before restarting more than a couple of times)
   and `replays/<date>.replay`. Copy the other machine's `logs/` too.
3. Open an issue on the repository with: what you did, what you expected, what happened, the
   time, both machines' OS and version (title screen), who hosted, and the files from step 2
   (zip them). A screenshot helps if it's about the screen.

A replay can be checked or watched from source: `.tools/godot --headless --path game --
--replay=FILE` (does it reproduce?) or `.tools/godot --path game -- --replay=FILE --watch`
([SAVES.md](SAVES.md)).

## 6. Feedback form (both players, after playing)

Score 1 (not at all) to 5 (very), and a line on why. Short answers are fine.

| Question | Host | Friend |
|---|---|---|
| **Fun:** did you want one more delve at the end? | | |
| **Clarity:** did you always know what you could do, whose turn it was, and why a roll hit or missed? | | |
| **Pacing:** were fights and exploring the right length? Any waiting that felt long? | | |
| **Tone:** which words fit how it felt? Circle any: *cozy · old · mystic · fun · grim* (and any of your own) | | |
| **Game master:** did the narration help, get in the way, or not matter? | | |
| **Together:** did playing with someone else feel different from playing alone? Better or worse? | | |
| The best moment | | |
| The most annoying moment | | |
| One thing to change first | | |
| Would you show it to another friend as it is? (yes / not yet, because …) | | |

## 7. Swap and wrap up

- Swap host and friend and repeat sections 1 and 3.1-3.4 once, so both machines host.
- When done: the owner marks "Tested on two real machines" in [ROADMAP.md](ROADMAP.md) G9 with
  the date, the two systems, and links to any issues filed, and adds the feedback to
  `docs/DESIGN_NOTES.md` or an issue.

## Results

| Date | Host (OS, connection) | Friend (OS, connection) | Version | Sections passed | Issues |
|---|---|---|---|---|---|
| | | | | | |
