class_name FighterUnit
extends Node2D

## 2.5D Belt-Scroll + Tower Defense Fighter Unit
## Uses 18x4 AnimatedSprite2D SpriteFrames from charactors/ and charactors/blueprints/.

signal died(unit: FighterUnit, killer: FighterUnit)
signal hit_tower(is_enemy_tower: bool, damage: int)

enum Tactic {
	FREE_FIGHT = 0,
	RUSH_TOWER_SPARE_BOSS = 1,
}

const BELT_Y_MIN := 418.0
const BELT_Y_MAX := 636.0
const BELT_X_MIN := 140.0
const BELT_X_MAX := 2260.0
const LANE_DEPTH_TOLERANCE := 38.0
const REF_HEIGHT_CM := 170.0
const ATLAS_FOOT_OFFSET_PX := 70.0
const ATLAS_IDLE_HEIGHT_PX := 124.0

var char_id: String = ""
var unit_name: String = ""
var unit_level: int = 1
var height_cm: float = 170.0
var height_ratio: float = 1.0
var visual_scale: float = 0.86
var is_player_team: bool = true
var is_blueprint: bool = false
var is_produced_blueprint: bool = false
var is_boss: bool = false
var is_player_controlled: bool = false
var slot_index: int = -1

var max_hp: int = 200
var hp: int = 200
var atk: int = 25
var def_val: int = 5
var move_speed: float = 160.0
var atk_range: float = 68.0
var atk_interval: float = 0.78
var power: int = 20

var is_alive: bool = true
var facing_dir: String = "right" # "right", "left", "up", "down"
var anim_sprite: AnimatedSprite2D = null
var _atlas_path: String = ""

var _atk_cooldown: float = 0.0
var _anim_lock_timer: float = 0.0
var _stun_timer: float = 0.0
var _pending_strike_timer: float = -1.0
var _pending_target: FighterUnit = null
var _pending_tower_attack: bool = false
var _preferred_y_offset: float = 0.0
var _pulse_time: float = 0.0

# Natural movement & animation polish state
var _velocity: Vector2 = Vector2.ZERO
var _desired_vel: Vector2 = Vector2.ZERO
var _facing_lock_timer: float = 0.0
var _walk_phase: float = 0.0
var _last_step_half: int = 0
var _anim_phase_offset: float = 0.0
var _base_sprite_pos: Vector2 = Vector2.ZERO
var _current_action: String = "idle"
var _step_dust: Array[Dictionary] = []

# Reference injected by Battle controller
var battle_ref: Node = null


