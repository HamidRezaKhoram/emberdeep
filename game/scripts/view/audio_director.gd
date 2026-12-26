class_name AudioDirector
extends Node
## Plays sound for what the Presenter shows, in sync with the animation. Files are
## found by name under res://audio/ through an AssetLibrary (docs/ASSETS.md); a missing
## file is silence, so sounds can be added one at a time.
##
##   audio/sfx/<event>.wav|ogg        variants: <event>_2, _3 … picked at random
##   audio/music/explore.ogg, combat.ogg, defeat.ogg   crossfaded; all loop but defeat
##   (.wav works too)
##   audio/ambience/<room kind>.ogg   follows the room the focused hero is in
##   A world ("setting") may have its own: music/<setting>/explore.ogg,
##   ambience/<setting>/<room kind>.ogg; missing files fall back to the plain ones.
##   0.12.0: each level is a biome (Biomes.of()). Music looks for music/<world>/<biome>/<track>,
##   then music/<world>/<track>, then music/<biome>/<track>, then music/<track> (music_stems());
##   a biome's ambience bed, ambience/<world>/<biome> then ambience/<biome> (bed_stems()), plays
##   under the room's ambience for the whole level. Both crossfade over BIOME_CROSSFADE on the
##   stairs (`biome_changed`, `descend`) and when a game starts or loads mid-level (on_game_event).
##   audio/sfx/ui_*.wav|ogg           menu sounds, played by a UiSounds child on the "UI" bus
##
## Which file is the owner's, a stand-in or generated: audio/STANDINS.json, read through
## SoundManifest (docs/ASSETS.md). Every name this class can play: sound_names().
## Each play gets a little pitch jitter (pitch_jitter()) from a view-only RNG, so a sound
## heard a hundred times an evening doesn't repeat exactly.

const AUDIO_DIR := "res://audio/"
const VOICES := 8                 # sound effects that can overlap
const CROSSFADE := 1.0            # seconds
const BIOME_CROSSFADE := 2.0      # seconds: a new biome's music and ambience bed (the stairs, a load)
const BED_DB := -3.0              # the biome's ambience bed, under the room's ambience (0 dB)
const BUSES := ["Music", "SFX", "Ambience", "UI"]
## Settings [audio] key -> bus, and the default volume (Settings.DEFAULTS has the same).
const VOLUME_KEYS := {"master": "Master", "music": "Music", "sfx": "SFX", "ambience": "Ambience", "ui": "UI"}
## Pitch jitter (a share of 1.0, either way) for the most-heard sounds; the rest get DEFAULT_JITTER.
## Turn and UI cues stay nearly steady, so they keep meaning the same thing.
const JITTER := {"step": 0.09, "dice_roll": 0.06, "attack_hit": 0.06, "monster_hit": 0.06, "monster_miss": 0.07,
	"attack_miss": 0.07, "woke": 0.05, "door_open": 0.05, "launch_shot": 0.05, "launch_spell": 0.04,
	"monster_die": 0.05, "gm_speak": 0.04, "search": 0.05, "pickup": 0.03,
	"turn_start": 0.0, "your_turn": 0.0, "ui_hover": 0.03, "ui_slide": 0.05}
const DEFAULT_JITTER := 0.02
## Names that may have no file on purpose: each falls back to the next name sound_for() gives,
## or is silent. The test keeps every other name in sound_names() backed by a file.
const OPTIONAL := ["attack_fumble", "launch_spell", "launch_shot", "level_up", "second_wind_back", "short_rest",
	"opportunity_attack", "second_wind", "disengage", "action_surge", "dash", "steady_aim", "divine_spark",
	"uncanny_dodge", "secret_revealed", "trap_found", "trap_disarmed", "trap_triggered",
	"ui_toggle", "ui_slide", "condition_on", "condition_off", "condition_saved", "condition_immune",
	"help", "shove", "turn_undead", "preserve_life", "escape", "trait", "mastery"]

