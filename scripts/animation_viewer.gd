extends Control

## Mobile-Responsive Character Animation Gallery (Portrait & Landscape)
## Displays all 18 animations (idle, walk, attack, hit, stun, death x 3 directions)
## for every Normal Hero (205) and Animal Blueprint (10) with live playback, speed/flip/pause,
## search/filter, Prev/Next navigation, and a tap-to-zoom Spotlight with individual 4-frame strip.

const ANIM_DISPLAY := [
	{"row": 0,  "name": "idle_down",    "ko": "앞 대기",   "cat": "대기 (Idle)",   "col": Color(0.45, 0.85, 1.0)},
	{"row": 1,  "name": "idle_up",      "ko": "뒤 대기",   "cat": "대기 (Idle)",   "col": Color(0.45, 0.85, 1.0)},
	{"row": 2,  "name": "idle_right",   "ko": "우 대기",   "cat": "대기 (Idle)",   "col": Color(0.45, 0.85, 1.0)},
	{"row": 3,  "name": "walk_down",    "ko": "앞 걷기",   "cat": "이동 (Walk)",   "col": Color(0.42, 1.0, 0.66)},
	{"row": 4,  "name": "walk_up",      "ko": "뒤 걷기",   "cat": "이동 (Walk)",   "col": Color(0.42, 1.0, 0.66)},
	{"row": 5,  "name": "walk_right",   "ko": "우 걷기",   "cat": "이동 (Walk)",   "col": Color(0.42, 1.0, 0.66)},
	{"row": 6,  "name": "attack_down",  "ko": "앞 공격",   "cat": "공격 (Attack)", "col": Color(1.0, 0.68, 0.36)},
	{"row": 7,  "name": "attack_up",    "ko": "뒤 공격",   "cat": "공격 (Attack)", "col": Color(1.0, 0.68, 0.36)},
	{"row": 8,  "name": "attack_right", "ko": "우 공격",   "cat": "공격 (Attack)", "col": Color(1.0, 0.68, 0.36)},
	{"row": 9,  "name": "hit_down",     "ko": "앞 피격",   "cat": "피격 (Hit)",    "col": Color(1.0, 0.48, 0.56)},
	{"row": 10, "name": "hit_up",       "ko": "뒤 피격",   "cat": "피격 (Hit)",    "col": Color(1.0, 0.48, 0.56)},
	{"row": 11, "name": "hit_right",    "ko": "우 피격",   "cat": "피격 (Hit)",    "col": Color(1.0, 0.48, 0.56)},
	{"row": 12, "name": "stun_down",    "ko": "앞 기절",   "cat": "기절 (Stun)",   "col": Color(0.95, 0.88, 0.38)},
	{"row": 13, "name": "stun_up",      "ko": "뒤 기절",   "cat": "기절 (Stun)",   "col": Color(0.95, 0.88, 0.38)},
	{"row": 14, "name": "stun_right",   "ko": "우 기절",   "cat": "기절 (Stun)",   "col": Color(0.95, 0.88, 0.38)},
	{"row": 15, "name": "death_down",   "ko": "앞 사망",   "cat": "사망 (Death)",  "col": Color(0.76, 0.64, 0.96)},
	{"row": 16, "name": "death_up",     "ko": "뒤 사망",   "cat": "사망 (Death)",  "col": Color(0.76, 0.64, 0.96)},
	{"row": 17, "name": "death_right",  "ko": "우 사망",   "cat": "사망 (Death)",  "col": Color(0.76, 0.64, 0.96)},
]

# Maps anim_name -> exact atlas row index matching SpriteFactory.ROW_ANIMS
var _anim_row_map: Dictionary = {}
var _anim_spec_map: Dictionary = {}

# Catalog & selection state
var all_char_ids: Array[String] = []
var filtered_char_ids: Array[String] = []
var selected_char_id: String = ""
var filter_mode: String = "all" # "all", "normal", "animal"
var search_query: String = ""

# Playback state
var is_playing: bool = true
var speed_mult: float = 1.0
var flip_horizontal: bool = false
var _play_time: float = 0.0
var _current_atlas_tex: Texture2D = null
var _row_frame_textures: Dictionary = {} # anim_name -> Array[AtlasTexture] (4 raw frames)
var _row_seq_indices: Dictionary = {}    # anim_name -> Array[int] (playback sequence, e.g. [0,1,2,3] or [0,1,2,3,2,1])

# Spotlight modal state
var spotlight_anim_name: String = ""
var spotlight_manual_frame: int = -1

# Touch-scroll drag guard
var _pointer_down := false
var _pointer_start := Vector2.ZERO
var _scroll_dragged := false

# UI nodes
var body_split: BoxContainer
var picker_panel: PanelContainer
var picker_list_box: VBoxContainer
var search_edit: LineEdit
var filter_btns: Dictionary = {}
var picker_toggle_btn: Button
var _portrait_picker_open: bool = false

var selected_portrait_tex: TextureRect
var selected_title_lbl: Label
var selected_meta_lbl: Label
var play_pause_btn: Button
var speed_btn: Button
var flip_btn: Button
var anim_grid: GridContainer

