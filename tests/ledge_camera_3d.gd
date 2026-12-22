extends SceneTree

var failures := 0

func _initialize(): run.call_deferred()

func frames(n):
	for i in n: await physics_frame

func check(ok,label):
	print("PASS " if ok else "FAIL ",label)
	if not ok: failures+=1

func capture(label):
	if DisplayServer.get_name()=="headless": return
	await RenderingServer.frame_post_draw
	var path=preload("res://tools/media_paths.gd").path("docs/zombie_ledge_20261216/"+label+".png")
	var image=root.get_texture().get_image()
	image.resize(1088,612)
	image.save_png(path)

func run():
	var s=load("res://scenes/core/movement_course_3d.tscn").instantiate()
	s.load_user_settings=false
	s.set_meta("ubertest_virtual_input",true)
	root.add_child(s)
	await frames(12)
	var p=s.player
	p.relocate(Vector3(61.575,.02,0),false)
	await frames(8)
	Input.action_press("core_up")
	await frames(26)
	Input.action_release("core_up")
	for side in [-1,1]:
		s.combat.cursor_screen=root.get_visible_rect().size*Vector2(.5+side*.48,.5)
		var peak:=0.0
		for i in 52:
			var previous:float=s.look_direction
			await physics_frame
			peak=maxf(peak,absf(s.look_direction-previous))
		check(peak<.25,"camera reversal step "+str(peak))
		check(p.climbing and s.look_direction*side>.95,"ladder "+str([side,p.position,s.look_direction]))
	var c=s.combat
	check(not c.wave_entry(s.camera.position,1,0).is_finite(),"blocked visible spawn")
	p.relocate(Vector3(56.7,1.02,0),false)
	p.set_invulnerable(true)
	var z=preload("res://scripts/core/zombie_3d.gd").new()
	z.tuning=c.zombie_settings.duplicate()
	z.target=p
	z.position=Vector3(59.3,.02,0)
	z.assigned_goal=p.position
	c.add_child(z)
	c.enemies.append(z)
	var high=false
	for i in 250:
		await physics_frame
		if not high and z.crossing_obstacle() and z.position.y>.55:
			high=true
			await capture("climb")
		if high and not z.crossing_obstacle(): break
	check(high and z.position.y>.98 and z.position.x<58,"climbed "+str([z.position,z.state]))
	z.reset()
	z.position=Vector3(59.15,.02,0)
	await frames(4)
	p.relocate(Vector3(57.79,1.02,0),false)
	for i in 90:
		await physics_frame
		if z.pulling: break
	await frames(14)
	check(z.pulling,"reach "+str([z.position,z.state,p.position]))
	await capture("reach")
	await frames(24)
	check(p.model.death_ragdoll.active,"physical pull")
	await frames(42)
	check(p.position.x>58 or p.model.death_ragdoll.bodies[0].global_position.x>58,"pulled off edge")
	s.queue_free()
	await frames(6)
	s=load("res://scenes/campaign/village_3d.tscn").instantiate()
	s.load_user_settings=false
	s.set_meta("ubertest_virtual_input",true)
	root.add_child(s)
	await frames(8)
	var g=s.geometry
	var edge=g.point(g.world_point("04",Vector2(27.5,0)))
	p=s.player
	p.relocate(edge+Vector3(-1.95,1.46,0),false)
	p.set_invulnerable(true)
	z=preload("res://scripts/core/zombie_3d.gd").new()
	z.tuning=s.combat.zombie_settings.duplicate()
	z.target=p
	z.position=edge+Vector3(1.3,.02,0)
	z.facing=-1
	s.combat.add_child(z)
	s.combat.enemies.append(z)
	s.inspection=true
	var climbed=false
	for i in 300:
		await physics_frame
		if z.position.y>.8 and not climbed:
			climbed=true
			await capture("C06")
		if climbed and not z.crossing_obstacle(): break
	check(climbed and z.position.y>1.4 and z.position.x<edge.x,"village C06 "+str([z.position-edge,z.state]))
	p.relocate(edge+Vector3(-5,.02,0),false)
	z.assigned_goal=p.position
	z.tuning.vision_enabled=false
	z.seen_left=0
	z.last_known=p.position
	await frames(250)
	check(z.position.y<.2 and z.position.x<edge.x-2.7,"safe descent "+str(z.position-edge))
	print("failures=",failures)
	quit(int(failures>0))
