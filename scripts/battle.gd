extends Node2D

## Belt-Scroll + Tower Defense Battle Controller
## - 2400x720 scrollable Seoul district stage with 2.5D Y-sorted belt combat
## - Allied Tower (left) vs Enemy Tower (right)
## - 8 In-Game Character Buttons matching the 8 selected slots:
##     * Blueprint characters spawn repeatedly when cooldown & energy are satisfied (consumes energy)
##     * Normal hero characters deploy once (100% stats) and can be directly controlled on the belt
## - Killing enemies refills energy proportionally to their power stat
## - Destroying Enemy Tower while Stage Boss NPC is still alive recruits Boss into player's team!

const WORLD_W := 2400.0
const WORLD_H := 720.0
const ALLY_TOWER_X := 175.0
const ENEMY_TOWER_X := 2225.0
const TOWER_Y := 520.0

const MAX_ENERGY := 220.0
const BASE_ENERGY_REGEN := 2.2
const ENERGY_PER_POWER := 0.85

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

# Touch virtual controls state
var _touch_dir := Vector2.ZERO
var _touch_attack_queued := false
var _cam_pan_dir := 0.0

# Scene nodes
var bg_sprite: Sprite2D
var y_sort_layer: Node2D
var ally_tower_node: Node2D
var enemy_tower_node: Node2D
var cam: Camera2D

# HUD nodes
var hud_layer: CanvasLayer
var ally_hp_bar: ProgressBar
var ally_hp_lbl: Label
var enemy_hp_bar: ProgressBar
var enemy_hp_lbl: Label
var stage_header_lbl: Label
var boss_banner_lbl: Label
var energy_bar: ProgressBar
var energy_lbl: Label
var tactic_btn: Button
var control_mode_btn: Button
var cam_follow_btn: Button
var slot_btns: Array[Button] = []
var slot_cd_bars: Array[ProgressBar] = []
var slot_status_lbls: Array[Label] = []
var result_overlay: ColorRect


func _ready() -> void:
	stage_num = GameState.current_stage_num
	district = GameState.get_district(stage_num)
	stage_boss_id = String(district.get("boss_id", ""))
	has_stage_boss = (not stage_boss_id.is_empty()) and GameState.characters.has(stage_boss_id)

	ally_tower_max_hp = 2600
	ally_tower_hp = ally_tower_max_hp
	enemy_tower_max_hp = 2100 + stage_num * 135
	enemy_tower_hp = enemy_tower_max_hp
	_wave_interval = clampf(5.6 - float(stage_num) * 0.07, 3.6, 5.6)

	_build_enemy_minion_pool()
	_build_world()
	_build_hud()
	_spawn_initial_units()
	_update_hud()


func _build_enemy_minion_pool() -> void:
	_enemy_minion_pool.clear()
	# District garrison fighters drawn from blueprint & human templates scaled appropriately as street defenders
	for spec in GameState.BASE_BLUEPRINT_SPECS:
		_enemy_minion_pool.append(spec)


func _build_world() -> void:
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
	cam.limit_top = 0
	cam.limit_right = int(WORLD_W)
	cam.limit_bottom = int(WORLD_H)
	cam.position = Vector2(640, 360)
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


func _make_style(bg: Color, border: Color, radius: int = 7, bw: int = 2) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(bw)
	sb.set_corner_radius_all(radius)
	sb.set_content_margin_all(6)
	return sb


