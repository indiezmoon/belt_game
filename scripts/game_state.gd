extends Node

## Global Autoload Singleton (GameState)
## Manages:
## - 18 Normal Characters (from charactors/01_..18_*)
## - 10 Base Animal Blueprint Characters (from charactors/blueprints/*)
## - Player-Produced Blueprint Characters (20% stats of original normal character!)
## - 8 Character Select Slots (player can choose up to 8 characters)
## - 25 Seoul District Stages & random Boss NPC assignment of non-selected normal characters
## - Boss capture: destroying enemy tower without killing the stage boss recruits them to player's team!

signal state_changed
signal layout_changed(is_portrait: bool)

const SAVE_PATH := "user://seoul_belt_td_save_v1.json"
const MAX_SLOTS := 8
const BLUEPRINT_STAT_RATIO := 0.20
const REF_HEIGHT_CM := 170.0
const MAX_CHAR_LEVEL := 30
const BASE_UPGRADE_XP_COST := 100
const UPGRADE_XP_STEP := 60

# Official P001..P180 + extra/ playable normal specs are loaded from PCharacterCatalog.SPECS
const NORMAL_SPECS := []

const LEGACY_ID_MIGRATION := {
	"norm_01": "p145",
	"norm_02": "p146",
	"norm_03": "p147",
	"norm_04": "p148",
	"norm_05": "p149",
	"norm_06": "p150",
	"norm_07": "p151",
	"norm_08": "p152",
	"norm_09": "p153",
	"norm_10": "p154",
	"norm_11": "p155",
	"norm_12": "p156",
	"norm_13": "p157",
	"norm_14": "p158",
	"norm_15": "p159",
	"norm_16": "p160",
	"norm_17": "p161",
	"norm_18": "p162",
	"norm_19": "ext_19",
	"norm_20": "ext_20",
	"norm_21": "ext_21",
	"norm_22": "p112",
	"norm_23": "ext_23",
	"norm_24": "ext_24",
	"norm_25": "ext_25",
	"norm_26": "ext_26",
	"norm_27": "ext_27",
	"norm_28": "ext_28",
	"norm_29": "ext_29",
	"norm_30": "ext_30",
	"norm_32": "ext_32",
	"norm_33": "ext_33",
	"norm_34": "ext_34",
	"norm_35": "ext_35",
	"norm_36": "ext_36",
}

# Base 10 Animal Blueprint Characters in charactors/blueprints/
const BASE_BLUEPRINT_SPECS := [
	{"id": "bp_토끼", "folder": "토끼", "name": "토끼 (Rabbit)", "role": "Fast Scout", "hp": 115, "atk": 16, "def": 2, "speed": 205.0, "range": 56.0, "interval": 0.62, "cost": 15, "cooldown": 2.2},
	{"id": "bp_여우", "folder": "여우", "name": "여우 (Fox)", "role": "Agile Flanker", "hp": 145, "atk": 22, "def": 3, "speed": 192.0, "range": 60.0, "interval": 0.68, "cost": 20, "cooldown": 2.8},
	{"id": "bp_올빼미", "folder": "올빼미", "name": "올빼미 (Owl)", "role": "Wing Striker", "hp": 135, "atk": 25, "def": 3, "speed": 184.0, "range": 74.0, "interval": 0.72, "cost": 22, "cooldown": 3.0},
	{"id": "bp_레서판다", "folder": "레서판다", "name": "레서판다 (Red Panda)", "role": "Brawler Cub", "hp": 165, "atk": 24, "def": 4, "speed": 172.0, "range": 60.0, "interval": 0.74, "cost": 24, "cooldown": 3.2},
	{"id": "bp_사슴", "folder": "사슴", "name": "사슴 (Deer)", "role": "Antler Charger", "hp": 195, "atk": 27, "def": 5, "speed": 186.0, "range": 68.0, "interval": 0.76, "cost": 28, "cooldown": 3.6},
	{"id": "bp_오소리", "folder": "오소리", "name": "오소리 (Badger)", "role": "Tough Bruiser", "hp": 240, "atk": 26, "def": 8, "speed": 152.0, "range": 60.0, "interval": 0.80, "cost": 30, "cooldown": 4.0},
	{"id": "bp_치타", "folder": "치타", "name": "치타 (Cheetah)", "role": "Blitz Runner", "hp": 175, "atk": 34, "def": 4, "speed": 228.0, "range": 64.0, "interval": 0.60, "cost": 34, "cooldown": 4.2},
	{"id": "bp_늑대", "folder": "늑대", "name": "늑대 (Wolf)", "role": "Pack Hunter", "hp": 225, "atk": 35, "def": 6, "speed": 182.0, "range": 66.0, "interval": 0.70, "cost": 36, "cooldown": 4.5},
	{"id": "bp_곰", "folder": "곰", "name": "곰 (Bear)", "role": "Heavy Tank", "hp": 360, "atk": 38, "def": 11, "speed": 136.0, "range": 70.0, "interval": 0.92, "cost": 46, "cooldown": 5.8},
	{"id": "bp_호랑이", "folder": "호랑이", "name": "호랑이 (Tiger)", "role": "Apex Predator", "hp": 320, "atk": 46, "def": 9, "speed": 176.0, "range": 72.0, "interval": 0.74, "cost": 50, "cooldown": 6.2},
]

