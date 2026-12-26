class_name TitleScreen
extends UiScreen
## The title screen: the game's name, a line of tone, and the ways in.
##
##   main page:  Continue (when there is a quick save) · Play here · Host for friends ·
##               Join a friend · Settings | Credits (one row) · Quit
##   sub page (0.9.0 T4, DESIGN_NOTES 9.3 "Menus"):
##               the hero card on the left (HeroCard: the live paper doll, name, species,
##               class, background and key numbers; a button per part that opens the
##               creator on that step; Make your hero; Quick build; shared by all three)
##               + for Play and Host: the world cards (Random, Classic and each world: its
##               name, tone and what it is based on) and "The table" (heroes on this
##               screen, seed, game master)
##               + for Join: "Find a table" (games on your network, an address)
##               + for Host (0.10.0 T2): "Continue with friends", the saved delves (SaveGame.list_saves():
##               each a card with its world, level and party) and a button that opens the table
##               for the one picked (host_continue_requested); "Open the table" opens the lobby
##
## main.gd owns what the buttons do (it connects the signals) and keeps its old names
## for the fields (name_edit, heroes_spin, seed_edit, provider_option, ip_edit,
## lan_list, menu_status), so command-line sessions and tests drive the same widgets. The
## hero is picked with select_choice() (and pick_class/species/background()), the world with
## select_world() / world_choice(). New options for a new game go in `game_options` (shown
## for Play and Host). The hero card's buttons open the HeroCreator (hero_creator.gd) over
## the page: character creation by hand, in steps.

signal play_requested
signal host_requested
signal join_requested(address: String)
signal continue_requested
signal settings_requested
signal credits_requested
signal quit_requested
signal host_continue_requested(slot: String)   # 0.10.0 T2: Host > Continue with friends, a saved delve

const TAGLINE := "Pull up a stool by the fire. The deep is still being written."
const HERO_CARD_WIDTH := 380.0
const TABLE_WIDTH := 740.0

var cfg: ConfigFile
var mode := ""   # "" (main page), "play", "host" or "join"

# hero card
var name_edit: LineEdit
var hero_view: HeroCard
var part_buttons := {}       # creator step id ("looks", "species", "class", "background") -> Button
## The hero's class, species and background (ids); the rest of the build is `custom`.
var choice_ids := {"class": "", "species": "", "background": ""}
var build_label: Label
var customize_button: Button
var looks: Dictionary = {}   # 0.9.0: how the hero looks (Looks), remembered in settings ([player] looks); {}: the hero's defaults
var quick_build_button: Button
var creator: HeroCreator
## The hand-picked parts of the hero (Character.CUSTOM_KEYS), or {} for the quick
## (suggested) build; remembered in settings as [player] build.
var custom: Dictionary = {}
var _opened_from: Variant = 0   # the step the creator opened on (focus goes back to its button)
# the table (play and host)
var game_card: Control
var hero_card: Control
var table_column: VBoxContainer   # the world card above the table card
var world_card: Control
var world_grid: GridContainer
var world_cards := {}            # "random", "" (classic) or a setting id -> ChoiceCard
var world_id := "random"
var game_options: VBoxContainer
var heroes_spin: SpinBox
var seed_edit: LineEdit
var provider_option: OptionButton
var provider_note: Label
var host_note: Label
# continue with friends (host, 0.10.0 T2)
var saves_card: Control
var saves_box: VBoxContainer
var save_cards := {}             # slot -> ChoiceCard
var save_slot := ""              # the save picked
var continue_friends_button: Button
var saves_dir := SaveGame.DIR    # where the saves are listed from (the ui-shots use a folder of their own)
# find a table (join)
var join_card: Control
var lan_list: ItemList
var lan_empty: Label
var ip_edit: LineEdit
# shared
var menu_status: Label
var continue_button: Button
var play_button: Button
var host_button: Button
var join_button: Button
var settings_button: Button
var credits_button: Button
var quit_button: Button
var main_page: VBoxContainer
var sub_page: VBoxContainer
var sub_heading: Label
var back_button: Button
var start_button: Button
var flow: HFlowContainer   # the cards: side by side when they fit, else one above the other
var tagline: Label
var title_label: Label
var title_gap: Control
var version_label: Label
var margin: MarginContainer
var scroll: ScrollContainer