func _build_hud() -> void:
	hud_layer = CanvasLayer.new()
	add_child(hud_layer)

	var root := Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud_layer.add_child(root)

	# 1. Top Tower & Boss Status Bar
	var top_panel := PanelContainer.new()
	top_panel.set_anchors_preset(Control.PRESET_TOP_WIDE)
	top_panel.offset_left = 8
	top_panel.offset_right = -8
	top_panel.offset_top = 6
	top_panel.offset_bottom = 92
	top_panel.add_theme_stylebox_override("panel", _make_style(Color(0.08, 0.10, 0.14, 0.90), Color(0.30, 0.40, 0.56), 8, 2))
	root.add_child(top_panel)

	var top_v := VBoxContainer.new()
	top_v.add_theme_constant_override("separation", 4)
	top_panel.add_child(top_v)

	var row1 := HBoxContainer.new()
	row1.add_theme_constant_override("separation", 10)
	top_v.add_child(row1)

	# Ally Tower HP
	var ally_box := VBoxContainer.new()
	ally_box.custom_minimum_size = Vector2(250, 0)
	row1.add_child(ally_box)

	ally_hp_lbl = Label.new()
	ally_hp_lbl.add_theme_font_size_override("font_size", 12)
	ally_hp_lbl.add_theme_color_override("font_color", Color(0.48, 0.88, 1.0))
	ally_box.add_child(ally_hp_lbl)

	ally_hp_bar = ProgressBar.new()
	ally_hp_bar.max_value = ally_tower_max_hp
	ally_hp_bar.show_percentage = false
	ally_hp_bar.custom_minimum_size = Vector2(0, 14)
	ally_hp_bar.add_theme_stylebox_override("fill", _make_style(Color(0.22, 0.68, 0.96), Color(0.5, 0.88, 1.0), 4, 1))
	ally_box.add_child(ally_hp_bar)

	# Center District & Boss Capture Status
	var center_box := VBoxContainer.new()
	center_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row1.add_child(center_box)

	stage_header_lbl = Label.new()
	stage_header_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	stage_header_lbl.add_theme_font_size_override("font_size", 15)
	stage_header_lbl.add_theme_color_override("font_color", Color(1.0, 0.92, 0.58))
	stage_header_lbl.text = "STAGE %02d · 서울 %s (%s) — %s" % [
		stage_num,
		String(district["ko"]),
		String(district["en"]),
		String(district["landmark"]),
	]
	center_box.add_child(stage_header_lbl)

	boss_banner_lbl = Label.new()
	boss_banner_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	boss_banner_lbl.add_theme_font_size_override("font_size", 12)
	center_box.add_child(boss_banner_lbl)

	# Enemy Tower HP
	var enemy_box := VBoxContainer.new()
	enemy_box.custom_minimum_size = Vector2(250, 0)
	row1.add_child(enemy_box)

	enemy_hp_lbl = Label.new()
	enemy_hp_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	enemy_hp_lbl.add_theme_font_size_override("font_size", 12)
	enemy_hp_lbl.add_theme_color_override("font_color", Color(1.0, 0.52, 0.52))
	enemy_box.add_child(enemy_hp_lbl)

	enemy_hp_bar = ProgressBar.new()
	enemy_hp_bar.max_value = enemy_tower_max_hp
	enemy_hp_bar.show_percentage = false
	enemy_hp_bar.custom_minimum_size = Vector2(0, 14)
	enemy_hp_bar.add_theme_stylebox_override("fill", _make_style(Color(0.92, 0.26, 0.28), Color(1.0, 0.62, 0.62), 4, 1))
	enemy_box.add_child(enemy_hp_bar)

	# Row 2: Energy Bar + Tactical Order + Control & Camera Buttons
	var row2 := HBoxContainer.new()
	row2.add_theme_constant_override("separation", 8)
	top_v.add_child(row2)

	energy_lbl = Label.new()
	energy_lbl.custom_minimum_size = Vector2(148, 0)
	energy_lbl.add_theme_font_size_override("font_size", 13)
	energy_lbl.add_theme_color_override("font_color", Color(0.42, 0.96, 1.0))
	row2.add_child(energy_lbl)

	energy_bar = ProgressBar.new()
	energy_bar.max_value = MAX_ENERGY
	energy_bar.show_percentage = false
	energy_bar.custom_minimum_size = Vector2(170, 16)
	energy_bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	energy_bar.add_theme_stylebox_override("fill", _make_style(Color(0.18, 0.86, 0.96), Color(0.65, 0.98, 1.0), 4, 1))
	row2.add_child(energy_bar)

	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row2.add_child(spacer)

	tactic_btn = Button.new()
	tactic_btn.add_theme_font_size_override("font_size", 12)
	tactic_btn.pressed.connect(_toggle_ally_tactic)
	row2.add_child(tactic_btn)

	control_mode_btn = Button.new()
	control_mode_btn.add_theme_font_size_override("font_size", 12)
	control_mode_btn.pressed.connect(func() -> void:
		manual_control_enabled = not manual_control_enabled
		_update_hud()
	)
	row2.add_child(control_mode_btn)

	var cam_left_btn := Button.new()
	cam_left_btn.text = "◀ Cam"
	cam_left_btn.add_theme_font_size_override("font_size", 12)
	cam_left_btn.button_down.connect(func() -> void:
		camera_follow_leader = false
		_cam_pan_dir = -1.0
	)
	cam_left_btn.button_up.connect(func() -> void:
		_cam_pan_dir = 0.0
	)
	row2.add_child(cam_left_btn)

	cam_follow_btn = Button.new()
	cam_follow_btn.text = "🎯 Follow"
	cam_follow_btn.add_theme_font_size_override("font_size", 12)
	cam_follow_btn.pressed.connect(func() -> void:
		camera_follow_leader = true
		_update_hud()
	)
	row2.add_child(cam_follow_btn)

	var cam_right_btn := Button.new()
	cam_right_btn.text = "Cam ▶"
	cam_right_btn.add_theme_font_size_override("font_size", 12)
	cam_right_btn.button_down.connect(func() -> void:
		camera_follow_leader = false
		_cam_pan_dir = 1.0
	)
	cam_right_btn.button_up.connect(func() -> void:
		_cam_pan_dir = 0.0
	)
	row2.add_child(cam_right_btn)

	var retreat_btn := Button.new()
	retreat_btn.text = "🏳 Map"
	retreat_btn.add_theme_font_size_override("font_size", 12)
	retreat_btn.pressed.connect(func() -> void:
		get_tree().change_scene_to_file("res://scenes/main_menu.tscn")
	)
	row2.add_child(retreat_btn)

	# 2. On-screen Belt-Scroll Touch D-Pad (bottom-left above character bar) & Attack Button (bottom-right)
	_build_touch_controls(root)

	# 3. Bottom 8 In-Game Selected Character Buttons Bar
	var bot_panel := PanelContainer.new()
	bot_panel.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	bot_panel.offset_left = 10
	bot_panel.offset_right = -10
	bot_panel.offset_top = -104
	bot_panel.offset_bottom = -6
	bot_panel.add_theme_stylebox_override("panel", _make_style(Color(0.08, 0.10, 0.15, 0.92), Color(0.32, 0.44, 0.62), 8, 2))
	root.add_child(bot_panel)

	var slots_h := HBoxContainer.new()
	slots_h.add_theme_constant_override("separation", 6)
	bot_panel.add_child(slots_h)

	slot_btns.clear()
	slot_cd_bars.clear()
	slot_status_lbls.clear()

	for i in range(GameState.MAX_SLOTS):
		var cid := GameState.selected_slots[i]
		var btn := Button.new()
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.custom_minimum_size = Vector2(138, 84)
		var slot_idx := i
		btn.pressed.connect(func() -> void:
			_on_ingame_slot_pressed(slot_idx)
		)
		slots_h.add_child(btn)
		slot_btns.append(btn)

		var vb := VBoxContainer.new()
		vb.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
		vb.add_theme_constant_override("separation", 2)
		btn.add_child(vb)

		var top_hb := HBoxContainer.new()
		top_hb.size_flags_vertical = Control.SIZE_EXPAND_FILL
		top_hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
		top_hb.add_theme_constant_override("separation", 4)
		vb.add_child(top_hb)

		var st_lbl := Label.new()
		st_lbl.add_theme_font_size_override("font_size", 10)
		st_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		st_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE

		var cd_bar := ProgressBar.new()
		cd_bar.max_value = 1.0
		cd_bar.value = 0.0
		cd_bar.show_percentage = false
		cd_bar.custom_minimum_size = Vector2(0, 6)
		cd_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE

		if cid.is_empty() or not GameState.characters.has(cid):
			btn.disabled = true
			var el := Label.new()
			el.text = "[%d] EMPTY" % (i + 1)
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
			tr.custom_minimum_size = Vector2(44, 52)
			tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			tr.texture = SpriteFactory.load_texture_safe(String(spec["profile_path"]))
			if bool(spec["is_produced_blueprint"]):
				tr.modulate = Color(0.55, 0.92, 1.0)
			tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
			top_hb.add_child(tr)

			var info_v := VBoxContainer.new()
			info_v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			info_v.mouse_filter = Control.MOUSE_FILTER_IGNORE
			top_hb.add_child(info_v)

			var nl := Label.new()
			nl.text = "[%d] %s" % [i + 1, String(spec["name"])]
			nl.clip_text = true
			nl.add_theme_font_size_override("font_size", 11)
			nl.mouse_filter = Control.MOUSE_FILTER_IGNORE
			info_v.add_child(nl)

			var role_l := Label.new()
			if bool(spec["is_blueprint"]):
				role_l.text = "⚡%d | %.1fs CD" % [int(spec["cost"]), float(spec["cooldown"])]
				role_l.add_theme_color_override("font_color", Color(0.44, 0.92, 1.0))
			else:
				role_l.text = "HERO (100%)"
				role_l.add_theme_color_override("font_color", Color(1.0, 0.84, 0.42))
			role_l.add_theme_font_size_override("font_size", 10)
			role_l.mouse_filter = Control.MOUSE_FILTER_IGNORE
			info_v.add_child(role_l)

		vb.add_child(st_lbl)
		vb.add_child(cd_bar)
		slot_status_lbls.append(st_lbl)
		slot_cd_bars.append(cd_bar)