# All 25 Districts of Seoul (25 Stages)
const SEOUL_DISTRICTS := [
	{"stage": 1, "slug": "jongno", "ko": "종로구", "en": "Jongno-gu", "landmark": "광화문 · 경복궁"},
	{"stage": 2, "slug": "jung", "ko": "중구", "en": "Jung-gu", "landmark": "남산서울타워 · 명동"},
	{"stage": 3, "slug": "yongsan", "ko": "용산구", "en": "Yongsan-gu", "landmark": "한강철교 · 이태원언덕"},
	{"stage": 4, "slug": "seongdong", "ko": "성동구", "en": "Seongdong-gu", "landmark": "성수 붉은벽돌 · 서울숲"},
	{"stage": 5, "slug": "gwangjin", "ko": "광진구", "en": "Gwangjin-gu", "landmark": "어린이대공원 · 건대호수"},
	{"stage": 6, "slug": "dongdaemun", "ko": "동대문구", "en": "Dongdaemun-gu", "landmark": "DDP · 흥인지문"},
	{"stage": 7, "slug": "jungnang", "ko": "중랑구", "en": "Jungnang-gu", "landmark": "용마폭포 · 장미터널"},
	{"stage": 8, "slug": "seongbuk", "ko": "성북구", "en": "Seongbuk-gu", "landmark": "한양도성 · 성북동한옥"},
	{"stage": 9, "slug": "gangbuk", "ko": "강북구", "en": "Gangbuk-gu", "landmark": "북한산 백운대 · 우이천"},
	{"stage": 10, "slug": "dobong", "ko": "도봉구", "en": "Dobong-gu", "landmark": "도봉산 자운봉 암봉"},
	{"stage": 11, "slug": "nowon", "ko": "노원구", "en": "Nowon-gu", "landmark": "경춘선숲길 · 불암산"},
	{"stage": 12, "slug": "eunpyeong", "ko": "은평구", "en": "Eunpyeong-gu", "landmark": "은평한옥마을 · 북한산"},
	{"stage": 13, "slug": "seodaemun", "ko": "서대문구", "en": "Seodaemun-gu", "landmark": "독립문 · 안산자락길"},
	{"stage": 14, "slug": "mapo", "ko": "마포구", "en": "Mapo-gu", "landmark": "홍대거리 · 월드컵경기장"},
	{"stage": 15, "slug": "yangcheon", "ko": "양천구", "en": "Yangcheon-gu", "landmark": "목동 방송타워 · 파리공원"},
	{"stage": 16, "slug": "gangseo", "ko": "강서구", "en": "Gangseo-gu", "landmark": "김포공항 · 서울식물원"},
	{"stage": 17, "slug": "guro", "ko": "구로구", "en": "Guro-gu", "landmark": "G밸리 타워 · 고척스카이돔"},
	{"stage": 18, "slug": "geumcheon", "ko": "금천구", "en": "Geumcheon-gu", "landmark": "가산디지털단지 · 호암산"},
	{"stage": 19, "slug": "yeongdeungpo", "ko": "영등포구", "en": "Yeongdeungpo-gu", "landmark": "여의도 63빌딩 · 국회의사당"},
	{"stage": 20, "slug": "dongjak", "ko": "동작구", "en": "Dongjak-gu", "landmark": "동작대교 · 노량진수산시장"},
	{"stage": 21, "slug": "gwanak", "ko": "관악구", "en": "Gwanak-gu", "landmark": "관악산 · 서울대 정문"},
	{"stage": 22, "slug": "seocho", "ko": "서초구", "en": "Seocho-gu", "landmark": "반포무지개분수 · 예술의전당"},
	{"stage": 23, "slug": "gangnam", "ko": "강남구", "en": "Gangnam-gu", "landmark": "테헤란로 마천루 · 코엑스"},
	{"stage": 24, "slug": "songpa", "ko": "송파구", "en": "Songpa-gu", "landmark": "롯데월드타워 · 석촌호수"},
	{"stage": 25, "slug": "gangdong", "ko": "강동구", "en": "Gangdong-gu", "landmark": "암사동 선사유적 · 고덕대교"},
]

