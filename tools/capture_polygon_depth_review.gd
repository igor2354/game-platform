extends SceneTree
## Review images only; saves outside the runtime project.

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	root.size = Vector2i(1600,900)
	var stage = load("res://scenes/core/polygon_3d.tscn").instantiate()
	stage.set_meta("ubertest_virtual_input",true)
	stage.load_user_settings = false
	root.add_child(stage)
	for i in 8: await process_frame
	for layer in stage.find_children("*","CanvasLayer",true,false): layer.hide()
	for viewpoint in ["default","inspection"]:
		stage.inspection = viewpoint == "inspection"
		stage.update_camera(1.0)
		await RenderingServer.frame_post_draw
		var path: String = preload("res://tools/media_paths.gd").path("docs/core/polygon_depth_2026-11-23/"+viewpoint+".png")
		var error := root.get_texture().get_image().save_png(path)
		if error != OK: push_error("Capture failed: "+str(error))
		else: print("DEPTH_CAPTURE ",path)
	quit()
