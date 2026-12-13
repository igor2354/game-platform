extends SceneTree

func _initialize() -> void:
	call_deferred("_capture")

func _capture() -> void:
	root.size=Vector2i(1280,800)
	preload("res://scripts/ui/display_options.gd").access(self,false)
	var panel=preload("res://scripts/ui/display_panel.gd").new()
	root.add_child(panel)
	panel.open()
	panel.tabs.current_tab=1
	panel.backdrop_toggle.button_pressed=true
	panel.backdrop_selector.select(clampi(int(OS.get_environment("UBERSHRIKE_HUD_VARIANT")),0,2))
	panel._update_preview()
	for i in 5: await process_frame
	await RenderingServer.frame_post_draw
	var destination:=OS.get_environment("UBERSHRIKE_HUD_CAPTURE")
	if destination.is_empty():
		push_error("UBERSHRIKE_HUD_CAPTURE is required")
		quit(1)
		return
	var result:=root.get_texture().get_image().save_png(destination)
	print("HUD_INTERFACE_CAPTURE ",destination," ",result)
	panel.free()
	quit(0 if result==OK else 1)
