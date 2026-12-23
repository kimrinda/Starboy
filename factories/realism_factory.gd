class_name RealismFactory
extends RefCounted
## Shared realism materials for the stylized serious city.
## Road, sidewalk and rubble use downscaled clean CC0 ambientCG PBR
## maps listed in docs/ASSET_LICENSES.md. Other maps are generated
## in code or loaded from the original city kit. Every material is
## safe in the Compatibility renderer used on Android.

static var _material_cache: Dictionary = {}
static var _texture_cache: Dictionary = {}
static var _shader_cache: Dictionary = {}


static func _load_texture(path: String) -> Texture2D:
	if path == "" or not ResourceLoader.exists(path):
		return null
	var resource: Resource = load(path)
	return resource as Texture2D


## World triplanar PBR material from the city kit maps. World scale UVs
## keep asphalt, sidewalk and concrete texel density constant across the
## avenue, cross streets and plaza, so long boxes do not stretch one
## texture over a whole district. Anisotropic filtering plus mipmaps
## keep grazing road views from shimmering.
static func pbr_material(key: String, albedo_path: String,
		normal_path: String, roughness_path: String, tint: Color,
		tile_meters: float, roughness: float, metallic: float = 0.0,
		normal_scale: float = 0.85) -> StandardMaterial3D:
	var cache_key := "pbr|" + key
	if _material_cache.has(cache_key):
		return _material_cache[cache_key]
	var mat := StandardMaterial3D.new()
	mat.albedo_color = tint
	mat.albedo_texture = _load_texture(albedo_path)
	var normal_texture := _load_texture(normal_path)
	if normal_texture != null:
		mat.normal_enabled = true
		mat.normal_texture = normal_texture
		mat.normal_scale = normal_scale
	var roughness_texture := _load_texture(roughness_path)
	if roughness_texture != null:
		mat.roughness_texture = roughness_texture
		mat.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
	mat.roughness = roughness
	mat.metallic = metallic
	mat.metallic_specular = 0.42
	var uv_scale := 1.0 / maxf(tile_meters, 0.25)
	mat.uv1_scale = Vector3(uv_scale, uv_scale, uv_scale)
	mat.uv1_triplanar = true
	mat.uv1_world_triplanar = true
	mat.uv1_triplanar_sharpness = 1.35
	mat.texture_filter = \
		BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	mat.texture_repeat = true
	_material_cache[cache_key] = mat
	return mat


static func asphalt_material() -> StandardMaterial3D:
	return pbr_material("asphalt_cc0",
		"res://assets/textures/Asphalt033_Color_512.jpg",
		"res://assets/textures/Asphalt033_NormalGL_512.jpg",
		"res://assets/textures/Asphalt033_Roughness_512.jpg",
		Color(0.78, 0.82, 0.88), 4.2, 0.58, 0.0, 0.82)


static func asphalt_patch_material() -> StandardMaterial3D:
	return pbr_material("asphalt_patch_cc0",
		"res://assets/textures/Asphalt033_Color_512.jpg",
		"res://assets/textures/Asphalt033_NormalGL_512.jpg",
		"res://assets/textures/Asphalt033_Roughness_512.jpg",
		Color(0.62, 0.66, 0.72), 4.8, 0.72, 0.0, 0.5)


static func skyline_material() -> StandardMaterial3D:
	# Far towers reuse the city kit glass curtain maps with world
	# triplanar UVs, so skyline silhouettes carry window rhythm and
	# roughness variation instead of flat pale boxes.
	return pbr_material("skyline_glass",
		"res://assets/models/city_kit_glass_midrise_albedo.jpg", "",
		"res://assets/models/city_kit_glass_midrise_rough.png",
		Color(0.72, 0.80, 0.90), 20.0, 0.46, 0.22, 0.0)


static func sidewalk_material() -> StandardMaterial3D:
	return pbr_material("sidewalk_cc0",
		"res://assets/textures/Concrete034_Color_512.jpg",
		"res://assets/textures/Concrete034_NormalGL_512.jpg",
		"res://assets/textures/Concrete034_Roughness_512.jpg",
		Color(0.76, 0.78, 0.80), 3.6, 0.78, 0.0, 0.58)


static func rubble_material() -> StandardMaterial3D:
	return pbr_material("rubble_cc0",
		"res://assets/textures/Ground111_Color_512.jpg",
		"res://assets/textures/Ground111_NormalGL_512.jpg",
		"res://assets/textures/Ground111_Roughness_512.jpg",
		Color(0.82, 0.80, 0.78), 2.8, 0.98, 0.0, 0.9)


static func concrete_material(key: String, tint: Color,
		tile_meters: float = 5.0, roughness: float = 0.94) -> StandardMaterial3D:
	return pbr_material("concrete|" + key,
		"res://assets/models/city_kit_concrete_panel_albedo.jpg",
		"res://assets/models/city_kit_concrete_panel_normal.jpg",
		"", tint, tile_meters, roughness, 0.0, 0.55)