# Combined list of all normal specs (original 18 + unzipped P001..P180)
var all_normal_specs: Array = []
# Catalog of all definitions keyed by id
var characters: Dictionary = {}
# Array of size 8 ("" for empty slot, or character id)
var selected_slots: Array[String] = []
# Whether initial draft is still open (allowing picking any initial normal chars while non-selected become Seoul bosses)
var draft_open: bool = true
# Normal character IDs currently belonging to player's team (selected initially + captured bosses)
var owned_normals: Array[String] = []
# Normal character IDs for which the player has produced a 20%-stat Blueprint character
var produced_blueprints: Array[String] = []
# Map stage_num (int 1..25) -> normal_char_id (String) for assigned Boss NPCs
var stage_boss_map: Dictionary = {}
# Map stage_num (int 1..25) -> {"cleared": bool, "boss_recruited": bool}
var stage_progress: Dictionary = {}
# Currently chosen stage (1..25) before battle starts
var current_stage_num: int = 1
# Player XP earned from winning battles (used to level up normal characters)
var player_xp: int = 0
# Map normal_char_id (String) -> level (int, 1..MAX_CHAR_LEVEL)
var character_levels: Dictionary = {}
# Optional one-shot tab index when returning to MainMenu (e.g. jump straight to Level-Up tab)
var pending_menu_tab: int = -1
# Option: enable automatic movement and attacking for normal (hero) characters
var normal_auto_move_attack: bool = false
var ui_font: Font = null
var is_portrait: bool = false
var _last_win_size := Vector2i.ZERO


func _ready() -> void:
	_setup_korean_font()
	_build_base_catalog()
	if not load_game():
		start_new_draft_default()
	apply_responsive_viewport(true)


func _process(_delta: float) -> void:
	var win := DisplayServer.window_get_size()
	if win != _last_win_size and win.x > 0 and win.y > 0:
		apply_responsive_viewport(false)


func apply_responsive_viewport(force_emit: bool = false) -> void:
	var win := DisplayServer.window_get_size()
	if win.x <= 0 or win.y <= 0:
		return
	_last_win_size = win
	var new_portrait := win.y > win.x
	var target_scale := Vector2i(540, 960) if new_portrait else Vector2i(960, 540)
	var root_win := get_tree().root
	if root_win != null and root_win.content_scale_size != target_scale:
		root_win.content_scale_size = target_scale
	if force_emit or new_portrait != is_portrait:
		is_portrait = new_portrait
		layout_changed.emit(is_portrait)


func toggle_fullscreen() -> void:
	var mode := DisplayServer.window_get_mode()
	if mode == DisplayServer.WINDOW_MODE_FULLSCREEN or mode == DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	else:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)


func set_normal_auto_move_attack(enabled: bool) -> void:
	if normal_auto_move_attack == enabled:
		return
	normal_auto_move_attack = enabled
	save_game()
	state_changed.emit()


func toggle_normal_auto_move_attack() -> bool:
	normal_auto_move_attack = not normal_auto_move_attack
	save_game()
	state_changed.emit()
	return normal_auto_move_attack


