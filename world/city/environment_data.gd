class_name EnvironmentData
extends RefCounted
## Pure data and math. No scene nodes, so headless tests can load it directly.

const ASPHALT_COLOR := Color(0.085, 0.09, 0.105)

const ASPHALT_PATCH_COLOR := Color(0.13, 0.135, 0.15)

const SIDEWALK_COLOR := Color(0.4, 0.41, 0.43)

const CURB_COLOR := Color(0.55, 0.55, 0.53)

const URBAN_GROUND_COLOR := Color(0.3, 0.32, 0.34)

const PLAZA_COLOR := Color(0.38, 0.4, 0.43)

const ROAD_MARKING_WHITE := Color(0.82, 0.83, 0.80)

const ROAD_MARKING_YELLOW := Color(0.72, 0.56, 0.24)
# Facade palette: blue gray glass, steel and cool concrete. No orange or
# cream tower bodies; warm color lives only in signs and awnings.

const BUILDING_PALETTE: Array = [
	Color(0.34, 0.40, 0.47), Color(0.43, 0.47, 0.52), Color(0.38, 0.40, 0.44),
	Color(0.50, 0.51, 0.53), Color(0.31, 0.38, 0.45), Color(0.54, 0.54, 0.55),
	Color(0.42, 0.45, 0.48), Color(0.32, 0.36, 0.42),
]

const GLASS_TINTS: Array = [
	Color(0.30, 0.43, 0.52), Color(0.25, 0.37, 0.47), Color(0.36, 0.48, 0.56),
	Color(0.22, 0.33, 0.43),
]

## Edenfall palette bible. Architecture stays slate, stone, muted brick,
## sage and charcoal. Warm or teal light is reserved for signs, lit
## windows, lamps, weak points and weapons. Finish rows carry the same
## data the original finish shader consumes: base color, roughness,
## metalness, emissive strength, dirt, wetness and surface class.
const FINISH_PALETTE: Dictionary = {
	"architecture": {"color": Color(0.40, 0.44, 0.49), "roughness": 0.82,
		"metallic": 0.02, "emission": 0.0, "dirt": 0.28, "wetness": 0.18,
		"surface_class": 0},
	"storefront": {"color": Color(0.23, 0.29, 0.34), "roughness": 0.48,
		"metallic": 0.18, "emission": 0.0, "dirt": 0.16, "wetness": 0.30,
		"surface_class": 1},
	"awning": {"color": Color(0.36, 0.42, 0.39), "roughness": 0.78,
		"metallic": 0.0, "emission": 0.0, "dirt": 0.22, "wetness": 0.42,
		"surface_class": 2},
	"sign": {"color": Color(0.92, 0.76, 0.52), "roughness": 0.42,
		"metallic": 0.04, "emission": 0.42, "dirt": 0.08, "wetness": 0.22,
		"surface_class": 3},
	"window_lit": {"color": Color(0.95, 0.76, 0.48), "roughness": 0.24,
		"metallic": 0.08, "emission": 0.34, "dirt": 0.05, "wetness": 0.18,
		"surface_class": 4},
	"road_wet": {"color": Color(0.10, 0.12, 0.14), "roughness": 0.34,
		"metallic": 0.0, "emission": 0.0, "dirt": 0.18, "wetness": 0.86,
		"surface_class": 5},
	"vehicle": {"color": Color(0.42, 0.47, 0.52), "roughness": 0.38,
		"metallic": 0.42, "emission": 0.0, "dirt": 0.12, "wetness": 0.36,
		"surface_class": 6},
	"foliage": {"color": Color(0.20, 0.36, 0.24), "roughness": 0.92,
		"metallic": 0.0, "emission": 0.0, "dirt": 0.10, "wetness": 0.34,
		"surface_class": 7},
}

