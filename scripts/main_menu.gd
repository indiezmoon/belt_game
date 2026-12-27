extends Control

## Mobile-Responsive Main Screen UI Controller (Portrait & Landscape)
## - 8 Character Select Slots (4x2 grid in Portrait, 8x1 row in Landscape)
## - Touch-scrollable Character Roster (Normal Heroes + Animal Blueprints + Produced 20% Blueprints)
## - Blueprint Workshop: produce a Blueprint Character (20% stats of original) from any owned Normal Character
## - Seoul 25 Districts Stage Selector & Sticky Mobile Battle Launch Bar

var active_slot_cursor: int = -1
var roster_filter: String = "all" # "all", "normal", "blueprint"
var roster_search_query: String = ""
var roster_sort_mode: int = 0 # 0 = default, 1 = tallest first, 2 = shortest first
var stage_filter_boss_only: bool = false
var workshop_selected_norm_id: String = "p145"
var upgrade_selected_norm_id: String = "p145"
var active_mobile_tab: int = 0 # 0 = Roster, 1 = Level-Up, 2 = Workshop, 3 = Stages (Portrait)

# Touch-scroll drag guard so swiping lists on mobile never misfires button taps
var _pointer_down := false
var _pointer_start := Vector2.ZERO
var _scroll_dragged := false

var header_status_lbl: Label
var draft_banner_lbl: Label
var normal_auto_btn: Button
var slots_grid: GridContainer
var slot_buttons: Array[Button] = []

var tab_btns: Array[Button] = []
var body_split: BoxContainer
var left_pane: VBoxContainer
var roster_panel: PanelContainer
var upgrade_panel: PanelContainer
var bp_panel: PanelContainer
var stage_panel: PanelContainer

var roster_grid: GridContainer
var roster_search_edit: LineEdit
var roster_sort_btn: Button
var upgrade_xp_lbl: Label
var upgrade_list_box: VBoxContainer
var upgrade_portrait_tex: TextureRect
var upgrade_info_lbl: RichTextLabel
var upgrade_btn: Button
var workshop_option_box: VBoxContainer
var workshop_info_lbl: RichTextLabel
var workshop_produce_btn: Button

var stage_list_box: VBoxContainer
var stage_preview_tex: TextureRect
var stage_title_lbl: Label
var stage_boss_box: HBoxContainer
var stage_boss_portrait: TextureRect
var stage_boss_lbl: Label
var start_battle_btn: Button

# Portrait sticky bottom launch bar
var portrait_launch_bar: PanelContainer
var portrait_stage_btn: Button
var portrait_start_btn: Button

# Background loader status & non-blocking portrait bindings
var bg_load_status_lbl: Label
var bg_load_bar: ProgressBar
var _portrait_bindings: Dictionary = {} # profile_path -> Array[TextureRect]


func _ready() -> void:
	_build_ui()
	GameState.state_changed.connect(_refresh_all)
	GameState.layout_changed.connect(_on_layout_changed)
	GameState.character_asset_loaded.connect(_on_character_asset_loaded)
	GameState.bg_load_progress_changed.connect(_on_bg_load_progress_changed)
	if GameState.pending_menu_tab >= 0:
		active_mobile_tab = GameState.pending_menu_tab
		GameState.pending_menu_tab = -1
	_ensure_valid_workshop_selection()
	_apply_layout_mode(GameState.is_portrait)
	_refresh_all()
	_on_bg_load_progress_changed(GameState.bg_loaded_chars, GameState.bg_total_chars, GameState.bg_is_loading)


func _bind_portrait_tex(tr: TextureRect, profile_path: String) -> void:
	tr.texture = SpriteFactory.get_texture_nonblocking(profile_path)
	if not _portrait_bindings.has(profile_path):
		_portrait_bindings[profile_path] = []
	var arr: Array = _portrait_bindings[profile_path]
	arr.append(tr)


func _prune_portrait_bindings() -> void:
	for k in _portrait_bindings.keys():
		var arr: Array = _portrait_bindings[k]
		var kept: Array = []
		for item in arr:
			if item != null and is_instance_valid(item) and not item.is_queued_for_deletion():
				kept.append(item)
		_portrait_bindings[k] = kept


func _on_character_asset_loaded(cid: String) -> void:
	if not GameState.characters.has(cid):
		return
	var p_path := String(GameState.characters[cid]["profile_path"])
	if not SpriteFactory.has_texture(p_path):
		return
	var tex := SpriteFactory.get_texture_nonblocking(p_path)
	if _portrait_bindings.has(p_path):
		var arr: Array = _portrait_bindings[p_path]
		for item in arr:
			if item != null and is_instance_valid(item) and not item.is_queued_for_deletion():
				(item as TextureRect).texture = tex


func _on_bg_load_progress_changed(loaded: int, total: int, is_loading: bool) -> void:
	if bg_load_bar != null:
		bg_load_bar.max_value = maxi(1, total)
		bg_load_bar.value = loaded
	if bg_load_status_lbl != null:
		if is_loading:
			bg_load_status_lbl.text = "⏳ 랜덤 %d명 백그라운드 로딩 중... (%d/%d)" % [total, loaded, total]
			bg_load_status_lbl.add_theme_color_override("font_color", Color(0.48, 0.92, 1.0))
		else:
			bg_load_status_lbl.text = "✓ 랜덤 %d명 에셋 로드 완료 (%d/%d · 전체 %d명 풀)" % [
				total, loaded, total, GameState.get_master_catalog_count()
			]
			bg_load_status_lbl.add_theme_color_override("font_color", Color(0.46, 1.0, 0.66))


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


func _clear_drag_flag_deferred() -> void:
	_scroll_dragged = false


func _configure_scrollable_button(btn: Button) -> void:
	btn.mouse_filter = Control.MOUSE_FILTER_PASS
	btn.action_mode = BaseButton.ACTION_MODE_BUTTON_RELEASE


func _make_panel_style(bg: Color, border: Color, radius: int = 8, bw: int = 2, pad: int = 7) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(bw)
	sb.set_corner_radius_all(radius)
	sb.set_content_margin_all(pad)
	return sb


