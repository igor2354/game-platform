extends SceneTree

var failures := 0

func _initialize() -> void:
	run.call_deferred()

func check(condition: bool, label: String) -> void:
	print("PASS " if condition else "FAIL ", label)
	if not condition: failures += 1

func run() -> void:
	var hub = load("res://scenes/campaign/hub_3d.tscn").instantiate()
	hub.load_user_settings = false
	root.add_child(hub)
	var player = hub.player
	var flight: PackedVector3Array = hub.geometry.stair_flights[0]
	player.position = flight[0] + Vector3.UP * .02
	for i in 12: await physics_frame
	var ascent := "core_right" if flight[1].x > flight[0].x else "core_left"
	var descent := "core_left" if ascent == "core_right" else "core_right"
	Input.action_press("core_up")
	Input.action_press(ascent)
	for i in 12: await physics_frame
	var up_phase: float = player.visual_phase
	var up_y: float = player.position.y
	check(player.visual_mode == "stairs" and up_y > flight[0].y + .10, "Hub input enters first stair flight and displays stair gait")
	for i in 6: await physics_frame
	check(absf(angle_difference(player.visual_phase * TAU, up_phase * TAU)) > .2, "stair gait advances while climbing")
	Input.action_release("core_up")
	Input.action_release(ascent)
	for i in 8: await physics_frame
	var stopped: float = player.visual_phase
	for i in 4: await physics_frame
	check(player.visual_mode == "stairs_idle" and is_equal_approx(stopped, player.visual_phase), "stopping on flight settles to stance and holds phase")
	up_y = player.position.y
	Input.action_press(descent)
	for i in 8: await physics_frame
	Input.action_release(descent)
	check(player.visual_mode == "stairs" and player.position.y < up_y - .08, "reversing partway descends with stair gait")
	for direction in [1.0, -1.0]:
		player.stairs_3d.clear(player)
		player.reset()
		player.position = flight[0] + Vector3.UP * .02
		for i in 12: await physics_frame
		player.facing = direction
		player.shown_face = 1.0
		Input.action_press("core_dash")
		await physics_frame
		await physics_frame
		Input.action_release("core_dash")
		var expected := "dash" if direction > 0 else "dash_back"
		check(player.mode == "dash" and player.visual_mode == expected, "dash direction selects " + expected)
		for i in 30: await physics_frame
		check(player.visual_mode != expected, expected + " returns to locomotion")
	hub.queue_free()
	await process_frame

	var model = load("res://scripts/core/player_3d_model.gd").new()
	root.add_child(model)
	for facing in [-1.0, 1.0]:
		for mode in ["dash", "dash_back", "slide"]:
			model.animate(mode, .08, facing)
			var start: Vector3 = model._joint("r_foot")
			model.animate(mode, .42, facing)
			var peak: Vector3 = model._joint("r_foot")
			model.animate(mode, 1.0, facing)
			check(start.distance_to(peak) > .04 and model._joint("r_foot").distance_to(peak) > .04, mode + " legs change at entry and exit")
	model.queue_free()
	await process_frame
	await jump_and_parkour()
	await village_authored_mantle()
	await polygon_ladder_ledge()
	print("TRAVERSAL_POSE failures=", failures)
	quit(int(failures > 0))

class TraversalGeometry extends Node3D:
	var ladder_rects: Array[Rect2] = []
	func point(p: Vector2) -> Vector3:
		return Vector3(p.x,760.0-p.y,0)/100.97598

func rendered_frame() -> void:
	await physics_frame
	await create_timer(0.0).timeout

func fixture(parent: Node3D, at: Vector3, size: Vector3, tint: Color) -> void:
	var body := StaticBody3D.new()
	body.position = at
	var collision := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	collision.shape = shape
	body.add_child(collision)
	var visual := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	visual.mesh = box
	var material := StandardMaterial3D.new()
	material.albedo_color = tint
	visual.material_override = material
	body.add_child(visual)
	parent.add_child(body)

