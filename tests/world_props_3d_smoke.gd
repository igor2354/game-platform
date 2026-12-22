extends SceneTree

var failures := 0

func _initialize() -> void:
	run.call_deferred()

func check(condition: bool, label: String) -> void:
	if condition:
		print("PASS ",label)
	else:
		failures += 1
		push_error("FAIL "+label)

func frames(count: int) -> void:
	for i in count:
		await physics_frame

func run() -> void:
	var stage = load("res://scenes/core/polygon_3d.tscn").instantiate()
	stage.load_user_settings = false
	root.add_child(stage)
	await frames(15)
	var props = stage.props_3d
	var profile = stage.ragdoll_settings
	profile.explosion_audio_enabled = false
	profile.explosion_visuals_enabled = false
	var crate = props.fixtures.get_child(0)
	check(crate is RigidBody3D and crate.mass==8,"fixture crate uses rigid physics")
	for i in 4:
		crate.take_projectile_hit(25,crate.global_position,Vector3.RIGHT)
	await frames(3)
	check(not is_instance_valid(crate),"crate breaks after four 25 HP hits")
	var test_crate = props.spawn_prop(0,Vector3(2,.32,0))
	stage.player.position = Vector3(1.18,.015,0)
	stage.player.facing = 1
	await frames(10)
	props.toggle_grab()
	check(props.grabbed==test_crate,"G acquires reachable rigid prop")
	check(stage.player.model.grab_crate_clip.active,"crate grab starts Sofia's authored animation")
	var initial: float = test_crate.position.x
	Input.action_press("core_right")
	await frames(25)
	Input.action_release("core_right")
	check(test_crate.position.x>initial+.1,"held crate is moved by force")
	props.toggle_grab()
	check(not is_instance_valid(props.grabbed),"second G releases prop")
	test_crate.queue_free()
	# Real body_entered contact above both thresholds, as in the rolling-barrel report.
	var player = stage.player
	player.relocate(Vector3(-5,.02,0),false)
	var impact_barrel = props.spawn_prop(2,Vector3(-5.84,.28,0),Vector3(.54,.54,.54))
	impact_barrel.rotation.x = PI*.5
	impact_barrel.laid_down = true
	impact_barrel.linear_velocity = Vector3.RIGHT*5.0
	impact_barrel.angular_velocity = Vector3.FORWARD*(5.0/.27)
	var before_impact: float = player.health
	for step in 30:
		await physics_frame
		if player.health<before_impact: break
	check(player.health<before_impact and player.health>0,"rolling fuel barrel damages the player on physical contact")
	check(player.has_node("BlastRecovery"),"rolling fuel barrel above the speed threshold knocks the player down")
	impact_barrel.queue_free()
	player.reset()
	await frames(3)
	var tank = props.spawn_prop(2,Vector3(-8,.28,0),Vector3(.54,.54,.54))
	profile.fuel_projectile_detonation_enabled = false
	tank.take_projectile_hit(1,tank.global_position,Vector3.RIGHT)
	await frames(18)
	check(not props.patches.is_empty(),"puncture produces fuel on ground")
	props.ignite(Vector3(-8,0,0),2)
	var burning := false
	for patch in props.patches:
		burning = burning or patch.fire>0
	check(burning,"ignition starts burning")
	props.deposit(Vector3(-13,0,0),.06)
	props.deposit(Vector3(-12.70,0,0),.06)
	props.deposit(Vector3(-11.84,0,0),.06)
	props.ignite_segment(Vector3(-13.20,.03,0),Vector3(-12.95,.03,0))
	check(props.patches[-3].fire>0 and is_instance_valid(props.patches[-3].flame),"projectile path ignites the first fuel patch")
	await frames(40)
	check(props.patches[-2].fire>0 and props.patches[-1].fire<=0,"fire crosses connected fuel and leaves a disconnected patch alone")
	var barrel = props.spawn_prop(1,Vector3(-10,.28,0),Vector3(.54,.54,.54))
	barrel.take_projectile_hit(100,barrel.global_position,Vector3.RIGHT)
	check(barrel.fuse>=0,"explosive barrel arms from damage")
	await frames(30)
	check(not is_instance_valid(barrel),"armed barrel detonates")
	var mount: Node3D
	for item in props.fixtures.get_children():
		if "joint" in item:
			mount = item
			break
	check(is_instance_valid(mount) and is_instance_valid(mount.joint),"hanging fixture has physics joint")
	if is_instance_valid(mount):
		var hanging: RigidBody3D = mount.load_body
		mount.take_projectile_hit(100,mount.global_position,Vector3.RIGHT)
		await frames(3)
		check(not is_instance_valid(mount) and is_instance_valid(hanging),"mount damage releases load")
	for item in props.fixtures.get_children():
		if not "stones" in item:
			continue
		check(item.stones.size()==12 and item.panels.size()==4,"net is built with physical strands and 12 distinct stones")
		var retained := true
		for stone in item.stones:
			retained = retained and stone.position.y>item.base.position.y-.2
		check(retained,"loaded net retains stones after settling")
		var panel = item.panels[0]
		panel.take_projectile_hit(100,panel.global_position,Vector3.RIGHT)
		await frames(2)
		check(not is_instance_valid(panel.connection) and is_instance_valid(item.panels[1].connection),"direct hit tears one panel")
		break
	var zombie = stage.combat.enemies[0]
	zombie.global_position = Vector3(6,.02,0)
	zombie.set_test_frozen(true)
	zombie.damage_system.tuning.dismemberment_enabled = true
	profile.explosion_occlusion_enabled = false
	profile.explosion_sever_enabled = true
	profile.explosion_sever_chance = 1
	profile.explosion_sever_min_damage = 0
	profile.explosion_full_damage_radius = 200
	profile.explosion_radius = 300
	profile.explosion_damage = 10
	await frames(3)
	var start_us := Time.get_ticks_usec()
	load("res://scripts/core/explosion_3d.gd").spawn(stage,zombie.global_position+Vector3.UP*.8,profile)
	print("BLAST_US ",Time.get_ticks_usec()-start_us)
	check(zombie.damage_system.detached.has("upper_arm_L") and zombie.damage_system.detached.has("thigh_R"),"direct explosion can sever limbs")
	stage.queue_free()
	await process_frame
	print("WORLD_PROPS failures=",failures)
	quit(int(failures>0))
