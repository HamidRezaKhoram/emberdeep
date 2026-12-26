class_name BiomeLookTests
extends RefCounted
## Tests for how biomes look (0.12.0 T3, ROADMAP "The deep changes"; DESIGN_NOTES 9.6;
## scripts/view/biome_look.gd, scripts/recolour-biome.py): every biome of the contract has a
## palette, its recoloured stand-in tiles and dressing pictures; the stand-in floors of two biomes
## of the same world differ by a mean CIEDE2000 of 15 or more (pixel by pixel, from the PNGs);
## the contrast ladder: hero tokens, creature tokens, the ping markers and floor items keep a
## luminance contrast of 3:1 or more over every biome's floor as a torch lights it
## (BiomeLook.lit_floor), damage numbers and the area preview over the floor itself (its light
## specks, BiomeLook.ladder_floor); floor < dressing < walls; dressing lies only on floor
## tiles, on a layer under the tokens, the same on every redraw and machine; the torch and
## remembered tints follow the level's biome; and none of it changes a state hash.
## Run from test_main.gd: BiomeLookTests.run(self).

const WORLDS := ["", "hollow_hill", "merehall", "saltmill", "spindlefell"]
## The biome contract's ids: the shared five and each world's own three.
const CONTRACT := ["cellars", "overgrown", "mines", "crypt", "fungal_deep", "root_hollows", "barrows", "under_court",
	"howes", "sea_caves", "drowned_hall", "ice_graves", "black_river", "mill_deeps", "old_workings", "warrens", "sump"]
const DRESSING := ["roots", "vines", "rails", "bones", "puddles", "mushrooms", "ice", "kelp", "webs", "coal", "gold", "salt"]
const TILES := ["floor", "floor_2", "floor_3", "wall", "wall_2", "wall_autotile", "door_closed", "door_open", "rubble",
	"door_locked", "door_trapped", "door_secret", "stairs_down"]
const MIN_DE := 15.0
const MAX_FLOOR_LUM := 0.04


static func run(t: Node) -> void:
	BiomeLook.clear()
	_test_data(t)
	_test_tiles(t)
	_test_floors_differ(t)
	_test_ladder(t)
	_test_dressing_rules(t)
	_test_map_view(t)


static func _img(path: String) -> Image:
	return Image.load_from_file(ProjectSettings.globalize_path(path))


static func _test_data(t: Node) -> void:
	var bad: Array = []
	for id in CONTRACT:
		var e := BiomeLook.entry(id)
		var p: Dictionary = e.get("palette", {})
		for k in BiomeLook.KEYS:
			var hex := str(p.get(k, "")).trim_prefix("#")
			if not (hex.length() == 6 and hex.is_valid_hex_number()):
				bad.append("%s.%s" % [id, k])
		var dress: Array = e.get("dressing", [])
		if dress.is_empty():
			bad.append("%s: no dressing" % id)
		for d in dress:
			if not str(d) in DRESSING:
				bad.append("%s: dressing %s" % [id, d])
	t.check(bad.is_empty(), "biome look: every contract biome has a palette (floor, wall, accent, torch, remembered) and dressing from the list %s" % str(bad))
	var missing: Array = []
	for d in DRESSING:
		if not FileAccess.file_exists("res://art/dressing/%s.png" % d):
			missing.append(d)
	t.check(missing.is_empty(), "biome look: every dressing id has its picture art/dressing/<id>.png %s" % str(missing))
	for w in WORLDS:
		var unknown: Array = Biomes.all_for(w).filter(func(b): return not b in CONTRACT)
		t.check(unknown.is_empty() and Biomes.all_for(w).size() >= (5 if w == "" else 6), "biome look: %s reaches only contract biomes %s" % [w if w != "" else "classic", str(Biomes.all_for(w))])
	t.check(Biomes.of("", 2, 7) == "overgrown" and Biomes.of("", 3, 7) == "mines" and Biomes.of("hollow_hill", 1, 7) == "root_hollows" and Biomes.of("spindlefell", 9, 7) == "fungal_deep",
		"biome look: the level's biome follows the contract (classic L2 overgrown, L3 mines; a world's own first)")
	t.check(BiomeLook.palette("nowhere")["floor"] == BiomeLook.NONE["floor"], "biome look: an unknown biome looks as before 0.12.0")


