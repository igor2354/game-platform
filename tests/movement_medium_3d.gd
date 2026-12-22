extends SceneTree

var failures := 0
var stage
var p

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool,detail: String) -> void:
	print(("PASS " if ok else "FAIL ")+detail)
	if not ok: failures += 1

func frames(count: int) -> void:
	for i in count: await physics_frame

func place(x: float,y := 0.0) -> void:
	p.relocate(Vector3(x,y+.012,0),false)
	await frames(9)

func brake(x: float) -> float:
	await place(x)
	p.ground_speed = 2.0
	p.velocity.x = 2.0
	await frames(70)
	return p.position.x-x

func slide_sample(x: float,y: float) -> float:
	await place(x,y)
	p.slide_left = p.tuning.slide_duration
	p.dash_direction = 1.0
	p.slide_speed = 5.0
	await frames(9)
	return p.slide_speed

func run() -> void:
	stage = preload("res://scenes/core/movement_course_3d.tscn").instantiate()
	stage.load_user_settings = false
	root.add_child(stage)
	p = stage.player
	await frames(12)
	var dry := await brake(111)
	var wet := await brake(115)
	var oil := await brake(123)
	check(oil>wet and wet>dry,"braking m: %f / %f / %f"%[dry,wet,oil])
	await place(122.3)
	p.velocity.x = 5.0
	p.ground_speed = 5.0
	await frames(30)
	check(p.visual_mode=="skid" and p.velocity.x>4.3,"speed-dependent coasting %s"%p.velocity)
	var flat := await slide_sample(111,0)
	var slick := await slide_sample(123,0)
	var uphill := await slide_sample(30.5,.30)
	var downhill := await slide_sample(33.9,1.23)
	check(slick>flat and downhill>flat and flat>uphill,"slide speed slick/down/flat/up %s"%[[slick,downhill,flat,uphill]])
	var rows: Dictionary = stage.movement_overlay.rows
	check(rows.run_speed.slider.exp_edit and rows.climb_speed.number.max_value>=4000 and rows.parkour_mantle_time.number.step<.002 and rows.has("vault_rate_3d"),"developer control ranges")
	p.tuning.slip_enabled = false
	check(absf(await brake(123)-dry)<.02,"disable slip")
	var profile := CoreMovementSettings.new()
	profile.apply_values(p.tuning.as_dictionary())
	check(not profile.slip_enabled and profile.swim_enabled and profile.slip_grip==p.tuning.slip_grip,"profile round trip")
	var path := "user://movement_course_test.cfg"
	profile.swim_speed = 2.85
	var saved: Error = profile.save_saved(path)
	var restored := CoreMovementSettings.new()
	check(saved==OK and restored.load_saved(path)==OK and not restored.slip_enabled and is_equal_approx(restored.swim_speed,2.85),"isolated CFG")
	p.tuning.slip_enabled = true
	await place(158,-1.45)
	await frames(90)
	check(p.medium.swimming and absf(p.position.y+1.34)<.10,"float")
	var head: Vector3 = p.model.rig.to_global(p.model._joint("head"))
	check(head.y>0,"head above water %s"%head)
	stage.pause_game()
	var before: Vector3 = p.position
	await frames(12)
	check(before==p.position,"pause in water")
	stage.resume_game()
	Input.action_press("core_left")
	await frames(70)
	var moving_head: Vector3 = p.model.rig.to_global(p.model._joint("head"))
	check(p.medium.swimming and moving_head.y>0,"head above water while moving %s"%moving_head)
	await frames(185)
	Input.action_release("core_left")
	check(p.position.x<152 and not p.medium.swimming and p.is_on_floor(),"reverse exit %s"%p.position)
	stage.checkpoint = 4
	stage.geometry.spawn_point = stage.geometry.at(70,3)
	for gap in stage.geometry.GAPS:
		await place((gap.x+gap.y)*.5,3.0 if gap.x<100 else 0.0)
		await frames(65)
		check(p.health<=0,"lethal gap %s"%gap)
		stage._restart_level()
		await frames(8)
		check(p.health>0 and p.position.distance_to(stage.geometry.point(stage.geometry.spawn_point))<.1,"respawn")
	await place(130)
	Input.action_press("core_right")
	Input.action_press("core_up")
	var dry_line := false
	for i in 740:
		var x: float = p.position.x
		if x>132: Input.action_release("core_up")
		if (x>135.72 and x<137.6) or (x>141.72 and x<143.6): Input.action_press("core_jump")
		else: Input.action_release("core_jump")
		if x>146:
			dry_line = p.position.y>2
			break
		await physics_frame
	check(dry_line,"optional deck %s"%p.position)
	Input.action_release("core_right")
	Input.action_release("core_up")
	Input.action_release("core_jump")
	await place(104)
	Input.action_press("core_left")
	Input.action_press("core_up")
	for i in 420:
		if p.position.x<96.6: break
		await physics_frame
	check(p.position.y>=2.95 and p.position.x<96.6,"stair ascent %s"%p.position)
	Input.action_release("core_left")
	Input.action_release("core_up")
	check(stage.props_3d.fixtures.get_child_count()>=6,"practice props after restart")
	stage.queue_free()
	await frames(4)
	stage = preload("res://scenes/core/polygon_3d.tscn").instantiate()
	stage.load_user_settings = false
	root.add_child(stage)
	p = stage.player
	await place(-945/p.U)
	check(p.medium.kind=="wet" and p.medium.grip<1,"existing polygon wet pad")
	await place(-1120/p.U)
	check(p.medium.kind=="mud" and p.medium.drag>0,"existing polygon mud pad")
	quit(1 if failures else 0)