func _init(config: ConfigFile) -> void:
	super()
	cfg = config
	mouse_filter = Control.MOUSE_FILTER_STOP
	var bg := TextureRect.new()
	bg.texture = UiTheme.vignette()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.stretch_mode = TextureRect.STRETCH_SCALE
	bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	add_child(bg)
	margin = MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(margin)
	scroll = ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	margin.add_child(scroll)
	var center := CenterContainer.new()
	center.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	center.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.add_child(center)
	var col := VBoxContainer.new()
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	center.add_child(col)

	title_label = label(col, "Emberdeep", "Title")
	var title := title_label
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	tagline = label(col, TAGLINE, "Tagline")
	var tag := tagline
	tag.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title_gap = Control.new()
	sized(title_gap, Vector2(0, 18))
	col.add_child(title_gap)

	_build_main_page(col)
	_build_sub_page(col)

	menu_status = Label.new()
	menu_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	menu_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	menu_status.theme_type_variation = "Status"
	sized(menu_status, Vector2(560, 0))
	col.add_child(menu_status)
	version_label = label(col, "v%s  ·  Esc or B goes back" % ProjectSettings.get_setting("application/config/version", "?"), "Note")
	version_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	creator = HeroCreator.new()
	add_child(creator)
	ui_scale_changed.connect(creator.set_ui_scale)
	creator.done.connect(_on_creator_done)
	creator.closed.connect(_on_creator_closed)
	show_main()


func _build_main_page(col: VBoxContainer) -> void:
	main_page = VBoxContainer.new()
	main_page.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	main_page.add_theme_constant_override("separation", 6)
	ui_scale_changed.connect(func(sc: float): main_page.add_theme_constant_override("separation", roundi(6 * sc)))
	col.add_child(main_page)
	continue_button = button(main_page, "Continue", func(): continue_requested.emit(), "LargePrimary")
	continue_button.tooltip_text = "Pick up your quick save (F5 saves during a game)."
	play_button = button(main_page, "Play here", func(): show_sub("play"))
	play_button.tooltip_text = "Alone, or hot-seat: up to four heroes take turns on this screen."
	host_button = button(main_page, "Host for friends", func(): show_sub("host"))
	host_button.tooltip_text = "Open a table on your network (or the internet, by address) for friends to join."
	join_button = button(main_page, "Join a friend", func(): show_sub("join"))
	join_button.tooltip_text = "Sit down at a friend's table."
	var row := HBoxContainer.new()   # Settings and Credits share a row: the page stays short
	main_page.add_child(row)
	settings_button = button(row, "Settings", func(): settings_requested.emit())
	credits_button = button(row, "Credits", func(): credits_requested.emit())
	credits_button.tooltip_text = "Who made the game, the rules it uses, and the licenses."
	quit_button = button(main_page, "Quit", func(): quit_requested.emit())
	for b in [play_button, host_button, join_button, settings_button, credits_button, quit_button]:
		b.theme_type_variation = "Large"   # 0.9.0 T4: the ways in in the 20 px label style
	for b in [continue_button, play_button, host_button, join_button, quit_button]:
		sized(b, Vector2(340, 44))
	for b in [settings_button, credits_button]:
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sized(b, Vector2(166, 44))


func _build_sub_page(col: VBoxContainer) -> void:
	sub_page = VBoxContainer.new()
	col.add_child(sub_page)
	sub_heading = label(sub_page, "", "Heading")
	sub_heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	flow = HFlowContainer.new()
	flow.alignment = FlowContainer.ALIGNMENT_CENTER
	sub_page.add_child(flow)
	resized.connect(_fit_flow)
	ui_scale_changed.connect(func(_s): _fit_flow())
	resized.connect(_fit_height)
	ui_scale_changed.connect(func(_s): _fit_height())
	_build_hero_card(flow)
	_build_game_card(flow)
	_build_join_card(flow)
	var gap := Control.new()
	sized(gap, Vector2(0, 6))
	sub_page.add_child(gap)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	sub_page.add_child(row)
	back_button = button(row, "Back", show_main, "Large")
	start_button = button(row, "", _on_start, "LargePrimary")
	sized(back_button, Vector2(150, 44))
	sized(start_button, Vector2(260, 44))