static func dark_concrete_material(key: String, tint: Color,
		tile_meters: float = 4.2, roughness: float = 0.96) -> StandardMaterial3D:
	return pbr_material("dark_concrete|" + key,
		"res://assets/models/city_kit_concrete_dark_albedo.jpg",
		"res://assets/models/city_kit_concrete_dark_normal.jpg",
		"", tint, tile_meters, roughness, 0.0, 0.6)


static func stone_material(key: String, tint: Color,
		tile_meters: float = 4.8) -> StandardMaterial3D:
	return pbr_material("stone|" + key,
		"res://assets/models/city_kit_stone_facade_albedo.jpg",
		"res://assets/models/city_kit_stone_facade_normal.jpg",
		"", tint, tile_meters, 0.92, 0.0, 0.5)


## Worn road paint. The alpha noise breaks the perfect plastic stripe
## edge while the geometry stays raised above the asphalt, which is the
## depth separation that stops coplanar z fighting.
static func road_paint_material(color: Color) -> StandardMaterial3D:
	var key := "road_paint|" + color.to_html()
	if _material_cache.has(key):
		return _material_cache[key]
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.albedo_texture = worn_paint_texture()
	mat.roughness = 0.78
	mat.metallic = 0.0
	mat.metallic_specular = 0.32
	mat.texture_filter = \
		BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	_material_cache[key] = mat
	return mat


static func worn_paint_texture() -> ImageTexture:
	if _texture_cache.has("worn_paint"):
		return _texture_cache["worn_paint"]
	var size := 128
	var image := Image.create(size, size, false, Image.FORMAT_RGBA8)
	var rng := RandomNumberGenerator.new()
	rng.seed = 70701
	var cells: Array = []
	for i in 1024:
		cells.append(rng.randf())
	for y in size:
		for x in size:
			var coarse := _cell_noise(cells, 32,
				float(x) / float(size) * 32.0,
				float(y) / float(size) * 32.0)
			var fine := _hash_noise(x, y, 19)
			var wear := clampf(0.82 + coarse * 0.22 - fine * 0.16, 0.62, 1.0)
			image.set_pixel(x, y, Color(wear, wear, wear, 1.0))
	image.generate_mipmaps()
	var texture := ImageTexture.create_from_image(image)
	_texture_cache["worn_paint"] = texture
	return texture


static func _hash_noise(x: int, y: int, seed_value: int) -> float:
	var value := sin(float(x * 127 + y * 311 + seed_value * 74)) * 43758.5453
	return value - floor(value)


static func _cell_noise(cells: Array, grid: int, x: float, y: float) -> float:
	var x0 := int(floor(x)) % grid
	var y0 := int(floor(y)) % grid
	var x1 := (x0 + 1) % grid
	var y1 := (y0 + 1) % grid
	var fx: float = x - floor(x)
	var fy: float = y - floor(y)
	fx = fx * fx * (3.0 - 2.0 * fx)
	fy = fy * fy * (3.0 - 2.0 * fy)
	var top := lerpf(float(cells[y0 * grid + x0]),
		float(cells[y0 * grid + x1]), fx)
	var bottom := lerpf(float(cells[y1 * grid + x0]),
		float(cells[y1 * grid + x1]), fx)
	return lerpf(top, bottom, fy)


## Soft radial alpha used by contact shadows, scorch, blood pools,
## puddles and tire wear. One texture, tinted per material.
static func radial_texture(key: String = "radial",
		irregular: float = 0.0) -> ImageTexture:
	var cache_key := "radial|" + key
	if _texture_cache.has(cache_key):
		return _texture_cache[cache_key]
	var size := 192
	var image := Image.create(size, size, false, Image.FORMAT_RGBA8)
	for y in size:
		for x in size:
			var uv := Vector2(float(x) / float(size - 1),
				float(y) / float(size - 1)) * 2.0 - Vector2.ONE
			var angle := atan2(uv.y, uv.x)
			var wobble := 1.0 + irregular * (
				sin(angle * 5.0 + 1.7) * 0.45
				+ sin(angle * 9.0 - 0.6) * 0.3
				+ sin(angle * 15.0 + 3.1) * 0.25)
			var radius := uv.length() * wobble
			var alpha := 1.0 - smoothstep(0.18, 1.0, radius)
			alpha = pow(alpha, 1.45)
			var grain := 0.88 + _hash_noise(x, y, 41) * 0.12
			image.set_pixel(x, y, Color(grain, grain, grain, alpha))
	image.generate_mipmaps()
	var texture := ImageTexture.create_from_image(image)
	_texture_cache[cache_key] = texture
	return texture


