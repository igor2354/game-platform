extends SceneTree

func _initialize() -> void:
	build.call_deferred()

func build() -> void:
	var scene: PackedScene = load("res://resources/core/zombie_3d/ZombieRig.glb")
	var model := scene.instantiate()
	root.add_child(model)
	var skeleton: Skeleton3D = model.find_children("*", "Skeleton3D", true, false)[0]
	var source: MeshInstance3D = model.find_children("*", "MeshInstance3D", true, false)[0]
	var processor = load("res://scripts/core/zombie_damage_geometry_3d.gd").new()
	model.add_child(processor)
	processor.skeleton = skeleton
	processor.source = source
	processor._partition()
	if processor.source_triangle_count == 0 or processor.source_triangle_count != processor.section_triangle_count:
		printerr("FAIL: section triangle count differs")
		quit(1)
		return
	var directory: String = ProjectSettings.globalize_path(processor.SECTION_DIR)
	DirAccess.make_dir_recursive_absolute(directory)
	for group in processor.cached_meshes:
		var mesh: ArrayMesh = processor.cached_meshes[group]
		var result := ResourceSaver.save(mesh, processor.SECTION_DIR + group + ".res")
		if result != OK:
			printerr("FAIL saving ", group, ": ", result)
			quit(1)
			return
	print("SAVED ", processor.cached_meshes.size(), " sections; ", processor.source_triangle_count, " triangles")
	model.queue_free()
	quit()
