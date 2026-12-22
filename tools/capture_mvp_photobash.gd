extends SceneTree

const MEDIA = preload("res://tools/media_paths.gd")
const ZOOM := 0.21
const FRAME_WIDTH := 1600
const FRAME_HEIGHT := 900
const STEP := 1280

func _initialize() -> void:
	capture.call_deferred()

func capture() -> void:
	var scene = load("res://scenes/campaign/village_3d.tscn").instantiate()
	scene.load_user_settings = false
	root.add_child(scene)
	await process_frame
	var frame_size := root.get_visible_rect().size
	if frame_size != Vector2(FRAME_WIDTH,FRAME_HEIGHT):
		push_error("Expected %s, got %s" % [Vector2(FRAME_WIDTH,FRAME_HEIGHT),frame_size])
		quit(1)
		return
	scene.set_process(false)
	scene.player.set_physics_process(false)
	scene.combat.set_process(false)
	scene.combat.set_physics_process(false)
	scene.player.model.visible = false
	for node in scene.get_children():
		if node is CanvasLayer:
			node.visible = false
	scene.camera_settings.camera_cutaway_3d = false
	var camera: Camera3D = scene.camera
	camera.size = FRAME_HEIGHT / scene.geometry.U / ZOOM
	var left: float = scene.geometry.bounds.position.x / scene.geometry.U
	var right: float = scene.geometry.bounds.end.x / scene.geometry.U
	var center_y: float = (scene.geometry.bounds.position.y + scene.geometry.bounds.end.y) * .5 / scene.geometry.U
	var pixels_per_meter: float = scene.geometry.U * ZOOM
	var span: float = (right - left) * pixels_per_meter
	var count := ceili((span - FRAME_WIDTH) / STEP) + 1
	var output := MEDIA.path("docs/locations/mvp_village/Проверки/photobash_capture_2026-12-17/Кадры")
	print("CAPTURE span=", span, " count=", count, " output=", output)
	for index in count:
		var start_px := index * STEP
		var world_x: float = left + (start_px + FRAME_WIDTH * .5) / pixels_per_meter
		camera.global_position.x = world_x
		camera.global_position.y = center_y
		await RenderingServer.frame_post_draw
		var filename := output.path_join("кадр_%02d.png" % (index + 1))
		var error := root.get_texture().get_image().save_png(filename)
		print("FRAME ", index + 1, " ", filename, " error=", error)
		if error != OK:
			quit(1)
			return
	quit()
