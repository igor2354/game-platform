extends SceneTree

var failures := 0

func _initialize() -> void: run.call_deferred()

func frames(n: int) -> void:
	for i in n: await physics_frame

func check(ok: bool, label: String) -> void:
	print("PASS " if ok else "FAIL ",label)
	if not ok: failures += 1

func grab(lift: bool) -> void:
	for pressed in [true,false]:
		var event := InputEventKey.new()
		event.physical_keycode = KEY_G
		event.shift_pressed = lift
		event.pressed = pressed
		root.push_input(event,true)

func capture(label: String) -> void:
	if DisplayServer.get_name()=="headless": return
	var path = preload("res://tools/media_paths.gd").path("docs/sofia_walk_grab_20261213/"+label+".png")
	root.get_texture().get_image().save_png(path)

func run() -> void:
	for path in ["res://scenes/core/polygon_3d.tscn","res://scenes/campaign/hub_3d.tscn","res://scenes/campaign/village_3d.tscn"]:
		var stage = load(path).instantiate()
		stage.load_user_settings = false
		stage.set_meta("ubertest_virtual_input",true)
		root.add_child(stage)
		await frames(24)
		var p = stage.player
		var m = p.model
		var props = stage.props_3d
		var c = stage.combat
		c.equip("stg44")
		c.holstered = false
		await frames(25)
		var start: Vector3 = p.position
		Input.action_press("core_walk")
		Input.action_press("core_right")
		await frames(24)
		check(m.stg_walk.weight==1 and m.stg_walk.slots.size()==61,path+" walk "+p.visual_mode)
		var f: float = m.stg_walk.frame
		await frames(8)
		check(f!=m.stg_walk.frame and c.pivot.global_position.distance_to(m.rig.to_global(m._joint("r_hand")))<.14,"moving grip follows hand")
		if path.contains("polygon"): capture("walk")
		c.gun.aiming = true
		m.animate("walk",p.visual_phase,1.0,1.0/60)
		check(m.stg_walk.weight==0,"aim takes precedence over carry")
		c.gun.aiming = false
		c.equip("m1911")
		await frames(6)
		check(m.stg_walk.weight==0,"other weapons retain their own pose")
		c.equip("stg44")
		await frames(8)
		check(m.stg_walk.weight==1,"STG walk resumes")
		Input.action_release("core_walk")
		await frames(5)
		check(m.stg_walk.weight==0,"exit to run")
		Input.action_release("core_right")
		await frames(15)
		p.relocate(Vector3(1.18,.015,0) if path.contains("polygon") else start,false)
		await frames(10)
		var crate = props.spawn_prop(0,p.position+Vector3(.82,.32,0))
		await frames(12)
		var y: float = crate.position.y
		var hip: float = m.rig.to_global(m._joint("hip")).y
		grab(true)
		await frames(30)
		check(props.grabbed==crate and props.carrying and absf(crate.position.y-y)<.03 and hip-m.rig.to_global(m._joint("hip")).y>.19,path+" bends before lift")
		await frames(6)
		if path.contains("polygon"): capture("reach")
		check(m.rig.to_global(m._joint("r_hand")).y<y+.44 and m.rig.to_global(m._joint("l_hand")).y<y+.44,"both hands lower to crate")
		await frames(26)
		check(crate.position.y>y+.42 and not m.grab_crate_clip.active,"lift and recovery")
		if path.contains("polygon"): capture("lift")
		grab(false)
		await frames(35)
		check(not is_instance_valid(props.grabbed) and not crate.handled,"release")
		grab(false)
		await frames(22)
		check(props.grabbed==crate and not props.carrying and m.grab_crate_clip.elapsed>0,"G reach advances")
		props.release_grab()
		check(not m.grab_crate_clip.active,"cancel on release")
		stage.queue_free()
		await frames(3)
	quit(1 if failures else 0)
