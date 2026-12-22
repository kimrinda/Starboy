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
	"sun_energy": 1.22, "sun_color": Color(1.0, 0.93, 0.82),
	"ambient_energy": 0.30, "exposure": 1.0, "saturation": 1.02,
	"contrast": 1.03, "fog_density": 0.00030,
	"fog_begin": 58.0, "fog_end": 430.0,
	"fog_aerial_perspective": 0.38, "fog_sun_scatter": 0.22,
	"fog_color": Color(0.55, 0.70, 0.90), "glow_intensity": 0.16,
	"shadow_opacity": 0.88,
}


## Act time of day stops. The run starts in clean late morning and ends
## in warm late afternoon, never night, so weak points, NPC routes and
## the avenue stay readable while shadows lengthen across seven acts.
const ACT_TIME_OF_DAY: Array = [
	{"sun_pitch": -52.0, "sun_yaw": -32.0, "sun_energy": 1.22,
		"sun_color": Color(1.0, 0.93, 0.82),
		"sky_top": Color(0.055, 0.25, 0.68),
		"sky_horizon": Color(0.55, 0.72, 0.92),
		"fog_color": Color(0.55, 0.70, 0.90), "ambient": 0.30},
	{"sun_pitch": -50.0, "sun_yaw": -38.0, "sun_energy": 1.24,
		"sun_color": Color(1.0, 0.92, 0.80),
		"sky_top": Color(0.06, 0.26, 0.68),
		"sky_horizon": Color(0.56, 0.72, 0.91),
		"fog_color": Color(0.56, 0.70, 0.89), "ambient": 0.30},
	{"sun_pitch": -47.0, "sun_yaw": -45.0, "sun_energy": 1.25,
		"sun_color": Color(1.0, 0.91, 0.78),
		"sky_top": Color(0.07, 0.27, 0.67),
		"sky_horizon": Color(0.58, 0.72, 0.90),
		"fog_color": Color(0.58, 0.71, 0.88), "ambient": 0.29},
	{"sun_pitch": -43.0, "sun_yaw": -53.0, "sun_energy": 1.24,
		"sun_color": Color(1.0, 0.89, 0.74),
		"sky_top": Color(0.08, 0.27, 0.64),
		"sky_horizon": Color(0.62, 0.72, 0.88),
		"fog_color": Color(0.61, 0.71, 0.86), "ambient": 0.28},
	{"sun_pitch": -39.0, "sun_yaw": -61.0, "sun_energy": 1.21,
		"sun_color": Color(1.0, 0.87, 0.70),
		"sky_top": Color(0.09, 0.27, 0.60),
		"sky_horizon": Color(0.66, 0.72, 0.85),
		"fog_color": Color(0.64, 0.71, 0.83), "ambient": 0.27},
	{"sun_pitch": -35.0, "sun_yaw": -69.0, "sun_energy": 1.18,
		"sun_color": Color(1.0, 0.84, 0.64),
		"sky_top": Color(0.10, 0.26, 0.55),
		"sky_horizon": Color(0.71, 0.71, 0.81),
		"fog_color": Color(0.68, 0.70, 0.79), "ambient": 0.26},
	{"sun_pitch": -31.0, "sun_yaw": -77.0, "sun_energy": 1.14,
		"sun_color": Color(1.0, 0.81, 0.58),
		"sky_top": Color(0.11, 0.25, 0.50),
		"sky_horizon": Color(0.76, 0.69, 0.75),
		"fog_color": Color(0.72, 0.68, 0.74), "ambient": 0.25},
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
		"cross_street": "", "accent": Color(0.35, 0.75, 1.0),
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
		"cross_street": "Station Row", "accent": Color(1.0, 0.72, 0.2),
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
		"cross_street": "Market Street", "accent": Color(1.0, 0.45, 0.35),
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
		"cross_street": "Civic Avenue", "accent": Color(0.55, 0.95, 0.65),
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
		"cross_street": "", "accent": Color(0.65, 0.85, 0.45),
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
