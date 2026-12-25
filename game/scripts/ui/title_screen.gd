class_name TitleScreen
extends UiScreen
## The title screen: the game's name, a line of tone, and the ways in.
##
##   main page:  Continue (when there is a quick save) · Play here · Host for friends ·
##               Join a friend · Settings | Credits (one row) · Quit
##   sub page:   "Your hero" card (name, class, species, background, Customize / Quick
##               build; shared by all three)
##               + "The table" card (Play / Host: heroes on this screen, seed, game master)
##               or "Find a table" card (Join: games on your network, an address)
##
## main.gd owns what the buttons do (it connects the signals) and keeps its old names
## for the fields (name_edit, heroes_spin, seed_edit, provider_option, ip_edit,
## lan_list, menu_status, class/species/background options), so command-line sessions
## and tests drive the same widgets. New options for a new game go in `game_options`
## (shown for Play and Host). Customize opens the HeroCreator (hero_creator.gd) over
## the page: character creation by hand.

signal play_requested
signal host_requested
signal join_requested(address: String)
signal continue_requested
signal settings_requested
signal credits_requested
signal quit_requested

const TAGLINE := "Pull up a stool by the fire. The deep is still being written."

var cfg: ConfigFile
var mode := ""   # "" (main page), "play", "host" or "join"

# hero card
var name_edit: LineEdit
var class_option: OptionButton
var species_option: OptionButton
var background_option: OptionButton
var build_label: Label
var customize_button: Button
var looks: Dictionary = {}   # 0.9.0: how the hero looks (Looks), remembered in settings ([player] looks); {}: the hero's defaults
var quick_build_button: Button
var creator: HeroCreator
## The hand-picked parts of the hero (Character.CUSTOM_KEYS), or {} for the quick
## (suggested) build; remembered in settings as [player] build.
var custom: Dictionary = {}
# the table (play and host)
var game_card: Control
var hero_card: Control
var game_options: VBoxContainer
var heroes_spin: SpinBox
var seed_edit: LineEdit
var provider_option: OptionButton
var provider_note: Label
var host_note: Label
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
	continue_button = button(main_page, "Continue", func(): continue_requested.emit(), "Primary")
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
	for b in [continue_button, play_button, host_button, join_button, quit_button]:
		sized(b, Vector2(320, 36))
	for b in [settings_button, credits_button]:
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sized(b, Vector2(150, 36))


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
	back_button = button(row, "Back", show_main)
	start_button = button(row, "", _on_start, "Primary")
	sized(back_button, Vector2(140, 40))
	sized(start_button, Vector2(240, 40))


## Class, species and background (SRD 5.2.1, level 1), remembered in settings
## ([player] class, species, background). Picking a class also picks its suggested
## species and background; change them after. The line below shows the hero you get.
func _build_hero_card(flow: Control) -> void:
	var box := card(flow, "Your hero", 420)
	hero_card = box.get_parent()
	name_edit = labeled(box, "Your name", LineEdit.new())
	name_edit.text = str(cfg.get_value("player", "name"))
	name_edit.max_length = 24
	var row := HBoxContainer.new()
	box.add_child(row)
	class_option = _picker(row, "Class", GameData.classes)
	species_option = _picker(row, "Species", GameData.species)
	background_option = _picker(row, "Background", GameData.backgrounds)
	var build_row := HBoxContainer.new()
	box.add_child(build_row)
	customize_button = button(build_row, "Customize...", open_creator)
	customize_button.tooltip_text = "Character creation by hand: ability scores (standard array or point buy), the background's increase, skills, gear."
	quick_build_button = button(build_row, "Quick build", func(): select_choice(Character.suggested(my_choice()["class"]).merged(
		{"species": my_choice()["species"], "background": my_choice()["background"]}, true)))
	quick_build_button.tooltip_text = "The class's suggested build for this class, species and background."
	for b in [customize_button, quick_build_button]:
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	build_label = note(box, "")
	sized(build_label, Vector2(0, 52))
	var saved_looks = cfg.get_value("player", "looks", {})
	looks = saved_looks if typeof(saved_looks) == TYPE_DICTIONARY and Looks.problem(saved_looks) == "" else {}
	var saved = cfg.get_value("player", "build", {})
	select_choice(Character.choice((saved if typeof(saved) == TYPE_DICTIONARY else {}).merged({"class": cfg.get_value("player", "class", ""),
		"species": cfg.get_value("player", "species", ""), "background": cfg.get_value("player", "background", "")}, true)))
	# A new class starts from its suggestion (its skills and kits differ); a new species
	# or background keeps what still fits of a hand-picked build.
	class_option.item_selected.connect(func(_i): select_choice(Character.suggested(my_choice()["class"])))
	species_option.item_selected.connect(func(_i): select_choice(my_choice()))
	background_option.item_selected.connect(func(_i): select_choice(my_choice()))