## The hero card (0.9.0 T4): the live hero (HeroCard: doll, name, species, class, background,
## key numbers), the name, a button per creator step that changes a part (Looks, Species,
## Class, Background), Make your hero (the creator from its first step) and Quick build.
## Remembered in settings ([player] class, species, background, build, looks).
func _build_hero_card(flow: Control) -> void:
	hero_view = HeroCard.new()
	hero_card = hero_view
	ui_scale_changed.connect(hero_view.set_ui_scale)
	sized(hero_view, Vector2(HERO_CARD_WIDTH, 0))
	flow.add_child(hero_view)
	var box := hero_view.body
	var name_row := HBoxContainer.new()
	box.add_child(name_row)
	box.move_child(name_row, 0)
	label(name_row, "Your name")
	name_edit = LineEdit.new()
	name_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_row.add_child(name_edit)
	name_edit.text = str(cfg.get_value("player", "name"))
	name_edit.max_length = 24
	name_edit.text_changed.connect(func(_t): update_build_label())
	var parts := GridContainer.new()
	parts.columns = 2
	box.add_child(parts)
	for step in ["looks", "species", "class", "background"]:
		var b := button(parts, "", open_creator.bind(step), "Small")
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.clip_text = true
		part_buttons[step] = b
	var build_row := HBoxContainer.new()
	box.add_child(build_row)
	customize_button = button(build_row, "Make your hero...", open_creator.bind(0))
	customize_button.tooltip_text = "Character creation by hand, step by step: looks, species, class, background, ability scores (standard array or point buy), skills, spells."
	quick_build_button = button(build_row, "Quick build", func(): select_choice(Character.suggested(my_choice()["class"]).merged(
		{"species": my_choice()["species"], "background": my_choice()["background"]}, true)))
	quick_build_button.tooltip_text = "The class's suggested build for this species and background (your looks stay)."
	for b in [customize_button, quick_build_button]:
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	build_label = note(box, "")
	var saved_looks = cfg.get_value("player", "looks", {})
	looks = saved_looks if typeof(saved_looks) == TYPE_DICTIONARY and Looks.problem(saved_looks) == "" else {}
	var saved = cfg.get_value("player", "build", {})
	select_choice(Character.choice((saved if typeof(saved) == TYPE_DICTIONARY else {}).merged({"class": cfg.get_value("player", "class", ""),
		"species": cfg.get_value("player", "species", ""), "background": cfg.get_value("player", "background", "")}, true)))


## The worlds (0.9.0 T4): a card each, with its name, a line of its tone and what it is based
## on; Random (picked from the seed) and Classic (the plain dungeon) are cards too. The pick is
## remembered as [world] setting (main.gd saves it).
func _build_world_card(parent: Control) -> void:
	var box := card(parent, "World", 0)
	world_card = box.get_parent()
	world_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	world_grid = GridContainer.new()
	world_grid.columns = 3
	world_grid.add_theme_constant_override("h_separation", 10)
	world_grid.add_theme_constant_override("v_separation", 10)
	box.add_child(world_grid)
	var group := ButtonGroup.new()
	var entries: Array = [["random", "Random", ["A world picked from the seed"], "A random world each delve, picked from the seed."],
		["", "Classic", ["The plain old dungeon", "No world's names or tales"], "The plain old dungeon: the SRD's own names."]]
	var ids: Array = GameData.settings.keys()
	ids.sort()
	for id in ids:
		var w: WorldSetting = GameData.settings[id]
		var lines: Array = [", ".join(w.tone.slice(0, 3))]
		if not w.sources.is_empty():
			lines.append("Based on %s" % str(w.sources[0]["title"]))
		entries.append([id, w.name, lines, w.blurb])
	for e in entries:
		var c := ChoiceCard.new(str(e[0]), str(e[1]), e[2], group)
		c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		c.tooltip_text = str(e[3])
		if c.lines.size() > 1:
			c.lines[1].theme_type_variation = "Caption"
		world_grid.add_child(c)
		world_cards[str(e[0])] = c
		c.picked.connect(_show_rolled_world)   # 0.11.0 T4: the rolled trinket in the world picked
	select_world(str(cfg.get_value("world", "setting", "random")))


