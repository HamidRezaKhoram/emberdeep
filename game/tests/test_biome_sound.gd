class_name BiomeSoundTests
extends RefCounted
## 0.12.0 T4, the sound of the biomes (docs/ASSETS.md "Biome sound"): every biome's music and
## ambience name resolves through AudioDirector's fallback chain, most specific first, for every
## world; the crossfade starts on `biome_changed` (and the stairs, and a load mid-level), takes
## BIOME_CROSSFADE, honours the buses and never stacks on rapid changes; the stand-in beds are
## small seamless loops listed in the manifest; nothing the sound does changes the rules' state.
## Run from test_main.gd: BiomeSoundTests.run(self).

## The contract's biomes (/home/claude/briefs/biome-contract.md): 5 shared + 12 of the worlds.
const SHARED: Array[String] = ["cellars", "overgrown", "mines", "crypt", "fungal_deep"]
const WORLD_BIOMES := {
	"hollow_hill": ["root_hollows", "barrows", "under_court"],
	"merehall": ["howes", "sea_caves", "drowned_hall"],
	"saltmill": ["ice_graves", "black_river", "mill_deeps"],
	"spindlefell": ["old_workings", "warrens", "sump"],
}
const TMP := "user://test_biome_sound/"


static func run(t: Node) -> void:
	_test_chain(t)
	_test_every_biome_resolves(t)
	_test_beds(t)
	await _test_crossfade(t)
	await _test_stairs_and_load(t)


static func all_biomes() -> Array[String]:
	var out: Array[String] = SHARED.duplicate()
	for w in WORLD_BIOMES:
		for b in WORLD_BIOMES[w]:
			out.append(str(b))
	return out


static func _worlds() -> Array:
	var out: Array = [""]
	for w in WORLD_BIOMES:
		out.append(w)
	for w in GameData.settings.keys():
		if not w in out:
			out.append(w)
	return out


## The order of the chain: the world's biome, the world, the shared biome, the default.
static func _test_chain(t: Node) -> void:
	t.check(AudioDirector.music_stems("hollow_hill", "explore", "barrows") == (["music/hollow_hill/barrows/explore",
		"music/hollow_hill/explore", "music/barrows/explore", "music/explore"] as Array[String]),
		"biome sound: a world's music looks for its biome's folder, then the world's, the biome's, the default")
	t.check(AudioDirector.music_stems("", "combat", "mines") == (["music/mines/combat", "music/combat"] as Array[String]),
		"biome sound: the classic dungeon's music: the biome's folder, then the default")
	t.check(AudioDirector.music_stems("merehall", "explore") == (["music/merehall/explore", "music/explore"] as Array[String]),
		"biome sound: no biome, the chain of 0.4.0 (the world's, then the default)")
	t.check(AudioDirector.bed_stems("saltmill", "ice_graves") == (["ambience/saltmill/ice_graves", "ambience/ice_graves"] as Array[String]),
		"biome sound: a biome's bed: the world's override first, then ambience/<biome>")
	t.check(AudioDirector.bed_stems("", "overgrown") == (["ambience/overgrown"] as Array[String]) and AudioDirector.bed_stems("", "").is_empty(),
		"biome sound: the classic dungeon's bed is ambience/<biome>; no biome, no bed")
	# the `music` / `ambience` names of Biomes.info() may be a stem, a file or a path; the id is tried after
	t.check(AudioDirector.names_from("res://audio/ambience/drip_cave.ogg", "mines", "ambience") == (["drip_cave", "mines"] as Array[String])
		and AudioDirector.names_from("", "mines", "music") == (["mines"] as Array[String])
		and AudioDirector.names_from("music/mines", "mines", "music") == (["mines"] as Array[String]),
		"biome sound: a biome's sound name is read as a stem, a file or a path, then its id")
	t.check(AudioDirector.music_stems("spindlefell", "explore", "sump").size() == 4 and AudioDirector.biome_names("sump", "ambience")[0] == "sump",
		"biome sound: names come from Biomes.info() (%s)" % str(Biomes.info("sump")))
	# the most specific file wins: a scratch library under user://
	var ad := AudioDirector.new()
	ad.assets = AssetLibrary.new(TMP, true)
	_write_wav(TMP + "music/explore.wav")
	_write_wav(TMP + "music/mines/explore.wav")
	_write_wav(TMP + "music/hollow_hill/explore.wav")
	_write_wav(TMP + "music/hollow_hill/barrows/explore.wav")
	_write_wav(TMP + "ambience/mines.wav")
	_write_wav(TMP + "ambience/saltmill/mines.wav")
	t.check(ad.resolve_biome("hollow_hill", "barrows", "explore") == "music/hollow_hill/barrows/explore"
		and ad.resolve_biome("hollow_hill", "root_hollows", "explore") == "music/hollow_hill/explore"
		and ad.resolve_biome("hollow_hill", "mines", "explore") == "music/hollow_hill/explore"
		and ad.resolve_biome("", "mines", "explore") == "music/mines/explore"
		and ad.resolve_biome("", "crypt", "explore") == "music/explore"
		and ad.resolve_biome("", "crypt", "combat") == "",
		"biome sound: the most specific music file wins, down to the default (silence when none)")
	t.check(ad.resolve_biome("saltmill", "mines", "ambience") == "ambience/saltmill/mines" and ad.resolve_biome("", "mines", "ambience") == "ambience/mines"
		and ad.resolve_biome("", "sump", "ambience") == "",
		"biome sound: a world's own bed wins over the shared one")
	ad.free()