func _build_game_card(flow: Control) -> void:
	game_options = card(flow, "The table", 420)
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
	provider_option = labeled(game_options, "Game master", OptionButton.new())
	provider_option.fit_to_longest_item = false   # the card sets the width, not the longest name
	provider_option.clip_text = true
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


## The cards sit side by side when two of at least 340 px (at scale 1) fit, else one
## above the other; the flow container is as wide as what it holds.
func _fit_flow() -> void:
	var s := ui_scale
	var gap := float(flow.get_theme_constant("h_separation"))
	var room := size.x - 2 * 24.0 * s - 24.0   # margins and a scroll bar
	var each := floorf((room - gap - 4.0) / 2.0)
	var two := each >= 340.0 * s
	var w := minf(420.0 * s, each) if two else minf(420.0 * s, room)
	for c in [hero_card, game_card, join_card]:
		c.custom_minimum_size.x = w
	flow.custom_minimum_size.x = (2 * w + gap + 4.0) if two else w + 4.0   # a little slack: the flow wraps at its exact width


func _picker(row: HBoxContainer, text: String, entries: Dictionary) -> OptionButton:
	var option: OptionButton = labeled(column(row), text, OptionButton.new())
	option.fit_to_longest_item = false
	option.clip_text = true
	for id in entries:
		option.add_item(entries[id].name)
		option.set_item_metadata(option.item_count - 1, id)
	return option


# --- pages ------------------------------------------------------------------------

func show_main() -> void:
	mode = ""
	main_page.visible = true
	sub_page.visible = false
	continue_button.visible = SaveGame.exists(SaveGame.QUICK)
	_fit_height()
	if visible:
		focus_first([continue_button, play_button])


## "play", "host" or "join": the hero card plus that mode's card.
func show_sub(which: String) -> void:
	mode = which
	main_page.visible = false
	sub_page.visible = true
	title_label.theme_type_variation = "TitleSmall"   # room for the cards
	tagline.visible = false
	title_gap.visible = false
	version_label.visible = true
	game_card.visible = which != "join"
	join_card.visible = which == "join"
	host_note.visible = which == "host"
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
	for c in [tagline, title_gap, version_label]:
		c.visible = true
	var room := size.y - 2 * margin.get_theme_constant("margin_top")
	if title_label.get_parent().get_combined_minimum_size().y > room:
		title_label.theme_type_variation = "TitleSmall"
		for c in [tagline, title_gap, version_label]:
			c.visible = false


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

## Shows `choice` (clamped first): its class, species and background in the pickers,
## its hand-picked parts (if any) as the build.
func select_choice(choice: Dictionary) -> void:
	var ch := Character.choice(choice)
	for pair in [[class_option, "class"], [species_option, "species"], [background_option, "background"]]:
		var option: OptionButton = pair[0]
		for i in option.item_count:
			if str(option.get_item_metadata(i)) == str(ch[pair[1]]):
				option.select(i)
	custom = {}
	for k in Character.CUSTOM_KEYS:
		if ch.has(k):
			custom[k] = ch[k]
	if ch.has("looks"):
		looks = ch["looks"]
	update_build_label()


## The hero this player picked: {class, species, background} and any hand-picked
## parts (Character.choice(): what the host will build from our hello).
func my_choice() -> Dictionary:
	return Character.choice(custom.merged({
		"class": class_option.get_item_metadata(class_option.selected),
		"species": species_option.get_item_metadata(species_option.selected),
		"background": background_option.get_item_metadata(background_option.selected),
	}, true))


## The hero to play (0.9.0): my_choice() and the looks picked ({}: the hero's defaults), as
## a game, a host and a hello take it (Character.choice keeps looks whose ids are all known).
func my_hero() -> Dictionary:
	return Character.choice(my_choice().merged({"looks": looks}, true)) if not looks.is_empty() else my_choice()


func update_build_label() -> void:
	var ch := my_choice()
	build_label.text = ("Your build: " if Character.is_custom(ch) else "Quick build: ") + Character.describe(ch)
	quick_build_button.disabled = not Character.is_custom(ch)


## Character creation by hand, over this page; Done keeps it, Back or Esc drops it.
func open_creator() -> void:
	margin.visible = false
	creator.theme = theme
	creator.set_ui_scale(ui_scale)
	creator.open(my_hero())


func _on_creator_done(ch: Dictionary) -> void:
	select_choice(ch)
	_on_creator_closed()


func _on_creator_closed() -> void:
	margin.visible = true
	focus_first([customize_button])
	_show_focused.call_deferred()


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
