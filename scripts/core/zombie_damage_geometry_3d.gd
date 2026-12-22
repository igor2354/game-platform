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
static var variants := {}
var boundaries := {}
var samples := {}
var cached_meshes: Dictionary = {}
var source_triangle_count := 0
var section_triangle_count := 0

var skeleton: Skeleton3D
var source: MeshInstance3D
var sections: Dictionary = {}
var detached: Array[RigidBody3D] = []
var activated := false
var severed: Dictionary = {}
var fragment_impulse := 1.1
var stumps := {}
var wound_count := 0
var head_limit := 4
var liners := {}
static var tissue_material: ShaderMaterial

static func tissue() -> ShaderMaterial:
	if not tissue_material:
		tissue_material=ShaderMaterial.new()
		var shader := Shader.new()
		shader.code="""shader_type spatial;
render_mode cull_disabled;
varying vec3 local;
void vertex(){ local=VERTEX; }
float hash(vec2 v){
 vec3 p=fract(vec3(v.xyx)*vec3(.1031,.1030,.0973));
 p+=dot(p,p.yzx+33.33);
 return fract((p.x+p.y)*p.z);
}
float noise2(vec2 uv){
 vec2 i=floor(uv);
 vec2 f=fract(uv);
 f=f*f*(3.0-2.0*f);
 return mix(mix(hash(i),hash(i+vec2(1,0)),f.x),mix(hash(i+vec2(0,1)),hash(i+vec2(1)),f.x),f.y);
}
void fragment(){
 vec2 uv=vec2(local.x+.62*local.z,local.y-.75*local.z)*98.0;
 float coarse=noise2(uv*.72);
 float grain=noise2(uv*2.35+coarse);
 float fiber=smoothstep(.70,.96,grain)*smoothstep(.38,.83,coarse);
 ALBEDO=mix(vec3(.029,.001,.002),vec3(.24,.016,.011),grain*.36+coarse*.64)+fiber*vec3(.25,.114,.072);
 ROUGHNESS=.39+grain*.29;
 if(!FRONT_FACING){NORMAL=-NORMAL;}
}"""
		tissue_material.shader=shader
	return tissue_material

var physical_rig:Node
var snapshot:Array[Transform3D]=[]

# Skeleton modifiers restore the animation after rendering. Only reconstruct the
# constrained world pose when a shot actually needs it.
func snapshot_pose() -> void:
	snapshot.clear()
	if not is_instance_valid(physical_rig) or not physical_rig.active: return
	if physical_rig.physical_pose.size()!=skeleton.get_bone_count(): return
	for i in skeleton.get_bone_count():
		var parent:=skeleton.get_bone_parent(i)
		var local:Transform3D=physical_rig.physical_pose[i]
		snapshot.append(snapshot[parent]*local if parent>=0 else local)

func damage_pose(index:int) -> Transform3D:
	if not snapshot.is_empty() and physical_rig.active: return snapshot[index]
	return skeleton.get_bone_global_pose(index)