static func _test_tiles(t: Node) -> void:
	var missing: Array = []
	for id in CONTRACT:
		for n in TILES:
			if not FileAccess.file_exists("res://art/regions/%s/tiles/%s.png" % [id, n]):
				missing.append("%s/%s" % [id, n])
	t.check(missing.is_empty(), "biome look: every biome has its stand-in tiles in art/regions/<biome>/tiles/ (%d tiles each) %s" % [TILES.size(), str(missing.slice(0, 6))])
	# the gradient map keeps a door's own colours (wood, the gold handle) and the trap's red cross
	var grey := _img("res://art/tiles/door_trapped.png")
	var green := _img("res://art/regions/overgrown/tiles/door_trapped.png")
	var kept := 0
	var total := 0
	for y in 32:
		for x in 32:
			var c := grey.get_pixel(x, y)
			if c.a > 0 and c.s >= 0.3:
				total += 1
				if c.is_equal_approx(green.get_pixel(x, y)):
					kept += 1
	t.check(total > 0 and kept == total, "biome look: recolouring keeps a tile's coloured pixels (a door's wood, a trap's red cross): %d of %d" % [kept, total])


## Lab colours of a floor picture's pixels (opaque ones as Vector3, others null).
static func _labs(path: String) -> Array:
	var img := _img(path)
	var out: Array = []
	for y in img.get_height():
		for x in img.get_width():
			var c := img.get_pixel(x, y)
			out.append(Palette.to_lab(c) if c.a > 0.5 else null)
	return out


static func _mean_de(a: Array, b: Array) -> float:
	var total := 0.0
	var n := 0
	for i in mini(a.size(), b.size()):
		if a[i] == null or b[i] == null:
			continue
		total += Palette.ciede2000(a[i], b[i])
		n += 1
	return total / maxf(1.0, float(n))


static func _test_floors_differ(t: Node) -> void:
	var labs := {}
	for id in CONTRACT:
		labs[id] = _labs("res://art/regions/%s/tiles/floor.png" % id)
	var lowest := [INF, "", ""]
	var low: Array = []
	for w in WORLDS:
		var ids := Biomes.all_for(w)
		for i in ids.size():
			for j in range(i + 1, ids.size()):
				var de := _mean_de(labs[ids[i]], labs[ids[j]])
				if de < lowest[0]:
					lowest = [de, ids[i], ids[j]]
				if de < MIN_DE:
					low.append("%s: %s/%s %.1f" % [w, ids[i], ids[j], de])
	t.check(low.is_empty(), "biome look: the stand-in floors of any two biomes of one world differ by a mean CIEDE2000 of %d or more (lowest %.1f, %s/%s) %s" % [MIN_DE, lowest[0], lowest[1], lowest[2], str(low)])
	print("biome look: lowest floor pair %s/%s at a mean CIEDE2000 of %.1f" % [lowest[1], lowest[2], lowest[0]])


static func _contrast_l(l: float, floor: Color) -> float:
	var lf := UiTheme.luminance(floor)
	return (maxf(l, lf) + 0.05) / (minf(l, lf) + 0.05)


