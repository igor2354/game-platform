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
var stumps := {}
var wound_count := 0

func prepare(rig: Skeleton3D, original: MeshInstance3D) -> bool:
	skeleton = rig
	source = original
	if cached_meshes.is_empty(): _load_sections()
	if cached_meshes.is_empty(): _partition()
	if cached_meshes.is_empty(): return false
	var animated_bounds := source.get_aabb().grow(.9)
	source.custom_aabb = animated_bounds
	for group in GROUPS:
		if not cached_meshes.has(group): continue
		var section := MeshInstance3D.new()
		section.name = "DamageSection_" + group
		section.mesh = cached_meshes[group]
		section.skin = source.skin
		section.transform = source.transform
		section.custom_aabb = animated_bounds
		source.get_parent().add_child(section)
		section.skeleton = section.get_path_to(skeleton)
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
	wound_count = 0
	severed.clear()
	for stump in stumps.values():
		if is_instance_valid(stump): stump.queue_free()
	stumps.clear()
	if is_instance_valid(source): source.show()
	for part in sections:
		if is_instance_valid(sections[part]):
			sections[part].mesh = cached_meshes[part]
			sections[part].hide()

func _activate_sections() -> void:
	if activated: return
	activated = true
	source.hide()
	for section in sections.values(): section.show()

func sever(group: String, direction: Vector3) -> RigidBody3D:
	if not sections.has(group) or severed.has(group): return null
	_activate_sections()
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
	while scene_root.get_parent() != null and not "combat" in scene_root:
		scene_root = scene_root.get_parent()
	scene_root.add_child(body)
	body.global_position = bounds.get_center()
	body.add_to_group("anatomical_fragments_3d")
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
	_close_cut(group,baked,body)
	var collision := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = bounds.size.max(Vector3(.08, .08, .08))
	collision.shape = shape
	body.add_child(collision)
	body.linear_velocity = direction.normalized() * fragment_impulse
	detached.append(body)
	return body

func wound(part: String,point: Vector3,direction: Vector3,radius: float,exit_side: bool) -> bool:
	if wound_count>=12 or not sections.has(part) or severed.has(part): return false
	var mesh: ArrayMesh = sections[part].mesh
	var arrays := mesh.surface_get_arrays(0)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
	var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	if indices.size()<12 or not point.is_finite() or direction.is_zero_approx(): return false
	var skin: Array[Transform3D] = []
	for bind in source.skin.get_bind_count():
		var bone := skeleton.find_bone(source.skin.get_bind_name(bind))
		skin.append(skeleton.global_transform*skeleton.get_bone_global_pose(bone)*source.skin.get_bind_pose(bind) if bone>=0 else skeleton.global_transform)
	var posed := PackedVector3Array()
	posed.resize(vertices.size())
	for i in vertices.size():
		for channel in 4:
			var index := i*4+channel
			if weights[index]>.0001: posed[i] += (skin[bones[index]]*vertices[i])*weights[index]
	var axis := -direction if exit_side else direction
	var origin := point-axis*.36
	var target := point+axis*.36
	var surface := Vector3.INF
	var depth := INF
	var hit_face := -1
	for f in range(0,indices.size(),3):
		var at: Variant = Geometry3D.segment_intersects_triangle(origin,target,posed[indices[f]],posed[indices[f+1]],posed[indices[f+2]])
		if not at is Vector3: continue
		if origin.distance_squared_to(at)<depth:
			depth = origin.distance_squared_to(at)
			surface = at
			hit_face = f
	if hit_face<0: return false
	var kept := PackedInt32Array()
	for f in range(0,indices.size(),3):
		var a := posed[indices[f]]
		var b := posed[indices[f+1]]
		var c := posed[indices[f+2]]
		var near := ((a+b+c)/3.0).distance_to(surface)<radius and maxf(a.distance_to(b),maxf(a.distance_to(c),b.distance_to(c)))<.13
		var direct := f==hit_face and maxf(a.distance_to(b),maxf(a.distance_to(c),b.distance_to(c)))<.095
		if direct or near: continue
		for k in 3: kept.append(indices[f+k])
	if kept.size()==indices.size() or kept.size()<9: return false
	var damaged := ArrayMesh.new()
	arrays[Mesh.ARRAY_INDEX] = kept
	damaged.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	damaged.surface_set_material(0,mesh.surface_get_material(0))
	_activate_sections()
	sections[part].mesh = damaged
	wound_count += 1
	return true