var assets := AssetLibrary.new(AUDIO_DIR)
var focus_id := ""                # the hero whose room sets the ambience
var _voices: Array[AudioStreamPlayer] = []
var _next_voice := 0
var _music: Array[AudioStreamPlayer] = []   # two players, for crossfades
var _music_track := ""
var _music_key := ""              # track and world: a new world's delve restarts the music
var _ambience: Array[AudioStreamPlayer] = []
var _ambience_track := ""
var _bed: Array[AudioStreamPlayer] = []   # 0.12.0: the biome's ambience bed, two players for crossfades
var _bed_track := ""              # the bed's file stem playing ("" = none)
## The biome the sound is set for ("" before a game). View-only: read from GameState, never saved.
var biome_id := ""
## Scales every crossfade: 1.0 as designed, 0.0 cuts at once (for a future "no crossfade" setting
## and fast tests; no setting has one yet).
var crossfade_scale := 1.0
var _fades: Dictionary = {}       # first player's instance id -> its pair's running Tween
var _rng := RandomNumberGenerator.new()   # picks variants and jitter; view-only, never the game's dice
var ui: UiSounds                  # menu sounds for every control in the tree
## The last sound names played (newest last, capped), for tests and the dev gallery.
var played: Array[String] = []


func _ready() -> void:
	ensure_buses()
	ui = UiSounds.new(assets)
	add_child(ui)
	for i in VOICES:
		_voices.append(_player("SFX"))
	for i in 2:
		_music.append(_player("Music"))
		_ambience.append(_player("Ambience"))
		_bed.append(_player("Ambience"))
	_rng.randomize()


## The Music, SFX, Ambience and UI buses (sending to Master), made once if the project has none.
static func ensure_buses() -> void:
	for bus in BUSES:
		if AudioServer.get_bus_index(bus) < 0:
			AudioServer.add_bus()
			AudioServer.set_bus_name(AudioServer.bus_count - 1, bus)


func apply_volumes(cfg: ConfigFile) -> void:
	for key in VOLUME_KEYS:
		_set_volume(VOLUME_KEYS[key], float(cfg.get_value("audio", key, Settings.DEFAULTS["audio"].get(key, 1.0))))


## How much a sound's pitch may wander each time it plays (0.05 = up to 5 % either way).
static func pitch_jitter(sound_name: String) -> float:
	return float(JITTER.get(sound_name, DEFAULT_JITTER))


## Connect to Presenter.played.
func on_played(ev: Dictionary) -> void:
	var names := sound_for(ev, GameState.players.has(str(ev.get("actor", ev.get("attacker", "")))))
	if ev.get("type") == "turn_start" and _is_mine(str(ev.get("actor", ""))):
		names.push_front("your_turn")   # a hero whose hands are on these controls (hot-seat: all)
	play_sfx(names)
	match ev.get("type"):
		"reset", "combat_end":
			_play_music("explore")
		"descend":
			set_biome(biome_of_state())   # also covers a level whose biome_changed never comes
			_play_music("explore")
		"biome_changed":   # 0.12.0 T1's event on the stairs {from, to, level}
			set_biome(str(ev.get("to", "")))
		"combat_start":
			_play_music("combat")
		"party_fallen":
			_play_music("defeat")
		"moved", "spawned":
			if ev.get("actor") == focus_id:
				_update_ambience()


## 0.12.0: connect to GameState.game_event. A "reset" (a new game, a load, a joined friend's
## snapshot) never reaches the Presenter's queue, so the sound learns of it here and, once the
## state is all set (deferred), starts the level's music and biome bed: a game that loads
## mid-level hears its biome, faded in.
func on_game_event(ev: Dictionary) -> void:
	if str(ev.get("type", "")) == "reset":
		_sync_to_state.call_deferred()


func _sync_to_state() -> void:
	set_biome(biome_of_state())
	_play_music(_music_track if _music_track != "" and _music_track != "defeat" else "explore")


## The biome of the level the party is on, from the rules' state (pure reads; Biomes.of()).
static func biome_of_state() -> String:
	if GameState.dungeon == null:
		return ""
	return Biomes.of(GameState.setting_id, GameState.dungeon_level + 1, GameState.world_seed)