# Per-card live handles: Array of {anim_name, tex_rect, frame_lbl, card_btn}
var _anim_cards: Array[Dictionary] = []

# Spotlight overlay nodes
var spotlight_overlay: PanelContainer
var spotlight_title_lbl: Label
var spotlight_main_tex: TextureRect
var spotlight_frame_lbl: Label
var spotlight_strip_rects: Array[TextureRect] = []
var spotlight_strip_panels: Array[PanelContainer] = []


func _ready() -> void:
	_index_sprite_factory_rows()
	_collect_character_ids()
	_build_ui()
	GameState.layout_changed.connect(_on_layout_changed)
	GameState.state_changed.connect(_on_game_state_changed)
	GameState.character_asset_loaded.connect(_on_character_asset_loaded)
	_apply_layout_mode(GameState.is_portrait)
	_apply_filter()
	if not filtered_char_ids.is_empty():
		_select_character(filtered_char_ids[0])


func _on_game_state_changed() -> void:
	_collect_character_ids()
	if filter_btns.has("normal"):
		(filter_btns["normal"] as Button).text = "영웅 (%d)" % GameState.all_normal_specs.size()
	_apply_filter()
	if not filtered_char_ids.is_empty() and not filtered_char_ids.has(selected_char_id):
		_select_character(filtered_char_ids[0])
	elif not selected_char_id.is_empty():
		_select_character(selected_char_id)


func _on_character_asset_loaded(cid: String) -> void:
	if cid == selected_char_id:
		_select_character(selected_char_id)


func _index_sprite_factory_rows() -> void:
	_anim_row_map.clear()
	_anim_spec_map.clear()
	for r in range(SpriteFactory.ROW_ANIMS.size()):
		var spec: Dictionary = SpriteFactory.ROW_ANIMS[r]
		var aname: String = String(spec["name"])
		_anim_row_map[aname] = r
		_anim_spec_map[aname] = spec


func _collect_character_ids() -> void:
	all_char_ids.clear()
	for spec in GameState.all_normal_specs:
		var cid := String(spec["id"])
		if GameState.characters.has(cid):
			all_char_ids.append(cid)
	for spec in GameState.BASE_BLUEPRINT_SPECS:
		var cid := String(spec["id"])
		if GameState.characters.has(cid):
			all_char_ids.append(cid)


func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		var st := event as InputEventScreenTouch
		if st.pressed:
			_pointer_down = true
			_pointer_start = st.position
			_scroll_dragged = false
		else:
			_pointer_down = false
			_clear_drag_flag_deferred.call_deferred()
	elif event is InputEventScreenDrag:
		var sd := event as InputEventScreenDrag
		if _pointer_down and sd.position.distance_to(_pointer_start) > 14.0:
			_scroll_dragged = true
	elif event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				_pointer_down = true
				_pointer_start = mb.position
				_scroll_dragged = false
			else:
				_pointer_down = false
				_clear_drag_flag_deferred.call_deferred()
	elif event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		if _pointer_down and mm.position.distance_to(_pointer_start) > 14.0:
			_scroll_dragged = true
	elif event is InputEventKey:
		var ke := event as InputEventKey
		if ke.pressed and not ke.echo:
			if ke.keycode == KEY_ESCAPE:
				if spotlight_overlay != null and spotlight_overlay.visible:
					_close_spotlight()
				else:
					_on_back_pressed()
			elif ke.keycode == KEY_SPACE and not (search_edit != null and search_edit.has_focus()):
				_toggle_play_pause()
			elif ke.keycode == KEY_LEFT and not (search_edit != null and search_edit.has_focus()):
				if spotlight_overlay != null and spotlight_overlay.visible:
					_step_spotlight_frame(-1)
				else:
					_step_character(-1)
			elif ke.keycode == KEY_RIGHT and not (search_edit != null and search_edit.has_focus()):
				if spotlight_overlay != null and spotlight_overlay.visible:
					_step_spotlight_frame(1)
				else:
					_step_character(1)


func _clear_drag_flag_deferred() -> void:
	_scroll_dragged = false


func _configure_scrollable_button(btn: Button) -> void:
	btn.mouse_filter = Control.MOUSE_FILTER_PASS
	btn.action_mode = BaseButton.ACTION_MODE_BUTTON_RELEASE


func _make_panel_style(bg: Color, border: Color, radius: int = 8, bw: int = 2, pad: int = 6) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(bw)
	sb.set_corner_radius_all(radius)
	sb.set_content_margin_all(pad)
	return sb