func prepare(rig: Skeleton3D, original: MeshInstance3D) -> bool:
	skeleton = rig
	source = original
	var mesh_key := source.mesh.resource_path
	if variants.has(mesh_key):
		var saved:Array = variants[mesh_key]
		cached_meshes = saved[0]
		boundaries = saved[1]
		samples = saved[2]
		source_triangle_count = saved[3]
		section_triangle_count = saved[4]
	elif source.mesh.has_meta("sections"):
		cached_meshes = source.mesh.get_meta("sections")
		source_triangle_count = source.mesh.surface_get_arrays(0)[Mesh.ARRAY_INDEX].size()/3
		section_triangle_count = 0
		for piece in cached_meshes.values(): section_triangle_count += piece.surface_get_arrays(0)[Mesh.ARRAY_INDEX].size()/3
		if section_triangle_count!=source_triangle_count: return false
	elif not mesh_key.contains("/looks/"): _load_sections()
	if cached_meshes.is_empty(): _partition()
	if cached_meshes.is_empty(): return false
	if boundaries.is_empty():
		for part in cached_meshes:
			var arrays: Array = cached_meshes[part].surface_get_arrays(0)
			var keys := _vertex_keys(arrays[Mesh.ARRAY_VERTEX])
			var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
			var edges := {}
			for f in range(0,indices.size(),3):
				for side in 3:
					var a := indices[f+side]
					var b := indices[f+(side+1)%3]
					if keys[a]==keys[b]: continue
					var key := _edge(keys[a],keys[b])
					if not edges.erase(key): edges[key] = [keys[a],keys[b],a,b]
			boundaries[part] = edges
			# Only pose the cut rim and a sparse set of collider samples on the CPU.
			var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var selected := {}
			for edge in edges.values():
				selected[edge[2]] = true
				selected[edge[3]] = true
			for i in range(0,vertices.size(),maxi(1,vertices.size()/96)): selected[i] = true
			samples[part] = [vertices,arrays[Mesh.ARRAY_WEIGHTS],arrays[Mesh.ARRAY_BONES],selected.keys()]
	if cached_meshes.has("head") and not cached_meshes.head.has_meta("cuts"):
		prepare_cuts()
	variants[mesh_key] = [cached_meshes,boundaries,samples,source_triangle_count,section_triangle_count]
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
				dst[Mesh.ARRAY_COLOR].append(src[Mesh.ARRAY_COLOR][old] if src[Mesh.ARRAY_COLOR]!=null else Color.WHITE)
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
	head_limit=4
	liners.clear()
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
	snapshot_pose()
	_activate_sections()
	var selected: Array[String] = [group]
	for child in CHILDREN.get(group, []): selected.append(child)
	var baked := []

	var skin_transforms: Array[Transform3D] = []
	for bind in source.skin.get_bind_count():
		var bone := skeleton.find_bone(source.skin.get_bind_name(bind))
		skin_transforms.append((damage_pose(bone) * source.skin.get_bind_pose(bind)) if bone >= 0 else Transform3D.IDENTITY)
	for part in selected:
		if not sections.has(part) or severed.has(part): continue
		var sample: Array = samples[part]
		var vertices: PackedVector3Array = sample[0]
		var weights: PackedFloat32Array = sample[1]
		var bones: PackedInt32Array = sample[2]
		var positions := {}
		for vertex in sample[3]:
			var position := Vector3.ZERO
			for influence in 4:
				var index: int = vertex*4+influence
				if weights[index]>0: position += (skin_transforms[bones[index]]*vertices[vertex])*weights[index]
			positions[vertex] = skeleton.to_global(position)
		baked.append({"part":part,"positions":positions})
	if baked.is_empty(): return null
	var scene_root: Node = self
	while scene_root.get_parent() != null and not "combat" in scene_root: scene_root = scene_root.get_parent()
	var previous: RigidBody3D
	var first: RigidBody3D
	for data in baked:
		var body := RigidBody3D.new()
		body.name = "Detached_" + data.part
		body.mass = 1.2
		body.linear_damp = .45
		body.angular_damp = 1.2
		body.collision_layer = 16
		body.collision_mask = 1 | 8
		body.continuous_cd = true
		var bounds := AABB(data.positions[0],Vector3.ZERO)
		for point in data.positions.values(): bounds = bounds.expand(point)
		scene_root.add_child(body)
		body.global_position = bounds.get_center()
		body.add_to_group("anatomical_fragments_3d")
		detached.append(body)
		if not first: first = body
		else: body.set_meta("detached_fragment",true)
		# Freeze the current skin palette under this rigid body. Reuse the GPU mesh
		# (including existing wounds) without reading back or uploading triangles.
		var frozen := Skeleton3D.new()
		for i in skeleton.get_bone_count():
			frozen.add_bone(skeleton.get_bone_name(i))
			frozen.set_bone_pose(i,damage_pose(i))
		body.add_child(frozen)
		frozen.global_transform = skeleton.global_transform
		var fragment := MeshInstance3D.new()
		fragment.mesh = sections[data.part].mesh
		fragment.skin = source.skin
		fragment.skeleton = NodePath("..")
		fragment.custom_aabb = source.custom_aabb
		frozen.add_child(fragment)
		sections[data.part].hide()
		severed[data.part] = true
		var collision := CollisionShape3D.new()
		var shape := CapsuleShape3D.new()
		var axis := bounds.size.max_axis_index()
		shape.radius = clampf(bounds.size[bounds.size.min_axis_index()]*.43,.032,.105)
		shape.height = maxf(shape.radius*2,bounds.size[axis]*.94)
		collision.shape = shape
		if axis==0: collision.rotation.z = PI*.5
		if axis==2: collision.rotation.x = PI*.5
		body.add_child(collision)
		body.linear_velocity = direction.normalized()*fragment_impulse
		body.angular_velocity = Vector3(.35,.25,2.4 if direction.x<0 else -2.4)
		if previous:
			var joint := PinJoint3D.new()
			body.add_child(joint)
			joint.global_position = skeleton.to_global(damage_pose(skeleton.find_bone(data.part)).origin)
			joint.node_a = joint.get_path_to(previous)
			joint.node_b = joint.get_path_to(body)
		previous = body
	_close_cut(group,baked,first)
	return first

