extends Control

## Main Screen UI Controller
## - 8 Character Select Slots (player can choose up to 8 characters)
## - Character Roster (Normal Heroes + Blueprint Animals + Produced 20% Blueprints)
## - Blueprint Workshop: produce a Blueprint Character (20% stats of original!) out of any owned Normal Character
## - Seoul 25 Districts Stage Selector: shows non-selected normal characters assigned as Boss NPCs to random Seoul stages

var active_slot_cursor: int = -1
var roster_filter: String = "all" # "all", "normal", "blueprint"
var stage_filter_boss_only: bool = false
var workshop_selected_norm_id: String = "norm_01"

var header_status_lbl: Label
var draft_banner_lbl: Label
var slot_buttons: Array[Button] = []
var roster_grid: GridContainer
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


func _ready() -> void:
	_build_ui()
	GameState.state_changed.connect(_refresh_all)
	_ensure_valid_workshop_selection()
	_refresh_all()


func _make_panel_style(bg: Color, border: Color, radius: int = 8, bw: int = 2) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(bw)
	sb.set_corner_radius_all(radius)
	sb.set_content_margin_all(8)
	return sb


func _build_ui() -> void:
	var bg := ColorRect.new()
	bg.color = Color(0.10, 0.12, 0.16, 1.0)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(bg)

	var root_margin := MarginContainer.new()
	root_margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root_margin.add_theme_constant_override("margin_left", 12)
	root_margin.add_theme_constant_override("margin_right", 12)
	root_margin.add_theme_constant_override("margin_top", 10)
	root_margin.add_theme_constant_override("margin_bottom", 10)
	add_child(root_margin)

	var main_v := VBoxContainer.new()
	main_v.add_theme_constant_override("separation", 8)
	root_margin.add_child(main_v)

	# 1. Top Title & Campaign Controls Bar
	var top_bar := HBoxContainer.new()
	top_bar.add_theme_constant_override("separation", 10)
	main_v.add_child(top_bar)

	var title_lbl := Label.new()
	title_lbl.text = "SEOUL 25 DISTRICTS · BELT-SCROLL TOWER DEFENSE"
	title_lbl.add_theme_font_size_override("font_size", 20)
	title_lbl.add_theme_color_override("font_color", Color(0.98, 0.88, 0.46))
	top_bar.add_child(title_lbl)

	header_status_lbl = Label.new()
	header_status_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header_status_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	header_status_lbl.add_theme_font_size_override("font_size", 14)
	header_status_lbl.add_theme_color_override("font_color", Color(0.80, 0.90, 1.0))
	top_bar.add_child(header_status_lbl)

	var reroll_btn := Button.new()
	reroll_btn.text = "[Re-Roll] Boss Stages"
	reroll_btn.tooltip_text = "Randomly re-assign all non-team normal characters as Boss NPCs across Seoul's 25 districts"
	reroll_btn.pressed.connect(func() -> void:
		GameState.reroll_boss_stages()
	)
	top_bar.add_child(reroll_btn)

	var redraft_btn := Button.new()
	redraft_btn.text = "[Reset] New Campaign Draft"
	redraft_btn.pressed.connect(func() -> void:
		GameState.start_new_draft_default()
	)
	top_bar.add_child(redraft_btn)

	# 2. 8 Character Select Slots Panel
	var slots_panel := PanelContainer.new()
	slots_panel.add_theme_stylebox_override("panel", _make_panel_style(Color(0.14, 0.17, 0.23), Color(0.32, 0.46, 0.68)))
	main_v.add_child(slots_panel)

	var slots_v := VBoxContainer.new()
	slots_v.add_theme_constant_override("separation", 4)
	slots_panel.add_child(slots_v)

	var slots_hdr := HBoxContainer.new()
	slots_v.add_child(slots_hdr)

	draft_banner_lbl = Label.new()
	draft_banner_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	draft_banner_lbl.add_theme_font_size_override("font_size", 13)
	draft_banner_lbl.add_theme_color_override("font_color", Color(0.75, 0.95, 0.82))
	slots_hdr.add_child(draft_banner_lbl)

	var clear_slots_btn := Button.new()
	clear_slots_btn.text = "Clear All 8 Slots"
	clear_slots_btn.add_theme_font_size_override("font_size", 12)
	clear_slots_btn.pressed.connect(func() -> void:
		for i in range(GameState.MAX_SLOTS):
			GameState.selected_slots[i] = ""
		if GameState.draft_open:
			GameState._sync_draft_owned_and_bosses()
		GameState.save_game()
		GameState.state_changed.emit()
	)
	slots_hdr.add_child(clear_slots_btn)

	var slots_h := HBoxContainer.new()
	slots_h.add_theme_constant_override("separation", 6)
	slots_v.add_child(slots_h)

	slot_buttons.clear()
	for i in range(GameState.MAX_SLOTS):
		var sb := Button.new()
		sb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sb.custom_minimum_size = Vector2(138, 76)
		sb.clip_text = true
		var idx := i
		sb.pressed.connect(func() -> void:
			_on_slot_clicked(idx)
		)
		slots_h.add_child(sb)
		slot_buttons.append(sb)

	# 3. Main 3-Column Content Area (Roster | Blueprint Workshop | Seoul 25 Districts Stage Select)
	var body_h := HBoxContainer.new()
	body_h.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body_h.add_theme_constant_override("separation", 10)
	main_v.add_child(body_h)

	# Column A: Character Roster (Choose up to 8 characters)
	var roster_panel := PanelContainer.new()
	roster_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	roster_panel.size_flags_stretch_ratio = 1.25
	roster_panel.add_theme_stylebox_override("panel", _make_panel_style(Color(0.13, 0.15, 0.20), Color(0.26, 0.34, 0.48)))
	body_h.add_child(roster_panel)

	var roster_v := VBoxContainer.new()
	roster_v.add_theme_constant_override("separation", 6)
	roster_panel.add_child(roster_v)

	var filter_h := HBoxContainer.new()
	filter_h.add_theme_constant_override("separation", 4)
	roster_v.add_child(filter_h)

	var r_lbl := Label.new()
	r_lbl.text = "Roster:"
	r_lbl.add_theme_font_size_override("font_size", 14)
	filter_h.add_child(r_lbl)

	for f_pair in [["all", "All"], ["normal", "Heroes (100%)"], ["blueprint", "Blueprints (Spawn)"]]:
		var fb := Button.new()
		fb.text = f_pair[1]
		fb.add_theme_font_size_override("font_size", 12)
		var f_key: String = f_pair[0]
		fb.pressed.connect(func() -> void:
			roster_filter = f_key
			_refresh_roster()
		)
		filter_h.add_child(fb)

	var roster_scroll := ScrollContainer.new()
	roster_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	roster_v.add_child(roster_scroll)

	roster_grid = GridContainer.new()
	roster_grid.columns = 3
	roster_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	roster_grid.add_theme_constant_override("h_separation", 6)
	roster_grid.add_theme_constant_override("v_separation", 6)
	roster_scroll.add_child(roster_grid)

	# Column B: Blueprint Workshop (Produce 20%-Stat Blueprint from Normal Character!)
	var bp_panel := PanelContainer.new()
	bp_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bp_panel.size_flags_stretch_ratio = 0.85
	bp_panel.add_theme_stylebox_override("panel", _make_panel_style(Color(0.11, 0.17, 0.24), Color(0.24, 0.68, 0.88)))
	body_h.add_child(bp_panel)

	var bp_v := VBoxContainer.new()
	bp_v.add_theme_constant_override("separation", 6)
	bp_panel.add_child(bp_v)

	var bp_title := Label.new()
	bp_title.text = "★ BLUEPRINT WORKSHOP (청사진 제작)"
	bp_title.add_theme_font_size_override("font_size", 14)
	bp_title.add_theme_color_override("font_color", Color(0.45, 0.90, 1.0))
	bp_v.add_child(bp_title)

	var bp_sub := Label.new()
	bp_sub.text = "Produce a repeatable Blueprint unit (20% stats) from any Normal Hero on your team:"
	bp_sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	bp_sub.add_theme_font_size_override("font_size", 12)
	bp_sub.add_theme_color_override("font_color", Color(0.75, 0.86, 0.94))
	bp_v.add_child(bp_sub)

	var bp_scroll := ScrollContainer.new()
	bp_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	bp_v.add_child(bp_scroll)

	workshop_option_box = VBoxContainer.new()
	workshop_option_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	workshop_option_box.add_theme_constant_override("separation", 4)
	bp_scroll.add_child(workshop_option_box)

	workshop_info_lbl = RichTextLabel.new()
	workshop_info_lbl.bbcode_enabled = true
	workshop_info_lbl.fit_content = true
	workshop_info_lbl.custom_minimum_size = Vector2(0, 108)
	workshop_info_lbl.add_theme_font_size_override("normal_font_size", 12)
	bp_v.add_child(workshop_info_lbl)

	workshop_produce_btn = Button.new()
	workshop_produce_btn.custom_minimum_size = Vector2(0, 40)
	workshop_produce_btn.add_theme_font_size_override("font_size", 14)
	workshop_produce_btn.pressed.connect(_on_produce_blueprint_pressed)
	bp_v.add_child(workshop_produce_btn)

	# Column C: Seoul 25 Districts Stage Selector & Boss Preview
	var stage_panel := PanelContainer.new()
	stage_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	stage_panel.size_flags_stretch_ratio = 1.25
	stage_panel.add_theme_stylebox_override("panel", _make_panel_style(Color(0.15, 0.15, 0.20), Color(0.68, 0.56, 0.28)))
	body_h.add_child(stage_panel)

	var stage_v := VBoxContainer.new()
	stage_v.add_theme_constant_override("separation", 6)
	stage_panel.add_child(stage_v)

	var st_hdr := HBoxContainer.new()
	stage_v.add_child(st_hdr)

	var st_lbl := Label.new()
	st_lbl.text = "★ SEOUL 25 DISTRICTS (서울 25개 구)"
	st_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	st_lbl.add_theme_font_size_override("font_size", 14)
	st_lbl.add_theme_color_override("font_color", Color(1.0, 0.86, 0.42))
	st_hdr.add_child(st_lbl)

	var boss_filter_btn := Button.new()
	boss_filter_btn.toggle_mode = true
	boss_filter_btn.text = "★ Boss Stages Only"
	boss_filter_btn.add_theme_font_size_override("font_size", 12)
	boss_filter_btn.toggled.connect(func(on: bool) -> void:
		stage_filter_boss_only = on
		_refresh_stages()
	)
	st_hdr.add_child(boss_filter_btn)

	var st_scroll := ScrollContainer.new()
	st_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	stage_v.add_child(st_scroll)

	stage_list_box = VBoxContainer.new()
	stage_list_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	stage_list_box.add_theme_constant_override("separation", 4)
	st_scroll.add_child(stage_list_box)

	# Selected Stage Preview Card
	var prev_card := PanelContainer.new()
	prev_card.add_theme_stylebox_override("panel", _make_panel_style(Color(0.10, 0.11, 0.15), Color(0.42, 0.44, 0.54), 6, 1))
	stage_v.add_child(prev_card)

	var prev_v := VBoxContainer.new()
	prev_v.add_theme_constant_override("separation", 5)
	prev_card.add_child(prev_v)

	stage_title_lbl = Label.new()
	stage_title_lbl.add_theme_font_size_override("font_size", 14)
	stage_title_lbl.add_theme_color_override("font_color", Color(1.0, 0.92, 0.62))
	prev_v.add_child(stage_title_lbl)

	stage_preview_tex = TextureRect.new()
	stage_preview_tex.custom_minimum_size = Vector2(0, 74)
	stage_preview_tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	stage_preview_tex.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	prev_v.add_child(stage_preview_tex)

	stage_boss_box = HBoxContainer.new()
	stage_boss_box.add_theme_constant_override("separation", 8)
	prev_v.add_child(stage_boss_box)

	stage_boss_portrait = TextureRect.new()
	stage_boss_portrait.custom_minimum_size = Vector2(54, 50)
	stage_boss_portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	stage_boss_portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	stage_boss_box.add_child(stage_boss_portrait)

	stage_boss_lbl = Label.new()
	stage_boss_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	stage_boss_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	stage_boss_lbl.add_theme_font_size_override("font_size", 12)
	stage_boss_box.add_child(stage_boss_lbl)

	start_battle_btn = Button.new()
	start_battle_btn.custom_minimum_size = Vector2(0, 42)
	start_battle_btn.add_theme_font_size_override("font_size", 16)
	start_battle_btn.add_theme_stylebox_override("normal", _make_panel_style(Color(0.76, 0.24, 0.22), Color(1.0, 0.78, 0.36), 8, 2))
	start_battle_btn.pressed.connect(_on_start_battle_pressed)
	prev_v.add_child(start_battle_btn)