func setup(spec: Dictionary, player_side: bool, boss_flag: bool = false, stage_mult: float = 1.0) -> void:
	char_id = String(spec.get("id", ""))
	unit_name = String(spec.get("name", "Fighter"))
	unit_level = maxi(1, int(spec.get("level", 1))) if (player_side and not bool(spec.get("is_blueprint", false))) else 1
	height_cm = clampf(float(spec.get("height_cm", REF_HEIGHT_CM)), 100.0, 230.0)
	height_ratio = height_cm / REF_HEIGHT_CM
	is_player_team = player_side
	is_blueprint = bool(spec.get("is_blueprint", false))
	is_produced_blueprint = bool(spec.get("is_produced_blueprint", false))
	is_boss = boss_flag

	max_hp = maxi(1, int(round(float(spec.get("hp", 200)) * stage_mult)))
	hp = max_hp
	atk = maxi(1, int(round(float(spec.get("atk", 25)) * stage_mult)))
	def_val = maxi(0, int(round(float(spec.get("def", 4)) * stage_mult)))
	move_speed = float(spec.get("speed", 160.0))
	atk_range = float(spec.get("range", 68.0))
	atk_interval = maxf(0.35, float(spec.get("interval", 0.78)))
	power = maxi(6, int(round(float(spec.get("power", 20)) * stage_mult)))

	facing_dir = "right" if is_player_team else "left"
	_preferred_y_offset = randf_range(-26.0, 26.0)
	_anim_phase_offset = randf_range(0.0, TAU)
	_velocity = Vector2.ZERO
	_desired_vel = Vector2.ZERO
	_walk_phase = 0.0
	_last_step_half = 0
	_facing_lock_timer = 0.0
	_step_dust.clear()

	if anim_sprite == null:
		anim_sprite = AnimatedSprite2D.new()
		add_child(anim_sprite)

	_atlas_path = String(spec.get("atlas_path", ""))
	anim_sprite.sprite_frames = SpriteFactory.get_sprite_frames_nonblocking(_atlas_path)
	if SpriteFactory.is_lazy_character_asset(_atlas_path) and not SpriteFactory.has_ready_frames(_atlas_path):
		if not GameState.character_asset_loaded.is_connected(_on_character_asset_loaded):
			GameState.character_asset_loaded.connect(_on_character_asset_loaded)
	var base_scale := 0.86
	if is_boss:
		base_scale = 1.06
	elif is_produced_blueprint:
		base_scale = 0.78
	# Scale character proportionally according to height_cm while anchoring feet (y=150 -> +70px from center) to ground y=0
	visual_scale = base_scale * height_ratio
	_base_sprite_pos = Vector2(0.0, -ATLAS_FOOT_OFFSET_PX * visual_scale + 4.0)
	anim_sprite.scale = Vector2(visual_scale, visual_scale)
	anim_sprite.position = _base_sprite_pos
	anim_sprite.rotation = 0.0
	anim_sprite.speed_scale = 1.0

	if is_produced_blueprint:
		anim_sprite.modulate = Color(0.58, 0.92, 1.0, 0.90)
	elif not is_player_team and not is_boss:
		anim_sprite.modulate = Color(1.0, 0.86, 0.86, 1.0)
	else:
		anim_sprite.modulate = Color.WHITE

	_play_directional_anim("idle")
	queue_redraw()


func _on_character_asset_loaded(loaded_cid: String) -> void:
	if anim_sprite == null or _atlas_path.is_empty():
		return
	if loaded_cid != char_id and ("bp_" + loaded_cid) != char_id:
		return
	if SpriteFactory.has_texture(_atlas_path):
		anim_sprite.sprite_frames = SpriteFactory.get_sprite_frames(_atlas_path)
		_play_directional_anim(_current_action, true)


func _process(delta: float) -> void:
	_pulse_time += delta
	_update_step_dust(delta)
	if not is_alive:
		_velocity = Vector2.ZERO
		_reset_sprite_motion_pose(delta)
		queue_redraw()
		return

	if _atk_cooldown > 0.0:
		_atk_cooldown -= delta
	if _anim_lock_timer > 0.0:
		_anim_lock_timer -= delta
	if _facing_lock_timer > 0.0:
		_facing_lock_timer -= delta

	# Resolve strike hit frame mid-swing
	if _pending_strike_timer >= 0.0:
		_pending_strike_timer -= delta
		if _pending_strike_timer <= 0.0:
			_execute_strike_impact()

	_desired_vel = Vector2.ZERO

	if _stun_timer > 0.0:
		_stun_timer -= delta
		_velocity = _velocity.lerp(Vector2.ZERO, minf(1.0, delta * 16.0))
		_play_directional_anim("stun")
		_update_sprite_motion_pose(delta, 0.0)
		queue_redraw()
		return

	var prev_pos := position
	if is_player_team and not is_blueprint and is_player_controlled and battle_ref != null:
		if bool(battle_ref.normal_auto_move_attack):
			_process_auto_with_manual_override(delta)
		else:
			_process_manual_control(delta)
	else:
		_process_ai_control(delta)

	# Smooth acceleration & deceleration for natural grounded locomotion
	if _anim_lock_timer > 0.0:
		_desired_vel = Vector2.ZERO
	var blend_rate := 14.0 if _desired_vel.length_squared() > 1.0 else 19.0
	_velocity = _velocity.lerp(_desired_vel, minf(1.0, delta * blend_rate))
	if _desired_vel.length_squared() <= 1.0 and _velocity.length_squared() < 36.0:
		_velocity = Vector2.ZERO

	position += _velocity * delta
	position.x = clampf(position.x, BELT_X_MIN, BELT_X_MAX)
	position.y = clampf(position.y, BELT_Y_MIN, BELT_Y_MAX)

	var actual_disp := position - prev_pos
	var actual_speed := actual_disp.length() / maxf(0.0001, delta)
	if _anim_lock_timer <= 0.0:
		if actual_speed > 14.0:
			_play_directional_anim("walk")
		else:
			_play_directional_anim("idle")
	_update_sprite_motion_pose(delta, actual_speed)
	queue_redraw()