func _build_touch_controls(root: Control) -> void:
	# Compact translucent D-Pad on bottom-left above the 8-slot bar
	var pad := Control.new()
	pad.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	pad.offset_left = 18
	pad.offset_right = 168
	pad.offset_top = -252
	pad.offset_bottom = -114
	pad.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(pad)

	var dirs := [
		["▲", Vector2(52, 0), Vector2(0, -1)],
		["▼", Vector2(52, 88), Vector2(0, 1)],
		["◀", Vector2(4, 44), Vector2(-1, 0)],
		["▶", Vector2(100, 44), Vector2(1, 0)],
	]
	for d in dirs:
		var b := Button.new()
		b.text = d[0]
		b.position = d[1]
		b.size = Vector2(46, 42)
		b.modulate = Color(1, 1, 1, 0.78)
		var v: Vector2 = d[2]
		b.button_down.connect(func() -> void:
			_touch_dir += v
		)
		b.button_up.connect(func() -> void:
			_touch_dir -= v
		)
		pad.add_child(b)

	# Attack & Cycle Leader buttons on bottom-right above the 8-slot bar
	var atk_btn := Button.new()
	atk_btn.text = "⚔ ATTACK\n(Space)"
	atk_btn.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	atk_btn.offset_left = -132
	atk_btn.offset_right = -18
	atk_btn.offset_top = -212
	atk_btn.offset_bottom = -118
	atk_btn.modulate = Color(1, 1, 1, 0.85)
	atk_btn.add_theme_stylebox_override("normal", _make_style(Color(0.76, 0.22, 0.24, 0.85), Color(1.0, 0.76, 0.38), 12, 2))
	atk_btn.pressed.connect(func() -> void:
		_touch_attack_queued = true
	)
	root.add_child(atk_btn)