func wound(part: String,point: Vector3,direction: Vector3,radius: float,exit_side: bool,exit_distance := 0.0) -> bool:
	snapshot_pose()
	if part=="head" and head_band(point)>=head_limit: return false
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
		skin.append(skeleton.global_transform*damage_pose(bone)*source.skin.get_bind_pose(bind) if bone>=0 else skeleton.global_transform)
	var posed := PackedVector3Array()
	posed.resize(vertices.size())
	for i in vertices.size():
		for channel in 4:
			var index := i*4+channel
			if weights[index]>.0001: posed[i] += (skin[bones[index]]*vertices[i])*weights[index]
	# Entry and exit share a single skin snapshot and a single mesh upload.
	var count := 0
	var removed := PackedInt32Array()
	var kept := cut_faces(posed,indices,point,direction,radius,exit_side,removed)
	if kept.size()!=indices.size(): count += 1
	if exit_distance>0 and not exit_side and wound_count+count<12:
		var second := cut_faces(posed,kept,point+direction*exit_distance,direction,radius*1.3,true,removed)
		if second.size()!=kept.size(): count += 1
		kept = second
	if count==0: return false
	var damaged := ArrayMesh.new()
	arrays[Mesh.ARRAY_INDEX] = kept
	damaged.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	damaged.surface_set_material(0,mesh.surface_get_material(0))
	# Keep precisely the missing triangles, with their original skin weights.
	var fill:PackedInt32Array=liners.get(part,PackedInt32Array())
	fill.append_array(removed)
	liners[part]=fill
	add_lining(damaged,arrays,fill)
	if part=="head" and head_limit<4: copy_cap(mesh,damaged)
	_activate_sections()
	sections[part].mesh = damaged
	wound_count += count
	return true

func cut_faces(posed:PackedVector3Array,indices:PackedInt32Array,point:Vector3,direction:Vector3,radius:float,exit_side:bool,removed:PackedInt32Array) -> PackedInt32Array:
	var mark:=removed.size()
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
	if hit_face<0: return indices
	var kept := PackedInt32Array()
	for f in range(0,indices.size(),3):
		var a := posed[indices[f]]
		var b := posed[indices[f+1]]
		var c := posed[indices[f+2]]
		var near := ((a+b+c)/3.0).distance_to(surface)<radius and maxf(a.distance_to(b),maxf(a.distance_to(c),b.distance_to(c)))<.13
		var direct := f==hit_face and maxf(a.distance_to(b),maxf(a.distance_to(c),b.distance_to(c)))<.095
		if direct or near:
			removed.append(indices[f])
			removed.append(indices[f+1])
			removed.append(indices[f+2])
			continue
		kept.append(indices[f])
		kept.append(indices[f+1])
		kept.append(indices[f+2])
	if kept.size()<9:
		removed.resize(mark)
		return indices
	return kept

func add_lining(mesh:ArrayMesh,arrays:Array,fill:PackedInt32Array) -> void:
	if fill.is_empty(): return
	var compact:=[]
	compact.resize(Mesh.ARRAY_MAX)
	var points:=PackedVector3Array()
	var normals:=PackedVector3Array()
	var bones:=PackedInt32Array()
	var weights:=PackedFloat32Array()
	for i in fill:
		points.append(arrays[Mesh.ARRAY_VERTEX][i])
		normals.append(arrays[Mesh.ARRAY_NORMAL][i])
		for j in 4:
			bones.append(arrays[Mesh.ARRAY_BONES][i*4+j])
			weights.append(arrays[Mesh.ARRAY_WEIGHTS][i*4+j])
	compact[Mesh.ARRAY_VERTEX]=points
	compact[Mesh.ARRAY_NORMAL]=normals
	compact[Mesh.ARRAY_BONES]=bones
	compact[Mesh.ARRAY_WEIGHTS]=weights
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,compact)
	mesh.surface_set_material(mesh.get_surface_count()-1,tissue())

const CUTS := [0.0,.026,.097,.145]

