extends SceneTree

# Exercise movement from spawn without teleports. Combat has a separate test.
func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var menu=load("res://scenes/frontend.tscn").instantiate()
	menu.load_user_settings=false
	menu.checkpoint_path="user://road_%d.json"%OS.get_process_id()
	root.add_child(menu)
	menu.select_level("village")
	var stage=menu.game
	var p=stage.player
	var g=stage.geometry
	stage.set_meta("ubertest_virtual_input",true)
	p.set_invulnerable(true)
	for e in stage.combat.enemies: e.set_current_health(0)
	var story=stage.story
	var triggered=false
	await physics_frame
	var prev=-1.0
	var last=0
	var region=0
	var jump=false
	Input.action_press("core_right")
	Input.action_press("core_sprint")
	for i in 11500:
		await physics_frame
		var h=(p.position.x*g.U-g.ORIGIN.x)/g.H
		if h>prev+.25:
			prev=h
			last=i
		if region<g.PLAN.SECTIONS.size() and h>=g.PLAN.SECTIONS[region][0]:
			print("reached ",g.PLAN.SECTIONS[region]," ",i)
			region+=1
		if not triggered and h>67:
			triggered=true
			for prop in stage.props_3d.fixtures.get_children():
				if prop.is_barrel() and prop.blast_radius_multiplier>1: prop.arm()
		if h>317.5 and p.is_on_floor(): break
		if story.defense_active:
			story.wave_delay = 0
			for enemy in story.wave_enemies: enemy.set_current_health(0)
		if h>168 and h<190 and p.is_on_floor() and story._nearest() in ["O02","Q02"]:
			story._activate(story._nearest())
			print("got ",story.collected)
		if i-last>320:
			print("FAIL stuck ",h," ",p.position," ",p.mode," ",p.is_on_floor()," ",p.get_floor_normal())
			break
		var climb=abs(h-49)<.63 or abs(h-171)<.8 or abs(h-172.5)<.8 or abs(h-175.2)<.8
		if abs(h-171)<.8 and p.position.y<3.4:
			Input.action_press("core_up")
		elif climb and (p.climbing or p.position.y<(-5.44 if h<60 else -.2)):
			Input.action_press("core_up")
		else:Input.action_release("core_up")
		var want=(i-last>13 or p.parkour.active) and not p.climbing
		if p.mode=="ledge_hang" and i%15==1:want=false
		if i-last>55 and i%28==0:want=false
		if abs(h-171)<.69: want=false
		if want!=jump:
			jump=want
			if jump:Input.action_press("core_jump")
			else:Input.action_release("core_jump")
	for action in ["core_right","core_sprint","core_up","core_jump"]:
		Input.action_release(action)
	var ok = story.collected.has("Q01") and story.collected.has("Q02") and not is_instance_valid(story.barrier)
	ok = ok and region==13 and p.is_on_floor() and p.position.distance_to(g.point(g.markers.O03.position))<1.5
	print(("PASS " if ok else "FAIL "),"road to evacuation ",region," sections, end ",p.position)
	for duration in [170,115,300]:
		if not ok or story._nearest()!="O03": break
		story._activate("O03")
		for i in duration:await physics_frame
	print(("PASS " if story.progress==8 else "FAIL "),"evacuation progress ",story.progress)
	quit(int(not ok or story.progress!=8))

