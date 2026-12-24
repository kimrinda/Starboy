class_name StaticOptimizer
extends RefCounted
## Runtime geometry batching for the authored city and actors.
##
## The game builds readable holders first: one holder per building,
## storefront, tree, prop and vehicle, with destruction state children
## such as Cracks, Rubble, InteriorBreach, RuinedShell and Canopy.
## This optimizer then merges mesh surfaces inside the ownership
## boundary that gameplay can move. It never merges across a
## destructible holder, never removes colliders, labels, lights,
## particles, attachments or animated nodes, and never merges a
## skinned surface into a static batch.
##
## Solid materials are canonicalized into a small set of vertex color
## shader variants. Albedo color is baked into COLOR, roughness and
## metalness are bucketed, and emission uses the baked color. Textured
## architecture keeps its texture and UVs. Complex PBR materials with
## normal or roughness maps keep their exact material and only merge
## with identical material instances. Finish shader geometry keeps the
## Edenfall grain, grime and wet response, with base color baked into
## COLOR and no alpha output, so opaque storefronts stay opaque.

const STATE_CHILDREN: Array = [
	"Cracks", "Rubble", "RuinedShell", "InteriorBreach", "Canopy",
]
const MAX_EXPANDED_VERTICES := 420000

static var _material_cache: Dictionary = {}
static var _shader_cache: Dictionary = {}
static var _white_texture: ImageTexture
static var _texture_average_cache: Dictionary = {}
static var _plan_context := ""


static func _white() -> ImageTexture:
	if _white_texture == null:
		var image := Image.create(1, 1, false, Image.FORMAT_RGBA8)
		image.set_pixel(0, 0, Color.WHITE)
		_white_texture = ImageTexture.create_from_image(image)
	return _white_texture


static func _shader(key: String, code: String) -> Shader:
	if _shader_cache.has(key):
		return _shader_cache[key]
	var shader := Shader.new()
	shader.code = code
	_shader_cache[key] = shader
	return shader


static func _bucket(value: float, step: float) -> float:
	return snappedf(value, step)


static func _canonical_material(key: String, params: Dictionary) -> ShaderMaterial:
	if _material_cache.has(key):
		return _material_cache[key]
	var cull_disabled := bool(params.get("cull_disabled", false))
	var unshaded := bool(params.get("unshaded", false))
	var transparent := bool(params.get("transparent", false))
	var alpha_scissor := float(params.get("alpha_scissor", 0.0))
	var triplanar := bool(params.get("triplanar", false))
	var emission_mode := int(params.get("emission_mode", 0))
	var has_albedo := params.get("albedo_texture", null) != null
	var has_normal := params.get("normal_texture", null) != null
	var has_rough_tex := params.get("roughness_texture", null) != null
	var has_metal_tex := params.get("metallic_texture", null) != null
	var has_ao := params.get("ao_texture", null) != null
	var depth_mode := String(params.get("depth_mode", "depth_draw_opaque"))
	var render_modes := "diffuse_burley, specular_schlick_ggx, " + depth_mode
	if cull_disabled:
		render_modes += ", cull_disabled"
	if unshaded:
		render_modes += ", unshaded"
	var variant := "canonical2|%s|alb:%s|nrm:%s|rgh:%s|met:%s|ao:%s|emi:%d|tri:%s|alpha:%s" % [
		render_modes, str(has_albedo), str(has_normal), str(has_rough_tex),
		str(has_metal_tex), str(has_ao), emission_mode, str(triplanar),
		str(alpha_scissor > 0.0 or transparent)]
	var uniforms := ""
	if has_albedo:
		uniforms += "uniform sampler2D albedo_texture : source_color, filter_linear_mipmap_anisotropic, repeat_enable;\n"
	if has_normal:
		uniforms += "uniform sampler2D normal_texture : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;\n"
	if has_rough_tex:
		uniforms += "uniform sampler2D roughness_texture : filter_linear_mipmap_anisotropic, repeat_enable;\n"
	if has_metal_tex:
		uniforms += "uniform sampler2D metallic_texture : filter_linear_mipmap_anisotropic, repeat_enable;\n"
	if has_ao:
		uniforms += "uniform sampler2D ao_texture : filter_linear_mipmap_anisotropic, repeat_enable;\n"
	if emission_mode == 2:
		uniforms += "uniform sampler2D emission_texture : source_color, filter_linear_mipmap_anisotropic, repeat_enable;\n"
	uniforms += """uniform float roughness_value : hint_range(0.03, 1.0) = 0.8;
uniform float metallic_value : hint_range(0.0, 1.0) = 0.0;
uniform float specular_value : hint_range(0.0, 1.0) = 0.5;
uniform float emission_strength : hint_range(0.0, 4.0) = 0.0;
uniform vec4 emission_color : source_color = vec4(1.0);
uniform float alpha_scissor : hint_range(0.0, 1.0) = 0.0;
uniform float normal_scale : hint_range(0.0, 2.0) = 1.0;
uniform float ao_light_affect : hint_range(0.0, 1.0) = 0.0;
uniform int roughness_channel = 0;
uniform int metallic_channel = 0;
uniform int ao_channel = 0;
varying vec4 baked_color;
"""
	if triplanar:
		uniforms += "varying vec3 world_pos;\nvarying vec3 world_normal;\n"
	var vertex_code := "\tbaked_color = COLOR;\n"
	if triplanar:
		vertex_code += "\tworld_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;\n"
		vertex_code += "\tworld_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);\n"
	var helpers := ""
	if has_rough_tex or has_metal_tex or has_ao:
		helpers = """float channel_value(vec4 value, int channel) {
	if (channel == 1) return value.g;
	if (channel == 2) return value.b;
	if (channel == 3) return value.a;
	return value.r;
}
"""
	var body := ""
	if triplanar:
		body += """	vec3 blend = pow(abs(world_normal), vec3(1.35));
	blend /= max(blend.x + blend.y + blend.z, 0.0001);
	float tri_scale = max(baked_color.a * 0.5, 0.01);
	vec2 uv_x = world_pos.zy * tri_scale;
	vec2 uv_y = world_pos.xz * tri_scale;
	vec2 uv_z = world_pos.xy * tri_scale;
"""
	if has_albedo:
		if triplanar:
			body += "\tvec4 tex = texture(albedo_texture, uv_x) * blend.x + texture(albedo_texture, uv_y) * blend.y + texture(albedo_texture, uv_z) * blend.z;\n"
		else:
			body += "\tvec4 tex = texture(albedo_texture, UV);\n"
	else:
		body += "\tvec4 tex = vec4(1.0);\n"
	body += "\tvec4 color = tex * vec4(baked_color.rgb, 1.0);\n"
	body += "\tALBEDO = color.rgb;\n"
	if transparent or alpha_scissor > 0.0:
		# Opaque merged geometry never writes ALPHA, so it cannot
		# fall into the transparent pipeline by accident. Triplanar
		# plans are opaque only; their baked alpha carries UV scale.
		body += "\tALPHA = tex.a * baked_color.a;\n"
		if alpha_scissor > 0.0 and not transparent:
			body += "\tALPHA_SCISSOR_THRESHOLD = alpha_scissor;\n"
	var rough_expr := "roughness_value"
	if has_rough_tex:
		if triplanar:
			body += "\tfloat rough_tex = channel_value(texture(roughness_texture, uv_x), roughness_channel) * blend.x + channel_value(texture(roughness_texture, uv_y), roughness_channel) * blend.y + channel_value(texture(roughness_texture, uv_z), roughness_channel) * blend.z;\n"
		else:
			body += "\tfloat rough_tex = channel_value(texture(roughness_texture, UV), roughness_channel);\n"
		rough_expr = "roughness_value * rough_tex"
	var metal_expr := "metallic_value"
	if has_metal_tex:
		if triplanar:
			body += "\tfloat metal_tex = channel_value(texture(metallic_texture, uv_x), metallic_channel) * blend.x + channel_value(texture(metallic_texture, uv_y), metallic_channel) * blend.y + channel_value(texture(metallic_texture, uv_z), metallic_channel) * blend.z;\n"
		else:
			body += "\tfloat metal_tex = channel_value(texture(metallic_texture, UV), metallic_channel);\n"
		metal_expr = "metallic_value * metal_tex"
	body += "\tROUGHNESS = clamp(%s, 0.03, 1.0);\n" % rough_expr
	body += "\tMETALLIC = clamp(%s, 0.0, 1.0);\n" % metal_expr
	body += "\tSPECULAR = specular_value;\n"
	if has_normal:
		if triplanar:
			body += "\tvec3 normal_tex = texture(normal_texture, uv_x).rgb * blend.x + texture(normal_texture, uv_y).rgb * blend.y + texture(normal_texture, uv_z).rgb * blend.z;\n"
		else:
			body += "\tvec3 normal_tex = texture(normal_texture, UV).rgb;\n"
		body += "\tNORMAL_MAP = normal_tex;\n\tNORMAL_MAP_DEPTH = normal_scale;\n"
	if has_ao:
		if triplanar:
			body += "\tfloat ao_tex = channel_value(texture(ao_texture, uv_x), ao_channel) * blend.x + channel_value(texture(ao_texture, uv_y), ao_channel) * blend.y + channel_value(texture(ao_texture, uv_z), ao_channel) * blend.z;\n"
		else:
			body += "\tfloat ao_tex = channel_value(texture(ao_texture, UV), ao_channel);\n"
		body += "\tAO = ao_tex;\n\tAO_LIGHT_AFFECT = ao_light_affect;\n"
	if emission_mode == 1:
		body += "\tEMISSION = baked_color.rgb * emission_strength;\n"
	elif emission_mode == 2:
		if triplanar:
			body += "\tvec3 emission_tex = texture(emission_texture, uv_x).rgb * blend.x + texture(emission_texture, uv_y).rgb * blend.y + texture(emission_texture, uv_z).rgb * blend.z;\n"
		else:
			body += "\tvec3 emission_tex = texture(emission_texture, UV).rgb;\n"
		body += "\tEMISSION = emission_tex * emission_strength;\n"
	var code := "shader_type spatial;\nrender_mode %s;\n%s%svoid vertex() {\n%s}\nvoid fragment() {\n%s}\n" % [
		render_modes, uniforms, helpers, vertex_code, body]
	var mat := ShaderMaterial.new()
	mat.shader = _shader(variant, code)
	mat.render_priority = int(params.get("render_priority", 0))
	for param_name in ["albedo_texture", "normal_texture", "roughness_texture",
			"metallic_texture", "ao_texture", "emission_texture"]:
		if params.get(param_name, null) != null:
			mat.set_shader_parameter(param_name, params[param_name])
	mat.set_shader_parameter("roughness_value", float(params.get("roughness", 0.85)))
	mat.set_shader_parameter("metallic_value", float(params.get("metallic", 0.0)))
	mat.set_shader_parameter("specular_value", float(params.get("specular", 0.5)))
	mat.set_shader_parameter("emission_strength", float(params.get("emission_strength", 0.0)))
	mat.set_shader_parameter("emission_color", params.get("emission_color", Color.WHITE))
	mat.set_shader_parameter("alpha_scissor", alpha_scissor)
	mat.set_shader_parameter("normal_scale", float(params.get("normal_scale", 1.0)))
	mat.set_shader_parameter("ao_light_affect", float(params.get("ao_light_affect", 0.0)))
	mat.set_shader_parameter("roughness_channel", int(params.get("roughness_channel", 0)))
	mat.set_shader_parameter("metallic_channel", int(params.get("metallic_channel", 0)))
	mat.set_shader_parameter("ao_channel", int(params.get("ao_channel", 0)))
	_material_cache[key] = mat
	return mat