func _build_ui() -> void:
	var bg := ColorRect.new()
	bg.color = Color(0.09, 0.11, 0.15, 1.0)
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

	# 1. Top Mobile Action & Status Bar
	var top_bar := HBoxContainer.new()
	top_bar.add_theme_constant_override("separation", 6)
	main_v.add_child(top_bar)

	var title_lbl := Label.new()
	title_lbl.text = "★ 서울 25개 구 BELT TD"
	title_lbl.add_theme_font_size_override("font_size", 16)
	title_lbl.add_theme_color_override("font_color", Color(0.98, 0.88, 0.46))
	top_bar.add_child(title_lbl)

	header_status_lbl = Label.new()
	header_status_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header_status_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	header_status_lbl.clip_text = true
	header_status_lbl.add_theme_font_size_override("font_size", 12)
	header_status_lbl.add_theme_color_override("font_color", Color(0.80, 0.90, 1.0))
	top_bar.add_child(header_status_lbl)

	var rand10_top_btn := Button.new()
	rand10_top_btn.text = "🎲 다른 랜덤 10명"
	rand10_top_btn.custom_minimum_size = Vector2(0, 34)
	rand10_top_btn.add_theme_font_size_override("font_size", 12)
	rand10_top_btn.add_theme_color_override("font_color", Color(1.0, 0.90, 0.45))
	rand10_top_btn.add_theme_stylebox_override("normal", _make_panel_style(Color(0.32, 0.22, 0.10), Color(1.0, 0.78, 0.26), 6, 2, 5))
	rand10_top_btn.pressed.connect(func() -> void:
		GameState.load_other_random_characters()
	)
	top_bar.add_child(rand10_top_btn)

	var anim_btn := Button.new()
	anim_btn.text = "애니메이션"
	anim_btn.custom_minimum_size = Vector2(0, 34)
	anim_btn.add_theme_font_size_override("font_size", 12)
	anim_btn.add_theme_color_override("font_color", Color(0.56, 0.96, 1.0))
	anim_btn.add_theme_stylebox_override("normal", _make_panel_style(Color(0.14, 0.26, 0.36), Color(0.36, 0.86, 1.0), 6, 2, 5))
	anim_btn.pressed.connect(func() -> void:
		get_tree().change_scene_to_file("res://scenes/animation_viewer.tscn")
	)
	top_bar.add_child(anim_btn)

	var reroll_btn := Button.new()
	reroll_btn.text = "보스 재배치"
	reroll_btn.custom_minimum_size = Vector2(0, 34)
	reroll_btn.add_theme_font_size_override("font_size", 12)
	reroll_btn.pressed.connect(func() -> void:
		GameState.reroll_boss_stages()
	)
	top_bar.add_child(reroll_btn)

	var redraft_btn := Button.new()
	redraft_btn.text = "새 캠페인"
	redraft_btn.custom_minimum_size = Vector2(0, 34)
	redraft_btn.add_theme_font_size_override("font_size", 12)
	redraft_btn.pressed.connect(func() -> void:
		GameState.start_new_draft_default()
	)
	top_bar.add_child(redraft_btn)

	var full_btn := Button.new()
	full_btn.text = "전체화면"
	full_btn.custom_minimum_size = Vector2(0, 34)
	full_btn.add_theme_font_size_override("font_size", 12)
	full_btn.pressed.connect(func() -> void:
		GameState.toggle_fullscreen()
	)
	top_bar.add_child(full_btn)

	# 2. 8 Character Select Slots Panel (4x2 in Portrait, 8x1 in Landscape)
	var slots_panel := PanelContainer.new()
	slots_panel.add_theme_stylebox_override("panel", _make_panel_style(Color(0.13, 0.16, 0.22), Color(0.32, 0.46, 0.68), 8, 2, 6))
	main_v.add_child(slots_panel)

	var slots_v := VBoxContainer.new()
	slots_v.add_theme_constant_override("separation", 4)
	slots_panel.add_child(slots_v)

	var slots_hdr := HBoxContainer.new()
	slots_hdr.add_theme_constant_override("separation", 6)
	slots_v.add_child(slots_hdr)

	draft_banner_lbl = Label.new()
	draft_banner_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	draft_banner_lbl.clip_text = true
	draft_banner_lbl.add_theme_font_size_override("font_size", 12)
	draft_banner_lbl.add_theme_color_override("font_color", Color(0.75, 0.95, 0.82))
	slots_hdr.add_child(draft_banner_lbl)

	normal_auto_btn = Button.new()
	normal_auto_btn.custom_minimum_size = Vector2(0, 28)
	normal_auto_btn.add_theme_font_size_override("font_size", 11)
	normal_auto_btn.pressed.connect(func() -> void:
		GameState.toggle_normal_auto_move_attack()
	)
	slots_hdr.add_child(normal_auto_btn)

	var clear_slots_btn := Button.new()
	clear_slots_btn.text = "슬롯 비우기"
	clear_slots_btn.custom_minimum_size = Vector2(0, 28)
	clear_slots_btn.add_theme_font_size_override("font_size", 11)
	clear_slots_btn.pressed.connect(func() -> void:
		for i in range(GameState.MAX_SLOTS):
			GameState.selected_slots[i] = ""
		if GameState.draft_open:
			GameState._sync_draft_owned_and_bosses()
		GameState.save_game()
		GameState.state_changed.emit()
	)
	slots_hdr.add_child(clear_slots_btn)

	slots_grid = GridContainer.new()
	slots_grid.columns = 8
	slots_grid.add_theme_constant_override("h_separation", 5)
	slots_grid.add_theme_constant_override("v_separation", 5)
	slots_v.add_child(slots_grid)

	slot_buttons.clear()
	for i in range(GameState.MAX_SLOTS):
		var sb := Button.new()
		sb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sb.custom_minimum_size = Vector2(104, 62)
		sb.clip_text = true
		var idx := i
		sb.pressed.connect(func() -> void:
			_on_slot_clicked(idx)
		)
		slots_grid.add_child(sb)
		slot_buttons.append(sb)

	# 3. Mobile Tab Switcher + Main Split Body
	body_split = HBoxContainer.new()
	body_split.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body_split.add_theme_constant_override("separation", 8)
	main_v.add_child(body_split)

	left_pane = VBoxContainer.new()
	left_pane.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left_pane.size_flags_vertical = Control.SIZE_EXPAND_FILL
	left_pane.size_flags_stretch_ratio = 1.25
	left_pane.add_theme_constant_override("separation", 6)
	body_split.add_child(left_pane)

	var tab_bar := HBoxContainer.new()
	tab_bar.add_theme_constant_override("separation", 6)
	left_pane.add_child(tab_bar)

	var tab_titles := [
		"1. 캐릭터",
		"2. 레벨업 (XP)",
		"3. 청사진 (20%)",
		"4. 스테이지",
	]
	tab_btns.clear()
	for ti in range(tab_titles.size()):
		var tb := Button.new()
		tb.text = tab_titles[ti]
		tb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tb.custom_minimum_size = Vector2(0, 38)
		tb.add_theme_font_size_override("font_size", 12)
		var tab_idx := ti
		tb.pressed.connect(func() -> void:
			active_mobile_tab = tab_idx
			_update_tab_visibility()
		)
		tab_bar.add_child(tb)
		tab_btns.append(tb)

	# Panel A: Touch-Scrollable Character Roster
	roster_panel = PanelContainer.new()
	roster_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	roster_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	roster_panel.add_theme_stylebox_override("panel", _make_panel_style(Color(0.12, 0.15, 0.20), Color(0.26, 0.36, 0.50), 8, 2, 6))
	left_pane.add_child(roster_panel)

	var roster_v := VBoxContainer.new()
	roster_v.add_theme_constant_override("separation", 6)
	roster_panel.add_child(roster_v)

	# Random 10 Pool Bar + Live Background Asset Loading Progress
	var pool_bar := PanelContainer.new()
	pool_bar.add_theme_stylebox_override("panel", _make_panel_style(Color(0.14, 0.18, 0.26), Color(0.40, 0.62, 0.86), 6, 1, 5))
	roster_v.add_child(pool_bar)

	var pool_h := HBoxContainer.new()
	pool_h.add_theme_constant_override("separation", 6)
	pool_bar.add_child(pool_h)

	var load_v := VBoxContainer.new()
	load_v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	load_v.alignment = BoxContainer.ALIGNMENT_CENTER
	load_v.add_theme_constant_override("separation", 3)
	pool_h.add_child(load_v)

	bg_load_status_lbl = Label.new()
	bg_load_status_lbl.clip_text = true
	bg_load_status_lbl.add_theme_font_size_override("font_size", 11)
	bg_load_status_lbl.add_theme_color_override("font_color", Color(0.48, 0.92, 1.0))
	bg_load_status_lbl.text = "⏳ 랜덤 10명 에셋 백그라운드 로딩 준비..."
	load_v.add_child(bg_load_status_lbl)

	bg_load_bar = ProgressBar.new()
	bg_load_bar.max_value = 10
	bg_load_bar.value = 0
	bg_load_bar.show_percentage = false
	bg_load_bar.custom_minimum_size = Vector2(0, 6)
	bg_load_bar.add_theme_stylebox_override("fill", _make_panel_style(Color(0.24, 0.86, 0.98), Color(0.65, 0.96, 1.0), 3, 1, 0))
	load_v.add_child(bg_load_bar)

	var rand10_roster_btn := Button.new()
	rand10_roster_btn.text = "🎲 다른 랜덤 10명"
	rand10_roster_btn.custom_minimum_size = Vector2(132, 34)
	rand10_roster_btn.add_theme_font_size_override("font_size", 12)
	rand10_roster_btn.add_theme_color_override("font_color", Color(1.0, 0.92, 0.46))
	rand10_roster_btn.add_theme_stylebox_override("normal", _make_panel_style(Color(0.34, 0.23, 0.10), Color(1.0, 0.80, 0.28), 6, 2, 5))
	rand10_roster_btn.pressed.connect(func() -> void:
		GameState.load_other_random_characters()
	)
	pool_h.add_child(rand10_roster_btn)

	var filter_h := HBoxContainer.new()
	filter_h.add_theme_constant_override("separation", 6)
	roster_v.add_child(filter_h)

	for f_pair in [["all", "전체 (All)"], ["normal", "영웅 (100%)"], ["blueprint", "청사진 (반복소환)"]]:
		var fb := Button.new()
		fb.text = f_pair[1]
		fb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		fb.custom_minimum_size = Vector2(0, 34)
		fb.add_theme_font_size_override("font_size", 12)
		var f_key: String = f_pair[0]
		fb.pressed.connect(func() -> void:
			roster_filter = f_key
			_refresh_roster()
		)
		filter_h.add_child(fb)

	var search_h := HBoxContainer.new()
	search_h.add_theme_constant_override("separation", 6)
	roster_v.add_child(search_h)

	roster_search_edit = LineEdit.new()
	roster_search_edit.placeholder_text = "이름 / P번호 / 키(cm) 검색..."
	roster_search_edit.clear_button_enabled = true
	roster_search_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	roster_search_edit.custom_minimum_size = Vector2(0, 32)
	roster_search_edit.add_theme_font_size_override("font_size", 12)
	roster_search_edit.text_changed.connect(func(new_text: String) -> void:
		roster_search_query = new_text.strip_edges().to_lower()
		_refresh_roster()
	)
	search_h.add_child(roster_search_edit)

	roster_sort_btn = Button.new()
	roster_sort_btn.text = "정렬: 기본순"
	roster_sort_btn.custom_minimum_size = Vector2(112, 32)
	roster_sort_btn.add_theme_font_size_override("font_size", 12)
	roster_sort_btn.pressed.connect(func() -> void:
		roster_sort_mode = (roster_sort_mode + 1) % 3
		match roster_sort_mode:
			0:
				roster_sort_btn.text = "정렬: 기본순"
			1:
				roster_sort_btn.text = "정렬: 키 큰순 ▼"
			2:
				roster_sort_btn.text = "정렬: 키 작은순 ▲"
		_refresh_roster()
	)
	search_h.add_child(roster_sort_btn)

	var roster_scroll := ScrollContainer.new()
	roster_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	roster_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	roster_v.add_child(roster_scroll)

	roster_grid = GridContainer.new()
	roster_grid.columns = 2
	roster_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	roster_grid.add_theme_constant_override("h_separation", 6)
	roster_grid.add_theme_constant_override("v_separation", 6)
	roster_scroll.add_child(roster_grid)

	# Panel B: Normal Character Level-Up (XP Upgrade)
	upgrade_panel = PanelContainer.new()
	upgrade_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	upgrade_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	upgrade_panel.add_theme_stylebox_override("panel", _make_panel_style(Color(0.11, 0.19, 0.16), Color(0.32, 0.86, 0.56), 8, 2, 8))
	left_pane.add_child(upgrade_panel)

	var upg_v := VBoxContainer.new()
	upg_v.add_theme_constant_override("separation", 6)
	upgrade_panel.add_child(upg_v)

	var upg_hdr := HBoxContainer.new()
	upg_hdr.add_theme_constant_override("separation", 8)
	upg_v.add_child(upg_hdr)

	var upg_title := Label.new()
	upg_title.text = "★ 영웅 레벨업 (XP로 능력치 강화)"
	upg_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	upg_title.add_theme_font_size_override("font_size", 14)
	upg_title.add_theme_color_override("font_color", Color(0.46, 1.0, 0.68))
	upg_hdr.add_child(upg_title)

	upgrade_xp_lbl = Label.new()
	upgrade_xp_lbl.add_theme_font_size_override("font_size", 14)
	upgrade_xp_lbl.add_theme_color_override("font_color", Color(1.0, 0.92, 0.45))
	upg_hdr.add_child(upgrade_xp_lbl)

	var upg_scroll := ScrollContainer.new()
	upg_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	upg_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	upg_v.add_child(upg_scroll)

	upgrade_list_box = VBoxContainer.new()
	upgrade_list_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	upgrade_list_box.add_theme_constant_override("separation", 5)
	upg_scroll.add_child(upgrade_list_box)

	var upg_card := PanelContainer.new()
	upg_card.add_theme_stylebox_override("panel", _make_panel_style(Color(0.09, 0.13, 0.15), Color(0.28, 0.64, 0.46), 6, 1, 6))
	upg_v.add_child(upg_card)

	var upg_card_h := HBoxContainer.new()
	upg_card_h.add_theme_constant_override("separation", 8)
	upg_card.add_child(upg_card_h)

	upgrade_portrait_tex = TextureRect.new()
	upgrade_portrait_tex.custom_minimum_size = Vector2(64, 62)
	upgrade_portrait_tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	upgrade_portrait_tex.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	upg_card_h.add_child(upgrade_portrait_tex)

	upgrade_info_lbl = RichTextLabel.new()
	upgrade_info_lbl.bbcode_enabled = true
	upgrade_info_lbl.fit_content = true
	upgrade_info_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	upgrade_info_lbl.custom_minimum_size = Vector2(0, 74)
	upgrade_info_lbl.add_theme_font_size_override("normal_font_size", 12)
	upgrade_info_lbl.add_theme_font_size_override("bold_font_size", 13)
	upg_card_h.add_child(upgrade_info_lbl)

	upgrade_btn = Button.new()
	upgrade_btn.custom_minimum_size = Vector2(0, 44)
	upgrade_btn.add_theme_font_size_override("font_size", 14)
	upgrade_btn.pressed.connect(_on_upgrade_character_pressed)
	upg_v.add_child(upgrade_btn)

	# Panel C: Blueprint Workshop (20% Stats)
	bp_panel = PanelContainer.new()
	bp_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bp_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	bp_panel.add_theme_stylebox_override("panel", _make_panel_style(Color(0.11, 0.17, 0.24), Color(0.24, 0.68, 0.88), 8, 2, 8))
	left_pane.add_child(bp_panel)

	var bp_v := VBoxContainer.new()
	bp_v.add_theme_constant_override("separation", 6)
	bp_panel.add_child(bp_v)

	var bp_title := Label.new()
	bp_title.text = "★ 청사진 제작소 (20% 스탯 반복소환 유닛 제작)"
	bp_title.add_theme_font_size_override("font_size", 14)
	bp_title.add_theme_color_override("font_color", Color(0.45, 0.92, 1.0))
	bp_v.add_child(bp_title)

	var bp_scroll := ScrollContainer.new()
	bp_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	bp_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	bp_v.add_child(bp_scroll)

	workshop_option_box = VBoxContainer.new()
	workshop_option_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	workshop_option_box.add_theme_constant_override("separation", 5)
	bp_scroll.add_child(workshop_option_box)

	workshop_info_lbl = RichTextLabel.new()
	workshop_info_lbl.bbcode_enabled = true
	workshop_info_lbl.fit_content = true
	workshop_info_lbl.custom_minimum_size = Vector2(0, 74)
	workshop_info_lbl.add_theme_font_size_override("normal_font_size", 13)
	workshop_info_lbl.add_theme_font_size_override("bold_font_size", 14)
	bp_v.add_child(workshop_info_lbl)

	workshop_produce_btn = Button.new()
	workshop_produce_btn.custom_minimum_size = Vector2(0, 44)
	workshop_produce_btn.add_theme_font_size_override("font_size", 14)
	workshop_produce_btn.pressed.connect(_on_produce_blueprint_pressed)
	bp_v.add_child(workshop_produce_btn)

	# Panel C: Seoul 25 Districts Stage Selector & Preview
	stage_panel = PanelContainer.new()
	stage_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	stage_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	stage_panel.size_flags_stretch_ratio = 1.05
	stage_panel.add_theme_stylebox_override("panel", _make_panel_style(Color(0.15, 0.15, 0.20), Color(0.68, 0.56, 0.28), 8, 2, 6))
	body_split.add_child(stage_panel)

	var stage_v := VBoxContainer.new()
	stage_v.add_theme_constant_override("separation", 6)
	stage_panel.add_child(stage_v)

	var st_hdr := HBoxContainer.new()
	st_hdr.add_theme_constant_override("separation", 6)
	stage_v.add_child(st_hdr)

	var st_lbl := Label.new()
	st_lbl.text = "★ 서울 25개 자치구 스테이지"
	st_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	st_lbl.add_theme_font_size_override("font_size", 14)
	st_lbl.add_theme_color_override("font_color", Color(1.0, 0.86, 0.42))
	st_hdr.add_child(st_lbl)

	var boss_filter_btn := Button.new()
	boss_filter_btn.toggle_mode = true
	boss_filter_btn.text = "★ 보스 지역만"
	boss_filter_btn.custom_minimum_size = Vector2(0, 34)
	boss_filter_btn.add_theme_font_size_override("font_size", 12)
	boss_filter_btn.toggled.connect(func(on: bool) -> void:
		stage_filter_boss_only = on
		_refresh_stages()
	)
	st_hdr.add_child(boss_filter_btn)

	var st_scroll := ScrollContainer.new()
	st_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	st_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	stage_v.add_child(st_scroll)

	stage_list_box = VBoxContainer.new()
	stage_list_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	stage_list_box.add_theme_constant_override("separation", 5)
	st_scroll.add_child(stage_list_box)

	var prev_card := PanelContainer.new()
	prev_card.add_theme_stylebox_override("panel", _make_panel_style(Color(0.10, 0.11, 0.15), Color(0.42, 0.44, 0.54), 6, 1, 6))
	stage_v.add_child(prev_card)

	var prev_v := VBoxContainer.new()
	prev_v.add_theme_constant_override("separation", 4)
	prev_card.add_child(prev_v)

	stage_title_lbl = Label.new()
	stage_title_lbl.clip_text = true
	stage_title_lbl.add_theme_font_size_override("font_size", 13)
	stage_title_lbl.add_theme_color_override("font_color", Color(1.0, 0.92, 0.62))
	prev_v.add_child(stage_title_lbl)

	stage_preview_tex = TextureRect.new()
	stage_preview_tex.custom_minimum_size = Vector2(0, 58)
	stage_preview_tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	stage_preview_tex.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	prev_v.add_child(stage_preview_tex)

	stage_boss_box = HBoxContainer.new()
	stage_boss_box.add_theme_constant_override("separation", 8)
	prev_v.add_child(stage_boss_box)

	stage_boss_portrait = TextureRect.new()
	stage_boss_portrait.custom_minimum_size = Vector2(48, 44)
	stage_boss_portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	stage_boss_portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	stage_boss_box.add_child(stage_boss_portrait)

	stage_boss_lbl = Label.new()
	stage_boss_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	stage_boss_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	stage_boss_lbl.add_theme_font_size_override("font_size", 12)
	stage_boss_box.add_child(stage_boss_lbl)

	start_battle_btn = Button.new()
	start_battle_btn.custom_minimum_size = Vector2(0, 44)
	start_battle_btn.add_theme_font_size_override("font_size", 15)
	start_battle_btn.add_theme_stylebox_override("normal", _make_panel_style(Color(0.78, 0.24, 0.22), Color(1.0, 0.80, 0.36), 8, 2, 6))
	start_battle_btn.pressed.connect(_on_start_battle_pressed)
	prev_v.add_child(start_battle_btn)

	# 4. Portrait Sticky Bottom Quick-Launch Bar (always reachable in Portrait mode!)
	portrait_launch_bar = PanelContainer.new()
	portrait_launch_bar.add_theme_stylebox_override("panel", _make_panel_style(Color(0.14, 0.15, 0.22), Color(0.72, 0.58, 0.28), 8, 2, 6))
	main_v.add_child(portrait_launch_bar)

	var pl_h := HBoxContainer.new()
	pl_h.add_theme_constant_override("separation", 6)
	portrait_launch_bar.add_child(pl_h)

	portrait_stage_btn = Button.new()
	portrait_stage_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	portrait_stage_btn.custom_minimum_size = Vector2(0, 48)
	portrait_stage_btn.clip_text = true
	portrait_stage_btn.add_theme_font_size_override("font_size", 12)
	portrait_stage_btn.pressed.connect(func() -> void:
		active_mobile_tab = 3
		_update_tab_visibility()
	)
	pl_h.add_child(portrait_stage_btn)

	portrait_start_btn = Button.new()
	portrait_start_btn.custom_minimum_size = Vector2(185, 48)
	portrait_start_btn.add_theme_font_size_override("font_size", 15)
	portrait_start_btn.add_theme_stylebox_override("normal", _make_panel_style(Color(0.78, 0.24, 0.22), Color(1.0, 0.80, 0.36), 8, 2, 6))
	portrait_start_btn.pressed.connect(_on_start_battle_pressed)
	pl_h.add_child(portrait_start_btn)


