class_name EdenfallBlock
extends RefCounted
## Seeded dusk after rain avenue fabric.
##
## This layer does not replace the city kit. It gives every hero slot a
## readable storefront rhythm from one original signage atlas, a muted
## awning, lit or dark shop glass, and a destructible holder with its
## own collider. Wet reflection is three fake streak tiers, never a
## second scene render, so Android Low can disable the extra layers.

const MF := preload("res://factories/mesh_factory.gd")
const RF := preload("res://factories/realism_factory.gd")

const SEED := 20261223
const SIGN_CELLS_BY_ZONE: Dictionary = {
	"glass_downtown": [4, 6, 1, 2, 12],
	"transit": [5, 2, 14, 0, 13],
	"market": [0, 7, 9, 8, 5],
	"civic_plaza": [1, 6, 2, 12, 4],
	"hospital_school": [3, 1, 2, 5, 12],
	"south_shelter": [5, 7, 1, 3, 14],
}


## Pure deterministic fabric for one facade slot. A local seed means
## adding a sign never reshuffles skyline, trees, traffic or damage
## overlays through the shared city RNG.
static func avenue_fabric(side: float, slot_index: int,
		zone_id: String) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = SEED + slot_index * 7919 + (104729 if side > 0.0 else 1299709) \
		+ zone_id.hash() % 100003
	var cells: Array = SIGN_CELLS_BY_ZONE.get(zone_id, [0, 1, 2, 5, 12])
	return {
		"sign_cell": int(cells[rng.randi_range(0, cells.size() - 1)]),
		"accent_index": rng.randi_range(0,
			EnvironmentData.SIGN_ACCENTS.size() - 1),
		"finish_variant": rng.randi_range(0, 3),
		"lit_window": rng.randf() > 0.34,
		"blade_sign": rng.randf() > 0.58,
		"offset_z": (4.35 if rng.randf() > 0.5 else -4.35)
			+ rng.randf_range(-0.45, 0.45),
		"sign_width": rng.randf_range(5.5, 6.4),
	}


static func build(city: Node3D, registry: Array,
		obstacles: Array) -> Dictionary:
	var root := Node3D.new()
	root.name = "EdenfallBlock"
	city.add_child(root)
	var storefronts := 0
	var blade_signs := 0
	for side in [-1.0, 1.0]:
		for slot_index in EnvironmentData.BUILDING_SLOTS_Z.size():
			var cz := float(EnvironmentData.BUILDING_SLOTS_Z[slot_index])
			var zone := EnvironmentData.zone_at_z(cz)
			var fabric := avenue_fabric(side, slot_index,
				String(zone["id"]))
			var holder := Node3D.new()
			holder.name = "EdenfallStorefront_%s_%d" % [
				"East" if side > 0.0 else "West", slot_index]
			holder.position = Vector3(side * 14.72, 0.0,
				cz + float(fabric["offset_z"]))
			root.add_child(holder)
			var accent: Color = EnvironmentData.SIGN_ACCENTS[
				int(fabric["accent_index"])]
			var variant := int(fabric["finish_variant"])
			# Backing and awning use the finish shader. Architecture
			# emission is zero; only atlas sign and window cells glow.
			var backing := MF.box_mat(holder,
				Vector3(0.18, 1.52, float(fabric["sign_width"]) + 0.35),
				Vector3(0.0, 4.08, 0.0),
				RF.finish_material("storefront_%d" % variant,
					Color(0.20, 0.25, 0.30).lerp(accent, 0.16),
					0.52, 0.16, 0.0, 0.18, 0.34, 1))
			backing.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			_sign_quad(holder, int(fabric["sign_cell"]),
				Vector2(float(fabric["sign_width"]), 1.34),
				Vector3(-side * 0.13, 4.08, 0.0), -side * PI * 0.5, 0.58)
			_sign_quad(holder, 10 if bool(fabric["lit_window"]) else 11,
				Vector2(5.65, 2.28), Vector3(-side * 0.10, 1.62, 0.0),
				-side * PI * 0.5, 0.46 if bool(fabric["lit_window"]) else 0.05)
			var awning := MF.box_mat(holder, Vector3(1.18, 0.14, 6.05),
				Vector3(-side * 0.58, 2.94, 0.0),
				RF.finish_material("awning_%d" % int(fabric["accent_index"]),
					accent.darkened(0.28), 0.80, 0.0, 0.0, 0.24, 0.48, 2))
			awning.rotation.z = side * 0.24
			awning.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			# Thin mullions keep the shop glass from reading as one flat
			# emissive rectangle at gameplay distance.
			for mullion_z in [-1.9, 0.0, 1.9]:
				var mullion := MF.box_mat(holder, Vector3(0.08, 2.34, 0.10),
					Vector3(-side * 0.16, 1.62, mullion_z),
					RF.finish_material("storefront_mullion",
						Color(0.13, 0.17, 0.20), 0.46, 0.32, 0.0,
						0.12, 0.36, 1))
				mullion.cast_shadow = \
					GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			if bool(fabric["blade_sign"]):
				blade_signs += 1
				var blade_z := 3.35 if float(fabric["offset_z"]) < 0.0 else -3.35
				var blade_cell := 13 if slot_index % 3 == 0 else \
					(14 if slot_index % 3 == 1 else 12)
				# Two faces, each with correct text orientation for one
				# traffic direction. No mirrored back face.
				_sign_quad(holder, blade_cell, Vector2(1.55, 2.15),
					Vector3(-side * 1.02, 4.55, blade_z), 0.0, 0.58)
				_sign_quad(holder, blade_cell, Vector2(1.55, 2.15),
					Vector3(-side * 1.02, 4.55, blade_z - 0.035), PI, 0.58)
				var bracket := MF.box_mat(holder, Vector3(1.05, 0.09, 0.09),
					Vector3(-side * 0.52, 5.68, blade_z),
					RF.finish_material("sign_bracket",
						Color(0.16, 0.19, 0.22), 0.42, 0.55, 0.0,
						0.14, 0.30, 1))
				bracket.cast_shadow = \
					GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			var collider := MF.static_box(holder,
				Vector3(0.38, 4.85, 6.25), Vector3(0.0, 2.42, 0.0))
			var entry := {
				"id": "edenfall_storefront_%s_%d" % [
					"east" if side > 0.0 else "west", slot_index],
				"kind": "prop", "node": holder, "collider": collider,
				"weight": 0.35, "hp": 90.0, "position": holder.position,
				"radius": 3.2, "height": 4.85, "side": side,
				"zone_id": String(zone["id"]),
				"display_name": "Avenue storefront",
			}
			registry.append(entry)
			obstacles.append({
				"position": holder.position, "radius": 0.45,
				"kind": "sign", "node": holder, "height": 4.85,
			})
			storefronts += 1
	var streak_counts := _build_wet_reflections(root)
	return {
		"storefronts": storefronts,
		"blade_signs": blade_signs,
		"wet_streaks": streak_counts,
		"seed": SEED,
	}