func _close_cut(group: String,baked: Array,fragment: RigidBody3D) -> void:
	var parent: String = _retained_parent(group)
	if not sections.has(parent) or severed.has(parent): return
	for stump in stumps.keys():
		if severed.has(_retained_parent(stump)):
			stumps[stump].queue_free()
			stumps.erase(stump)
	var world_positions := {}
	var edges := {}
	for data in baked:
		var vertices: PackedVector3Array = data.arrays[Mesh.ARRAY_VERTEX]
		var indices: PackedInt32Array = data.arrays[Mesh.ARRAY_INDEX]
		var keys := _vertex_keys(vertices)
		for face in range(0,indices.size(),3):
			for side in 3:
				var a: int = indices[face+side]
				var b: int = indices[face+(side+1)%3]
				if keys[a]==keys[b]: continue
				var edge := _edge(keys[a],keys[b])
				if edges.has(edge): edges.erase(edge)
				else: edges[edge] = [keys[a],keys[b]]
				world_positions[keys[a]] = data.positions[a]
				world_positions[keys[b]] = data.positions[b]
	var matched := {}
	for part in sections:
		if severed.has(part): continue
		var arrays: Array = sections[part].mesh.surface_get_arrays(0)
		var keys := _vertex_keys(arrays[Mesh.ARRAY_VERTEX])
		var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		for face in range(0,indices.size(),3):
			for side in 3:
				var edge := _edge(keys[indices[face+side]],keys[indices[face+(side+1)%3]])
				if edges.has(edge): matched[edge] = edges[edge]
	var fragment_mesh := SurfaceTool.new()
	var stump_mesh := SurfaceTool.new()
	fragment_mesh.begin(Mesh.PRIMITIVE_TRIANGLES)
	stump_mesh.begin(Mesh.PRIMITIVE_TRIANGLES)
	var bone := skeleton.find_bone("chest" if parent=="torso" else parent)
	if bone<0: return
	var attachment := BoneAttachment3D.new()
	attachment.bone_idx = bone
	skeleton.add_child(attachment)
	attachment.transform = skeleton.get_bone_global_pose(bone)
	var total := 0
	while not matched.is_empty():
		var first: String = matched.keys()[0]
		var pair: Array = matched[first]
		matched.erase(first)
		var loop: Array[String] = [pair[0],pair[1]]
		var found := true
		while found and loop[0]!=loop[-1]:
			found = false
			for key in matched.keys():
				var ids: Array = matched[key]
				if ids[0]!=loop[-1] and ids[1]!=loop[-1]: continue
				loop.append(ids[1] if ids[0]==loop[-1] else ids[0])
				matched.erase(key)
				found = true
				break
		if loop.size()<4 or loop[0]!=loop[-1]: continue
		loop.pop_back()
		var contour := PackedVector3Array()
		for key in loop: contour.append(world_positions[key])
		total += _triangulate_cap(contour,attachment,fragment,stump_mesh,fragment_mesh)
	if total==0:
		attachment.queue_free()
		return
	var material := StandardMaterial3D.new()
	material.albedo_color = Color("553029")
	material.roughness = .92
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	for item in [[attachment,stump_mesh],[fragment,fragment_mesh]]:
		var visual := MeshInstance3D.new()
		visual.mesh = item[1].commit()
		visual.material_override = material
		item[0].add_child(visual)
	stumps[group] = attachment

func _retained_parent(group: String) -> String:
	for part in CHILDREN:
		if not CHILDREN[part].is_empty() and CHILDREN[part][0]==group: return part
	return "torso"

func _vertex_keys(vertices: PackedVector3Array) -> PackedStringArray:
	var keys := PackedStringArray()
	keys.resize(vertices.size())
	for i in vertices.size():
		var p := Vector3i((vertices[i]*10000.0).round())
		keys[i] = "%d,%d,%d" % [p.x,p.y,p.z]
	return keys

func _edge(a: String,b: String) -> String:
	return a+"|"+b if a<b else b+"|"+a

func _triangulate_cap(contour: PackedVector3Array,stump: Node3D,fragment: Node3D,stump_mesh: SurfaceTool,fragment_mesh: SurfaceTool) -> int:
	var origin := contour[0]
	var normal := Vector3.ZERO
	for i in range(1,contour.size()-1): normal += (contour[i]-origin).cross(contour[i+1]-origin)
	if normal.length_squared()<.00000001: return 0
	normal = normal.normalized()
	var along := (contour[1]-origin).normalized()
	var across := normal.cross(along).normalized()
	var polygon := PackedVector2Array()
	for p in contour: polygon.append(Vector2((p-origin).dot(along),(p-origin).dot(across)))
	var triangles := Geometry2D.triangulate_polygon(polygon)
	for i in range(0,triangles.size(),3):
		for k in 3:
			stump_mesh.set_normal((stump.global_basis.inverse()*normal).normalized())
			stump_mesh.add_vertex(stump.to_local(contour[triangles[i+k]]))
			fragment_mesh.set_normal((fragment.global_basis.inverse()*-normal).normalized())
			fragment_mesh.add_vertex(fragment.to_local(contour[triangles[i+2-k]]))
	return triangles.size()