func _build_game_card(flow: Control) -> void:
	table_column = VBoxContainer.new()
	flow.add_child(table_column)
	_build_world_card(table_column)
	game_options = card(table_column, "The table", 0)
	_build_saves_card()
	game_card = game_options.get_parent()
	var row := HBoxContainer.new()
	game_options.add_child(row)
	heroes_spin = labeled(column(row), "Heroes on this screen", SpinBox.new())
	heroes_spin.tooltip_text = "Hot-seat: more heroes played on this computer (also when hosting)."
	heroes_spin.min_value = 1
	heroes_spin.max_value = 4
	heroes_spin.value = 1
	seed_edit = labeled(column(row), "World seed", LineEdit.new())
	seed_edit.placeholder_text = "blank = a new world"
	var gm := column(row)
	provider_option = labeled(gm, "Game master", OptionButton.new())
	provider_option.fit_to_longest_item = false   # the card sets the width, not the longest name
	provider_option.clip_text = true
	gm.size_flags_stretch_ratio = 1.6
	for p in SettingsScreen.PROVIDERS:
		provider_option.add_item(p["label"])
	provider_option.select(maxi(0, SettingsScreen.provider_index(str(cfg.get_value("gm", "provider")))))
	provider_option.item_selected.connect(func(_i): _update_provider_note())
	provider_note = note(game_options, "")
	host_note = note(game_options, "")
	_update_provider_note()


func _build_join_card(flow: Control) -> void:
	var box := card(flow, "Find a table", 420)
	join_card = box.get_parent()
	label(box, "Games on your network")
	lan_list = ItemList.new()
	sized(lan_list, Vector2(0, 110))
	lan_list.item_activated.connect(func(i): join_requested.emit(str(lan_list.get_item_metadata(i))))
	box.add_child(lan_list)
	lan_empty = note(box, "Listening for games on your network... A host's game shows up here within a second or two.")
	ip_edit = labeled(box, "Or type the host's address", LineEdit.new())
	ip_edit.placeholder_text = "192.168.1.20, host:port, [IPv6]:port"
	ip_edit.text_submitted.connect(func(t): join_requested.emit(t.strip_edges()))


## The hero card (HERO_CARD_WIDTH) and the table (worlds and options, up to TABLE_WIDTH) sit
## side by side when the table gets at least 420 px (at scale 1), else one above the other;
## the world cards in as many columns (up to 3) as get 200 px each.
func _fit_flow() -> void:
	var s := ui_scale
	var gap := float(flow.get_theme_constant("h_separation"))
	var room := size.x - 2 * 24.0 * s - 24.0   # margins and a scroll bar
	var hero_w := minf(HERO_CARD_WIDTH * s, room)
	var right := minf(TABLE_WIDTH * s, room - hero_w - gap - 4.0)
	var two := right >= 420.0 * s
	if not two:
		right = minf(TABLE_WIDTH * s, room)
	hero_card.custom_minimum_size.x = hero_w
	for c in [table_column, join_card]:
		c.custom_minimum_size.x = right
	var inner := right - 2 * 12.0 * s
	world_grid.columns = clampi(floori((inner + 10.0 * s) / (200.0 * s + 10.0 * s)), 1, 3)
	var each := floorf((inner - 10.0 * s * (world_grid.columns - 1)) / world_grid.columns) - 1.0
	for c in world_grid.get_children():
		c.custom_minimum_size.x = maxf(0.0, each)
	flow.custom_minimum_size.x = (hero_w + gap + right + 4.0) if two else maxf(hero_w, right) + 4.0   # a little slack: the flow wraps at its exact width


