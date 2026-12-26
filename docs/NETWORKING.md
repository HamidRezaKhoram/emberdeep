# Networking: local, LAN and Steam

The game runs **locally or over a LAN/Steam**; there is no central server. One machine is the
**host**: it owns `GameState`, runs the dungeon generator and the AI GM. Everyone else is a
client that sends intents and draws snapshots.

## Ways to play

| Mode | Status | How |
|---|---|---|
| Solo | works | "Play on this computer", 1 hero |
| Hot-seat | works | "Play on this computer", 2-4 heroes. Tab switches hero while exploring; in combat the game hands control to whoever's turn it is. |
| Steam Remote Play Together | works with hot-seat (needs the game on Steam) | Host runs a hot-seat game; Steam streams it to friends, who need not own the game. No netcode involved. |
| LAN / direct IP | works | Host: "Host a game for friends". Friends pick it from "Games on your network" (UDP broadcast) or type the address the host's HUD shows. The host may also seat hot-seat heroes ("Heroes on this screen"), so a couch group and remote friends share one game. |
| Steam lobbies (P2P) | roadmap | GodotSteam lobby + Steam networking `MultiplayerPeer`; same intents and snapshots. |

Over the internet (not the same network) it also works by IP if the host forwards the UDP port
on their router, or everyone joins one virtual LAN (Tailscale, ZeroTier and the like); there is
no relay or NAT punching of our own.

## Hosting and joining

- The host's port is `[net] port` in `settings.cfg` (default **24565**, 1024 to 65535). The
  HUD's first line while hosting says what friends should type:
  `Hosting on port 24565 · friends join at 192.168.1.20 (2 friends connected)`, listing this
  machine's non-loopback, non-link-local addresses (`Net.lan_addresses()`, IPv4 first; the port
  is added when it isn't the default).
- The join box takes `192.168.1.20`, `192.168.1.20:25000`, `pc.local`, `pc.local:25000`, a bare
  IPv6 address, or `[IPv6]:port` (`Net.parse_address()`; a typo gets a sentence saying what is
  wrong). Without a port it uses the joiner's own `[net] port`. Discovered games carry the
  host's real port.
- Connecting gives up after **12 s** without a first snapshot: "Could not reach ... Check the
  address, that the host's game is open and hosting, and that the host's firewall lets in UDP
  port N."
- **Party size:** at most `max_party` heroes (`data/rules/balance.json`, default 6, 1 to 8),
  hot-seat heroes and friends together. Joins beyond it are refused with "The party is full".
