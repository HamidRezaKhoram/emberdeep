class_name Hud
extends UiScreen
## The in-game HUD, 0.9.0 T2 "A clear table" (DESIGN_NOTES 9.3): the map is the screen and
## the HUD lives at its edges. One rule: nothing covers anything else, at any window size or
## UI scale (tests/test_hud.gd checks the rectangles, the share of the window it covers, the
## text sizes and the words it shows).
##
##   +----------------------------------------------------------------------+
##   | where you are       [ turn bar: round, 40 px chips ]      | story    |
##   | (world, level)      [ Your turn · Mara ]  [question]      | page     |
##   |                                                           | (folds   |
##   |                       the map                             |  to a    |
##   | [dice]                                                    |  tab)    |
##   | [party]        [ hint callout over its button ]           | talk box |
##   | [frames]   [ action bar: icons + keys | End turn ]                   |
##   |            [ pips: action, bonus, reaction, moves, slots ]           |
##   +----------------------------------------------------------------------+
##
## Party frames bottom-left (PartyFrames), the action bar bottom-centre (ActionBar, with the
## spell slots and the resource pips), the story page on the right (StoryPage: the log and the
## talk box), the turn bar and the banner top-centre, where you are top-left; a first-run hint
## is a callout above the button it teaches (show_hint()), one at a time, never over the
## map's middle. Nothing takes keyboard focus but the talk box, so game keys keep working.

signal hint_dismissed
## The width the story page takes at the right (0 when folded to its tab): the map's camera
## keeps the acting hero left of it (MapView.hud_width).
signal side_width_changed(width: float)
## Pixels the action bar's band takes at the bottom (and the hint callout, when it shares the
## dice roller's column), so the dice roller in the bottom-right corner sits above them.
signal bottom_reserve_changed(px: float)
## The risky-move question was answered: go (true) or stay (false).
signal confirm_answered(go: bool)
signal confirm_never_toggled(on: bool)
## A button of the action bar was pressed (by the mouse or the pad's focus): main.gd does
## what that action's key does.
signal action_pressed(action: String)
## A party frame was clicked: that hero's sheet.
signal party_picked(id: String)

const EDGE := 12.0              # the margin round the HUD's blocks, at UI scale 1.0
const STORY_MAX_SHARE := 0.34   # the story page's width, at most, of the window's
const STORY_HEIGHT_SHARE := 0.40   # and its height, at most (the map keeps its right side)
const CALLOUT_WIDTH := 340.0
## The action bar takes at most this share of the window's width; its buttons shrink to fit
## (ActionBar.MIN_BUTTON), so a Wizard's nine spells don't wall off the bottom of the map.
const BAR_MAX_SHARE := 0.68

var party_frames: PartyFrames
var action_bar: ActionBar
var story_page: StoryPage
var where_panel: PanelContainer
var where_label: Label           # "The Hollow Hill · Level 2"
var host_label: Label            # the hosting line (where friends join), under where you are
var status_label: Label          # the HUD as plain text (hidden): bots and tests read it
var log_label: NarrationLog      # the story page's text
var input_line: LineEdit         # the story page's talk box
var banner_holder: Control
var banner: PanelContainer
var banner_label: RichTextLabel   # tagged text (Glyphs.rich): button pictures inline
## The banner's text as main.gd gave it, with {{action}} tags (Glyphs.plain() reads it as words).
var banner_text := ""
var hint_panel: PanelContainer
var hint_label: RichTextLabel
var hint_close: Button
var hint_arrow: Control
## The pad's focus on the action bar: the focused button's name and why not, over it (a pad
## has no hover tooltip).
var focus_panel: PanelContainer
var focus_label: Label
## The callout's holder (kept for the old name: tests and FightView ask if it shows).
var hint_holder: Control
var hint_center: Control
var turn_bar: TurnBar
var omens: OmensLine            # 0.10.0 T1: the threat clock and its portents, under the banner
## 0.8.0 T4's spell bar, now the spell slots of the action bar (ActionBar.spell_bar); the pad's
## spell wheel (over the map area) and the examine panel (top left, under where you are).
var spell_bar: SpellBar
var radial: SpellRadial
var examine: ExaminePanel
var confirm_panel: PanelContainer
var confirm_label: RichTextLabel   # tagged text (Glyphs.rich), like the banner
var confirm_text := ""
var confirm_never: CheckBox
## The story page's width at the right (0 folded): the map keeps the hero clear of it.
var side_width := 0.0
## No pulsing (settings: ui.reduce_motion): a hero's card below a third of HP is lit steadily.
var reduce_motion := false:
	set(v):
		reduce_motion = v
		if party_frames:
			party_frames.reduce_motion = v