# --- pages ------------------------------------------------------------------------

func show_main() -> void:
	mode = ""
	main_page.visible = true
	sub_page.visible = false
	title_label.visible = true
	continue_button.visible = SaveGame.exists(SaveGame.QUICK)
	_fit_height()
	if visible:
		focus_first([continue_button, play_button])


## "play", "host" or "join": the hero card plus that mode's card.
func show_sub(which: String) -> void:
	mode = which
	main_page.visible = false
	sub_page.visible = true
	title_label.visible = false   # room for the cards: the page's own title says where you are
	tagline.visible = false
	title_gap.visible = false
	version_label.visible = true
	table_column.visible = which != "join"
	join_card.visible = which == "join"
	host_note.visible = which == "host"
	if saves_card:
		_fill_saves()
		saves_card.visible = which == "host" and not save_cards.is_empty()
	match which:
		"play":
			sub_heading.text = "Play here"
			start_button.text = "Begin the delve"
		"host":
			sub_heading.text = "Host for friends"
			start_button.text = "Open the table"
			var port := Settings.net_port(cfg)
			host_note.text = "Friends on your network will see your table in their list. Others type your address%s. Only you need a game master's model or key." % ("" if port == Net.GAME_PORT else " and port %d" % port)
		"join":
			sub_heading.text = "Join a friend"
			start_button.text = "Join"
			_update_lan_empty()
	focus_first([lan_list if which == "join" and lan_list.item_count > 0 else start_button, start_button])
	_show_focused.call_deferred()


## The main page shows the full title and tagline when they fit above the buttons;
## on a short window at a big UI scale, the small title alone (no scrolling to Quit).
func _fit_height() -> void:
	if mode != "":
		return
	title_label.theme_type_variation = "Title"
	title_label.visible = true
	for c in [tagline, title_gap, version_label]:
		c.visible = true
	var room := size.y - 2 * margin.get_theme_constant("margin_top")
	if title_label.get_parent().get_combined_minimum_size().y > room:
		title_label.theme_type_variation = "TitleSmall"
		for c in [tagline, title_gap, version_label]:
			c.visible = false
	if title_label.get_parent().get_combined_minimum_size().y > room:
		title_label.visible = false   # a short window at a big scale: the ways in come first


## Scrolls the focused control into view once the page has its layout (big UI scales
## on small windows scroll; controller players must see where they are).
func _show_focused() -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	var f := get_viewport().gui_get_focus_owner()
	if f and scroll.is_ancestor_of(f):
		scroll.ensure_control_visible(f)


func _on_start() -> void:
	match mode:
		"play": play_requested.emit()
		"host": host_requested.emit()
		"join":
			var address := ip_edit.text.strip_edges()
			if address.is_empty() and not lan_list.get_selected_items().is_empty():
				address = str(lan_list.get_item_metadata(lan_list.get_selected_items()[0]))
			if address.is_empty():
				menu_status.text = "Pick a game from the list, or type the host's address."
				return
			join_requested.emit(address)


func _unhandled_input(event: InputEvent) -> void:
	if not is_visible_in_tree() or creator.visible:
		return
	if UiScreen.is_back(event) and mode != "":
		show_main()
		get_viewport().set_input_as_handled()


## Called when the title comes back (after a game, or from Settings).
func reopen(status: String = "") -> void:
	visible = true
	if status != "":
		menu_status.text = status
	if mode == "":
		show_main()
	else:
		show_sub(mode)


# --- hero -------------------------------------------------------------------------

## Shows `choice` (clamped first): its class, species and background, its hand-picked
## parts (if any) as the build, its looks (if it has any).
func select_choice(choice: Dictionary) -> void:
	var ch := Character.choice(choice)
	for k in choice_ids:
		choice_ids[k] = str(ch[k])
	custom = {}
	for k in Character.CUSTOM_KEYS:
		if ch.has(k):
			custom[k] = ch[k]
	if ch.has("kit_roll"):
		custom["kit_roll"] = ch["kit_roll"]   # 0.11.0 T4: the creator's roll for the starting items (saved with the build)
	if ch.has("looks"):
		looks = ch["looks"]
	update_build_label()