static func soft_disc_material(key: String, color: Color,
		roughness: float = 0.95, metallic: float = 0.0,
		irregular: float = 0.0) -> StandardMaterial3D:
	var cache_key := "soft_disc|" + key
	if _material_cache.has(cache_key):
		return _material_cache[cache_key]
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.albedo_texture = radial_texture(key, irregular)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.roughness = roughness
	mat.metallic = metallic
	mat.metallic_specular = 0.5
	mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	mat.texture_filter = \
		BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	_material_cache[cache_key] = mat
	return mat


static func contact_shadow_material() -> StandardMaterial3D:
	return soft_disc_material("contact_shadow",
		Color(0.015, 0.02, 0.03, 0.34), 1.0)


static func puddle_material() -> StandardMaterial3D:
	# Low roughness plus the sky and avenue reflection probes make the
	# patch read as standing water instead of a gray decal.
	return soft_disc_material("puddle",
		Color(0.42, 0.58, 0.72, 0.62), 0.06, 0.10, 0.28)


## Original finish material language for the Edenfall avenue. One small
## shader carries muted base color, roughness, metalness, emissive
## strength, dirt, wetness and surface class. Vertex COLOR remains an
## AO and tint multiplier when a mesh provides it. Architecture rows
## pass emission 0; only sign, window, lamp, weak point and weapon
## callers may pass a positive emissive strength.
static func finish_material(key: String, base_color: Color,
		roughness: float = 0.82, metallic: float = 0.0,
		emission: float = 0.0, dirt: float = 0.18,
		wetness: float = 0.24, surface_class: int = 0) -> ShaderMaterial:
	var cache_key := "finish|" + key
	if _material_cache.has(cache_key):
		return _material_cache[cache_key]
	var shader := _shader("finish", """
shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
uniform vec4 base_color : source_color = vec4(0.4, 0.44, 0.49, 1.0);
uniform float roughness_value : hint_range(0.03, 1.0) = 0.82;
uniform float metallic_value : hint_range(0.0, 1.0) = 0.0;
uniform float emission_strength : hint_range(0.0, 2.0) = 0.0;
uniform float dirt_amount : hint_range(0.0, 1.0) = 0.18;
uniform float wetness_amount : hint_range(0.0, 1.0) = 0.24;
uniform int surface_class = 0;
varying vec3 world_pos;
varying vec4 vertex_tint;
void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vertex_tint = COLOR;
}
float finish_hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}
void fragment() {
	float grain = finish_hash(floor(world_pos.xz * 7.0) + floor(world_pos.yy * 3.0));
	float grime = clamp(dirt_amount * (0.45 + grain * 0.75)
		+ max(0.0, 1.4 - world_pos.y) * dirt_amount * 0.16, 0.0, 0.72);
	vec3 albedo = base_color.rgb * vertex_tint.rgb;
	albedo = mix(albedo, albedo * vec3(0.62, 0.60, 0.58), grime);
	float wet = wetness_amount;
	if (surface_class == 5) {
		wet = clamp(wet + 0.18 * smoothstep(0.35, 0.9, grain), 0.0, 1.0);
	}
	ALBEDO = albedo * mix(1.0, 0.72, wet * 0.55);
	ROUGHNESS = clamp(roughness_value - wet * 0.46 + grime * 0.12, 0.05, 1.0);
	METALLIC = metallic_value;
	SPECULAR = mix(0.32, 0.72, wet);
	EMISSION = base_color.rgb * emission_strength;
	ALPHA = base_color.a * vertex_tint.a;
}
""")
	var mat := ShaderMaterial.new()
	mat.shader = shader
	mat.set_shader_parameter("base_color", base_color)
	mat.set_shader_parameter("roughness_value", roughness)
	mat.set_shader_parameter("metallic_value", metallic)
	mat.set_shader_parameter("emission_strength", emission)
	mat.set_shader_parameter("dirt_amount", dirt)
	mat.set_shader_parameter("wetness_amount", wetness)
	mat.set_shader_parameter("surface_class", surface_class)
	_material_cache[cache_key] = mat
	return mat


static func finish_from_palette(key: String, row: Dictionary) -> ShaderMaterial:
	return finish_material(key, row.get("color", Color(0.4, 0.44, 0.49)),
		float(row.get("roughness", 0.82)), float(row.get("metallic", 0.0)),
		float(row.get("emission", 0.0)), float(row.get("dirt", 0.18)),
		float(row.get("wetness", 0.24)), int(row.get("surface_class", 0)))