func _process_auto_with_manual_override(delta: float) -> void:
	var input_vec: Vector2 = battle_ref.get_player_move_vector()
	var wants_attack: bool = battle_ref.consume_player_attack_pressed()

	if wants_attack and _atk_cooldown <= 0.0:
		_start_manual_attack()
		return

	if input_vec.length_squared() > 0.015:
		if _anim_lock_timer > 0.0:
			return
		var mag := clampf(input_vec.length(), 0.0, 1.0)
		var dir := input_vec.normalized()
		var spd := move_speed * 1.12 * lerpf(0.45, 1.0, mag)
		_desired_vel = Vector2(dir.x * spd, dir.y * spd * 0.76)
		_update_facing_from_vec(_desired_vel, false)
		return

	_process_ai_control(delta)


func _process_manual_control(_delta: float) -> void:
	var input_vec: Vector2 = battle_ref.get_player_move_vector()
	var wants_attack: bool = battle_ref.consume_player_attack_pressed()

	if wants_attack and _atk_cooldown <= 0.0:
		_start_manual_attack()
		return

	if _anim_lock_timer > 0.0:
		return

	if input_vec.length_squared() > 0.015:
		var mag := clampf(input_vec.length(), 0.0, 1.0)
		var dir := input_vec.normalized()
		var spd := move_speed * 1.12 * lerpf(0.45, 1.0, mag)
		# Belt depth moves slightly slower visually for authentic 2.5D perspective
		_desired_vel = Vector2(dir.x * spd, dir.y * spd * 0.76)
		_update_facing_from_vec(_desired_vel, false)


func _start_manual_attack() -> void:
	_atk_cooldown = atk_interval * 0.85
	_anim_lock_timer = 0.34
	_play_directional_anim("attack", true)

	# Find best enemy in front or within melee radius (respecting Spare Boss tactic if active)
	var best_enemy: FighterUnit = null
	var best_dist := 999999.0
	if battle_ref != null:
		var spare_boss := int(battle_ref.ally_tactic) == Tactic.RUSH_TOWER_SPARE_BOSS
		for e in battle_ref.enemy_units:
			var eu := e as FighterUnit
			if eu == null or not eu.is_alive:
				continue
			if spare_boss and eu.is_boss:
				continue
			var dx := eu.position.x - position.x
			var dy := absf(eu.position.y - position.y)
			if dy <= LANE_DEPTH_TOLERANCE + 10.0 and absf(dx) <= atk_range + 22.0:
				# Check rough facing or close proximity
				if (facing_dir == "right" and dx >= -18.0) or (facing_dir == "left" and dx <= 18.0) or absf(dx) <= 44.0:
					var d := absf(dx) + dy
					if d < best_dist:
						best_dist = d
						best_enemy = eu

	if best_enemy != null:
		_pending_target = best_enemy
		_pending_tower_attack = false
		_pending_strike_timer = 0.16
	elif battle_ref != null and absf(battle_ref.ENEMY_TOWER_X - position.x) <= atk_range + 48.0:
		facing_dir = "right"
		_play_directional_anim("attack", true)
		_pending_target = null
		_pending_tower_attack = true
		_pending_strike_timer = 0.16