## Foliage keeps wind weight in COLOR.r. The tint moves into COLOR.gba
## so every leaf tint and species layer with one texture, alpha cut,
## wind strength and roughness collapses into one surface per holder.
static func _foliage_material(key: String, albedo_texture: Texture2D,
		alpha_scissor: float, wind_strength: float,
		procedural_weight: float, roughness: float) -> ShaderMaterial:
	if _material_cache.has(key):
		return _material_cache[key]
	var shader := _shader("foliage_baked", """
shader_type spatial;
render_mode cull_disabled, depth_draw_opaque;
uniform sampler2D albedo_texture : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float alpha_scissor : hint_range(0.0, 1.0) = 0.42;
uniform float wind_strength : hint_range(0.0, 2.0) = 1.0;
uniform float procedural_weight : hint_range(0.0, 1.0) = 0.0;
uniform float roughness_value : hint_range(0.0, 1.0) = 0.92;
varying float wind_weight;
varying float flutter_phase;
varying vec3 baked_tint;
void vertex() {
	vec4 world = MODEL_MATRIX * vec4(VERTEX, 1.0);
	float weight = max(COLOR.r, procedural_weight);
	wind_weight = weight;
	baked_tint = vec3(COLOR.g, COLOR.b, COLOR.a);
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
	vec3 leaf = tex.rgb * baked_tint;
	float leaf_lum = dot(leaf, vec3(0.299, 0.587, 0.114));
	leaf = mix(leaf, vec3(leaf_lum), 0.52) * vec3(0.74, 0.88, 0.80);
	ALBEDO = leaf;
	ALPHA = tex.a;
	ALPHA_SCISSOR_THRESHOLD = alpha_scissor;
	ROUGHNESS = roughness_value;
	SPECULAR = 0.24;
}
""")
	var mat := ShaderMaterial.new()
	mat.shader = shader
	mat.set_shader_parameter("albedo_texture",
		albedo_texture if albedo_texture != null else _white())
	mat.set_shader_parameter("alpha_scissor", alpha_scissor)
	mat.set_shader_parameter("wind_strength", wind_strength)
	mat.set_shader_parameter("procedural_weight", procedural_weight)
	mat.set_shader_parameter("roughness_value", roughness)
	_material_cache[key] = mat
	return mat