const SIGN_ACCENTS: Array = [
	Color(0.68, 0.52, 0.38), Color(0.48, 0.62, 0.58),
	Color(0.62, 0.58, 0.48), Color(0.58, 0.46, 0.42),
	Color(0.46, 0.56, 0.66), Color(0.56, 0.62, 0.50),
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
		"leaf": Color(0.19, 0.36, 0.23), "leaf_light": Color(0.32, 0.50, 0.30),
		"trunk": Color(0.32, 0.22, 0.15)},
	{"name": "maple", "branches": 5, "clusters": 7, "lean": -0.09,
		"leaf": Color(0.27, 0.41, 0.24), "leaf_light": Color(0.52, 0.40, 0.24),
		"trunk": Color(0.38, 0.27, 0.19)},
	{"name": "pine", "branches": 7, "clusters": 6, "lean": 0.03,
		"leaf": Color(0.1, 0.34, 0.22), "leaf_light": Color(0.18, 0.46, 0.3),
		"trunk": Color(0.3, 0.2, 0.14)},
	{"name": "cherry", "branches": 5, "clusters": 9, "lean": 0.11,
		"leaf": Color(0.48, 0.40, 0.40), "leaf_light": Color(0.68, 0.55, 0.57),
		"trunk": Color(0.26, 0.18, 0.16)},
	{"name": "plane", "branches": 6, "clusters": 7, "lean": -0.05,
		"leaf": Color(0.23, 0.42, 0.27), "leaf_light": Color(0.38, 0.54, 0.33),
		"trunk": Color(0.45, 0.4, 0.34)},
]

static func tree_species(index: int) -> Dictionary:
	return TREE_SPECIES[abs(index) % TREE_SPECIES.size()]


# --- Weapon feel --------------------------------------------------------------
# Every weapon declares its visual layers and audio layers so tests can
# prove no weapon is a bare beam or a single beep.

const LIGHTING_PROFILE: Dictionary = {
	"sun_energy": 1.12, "sun_color": Color(1.0, 0.84, 0.66),
	"ambient_energy": 0.38, "exposure": 1.02, "saturation": 0.96,
	"contrast": 1.04, "fog_density": 0.00042,
	"fog_begin": 52.0, "fog_end": 390.0,
	"fog_aerial_perspective": 0.42, "fog_sun_scatter": 0.18,
	"fog_color": Color(0.42, 0.55, 0.60), "glow_intensity": 0.12,
	"glow_threshold": 0.92, "background_energy": 0.84,
	"shadow_opacity": 0.86,
}


## Act time of day stops. The run opens in late afternoon after rain
## and settles into readable dusk teal. It never becomes permanent
## neon night: ambient stays high enough for NPC rescue, destruction
## and weapon silhouettes, while signs and lamps gain relative weight.
const ACT_TIME_OF_DAY: Array = [
	{"sun_pitch": -38.0, "sun_yaw": -38.0, "sun_energy": 1.12,
		"sun_color": Color(1.0, 0.84, 0.66),
		"sky_top": Color(0.13, 0.28, 0.38),
		"sky_horizon": Color(0.58, 0.62, 0.60),
		"fog_color": Color(0.42, 0.55, 0.60), "ambient": 0.38,
		"background_energy": 0.84},
	{"sun_pitch": -35.0, "sun_yaw": -44.0, "sun_energy": 1.08,
		"sun_color": Color(1.0, 0.82, 0.62),
		"sky_top": Color(0.12, 0.27, 0.38),
		"sky_horizon": Color(0.58, 0.60, 0.58),
		"fog_color": Color(0.41, 0.54, 0.59), "ambient": 0.38,
		"background_energy": 0.80},
	{"sun_pitch": -32.0, "sun_yaw": -50.0, "sun_energy": 1.04,
		"sun_color": Color(1.0, 0.80, 0.58),
		"sky_top": Color(0.11, 0.25, 0.37),
		"sky_horizon": Color(0.57, 0.58, 0.56),
		"fog_color": Color(0.40, 0.52, 0.58), "ambient": 0.37,
		"background_energy": 0.76},
	{"sun_pitch": -29.0, "sun_yaw": -56.0, "sun_energy": 1.00,
		"sun_color": Color(1.0, 0.78, 0.54),
		"sky_top": Color(0.10, 0.24, 0.36),
		"sky_horizon": Color(0.56, 0.56, 0.55),
		"fog_color": Color(0.39, 0.51, 0.57), "ambient": 0.37,
		"background_energy": 0.72},
	{"sun_pitch": -26.0, "sun_yaw": -62.0, "sun_energy": 0.95,
		"sun_color": Color(1.0, 0.76, 0.51),
		"sky_top": Color(0.09, 0.22, 0.34),
		"sky_horizon": Color(0.54, 0.54, 0.54),
		"fog_color": Color(0.37, 0.49, 0.55), "ambient": 0.36,
		"background_energy": 0.68},
	{"sun_pitch": -22.0, "sun_yaw": -68.0, "sun_energy": 0.90,
		"sun_color": Color(1.0, 0.74, 0.48),
		"sky_top": Color(0.08, 0.20, 0.32),
		"sky_horizon": Color(0.52, 0.52, 0.53),
		"fog_color": Color(0.35, 0.47, 0.53), "ambient": 0.35,
		"background_energy": 0.64},
	{"sun_pitch": -18.0, "sun_yaw": -74.0, "sun_energy": 0.85,
		"sun_color": Color(1.0, 0.72, 0.46),
		"sky_top": Color(0.07, 0.19, 0.31),
		"sky_horizon": Color(0.50, 0.51, 0.52),
		"fog_color": Color(0.33, 0.45, 0.51), "ambient": 0.34,
		"background_energy": 0.60},
]