func _setup_korean_font() -> void:
	var font_res_path := "res://assets/fonts/korean_font.ttc"
	if ResourceLoader.exists(font_res_path):
		ui_font = load(font_res_path) as Font
	if ui_font == null:
		var candidates := [
			ProjectSettings.globalize_path(font_res_path),
			"/system/fonts/NotoSansCJK-Regular.ttc",
			"/system/fonts/SECRegular.ttf",
		]
		for p in candidates:
			if FileAccess.file_exists(p):
				var ff := FontFile.new()
				if ff.load_dynamic_font(p) == OK:
					ui_font = ff
					break
	if ui_font != null:
		ThemeDB.fallback_font = ui_font
		var def_theme := ThemeDB.get_default_theme()
		if def_theme != null:
			var old_def := def_theme.default_font
			if old_def != null and old_def != ui_font and old_def is FontFile:
				var old_ff := old_def as FontFile
				if not old_ff.fallbacks.has(ui_font):
					old_ff.fallbacks.append(ui_font)
			def_theme.default_font = ui_font

		var bold_var := FontVariation.new()
		bold_var.base_font = ui_font
		bold_var.variation_embolden = 0.45

		var app_theme := Theme.new()
		app_theme.default_font = ui_font
		for ctrl_type in ["Label", "Button", "CheckBox", "LineEdit", "ProgressBar", "RichTextLabel"]:
			app_theme.set_font("font", ctrl_type, ui_font)
		app_theme.set_font("normal_font", "RichTextLabel", ui_font)
		app_theme.set_font("bold_font", "RichTextLabel", bold_var)
		app_theme.set_font("italics_font", "RichTextLabel", ui_font)
		app_theme.set_font("bold_italics_font", "RichTextLabel", bold_var)
		app_theme.set_font("mono_font", "RichTextLabel", ui_font)
		if get_tree() != null and get_tree().root != null:
			get_tree().root.theme = app_theme


func _compute_power(hp: int, atk: int, def_val: int) -> int:
	return maxi(8, int(round(hp * 0.08 + atk * 1.15 + def_val * 1.2)))


func get_total_normal_count() -> int:
	return all_normal_specs.size()


func _build_base_catalog() -> void:
	characters.clear()
	all_normal_specs.clear()
	all_normal_specs.append_array(NORMAL_SPECS)
	all_normal_specs.append_array(PCharacterCatalog.SPECS)

	for spec in all_normal_specs:
		var cid: String = spec["id"]
		var folder: String = spec["folder"]
		var base_dir := "res://charactors/" + folder
		var b_hp := int(spec["hp"])
		var b_atk := int(spec["atk"])
		var b_def := int(spec["def"])
		var b_spd := float(spec["speed"])
		var b_int := float(spec["interval"])
		var pwr := _compute_power(b_hp, b_atk, b_def)
		characters[cid] = {
			"id": cid,
			"name": spec["name"],
			"role": spec["role"],
			"height_cm": float(spec.get("height_cm", REF_HEIGHT_CM)),
			"weight_kg": float(spec.get("weight_kg", 65.0)),
			"is_blueprint": false,
			"is_produced_blueprint": false,
			"source_normal_id": "",
			"folder": folder,
			"profile_path": base_dir + "/profile.png",
			"atlas_path": base_dir + "/atlas.png",
			"level": 1,
			"base_hp": b_hp,
			"base_atk": b_atk,
			"base_def": b_def,
			"base_speed": b_spd,
			"base_interval": b_int,
			"hp": b_hp,
			"atk": b_atk,
			"def": b_def,
			"speed": b_spd,
			"range": float(spec["range"]),
			"interval": b_int,
			"cost": 0,
			"cooldown": 0.0,
			"power": pwr,
		}

	for spec in BASE_BLUEPRINT_SPECS:
		var cid: String = spec["id"]
		var folder: String = spec["folder"]
		var base_dir := "res://charactors/blueprints/" + folder
		var pwr := _compute_power(int(spec["hp"]), int(spec["atk"]), int(spec["def"]))
		characters[cid] = {
			"id": cid,
			"name": spec["name"],
			"role": spec["role"],
			"height_cm": REF_HEIGHT_CM,
			"weight_kg": 40.0,
			"is_blueprint": true,
			"is_produced_blueprint": false,
			"source_normal_id": "",
			"folder": folder,
			"profile_path": base_dir + "/profile.png",
			"atlas_path": base_dir + "/atlas.png",
			"hp": int(spec["hp"]),
			"atk": int(spec["atk"]),
			"def": int(spec["def"]),
			"speed": float(spec["speed"]),
			"range": float(spec["range"]),
			"interval": float(spec["interval"]),
			"cost": int(spec["cost"]),
			"cooldown": float(spec["cooldown"]),
			"power": pwr,
		}


