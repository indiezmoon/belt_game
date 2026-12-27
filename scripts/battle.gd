extends Node2D

## Mobile-First Belt-Scroll + Tower Defense Battle Controller (Portrait & Landscape)
## - 2400x720 scrollable Seoul district stage with 2.5D Y-sorted belt combat
## - Adaptive Camera2D & HUD:
##     * Portrait (540x960): Unobstructed upper-middle Seoul battlefield + dedicated lower Tactical Deck
##       (4x2 Character Grid + Multi-Touch Analog Thumbstick + Giant Circular ATTACK + Quick Tactic Buttons)
##     * Landscape (960x540): Fullscreen zoomed battlefield + floating left Analog Thumbstick, right Giant ATTACK,
##       and bottom 8x1 Character Bar
## - True Multi-Touch: steer with left thumb while tapping ATTACK or any of the 8 character spawn buttons
##   with right thumb simultaneously, plus swipe-on-battlefield to pan camera!

const WORLD_W := 2400.0
const WORLD_H := 720.0
const ALLY_TOWER_X := 175.0
const ENEMY_TOWER_X := 2225.0
const TOWER_Y := 520.0

const MAX_ENERGY := 220.0
const BASE_ENERGY_REGEN := 2.2
const ENERGY_PER_POWER := 0.85

const PORTRAIT_TOP_HUD_H := 86.0
const PORTRAIT_BOT_DECK_H := 334.0

var stage_num: int = 1
var district: Dictionary = {}

var ally_tower_max_hp: int = 2600
var ally_tower_hp: int = 2600
var enemy_tower_max_hp: int = 2400
var enemy_tower_hp: int = 2400

var energy: float = 75.0
var battle_over: bool = false

var ally_units: Array[FighterUnit] = []
var enemy_units: Array[FighterUnit] = []
var controlled_unit: FighterUnit = null
var boss_unit: FighterUnit = null
var has_stage_boss: bool = false
var stage_boss_id: String = ""

var manual_control_enabled: bool = true
var normal_auto_move_attack: bool = false
var camera_follow_leader: bool = true
var ally_tactic: int = FighterUnit.Tactic.FREE_FIGHT

# Per-slot runtime state (8 slots)
var slot_cooldowns: Array[float] = [0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0]
var slot_hero_deployed: Array[bool] = [false, false, false, false, false, false, false, false]
var slot_hero_ref: Array[FighterUnit] = [null, null, null, null, null, null, null, null]

# Enemy wave spawner
var _wave_timer: float = 1.8
var _wave_interval: float = 5.2
var _wave_count: int = 0
var _enemy_minion_pool: Array[Dictionary] = []

# Multi-touch Virtual Analog Thumbstick, Attack Button & Swipe Camera Pan state
var _joy_touch_id: int = -1
var _joy_mouse_active: bool = false
var _joy_center_local := Vector2(68, 68)
var _joy_knob_offset := Vector2.ZERO
var _touch_dir := Vector2.ZERO

var _atk_touch_id: int = -1
var _atk_mouse_active: bool = false
var _touch_attack_held: bool = false
var _touch_attack_queued: bool = false

var _pan_touch_id: int = -1
var _pan_last_x: float = 0.0
var _cam_pan_dir: float = 0.0

# Scene nodes
var bg_sprite: Sprite2D
var y_sort_layer: Node2D
var ally_tower_node: Node2D
var enemy_tower_node: Node2D
var cam: Camera2D

# HUD nodes
var hud_layer: CanvasLayer
var hud_root: Control
var top_panel: PanelContainer
var bot_deck_panel: PanelContainer
var slots_grid: GridContainer

var landscape_ctrl_layer: Control
var portrait_ctrl_row: HBoxContainer
var joy_control: Control
var atk_control: Control
var quick_ctrl_box: VBoxContainer

var ally_hp_bar: ProgressBar
var ally_hp_lbl: Label
var enemy_hp_bar: ProgressBar
var enemy_hp_lbl: Label
var stage_header_lbl: Label
var boss_banner_lbl: Label
var energy_bar: ProgressBar
var energy_lbl: Label

var tactic_btn: Button
var leader_btn: Button
var control_mode_btn: Button
var cam_follow_btn: Button
var full_btn: Button
var retreat_btn: Button

var slot_btns: Array[Button] = []
var slot_cd_bars: Array[ProgressBar] = []
var slot_status_lbls: Array[Label] = []
var _slot_portrait_rects: Dictionary = {}
var result_overlay: ColorRect


func _ready() -> void:
	stage_num = GameState.current_stage_num
	district = GameState.get_district(stage_num)
	stage_boss_id = String(district.get("boss_id", ""))
	has_stage_boss = (not stage_boss_id.is_empty()) and GameState.characters.has(stage_boss_id)
	normal_auto_move_attack = GameState.normal_auto_move_attack
	manual_control_enabled = not normal_auto_move_attack

	ally_tower_max_hp = 2600
	ally_tower_hp = ally_tower_max_hp
	enemy_tower_max_hp = 2100 + stage_num * 135
	enemy_tower_hp = enemy_tower_max_hp
	_wave_interval = clampf(5.6 - float(stage_num) * 0.07, 3.6, 5.6)

	_build_enemy_minion_pool()
	_build_world()
	_build_hud()
	GameState.character_asset_loaded.connect(_on_battle_char_asset_loaded)
	GameState.layout_changed.connect(_apply_battle_layout)
	get_tree().root.size_changed.connect(func() -> void:
		_apply_battle_layout(GameState.is_portrait)
	)
	_apply_battle_layout(GameState.is_portrait)
	_spawn_initial_units()
	_update_hud()


func _build_enemy_minion_pool() -> void:
	_enemy_minion_pool.clear()
	for spec in GameState.BASE_BLUEPRINT_SPECS:
		_enemy_minion_pool.append(spec)


func _build_world() -> void:
	var backdrop := ColorRect.new()
	backdrop.color = Color(0.06, 0.07, 0.10, 1.0)
	backdrop.position = Vector2(-800, -1200)
	backdrop.size = Vector2(WORLD_W + 1600.0, WORLD_H + 2800.0)
	backdrop.z_index = -20
	backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(backdrop)

	bg_sprite = Sprite2D.new()
	bg_sprite.centered = false
	bg_sprite.texture = SpriteFactory.load_texture_safe(String(district["bg_path"]))
	add_child(bg_sprite)

	y_sort_layer = Node2D.new()
	y_sort_layer.y_sort_enabled = true
	add_child(y_sort_layer)

	ally_tower_node = _create_tower_visual("res://assets/towers/ally_tower.png", Vector2(ALLY_TOWER_X, TOWER_Y))
	y_sort_layer.add_child(ally_tower_node)

	enemy_tower_node = _create_tower_visual("res://assets/towers/enemy_tower.png", Vector2(ENEMY_TOWER_X, TOWER_Y))
	y_sort_layer.add_child(enemy_tower_node)

	cam = Camera2D.new()
	cam.limit_left = 0
	cam.limit_right = int(WORLD_W)
	cam.limit_top = 0
	cam.limit_bottom = int(WORLD_H)
	cam.position = Vector2(540, 360)
	cam.position_smoothing_enabled = true
	cam.position_smoothing_speed = 7.0
	add_child(cam)