## A new class starts from its suggestion (its skills and kits differ, and so do its
## suggested species and background); a new species or background keeps what still fits of
## a hand-picked build.
func pick_class(id: String) -> void:
	select_choice(Character.suggested(id))


func pick_species(id: String) -> void:
	select_choice(my_choice().merged({"species": id}, true))


func pick_background(id: String) -> void:
	select_choice(my_choice().merged({"background": id}, true))


## The hero this player picked: {class, species, background} and any hand-picked
## parts (Character.choice(): what the host will build from our hello).
func my_choice() -> Dictionary:
	return Character.choice(custom.merged(choice_ids, true))


## The hero to play (0.9.0): my_choice() and the looks picked ({}: the hero's defaults), as
## a game, a host and a hello take it (Character.choice keeps looks whose ids are all known).
func my_hero() -> Dictionary:
	return Character.choice(my_choice().merged({"looks": looks}, true)) if not looks.is_empty() else my_choice()


## The hero card from the choice: the doll and numbers, a button per part, the build's line.
func update_build_label() -> void:
	var ch := my_choice()
	var mine := Character.is_custom(ch)
	var cls: GameData.HeroClass = GameData.classes[ch["class"]]
	build_label.text = ("Your build: hand-picked (%s)." % _method_words(ch)) if mine else ("Quick build: the %s's suggested scores, skills and kit." % cls.name)
	quick_build_button.disabled = not mine
	hero_view.show_hero(ch, name_edit.text.strip_edges(), looks, 0)
	part_buttons["looks"].text = "Looks ›"
	part_buttons["species"].text = "Species: %s ›" % GameData.species[ch["species"]].name
	part_buttons["class"].text = "Class: %s ›" % cls.name
	part_buttons["background"].text = "Background: %s ›" % GameData.backgrounds[ch["background"]].name
	for step in part_buttons:
		part_buttons[step].tooltip_text = "Change it in the hero creator (%s step)." % step


static func _method_words(ch: Dictionary) -> String:
	match str(ch.get("method", "")):
		"pointbuy": return "point buy"
		"array": return "standard array"
	return "the suggested scores"


## Character creation by hand, over this page, on `at` (a step index or id: "looks",
## "species", "class", "background"...); Done keeps it, Cancel or Esc drops it.
func open_creator(at: Variant = 0) -> void:
	margin.visible = false
	creator.theme = theme
	creator.set_ui_scale(ui_scale)
	creator.open(my_hero(), at, name_edit.text.strip_edges(), 0)
	_opened_from = at


func _on_creator_done(ch: Dictionary) -> void:
	select_choice(ch)
	_on_creator_closed()


func _on_creator_closed() -> void:
	margin.visible = true
	var back: Control = part_buttons.get(str(_opened_from), customize_button) if typeof(_opened_from) == TYPE_STRING else customize_button
	focus_first([back, customize_button])
	_show_focused.call_deferred()


# --- worlds -----------------------------------------------------------------------

## Picks the world card for "random", "classic" (or ""), or a setting id (unknown: Random).
func select_world(want: String) -> void:
	var id := "" if want == "classic" else want
	if not world_cards.has(id):
		id = "random"
	world_id = id
	for k in world_cards:
		world_cards[k].set_picked(k == id)
	_show_rolled_world(id)


## 0.11.0 T4: the hero card and the creator show the rolled trinket in the picked world.
func _show_rolled_world(id: String) -> void:
	if creator != null:
		creator.world_id = id
	if hero_view != null:
		hero_view.world_id = id
		if not part_buttons.is_empty() and build_label != null:
			update_build_label()


## "random", "" (the classic dungeon) or a setting id: the world the delve uses.
func world_choice() -> String:
	for k in world_cards:
		if world_cards[k].button_pressed:
			world_id = k
	return world_id


