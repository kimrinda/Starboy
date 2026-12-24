class_name CityBuilder
extends Node3D
## District city composition. Six zones along the avenue, four named
## cross streets, a side road traffic loop, alleys, rooftop routes,
## named protect buildings, shelters, pickups and event props.
##
## Integration: build_city returns zones, objectives, protect_targets,
## rescue_exits, shelters, doors, pickups, event_props, routes and
## intersections for gameplay, HUD and monster phase code. Static
## helpers expose the same pure data to traffic and NPC code without
## needing the built dictionary. Destructible entries also carry
## zone_id, display_name, protect, shelter and door_position.

const MF := preload("res://factories/mesh_factory.gd")
const Edenfall := preload("res://world/city/edenfall_block.gd")
const Optimizer := preload("res://factories/static_optimizer.gd")

const ROAD_HALF := 9.0

const AVENUE_LENGTH := 340.0

const PLAZA_POSITION := Vector3(0.0, 0.0, 48.0)

const MONSTER_SPAWN := Vector3(0.0, 0.0, -152.0)

const PLAYER_SPAWN := Vector3(0.0, 0.2, 64.0)

const CROSSWALKS: Array = [-90.0, -30.0, 30.0, 90.0]

const SIGN_TEXTS: Array = [
	"STARBOY CITY", "RAMEN", "ARCADE", "HOTEL NOVA", "BOOKS", "CAFE MOON",
	"TOYS", "MART 24", "CINEMA", "BAKERY", "GYM", "PHARMACY", "SUSHI GO",
	"GAME ON",
]

const SIGN_COLORS: Array = [
	Color(0.68, 0.52, 0.38), Color(0.48, 0.62, 0.58),
	Color(0.62, 0.58, 0.48), Color(0.58, 0.46, 0.42),
	Color(0.46, 0.56, 0.66), Color(0.56, 0.62, 0.50),
]

var _animated_pickups: Array = []
var _fire_nodes: Array = []
var _anim_time := 0.0


static func zones() -> Array:
	return EnvironmentData.ZONES.duplicate(true)


static func zone_at_z(z: float) -> Dictionary:
	return EnvironmentData.zone_at_z(z)


static func intersections() -> Array:
	var result: Array = []
	for cross in EnvironmentData.CROSS_STREETS:
		result.append({
			"z": float(cross["z"]), "name": String(cross["name"]),
			"zone_id": String(cross["zone_id"]),
			"center": Vector3(0.0, 0.0, float(cross["z"])),
		})
	return result


static func rescue_exits() -> Array:
	return EnvironmentData.RESCUE_EXITS.duplicate(true)


static func pickup_locations() -> Array:
	return EnvironmentData.PICKUP_LOCATIONS.duplicate(true)


static func objective_route() -> Array:
	# Phase ordered monster and player route through every district.
	var route: Array = []
	for zone in EnvironmentData.ZONES:
		route.append({
			"phase": int(zone["phase"]), "zone_id": String(zone["id"]),
			"display_name": String(zone["display_name"]),
			"objective": String(zone["objective"]),
			"protect_name": String(zone["protect_name"]),
			"shelter_name": String(zone["shelter_name"]),
			"event": String(zone["event"]),
			"monster_waypoint": zone["monster_waypoint"],
			"player_route": String(zone["player_route"]),
			"vista": zone["vista"],
			"cross_street": String(zone["cross_street"]),
		})
	return route


static func traffic_light_state(cross_z: float, elapsed: float) -> Dictionary:
	return EnvironmentData.traffic_light_state(cross_z, elapsed)


func build_city() -> Dictionary:
	var city: Node3D = self
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261221

	var registry: Array = []
	var obstacles: Array = []
	var building_boxes: Array = []
	var doors: Array = []
	RoadGenerator.build_ground(city, registry)
	var buildings := BuildingFactory.build_buildings(city, rng, registry,
		building_boxes, doors)
	BuildingFactory.build_skyline(city, rng)
	var props := EnvironmentGenerator.build_street_props(city, rng,
		registry, obstacles)
	RoadGenerator.build_plaza(city, registry)
	_build_obstacle_colliders(city, obstacles)
	# Edenfall storefronts carry their own colliders and registry
	# entries, so they are built after generic obstacle colliders to
	# avoid a duplicate invisible cylinder at every facade.
	var edenfall := Edenfall.build(city, registry, obstacles)

	_animated_pickups = props.get("pickups", [])
	_fire_nodes = props.get("fire_nodes", [])
	# Batch after every holder, collider and registry entry exists.
	# Destruction still moves holders and state children; only mesh
	# surfaces inside those boundaries collapse.
	var animated_nodes: Array = []
	for pickup in _animated_pickups:
		animated_nodes.append(pickup.get("node", null))
	animated_nodes.append_array(_fire_nodes)
	var optimize_stats: Dictionary = Optimizer.optimize_city(city, registry,
		obstacles, animated_nodes)
	set_meta("static_optimizer_stats", optimize_stats)

	var protect_targets: Array = []
	var shelters: Array = []
	var rooftop_routes: Array = []
	for entry in buildings:
		if String(entry.get("kind", "")) == "rooftop_route":
			rooftop_routes.append(entry)
		elif bool(entry.get("protect", false)):
			protect_targets.append(entry)
		if bool(entry.get("shelter", false)):
			shelters.append(entry)

	return {
		"plaza_position": PLAZA_POSITION,
		"root": city,
		"destructibles": registry,
		"obstacles": obstacles,
		"building_boxes": building_boxes,
		"crosswalks": CROSSWALKS.duplicate(),
		"zones": zones(),
		"objectives": objective_route(),
		"objective_route": objective_route(),
		"protect_targets": protect_targets,
		"shelters": shelters,
		"rescue_exits": rescue_exits(),
		"doors": doors,
		"pickups": props.get("pickups", []),
		"event_props": props.get("event_props", {}),
		"traffic_lights": props.get("traffic_lights", []),
		"intersections": intersections(),
		"rooftop_routes": rooftop_routes,
		"alleys": EnvironmentData.ALLEYS.duplicate(true),
		"buildings": buildings,
		"edenfall": edenfall,
	}