func _create_tower_visual(tex_path: String, pos: Vector2) -> Node2D:
	var n := Node2D.new()
	n.position = pos
	var sp := Sprite2D.new()
	sp.texture = SpriteFactory.load_texture_safe(tex_path)
	sp.position = Vector2(0, -118)
	sp.scale = Vector2(0.92, 0.92)
	n.add_child(sp)
	return n


func _make_style(bg: Color, border: Color, radius: int = 7, bw: int = 2, pad: int = 5) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(bw)
	sb.set_corner_radius_all(radius)
	sb.set_content_margin_all(pad)
	return sb


func _build_hud() -> void:
	hud_layer = CanvasLayer.new()
	add_child(hud_layer)

	hud_root = Control.new()
	hud_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hud_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud_layer.add_child(hud_root)

	# 1. Top Tower, Boss Status & Energy HUD Panel
	top_panel = PanelContainer.new()
	top_panel.set_anchors_preset(Control.PRESET_TOP_WIDE)
	top_panel.offset_left = 4
	top_panel.offset_right = -4
	top_panel.offset_top = 4
	top_panel.offset_bottom = 84
	top_panel.add_theme_stylebox_override("panel", _make_style(Color(0.08, 0.10, 0.14, 0.92), Color(0.30, 0.40, 0.56), 8, 2, 5))
	hud_root.add_child(top_panel)

	var top_v := VBoxContainer.new()
	top_v.add_theme_constant_override("separation", 3)
	top_panel.add_child(top_v)

	# Row 1: Ally Tower | Stage Title | Enemy Tower
	var row1 := HBoxContainer.new()
	row1.add_theme_constant_override("separation", 6)
	top_v.add_child(row1)

	var ally_box := VBoxContainer.new()
	ally_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ally_box.size_flags_stretch_ratio = 0.75
	ally_box.add_theme_constant_override("separation", 2)
	row1.add_child(ally_box)

	ally_hp_lbl = Label.new()
	ally_hp_lbl.clip_text = true
	ally_hp_lbl.add_theme_font_size_override("font_size", 11)
	ally_hp_lbl.add_theme_color_override("font_color", Color(0.48, 0.88, 1.0))
	ally_box.add_child(ally_hp_lbl)

	ally_hp_bar = ProgressBar.new()
	ally_hp_bar.max_value = ally_tower_max_hp
	ally_hp_bar.show_percentage = false
	ally_hp_bar.custom_minimum_size = Vector2(0, 10)
	ally_hp_bar.add_theme_stylebox_override("fill", _make_style(Color(0.22, 0.68, 0.96), Color(0.5, 0.88, 1.0), 4, 1, 0))
	ally_box.add_child(ally_hp_bar)

	stage_header_lbl = Label.new()
	stage_header_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	stage_header_lbl.size_flags_stretch_ratio = 1.15
	stage_header_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	stage_header_lbl.clip_text = true
	stage_header_lbl.add_theme_font_size_override("font_size", 13)
	stage_header_lbl.add_theme_color_override("font_color", Color(1.0, 0.92, 0.58))
	stage_header_lbl.text = "STAGE %02d · 서울 %s" % [stage_num, String(district["ko"])]
	row1.add_child(stage_header_lbl)

	var enemy_box := VBoxContainer.new()
	enemy_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	enemy_box.size_flags_stretch_ratio = 0.75
	enemy_box.add_theme_constant_override("separation", 2)
	row1.add_child(enemy_box)

	enemy_hp_lbl = Label.new()
	enemy_hp_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	enemy_hp_lbl.clip_text = true
	enemy_hp_lbl.add_theme_font_size_override("font_size", 11)
	enemy_hp_lbl.add_theme_color_override("font_color", Color(1.0, 0.52, 0.52))
	enemy_box.add_child(enemy_hp_lbl)

	enemy_hp_bar = ProgressBar.new()
	enemy_hp_bar.max_value = enemy_tower_max_hp
	enemy_hp_bar.show_percentage = false
	enemy_hp_bar.custom_minimum_size = Vector2(0, 10)
	enemy_hp_bar.add_theme_stylebox_override("fill", _make_style(Color(0.92, 0.26, 0.28), Color(1.0, 0.62, 0.62), 4, 1, 0))
	enemy_box.add_child(enemy_hp_bar)

	# Row 2: Energy Bar + Boss Banner + Top Utility Buttons
	var row2 := HBoxContainer.new()
	row2.add_theme_constant_override("separation", 5)
	top_v.add_child(row2)

	energy_lbl = Label.new()
	energy_lbl.custom_minimum_size = Vector2(92, 0)
	energy_lbl.add_theme_font_size_override("font_size", 12)
	energy_lbl.add_theme_color_override("font_color", Color(0.42, 0.96, 1.0))
	row2.add_child(energy_lbl)

	energy_bar = ProgressBar.new()
	energy_bar.max_value = MAX_ENERGY
	energy_bar.show_percentage = false
	energy_bar.custom_minimum_size = Vector2(84, 13)
	energy_bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	energy_bar.add_theme_stylebox_override("fill", _make_style(Color(0.18, 0.86, 0.96), Color(0.65, 0.98, 1.0), 4, 1, 0))
	row2.add_child(energy_bar)

	boss_banner_lbl = Label.new()
	boss_banner_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	boss_banner_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	boss_banner_lbl.clip_text = true
	boss_banner_lbl.add_theme_font_size_override("font_size", 11)
	row2.add_child(boss_banner_lbl)

	cam_follow_btn = Button.new()
	cam_follow_btn.text = "카메라 추적"
	cam_follow_btn.custom_minimum_size = Vector2(0, 28)
	cam_follow_btn.add_theme_font_size_override("font_size", 11)
	cam_follow_btn.pressed.connect(func() -> void:
		camera_follow_leader = true
		_update_hud()
	)
	row2.add_child(cam_follow_btn)

	full_btn = Button.new()
	full_btn.text = "전체화면"
	full_btn.custom_minimum_size = Vector2(0, 28)
	full_btn.add_theme_font_size_override("font_size", 11)
	full_btn.pressed.connect(func() -> void:
		GameState.toggle_fullscreen()
	)
	row2.add_child(full_btn)

	retreat_btn = Button.new()
	retreat_btn.text = "나가서 맵"
	retreat_btn.custom_minimum_size = Vector2(0, 28)
	retreat_btn.add_theme_font_size_override("font_size", 11)
	retreat_btn.pressed.connect(func() -> void:
		get_tree().change_scene_to_file("res://scenes/main_menu.tscn")
	)
	row2.add_child(retreat_btn)

	# 2. Landscape Floating Overlay Layer (holds Joystick + Quick Buttons + Attack above 8x1 bottom bar)
	landscape_ctrl_layer = Control.new()
	landscape_ctrl_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	landscape_ctrl_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud_root.add_child(landscape_ctrl_layer)

	# 3. Bottom Tactical Deck (8x1 Character Bar in Landscape; 4x2 Character Grid + Controls in Portrait)
	bot_deck_panel = PanelContainer.new()
	bot_deck_panel.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	bot_deck_panel.add_theme_stylebox_override("panel", _make_style(Color(0.08, 0.10, 0.15, 0.94), Color(0.32, 0.44, 0.62), 8, 2, 5))
	hud_root.add_child(bot_deck_panel)

	var deck_v := VBoxContainer.new()
	deck_v.add_theme_constant_override("separation", 6)
	bot_deck_panel.add_child(deck_v)

	slots_grid = GridContainer.new()
	slots_grid.columns = 8
	slots_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slots_grid.add_theme_constant_override("h_separation", 5)
	slots_grid.add_theme_constant_override("v_separation", 5)
	deck_v.add_child(slots_grid)

	slot_btns.clear()
	slot_cd_bars.clear()
	slot_status_lbls.clear()

	for i in range(GameState.MAX_SLOTS):
		var cid := GameState.selected_slots[i]
		var btn := Button.new()
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.custom_minimum_size = Vector2(104, 68)
		var slot_idx := i
		btn.pressed.connect(func() -> void:
			_on_ingame_slot_pressed(slot_idx)
		)
		slots_grid.add_child(btn)
		slot_btns.append(btn)

		var vb := VBoxContainer.new()
		vb.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
		vb.add_theme_constant_override("separation", 1)
		btn.add_child(vb)

		var top_hb := HBoxContainer.new()
		top_hb.size_flags_vertical = Control.SIZE_EXPAND_FILL
		top_hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
		top_hb.add_theme_constant_override("separation", 3)
		vb.add_child(top_hb)

		var st_lbl := Label.new()
		st_lbl.add_theme_font_size_override("font_size", 10)
		st_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		st_lbl.clip_text = true
		st_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE

		var cd_bar := ProgressBar.new()
		cd_bar.max_value = 1.0
		cd_bar.value = 0.0
		cd_bar.show_percentage = false
		cd_bar.custom_minimum_size = Vector2(0, 5)
		cd_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE

		if cid.is_empty() or not GameState.characters.has(cid):
			btn.disabled = true
			var el := Label.new()
			el.text = "[%d] 빈 슬롯" % (i + 1)
			el.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			el.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			el.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			el.add_theme_font_size_override("font_size", 11)
			el.add_theme_color_override("font_color", Color(0.45, 0.50, 0.58))
			el.mouse_filter = Control.MOUSE_FILTER_IGNORE
			top_hb.add_child(el)
		else:
			var spec: Dictionary = GameState.characters[cid]
			var tr := TextureRect.new()
			tr.custom_minimum_size = Vector2(36, 42)
			tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			var p_path := String(spec["profile_path"])
			tr.texture = SpriteFactory.get_texture_nonblocking(p_path)
			_slot_portrait_rects[p_path] = tr
			if bool(spec["is_produced_blueprint"]):
				tr.modulate = Color(0.55, 0.92, 1.0)
			tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
			top_hb.add_child(tr)

			var info_v := VBoxContainer.new()
			info_v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			info_v.alignment = BoxContainer.ALIGNMENT_CENTER
			info_v.mouse_filter = Control.MOUSE_FILTER_IGNORE
			top_hb.add_child(info_v)

			var nl := Label.new()
			nl.text = "%d.%s" % [i + 1, String(spec["name"])]
			nl.clip_text = true
			nl.add_theme_font_size_override("font_size", 11)
			nl.mouse_filter = Control.MOUSE_FILTER_IGNORE
			info_v.add_child(nl)

			var role_l := Label.new()
			if bool(spec["is_blueprint"]):
				role_l.text = "EN %d | %.1fs" % [int(spec["cost"]), float(spec["cooldown"])]
				role_l.add_theme_color_override("font_color", Color(0.44, 0.92, 1.0))
			else:
				var h_lvl := GameState.get_character_level(cid)
				role_l.text = "Lv.%d · 자동" % h_lvl if normal_auto_move_attack else "Lv.%d 영웅" % h_lvl
				role_l.add_theme_color_override("font_color", Color(0.42, 0.96, 0.64) if normal_auto_move_attack else Color(1.0, 0.84, 0.42))
			role_l.clip_text = true
			role_l.add_theme_font_size_override("font_size", 10)
			role_l.mouse_filter = Control.MOUSE_FILTER_IGNORE
			info_v.add_child(role_l)

		vb.add_child(st_lbl)
		vb.add_child(cd_bar)
		slot_status_lbls.append(st_lbl)
		slot_cd_bars.append(cd_bar)

	portrait_ctrl_row = HBoxContainer.new()
	portrait_ctrl_row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	portrait_ctrl_row.alignment = BoxContainer.ALIGNMENT_CENTER
	portrait_ctrl_row.add_theme_constant_override("separation", 10)
	deck_v.add_child(portrait_ctrl_row)

	# Build Virtual Analog Joystick, Quick Action Stack & Giant Circular ATTACK Button
	_build_mobile_action_widgets()


