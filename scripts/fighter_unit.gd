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

var char_id: String = ""
var unit_name: String = ""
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

var _atk_cooldown: float = 0.0
var _anim_lock_timer: float = 0.0
var _stun_timer: float = 0.0
var _pending_strike_timer: float = -1.0
var _pending_target: FighterUnit = null
var _pending_tower_attack: bool = false
var _preferred_y_offset: float = 0.0
var _pulse_time: float = 0.0

# Reference injected by Battle controller
var battle_ref: Node = null


func setup(spec: Dictionary, player_side: bool, boss_flag: bool = false, stage_mult: float = 1.0) -> void:
	char_id = String(spec.get("id", ""))
	unit_name = String(spec.get("name", "Fighter"))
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

	if anim_sprite == null:
		anim_sprite = AnimatedSprite2D.new()
		add_child(anim_sprite)

	var atlas_path := String(spec.get("atlas_path", ""))
	anim_sprite.sprite_frames = SpriteFactory.get_sprite_frames(atlas_path)
	# Anchor feet near (0, 0) so y_sort_enabled sorts accurately by ground contact
	anim_sprite.position = Vector2(0, -56)
	var base_scale := 0.86
	if is_boss:
		base_scale = 1.06
	elif is_produced_blueprint:
		base_scale = 0.78
	anim_sprite.scale = Vector2(base_scale, base_scale)

	if is_produced_blueprint:
		anim_sprite.modulate = Color(0.58, 0.92, 1.0, 0.90)
	elif not is_player_team and not is_boss:
		anim_sprite.modulate = Color(1.0, 0.86, 0.86, 1.0)
	else:
		anim_sprite.modulate = Color.WHITE

	_play_directional_anim("idle")
	queue_redraw()


func _process(delta: float) -> void:
	_pulse_time += delta
	if not is_alive:
		queue_redraw()
		return

	if _atk_cooldown > 0.0:
		_atk_cooldown -= delta
	if _anim_lock_timer > 0.0:
		_anim_lock_timer -= delta

	# Resolve strike hit frame mid-swing
	if _pending_strike_timer >= 0.0:
		_pending_strike_timer -= delta
		if _pending_strike_timer <= 0.0:
			_execute_strike_impact()

	if _stun_timer > 0.0:
		_stun_timer -= delta
		_play_directional_anim("stun")
		queue_redraw()
		return

	if is_player_controlled and battle_ref != null and bool(battle_ref.manual_control_enabled):
		_process_manual_control(delta)
	else:
		_process_ai_control(delta)

	position.x = clampf(position.x, BELT_X_MIN, BELT_X_MAX)
	position.y = clampf(position.y, BELT_Y_MIN, BELT_Y_MAX)
	queue_redraw()