func _on_slot_clicked(slot_idx: int) -> void:
	var cur := GameState.selected_slots[slot_idx]
	if not cur.is_empty():
		# Clicking filled slot removes it; also sets cursor there
		active_slot_cursor = slot_idx
		GameState.set_slot(slot_idx, "")
	else:
		active_slot_cursor = -1 if active_slot_cursor == slot_idx else slot_idx
		_refresh_slots()


func _ensure_valid_workshop_selection() -> void:
	if GameState.owned_normals.has(workshop_selected_norm_id):
		return
	if not GameState.owned_normals.is_empty():
		workshop_selected_norm_id = GameState.owned_normals[0]
	else:
		workshop_selected_norm_id = "norm_01"


func _refresh_all() -> void:
	_ensure_valid_workshop_selection()
	var cleared_cnt := 0
	for s in range(1, 26):
		var p: Dictionary = GameState.stage_progress.get(s, {})
		if bool(p.get("cleared", false)):
			cleared_cnt += 1

	header_status_lbl.text = "Team Heroes: %d/18  |  Produced Blueprints: %d  |  Seoul Bosses Active: %d  |  Cleared: %d/25" % [
		GameState.owned_normals.size(),
		GameState.produced_blueprints.size(),
		GameState.stage_boss_map.size(),
		cleared_cnt,
	]

	if GameState.draft_open:
		draft_banner_lbl.text = "8 CHARACTER SELECT SLOTS (%d/8) — [DRAFT OPEN] Pick up to 8 characters! Non-selected Normal Heroes become Seoul District Bosses." % GameState.get_filled_slot_count()
	else:
		draft_banner_lbl.text = "8 CHARACTER SELECT SLOTS (%d/8) — Click a character below to equip, or click a filled slot to remove." % GameState.get_filled_slot_count()

	_refresh_slots()
	_refresh_roster()
	_refresh_workshop()
	_refresh_stages()
	_refresh_stage_preview()


