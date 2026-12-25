# Changelog

All notable changes to Emberdeep. The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/)
and versions follow [Semantic Versioning](https://semver.org/) (0.x: anything may still change).

## [Unreleased]

### Added
- 18 more SRD 5.2.1 creatures (23 in all, CR 1/8 to 2): Kobold Warrior, Stirge, Cultist, Bandit,
  Giant Centipede, Giant Bat, Grimlock, Hobgoblin Warrior, Shadow, Gray Ooze, Darkmantle, Ghoul,
  Giant Spider, Animated Armor, Bugbear Warrior, Ghast, Gelatinous Cube, Ogre, each with its SRD
  page and a placeholder token.
- `group_cr_factor` (balance.json): a room's monster group stays within twice the depth's CR budget.

### Changed
- Every monster checked against the SRD 5.2.1; the Giant Rat now has its SRD numbers (Dex 16, Bite +5, 1d4+3).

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