func _register_produced_blueprint_entry(norm_id: String, write_disk_meta: bool = false) -> String:
	if not characters.has(norm_id):
		return ""
	var orig: Dictionary = characters[norm_id]
	var bp_id := "bp_" + norm_id
	# Exact 20% stats of original normal character!
	var bp_hp := maxi(1, int(round(float(orig["hp"]) * BLUEPRINT_STAT_RATIO)))
	var bp_atk := maxi(1, int(round(float(orig["atk"]) * BLUEPRINT_STAT_RATIO)))
	var bp_def := maxi(0, int(round(float(orig["def"]) * BLUEPRINT_STAT_RATIO)))
	var bp_pwr := _compute_power(bp_hp, bp_atk, bp_def)
	var bp_cost := clampi(int(round(float(bp_pwr) * 0.75)), 14, 42)
	var bp_cd := snappedf(clampf(2.4 + float(bp_cost) * 0.08, 2.5, 5.8), 0.1)
	var bp_folder: String = String(orig["folder"]).replace("/", "_") + "_blueprint"

	characters[bp_id] = {
		"id": bp_id,
		"name": String(orig["name"]) + " [청사진]",
		"role": "BP 20% · " + String(orig["role"]),
		"height_cm": float(orig.get("height_cm", REF_HEIGHT_CM)),
		"weight_kg": float(orig.get("weight_kg", 65.0)),
		"is_blueprint": true,
		"is_produced_blueprint": true,
		"source_normal_id": norm_id,
		"folder": bp_folder,
		"profile_path": orig["profile_path"],
		"atlas_path": orig["atlas_path"],
		"hp": bp_hp,
		"atk": bp_atk,
		"def": bp_def,
		"speed": float(orig["speed"]),
		"range": float(orig["range"]),
		"interval": float(orig["interval"]),
		"cost": bp_cost,
		"cooldown": bp_cd,
		"power": bp_pwr,
	}

	if write_disk_meta and not OS.has_feature("web"):
		var abs_bp_dir := ProjectSettings.globalize_path("res://charactors/blueprints/" + bp_folder)
		DirAccess.make_dir_recursive_absolute(abs_bp_dir)
		var meta_file := FileAccess.open(abs_bp_dir + "/blueprint.json", FileAccess.WRITE)
		if meta_file != null:
			meta_file.store_string(JSON.stringify(characters[bp_id], "\t"))
			meta_file.close()

	return bp_id


func get_character_level(cid: String) -> int:
	if not characters.has(cid) or bool(characters[cid]["is_blueprint"]):
		return 1
	return clampi(int(character_levels.get(cid, 1)), 1, MAX_CHAR_LEVEL)


func get_upgrade_xp_cost(cid: String) -> int:
	var lvl := get_character_level(cid)
	if lvl >= MAX_CHAR_LEVEL:
		return 0
	return BASE_UPGRADE_XP_COST + (lvl - 1) * UPGRADE_XP_STEP


func get_stats_at_level(cid: String, lvl: int) -> Dictionary:
	if not characters.has(cid):
		return {}
	var c: Dictionary = characters[cid]
	var clamped_lvl := clampi(lvl, 1, MAX_CHAR_LEVEL)
	var g := clamped_lvl - 1
	var b_hp := int(c.get("base_hp", c["hp"]))
	var b_atk := int(c.get("base_atk", c["atk"]))
	var b_def := int(c.get("base_def", c["def"]))
	var b_spd := float(c.get("base_speed", c["speed"]))
	var b_int := float(c.get("base_interval", c["interval"]))

	var new_hp := maxi(1, int(round(float(b_hp) * (1.0 + float(g) * 0.10))))
	var new_atk := maxi(1, int(round(float(b_atk) * (1.0 + float(g) * 0.08))))
	var new_def := b_def + int(floor(float(g) * 1.2))
	var new_spd := snappedf(minf(240.0, b_spd * (1.0 + float(g) * 0.015)), 0.1)
	var new_int := snappedf(maxf(0.42, b_int * pow(0.985, float(g))), 0.02)
	var new_pwr := _compute_power(new_hp, new_atk, new_def)
	return {
		"level": clamped_lvl,
		"hp": new_hp,
		"atk": new_atk,
		"def": new_def,
		"speed": new_spd,
		"interval": new_int,
		"power": new_pwr,
	}


func _apply_character_level_stats(cid: String) -> void:
	if not characters.has(cid) or bool(characters[cid]["is_blueprint"]):
		return
	var lvl := get_character_level(cid)
	var st := get_stats_at_level(cid, lvl)
	var c: Dictionary = characters[cid]
	c["level"] = lvl
	c["hp"] = int(st["hp"])
	c["atk"] = int(st["atk"])
	c["def"] = int(st["def"])
	c["speed"] = float(st["speed"])
	c["interval"] = float(st["interval"])
	c["power"] = int(st["power"])
	characters[cid] = c
	if produced_blueprints.has(cid):
		_register_produced_blueprint_entry(cid, false)