func _refresh_slots() -> void:
	for i in range(GameState.MAX_SLOTS):
		var btn := slot_buttons[i]
		var cid := GameState.selected_slots[i]
		for ch in btn.get_children():
			ch.queue_free()

		var is_cursor := (active_slot_cursor == i)
		if cid.is_empty() or not GameState.characters.has(cid):
			btn.text = "[Slot %d]\n+ Empty" % (i + 1)
			var bcol := Color(0.95, 0.85, 0.32) if is_cursor else Color(0.30, 0.34, 0.42)
			btn.add_theme_stylebox_override("normal", _make_panel_style(Color(0.11, 0.13, 0.17), bcol, 6, 2))
		else:
			btn.text = ""
			var spec: Dictionary = GameState.characters[cid]
			var is_bp := bool(spec["is_blueprint"])
			var border := Color(0.28, 0.85, 1.0) if is_bp else Color(0.94, 0.72, 0.28)
			if is_cursor:
				border = Color(0.35, 1.0, 0.55)
			btn.add_theme_stylebox_override("normal", _make_panel_style(Color(0.16, 0.20, 0.28), border, 6, 2))

			var h := HBoxContainer.new()
			h.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
			h.mouse_filter = Control.MOUSE_FILTER_IGNORE
			h.add_theme_constant_override("separation", 5)
			btn.add_child(h)

			var tr := TextureRect.new()
			tr.custom_minimum_size = Vector2(46, 56)
			tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			tr.texture = SpriteFactory.load_texture_safe(String(spec["profile_path"]))
			if bool(spec["is_produced_blueprint"]):
				tr.modulate = Color(0.58, 0.92, 1.0)
			tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
			h.add_child(tr)

			var vb := VBoxContainer.new()
			vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
			h.add_child(vb)

			var nl := Label.new()
			nl.text = "#%d %s" % [i + 1, String(spec["name"])]
			nl.clip_text = true
			nl.add_theme_font_size_override("font_size", 11)
			nl.mouse_filter = Control.MOUSE_FILTER_IGNORE
			vb.add_child(nl)

			var tag := Label.new()
			if is_bp:
				tag.text = "BP EN %d | %.1fs" % [int(spec["cost"]), float(spec["cooldown"])]
				tag.add_theme_color_override("font_color", Color(0.45, 0.92, 1.0))
			else:
				tag.text = "HERO HP%d ATK%d" % [int(spec["hp"]), int(spec["atk"])]
				tag.add_theme_color_override("font_color", Color(1.0, 0.84, 0.42))
			tag.add_theme_font_size_override("font_size", 10)
			tag.mouse_filter = Control.MOUSE_FILTER_IGNORE
			vb.add_child(tag)


