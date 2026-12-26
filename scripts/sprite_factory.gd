class_name SpriteFactory
extends RefCounted

## Builds and caches AnimatedSprite2D SpriteFrames from each character's 4x18 transparent atlas.png
## (derived from the sprite sheets in charactors/ and charactors/blueprints/).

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


static func get_sprite_frames(atlas_path: String) -> SpriteFrames:
	if _frames_cache.has(atlas_path):
		return _frames_cache[atlas_path]

	var base_tex := load_texture_safe(atlas_path)
	var sf := SpriteFrames.new()
	if sf.has_animation("default"):
		sf.remove_animation("default")

	if base_tex == null:
		# Safe fallback single empty animation if texture missing
		sf.add_animation("idle_right")
		_frames_cache[atlas_path] = sf
		return sf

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