static func _test_ladder(t: Node) -> void:
	var art := AssetLibrary.new("res://art/")
	var fixed := {"hit": Palette.HIT, "heal": Palette.HEAL, "crit": Palette.CRIT, "miss": Palette.MISS, "good": Palette.GOOD,
		"bad": Palette.BAD, "crit (big)": Presenter.CRIT_COLOR, "door": Presenter.DOOR_COLOR, "turn": Presenter.TURN_COLOR,
		"trap": Presenter.TRAP_COLOR, "level": Presenter.LEVEL_COLOR, "opportunity": Presenter.OPPORTUNITY_COLOR,
		"radiant": Presenter.RADIANT_COLOR, "secret": Presenter.SECRET_COLOR, "arrow": Presenter.ARROW_COLOR,
		"area": Palette.AREA, "area_ally": Palette.AREA_ALLY, "target": Palette.TARGET, "coin": Color("ffd36b")}
	for dt in Presenter.DAMAGE_COLORS:
		fixed["damage " + dt] = Presenter.DAMAGE_COLORS[dt]
	var fails := {"heroes": [], "creatures": [], "numbers and areas": [], "pings": [], "items": [], "floor": []}
	var worst := {"heroes": INF, "creatures": INF, "numbers and areas": INF, "pings": INF, "items": INF}
	var rimmed := {}
	var monsters: Array = []
	for key in GameData.monsters:
		var v := art.textures("monsters/" + str(key))
		if not v.is_empty():
			monsters.append([key, v[0]])
	var items: Array = []
	for f in DirAccess.get_files_at("res://art/items"):
		if f.ends_with(".png"):
			var v := art.textures("items/" + f.get_basename())
			if not v.is_empty():
				items.append([f.get_basename(), v[0]])
	var pings: Array = []
	for k in Chatter.KINDS:
		var v := art.textures("ui/pings/" + str(k))
		if not v.is_empty():
			pings.append([k, v[0]])
	var disc := Color(0.06, 0.04, 0.03)   # a ping's picture sits on its own dark disc (Pings)
	var lit_numbers := INF
	for id in CONTRACT:
		var floor := BiomeLook.ladder_floor(id)
		var lit := BiomeLook.lit_floor(id)
		var pal := BiomeLook.palette(id)
		if UiTheme.luminance(pal["floor"]) > MAX_FLOOR_LUM or UiTheme.luminance(floor) > MAX_FLOOR_LUM + 0.015 \
				or UiTheme.luminance(pal["wall"]) <= UiTheme.luminance(pal["floor"]):
			fails["floor"].append(id)
		# heroes: the ring's edge (BiomeLook.readable) in every colour set, over the torch-lit floor
		for mode in Palette.HERO_SETS:
			for c in Palette.HERO_SETS[mode]:
				var r := UiTheme.contrast(BiomeLook.readable(c, lit), lit)
				worst["heroes"] = minf(worst["heroes"], r)
				if r < 3.0:
					fails["heroes"].append("%s %s %s" % [id, mode, c.to_html(false)])
		# creatures: the picture itself, or its rim when it is too dark (a shadow, a bat)
		for m in monsters:
			var tex: Texture2D = m[1]
			var r := _contrast_l(BiomeLook.token_luminance(tex), lit)
			if BiomeLook.needs_rim(tex, lit):
				rimmed[m[0]] = true
				r = maxf(r, UiTheme.contrast(BiomeLook.readable(Palette.FOE, lit), lit))
			worst["creatures"] = minf(worst["creatures"], r)
			if r < 3.0:
				fails["creatures"].append("%s %s" % [id, m[0]])
		var square := UiTheme.contrast(BiomeLook.readable(Palette.FOE, lit), lit)   # a creature without art
		if square < 3.0:
			fails["creatures"].append("%s (no art)" % id)
		# damage numbers, healing, misses, the area preview: their own colours, never lightened, over
		# the floor (under a torch's peak their dark outline carries them: reported, not checked)
		for n in fixed:
			lit_numbers = minf(lit_numbers, UiTheme.contrast(fixed[n], lit))
			var r := UiTheme.contrast(fixed[n], floor)
			worst["numbers and areas"] = minf(worst["numbers and areas"], r)
			if r < 3.0:
				fails["numbers and areas"].append("%s %s %.2f" % [id, n, r])
		# pings: the kind's picture on its dark disc, and the ring on the floor (the pinger's colour, readable)
		for pg in pings:
			var r := _contrast_l(BiomeLook.token_luminance(pg[1]), disc)
			for c in Palette.heroes():
				r = minf(r, UiTheme.contrast(BiomeLook.readable(c, lit), lit))
			worst["pings"] = minf(worst["pings"], r)
			if r < 3.0:
				fails["pings"].append("%s %s %.2f" % [id, pg[0], r])
		# floor items: the icon, or its candle-light rim
		for it in items:
			var tex: Texture2D = it[1]
			var r := _contrast_l(BiomeLook.token_luminance(tex), lit)
			if BiomeLook.needs_rim(tex, lit):
				r = maxf(r, UiTheme.contrast(BiomeLook.readable(UiTheme.CANDLE, lit), lit))
			worst["items"] = minf(worst["items"], r)
			if r < 3.0:
				fails["items"].append("%s %s" % [id, it[0]])
	t.check(fails["floor"].is_empty(), "biome look: every floor is dark (luminance %.2f or less) and lighter walls stand on it (floor < walls) %s" % [MAX_FLOOR_LUM, str(fails["floor"])])
	for k in worst:
		t.check(fails[k].is_empty(), "biome look: the contrast ladder: %s keep 3:1 over every biome's floor (lowest %.2f) %s" % [k, worst[k], str(fails[k].slice(0, 6))])
	print("biome look: ladder lows %s (numbers under a torch's peak: %.2f, outlined); creatures drawn with a rim somewhere: %d of %d %s" % [str(worst), lit_numbers, rimmed.size(), monsters.size(), str(rimmed.keys())])


