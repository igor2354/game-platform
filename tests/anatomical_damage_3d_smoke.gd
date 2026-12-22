extends SceneTree

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var scene = load("res://scenes/core/polygon_3d.tscn").instantiate()
	scene.load_user_settings = false
	root.add_child(scene)
	var enemy = scene.combat.enemies[0]
	scene.anatomical_settings.dismemberment_enabled = true
	# Exercise the original raw thresholds independently of the 3D trauma multiplier.
	scene.anatomical_settings.limb_trauma = 1.0
	scene.anatomical_settings.balance_chance = 0.0
	enemy.test_frozen = true
	var damage = enemy.damage_system
	var skeleton: Skeleton3D = damage.skeleton
	var skull: Vector3 = skeleton.to_global(skeleton.get_bone_global_pose(skeleton.find_bone("head")).origin)+Vector3.UP*.06
	var made_hole: bool = damage.geometry.wound("head",skull,Vector3.FORWARD,.05,false)
	var index := skeleton.find_bone("forearm_L")
	var point := skeleton.to_global(skeleton.get_bone_global_pose(index).origin)
	var failures := 0
	if not made_hole or damage.geometry.wound_count!=1 or damage.geometry.sections.head.mesh.get_surface_count()!=2:
		failures += 1
		print("GEOMETRIC WOUND MISSING")
	for section: MeshInstance3D in damage.geometry.sections.values():
		if not section.visible or section.get_node_or_null(section.skeleton)!=skeleton or not section.custom_aabb.encloses(damage.geometry.source.get_aabb()):
			failures += 1
			print("VISIBLE SECTION INVALID ",section.name)
	for i in 3: enemy.take_projectile_hit(25.0, point, Vector3.RIGHT, damage.ragdoll.bodies[5])
	if damage.hit_count != 3: failures += 1
	if damage.accumulated["forearm_L"] != 75.0: failures += 1
	print("LIVING ", damage.hit_count, " forearm=", damage.accumulated["forearm_L"])
	enemy.health = 0.0
	enemy.refresh()
	for i in 5: await physics_frame
	if enemy.health > 0 or not damage.ragdoll.active: failures += 1
	print("DEAD ", enemy.health, " ragdoll=", damage.ragdoll.active, " detached=", damage.detached)
	var bone_body: PhysicalBone3D = damage.ragdoll.bodies[5]
	var origin: Vector3 = bone_body.global_position + Vector3(0, 0, 1)
	var destination: Vector3 = bone_body.global_position - Vector3(0, 0, 1)
	var ray := PhysicsRayQueryParameters3D.create(origin, destination, 16)
	var ray_hit: Dictionary = scene.get_world_3d().direct_space_state.intersect_ray(ray)
	print("CORPSE_RAY=", ray_hit.get("collider"), " owner=", ray_hit.get("collider").get_meta("damage_owner", null) if ray_hit.has("collider") else null)
	if ray_hit.is_empty() or ray_hit.collider.get_meta("damage_owner", null) != enemy: failures += 1
	var hits_before: int = damage.hit_count
	var gun = scene.combat.gun
	gun.projectiles.append({"position": origin, "origin": origin, "velocity": Vector3(0, 0, -120), "life": 1.0, "damage": 25.0, "exclude": [], "distance": 0.0, "finished": false, "weapon_id": "test"})
	await physics_frame
	if damage.hit_count != hits_before + 1:
		failures += 1
		print("PROJECTILE_CORPSE_MISS hits_before=", hits_before, " now=", damage.hit_count)
	var before: float = damage.accumulated["forearm_L"]
	for i in 13: enemy.take_projectile_hit(25.0, point, Vector3.RIGHT, damage.ragdoll.bodies[5])
	if damage.accumulated["forearm_L"] <= before: failures += 1
	if not damage.detached.has("forearm_L"): failures += 1
	if bone_body.joint_type!=PhysicalBone3D.JOINT_TYPE_NONE or bone_body.collision_layer!=0: failures += 1
	if damage.geometry.sections["forearm_L"].visible: failures += 1
	print("CORPSE forearm=", damage.accumulated["forearm_L"], " detached=", damage.detached)
	enemy.reset()
	if damage.hit_count != 0 or damage.detached.size() != 0 or not damage.geometry.source.visible: failures += 1
	var leg: PhysicalBone3D
	for body in damage.ragdoll.bodies:
		if body.bone_name == "thigh_L": leg = body
	for i in 10: enemy.take_projectile_hit(25.0, leg.global_position, Vector3.RIGHT, leg)
	if enemy.health <= 0.0 or damage.accumulated["thigh_L"] != 250.0 or damage.movement_factor > .65 or enemy.knockdown_left <= 0.0:
		failures += 1
		print("LEG_BALANCE health=", enemy.health, " local=", damage.accumulated["thigh_L"], " factor=", damage.movement_factor, " knockdown=", enemy.knockdown_left)
	var start := Time.get_ticks_usec()
	damage.sever_part("thigh_L",Vector3.RIGHT)
	print("THIGH_US ",Time.get_ticks_usec()-start)
	var pieces = damage.geometry.detached
	var high: float = pieces[0].global_position.y
	if pieces.size()<2 or pieces[1].find_children("*","PinJoint3D",true,false).is_empty(): failures += 1
	damage.sever_part("upper_arm_L",Vector3.RIGHT)
	damage.sever_part("upper_arm_R",Vector3.RIGHT)
	if not enemy.crawling() or not enemy.biting() or enemy.health<=0:
		failures += 1
		print("LIMB BEHAVIOR MISSING ",damage.detached)
	enemy.set_current_health(0)
	for i in 235: await physics_frame
	if DisplayServer.get_name()!="headless":
		scene.camera_settings.fog_enabled = false
		scene.fog_of_war.apply_settings()
		var camera := Camera3D.new()
		scene.add_child(camera)
		camera.global_position = damage.ragdoll.bodies[0].global_position+Vector3(0,2,2.4)
		camera.look_at(damage.ragdoll.bodies[0].global_position)
		camera.make_current()
		for i in 3: await RenderingServer.frame_post_draw
		var shot = root.get_texture().get_image()
		shot.resize(1280,720)
		shot.save_png(preload("res://tools/media_paths.gd").path("docs/field_20261217/fall.png"))
	print("FALL ",high," -> ",pieces[0].global_position.y," pool=",damage.pool)
	if not is_instance_valid(damage.pool) or pieces[0].global_position.y>=high: failures += 1
	print("ANATOMICAL_DAMAGE_3D failures=", failures)
	scene.queue_free()
	await process_frame
	quit(int(failures > 0))