func _spawn_initial_units() -> void:
	# Spawn Stage Boss NPC if assigned to this Seoul district!
	if has_stage_boss:
		var bspec: Dictionary = GameState.characters[stage_boss_id]
		var boss_mult := 1.45 + float(stage_num) * 0.04
		boss_unit = _instantiate_fighter(bspec, false, true, boss_mult, Vector2(1760.0, 525.0))
		# Boost boss HP slightly extra so player has time to maneuver around & destroy tower!
		boss_unit.max_hp = int(round(float(boss_unit.max_hp) * 1.35))
		boss_unit.hp = boss_unit.max_hp

	# Spawn initial 2 district patrol guards
	_spawn_enemy_wave()

	# Auto-deploy the first Normal Hero in the player's 8 slots as starting Leader (if present)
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
		# Blueprint character: repeatable spawn if cooldown & remaining energy are satisfied!
		var cost := int(spec["cost"])
		if slot_cooldowns[slot_idx] > 0.0 or energy < float(cost):
			return
		energy -= float(cost)
		slot_cooldowns[slot_idx] = float(spec["cooldown"])
		var spawn_y := clampf(TOWER_Y + randf_range(-82.0, 82.0), FighterUnit.BELT_Y_MIN, FighterUnit.BELT_Y_MAX)
		var bp_unit := _instantiate_fighter(spec, true, false, 1.0, Vector2(ALLY_TOWER_X + 65.0, spawn_y))
		bp_unit.slot_index = slot_idx
		spawn_floating_text(bp_unit.position + Vector2(0, -95), "-⚡%d" % cost, Color(0.42, 0.92, 1.0))
		if controlled_unit == null or not is_instance_valid(controlled_unit) or not controlled_unit.is_alive:
			_set_controlled_unit(bp_unit)
	else:
		# Normal hero character: deploy once; if already deployed & alive, switch player control to them!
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
	if Input.is_key_pressed(KEY_SPACE) or Input.is_key_pressed(KEY_J):
		return true
	return false