## One original signage atlas, generated by tools/build_signage_atlas.py.
## UVs are inset by the generator padding inside each 512 by 256 cell,
## so mip sampling cannot pull a neighboring sign across the border.
static func signage_material(cell_index: int,
		emission: float = 0.38) -> StandardMaterial3D:
	var cache_key := "signage|%d|%.2f" % [cell_index, emission]
	if _material_cache.has(cache_key):
		return _material_cache[cache_key]
	var mat := StandardMaterial3D.new()
	var texture := _load_texture("res://assets/textures/signage_atlas.png")
	mat.albedo_texture = texture
	mat.roughness = 0.42
	mat.metallic = 0.04
	mat.metallic_specular = 0.58
	var col := cell_index % 4
	var row := cell_index / 4
	var pad_u := 18.0 / 2048.0
	var pad_v := 18.0 / 1024.0
	mat.uv1_scale = Vector3(0.25 - pad_u * 2.0, 0.25 - pad_v * 2.0, 1.0)
	mat.uv1_offset = Vector3(float(col) * 0.25 + pad_u,
		float(row) * 0.25 + pad_v, 0.0)
	mat.texture_filter = \
		BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	mat.texture_repeat = false
	if emission > 0.0 and texture != null:
		mat.emission_enabled = true
		mat.emission = Color(1.0, 0.94, 0.86)
		mat.emission_texture = texture
		mat.emission_energy_multiplier = emission
		# Emission uses the same inset UV transform as albedo in Godot.
		mat.emission_operator = BaseMaterial3D.EMISSION_OP_MULTIPLY
	_material_cache[cache_key] = mat
	return mat


## Fake wet reflection streak for Medium and High. This is deliberately
## not a second scene render: one transparent MultiMesh layer under the
## signs and lamps, disabled on Low where puddles keep only specular.
static func wet_streak_material(key: String, color: Color) -> StandardMaterial3D:
	var cache_key := "wet_streak|" + key
	if _material_cache.has(cache_key):
		return _material_cache[cache_key]
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.albedo_texture = wet_streak_texture()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.no_depth_test = false
	mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	mat.render_priority = 2
	mat.texture_filter = \
		BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	_material_cache[cache_key] = mat
	return mat


## Vertical wet reflection streak texture. Alpha falls across the
## width and along the length, with broken noise bands so the fake
## reflection reads as standing water instead of a solid neon ribbon.
static func wet_streak_texture() -> ImageTexture:
	if _texture_cache.has("wet_streak"):
		return _texture_cache["wet_streak"]
	var width := 128
	var height := 256
	var image := Image.create(width, height, false, Image.FORMAT_RGBA8)
	for y in height:
		for x in width:
			var u := absf(float(x) / float(width - 1) * 2.0 - 1.0)
			var v := float(y) / float(height - 1)
			var across := pow(1.0 - u, 1.12)
			var along := smoothstep(0.0, 0.18, v) \
				* (1.0 - smoothstep(0.62, 1.0, v))
			var bands := 0.84 + 0.16 * sin(v * 54.0 + sin(u * 9.0) * 1.7)
			var grain := 0.82 + _hash_noise(x, y, 131) * 0.18
			var alpha := clampf(across * along * bands * grain, 0.0, 1.0)
			image.set_pixel(x, y, Color(1.0, 1.0, 1.0, alpha))
	image.generate_mipmaps()
	var texture := ImageTexture.create_from_image(image)
	_texture_cache["wet_streak"] = texture
	return texture


static func tire_wear_material() -> StandardMaterial3D:
	return soft_disc_material("tire_wear",
		Color(0.025, 0.028, 0.034, 0.20), 0.9, 0.0, 0.05)


## Four by four flipbook atlas. Each frame is a lobed soft blob whose
## silhouette evolves, so smoke, dust, fire and blood particles stop
## reading as hard spheres. The texture is white; particle color ramps
## supply the tint.
static func flipbook_texture() -> ImageTexture:
	if _texture_cache.has("flipbook"):
		return _texture_cache["flipbook"]
	var frame_size := 128
	var size := frame_size * 4
	var image := Image.create(size, size, false, Image.FORMAT_RGBA8)
	for frame in 16:
		var ox := (frame % 4) * frame_size
		var oy := (frame / 4) * frame_size
		var t := float(frame) / 15.0
		for y in frame_size:
			for x in frame_size:
				var uv := Vector2(float(x) / float(frame_size - 1),
					float(y) / float(frame_size - 1)) * 2.0 - Vector2.ONE
				var angle := atan2(uv.y, uv.x)
				var lobes := 1.0 \
					+ sin(angle * 3.0 + t * 5.2) * (0.10 + t * 0.10) \
					+ sin(angle * 5.0 - t * 7.1) * 0.08 \
					+ sin(angle * 8.0 + t * 3.4) * 0.05
				var radius := uv.length() * lobes
				var body := 1.0 - smoothstep(0.08, 0.96, radius)
				var core := 1.0 - smoothstep(0.0, 0.48, radius)
				var grain := 0.82 + _hash_noise(x + frame * 17, y, 73) * 0.18
				var alpha := clampf(pow(body, 1.25) * grain
					+ core * 0.22, 0.0, 1.0)
				image.set_pixel(ox + x, oy + y,
					Color(grain, grain, grain, alpha))
	image.generate_mipmaps()
	var texture := ImageTexture.create_from_image(image)
	_texture_cache["flipbook"] = texture
	return texture