func _apply_all_character_levels() -> void:
	for k in character_levels.keys():
		var cid := String(k)
		if characters.has(cid) and not bool(characters[cid]["is_blueprint"]):
			_apply_character_level_stats(cid)


func can_upgrade_character(cid: String) -> bool:
	if not characters.has(cid):
		return false
	if bool(characters[cid]["is_blueprint"]):
		return false
	if not owned_normals.has(cid):
		return false
	var lvl := get_character_level(cid)
	if lvl >= MAX_CHAR_LEVEL:
		return false
	return player_xp >= get_upgrade_xp_cost(cid)


func upgrade_normal_character(cid: String) -> Dictionary:
	if not can_upgrade_character(cid):
		return {"ok": false}
	var old_lvl := get_character_level(cid)
	var cost := get_upgrade_xp_cost(cid)
	player_xp = maxi(0, player_xp - cost)
	var new_lvl := old_lvl + 1
	character_levels[cid] = new_lvl
	_apply_character_level_stats(cid)
	save_game()
	state_changed.emit()
	return {"ok": true, "new_level": new_lvl, "xp_spent": cost}


func start_new_draft_default() -> void:
	_build_base_catalog()
	draft_open = true
	player_xp = 0
	character_levels.clear()
	produced_blueprints.clear()
	stage_progress.clear()
	for d in SEOUL_DISTRICTS:
		stage_progress[int(d["stage"])] = {"cleared": false, "boss_recruited": false}

	# Default 8 slots: 3 starting normal heroes + 5 blueprint animals (player can freely edit up to 8!)
	selected_slots = [
		"p145",
		"p146",
		"p152",
		"bp_토끼",
		"bp_여우",
		"bp_늑대",
		"bp_치타",
		"bp_곰",
	]
	_sync_draft_owned_and_bosses()
	_select_first_boss_stage()
	save_game()
	state_changed.emit()


func _select_first_boss_stage() -> void:
	for s in range(1, 26):
		if stage_boss_map.has(s):
			current_stage_num = s
			return
	current_stage_num = 1


func _sync_draft_owned_and_bosses() -> void:
	# While draft_open is true, any normal character currently in selected_slots (or used for a produced blueprint)
	# is on player's starting team, and ALL non-selected normal characters become Boss NPCs on random Seoul stages!
	owned_normals.clear()
	for slot_id in selected_slots:
		if not slot_id.is_empty() and characters.has(slot_id):
			var c: Dictionary = characters[slot_id]
			if not bool(c["is_blueprint"]):
				if not owned_normals.has(slot_id):
					owned_normals.append(slot_id)
			elif bool(c["is_produced_blueprint"]):
				var src_id := String(c["source_normal_id"])
				if not src_id.is_empty() and not owned_normals.has(src_id):
					owned_normals.append(src_id)
	for nid in produced_blueprints:
		if not owned_normals.has(nid):
			owned_normals.append(nid)
	assign_non_selected_normals_to_random_stages()


func assign_non_selected_normals_to_random_stages() -> void:
	stage_boss_map.clear()
	var non_selected: Array[String] = []
	for spec in all_normal_specs:
		var nid: String = spec["id"]
		if not owned_normals.has(nid):
			non_selected.append(nid)
	non_selected.shuffle()

	var available_stages: Array[int] = []
	for s in range(1, 26):
		available_stages.append(s)
	available_stages.shuffle()

	for i in range(mini(non_selected.size(), available_stages.size())):
		stage_boss_map[available_stages[i]] = non_selected[i]


func lock_draft_if_needed() -> void:
	if draft_open:
		draft_open = false
		save_game()
		state_changed.emit()


func is_character_available_for_player(cid: String) -> bool:
	if not characters.has(cid):
		return false
	var c: Dictionary = characters[cid]
	if bool(c["is_blueprint"]):
		if bool(c["is_produced_blueprint"]):
			return produced_blueprints.has(String(c["source_normal_id"]))
		return true
	# Normal character: during initial draft all 18 can be chosen up to 8 slots;
	# once campaign battles begin, owned_normals (initial picks + captured bosses) are available!
	if draft_open:
		return true
	return owned_normals.has(cid)


func is_in_selected_slots(cid: String) -> bool:
	return selected_slots.has(cid)


func get_filled_slot_count() -> int:
	var cnt := 0
	for s in selected_slots:
		if not s.is_empty():
			cnt += 1
	return cnt