func _process_ai_control(delta: float) -> void:
	if _anim_lock_timer > 0.0:
		return

	if battle_ref == null:
		return

	var tactic: int = Tactic.FREE_FIGHT
	if is_player_team:
		tactic = int(battle_ref.ally_tactic)

	var opposing_list: Array = battle_ref.enemy_units if is_player_team else battle_ref.ally_units
	var target_tower_x: float = battle_ref.ENEMY_TOWER_X if is_player_team else battle_ref.ALLY_TOWER_X
	var target_tower_y: float = battle_ref.TOWER_Y

	# 1. Pick target unit
	var target: FighterUnit = null
	var best_score := 999999.0
	var boss_to_avoid: FighterUnit = null

	for u in opposing_list:
		var cand := u as FighterUnit
		if cand == null or not cand.is_alive:
			continue
		if is_player_team and cand.is_boss and tactic == Tactic.RUSH_TOWER_SPARE_BOSS:
			boss_to_avoid = cand
			continue
		var dist := position.distance_to(cand.position)
		# Boss patrols its zone rather than chasing all the way to ally base immediately
		if is_boss and cand.position.x < 700.0 and position.x < 900.0:
			continue
		var acquire_radius := 340.0 if (not is_player_team or tactic == Tactic.FREE_FIGHT) else 190.0
		if dist <= acquire_radius and dist < best_score:
			best_score = dist
			target = cand

	# 2. If valid unit target, move into belt lane & attack range (with arrival hysteresis to avoid micro-jitter)
	if target != null:
		var dx := target.position.x - position.x
		var dy := target.position.y - position.y
		var engaged_x := atk_range * (1.06 if _current_action == "idle" else 0.96)
		var engaged_y := LANE_DEPTH_TOLERANCE * (1.08 if _current_action == "idle" else 0.92)
		if absf(dx) <= engaged_x and absf(dy) <= engaged_y:
			facing_dir = "right" if dx >= 0.0 else "left"
			if _atk_cooldown <= 0.0:
				_begin_ai_attack_unit(target)
			return

		var desired_x := target.position.x + (-atk_range * 0.80 if dx >= 0.0 else atk_range * 0.80)
		var desired_y := clampf(target.position.y + _preferred_y_offset * 0.35, BELT_Y_MIN, BELT_Y_MAX)
		_move_toward_point(Vector2(desired_x, desired_y), 1.0, true, 1.0 if dx >= 0.0 else -1.0)
		return

	# 3. Boss patrol behavior when no nearby challengers: smooth gentle guard patrol facing left toward challengers
	if is_boss:
		var home_x := 1760.0 + cos(_pulse_time * 0.55) * 34.0
		var home_y := 525.0 + sin(_pulse_time * 0.75) * 58.0
		var home_pt := Vector2(home_x, home_y)
		if position.distance_to(home_pt) > 14.0:
			_move_toward_point(home_pt, 0.58, true, -1.0)
		else:
			facing_dir = "left"
		return

	# 4. March toward opposing tower (flanking around Boss Y-lane if RUSH_TOWER_SPARE_BOSS!)
	var march_y := clampf(target_tower_y + _preferred_y_offset * 2.2, BELT_Y_MIN, BELT_Y_MAX)
	if boss_to_avoid != null and absf(boss_to_avoid.position.x - position.x) < 280.0:
		# Steer smoothly to opposite half of the belt road to slip past the Boss alive!
		if boss_to_avoid.position.y > 525.0:
			march_y = BELT_Y_MIN + 18.0
		else:
			march_y = BELT_Y_MAX - 18.0
	if absf(target_tower_x - position.x) < 140.0:
		march_y = clampf(march_y, target_tower_y - 75.0, target_tower_y + 75.0)

	var tower_stop_x := target_tower_x - atk_range - 26.0 if is_player_team else target_tower_x + atk_range + 26.0
	if absf(target_tower_x - position.x) <= atk_range + 38.0 and absf(target_tower_y - position.y) <= 95.0:
		facing_dir = "right" if is_player_team else "left"
		if _atk_cooldown <= 0.0:
			_begin_ai_attack_tower()
		return

	_move_toward_point(Vector2(tower_stop_x, march_y), 1.0, true, 1.0 if is_player_team else -1.0)


