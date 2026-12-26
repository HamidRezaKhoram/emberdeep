class_name Spectate
extends RefCounted
## Watching while down or dead (ROADMAP 0.10.0 T3, "Spectate"). A player whose heroes are all at
## 0 HP (dying, stable or dead) follows a living hero's view, cycles to the next with the
## switch_hero key (Tab, pad X), and keeps the turn bar, the chat and the pings. They send no
## rules intents: this machine doesn't send them (client_allows(), checked by Net.send_intent())
## and the host refuses any that come (refuses(), at the top of GameState.handle_intent(), after
## the intent is recorded, so a replay refuses it the same way). Talking to the game master
## (`say`), the host's own dev ops (`debug`) and the question `spell_options` stay open, and a
## dying hero (not yet dead) may still ready Heroic Inspiration for its death saves.

## What a hero at 0 HP may still send.
const DOWN_OK := ["say", "debug", "spell_options"]
const DYING_OK := ["arm_inspiration"]

## The host's counts (tests, scripts/net-scenarios.sh spectate): intents from heroes at 0 HP
## refused, and those let through (talk, dev ops, a dying hero's Inspiration). View-only
## numbers: nothing in the game reads them.
static var refused_count := 0
static var down_passed := 0


## GameState.handle_intent()'s check: refuses() and counts.
static func host_refuses(hero: Dictionary, kind: String) -> bool:
	var no := refuses(hero, kind)
	if no:
		refused_count += 1
	elif int(hero.get("hp", 1)) <= 0:
		down_passed += 1
	return no


## The host's check: true when `hero` is at 0 HP and `kind` is a rules intent it may not send.
static func refuses(hero: Dictionary, kind: String) -> bool:
	if int(hero.get("hp", 1)) > 0 or kind in DOWN_OK:
		return false
	if kind in DYING_OK and not hero.get("dead", false):
		return false
	return true


## This machine's check before it sends `intent`: false for a rules intent from a hero at 0 HP
## (the host would refuse it). Intents for heroes this machine can't see go to the host's check.
static func client_allows(gs: Node, intent: Dictionary) -> bool:
	var id := str(intent.get("actor", ""))
	if not gs.players.has(id):
		return true
	return not refuses(gs.players[id], str(intent.get("type", "")))


## True when the heroes `peer` owns are all at 0 HP and someone else's hero still stands.
static func spectating(gs: Node, peer: int) -> bool:
	if gs.game_over:
		return false
	var mine := 0
	var standing_other := false
	for id in gs.player_order:
		var h: Dictionary = gs.players[id]
		if int(h["owner"]) == peer:
			mine += 1
			if int(h["hp"]) > 0:
				return false
		elif int(h["hp"]) > 0:
			standing_other = true
	return mine > 0 and standing_other


## The living heroes one may watch, in party order (any owner).
static func watchable(gs: Node) -> Array:
	return gs.player_order.filter(func(id): return int(gs.players[id]["hp"]) > 0)


## The hero to watch after `current` (`by` = 1 next, -1 previous); keeps `current` while it
## stands and by is 0; "" when no one stands.
static func next_watch(gs: Node, current: String, by: int = 1) -> String:
	var list := watchable(gs)
	if list.is_empty():
		return ""
	var i := list.find(current)
	if i < 0:
		return str(list[0])
	return str(list[posmod(i + by, list.size())])