func _build_ui() -> void:
	var bg := ColorRect.new()
	bg.color = Color(0.08, 0.10, 0.14, 1.0)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(bg)

	var root_margin := MarginContainer.new()
	root_margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root_margin.add_theme_constant_override("margin_left", 8)
	root_margin.add_theme_constant_override("margin_right", 8)
	root_margin.add_theme_constant_override("margin_top", 6)
	root_margin.add_theme_constant_override("margin_bottom", 6)
	add_child(root_margin)

	var main_v := VBoxContainer.new()
	main_v.add_theme_constant_override("separation", 6)
	root_margin.add_child(main_v)

	# 1. Top Navigation Bar
	var top_bar := HBoxContainer.new()
	top_bar.add_theme_constant_override("separation", 6)
	main_v.add_child(top_bar)

	var back_btn := Button.new()
	back_btn.text = "← 메인"
	back_btn.custom_minimum_size = Vector2(78, 36)
	back_btn.add_theme_font_size_override("font_size", 13)
	back_btn.add_theme_stylebox_override("normal", _make_panel_style(Color(0.22, 0.20, 0.28), Color(0.68, 0.56, 0.94), 6, 2, 5))
	back_btn.pressed.connect(_on_back_pressed)
	top_bar.add_child(back_btn)

	var page_title := Label.new()
	page_title.text = "★ 캐릭터 애니메이션 도감"
	page_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	page_title.clip_text = true
	page_title.add_theme_font_size_override("font_size", 15)
	page_title.add_theme_color_override("font_color", Color(0.54, 0.94, 1.0))
	top_bar.add_child(page_title)

	var rand10_btn := Button.new()
	rand10_btn.text = "🎲 다른 랜덤 10명"
	rand10_btn.custom_minimum_size = Vector2(118, 36)
	rand10_btn.add_theme_font_size_override("font_size", 12)
	rand10_btn.add_theme_color_override("font_color", Color(1.0, 0.90, 0.45))
	rand10_btn.add_theme_stylebox_override("normal", _make_panel_style(Color(0.32, 0.22, 0.10), Color(1.0, 0.78, 0.26), 6, 2, 5))
	rand10_btn.pressed.connect(func() -> void:
		GameState.load_other_random_characters()
	)
	top_bar.add_child(rand10_btn)

	picker_toggle_btn = Button.new()
	picker_toggle_btn.text = "목록 ▼"
	picker_toggle_btn.custom_minimum_size = Vector2(72, 36)
	picker_toggle_btn.add_theme_font_size_override("font_size", 12)
	picker_toggle_btn.pressed.connect(func() -> void:
		_portrait_picker_open = not _portrait_picker_open
		_apply_layout_mode(GameState.is_portrait)
	)
	top_bar.add_child(picker_toggle_btn)

	var prev_btn := Button.new()
	prev_btn.text = "◀ 이전"
	prev_btn.custom_minimum_size = Vector2(64, 36)
	prev_btn.add_theme_font_size_override("font_size", 12)
	prev_btn.pressed.connect(func() -> void: _step_character(-1))
	top_bar.add_child(prev_btn)

	var next_btn := Button.new()
	next_btn.text = "다음 ▶"
	next_btn.custom_minimum_size = Vector2(64, 36)
	next_btn.add_theme_font_size_override("font_size", 12)
	next_btn.pressed.connect(func() -> void: _step_character(1))
	top_bar.add_child(next_btn)

	var full_btn := Button.new()
	full_btn.text = "전체화면"
	full_btn.custom_minimum_size = Vector2(68, 36)
	full_btn.add_theme_font_size_override("font_size", 12)
	full_btn.pressed.connect(func() -> void: GameState.toggle_fullscreen())
	top_bar.add_child(full_btn)

	# 2. Main Split Body (Character Picker + 18-Animation Showcase)
	body_split = BoxContainer.new()
	body_split.vertical = false
	body_split.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body_split.add_theme_constant_override("separation", 8)
	main_v.add_child(body_split)

	# Left/Top Pane: Character Picker
	picker_panel = PanelContainer.new()
	picker_panel.custom_minimum_size = Vector2(240, 180)
	picker_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	picker_panel.add_theme_stylebox_override("panel", _make_panel_style(Color(0.11, 0.14, 0.20), Color(0.28, 0.42, 0.58), 8, 2, 6))
	body_split.add_child(picker_panel)

	var pick_v := VBoxContainer.new()
	pick_v.add_theme_constant_override("separation", 5)
	picker_panel.add_child(pick_v)

	var f_bar := HBoxContainer.new()
	f_bar.add_theme_constant_override("separation", 4)
	pick_v.add_child(f_bar)

	filter_btns.clear()
	var hero_tab_lbl := "영웅 (%d)" % GameState.all_normal_specs.size()
	var anim_tab_lbl := "동물 (%d)" % GameState.BASE_BLUEPRINT_SPECS.size()
	for pair in [["all", "전체"], ["normal", hero_tab_lbl], ["animal", anim_tab_lbl]]:
		var fb := Button.new()
		fb.text = pair[1]
		fb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		fb.custom_minimum_size = Vector2(0, 30)
		fb.add_theme_font_size_override("font_size", 11)
		var fkey: String = pair[0]
		fb.pressed.connect(func() -> void:
			filter_mode = fkey
			_apply_filter()
		)
		f_bar.add_child(fb)
		filter_btns[fkey] = fb

	search_edit = LineEdit.new()
	search_edit.placeholder_text = "이름 / P번호 검색..."
	search_edit.clear_button_enabled = true
	search_edit.custom_minimum_size = Vector2(0, 30)
	search_edit.add_theme_font_size_override("font_size", 12)
	search_edit.text_changed.connect(func(txt: String) -> void:
		search_query = txt.strip_edges().to_lower()
		_apply_filter()
	)
	pick_v.add_child(search_edit)

	var pick_scroll := ScrollContainer.new()
	pick_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	pick_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	pick_v.add_child(pick_scroll)

	picker_list_box = VBoxContainer.new()
	picker_list_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	picker_list_box.add_theme_constant_override("separation", 4)
	pick_scroll.add_child(picker_list_box)

	# Right/Main Pane: Selected Character Info + Controls + 18-Animation Live Grid
	var right_v := VBoxContainer.new()
	right_v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_v.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right_v.add_theme_constant_override("separation", 6)
	body_split.add_child(right_v)

	# Character Summary & Playback Controls Bar
	var info_panel := PanelContainer.new()
	info_panel.add_theme_stylebox_override("panel", _make_panel_style(Color(0.13, 0.16, 0.22), Color(0.38, 0.56, 0.78), 8, 2, 6))
	right_v.add_child(info_panel)

	var info_h := HBoxContainer.new()
	info_h.add_theme_constant_override("separation", 8)
	info_panel.add_child(info_h)

	selected_portrait_tex = TextureRect.new()
	selected_portrait_tex.custom_minimum_size = Vector2(52, 52)
	selected_portrait_tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	selected_portrait_tex.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	info_h.add_child(selected_portrait_tex)

	var name_v := VBoxContainer.new()
	name_v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_v.alignment = BoxContainer.ALIGNMENT_CENTER
	info_h.add_child(name_v)

	selected_title_lbl = Label.new()
	selected_title_lbl.clip_text = true
	selected_title_lbl.add_theme_font_size_override("font_size", 15)
	selected_title_lbl.add_theme_color_override("font_color", Color(1.0, 0.90, 0.48))
	name_v.add_child(selected_title_lbl)

	selected_meta_lbl = Label.new()
	selected_meta_lbl.clip_text = true
	selected_meta_lbl.add_theme_font_size_override("font_size", 11)
	selected_meta_lbl.add_theme_color_override("font_color", Color(0.76, 0.86, 0.96))
	name_v.add_child(selected_meta_lbl)

	var ctrl_h := HBoxContainer.new()
	ctrl_h.add_theme_constant_override("separation", 5)
	ctrl_h.alignment = BoxContainer.ALIGNMENT_CENTER
	info_h.add_child(ctrl_h)

	play_pause_btn = Button.new()
	play_pause_btn.custom_minimum_size = Vector2(68, 36)
	play_pause_btn.add_theme_font_size_override("font_size", 12)
	play_pause_btn.pressed.connect(_toggle_play_pause)
	ctrl_h.add_child(play_pause_btn)

	speed_btn = Button.new()
	speed_btn.custom_minimum_size = Vector2(56, 36)
	speed_btn.add_theme_font_size_override("font_size", 12)
	speed_btn.pressed.connect(_cycle_speed)
	ctrl_h.add_child(speed_btn)

	flip_btn = Button.new()
	flip_btn.custom_minimum_size = Vector2(64, 36)
	flip_btn.add_theme_font_size_override("font_size", 12)
	flip_btn.pressed.connect(_toggle_flip)
	ctrl_h.add_child(flip_btn)

	_refresh_playback_buttons()

	# 18-Animation Live Grid inside ScrollContainer
	var grid_panel := PanelContainer.new()
	grid_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	grid_panel.add_theme_stylebox_override("panel", _make_panel_style(Color(0.10, 0.12, 0.17), Color(0.24, 0.34, 0.48), 8, 2, 6))
	right_v.add_child(grid_panel)

	var grid_scroll := ScrollContainer.new()
	grid_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	grid_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	grid_panel.add_child(grid_scroll)

	anim_grid = GridContainer.new()
	anim_grid.columns = 3
	anim_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	anim_grid.add_theme_constant_override("h_separation", 6)
	anim_grid.add_theme_constant_override("v_separation", 6)
	grid_scroll.add_child(anim_grid)

	_build_anim_cards()
	_build_spotlight_overlay()