static func streak_texture() -> ImageTexture:
	if _texture_cache.has("streak"):
		return _texture_cache["streak"]
	var width := 128
	var height := 32
	var image := Image.create(width, height, false, Image.FORMAT_RGBA8)
	for y in height:
		for x in width:
			var u := float(x) / float(width - 1)
			var v := absf(float(y) / float(height - 1) * 2.0 - 1.0)
			var alpha := pow(1.0 - v, 2.2) * smoothstep(0.0, 0.18, u) \
				* (1.0 - smoothstep(0.72, 1.0, u))
			image.set_pixel(x, y, Color(1.0, 1.0, 1.0, alpha))
	image.generate_mipmaps()
	var texture := ImageTexture.create_from_image(image)
	_texture_cache["streak"] = texture
	return texture


static func ring_texture() -> ImageTexture:
	if _texture_cache.has("ring"):
		return _texture_cache["ring"]
	var size := 256
	var image := Image.create(size, size, false, Image.FORMAT_RGBA8)
	for y in size:
		for x in size:
			var uv := Vector2(float(x) / float(size - 1),
				float(y) / float(size - 1)) * 2.0 - Vector2.ONE
			var radius := uv.length()
			var angle := atan2(uv.y, uv.x)
			var edge := 0.82 + sin(angle * 7.0) * 0.025 \
				+ sin(angle * 13.0 + 1.0) * 0.018
			var alpha := (1.0 - smoothstep(edge - 0.16, edge, radius)) \
				* smoothstep(edge - 0.34, edge - 0.13, radius)
			var grain := 0.78 + _hash_noise(x, y, 97) * 0.22
			image.set_pixel(x, y, Color(grain, grain, grain, alpha))
	image.generate_mipmaps()
	var texture := ImageTexture.create_from_image(image)
	_texture_cache["ring"] = texture
	return texture


static func flame_texture() -> ImageTexture:
	if _texture_cache.has("flame"):
		return _texture_cache["flame"]
	var size := 192
	var image := Image.create(size, size, false, Image.FORMAT_RGBA8)
	for y in size:
		for x in size:
			var uv := Vector2(float(x) / float(size - 1),
				float(y) / float(size - 1))
			var centered := Vector2(uv.x * 2.0 - 1.0, uv.y)
			var taper := 1.0 - smoothstep(0.25, 1.0, centered.y)
			var sway := sin(centered.y * 9.0) * 0.10 * centered.y
			var width := absf(centered.x - sway)
			var body := 1.0 - smoothstep(0.08, 0.72 * taper + 0.08, width)
			var vertical := smoothstep(0.0, 0.16, centered.y) \
				* (1.0 - smoothstep(0.72, 1.0, centered.y))
			var core := 1.0 - smoothstep(0.0, 0.34, width + centered.y * 0.35)
			var alpha := clampf(body * vertical + core * 0.35, 0.0, 1.0)
			var heat := clampf(core + (1.0 - centered.y) * 0.35, 0.0, 1.0)
			image.set_pixel(x, y, Color(1.0, 0.38 + heat * 0.5,
				0.08 + heat * 0.42, alpha))
	image.generate_mipmaps()
	var texture := ImageTexture.create_from_image(image)
	_texture_cache["flame"] = texture
	return texture


static func _shader(key: String, code: String) -> Shader:
	if _shader_cache.has(key):
		return _shader_cache[key]
	var shader := Shader.new()
	shader.code = code
	_shader_cache[key] = shader
	return shader