func _on_layout_changed(portrait: bool) -> void:
	_apply_layout_mode(portrait)
	_refresh_all()


func _apply_layout_mode(portrait: bool) -> void:
	slots_grid.columns = 4 if portrait else 8
	for sb in slot_buttons:
		sb.custom_minimum_size = Vector2(108, 66) if portrait else Vector2(102, 60)

	if portrait:
		# Move stage_panel inside left_pane as Tab 4 so all 4 tabs stack cleanly full-width
		if stage_panel.get_parent() != left_pane:
			stage_panel.get_parent().remove_child(stage_panel)
			left_pane.add_child(stage_panel)
		tab_btns[3].visible = true
		portrait_launch_bar.visible = true
	else:
		# Landscape: Stage panel sits side-by-side on the right!
		if stage_panel.get_parent() != body_split:
			stage_panel.get_parent().remove_child(stage_panel)
			body_split.add_child(stage_panel)
		if active_mobile_tab == 3:
			active_mobile_tab = 0
		tab_btns[3].visible = false
		stage_panel.visible = true
		portrait_launch_bar.visible = false

	_update_tab_visibility()


func _update_tab_visibility() -> void:
	var portrait := GameState.is_portrait
	roster_panel.visible = (active_mobile_tab == 0)
	upgrade_panel.visible = (active_mobile_tab == 1)
	bp_panel.visible = (active_mobile_tab == 2)
	if portrait:
		stage_panel.visible = (active_mobile_tab == 3)
		portrait_launch_bar.visible = (active_mobile_tab != 3)
	else:
		stage_panel.visible = true
		portrait_launch_bar.visible = false

	for i in range(tab_btns.size()):
		var active := (i == active_mobile_tab)
		var bg_c := Color(0.22, 0.34, 0.50) if active else Color(0.14, 0.17, 0.23)
		var br_c := Color(0.48, 0.88, 1.0) if active else Color(0.28, 0.34, 0.44)
		tab_btns[i].add_theme_stylebox_override("normal", _make_panel_style(bg_c, br_c, 6, 2 if active else 1, 5))