static func _finish_material(key: String, rough: float, metal: float,
		emission_strength: float, dirt: float, wetness: float,
		surface_class: int) -> ShaderMaterial:
	if _material_cache.has(key):
		return _material_cache[key]
	var shader := _shader("finish_baked", """
shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx, depth_draw_opaque;
uniform float roughness_value : hint_range(0.03, 1.0) = 0.82;
uniform float metallic_value : hint_range(0.0, 1.0) = 0.0;
uniform float emission_strength : hint_range(0.0, 2.0) = 0.0;
uniform float dirt_amount : hint_range(0.0, 1.0) = 0.18;
uniform float wetness_amount : hint_range(0.0, 1.0) = 0.24;
uniform int surface_class = 0;
varying vec3 world_pos;
varying vec4 baked_color;
void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	baked_color = COLOR;
}
float finish_hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}
void fragment() {
	float grain = finish_hash(floor(world_pos.xz * 7.0) + floor(world_pos.yy * 3.0));
	float grime = clamp(dirt_amount * (0.45 + grain * 0.75)
		+ max(0.0, 1.4 - world_pos.y) * dirt_amount * 0.16, 0.0, 0.72);
	vec3 albedo = baked_color.rgb;
	albedo = mix(albedo, albedo * vec3(0.62, 0.60, 0.58), grime);
	float wet = wetness_amount;
	if (surface_class == 5) {
		wet = clamp(wet + 0.18 * smoothstep(0.35, 0.9, grain), 0.0, 1.0);
	}
	ALBEDO = albedo * mix(1.0, 0.72, wet * 0.55);
	ROUGHNESS = clamp(roughness_value - wet * 0.46 + grime * 0.12, 0.05, 1.0);
	METALLIC = metallic_value;
	SPECULAR = mix(0.32, 0.72, wet);
	EMISSION = baked_color.rgb * emission_strength;
}
""")
	var mat := ShaderMaterial.new()
	mat.shader = shader
	mat.set_shader_parameter("roughness_value", rough)
	mat.set_shader_parameter("metallic_value", metal)
	mat.set_shader_parameter("emission_strength", emission_strength)
	mat.set_shader_parameter("dirt_amount", dirt)
	mat.set_shader_parameter("wetness_amount", wetness)
	mat.set_shader_parameter("surface_class", surface_class)
	_material_cache[key] = mat
	return mat


## Returns [group_key, material, baked_color_multiplier, uv_scale,
## uv_offset]. A null material in the result means keep the exact
## source material; the key then contains its instance id.
static func _param_float(material: ShaderMaterial, param_name: String,
		fallback: float) -> float:
	var value: Variant = material.get_shader_parameter(param_name)
	return float(value) if value != null else fallback


static func _material_plan(source: Material) -> Array:
	if source == null:
		var key := "canonical|white"
		return [key, _canonical_material(key, {"roughness": 0.85}),
			Color.WHITE, Vector2.ONE, Vector2.ZERO, false, 0]
	if source is ShaderMaterial:
		var shader_material := source as ShaderMaterial
		var code := shader_material.shader.code if shader_material.shader != null else ""
		if code.contains("finish_hash"):
			var base: Color = shader_material.get_shader_parameter("base_color")
			if base == null:
				base = Color(0.4, 0.44, 0.49)
			var rough := _bucket(_param_float(shader_material, "roughness_value", 0.0), 0.18)
			var metal := _bucket(_param_float(shader_material, "metallic_value", 0.0), 0.28)
			var emission := _bucket(_param_float(shader_material, "emission_strength", 0.0), 0.25)
			var dirt := _bucket(_param_float(shader_material, "dirt_amount", 0.0), 0.18)
			var wet := _bucket(_param_float(shader_material, "wetness_amount", 0.0), 0.22)
			var surface_class := int(_param_float(shader_material, "surface_class", 0.0))
			if surface_class in [1, 2]:
				# Backing, mullions, brackets and awnings share one
				# finish response. Baked color keeps awning rhythm;
				# a separate roughness surface per storefront does not
				# read at avenue distance.
				rough = 0.5
				metal = 0.28
				dirt = 0.18
				wet = 0.33
				surface_class = 1
			var key := "finish|%.2f|%.2f|%.2f|%.2f|%.2f|%d" % [
				rough, metal, emission, dirt, wet, surface_class]
			return [key, _finish_material(key, rough, metal, emission,
				dirt, wet, surface_class), base, Vector2.ONE, Vector2.ZERO,
				true, 0]
		if code.contains("wind_weight") and code.contains("albedo_tint"):
			var tint: Color = shader_material.get_shader_parameter("albedo_tint")
			if tint == null:
				tint = Color.WHITE
			var foliage_texture: Texture2D = shader_material.get_shader_parameter(
				"albedo_texture")
			var alpha := _bucket(_param_float(shader_material, "alpha_scissor", 0.0), 0.2)
			var wind := _bucket(_param_float(shader_material, "wind_strength", 0.0), 0.5)
			var procedural := _bucket(_param_float(shader_material, "procedural_weight", 0.0), 0.5)
			var foliage_rough := 0.9
			var foliage_key := "foliage|%d|%.2f|%.2f|%.2f|%.2f" % [
				foliage_texture.get_instance_id() if foliage_texture != null else 0,
				alpha, wind, procedural, foliage_rough]
			return [foliage_key, _foliage_material(foliage_key, foliage_texture,
				alpha, wind, procedural, foliage_rough), tint, Vector2.ONE,
				Vector2.ZERO, true, 1]
		return ["shader|" + str(source.get_instance_id()), source,
			Color.WHITE, Vector2.ONE, Vector2.ZERO, true, 0]
	if not (source is StandardMaterial3D):
		return ["material|" + str(source.get_instance_id()), source,
			Color.WHITE, Vector2.ONE, Vector2.ZERO, true, 0]
	var standard := source as StandardMaterial3D
	# Billboard and per vertex shading carry transform or interpolation
	# semantics a merged static surface cannot reproduce. Effects and
	# particles keep their exact material; everything else, including
	# triplanar PBR, normal maps, clearcoat paint and alpha glass,
	# canonicalizes into a small shader variant set.
	if standard.billboard_mode != BaseMaterial3D.BILLBOARD_DISABLED \
			or standard.shading_mode == BaseMaterial3D.SHADING_MODE_PER_VERTEX \
			or (standard.uv1_triplanar
				and standard.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA):
		return ["standard|" + str(source.get_instance_id()), source,
			Color.WHITE, Vector2.ONE, Vector2.ZERO,
			standard.vertex_color_use_as_albedo, 0]
	# Three response buckets are enough at avenue distance and are
	# what let a holder collapse. Glass and paint stay glossy, cloth
	# and stone stay matte, metal trim stays separate from paint.
	# Two roughness responses and binary metal are enough once color
	# and texture carry identity. Finer buckets were the main reason
	# holders still submitted five to twelve surfaces.
	var rough := 0.35 if standard.roughness < 0.5 else 0.8
	var metal := 0.85 if standard.metallic >= 0.65 else 0.0
	var specular := 0.5
	if standard.clearcoat_enabled:
		# Clearcoat paint reads through a tighter highlight. The
		# canonical shader has no second lobe, so paint roughness and
		# specular move into the glossy bucket instead of keeping a
		# unique exact material per car color.
		rough = minf(rough, 0.35)
	var emission_mode := 0
	var emission_strength := 0.0
	var emission_texture: Texture2D = null
	var emission_color := Color.WHITE
	if standard.emission_enabled and standard.emission_energy_multiplier > 0.01:
		emission_strength = _bucket(standard.emission_energy_multiplier, 0.56)
		emission_color = standard.emission
		if standard.emission_texture != null:
			emission_mode = 2
			emission_texture = standard.emission_texture
			# Fold tint luminance into strength. The texture carries
			# the hue, so signage and lit windows merge across tints.
			emission_strength = _bucket(emission_strength * maxf(
				standard.emission.r, maxf(standard.emission.g,
					standard.emission.b)), 0.56)
		else:
			emission_mode = 1
	var alpha_scissor := _bucket(standard.alpha_scissor_threshold, 0.1) \
		if standard.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR else 0.0
	var transparent := standard.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA
	var depth_mode := "depth_draw_opaque"
	if transparent:
		match standard.depth_draw_mode:
			BaseMaterial3D.DEPTH_DRAW_DISABLED:
				depth_mode = "depth_draw_never"
			BaseMaterial3D.DEPTH_DRAW_ALWAYS:
				depth_mode = "depth_draw_always"
	var normal_texture: Texture2D = standard.normal_texture \
		if standard.normal_enabled else null
	var ao_texture: Texture2D = standard.ao_texture if standard.ao_enabled else null
	var roughness_texture: Texture2D = standard.roughness_texture
	var metallic_texture: Texture2D = standard.metallic_texture
	if _plan_context in ["building", "city", "prop", "tree", "vehicle"] \
			and not standard.uv1_triplanar:
		# Albedo and emission carry identity at avenue distance.
		# Normal, roughness, metallic and AO maps split otherwise
		# identical facade and prop surfaces and add texture samples
		# per pixel. Triplanar road PBR keeps its full set, actors
		# keep theirs through the skinned merge context.
		normal_texture = null
		ao_texture = null
		roughness_texture = null
		metallic_texture = null
	var textures := [standard.albedo_texture, emission_texture, normal_texture,
		roughness_texture, metallic_texture, ao_texture]
	var texture_ids: Array = []
	for texture in textures:
		texture_ids.append(texture.get_instance_id() if texture != null else 0)
	var cull_disabled := standard.cull_mode == BaseMaterial3D.CULL_DISABLED
	var unshaded := standard.shading_mode == BaseMaterial3D.SHADING_MODE_UNSHADED
	var normal_scale := _bucket(standard.normal_scale, 0.5)
	var ao_light := _bucket(standard.ao_light_affect, 0.5)
	var key := "canonical|%s|%.2f|%.2f|%.2f|%d|%.2f|%s|%.2f|%s|%s|%s|%s|%.2f|%.2f|%d|%d|%d|%d" % [
		",".join(texture_ids.map(func(id): return str(id))), rough, metal,
		specular, emission_mode, emission_strength,
		"",
		alpha_scissor, str(cull_disabled), str(unshaded), str(transparent),
		depth_mode + ("|tri" if standard.uv1_triplanar else ""),
		normal_scale, ao_light, int(standard.roughness_texture_channel),
		int(standard.metallic_texture_channel), int(standard.ao_texture_channel),
		standard.render_priority]
	var params := {
		"roughness": rough, "metallic": metal, "specular": specular,
		"emission_strength": emission_strength, "emission_mode": emission_mode,
		"emission_color": emission_color, "alpha_scissor": alpha_scissor,
		"cull_disabled": cull_disabled, "unshaded": unshaded,
		"transparent": transparent, "depth_mode": depth_mode,
		"triplanar": standard.uv1_triplanar, "normal_scale": normal_scale,
		"ao_light_affect": ao_light,
		"roughness_channel": int(standard.roughness_texture_channel),
		"metallic_channel": int(standard.metallic_texture_channel),
		"ao_channel": int(standard.ao_texture_channel),
		"render_priority": standard.render_priority,
		"albedo_texture": standard.albedo_texture,
		"emission_texture": emission_texture, "normal_texture": normal_texture,
		"roughness_texture": roughness_texture,
		"metallic_texture": metallic_texture, "ao_texture": ao_texture,
	}
	return [key, _canonical_material(key, params), standard.albedo_color,
		Vector2(standard.uv1_scale.x, standard.uv1_scale.y),
		Vector2(standard.uv1_offset.x, standard.uv1_offset.y),
		standard.vertex_color_use_as_albedo,
		2 if standard.uv1_triplanar else 0,
		(1 if transparent else 0) | (2 if emission_mode > 0 else 0)]