## Sets the sound for a biome: its ambience bed and its music crossfade over BIOME_CROSSFADE.
## Idempotent (the same biome again changes nothing) and a fade in progress is replaced, not
## stacked, so a burst of changes leaves at most the two players of each pair playing.
func set_biome(id: String) -> void:
	if id == biome_id:
		return
	biome_id = id
	var stems := bed_stems(GameState.setting_id, id) if id != "" else ([] as Array[String])
	var found := _first_found(stems)
	var stem := str(found[0]) if not found.is_empty() else ""
	if stem != _bed_track:
		_bed_track = stem
		_crossfade(_bed, found.slice(1), BIOME_CROSSFADE, BED_DB)
	if _music_track != "" and _music_track != "defeat":
		_play_music(_music_track, BIOME_CROSSFADE)
	_update_ambience()   # a room ambience that is the bed's own file falls quiet (crypt)


## Connect to Presenter.began: the dice clatter as a hero's roll starts tumbling, and a
## shot or a spell leaves the bow or the hand.
func on_began(ev: Dictionary) -> void:
	play_sfx(roll_sound_for(ev))
	play_sfx(launch_sound_for(ev))


## The sound of a shot or a cantrip leaving: launch_<weapon or spell id> ("launch_fire_bolt",
## "launch_light_crossbow"), then launch_spell or launch_shot. Pure, tested.
static func launch_sound_for(ev: Dictionary) -> Array[String]:
	var out: Array[String] = []
	if str(ev.get("type", "")) in ["ranged_attack", "save"]:
		out.append("launch_" + str(ev.get("with", "")).replace(" ", "_"))
		out.append("launch_spell" if ev.get("spell", ev.get("type") == "save") else "launch_shot")
	return out


## The sound of the dice for an event that rolls one (DiceRoller.roll_of): the heroes'
## rolls only, so a monster round isn't a wall of clatter. Pure, tested.
static func roll_sound_for(ev: Dictionary) -> Array[String]:
	var out: Array[String] = []
	var r := DiceRoller.roll_of(ev)
	if not r.is_empty() and r["by_hero"] and r["kind"] != "heal":
		out.append("dice_roll")
	return out


## Forgets every loaded file (debug F8), so new or edited sounds play next time.
func reload_sounds() -> void:
	assets.clear()


## GM narration arriving (connect to GameState.log_added).
func on_log(entry: Dictionary) -> void:
	var names := log_sound_for(entry)
	if names.is_empty():
		return
	if names[0].begins_with("ui_"):
		ui.play(names)
	else:
		play_sfx(names)


## Refusals in the log ("… has already used their action", "can't reach") sound `ui_error`.
const REFUSALS := ["has already", "can't", "cannot", "has no ", "is not hurt", "too late", "there is no",
	"no one within", "could not", "is for a fight", "is for the heat", "needs a still start", "nothing to save"]
## News in the log (a friend joins or leaves, a save) sounds `ui_ping`.
const NEWS := ["joins the party", "leaves the party", "saved", "loaded."]


## Which sound a log line plays: the GM's words a quill, a refusal `ui_error`, news `ui_ping`.
## Debug lines are quiet. Pure, tested.
static func log_sound_for(entry: Dictionary) -> Array[String]:
	var out: Array[String] = []
	var text := str(entry.get("text", "")).to_lower()
	match entry.get("kind"):
		"gm":
			out.append("gm_speak")
		"system":
			if text.begins_with("[debug]"):
				return out
			for w in REFUSALS:
				if text.contains(w):
					out.append("ui_error")
					return out
			for w in NEWS:
				if text.contains(w):
					out.append("ui_ping")
					return out
	return out


func _is_mine(hero_id: String) -> bool:
	return GameState.players.has(hero_id) and int(GameState.players[hero_id].get("owner", -1)) == Net.local_peer_id()