func _process(delta: float) -> void:
	if battle_over:
		return

	# 1. Regenerate slight trickle energy + tick 8 slot cooldowns
	energy = minf(MAX_ENERGY, energy + BASE_ENERGY_REGEN * delta)
	for i in range(GameState.MAX_SLOTS):
		if slot_cooldowns[i] > 0.0:
			slot_cooldowns[i] = maxf(0.0, slot_cooldowns[i] - delta)

	# 2. Periodic enemy wave spawns from Enemy Tower
	_wave_timer -= delta
	if _wave_timer <= 0.0:
		_wave_timer = _wave_interval
		if enemy_units.size() < 14:
			_spawn_enemy_wave()

	# 3. Camera tracking / manual horizontal pan across the 2400px Seoul avenue
	var key_pan := 0.0
	if Input.is_key_pressed(KEY_Q):
		key_pan -= 1.0
	if Input.is_key_pressed(KEY_E):
		key_pan += 1.0
	var pan := _cam_pan_dir + key_pan
	if absf(pan) > 0.01:
		camera_follow_leader = false
		cam.position.x = clampf(cam.position.x + pan * 540.0 * delta, 640.0, WORLD_W - 640.0)
	elif camera_follow_leader and controlled_unit != null and is_instance_valid(controlled_unit) and controlled_unit.is_alive:
		cam.position.x = clampf(controlled_unit.position.x + 110.0, 640.0, WORLD_W - 640.0)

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
		# Enemy killed -> energy is filled proportionally to their power!
		var energy_gain := maxf(5.0, round(float(unit.power) * ENERGY_PER_POWER))
		energy = minf(MAX_ENERGY, energy + energy_gain)
		spawn_floating_text(unit.position + Vector2(0, -82), "+⚡%d ENERGY (PWR %d)" % [int(energy_gain), unit.power], Color(0.32, 0.98, 1.0))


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
	ally_hp_lbl.text = "🏰 Allied Tower: %d / %d" % [ally_tower_hp, ally_tower_max_hp]
	enemy_hp_bar.value = enemy_tower_hp
	enemy_hp_lbl.text = "🏯 Enemy Tower: %d / %d" % [enemy_tower_hp, enemy_tower_max_hp]

	energy_bar.value = energy
	energy_lbl.text = "⚡ Energy: %d / %d" % [int(energy), int(MAX_ENERGY)]

	if has_stage_boss:
		var bname: String = String(GameState.characters[stage_boss_id]["name"])
		if boss_unit != null and is_instance_valid(boss_unit) and boss_unit.is_alive:
			boss_banner_lbl.text = "★ BOSS ALIVE: %s (HP %d/%d) — Destroy Enemy Tower WITHOUT killing Boss to RECRUIT!" % [
				bname,
				boss_unit.hp,
				boss_unit.max_hp,
			]
			boss_banner_lbl.add_theme_color_override("font_color", Color(0.45, 1.0, 0.62))
		else:
			boss_banner_lbl.text = "✖ BOSS DEFEATED (%s) — Destroy Enemy Tower to win (Replay stage to spare & recruit)" % bname
			boss_banner_lbl.add_theme_color_override("font_color", Color(1.0, 0.52, 0.48))
	else:
		boss_banner_lbl.text = "Destroy the Enemy Tower to liberate %s!" % String(district["ko"])
		boss_banner_lbl.add_theme_color_override("font_color", Color(0.78, 0.86, 0.96))

	if ally_tactic == FighterUnit.Tactic.FREE_FIGHT:
		tactic_btn.text = "AI: ⚔ Free Fight (T)"
		tactic_btn.add_theme_stylebox_override("normal", _make_style(Color(0.20, 0.24, 0.32), Color(0.46, 0.58, 0.78), 6, 1))
	else:
		tactic_btn.text = "AI: 🏰 Rush Tower & Spare Boss! (T)"
		tactic_btn.add_theme_stylebox_override("normal", _make_style(Color(0.16, 0.36, 0.24), Color(0.38, 0.98, 0.58), 6, 2))

	control_mode_btn.text = "🎮 Manual Leader" if manual_control_enabled else "🤖 Full Auto AI"
	cam_follow_btn.modulate = Color(0.55, 1.0, 0.68) if camera_follow_leader else Color(0.85, 0.85, 0.85)

	# Update 8 In-Game Character Buttons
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
				st_lbl.text = "⏳ Cooldown %.1fs" % cd_rem
				st_lbl.add_theme_color_override("font_color", Color(1.0, 0.76, 0.38))
			elif energy < float(cost):
				st_lbl.text = "Need ⚡%d" % cost
				st_lbl.add_theme_color_override("font_color", Color(1.0, 0.48, 0.48))
			else:
				st_lbl.text = "✓ SPAWN (⚡%d)" % cost
				st_lbl.add_theme_color_override("font_color", Color(0.42, 1.0, 0.62))
		else:
			cd_bar.value = 0.0
			if not slot_hero_deployed[i]:
				btn.disabled = false
				st_lbl.text = "⚔ DEPLOY HERO"
				st_lbl.add_theme_color_override("font_color", Color(1.0, 0.88, 0.42))
			else:
				var hero := slot_hero_ref[i]
				if hero != null and is_instance_valid(hero) and hero.is_alive:
					btn.disabled = false
					if hero == controlled_unit:
						st_lbl.text = "★ CONTROLLING"
						st_lbl.add_theme_color_override("font_color", Color(0.36, 1.0, 0.56))
					else:
						st_lbl.text = "Select Leader (%d%%)" % int(round(100.0 * float(hero.hp) / float(maxi(1, hero.max_hp))))
						st_lbl.add_theme_color_override("font_color", Color(0.76, 0.90, 1.0))
				else:
					btn.disabled = true
					st_lbl.text = "✖ FALLEN"
					st_lbl.add_theme_color_override("font_color", Color(0.62, 0.40, 0.42))


