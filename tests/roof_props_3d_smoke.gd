extends SceneTree

const MEDIA = preload("res://tools/media_paths.gd")
var failures := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, label: String) -> void:
	if ok:
		print("PASS ",label)
	else:
		failures += 1
		push_error("FAIL "+label)

func key(code: Key, shifted := false) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.shift_pressed = shifted
	event.pressed = true
	root.push_input(event)
	event = event.duplicate()
	event.pressed = false
	root.push_input(event)

func frames(count: int) -> void:
	for i in count:
		await physics_frame
		await process_frame

func capture(name: String) -> void:
	if not "--capture" in OS.get_cmdline_user_args():
		return
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(MEDIA.path("docs/core/fixed_side_2026-11-30/"+name+".png"))

func fire_at(stage: Node3D, point: Vector3) -> void:
	var aim: Vector2 = stage.camera.unproject_position(point)
	# Headless windows have no OS cursor. Seed the virtual cursor in viewport coordinates.
	stage.combat.cursor_screen = root.get_visible_rect().get_center()
	var motion := InputEventMouseMotion.new()
	motion.position = aim
	motion.relative = (aim-stage.combat.cursor_screen)/stage.combat.gun.tuning.aim_mouse_sensitivity
	root.push_input(motion,true)
	await frames(22)
	check(stage.combat.cursor_screen.distance_to(aim)<1,"mouse motion puts the crosshair on the barrel")
	for pressed in [true,false]:
		var button := InputEventMouseButton.new()
		button.position = aim
		button.button_index = MOUSE_BUTTON_LEFT
		button.pressed = pressed
		Input.parse_input_event(button)
		await frames(18 if pressed else 3)

func under_roof(stage: Node3D, feet: Vector3, name: String) -> void:
	stage.player.position = feet+Vector3.UP*.02
	stage.player.velocity = Vector3.ZERO
	stage.camera_settings.camera_pitch_3d = 25
	stage.camera_settings.camera_yaw_3d = 29
	stage.update_camera(1.0)
	await frames(8)
	var side_view := Basis(Vector3.RIGHT,-deg_to_rad(1.65))
	check(stage.camera.basis.is_equal_approx(side_view),name+" uses the fixed reference angle under cover")
	var far_size: float = stage.camera.size
	key(KEY_TAB)
	await frames(3)
	check(stage.camera.size<far_size and stage.camera.size>far_size/stage.camera_settings.camera_close_zoom_3d,name+" Tab starts a smooth zoom")
	await frames(60)
	check(absf(stage.camera.size*stage.camera_settings.camera_close_zoom_3d-far_size)<.01 and stage.camera.basis.is_equal_approx(side_view),name+" Tab magnifies without angling the view")
	await capture(name+"_close")
	key(KEY_TAB)
	await frames(60)
	check(not stage.inspection and absf(stage.camera.size-far_size)<.01 and stage.camera.basis.is_equal_approx(side_view),name+" second Tab restores wide view at the same angle")

func walk_under_cover(stage: Node3D, start: Vector3, goal_x: float, name: String) -> void:
	stage.player.position = start+Vector3.UP*.025
	stage.player.velocity = Vector3.ZERO
	stage.player.invulnerable = true
	await frames(45)
	stage.update_camera(1.0)
	var basis_at_start: Basis = stage.camera.basis
	var previous: Vector3 = stage.camera.position
	var max_vertical := 0.0
	var max_horizontal := 0.0
	var stable := true
	Input.action_press("core_right")
	for i in 400:
		await frames(1)
		var current: Vector3 = stage.camera.position
		max_vertical = maxf(max_vertical,absf(current.y-previous.y))
		max_horizontal = maxf(max_horizontal,absf(current.x-previous.x))
		stable = stable and stage.camera.basis.is_equal_approx(basis_at_start)
		previous = current
		if stage.player.position.x>=goal_x: break
	Input.action_release("core_right")
	check(stage.player.position.x>=goal_x,name+" reaches the end of the test route through normal movement")
	check(stable and max_vertical<.008 and max_horizontal<.15,name+" stable while walking (max vertical %.4f m, horizontal %.4f m/frame)" % [max_vertical,max_horizontal])