func capture(camera: Camera3D, player: CharacterBody3D, label: String) -> void:
	var args := OS.get_cmdline_user_args()
	if args.is_empty() or DisplayServer.get_name()=="headless": return
	if args.size()>1 and not label.begins_with(args[1]): return
	var target := player.position+Vector3(0,.95,0)
	camera.position = target+Vector3(.32,1.3,7)
	camera.look_at(target)
	await RenderingServer.frame_post_draw
	check(root.get_texture().get_image().save_png(args[0].path_join(label+".png"))==OK,"saved "+label)

func jump_and_parkour() -> void:
	var geometry := TraversalGeometry.new()
	root.add_child(geometry)
	fixture(geometry,Vector3(0,-.4,0),Vector3(34,.8,4),Color("5c7381"))
	fixture(geometry,Vector3(0,.785,0),Vector3(4,1.57,2),Color("507c77"))
	fixture(geometry,Vector3(8,.42,0),Vector3(.58,.84,2),Color("927749"))
	fixture(geometry,Vector3(13.5,.92,0),Vector3(2.4,1.84,2),Color("507c77"))
	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 3.45
	geometry.add_child(camera)
	var key_light := DirectionalLight3D.new()
	key_light.rotation_degrees = Vector3(-38,-27,0)
	key_light.light_energy = 1.35
	geometry.add_child(key_light)
	var player := preload("res://scripts/core/player_3d.gd").new()
	player.geometry = geometry
	player.position = Vector3(-7,.025,0)
	geometry.add_child(player)
	for i in 12: await rendered_frame()
	Input.action_press("core_jump")
	var bent := false
	var extended := false
	var sample := Vector3.ZERO
	var extension := 0.0
	for i in 100:
		await rendered_frame()
		if player.visual_mode!="jump": continue
		var knee: Vector3 = player.model._joint("r_shin")
		var hip: Vector3 = player.model._joint("r_thigh")
		var boot: Vector3 = player.model._joint("r_foot")
		if not bent and absf(player.visual_phase-.5)<.065:
			bent = knee.z > hip.z+.16
			sample = boot-hip
			if bent: await capture(camera,player,"01-jump")
		if bent and player.visual_phase>.86:
			extension = (boot-hip).distance_to(sample)
			extended = extension>.17
			break
	Input.action_release("core_jump")
	check(bent and extended,"real jump tucks the lead knee then extends the foot by %.3f m" % extension)
	var peak := 0.0
	var peak_toe_height := INF
	var loaded_pose := false
	for i in 28:
		await rendered_frame()
		var model := player.model
		if model.landing_compression>peak:
			peak = model.landing_compression
			var right_toe: Vector3 = model.rig.to_global(model._joint("r_toes"))
			var left_toe: Vector3 = model.rig.to_global(model._joint("l_toes"))
			peak_toe_height = minf(right_toe.y,left_toe.y)-player.position.y
		if peak>.05 and not loaded_pose:
			loaded_pose = true
			await capture(camera,player,"05-landing")
	check(peak>.05 and absf(peak_toe_height)<.06 and player.model.landing_compression<.001,"landing bends knees with a boot at ground level, then recovers (%.3f / %.3f m)" % [peak,peak_toe_height])
	player.tuning.fall_damage_enabled = false
	player.relocate(Vector3(-7,2.1,0),false)
	var drop_peak := 0.0
	for i in 100:
		await rendered_frame()
		drop_peak = maxf(drop_peak,player.model.landing_compression)
	check(drop_peak>peak+.025,"a higher drop visibly loads the legs more (%.3f m)" % drop_peak)
	for direction: float in [1.0,-1.0]:
		player.reset()
		player.tuning.parkour_hold_move_enabled = false
		player.relocate(Vector3(-direction*2.52,.025,0),false)
		player.facing = direction
		for i in 12: await rendered_frame()
		Input.action_press("core_jump")
		for i in 30: await rendered_frame()
		check(player.visual_mode=="ledge_hang" and is_equal_approx(player.model.mantle_clip.frame,12.0),"Space plays the authored hang toward %.0f" % direction)
		var ledge: Vector3 = player.traversal_adapter.to3(player.parkour.ledge)
		var gap := 0.0
		for slot in 2:
			var prefix := "r_" if slot==0 else "l_"
			var side := 1.0 if slot==0 else -1.0
			var forward := .045 if slot==0 else .052
			var target := ledge+Vector3(forward*direction,.032,side*.203*direction)
			gap = maxf(gap,player.model.rig.to_global(player.model._joint(prefix+"hand_anchor")).distance_to(target))
		check(gap<.05,"both palms reach the physical ledge (%.3f m)" % gap)
		var brace: Vector3 = player.model.rig.to_global(player.model._joint("r_toes"))
		var shin: Vector3 = player.model.rig.to_global(player.model._joint("r_shin"))
		check(absf(brace.x-ledge.x)<.09 and brace.y>player.position.y+.19 and (shin.x-ledge.x)*direction<-.03,"leading boot braces against the wall, knee stays outside (%.3f / %.3f m)" % [(brace.x-ledge.x)*direction,(shin.x-ledge.x)*direction])
		if direction>0.0: await capture(camera,player,"02-hang")
		Input.action_release("core_jump")
		await rendered_frame()
		Input.action_press("core_jump")
		var pulled := false
		var reached := false
		var highest_frame := 0.0
		for i in 85:
			await rendered_frame()
			if player.visual_mode=="mantle":
				highest_frame = maxf(highest_frame,player.model.mantle_clip.frame)
				if player.model.mantle_clip.frame>=26 and player.model.mantle_clip.frame<=35:
					var palm: Vector3 = player.model.rig.to_global(player.model._joint("r_hand_anchor"))
					reached = reached or (palm.x-ledge.x)*direction>.15
			if not pulled and player.visual_mode=="mantle" and player.model.mantle_clip.frame>=50 and player.model.mantle_clip.frame<=56:
				pulled = true
				var toe: Vector3 = player.model.rig.to_global(player.model._joint("r_toes"))
				check(absf(toe.y-ledge.y)<.085,"front boot takes support on the top (%.3f m)" % absf(toe.y-ledge.y))
				if direction>0.0: await capture(camera,player,"03-mantle")
			if pulled and not player.parkour.active: break
		Input.action_release("core_jump")
		for i in 10: await rendered_frame()
		check(reached and highest_frame>61.0 and pulled and player.is_on_floor() and player.position.y>1.5,"authored hand repositioning and late step play before locomotion")
	player.reset()
	player.facing = 1.0
	player.relocate(Vector3(7.21,.025,0),false)
	for i in 12: await rendered_frame()
	Input.action_press("core_jump")
	var crossed := false
	var vault_load := 0.0
	for i in 75:
		await rendered_frame()
		if not crossed and player.visual_mode=="vault" and player.visual_phase>.47 and player.visual_phase<.64:
			crossed = true
			var model := player.model
			check(model._joint("r_shin").z>model._joint("r_thigh").z+.19,"vault leads with a tucked knee")
			await capture(camera,player,"04-vault")
		if crossed and not player.parkour.active: break
	Input.action_release("core_jump")
	for i in 10:
		await rendered_frame()
		vault_load = maxf(vault_load,player.model.landing_compression)
	check(vault_load>.045,"vault absorbs its landing")
	check(crossed and player.is_on_floor() and player.position.x>8.5,"vault crosses the rail and lands on the far side")
	for direction: float in [1.0,-1.0]:
		await check_running_mantle(player,camera,Vector3(-direction*2.0,1.57,0),direction,true)
		await check_standing_mantle(player,camera,Vector3(13.5-direction*1.2,1.84,0),direction)
	await check_authored_running_jump(player,camera)
	geometry.queue_free()
	await process_frame