func _build_mobile_action_widgets() -> void:
	joy_control = Control.new()
	joy_control.custom_minimum_size = Vector2(138, 138)
	joy_control.mouse_filter = Control.MOUSE_FILTER_IGNORE
	joy_control.draw.connect(_draw_virtual_joystick)

	quick_ctrl_box = VBoxContainer.new()
	quick_ctrl_box.alignment = BoxContainer.ALIGNMENT_CENTER
	quick_ctrl_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	quick_ctrl_box.add_theme_constant_override("separation", 6)

	tactic_btn = Button.new()
	tactic_btn.custom_minimum_size = Vector2(136, 38)
	tactic_btn.add_theme_font_size_override("font_size", 12)
	tactic_btn.pressed.connect(_toggle_ally_tactic)
	quick_ctrl_box.add_child(tactic_btn)

	leader_btn = Button.new()
	leader_btn.text = "★ 리더 전환 (Tab)"
	leader_btn.custom_minimum_size = Vector2(136, 36)
	leader_btn.add_theme_font_size_override("font_size", 12)
	leader_btn.pressed.connect(_cycle_controlled_unit)
	quick_ctrl_box.add_child(leader_btn)

	control_mode_btn = Button.new()
	control_mode_btn.custom_minimum_size = Vector2(136, 34)
	control_mode_btn.add_theme_font_size_override("font_size", 11)
	control_mode_btn.pressed.connect(func() -> void:
		normal_auto_move_attack = GameState.toggle_normal_auto_move_attack()
		manual_control_enabled = not normal_auto_move_attack
		_update_hud()
	)
	quick_ctrl_box.add_child(control_mode_btn)

	atk_control = Control.new()
	atk_control.custom_minimum_size = Vector2(114, 114)
	atk_control.mouse_filter = Control.MOUSE_FILTER_IGNORE
	atk_control.draw.connect(_draw_attack_button)

	landscape_ctrl_layer.add_child(joy_control)
	landscape_ctrl_layer.add_child(quick_ctrl_box)
	landscape_ctrl_layer.add_child(atk_control)