func _finish_battle(victory: bool) -> void:
	if battle_over:
		return
	battle_over = true

	var boss_spared := false
	if victory and has_stage_boss and boss_unit != null and is_instance_valid(boss_unit) and boss_unit.is_alive:
		boss_spared = true

	var outcome := {}
	if victory:
		outcome = GameState.record_stage_victory(stage_num, boss_spared)

	result_overlay = ColorRect.new()
	result_overlay.color = Color(0.04, 0.05, 0.08, 0.82)
	result_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hud_layer.add_child(result_overlay)

	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(540, 300)
	card.set_anchors_preset(Control.PRESET_CENTER)
	card.offset_left = -270
	card.offset_right = 270
	card.offset_top = -155
	card.offset_bottom = 155
	var bcol := Color(0.36, 0.96, 0.58) if victory else Color(0.95, 0.34, 0.36)
	card.add_theme_stylebox_override("panel", _make_style(Color(0.12, 0.15, 0.22), bcol, 12, 3))
	result_overlay.add_child(card)

	var vb := VBoxContainer.new()
	vb.alignment = BoxContainer.ALIGNMENT_CENTER
	vb.add_theme_constant_override("separation", 12)
	card.add_child(vb)

	var h_lbl := Label.new()
	h_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	h_lbl.add_theme_font_size_override("font_size", 24)
	if victory:
		h_lbl.text = "🎉 STAGE %02d (%s) LIBERATED!" % [stage_num, String(district["ko"])]
		h_lbl.add_theme_color_override("font_color", Color(1.0, 0.90, 0.44))
	else:
		h_lbl.text = "💥 ALLIED TOWER DESTROYED"
		h_lbl.add_theme_color_override("font_color", Color(1.0, 0.46, 0.46))
	vb.add_child(h_lbl)

	var recruited_id := String(outcome.get("recruited_id", ""))
	if not recruited_id.is_empty() and GameState.characters.has(recruited_id):
		var rspec: Dictionary = GameState.characters[recruited_id]
		var rec_h := HBoxContainer.new()
		rec_h.alignment = BoxContainer.ALIGNMENT_CENTER
		rec_h.add_theme_constant_override("separation", 12)
		vb.add_child(rec_h)

		var tr := TextureRect.new()
		tr.custom_minimum_size = Vector2(84, 78)
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		tr.texture = SpriteFactory.load_texture_safe(String(rspec["profile_path"]))
		rec_h.add_child(tr)

		var r_lbl := Label.new()
		r_lbl.text = "★ BOSS RECRUITED TO YOUR TEAM!\n%s (%s)\nEnemy Tower destroyed while sparing Boss!\nNow selectable in 8 Slots & Blueprint Workshop!" % [
			String(rspec["name"]),
			String(rspec["role"]),
		]
		r_lbl.add_theme_font_size_override("font_size", 14)
		r_lbl.add_theme_color_override("font_color", Color(0.46, 1.0, 0.66))
		rec_h.add_child(r_lbl)
	else:
		var msg_lbl := Label.new()
		msg_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		msg_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		msg_lbl.add_theme_font_size_override("font_size", 14)
		if victory and has_stage_boss:
			msg_lbl.text = "Enemy Tower destroyed, but the Stage Boss fell in battle.\nTip: Replay anytime and use 'AI: Rush Tower & Spare Boss!' to recruit them!"
		elif victory:
			msg_lbl.text = "Seoul %s (%s) is secure!" % [String(district["ko"]), String(district["en"])]
		else:
			msg_lbl.text = "Regroup on the Main Screen, produce 20% Blueprints, and try again!"
		vb.add_child(msg_lbl)

	var btn_h := HBoxContainer.new()
	btn_h.alignment = BoxContainer.ALIGNMENT_CENTER
	btn_h.add_theme_constant_override("separation", 12)
	vb.add_child(btn_h)

	var menu_btn := Button.new()
	menu_btn.text = "🗺 Return to Seoul Main Screen"
	menu_btn.custom_minimum_size = Vector2(220, 42)
	menu_btn.pressed.connect(func() -> void:
		get_tree().change_scene_to_file("res://scenes/main_menu.tscn")
	)
	btn_h.add_child(menu_btn)

	var retry_btn := Button.new()
	retry_btn.text = "🔄 Replay Stage" if not victory else "▶ Next District"
	retry_btn.custom_minimum_size = Vector2(160, 42)
	retry_btn.pressed.connect(func() -> void:
		if victory and stage_num < 25:
			GameState.current_stage_num = stage_num + 1
			GameState.save_game()
		get_tree().reload_current_scene()
	)
	btn_h.add_child(retry_btn)