static func act_time_of_day(act_index: int) -> Dictionary:
	return ACT_TIME_OF_DAY[clampi(act_index, 0, ACT_TIME_OF_DAY.size() - 1)]


# --- Districts, objectives and rescue routes ---------------------------------
# The avenue is a six zone run from the monster entry at the north end to
# the south shelter gate. Each zone has a distinct kit palette, a named
# protect building, a shelter or rescue exit, pickups and an event prop,
# so a 25 to 35 minute run keeps moving the player through new ground
# instead of defending one corridor spot. Phase order is the intended
# monster route; gameplay code can read it through CityBuilder.zones().

const CROSS_STREETS: Array = [
	{"z": -90.0, "name": "Station Row", "zone_id": "transit"},
	{"z": -30.0, "name": "Market Street", "zone_id": "market"},
	{"z": 30.0, "name": "Civic Avenue", "zone_id": "civic_plaza"},
	{"z": 90.0, "name": "Care Street", "zone_id": "hospital_school"},
]

const ZONES: Array = [
	{
		"id": "glass_downtown", "display_name": "Glass Downtown",
		"phase": 1, "z_min": -170.0, "z_max": -105.0,
		"cross_street": "", "accent": Color(0.42, 0.58, 0.68),
		"objective": "Hold the north gate and protect Nova Tower",
		"protect_name": "Nova Tower", "shelter_name": "Central Station",
		"event": "power_outage",
		"monster_waypoint": Vector3(0.0, 0.0, -138.0),
		"player_route": "Rooftop deck on the east towers, alley at z -125 west",
		"vista": Vector3(0.0, 0.0, -158.0),
	},
	{
		"id": "transit", "display_name": "Transit District",
		"phase": 2, "z_min": -105.0, "z_max": -42.0,
		"cross_street": "Station Row", "accent": Color(0.72, 0.58, 0.34),
		"objective": "Escort civilians to the evacuation bus",
		"protect_name": "Central Station", "shelter_name": "Central Station",
		"event": "evacuation_bus",
		"monster_waypoint": Vector3(0.0, 0.0, -84.0),
		"player_route": "Station Row cross street and east alley to the side road",
		"vista": Vector3(18.0, 0.0, -90.0),
	},
	{
		"id": "market", "display_name": "Market District",
		"phase": 3, "z_min": -42.0, "z_max": 18.0,
		"cross_street": "Market Street", "accent": Color(0.68, 0.44, 0.36),
		"objective": "Protect Market Hall and stop the market fire spreading",
		"protect_name": "Market Hall", "shelter_name": "Civic Hall",
		"event": "market_fire",
		"monster_waypoint": Vector3(0.0, 0.0, -18.0),
		"player_route": "Market rooftops and stall lanes, blocked road on Market Street",
		"vista": Vector3(-13.0, 8.0, -12.0),
	},
	{
		"id": "civic_plaza", "display_name": "Civic Plaza",
		"phase": 4, "z_min": 18.0, "z_max": 82.0,
		"cross_street": "Civic Avenue", "accent": Color(0.46, 0.62, 0.50),
		"objective": "Defend Civic Hall and the plaza shelter",
		"protect_name": "Civic Hall", "shelter_name": "Civic Hall",
		"event": "plaza_vista",
		"monster_waypoint": Vector3(0.0, 0.0, 44.0),
		"player_route": "Plaza fountain ring, library roof deck, west alley",
		"vista": Vector3(0.0, 0.0, 48.0),
	},
	{
		"id": "hospital_school", "display_name": "Hospital and School",
		"phase": 5, "z_min": 82.0, "z_max": 124.0,
		"cross_street": "Care Street", "accent": Color(0.95, 0.95, 0.98),
		"objective": "Protect St. Nova Hospital and Starboy School",
		"protect_name": "St. Nova Hospital",
		"shelter_name": "St. Nova Hospital",
		"event": "rescue_queue",
		"monster_waypoint": Vector3(0.0, 0.0, 104.0),
		"player_route": "Care Street crossing, hospital roof deck, east alley",
		"vista": Vector3(0.0, 0.0, 90.0),
	},
	{
		"id": "south_shelter", "display_name": "South Shelter Gate",
		"phase": 6, "z_min": 124.0, "z_max": 170.0,
		"cross_street": "", "accent": Color(0.52, 0.62, 0.44),
		"objective": "Final stand at the South Shelter and garden gate",
		"protect_name": "South Shelter", "shelter_name": "South Shelter",
		"event": "calm_vista",
		"monster_waypoint": Vector3(0.0, 0.0, 142.0),
		"player_route": "Garden rooftops, water tower court, south gate vista",
		"vista": Vector3(0.0, 0.0, 160.0),
	},
]

