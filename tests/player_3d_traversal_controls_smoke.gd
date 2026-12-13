extends SceneTree

var failures := 0
const MEDIA = preload("res://tools/media_paths.gd")

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, label: String) -> void:
	print("PASS " if ok else "FAIL ", label)
	if not ok: failures += 1

func frames(count: int) -> void:
	for i in count:
		await physics_frame
		await process_frame

func key(code: Key) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.pressed = true
	root.push_input(event,true)
	event.pressed = false
	root.push_input(event,true)

func capture(name: String) -> void:
	if not "--capture" in OS.get_cmdline_user_args(): return
	await RenderingServer.frame_post_draw
	var path := MEDIA.path("docs/core/Камера и лестница 2026-12-06/"+name+".png")
	check(root.get_texture().get_image().save_png(path)==OK, "camera frame saved: "+name)

func run() -> void:
	var stage = load("res://scenes/core/polygon_3d.tscn").instantiate()
	stage.load_user_settings = false
	root.add_child(stage)
	var hero = stage.player
	var grenades = hero.grenades
	for enemy in stage.combat.enemies: enemy.set_test_frozen(true)
	hero.position = Vector3(-5,.02,0)
	await frames(12)
	var initial_stock: int = grenades.count
	key(KEY_T)
	Input.action_press("core_right")
	Input.action_press("core_sprint")
	await frames(34)
	check(grenades.preparing() and hero.mode=="sprint" and hero.reserve<1.0, "holding a grenade permits sprint and consumes stamina")
	Input.action_release("core_right")
	Input.action_release("core_sprint")
	key(KEY_1)
	check(not grenades.preparing() and grenades.count==initial_stock, "selecting the current slot returns the grenade")
	key(KEY_T)
	key(KEY_2)
	check(not grenades.preparing() and stage.combat.gun.weapon_id=="m1911" and grenades.count==initial_stock, "selecting another slot returns the grenade and changes weapon")
	key(KEY_T)
	grenades.held_grenade.start_fuse()
	key(KEY_1)
	check(grenades.preparing() and stage.combat.gun.weapon_id=="m1911", "active fuse cannot be pocketed")

	hero.reset()
	var ladder: Rect2 = stage.geometry.ladder_rects[1]
	hero.position = stage.geometry.point(Vector2(ladder.get_center().x,ladder.end.y)) + Vector3.UP*.02
	hero.tuning.climb_speed = 171.0
	await frames(15)
	key(KEY_T)
	var carried: Node3D = grenades.held_grenade
	Input.action_press("core_up")
	await frames(10)
	check(hero.climbing and grenades.ladder_stowed and grenades.held_grenade==carried and grenades.count==initial_stock-1, "ladder temporarily stows the same grenade")
	var ordinary_speed: float = hero.velocity.y
	Input.action_press("core_sprint")
	await frames(8)
	check(hero.climbing and hero.velocity.y > ordinary_speed*1.35 and hero.reserve<1.0, "Shift accelerates climbing and spends shared stamina")
	hero.reserve = .002
	await frames(4)
	check(hero.exhausted and is_equal_approx(hero.velocity.y,ordinary_speed), "empty stamina returns to normal climbing speed")
	Input.action_release("core_sprint")
	Input.action_release("core_up")
	Input.action_press("core_down")
	Input.action_press("core_right")
	await frames(38)
	Input.action_release("core_right")
	Input.action_release("core_down")
	check(not hero.climbing and hero.is_on_floor() and grenades.preparing() and grenades.held_grenade==carried and grenades.count==initial_stock-1, "down and sideways exit without jumping and return the same grenade")
	var tall_base: Vector3 = stage.geometry.point(Vector2(ladder.get_center().x,ladder.end.y))+Vector3.UP*.02
	hero.relocate(tall_base,false)
	await frames(19)
	Input.action_press("core_up")
	for step in 10:
		await physics_frame
		if hero.climbing and hero.position.y>=tall_base.y+.055: break
	Input.action_release("core_up")
	var on_lower_rungs: bool = hero.climbing
	Input.action_press("core_right")
	await frames(24)
	Input.action_release("core_right")
	check(on_lower_rungs and not hero.climbing and hero.is_on_floor() and hero.position.x>tall_base.x+.24 and grenades.preparing(),"sideways input alone steps off the lower rungs")
	var short_ladder: Rect2 = stage.geometry.ladder_rects[0]
	var base: Vector3 = stage.geometry.point(Vector2(short_ladder.get_center().x,short_ladder.end.y))+Vector3.UP*.02
	hero.relocate(base,false)
	hero.tuning.climb_speed = 513.0
	await frames(24)
	Input.action_press("core_up")
	await frames(82)
	Input.action_release("core_up")
	check(not hero.climbing and hero.traversal.is_empty() and hero.is_on_floor() and hero.position.y>base.y+.35 and grenades.preparing() and grenades.held_grenade==carried,"top exit returns the selected grenade after stepping onto the platform")
	key(KEY_2)
	hero.relocate(tall_base,false)
	await frames(20)
	Input.action_press("core_up")
	await frames(12)
	check(hero.climbing and not stage.combat.pivot.visible,"weapon stays hidden while climbing")
	Input.action_release("core_up")
	Input.action_press("core_jump")
	await frames(4)
	Input.action_release("core_jump")
	check(not hero.climbing and hero.velocity.y>0.0 and stage.combat.pivot.visible and stage.combat.gun.weapon_id=="m1911","jump detaches and restores selected weapon (climbing %s, velocity %.3f, visible %s, weapon %s)" % [str(hero.climbing),hero.velocity.y,str(stage.combat.pivot.visible),stage.combat.gun.weapon_id])
	hero.relocate(Vector3(-5,1.9,0),false)
	await frames(60)
	check(hero.is_on_floor() and hero.health==hero.maximum_health(),"short drop is safe")
	hero.relocate(Vector3(-5,7.0,0),false)
	await frames(100)
	var after_impact: float = hero.health
	check(hero.is_on_floor() and after_impact<hero.maximum_health() and after_impact>0.0,"high fall damages the player on landing")
	await frames(12)
	check(hero.health==after_impact,"standing after impact does not repeat fall damage")
	hero.tuning.fall_damage_enabled = false
	hero.relocate(Vector3(-5,7.0,0),false)
	await frames(100)
	check(hero.health==after_impact,"developer toggle disables fall damage")
	var health_panel = stage.developer.health_overlay
	check(health_panel.feature_toggles.has("fall_damage_enabled") and health_panel.rows.has("fall_damage_safe_speed") and health_panel.rows.has("fall_damage_per_speed") and health_panel.rows.has("fall_damage_cap"),"F2 health page exposes all fall damage settings")
	stage.queue_free()
	await process_frame

	var village = load("res://scenes/campaign/village_3d.tscn").instantiate()
	village.load_user_settings = false
	root.add_child(village)
	hero = village.player
	await frames(12)
	village.camera_settings.offset_x = 240.0
	village.camera_settings.look_ahead = 140.0
	village.camera_settings.limit_to_level = true
	village.set_process(false)
	hero.set_physics_process(false)
	village.combat.set_process(false)
	village.combat.set_physics_process(false)
	village.combat.gun.aiming = false
	for close in [false,true]:
		village.inspection = close
		hero.mode = "walk"
		var offsets: Array[float] = []
		for facing in [1.0, -1.0]:
			village.combat.aim_facing = facing
			hero.velocity.x = -facing*2.0
			for i in 120: village.update_camera(1.0/60)
			var screen_center := root.get_visible_rect().size.x*.5
			offsets.append(village.camera.unproject_position(hero.position+hero.render_offset).x-screen_center)
			if not close and facing==-1.0: await capture("Проверка — отступление")
		check(offsets[0]<-20 and offsets[0]>=-81 and offsets[1]>20 and offsets[1]<=81 and absf(offsets[0]+offsets[1])<.2, "Village backpedal framing stays near center and mirrors (%s, %s)" % [str(close),str(offsets)])
		var sprint_offsets: Array[float] = []
		hero.mode = "sprint"
		village.camera_settings.limit_to_level = false
		for direction in [1.0,-1.0]:
			hero.velocity.x = direction*5.0
			village.combat.aim_facing = -direction
			for i in 120: village.update_camera(1.0/60)
			sprint_offsets.append(village.camera.unproject_position(hero.position+hero.render_offset).x-root.get_visible_rect().size.x*.5)
			if not close and direction==1.0: await capture("Проверка — спринт")
		check(sprint_offsets[0]<-180 and sprint_offsets[1]>180 and absf(sprint_offsets[0]+sprint_offsets[1])<.2, "sprint frames space in movement direction (%s, %s)" % [str(close),str(sprint_offsets)])
		village.camera_settings.limit_to_level = true
		hero.mode = "walk"
	village.set_process(true)
	village.combat.gun.aiming = false
	village.combat.set_process(true)
	village.combat.set_physics_process(true)
	hero.set_physics_process(true)
	for location in [4.0,13.5]:
		var x: float = village.geometry.world_point("02",Vector2(location,0)).x
		hero.relocate(village.geometry.point(Vector2(x,760))+Vector3.UP*.7,false)
		await frames(75)
		var normal: Vector3 = hero.get_floor_normal()
		var model = hero.model
		var error := 0.0
		var contact_error := 0.0
		for side in ["l_","r_"]:
			var foot: Vector3 = model.rig.to_global(model._joint(side+"foot"))
			var toe: Vector3 = model.rig.to_global(model._joint(side+"toes"))
			var segment := (toe-foot).normalized()
			var rest: Vector3 = model.rig.get_bone_global_rest(model.indices[side+"toes"]).origin-model.rig.get_bone_global_rest(model.indices[side+"foot"]).origin
			error = maxf(error,absf(segment.dot(normal)-rest.normalized().y))
			var hit: Dictionary = hero.ray(toe+Vector3.UP*.3,toe-Vector3.UP*.3)
			if not hit.is_empty():
				contact_error = maxf(contact_error,absf((toe-Vector3(hit.position)).dot(normal)))
		var hip: Vector3 = model.rig.to_global(model._joint("pelvis"))
		var hip_height: float = hip.y-model.slope_y(hip)
		check(hero.is_on_floor() and absf(normal.x)>.25 and error<.12 and contact_error<.08 and hip_height>.55 and model.slope_normal.dot(normal)>.98, "Village foot pose follows measured ramp normal (%s, %.3f angle error, %.3f m clearance, %.3f m hip height)" % [str(normal),error,contact_error,hip_height])
	village.queue_free()
	await process_frame
	print("TRAVERSAL_CONTROLS_3D failures=",failures)
	quit(int(failures>0))
