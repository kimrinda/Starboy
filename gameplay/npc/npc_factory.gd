class_name NpcFactory
extends RefCounted

const MF := preload("res://factories/mesh_factory.gd")
const Optimizer := preload("res://factories/static_optimizer.gd")

const NPC_GLB_PATHS: Array = [
	"res://assets/models/npc_a.glb",
	"res://assets/models/npc_b.glb",
	"res://assets/models/npc_c.glb",
	"res://assets/models/npc_d.glb",
	"res://assets/models/npc_e.glb",
	"res://assets/models/npc.glb",
]


## Builds one pedestrian. Authored variants npc_a to npc_e (cap, bun,
## headphones, hood, vest and hard hat) are tried in a per person order
## when the files exist, with AnimationTree upper and lower blending,
## secondary bag, backpack, hair and brim motion, and lightweight foot
## planting. Otherwise a varied procedural person is shaped.

static func build_npc(parent: Node3D, rng: RandomNumberGenerator,
		variant_index: int = 0) -> Dictionary:
	var root := Node3D.new()
	parent.add_child(root)
	for offset in NPC_GLB_PATHS.size():
		var path: String = NPC_GLB_PATHS[(variant_index + offset) % NPC_GLB_PATHS.size()]
		if not ResourceLoader.exists(path):
			continue
		var glb := MF.try_load_glb(root, path, rng.randf_range(1.66, 1.84))
		if glb != null:
			glb.rotation.y = MovementRules.MODEL_CHILD_YAW
			var parts := {"root": root, "arms": [], "legs": [], "glb": true,
				"anim": ActorFactory._find_animation_player(glb),
				"variant": variant_index,
				"model": glb, "model_child_yaw": MovementRules.MODEL_CHILD_YAW}
			Optimizer.merge_actor(root)
			ActorFactory.setup_actor_visual(parts, {
				"manual_animation": true,
				"phase_offset": parent.get_child_count() % 4,
				"secondary": [
					["Bag", 0.9, 1.0], ["Backpack", 0.55, 0.65],
					["HairTail", 1.0, 1.1], ["CapBrim", 0.5, 0.6],
					["Hand.L", 0.35, 0.4], ["Hand.R", 0.35, 0.4],
					["Spine", 0.16, 0.18], ["Chest", 0.20, 0.22],
					["Head", 0.10, 0.12],
				],
				"plant_scale": 1.0, "ankle_height": 0.08,
			})
			parts["foot_plant_far_skip"] = true
			parts["lod_band"] = 1
			return parts
	var palette: Array = [
		Color(0.62, 0.34, 0.30), Color(0.30, 0.42, 0.62),
		Color(0.72, 0.60, 0.32), Color(0.36, 0.55, 0.42),
		Color(0.55, 0.44, 0.62), Color(0.82, 0.82, 0.80),
		Color(0.24, 0.52, 0.55), Color(0.68, 0.45, 0.28),
		Color(0.34, 0.36, 0.55),
	]
	var pants_palette: Array = [
		Color(0.25, 0.27, 0.34), Color(0.45, 0.35, 0.25), Color(0.2, 0.3, 0.5),
		Color(0.55, 0.55, 0.58), Color(0.35, 0.2, 0.3),
	]
	var shirt: Color = palette[rng.randi() % palette.size()]
	var pants: Color = pants_palette[rng.randi() % pants_palette.size()]
	var skin_tones: Array = [
		Color(0.96, 0.76, 0.58), Color(0.8, 0.58, 0.4), Color(0.58, 0.4, 0.28),
		Color(0.42, 0.29, 0.2),
	]
	var skin: Color = skin_tones[rng.randi() % skin_tones.size()]
	var hair_colors: Array = [
		Color(0.12, 0.1, 0.09), Color(0.35, 0.22, 0.12), Color(0.75, 0.6, 0.35),
		Color(0.6, 0.6, 0.62), Color(0.7, 0.3, 0.2),
	]
	var hair: Color = hair_colors[rng.randi() % hair_colors.size()]
	MF.capsule(root, 0.21, 0.68, Vector3(0, 1.02, 0), shirt)
	MF.sphere(root, 0.2, Vector3(0, 1.58, 0), skin)
	var hair_style := rng.randi() % 3
	if hair_style == 0:
		MF.sphere(root, 0.21, Vector3(0, 1.66, 0.03), hair,
			0.0, Vector3(1.0, 0.72, 1.0))
	elif hair_style == 1:
		MF.sphere(root, 0.2, Vector3(0, 1.62, 0.08), hair,
			0.0, Vector3(0.95, 1.05, 0.95))
		MF.box(root, Vector3(0.3, 0.55, 0.12), Vector3(0, 1.3, 0.17), hair)
	else:
		var cap := MF.cylinder(root, 0.21, 0.23, 0.14, Vector3(0, 1.72, 0),
			palette[rng.randi() % palette.size()], 12)
		cap.rotation.x = 0.08
		MF.box(root, Vector3(0.3, 0.04, 0.24), Vector3(0, 1.68, -0.26),
			Color(0.15, 0.15, 0.18))
	var arms: Array = []
	var legs: Array = []
	for side in [-1.0, 1.0]:
		var arm := Node3D.new()
		arm.position = Vector3(side * 0.27, 1.28, 0)
		root.add_child(arm)
		MF.capsule(arm, 0.07, 0.46, Vector3(0, -0.22, 0), shirt)
		MF.sphere(arm, 0.065, Vector3(0, -0.47, 0), skin)
		arms.append(arm)
		var leg := Node3D.new()
		leg.position = Vector3(side * 0.11, 0.72, 0)
		root.add_child(leg)
		MF.capsule(leg, 0.09, 0.62, Vector3(0, -0.34, 0), pants)
		MF.box(leg, Vector3(0.14, 0.09, 0.26), Vector3(0, -0.68, -0.04),
			Color(0.92, 0.92, 0.94))
		legs.append(leg)
	# Some people carry a bag or hold a phone, for idle gestures.
	var accessory := rng.randi() % 3
	var phone: Node3D = null
	if accessory == 0:
		MF.box(root, Vector3(0.3, 0.42, 0.16), Vector3(0.3, 0.95, 0.05),
			palette[rng.randi() % palette.size()])
	elif accessory == 1:
		phone = MF.box(arms[1], Vector3(0.09, 0.17, 0.03),
			Vector3(0, -0.5, -0.05), Color(0.1, 0.12, 0.16), 0.3, 0.7)
	return {"root": root, "arms": arms, "legs": legs, "glb": false,
		"anim": null, "variant": variant_index, "phone": phone}