func run() -> void:
	var menu = load("res://scenes/frontend.tscn").instantiate()
	menu.load_user_settings = false
	root.add_child(menu)
	await process_frame
	menu.selected_weapon = "stg44"
	menu.launch(false)
	var stage = menu.game
	stage.set_meta("ubertest_virtual_input",true)
	await frames(15)
	var crate = stage.props_3d.fixtures.get_child(0)
	key(KEY_F2)
	var overlay = stage.movement_overlay
	var tools: Node = overlay.tabs.get_tab_control(overlay.groups.find("Толкание")).get_child(0)
	var shortcut: Button
	for control in tools.get_children():
		if control is Button and control.text == "К ящику":
			shortcut = control
			break
	check(is_instance_valid(shortcut),"developer tools provide the crate shortcut")
	if is_instance_valid(shortcut):
		shortcut.pressed.emit()
	else:
		key(KEY_F2)
		stage.player.position = stage.geometry.point(Vector2(-460,760))+Vector3.UP*.02
	stage.player.facing = 1 # Away from the crate, as with the cursor on the other side.
	await frames(15)
	key(KEY_G)
	await frames(ceili(stage.player.tuning.kick_3d_double_tap*60)+2)
	check(stage.props_3d.grabbed==crate,"keyboard G grabs actual Polygon crate even with facing away")
	var before: float = crate.position.x
	Input.action_press("core_left")
	await frames(25)
	Input.action_release("core_left")
	check(crate.position.x < before-.12,"player moves the real crate through movement input")
	key(KEY_G)
	await frames(2)
	check(not is_instance_valid(stage.props_3d.grabbed),"keyboard G releases actual crate")
	await frames(12)
	stage.player.position = crate.position+Vector3(.83,-crate.position.y+.02,0)
	await frames(5)
	key(KEY_G,true)
	await frames(ceili(stage.player.model.grab_crate_clip.DURATION*60)+20)
	check(stage.props_3d.carrying and crate.position.y>.75,"Shift+G lifts the real crate (y %.3f)" % crate.position.y)
	var carry_start: float = crate.position.x
	Input.action_press("core_right")
	await frames(26)
	Input.action_release("core_right")
	check(crate.position.x>carry_start+.2 and crate.position.y>.75,"lifted crate follows player across the floor")
	key(KEY_G)
	await frames(35)
	check(not crate.handled and crate.position.y<.45,"release restores rigid body and crate returns to floor (y %.3f)" % crate.position.y)
	key(KEY_F8)
	await frames(12)
	check(not is_instance_valid(crate) and stage.props_3d.fixtures.get_child_count()==16,"F8 restores the original fixtures")
	var barrel: RigidBody3D = stage.props_3d.fixtures.get_child(2)
	stage.player.position = barrel.position+Vector3(.82,-barrel.position.y+.02,0)
	await frames(8)
	key(KEY_G)
	await frames(48)
	check(barrel.laid_down and absf(barrel.global_basis.y.z)>.9,"G lays down the actual barrel on its cylindrical side")
	key(KEY_G)
	await frames(5)
	stage.player.position = barrel.position+Vector3(1.65,-barrel.position.y+.02,0)
	stage.camera_settings.follow_speed = 0
	stage.combat.gun.tuning.recoil_enabled = false
	stage.combat.gun.tuning.sound_enabled = false
	stage.combat.gun.tuning.hip_spread = 0
	stage.combat.gun.tuning.hip_max_spread = 0
	stage.ragdoll_settings.explosion_visuals_enabled = false
	stage.ragdoll_settings.explosion_audio_enabled = false
	stage.player.invulnerable = true
	await frames(12)
	var shots: int = stage.combat.gun.shots_fired
	await fire_at(stage,barrel.global_position)
	print("Barrel trigger shots=",stage.combat.gun.shots_fired-shots," hits=",barrel.bullet_hits if is_instance_valid(barrel) else -1)
	check(stage.combat.gun.shots_fired>shots and (not is_instance_valid(barrel) or barrel.bullet_hits>0),"mouse aims and fires into the actual barrel")
	stage.player.invulnerable = false
	for attempt in 6:
		if attempt<4:
			key(KEY_F8)
		else:
			var previous_stage: Node = stage
			await menu.restart_current_level()
			stage = menu.game
			stage.set_meta("ubertest_virtual_input",true)
			check(not is_instance_valid(previous_stage),"menu restart replaces the level")
		await frames(9)
		barrel = stage.props_3d.fixtures.get_child(5)
		var after_reset: Vector3 = barrel.position
		stage.player.relocate(Vector3(barrel.position.x-.72,.025,0),false)
		await frames(8)
		var before_grab: Vector3 = barrel.position
		key(KEY_G)
		if attempt==0:
			# Wait for the single G to resolve before testing cancellation.
			var tap_ticks := ceili(stage.player.tuning.kick_3d_double_tap*60)
			await frames(tap_ticks+4)
			check(barrel.handled and stage.props_3d.tip_progress>0,"tilt started before cancellation")
			key(KEY_G)
			await frames(tap_ticks+2)
			check(not barrel.handled and absf(barrel.global_basis.y.y)>.95,"cancelled tilt restores upright and releases physics")
			key(KEY_G)
		await frames(48)
		var before_roll: float = barrel.position.x
		Input.action_press("core_right")
		await frames(23)
		Input.action_release("core_right")
		var travel: float = barrel.position.x-before_roll
		check(barrel.laid_down and stage.props_3d.grabbed==barrel and travel>.08 and travel<1.5,"barrel rolls on restart cycle %d (after reset %s, before grab %s, moved %.3f)" % [attempt+1,str(after_reset),str(before_grab),travel])
	key(KEY_F8)
	await frames(8)
	await under_roof(stage,stage.geometry.point(Vector2(6350,760)),"polygon")
	await walk_under_cover(stage,stage.geometry.point(Vector2(5670,760)),63.2,"Polygon roof entry")
	await menu.return_to_menu()
	menu.selected_level = "hub"
	menu.launch(true)
	stage = menu.game
	stage.set_meta("ubertest_virtual_input",true)
	await frames(8)
	await under_roof(stage,stage.geometry.point(stage.geometry.spawn_point),"hub")
	await menu.return_to_menu()
	await menu.return_to_menu()
	menu.select_level("village")
	stage = menu.game
	await frames(15)
	var start: Vector3 = stage.geometry.point(stage.geometry.world_point("05B",Vector2(5.3,0)))
	await walk_under_cover(stage,start,start.x+10.0,"Village barn floor and ladder")
	await under_roof(stage,stage.player.position,"village")
	await menu.return_to_menu()
	menu.queue_free()
	await process_frame
	print("ROOF_PROPS failures=",failures)
	quit(int(failures>0))