func _refresh_roster() -> void:
	for ch in roster_grid.get_children():
		ch.queue_free()

	var ordered_ids: Array[String] = []
	# 1. Normal characters
	for spec in GameState.NORMAL_SPECS:
		ordered_ids.append(String(spec["id"]))
	# 2. Produced normal blueprints (20% stats)
	for nid in GameState.produced_blueprints:
		var bpid := "bp_" + nid
		if GameState.characters.has(bpid):
			ordered_ids.append(bpid)
	# 3. Base animal blueprints
	for spec in GameState.BASE_BLUEPRINT_SPECS:
		ordered_ids.append(String(spec["id"]))

	for cid in ordered_ids:
		var spec: Dictionary = GameState.characters[cid]
		var is_bp := bool(spec["is_blueprint"])
		if roster_filter == "normal" and is_bp:
			continue
		if roster_filter == "blueprint" and not is_bp:
			continue

		var available := GameState.is_character_available_for_player(cid)
		var equipped := GameState.is_in_selected_slots(cid)

		var card := Button.new()
		card.custom_minimum_size = Vector2(128, 86)
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		card.disabled = not available

		var bg_col := Color(0.15, 0.18, 0.24)
		var br_col := Color(0.30, 0.36, 0.46)
		if equipped:
			bg_col = Color(0.18, 0.30, 0.24)
			br_col = Color(0.36, 0.96, 0.54)
		elif not available:
			bg_col = Color(0.12, 0.11, 0.13)
			br_col = Color(0.45, 0.22, 0.24)
		elif is_bp:
			br_col = Color(0.24, 0.72, 0.92)
		card.add_theme_stylebox_override("normal", _make_panel_style(bg_col, br_col, 6, 2))

		var cid_copy := cid
		card.pressed.connect(func() -> void:
			GameState.toggle_select_character(cid_copy, active_slot_cursor)
			active_slot_cursor = -1
		)

		var hb := HBoxContainer.new()
		hb.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hb.add_theme_constant_override("separation", 5)
		card.add_child(hb)

		var tr := TextureRect.new()
		tr.custom_minimum_size = Vector2(44, 62)
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		tr.texture = SpriteFactory.load_texture_safe(String(spec["profile_path"]))
		if bool(spec["is_produced_blueprint"]):
			tr.modulate = Color(0.55, 0.92, 1.0)
		elif not available:
			tr.modulate = Color(0.45, 0.45, 0.48)
		tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hb.add_child(tr)

		var vb := VBoxContainer.new()
		vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hb.add_child(vb)

		var nl := Label.new()
		nl.text = String(spec["name"])
		nl.clip_text = true
		nl.add_theme_font_size_override("font_size", 11)
		nl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		vb.add_child(nl)

		var sl := Label.new()
		sl.text = "HP %d | ATK %d" % [int(spec["hp"]), int(spec["atk"])]
		sl.add_theme_font_size_override("font_size", 10)
		sl.add_theme_color_override("font_color", Color(0.78, 0.84, 0.92))
		sl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		vb.add_child(sl)

		var st := Label.new()
		if equipped:
			st.text = "✓ SELECTED"
			st.add_theme_color_override("font_color", Color(0.42, 1.0, 0.58))
		elif not available:
			st.text = "★ SEOUL BOSS"
			st.add_theme_color_override("font_color", Color(1.0, 0.58, 0.46))
		elif bool(spec["is_produced_blueprint"]):
			st.text = "BP 20%% EN %d" % int(spec["cost"])
			st.add_theme_color_override("font_color", Color(0.42, 0.92, 1.0))
		elif is_bp:
			st.text = "BP EN %d (%.1fs)" % [int(spec["cost"]), float(spec["cooldown"])]
			st.add_theme_color_override("font_color", Color(0.42, 0.92, 1.0))
		else:
			st.text = "HERO (100%)"
			st.add_theme_color_override("font_color", Color(1.0, 0.85, 0.44))
		st.add_theme_font_size_override("font_size", 10)
		st.mouse_filter = Control.MOUSE_FILTER_IGNORE
		vb.add_child(st)

		roster_grid.add_child(card)