func _on_slot_clicked(slot_idx: int) -> void:
	var cur := GameState.selected_slots[slot_idx]
	if not cur.is_empty():
		active_slot_cursor = slot_idx
		GameState.set_slot(slot_idx, "")
	else:
		active_slot_cursor = -1 if active_slot_cursor == slot_idx else slot_idx
		_refresh_slots()


func _ensure_valid_workshop_selection() -> void:
	if not GameState.owned_normals.has(workshop_selected_norm_id):
		if not GameState.owned_normals.is_empty():
			workshop_selected_norm_id = GameState.owned_normals[0]
		else:
			workshop_selected_norm_id = "p145"
	if not GameState.owned_normals.has(upgrade_selected_norm_id):
		if not GameState.owned_normals.is_empty():
			upgrade_selected_norm_id = GameState.owned_normals[0]
		else:
			upgrade_selected_norm_id = "p145"


func _refresh_all() -> void:
	_ensure_valid_workshop_selection()
	var cleared_cnt := 0
	for s in range(1, 26):
		var p: Dictionary = GameState.stage_progress.get(s, {})
		if bool(p.get("cleared", false)):
			cleared_cnt += 1

	header_status_lbl.text = "XP %d | 영웅 %d/%d (전체 %d) | 청사진 %d | 클리어 %d/25" % [
		GameState.player_xp,
		GameState.owned_normals.size(),
		GameState.get_total_normal_count(),
		GameState.get_master_catalog_count(),
		GameState.produced_blueprints.size(),
		cleared_cnt,
	]
	_prune_portrait_bindings()

	if GameState.draft_open:
		draft_banner_lbl.text = "출전 슬롯 (%d/8) — 최대 8명 선택! 미선택 영웅은 서울 25개 구 보스로 배치됩니다." % GameState.get_filled_slot_count()
	else:
		draft_banner_lbl.text = "출전 슬롯 (%d/8) — 캐릭터를 터치해 장착/해제하세요." % GameState.get_filled_slot_count()

	_refresh_normal_auto_btn()
	_refresh_slots()
	_refresh_roster()
	_refresh_upgrade_panel()
	_refresh_workshop()
	_refresh_stages()
	_refresh_stage_preview()