## Which sound files an event may play, most specific first. `by_hero`: the actor (or
## attacker) is a hero. Pure function, so the mapping is testable and documented here.
static func sound_for(ev: Dictionary, by_hero: bool) -> Array[String]:
	var out: Array[String] = []
	match ev.get("type"):
		"moved":
			if by_hero:
				out.append("step")
		"ranged_attack":
			# the impact: <weapon or spell>_hit|_miss ("fire_bolt_hit"), then as a blow lands
			var with := str(ev.get("with", "")).replace(" ", "_")
			if with != "":
				out.append("%s_%s" % [with, "hit" if ev["hit"] else "miss"])
			out.append_array(sound_for(ev.merged({"type": "attack"}, true), by_hero))
		"save":
			# a creature's saving throw against a hero's spell ("sacred_flame_fail")
			out.append("%s_%s" % [str(ev.get("with", "spell")), "success" if ev["success"] else "fail"])
			out.append("attack_miss" if ev["success"] else "attack_hit")
		"opportunity_attack", "second_wind", "second_wind_back", "disengage", "action_surge", "dash", "steady_aim", "divine_spark", "uncanny_dodge", "help", "shove", "turn_undead", "preserve_life", "escape":
			out.append(str(ev["type"]))
		"trait":
			if ev.get("first", false):
				out.append("trait_%s" % str(ev["trait"]))   # a creature's trick, the first time (pattern trait_<trait>)
				out.append("trait")
		"species_trait":
			out.append("trait")   # 0.9.0: a hero's species trait at work (as a creature's trick sounds)
		"mastery":
			out.append("mastery_%s" % str(ev["mastery"]))   # "mastery_graze"
			out.append("mastery")
		"rider_save":
			out.append("%s_%s" % [str(ev.get("with", "rider")), "success" if ev["success"] else "fail"])
			out.append("check_success" if ev["success"] else "check_fail")
		"level_up":
			out.append("level_up_%d" % int(ev.get("level", 2)))   # a sting per level, then the one for all
			out.append("level_up")
		"feature_back":
			out.append("%s_back" % str(ev.get("feature", "")))
			out.append("second_wind_back")
		"attack":
			if by_hero:
				if not ev["hit"] and int(ev.get("natural", 0)) == 1:
					out.append("attack_fumble")   # a natural 1; falls back to the miss
				out.append("attack_crit" if ev["crit"] else ("attack_hit" if ev["hit"] else "attack_miss"))
				if ev["crit"]:
					out.append("attack_hit")
			else:
				var key := str(ev.get("attacker_key", ""))
				var name := "monster_hit" if ev["hit"] else "monster_miss"
				if key != "":
					out.append("%s_%s" % [name, key])
				out.append(name)
		"monster_die":
			if ev.get("key", "") != "":
				out.append("monster_die_%s" % ev["key"])
			out.append("monster_die")
		"death_save":
			out.append("death_save_success" if ev["success"] else "death_save_fail")
		"healed":
			if str(ev.get("item_id", "")) != "":
				out.append("healed_%s" % ev["item_id"])
			out.append("healed")
		"turn_start":
			if by_hero:
				out.append("turn_start")
		"door_open", "door_blocked", "combat_start", "combat_end", "hero_down", "hero_die", \
		"check_success", "check_fail", "pickup", "woke", "lost_track", "stabilized", "revived", "secret_revealed", "short_rest":
			out.append(str(ev["type"]))
		"door_locked", "lock_picked", "door_forced", "trap_found", "trap_disarmed", "secret_found", "search", "descend":
			out.append(str(ev["type"]))
		"trap_triggered":
			out.append("trap_%s" % str(ev.get("trap", "")))   # a trap's own sound ("trap_hidden_pit"), else the snap
			out.append("trap_triggered")
		"condition_on", "condition_off":   # the storyteller's names below ("condition_on_prone"); none for a hero dropping (hero_down has it)
			if str(ev.get("source", "")) == Conditions.DYING["id"]:
				return out
		"condition_save":
			if ev.get("success", false):
				out.append("condition_saved")
		"condition_immune":
			out.append("condition_immune")
			out.append("attack_miss")
	if out.is_empty():
		out.append_array(item_sounds(ev))   # 0.11.0 T5: items, coins, the peddler
	if out.is_empty():
		# Conditions, spells, concentration, traits, Heroic Inspiration: the storyteller's table
		# (data/rules/storyteller.json) names their sounds, most specific first ("cast_fireball",
		# "cast_evocation", "cast"), so a track's event is matched by data.
		out.append_array(Storyteller.sounds_for(ev))
	return out