# Visible rescue destinations. NPCs route to door, step inside, and only
# then count as rescued. Positions match named building doors, the
# evacuation bus door, alley ends and avenue ends.
const RESCUE_EXITS: Array = [
	{"id": "central_station", "display_name": "Central Station",
		"kind": "shelter", "zone_id": "transit",
		"door": Vector3(14.9, 0.1, -72.0),
		"inside": Vector3(17.2, 0.1, -72.0),
		"approach": Vector3(12.4, 0.1, -72.0)},
	{"id": "evac_bus", "display_name": "Evacuation Bus",
		"kind": "bus", "zone_id": "transit",
		"door": Vector3(24.0, 0.1, -82.6),
		"inside": Vector3(24.0, 0.1, -85.6),
		"approach": Vector3(24.0, 0.1, -79.5)},
	{"id": "civic_hall", "display_name": "Civic Hall",
		"kind": "shelter", "zone_id": "civic_plaza",
		"door": Vector3(-14.9, 0.1, 48.0),
		"inside": Vector3(-17.2, 0.1, 48.0),
		"approach": Vector3(-12.4, 0.1, 48.0)},
	{"id": "hospital", "display_name": "St. Nova Hospital",
		"kind": "shelter", "zone_id": "hospital_school",
		"door": Vector3(14.9, 0.1, 112.0),
		"inside": Vector3(17.2, 0.1, 112.0),
		"approach": Vector3(12.4, 0.1, 112.0)},
	{"id": "school", "display_name": "Starboy School",
		"kind": "shelter", "zone_id": "hospital_school",
		"door": Vector3(-14.9, 0.1, 112.0),
		"inside": Vector3(-17.2, 0.1, 112.0),
		"approach": Vector3(-12.4, 0.1, 112.0)},
	{"id": "south_shelter", "display_name": "South Shelter",
		"kind": "shelter", "zone_id": "south_shelter",
		"door": Vector3(14.9, 0.1, 131.0),
		"inside": Vector3(17.2, 0.1, 131.0),
		"approach": Vector3(12.4, 0.1, 131.0)},
	{"id": "alley_east_transit", "display_name": "East Alley",
		"kind": "alley", "zone_id": "transit",
		"door": Vector3(34.0, 0.1, -62.5),
		"inside": Vector3(37.0, 0.1, -62.5),
		"approach": Vector3(12.4, 0.1, -62.5)},
	{"id": "alley_west_civic", "display_name": "West Alley",
		"kind": "alley", "zone_id": "civic_plaza",
		"door": Vector3(-34.0, 0.1, 57.5),
		"inside": Vector3(-37.0, 0.1, 57.5),
		"approach": Vector3(-12.4, 0.1, 57.5)},
	{"id": "alley_east_care", "display_name": "Care Alley",
		"kind": "alley", "zone_id": "hospital_school",
		"door": Vector3(34.0, 0.1, 121.5),
		"inside": Vector3(37.0, 0.1, 121.5),
		"approach": Vector3(12.4, 0.1, 121.5)},
	{"id": "north_gate", "display_name": "North Gate",
		"kind": "gate", "zone_id": "glass_downtown",
		"door": Vector3(12.4, 0.1, -163.0),
		"inside": Vector3(12.4, 0.1, -166.0),
		"approach": Vector3(12.4, 0.1, -156.0)},
	{"id": "south_gate", "display_name": "South Gate",
		"kind": "gate", "zone_id": "south_shelter",
		"door": Vector3(-12.4, 0.1, 163.0),
		"inside": Vector3(-12.4, 0.1, 166.0),
		"approach": Vector3(-12.4, 0.1, 156.0)},
]