- **Leaving:** a friend whose host quits, refuses them, or can't be reached goes back to the menu
  with the reason under the menu buttons (`Net.disconnected(reason)`). Closing the game hangs
  up at once (`Net.leave()` on the window's close request and when `Net` leaves the tree), so
  friends see "The host closed the game (or the connection dropped)." straight away; if the host crashes or the cable goes,
  friends notice within ~12 s (ENet peer timeout, `Net.PEER_TIMEOUT_MS`). The host drops a
  friend whose game crashed within the same ~12 s (ENet's own maximum is 30 s, which would
  stall a fight on that friend's turn). A friend who leaves loses their hero; if it was their
  turn, it passes on; the others play on. A friend who comes back gets a fresh hero.
- **Party wipe:** only the host can start again. The host presses R (as offline) and
  `GameState.new_game_with_party()` starts a new delve with the host's heroes plus one fresh hero
  for each friend still connected (`party_for_restart()`), same names and owners. That is a
  `new` start plus recorded `join` inputs, so replays reproduce it. Friends get the new map
  (`map_version` changes) and their new hero, of the same class, species and background; their
  HUD says the host can start a new delve.
- Hero ids change on a restart or when someone leaves; `main.gd` re-picks the hero it controls
  whenever the one it had is gone or isn't owned by this peer.

## Protocol

- Transport: Godot high-level multiplayer over `ENetMultiplayerPeer`, UDP, the host's
  `[net] port` (default 24565). `MAX_CONNECTIONS` (10) is above the largest party so a peer
  beyond it can still connect and be told why it can't join. `SceneMultiplayer.server_relay`
  is off: friends talk only to the host and don't learn of each other.
- Discovery: the host broadcasts
  `{"proto":"emberdeep/9","version","name","port","players","max"}` once a second to
  `255.255.255.255:24566`; the menu listens on 24566 and lists games of the same protocol.
- Handshake: on connecting, the client sends `_rpc_hello({name, proto, version, hero})` with
  `Net.PROTOCOL`, `application/config/version` and the hero picked in its menu,
  `hero: {class, species, background}` (ids from `data/rules/heroes.json`) plus, for a hero made
  by hand, its hand-picked parts (`method`, `scores`, `increase`, `skills`, `species_skills`,
  `feat`, `feat_skills`, `expertise`, `equipment`: [DATA.md](DATA.md#character-creation-by-hand)).
  The host reads the hero with `Net.hello_choice()`, which clamps anything unknown or malformed
  to the default class and its suggestions, and checks each hand-picked part against the SRD
  rules on its own, dropping one that breaks them (an 18 by point buy, a fifth Rogue skill, a
  kit the class lacks) so that part falls back to the suggested build (`Character.choice()`):
  a hostile hello can't build an odd hero. The hero's **looks** (0.9.0: `hero.looks`, `{skin,
  hair, hair_style, beard, mark, cloak, height}`, [DATA.md](DATA.md#looks)) are the one part that is
  refused rather than clamped: every part must be there and name a known id of
  `data/rules/looks.json`, nothing else (`GameState.join_problem()`, `Looks.problem()`), since only
  a client that is not this game sends anything else (`net-scenarios.sh looks`). The host checks
  protocol, version, party size and the looks (`Net.hello_problem()`). On a mismatch it sends `_rpc_rejected(reason)` and hangs up
  0.5 s later so the message arrives; the client shows the reason. An older copy that sends a
  bare name gets "Your copy of Emberdeep is older than the host's". **Bump `PROTOCOL`** whenever
  RPCs, the snapshot or the intent shapes change.
- Client → host RPCs (`any_peer`, reliable):
  - `_rpc_hello(info)`: as above; an accepted hello adds a hero of the chosen class owned by the
    sender (`GameState.add_player`, a recorded input with the clamped choice, all of it) and gets a full
    snapshot back. Protocol `emberdeep/8` (0.9.0 T5) added species and looks: the hello's hero
    must carry `looks` (refused otherwise, above) and may carry a Goliath's `ancestry`; heroes in
    snapshots carry `looks`, and the new species' `ancestry_used`, `rush_used`,
    `relentless_used`, `temp_hp`; the event `species_trait`. Protocol `emberdeep/7` (0.8.0 T1) added conditions and damage types: any hero
    or creature in a snapshot may carry `conditions` (`[{id, source: {id, name}, duration}]`,
    [ARCHITECTURE.md](ARCHITECTURE.md#conditions)), each hero `save_proficiencies`, `damage_type`
    and (a Dwarf) `resistances`, a creature's `ranged` its `damage_type`; the events
    `condition_on`, `condition_off`, `condition_save` and `condition_immune`, and `damage_type`
    on blows, saves and traps; `death_save` may carry `damage` (no new intent: the dev mode's
    `condition` op is a `debug` intent, the host's only). Peers only draw what the host says, so
    a client's icons and tooltips come from the snapshot.
    The same protocol (0.8.0 T3, traits and features) also added the intents `help` (`target?`),
    `shove` (`target?`, `how`: "push" or "prone"), `turn_undead`, `preserve_life` and `escape`,
    each checked like any other (whose turn, whose hero, the hero able to act); a hand-picked
    hero's `style` (Fighting Style) and `order` (Divine Order) in the hello, clamped like the rest;
    the hero fields `vex`, `help_check` and `stench_safe`, the creature fields `helped`, `sapped`,
    `slowed`, `surprised`, `turned_by` and `grappling`; the snapshot's `traits_seen`; and the
    events `trait`, `mastery`, `help`, `shove`, `turn_undead`, `preserve_life`, `escape`,
    `rider_save` and `surprised`.
    The same protocol added spells (0.8.0 T2): the intents `cast`
    (`spell`, `level`, `target` / `targets` / `point`), `long_rest`, `prepare`,
    `end_concentration`, `break_free` and `spell_options` (a question only: the host logs the
    options and changes nothing); the hello's `hero` may carry `cantrips`, `spellbook` and `spells`
    (clamped by `Spellcasting.clamp_choice()`: only spells of the class's list, at most as many as
    its level allows); casters carry `cantrips`, `prepared`, `spellbook`, `slots`,
    `concentration`, `arcane_recovery` and `can_prepare`, and any creature `spell_effects`; the events `spell_cast`, `spell_hit`, `spell_effect`, `concentration`,
    `concentration_save`, `arcane_recovery`, `long_rest`, `teleported`, `prepared` and
    `spirit_weapon`. A friend casts only for their own hero,
    on its turn, like every intent. The same protocol added Heroic Inspiration (0.8.0 T5): the
    intent `arm_inspiration` (`on`: true readies it, false keeps it; free, any time, only for
    one's own hero), the hero keys `inspiration` and `inspiration_armed`, `inspired` on a rerolled
    attack, save, check or death save, and the events `inspired` (`by`: "gm", "rest" for a Human's
    Resourceful, or "dev"; `reason`), `inspiration_armed` and `inspiration_used`; the GM's `inspire` action and
    the storyteller's lines run on the host only (their log lines reach friends like any other).
    T4 added no message: the spell bar, cast mode and examine panel read the snapshot and send
    T2's `cast`. Protocol `emberdeep/6` added three things. Hand-picked heroes: the hello's
    `hero` carries the hand-picked parts and, on heroes built from one, `choice` (the clamped
    choice: its kit and Versatile feat are read from it in play). Hero levels: each hero's `xp`,
    `action_surge` and `channel_divinity` uses and its turn's `attacks_left` and `steady_aim`; the
    intents `action_surge`, `dash`, `steady_aim` and `divine_spark` (and `with: "action"` on
    `disengage` and `dash`); the events `xp`, `level_up`, `action_surge`, `dash`, `steady_aim`,
    `divine_spark`, `uncanny_dodge` and `feature_back`. Doors and dungeon levels: the `search` and
    `descend` intents, the door and stairs tiles (6 locked, 7 a found trap, 8 a found secret door,
    9 the stairs down), the dungeon level (`level` in snapshots and in the map, with the level's
    `stairs`), and the door events (`door_locked`, `lock_picked`, `door_forced`, `noise`,
    `trap_triggered`, `trap_found`, `trap_disarmed`, `secret_found`, `secret_hinted`, `search`,
    `descend`, `descend_wait`). The map a peer gets leaves out what the party hasn't found: a
    hidden secret door is not in its `doors` (its tile is wall anyway) and an unfound trap's `trap`
    is dropped, so a peer's game holds no more than its screen; `view_hash()` covers tiles, so
    peers still agree with the host. (A hero's `level` and the dungeon's `level` are different
    keys in different places: one in each hero, one in the snapshot and the map.) Protocol
    `emberdeep/5` added the `ranged`, `second_wind` and `disengage`
    intents, each hero's turn flags (`has_bonus_action`, `has_reaction`, `disengaged`,
    `sneak_used`) and `second_wind` uses, each creature's `has_reaction` and `ranged` attack, and
    the events `ranged_attack`, `opportunity_attack`, `save`, `second_wind`, `second_wind_back`
    and `disengage`. Protocol `emberdeep/4` added the `rest` intent, each hero's `hit_die` and
    `hit_dice`, and the world (`setting`, `secrets_known`) in snapshots. Protocol `emberdeep/3` added `hero` to the hello and the character-creation
    fields to heroes in snapshots.
  - `_rpc_intent(intent)`: forwarded to `GameState.handle_intent(sender_id, intent)`, only from
    accepted peers.
- Chat and pings (protocol `emberdeep/9`, 0.10.0 T3): RPCs of their own on the autoload `Chatter`
  (`scripts/net/chatter.gd`, at `/root/Chatter` on every peer), so `Net`'s traffic is unchanged.
  Friend → host (`any_peer`, reliable): `_rpc_say(text)` and `_rpc_ping(kind, x, y)`. Host → friends
  (`authority`, reliable): `_rpc_chat({peer, name, color, text, kind})` and
  `_rpc_pinged({peer, name, color, kind, x, y, level})` to every accepted peer, and
  `_rpc_refused(what, reason)` to the sender alone. The host checks each: an accepted peer (T2's
  lobby may widen this: `Chatter.peer_allowed`, `Chatter.recipients`), a string trimmed to 200
  characters with control characters turned to spaces, a known kind (`foe`, `open`, `go`, `help`,
  `careful`) on whole-number square the party has seen, and a sliding-window rate limit per peer
  (`Chatter.CHAT_BURST` 5 lines per 10 s, `PING_BURST` 3 pings per 5 s; the host's own lines too).
  The sender's name and colour come from the host (the first hero that peer owns), never from the
  message. **Chat is not a game intent:** it never goes through `GameState.handle_intent()`, is never
  recorded (replays are the same with or without it), is not in the game's log, never reaches the GM
  (no `gm_event`; the GM's history, story and prompt hold none of it) and is not saved. Offline
  (hot-seat) a line is a note on this screen and a ping is drawn at once.
  `scripts/net-scenarios.sh chat_ping` checks delivery to every peer, the limits and the GM's input.
- Spectating (0.10.0 T3): a hero at 0 HP sends no rules intents. The client doesn't send them
  (`Net.send_intent()` asks `Spectate.client_allows()`), and the host refuses any that come
  (`Spectate.host_refuses()` at the top of `GameState.handle_intent()`, after recording, so a replay
  refuses them the same way); a downed hero may still `say` to the GM, the host's `debug` ops and the
  question `spell_options` pass, and a dying (not dead) hero may `arm_inspiration` for its death saves.
  A player whose heroes are all down keeps getting snapshots, follows a living hero's view and can
  chat and ping (`net-scenarios.sh spectate`).
- Host → clients (`authority`, reliable): `_rpc_snapshot(snapshot)` to accepted peers only, at
  most once per frame; the map is included only when `map_version` changed. A client counts as
  joined once it has the map; that first snapshot restarts its log and event numbering
  (`apply_snapshot(s, fresh)`), since it may have seen higher ones in an earlier game.
  A delve with a world adds `setting` (its id) and `secrets_known` to the snapshot, so clients
  name rooms and potions the same way from their own copy of `game/data/settings/` (creature
  names travel with the creatures). A classic delve leaves both keys out and a snapshot without
  them means the classic dungeon. Both keys came with protocol `emberdeep/4` (with short rests),
  so host and friends always agree on what a snapshot holds.
  `_rpc_rejected(reason)` as above.
- Agreement check: `GameState.view_hash()` hashes heroes, monsters, items, mode, initiative,
  turn, round, the map and the world. Clients can compute it (they have no dice, so not `state_hash()`);
  `/hash` prints both, and `scripts/net-test.sh` compares it across peers.
- Security: the host checks that the sender owns the hero in every intent, ignores peers whose
  hello didn't pass, and trims names to 24 characters. Object decoding stays off (Godot
  default). The UI escapes BBCode.

Firewall: open UDP 24565 (or your `[net] port`) for the game and UDP 24566 for discovery on
the host.

## Testing

`scripts/net-test.sh` (also in CI): a headless host with two hot-seat heroes and two headless
friends on 127.0.0.1 (one by IP, one by `localhost:port`), all played by the smoke bot. It checks
that every peer ends both rounds with the same party (names, owners), heroes (species and class),
room count, view hash and builds (max HP, AC, scores, weapon), that each friend got the class
and species it asked for and that Ann's hand-picked build (`--build=JSON`: point buy, her own
background increase and skills) arrived whole and survives the new delve,
that the host's new delve reaches both friends, that a friend with `--fake-version` is refused
with a readable reason and never gets a hero, and that both friends return to the menu when the
host quits. The flags it uses are in [DEBUG.md](DEBUG.md).

`scripts/net-scenarios.sh` (also in CI) adds a party of 6 over three delves, a friend whose game
dies on their turn in a fight and who comes back, a friend joining mid-fight, and a cheating
friend; each ends with every peer agreeing and the host's recording replaying to its exact
state hash. `scripts/net-soak.sh` runs them all with delayed, lost and reordered packets
(`tc netem`). How this follows industry practice, and Clumsy / Network Link Conditioner for
Windows and macOS: [TESTING.md](TESTING.md).

## Steam integration plan

1. Add **GodotSteam** (GDExtension build matching Godot 4.6; pin the version, since its
   networking APIs changed to Steam IDs in later releases).
2. `SteamInit` at startup with the app id (480 "Spacewar" for development).
3. Host: create a lobby (friends-only), set lobby data `proto=emberdeep/9` (`Net.PROTOCOL`). Clients: join from
   the friend list / invite overlay.
4. Create a Steam `MultiplayerPeer` (from GodotSteam) instead of ENet, and assign it to
   `multiplayer.multiplayer_peer`. Nothing else in `Net` or `GameState` changes, because all
   game traffic is already RPCs over the high-level API.
5. Use Steam persona names for hero names; Steam rich presence "Exploring depth 4".
6. Test matrix: Linux↔Linux, Linux↔Windows (Proton), Steam Deck.

## Later

- Delta snapshots (or `MultiplayerSynchronizer`) once state grows.
- Reconnect: keep a disconnected hero for N minutes and reattach by Steam id / name (today a
  friend who drops loses their hero and rejoins as a new one).
- Spectators (no hero).
- Host migration is out of scope: the host owns the GM and the model.
