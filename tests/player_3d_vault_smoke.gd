extends "res://tests/player_3d_traversal_pose_smoke.gd"

func run() -> void:
	preload("res://scripts/ui/control_bindings.gd").access(self,false)
	for spec in [Vector2(.32,.54),Vector2(.58,.84),Vector2(.85,1.15),Vector2(1.70,.92)]:
		for direction: float in [1.0,-1.0]:
			await cross_barrier(spec,direction,false)
			await cross_barrier(spec,direction,true)
	for path in ["res://scenes/core/polygon_3d.tscn","res://scenes/campaign/hub_3d.tscn","res://scenes/campaign/village_3d.tscn"]:
		await check_stage(path)
	print("VAULT_3D failures=",failures)
	quit(int(failures>0))

func cross_barrier(spec: Vector2, direction: float, automatic: bool) -> void:
	var world := TraversalGeometry.new()
	root.add_child(world)
	fixture(world,Vector3(0,-.4,0),Vector3(20,.8,4),Color.GRAY)
	fixture(world,Vector3(0,spec.y*.5,0),Vector3(spec.x,spec.y,1.3),Color.WHITE)
	var hero := preload("res://scripts/core/player_3d.gd").new()
	hero.geometry = world
	hero.position = Vector3(-direction*(spec.x*.5+(.7 if automatic else .5)),.025,0)
	hero.facing = direction
	world.add_child(hero)
	for i in 18: await rendered_frame()
	var action := "core_right" if direction>0 else "core_left"
	if automatic:
		Input.action_press("core_sprint")
		Input.action_press(action)
	else:
		Input.action_press("core_jump")
	var m = hero.model
	var edge := Vector3(-direction*spec.x*.5,spec.y,0)
	var palm := edge+Vector3(.1*direction,.035,.3*direction)
	var gap := INF
	var contact := 0
	var clearance := INF
	var knee_clearance := INF
	var lowest := INF
	var peak := 0.0
	var samples := 0
	var previous: Vector3 = m.rig.to_global(m._joint("pelvis"))
	var step := 0.0
	var reversal := 0.0
	var knee_step := 0.0
	var prev_knee: Vector3 = m.rig.to_global(m._joint("r_shin"))
	for i in 80:
		await rendered_frame()
		if hero.visual_mode != "vault":
			if samples>0: break
			continue
		samples += 1
		var hip: Vector3 = m.rig.to_global(m._joint("pelvis"))
		peak = maxf(peak,hip.y)
		step = maxf(step,hip.distance_to(previous))
		reversal = maxf(reversal,(previous.x-hip.x)*direction)
		previous = hip
		var knee: Vector3 = m.rig.to_global(m._joint("r_shin"))
		knee_step = maxf(knee_step,knee.distance_to(prev_knee))
		prev_knee = knee
		var dist: float = palm.distance_to(m.rig.to_global(m._joint("r_hand_anchor")))
		gap = minf(gap,dist)
		if dist<.035: contact += 1
		for prefix in ["r_","l_"]:
			for joint in ["foot","toes","shin"]:
				var pos: Vector3 = m.rig.to_global(m._joint(prefix+joint))
				lowest = minf(lowest,pos.y)
				if absf(pos.x)<spec.x*.5+.03:
					if joint=="shin": knee_clearance = minf(knee_clearance,pos.y-spec.y)
					else: clearance = minf(clearance,pos.y-spec.y)
	Input.action_release(action)
	Input.action_release("core_sprint")
	Input.action_release("core_jump")
	print("VAULT ",spec," dir=",direction," auto=",automatic," n=",samples," palm=%.3f hold=%d boot=%.3f knee=%.3f floor=%.3f peak=%.3f step=%.3f back=%.3f knee_step=%.3f"%[gap,contact,clearance,knee_clearance,lowest,peak,step,reversal,knee_step])
	check(samples>0 and hero.is_on_floor() and hero.position.x*direction>spec.x*.5,"lands on far side")
	check(contact>=2,"support palm takes weight")
	check(is_finite(clearance) and is_finite(knee_clearance) and clearance>.015 and knee_clearance>.025 and lowest>-.005,"boots and knees clear barrier and floor")
	check(step<(.28 if automatic else .20) and reversal<.015 and peak<spec.y+.71 and knee_step<.42,"continuous arc")
	world.queue_free()
	await process_frame

# Use the same obstacle on all three maps, with their normal stage and combat updates.
func check_stage(path: String) -> void:
	var stage = load(path).instantiate()
	stage.load_user_settings = false
	stage.set_meta("ubertest_virtual_input",true)
	root.add_child(stage)
	for enemy in stage.combat.enemies: enemy.set_test_frozen(true)
	var hero = stage.player
	var origin: Vector3 = hero.position+Vector3.UP*8.0
	fixture(stage,origin+Vector3.DOWN*.4,Vector3(24,.8,4),Color.GRAY)
	fixture(stage,origin+Vector3(2,.42,0),Vector3(.58,.84,1.3),Color.WHITE)
	hero.relocate(origin+Vector3.UP*.025,false)
	hero.facing = 1.0
	stage.combat.cursor_screen = stage.camera.unproject_position(origin+Vector3(10,1.4,0))
	for i in 20: await rendered_frame()
	Input.action_press("core_sprint")
	Input.action_press("core_right")
	var contact := 0
	var resumed := false
	var m = hero.model
	for i in 90:
		await rendered_frame()
		if hero.visual_mode=="vault":
			var hand: Vector3 = m.rig.to_global(m._joint("r_hand_anchor"))
			if hand.distance_to(origin+Vector3(1.81,.875,.3))<.035: contact += 1
		elif hero.position.x>origin.x+2.6 and hero.visual_mode=="sprint":
			resumed = true
			break
	Input.action_release("core_right")
	Input.action_release("core_sprint")
	check(contact>=2 and resumed,path+" sprint vault and resume")
	for i in 42: await rendered_frame()
	var hip: Vector3 = m.rig.to_global(m._joint("pelvis"))
	check(hero.is_on_floor() and hero.visual_mode=="idle" and absf(hip.x-hero.position.x)<.12,path+" returns to stance")
	stage.queue_free()
	await process_frame
