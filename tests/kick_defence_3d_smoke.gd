extends SceneTree

const KICK = preload("res://scripts/core/player_kick_clip_3d.gd")
var failures := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, message: String) -> void:
	print(("PASS " if ok else "FAIL ")+message)
	if not ok: failures += 1

func frames(count: int) -> void:
	for i in count:
		await physics_frame
		await process_frame

func place(stage, p, z, distance: float, direction: float) -> void:
	p.relocate(Vector3(-3,.015,0),false)
	stage.props_3d.kick_left=0.0
	z.reset()
	z.position=p.position+Vector3.RIGHT*distance*direction
	z.facing=-direction
	z.target=p
	z.last_known=p.global_position
	z.seen_left=10.0
	z.contact_left=10.0
	z.test_frozen=false
	p.facing=direction
	p.shown_face=direction
	stage.combat.cursor_screen=stage.camera.unproject_position(p.position+Vector3(direction*3,1.3,0))

func pelvis_y(z) -> float:
	var visual = z.get_node("ZombieVisual")
	var rig: Skeleton3D = visual.skeleton
	var pelvis := rig.find_bone("pelvis")
	var rag = visual.ragdoll
	# Outside modification_processed, Godot has restored the pre-physics pose.
	if rag.active and rag.physical_pose.size()==rig.get_bone_count():
		var point: Vector3 = rag.physical_pose[pelvis].origin
		var parent := rig.get_bone_parent(pelvis)
		while parent>=0:
			point = rag.physical_pose[parent]*point
			parent = rig.get_bone_parent(parent)
		return rig.to_global(point).y
	return rig.to_global(rig.get_bone_global_pose(pelvis).origin).y

func run() -> void:
	var stage = load("res://scenes/core/polygon_3d.tscn").instantiate()
	stage.load_user_settings=false
	stage.set_meta("ubertest_virtual_input",true)
	root.add_child(stage)
	await frames(25)
	var p=stage.player
	var z=stage.combat.enemies[0]
	var props=stage.props_3d
	for enemy in stage.combat.enemies:
		if enemy!=z:
			enemy.test_frozen=true
			enemy.position.x=300.0
	stage.combat.holstered=true
	await frames(30)
	check(KICK.CONTACT_TIME<z.tuning.attack_windup,"preparation is shorter than the default zombie windup")
	for direction in [1.0,-1.0]:
		place(stage,p,z,1.55,direction)
		p.tuning.kick_3d_knockdown_chance=0.0
		await frames(2)
		var before: float=p.health
		var start: float=z.position.x
		p.shown_face=direction
		props.queue_kick()
		await frames(25)
		check(props.kick_hit and p.health==before and z.stagger_left>0 and z.knockdown_left<=0,"approaching zombie interrupted from non-contact distance, facing "+str(direction))
		check((z.position.x-start)*direction>.1 and z.attack_left==0,"stagger physically pushes back and cancels attack "+str(direction))
		z.test_frozen=true
		await frames(45)
	place(stage,p,z,1.45,1.0)
	p.tuning.kick_3d_knockdown_chance=1.0
	await frames(2)
	p.shown_face=1.0
	props.queue_kick()
	await frames(25)
	check(props.kick_hit and z.knockdown_left>0 and z.is_prone() and z.has_node("BlastRecovery") and z.get_node("ZombieVisual").ragdoll.active,"forced fall outcome works")
	var low := pelvis_y(z)
	for i in 240:
		low = minf(low,pelvis_y(z))
		if z.get_up_left>0: break
		await frames(1)
	check(z.get_up_left>0 and z.is_prone(),"fall ends in dedicated getting-up state")
	var previous := pelvis_y(z)
	var max_step := 0.0
	var middle := previous
	var active := true
	for i in 32:
		await frames(1)
		var y := pelvis_y(z)
		if absf(y-previous)>.2: print("jump ",i," ",previous," ",y," up ",z.get_up_left)
		max_step=maxf(max_step,absf(y-previous))
		previous=y
		middle=y
		active=active and z.is_prone() and z.attack_left==0
	check(active and z.get_up_left>0 and max_step<.20,"zombie rises progressively and cannot attack during recovery (max vertical step %.3f m)" % max_step)
	check(middle>low+.10,"mid-recovery visibly lifts the pelvis")
	for i in 120:
		if z.get_up_left<=0: break
		await frames(1)
	check(z.get_up_left<=0 and not z.is_prone() and absf(z.collision_shape.rotation.z)<.01,"standing collision returns only after recovery")
	# The active interval catches an enemy who arrives after the nominal
	# contact frame, rather than losing the entire action to a one-frame ray.
	place(stage,p,z,2.4,1.0)
	p.tuning.kick_3d_knockdown_chance=0.0
	z.test_frozen=true
	await frames(2)
	p.shown_face=1.0
	props.queue_kick()
	await frames(ceili(KICK.CONTACT_TIME*60)+2)
	check(not props.kick_hit,"out-of-range target not hit early")
	z.position.x=p.position.x+1.42
	z.test_frozen=false
	await frames(3)
	check(props.kick_hit and z.stagger_left>0,"late arrival is hit during the follow-through")
	z.test_frozen=true
	await frames(50)
	# A solid wall blocks the entire kick, irrespective of reach.
	place(stage,p,z,1.4,1.0)
	z.test_frozen=true
	var wall:=StaticBody3D.new()
	var shape:=CollisionShape3D.new()
	var box:=BoxShape3D.new()
	box.size=Vector3(.15,2,1.5)
	shape.shape=box
	wall.add_child(shape)
	stage.add_child(wall)
	wall.global_position=p.position+Vector3(.66,1,0)
	await frames(3)
	p.shown_face=1.0
	props.queue_kick()
	await frames(29)
	check(not props.kick_hit and z.stagger_left==0 and z.knockdown_left==0,"kick cannot pass through solid geometry")
	wall.queue_free()
	await frames(3)
	place(stage,p,z,3.0,1.0)
	z.tuning.combat_enabled=false
	await frames(2)
	preload("res://scripts/core/blast_knockdown_3d.gd").start(z,Vector3(1.1,.4,0),.3)
	await frames(2)
	check(z.has_node("BlastRecovery"),"live zombie blast enters physical fall")
	var last_physical: float=pelvis_y(z)
	var last_base := last_physical
	for i in 360:
		if z.get_up_left>0: break
		last_physical=pelvis_y(z)
		var rig: Skeleton3D=z.get_node("ZombieVisual").skeleton
		last_base=rig.to_global(rig.get_bone_global_pose(rig.find_bone("pelvis")).origin).y
		await frames(1)
	check(z.get_up_left>0 and z.is_prone(),"physical fall enters the same gradual recovery")
	await frames(1)
	print("Pelvis base ",last_base," rendered ",last_physical," recovery ",pelvis_y(z))
	check(absf(pelvis_y(z)-last_physical)<.20,"physical fall to recovery keeps pelvis height (delta %.3f m)" % absf(pelvis_y(z)-last_physical))
	for i in 180:
		if not z.has_node("BlastRecovery") and z.get_up_left<=0: break
		await frames(1)
	check(not z.has_node("BlastRecovery") and not z.is_prone(),"live zombie completes physical recovery")
	stage.queue_free()
	await process_frame
	quit(int(failures>0))
