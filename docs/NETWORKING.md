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
| LAN / direct IP | works | Host: "Host for friends" > "Open the table" (the [lobby](#lobby)). Friends pick it from "Games on your network" (UDP broadcast) or type the address the host's lobby and HUD show. The host may also seat hot-seat heroes ("Heroes on this screen"), so a couch group and remote friends share one game. |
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
  stall a fight on that friend's turn). Since 0.10.0 a friend who drops (or leaves) keeps their
  hero for 10 minutes, "away" ([Reconnect](#reconnect)); with `--away-minutes=0` (debug builds), or
  for a friend whose hello carried no client id, the hero leaves the party at once, as before: if it
  was their turn, it passes on; the others play on, and a friend who comes back gets a fresh hero.
- **Party wipe:** only the host can start again. The host presses R (as offline) and
  `GameState.new_game_with_party()` starts a new delve with the host's heroes plus one fresh hero
  for each friend still connected (`party_for_restart()`), same names and owners. That is a
  `new` start plus recorded `join` inputs, so replays reproduce it. Friends get the new map
  (`map_version` changes) and their new hero, of the same class, species and background; their
  HUD says the host can start a new delve.
- Hero ids change on a restart or when someone leaves; `main.gd` re-picks the hero it controls
  whenever the one it had is gone or isn't owned by this peer.

## Lobby

*0.10.0 T2.* Host for friends > **Open the table** (or **Continue with friends** for a saved
delve) starts hosting and opens the lobby (`LobbyScreen`, `scripts/ui/lobby_screen.gd`); there is
no game yet. A friend whose hello the host accepts sits down: a seat `{name, hero, ready, claim}`
in `Net._seats`, no hero in `GameState` and no snapshot. Everyone sees the same lobby view
(`Net.lobby_view()`, sent with `_rpc_lobby` whenever it changes):

- a hero card per seat (`HeroCard`, compact: the paper doll with its looks, name, species, class,
  background and numbers), the host's own heroes first (always ready, marked "Host"), then the
  friends in the order they sat down, each marked "Ready" or "Not ready yet"; a friend presses
  **I'm ready** / **Not ready after all** (`Net.set_ready()`, `_rpc_ready`);
- the delve's options, picked by the host and shown to friends in words: the world, every slot of
  `LobbyScreen.OPTIONS` (run length short/standard/long and difficulty story/standard/grim/custom,
  default standard), the game master (it runs on the host), and **If a friend drops**: their turns
  pass, or my game plays them (`Net.away_mode`, kept as `[net] away`). The host's picks are
  remembered in settings (`[world] setting`, `[gm] provider`, `[delve] <key>`);
- `chat_slot`, an empty container for the chat panel (0.10.0 T3);
- continuing a save: the saved party, a dim card for each hero whose friend hasn't sat down yet,
  and on each seat that takes back a saved hero, which one.

**Start the delve** is the host's alone and works only when every friend is ready
(`Net.can_start()`; the button says who it waits for). The lobby closes (`Net.close_lobby()`) and
the delve starts with `GameState.new_game_with_party()` for the lobby's party
(`Net.lobby_party()`: the host's heroes, then each seat with its hero), so every friend's hero is a
recorded `join`; the next snapshot carries the map to everyone. A friend who comes after the start
joins at once, as always. The lobby counts toward the party size (host heroes and seats), and a
friend still in the lobby doesn't time out (`_in_lobby`). `--host` on the command line still
starts the delve at once; `--lobby` opens the table instead ([DEBUG.md](DEBUG.md)).

Option API for other tracks: `LobbyScreen.OPTIONS` is `key -> {label, values: [[id, words], ...],
default, tooltip}`; the host's pick is `Net.lobby_options[key]` (also `world`, `gm`, `away`), read
when the delve starts in `main.gd` `_start_lobby_delve()`, where a comment marks the place.

## Reconnect

*0.10.0 T2.* Every install has a client id: 16 random bytes as hex in `user://client_id`
(`Net.client_id()`; `--client-id=X` stands in for another install in debug builds), sent in the
hello. The host keeps only its SHA-256, the **seat key** (`Net.seat_key()`), per peer
(`_peer_keys`) and never sends it on; a hero's key is its owner's (`Net.hero_key()`; the host's own
heroes have none).

- **A friend drops** (a crash, a pulled cable, a clean leave): their heroes stay, marked `away`
  (`GameState.seat(id, owner, true)`, a recorded input), for `Net.AWAY_MINUTES` (10). While away
  only the host may act for the hero (`handle_intent`): in a fight the host passes its turn
  (`end_turn`) or, with "My game plays them", its game plays it with the playtest bot's sensible
  fighting (`Playtest._combat_intent()`), one step every 0.35 s, at most 40 steps a turn
  (`Net.drive_away()`); out of a fight it waits where it stands, and the stairs don't wait for it.
  After 10 minutes it leaves the party (`Net.expire_away()`, a recorded `leave`).
- **Rejoining from the same install and name** (the hello's seat key and name match an away hero)
  takes the same hero back: the same id, XP, level, items, HP and conditions
  (`GameState.seat(id, new_peer, false)`). If the host hasn't noticed the drop yet (the old
  connection is still open), the old connection is closed and the hero handed over.
- **Never another's hero:** a hello whose name matches an away hero but whose seat key doesn't (or
  that has none) is refused: "A hero named Ann is kept for the friend who played them on another
  computer. Join under another name." The same install under another name gets a new hero. A friend
  who is still playing has no seat to take, so a second "Ann" from another install gets a new hero,
  as before 0.10.0. The client id is never in a snapshot, a save or a replay; a save holds only the
  key (`scripts/net-scenarios.sh reconnect` and `save_resume` try both cheats).

## Saves with friends

*0.10.0 T2.* The host saves (F5) out of a fight ("With friends, saves are made out of a fight"),
and autosaves on each new level (`SaveGame.AUTO`, printed as `AUTOSAVE level=N`; no log line, which
would be outside the recorded inputs). A host's save carries `extra.seats`
(`{hero id: {key, name}}`, `Net.save_seats()`): who may come back for which hero.
**Host for friends > Continue with friends** lists every save (`SaveGame.list_saves()`: the world,
the level, the party with each hero's class and level, how many heroes friends may take back) and
opens the table for the one picked (`Net.open_lobby(..., resume)`): the host's seats are the saved
heroes without a key; a friend whose seat key and name match a saved hero takes it back (shown on
their card), another install with that name is refused, and a new name sits down for a new hero.
At the start (`Net.start_resumed()`) the save loads, each claimed hero goes to its friend
(`seat(id, peer, false)`), each unclaimed one waits as nobody's (`seat(id, 0, true)`: its turns pass
or the host's game plays them, and its friend can still come back for it, with no time limit), and
each new seat gets a new hero; the recording starts from the save, so the continued delve replays.
[SAVES.md](SAVES.md#saves-with-friends).

## Protocol


- Transport: Godot high-level multiplayer over `ENetMultiplayerPeer`, UDP, the host's
  `[net] port` (default 24565). `MAX_CONNECTIONS` (10) is above the largest party so a peer
  beyond it can still connect and be told why it can't join. `SceneMultiplayer.server_relay`
  is off: friends talk only to the host and don't learn of each other.
- Discovery: the host broadcasts
  `{"proto":"emberdeep/11","version","name","port","players","max","open"}` (`open`: "lobby" or
  "delve", 0.10.0) once a second to
  `255.255.255.255:24566`; the menu listens on 24566 and lists games of the same protocol.
- Handshake: on connecting, the client sends `_rpc_hello({name, proto, version, hero, client})` with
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
    snapshot back; or, while the lobby is open, a seat and the lobby view; or, from a friend coming
    back, their away hero (`GameState.seat`). Protocol `emberdeep/9` (0.10.0) is one version for four
    tracks. T1 added the delve's shape (snapshots carry `run` `{length, state}` in a run with a goal
    and `threat` once the clock moves; the map's rooms may carry `lair`; heroes and the hello's hero
    may carry a lair's `title`; events `lair_woke`, `lair_felled`, `delve_won`, `delve_over`,
    `delve_closing`, `haven`); T3 Chatter's RPCs (below) and no rules intents from a hero at 0 HP;
    T4 the intent `parley {actor, target?, skill?}`, snapshots' `difficulty` `{id, values}` and
    `parley`, the events `parley` and `mercy`. T2 added the lobby and
    reconnect: the hello's `client` (this install's id, 16-64 hex digits, from `user://client_id`; the
    host keeps its SHA-256 only), the RPCs `_rpc_lobby(view)` (host → friend) and `_rpc_ready(on:
    bool)` (friend → host), the hero key `away` (true while its player is gone; then only the host may
    act for it) and owner 0 (a saved hero no one has claimed yet), the recorded input `seat` (`[seat,
    hero id, owner, away]`), the beacon's `open`, and a hello refused because a hero of that name is
    kept for another install; no new intent or event. Protocol `emberdeep/8` (0.9.0 T5) added species and looks: the hello's hero
    must carry `looks` (refused otherwise, above) and may carry a Goliath's `ancestry` (0.10.0: also a
    Dragonborn's Draconic Ancestry or a Tiefling's Fiendish Legacy; a hello whose `ancestry` isn't a
    played choice of its species is refused, `SpeciesTraits.choice_problem()`); heroes in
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
    accepted peers, and not while the lobby is open.
  - `_rpc_ready(on: bool)` (0.10.0): a friend in the lobby is ready, or not; ignored once the delve
    has started.
- Protocol `emberdeep/11` (0.12.0, one bump for the five tracks): the map's rooms carry `region`
  (their biome), event `biome_changed {from, to, level}` after `descend`, the ten biome creatures'
  keys, heroes may carry `drained` and gear stacks `worn`; a 0.11.0 copy is refused.
- Protocol `emberdeep/10` (0.11.0 T5): heroes may carry `gm_gifts` (the GM's `give_item`); nothing
  else on the wire changes for this track (the other 0.11.0 tracks add theirs to the same version).
- Chat and pings (protocol `emberdeep/9`, 0.10.0 T3): RPCs of their own on the autoload `Chatter`
  (`scripts/net/chatter.gd`, at `/root/Chatter` on every peer), so `Net`'s traffic is unchanged.
  Friend → host (`any_peer`, reliable): `_rpc_say(text)` and `_rpc_ping(kind, x, y)`. Host → friends
  (`authority`, reliable): `_rpc_chat({peer, name, color, text, kind})` and
  `_rpc_pinged({peer, name, color, kind, x, y, level})` to every accepted peer, and
  `_rpc_refused(what, reason)` to the sender alone. The host checks each: an accepted peer or a friend seated in the open lobby (`Net.lobby_peers()`;
  the hooks `Chatter.peer_allowed`, `Chatter.recipients` for tests), a string trimmed to 200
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
  `_rpc_rejected(reason)` as above. `_rpc_lobby(view)` (0.10.0) to every seat whenever the lobby
  changes: `{seats: [{name, hero, ready, host, peer, claim}], options: {world, run_length,
  difficulty, gm, away}, resume: {} or {slot, level, world, saved_at, party: [{id, name, title,
  level, claimed, hero}]}, host_name}`; a friend's copy draws it (`LobbyScreen` clamps every hero
  and looks it shows) and ignores it once in the game.
- Agreement check: `GameState.view_hash()` hashes heroes, monsters, items, mode, initiative,
  turn, round, the map and the world. Clients can compute it (they have no dice, so not `state_hash()`);
  `/hash` prints both, and `scripts/net-test.sh` compares it across peers.
- Security: the host checks that the sender owns the hero in every intent (an away hero: only the
  host), ignores peers whose hello didn't pass, keeps client ids as SHA-256 keys and never sends
  them, refuses a name kept for another install, and trims names to 24 characters. Object decoding stays off (Godot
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
dies on their turn in a fight and who comes back (with no seat kept), a friend joining mid-fight,
cheating friends (spam, bad looks), and since 0.10.0 the lobby (start only when everyone is ready;
the cards agree on every peer; a friend after the start), reconnect (the same hero back after a
crash; another install with the same name refused) and save_resume (the host saves, everyone
quits, the save is continued and both friends take back their heroes); each ends with every peer
agreeing and the host's recording replaying to its exact state hash. `scripts/net-soak.sh` runs them all with delayed, lost and reordered packets
(`tc netem`). How this follows industry practice, and Clumsy / Network Link Conditioner for
Windows and macOS: [TESTING.md](TESTING.md).

## Steam integration plan

1. Add **GodotSteam** (GDExtension build matching Godot 4.6; pin the version, since its
   networking APIs changed to Steam IDs in later releases).
2. `SteamInit` at startup with the app id (480 "Spacewar" for development).
3. Host: create a lobby (friends-only), set lobby data `proto=emberdeep/11` (`Net.PROTOCOL`). Clients: join from
   the friend list / invite overlay.
4. Create a Steam `MultiplayerPeer` (from GodotSteam) instead of ENet, and assign it to
   `multiplayer.multiplayer_peer`. Nothing else in `Net` or `GameState` changes, because all
   game traffic is already RPCs over the high-level API.
5. Use Steam persona names for hero names; Steam rich presence "Exploring depth 4".
6. Test matrix: Linux↔Linux, Linux↔Windows (Proton), Steam Deck.

## Later

- Delta snapshots (or `MultiplayerSynchronizer`) once state grows.
- Reconnect over Steam: the seat key from the Steam id instead of `user://client_id`.
- Spectators (no hero).
- Host migration is out of scope: the host owns the GM and the model.