## The pass criterion: for every world (and the classic dungeon) and every biome of the contract,
## the music of each track and the ambience bed resolve to a file through the chain.
static func _test_every_biome_resolves(t: Node) -> void:
	var ad := AudioDirector.new()
	var missing: Array = []
	var pairs := 0
	for w in _worlds():
		for b in all_biomes():
			pairs += 1
			for what in ["ambience", "explore", "combat", "defeat"]:
				if ad.resolve_biome(str(w), b, what) == "":
					missing.append("%s/%s/%s" % [w, b, what])
	t.check(missing.is_empty() and pairs == _worlds().size() * 17,
		"biome sound: every biome's music and ambience resolves through the chain, in every world (%d pairs; missing %s)" % [pairs, str(missing)])
	# every biome a world can show (Biomes.all_for) and every level's biome is one of them
	var unknown: Array = []
	for w in _worlds():
		for b in Biomes.all_for(str(w)):
			if not b in all_biomes():
				unknown.append(b)
		for lv in range(1, 7):
			for s in [1, 2, 3, 77]:
				var b := Biomes.of(str(w), lv, s)
				if ad.resolve_biome(str(w), b, "ambience") == "":
					unknown.append("%s L%d %s" % [w, lv, b])
	t.check(unknown.is_empty(), "biome sound: every level of every world has a biome with a bed %s" % str(unknown))
	ad.free()


## The stand-in beds: one per biome, small, mono, seamless loops, in the manifest as generated.
static func _test_beds(t: Node) -> void:
	var m := SoundManifest.open()
	var bad: Array = []
	for b in all_biomes():
		var rel := "ambience/%s.wav" % b
		var path := AudioDirector.AUDIO_DIR + rel
		if not FileAccess.file_exists(path):
			bad.append(b + " (no file)")
			continue
		var bytes := FileAccess.get_file_as_bytes(path)
		var s := AudioStreamWAV.load_from_buffer(bytes)
		if s == null or s.stereo or bytes.size() > 400 * 1024 or s.get_length() < 4.0:
			bad.append("%s (%d bytes, %s s)" % [b, bytes.size(), s.get_length() if s != null else -1.0])
		if not m.files.has(rel) or str(m.files[rel].get("license", "")) != "own":
			bad.append(b + " (not in the manifest)")
		# seamless: the last sample runs into the first with no jump bigger than the loop's own steps
		if s != null and s.format == AudioStreamWAV.FORMAT_16_BITS:
			var d := s.data
			var n := d.size() / 2
			var first := d.decode_s16(0)
			var last := d.decode_s16((n - 1) * 2)
			var biggest := 0
			for i in range(1, mini(n, 4000)):
				biggest = maxi(biggest, absi(d.decode_s16(i * 2) - d.decode_s16(i * 2 - 2)))
			if absi(first - last) > maxi(biggest, 300):
				bad.append("%s (a click at the loop: %d)" % [b, absi(first - last)])
	t.check(bad.is_empty(), "biome sound: every biome has a stand-in bed: mono, small, seamless, in the manifest %s" % str(bad))
	var total := 0
	for b in all_biomes():
		total += FileAccess.get_file_as_bytes(AudioDirector.AUDIO_DIR + "ambience/%s.wav" % b).size()
	t.check(total < 4 * 1024 * 1024, "biome sound: the beds together stay small (%d KB)" % (total / 1024))