func _build_anim_cards() -> void:
	for ch in anim_grid.get_children():
		ch.queue_free()
	_anim_cards.clear()

	for item in ANIM_DISPLAY:
		var aname: String = String(item["name"])
		var ko_lbl: String = String(item["ko"])
		var accent: Color = item["col"]

		var card := Button.new()
		_configure_scrollable_button(card)
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		card.custom_minimum_size = Vector2(120, 148)
		card.add_theme_stylebox_override("normal", _make_panel_style(Color(0.14, 0.17, 0.23), accent.darkened(0.35), 8, 2, 5))
		card.add_theme_stylebox_override("hover", _make_panel_style(Color(0.18, 0.22, 0.30), accent, 8, 2, 5))
		var aname_copy := aname
		card.pressed.connect(func() -> void:
			if _scroll_dragged:
				return
			_open_spotlight(aname_copy)
		)

		var vb := VBoxContainer.new()
		vb.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
		vb.add_theme_constant_override("separation", 2)
		card.add_child(vb)

		var hdr := HBoxContainer.new()
		hdr.mouse_filter = Control.MOUSE_FILTER_IGNORE
		vb.add_child(hdr)

		var lbl := Label.new()
		lbl.text = ko_lbl
		lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		lbl.clip_text = true
		lbl.add_theme_font_size_override("font_size", 11)
		lbl.add_theme_color_override("font_color", accent)
		lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hdr.add_child(lbl)

		var flbl := Label.new()
		flbl.text = "1/4"
		flbl.add_theme_font_size_override("font_size", 10)
		flbl.add_theme_color_override("font_color", Color(0.68, 0.74, 0.84))
		flbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hdr.add_child(flbl)

		var stage_bg := PanelContainer.new()
		stage_bg.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		stage_bg.size_flags_vertical = Control.SIZE_EXPAND_FILL
		stage_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
		stage_bg.add_theme_stylebox_override("panel", _make_panel_style(Color(0.19, 0.22, 0.28), Color(0.26, 0.30, 0.38), 6, 1, 2))
		vb.add_child(stage_bg)

		var tex_rect := TextureRect.new()
		tex_rect.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tex_rect.size_flags_vertical = Control.SIZE_EXPAND_FILL
		tex_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tex_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		tex_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		stage_bg.add_child(tex_rect)

		var sub_lbl := Label.new()
		sub_lbl.text = aname
		sub_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		sub_lbl.clip_text = true
		sub_lbl.add_theme_font_size_override("font_size", 10)
		sub_lbl.add_theme_color_override("font_color", Color(0.62, 0.68, 0.78))
		sub_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		vb.add_child(sub_lbl)

		anim_grid.add_child(card)
		_anim_cards.append({
			"anim_name": aname,
			"tex_rect": tex_rect,
			"frame_lbl": flbl,
			"card_btn": card,
		})