func _update_provider_note() -> void:
	provider_note.text = SettingsScreen.PROVIDERS[maxi(0, provider_option.selected)]["short"] + " More in Settings."


func _update_lan_empty() -> void:
	lan_empty.visible = lan_list.item_count == 0


## A host's beacon (Net.lan_game_found).
func add_lan_game(info: Dictionary) -> void:
	var address := str(info["address"])
	var text := "%s's table  ·  %d/%d heroes  ·  %s" % [info.get("name", "?"), int(info.get("players", 0)), int(info.get("max", 0)), address]
	for i in lan_list.item_count:
		if str(lan_list.get_item_metadata(i)) == address:
			lan_list.set_item_text(i, text)
			return
	var idx := lan_list.add_item(text)
	lan_list.set_item_metadata(idx, address)
	_update_lan_empty()


func clear_lan_games() -> void:
	lan_list.clear()
	_update_lan_empty()


# --- continue with friends (0.10.0 T2) ----------------------------------------------

## Host > Continue with friends: the saved delves, each a card (world and level, the party,
## when it was saved), and a button that opens the table for the one picked. Under the table.
func _build_saves_card() -> void:
	saves_box = card(table_column, "Continue with friends", 0)
	saves_card = saves_box.get_parent()
	saves_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	note(saves_box, "Open the table for a saved delve: friends who join from the same computer under the same name take back their heroes.")
	var list := VBoxContainer.new()
	list.name = "saves"
	saves_box.add_child(list)
	continue_friends_button = button(saves_box, "Continue with friends", func():
		if save_slot != "":
			host_continue_requested.emit(save_slot))
	continue_friends_button.tooltip_text = "Open the table for the saved delve picked above."
	saves_card.visible = false


## Fills the saved delves from SaveGame.list_saves(saves_dir); keeps the one picked if it's still there.
func _fill_saves() -> void:
	var list: VBoxContainer = saves_box.get_node("saves")
	for c in list.get_children():
		list.remove_child(c)
		c.queue_free()
	save_cards.clear()
	var group := ButtonGroup.new()
	var first := ""
	for e in SaveGame.list_saves(saves_dir):
		var lines: Array = []
		if str(e["error"]) != "":
			lines.append("Can't be continued: %s." % str(e["error"]))
		else:
			var party: Array = e["party"].map(func(p): return "%s (%s %d)" % [p["name"], str(p["title"]).get_slice(" ", 1) if " " in str(p["title"]) else p["title"], int(p["level"])])
			lines.append(", ".join(party))
			var when := str(e["saved_at"]).replace("T", " ").left(16)
			lines.append("%d hero%s for friends to take back  ·  saved %s" % [int(e["friends"]), "" if int(e["friends"]) == 1 else "es", when])
		var w: String = "the classic dungeon" if str(e["world"]) == "" else (GameData.settings[e["world"]].name if GameData.settings.has(e["world"]) else str(e["world"]))
		var title := "%s  ·  %s, level %d" % [_slot_words(str(e["slot"])), w, int(e["level"])] if str(e["error"]) == "" else _slot_words(str(e["slot"]))
		var c := ChoiceCard.new(str(e["slot"]), title, lines, group)
		c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		c.disabled = str(e["error"]) != ""
		if c.lines.size() > 1:
			c.lines[1].theme_type_variation = "Caption"
		c.picked.connect(func(id: String): save_slot = id)
		list.add_child(c)
		save_cards[str(e["slot"])] = c
		if first == "" and not c.disabled:
			first = str(e["slot"])
	if not save_cards.has(save_slot) or save_cards[save_slot].disabled:
		save_slot = first
	for k in save_cards:
		save_cards[k].set_picked(k == save_slot)
	continue_friends_button.disabled = save_slot == ""


static func _slot_words(slot: String) -> String:
	match slot:
		SaveGame.QUICK: return "Quick save"
		SaveGame.AUTO: return "Autosave"
	return slot.capitalize()