func _move_toward_point(goal: Vector2, speed_mult: float = 1.0, belt_prefer_horiz: bool = true, combat_face_sign: float = 0.0) -> void:
	var diff := goal - position
	var dist := diff.length()
	if dist <= 6.0:
		_desired_vel = Vector2.ZERO
		return
	var dir := diff / dist
	# Gently ease speed in the final 28px of arrival so stops look grounded instead of abrupt
	var arrival_scale := clampf(dist / 28.0, 0.35, 1.0)
	var spd := move_speed * speed_mult * arrival_scale
	_desired_vel = Vector2(dir.x * spd, dir.y * spd * 0.76)
	if belt_prefer_horiz and combat_face_sign != 0.0 and absf(diff.y) < 115.0:
		# Keep belt-scroll characters facing their opponent during lane alignment instead of awkwardly turning away
		var target_face := "right" if combat_face_sign >= 0.0 else "left"
		if facing_dir != target_face and _facing_lock_timer <= 0.0:
			facing_dir = target_face
			_facing_lock_timer = 0.14
	else:
		_update_facing_from_vec(_desired_vel, belt_prefer_horiz)


func _begin_ai_attack_unit(target: FighterUnit) -> void:
	_atk_cooldown = atk_interval
	_anim_lock_timer = 0.36
	_pending_target = target
	_pending_tower_attack = false
	_pending_strike_timer = 0.17
	_play_directional_anim("attack", true)


func _begin_ai_attack_tower() -> void:
	_atk_cooldown = atk_interval
	_anim_lock_timer = 0.36
	_pending_target = null
	_pending_tower_attack = true
	_pending_strike_timer = 0.17
	_play_directional_anim("attack", true)


func _execute_strike_impact() -> void:
	_pending_strike_timer = -1.0
	if not is_alive:
		return
	if _pending_tower_attack:
		_pending_tower_attack = false
		hit_tower.emit(is_player_team, atk)
		return
	if _pending_target != null and is_instance_valid(_pending_target) and _pending_target.is_alive:
		var dist_x := absf(_pending_target.position.x - position.x)
		var dist_y := absf(_pending_target.position.y - position.y)
		if dist_x <= atk_range + 34.0 and dist_y <= LANE_DEPTH_TOLERANCE + 22.0:
			var apply_stun := (not is_blueprint) and randf() < 0.14
			_pending_target.take_damage(atk, self, apply_stun)
	_pending_target = null


func take_damage(raw_dmg: int, attacker: FighterUnit = null, cause_stun: bool = false) -> void:
	if not is_alive:
		return
	var final_dmg := maxi(2, raw_dmg - int(round(float(def_val) * 0.55)))
	hp = maxi(0, hp - final_dmg)
	if battle_ref != null:
		var col := Color(1.0, 0.92, 0.35) if is_boss else (Color(1.0, 0.42, 0.42) if is_player_team else Color(1.0, 0.96, 0.92))
		var head_y := 4.0 - ATLAS_IDLE_HEIGHT_PX * visual_scale - 10.0
		battle_ref.spawn_floating_text(position + Vector2(0, head_y), "-%d" % final_dmg, col)

	if hp <= 0:
		is_alive = false
		_pending_strike_timer = -1.0
		_play_directional_anim("death", true)
		died.emit(self, attacker)
		var tw := create_tween()
		tw.tween_interval(1.15)
		tw.tween_property(self, "modulate:a", 0.0, 0.45)
		tw.tween_callback(queue_free)
		return

	if cause_stun and not is_boss:
		_stun_timer = 0.65
		_play_directional_anim("stun", true)
	elif _anim_lock_timer <= 0.05:
		_anim_lock_timer = 0.20
		_play_directional_anim("hit", true)