## 0.11.0 T5: the sounds of items, coins and the peddler (stand-ins from make-placeholders.py).
const ITEM_SOUNDS: Array[String] = ["item_pickup", "coins", "shop_buy", "shop_sell", "attune", "equip"]
## Item events (the item contract: T2's inventory, T3's peddler) -> their sound, most specific
## first. T3's trade events are shop_buy and shop_sell {actor, key, price_cp, level}.
const ITEM_EVENT_SOUNDS := {
	"item_gained": ["item_pickup", "pickup"], "item_picked_up": ["item_pickup", "pickup"],
	"gold": ["coins"], "equipped": ["equip"], "attuned": ["attune"],
	"shop_buy": ["shop_buy", "coins"], "shop_sell": ["shop_sell", "coins"],
}


## The sound an item event plays (0.11.0 T5): ITEM_EVENT_SOUNDS. A trade is one sound: T3's
## shop_buy / shop_sell plays it, so the item_gained / item_lost and gold that come with it
## (`from` or `to` "peddler") stay quiet; so does the item_gained a floor pickup sends beside its
## item_picked_up, and a pending attunement (only the short rest's is heard).
static func item_sounds(ev: Dictionary) -> Array[String]:
	var type := str(ev.get("type", ""))
	var out: Array[String] = []
	if type in ["item_gained", "gold"] and (str(ev.get("from", "")) in ["shop", "peddler"] or str(ev.get("to", "")) == "peddler"):
		return out
	if type == "item_gained" and str(ev.get("from", "")) == "floor":
		return out
	if type == "attuned" and ev.get("pending", false) == true:
		return out
	for n in ITEM_EVENT_SOUNDS.get(type, []):
		out.append(str(n))
	return out


## Plays the first of `names` that has a file. Returns the name played, or "".
func play_sfx(names: Array[String]) -> String:
	for n in names:
		var streams := assets.sounds("sfx/" + n)
		if streams.is_empty():
			continue
		var p := _voices[_next_voice]
		_next_voice = (_next_voice + 1) % _voices.size()
		p.stream = streams[_rng.randi() % streams.size()]
		p.pitch_scale = 1.0 + _rng.randf_range(-1.0, 1.0) * pitch_jitter(n)
		p.play()
		played.append(n)
		if played.size() > 64:
			played.pop_front()
		return n
	return ""


## Every sound name this class can play, generic ones and fallbacks (not the per-creature,
## per-weapon or per-level names: those are in sound_patterns()). For the dev gallery, the
## manifest test and the census. Sorted.
static func sound_names() -> Array[String]:
	var out: Array[String] = ["step", "attack_hit", "attack_miss", "attack_crit", "attack_fumble", "monster_hit",
		"monster_miss", "monster_die", "death_save_success", "death_save_fail", "healed", "turn_start", "your_turn",
		"door_open", "door_blocked", "combat_start", "combat_end", "hero_down", "hero_die", "check_success",
		"check_fail", "pickup", "woke", "lost_track", "stabilized", "revived", "secret_revealed", "short_rest",
		"door_locked", "lock_picked", "door_forced", "trap_found", "trap_disarmed", "secret_found", "search",
		"descend", "trap_triggered", "level_up", "second_wind_back", "opportunity_attack", "second_wind",
		"disengage", "action_surge", "dash", "steady_aim", "divine_spark", "uncanny_dodge", "dice_roll",
		"help", "shove", "turn_undead", "preserve_life", "escape", "trait", "mastery",
		"launch_spell", "launch_shot", "gm_speak", "ui_hover", "ui_click", "ui_confirm", "ui_back", "ui_toggle",
		"ui_slide", "ui_open", "ui_close", "ui_error", "ui_ping", "condition_saved", "condition_immune",
		"ping", "ping_foe", "ping_open", "ping_go", "ping_help", "ping_careful"]   # 0.10.0 T3: map pings (TableView.sound_for)
	out.append_array(ITEM_SOUNDS)   # 0.11.0 T5
	for n in Storyteller.sound_bases():   # condition_on, cast, concentration_broken, inspired ...
		if not n in out:
			out.append(n)
	out.sort()
	return out


## The templated names, most specific first in sound_for(): <key> is a creature key, <with> a
## weapon or spell id, <item> an item id, <n> a level, <feature> a feature id, <trap> a trap kind.
static func sound_patterns() -> Array[String]:
	var out: Array[String] = ["monster_hit_<key>", "monster_miss_<key>", "monster_die_<key>", "healed_<item>", "level_up_<n>",
		"<with>_hit", "<with>_miss", "<with>_success", "<with>_fail", "launch_<with>", "<feature>_back", "trap_<trap>", "trait_<trait>", "mastery_<mastery>"]
	out.append_array(Storyteller.sound_patterns())   # cast_<spell>, condition_on_<condition> ...
	return out