func _build_spotlight_overlay() -> void:
	spotlight_overlay = PanelContainer.new()
	spotlight_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	spotlight_overlay.visible = false
	spotlight_overlay.add_theme_stylebox_override("panel", _make_panel_style(Color(0.04, 0.05, 0.08, 0.88), Color(0, 0, 0, 0), 0, 0, 14))
	add_child(spotlight_overlay)

	var center := CenterContainer.new()
	center.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	center.size_flags_vertical = Control.SIZE_EXPAND_FILL
	spotlight_overlay.add_child(center)

	var modal := PanelContainer.new()
	modal.custom_minimum_size = Vector2(460, 420)
	modal.add_theme_stylebox_override("panel", _make_panel_style(Color(0.12, 0.15, 0.21), Color(0.45, 0.88, 1.0), 12, 2, 12))
	center.add_child(modal)

	var mv := VBoxContainer.new()
	mv.add_theme_constant_override("separation", 8)
	modal.add_child(mv)

	var mh := HBoxContainer.new()
	mh.add_theme_constant_override("separation", 8)
	mv.add_child(mh)

	spotlight_title_lbl = Label.new()
	spotlight_title_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	spotlight_title_lbl.add_theme_font_size_override("font_size", 15)
	spotlight_title_lbl.add_theme_color_override("font_color", Color(0.55, 0.94, 1.0))
	mh.add_child(spotlight_title_lbl)

	var close_btn := Button.new()
	close_btn.text = "✕ 닫기"
	close_btn.custom_minimum_size = Vector2(74, 34)
	close_btn.add_theme_font_size_override("font_size", 12)
	close_btn.pressed.connect(_close_spotlight)
	mh.add_child(close_btn)

	var big_box := PanelContainer.new()
	big_box.custom_minimum_size = Vector2(0, 210)
	big_box.add_theme_stylebox_override("panel", _make_panel_style(Color(0.19, 0.22, 0.28), Color(0.34, 0.42, 0.54), 8, 1, 6))
	mv.add_child(big_box)

	spotlight_main_tex = TextureRect.new()
	spotlight_main_tex.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	spotlight_main_tex.size_flags_vertical = Control.SIZE_EXPAND_FILL
	spotlight_main_tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	spotlight_main_tex.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	big_box.add_child(spotlight_main_tex)

	var step_h := HBoxContainer.new()
	step_h.alignment = BoxContainer.ALIGNMENT_CENTER
	step_h.add_theme_constant_override("separation", 8)
	mv.add_child(step_h)

	var prev_f := Button.new()
	prev_f.text = "⏮ 이전 프레임"
	prev_f.custom_minimum_size = Vector2(106, 34)
	prev_f.add_theme_font_size_override("font_size", 12)
	prev_f.pressed.connect(func() -> void: _step_spotlight_frame(-1))
	step_h.add_child(prev_f)

	var toggle_f := Button.new()
	toggle_f.text = "▶/⏸ 재생"
	toggle_f.custom_minimum_size = Vector2(88, 34)
	toggle_f.add_theme_font_size_override("font_size", 12)
	toggle_f.pressed.connect(func() -> void:
		if spotlight_manual_frame >= 0:
			spotlight_manual_frame = -1
			is_playing = true
		else:
			is_playing = not is_playing
		_refresh_playback_buttons()
	)
	step_h.add_child(toggle_f)

	var next_f := Button.new()
	next_f.text = "다음 프레임 ⏭"
	next_f.custom_minimum_size = Vector2(106, 34)
	next_f.add_theme_font_size_override("font_size", 12)
	next_f.pressed.connect(func() -> void: _step_spotlight_frame(1))
	step_h.add_child(next_f)

	spotlight_frame_lbl = Label.new()
	spotlight_frame_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	spotlight_frame_lbl.add_theme_font_size_override("font_size", 12)
	spotlight_frame_lbl.add_theme_color_override("font_color", Color(1.0, 0.90, 0.48))
	mv.add_child(spotlight_frame_lbl)

	# 4-frame raw sprite strip underneath
	var strip_h := HBoxContainer.new()
	strip_h.alignment = BoxContainer.ALIGNMENT_CENTER
	strip_h.add_theme_constant_override("separation", 6)
	mv.add_child(strip_h)

	spotlight_strip_rects.clear()
	spotlight_strip_panels.clear()
	for col in range(SpriteFactory.COLS):
		var sp := PanelContainer.new()
		sp.custom_minimum_size = Vector2(96, 98)
		sp.add_theme_stylebox_override("panel", _make_panel_style(Color(0.18, 0.21, 0.27), Color(0.32, 0.38, 0.48), 6, 2, 4))
		var sv := VBoxContainer.new()
		sv.add_theme_constant_override("separation", 2)
		sp.add_child(sv)

		var tr := TextureRect.new()
		tr.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tr.size_flags_vertical = Control.SIZE_EXPAND_FILL
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		sv.add_child(tr)

		var cl := Label.new()
		cl.text = "Frame %d" % (col + 1)
		cl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		cl.add_theme_font_size_override("font_size", 10)
		cl.add_theme_color_override("font_color", Color(0.75, 0.80, 0.90))
		sv.add_child(cl)

		strip_h.add_child(sp)
		spotlight_strip_panels.append(sp)
		spotlight_strip_rects.append(tr)