## Procedural sky: gradient, sun disc and halo from the directional
## light direction, plus drifting fbm cloud bands. Replaces the sphere
## cloud dressing, so the sky has depth instead of floating ovals.
static func sky_material() -> ShaderMaterial:
	if _material_cache.has("sky"):
		return _material_cache["sky"]
	var shader := _shader("sky", """
shader_type sky;
render_mode use_half_res_pass;

uniform vec4 sky_top : source_color = vec4(0.11, 0.25, 0.37, 1.0);
uniform vec4 sky_horizon : source_color = vec4(0.57, 0.58, 0.56, 1.0);
uniform vec4 ground_horizon : source_color = vec4(0.30, 0.38, 0.42, 1.0);
uniform vec4 ground_bottom : source_color = vec4(0.08, 0.11, 0.13, 1.0);
uniform vec4 sun_color : source_color = vec4(1.0, 0.86, 0.58, 1.0);
uniform vec4 cloud_color : source_color = vec4(0.62, 0.66, 0.70, 1.0);
uniform vec4 cloud_shadow : source_color = vec4(0.28, 0.36, 0.44, 1.0);
uniform float cloud_coverage : hint_range(0.0, 1.0) = 0.46;
uniform float cloud_softness : hint_range(0.01, 0.6) = 0.22;
uniform float cloud_scale : hint_range(0.2, 4.0) = 1.15;
uniform float wind_speed : hint_range(0.0, 0.1) = 0.008;
uniform float energy : hint_range(0.2, 3.0) = 0.94;

float hash21(vec2 p) {
	p = fract(p * vec2(234.34, 435.345));
	p += dot(p, p + 34.23);
	return fract(p.x * p.y);
}

float value_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

float cloud_fbm(vec2 p) {
	float value = 0.0;
	float amplitude = 0.55;
	for (int i = 0; i < 4; i++) {
		value += value_noise(p) * amplitude;
		p = p * 2.03 + vec2(17.3, 9.1);
		amplitude *= 0.52;
	}
	return value;
}

void sky() {
	float height = clamp(EYEDIR.y, -1.0, 1.0);
	vec3 sky_gradient = mix(sky_horizon.rgb, sky_top.rgb,
		pow(clamp(height, 0.0, 1.0), 0.58));
	vec3 ground_gradient = mix(ground_horizon.rgb, ground_bottom.rgb,
		pow(clamp(-height, 0.0, 1.0), 0.65));
	vec3 color = height >= 0.0 ? sky_gradient : ground_gradient;
	float sun_amount = max(dot(normalize(EYEDIR),
		normalize(LIGHT0_DIRECTION)), 0.0);
	float halo = pow(sun_amount, 18.0) * 0.32
		+ pow(sun_amount, 90.0) * 0.55;
	float disc = smoothstep(0.9993, 0.99975, sun_amount);
	color += sun_color.rgb * (halo + disc * 5.5);
	if (height > 0.015) {
		vec2 projected = EYEDIR.xz / (height + 0.22);
		vec2 cloud_uv = projected * cloud_scale
			+ vec2(TIME * wind_speed, TIME * wind_speed * 0.37);
		float density = cloud_fbm(cloud_uv);
		float detail = cloud_fbm(cloud_uv * 2.7 + 4.7);
		float shape = density * 0.78 + detail * 0.30;
		float cloud_alpha = smoothstep(cloud_coverage,
			cloud_coverage + cloud_softness, shape);
		cloud_alpha *= smoothstep(0.015, 0.16, height);
		cloud_alpha *= 1.0 - smoothstep(0.72, 1.0, height) * 0.35;
		float shade = clamp(0.45 + detail * 0.75
			+ pow(sun_amount, 3.0) * 0.35, 0.0, 1.0);
		vec3 cloud = mix(cloud_shadow.rgb, cloud_color.rgb, shade);
		cloud += sun_color.rgb * pow(sun_amount, 6.0) * 0.22;
		color = mix(color, cloud, cloud_alpha * 0.88);
	}
	COLOR = color * energy;
}
""")
	var mat := ShaderMaterial.new()
	mat.shader = shader
	_material_cache["sky"] = mat
	return mat


## Foliage wind. COLOR.r is the baked sway weight from the Blender city
## kit: zero at trunk and roots, one at leaf card tips. A slow gust
## envelope plus high frequency flutter replaces rigid canopy rocking.
static func foliage_material(source: StandardMaterial3D,
		wind_strength: float = 1.0) -> ShaderMaterial:
	var source_name := source.resource_name if source != null else "procedural"
	var key := "foliage|" + source_name + "|" + str(wind_strength) + "|" \
		+ (source.albedo_color.to_html() if source != null else "")
	if _material_cache.has(key):
		return _material_cache[key]
	var shader := _shader("foliage", """
shader_type spatial;
render_mode cull_disabled, depth_draw_opaque;

uniform sampler2D albedo_texture : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec4 albedo_tint : source_color = vec4(1.0);
uniform float alpha_scissor : hint_range(0.0, 1.0) = 0.42;
uniform float wind_strength : hint_range(0.0, 2.0) = 1.0;
uniform float procedural_weight : hint_range(0.0, 1.0) = 0.0;
uniform float roughness_value : hint_range(0.0, 1.0) = 0.92;

varying float wind_weight;
varying float flutter_phase;

void vertex() {
	vec4 world = MODEL_MATRIX * vec4(VERTEX, 1.0);
	float weight = max(COLOR.r, procedural_weight);
	wind_weight = weight;
	flutter_phase = world.x * 0.71 + world.z * 0.53 + world.y * 0.37;
	float gust = 0.58 + 0.42 * sin(TIME * 0.72 + world.z * 0.035
		+ sin(TIME * 0.19 + world.x * 0.02) * 1.7);
	float sway = sin(TIME * 1.65 + flutter_phase) * 0.055;
	float flutter = sin(TIME * 6.4 + flutter_phase * 3.1
		+ UV.x * 12.0 + UV.y * 7.0) * 0.018;
	float amount = weight * wind_strength * gust;
	VERTEX.x += (sway + flutter) * amount;
	VERTEX.z += cos(TIME * 1.28 + flutter_phase * 1.31) * 0.038 * amount;
	VERTEX.y += sin(TIME * 2.3 + flutter_phase * 2.2) * 0.014 * amount;
}

void fragment() {
	vec4 tex = texture(albedo_texture, UV);
	vec3 leaf = tex.rgb * albedo_tint.rgb;
	float leaf_lum = dot(leaf, vec3(0.299, 0.587, 0.114));
	leaf = mix(leaf, vec3(leaf_lum), 0.52) * vec3(0.74, 0.88, 0.80);
	ALBEDO = leaf;
	ALPHA = tex.a * albedo_tint.a;
	ALPHA_SCISSOR_THRESHOLD = alpha_scissor;
	ROUGHNESS = roughness_value;
	SPECULAR = 0.24;
}
""")
	var mat := ShaderMaterial.new()
	mat.shader = shader
	if source != null:
		mat.set_shader_parameter("albedo_texture", source.albedo_texture)
		mat.set_shader_parameter("albedo_tint", source.albedo_color)
		mat.set_shader_parameter("alpha_scissor",
			source.alpha_scissor_threshold if source.transparency \
				== BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR else 0.03)
		mat.set_shader_parameter("roughness_value", source.roughness)
	mat.set_shader_parameter("wind_strength", wind_strength)
	_material_cache[key] = mat
	return mat