func _play_music(track: String, secs: float = CROSSFADE) -> void:
	var found := _first_found(music_stems(GameState.setting_id, track, biome_id))
	# the file that would play: a new biome with no music of its own keeps the track going
	var key := "%s|%s|%s" % [track, GameState.setting_id, str(found[0]) if not found.is_empty() else ""]
	if key == _music_key:
		return
	_music_track = track
	_music_key = key
	_crossfade(_music, found.slice(1), secs, 0.0, track != "defeat")


## Music files for a track, most specific first: the world's biome's, the world's own, the
## shared biome's (the classic dungeon's, or a shared biome inside a world), then the plain one.
## `biome`: a biome id; its `music` name (Biomes.info()) is looked for, then the id itself.
static func music_stems(setting_id: String, track: String, biome: String = "") -> Array[String]:
	var out: Array[String] = []
	var names := biome_names(biome, "music", setting_id)
	if setting_id != "":
		for n in names:
			out.append("music/%s/%s/%s" % [setting_id, n, track])
		out.append("music/%s/%s" % [setting_id, track])
	for n in names:
		out.append("music/%s/%s" % [n, track])
	out.append("music/" + track)
	return out


## A biome's ambience bed, most specific first: the world's own, then the shared one
## (ambience/<world>/<name>, ambience/<name>), for its `ambience` name, then its id.
static func bed_stems(setting_id: String, biome: String) -> Array[String]:
	var out: Array[String] = []
	for n in biome_names(biome, "ambience", setting_id):
		if setting_id != "":
			out.append("ambience/%s/%s" % [setting_id, n])
		out.append("ambience/" + n)
	return out


## The names a biome's music or ambience goes by: Biomes.info(id, world)[field] (a name, a stem or a
## path: "res://audio/", the folder and the extension are dropped), then the id. [] for "".
static func biome_names(biome: String, field: String, setting_id: String = "") -> Array[String]:
	if biome == "":
		return [] as Array[String]
	return names_from(str(Biomes.info(biome, setting_id).get(field, "")), biome, field)


## The names for a raw `music` / `ambience` value: the value as a stem, then the id. Pure, tested.
static func names_from(raw: String, biome: String, field: String) -> Array[String]:
	var out: Array[String] = []
	raw = raw.trim_prefix(AUDIO_DIR).trim_prefix(field + "/")
	if raw.get_extension() in AssetLibrary.SOUND_EXTENSIONS:
		raw = raw.get_basename()
	for n in [raw, biome]:
		if n != "" and not n in out:
			out.append(n)
	return out


## Which file a biome's music track or ambience bed plays: the first stem with a file, "" if
## none (silence). Pure but for the file lookup; for tests and the dev gallery.
func resolve_biome(setting_id: String, biome: String, what: String) -> String:
	var stems := bed_stems(setting_id, biome) if what == "ambience" else music_stems(setting_id, what, biome)
	var found := _first_found(stems)
	return str(found[0]) if not found.is_empty() else ""


## Ambience files for a room kind ("well room" -> well_room), most specific first.
static func ambience_stems(setting_id: String, kind: String) -> Array[String]:
	var k := kind.replace(" ", "_")
	var out: Array[String] = []
	if setting_id != "":
		out.append("ambience/%s/%s" % [setting_id, k])
	out.append("ambience/" + k)
	return out


## [stem, stream, stream …] for the first of `stems` with a file, [] if none.
func _first_found(stems: Array[String]) -> Array:
	for st in stems:
		var found := assets.sounds(st)
		if not found.is_empty():
			return [st] + found
	return []