## The crossfade: starts on biome_changed, lasts BIOME_CROSSFADE, plays on the Ambience and
## Music buses without touching their volumes, and a burst of changes never stacks.
static func _test_crossfade(t: Node) -> void:
	GameState.new_game(5151, ["Ann"], 1)
	var ad := AudioDirector.new()
	t.add_child(ad)
	var hash_before := GameState.state_hash()
	var bus := AudioServer.get_bus_index("Ambience")
	var bus_db := AudioServer.get_bus_volume_db(bus)
	ad.on_played({"type": "biome_changed", "from": "", "to": "cellars", "level": 1})
	t.check(ad.biome_id == "cellars" and ad.fading("bed") and ad.playing_count("bed") == 1 and ad.loudest("bed").bus == "Ambience",
		"biome sound: biome_changed starts the bed's fade on the Ambience bus")
	await t.get_tree().create_timer(0.5).timeout
	var mid: float = ad.loudest("bed").volume_db
	t.check(ad.fading("bed") and mid > -60.0 and mid < AudioDirector.BED_DB, "biome sound: the fade takes about 2 s (at 0.5 s: %.1f dB)" % mid)
	# a burst: four changes in one frame, then more across frames
	for b in ["mines", "overgrown", "crypt", "fungal_deep"]:
		ad.on_played({"type": "biome_changed", "from": ad.biome_id, "to": b, "level": 3})
		t.check(ad.playing_count("bed") <= 2, "biome sound: a burst of biome changes keeps at most two bed players (%s: %d)" % [b, ad.playing_count("bed")])
	var most := 0
	for b in ["sea_caves", "howes", "sump", "warrens", "black_river"]:
		ad.on_played({"type": "biome_changed", "from": ad.biome_id, "to": b, "level": 2})
		await t.get_tree().process_frame
		most = maxi(most, ad.playing_count("bed"))
	t.check(most <= 2 and ad.biome_id == "black_river", "biome sound: changes across frames don't stack either (most %d)" % most)
	await t.get_tree().create_timer(AudioDirector.BIOME_CROSSFADE + 0.3).timeout
	var p := ad.loudest("bed")
	t.check(ad.playing_count("bed") == 1 and not ad.fading("bed") and p != null and absf(p.volume_db - AudioDirector.BED_DB) < 0.1,
		"biome sound: after the fade one bed plays, at BED_DB (%s)" % (str(p.volume_db) if p != null else "none"))
	var same_stream := p.stream
	ad.set_biome("black_river")
	t.check(not ad.fading("bed") and ad.loudest("bed").stream == same_stream, "biome sound: the same biome again changes nothing")
	# the music keeps going where the new biome has none of its own, and crossfades where it has
	ad.assets = AssetLibrary.new(TMP, true)
	ad._play_music("explore")
	await t.get_tree().create_timer(1.2).timeout
	var tune := ad.loudest("music")
	ad.on_played({"type": "biome_changed", "from": "black_river", "to": "crypt", "level": 4})
	t.check(not ad.fading("music") and ad.loudest("music") == tune, "biome sound: a biome with no music of its own keeps the track playing")
	ad.on_played({"type": "biome_changed", "from": "crypt", "to": "mines", "level": 3})
	t.check(ad.fading("music") and ad.playing_count("music") == 2, "biome sound: a biome with its own music crossfades the track (music/mines/explore)")
	# a cut instead of a fade (crossfade_scale 0, for a future "no crossfade" setting)
	ad.crossfade_scale = 0.0
	ad.on_played({"type": "biome_changed", "from": "mines", "to": "cellars", "level": 1})
	t.check(not ad.fading("music") and ad.playing_count("music") == 1, "biome sound: crossfade_scale 0 cuts at once")
	t.check(is_equal_approx(AudioServer.get_bus_volume_db(bus), bus_db), "biome sound: the crossfade leaves the bus volumes (the player's settings) alone")
	t.check(GameState.state_hash() == hash_before, "biome sound: nothing the sound does changes the rules' state hash")
	ad.queue_free()