static func _texture_average(texture: Texture2D) -> Color:
	if texture == null:
		return Color.WHITE
	var id := texture.get_instance_id()
	if _texture_average_cache.has(id):
		return _texture_average_cache[id]
	var result := Color.WHITE
	var image := texture.get_image()
	if image != null and not image.is_empty():
		image = image.duplicate() as Image
		if image.is_compressed():
			image.decompress()
		image.convert(Image.FORMAT_RGBA8)
		image.resize(8, 8, Image.INTERPOLATE_BILINEAR)
		var sum := Color(0, 0, 0, 0)
		for y in 8:
			for x in 8:
				sum += image.get_pixel(x, y)
		result = sum / 64.0
		result.a = 1.0
	_texture_average_cache[id] = result
	return result


## Far and small-detail plan: texture identity is replaced by its
## average color baked into COLOR. Response, transparency, alpha cut
## and emission survive, so a far facade, trunk, planter or bench
## keeps hue and grounding while merging with every other solid
## surface of the same response. Signage and triplanar road plans are
## never passed here by callers.
static func _coarse_plan(source: Material, plan: Array,
		flatten_mode: int = 0) -> Array:
	if not (source is StandardMaterial3D):
		return plan
	var standard := source as StandardMaterial3D
	if standard.billboard_mode != BaseMaterial3D.BILLBOARD_DISABLED \
			or standard.shading_mode == BaseMaterial3D.SHADING_MODE_PER_VERTEX:
		return plan
	var rough := 0.35 if standard.roughness < 0.5 else 0.8
	var metal := 0.85 if standard.metallic >= 0.65 else 0.0
	var transparent := standard.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA
	if flatten_mode == 1:
		# Tree, prop and chunk detail: one matte solid response.
		# Glass keeps the glossy bucket, emission keeps its group.
		rough = 0.35 if transparent else 0.8
		metal = 0.0
	elif flatten_mode == 2:
		# Vehicle: paint and glass stay glossy, tire and interior
		# stay matte, metal trim folds into paint response.
		metal = 0.0
	var alpha_scissor := _bucket(standard.alpha_scissor_threshold, 0.1) \
		if standard.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR else 0.0
	var emission_mode := 0
	var emission_strength := 0.0
	if standard.emission_enabled and standard.emission_energy_multiplier > 0.01:
		emission_mode = 1
		emission_strength = _bucket(standard.emission_energy_multiplier, 0.56)
	var baked := standard.albedo_color
	if standard.albedo_texture != null:
		# Vehicle paint atlases average to muddy brown and would
		# multiply every car tint into the same blob. Paint identity
		# is the tint; glass, trim and lights are separate geometry.
		if "paint" not in standard.albedo_texture.resource_path.to_lower():
			var avg := _texture_average(standard.albedo_texture)
			baked = Color(baked.r * avg.r, baked.g * avg.g, baked.b * avg.b, baked.a)
	if emission_mode == 1 and standard.emission_texture != null:
		# Lit window and sign hue moves into baked color, which the
		# canonical shader also uses as emission color. Albedo becomes
		# the emission average at far distance, where the window grid
		# is below one pixel per cell anyway.
		var eavg := _texture_average(standard.emission_texture)
		var hue := Color(standard.emission.r * eavg.r,
			standard.emission.g * eavg.g, standard.emission.b * eavg.b, baked.a)
		if hue.r + hue.g + hue.b > 0.03:
			baked = hue
	var cull_disabled := standard.cull_mode == BaseMaterial3D.CULL_DISABLED
	var unshaded := standard.shading_mode == BaseMaterial3D.SHADING_MODE_UNSHADED
	var depth_mode := "depth_draw_opaque"
	if transparent:
		match standard.depth_draw_mode:
			BaseMaterial3D.DEPTH_DRAW_DISABLED:
				depth_mode = "depth_draw_never"
			BaseMaterial3D.DEPTH_DRAW_ALWAYS:
				depth_mode = "depth_draw_always"
	var key := "coarse|%.2f|%.2f|%d|%.2f|%.2f|%s|%s|%s|%s" % [
		rough, metal, emission_mode, emission_strength, alpha_scissor,
		str(cull_disabled), str(unshaded), str(transparent), depth_mode]
	var params := {
		"roughness": rough, "metallic": metal, "specular": 0.5,
		"emission_strength": emission_strength,
		"emission_mode": emission_mode, "alpha_scissor": alpha_scissor,
		"cull_disabled": cull_disabled, "unshaded": unshaded,
		"transparent": transparent, "depth_mode": depth_mode,
	}
	return [key, _canonical_material(key, params), baked,
		Vector2.ONE, Vector2.ZERO, false, 0,
		(1 if transparent else 0) | (2 if emission_mode > 0 else 0)]