var _hint_text := ""
var _hint_id := ""
var _hint_yield := false
var _hint_held := false   # while casting: the banner says what to press, the area needs the room
var _stack: VBoxContainer
var _last_reserve := -1.0
var _dice: DiceRoller
var _in_layout := false
var _queued := false
var _seen_min := {}   # a watched block -> its minimum size at the last layout
var _chain := 0
var _chain_frame := -10


func _init() -> void:
	super()
	_build_where()
	_build_story()
	_build_top()
	_build_bottom()
	_build_hint()
	examine = ExaminePanel.new()
	add_child(examine)
	examine.visibility_changed.connect(_show_hint_holder)
	radial = SpellRadial.new()
	add_child(radial)
	status_label = Label.new()
	status_label.visible = false
	add_child(status_label)
	resized.connect(_relayout)
	ui_scale_changed.connect(func(_s): _apply_scale())


func _build_where() -> void:
	where_panel = PanelContainer.new()
	where_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(where_panel)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 0)
	where_panel.add_child(col)
	where_label = Label.new()
	UiTheme.apply_label(where_label, "secondary")
	where_label.add_theme_color_override("font_color", UiTheme.INK)
	col.add_child(where_label)
	host_label = Label.new()
	UiTheme.apply_label(host_label, "caption")
	host_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	host_label.visible = false
	col.add_child(host_label)
	where_panel.visible = false


func _build_story() -> void:
	story_page = StoryPage.new()
	add_child(story_page)
	log_label = story_page.log_label
	input_line = story_page.input_line
	story_page.fold_changed.connect(func(_f): _relayout())


func _build_top() -> void:
	banner_holder = Control.new()
	banner_holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(banner_holder)
	# top of the map area, stacked so nothing covers anything: the turn order (in a fight),
	# the banner, and a question about a risky move when there is one
	_stack = VBoxContainer.new()
	_stack.mouse_filter = Control.MOUSE_FILTER_IGNORE
	banner_holder.add_child(_stack)
	var turn_holder := CenterContainer.new()   # hidden only on a short window at a big scale, under a question
	turn_holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stack.add_child(turn_holder)
	turn_bar = TurnBar.new()
	turn_holder.add_child(turn_bar)
	var center := CenterContainer.new()
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stack.add_child(center)
	banner = PanelContainer.new()
	banner.theme_type_variation = "Banner"
	banner.mouse_filter = Control.MOUSE_FILTER_STOP   # a click on the banner is not a click on the map
	center.add_child(banner)
	banner_label = _rich_label()
	banner_label.theme_type_variation = "BannerRich"
	banner_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	banner.add_child(banner_label)
	omens = OmensLine.new()   # 0.10.0 T1 (scripts/ui/hud/omens_line.gd): show_omens()
	_stack.add_child(omens)
	_build_confirm(_stack)
	_watch(_stack)   # the turn bar filled, the question came


func _build_confirm(stack: Control) -> void:
	var center := CenterContainer.new()
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stack.add_child(center)
	confirm_panel = PanelContainer.new()
	confirm_panel.theme_type_variation = "CombatBanner"
	confirm_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	center.add_child(confirm_panel)
	var col := VBoxContainer.new()
	confirm_panel.add_child(col)
	confirm_label = _rich_label()
	confirm_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(confirm_label)
	var buttons := HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	col.add_child(buttons)
	for pair in [["Go anyway", true], ["Stay", false]]:
		var b := button(buttons, pair[0], func(): confirm_answered.emit(pair[1]), "Small")
		b.focus_mode = Control.FOCUS_NONE   # game keys keep working: the same key again goes
	confirm_never = CheckBox.new()
	confirm_never.text = "Don't ask again"
	confirm_never.focus_mode = Control.FOCUS_NONE
	confirm_never.toggled.connect(func(on: bool): confirm_never_toggled.emit(on))
	var never_row := CenterContainer.new()   # its own row: the question stays narrow at big UI scales
	never_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(never_row)
	never_row.add_child(confirm_never)
	confirm_panel.visible = false


func _build_bottom() -> void:
	party_frames = PartyFrames.new()
	add_child(party_frames)
	party_frames.picked.connect(func(id: String): party_picked.emit(id))
	_watch(party_frames)
	action_bar = ActionBar.new()
	add_child(action_bar)
	action_bar.visible = false
	action_bar.pressed.connect(func(a: String): action_pressed.emit(a))
	action_bar.focus_changed.connect(func(_i): _show_focus())
	_watch(action_bar)
	spell_bar = action_bar.spell_bar


