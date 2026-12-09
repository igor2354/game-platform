extends SceneTree

# Local folds may stretch under normal skinning. Treat widespread stretching
# as a regression and sample the tight bends in both facing directions.
const EDGE_RATIO_LIMIT := 1.65

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var stage = preload("res://scenes/core/polygon_3d.tscn").instantiate()
	stage.load_user_settings = false
	root.add_child(stage)
	var model = stage.player.model
	var rig: Skeleton3D = model.rig
	var mesh: MeshInstance3D = model.model.find_children("*","MeshInstance3D",true,false)[0]
	var arrays := mesh.mesh.surface_get_arrays(0)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var triangles: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
	var bindings := PackedInt32Array()
	for bind in mesh.skin.get_bind_count():
		bindings.append(rig.find_bone(mesh.skin.get_bind_name(bind)))
		assert(bindings[bind]>=0)
	var edges := []
	for index in range(0,triangles.size(),87):
		var a := triangles[index]
		var b := triangles[index+1]
		var length := vertices[a].distance_to(vertices[b])
		if length>.005:
			edges.append([a,b,length])
	var modes: Array = model.REFERENCE.CLIPS.keys()
	modes.append_array(["stairs","stairs_idle","ledge_hang","mantle","vault","get_up","finisher"])
	var failures := 0
	for mode in modes:
		var worst_percentile := 0.0
		for facing in [-1.0,1.0]:
			for phase in [.0,.16,.33,.50,.66,.84]:
				model.animate(mode,phase,facing,0.0)
				var transforms: Array[Transform3D] = []
				for bind in bindings.size():
					transforms.append(rig.get_bone_global_pose(bindings[bind])*mesh.skin.get_bind_pose(bind))
				var ratios := PackedFloat32Array()
				for edge in edges:
					if not is_finite(edge[2]): continue
					var a := deform(edge[0],vertices,bones,weights,transforms)
					var b := deform(edge[1],vertices,bones,weights,transforms)
					if not a.is_finite() or not b.is_finite():
						failures += 1
						continue
					ratios.append(a.distance_to(b)/edge[2])
				ratios.sort()
				worst_percentile = maxf(worst_percentile,ratios[floori(ratios.size()*.99)])
		if worst_percentile>EDGE_RATIO_LIMIT: failures += 1
		print(("PASS " if worst_percentile<=EDGE_RATIO_LIMIT else "FAIL "),mode," deformed edge p99=",worst_percentile)
	print("SOFIA_SKIN failures=",failures," modes=",modes.size()," sampled edges=",edges.size())
	quit(int(failures>0))

func deform(vertex: int,positions: PackedVector3Array,bones: PackedInt32Array,weights: PackedFloat32Array,transforms: Array[Transform3D]) -> Vector3:
	var result := Vector3.ZERO
	for influence in 4:
		var slot := vertex*4+influence
		if weights[slot]>.0001:
			result += (transforms[bones[slot]]*positions[vertex])*weights[slot]
	return result