static func _should_coarsen(source: Material, plan: Array,
		holder_kind: String, chunked: bool, visibility_end: float,
		force_coarse: bool) -> bool:
	if not (source is StandardMaterial3D):
		return false
	var standard := source as StandardMaterial3D
	if standard.uv1_triplanar:
		# Road and sidewalk triplanar PBR keeps its texture set.
		# Building far LOD and small prop concrete fold to average
		# color like every other coarse surface.
		return force_coarse or holder_kind in ["tree", "prop"]
	var has_texture := standard.albedo_texture != null \
		or standard.emission_texture != null \
		or standard.normal_texture != null
	if not has_texture:
		return false
	# Signage atlas text must stay textured at every distance where
	# the sign itself is visible.
	for texture in [standard.albedo_texture, standard.emission_texture]:
		if texture != null and "signage" in texture.resource_path.to_lower():
			return false
	if force_coarse:
		return true
	if holder_kind in ["tree", "prop"]:
		return true
	# Vehicle paint atlases carry windows, trim and lights in the
	# texture. Coarsening them turned the fleet into brown blobs in
	# staging, so vehicle bodies keep albedo and emission identity
	# and only lose detail maps through the canonical plan.
	if chunked and holder_kind == "city" and visibility_end <= 230.0:
		return true
	return false


static func _surface_material(node: MeshInstance3D, mesh: Mesh,
		surface: int) -> Material:
	if node != null and node.material_override != null:
		return node.material_override
	if node != null:
		var override := node.get_surface_override_material(surface)
		if override != null:
			return override
	return mesh.surface_get_material(surface)


static func _new_group(material: Material, cast_shadow: int,
		visibility_end: float, visibility_begin: float) -> Dictionary:
	return {
		"material": material, "cast_shadow": cast_shadow,
		"visibility_end": visibility_end,
		"visibility_begin": visibility_begin,
		"vertices": PackedVector3Array(), "normals": PackedVector3Array(),
		"tangents": PackedFloat32Array(), "uvs": PackedVector2Array(),
		"colors": PackedColorArray(), "indices": PackedInt32Array(),
		"bones": PackedInt32Array(), "weights": PackedFloat32Array(),
		"skinned": false,
	}


static func _append_surface(group: Dictionary, mesh: Mesh, surface: int,
		transform: Transform3D, plan: Array, skinned: bool) -> bool:
	var arrays := mesh.surface_get_arrays(surface)
	if arrays.is_empty() or arrays[Mesh.ARRAY_VERTEX] == null:
		return false
	var source_vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	if source_vertices.is_empty():
		return false
	var vertices: PackedVector3Array = group["vertices"]
	if vertices.size() + source_vertices.size() > MAX_EXPANDED_VERTICES:
		return false
	var normals: PackedVector3Array = group["normals"]
	var tangents: PackedFloat32Array = group["tangents"]
	var uvs: PackedVector2Array = group["uvs"]
	var colors: PackedColorArray = group["colors"]
	var indices: PackedInt32Array = group["indices"]
	var bones: PackedInt32Array = group["bones"]
	var weights: PackedFloat32Array = group["weights"]
	var source_normals: Variant = arrays[Mesh.ARRAY_NORMAL]
	var source_tangents: Variant = arrays[Mesh.ARRAY_TANGENT]
	var source_uvs: Variant = arrays[Mesh.ARRAY_TEX_UV]
	var source_colors: Variant = arrays[Mesh.ARRAY_COLOR]
	var source_bones: Variant = arrays[Mesh.ARRAY_BONES]
	var source_weights: Variant = arrays[Mesh.ARRAY_WEIGHTS]
	var baked: Color = plan[2]
	var uv_scale: Vector2 = plan[3]
	var uv_offset: Vector2 = plan[4]
	var use_existing_color := bool(plan[5]) if plan.size() > 5 else false
	var color_mode := int(plan[6]) if plan.size() > 6 else 0
	var normal_basis := transform.basis.inverse().transposed()
	var base_index := vertices.size()
	for i in source_vertices.size():
		vertices.append(transform * source_vertices[i])
		var normal := Vector3.UP
		if source_normals is PackedVector3Array and i < source_normals.size():
			normal = source_normals[i]
		normals.append((normal_basis * normal).normalized())
		if source_tangents is PackedFloat32Array \
				and i * 4 + 3 < source_tangents.size():
			var tangent := Vector3(source_tangents[i * 4],
				source_tangents[i * 4 + 1], source_tangents[i * 4 + 2])
			tangent = (transform.basis * tangent).normalized()
			tangents.append(tangent.x)
			tangents.append(tangent.y)
			tangents.append(tangent.z)
			tangents.append(source_tangents[i * 4 + 3]
				* signf(transform.basis.determinant()))
		else:
			var fallback := normal.cross(Vector3.UP)
			if fallback.length() < 0.01:
				fallback = normal.cross(Vector3.RIGHT)
			fallback = fallback.normalized()
			tangents.append(fallback.x)
			tangents.append(fallback.y)
			tangents.append(fallback.z)
			tangents.append(1.0)
		var uv := Vector2.ZERO
		if source_uvs is PackedVector2Array and i < source_uvs.size():
			uv = source_uvs[i]
		uvs.append(Vector2(uv.x * uv_scale.x + uv_offset.x,
			uv.y * uv_scale.y + uv_offset.y))
		var color := baked
		var existing := Color.WHITE
		var has_existing: bool = source_colors is PackedColorArray and i < source_colors.size()
		if has_existing:
			existing = source_colors[i]
		if color_mode == 1:
			# Foliage: wind weight stays in red, tint moves to gba.
			color = Color(existing.r if has_existing else 0.0,
				baked.r, baked.g, baked.b)
		elif color_mode == 2:
			# Triplanar PBR: albedo tint in rgb, world UV scale in
			# alpha, so concrete and stone variants with different
			# tile sizes still merge into one surface.
			if use_existing_color and has_existing:
				color = Color(baked.r * existing.r, baked.g * existing.g,
					baked.b * existing.b, uv_scale.x * 2.0)
			else:
				color = Color(baked.r, baked.g, baked.b, uv_scale.x * 2.0)
		elif use_existing_color and has_existing:
			# Exact shader materials use COLOR as data, notably wind
			# weight in red. Their plan baked color is white, so this
			# multiplication preserves it. Vertex color architecture
			# multiplies albedo by COLOR.
			color = Color(baked.r * existing.r, baked.g * existing.g,
				baked.b * existing.b, baked.a * existing.a)
		colors.append(color)
		if skinned:
			if source_bones is PackedInt32Array:
				for bone_i in 4:
					var at := i * 4 + bone_i
					bones.append(source_bones[at] if at < source_bones.size() else 0)
			else:
				for bone_i in 4:
					bones.append(0)
			if source_weights is PackedFloat32Array:
				for weight_i in 4:
					var at := i * 4 + weight_i
					weights.append(source_weights[at] if at < source_weights.size() else 0.0)
			else:
				weights.append(1.0)
				weights.append(0.0)
				weights.append(0.0)
				weights.append(0.0)
	var source_indices: Variant = arrays[Mesh.ARRAY_INDEX]
	if source_indices is PackedInt32Array and not source_indices.is_empty():
		var flip := transform.basis.determinant() < 0.0
		for tri in range(0, source_indices.size() - 2, 3):
			var a := base_index + int(source_indices[tri])
			var b := base_index + int(source_indices[tri + 1])
			var c := base_index + int(source_indices[tri + 2])
			if flip:
				indices.append(a)
				indices.append(c)
				indices.append(b)
			else:
				indices.append(a)
				indices.append(b)
				indices.append(c)
	else:
		for i in range(0, source_vertices.size() - 2, 3):
			indices.append(base_index + i)
			indices.append(base_index + i + 1)
			indices.append(base_index + i + 2)
	group["vertices"] = vertices
	group["normals"] = normals
	group["tangents"] = tangents
	group["uvs"] = uvs
	group["colors"] = colors
	group["indices"] = indices
	group["bones"] = bones
	group["weights"] = weights
	group["skinned"] = skinned
	return true


