class_name SpriteFactory
extends RefCounted

## Builds and caches AnimatedSprite2D SpriteFrames from each character's 4x18 transparent atlas.png
## Supports non-blocking placeholder lookups and background cache population/eviction.

const CELL_W := 160
const CELL_H := 160
const COLS := 4

# Exact 18 row order on all character & animal blueprint sprite sheets:
const ROW_ANIMS := [
	{"name": "idle_down", "fps": 3.2, "loop": true, "ping_pong": true},
	{"name": "idle_up", "fps": 3.2, "loop": true, "ping_pong": true},
	{"name": "idle_right", "fps": 3.2, "loop": true, "ping_pong": true},
	{"name": "walk_down", "fps": 6.8, "loop": true},
	{"name": "walk_up", "fps": 6.8, "loop": true},
	{"name": "walk_right", "fps": 6.8, "loop": true},
	{"name": "attack_right", "fps": 11.0, "loop": false},
	{"name": "attack_down", "fps": 11.0, "loop": false},
	{"name": "attack_up", "fps": 11.0, "loop": false},
	{"name": "hit_right", "fps": 9.0, "loop": false},
	{"name": "hit_down", "fps": 9.0, "loop": false},
	{"name": "hit_up", "fps": 9.0, "loop": false},
	{"name": "stun_right", "fps": 6.5, "loop": true},
	{"name": "stun_down", "fps": 6.5, "loop": true},
	{"name": "stun_up", "fps": 6.5, "loop": true},
	{"name": "death_right", "fps": 7.0, "loop": false},
	{"name": "death_down", "fps": 7.0, "loop": false},
	{"name": "death_up", "fps": 7.0, "loop": false},
]

static var _frames_cache: Dictionary = {}
static var _tex_cache: Dictionary = {}
static var _placeholder_tex: Texture2D = null
static var _empty_frames: SpriteFrames = null


static func is_lazy_character_asset(res_path: String) -> bool:
	return res_path.begins_with("res://charactors/P")


static func has_texture(res_path: String) -> bool:
	return _tex_cache.has(res_path)


static func has_ready_frames(atlas_path: String) -> bool:
	return _frames_cache.has(atlas_path)


static func get_placeholder_texture() -> Texture2D:
	if _placeholder_tex != null:
		return _placeholder_tex
	var w := 64
	var h := 64
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	img.fill(Color(0.13, 0.16, 0.23, 0.95))
	var cx := 32.0
	var cy := 32.0
	for y in range(h):
		for x in range(w):
			var d := Vector2(x - cx, y - cy).length()
			if x <= 1 or x >= w - 2 or y <= 1 or y >= h - 2:
				img.set_pixel(x, y, Color(0.28, 0.44, 0.64, 1.0))
			elif absf(d - 17.0) <= 2.2 and not (x > 32 and y < 26):
				img.set_pixel(x, y, Color(0.38, 0.86, 1.0, 0.92))
			elif d < 7.5:
				img.set_pixel(x, y, Color(0.24, 0.34, 0.48, 0.85))
	_placeholder_tex = ImageTexture.create_from_image(img)
	return _placeholder_tex


static func get_empty_sprite_frames() -> SpriteFrames:
	if _empty_frames != null:
		return _empty_frames
	var sf := SpriteFrames.new()
	if sf.has_animation("default"):
		sf.remove_animation("default")
	for spec in ROW_ANIMS:
		sf.add_animation(String(spec["name"]))
	_empty_frames = sf
	return _empty_frames


static func store_cached_texture(res_path: String, tex: Texture2D) -> void:
	if res_path.is_empty() or tex == null:
		return
	_tex_cache[res_path] = tex


static func evict_paths(paths: Array[String]) -> void:
	for p in paths:
		if p.is_empty():
			continue
		_tex_cache.erase(p)
		_frames_cache.erase(p)


static func get_texture_nonblocking(res_path: String) -> Texture2D:
	if res_path.is_empty():
		return null
	if _tex_cache.has(res_path):
		return _tex_cache[res_path]
	if is_lazy_character_asset(res_path):
		return get_placeholder_texture()
	return load_texture_safe(res_path)


static func load_texture_safe(res_path: String) -> Texture2D:
	if res_path.is_empty():
		return null
	if _tex_cache.has(res_path):
		return _tex_cache[res_path]
	var tex: Texture2D = null
	if ResourceLoader.exists(res_path):
		tex = load(res_path) as Texture2D
	if tex == null:
		var abs_path := ProjectSettings.globalize_path(res_path)
		if FileAccess.file_exists(abs_path):
			var img := Image.load_from_file(abs_path)
			if img != null and not img.is_empty():
				tex = ImageTexture.create_from_image(img)
	if tex != null:
		_tex_cache[res_path] = tex
	return tex


static func get_sprite_frames_nonblocking(atlas_path: String) -> SpriteFrames:
	if _frames_cache.has(atlas_path):
		return _frames_cache[atlas_path]
	if is_lazy_character_asset(atlas_path) and not _tex_cache.has(atlas_path):
		return get_empty_sprite_frames()
	return get_sprite_frames(atlas_path)


static func get_sprite_frames(atlas_path: String) -> SpriteFrames:
	if _frames_cache.has(atlas_path):
		return _frames_cache[atlas_path]

	var base_tex: Texture2D = null
	if _tex_cache.has(atlas_path):
		base_tex = _tex_cache[atlas_path]
	elif not is_lazy_character_asset(atlas_path):
		base_tex = load_texture_safe(atlas_path)
	else:
		base_tex = load_texture_safe(atlas_path)

	if base_tex == null:
		return get_empty_sprite_frames()

	var sf := SpriteFrames.new()
	if sf.has_animation("default"):
		sf.remove_animation("default")

	for row_idx in range(ROW_ANIMS.size()):
		var spec: Dictionary = ROW_ANIMS[row_idx]
		var anim_name: String = spec["name"]
		sf.add_animation(anim_name)
		sf.set_animation_speed(anim_name, float(spec["fps"]))
		sf.set_animation_loop(anim_name, bool(spec["loop"]))
		var col_order = [0, 1, 2, 3, 2, 1] if bool(spec.get("ping_pong", false)) else [0, 1, 2, 3]
		for col_idx in col_order:
			var at := AtlasTexture.new()
			at.atlas = base_tex
			at.region = Rect2(col_idx * CELL_W, row_idx * CELL_H, CELL_W, CELL_H)
			sf.add_frame(anim_name, at)

	_frames_cache[atlas_path] = sf
	return sf