func _build_hint() -> void:
	hint_holder = Control.new()
	hint_holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(hint_holder)
	hint_center = hint_holder
	hint_panel = PanelContainer.new()
	hint_panel.theme_type_variation = "HintPanel"
	hint_panel.mouse_filter = Control.MOUSE_FILTER_STOP   # nor is a click on the hint
	hint_holder.add_child(hint_panel)
	var row := HBoxContainer.new()
	hint_panel.add_child(row)
	hint_label = RichTextLabel.new()
	hint_label.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	hint_label.bbcode_enabled = true
	hint_label.fit_content = true
	hint_label.scroll_active = false
	hint_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint_label.focus_mode = Control.FOCUS_NONE
	hint_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hint_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(hint_label)
	hint_close = button(row, "Got it", func(): hint_dismissed.emit(), "Small")
	hint_close.focus_mode = Control.FOCUS_NONE
	hint_close.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hint_arrow = _Arrow.new()
	hint_arrow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hint_holder.add_child(hint_arrow)
	hint_holder.visible = false
	_watch(hint_panel)
	focus_panel = PanelContainer.new()
	focus_panel.theme_type_variation = "HintPanel"
	focus_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(focus_panel)
	focus_label = Label.new()
	focus_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	UiTheme.apply_label(focus_label, "secondary")
	focus_label.add_theme_color_override("font_color", UiTheme.INK)
	focus_panel.add_child(focus_label)
	focus_panel.visible = false


func _apply_scale() -> void:
	var s := ui_scale
	where_panel.add_theme_stylebox_override("panel", ActionBar.panel_box(s))
	story_page.panel.add_theme_stylebox_override("panel", UiTheme.box(Color(UiTheme.WOOD, 0.9), Color(UiTheme.EDGE, 0.9), maxi(1, roundi(s)), roundi(6 * s), roundi(10 * s)))
	story_page.tab.add_theme_stylebox_override("normal", ActionBar.panel_box(s))
	story_page.tab.add_theme_stylebox_override("hover", UiTheme.box(UiTheme.WOOD_HOVER, UiTheme.CANDLE, maxi(1, roundi(s)), roundi(6 * s), roundi(6 * s)))
	story_page.tab.add_theme_stylebox_override("pressed", ActionBar.panel_box(s))
	story_page.set_ui_scale(s)
	party_frames.set_ui_scale(s)
	action_bar.set_ui_scale(s)
	omens.set_ui_scale(s)
	_relayout()


## A block's minimum size changed: lay out again (once, next frame) if it really differs from
## what the last layout saw. Layout itself changes sizes on the way; those settle, never loop.
func _watch(c: Control) -> void:
	c.minimum_size_changed.connect(func():
		if c.get_combined_minimum_size() != _seen_min.get(c, Vector2(-1, -1)):
			# containers report their new minimum a frame late, so two layouts can chase each
			# other: at most a few in a row, then it rests until something else changes
			var f := Engine.get_process_frames()
			if f - _chain_frame > 2:
				_chain = 0
			_chain_frame = f
			_chain += 1
			if _chain <= 3:
				_queue_relayout())


func _queue_relayout() -> void:
	if _queued or _in_layout:
		return
	_queued = true
	_relayout.call_deferred()


## Sizes and places every block for the window and the UI scale. Runs on every resize and
## scale change, and when a block's size changes.
func _relayout() -> void:
	_queued = false
	if _in_layout or not is_instance_valid(self):
		return
	_in_layout = true
	_layout_all()
	for c in [_stack, party_frames, action_bar, hint_panel]:
		_seen_min[c] = c.get_combined_minimum_size()
	_in_layout = false