func _update_facing_from_vec(v: Vector2, belt_prefer_horiz: bool = false) -> void:
	if v.length_squared() < 16.0:
		return
	var desired_dir := facing_dir
	var ax := absf(v.x)
	var ay := absf(v.y)
	# Belt-scroll priority + deadband hysteresis so diagonal/lane movement never flickers between walk_right and walk_up/down
	var vert_ratio := 1.85 if belt_prefer_horiz else 1.45
	var horiz_ratio := 0.50 if belt_prefer_horiz else 0.75
	if facing_dir == "right" or facing_dir == "left":
		if ay > ax * vert_ratio and ay > 18.0:
			desired_dir = "down" if v.y >= 0.0 else "up"
		elif ax > 10.0:
			desired_dir = "right" if v.x >= 0.0 else "left"
	else:
		if ax >= ay * horiz_ratio and ax > 14.0:
			desired_dir = "right" if v.x >= 0.0 else "left"
		elif ay > 10.0:
			desired_dir = "down" if v.y >= 0.0 else "up"

	if desired_dir != facing_dir and _facing_lock_timer <= 0.0:
		facing_dir = desired_dir
		_facing_lock_timer = 0.12


func _play_directional_anim(action: String, force_restart: bool = false) -> void:
	if anim_sprite == null or anim_sprite.sprite_frames == null:
		return
	var suffix := "right"
	var flip := false
	match facing_dir:
		"left":
			suffix = "right"
			flip = true
		"right":
			suffix = "right"
			flip = false
		"up":
			suffix = "up"
			flip = false
		"down":
			suffix = "down"
			flip = false

	var anim_name := action + "_" + suffix
	if not anim_sprite.sprite_frames.has_animation(anim_name):
		anim_name = "idle_right"
	anim_sprite.flip_h = flip

	var same_action := (_current_action == action) and not force_restart
	_current_action = action

	if force_restart or anim_sprite.animation != anim_name or not anim_sprite.is_playing():
		var prev_frame := anim_sprite.frame
		var prev_prog := anim_sprite.frame_progress
		anim_sprite.play(anim_name)
		# Preserve stride/breath phase when only turning direction within walk/idle!
		if same_action and (action == "walk" or action == "idle"):
			var fcnt := anim_sprite.sprite_frames.get_frame_count(anim_name)
			if fcnt > 0:
				anim_sprite.set_frame_and_progress(prev_frame % fcnt, prev_prog)