func _refresh_normal_auto_btn() -> void:
	if normal_auto_btn == null:
		return
	if GameState.normal_auto_move_attack:
		normal_auto_btn.text = "★ 영웅 자동이동·공격: ON"
		normal_auto_btn.add_theme_color_override("font_color", Color(0.45, 1.0, 0.68))
		normal_auto_btn.add_theme_stylebox_override("normal", _make_panel_style(Color(0.14, 0.34, 0.24), Color(0.38, 0.96, 0.62), 6, 2, 5))
	else:
		normal_auto_btn.text = "영웅 자동이동·공격: OFF"
		normal_auto_btn.add_theme_color_override("font_color", Color(0.88, 0.90, 0.96))
		normal_auto_btn.add_theme_stylebox_override("normal", _make_panel_style(Color(0.18, 0.21, 0.28), Color(0.40, 0.48, 0.62), 6, 1, 5))


func _refresh_slots() -> void:
	for i in range(GameState.MAX_SLOTS):
		var btn := slot_buttons[i]
		var cid := GameState.selected_slots[i]
		for ch in btn.get_children():
			ch.queue_free()

		var is_cursor := (active_slot_cursor == i)
		if cid.is_empty() or not GameState.characters.has(cid):
			btn.text = "[%d]\n+ 빈 슬롯" % (i + 1)
			btn.add_theme_font_size_override("font_size", 11)
			var bcol := Color(0.95, 0.85, 0.32) if is_cursor else Color(0.30, 0.34, 0.42)
			btn.add_theme_stylebox_override("normal", _make_panel_style(Color(0.11, 0.13, 0.17), bcol, 6, 2, 4))
		else:
			btn.text = ""
			var spec: Dictionary = GameState.characters[cid]
			var is_bp := bool(spec["is_blueprint"])
			var border := Color(0.28, 0.85, 1.0) if is_bp else Color(0.94, 0.72, 0.28)
			if is_cursor:
				border = Color(0.35, 1.0, 0.55)
			btn.add_theme_stylebox_override("normal", _make_panel_style(Color(0.16, 0.20, 0.28), border, 6, 2, 4))

			var h := HBoxContainer.new()
			h.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
			h.mouse_filter = Control.MOUSE_FILTER_IGNORE
			h.add_theme_constant_override("separation", 4)
			btn.add_child(h)

			var tr := TextureRect.new()
			tr.custom_minimum_size = Vector2(40, 50)
			tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			_bind_portrait_tex(tr, String(spec["profile_path"]))
			if bool(spec["is_produced_blueprint"]):
				tr.modulate = Color(0.58, 0.92, 1.0)
			tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
			h.add_child(tr)

			var vb := VBoxContainer.new()
			vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			vb.alignment = BoxContainer.ALIGNMENT_CENTER
			vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
			h.add_child(vb)

			var nl := Label.new()
			nl.text = "%d.%s" % [i + 1, String(spec["name"])]
			nl.clip_text = true
			nl.add_theme_font_size_override("font_size", 11)
			nl.mouse_filter = Control.MOUSE_FILTER_IGNORE
			vb.add_child(nl)

			var tag := Label.new()
			if is_bp:
				tag.text = "EN %d | %.1fs" % [int(spec["cost"]), float(spec["cooldown"])]
				tag.add_theme_color_override("font_color", Color(0.45, 0.92, 1.0))
			else:
				tag.text = "Lv.%d · %.0fcm · ATK%d" % [GameState.get_character_level(cid), float(spec.get("height_cm", 170.0)), int(spec["atk"])]
				tag.add_theme_color_override("font_color", Color(1.0, 0.84, 0.42))
			tag.clip_text = true
			tag.add_theme_font_size_override("font_size", 10)
			tag.mouse_filter = Control.MOUSE_FILTER_IGNORE
			vb.add_child(tag)