func _layout_all() -> void:
	var s := ui_scale
	var edge := roundf(EDGE * s)
	var W := size.x
	var H := size.y
	if W <= 0.0 or H <= 0.0:
		return
	var party_shown := party_frames.visible and not party_frames.entries.is_empty()
	# bottom-left: the party frames (compact when they would take over half the height)
	party_frames.compact = party_frames.full_height() > H * 0.5
	var pf := party_frames.get_combined_minimum_size()
	party_frames.size = pf
	party_frames.position = Vector2(edge, H - edge - pf.y)
	var pf_rect := Rect2(party_frames.position, pf) if party_shown else Rect2()
	var pf_right := (edge + pf.x) if party_shown else 0.0
	# bottom-centre: the action bar, in the span right of the party frames
	var span_l := pf_right + edge
	var span_r := W - edge
	action_bar.max_width = maxf(40.0, minf(span_r - span_l, W * BAR_MAX_SHARE))
	action_bar._layout()
	if action_bar.rows() > 1 and span_r - span_l > action_bar.max_width:
		# a second row costs more of the map than a wider bar: take the whole span
		action_bar.max_width = span_r - span_l
		action_bar._layout()
	var ab := action_bar.get_combined_minimum_size()
	action_bar.size = ab
	var ab_x := clampf((W - ab.x) / 2.0, span_l, maxf(span_l, span_r - ab.x))
	action_bar.position = Vector2(roundf(ab_x), H - edge - ab.y)
	var bar_top := action_bar.position.y if action_bar.visible else H - edge
	# right: the story page above the bar's band (or its tab at the edge), leaving the dice
	# roller its smallest room between them
	var sw := floorf(minf(StoryPage.WIDTH * s, W * STORY_MAX_SHARE))
	var dice_room := DiceRoller.BASE_SIZE.y * 9.0 / DiceRoller.LINE_PX + 2.0 * DiceRoller.MARGIN
	var story_bottom := bar_top - edge - (dice_room if _dice != null else 0.0)
	var top_y := edge
	if story_page.folded:
		var tab := story_page.tab.get_combined_minimum_size()
		story_page.position = Vector2(W - edge - tab.x, top_y)
		story_page.size = tab
		story_page.tab.position = Vector2.ZERO
		story_page.tab.size = tab
	else:
		var sh := floorf(minf(H * STORY_HEIGHT_SHARE, story_bottom - top_y))
		sh = maxf(sh, minf(story_page.panel.get_combined_minimum_size().y, bar_top - edge - top_y))
		story_page.position = Vector2(W - edge - sw, top_y)
		story_page.size = Vector2(sw, maxf(0.0, sh))
	var w := story_page.size.x + edge if not story_page.folded else 0.0
	if w != side_width:
		side_width = w
		side_width_changed.emit(w)
	var right_limit := story_page.position.x - edge
	# top-left: where you are
	host_label.custom_minimum_size.x = 0.0
	if host_label.visible:
		host_label.custom_minimum_size.x = minf(320.0 * s, maxf(80.0, right_limit - 2.0 * edge))
	var wp := where_panel.get_combined_minimum_size()
	where_panel.size = wp
	where_panel.position = Vector2(edge, edge)
	var where_rect := Rect2(where_panel.position, wp) if where_panel.visible else Rect2()
	# top-centre: the turn bar, the banner and the question: beside where-you-are if they fit
	# there, else under it; clear of the party frames; on a short window the banner steps aside
	# while the question is up (the question says more)
	banner.get_parent().visible = true
	turn_bar.get_parent().visible = true
	var tries := []
	if where_panel.visible:
		tries.append([where_rect.end.x + edge, edge])
		tries.append([edge, where_rect.end.y + edge])
	else:
		tries.append([edge, edge])
	var placed := false
	# passes: 0 the banner on one line; 1 it may wrap; 2 the banner steps aside for the question;
	# 3 the turn bar too (a short window at a big UI scale: the question needs the room)
	for pass_i in 4:
		if pass_i >= 2:
			if not confirm_panel.visible:
				break
			banner.get_parent().visible = false
			turn_bar.get_parent().visible = pass_i < 3
		for tr in tries:
			for left in [float(tr[0]), maxf(float(tr[0]), pf_right + edge)]:
				var r := _fit_top(left, right_limit, float(tr[1]), W)
				var clear: bool = not (pf_rect != Rect2() and r.intersects(pf_rect.grow(-0.5))) and r.end.y <= bar_top - edge \
					and not (where_panel.visible and r.intersects(where_rect.grow(-0.5)))
				var roomy: bool = pass_i > 0 or banner_label.custom_minimum_size.x >= minf(_banner_widest(), 300.0 * s) - 1.0
				if clear and roomy:
					placed = true
					break
			if placed:
				break
		if placed:
			break
	if not placed:
		_fit_top(tries[-1][0], right_limit, tries[-1][1], W)
	# the wheel (modal) over the map area, the examine panel under where-you-are
	var map_w := maxf(0.0, W - w)
	radial.ui_scale = s
	radial.area = Rect2(0, 0, map_w, H)
	var ring_top := top_reserve()
	radial.ring = Rect2(0, ring_top, map_w, maxf(0.0, bar_top - ring_top))
	if radial.visible:
		radial.position = Vector2.ZERO
		radial.size = radial.area.size
		radial.queue_redraw()
	examine.ui_scale = s
	_place_examine()
	hint_label.custom_minimum_size.x = minf(CALLOUT_WIDTH * s, maxf(40.0, W - 4.0 * edge - hint_close.get_combined_minimum_size().x - 24.0 * s))
	_place_hint()
	_emit_bottom_reserve()
	if _dice != null:
		_dice.set_top_limit(dice_top_limit())