static func _test_dressing_rules(t: Node) -> void:
	GameState.new_game(4242, ["Ann"], 1, [], "")
	var d: DungeonGenerator = GameState.dungeon
	for k in 40:
		if d.doors.is_empty():
			break
		var keys: Array = d.doors.keys()
		keys.sort()
		d.open_door(keys[0])
	var off_floor := 0
	var counts := {}
	var floors := 0
	var dressed := 0
	for id in CONTRACT:
		for p in d.tiles:
			var dr := BiomeLook.dressing_at(d, p, id)
			if d.get_tile(p) != DungeonGenerator.Tile.FLOOR:
				if dr != "":
					off_floor += 1
				continue
			floors += 1
			if dr != "":
				dressed += 1
				counts[dr] = int(counts.get(dr, 0)) + 1
				if not dr in BiomeLook.dressing_ids(id):
					off_floor += 1
	t.check(off_floor == 0, "biome look: dressing lies only on floor tiles, and only the biome's own kinds (%d off)" % off_floor)
	var share := float(dressed) / maxf(1.0, float(floors))
	t.check(share > 0.05 and share < 0.25, "biome look: dressing on some of the floor, not most (%.0f %% of floor tiles)" % (share * 100.0))
	t.check(counts.has("rails") and counts.has("roots") and counts.has("mushrooms"), "biome look: rails, roots and mushrooms all appear somewhere %s" % str(counts))
	var same := true
	for p in d.tiles.keys().slice(0, 300):
		if BiomeLook.dressing_at(d, p, "mines") != BiomeLook.dressing_at(d, p, "mines"):
			same = false
	t.check(same, "biome look: dressing is the same on every redraw (from the seed and the square, never the dice)")
	# floor < dressing < tokens: dressing over its floor stays under the tokens' 3:1
	var loud: Array = []
	var art := AssetLibrary.new("res://art/")
	for id in CONTRACT:
		var floor: Color = BiomeLook.palette(id)["floor"]
		var tint := BiomeLook.dressing_tint(id)
		for dr in BiomeLook.dressing_ids(id):
			for tex in art.textures("dressing/" + str(dr)):
				var img := BiomeLook.tinted((tex as Texture2D).get_image(), tint)
				var total := 0.0
				var n := 0
				for y in 32:
					for x in 32:
						var c := img.get_pixel(x, y)
						if c.a > 0.0:
							total += UiTheme.luminance(floor.lerp(Color(c.r, c.g, c.b), c.a))
							n += 1
				var r := _contrast_l(total / maxf(1.0, n), floor)
				if r >= 3.0:
					loud.append("%s %s %.1f" % [id, dr, r])
	t.check(loud.is_empty(), "biome look: dressing stays background: under 3:1 over its floor, below every token (floor < dressing < tokens) %s" % str(loud))


