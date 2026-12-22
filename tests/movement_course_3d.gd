extends SceneTree

var failures := 0

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool,detail: String) -> void:
	print(("PASS " if ok else "FAIL ")+detail)
	if not ok: failures += 1

func hold(action: String,on: bool) -> void:
	if Input.is_action_pressed(action)==on: return
	if on: Input.action_press(action)
	else: Input.action_release(action)

func run() -> void:
	var menu := preload("res://scenes/frontend.tscn").instantiate()
	menu.load_user_settings = false
	menu.test_settings_directory = "user://"
	root.add_child(menu)
	menu.buttons.polygon.pressed.emit()
	menu.buttons.movement_course.pressed.emit()
	for i in 12: await physics_frame
	var stage = menu.game
	var p = stage.player
	check(stage.geometry.map_id=="movement_course" and stage.combat.enemies.is_empty(),"menu opens isolated course")
	check(stage.movement_overlay.groups.has("Среда 3D"),"movement settings")
	var seen := {}
	var best := 0.0
	var stuck := 0
	var last := -1
	var water := 0.0
	var silt := 0.0
	for frame in 8500:
		var x: float = p.position.x
		if x>best+.08:
			best = x
			stuck = 0
		stuck += 1
		if stage.checkpoint!=last or frame%450==0:
			last = stage.checkpoint
			print("course ",last," ",p.position," ",p.mode," ",p.medium.kind)
		if stuck>210 or p.health<=0 or stage.finished: break
		hold("core_right",true)
		hold("core_sprint",(x>71 and x<78) or (x>79 and x<87) or (x>181 and x<188))
		hold("core_crouch",(x>48 and x<49.5) or (x>50.2 and x<50.5 and p.crouching))
		hold("core_up",x>60 and x<62.1)
		var jump := (x>44.35 and x<46) or (x>51.4 and x<53) or (x>74.5 and x<77) or (x>82.6 and x<86) or (x>178.35 and x<180) or (x>184.6 and x<187.8) or (x>190.4 and x<192)
		hold("core_jump",jump)
		seen[p.visual_mode] = true
		if p.medium.kind!="": seen[p.medium.kind] = true
		if x>158 and x<160 and p.medium.swimming: water = p.velocity.x
		if x>170 and x<172 and p.medium.swimming: silt = p.velocity.x
		await physics_frame
	print("end ",p.position," ",p.velocity," ",p.mode," ",p.health," ",seen)
	for action in ["core_right","core_jump","core_sprint","core_crouch","core_up","core_down"]: hold(action,false)
	check(stage.finished,"uninterrupted route")
	for key in ["vault","mantle","climb","stairs","wet","oil","mud","marsh","water","silt","swim"]:
		check(seen.has(key),key)
	check(silt>0 and water>silt,"slower in silt")
	if stage.finished:
		var camera_at: Transform3D = stage.camera.global_transform
		var incoming: float = stage.exit_speed
		Input.action_press("core_left")
		for i in 1000:
			if stage.departed: break
			await physics_frame
		Input.action_release("core_left")
		check(stage.departed and stage.exit_speed<incoming and p.position.x>199,"decelerates and exits")
		check(stage.camera.global_transform.is_equal_approx(camera_at),"camera holds finish")
	quit(1 if failures else 0)