## Sizes the top stack for the span [left, right] and puts it at `top`, centred in the window
## where it can be. Returns its rectangle.
func _fit_top(left: float, right: float, top: float, W: float) -> Rect2:
	var s := ui_scale
	var span := maxf(40.0, right - left)
	turn_bar.max_width = span
	turn_bar.set_ui_scale(s)
	var inner := maxf(40.0, span - 40.0 * s)   # the banner's padding
	banner_label.custom_minimum_size.x = minf(ceilf(_banner_widest()) + 2.0, inner)
	var cf := confirm_label.get_theme_font("normal_font")
	var cs := confirm_label.get_theme_font_size("normal_font_size")
	var cw := 0.0
	for line in confirm_text.split("\n"):
		cw = maxf(cw, Glyphs.measure(line, cf, cs, _glyph_px(cs)))
	confirm_label.custom_minimum_size.x = minf(ceilf(cw) + 2.0, minf(inner, 640 * s))
	# a wrapping label measures its height at its present width: give it the new one now, so
	# the stack's size below is this layout's, not the last one's
	for l in [banner_label, confirm_label]:
		l.size = Vector2(l.custom_minimum_size.x, l.size.y)
		l.update_minimum_size()
	_stack.add_theme_constant_override("separation", roundi(6 * s))
	_stack.reset_size()
	var st := _stack.get_combined_minimum_size()
	_stack.size = st
	_stack.position = Vector2.ZERO
	var x := clampf((W - st.x) / 2.0, left, maxf(left, right - st.x))
	banner_holder.position = Vector2(roundf(x), top)
	banner_holder.size = st
	return Rect2(banner_holder.position, st)


func _banner_widest() -> float:
	var bf := banner_label.get_theme_font("normal_font")
	var bs := banner_label.get_theme_font_size("normal_font_size")
	var widest := 0.0
	for line in banner_text.split("\n"):
		widest = maxf(widest, Glyphs.measure(line, bf, bs, _glyph_px(bs)))
	return widest


## The hint as a callout: above the action bar's button it teaches (Hints.button_for()), or
## the bar's middle; clear of the party frames and the story page; never over the map's middle.
func _place_hint() -> void:
	if not hint_holder.visible:
		return
	var s := ui_scale
	var edge := roundf(EDGE * s)
	var W := size.x
	var hp := hint_panel.get_combined_minimum_size()
	hint_panel.size = hp
	var arrow_h := roundf(9 * s)
	var target := _hint_target()
	var anchor_x := target.get_center().x if target != Rect2() else (action_bar.position.x + action_bar.size.x / 2.0 if action_bar.visible else W / 2.0)
	var base_y := (target.position.y if target != Rect2() else (action_bar.position.y if action_bar.visible else size.y - edge)) - roundf(4 * s)
	var top := base_y - arrow_h - hp.y
	var lo := edge
	var hi := W - edge - hp.x
	# keep clear of the party frames (left) and the story page (right) where they reach this high
	if party_frames.visible and not party_frames.entries.is_empty():
		var pf := Rect2(party_frames.position, party_frames.size)
		if pf.end.y > top and pf.position.y < base_y:
			lo = maxf(lo, pf.end.x + edge)
	var sp := Rect2(story_page.position, story_page.size)
	if sp.end.y > top and sp.position.y < base_y:
		hi = minf(hi, sp.position.x - edge - hp.x)
	var x := clampf(anchor_x - hp.x / 2.0, lo, maxf(lo, hi))
	hint_holder.position = Vector2(roundf(x), roundf(top))
	hint_holder.size = Vector2(hp.x, hp.y + arrow_h)
	hint_panel.position = Vector2.ZERO
	hint_arrow.size = Vector2(2.0 * arrow_h, arrow_h + 1.0)
	hint_arrow.position = Vector2(clampf(anchor_x - x - arrow_h, 6.0 * s, maxf(6.0 * s, hp.x - 2.0 * arrow_h - 6.0 * s)), hp.y - 1.0)
	hint_arrow.queue_redraw()


## The pad's focus walked the bar: its button's words over it (and the hint waits).
func _show_focus() -> void:
	var b := action_bar.focused_button()
	focus_panel.visible = b != null
	_show_hint_holder()
	if b == null:
		return
	var lines := PackedStringArray()
	for l in b.tooltip_text.split("\n"):
		if lines.size() < 2 or l.begins_with("Not now"):   # its name and what it does, and why not now
			lines.append(l)
	if not lines.is_empty() and Glyphs.device != "keyboard":
		# on a pad the focused button is pressed with End turn's button (A): say that one
		var first := lines[0]
		var cut := first.rfind("  (")
		lines[0] = (first.left(cut) if cut > 0 else first) + "  (%s)" % Glyphs.name_for("end_turn")
	focus_label.text = "\n".join(lines) if not lines.is_empty() else action_bar.action_of(b)
	var s := ui_scale
	focus_label.custom_minimum_size.x = minf(300.0 * s, size.x - 4.0 * roundf(EDGE * s))
	var fp := focus_panel.get_combined_minimum_size()
	focus_panel.size = fp
	var r := b.get_global_rect()
	r.position -= get_global_rect().position
	var edge := roundf(EDGE * s)
	var x := clampf(r.get_center().x - fp.x / 2.0, edge, maxf(edge, size.x - edge - fp.x))
	if party_frames.visible and not party_frames.entries.is_empty() and party_frames.position.y < r.position.y:
		x = maxf(x, party_frames.position.x + party_frames.size.x + edge)
	focus_panel.position = Vector2(roundf(x), r.position.y - roundf(8 * s) - fp.y)