const PICKUP_LOCATIONS: Array = [
	{"id": "ammo_station", "kind": "ammo", "zone_id": "transit",
		"position": Vector3(12.8, 0.6, -66.0)},
	{"id": "ammo_market_roof", "kind": "ammo", "zone_id": "market",
		"position": Vector3(13.9, 8.2, -12.0)},
	{"id": "ammo_civic_steps", "kind": "ammo", "zone_id": "civic_plaza",
		"position": Vector3(-12.8, 0.6, 42.0)},
	{"id": "ammo_hospital_roof", "kind": "ammo",
		"zone_id": "hospital_school",
		"position": Vector3(13.9, 10.7, 112.0)},
	{"id": "ammo_south_shelter", "kind": "ammo", "zone_id": "south_shelter",
		"position": Vector3(12.8, 0.6, 126.0)},
	{"id": "ammo_alley_east", "kind": "ammo", "zone_id": "transit",
		"position": Vector3(24.0, 0.6, -62.5)},
	{"id": "health_hospital", "kind": "health",
		"zone_id": "hospital_school",
		"position": Vector3(12.8, 0.6, 106.0)},
	{"id": "health_school", "kind": "health", "zone_id": "hospital_school",
		"position": Vector3(-12.8, 0.6, 106.0)},
	{"id": "health_plaza", "kind": "health", "zone_id": "civic_plaza",
		"position": Vector3(7.5, 0.6, 55.0)},
	{"id": "health_bus", "kind": "health", "zone_id": "transit",
		"position": Vector3(20.0, 0.6, -79.5)},
	{"id": "reward_market_roof", "kind": "reward", "zone_id": "market",
		"position": Vector3(-13.9, 8.4, 7.0)},
	{"id": "reward_civic_deck", "kind": "reward", "zone_id": "civic_plaza",
		"position": Vector3(13.9, 11.7, 67.0)},
	{"id": "reward_south_garden", "kind": "reward",
		"zone_id": "south_shelter",
		"position": Vector3(-12.5, 0.9, 156.0)},
	{"id": "reward_water_tower", "kind": "reward",
		"zone_id": "south_shelter",
		"position": Vector3(-24.0, 0.9, 150.0)},
	{"id": "reward_downtown_deck", "kind": "reward",
		"zone_id": "glass_downtown",
		"position": Vector3(13.9, 12.7, -135.0)},
	{"id": "reward_alley_west", "kind": "reward", "zone_id": "civic_plaza",
		"position": Vector3(-24.0, 0.9, 57.5)},
]

# Named protect and shelter buildings keyed by side and slot z. The
# building factory places exactly these kit pieces at these slots.
const NAMED_BUILDINGS: Dictionary = {
	"1:-135": {"name": "Nova Tower", "kit": "Building_A_Tower",
		"scale": 1.18, "protect": true, "shelter": false},
	"-1:-116": {"name": "Meridian Bank", "kit": "Building_D_GlassTower",
		"scale": 1.1, "protect": true, "shelter": false},
	"1:-72": {"name": "Central Station", "kit": "Building_B_Midrise",
		"scale": 1.15, "protect": true, "shelter": true},
	"-1:-53": {"name": "Transit Hotel", "kit": "Building_E_BrickWalkup",
		"scale": 1.0, "protect": false, "shelter": false},
	"1:-12": {"name": "Market Hall", "kit": "Building_C_Shop",
		"scale": 1.35, "protect": true, "shelter": false},
	"-1:7": {"name": "Ramen Row", "kit": "Building_F_Cafe",
		"scale": 1.25, "protect": false, "shelter": false},
	"1:7": {"name": "Star Arcade", "kit": "Building_B_Midrise",
		"scale": 0.92, "protect": false, "shelter": false},
	"-1:48": {"name": "Civic Hall", "kit": "Building_A_Tower",
		"scale": 0.92, "protect": true, "shelter": true},
	"1:48": {"name": "Plaza Hotel", "kit": "Building_D_GlassTower",
		"scale": 0.95, "protect": false, "shelter": false},
	"1:67": {"name": "City Library", "kit": "Building_B_Midrise",
		"scale": 1.0, "protect": false, "shelter": false},
	"-1:67": {"name": "Moon Cinema", "kit": "Building_E_BrickWalkup",
		"scale": 0.95, "protect": false, "shelter": false},
	"1:112": {"name": "St. Nova Hospital", "kit": "Building_B_Midrise",
		"scale": 1.28, "protect": true, "shelter": true},
	"-1:112": {"name": "Starboy School", "kit": "Building_E_BrickWalkup",
		"scale": 1.05, "protect": true, "shelter": true},
	"1:131": {"name": "South Shelter", "kit": "Building_E_BrickWalkup",
		"scale": 1.0, "protect": true, "shelter": true},
	"-1:150": {"name": "Water Tower Court", "kit": "Building_B_Midrise",
		"scale": 0.9, "protect": false, "shelter": false},
	"1:150": {"name": "Garden Apartments", "kit": "Building_E_BrickWalkup",
		"scale": 0.92, "protect": false, "shelter": false},
}

