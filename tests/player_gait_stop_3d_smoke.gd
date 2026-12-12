extends SceneTree

var failures := 0

func _initialize() -> void: run.call_deferred()

func frames(count: int) -> void:
	for i in count: await physics_frame

func check(ok: bool, label: String) -> void:
	print(("PASS " if ok else "FAIL ")+label)
	if not ok: failures += 1

func snapshot(stage: Node, label: String) -> void:
	if DisplayServer.get_name()=="headless": return
	var frame := root.get_texture().get_image()
	var center: Vector2 = stage.camera.unproject_position(stage.player.global_position+Vector3.UP*.9)
	center *= Vector2(frame.get_size())/root.get_visible_rect().size
	var area := Rect2(Vector2i(center)-Vector2i(320,360),Vector2i(640,720))
	var file := preload("res://tools/media_paths.gd").path("docs/sofia_gait_stop_20261213/"+label+".png")
	frame.get_region(area.intersection(Rect2(Vector2i.ZERO,frame.get_size()))).save_png(file)

func run() -> void:
	for path in ["res://scenes/core/polygon_3d.tscn","res://scenes/campaign/hub_3d.tscn","res://scenes/campaign/village_3d.tscn"]:
		var stage = load(path).instantiate()
		stage.load_user_settings = false
		stage.set_meta("ubertest_virtual_input",true)
		root.add_child(stage)
		await frames(24)
		var p = stage.player
		var m = p.model
		var origin: Vector3 = p.position
		stage.combat.equip("stg44")
		stage.combat.holstered = false
		Input.action_press("core_walk")
		await frames(30)
		check(p.visual_mode=="idle",path+" Ctrl alone stays at rest")
		for count in [10,23,37,48]:
			p.relocate(origin,false)
			await frames(12)
			Input.action_press("core_right")
			await frames(count)
			check(p.visual_mode=="walk" and m.stg_walk.weight>0,"walk before stop "+str(count))
			if count==23 and path.contains("polygon"): snapshot(stage,"walk")
			Input.action_release("core_right")
			await frames(42)
			if count==23 and path.contains("polygon"): snapshot(stage,"idle_ctrl")
			# Foot bone heads are ankles. Test the toe contacts against the floor.
			var r: Vector3 = m.rig.to_global(m._joint("r_toes"))
			var l: Vector3 = m.rig.to_global(m._joint("l_toes"))
			var gap := absf(r.y-l.y)
			check(p.visual_mode=="idle" and p.mode=="idle" and p.phase==0 and m.stg_walk.weight==0,"settled after %d ticks: %s phase %.3f" % [count,p.visual_mode,p.phase])
			check(gap<.02 and absf(r.y-p.position.y-m.SOLE_CLEARANCE)<.02 and absf(l.y-p.position.y-m.SOLE_CLEARANCE)<.02,"feet down %.3f / %.3f" % [r.y-p.position.y,l.y-p.position.y])
			Input.action_release("core_walk")
			await frames(3)
			Input.action_press("core_walk")
			await frames(5)
			check(p.visual_mode=="idle" and p.visual_phase==0 and m.last_mode=="idle","no old step on Ctrl toggle")
		Input.action_press("core_right")
		await frames(9)
		check(minf(p.phase,1.0-p.phase)<.15,"fresh stride starts near contact")
		Input.action_release("core_walk")
		await frames(14)
		Input.action_press("core_walk")
		await frames(12)
		check(p.mode=="walk" and m.stg_walk.weight>0,"walk resumes during movement")
		Input.action_release("core_right")
		Input.action_release("core_walk")
		var ran := false
		for i in 30:
			await physics_frame
			ran = ran or p.mode=="run"
		check(not ran and p.visual_mode=="idle","releasing both keys brakes without running")
		stage.queue_free()
		await frames(3)
	print("GAIT_STOP failures=",failures)
	quit(int(failures>0))
