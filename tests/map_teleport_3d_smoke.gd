extends SceneTree

var failures := 0

func _initialize() -> void:
	call_deferred("run")

func check(condition: bool, message: String) -> void:
	print(("PASS " if condition else "FAIL ")+message)
	if not condition: failures += 1

func key(code: Key) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.keycode = code
	event.pressed = true
	Input.parse_input_event(event)

func run() -> void:
	var menu := preload("res://scenes/frontend.tscn").instantiate()
	menu.load_user_settings = false
	root.add_child(menu)
	for id in ["polygon","hub","village"]:
		if id=="polygon": menu.launch(false)
		else:
			menu.select_level(id)
			if id=="hub": menu.launch(true)
		for frame in 15: await physics_frame
		var stage = menu.game
		key(KEY_ESCAPE)
		for frame in 4: await physics_frame
		check(paused and stage.death_menu.screen.visible,id+" opens Escape pause")
		stage.death_menu.debug_button.pressed.emit()
		stage.death_menu.debug_box.get_child(0).pressed.emit()
		await process_frame
		var map = stage.teleport_map
		check(map.visible and map.teleport_mode and map.visited.is_empty(),id+" opens full debug map without revealing the normal map")
		key(KEY_ESCAPE)
		for frame in 4: await physics_frame
		check(not map.visible and paused and stage.death_menu.debug_box.visible,id+" closes only the debug map on Escape")
		var point: Vector2 = map.player_point()+Vector2(130,-150)
		await teleport(stage,point)
		check(not paused and not map.visible and stage.player.is_on_floor(),id+" teleports and resumes grounded")
		check(absf(map.player_point().x-point.x)<75 and absf(stage.player.velocity.y)<.1,id+" selects nearby collision floor")
		if id=="polygon":
			for height in [350.0,540.0,760.0]:
				stage.pause_game()
				stage.death_menu.debug_button.pressed.emit()
				await teleport(stage,Vector2(2010,height-18))
				check(absf(map.player_point().y-height)<5 and stage.player.is_on_floor(),"selects the requested deck at y=%d" % height)
		menu.return_to_menu()
		await process_frame
	quit(0 if failures==0 else 1)

func teleport(stage,point: Vector2) -> void:
	stage.death_menu.debug_box.get_child(0).pressed.emit()
	await process_frame
	var map = stage.teleport_map
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	click.position = map.location_on_map(point)
	map.area._gui_input(click)
	for frame in 10: await physics_frame