func check_authored_running_jump(player: CharacterBody3D, camera: Camera3D) -> void:
	for sprinting in [false,true]:
		player.reset()
		player.relocate(Vector3(-15,.02,0),false)
		player.facing = 1.0
		for i in 12: await rendered_frame()
		Input.action_press("core_right")
		if sprinting: Input.action_press("core_sprint")
		for i in 40: await rendered_frame()
		check(player.mode==("sprint" if sprinting else "run"), "jump test reaches the intended approach speed")
		Input.action_press("core_jump")
		var flight := false
		var recovery := false
		var exited := false
		var authored := false
		var filmed := false
		for i in 120:
			await rendered_frame()
			var clip = player.model.run_jump_clip
			flight = flight or (player.visual_mode=="jump" and not player.is_on_floor())
			authored = authored or clip.weight>0.0
			recovery = recovery or (clip.weight>0.0 and clip.frame>=63.0 and player.is_on_floor())
			if not filmed and clip.weight>0.0 and clip.frame>=33.0 and not player.is_on_floor():
				filmed = true
				await capture(camera,player,"09-authored-run-flight")
			if flight and player.is_on_floor() and (sprinting or recovery) and clip.weight==0.0:
				exited = true
				break
		Input.action_release("core_right")
		Input.action_release("core_sprint")
		Input.action_release("core_jump")
		check(authored!=sprinting and (sprinting or recovery) and exited,
			"run uses authored flight and recovery, sprint uses the existing animation (%s)" % sprinting)