func set_slot(slot_idx: int, cid: String) -> bool:
	if slot_idx < 0 or slot_idx >= MAX_SLOTS:
		return false
	if not cid.is_empty():
		if not is_character_available_for_player(cid):
			return false
		var existing := selected_slots.find(cid)
		if existing != -1 and existing != slot_idx:
			selected_slots[existing] = ""
	selected_slots[slot_idx] = cid
	if draft_open:
		_sync_draft_owned_and_bosses()
	save_game()
	state_changed.emit()
	return true


func toggle_select_character(cid: String, preferred_slot: int = -1) -> bool:
	var existing := selected_slots.find(cid)
	if existing != -1:
		selected_slots[existing] = ""
		if draft_open:
			_sync_draft_owned_and_bosses()
		save_game()
		state_changed.emit()
		return true

	if not is_character_available_for_player(cid):
		return false

	var target := -1
	if preferred_slot >= 0 and preferred_slot < MAX_SLOTS and selected_slots[preferred_slot].is_empty():
		target = preferred_slot
	else:
		for i in range(MAX_SLOTS):
			if selected_slots[i].is_empty():
				target = i
				break
	if target == -1 and preferred_slot >= 0 and preferred_slot < MAX_SLOTS:
		target = preferred_slot
	if target == -1:
		return false

	selected_slots[target] = cid
	if draft_open:
		_sync_draft_owned_and_bosses()
	save_game()
	state_changed.emit()
	return true


func can_produce_blueprint(norm_id: String) -> bool:
	if not characters.has(norm_id):
		return false
	if bool(characters[norm_id]["is_blueprint"]):
		return false
	if not owned_normals.has(norm_id):
		return false
	return not produced_blueprints.has(norm_id)


func produce_blueprint_from_normal(norm_id: String) -> String:
	if not can_produce_blueprint(norm_id):
		return ""
	produced_blueprints.append(norm_id)
	var bp_id := _register_produced_blueprint_entry(norm_id, true)
	# Auto-place into an empty slot if one is free
	for i in range(MAX_SLOTS):
		if selected_slots[i].is_empty():
			selected_slots[i] = bp_id
			break
	save_game()
	state_changed.emit()
	return bp_id


func get_district(stage_num: int) -> Dictionary:
	var idx := clampi(stage_num - 1, 0, SEOUL_DISTRICTS.size() - 1)
	var d: Dictionary = SEOUL_DISTRICTS[idx].duplicate()
	var slug: String = d["slug"]
	d["bg_path"] = "res://assets/districts/district_%02d_%s.png" % [stage_num, slug]
	d["boss_id"] = stage_boss_map.get(stage_num, "")
	var prog: Dictionary = stage_progress.get(stage_num, {"cleared": false, "boss_recruited": false})
	d["cleared"] = bool(prog.get("cleared", false))
	d["boss_recruited"] = bool(prog.get("boss_recruited", false))
	return d


func record_stage_victory(stage_num: int, boss_spared_and_alive: bool) -> Dictionary:
	draft_open = false
	var prog: Dictionary = stage_progress.get(stage_num, {"cleared": false, "boss_recruited": false})
	var was_cleared := bool(prog.get("cleared", false))
	prog["cleared"] = true
	var recruited_id := ""

	if stage_boss_map.has(stage_num):
		var boss_id: String = stage_boss_map[stage_num]
		if boss_spared_and_alive and not owned_normals.has(boss_id):
			owned_normals.append(boss_id)
			prog["boss_recruited"] = true
			recruited_id = boss_id
			stage_boss_map.erase(stage_num)
			# Auto-fill empty slot if player has fewer than 8 selected
			for i in range(MAX_SLOTS):
				if selected_slots[i].is_empty():
					selected_slots[i] = boss_id
					break

	var base_xp := 120 + stage_num * 30
	var first_clear_bonus := (80 + stage_num * 15) if not was_cleared else 0
	var boss_bonus := 100 if not recruited_id.is_empty() else 0
	var xp_gained := base_xp + first_clear_bonus + boss_bonus
	player_xp += xp_gained

	stage_progress[stage_num] = prog
	save_game()
	state_changed.emit()
	return {
		"recruited_id": recruited_id,
		"xp_gained": xp_gained,
		"base_xp": base_xp,
		"first_clear_bonus": first_clear_bonus,
		"boss_bonus": boss_bonus,
		"total_xp": player_xp,
	}