func _refresh_roster() -> void:
	for ch in roster_grid.get_children():
		ch.queue_free()

	var ordered_ids: Array[String] = []
	for spec in GameState.all_normal_specs:
		ordered_ids.append(String(spec["id"]))
	for nid in GameState.produced_blueprints:
		var bpid := "bp_" + nid
		if GameState.characters.has(bpid):
			ordered_ids.append(bpid)
	for spec in GameState.BASE_BLUEPRINT_SPECS:
		ordered_ids.append(String(spec["id"]))

	if roster_sort_mode == 1:
		ordered_ids.sort_custom(func(a: String, b: String) -> bool:
			return float(GameState.characters[a].get("height_cm", 170.0)) > float(GameState.characters[b].get("height_cm", 170.0))
		)
	elif roster_sort_mode == 2:
		ordered_ids.sort_custom(func(a: String, b: String) -> bool:
			return float(GameState.characters[a].get("height_cm", 170.0)) < float(GameState.characters[b].get("height_cm", 170.0))
		)

	for cid in ordered_ids:
		var spec: Dictionary = GameState.characters[cid]
		var is_bp := bool(spec["is_blueprint"])
		if roster_filter == "normal" and is_bp:
			continue
		if roster_filter == "blueprint" and not is_bp:
			continue
		if not roster_search_query.is_empty():
			var hay := "%s %s %s %.1fcm" % [
				String(spec["id"]),
				String(spec["folder"]),
				String(spec["name"]),
				float(spec.get("height_cm", 170.0)),
			]
			if not hay.to_lower().contains(roster_search_query):
				continue

		var available := GameState.is_character_available_for_player(cid)
		var equipped := GameState.is_in_selected_slots(cid)

		var card := Button.new()
		_configure_scrollable_button(card)
		card.custom_minimum_size = Vector2(180, 74)
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		card.disabled = not available

		var bg_col := Color(0.15, 0.18, 0.24)
		var br_col := Color(0.30, 0.36, 0.46)
		if equipped:
			bg_col = Color(0.17, 0.31, 0.23)
			br_col = Color(0.36, 0.96, 0.54)
		elif not available:
			bg_col = Color(0.12, 0.11, 0.13)
			br_col = Color(0.45, 0.22, 0.24)
		elif is_bp:
			br_col = Color(0.24, 0.72, 0.92)
		card.add_theme_stylebox_override("normal", _make_panel_style(bg_col, br_col, 6, 2, 5))

		var cid_copy := cid
		card.pressed.connect(func() -> void:
			if _scroll_dragged:
				return
			GameState.toggle_select_character(cid_copy, active_slot_cursor)
			active_slot_cursor = -1
		)

		var hb := HBoxContainer.new()
		hb.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hb.add_theme_constant_override("separation", 6)
		card.add_child(hb)

		var tr := TextureRect.new()
		tr.custom_minimum_size = Vector2(52, 62)
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		_bind_portrait_tex(tr, String(spec["profile_path"]))
		if bool(spec["is_produced_blueprint"]):
			tr.modulate = Color(0.55, 0.92, 1.0)
		elif not available:
			tr.modulate = Color(0.45, 0.45, 0.48)
		tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hb.add_child(tr)

		var vb := VBoxContainer.new()
		vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		vb.alignment = BoxContainer.ALIGNMENT_CENTER
		vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hb.add_child(vb)

		var nl := Label.new()
		if not is_bp:
			var clv := GameState.get_character_level(cid)
			nl.text = ("%s [Lv.%d]" % [String(spec["name"]), clv]) if clv > 1 else String(spec["name"])
		else:
			nl.text = String(spec["name"])
		nl.clip_text = true
		nl.add_theme_font_size_override("font_size", 13)
		nl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		vb.add_child(nl)

		var sl := Label.new()
		if not is_bp or bool(spec["is_produced_blueprint"]):
			sl.text = "%.1fcm · HP %d | ATK %d" % [float(spec.get("height_cm", 170.0)), int(spec["hp"]), int(spec["atk"])]
		else:
			sl.text = "HP %d | ATK %d" % [int(spec["hp"]), int(spec["atk"])]
		sl.clip_text = true
		sl.add_theme_font_size_override("font_size", 11)
		sl.add_theme_color_override("font_color", Color(0.78, 0.84, 0.92))
		sl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		vb.add_child(sl)

		var st := Label.new()
		if equipped:
			st.text = "✓ 장착됨 (SELECTED)"
			st.add_theme_color_override("font_color", Color(0.42, 1.0, 0.58))
		elif not available:
			st.text = "★ 서울 지역 보스"
			st.add_theme_color_override("font_color", Color(1.0, 0.58, 0.46))
		elif bool(spec["is_produced_blueprint"]):
			st.text = "청사진 20%% · EN %d" % int(spec["cost"])
			st.add_theme_color_override("font_color", Color(0.42, 0.92, 1.0))
		elif is_bp:
			st.text = "반복소환 EN %d (%.1fs)" % [int(spec["cost"]), float(spec["cooldown"])]
			st.add_theme_color_override("font_color", Color(0.42, 0.92, 1.0))
		else:
			if GameState.normal_auto_move_attack:
				st.text = "영웅 (100% 자동이동·공격)"
				st.add_theme_color_override("font_color", Color(0.46, 1.0, 0.68))
			else:
				st.text = "영웅 (100% 직접조작)"
				st.add_theme_color_override("font_color", Color(1.0, 0.85, 0.44))
		st.add_theme_font_size_override("font_size", 11)
		st.mouse_filter = Control.MOUSE_FILTER_IGNORE
		vb.add_child(st)

		roster_grid.add_child(card)


