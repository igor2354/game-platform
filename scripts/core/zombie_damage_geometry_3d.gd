class_name CoreZombieDamageGeometry3D
extends Node
## Partitions the approved skinned source mesh once. Every visible section is
## made of its original triangles, material, UVs and skin weights.

const GROUPS := ["torso", "head", "upper_arm_L", "forearm_L", "hand_L", "upper_arm_R", "forearm_R", "hand_R", "thigh_L", "shin_L", "foot_L", "thigh_R", "shin_R", "foot_R"]
const CHILDREN := {
	"upper_arm_L": ["forearm_L", "hand_L"], "forearm_L": ["hand_L"],
	"upper_arm_R": ["forearm_R", "hand_R"], "forearm_R": ["hand_R"],
	"thigh_L": ["shin_L", "foot_L"], "shin_L": ["foot_L"],
	"thigh_R": ["shin_R", "foot_R"], "shin_R": ["foot_R"],
}
const SECTION_DIR := "res://resources/core/zombie_3d/damage_sections/"
static var cached_meshes: Dictionary = {}
static var source_triangle_count := 0
static var section_triangle_count := 0

var skeleton: Skeleton3D
var source: MeshInstance3D
var sections: Dictionary = {}
var detached: Array[RigidBody3D] = []
var activated := false
var severed: Dictionary = {}
var fragment_impulse := 1.1

func prepare(rig: Skeleton3D, original: MeshInstance3D) -> bool:
	skeleton = rig
	source = original
	if cached_meshes.is_empty(): _load_sections()
	if cached_meshes.is_empty(): _partition()
	if cached_meshes.is_empty(): return false
	for group in GROUPS:
		if not cached_meshes.has(group): continue
		var section := MeshInstance3D.new()
		section.name = "DamageSection_" + group
		section.mesh = cached_meshes[group]
		section.skin = source.skin
		section.skeleton = source.skeleton
		source.get_parent().add_child(section)
		section.hide()
		sections[group] = section
	return true

func _load_sections() -> void:
	for group in GROUPS:
		var path: String = SECTION_DIR + group + ".res"
		if not ResourceLoader.exists(path):
			cached_meshes.clear()
			return
		cached_meshes[group] = load(path)
	source_triangle_count = source.mesh.surface_get_arrays(0)[Mesh.ARRAY_INDEX].size() / 3
	section_triangle_count = 0
	for section in cached_meshes.values():
		section_triangle_count += section.surface_get_arrays(0)[Mesh.ARRAY_INDEX].size() / 3
	if section_triangle_count != source_triangle_count:
		cached_meshes.clear()

func _group_for_bind(bind: int) -> String:
	var name: String = source.skin.get_bind_name(bind)
	if name in ["root", "pelvis", "spine", "chest", "neck"]: return "torso"
	return name if name in GROUPS else "torso"

