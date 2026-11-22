extends SceneTree

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var model: Node3D = load("res://resources/core/zombie_3d/ZombieRig.glb").instantiate()
	root.add_child(model)
	var skeleton: Skeleton3D = model.find_children("*", "Skeleton3D", true, false)[0]
	var source: MeshInstance3D = model.find_children("*", "MeshInstance3D", true, false)[0]
	var geometry = load("res://scripts/core/zombie_damage_geometry_3d.gd").new()
	model.add_child(geometry)
	var started := Time.get_ticks_msec()
	if not geometry.prepare(skeleton, source):
		printerr("FAIL: partition failed")
		quit(1)
		return
	print("PARTITION_MS=", Time.get_ticks_msec() - started)
	print("SOURCE_TRIANGLES=", geometry.source_triangle_count, " SECTION_TRIANGLES=", geometry.section_triangle_count)
	if geometry.source_triangle_count != geometry.section_triangle_count:
		printerr("FAIL: triangle count differs")
		quit(1)
		return
	var total := 0
	for section in geometry.sections.values():
		total += section.mesh.surface_get_arrays(0)[Mesh.ARRAY_INDEX].size() / 3
		if section.skin != source.skin:
			printerr("FAIL: skin mismatch")
			quit(1)
			return
		if section.mesh.surface_get_material(0) == null:
			printerr("FAIL: material missing")
			quit(1)
			return
	if total != geometry.source_triangle_count:
		printerr("FAIL: section sum differs")
		quit(1)
		return
	if not source.visible or geometry.activated:
		printerr("FAIL: original mesh should render until first sever")
		quit(1)
		return
	var body: RigidBody3D = geometry.sever("forearm_L", Vector3.RIGHT)
	if body == null or body.get_child_count() < 2 or geometry.sections["forearm_L"].visible or source.visible:
		printerr("FAIL: sever failed")
		quit(1)
		return
	geometry.reset()
	if geometry.sections["forearm_L"].visible or not source.visible:
		printerr("FAIL: reset failed")
		quit(1)
		return
	print("PASS: original geometry partition, sever and reset")
	model.queue_free()
	quit()
