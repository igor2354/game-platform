extends SceneTree

func _initialize() -> void:
	call_deferred("_capture")

func _capture() -> void:
	root.size=Vector2i(1280,720)
	var menu=load("res://scenes/frontend.tscn").instantiate()
	menu.load_user_settings=false
	menu.test_settings_directory=OS.get_environment("TEMP").path_join("hud-backdrop-capture-%d" % OS.get_process_id())
	root.add_child(menu)
	for i in 4: await process_frame
	menu.selected_level="native_polygon"
	menu.launch(false,false)
	for i in 8: await process_frame
	if not is_instance_valid(menu.game):
		push_error("Native polygon did not launch")
		quit(1)
		return
	var stage=menu.game
	var options=stage.game_hud.display_options
	options.hud_backdrop_enabled=true
	options.hud_backdrop_color=Color("080d11")
	options.hud_backdrop_opacity=0.55
	options.changed.emit()
	for i in 3: await process_frame
	await RenderingServer.frame_post_draw
	var destination:=OS.get_environment("UBERSHRIKE_HUD_CAPTURE")
	var result:=root.get_texture().get_image().save_png(destination)
	print("HUD_GAME_BACKDROP_CAPTURE ",destination," ",result)
	menu.queue_free()
	quit(0 if result==OK else 1)