func _apply_battle_layout(portrait: bool) -> void:
	if hud_root == null or cam == null:
		return

	var vp_size := get_viewport_rect().size
	if vp_size.x <= 0.0 or vp_size.y <= 0.0:
		vp_size = Vector2(540, 960) if portrait else Vector2(960, 540)

	if portrait:
		# Portrait: 4x2 character slots + Joystick + Quick Tactic + Giant Attack neatly inside bottom deck!
		slots_grid.columns = 4
		for sb in slot_btns:
			sb.custom_minimum_size = Vector2(116, 68)

		bot_deck_panel.offset_left = 4
		bot_deck_panel.offset_right = -4
		bot_deck_panel.offset_top = -PORTRAIT_BOT_DECK_H
		bot_deck_panel.offset_bottom = -4
		portrait_ctrl_row.visible = true
		landscape_ctrl_layer.visible = false

		for w in [joy_control, quick_ctrl_box, atk_control]:
			if w.get_parent() != portrait_ctrl_row:
				w.get_parent().remove_child(w)
				portrait_ctrl_row.add_child(w)

		joy_control.custom_minimum_size = Vector2(142, 142)
		atk_control.custom_minimum_size = Vector2(118, 118)

		# Position Seoul 720px world cleanly inside the middle playfield window [86 .. vp_size.y - 334]
		var play_h := maxf(260.0, vp_size.y - PORTRAIT_TOP_HUD_H - PORTRAIT_BOT_DECK_H)
		var z := clampf(play_h / WORLD_H, 0.58, 0.96)
		cam.zoom = Vector2(z, z)
		cam.limit_top = -1200
		cam.limit_bottom = 2600
		var play_center_y := PORTRAIT_TOP_HUD_H + play_h * 0.5
		cam.position.y = WORLD_H * 0.5 + (vp_size.y * 0.5 - play_center_y) / z
	else:
		# Landscape: 8x1 bottom character bar + floating bottom-left Joystick & bottom-right Attack/Tactics
		slots_grid.columns = 8
		for sb in slot_btns:
			sb.custom_minimum_size = Vector2(102, 66)

		bot_deck_panel.offset_left = 6
		bot_deck_panel.offset_right = -6
		bot_deck_panel.offset_top = -82
		bot_deck_panel.offset_bottom = -4
		portrait_ctrl_row.visible = false
		landscape_ctrl_layer.visible = true

		for w in [joy_control, quick_ctrl_box, atk_control]:
			if w.get_parent() != landscape_ctrl_layer:
				w.get_parent().remove_child(w)
				landscape_ctrl_layer.add_child(w)

		joy_control.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
		joy_control.offset_left = 14
		joy_control.offset_right = 146
		joy_control.offset_top = -222
		joy_control.offset_bottom = -90

		atk_control.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
		atk_control.offset_left = -120
		atk_control.offset_right = -14
		atk_control.offset_top = -196
		atk_control.offset_bottom = -90

		quick_ctrl_box.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
		quick_ctrl_box.offset_left = -270
		quick_ctrl_box.offset_right = -128
		quick_ctrl_box.offset_top = -210
		quick_ctrl_box.offset_bottom = -90

		var z := clampf(vp_size.y / WORLD_H, 0.55, 1.0)
		cam.zoom = Vector2(z, z)
		cam.limit_top = 0
		cam.limit_bottom = int(WORLD_H)
		cam.position.y = WORLD_H * 0.5

	_clamp_camera_x()
	joy_control.queue_redraw()
	atk_control.queue_redraw()


func _clamp_camera_x() -> void:
	if cam == null:
		return
	var vp_w := maxf(320.0, get_viewport_rect().size.x)
	var half_world_w := minf(WORLD_W * 0.5, (vp_w * 0.5) / maxf(0.2, cam.zoom.x))
	cam.position.x = clampf(cam.position.x, half_world_w, WORLD_W - half_world_w)


func _on_battle_char_asset_loaded(cid: String) -> void:
	if not GameState.characters.has(cid):
		return
	var p_path := String(GameState.characters[cid]["profile_path"])
	if _slot_portrait_rects.has(p_path) and SpriteFactory.has_texture(p_path):
		var tr: TextureRect = _slot_portrait_rects[p_path]
		if tr != null and is_instance_valid(tr):
			tr.texture = SpriteFactory.get_texture_nonblocking(p_path)


func _draw_virtual_joystick() -> void:
	var sz := joy_control.size
	if sz.x <= 4.0:
		sz = joy_control.custom_minimum_size
	var center := sz * 0.5
	var outer_r := minf(sz.x, sz.y) * 0.45
	var active := (_joy_touch_id != -1) or _joy_mouse_active

	joy_control.draw_circle(center, outer_r, Color(0.08, 0.12, 0.18, 0.62 if not active else 0.78))
	joy_control.draw_arc(center, outer_r, 0.0, TAU, 40, Color(0.42, 0.86, 1.0, 0.72 if active else 0.45), 2.5)
	joy_control.draw_arc(center, outer_r * 0.5, 0.0, TAU, 28, Color(0.42, 0.76, 0.96, 0.20), 1.5)

	var fnt: Font = ThemeDB.get_default_theme().default_font
	if fnt != null:
		joy_control.draw_string(fnt, center + Vector2(-6, -outer_r + 16), "▲", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0.75, 0.90, 1.0, 0.65))
		joy_control.draw_string(fnt, center + Vector2(-6, outer_r - 6), "▼", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0.75, 0.90, 1.0, 0.65))
		joy_control.draw_string(fnt, center + Vector2(-outer_r + 6, 5), "◀", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0.75, 0.90, 1.0, 0.65))
		joy_control.draw_string(fnt, center + Vector2(outer_r - 18, 5), "▶", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0.75, 0.90, 1.0, 0.65))

	var knob_pos := center + _joy_knob_offset
	var knob_r := outer_r * 0.40
	joy_control.draw_circle(knob_pos, knob_r, Color(0.28, 0.84, 1.0, 0.90 if active else 0.68))
	joy_control.draw_arc(knob_pos, knob_r, 0.0, TAU, 28, Color(0.88, 0.98, 1.0, 0.95), 2.2)