const BUILDING_SLOTS_Z: Array = [
	-154.0, -135.0, -116.0, -72.0, -53.0, -12.0, 7.0, 48.0, 67.0,
	112.0, 131.0, 150.0,
]

const ALLEYS: Array = [
	{"side": 1.0, "z": -62.5, "zone_id": "transit"},
	{"side": -1.0, "z": -125.5, "zone_id": "glass_downtown"},
	{"side": -1.0, "z": 57.5, "zone_id": "civic_plaza"},
	{"side": 1.0, "z": 121.5, "zone_id": "hospital_school"},
	{"side": -1.0, "z": -2.5, "zone_id": "market"},
]

const ROOFTOP_ROUTES: Array = [
	{"id": "downtown_deck", "side": 1.0, "z": -135.0, "deck_y": 12.0,
		"zone_id": "glass_downtown"},
	{"id": "station_deck", "side": 1.0, "z": -72.0, "deck_y": 9.0,
		"zone_id": "transit"},
	{"id": "market_roof_east", "side": 1.0, "z": -12.0, "deck_y": 7.5,
		"zone_id": "market"},
	{"id": "market_roof_west", "side": -1.0, "z": 7.0, "deck_y": 7.5,
		"zone_id": "market"},
	{"id": "library_deck", "side": 1.0, "z": 67.0, "deck_y": 11.0,
		"zone_id": "civic_plaza"},
	{"id": "hospital_deck", "side": 1.0, "z": 112.0, "deck_y": 10.0,
		"zone_id": "hospital_school"},
	{"id": "shelter_deck", "side": 1.0, "z": 131.0, "deck_y": 8.0,
		"zone_id": "south_shelter"},
]


static func zone_at_z(z: float) -> Dictionary:
	for zone in ZONES:
		if z >= float(zone["z_min"]) and z < float(zone["z_max"]):
			return zone
	return ZONES[ZONES.size() - 1]


static func zone_by_id(zone_id: String) -> Dictionary:
	for zone in ZONES:
		if String(zone["id"]) == zone_id:
			return zone
	return {}


## Deterministic signal cycle shared by traffic and the visible lamps.
## Avenue green, avenue amber, cross street green, cross street amber.
static func traffic_light_state(cross_z: float, elapsed: float) -> Dictionary:
	var index := 0
	for i in CROSS_STREETS.size():
		if absf(float(CROSS_STREETS[i]["z"]) - cross_z) < 0.1:
			index = i
			break
	var cycle := fmod(elapsed + float(index) * 3.7, 26.0)
	if cycle < 0.0:
		cycle += 26.0
	if cycle < 11.0:
		return {"avenue": "green", "cross": "red", "cycle": cycle}
	if cycle < 13.0:
		return {"avenue": "amber", "cross": "red", "cycle": cycle}
	if cycle < 24.0:
		return {"avenue": "red", "cross": "green", "cycle": cycle}
	return {"avenue": "red", "cross": "amber", "cycle": cycle}


static func nearest_rescue_exit(from: Vector3,
		avoid_monster: Vector3 = Vector3.INF) -> Dictionary:
	var best: Dictionary = {}
	var best_score := INF
	for exit_data in RESCUE_EXITS:
		var door: Vector3 = exit_data["door"]
		var score := from.distance_to(door)
		if avoid_monster != Vector3.INF:
			# Prefer exits away from the monster, not just the closest.
			score -= clampf(door.distance_to(avoid_monster), 0.0, 90.0) * 0.55
		if score < best_score:
			best_score = score
			best = exit_data
	return best