static func _groups_to_mesh(groups: Dictionary) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	for key in groups.keys():
		var group: Dictionary = groups[key]
		if (group["vertices"] as PackedVector3Array).is_empty():
			continue
		var arrays: Array = []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = group["vertices"]
		arrays[Mesh.ARRAY_NORMAL] = group["normals"]
		arrays[Mesh.ARRAY_TANGENT] = group["tangents"]
		arrays[Mesh.ARRAY_TEX_UV] = group["uvs"]
		arrays[Mesh.ARRAY_COLOR] = group["colors"]
		arrays[Mesh.ARRAY_INDEX] = group["indices"]
		if bool(group.get("skinned", false)):
			arrays[Mesh.ARRAY_BONES] = group["bones"]
			arrays[Mesh.ARRAY_WEIGHTS] = group["weights"]
		var surface_index := mesh.get_surface_count()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		mesh.surface_set_material(surface_index, group["material"])
	return mesh


static func _relative_transform(root: Node3D, node: Node3D) -> Transform3D:
	var result := Transform3D.IDENTITY
	var cursor: Node = node
	while cursor != null and cursor != root:
		if cursor is Node3D:
			result = (cursor as Node3D).transform * result
		cursor = cursor.get_parent()
	return result


static func _has_preserved_child(node: Node) -> bool:
	for child in node.get_children():
		if child is MeshInstance3D or child is MultiMeshInstance3D:
			continue
		return true
	return false


static func _is_animated_or_preserved(node: Node, preserved: Dictionary) -> bool:
	var cursor: Node = node
	while cursor != null:
		if preserved.has(cursor.get_instance_id()):
			return true
		if cursor.has_meta("no_merge") and bool(cursor.get_meta("no_merge")):
			return true
		cursor = cursor.get_parent()
	return false


static func _cast_for_city(node: GeometryInstance3D, holder_kind: String,
		partition: String) -> int:
	var node_name := String(node.name).to_lower()
	var path := String(node.get_path()).to_lower()
	if partition in ["Cracks", "InteriorBreach"]:
		return GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if partition in ["Rubble", "RuinedShell"]:
		return GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	if holder_kind == "building":
		# One shadow proxy per building carries the mass shadow.
		return GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if holder_kind == "tree":
		return GeometryInstance3D.SHADOW_CASTING_SETTING_ON \
			if partition == "Canopy" or "canopy" in path or "leaf" in node_name \
			else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if holder_kind == "prop":
		# Storefronts, signs, lamps, benches, cones, hydrants and
		# barriers do not need individual shadow submission. Large
		# stalls and shelters keep a grounding shadow through their
		# merged holder when the source AABB is substantial.
		if node is MeshInstance3D:
			var size := (node as MeshInstance3D).get_aabb().size
			var scale := (node as Node3D).global_transform.basis.get_scale()
			size = Vector3(absf(size.x * scale.x), absf(size.y * scale.y),
				absf(size.z * scale.z))
			if size.y >= 3.2 and size.x * size.z >= 8.0:
				return GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		return GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if holder_kind == "city" and node.visibility_range_end > 0.0 \
			and node.visibility_range_end <= 200.0:
		# Chunk detail grounding comes from building proxies,
		# trees, vehicles and actors. Small chunk props casting
		# split every shared material into cast and no-cast
		# surfaces and doubled shadow submission.
		return GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if "skyline" in path or "backdrop" in path or "road" in path \
			or "sidewalk" in path or "marking" in path or "plaza" in path \
			or "sign" in node_name or "label" in node_name \
			or "lamp" in node_name or "mullion" in node_name \
			or "bracket" in node_name or "awning" in path:
		return GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return node.cast_shadow


static func _has_blend_shapes(mesh: Mesh) -> bool:
	return mesh is ArrayMesh and (mesh as ArrayMesh).get_blend_shape_count() > 0


static func _collect_sources(root: Node, preserved: Dictionary,
		excluded_roots: Dictionary) -> Array:
	var sources: Array = []
	var stack: Array = [root]
	while not stack.is_empty():
		var node: Node = stack.pop_back()
		if node != root and excluded_roots.has(node.get_instance_id()):
			continue
		for child in node.get_children():
			stack.append(child)
		if node == root:
			continue
		if not (node is MeshInstance3D or node is MultiMeshInstance3D):
			continue
		if _is_animated_or_preserved(node, preserved):
			continue
		if node is MeshInstance3D:
			var mesh_instance := node as MeshInstance3D
			if mesh_instance.mesh == null or mesh_instance.skin != null \
					or _has_blend_shapes(mesh_instance.mesh):
				continue
			if _has_preserved_child(mesh_instance):
				continue
		else:
			var multi := node as MultiMeshInstance3D
			if multi.multimesh == null or multi.multimesh.mesh == null \
					or _has_blend_shapes(multi.multimesh.mesh):
				continue
			if _has_preserved_child(multi):
				continue
		sources.append(node)
	return sources


static func _partition_for(holder: Node3D, node: Node) -> Node3D:
	var cursor: Node = node
	while cursor != null and cursor.get_parent() != holder:
		cursor = cursor.get_parent()
	if cursor is Node3D and String(cursor.name) in STATE_CHILDREN:
		return cursor as Node3D
	return holder