static func procedural_foliage_material(color: Color) -> ShaderMaterial:
	var source := StandardMaterial3D.new()
	source.resource_name = "ProceduralLeaf"
	source.albedo_color = color
	source.roughness = 0.94
	var mat := foliage_material(source, 0.55)
	mat.set_shader_parameter("procedural_weight", 0.55)
	mat.set_shader_parameter("alpha_scissor", 0.0)
	return mat


## Organic weak point surface. The emissive fissure pattern breaks the
## old sphere and torus silhouette into cracked glowing seams, with a
## Fresnel rim and a slow pulse. Used on the GLB weak point surfaces
## and on the runtime crystal shards.
static func weak_point_material() -> ShaderMaterial:
	if _material_cache.has("weak_point"):
		return _material_cache["weak_point"]
	var shader := _shader("weak_point", """
shader_type spatial;
render_mode cull_disabled, depth_draw_opaque;

uniform vec4 base_color : source_color = vec4(0.16, 0.07, 0.035, 1.0);
uniform vec4 fissure_color : source_color = vec4(0.92, 0.42, 0.12, 1.0);
uniform vec4 core_color : source_color = vec4(0.96, 0.62, 0.24, 1.0);
uniform float pulse_speed : hint_range(0.1, 6.0) = 1.7;

varying vec3 local_pos;

float hash31(vec3 p) {
	p = fract(p * 0.3183099 + vec3(0.1, 0.17, 0.13));
	p *= 17.0;
	return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}

float noise3(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(
		mix(mix(hash31(i), hash31(i + vec3(1, 0, 0)), f.x),
			mix(hash31(i + vec3(0, 1, 0)), hash31(i + vec3(1, 1, 0)), f.x), f.y),
		mix(mix(hash31(i + vec3(0, 0, 1)), hash31(i + vec3(1, 0, 1)), f.x),
			mix(hash31(i + vec3(0, 1, 1)), hash31(i + vec3(1, 1, 1)), f.x), f.y),
		f.z);
}

void vertex() {
	local_pos = VERTEX;
}

void fragment() {
	float n = noise3(local_pos * 7.0 + vec3(0.0, TIME * 0.08, 0.0));
	float cracks = 1.0 - smoothstep(0.035, 0.11, abs(n - 0.52));
	float veins = 1.0 - smoothstep(0.02, 0.07,
		abs(noise3(local_pos * 13.0 + 4.0) - 0.48));
	float pulse = 0.78 + 0.22 * sin(TIME * pulse_speed
		+ local_pos.y * 2.0);
	float fresnel = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.2);
	ALBEDO = base_color.rgb;
	ROUGHNESS = 0.58;
	SPECULAR = 0.35;
	EMISSION = fissure_color.rgb * (cracks * 1.9 + veins * 0.9) * pulse
		+ core_color.rgb * fresnel * 0.26 * pulse;
}
""")
	var mat := ShaderMaterial.new()
	mat.shader = shader
	_material_cache["weak_point"] = mat
	return mat


static func weak_point_crater_material() -> StandardMaterial3D:
	var key := "weak_crater"
	if _material_cache.has(key):
		return _material_cache[key]
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.10, 0.075, 0.055)
	mat.roughness = 0.96
	mat.metallic = 0.0
	_material_cache[key] = mat
	return mat


static func gradient_texture(key: String, stops: Array) -> GradientTexture1D:
	var cache_key := "gradient|" + key
	if _texture_cache.has(cache_key):
		return _texture_cache[cache_key]
	var gradient := Gradient.new()
	var offsets := PackedFloat32Array()
	var colors := PackedColorArray()
	for stop in stops:
		offsets.append(float(stop[0]))
		colors.append(stop[1])
	gradient.offsets = offsets
	gradient.colors = colors
	var texture := GradientTexture1D.new()
	texture.gradient = gradient
	texture.width = 128
	_texture_cache[cache_key] = texture
	return texture