func band_height(band:int) -> float:
	var top:float=cached_meshes.head.get_aabb().end.y-skeleton.get_bone_global_rest(skeleton.find_bone("head")).origin.y
	return CUTS[band]*clampf(top/.22,.6,1.05)

func head_band(point:Vector3) -> int:
	if not point.is_finite(): return 0
	snapshot_pose()
	var pose:=skeleton.global_transform*damage_pose(skeleton.find_bone("head"))
	var height:float=(pose.affine_inverse()*point).y
	for band in [3,2,1]:
		if height>=band_height(band): return band
	return 0

func copy_cap(from:ArrayMesh,to:ArrayMesh) -> void:
	if from.has_meta("rim"):
		add_cap(to,from.get_meta("rim"))

func add_cap(mesh:ArrayMesh,rim:Array) -> void:
	mesh.set_meta("rim",rim)
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,rim)
	mesh.surface_set_material(mesh.get_surface_count()-1,tissue())

func partition_faces(vertices:PackedVector3Array,indices:PackedInt32Array,y:float,edges:Dictionary) -> Array:
	var lower:=PackedInt32Array()
	var upper:=PackedInt32Array()
	for i in range(0,indices.size(),3):
		var a:=vertices[indices[i]]
		var b:=vertices[indices[i+1]]
		var c:=vertices[indices[i+2]]
		var above:bool=(a.y+b.y+c.y)>3*y
		var dst:=upper if above else lower
		dst.append(indices[i])
		dst.append(indices[i+1])
		dst.append(indices[i+2])
		if above or maxf(a.y,maxf(b.y,c.y))<y-.035: continue
		for j in 3:
			var u:=indices[i+j]
			var v:=indices[i+(j+1)%3]
			var key:=Vector2i(mini(u,v),maxi(u,v))
			if not edges.erase(key): edges[key]=true
	return [lower,upper]

func prepare_cuts() -> void:
	# Shared index lists and cap geometry, once per source mesh, never per actor.
	var arrays:Array=cached_meshes.head.surface_get_arrays(0)
	var vertices:PackedVector3Array=arrays[Mesh.ARRAY_VERTEX]
	var remaining:PackedInt32Array=arrays[Mesh.ARRAY_INDEX]
	var cuts:=[{}, {}, {}, {}]
	var rest:=skeleton.get_bone_global_rest(skeleton.find_bone("head"))
	for band in [3,2,1]:
		var y:float=rest.origin.y+band_height(band)
		var edges:={}
		var halves:=partition_faces(vertices,remaining,y,edges)
		cuts[band]={"indices":halves[1],"rim":make_rim(vertices,edges,y)}
		remaining=halves[0]
	cuts[0]={"indices":remaining}
	cached_meshes.head.set_meta("cuts",cuts)

func split_head(band:int,direction:Vector3,impulse:float) -> bool:
	if band<=0 or band>=head_limit or severed.has("head") or not sections.has("head"): return false
	var index:=skeleton.find_bone("head")
	var rest:=skeleton.get_bone_global_rest(index)
	var pose:=skeleton.global_transform*damage_pose(index)*rest.affine_inverse()
	var y:float=rest.origin.y+band_height(band)
	var original:ArrayMesh=sections.head.mesh
	var cuts:Array=cached_meshes.head.get_meta("cuts")
	var arrays:Array=original.surface_get_arrays(0)
	var vertices:PackedVector3Array=arrays[Mesh.ARRAY_VERTEX]
	var halves:=[PackedInt32Array(),PackedInt32Array()]
	if liners.get("head",PackedInt32Array()).is_empty():
		for i in head_limit: halves[int(i>=band)].append_array(cuts[i].indices)
	else:
		halves=partition_faces(vertices,arrays[Mesh.ARRAY_INDEX],y,{})
	if halves[0].is_empty() or halves[1].is_empty(): return false
	var fill:=partition_faces(vertices,liners.get("head",PackedInt32Array()),y,{})
	var rim:Array=cuts[band].rim
	if rim.is_empty(): return false
	var center:Vector3=cached_meshes.head.get_aabb().get_center()
	center.y=y
	var pieces:=build_head_parts(arrays,halves,fill,rim,original)
	liners.head=fill[0]
	head_limit=band
	_activate_sections()
	sections.head.mesh=pieces[0]
	spawn_piece(pieces[1],pose,center,direction,impulse)
	return true

