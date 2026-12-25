# Changelog

All notable changes to Emberdeep. The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/)
and versions follow [Semantic Versioning](https://semver.org/) (0.x: anything may still change).

## [Unreleased]

### Added
- Short rests (SRD 5.2.1): Z (LB) out of a fight, with no creature near and no ally dying; every
  hurt hero spends Hit Point Dice (die + Constitution modifier, at least 1 each). A level-1 hero
  has one; they come back with a new delve. The GM is told (`short_rest` event).
- `scripts/playtest.sh`: bots play seeded games for parties of 2-4 and every class mix and print
  a balance table (rooms reached, rounds per fight, damage, potions, rests, wipes by depth, causes
  of death). `docs/TESTING.md`.

### Changed
- Balance, tuned with the playtest bots (`balance.json` notes say why): two starting potions,
  monsters in 40% of rooms (was 45%), CR budget 1/8 + 3/32 per depth (was 1/4 + 1/8, so CR 1/2
  creatures arrive at depth 4, not 2), groups at most 1.5 budgets of CR (was 2). Parties of 2 / 3
  / 4 now survive 8 rooms in 80 / 97 / 99% of bot games (was 64 / 80 / 97%); see
  `docs/DESIGN_NOTES.md` (Balance playtests).
- Save format 4 (heroes carry `hit_die` and `hit_dice`; old saves migrate with a full pool) and
  protocol `emberdeep/4`. Replays recorded before this run but no longer verify (heroes have
  new fields).

## [0.3.0] - 2026-12-25 - Heroes, creatures and a world to grow into

### Added
- Character creation: the four SRD 5.2.1 classes (Fighter, Rogue, Cleric, Wizard), four species
  and four backgrounds, built from the standard array; chosen in the menu, sent by friends when
  they join, kept across a restart. Sneak Attack, Expertise, Halfling Luck, Alert, Savage Attacker.
- Multiplayer scenarios (`scripts/net-scenarios.sh`): a party of 6, a friend crashing on their turn
  and rejoining, joining mid-fight, a cheating client; every host recording must replay exactly.
  `scripts/net-soak.sh` runs them under lag and packet loss. `docs/TESTING.md`.
- Design notes (`docs/DESIGN_NOTES.md`): tone, game-master principles from open guides, ranked
  recommendations, and four original settings drawn from public-domain folklore
  (`game/data/settings/`, not yet used in play).
- A roadmap toward "a good indie game" with checkable steps (`docs/ROADMAP.md`).
- 18 more SRD 5.2.1 creatures (23 in all, CR 1/8 to 2): Kobold Warrior, Stirge, Cultist, Bandit,
  Giant Centipede, Giant Bat, Grimlock, Hobgoblin Warrior, Shadow, Gray Ooze, Darkmantle, Ghoul,
  Giant Spider, Animated Armor, Bugbear Warrior, Ghast, Gelatinous Cube, Ogre, each with its SRD
  page and a placeholder token.
- `group_cr_factor` (balance.json): a room's monster group stays within twice the depth's CR budget.

### Changed
- Every monster checked against the SRD 5.2.1; the Giant Rat now has its SRD numbers (Dex 16, Bite +5, 1d4+3).
- Protocol `emberdeep/3` and save format 3 (old saves migrate). Replays recorded before 0.3.0
  run but no longer verify, because the default hero is now built from the SRD rules.
- The host drops a friend who stops answering after 12 s instead of ENet's 30 s.

### Removed
- The placeholder Orc: the SRD 5.2.1 has no Orc stat block.

## [0.2.0] - 2026-12-25 - Play with friends

### Added
- LAN / direct-IP play that holds up for a group: the host's side panel shows the address friends
  should type; joining takes `ip`, `ip:port`, host names and IPv6; a 12 s connect timeout with advice;
  a version handshake that turns away different builds with a readable reason; a party cap
  (`max_party`, default 6); `[net] port` setting.
- Hosting with hot-seat heroes too, so a couch group and LAN friends share one game.
- After a party wipe the host presses R and everyone still connected starts a new delve together.
- Friends go back to the menu, with the reason, when the host quits or the connection drops.
- Usable Potions of Healing (SRD 5.2.1, 2d4+2): Q / RB drinks one, or gives it to a dying ally
  next to you; every hero starts with one (`starting_items`).
- Windows (`.exe`) and macOS (universal `.app`) builds beside Linux: `scripts/export-all.sh`;
  tagging `v*` builds all three in CI and attaches them to a GitHub Release.
- `scripts/net-test.sh`: a headless host plus bot friends play two delves and must agree on the
  whole state; runs in CI. Players' guide: `docs/PLAY_WITH_FRIENDS.md`.

### Fixed
- The CI build job never ran on tags (the workflow only listened to branch pushes).
- A client that rejoined after an earlier game could drop the new host's log lines.
- `/hash` crashed on clients.

## [0.1.0] - M0 skeleton

First playable skeleton: door-driven dungeon, SRD combat, AI game master, hot-seat and LAN, saves,
replays, art and sound pipeline.