func _refresh_upgrade_panel() -> void:
	if upgrade_list_box == null:
		return
	upgrade_xp_lbl.text = "★ 보유 XP: %d" % GameState.player_xp

	for ch in upgrade_list_box.get_children():
		ch.queue_free()

	if GameState.owned_normals.is_empty():
		var empty_l := Label.new()
		empty_l.text = "팀에 일반 영웅을 1명 이상 선택하면 전투에서 획득한 XP로 레벨업할 수 있습니다!"
		empty_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		empty_l.add_theme_font_size_override("font_size", 13)
		upgrade_list_box.add_child(empty_l)
		upgrade_portrait_tex.texture = null
		upgrade_info_lbl.text = ""
		upgrade_btn.disabled = true
		upgrade_btn.text = "보유 영웅 없음"
		return

	for nid in GameState.owned_normals:
		if not GameState.characters.has(nid):
			continue
		var spec: Dictionary = GameState.characters[nid]
		var lvl := GameState.get_character_level(nid)
		var cost := GameState.get_upgrade_xp_cost(nid)
		var can_up := GameState.can_upgrade_character(nid)
		var b := Button.new()
		_configure_scrollable_button(b)
		b.custom_minimum_size = Vector2(0, 42)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		var status_str := "[★ MAX]" if lvl >= GameState.MAX_CHAR_LEVEL else ("[▲ 강화가능 %d XP]" % cost if can_up else "[필요 %d XP]" % cost)
		b.text = "  Lv.%d  %s  (HP %d · ATK %d)   %s" % [
			lvl,
			String(spec["name"]),
			int(spec["hp"]),
			int(spec["atk"]),
			status_str,
		]
		b.add_theme_font_size_override("font_size", 12)
		if nid == upgrade_selected_norm_id:
			b.add_theme_stylebox_override("normal", _make_panel_style(Color(0.16, 0.34, 0.24), Color(0.42, 1.0, 0.64), 6, 2, 6))
		elif can_up:
			b.add_theme_stylebox_override("normal", _make_panel_style(Color(0.14, 0.22, 0.20), Color(0.32, 0.72, 0.48), 6, 1, 6))
		var nid_copy := nid
		b.pressed.connect(func() -> void:
			if _scroll_dragged:
				return
			upgrade_selected_norm_id = nid_copy
			_refresh_upgrade_panel()
		)
		upgrade_list_box.add_child(b)

	if not GameState.characters.has(upgrade_selected_norm_id):
		return
	var cur: Dictionary = GameState.characters[upgrade_selected_norm_id]
	var cur_lvl := GameState.get_character_level(upgrade_selected_norm_id)
	var cost := GameState.get_upgrade_xp_cost(upgrade_selected_norm_id)
	_bind_portrait_tex(upgrade_portrait_tex, String(cur["profile_path"]))

	if cur_lvl >= GameState.MAX_CHAR_LEVEL:
		upgrade_info_lbl.text = (
			"[b]%s[/b]  [color=#6bff9e]Lv.%d (MAX)[/color] · 키 %.1fcm\n" % [String(cur["name"]), cur_lvl, float(cur.get("height_cm", 170.0))]
			+ "• HP [color=#ffd86b]%d[/color] | ATK [color=#ffd86b]%d[/color] | DEF [color=#ffd86b]%d[/color] | SPD [color=#ffd86b]%.1f[/color]\n" % [int(cur["hp"]), int(cur["atk"]), int(cur["def"]), float(cur["speed"])]
			+ "• 최고 레벨에 도달했습니다!"
		)
		upgrade_btn.disabled = true
		upgrade_btn.text = "★ MAX LEVEL (Lv.%d 달성)" % GameState.MAX_CHAR_LEVEL
		upgrade_btn.add_theme_stylebox_override("normal", _make_panel_style(Color(0.18, 0.22, 0.26), Color(0.40, 0.48, 0.56), 8, 1, 6))
	else:
		var nxt := GameState.get_stats_at_level(upgrade_selected_norm_id, cur_lvl + 1)
		var d_hp := int(nxt["hp"]) - int(cur["hp"])
		var d_atk := int(nxt["atk"]) - int(cur["atk"])
		var d_def := int(nxt["def"]) - int(cur["def"])
		var bp_note := "\n[color=#6beeff]※ 보유 중인 20% 청사진 유닛 스탯도 함께 상승합니다.[/color]" if GameState.produced_blueprints.has(upgrade_selected_norm_id) else ""
		upgrade_info_lbl.text = (
			"[b]%s[/b]  [color=#ffd86b]Lv.%d[/color] → [color=#6bff9e]Lv.%d[/color]  (키 %.1fcm)\n" % [String(cur["name"]), cur_lvl, cur_lvl + 1, float(cur.get("height_cm", 170.0))]
			+ "• HP %d → [color=#6bff9e]%d (+%d)[/color] | ATK %d → [color=#6bff9e]%d (+%d)[/color]\n" % [int(cur["hp"]), int(nxt["hp"]), d_hp, int(cur["atk"]), int(nxt["atk"]), d_atk]
			+ "• DEF %d → [color=#6bff9e]%d (+%d)[/color] | SPD %.1f → [color=#6bff9e]%.1f[/color]%s" % [int(cur["def"]), int(nxt["def"]), d_def, float(cur["speed"]), float(nxt["speed"]), bp_note]
		)
		var can_up := GameState.can_upgrade_character(upgrade_selected_norm_id)
		upgrade_btn.disabled = not can_up
		if can_up:
			upgrade_btn.text = "▲ 레벨업! (Lv.%d → Lv.%d · %d XP 사용)" % [cur_lvl, cur_lvl + 1, cost]
			upgrade_btn.add_theme_stylebox_override("normal", _make_panel_style(Color(0.16, 0.48, 0.28), Color(0.45, 1.0, 0.68), 8, 2, 6))
		else:
			upgrade_btn.text = "XP 부족 (필요 %d XP / 보유 %d XP · 전투 승리로 획득)" % [cost, GameState.player_xp]
			upgrade_btn.add_theme_stylebox_override("normal", _make_panel_style(Color(0.20, 0.20, 0.24), Color(0.45, 0.45, 0.52), 8, 1, 6))


func _on_upgrade_character_pressed() -> void:
	GameState.upgrade_normal_character(upgrade_selected_norm_id)