func _process_manual_control(delta: float) -> void:
	var input_vec: Vector2 = battle_ref.get_player_move_vector()
	var wants_attack: bool = battle_ref.consume_player_attack_pressed()

	if wants_attack and _atk_cooldown <= 0.0:
		_start_manual_attack()
		return

	if _anim_lock_timer > 0.0:
		return

	if input_vec.length_squared() > 0.02:
		var vel := input_vec.normalized() * move_speed * 1.12
		# Belt depth moves slightly slower visually for authentic 2.5D perspective
		position.x += vel.x * delta
		position.y += vel.y * 0.78 * delta
		_update_facing_from_vec(vel)
		_play_directional_anim("walk")
	else:
		_play_directional_anim("idle")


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

	# 2. If valid unit target, move into belt lane & attack range
	if target != null:
		var dx := target.position.x - position.x
		var dy := target.position.y - position.y
		if absf(dx) <= atk_range and absf(dy) <= LANE_DEPTH_TOLERANCE:
			facing_dir = "right" if dx >= 0.0 else "left"
			if _atk_cooldown <= 0.0:
				_begin_ai_attack_unit(target)
			else:
				_play_directional_anim("idle")
			return

		var desired_x := target.position.x + (-atk_range * 0.8 if dx > 0.0 else atk_range * 0.8)
		var desired_y := clampf(target.position.y + _preferred_y_offset * 0.35, BELT_Y_MIN, BELT_Y_MAX)
		_move_toward_point(Vector2(desired_x, desired_y), delta)
		return

	# 3. Boss patrol behavior when no nearby challengers: guard mid-right district avenue
	if is_boss:
		var home_x := 1760.0
		var home_y := 525.0 + sin(_pulse_time * 0.8) * 65.0
		var home_pt := Vector2(home_x, home_y)
		if position.distance_to(home_pt) > 18.0:
			_move_toward_point(home_pt, delta * 0.75)
		else:
			facing_dir = "left"
			_play_directional_anim("idle")
		return

	# 4. March toward opposing tower (flanking around Boss Y-lane if RUSH_TOWER_SPARE_BOSS!)
	var march_y := clampf(target_tower_y + _preferred_y_offset * 2.2, BELT_Y_MIN, BELT_Y_MAX)
	if boss_to_avoid != null and absf(boss_to_avoid.position.x - position.x) < 280.0:
		# Steer smoothly to opposite half of the belt road to slip past the Boss alive!
		if boss_to_avoid.position.y > 525.0:
			march_y = BELT_Y_MIN + 18.0
		else:
			march_y = BELT_Y_MAX - 18.0

	var tower_stop_x := target_tower_x - atk_range - 26.0 if is_player_team else target_tower_x + atk_range + 26.0
	if absf(target_tower_x - position.x) <= atk_range + 38.0 and absf(target_tower_y - position.y) <= 95.0:
		facing_dir = "right" if is_player_team else "left"
		if _atk_cooldown <= 0.0:
			_begin_ai_attack_tower()
		else:
			_play_directional_anim("idle")
		return

	_move_toward_point(Vector2(tower_stop_x, march_y), delta)


func _move_toward_point(goal: Vector2, delta: float) -> void:
	var diff := goal - position
	if diff.length() <= 4.0:
		_play_directional_anim("idle")
		return
	var dir := diff.normalized()
	position.x += dir.x * move_speed * delta
	position.y += dir.y * move_speed * 0.78 * delta
	_update_facing_from_vec(dir)
	_play_directional_anim("walk")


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
		battle_ref.spawn_floating_text(position + Vector2(0, -108), "-%d" % final_dmg, col)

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


func _update_facing_from_vec(v: Vector2) -> void:
	if absf(v.x) >= absf(v.y) * 0.65:
		facing_dir = "right" if v.x >= 0.0 else "left"
	else:
		facing_dir = "down" if v.y >= 0.0 else "up"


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
	if force_restart or anim_sprite.animation != anim_name or not anim_sprite.is_playing():
		anim_sprite.play(anim_name)


func _draw() -> void:
	# Ground contact shadow ellipse
	draw_set_transform(Vector2.ZERO, 0.0, Vector2(1.0, 0.45))
	draw_circle(Vector2.ZERO, 28.0 if not is_boss else 36.0, Color(0.0, 0.0, 0.0, 0.30))

	if is_alive:
		if is_player_controlled:
			var pulse := 33.0 + sin(_pulse_time * 6.0) * 3.0
			draw_arc(Vector2.ZERO, pulse, 0.0, TAU, 32, Color(0.20, 1.0, 0.48, 0.95), 4.0)
		elif is_boss:
			var bpulse := 40.0 + sin(_pulse_time * 4.5) * 3.5
			draw_arc(Vector2.ZERO, bpulse, 0.0, TAU, 36, Color(1.0, 0.80, 0.16, 0.95), 4.5)
		elif is_blueprint and is_player_team:
			draw_arc(Vector2.ZERO, 26.0, 0.0, TAU, 24, Color(0.28, 0.88, 1.0, 0.65), 2.5)

	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	if not is_alive:
		return

	# Overhead HP bar & badge
	var bar_w := 64.0 if not is_boss else 96.0
	var bar_h := 7.0 if not is_boss else 10.0
	var bar_y := -116.0 if not is_boss else -134.0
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
			draw_string(fnt, Vector2(-28.0, bar_y - 5.0), "★ LEADER", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0.32, 1.0, 0.56))