## The button the hint teaches, in HUD coordinates (Rect2() when it has none on the bar now).
func _hint_target() -> Rect2:
	var action := Hints.button_for(_hint_id)
	if action == "" or not action_bar.visible:
		return Rect2()
	var b := action_bar.button_of(action)
	if b == null:
		return Rect2()
	var r := b.get_global_rect()
	return Rect2(r.position - get_global_rect().position, r.size)


# --- what main.gd shows ------------------------------------------------------------

## The line under where-you-are (hosting: where friends join); "" hides it.
func show_host(text: String) -> void:
	host_label.text = text
	if host_label.visible != (text != ""):
		host_label.visible = text != ""
		_queue_relayout()


## Where the party is, top-left: "The Hollow Hill · Level 2"; "" hides it.
func show_where(text: String) -> void:
	if where_label.text == text and where_panel.visible == (text != ""):
		return
	where_label.text = text
	where_panel.visible = text != ""
	_relayout()


## The current-turn banner: short ("Your turn · Mara", "Exploring"); the aim and the cast
## mode put their own lines here. `combat` draws it in ember.
func show_banner(text: String, combat: bool) -> void:
	banner_text = text
	banner_label.text = Glyphs.rich(text, _glyph_px(banner_label.get_theme_font_size("normal_font_size")))
	banner.theme_type_variation = "CombatBanner" if combat else "Banner"
	_relayout()


## The omens line under the banner (0.10.0 T1): Run.omens()'s model, {} to hide it.
func show_omens(model: Dictionary) -> void:
	omens.show_omens(model)
	_queue_relayout()


## One card per hero (PartyFrames): {id, name, title, hp, max_hp, temp_hp?, ac, potions,
## potion_name, hit_dice, cond, acting, mine, color, statuses, token, inspiration?,
## inspiration_armed?, concentrating?, dying?, dead?, second_wind?, level?, xp?, uses?}. The
## details (AC, Hit Dice, XP, potions, features) are the card's tooltip and the sheet's.
func show_party(entries: Array) -> void:
	party_frames.show_entries(entries)
	for c in party_frames.cards():
		var e: Dictionary = c.entry
		if e.has("title") and e.has("ac"):
			c.tooltip_text = name_text(e) + "\n" + stats_text(e) + "\n" + gear_text(e) + "\nClick: the character sheet"
	_queue_relayout()


## The action bar for the acting hero (ActionBar.show_hero): ctx {own_heroes}; `selected`
## lights the spell slot being cast. An empty hero hides the bar.
func show_actions(hero: Dictionary, ctx: Dictionary = {}, selected: int = -1) -> void:
	action_bar.show_hero(hero, ctx, selected)
	_relayout()


## The spell slots for `hero` (0.8.0's API: the action bar's spell part), slot `selected` lit.
func show_spells(hero: Dictionary, selected: int = -1) -> void:
	spell_bar.selected = selected
	spell_bar.show_hero(hero)
	spell_bar.set_selected(selected)
	action_bar._layout()
	_relayout()


## A hero below a third of their HP (and still up): the card pulses.
static func is_low(e: Dictionary) -> bool:
	return PartyFrames.is_low(e)


## A hero's name line in words: "Mara, Human Fighter  ·  level 2" (the card's tooltip).
static func name_text(e: Dictionary) -> String:
	var text := "%s, %s" % [e["name"], e["title"]]
	if e.has("level"):
		text += "  ·  level %d" % int(e["level"])
	return text


## "HP 7/12  ·  AC 14  ·  Hit Dice 1" (the card's tooltip; the sheet has it all).
static func stats_text(e: Dictionary) -> String:
	var parts := PackedStringArray(["HP %d/%d" % [int(e["hp"]), int(e["max_hp"])], "AC %d" % int(e["ac"])])
	if int(e.get("hit_dice", -1)) >= 0:
		parts.append("Hit Dice %d" % int(e["hit_dice"]))
	return "  ·  ".join(parts)


## "XP 120/300" toward the next level, just "XP 6600" at the highest level played, "" for an
## entry without XP.
static func xp_text(e: Dictionary) -> String:
	if not e.has("xp"):
		return ""
	return ("XP %d/%d" % [int(e["xp"]), int(e["xp_next"])]) if int(e.get("xp_next", -1)) >= 0 else "XP %d" % int(e["xp"])