func make_rim(vertices:PackedVector3Array,edges:Dictionary,y:float) -> Array:
	var rim:=[]
	rim.resize(Mesh.ARRAY_MAX)
	var points:=PackedVector3Array()
	var normals:=PackedVector3Array()
	var bones:=PackedInt32Array()
	var weights:=PackedFloat32Array()
	var bind:=0
	for i in source.skin.get_bind_count():
		if source.skin.get_bind_name(i)=="head": bind=i
	var center:Vector3=cached_meshes.head.get_aabb().get_center()
	center.y=y
	for edge in edges:
		if absf(vertices[edge.x].y-y)>.03 or absf(vertices[edge.y].y-y)>.03: continue
		for p in [vertices[edge.x],vertices[edge.y],center]:
			points.append(p)
			normals.append(Vector3.UP)
			bones.append_array(PackedInt32Array([bind,0,0,0]))
			weights.append_array(PackedFloat32Array([1,0,0,0]))
	if points.is_empty(): return []
	rim[Mesh.ARRAY_VERTEX]=points
	rim[Mesh.ARRAY_NORMAL]=normals
	rim[Mesh.ARRAY_BONES]=bones
	rim[Mesh.ARRAY_WEIGHTS]=weights
	return rim

func build_head_parts(arrays:Array,halves:Array,fill:Array,rim:Array,original:ArrayMesh) -> Array:
	var pieces:=[ArrayMesh.new(),ArrayMesh.new()]
	for side in 2:
		arrays[Mesh.ARRAY_INDEX]=halves[side]
		pieces[side].add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
		pieces[side].surface_set_material(0,original.surface_get_material(0))
		add_lining(pieces[side],arrays,fill[side])
		add_cap(pieces[side],rim)
	copy_cap(original,pieces[1])
	return pieces

func spawn_piece(mesh:ArrayMesh,pose:Transform3D,center:Vector3,direction:Vector3,impulse:float) -> void:
	var body:=RigidBody3D.new()
	body.collision_layer=16
	body.collision_mask=1|8
	body.mass=.48
	body.angular_damp=3
	body.linear_damp=.8
	body.set_meta("detached_fragment",true)
	var stage:Node=skeleton
	while stage.get_parent() and not "combat" in stage: stage=stage.get_parent()
	stage.add_child(body)
	detached.append(body)
	body.global_position=pose*(center+Vector3.UP*.034)
	var piece:=MeshInstance3D.new()
	piece.mesh=mesh
	body.add_child(piece)
	piece.global_transform=pose
	var collision:=CollisionShape3D.new()
	var box:=BoxShape3D.new()
	box.size=Vector3(.14,.07,.16)
	collision.shape=box
	body.add_child(collision)
	body.linear_velocity=direction.normalized()*impulse
	body.angular_velocity=Vector3(.5,1.3,signf(direction.x)*3)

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
		for key in boundaries[data.part]:
			var edge: Array = boundaries[data.part][key]
			if not edges.erase(key): edges[key] = edge
			world_positions[edge[0]] = data.positions[edge[2]]
			world_positions[edge[1]] = data.positions[edge[3]]
	var matched := {}
	for part in sections:
		if severed.has(part): continue
		for edge in boundaries[part]:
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
	attachment.transform = damage_pose(bone)
	var total := 0
	# Index edges once. Walking the contour previously copied and scanned
	# all remaining edges for every vertex.
	var incident := {}
	for key in matched:
		for endpoint in [matched[key][0],matched[key][1]]:
			if not incident.has(endpoint): incident[endpoint] = []
			incident[endpoint].append(key)
	for first in matched.keys():
		if not matched.has(first): continue
		var pair: Array = matched[first]
		matched.erase(first)
		var loop: Array[String] = [pair[0],pair[1]]
		var found := true
		while found and loop[0]!=loop[-1]:
			found = false
			for key in incident[loop[-1]]:
				if not matched.has(key): continue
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
		# Open seams or clothing can prevent a closed polygon.
		var center:=skeleton.to_global(damage_pose(skeleton.find_bone(group)).origin)
		var radius:=.093 if group=="head" or group.begins_with("thigh") else .059
		for node in [attachment,fragment]:
			var plug:=MeshInstance3D.new()
			var shape:=SphereMesh.new()
			shape.radial_segments=10
			shape.rings=5
			shape.radius=radius
			shape.height=radius*2
			plug.mesh=shape
			plug.material_override=tissue()
			node.add_child(plug)
			plug.global_position=center
		stumps[group]=attachment
		return
	var material := tissue()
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