func _draw_attack_button() -> void:
	var sz := atk_control.size
	if sz.x <= 4.0:
		sz = atk_control.custom_minimum_size
	var center := sz * 0.5
	var r := minf(sz.x, sz.y) * 0.46
	var pressed := _touch_attack_held or _atk_mouse_active

	var fill_c := Color(0.95, 0.34, 0.28, 0.95) if pressed else Color(0.78, 0.20, 0.22, 0.86)
	var ring_c := Color(1.0, 0.92, 0.52, 1.0) if pressed else Color(1.0, 0.78, 0.38, 0.88)
	atk_control.draw_circle(center, r * (0.94 if pressed else 1.0), fill_c)
	atk_control.draw_arc(center, r * (0.94 if pressed else 1.0), 0.0, TAU, 36, ring_c, 3.0)

	var fnt: Font = ThemeDB.get_default_theme().default_font
	if fnt != null:
		atk_control.draw_string(fnt, Vector2(0, center.y - 2), "공격", HORIZONTAL_ALIGNMENT_CENTER, sz.x, 17, Color(1.0, 0.98, 0.90))
		atk_control.draw_string(fnt, Vector2(0, center.y + 16), "ATTACK", HORIZONTAL_ALIGNMENT_CENTER, sz.x, 11, Color(1.0, 0.88, 0.65))


func _update_joystick_from_screen_pt(screen_pt: Vector2) -> void:
	var rect := joy_control.get_global_rect()
	var center := rect.position + rect.size * 0.5
	var max_r := maxf(24.0, minf(rect.size.x, rect.size.y) * 0.42)
	var delta := screen_pt - center
	if delta.length() > max_r:
		delta = delta.normalized() * max_r
	_joy_knob_offset = delta
	var norm := delta / max_r
	_touch_dir = Vector2.ZERO if norm.length() < 0.12 else norm
	joy_control.queue_redraw()


func _reset_joystick() -> void:
	_joy_touch_id = -1
	_joy_mouse_active = false
	_joy_knob_offset = Vector2.ZERO
	_touch_dir = Vector2.ZERO
	if joy_control != null:
		joy_control.queue_redraw()


func _is_point_on_any_hud_button(pt: Vector2) -> bool:
	if top_panel != null and top_panel.get_global_rect().has_point(pt):
		return true
	if bot_deck_panel != null and bot_deck_panel.get_global_rect().has_point(pt):
		return true
	if quick_ctrl_box != null and quick_ctrl_box.visible and quick_ctrl_box.get_global_rect().has_point(pt):
		return true
	return false


func _trigger_multitouch_secondary_buttons(pt: Vector2) -> bool:
	# Allows right thumb (touch index >= 1) to tap any of the 8 character buttons or quick buttons
	# while left thumb (touch index 0) is holding the Virtual Analog Joystick!
	for i in range(slot_btns.size()):
		var sb := slot_btns[i]
		if sb.visible and not sb.disabled and sb.get_global_rect().has_point(pt):
			_on_ingame_slot_pressed(i)
			return true
	if tactic_btn != null and tactic_btn.get_global_rect().has_point(pt):
		_toggle_ally_tactic()
		return true
	if leader_btn != null and leader_btn.get_global_rect().has_point(pt):
		_cycle_controlled_unit()
		return true
	if control_mode_btn != null and control_mode_btn.get_global_rect().has_point(pt):
		manual_control_enabled = not manual_control_enabled
		_update_hud()
		return true
	if cam_follow_btn != null and cam_follow_btn.get_global_rect().has_point(pt):
		camera_follow_leader = true
		_update_hud()
		return true
	return false


func _input(event: InputEvent) -> void:
	if battle_over:
		return

	if event is InputEventScreenTouch:
		var st := event as InputEventScreenTouch
		var pt := st.position
		if st.pressed:
			# 1. Virtual Analog Thumbstick (multi-touch independent finger ID)
			if _joy_touch_id == -1 and joy_control != null and joy_control.get_global_rect().grow(16.0).has_point(pt):
				_joy_touch_id = st.index
				manual_control_enabled = true
				_update_joystick_from_screen_pt(pt)
				return
			# 2. Giant Circular ATTACK button (multi-touch independent finger ID)
			if _atk_touch_id == -1 and atk_control != null and atk_control.get_global_rect().grow(10.0).has_point(pt):
				_atk_touch_id = st.index
				_touch_attack_held = true
				_touch_attack_queued = true
				atk_control.queue_redraw()
				return
			# 3. Secondary finger tap on 8 character spawn buttons or tactic buttons while finger 0 holds joystick
			if st.index > 0 and _trigger_multitouch_secondary_buttons(pt):
				return
			# 4. Open battlefield swipe -> pan camera across the 2400px Seoul avenue
			if _pan_touch_id == -1 and not _is_point_on_any_hud_button(pt):
				_pan_touch_id = st.index
				_pan_last_x = pt.x
		else:
			if st.index == _joy_touch_id:
				_reset_joystick()
			if st.index == _atk_touch_id:
				_atk_touch_id = -1
				_touch_attack_held = false
				if atk_control != null:
					atk_control.queue_redraw()
			if st.index == _pan_touch_id:
				_pan_touch_id = -1

	elif event is InputEventScreenDrag:
		var sd := event as InputEventScreenDrag
		if sd.index == _joy_touch_id:
			_update_joystick_from_screen_pt(sd.position)
		elif sd.index == _pan_touch_id and cam != null:
			var dx := sd.position.x - _pan_last_x
			if absf(dx) > 2.5:
				camera_follow_leader = false
				cam.position.x -= dx / maxf(0.25, cam.zoom.x)
				_clamp_camera_x()
				_pan_last_x = sd.position.x

	elif event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				if joy_control != null and joy_control.get_global_rect().has_point(mb.position):
					_joy_mouse_active = true
					manual_control_enabled = true
					_update_joystick_from_screen_pt(mb.position)
				elif atk_control != null and atk_control.get_global_rect().has_point(mb.position):
					_atk_mouse_active = true
					_touch_attack_queued = true
					atk_control.queue_redraw()
			else:
				if _joy_mouse_active:
					_reset_joystick()
				if _atk_mouse_active:
					_atk_mouse_active = false
					if atk_control != null:
						atk_control.queue_redraw()

	elif event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		if _joy_mouse_active:
			_update_joystick_from_screen_pt(mm.position)


func _spawn_initial_units() -> void:
	if has_stage_boss:
		var bspec: Dictionary = GameState.characters[stage_boss_id]
		var boss_mult := 1.45 + float(stage_num) * 0.04
		boss_unit = _instantiate_fighter(bspec, false, true, boss_mult, Vector2(1760.0, 525.0))
		boss_unit.max_hp = int(round(float(boss_unit.max_hp) * 1.35))
		boss_unit.hp = boss_unit.max_hp

	_spawn_enemy_wave()

	for i in range(GameState.MAX_SLOTS):
		var cid := GameState.selected_slots[i]
		if not cid.is_empty() and GameState.characters.has(cid):
			var spec: Dictionary = GameState.characters[cid]
			if not bool(spec["is_blueprint"]):
				_deploy_from_slot(i)
				break