func _refresh_workshop() -> void:
	for ch in workshop_option_box.get_children():
		ch.queue_free()

	if GameState.owned_normals.is_empty():
		var empty_l := Label.new()
		empty_l.text = "Select at least 1 Normal Hero in your team (or capture a Seoul Boss) to produce a Blueprint!"
		empty_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		empty_l.add_theme_font_size_override("font_size", 12)
		workshop_option_box.add_child(empty_l)
		workshop_info_lbl.text = ""
		workshop_produce_btn.disabled = true
		workshop_produce_btn.text = "No Normal Hero on Team"
		return

	for nid in GameState.owned_normals:
		var spec: Dictionary = GameState.characters[nid]
		var already := GameState.produced_blueprints.has(nid)
		var b := Button.new()
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.text = "%s  %s" % [
			String(spec["name"]),
			"[✓ BP Produced]" if already else "[Ready -> 20% BP]",
		]
		b.add_theme_font_size_override("font_size", 12)
		if nid == workshop_selected_norm_id:
			b.add_theme_stylebox_override("normal", _make_panel_style(Color(0.16, 0.30, 0.42), Color(0.42, 0.92, 1.0), 5, 2))
		var nid_copy := nid
		b.pressed.connect(func() -> void:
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
		"[b]%s[/b]\n" % String(orig["name"])
		+ "• Original (100%%): HP [color=#ffd86b]%d[/color] | ATK [color=#ffd86b]%d[/color] | DEF [color=#ffd86b]%d[/color] (Unique Hero)\n" % [int(orig["hp"]), int(orig["atk"]), int(orig["def"])]
		+ "• Blueprint (20%%): HP [color=#6beeff]%d[/color] | ATK [color=#6beeff]%d[/color] | DEF [color=#6beeff]%d[/color] (Repeatable Energy Spawn!)" % [bp_hp, bp_atk, bp_def]
	)

	if already_made:
		workshop_produce_btn.disabled = true
		workshop_produce_btn.text = "✓ Blueprint Already Produced (In Roster)"
	else:
		workshop_produce_btn.disabled = false
		workshop_produce_btn.text = "★ Produce 20% Blueprint Unit (청사진 제작)"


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
		sb.alignment = HORIZONTAL_ALIGNMENT_LEFT
		sb.custom_minimum_size = Vector2(0, 34)
		sb.add_theme_font_size_override("font_size", 12)

		var status_tag := ""
		if not boss_id.is_empty() and GameState.characters.has(boss_id):
			status_tag = "  ★ BOSS: %s" % String(GameState.characters[boss_id]["name"])
		elif bool(d["boss_recruited"]):
			status_tag = "  ✓ Boss Recruited"
		elif bool(d["cleared"]):
			status_tag = "  ✓ Cleared"

		sb.text = "Stage %02d · %s (%s)%s" % [s, String(d["ko"]), String(d["en"]), status_tag]

		var is_sel := (s == GameState.current_stage_num)
		if is_sel:
			sb.add_theme_stylebox_override("normal", _make_panel_style(Color(0.28, 0.24, 0.14), Color(1.0, 0.84, 0.32), 5, 2))
		elif not boss_id.is_empty():
			sb.add_theme_stylebox_override("normal", _make_panel_style(Color(0.20, 0.15, 0.18), Color(0.86, 0.48, 0.36), 5, 1))

		var stage_copy := s
		sb.pressed.connect(func() -> void:
			GameState.current_stage_num = stage_copy
			GameState.save_game()
			_refresh_stages()
			_refresh_stage_preview()
		)
		stage_list_box.add_child(sb)