func _update_ambience() -> void:
	if not GameState.players.has(focus_id) or GameState.dungeon == null:
		return
	var rid := GameState.dungeon.room_at(GameState.players[focus_id]["pos"])
	if rid < 0:
		return   # corridors keep the last room's ambience
	var stems := ambience_stems(GameState.setting_id, str(GameState.dungeon.rooms[rid]["kind"]))
	var found := _first_found(stems)
	if not found.is_empty() and str(found[0]) == _bed_track:
		found = []   # the bed already plays this file (a crypt room in the crypt biome)
	var key := stems[0] + ("|bed" if found.is_empty() else "")
	if key == _ambience_track:
		return
	_ambience_track = key
	_crossfade(_ambience, found.slice(1))


## Music and ambience repeat; a file's own loop setting is overridden.
static func set_looping(stream: AudioStream, looping: bool) -> void:
	if stream is AudioStreamOggVorbis:
		(stream as AudioStreamOggVorbis).loop = looping
	elif stream is AudioStreamWAV:
		var w := stream as AudioStreamWAV
		w.loop_mode = AudioStreamWAV.LOOP_FORWARD if looping else AudioStreamWAV.LOOP_DISABLED
		w.loop_begin = 0
		w.loop_end = roundi(w.get_length() * w.mix_rate) if looping else 0


## Fades the playing one of a pair out and the other in with `streams` (or to silence), over
## `secs` (times crossfade_scale; 0 cuts), the new one to `target_db`. A pair's fade still
## running is stopped first: the louder player fades out from where it is, the quieter one is
## cut, so rapid changes never stack more than the pair's two players.
func _crossfade(pair: Array[AudioStreamPlayer], streams: Array, secs: float = CROSSFADE, target_db: float = 0.0, looping: bool = true) -> void:
	var id := pair[0].get_instance_id()
	var old: Tween = _fades.get(id)
	if old != null and old.is_valid():
		old.kill()
	_fades.erase(id)
	var out: AudioStreamPlayer = null
	if pair[0].playing and pair[1].playing:
		out = pair[0] if pair[0].volume_db >= pair[1].volume_db else pair[1]
		(pair[1] if out == pair[0] else pair[0]).stop()
	elif pair[0].playing:
		out = pair[0]
	elif pair[1].playing:
		out = pair[1]
	var into := pair[1] if out == pair[0] else pair[0]
	if out == null and streams.is_empty():
		return   # silence to silence: nothing to fade
	if not streams.is_empty():
		into.stream = streams[_rng.randi() % streams.size()]
		set_looping(into.stream, looping)
	var s := maxf(0.0, secs * crossfade_scale)
	if s <= 0.0:
		if out != null:
			out.stop()
		if not streams.is_empty():
			into.volume_db = target_db
			into.play()
		return
	var tw := create_tween().set_parallel(true)
	_fades[id] = tw
	if out != null:
		tw.tween_property(out, "volume_db", -60.0, s)
	if not streams.is_empty():
		into.volume_db = -60.0
		into.play()
		tw.tween_property(into, "volume_db", target_db, s)
	if out != null:
		tw.chain().tween_callback(out.stop)


## Players of a pair now playing (tests: a burst of biome changes never stacks more than two).
func playing_count(which: String) -> int:
	var pair: Array[AudioStreamPlayer] = {"music": _music, "ambience": _ambience, "bed": _bed}[which]
	return pair.filter(func(p: AudioStreamPlayer): return p.playing).size()


## The pair's loudest playing player, or null (tests, the dev gallery).
func loudest(which: String) -> AudioStreamPlayer:
	var pair: Array[AudioStreamPlayer] = {"music": _music, "ambience": _ambience, "bed": _bed}[which]
	var best: AudioStreamPlayer = null
	for p in pair:
		if p.playing and (best == null or p.volume_db > best.volume_db):
			best = p
	return best


## Whether the pair is mid-fade (tests: the crossfade starts on biome_changed).
func fading(which: String) -> bool:
	var pair: Array[AudioStreamPlayer] = {"music": _music, "ambience": _ambience, "bed": _bed}[which]
	var tw: Tween = _fades.get(pair[0].get_instance_id())
	return tw != null and tw.is_valid() and tw.is_running()


func _player(bus: String) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.bus = bus
	add_child(p)
	return p


func _set_volume(bus: String, linear: float) -> void:
	var i := AudioServer.get_bus_index(bus)
	if i >= 0:
		AudioServer.set_bus_volume_db(i, linear_to_db(clampf(linear, 0.0, 1.0)))
