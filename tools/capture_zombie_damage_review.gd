extends SceneTree
const MEDIA = preload("res://tools/media_paths.gd")

func _initialize() -> void:
	run.call_deferred()

func capture(name: String) -> void:
	await process_frame
	await RenderingServer.frame_post_draw
	var path: String = MEDIA.path("docs/core/zombie_damage_2026-11-22/" + name + ".png")
	print("CAPTURE ", path, " result=", root.get_texture().get_image().save_png(path))

func run() -> void:
	var world := Node3D.new()
	root.add_child(world)
	var camera := Camera3D.new()
	camera.position = Vector3(0, 1.05, 3.3)
	world.add_child(camera)
	camera.look_at(Vector3(0, .9, 0))
	camera.fov = 38
	camera.make_current()
	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-35, -30, 0)
	light.light_energy = 2.0
	world.add_child(light)
	var model = load("res://resources/core/zombie_3d/ZombieRig.glb").instantiate()
	world.add_child(model)
	var skeleton: Skeleton3D = model.find_children("*", "Skeleton3D", true, false)[0]
	var source: MeshInstance3D = model.find_children("*", "MeshInstance3D", true, false)[0]
	var geometry = load("res://scripts/core/zombie_damage_geometry_3d.gd").new()
	model.add_child(geometry)
	geometry.prepare(skeleton, source)
	await capture("standing_sections")
	var animator: AnimationPlayer = model.find_children("*", "AnimationPlayer", true, false)[0]
	animator.play("attack")
	animator.seek(.25, true)
	var fragment: RigidBody3D = geometry.sever("forearm_L", Vector3.RIGHT)
	fragment.freeze = true
	await capture("detached_forearm")
	world.queue_free()
	await process_frame
	quit()
