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

# All 18 Normal Characters in charactors/
const NORMAL_SPECS := [
	{"id": "norm_01", "folder": "01_헨리크_린드스트림", "name": "헨리크 린드스트림", "role": "Tactician", "hp": 620, "atk": 68, "def": 14, "speed": 150.0, "range": 74.0, "interval": 0.82},
	{"id": "norm_02", "folder": "02_아는_쁘라세르트", "name": "아는 쁘라세르트", "role": "Striker", "hp": 580, "atk": 78, "def": 12, "speed": 168.0, "range": 68.0, "interval": 0.72},
	{"id": "norm_03", "folder": "03_시티_누르할리자", "name": "시티 누르할리자", "role": "Guardian", "hp": 660, "atk": 62, "def": 16, "speed": 152.0, "range": 72.0, "interval": 0.80},
	{"id": "norm_04", "folder": "04_라파엘_멘도사", "name": "라파엘 멘도사", "role": "Brawler", "hp": 640, "atk": 72, "def": 13, "speed": 158.0, "range": 70.0, "interval": 0.78},
	{"id": "norm_05", "folder": "05_데이비드_윌슨", "name": "데이비드 윌슨", "role": "Vanguard", "hp": 700, "atk": 66, "def": 17, "speed": 148.0, "range": 72.0, "interval": 0.84},
	{"id": "norm_06", "folder": "06_리나", "name": "리나", "role": "Sprinter", "hp": 490, "atk": 74, "def": 9, "speed": 192.0, "range": 64.0, "interval": 0.64},
	{"id": "norm_07", "folder": "07_마이크_브라운", "name": "마이크 브라운", "role": "Enforcer", "hp": 740, "atk": 70, "def": 18, "speed": 145.0, "range": 74.0, "interval": 0.85},
	{"id": "norm_08", "folder": "08_타카하시_유이", "name": "타카하시 유이", "role": "Duelist", "hp": 540, "atk": 76, "def": 11, "speed": 180.0, "range": 68.0, "interval": 0.68},
	{"id": "norm_09", "folder": "09_바트바야르", "name": "바트바야르", "role": "Juggernaut", "hp": 860, "atk": 80, "def": 22, "speed": 132.0, "range": 76.0, "interval": 0.96},
	{"id": "norm_10", "folder": "10_노준혁", "name": "노준혁", "role": "Skirmisher", "hp": 550, "atk": 72, "def": 11, "speed": 176.0, "range": 68.0, "interval": 0.70},
	{"id": "norm_11", "folder": "11_서예슬", "name": "서예슬", "role": "Ranger", "hp": 560, "atk": 74, "def": 12, "speed": 170.0, "range": 82.0, "interval": 0.74},
	{"id": "norm_12", "folder": "12_배준호", "name": "배준호", "role": "Berserker", "hp": 680, "atk": 86, "def": 12, "speed": 162.0, "range": 72.0, "interval": 0.76},
	{"id": "norm_13", "folder": "13_차유나린", "name": "차유나린", "role": "Assassin", "hp": 530, "atk": 84, "def": 10, "speed": 188.0, "range": 68.0, "interval": 0.66},
	{"id": "norm_14", "folder": "14_구도현", "name": "구도현", "role": "Runner", "hp": 570, "atk": 70, "def": 12, "speed": 178.0, "range": 70.0, "interval": 0.72},
	{"id": "norm_15", "folder": "15_임채원", "name": "임채원", "role": "Fighter", "hp": 610, "atk": 80, "def": 13, "speed": 182.0, "range": 70.0, "interval": 0.68},
	{"id": "norm_16", "folder": "16_황석진", "name": "황석진", "role": "Commander", "hp": 720, "atk": 75, "def": 19, "speed": 144.0, "range": 76.0, "interval": 0.84},
	{"id": "norm_17", "folder": "17_신이영", "name": "신이영", "role": "Specialist", "hp": 600, "atk": 77, "def": 14, "speed": 166.0, "range": 78.0, "interval": 0.74},
	{"id": "norm_18", "folder": "18_오태식", "name": "오태식", "role": "Grandmaster", "hp": 780, "atk": 88, "def": 20, "speed": 142.0, "range": 78.0, "interval": 0.82},
]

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


func _build_base_catalog() -> void:
	characters.clear()
	for spec in NORMAL_SPECS:
		var cid: String = spec["id"]
		var folder: String = spec["folder"]
		var base_dir := "res://charactors/" + folder
		var pwr := _compute_power(int(spec["hp"]), int(spec["atk"]), int(spec["def"]))
		characters[cid] = {
			"id": cid,
			"name": spec["name"],
			"role": spec["role"],
			"is_blueprint": false,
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
	var bp_folder: String = String(orig["folder"]) + "_blueprint"

	characters[bp_id] = {
		"id": bp_id,
		"name": String(orig["name"]) + " [청사진]",
		"role": "BP 20% · " + String(orig["role"]),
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


func start_new_draft_default() -> void:
	_build_base_catalog()
	draft_open = true
	produced_blueprints.clear()
	stage_progress.clear()
	for d in SEOUL_DISTRICTS:
		stage_progress[int(d["stage"])] = {"cleared": false, "boss_recruited": false}

	# Default 8 slots: 3 starting normal heroes + 5 blueprint animals (player can freely edit up to 8!)
	selected_slots = [
		"norm_01",
		"norm_02",
		"norm_08",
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
	for spec in NORMAL_SPECS:
		var nid: String = spec["id"]
		if not owned_normals.has(nid):
			non_selected.append(nid)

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

	stage_progress[stage_num] = prog
	save_game()
	state_changed.emit()
	return {"recruited_id": recruited_id}


func reroll_boss_stages() -> void:
	# Re-assigns all unowned normal characters to fresh random stages of Seoul
	var unowned: Array[String] = []
	for spec in NORMAL_SPECS:
		var nid: String = spec["id"]
		if not owned_normals.has(nid):
			unowned.append(nid)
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
	}
	var f := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(payload, "\t"))
		f.close()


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
		owned_normals.append(String(v))

	produced_blueprints.clear()
	for v in data.get("produced_blueprints", []):
		var nid := String(v)
		produced_blueprints.append(nid)
		_register_produced_blueprint_entry(nid, false)

	selected_slots.clear()
	for v in data.get("selected_slots", []):
		selected_slots.append(String(v))
	while selected_slots.size() < MAX_SLOTS:
		selected_slots.append("")
	if selected_slots.size() > MAX_SLOTS:
		selected_slots.resize(MAX_SLOTS)

	stage_boss_map.clear()
	var raw_bosses: Dictionary = data.get("stage_boss_map", {})
	for k in raw_bosses.keys():
		stage_boss_map[int(k)] = String(raw_bosses[k])

	stage_progress.clear()
	for s in range(1, 26):
		stage_progress[s] = {"cleared": false, "boss_recruited": false}
	var raw_prog: Dictionary = data.get("stage_progress", {})
	for k in raw_prog.keys():
		stage_progress[int(k)] = raw_prog[k]

	current_stage_num = clampi(int(data.get("current_stage_num", 1)), 1, 25)
	return true
