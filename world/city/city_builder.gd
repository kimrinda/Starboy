class_name CityBuilder
extends Node3D

const MF := preload("res://factories/mesh_factory.gd")

const ROAD_HALF := 9.0

const AVENUE_LENGTH := 340.0

const PLAZA_POSITION := Vector3(0.0, 0.0, 48.0)

const MONSTER_SPAWN := Vector3(0.0, 0.0, -152.0)

const PLAYER_SPAWN := Vector3(0.0, 0.2, 64.0)

const MAX_WINDOW_INSTANCES := 1600

const CROSSWALKS: Array = [-90.0, -30.0, 30.0, 90.0]

const SIGN_TEXTS: Array = [
	"STARBOY CITY", "RAMEN", "ARCADE", "HOTEL NOVA", "BOOKS", "CAFE MOON",
	"TOYS", "MART 24", "CINEMA", "BAKERY", "GYM", "PHARMACY", "SUSHI GO",
	"GAME ON",
]

const SIGN_COLORS: Array = [
	Color(1.0, 0.45, 0.3), Color(0.3, 0.85, 1.0), Color(1.0, 0.8, 0.25),
	Color(0.55, 1.0, 0.6), Color(1.0, 0.5, 0.85), Color(0.6, 0.65, 1.0),
]

func build_city() -> Dictionary:
	var city: Node3D = self
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261221

	var registry: Array = []
	var obstacles: Array = []
	var building_boxes: Array = []
	RoadGenerator.build_ground(city, registry)
	var glass_transforms: Array = []
	var lit_transforms: Array = []
	var mullion_transforms: Array = []
	BuildingFactory.build_buildings(city, rng, glass_transforms, lit_transforms,
		mullion_transforms, registry, building_boxes)
	BuildingFactory.build_skyline(city, rng)
	EnvironmentGenerator.build_street_props(city, rng, registry, obstacles)
	RoadGenerator.build_plaza(city)

	# Facade glass as two MultiMesh batches: reflective day glass and a
	# smaller set of warm lit windows. Mullions are one dark batch.
	if glass_transforms.size() > MAX_WINDOW_INSTANCES:
		glass_transforms.resize(MAX_WINDOW_INSTANCES)
	MF.multimesh(city, MF.box_mesh_mat(Vector3(1.5, 2.0, 0.14),
		MF.glass_material(EnvironmentData.GLASS_TINTS[0])), glass_transforms)
	MF.multimesh(city, MF.box_mesh_mat(Vector3(1.5, 2.0, 0.14),
		MF.glass_material(EnvironmentData.GLASS_TINTS[2], true)), lit_transforms)
	MF.multimesh(city, MF.box_mesh(Vector3(0.16, 2.6, 0.2),
		Color(0.16, 0.18, 0.22)), mullion_transforms)

	# Optional authored city kit: extra backdrop towers when the GLB exists.
	for side in [-1.0, 1.0]:
		for i in 2:
			var holder := Node3D.new()
			holder.position = Vector3(side * 46.0, 0.0, -70.0 + float(i) * 130.0)
			holder.rotation.y = -side * PI * 0.5
			city.add_child(holder)
			MF.try_load_glb(holder, "res://assets/models/city_kit.glb", 30.0)

	return {
		"plaza_position": PLAZA_POSITION,
		"root": city,
		"destructibles": registry,
		"obstacles": obstacles,
		"building_boxes": building_boxes,
		"crosswalks": CROSSWALKS.duplicate(),
	}