func _update_sprite_motion_pose(delta: float, actual_speed: float) -> void:
	if anim_sprite == null:
		return

	if _current_action == "walk" and actual_speed > 12.0:
		# Sync walk cycle FPS to real ground speed & character stride length (tall units stride slightly slower)
		var stride_ref := 155.0 * sqrt(clampf(height_ratio, 0.72, 1.35))
		var target_fps_scale := clampf(actual_speed / stride_ref, 0.62, 1.42)
		anim_sprite.speed_scale = lerpf(anim_sprite.speed_scale, target_fps_scale, minf(1.0, delta * 12.0))

		# Advance grounded stride phase by actual distance moved
		var stride_len := 36.0 * clampf(height_ratio, 0.72, 1.35)
		_walk_phase += (actual_speed * delta) / stride_len * PI
		var step_half := int(floor(_walk_phase / PI))
		if step_half != _last_step_half:
			_last_step_half = step_half
			_spawn_step_dust()

		# Subtle stride vertical lift (sprite atlases now include native passing bounce, so keep runtime bob gentle)
		var bob := -absf(sin(_walk_phase)) * 1.6 * visual_scale
		var stride_wave := cos(_walk_phase * 2.0)
		var sx := visual_scale * (1.0 + stride_wave * 0.018)
		var sy := visual_scale * (1.0 - stride_wave * 0.018)
		# Keep feet anchored to ground even as sy subtly breathes
		var foot_comp := ATLAS_FOOT_OFFSET_PX * (visual_scale - sy)
		var target_pos := _base_sprite_pos + Vector2(0.0, bob + foot_comp)
		var target_rot := clampf(_velocity.x / 230.0, -1.0, 1.0) * 0.052

		anim_sprite.position = anim_sprite.position.lerp(target_pos, minf(1.0, delta * 20.0))
		anim_sprite.scale = anim_sprite.scale.lerp(Vector2(sx, sy), minf(1.0, delta * 20.0))
		anim_sprite.rotation = lerpf(anim_sprite.rotation, target_rot, minf(1.0, delta * 14.0))
	elif _current_action == "idle":
		anim_sprite.speed_scale = lerpf(anim_sprite.speed_scale, 1.0, minf(1.0, delta * 10.0))
		# Desynchronized subtle idle breathing anchored at feet
		var breath := sin(_pulse_time * 2.5 + _anim_phase_offset)
		var sx := visual_scale * (1.0 - breath * 0.012)
		var sy := visual_scale * (1.0 + breath * 0.015)
		var foot_comp := ATLAS_FOOT_OFFSET_PX * (visual_scale - sy)
		anim_sprite.position = anim_sprite.position.lerp(_base_sprite_pos + Vector2(0.0, foot_comp), minf(1.0, delta * 12.0))
		anim_sprite.scale = anim_sprite.scale.lerp(Vector2(sx, sy), minf(1.0, delta * 12.0))
		anim_sprite.rotation = lerpf(anim_sprite.rotation, 0.0, minf(1.0, delta * 12.0))
	else:
		# Attack / hit / stun: neutral upright scale and exact animation speed
		anim_sprite.speed_scale = 1.0
		anim_sprite.position = anim_sprite.position.lerp(_base_sprite_pos, minf(1.0, delta * 18.0))
		anim_sprite.scale = anim_sprite.scale.lerp(Vector2(visual_scale, visual_scale), minf(1.0, delta * 18.0))
		anim_sprite.rotation = lerpf(anim_sprite.rotation, 0.0, minf(1.0, delta * 18.0))


func _reset_sprite_motion_pose(delta: float) -> void:
	if anim_sprite == null:
		return
	anim_sprite.speed_scale = 1.0
	anim_sprite.position = anim_sprite.position.lerp(_base_sprite_pos, minf(1.0, delta * 12.0))
	anim_sprite.scale = anim_sprite.scale.lerp(Vector2(visual_scale, visual_scale), minf(1.0, delta * 12.0))
	anim_sprite.rotation = lerpf(anim_sprite.rotation, 0.0, minf(1.0, delta * 12.0))


func _spawn_step_dust() -> void:
	var back_dir := -1.0 if facing_dir == "right" else (1.0 if facing_dir == "left" else 0.0)
	_step_dust.append({
		"pos": Vector2(back_dir * randf_range(4.0, 10.0) * visual_scale, randf_range(-2.0, 2.0)),
		"vel": Vector2(back_dir * randf_range(12.0, 22.0), randf_range(-10.0, -4.0)),
		"r": randf_range(3.2, 5.2) * clampf(height_ratio, 0.72, 1.25),
		"age": 0.0,
		"life": 0.26,
	})
	if _step_dust.size() > 4:
		_step_dust.pop_front()


func _update_step_dust(delta: float) -> void:
	for i in range(_step_dust.size() - 1, -1, -1):
		var p: Dictionary = _step_dust[i]
		p["age"] = float(p["age"]) + delta
		if float(p["age"]) >= float(p["life"]):
			_step_dust.remove_at(i)
		else:
			p["pos"] = Vector2(p["pos"]) + Vector2(p["vel"]) * delta
			_step_dust[i] = p