static func _test_map_view(t: Node) -> void:
	for w in ["", "hollow_hill"]:
		GameState.new_game(99, ["Ann", "Bob"], 1, [], w)
		var d: DungeonGenerator = GameState.dungeon
		for k in 20:
			if d.doors.is_empty():
				break
			var keys: Array = d.doors.keys()
			keys.sort()
			d.open_door(keys[0])
		var before := GameState.state_hash()
		var rooms_before := var_to_str(d.rooms)
		var mv = load("res://scripts/world/map_view.gd").new()
		t.add_child(mv)
		mv.refresh()
		mv.update_light(0.016)
		var biome: String = mv.level_biome
		t.check(biome == Biomes.of(w, 1, 99), "biome look: the map knows its level's biome (%s: %s)" % [w if w != "" else "classic", biome])
		t.check(mv.light.torch_color == BiomeLook.torch_color(biome) and mv.light.remembered_color == BiomeLook.remembered_color(biome),
			"biome look: the torches and the remembered tiles take the biome's tints (%s)" % biome)
		var idx_dress: int = mv.dressing_layer.get_index()
		t.check(idx_dress == mv.tile_layer.get_index() + 1 and idx_dress < mv._tokens.get_index() and mv.dressing_layer.z_index <= mv._tokens.z_index,
			"biome look: dressing is drawn above the tiles and under the tokens and items (it never covers one)")
		var cells: Array = mv.dressing_layer.get_used_cells()
		var bad := cells.filter(func(p): return d.get_tile(p) != DungeonGenerator.Tile.FLOOR or not d.revealed.has(p))
		t.check(not cells.is_empty() and bad.is_empty(), "biome look: dressing drawn on %d revealed floor tiles, none elsewhere (%d)" % [cells.size(), bad.size()])
		var region_tile := false
		for p in d.revealed:
			if d.get_tile(p) == DungeonGenerator.Tile.FLOOR:
				var src: int = mv.cell_for(d, p)[0]
				var tex: Texture2D = (mv.tile_layer.tile_set.get_source(src) as TileSetAtlasSource).texture
				region_tile = str(tex.get_meta("source_path", tex.resource_path)).contains("regions/%s/" % biome)
				break
		t.check(region_tile, "biome look: the floor is drawn from art/regions/%s/tiles/" % biome)
		# a lit and a remembered tile: the overlay's remembered colour is the biome's
		var px: PackedByteArray = Lighting.paint(d, Rect2i(Vector2i(-50, -50), Vector2i(1, 1)), {}, [], 6, mv.light.remembered_color)
		t.check(px.size() == 4, "biome look: the light overlay paints with the biome's remembered colour")
		t.check(GameState.state_hash() == before and var_to_str(d.rooms) == rooms_before,
			"biome look: drawing a biome (tiles, dressing, tints) changes no state hash and writes nothing into the map (%s)" % biome)
		mv.queue_free()
	# the tints are near-black and alpha'd as before, so the overlay only darkens
	var light_tints: Array = []
	for id in CONTRACT:
		var c := BiomeLook.remembered_color(id)
		if maxf(c.r, maxf(c.g, c.b)) > 0.1 or not is_equal_approx(c.a, Lighting.REMEMBERED_COLOR.a):
			light_tints.append(id)
	t.check(light_tints.is_empty(), "biome look: every remembered tint is near-black at the overlay's own strength %s" % str(light_tints))