func check_standing_mantle(player: CharacterBody3D, camera: Camera3D, edge: Vector3, direction: float, fixture_view := true) -> void:
	player.reset()
	var approach := edge-Vector3.RIGHT*direction*.52
	var ground: Dictionary = player.ray(approach+Vector3.UP*.1,approach-Vector3.UP*2.7)
	check(not ground.is_empty(),"standing ledge has a clear approach")
	if ground.is_empty(): return
	var start: Vector3 = ground.position+Vector3.UP*.016
	player.relocate(start,false)
	player.facing = direction
	for i in 12: await rendered_frame()
	Input.action_press("core_jump")
	var takeoff := false
	var early_frame := false
	for i in 70:
		await rendered_frame()
		if player.visual_mode=="ledge_jump" and player.model.mantle_clip.standing:
			early_frame = early_frame or player.model.mantle_clip.frame<12
			if not takeoff and player.position.y>start.y+.12 and direction>0.0 and fixture_view:
				await capture(camera,player,"08-standing-01-takeoff")
			takeoff = takeoff or player.position.y>start.y+.12
		if player.visual_mode=="ledge_hang": break
	check(early_frame and takeoff and player.parkour.standing_grab and player.visual_mode=="ledge_hang",
		"standing jump plays preparation and lifts the capsule into a grip (facing %.0f)" % direction)
	for i in 20: await rendered_frame()
	var grip_gap := 0.0
	for side in ["r_","l_"]:
		var hand: Vector3 = player.model.rig.to_global(player.model._joint(side+"hand"))
		grip_gap = maxf(grip_gap,Vector2(hand.x-edge.x,hand.y-edge.y).length())
	check(player.visual_mode=="ledge_hang" and absf(player.model.mantle_clip.frame-33.0)<.01 and grip_gap<.13,
		"standing grip waits within %.3f m of the ledge" % grip_gap)
	if fixture_view and direction>0.0 and player.visual_mode=="ledge_hang": await capture(camera,player,"08-standing-02-grip")
	Input.action_release("core_jump")
	await rendered_frame()
	Input.action_press("core_jump")
	var late_frame := false
	var top_frame := false
	for i in 100:
		await rendered_frame()
		if not top_frame and player.parkour.standing_grab and player.model.mantle_clip.frame>=85.0:
			top_frame = true
			if fixture_view and direction>0.0: await capture(camera,player,"08-standing-03-top")
		late_frame = late_frame or (player.parkour.standing_grab and player.model.mantle_clip.frame>=93.0)
		if not player.parkour.active: break
	Input.action_release("core_jump")
	check(late_frame and player.is_on_floor() and player.position.y>=edge.y-.04 and (player.position.x-edge.x)*direction>0,
		"standing clip passes the ledge and lands on the top")

	player.relocate(start,false)
	player.facing = direction
	for i in 16: await rendered_frame()
	Input.action_press("core_jump")
	for i in 8: await rendered_frame()
	var preparing: bool = player.parkour.standing_grab and player.visual_mode=="ledge_jump"
	Input.action_press("core_crouch")
	for i in 40: await rendered_frame()
	Input.action_release("core_crouch")
	Input.action_release("core_jump")
	check(preparing and not player.parkour.active and player.position.y<start.y+.10,
		"crouch cancels the standing approach without regrabbing on held jump")