## "XP 120/300  ·  2 × potion of healing  ·  Second Wind 2/2  ·  dying (...)": the card's
## tooltip's last line (0.7.0's party row; these words moved off the screen in 0.9.0).
static func gear_text(e: Dictionary) -> String:
	var parts := PackedStringArray([potions_text(int(e.get("potions", 0)), str(e.get("potion_name", "")))])
	if xp_text(e) != "":
		parts.insert(0, xp_text(e))
	if int(e.get("second_wind", -1)) >= 0:
		parts.append("Second Wind %d/%d" % [int(e["second_wind"]), int(e.get("second_wind_max", e["second_wind"]))])
	for u in e.get("uses", []):   # Action Surge, Channel Divinity (levels)
		parts.append(str(u))
	for it in e.get("statuses", []):   # conditions in words too: the icons' second cue
		parts.append(str(it["name"]))
	var cond := str(e.get("cond", "ok"))
	if cond != "ok":
		parts.append(cond)
	return "  ·  ".join(parts)


## "2 × potion of healing", "no horn of the jarl's own mead": the world's name for the
## potion without its article; plain "potions" when there is none.
static func potions_text(n: int, potion_name: String) -> String:
	var name := potion_name.strip_edges()
	for article in ["a ", "an ", "the "]:
		if name.to_lower().begins_with(article):
			name = name.substr(article.length())
			break
	if name == "":
		return "no potions" if n == 0 else ("1 potion" if n == 1 else "%d potions" % n)
	return ("no " + name) if n == 0 else "%d × %s" % [n, name]


## The question before a risky move or end of turn (RiskGuard), or "" to hide it.
func show_confirm(text: String) -> void:
	confirm_panel.visible = text != ""
	confirm_text = text
	confirm_label.text = Glyphs.rich(text, _glyph_px(confirm_label.get_theme_font_size("normal_font_size")))
	confirm_never.set_pressed_no_signal(false)
	_show_hint_holder()


## The hint waits while a spell is aimed (SpellView): the area preview and the banner need the room.
func hold_hint(on: bool) -> void:
	if on != _hint_held:
		_hint_held = on
		_show_hint_holder()


## The hint steps aside while the risky-move question is up, and while a roll shows when
## FightView asks (it no longer shares the dice roller's corner).
func yield_hint(on: bool) -> void:
	if on != _hint_yield:
		_hint_yield = on
		_show_hint_holder()


## The lift the dice roller needs with the callout showing (FightView: when the roller can't
## fit with it, the callout steps aside while a roll shows); whether or not it shows now.
func hint_height() -> float:
	return dice_lift(true)


## How far up from the bottom the dice roller must sit: the action bar's band, and the callout
## too (`with_hint`) when it reaches into the roller's column at the right.
func dice_lift(with_hint: bool) -> float:
	var band := (size.y - action_bar.position.y) if action_bar.visible else 0.0
	if not with_hint or _hint_text == "":
		return maxf(0.0, band)
	var hp := hint_panel.get_combined_minimum_size()
	var col := size.x - DiceRoller.MARGIN - DiceRoller.BASE_SIZE.x * ui_scale
	if hint_holder.position.x + hp.x <= col:
		return maxf(0.0, band)
	return maxf(band, size.y - hint_holder.position.y)


## The dice roller (bottom-right, over the bar's band): the HUD keeps it clear of the story
## page above it and the bar and callout below (main.gd and the tests attach it).
func attach_dice(dice: DiceRoller) -> void:
	_dice = dice
	dice.right_inset = 0.0
	bottom_reserve_changed.connect(dice.set_lift)
	_last_reserve = -1.0
	_relayout()


## How far down the roller must stay: under whatever sits above its column at the right (the
## story page or its tab, the top stack, the examine panel).
func dice_top_limit() -> float:
	var col := size.x - DiceRoller.MARGIN - DiceRoller.BASE_SIZE.x * ui_scale
	var top := 0.0
	for c in [story_page, banner_holder, examine, where_panel]:
		if c.visible and c.position.x + c.size.x > col:
			top = maxf(top, c.position.y + c.size.y)
	return top + roundf(EDGE * ui_scale)


func _show_hint_holder() -> void:
	hint_holder.visible = _hint_text != "" and not confirm_panel.visible and not _hint_yield and not examine.visible and not _hint_held and not focus_panel.visible
	_relayout()


## The examine panel sits at the top left, under where-you-are, above the party frames; it
## scrolls when it has more to say than room.
func _place_examine() -> void:
	if not examine.visible:
		return
	var s := ui_scale
	var edge := roundf(EDGE * s)
	var map_w := maxf(0.0, size.x - side_width)
	var top := (where_panel.position.y + where_panel.size.y if where_panel.visible else 0.0) + edge
	var bottom := (party_frames.position.y if party_frames.visible and not party_frames.entries.is_empty() else (action_bar.position.y if action_bar.visible else size.y)) - edge
	var w := minf(360.0 * s, maxf(80.0, map_w - 2 * edge))
	var dice_col := size.x - DiceRoller.MARGIN - DiceRoller.BASE_SIZE.x * s - edge   # clear of the dice roller's column
	w = minf(w, maxf(200.0 * s, dice_col - edge))
	var stack := Rect2(banner_holder.position, banner_holder.size)
	if stack.position.x < edge + w and stack.end.y > top:
		top = stack.end.y + roundf(8 * s)   # a short window: below the turn bar and banner too
	examine.max_size = Vector2(w, maxf(60.0, bottom - top))
	examine.fit()
	examine.position = Vector2(edge, top)