func _partition() -> void:
	var mesh := source.mesh
	if mesh.get_surface_count() != 1 or source.skin == null: return
	var src: Array = mesh.surface_get_arrays(0)
	var vertices: PackedVector3Array = src[Mesh.ARRAY_VERTEX]
	var indices: PackedInt32Array = src[Mesh.ARRAY_INDEX]
	var bones: PackedInt32Array = src[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array = src[Mesh.ARRAY_WEIGHTS]
	if indices.size() % 3 != 0 or bones.size() != vertices.size() * 4 or weights.size() != bones.size(): return
	var vertex_groups := PackedInt32Array()
	vertex_groups.resize(vertices.size())
	for vertex in vertices.size():
		var scores := PackedFloat32Array()
		scores.resize(GROUPS.size())
		for weight_index in 4:
			var index := vertex * 4 + weight_index
			var group := _group_for_bind(bones[index])
			scores[GROUPS.find(group)] += weights[index]
		var best := 0
		for group_index in range(1, GROUPS.size()):
			if scores[group_index] > scores[best]: best = group_index
		vertex_groups[vertex] = best
	var buffers := {}
	var maps := {}
	for group in GROUPS:
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = PackedVector3Array()
		arrays[Mesh.ARRAY_NORMAL] = PackedVector3Array()
		arrays[Mesh.ARRAY_TANGENT] = PackedFloat32Array()
		arrays[Mesh.ARRAY_COLOR] = PackedColorArray()
		arrays[Mesh.ARRAY_TEX_UV] = PackedVector2Array()
		arrays[Mesh.ARRAY_BONES] = PackedInt32Array()
		arrays[Mesh.ARRAY_WEIGHTS] = PackedFloat32Array()
		arrays[Mesh.ARRAY_INDEX] = PackedInt32Array()
		buffers[group] = arrays
		maps[group] = {}
	source_triangle_count = indices.size() / 3
	section_triangle_count = 0
	for triangle in source_triangle_count:
		var first := triangle * 3
		var a := indices[first]
		var b := indices[first + 1]
		var c := indices[first + 2]
		var group_index := vertex_groups[a]
		if vertex_groups[b] == vertex_groups[c]: group_index = vertex_groups[b]
		elif vertex_groups[a] != vertex_groups[b] and vertex_groups[a] != vertex_groups[c]:
			# At a three-way seam, the first vertex determines ownership.
			group_index = vertex_groups[a]
		var group: String = GROUPS[group_index]
		var dst: Array = buffers[group]
		var mapping: Dictionary = maps[group]
		for old in [a, b, c]:
			if not mapping.has(old):
				mapping[old] = dst[Mesh.ARRAY_VERTEX].size()
				dst[Mesh.ARRAY_VERTEX].append(src[Mesh.ARRAY_VERTEX][old])
				dst[Mesh.ARRAY_NORMAL].append(src[Mesh.ARRAY_NORMAL][old])
				dst[Mesh.ARRAY_COLOR].append(src[Mesh.ARRAY_COLOR][old])
				dst[Mesh.ARRAY_TEX_UV].append(src[Mesh.ARRAY_TEX_UV][old])
				for channel in 4:
					dst[Mesh.ARRAY_TANGENT].append(src[Mesh.ARRAY_TANGENT][old * 4 + channel])
					dst[Mesh.ARRAY_BONES].append(bones[old * 4 + channel])
					dst[Mesh.ARRAY_WEIGHTS].append(weights[old * 4 + channel])
			dst[Mesh.ARRAY_INDEX].append(mapping[old])
		section_triangle_count += 1
	for group in GROUPS:
		var arrays: Array = buffers[group]
		if arrays[Mesh.ARRAY_INDEX].is_empty(): continue
		var section_mesh := ArrayMesh.new()
		section_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		section_mesh.surface_set_material(0, mesh.surface_get_material(0))
		cached_meshes[group] = section_mesh

func reset() -> void:
	for body in detached:
		if is_instance_valid(body): body.queue_free()
	detached.clear()
	activated = false
	severed.clear()
	if is_instance_valid(source): source.show()
	for section in sections.values():
		if is_instance_valid(section): section.hide()

func sever(group: String, direction: Vector3) -> RigidBody3D:
	if not sections.has(group) or severed.has(group): return null
	if not activated:
		activated = true
		source.hide()
		for section in sections.values(): section.show()
	var selected: Array[String] = [group]
	for child in CHILDREN.get(group, []): selected.append(child)
	var baked := []
	var bounds := AABB()
	var has_bounds := false
	var skin_transforms: Array[Transform3D] = []
	for bind in source.skin.get_bind_count():
		var bone := skeleton.find_bone(source.skin.get_bind_name(bind))
		skin_transforms.append((skeleton.get_bone_global_pose(bone) * source.skin.get_bind_pose(bind)) if bone >= 0 else Transform3D.IDENTITY)
	for part in selected:
		if not sections.has(part) or severed.has(part): continue
		var arrays: Array = sections[part].mesh.surface_get_arrays(0)
		var positions := PackedVector3Array()
		var normals := PackedVector3Array()
		for vertex in arrays[Mesh.ARRAY_VERTEX].size():
			var position := Vector3.ZERO
			var normal := Vector3.ZERO
			for influence in 4:
				var index: int = vertex * 4 + influence
				var weight: float = arrays[Mesh.ARRAY_WEIGHTS][index]
				if weight <= 0.0: continue
				var transform: Transform3D = skin_transforms[arrays[Mesh.ARRAY_BONES][index]]
				position += (transform * arrays[Mesh.ARRAY_VERTEX][vertex]) * weight
				normal += (transform.basis * arrays[Mesh.ARRAY_NORMAL][vertex]) * weight
			var world := skeleton.to_global(position)
			positions.append(world)
			normals.append((skeleton.global_basis * normal).normalized())
			if not has_bounds:
				bounds = AABB(world, Vector3.ZERO)
				has_bounds = true
			else: bounds = bounds.expand(world)
		baked.append({"part": part, "arrays": arrays, "positions": positions, "normals": normals})
	if baked.is_empty(): return null
	var body := RigidBody3D.new()
	body.name = "Detached_" + group
	body.mass = maxf(.3, float(baked.size()) * 1.2)
	body.linear_damp = .45
	body.angular_damp = 1.2
	body.collision_layer = 16
	body.collision_mask = 1 | 8 | 16
	var scene_root: Node = self
	while scene_root.get_parent() != null and not scene_root.get_parent() is Window:
		scene_root = scene_root.get_parent()
	scene_root.add_child(body)
	body.global_position = bounds.get_center()
	for data in baked:
		var original: Array = data.arrays
		var result := []
		result.resize(Mesh.ARRAY_MAX)
		var local := PackedVector3Array()
		for world in data.positions: local.append(world - body.global_position)
		result[Mesh.ARRAY_VERTEX] = local
		result[Mesh.ARRAY_NORMAL] = data.normals
		result[Mesh.ARRAY_COLOR] = original[Mesh.ARRAY_COLOR]
		result[Mesh.ARRAY_TEX_UV] = original[Mesh.ARRAY_TEX_UV]
		result[Mesh.ARRAY_INDEX] = original[Mesh.ARRAY_INDEX]
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, result)
		mesh.surface_set_material(0, sections[data.part].mesh.surface_get_material(0))
		var fragment := MeshInstance3D.new()
		fragment.mesh = mesh
		body.add_child(fragment)
		sections[data.part].hide()
		severed[data.part] = true
	var collision := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = bounds.size.max(Vector3(.08, .08, .08))
	collision.shape = shape
	body.add_child(collision)
	body.linear_velocity = direction.normalized() * fragment_impulse
	detached.append(body)
	return body