func check_running_mantle(player: CharacterBody3D, camera: Camera3D, edge: Vector3, direction: float, fixture_view: bool) -> void:
	player.tuning.parkour_hold_move_enabled = true
	var before := edge-Vector3.RIGHT*direction*4.25
	var approach_ground: Dictionary = player.ray(before+Vector3.UP*.15,before-Vector3.UP*2.5)
	check(not approach_ground.is_empty(),"running ledge has a clear approach")
	if approach_ground.is_empty(): return
	player.relocate(approach_ground.position+Vector3.UP*.015,false)
	player.facing = direction
	for i in 12: await rendered_frame()
	var action := "core_right" if direction>0 else "core_left"
	Input.action_press(action)
	for i in 90:
		await rendered_frame()
		if (edge.x-player.position.x)*direction<2.1: break
	Input.action_press("core_jump")
	var in_air := false
	var hung := false
	var attempt := []
	for i in 58:
		await rendered_frame()
		if not in_air and player.visual_mode=="jump" and player.model.mantle_clip.running and player.model.mantle_clip.frame>1.1:
			in_air = true
			if fixture_view and direction>0: await capture(camera,player,"06-running-jump")
		if i<4 or i%8==0: attempt.append([i,player.position,player.velocity,player.visual_mode,player.parkour.running_target])
		hung = player.parkour.running_grab and player.visual_mode=="ledge_hang"
		if hung: break
	if not hung: print("RUNNING_ATTEMPT edge=",edge," states=",attempt)
	check(in_air and hung,"running jump catches the actual edge and enters the authored hang (facing %.0f)" % direction)
	if hung:
		for i in 31: await rendered_frame()
		check(player.visual_mode=="ledge_hang" and absf(player.model.mantle_clip.frame-33.0)<.01,"holding jump leaves the runner hanging until a second press")
		if fixture_view and direction>0: await capture(camera,player,"07-running-hang")
		Input.action_release("core_jump")
		await rendered_frame()
		Input.action_press("core_jump")
		var moved_to_next_pose := false
		for i in 90:
			await rendered_frame()
			moved_to_next_pose = moved_to_next_pose or (player.model.mantle_clip.running and player.model.mantle_clip.frame>=85.0)
			if not player.parkour.active: break
		check(moved_to_next_pose and player.is_on_floor() and player.position.y>=edge.y-.04 and (player.position.x-edge.x)*direction>0.0,"second press plays the running clip through to a safe landing")
	Input.action_release("core_jump")
	Input.action_release(action)

func village_authored_mantle() -> void:
	var stage := preload("res://scenes/campaign/village_3d.tscn").instantiate()
	stage.load_user_settings = false
	stage.set_meta("ubertest_virtual_input",true)
	root.add_child(stage)
	for i in 12: await rendered_frame()
	var hero: CharacterBody3D = stage.player
	for enemy in stage.combat.enemies: enemy.set_test_frozen(true)
	hero.invulnerable = true
	hero.tuning.parkour_hold_move_enabled = false
	# C04 is a real piece of cover in panel 03 of the Village blueprint.
	var edge: Vector3 = stage.geometry.point(stage.geometry.world_point("03",Vector2(8,2.1)))
	var origin := edge-Vector3.RIGHT*.52
	var ground: Dictionary = hero.ray(origin+Vector3.UP*.1,origin-Vector3.UP*2.7)
	check(not ground.is_empty(),"Village cover has a usable standing approach")
	if not ground.is_empty():
		hero.relocate(ground.position+Vector3.UP*.012,false)
		hero.facing = 1.0
		for i in 14: await rendered_frame()
		Input.action_press("core_jump")
		for i in 20: await rendered_frame()
		check(hero.visual_mode=="ledge_hang" and hero.model.mantle_clip.frame>=12.0,"Village C04 uses the authored catch")
		Input.action_release("core_jump")
		await rendered_frame()
		Input.action_press("core_jump")
		var late_step := false
		var reached_top := false
		for i in 85:
			await rendered_frame()
			late_step = late_step or hero.model.mantle_clip.frame>=51
			if late_step and not hero.parkour.active:
				reached_top = hero.is_on_floor() and hero.position.y>=edge.y-.04 and hero.position.x>edge.x
				break
		Input.action_release("core_jump")
		check(reached_top,"Village C04 plays through the late step and lands")
		hero.relocate(ground.position+Vector3.UP*.012,false)
		hero.tuning.parkour_hold_move_enabled = true
		for i in 12: await rendered_frame()
		Input.action_press("core_right")
		Input.action_press("core_jump")
		var held_climb := false
		for i in 30:
			await rendered_frame()
			if hero.visual_mode=="mantle" and hero.model.mantle_clip.frame>12.0:
				held_climb = true
				break
		Input.action_release("core_right")
		Input.action_release("core_jump")
		check(held_climb,"holding direction and jump starts the same authored clip in Village")
		await check_running_mantle(hero,stage.camera,edge,1.0,false)
	# C05 is higher than C04 and has room above the top to finish the jump.
	var standing_edge: Vector3 = stage.geometry.point(stage.geometry.world_point("03",Vector2(21,2.2)))
	await check_standing_mantle(hero,stage.camera,standing_edge,1.0,false)
	await village_armed_run_jump(stage)
	stage.queue_free()
	await process_frame

