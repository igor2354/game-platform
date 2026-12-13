extends SceneTree

var failures := 0

func _initialize() -> void: run.call_deferred()

func check(ok: bool, label: String) -> void:
	print(("PASS " if ok else "FAIL ")+label)
	if not ok: failures += 1

func frame() -> void:
	await physics_frame
	await create_timer(0.0).timeout

func run() -> void:
	var polygon := preload("res://scenes/core/polygon_3d.tscn").instantiate()
	await add_stage(polygon)
	for route in [[31.95,34.4,"walk"],[34.45,31.9,"walk"],[40.5,42.4,"run"],[42.45,40.5,"run"],[40.42,42.45,"sprint"],[42.5,40.45,"sprint"]]:
		await check_route(polygon,route,"Polygon")
	polygon.queue_free()
	await frame()
	var village := preload("res://scenes/campaign/village_3d.tscn").instantiate()
	await add_stage(village)
	var start: float = village.geometry.point(village.geometry.world_point("03",Vector2(35.25,2))).x
	var finish: float = village.geometry.point(village.geometry.world_point("03",Vector2(36.75,1))).x
	await check_route(village,[start,finish,"walk"],"Village")
	await check_route(village,[finish,start,"walk"],"Village")
	village.queue_free()
	await frame()
	quit(int(failures>0))

func add_stage(stage: Node3D) -> void:
	stage.load_user_settings = false
	stage.set_meta("ubertest_virtual_input",true)
	root.add_child(stage)
	for i in 12: await frame()

func check_route(stage: Node3D, route: Array, label_prefix: String) -> void:
	var hero = stage.player
	var camera: Camera3D = stage.camera
	var model = hero.model
	hero.reset()
	var from := Vector3(route[0],0,0)
	var surface: Dictionary = hero.ray(from+Vector3.UP*4,from-Vector3.UP*8)
	if surface.is_empty():
		check(false,label_prefix+" route has ground at spawn")
		return
	hero.relocate(surface.position+Vector3.UP*.012,false)
	var facing := signf(route[1]-route[0])
	var direction := "core_right" if facing>0 else "core_left"
	for i in 12:
		stage.combat.cursor_screen = camera.unproject_position(hero.position+Vector3(facing*4,1.3,0))
		await frame()
	if route[2]=="walk": Input.action_press("core_walk")
	if route[2]=="sprint": Input.action_press("core_sprint")
	Input.action_press(direction)
	var grounded_frames := 0
	var planted_frames := 0
	var plants := [0,0]
	var last_anchor: Array = [null,null]
	var errors: Array[float] = []
	for i in 340:
		stage.combat.cursor_screen = camera.unproject_position(hero.position+Vector3(facing*4,1.3,0))
		await frame()
		if hero.is_on_floor() and absf(hero.get_floor_normal().x)>.12 and hero.visual_mode==route[2]:
			grounded_frames += 1
			if model.slope_locks[0]!=null or model.slope_locks[1]!=null: planted_frames += 1
			for slot in 2:
				var lock = model.slope_locks[slot]
				if lock==null:
					last_anchor[slot] = null
					continue
				if last_anchor[slot]!=lock.point:
					plants[slot] += 1
				last_anchor[slot] = lock.point
				var toe: Vector3 = model.rig.to_global(model._joint("r_toes" if slot==0 else "l_toes"))
				if model.slope_step_weight>.99: errors.append(toe.distance_to(lock.point))
		if (hero.position.x-float(route[1]))*facing>=0.0: break
	Input.action_release(direction)
	Input.action_release("core_walk")
	Input.action_release("core_sprint")
	errors.sort()
	var error: float = errors[int((errors.size()-1)*.95)] if not errors.is_empty() else INF
	var label := "%s %s %.2f → %.2f" % [label_prefix,route[2],route[0],route[1]]
	check((hero.position.x-float(route[1]))*facing>=0.0 and grounded_frames>=10,label+" crosses the slope")
	check(planted_frames>=grounded_frames*.24 and plants[0]>0 and plants[1]>0,label+" alternates planted feet (%d/%d frames, %s)" % [planted_frames,grounded_frames,plants])
	check(error<.018,label+" keeps planted toes within 1.8 cm (p95 %.4f m)" % error)