func _instantiate_fighter(spec: Dictionary, player_side: bool, boss_flag: bool, mult: float, spawn_pos: Vector2) -> FighterUnit:
	var u := FighterUnit.new()
	u.battle_ref = self
	u.position = spawn_pos
	u.setup(spec, player_side, boss_flag, mult)
	u.died.connect(_on_unit_died)
	u.hit_tower.connect(_on_unit_hit_tower)
	y_sort_layer.add_child(u)
	if player_side:
		ally_units.append(u)
	else:
		enemy_units.append(u)
	return u


func _on_ingame_slot_pressed(slot_idx: int) -> void:
	if battle_over or slot_idx < 0 or slot_idx >= GameState.MAX_SLOTS:
		return
	var cid := GameState.selected_slots[slot_idx]
	if cid.is_empty() or not GameState.characters.has(cid):
		return

	var spec: Dictionary = GameState.characters[cid]
	if bool(spec["is_blueprint"]):
		var cost := int(spec["cost"])
		if slot_cooldowns[slot_idx] > 0.0 or energy < float(cost):
			return
		energy -= float(cost)
		slot_cooldowns[slot_idx] = float(spec["cooldown"])
		var spawn_y := clampf(TOWER_Y + randf_range(-82.0, 82.0), FighterUnit.BELT_Y_MIN, FighterUnit.BELT_Y_MAX)
		var bp_unit := _instantiate_fighter(spec, true, false, 1.0, Vector2(ALLY_TOWER_X + 65.0, spawn_y))
		bp_unit.slot_index = slot_idx
		spawn_floating_text(bp_unit.position + Vector2(0, -95), "-EN %d" % cost, Color(0.42, 0.92, 1.0))
		if controlled_unit == null or not is_instance_valid(controlled_unit) or not controlled_unit.is_alive:
			_set_controlled_unit(bp_unit)
	else:
		if not slot_hero_deployed[slot_idx]:
			_deploy_from_slot(slot_idx)
		else:
			var hero := slot_hero_ref[slot_idx]
			if hero != null and is_instance_valid(hero) and hero.is_alive:
				_set_controlled_unit(hero)
				camera_follow_leader = true
	_update_hud()


func _deploy_from_slot(slot_idx: int) -> void:
	var cid := GameState.selected_slots[slot_idx]
	var spec: Dictionary = GameState.characters[cid]
	slot_hero_deployed[slot_idx] = true
	var spawn_y := clampf(TOWER_Y + randf_range(-55.0, 55.0), FighterUnit.BELT_Y_MIN, FighterUnit.BELT_Y_MAX)
	var hero := _instantiate_fighter(spec, true, false, 1.0, Vector2(ALLY_TOWER_X + 75.0, spawn_y))
	hero.slot_index = slot_idx
	slot_hero_ref[slot_idx] = hero
	_set_controlled_unit(hero)


func _set_controlled_unit(u: FighterUnit) -> void:
	if controlled_unit != null and is_instance_valid(controlled_unit):
		controlled_unit.is_player_controlled = false
	controlled_unit = u
	if controlled_unit != null and is_instance_valid(controlled_unit):
		controlled_unit.is_player_controlled = true


func _unhandled_input(event: InputEvent) -> void:
	if battle_over:
		return
	if event is InputEventKey and event.pressed and not event.echo:
		var ke := event as InputEventKey
		if ke.keycode >= KEY_1 and ke.keycode <= KEY_8:
			_on_ingame_slot_pressed(int(ke.keycode - KEY_1))
		elif ke.keycode == KEY_T:
			_toggle_ally_tactic()
		elif ke.keycode == KEY_TAB:
			_cycle_controlled_unit()


func _cycle_controlled_unit() -> void:
	var living: Array[FighterUnit] = []
	for u in ally_units:
		if u != null and is_instance_valid(u) and u.is_alive:
			living.append(u)
	if living.is_empty():
		return
	var idx := living.find(controlled_unit)
	var next_u := living[(idx + 1) % living.size()]
	_set_controlled_unit(next_u)
	camera_follow_leader = true


func _toggle_ally_tactic() -> void:
	if ally_tactic == FighterUnit.Tactic.FREE_FIGHT:
		ally_tactic = FighterUnit.Tactic.RUSH_TOWER_SPARE_BOSS
	else:
		ally_tactic = FighterUnit.Tactic.FREE_FIGHT
	_update_hud()


func get_player_move_vector() -> Vector2:
	var v := _touch_dir
	if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT):
		v.x -= 1.0
	if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT):
		v.x += 1.0
	if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP):
		v.y -= 1.0
	if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN):
		v.y += 1.0
	return v.limit_length(1.0)


func consume_player_attack_pressed() -> bool:
	if _touch_attack_queued:
		_touch_attack_queued = false
		return true
	if _touch_attack_held or _atk_mouse_active:
		return true
	if Input.is_key_pressed(KEY_SPACE) or Input.is_key_pressed(KEY_J):
		return true
	return false


func _process(delta: float) -> void:
	if battle_over:
		return

	energy = minf(MAX_ENERGY, energy + BASE_ENERGY_REGEN * delta)
	for i in range(GameState.MAX_SLOTS):
		if slot_cooldowns[i] > 0.0:
			slot_cooldowns[i] = maxf(0.0, slot_cooldowns[i] - delta)

	_wave_timer -= delta
	if _wave_timer <= 0.0:
		_wave_timer = _wave_interval
		if enemy_units.size() < 14:
			_spawn_enemy_wave()

	var key_pan := 0.0
	if Input.is_key_pressed(KEY_Q):
		key_pan -= 1.0
	if Input.is_key_pressed(KEY_E):
		key_pan += 1.0
	var pan := _cam_pan_dir + key_pan
	if absf(pan) > 0.01:
		camera_follow_leader = false
		cam.position.x += pan * 540.0 * delta
		_clamp_camera_x()
	elif camera_follow_leader and controlled_unit != null and is_instance_valid(controlled_unit) and controlled_unit.is_alive:
		cam.position.x = controlled_unit.position.x + 95.0
		_clamp_camera_x()

	_update_hud()


func _spawn_enemy_wave() -> void:
	_wave_count += 1
	var count := 1 if (_wave_count % 2 == 1) else 2
	var mult := 0.82 + float(stage_num) * 0.045
	for n in range(count):
		var idx := clampi((stage_num + _wave_count + n) % _enemy_minion_pool.size(), 0, _enemy_minion_pool.size() - 1)
		var base_spec: Dictionary = _enemy_minion_pool[idx].duplicate()
		base_spec["name"] = "%s 수비대" % String(district["ko"])
		var sy := clampf(TOWER_Y + randf_range(-88.0, 88.0), FighterUnit.BELT_Y_MIN, FighterUnit.BELT_Y_MAX)
		_instantiate_fighter(base_spec, false, false, mult, Vector2(ENEMY_TOWER_X - 65.0 - n * 28.0, sy))


