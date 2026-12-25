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

1. Type your name, pick your hero (class, species, background), optionally a world seed and a
   game master, and how many heroes sit at your screen ("Heroes on this screen", for a couch
   group; each extra hero takes the next class).
2. Click **Host a game for friends (LAN or direct IP)**.
3. The first line of the side panel says what friends should type, e.g.
   `Hosting on port 24565 · friends join at 192.168.1.20 (0 friends connected)`.
4. Allow the game through your firewall if asked. It uses **UDP 24565** (game) and **UDP 24566**
   (so others see the game in their list).

## 3. Friends join

1. Type your name and pick your hero's class, species and background.
2. Double-click the host's game under **Games on your network**, or type the host's address in
   the **Join by address** box (e.g. `192.168.1.20`, or `192.168.1.20:25000` for another port) and
   click **Join** (or press Enter).
3. You appear next to the party. If nothing happens after about 12 seconds, the menu says what
   to check: the address, that the host's game is open, and the host's firewall.

## Playing

- Out of combat everyone moves freely. In combat the game goes in initiative order and tells
  each player when it's their turn; Space ends your turn.
- Walk into a monster to attack, into a dying ally to help them, Q drinks a potion (or gives it
  to a dying ally next to you). Enter talks to the game master; everyone sees the story.
- If the whole party falls, the **host** presses R and everyone still connected starts a new
  delve together.
- If the host closes the game, friends go back to the menu. A friend who leaves loses their hero;
  the others play on. Up to 6 heroes in a party (`max_party` in `game/data/rules/balance.json`).

## Not on the same network?

Not built in yet (Steam lobbies are on the roadmap). It works today if everyone joins one
virtual LAN such as Tailscale or ZeroTier (then join by the host's virtual-LAN address), or if
the host forwards UDP 24565 on their router and friends join by the host's public address.

## Checking it works (for developers)

`scripts/net-test.sh` starts a headless host with two hot-seat heroes and two bot friends on this
machine, plays two delves, and checks that every copy sees the same party, map and state; that a
wrong version is refused; and that friends return to the menu when the host quits. It runs in CI.
`scripts/net-scenarios.sh` adds a full party of six, a friend whose game crashes on their turn and
who comes back, a friend joining mid-fight and a cheating friend; `scripts/net-soak.sh` runs it all
with lag and packet loss ([TESTING.md](TESTING.md)). See [NETWORKING.md](NETWORKING.md) for the protocol.