## The stairs and a load mid-level: a real descent into the world's second biome, then a save
## loaded by a fresh AudioDirector, which fades the level's bed in.
static func _test_stairs_and_load(t: Node) -> void:
	var ad := AudioDirector.new()
	t.add_child(ad)
	GameState.game_event.connect(ad.on_game_event)
	GameState.new_game(4242, ["Ann"], 1, [], "hollow_hill")
	await t.get_tree().process_frame
	t.check(ad.biome_id == Biomes.of("hollow_hill", 1, GameState.world_seed) and ad.biome_id == "root_hollows" and ad.playing_count("bed") == 1,
		"biome sound: a new game starts its first level's bed (%s)" % ad.biome_id)
	t.check(ad.loudest("music") != null, "biome sound: a new game starts the explore music")
	var g := GameState.dungeon
	var tries := 0
	while g.stairs == DungeonGenerator.NO_STAIRS and tries < 300 and not g.doors.is_empty():
		var ks: Array = g.doors.keys()
		ks.sort()
		g.open_door(ks[tries % ks.size()])
		tries += 1
	GameState.monsters.clear()
	GameState._monster_at_tile.clear()
	GameState._awake_ids.clear()
	GameState.players[GameState.player_order[0]]["pos"] = g.stairs
	GameState.handle_intent(1, {"type": "descend", "actor": GameState.player_order[0]})
	t.check(GameState.dungeon_level == 1, "biome sound: the party went down the stairs")
	var h := GameState.state_hash()
	# T1 emits biome_changed on the stairs; the Presenter plays it after the descent (STUB: faked here)
	ad.on_played({"type": "descend", "actor": GameState.player_order[0], "level": 2})
	ad.on_played({"type": "biome_changed", "from": "root_hollows", "to": "barrows", "level": 2})
	t.check(ad.biome_id == "barrows" and ad.fading("bed") and ad.playing_count("bed") <= 2,
		"biome sound: the stairs into the barrows crossfade the bed (descend and biome_changed together: one fade)")
	t.check(GameState.state_hash() == h, "biome sound: the stairs' sound leaves the state hash as it was")
	# a load mid-level: a fresh director hears the level's biome, faded in
	var saved := GameState.to_save()
	var ad2 := AudioDirector.new()
	t.add_child(ad2)
	GameState.game_event.connect(ad2.on_game_event)
	t.check(GameState.load_save(saved) == "", "biome sound: the save loads")
	await t.get_tree().process_frame
	t.check(ad2.biome_id == "barrows" and ad2.fading("bed") and ad2.playing_count("bed") == 1,
		"biome sound: a game loaded mid-level fades in its level's bed (%s)" % ad2.biome_id)
	t.check(GameState.state_hash() == h, "biome sound: loading with the sound on keeps the state hash")
	GameState.game_event.disconnect(ad.on_game_event)
	GameState.game_event.disconnect(ad2.on_game_event)
	ad.queue_free()
	ad2.queue_free()


static func _write_wav(path: String) -> void:
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var s := AudioStreamWAV.new()
	s.format = AudioStreamWAV.FORMAT_16_BITS
	s.mix_rate = 11025
	var d := PackedByteArray()
	d.resize(11025 * 2)   # one second of silence
	s.data = d
	s.save_to_wav(path)
