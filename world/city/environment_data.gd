class_name EnvironmentData
extends RefCounted
## Pure data and math. No scene nodes, so headless tests can load it directly.

const ASPHALT_COLOR := Color(0.085, 0.09, 0.105)

const ASPHALT_PATCH_COLOR := Color(0.13, 0.135, 0.15)

const SIDEWALK_COLOR := Color(0.4, 0.41, 0.43)

const CURB_COLOR := Color(0.55, 0.55, 0.53)

const URBAN_GROUND_COLOR := Color(0.3, 0.32, 0.34)

const PLAZA_COLOR := Color(0.38, 0.4, 0.43)

const ROAD_MARKING_WHITE := Color(0.92, 0.92, 0.88)

const ROAD_MARKING_YELLOW := Color(0.95, 0.72, 0.16)
# Facade palette: blue gray glass, steel and cool concrete. No orange or
# cream tower bodies; warm color lives only in signs and awnings.

const BUILDING_PALETTE: Array = [
	Color(0.32, 0.42, 0.55), Color(0.42, 0.5, 0.6), Color(0.36, 0.4, 0.46),
	Color(0.5, 0.55, 0.6), Color(0.28, 0.38, 0.5), Color(0.55, 0.58, 0.62),
	Color(0.4, 0.47, 0.52), Color(0.3, 0.34, 0.42),
]

const GLASS_TINTS: Array = [
	Color(0.3, 0.5, 0.72), Color(0.24, 0.42, 0.64), Color(0.38, 0.58, 0.78),
	Color(0.2, 0.36, 0.58),
]

static func is_asphalt(color: Color) -> bool:
	return maxf(color.r, maxf(color.g, color.b)) < 0.24 \
		and color.g <= color.b + 0.03

static func is_warm_dominant(color: Color) -> bool:
	# Orange and cream bodies read warm: red clearly above blue at mid value.
	return color.r > color.b + 0.12 and color.r > 0.45


# --- Trees --------------------------------------------------------------------
# Species vary trunk lean, branch count, cluster count and leaf palette so
# no tree is a trunk with one green ball on top.

const TREE_SPECIES: Array = [
	{"name": "oak", "branches": 6, "clusters": 8, "lean": 0.06,
		"leaf": Color(0.16, 0.42, 0.2), "leaf_light": Color(0.3, 0.58, 0.28),
		"trunk": Color(0.32, 0.22, 0.15)},
	{"name": "maple", "branches": 5, "clusters": 7, "lean": -0.09,
		"leaf": Color(0.24, 0.46, 0.2), "leaf_light": Color(0.62, 0.42, 0.18),
		"trunk": Color(0.38, 0.27, 0.19)},
	{"name": "pine", "branches": 7, "clusters": 6, "lean": 0.03,
		"leaf": Color(0.1, 0.34, 0.22), "leaf_light": Color(0.18, 0.46, 0.3),
		"trunk": Color(0.3, 0.2, 0.14)},
	{"name": "cherry", "branches": 5, "clusters": 9, "lean": 0.11,
		"leaf": Color(0.55, 0.42, 0.42), "leaf_light": Color(0.85, 0.62, 0.68),
		"trunk": Color(0.26, 0.18, 0.16)},
	{"name": "plane", "branches": 6, "clusters": 7, "lean": -0.05,
		"leaf": Color(0.2, 0.48, 0.24), "leaf_light": Color(0.38, 0.62, 0.3),
		"trunk": Color(0.45, 0.4, 0.34)},
]

static func tree_species(index: int) -> Dictionary:
	return TREE_SPECIES[abs(index) % TREE_SPECIES.size()]


# --- Weapon feel --------------------------------------------------------------
# Every weapon declares its visual layers and audio layers so tests can
# prove no weapon is a bare beam or a single beep.

const LIGHTING_PROFILE: Dictionary = {
	"sun_energy": 1.18, "sun_color": Color(1.0, 0.93, 0.82),
	"ambient_energy": 0.27, "exposure": 0.9, "saturation": 1.0,
	"contrast": 1.06, "fog_density": 0.00045,
	"fog_color": Color(0.62, 0.74, 0.88), "glow_intensity": 0.18,
	"shadow_opacity": 0.88,
}