func _on_layout_changed(portrait: bool) -> void:
	_apply_layout_mode(portrait)


func _apply_layout_mode(portrait: bool) -> void:
	if body_split == null:
		return
	body_split.vertical = portrait
	picker_toggle_btn.visible = portrait
	if portrait:
		picker_panel.visible = _portrait_picker_open
		picker_panel.custom_minimum_size = Vector2(0, 220)
		picker_panel.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		picker_toggle_btn.text = "목록 ▲" if _portrait_picker_open else "목록 ▼"
		anim_grid.columns = 3
		for c in _anim_cards:
			(c["card_btn"] as Button).custom_minimum_size = Vector2(100, 134)
	else:
		picker_panel.visible = true
		picker_panel.custom_minimum_size = Vector2(236, 0)
		picker_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
		anim_grid.columns = 6
		for c in _anim_cards:
			(c["card_btn"] as Button).custom_minimum_size = Vector2(96, 138)


func _apply_filter() -> void:
	filtered_char_ids.clear()
	for cid in all_char_ids:
		var spec: Dictionary = GameState.characters[cid]
		var is_bp := bool(spec["is_blueprint"])
		if filter_mode == "normal" and is_bp:
			continue
		if filter_mode == "animal" and not is_bp:
			continue
		if not search_query.is_empty():
			var hay := "%s %s %s" % [String(spec["id"]), String(spec["folder"]), String(spec["name"])]
			if not hay.to_lower().contains(search_query):
				continue
		filtered_char_ids.append(cid)

	for fkey in filter_btns.keys():
		var fb: Button = filter_btns[fkey]
		var active := (String(fkey) == filter_mode)
		fb.add_theme_stylebox_override("normal", _make_panel_style(
			Color(0.20, 0.34, 0.50) if active else Color(0.14, 0.17, 0.23),
			Color(0.48, 0.88, 1.0) if active else Color(0.28, 0.34, 0.44),
			6, 2 if active else 1, 4
		))

	_rebuild_picker_list()