func _build_obstacle_colliders(city: Node3D, obstacles: Array) -> void:
	for obstacle in obstacles:
		var kind := String(obstacle.get("kind", ""))
		if kind in ["tree", "fire"]:
			continue
		var pos: Vector3 = obstacle["position"]
		var radius := float(obstacle.get("radius", 0.5))
		var body: Node3D = null
		match kind:
			"evac_bus":
				# Bus length runs along X after its yaw. Size comes
				# from the built vehicle, so a dedicated bus piece
				# and the van fallback both collide honestly.
				var bus_size: Vector3 = obstacle.get("size",
					Vector3(2.05, 1.55, 5.1))
				body = MF.static_box(city,
					Vector3(bus_size.z, bus_size.y + 0.4, bus_size.x),
					pos + Vector3(0.0, (bus_size.y + 0.4) * 0.5, 0.0))
			"wreck":
				body = MF.static_box(city, Vector3(4.6, 1.5, 2.2),
					pos + Vector3(0.0, 0.75, 0.0))
			"market_stall":
				body = MF.static_box(city, Vector3(2.0, 2.2, 3.5),
					pos + Vector3(0.0, 1.1, 0.0))
			"bus_stop":
				body = MF.static_box(city, Vector3(1.5, 2.5, 4.2),
					pos + Vector3(0.0, 1.25, 0.0))
			"bench", "planter", "dumpster":
				body = MF.static_box(city, Vector3(1.2, 1.0, 2.2),
					pos + Vector3(0.0, 0.5, 0.0))
			"barrier_x":
				body = MF.static_box(city, Vector3(2.6, 1.05, 0.55),
					pos + Vector3(0.0, 0.52, 0.0))
			"barrier_z":
				body = MF.static_box(city, Vector3(0.55, 1.05, 2.6),
					pos + Vector3(0.0, 0.52, 0.0))
			"fence_z":
				body = MF.static_box(city, Vector3(0.28, 1.2, 20.0),
					pos + Vector3(0.0, 0.6, 0.0))
			"crate":
				body = MF.static_box(city, Vector3(0.72, 1.25, 0.72),
					pos + Vector3(0.0, 0.62, 0.0))
			"hydrant", "bin", "cone":
				body = MF.static_cylinder(city, radius, 0.95,
					pos + Vector3(0.0, 0.48, 0.0))
			_:
				body = MF.static_cylinder(city,
					clampf(radius, 0.28, 0.85), 3.2,
					pos + Vector3(0.0, 1.6, 0.0))
		if body != null:
			# Destruction disables or shrinks this when the prop
			# topples, so no invisible wall stands where it fell.
			obstacle["collider"] = body


func _process(delta: float) -> void:
	# Lightweight presentation only: pickup bob and spin, fire flicker.
	# Gameplay state lives in the owning systems.
	if _animated_pickups.is_empty() and _fire_nodes.is_empty():
		return
	_anim_time += delta
	for i in _animated_pickups.size():
		var pickup: Dictionary = _animated_pickups[i]
		var node: Node3D = pickup.get("node", null)
		if node == null or not is_instance_valid(node) or not node.visible:
			continue
		node.position.y = float(pickup["base_y"]) \
			+ sin(_anim_time * 2.2 + float(i) * 1.31) * 0.12
		node.rotation.y += delta * (1.4 if String(pickup["kind"]) == "reward"
			else 0.35)
	for i in _fire_nodes.size():
		var node: Node = _fire_nodes[i]
		if node == null or not is_instance_valid(node):
			continue
		if node is OmniLight3D:
			# Layered smooth flicker. Market flame and smoke are
			# billboard particle emitters now, so only the light and
			# transformer spark scale pulse here.
			var flicker := sin(_anim_time * 7.3) * 0.30 \
				+ sin(_anim_time * 13.7 + 1.7) * 0.20 \
				+ sin(_anim_time * 29.1 + 0.4) * 0.10
			(node as OmniLight3D).light_energy = 2.15 + flicker
			(node as OmniLight3D).omni_range = 16.0 + flicker * 1.6
		elif node is MeshInstance3D:
			var spark_flicker := 1.0 \
				+ sin(_anim_time * 17.0 + float(i) * 2.3) * 0.22
			(node as MeshInstance3D).scale = Vector3.ONE * spark_flicker