func _on_unit_died(unit: FighterUnit, _killer: FighterUnit) -> void:
	if unit.is_player_team:
		ally_units.erase(unit)
		if unit == controlled_unit:
			controlled_unit = null
			_cycle_controlled_unit()
	else:
		enemy_units.erase(unit)
		var energy_gain := maxf(5.0, round(float(unit.power) * ENERGY_PER_POWER))
		energy = minf(MAX_ENERGY, energy + energy_gain)
		spawn_floating_text(unit.position + Vector2(0, -82), "+%d ENERGY (PWR %d)" % [int(energy_gain), unit.power], Color(0.32, 0.98, 1.0))


func _on_unit_hit_tower(is_enemy_tower: bool, damage: int) -> void:
	if battle_over:
		return
	if is_enemy_tower:
		enemy_tower_hp = maxi(0, enemy_tower_hp - damage)
		spawn_floating_text(Vector2(ENEMY_TOWER_X, TOWER_Y - 175), "-%d" % damage, Color(1.0, 0.72, 0.30))
		if enemy_tower_hp <= 0:
			_finish_battle(true)
	else:
		ally_tower_hp = maxi(0, ally_tower_hp - damage)
		spawn_floating_text(Vector2(ALLY_TOWER_X, TOWER_Y - 175), "-%d" % damage, Color(1.0, 0.38, 0.38))
		if ally_tower_hp <= 0:
			_finish_battle(false)


func spawn_floating_text(world_pos: Vector2, txt: String, col: Color) -> void:
	var lbl := Label.new()
	lbl.text = txt
	lbl.position = world_pos + Vector2(-40, 0)
	lbl.z_index = 50
	lbl.add_theme_font_size_override("font_size", 14)
	lbl.add_theme_color_override("font_color", col)
	lbl.add_theme_color_override("font_outline_color", Color(0.05, 0.05, 0.08))
	lbl.add_theme_constant_override("outline_size", 4)
	add_child(lbl)
	var tw := create_tween()
	tw.tween_property(lbl, "position:y", lbl.position.y - 38.0, 0.75)
	tw.parallel().tween_property(lbl, "modulate:a", 0.0, 0.75)
	tw.tween_callback(lbl.queue_free)


func _update_hud() -> void:
	ally_hp_bar.value = ally_tower_hp
	ally_hp_lbl.text = "★ 아군 타워 %d/%d" % [ally_tower_hp, ally_tower_max_hp]
	enemy_hp_bar.value = enemy_tower_hp
	enemy_hp_lbl.text = "★ 적 타워 %d/%d" % [enemy_tower_hp, enemy_tower_max_hp]

	energy_bar.value = energy
	energy_lbl.text = "에너지 %d/%d" % [int(energy), int(MAX_ENERGY)]

	if has_stage_boss:
		var bname: String = String(GameState.characters[stage_boss_id]["name"])
		if boss_unit != null and is_instance_valid(boss_unit) and boss_unit.is_alive:
			boss_banner_lbl.text = "★ 보스 생존: %s (%d) — 적 타워만 파괴 시 영입!" % [bname, boss_unit.hp]
			boss_banner_lbl.add_theme_color_override("font_color", Color(0.45, 1.0, 0.62))
		else:
			boss_banner_lbl.text = "× 보스 처치됨 (%s) — 재도전 시 생포 가능" % bname
			boss_banner_lbl.add_theme_color_override("font_color", Color(1.0, 0.52, 0.48))
	else:
		boss_banner_lbl.text = "%s 적 타워를 파괴하세요! (화면 드래그: 카메라 이동)" % String(district["ko"])
		boss_banner_lbl.add_theme_color_override("font_color", Color(0.78, 0.86, 0.96))

	if ally_tactic == FighterUnit.Tactic.FREE_FIGHT:
		tactic_btn.text = "AI: 자유 교전"
		tactic_btn.add_theme_stylebox_override("normal", _make_style(Color(0.20, 0.24, 0.32), Color(0.46, 0.58, 0.78), 6, 1, 5))
	else:
		tactic_btn.text = "AI: 보스생포·타워돌격!"
		tactic_btn.add_theme_stylebox_override("normal", _make_style(Color(0.16, 0.38, 0.24), Color(0.38, 0.98, 0.58), 6, 2, 5))

	if normal_auto_move_attack:
		control_mode_btn.text = "영웅 자동 이동·공격: ON"
		control_mode_btn.add_theme_stylebox_override("normal", _make_style(Color(0.14, 0.36, 0.24), Color(0.36, 0.98, 0.56), 6, 2, 5))
	else:
		control_mode_btn.text = "영웅 자동 이동·공격: OFF"
		control_mode_btn.add_theme_stylebox_override("normal", _make_style(Color(0.20, 0.24, 0.32), Color(0.46, 0.58, 0.78), 6, 1, 5))
	cam_follow_btn.modulate = Color(0.55, 1.0, 0.68) if camera_follow_leader else Color(0.85, 0.85, 0.85)

	for i in range(GameState.MAX_SLOTS):
		var cid := GameState.selected_slots[i]
		if cid.is_empty() or not GameState.characters.has(cid):
			continue
		var spec: Dictionary = GameState.characters[cid]
		var btn := slot_btns[i]
		var cd_bar := slot_cd_bars[i]
		var st_lbl := slot_status_lbls[i]

		if bool(spec["is_blueprint"]):
			var cost := int(spec["cost"])
			var cd_total := maxf(0.1, float(spec["cooldown"]))
			var cd_rem := slot_cooldowns[i]
			cd_bar.max_value = cd_total
			cd_bar.value = cd_rem
			var ready := (cd_rem <= 0.0) and (energy >= float(cost))
			btn.disabled = not ready
			if cd_rem > 0.0:
				st_lbl.text = "쿨타임 %.1fs" % cd_rem
				st_lbl.add_theme_color_override("font_color", Color(1.0, 0.76, 0.38))
			elif energy < float(cost):
				st_lbl.text = "EN %d 필요" % cost
				st_lbl.add_theme_color_override("font_color", Color(1.0, 0.48, 0.48))
			else:
				st_lbl.text = "✓ 소환 (EN %d)" % cost
				st_lbl.add_theme_color_override("font_color", Color(0.42, 1.0, 0.62))
		else:
			cd_bar.value = 0.0
			if not slot_hero_deployed[i]:
				btn.disabled = false
				st_lbl.text = "▶ 영웅 출전"
				st_lbl.add_theme_color_override("font_color", Color(1.0, 0.88, 0.42))
			else:
				var hero := slot_hero_ref[i]
				if hero != null and is_instance_valid(hero) and hero.is_alive:
					btn.disabled = false
					if hero == controlled_unit:
						st_lbl.text = "★ 조작 중"
						st_lbl.add_theme_color_override("font_color", Color(0.36, 1.0, 0.56))
					else:
						st_lbl.text = "리더 선택 (%d%%)" % int(round(100.0 * float(hero.hp) / float(maxi(1, hero.max_hp))))
						st_lbl.add_theme_color_override("font_color", Color(0.76, 0.90, 1.0))
				else:
					btn.disabled = true
					st_lbl.text = "× 전사"
					st_lbl.add_theme_color_override("font_color", Color(0.62, 0.40, 0.42))