func _rebuild_picker_list() -> void:
	for ch in picker_list_box.get_children():
		ch.queue_free()

	for cid in filtered_char_ids:
		var spec: Dictionary = GameState.characters[cid]
		var is_bp := bool(spec["is_blueprint"])
		var b := Button.new()
		_configure_scrollable_button(b)
		b.custom_minimum_size = Vector2(0, 34)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.clip_text = true
		b.add_theme_font_size_override("font_size", 12)
		if is_bp:
			b.text = " [동물] %s" % String(spec["name"])
		else:
			b.text = " %s · %.0fcm" % [String(spec["name"]), float(spec.get("height_cm", 170.0))]

		var is_sel := (cid == selected_char_id)
		var bg_c := Color(0.18, 0.36, 0.48) if is_sel else (Color(0.14, 0.20, 0.26) if is_bp else Color(0.14, 0.16, 0.22))
		var br_c := Color(0.46, 0.94, 1.0) if is_sel else Color(0.26, 0.32, 0.42)
		b.add_theme_stylebox_override("normal", _make_panel_style(bg_c, br_c, 6, 2 if is_sel else 1, 5))

		var cid_copy := cid
		b.pressed.connect(func() -> void:
			if _scroll_dragged:
				return
			_select_character(cid_copy)
			if GameState.is_portrait and _portrait_picker_open:
				_portrait_picker_open = false
				_apply_layout_mode(true)
		)
		picker_list_box.add_child(b)


func _load_atlas_texture_nonblocking(res_path: String) -> Texture2D:
	if res_path.is_empty():
		return null
	if SpriteFactory.has_texture(res_path):
		return SpriteFactory.get_texture_nonblocking(res_path)
	if not SpriteFactory.is_lazy_character_asset(res_path):
		return SpriteFactory.load_texture_safe(res_path)
	return null


func _select_character(cid: String) -> void:
	if not GameState.characters.has(cid):
		return
	selected_char_id = cid
	var spec: Dictionary = GameState.characters[cid]
	var is_bp := bool(spec["is_blueprint"])

	var idx_in_list := filtered_char_ids.find(cid)
	var pos_str := "(%d/%d)" % [idx_in_list + 1, filtered_char_ids.size()] if idx_in_list >= 0 else ""

	selected_title_lbl.text = "%s  %s" % [String(spec["name"]), pos_str]
	if is_bp:
		selected_meta_lbl.text = "동물 청사진 · %s · HP %d | ATK %d | SPD %.0f · 카드 터치 시 확대" % [
			String(spec["role"]), int(spec["hp"]), int(spec["atk"]), float(spec["speed"])
		]
	else:
		selected_meta_lbl.text = "%s · 키 %.1fcm · HP %d | ATK %d | SPD %.0f · 카드 터치 시 확대" % [
			String(spec["folder"]), float(spec.get("height_cm", 170.0)), int(spec["hp"]), int(spec["atk"]), float(spec["speed"])
		]
	selected_portrait_tex.texture = SpriteFactory.get_texture_nonblocking(String(spec["profile_path"]))

	# Build AtlasTextures for all 18 rows x 4 cols for this character (non-blocking; auto-refreshes when background load completes)
	_current_atlas_tex = _load_atlas_texture_nonblocking(String(spec["atlas_path"]))
	_row_frame_textures.clear()
	_row_seq_indices.clear()

	for r in range(SpriteFactory.ROW_ANIMS.size()):
		var rspec: Dictionary = SpriteFactory.ROW_ANIMS[r]
		var aname: String = String(rspec["name"])
		var frames: Array[AtlasTexture] = []
		if _current_atlas_tex != null:
			for c in range(SpriteFactory.COLS):
				var at := AtlasTexture.new()
				at.atlas = _current_atlas_tex
				at.region = Rect2(c * SpriteFactory.CELL_W, r * SpriteFactory.CELL_H, SpriteFactory.CELL_W, SpriteFactory.CELL_H)
				frames.append(at)
		_row_frame_textures[aname] = frames
		var seq: Array[int] = []
		if bool(rspec.get("ping_pong", false)):
			seq.assign([0, 1, 2, 3, 2, 1])
		else:
			seq.assign([0, 1, 2, 3])
		_row_seq_indices[aname] = seq

	_play_time = 0.0
	spotlight_manual_frame = -1
	_rebuild_picker_list()
	_update_all_animation_frames()
	if spotlight_overlay != null and spotlight_overlay.visible and not spotlight_anim_name.is_empty():
		_refresh_spotlight_strip()


func _step_character(delta_idx: int) -> void:
	if filtered_char_ids.is_empty():
		return
	var cur := filtered_char_ids.find(selected_char_id)
	if cur < 0:
		cur = 0
	else:
		cur = (cur + delta_idx + filtered_char_ids.size()) % filtered_char_ids.size()
	_select_character(filtered_char_ids[cur])


func _toggle_play_pause() -> void:
	is_playing = not is_playing
	if is_playing:
		spotlight_manual_frame = -1
	_refresh_playback_buttons()


func _cycle_speed() -> void:
	if speed_mult < 0.75:
		speed_mult = 1.0
	elif speed_mult < 1.25:
		speed_mult = 1.5
	else:
		speed_mult = 0.5
	_refresh_playback_buttons()


func _toggle_flip() -> void:
	flip_horizontal = not flip_horizontal
	_refresh_playback_buttons()
	_update_all_animation_frames()


