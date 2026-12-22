extends SceneTree

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var menu := preload("res://scenes/frontend.tscn").instantiate()
	menu.load_user_settings = false
	menu.test_settings_directory = "user://"
	root.add_child(menu)
	menu.buttons.polygon.pressed.emit()
	await snap("menu")
	menu.buttons.movement_course.pressed.emit()
	var stage = menu.game
	for entry in [[2,0,"start"],[74,3,"gap"],[131,0,"ford"],[156,-1.3,"swim"],[197.8,0,"finish"]]:
		stage.player.relocate(Vector3(entry[0],entry[1]+.01,0),false)
		stage.camera_initialized = false
		if entry[2]=="finish": stage.checkpoint = 9
		if entry[2] in ["swim","finish"]: Input.action_press("core_right")
		for i in 52: await physics_frame
		await snap(entry[2])
		Input.action_release("core_right")
	quit()

func snap(id: String) -> void:
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	var path := preload("res://tools/media_paths.gd").path("docs/core/course_20261213/autumn_camp/"+id+".png")
	print(id," ",path," ",image.save_png(path))