func village_armed_run_jump(stage: Node3D) -> void:
	var hero: CharacterBody3D = stage.player
	var combat: Node3D = stage.combat
	var origin: Vector3 = stage.geometry.point(stage.geometry.world_point("04",Vector2(1,0)))
	hero.relocate(origin+Vector3.UP*.02,false)
	hero.facing = 1.0
	combat.configure_loadout("stg44")
	combat.cursor_screen = stage.camera.unproject_position(origin+Vector3(10,1.4,0))
	for i in 12: await rendered_frame()
	Input.action_press("core_right")
	for i in 40: await rendered_frame()
	Input.action_press("core_jump")
	for i in 14: await rendered_frame()
	var clip = hero.model.run_jump_clip
	var mount: Node3D = combat.stg_model
	var hand: Vector3 = hero.model.rig.to_global(hero.model._joint("r_hand"))
	check(clip.frame>10.0 and clip.uses_authored_weapon(hero.model) and mount.visible
		and hand.distance_to(combat.pivot.to_global(combat.rear_grip))<.25
		and combat.pivot.global_basis.x.x>.3,
		"Village running jump carries STG-44 with the authored grip")
	Input.action_press("core_aim")
	for i in 4: await rendered_frame()
	check(combat.gun.aiming and clip.weight>0.0 and not clip.uses_authored_weapon(hero.model),
		"aiming in flight restores the normal weapon pose over the authored jump")
	Input.action_release("core_aim")
	Input.action_release("core_jump")
	Input.action_release("core_right")

func polygon_ladder_ledge() -> void:
	var geometry = preload("res://scenes/core/polygon_3d_geometry.tscn").instantiate()
	root.add_child(geometry)
	var hero := preload("res://scripts/core/player_3d.gd").new()
	hero.geometry = geometry
	geometry.add_child(hero)
	# The first ladder opening puts the 540px deck just above grounded reach.
	# Before the fix a jump from here could enter the old procedural hang.
	for moving in [false,true]:
		hero.reset()
		hero.relocate(geometry.point(Vector2(1446,760))+Vector3.UP*.016,false)
		hero.facing = 1.0
		for i in 12: await rendered_frame()
		if moving: Input.action_press("core_right")
		Input.action_press("core_jump")
		var airborne := false
		var caught := false
		var legacy_pose := false
		for i in 100:
			await rendered_frame()
			airborne = airborne or hero.visual_mode=="jump"
			if hero.visual_mode in ["ledge_hang","mantle"]:
				var authored: bool = hero.model.mantle_clip.standing and hero.model.mantle_clip.frame>=24.0
				caught = caught or (airborne and authored and hero.visual_mode=="ledge_hang")
				legacy_pose = legacy_pose or not authored
			if i==35 and not moving: Input.action_release("core_jump")
			if i==39 and not moving: Input.action_press("core_jump")
			if caught and not hero.parkour.active: break
		Input.action_release("core_right")
		Input.action_release("core_jump")
		check(caught and not legacy_pose and hero.is_on_floor() and hero.position.y>2.15,
			"Polygon first ladder uses the authored catch and completes the climb, direction held=%s" % moving)
	geometry.queue_free()
	await process_frame