func _refresh_stage_preview() -> void:
	var d := GameState.get_district(GameState.current_stage_num)
	stage_title_lbl.text = "Stage %02d: 서울 %s (%s) — %s" % [
		int(d["stage"]),
		String(d["ko"]),
		String(d["en"]),
		String(d["landmark"]),
	]
	stage_preview_tex.texture = SpriteFactory.load_texture_safe(String(d["bg_path"]))

	var boss_id: String = d["boss_id"]
	if not boss_id.is_empty() and GameState.characters.has(boss_id):
		var bspec: Dictionary = GameState.characters[boss_id]
		stage_boss_portrait.visible = true
		stage_boss_portrait.texture = SpriteFactory.load_texture_safe(String(bspec["profile_path"]))
		stage_boss_lbl.text = "★ BOSS NPC: %s (HP %d / ATK %d)\n※ Destroy Enemy Tower WITHOUT killing %s to recruit them to your team!" % [
			String(bspec["name"]),
			int(round(float(bspec["hp"]) * (1.35 + float(GameState.current_stage_num) * 0.04))),
			int(bspec["atk"]),
			String(bspec["name"]),
		]
		stage_boss_lbl.add_theme_color_override("font_color", Color(1.0, 0.88, 0.48))
	else:
		stage_boss_portrait.visible = false
		if bool(d["boss_recruited"]):
			stage_boss_lbl.text = "✓ District Boss already recruited into your team! Replayable for practice."
			stage_boss_lbl.add_theme_color_override("font_color", Color(0.52, 0.96, 0.66))
		else:
			stage_boss_lbl.text = "District Garrison Stage (No unassigned Boss NPC stationed here)."
			stage_boss_lbl.add_theme_color_override("font_color", Color(0.76, 0.82, 0.90))

	var filled := GameState.get_filled_slot_count()
	start_battle_btn.disabled = (filled == 0)
	if filled == 0:
		start_battle_btn.text = "Select at least 1 character in the 8 slots!"
	else:
		start_battle_btn.text = "▶ START BATTLE — Stage %02d %s (%d/8 Slots)" % [
			int(d["stage"]),
			String(d["ko"]),
			filled,
		]


func _on_start_battle_pressed() -> void:
	if GameState.get_filled_slot_count() <= 0:
		return
	GameState.lock_draft_if_needed()
	get_tree().change_scene_to_file("res://scenes/battle.tscn")