static func _merge_sources_into(partition_root: Node3D, sources: Array,
		holder_kind: String, chunked: bool, options: Dictionary = {}) -> Dictionary:
	var force_coarse := bool(options.get("force_coarse", false))
	var remove_sources := bool(options.get("remove_sources", true))
	var end_override := float(options.get("visibility_end_override", -1.0))
	var begin_override := float(options.get("visibility_begin_override", -1.0))
	var margin_override := float(options.get("visibility_margin_override", 6.0))
	_plan_context = holder_kind
	var groups: Dictionary = {}
	var removed: Array = []
	for node in sources:
		var geo := node as GeometryInstance3D
		var partition := String(partition_root.name) \
			if String(partition_root.name) in STATE_CHILDREN else "Main"
		var cast_shadow := _cast_for_city(geo, holder_kind, partition) \
			if holder_kind != "" else geo.cast_shadow
		var visibility_end := geo.visibility_range_end
		if visibility_end <= 0.0:
			visibility_end = 280.0
		if holder_kind == "tree":
			# Far canopy detail is the first thing the avenue can
			# lose. Trunk and canopy share the cap so no floating
			# crown remains, and skyline mass carries the terminus.
			visibility_end = minf(visibility_end, 175.0)
		var visibility_begin := geo.visibility_range_begin
		if end_override > 0.0:
			visibility_end = minf(visibility_end, end_override) \
				if not force_coarse else end_override
		if begin_override >= 0.0:
			visibility_begin = begin_override
		if holder_kind != "building" and begin_override < 0.0:
			# Authored detail ranges cluster at 150, 160, 170 and
			# 180 m. Each exact value split otherwise identical
			# chunk surfaces. Bucket to a small ladder, rounding
			# detail down a few metres rather than extending it
			# into the frustum. Mass ranges at 280 and 340 stay.
			if visibility_end <= 140.0:
				visibility_end = 120.0
			elif visibility_end <= 190.0:
				visibility_end = 160.0
			elif visibility_end <= 230.0:
				visibility_end = 200.0
			elif visibility_end <= 260.0:
				visibility_end = 240.0
		var mesh: Mesh = null
		var instance_transforms: Array = []
		if node is MeshInstance3D:
			mesh = (node as MeshInstance3D).mesh
			instance_transforms.append(_relative_transform(partition_root,
				node as Node3D))
		else:
			var multi := node as MultiMeshInstance3D
			mesh = multi.multimesh.mesh
			var base := _relative_transform(partition_root, multi)
			for instance_i in multi.multimesh.instance_count:
				instance_transforms.append(base
					* multi.multimesh.get_instance_transform(instance_i))
		var all_appended := true
		for surface in mesh.get_surface_count():
			var source_material := _surface_material(
				node as MeshInstance3D if node is MeshInstance3D else null,
				mesh, surface)
			if node is MultiMeshInstance3D \
					and (node as MultiMeshInstance3D).material_override != null:
				source_material = (node as MultiMeshInstance3D).material_override
			var plan := _material_plan(source_material)
			if _should_coarsen(source_material, plan, holder_kind,
					chunked, visibility_end, force_coarse):
				var flatten_mode := 0
				if holder_kind in ["tree", "prop", "city"]:
					flatten_mode = 1
				elif holder_kind == "vehicle":
					flatten_mode = 2
				plan = _coarse_plan(source_material, plan, flatten_mode)
			var surface_cast := cast_shadow
			if holder_kind == "vehicle":
				var plan_flags := int(plan[7]) if plan.size() > 7 else 0
				# Paint and trim cast. Glass and lit lamps do not need
				# shadow submission and would double the car shadow.
				if plan_flags != 0:
					surface_cast = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			for instance_transform in instance_transforms:
				var chunk_key := ""
				if chunked:
					var center: Vector3 = instance_transform.origin
					# One avenue-wide chunk across x: both
					# sidewalks are in frame whenever the camera
					# looks down the avenue, and splitting east
					# from west doubled every shared material
					# surface. Skyline beyond x 40 stays separate.
					chunk_key = "|chunk:%d:%d" % [
						int(floor((center.x + 40.0) / 80.0)),
						int(floor(center.z / 80.0))]
				var key := "%s|cast:%d|vis:%.0f:%.0f%s" % [
					String(plan[0]), surface_cast, visibility_end,
					visibility_begin, chunk_key]
				if not groups.has(key):
					groups[key] = _new_group(plan[1], surface_cast,
						visibility_end, visibility_begin)
					groups[key]["chunk_key"] = chunk_key
				if not _append_surface(groups[key], mesh, surface,
						instance_transform, plan, false):
					all_appended = false
		if all_appended:
			removed.append(node)
	if groups.is_empty():
		return {"removed": 0, "surfaces": 0}
	# One merged node per cast and visibility bucket. Surfaces inside
	# it are the canonical material groups for that bucket.
	var buckets: Dictionary = {}
	for key in groups.keys():
		var group: Dictionary = groups[key]
		var bucket_key := "%d|%.0f|%.0f|%s" % [int(group["cast_shadow"]),
			float(group["visibility_end"]), float(group["visibility_begin"]),
			String(group.get("chunk_key", ""))]
		if not buckets.has(bucket_key):
			buckets[bucket_key] = {}
		buckets[bucket_key][key] = group
	var surface_count := 0
	var first_merged: MeshInstance3D = null
	for bucket_key in buckets.keys():
		var bucket: Dictionary = buckets[bucket_key]
		var first: Dictionary = bucket[bucket.keys()[0]]
		var merged := MeshInstance3D.new()
		merged.name = "MergedStatic"
		merged.mesh = _groups_to_mesh(bucket)
		merged.cast_shadow = int(first["cast_shadow"])
		merged.visibility_range_end = float(first["visibility_end"])
		merged.visibility_range_begin = float(first["visibility_begin"])
		merged.visibility_range_end_margin = margin_override
		merged.visibility_range_begin_margin = margin_override
		merged.set_meta("authored_visibility_end",
			float(first["visibility_end"]))
		merged.set_meta("authored_visibility_margin", margin_override)
		partition_root.add_child(merged)
		if first_merged == null:
			first_merged = merged
		surface_count += merged.mesh.get_surface_count()
	_plan_context = ""
	if remove_sources:
		for node in removed:
			(node as Node).queue_free()
	return {"removed": removed.size(), "surfaces": surface_count,
		"node": first_merged}