func reroll_boss_stages() -> void:
	# Re-assigns all unowned normal characters to fresh random stages of Seoul
	var unowned: Array[String] = []
	for spec in all_normal_specs:
		var nid: String = spec["id"]
		if not owned_normals.has(nid):
			unowned.append(nid)
	unowned.shuffle()
	stage_boss_map.clear()
	var stages: Array[int] = []
	for s in range(1, 26):
		stages.append(s)
	stages.shuffle()
	for i in range(mini(unowned.size(), stages.size())):
		stage_boss_map[stages[i]] = unowned[i]
	save_game()
	state_changed.emit()


func save_game() -> void:
	var payload := {
		"draft_open": draft_open,
		"selected_slots": selected_slots,
		"owned_normals": owned_normals,
		"produced_blueprints": produced_blueprints,
		"stage_boss_map": stage_boss_map,
		"stage_progress": stage_progress,
		"current_stage_num": current_stage_num,
		"player_xp": player_xp,
		"character_levels": character_levels,
		"normal_auto_move_attack": normal_auto_move_attack,
		"catalog_normal_count": all_normal_specs.size(),
	}
	var f := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(payload, "\t"))
		f.close()


func _migrate_legacy_cid(cid: String) -> String:
	if cid.is_empty():
		return ""
	if cid.begins_with("bp_norm_"):
		var base_old := cid.trim_prefix("bp_")
		if LEGACY_ID_MIGRATION.has(base_old):
			return "bp_" + String(LEGACY_ID_MIGRATION[base_old])
	if LEGACY_ID_MIGRATION.has(cid):
		return String(LEGACY_ID_MIGRATION[cid])
	if not characters.has(cid) and characters.has("ext_" + cid):
		return "ext_" + cid
	return cid


func load_game() -> bool:
	if not FileAccess.file_exists(SAVE_PATH):
		return false
	var f := FileAccess.open(SAVE_PATH, FileAccess.READ)
	if f == null:
		return false
	var txt := f.get_as_text()
	f.close()
	var parsed = JSON.parse_string(txt)
	if typeof(parsed) != TYPE_DICTIONARY:
		return false

	var data: Dictionary = parsed
	_build_base_catalog()
	draft_open = bool(data.get("draft_open", true))

	owned_normals.clear()
	for v in data.get("owned_normals", []):
		var m_id := _migrate_legacy_cid(String(v))
		if characters.has(m_id) and not owned_normals.has(m_id):
			owned_normals.append(m_id)

	produced_blueprints.clear()
	for v in data.get("produced_blueprints", []):
		var nid := _migrate_legacy_cid(String(v))
		if characters.has(nid) and not produced_blueprints.has(nid):
			produced_blueprints.append(nid)
			_register_produced_blueprint_entry(nid, false)

	selected_slots.clear()
	for v in data.get("selected_slots", []):
		var s_id := _migrate_legacy_cid(String(v))
		selected_slots.append(s_id if characters.has(s_id) else "")
	while selected_slots.size() < MAX_SLOTS:
		selected_slots.append("")
	if selected_slots.size() > MAX_SLOTS:
		selected_slots.resize(MAX_SLOTS)

	stage_boss_map.clear()
	var raw_bosses: Dictionary = data.get("stage_boss_map", {})
	for k in raw_bosses.keys():
		var b_id := _migrate_legacy_cid(String(raw_bosses[k]))
		if characters.has(b_id):
			stage_boss_map[int(k)] = b_id

	stage_progress.clear()
	for s in range(1, 26):
		stage_progress[s] = {"cleared": false, "boss_recruited": false}
	var raw_prog: Dictionary = data.get("stage_progress", {})
	for k in raw_prog.keys():
		stage_progress[int(k)] = raw_prog[k]

	current_stage_num = clampi(int(data.get("current_stage_num", 1)), 1, 25)
	player_xp = maxi(0, int(data.get("player_xp", 0)))
	character_levels.clear()
	var raw_levels: Dictionary = data.get("character_levels", {})
	for k in raw_levels.keys():
		var lid := _migrate_legacy_cid(String(k))
		var lv := clampi(int(raw_levels[k]), 1, MAX_CHAR_LEVEL)
		if lv > 1 and characters.has(lid) and not bool(characters[lid]["is_blueprint"]):
			character_levels[lid] = lv
	_apply_all_character_levels()
	normal_auto_move_attack = bool(data.get("normal_auto_move_attack", false))

	# Re-open draft & backfill empty boss stages when new unzipped characters are added to an older save
	if int(data.get("catalog_normal_count", 18)) < all_normal_specs.size():
		draft_open = true
		_sync_draft_owned_and_bosses()
		save_game()
	return true