## Opens the examine panel on creature or hero `id` (false: nothing there).
func show_examine(id: String) -> bool:
	var ok := examine.open(id)
	_place_examine()
	return ok


## How far down the screen the turn bar, banner and question reach, in pixels.
func top_reserve() -> float:
	return banner_holder.position.y + banner_holder.size.y if is_visible_in_tree() else 0.0


## How far up from the bottom the action bar reaches (the camera keeps the acting hero above it).
func bottom_band() -> float:
	return size.y - action_bar.position.y if action_bar.visible else 0.0


## A first-run hint (Hints.text()), or "" to hide it: a callout over its button.
func show_hint(id: String, text: String) -> void:
	_hint_id = id
	_hint_text = text
	hint_label.text = Glyphs.rich(text, _glyph_px(hint_label.get_theme_font_size("normal_font_size"))) if text != "" else ""
	_show_hint_holder()


## Retired with the help line (the action bar shows what you can do); kept so old callers
## don't break.
func show_help(_text: String) -> void:
	pass


## The banner, hint and bar again (the device changed, or the bindings did).
func refresh_glyphs() -> void:
	show_banner(banner_text, banner.theme_type_variation == "CombatBanner")
	show_hint(_hint_id, _hint_text)
	if confirm_panel.visible:
		var keep := confirm_never.button_pressed
		show_confirm(confirm_text)
		confirm_never.set_pressed_no_signal(keep)
	for b in action_bar.buttons():
		b.queue_redraw()
	_queue_relayout()   # the bar's LB / RB pictures show only on a pad, and take room
	if action_bar.focused_button() != null:
		_show_focus()


## Button pictures a little taller than the text beside them.
static func _glyph_px(font_size: int) -> int:
	return maxi(13, roundi(font_size * 1.35))


func _rich_label() -> RichTextLabel:
	var r := RichTextLabel.new()
	r.bbcode_enabled = true
	r.fit_content = true
	r.scroll_active = false
	r.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	r.focus_mode = Control.FOCUS_NONE
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	r.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	r.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	return r


## How much of the bottom the action bar's band takes at the right, in pixels (the dice roller
## sits above it), and the callout's when it shows in the roller's column.
func bottom_reserve() -> float:
	return dice_lift(hint_holder.visible)


func _emit_bottom_reserve() -> void:
	var r := bottom_reserve()
	if r != _last_reserve:
		_last_reserve = r
		bottom_reserve_changed.emit(r)


func hint_id() -> String:
	return _hint_id if _hint_text != "" else ""


## The HUD's visible blocks by name, in screen coordinates (tests, the perf overlay, the
## mouse bot): what it covers of the map.
func blocks() -> Dictionary:
	var out := {}
	var items := {"where": where_panel, "turn bar": turn_bar, "banner": banner, "question": confirm_panel,
		"hint": hint_panel, "examine": examine, "focus": focus_panel}
	for k in items:
		var c: Control = items[k]
		if c.is_visible_in_tree():
			out[k] = c.get_global_rect()
	if party_frames.is_visible_in_tree():
		for c in party_frames.cards():
			out["party %s" % str(c.entry.get("id", c.get_index()))] = c.get_global_rect()
	if action_bar.is_visible_in_tree():
		for i in action_bar._panels.size():
			var p: Control = action_bar._panels[i]
			if p.is_visible_in_tree():
				out["action bar" if i == 0 else "end turn"] = p.get_global_rect()
		if action_bar.pips.is_visible_in_tree():
			out["pips"] = action_bar.pips.get_global_rect()
	if story_page.is_visible_in_tree():
		out["story tab" if story_page.folded else "story page"] = story_page.tab.get_global_rect() if story_page.folded else story_page.get_global_rect()
	return out


## Is screen point `p` under a block of the HUD (a click there is the HUD's, not the map's)?
func covers(p: Vector2) -> bool:
	for r in blocks().values():
		if r.has_point(p):
			return true
	return false


## The callout's arrow, pointing down at its button.
class _Arrow:
	extends Control

	func _draw() -> void:
		var pts := PackedVector2Array([Vector2(0, 0), Vector2(size.x, 0), Vector2(size.x / 2.0, size.y)])
		draw_colored_polygon(pts, UiTheme.PANELS["hint"])
		draw_polyline(PackedVector2Array([Vector2(0, 0), Vector2(size.x / 2.0, size.y), Vector2(size.x, 0)]), UiTheme.CANDLE, 1.5, true)