static func merge_holder(holder: Node3D, holder_kind: String,
		preserved_nodes: Array = []) -> Dictionary:
	if holder == null:
		return {"removed": 0, "surfaces": 0}
	var preserved: Dictionary = {}
	for node in preserved_nodes:
		if node is Node:
			preserved[node.get_instance_id()] = true
	var sources := _collect_sources(holder, preserved, {})
	var by_partition: Dictionary = {}
	for node in sources:
		var partition := _partition_for(holder, node)
		var key := str(partition.get_instance_id())
		if not by_partition.has(key):
			by_partition[key] = {"root": partition, "sources": []}
		by_partition[key]["sources"].append(node)
	var total := {"removed": 0, "surfaces": 0}
	for key in by_partition.keys():
		var part: Dictionary = by_partition[key]
		if holder_kind == "building" and part["root"] == holder:
			# Far facade LOD: same silhouette and hue, texture
			# identity folded into baked average color, so a tower
			# past 80 m submits a handful of solid surfaces instead
			# of one per facade texture. Full detail ends at the
			# same distance with zero margin, so the two copies
			# never double submit. State partitions and the
			# shadow proxy are untouched, destruction still owns
			# the holder transform for both copies.
			_merge_sources_into(part["root"], part["sources"],
				holder_kind, false, {"force_coarse": true,
					"remove_sources": false,
					"visibility_begin_override": 80.0,
					"visibility_end_override": 340.0,
					"visibility_margin_override": 0.0})
			var lod_result := _merge_sources_into(part["root"],
				part["sources"], holder_kind, false,
				{"visibility_end_override": 80.0,
					"visibility_margin_override": 0.0})
			total["removed"] += int(lod_result["removed"])
			total["surfaces"] += int(lod_result["surfaces"])
			continue
		var result := _merge_sources_into(part["root"], part["sources"],
			holder_kind, false)
		total["removed"] += int(result["removed"])
		total["surfaces"] += int(result["surfaces"])
	return total


static func merge_static_root(root: Node3D, cast_shadow: int = -1,
		preserved_nodes: Array = [], holder_kind: String = "") -> Dictionary:
	if root == null:
		return {"removed": 0, "surfaces": 0}
	var preserved: Dictionary = {}
	for node in preserved_nodes:
		if node is Node:
			preserved[node.get_instance_id()] = true
	var sources := _collect_sources(root, preserved, {})
	if cast_shadow >= 0:
		for node in sources:
			(node as GeometryInstance3D).cast_shadow = cast_shadow
	return _merge_sources_into(root, sources, holder_kind, false)


## Merge one skinned mesh instance in place. Bone indices, weights,
## tangents and UVs are preserved; only material surfaces collapse.
static func merge_skinned_mesh(node: MeshInstance3D) -> int:
	if node == null or node.mesh == null:
		return 0
	var groups: Dictionary = {}
	for surface in node.mesh.get_surface_count():
		var plan := _material_plan(_surface_material(node, node.mesh, surface))
		var key := String(plan[0])
		if not groups.has(key):
			groups[key] = _new_group(plan[1], node.cast_shadow,
				node.visibility_range_end, node.visibility_range_begin)
		_append_surface(groups[key], node.mesh, surface,
			Transform3D.IDENTITY, plan, true)
	if groups.is_empty():
		return 0
	node.mesh = _groups_to_mesh(groups)
	node.material_override = null
	for surface in node.mesh.get_surface_count():
		node.set_surface_override_material(surface, null)
	return node.mesh.get_surface_count()


static func merge_actor(root: Node) -> int:
	var surfaces := 0
	var stack: Array = [root]
	while not stack.is_empty():
		var node: Node = stack.pop_back()
		for child in node.get_children():
			stack.append(child)
		if node is MeshInstance3D and (node as MeshInstance3D).skin != null:
			(node as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
			surfaces += merge_skinned_mesh(node as MeshInstance3D)
	return surfaces


static func _add_building_shadow_proxy(holder: Node3D,
		footprint: Vector2, height: float) -> void:
	if holder.get_node_or_null("BuildingShadowProxy") != null:
		return
	var mesh := BoxMesh.new()
	mesh.size = Vector3(maxf(footprint.x * 0.92, 1.0),
		maxf(height * 0.96, 1.0), maxf(footprint.y * 0.92, 1.0))
	var proxy := MeshInstance3D.new()
	proxy.name = "BuildingShadowProxy"
	proxy.mesh = mesh
	proxy.position = Vector3(0.0, height * 0.48, 0.0)
	proxy.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	proxy.visibility_range_end = 340.0
	proxy.visibility_range_end_margin = 24.0
	proxy.set_meta("authored_visibility_end", 340.0)
	holder.add_child(proxy)


## City entry point. Registry holders merge inside their own boundary.
## Obstacle prop holders merge inside theirs. Everything else static
## merges by 40 m chunk and canonical material. Animated pickups, fire
## nodes and traffic light lamps are preserved by reference.
static func optimize_city(city: Node3D, registry: Array,
		obstacles: Array, animated_nodes: Array) -> Dictionary:
	var preserved: Dictionary = {}
	# Only the animated node itself is preserved. Preserving every
	# ancestor kept whole event holders unmerged: market crates and
	# transformer pole stayed individual because a particle or spark
	# sibling was animated. Pickup holders carry no_merge instead.
	for node in animated_nodes:
		if node is Node:
			preserved[node.get_instance_id()] = true
	var preserved_groups := ["traffic_light_lamp",
		"wet_reflection_tier_0", "wet_reflection_tier_1",
		"wet_reflection_tier_2"]
	var group_nodes: Array = []
	for group_name in preserved_groups:
		group_nodes.append_array(city.get_tree().get_nodes_in_group(group_name))
	for node in group_nodes:
		preserved[node.get_instance_id()] = true
	var excluded: Dictionary = {}
	var stats := {"holders": 0, "removed": 0, "surfaces": 0,
		"chunk_removed": 0, "chunk_surfaces": 0}
	for entry in registry:
		var kind := String(entry.get("kind", ""))
		var holder: Node3D = entry.get("node", null)
		if holder == null or kind in ["car", "npc"]:
			continue
		if kind == "road":
			# Road main asphalt and patches merge by city chunk.
			# Cracks and Rubble state children stay in the holder,
			# collider stays, and the 0.035 m damage sink still
			# moves state and collider. Merging 17 segment holders
			# separately cost two surfaces per visible segment.
			for state_name in STATE_CHILDREN:
				var state_node := holder.get_node_or_null(state_name)
				if state_node != null:
					preserved[state_node.get_instance_id()] = true
			continue
		excluded[holder.get_instance_id()] = true
		var result := merge_holder(holder, kind, animated_nodes)
		stats["holders"] += 1
		stats["removed"] += int(result["removed"])
		stats["surfaces"] += int(result["surfaces"])
		if kind == "building":
			_add_building_shadow_proxy(holder,
				entry.get("footprint", Vector2(12.0, 14.0)),
				float(entry.get("height", 24.0)))
	for obstacle in obstacles:
		var holder: Node = obstacle.get("node", null)
		if holder == null or not (holder is Node3D):
			continue
		if excluded.has(holder.get_instance_id()):
			continue
		# Only merge a prop holder that is a direct city child or a
		# named holder. A lone mesh node is already one surface and
		# topple code may own its transform.
		if holder is MeshInstance3D or holder is MultiMeshInstance3D:
			excluded[holder.get_instance_id()] = true
			continue
		excluded[holder.get_instance_id()] = true
		var result := merge_holder(holder as Node3D, "prop", animated_nodes)
		stats["holders"] += 1
		stats["removed"] += int(result["removed"])
		stats["surfaces"] += int(result["surfaces"])
	var chunk_sources := _collect_sources(city, preserved, excluded)
	# Chunk grouping needs world chunk coordinates. Sources are merged
	# under city with transforms relative to city, which is identity in
	# the authored scene, so local origins are world origins.
	var chunk_result := _merge_sources_into(city, chunk_sources, "city", true)
	stats["chunk_removed"] = int(chunk_result["removed"])
	stats["chunk_surfaces"] = int(chunk_result["surfaces"])
	return stats
