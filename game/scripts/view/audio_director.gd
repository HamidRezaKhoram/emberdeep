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

const AUDIO_DIR := "res://audio/"
const VOICES := 8                 # sound effects that can overlap
const CROSSFADE := 1.0            # seconds
const BUSES := ["Music", "SFX", "Ambience"]

var assets := AssetLibrary.new(AUDIO_DIR)
var focus_id := ""                # the hero whose room sets the ambience
var _voices: Array[AudioStreamPlayer] = []
var _next_voice := 0
var _music: Array[AudioStreamPlayer] = []   # two players, for crossfades
var _music_track := ""
var _music_key := ""              # track and world: a new world's delve restarts the music
var _ambience: Array[AudioStreamPlayer] = []
var _ambience_track := ""
var _rng := RandomNumberGenerator.new()   # picks variants; view-only, never the game's dice


func _ready() -> void:
	for bus in BUSES:
		if AudioServer.get_bus_index(bus) < 0:
			AudioServer.add_bus()
			AudioServer.set_bus_name(AudioServer.bus_count - 1, bus)
	for i in VOICES:
		_voices.append(_player("SFX"))
	for i in 2:
		_music.append(_player("Music"))
		_ambience.append(_player("Ambience"))
	_rng.randomize()


func apply_volumes(cfg: ConfigFile) -> void:
	_set_volume("Master", float(cfg.get_value("audio", "master", 1.0)))
	_set_volume("Music", float(cfg.get_value("audio", "music", 0.8)))
	_set_volume("SFX", float(cfg.get_value("audio", "sfx", 1.0)))
	_set_volume("Ambience", float(cfg.get_value("audio", "ambience", 0.7)))


## Connect to Presenter.played.
func on_played(ev: Dictionary) -> void:
	play_sfx(sound_for(ev, GameState.players.has(str(ev.get("actor", ev.get("attacker", ""))))))
	match ev.get("type"):
		"reset", "combat_end", "descend":
			_play_music("explore")
		"combat_start":
			_play_music("combat")
		"party_fallen":
			_play_music("defeat")
		"moved", "spawned":
			if ev.get("actor") == focus_id:
				_update_ambience()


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
	if entry.get("kind") == "gm":
		play_sfx(["gm_speak"])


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
		"opportunity_attack", "second_wind", "second_wind_back", "disengage", "action_surge", "dash", "steady_aim", "divine_spark", "uncanny_dodge":
			out.append(str(ev["type"]))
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
		p.play()
		return n
	return ""


func _play_music(track: String) -> void:
	var stems := music_stems(GameState.setting_id, track)
	var key := track + "|" + GameState.setting_id
	if key == _music_key:
		return
	_music_track = track
	_music_key = key
	_crossfade(_music, _first_sounds(stems))


## Music files for a track, most specific first: the world's own, then the plain one.
static func music_stems(setting_id: String, track: String) -> Array[String]:
	var out: Array[String] = []
	if setting_id != "":
		out.append("music/%s/%s" % [setting_id, track])
	out.append("music/" + track)
	return out


## Ambience files for a room kind ("well room" -> well_room), most specific first.
static func ambience_stems(setting_id: String, kind: String) -> Array[String]:
	var k := kind.replace(" ", "_")
	var out: Array[String] = []
	if setting_id != "":
		out.append("ambience/%s/%s" % [setting_id, k])
	out.append("ambience/" + k)
	return out


func _first_sounds(stems: Array[String]) -> Array:
	for st in stems:
		var found := assets.sounds(st)
		if not found.is_empty():
			return found
	return []


func _update_ambience() -> void:
	if not GameState.players.has(focus_id) or GameState.dungeon == null:
		return
	var rid := GameState.dungeon.room_at(GameState.players[focus_id]["pos"])
	if rid < 0:
		return   # corridors keep the last room's ambience
	var stems := ambience_stems(GameState.setting_id, str(GameState.dungeon.rooms[rid]["kind"]))
	if stems[0] == _ambience_track:
		return
	_ambience_track = stems[0]
	_crossfade(_ambience, _first_sounds(stems))


## Music and ambience repeat; a file's own loop setting is overridden.
static func set_looping(stream: AudioStream, looping: bool) -> void:
	if stream is AudioStreamOggVorbis:
		(stream as AudioStreamOggVorbis).loop = looping
	elif stream is AudioStreamWAV:
		var w := stream as AudioStreamWAV
		w.loop_mode = AudioStreamWAV.LOOP_FORWARD if looping else AudioStreamWAV.LOOP_DISABLED
		w.loop_begin = 0
		w.loop_end = roundi(w.get_length() * w.mix_rate) if looping else 0


## Fades the playing one of a pair out and the other in with `streams` (or to silence).
func _crossfade(pair: Array[AudioStreamPlayer], streams: Array) -> void:
	var out := pair[0] if pair[0].playing else pair[1]
	var into := pair[1] if out == pair[0] else pair[0]
	if not out.playing and streams.is_empty():
		return   # silence to silence: nothing to fade
	var tw := create_tween().set_parallel(true)
	if out.playing:
		tw.tween_property(out, "volume_db", -60.0, CROSSFADE)
		tw.chain().tween_callback(out.stop)
	if not streams.is_empty():
		into.stream = streams[_rng.randi() % streams.size()]
		set_looping(into.stream, pair != _music or _music_track != "defeat")
		into.volume_db = -60.0
		into.play()
		tw.tween_property(into, "volume_db", 0.0, CROSSFADE)


func _player(bus: String) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.bus = bus
	add_child(p)
	return p


func _set_volume(bus: String, linear: float) -> void:
	var i := AudioServer.get_bus_index(bus)
	if i >= 0:
		AudioServer.set_bus_volume_db(i, linear_to_db(clampf(linear, 0.0, 1.0)))