func _finish_battle(victory: bool) -> void:
	if battle_over:
		return
	battle_over = true
	_reset_joystick()
	_touch_attack_held = false

	var boss_spared := false
	if victory and has_stage_boss and boss_unit != null and is_instance_valid(boss_unit) and boss_unit.is_alive:
		boss_spared = true

	var outcome := {}
	if victory:
		outcome = GameState.record_stage_victory(stage_num, boss_spared)

	result_overlay = ColorRect.new()
	result_overlay.color = Color(0.04, 0.05, 0.08, 0.84)
	result_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hud_layer.add_child(result_overlay)

	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(460, 316)
	card.set_anchors_preset(Control.PRESET_CENTER)
	card.offset_left = -235
	card.offset_right = 235
	card.offset_top = -164
	card.offset_bottom = 164
	var bcol := Color(0.36, 0.96, 0.58) if victory else Color(0.95, 0.34, 0.36)
	card.add_theme_stylebox_override("panel", _make_style(Color(0.12, 0.15, 0.22), bcol, 12, 3, 12))
	result_overlay.add_child(card)

	var vb := VBoxContainer.new()
	vb.alignment = BoxContainer.ALIGNMENT_CENTER
	vb.add_theme_constant_override("separation", 10)
	card.add_child(vb)

	var h_lbl := Label.new()
	h_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	h_lbl.add_theme_font_size_override("font_size", 21)
	if victory:
		h_lbl.text = "★ STAGE %02d (%s) 해방 성공!" % [stage_num, String(district["ko"])]
		h_lbl.add_theme_color_override("font_color", Color(1.0, 0.90, 0.44))
	else:
		h_lbl.text = "× 아군 타워 파괴됨"
		h_lbl.add_theme_color_override("font_color", Color(1.0, 0.46, 0.46))
	vb.add_child(h_lbl)

	if victory:
		var xp_gained := int(outcome.get("xp_gained", 0))
		var base_xp := int(outcome.get("base_xp", 0))
		var first_xp := int(outcome.get("first_clear_bonus", 0))
		var boss_xp := int(outcome.get("boss_bonus", 0))
		var total_xp := int(outcome.get("total_xp", GameState.player_xp))
		var xp_box := PanelContainer.new()
		xp_box.add_theme_stylebox_override("panel", _make_style(Color(0.14, 0.20, 0.30), Color(1.0, 0.82, 0.32), 8, 2, 8))
		vb.add_child(xp_box)
		var xp_lbl := Label.new()
		xp_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		xp_lbl.add_theme_font_size_override("font_size", 13)
		xp_lbl.add_theme_color_override("font_color", Color(1.0, 0.92, 0.50))
		var parts: Array[String] = ["기본 +%d" % base_xp]
		if first_xp > 0:
			parts.append("첫 클리어 +%d" % first_xp)
		if boss_xp > 0:
			parts.append("보스 영입 +%d" % boss_xp)
		xp_lbl.text = "★ 획득 경험치: +%d XP  (보유 XP: %d)\n%s" % [xp_gained, total_xp, " · ".join(parts)]
		xp_box.add_child(xp_lbl)

	var recruited_id := String(outcome.get("recruited_id", ""))
	if not recruited_id.is_empty() and GameState.characters.has(recruited_id):
		var rspec: Dictionary = GameState.characters[recruited_id]
		var rec_h := HBoxContainer.new()
		rec_h.alignment = BoxContainer.ALIGNMENT_CENTER
		rec_h.add_theme_constant_override("separation", 10)
		vb.add_child(rec_h)

		var tr := TextureRect.new()
		tr.custom_minimum_size = Vector2(74, 68)
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		tr.texture = SpriteFactory.get_texture_nonblocking(String(rspec["profile_path"]))
		rec_h.add_child(tr)

		var r_lbl := Label.new()
		r_lbl.text = "★ 보스 생포 및 아군 영입 성공!\n%s (%s)\n보스를 살리고 적 타워를 파괴하여\n출전 슬롯 및 청사진 제작소에 합류했습니다!" % [
			String(rspec["name"]),
			String(rspec["role"]),
		]
		r_lbl.add_theme_font_size_override("font_size", 13)
		r_lbl.add_theme_color_override("font_color", Color(0.46, 1.0, 0.66))
		rec_h.add_child(r_lbl)
	else:
		var msg_lbl := Label.new()
		msg_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		msg_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		msg_lbl.add_theme_font_size_override("font_size", 13)
		if victory and has_stage_boss:
			msg_lbl.text = "적 타워를 파괴했지만 보스가 전투 중 쓰러졌습니다.\n재도전 시 [AI: 보스생포·타워돌격!] 버튼으로 보스를 영입해 보세요!"
		elif victory:
			msg_lbl.text = "서울 %s (%s) 지역을 완전히 평정했습니다!" % [String(district["ko"]), String(district["en"])]
		else:
			msg_lbl.text = "메인 화면에서 20% 청사진 유닛을 제작하고 슬롯을 재정비해 보세요!"
		vb.add_child(msg_lbl)

	var btn_h := HBoxContainer.new()
	btn_h.alignment = BoxContainer.ALIGNMENT_CENTER
	btn_h.add_theme_constant_override("separation", 10)
	vb.add_child(btn_h)

	var menu_btn := Button.new()
	menu_btn.text = "◀ 메인 화면"
	menu_btn.custom_minimum_size = Vector2(130, 44)
	menu_btn.pressed.connect(func() -> void:
		get_tree().change_scene_to_file("res://scenes/main_menu.tscn")
	)
	btn_h.add_child(menu_btn)

	if victory:
		var upg_btn := Button.new()
		upg_btn.text = "▲ 영웅 레벨업"
		upg_btn.custom_minimum_size = Vector2(136, 44)
		upg_btn.add_theme_stylebox_override("normal", _make_style(Color(0.22, 0.32, 0.16), Color(1.0, 0.86, 0.34), 8, 2, 6))
		upg_btn.pressed.connect(func() -> void:
			GameState.pending_menu_tab = 1
			get_tree().change_scene_to_file("res://scenes/main_menu.tscn")
		)
		btn_h.add_child(upg_btn)

	var retry_btn := Button.new()
	retry_btn.text = "▶ 다시 도전" if not victory else "▶ 다음 구역"
	retry_btn.custom_minimum_size = Vector2(130, 44)
	retry_btn.pressed.connect(func() -> void:
		if victory and stage_num < 25:
			GameState.current_stage_num = stage_num + 1
			GameState.save_game()
		get_tree().reload_current_scene()
	)
	btn_h.add_child(retry_btn)