func _refresh_playback_buttons() -> void:
	if play_pause_btn != null:
		play_pause_btn.text = "⏸ 정지" if is_playing else "▶ 재생"
	if speed_btn != null:
		speed_btn.text = "%.1fx" % speed_mult
	if flip_btn != null:
		flip_btn.text = "반전:ON" if flip_horizontal else "반전:OFF"
		flip_btn.add_theme_stylebox_override("normal", _make_panel_style(
			Color(0.20, 0.36, 0.48) if flip_horizontal else Color(0.16, 0.19, 0.25),
			Color(0.46, 0.92, 1.0) if flip_horizontal else Color(0.32, 0.38, 0.48),
			6, 2 if flip_horizontal else 1, 4
		))


func _compute_frame_col(aname: String) -> int:
	if not _anim_spec_map.has(aname) or not _row_seq_indices.has(aname):
		return 0
	var rspec: Dictionary = _anim_spec_map[aname]
	var seq: Array = _row_seq_indices[aname]
	var fps: float = maxf(0.5, float(rspec["fps"]))
	var is_loop: bool = bool(rspec["loop"])
	var step_count := seq.size()
	if is_loop:
		var idx := int(floor(_play_time * fps)) % step_count
		return int(seq[idx])
	else:
		# One-shot animations (attack / hit / death) hold the final frame briefly (~0.55s) before replaying
		var active_dur := float(step_count) / fps
		var hold_dur := 0.55
		var t_in_cycle := fmod(_play_time, active_dur + hold_dur)
		var idx := mini(step_count - 1, int(floor(t_in_cycle * fps)))
		return int(seq[idx])


func _process(delta: float) -> void:
	if is_playing:
		_play_time += delta * speed_mult
	_update_all_animation_frames()


func _update_all_animation_frames() -> void:
	for card in _anim_cards:
		var aname: String = String(card["anim_name"])
		var tr: TextureRect = card["tex_rect"]
		var flbl: Label = card["frame_lbl"]
		var frames: Array = _row_frame_textures.get(aname, [])
		if frames.is_empty():
			tr.texture = null
			flbl.text = "-/4"
			continue
		var col := _compute_frame_col(aname)
		tr.texture = frames[col]
		tr.flip_h = flip_horizontal
		flbl.text = "%d/4" % (col + 1)

	if spotlight_overlay != null and spotlight_overlay.visible and not spotlight_anim_name.is_empty():
		var frames: Array = _row_frame_textures.get(spotlight_anim_name, [])
		if not frames.is_empty():
			var col := spotlight_manual_frame if spotlight_manual_frame >= 0 else _compute_frame_col(spotlight_anim_name)
			col = clampi(col, 0, frames.size() - 1)
			spotlight_main_tex.texture = frames[col]
			spotlight_main_tex.flip_h = flip_horizontal
			var fps := float(_anim_spec_map.get(spotlight_anim_name, {}).get("fps", 6.0))
			spotlight_frame_lbl.text = "Frame %d / 4  ·  기본 속도 %.1f FPS (현재 %.1fx)%s" % [
				col + 1, fps, speed_mult, " · [수동 정지]" if spotlight_manual_frame >= 0 else ""
			]
			for i in range(spotlight_strip_panels.size()):
				var active := (i == col)
				spotlight_strip_panels[i].add_theme_stylebox_override("panel", _make_panel_style(
					Color(0.24, 0.30, 0.38) if active else Color(0.16, 0.19, 0.25),
					Color(1.0, 0.86, 0.36) if active else Color(0.30, 0.36, 0.46),
					6, 2 if active else 1, 4
				))
				if i < spotlight_strip_rects.size():
					spotlight_strip_rects[i].flip_h = flip_horizontal


func _open_spotlight(aname: String) -> void:
	spotlight_anim_name = aname
	spotlight_manual_frame = -1
	var ko := aname
	for item in ANIM_DISPLAY:
		if String(item["name"]) == aname:
			ko = "%s (%s)" % [String(item["ko"]), aname]
			break
	var cname := String(GameState.characters.get(selected_char_id, {}).get("name", ""))
	spotlight_title_lbl.text = "%s — %s" % [cname, ko]
	_refresh_spotlight_strip()
	spotlight_overlay.visible = true
	_update_all_animation_frames()


func _refresh_spotlight_strip() -> void:
	var frames: Array = _row_frame_textures.get(spotlight_anim_name, [])
	for i in range(spotlight_strip_rects.size()):
		spotlight_strip_rects[i].texture = frames[i] if i < frames.size() else null
		spotlight_strip_rects[i].flip_h = flip_horizontal


func _step_spotlight_frame(step: int) -> void:
	if spotlight_anim_name.is_empty():
		return
	var cur := spotlight_manual_frame if spotlight_manual_frame >= 0 else _compute_frame_col(spotlight_anim_name)
	spotlight_manual_frame = (cur + step + SpriteFactory.COLS) % SpriteFactory.COLS
	is_playing = false
	_refresh_playback_buttons()
	_update_all_animation_frames()


func _close_spotlight() -> void:
	spotlight_overlay.visible = false
	spotlight_anim_name = ""
	spotlight_manual_frame = -1


func _on_back_pressed() -> void:
	get_tree().change_scene_to_file("res://scenes/main_menu.tscn")