func _draw() -> void:
	# Subtle fading footstep dust puffs behind feet during movement
	for p in _step_dust:
		var t := clampf(float(p["age"]) / maxf(0.01, float(p["life"])), 0.0, 1.0)
		var alpha := (1.0 - t) * 0.34
		var rad := float(p["r"]) * (0.75 + t * 0.85)
		draw_circle(Vector2(p["pos"]), rad, Color(0.86, 0.84, 0.78, alpha))

	# Ground contact shadow ellipse scaled subtly by character height ratio & stride lift
	var r_scale := clampf(height_ratio, 0.65, 1.30)
	var shadow_stride := 1.0 - (absf(sin(_walk_phase)) * 0.09 if (_current_action == "walk" and is_alive) else 0.0)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2(shadow_stride, 0.45 * shadow_stride))
	draw_circle(Vector2.ZERO, (28.0 if not is_boss else 36.0) * r_scale, Color(0.0, 0.0, 0.0, 0.30))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2(1.0, 0.45))

	if is_alive:
		if is_player_controlled:
			var pulse := (33.0 + sin(_pulse_time * 6.0) * 3.0) * r_scale
			draw_arc(Vector2.ZERO, pulse, 0.0, TAU, 32, Color(0.20, 1.0, 0.48, 0.95), 4.0)
		elif is_boss:
			var bpulse := (40.0 + sin(_pulse_time * 4.5) * 3.5) * r_scale
			draw_arc(Vector2.ZERO, bpulse, 0.0, TAU, 36, Color(1.0, 0.80, 0.16, 0.95), 4.5)
		elif is_blueprint and is_player_team:
			draw_arc(Vector2.ZERO, 26.0 * r_scale, 0.0, TAU, 24, Color(0.28, 0.88, 1.0, 0.65), 2.5)

	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	if not is_alive:
		return

	# Overhead HP bar & badge positioned dynamically above scaled character height
	var bar_w := 64.0 if not is_boss else 96.0
	var bar_h := 7.0 if not is_boss else 10.0
	var bar_y := 4.0 - ATLAS_IDLE_HEIGHT_PX * visual_scale - (20.0 if is_boss else 14.0)
	var rect_bg := Rect2(-bar_w * 0.5, bar_y, bar_w, bar_h)
	draw_rect(rect_bg, Color(0.10, 0.10, 0.12, 0.85), true)
	var ratio := clampf(float(hp) / float(maxi(1, max_hp)), 0.0, 1.0)
	var fill_col := Color(0.24, 0.90, 0.46) if is_player_team else Color(0.95, 0.30, 0.32)
	if is_boss:
		fill_col = Color(1.0, 0.78, 0.18)
	elif is_produced_blueprint and is_player_team:
		fill_col = Color(0.32, 0.88, 1.0)
	draw_rect(Rect2(-bar_w * 0.5 + 1.0, bar_y + 1.0, (bar_w - 2.0) * ratio, bar_h - 2.0), fill_col, true)

	var fnt: Font = ThemeDB.get_default_theme().default_font
	if fnt != null:
		if is_boss:
			var btxt := "★ BOSS: %s (SPARE!)" % unit_name
			draw_string(fnt, Vector2(-bar_w * 0.65, bar_y - 6.0), btxt, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(1.0, 0.88, 0.25))
		elif is_player_controlled:
			var auto_tag := " [AUTO]" if (not is_blueprint and battle_ref != null and bool(battle_ref.normal_auto_move_attack)) else ""
			var ltxt := ("★ Lv.%d LEADER%s" % [unit_level, auto_tag]) if not is_blueprint else "★ LEADER"
			draw_string(fnt, Vector2(-float(ltxt.length()) * 3.1, bar_y - 5.0), ltxt, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0.32, 1.0, 0.56))
		elif is_player_team and not is_blueprint and unit_level > 1:
			var lvl_txt := "Lv.%d" % unit_level
			draw_string(fnt, Vector2(-15.0, bar_y - 5.0), lvl_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(1.0, 0.90, 0.45))
