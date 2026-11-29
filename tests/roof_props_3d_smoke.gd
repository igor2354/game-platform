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
	root.get_texture().get_image().save_png(MEDIA.path("docs/core/blocking_depth_2026-11-29/"+name+".png"))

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
	stage.camera_settings.follow_speed = 0
	stage.camera_settings.camera_roof_adapt_3d = false
	await frames(8)
	var head: Vector3 = stage.player.position + Vector3.UP*(stage.player.capsule.height+.12)
	var ray := PhysicsRayQueryParameters3D.create(head,head+stage.camera.global_basis.z*24,1)
	check(not stage.get_world_3d().direct_space_state.intersect_ray(ray).is_empty(),name+" reproduces roof obstruction at requested pitch")
	await capture(name+"_before")
	stage.camera_settings.camera_roof_adapt_3d = true
	await frames(1)
	check(stage.camera_pitch>deg_to_rad(22),name+" entering adaptation does not snap")
	await frames(60)
	ray.to = head+stage.camera.global_basis.z*24
	check(stage.camera_pitch < deg_to_rad(24.9) and stage.get_world_3d().direct_space_state.intersect_ray(ray).is_empty(),name+" camera clears the roof")
	var pitch: float = stage.camera_pitch
	await capture(name+"_after")
	key(KEY_TAB)
	await frames(60)
	ray.to = head+stage.camera.global_basis.z*24
	check(stage.inspection and stage.get_world_3d().direct_space_state.intersect_ray(ray).is_empty(),name+" Tab also clears roof")
	stage.player.position.x = stage.geometry.point(Vector2(5700,760)).x if name == "polygon" else stage.geometry.bounds.position.x/stage.geometry.U+10
	stage.player.velocity = Vector3.ZERO
	await frames(3)
	check(stage.camera_pitch > pitch and stage.camera_pitch < deg_to_rad(25),name+" exiting raises angle gradually")
	await frames(60)
	check(is_equal_approx(stage.camera_pitch,deg_to_rad(25)),name+" outside pitch restored")

func approach_roof(stage: Node3D) -> void:
	stage.inspection = false
	stage.player.position = stage.geometry.point(Vector2(5670,760))+Vector3.UP*.015
	stage.player.velocity = Vector3.ZERO
	await frames(50)
	var open_pitch: float = stage.camera_pitch
	var before_roof := false
	Input.action_press("core_right")
	for i in 320:
		await physics_frame
		var x: float = stage.player.position.x*stage.geometry.U
		if x<6000 and stage.camera_pitch<open_pitch-deg_to_rad(1): before_roof = true
		if x>6320: break
	Input.action_release("core_right")
	check(before_roof,"walking camera starts lowering outdoors before reaching the roof")
	check(stage.player.position.x*stage.geometry.U>6320,"ordinary walking reaches the room (x=%.1f)" % (stage.player.position.x*stage.geometry.U))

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
	await frames(2)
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
	await frames(20)
	check(stage.props_3d.carrying and crate.position.y>.75,"Shift+G lifts the real crate")
	var carry_start: float = crate.position.x
	Input.action_press("core_right")
	await frames(26)
	Input.action_release("core_right")
	check(crate.position.x>carry_start+.2 and crate.position.y>.75,"lifted crate follows player across the floor")
	key(KEY_G)
	await frames(35)
	check(not crate.handled and crate.position.y<.45,"release restores rigid body and crate returns to floor")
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
	key(KEY_F8)
	await frames(8)
	await under_roof(stage,stage.geometry.point(Vector2(6350,760)),"polygon")
	await approach_roof(stage)
	if "--capture" in OS.get_cmdline_user_args():
		stage.game_hud.hide()
		stage.camera_settings.camera_pitch_3d = 9
		stage.player.position = stage.geometry.point(Vector2(4490,760-190*tan(deg_to_rad(35))))+Vector3.UP*.05
		stage.player.velocity = Vector3.ZERO
		stage.inspection = false
		await frames(45)
		await capture("ramp_side")
		stage.inspection = true
		await frames(12)
		await capture("ramp_tab")
	await menu.return_to_menu()
	menu.selected_level = "hub"
	menu.launch(true)
	stage = menu.game
	stage.set_meta("ubertest_virtual_input",true)
	await frames(8)
	await under_roof(stage,stage.geometry.point(stage.geometry.spawn_point),"hub")
	await menu.return_to_menu()
	menu.queue_free()
	await process_frame
	print("ROOF_PROPS failures=",failures)
	quit(int(failures>0))