static func curve_texture(key: String, points: Array) -> CurveTexture:
	var cache_key := "curve|" + key
	if _texture_cache.has(cache_key):
		return _texture_cache[cache_key]
	var curve := Curve.new()
	for point in points:
		curve.add_point(Vector2(float(point[0]), float(point[1])))
	var texture := CurveTexture.new()
	texture.curve = curve
	texture.width = 128
	_texture_cache[cache_key] = texture
	return texture


## Billboard particle material. The draw pass is a quad, never a sphere
## or cone. Flipbook particles advance through the shared atlas while
## the process color ramp owns birth, life and death tint.
static func particle_material(key: String, texture: Texture2D,
		color: Color, emission: float = 0.0,
		flipbook: bool = false) -> StandardMaterial3D:
	var cache_key := "particle|" + key
	if _material_cache.has(cache_key):
		return _material_cache[cache_key]
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.albedo_texture = texture
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.vertex_color_use_as_albedo = true
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.roughness = 1.0
	mat.texture_filter = \
		BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	if flipbook:
		mat.particles_anim_enabled = true
		mat.particles_anim_h_frames = 4
		mat.particles_anim_v_frames = 4
		mat.particles_anim_loop = false
	if emission > 0.0:
		mat.emission_enabled = true
		mat.emission = color
		mat.emission_texture = texture
		mat.emission_energy_multiplier = emission
	_material_cache[cache_key] = mat
	return mat


## Unique fading billboard material for pooled visual effects. Each
## pooled node owns one so alpha lifetimes never leak between effects.
static func billboard_material(texture: Texture2D, color: Color,
		emission: float = 0.0) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.albedo_texture = texture
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.roughness = 1.0
	mat.texture_filter = \
		BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	if emission > 0.0:
		mat.emission_enabled = true
		mat.emission = color
		mat.emission_texture = texture
		mat.emission_energy_multiplier = emission
	return mat


## Unique conforming ground or wall quad material for scorch, blood
## pools and dust stains. Depth draw stays off and render priority
## keeps the stain over the road without coplanar geometry.
static func stain_material(texture: Texture2D, color: Color,
		roughness: float = 0.95) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.albedo_texture = texture
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	mat.render_priority = 2
	mat.roughness = roughness
	mat.metallic = 0.0
	mat.metallic_specular = 0.35
	mat.texture_filter = \
		BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	return mat


## 512 panel seam normal map for vehicle paint. Door, hood and trunk
## shut lines are shallow grooves in an otherwise flat normal field,
## with a soft ambient occlusion style falloff baked into the groove
## shoulders through the blue channel strength. Subtle on purpose:
## the clearcoat highlight catches the seams, the paint color and the
## authored UV layout stay in charge of the read.
static func panel_seam_texture() -> ImageTexture:
	var cache_key := "panel_seam_normal"
	if _texture_cache.has(cache_key):
		return _texture_cache[cache_key]
	var size := 512
	var image := Image.create(size, size, false, Image.FORMAT_RGB8)
	var seams_x := [0.18, 0.42, 0.66, 0.88]
	var seams_y := [0.30, 0.72]
	for y in size:
		var v := float(y) / float(size)
		for x in size:
			var u := float(x) / float(size)
			var groove := 0.0
			var slope_x := 0.0
			var slope_y := 0.0
			for seam in seams_x:
				var d := (u - float(seam)) * float(size)
				groove = maxf(groove, exp(-d * d / 18.0))
				slope_x += clampf(d / 6.0, -1.0, 1.0) * exp(-d * d / 32.0)
			for seam in seams_y:
				var d := (v - float(seam)) * float(size)
				groove = maxf(groove, exp(-d * d / 18.0))
				slope_y += clampf(d / 6.0, -1.0, 1.0) * exp(-d * d / 32.0)
			var nx := clampf(0.5 + slope_x * 0.16, 0.0, 1.0)
			var ny := clampf(0.5 + slope_y * 0.16, 0.0, 1.0)
			var nz := clampf(1.0 - groove * 0.22, 0.0, 1.0)
			image.set_pixel(x, y, Color(nx, ny, nz))
	image.generate_mipmaps()
	var texture := ImageTexture.create_from_image(image)
	_texture_cache[cache_key] = texture
	return texture


## Car paint response shared by every vehicle body material: metallic
## flake under a clearcoat layer, panel seam normals, and enough
## specular for the avenue reflection probes to draw a moving
## highlight along the flank. Applied to a duplicate, never to the
## shared kit material.
static func apply_car_paint(mat: StandardMaterial3D) -> StandardMaterial3D:
	mat.metallic = 0.45
	mat.roughness = 0.28
	mat.metallic_specular = 0.9
	mat.clearcoat_enabled = true
	mat.clearcoat = 0.7
	mat.clearcoat_roughness = 0.12
	mat.normal_enabled = true
	mat.normal_texture = panel_seam_texture()
	mat.normal_scale = 0.45
	mat.texture_filter = \
		BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	return mat