func _refresh_workshop() -> void:
	for ch in workshop_option_box.get_children():
		ch.queue_free()

	if GameState.owned_normals.is_empty():
		var empty_l := Label.new()
		empty_l.text = "팀에 일반 영웅을 1명 이상 선택하거나 서울 보스를 생포하면 20% 스탯 청사진을 제작할 수 있습니다!"
		empty_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		empty_l.add_theme_font_size_override("font_size", 13)
		workshop_option_box.add_child(empty_l)
		workshop_info_lbl.text = ""
		workshop_produce_btn.disabled = true
		workshop_produce_btn.text = "보유 영웅 없음"
		return

	for nid in GameState.owned_normals:
		var spec: Dictionary = GameState.characters[nid]
		var already := GameState.produced_blueprints.has(nid)
		var b := Button.new()
		_configure_scrollable_button(b)
		b.custom_minimum_size = Vector2(0, 42)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.text = "  Lv.%d %s   %s" % [
			GameState.get_character_level(nid),
			String(spec["name"]),
			"[✓ 청사진 제작 완료]" if already else "[제작 가능 -> 20% 스탯]",
		]
		b.add_theme_font_size_override("font_size", 13)
		if nid == workshop_selected_norm_id:
			b.add_theme_stylebox_override("normal", _make_panel_style(Color(0.16, 0.30, 0.42), Color(0.42, 0.92, 1.0), 6, 2, 6))
		var nid_copy := nid
		b.pressed.connect(func() -> void:
			if _scroll_dragged:
				return
			workshop_selected_norm_id = nid_copy
			_refresh_workshop()
		)
		workshop_option_box.add_child(b)

	var orig: Dictionary = GameState.characters[workshop_selected_norm_id]
	var bp_hp := maxi(1, int(round(float(orig["hp"]) * 0.20)))
	var bp_atk := maxi(1, int(round(float(orig["atk"]) * 0.20)))
	var bp_def := maxi(0, int(round(float(orig["def"]) * 0.20)))
	var already_made := GameState.produced_blueprints.has(workshop_selected_norm_id)

	workshop_info_lbl.text = (
		"[b]%s[/b] (Lv.%d · 키 %.1fcm)\n" % [String(orig["name"]), GameState.get_character_level(workshop_selected_norm_id), float(orig.get("height_cm", 170.0))]
		+ "• 원본 영웅 (100%%): HP [color=#ffd86b]%d[/color] | ATK [color=#ffd86b]%d[/color] | DEF [color=#ffd86b]%d[/color]\n" % [int(orig["hp"]), int(orig["atk"]), int(orig["def"])]
		+ "• 청사진 유닛 (20%%): HP [color=#6beeff]%d[/color] | ATK [color=#6beeff]%d[/color] | DEF [color=#6beeff]%d[/color] (에너지 반복 소환)" % [bp_hp, bp_atk, bp_def]
	)

	if already_made:
		workshop_produce_btn.disabled = true
		workshop_produce_btn.text = "✓ 이미 제작된 청사진입니다"
	else:
		workshop_produce_btn.disabled = false
		workshop_produce_btn.text = "★ 20% 청사진 캐릭터 제작하기"


func _on_produce_blueprint_pressed() -> void:
	GameState.produce_blueprint_from_normal(workshop_selected_norm_id)


func _refresh_stages() -> void:
	for ch in stage_list_box.get_children():
		ch.queue_free()

	for s in range(1, 26):
		var d := GameState.get_district(s)
		var boss_id: String = d["boss_id"]
		if stage_filter_boss_only and boss_id.is_empty():
			continue

		var sb := Button.new()
		_configure_scrollable_button(sb)
		sb.alignment = HORIZONTAL_ALIGNMENT_LEFT
		sb.custom_minimum_size = Vector2(0, 40)
		sb.clip_text = true
		sb.add_theme_font_size_override("font_size", 13)

		var status_tag := ""
		if not boss_id.is_empty() and GameState.characters.has(boss_id):
			status_tag = "  ★ 보스: %s" % String(GameState.characters[boss_id]["name"])
		elif bool(d["boss_recruited"]):
			status_tag = "  ✓ 보스 영입완료"
		elif bool(d["cleared"]):
			status_tag = "  ✓ 클리어"

		sb.text = " %02d. %s (%s)%s" % [s, String(d["ko"]), String(d["landmark"]), status_tag]

		var is_sel := (s == GameState.current_stage_num)
		if is_sel:
			sb.add_theme_stylebox_override("normal", _make_panel_style(Color(0.28, 0.24, 0.14), Color(1.0, 0.84, 0.32), 6, 2, 6))
		elif not boss_id.is_empty():
			sb.add_theme_stylebox_override("normal", _make_panel_style(Color(0.20, 0.15, 0.18), Color(0.86, 0.48, 0.36), 6, 1, 6))

		var stage_copy := s
		sb.pressed.connect(func() -> void:
			if _scroll_dragged:
				return
			GameState.current_stage_num = stage_copy
			GameState.save_game()
			_refresh_stages()
			_refresh_stage_preview()
		)
		stage_list_box.add_child(sb)


func _refresh_stage_preview() -> void:
	var d := GameState.get_district(GameState.current_stage_num)
	stage_title_lbl.text = "Stage %02d · 서울 %s — %s" % [
		int(d["stage"]),
		String(d["ko"]),
		String(d["landmark"]),
	]
	stage_preview_tex.texture = SpriteFactory.load_texture_safe(String(d["bg_path"]))

	var boss_id: String = d["boss_id"]
	var short_boss := "수비대 지역"
	if not boss_id.is_empty() and GameState.characters.has(boss_id):
		var bspec: Dictionary = GameState.characters[boss_id]
		short_boss = "★보스: " + String(bspec["name"])
		stage_boss_portrait.visible = true
		_bind_portrait_tex(stage_boss_portrait, String(bspec["profile_path"]))
		stage_boss_lbl.text = "★ 보스 NPC: %s (%.1fcm · HP %d / ATK %d)\n※ 보스를 죽이지 않고 적 타워만 파괴하면 아군 팀으로 영입!" % [
			String(bspec["name"]),
			float(bspec.get("height_cm", 170.0)),
			int(round(float(bspec["hp"]) * (1.35 + float(GameState.current_stage_num) * 0.04))),
			int(bspec["atk"]),
		]
		stage_boss_lbl.add_theme_color_override("font_color", Color(1.0, 0.88, 0.48))
	else:
		stage_boss_portrait.visible = false
		if bool(d["boss_recruited"]):
			short_boss = "✓영입완료"
			stage_boss_lbl.text = "✓ 해당 구역 보스를 이미 아군 팀으로 영입했습니다."
			stage_boss_lbl.add_theme_color_override("font_color", Color(0.52, 0.96, 0.66))
		else:
			stage_boss_lbl.text = "일반 수비대 주둔 구역입니다. 적 타워를 파괴해 해방하세요!"
			stage_boss_lbl.add_theme_color_override("font_color", Color(0.76, 0.82, 0.90))

	var filled := GameState.get_filled_slot_count()
	start_battle_btn.disabled = (filled == 0)
	portrait_start_btn.disabled = (filled == 0)

	portrait_stage_btn.text = "Stage %02d %s (%s)\n[지역 변경 ▲]" % [
		int(d["stage"]),
		String(d["ko"]),
		short_boss,
	]

	if filled == 0:
		start_battle_btn.text = "슬롯에 캐릭터를 1명 이상 선택하세요!"
		portrait_start_btn.text = "캐릭터 선택 필요"
	else:
		start_battle_btn.text = "▶ 전투 시작 — Stage %02d %s (%d/8)" % [
			int(d["stage"]),
			String(d["ko"]),
			filled,
		]
		portrait_start_btn.text = "▶ 전투 시작 (%d/8)" % filled


func _on_start_battle_pressed() -> void:
	if GameState.get_filled_slot_count() <= 0:
		return
	GameState.lock_draft_if_needed()
	get_tree().change_scene_to_file("res://scenes/battle.tscn")