static func _sign_quad(parent: Node3D, cell_index: int, size: Vector2,
		pos: Vector3, yaw: float, emission: float) -> MeshInstance3D:
	var mesh := QuadMesh.new()
	mesh.size = size
	mesh.material = RF.signage_material(cell_index, emission)
	var node := MeshInstance3D.new()
	node.name = "SignageAtlasCell%d" % cell_index
	node.mesh = mesh
	node.position = pos
	node.rotation.y = yaw
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.visibility_range_end = 210.0
	node.visibility_range_end_margin = 24.0
	parent.add_child(node)
	return node


static func _build_wet_reflections(root: Node3D) -> Dictionary:
	# Tier 0 is lamp smear and stays on every quality level. Tier 1 is
	# storefront color for Medium and High. Tier 2 is a wider, fainter
	# High layer. EnvironmentGenerator toggles the groups by profile.
	var lamp_transforms: Array = []
	var z := -160.0
	while z <= 160.0:
		for side in [-1.0, 1.0]:
			lamp_transforms.append(Transform3D(Basis.IDENTITY,
				Vector3(side * 7.55, 0.074, z)))
		z += 20.0
	_streak_batch(root, "WetReflectionTier0", "wet_reflection_tier_0",
		Vector2(0.95, 10.0), lamp_transforms,
		RF.wet_streak_material("lamp", Color(1.0, 0.78, 0.48, 0.42)))
	var warm_transforms: Array = []
	var teal_transforms: Array = []
	var wide_transforms: Array = []
	for side in [-1.0, 1.0]:
		for slot_index in EnvironmentData.BUILDING_SLOTS_Z.size():
			var cz := float(EnvironmentData.BUILDING_SLOTS_Z[slot_index])
			var target := warm_transforms if slot_index % 2 == 0 \
				else teal_transforms
			target.append(Transform3D(Basis.IDENTITY,
				Vector3(side * 8.30, 0.078, cz)))
			wide_transforms.append(Transform3D(Basis.IDENTITY,
				Vector3(side * 6.55, 0.068, cz + 3.0)))
	_streak_batch(root, "WetReflectionTier1Warm", "wet_reflection_tier_1",
		Vector2(1.85, 12.0), warm_transforms,
		RF.wet_streak_material("sign_warm", Color(1.0, 0.72, 0.42, 0.38)))
	_streak_batch(root, "WetReflectionTier1Teal", "wet_reflection_tier_1",
		Vector2(1.85, 12.0), teal_transforms,
		RF.wet_streak_material("sign_teal", Color(0.48, 0.78, 0.76, 0.30)))
	_streak_batch(root, "WetReflectionTier2", "wet_reflection_tier_2",
		Vector2(2.1, 14.0), wide_transforms,
		RF.wet_streak_material("avenue_wide", Color(0.72, 0.82, 0.88, 0.16)))
	return {
		"tier_0": lamp_transforms.size(),
		"tier_1": warm_transforms.size() + teal_transforms.size(),
		"tier_2": wide_transforms.size(),
	}


static func _streak_batch(parent: Node3D, node_name: String,
		group_name: String, size: Vector2, transforms: Array,
		material: Material) -> MultiMeshInstance3D:
	var mesh := QuadMesh.new()
	mesh.size = size
	mesh.orientation = QuadMesh.FACE_Y
	mesh.material = material
	var node := MF.multimesh(parent, mesh, transforms, false, 215.0)
	node.name = node_name
	node.add_to_group(group_name)
	# Tight authored bounds for the avenue streak field. The old
	# oversized AABB passed every frustum test from every angle.
	node.custom_aabb = AABB(Vector3(-10.0, -0.2, -172.0),
		Vector3(20.0, 0.4, 344.0))
	return node
