extends SceneTree

# Test each entrance independently, then wait for the landing on the upper floor.
func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var menu=load("res://scenes/frontend.tscn").instantiate()
	menu.load_user_settings=false
	menu.checkpoint_path="user://ladders_%d.json"%OS.get_process_id()
	root.add_child(menu)
	menu.select_level("village")
	var stage=menu.game
	var p=stage.player
	var g=stage.geometry
	stage.set_meta("ubertest_virtual_input",true)
	p.set_invulnerable(true)
	for e in stage.combat.enemies: e.set_current_health(0)
	stage.story.barrier.apply_damage(100)
	await physics_frame
	var fails=0
	for i in g.ladder_rects.size():
		var r=g.ladder_rects[i]
		var x=r.get_center().x
		var b=g.point(Vector2(x,r.end.y))
		var top=g.point(Vector2(x,r.position.y))
		p.relocate(b+Vector3.UP*.09,false)
		p.ladder_lock=0.0
		for j in 8:await physics_frame
		var initial=p.position
		Input.action_press("core_up")
		var climbed=false
		for j in 700:
			await physics_frame
			if p.climbing: climbed=true
			if climbed and not p.climbing:break
			if j>45 and not p.climbing:break
		Input.action_release("core_up")
		for j in 35: await physics_frame
		var ok=climbed and abs(p.position.y-top.y)<.08 and p.is_on_floor()
		print("PASS " if ok else "FAIL ",i," ",initial," ",p.position," ",top)
		if not ok:fails+=1
	quit(int(fails>0 or g.ladder_rects.size()!=24))

