extends SceneTree
## Sample the current production animation and weapon pose, not a hand-built
## recreation. This tool does not save settings or modify the game.
var stage
var p
var c
var clips: Array = []
const DT := 1.0/60.0

func _initialize() -> void:
	run.call_deferred()

func vec(v: Vector3) -> Array:
	return [v.x,v.y,v.z]

func tf(t: Transform3D) -> Array:
	return [vec(t.basis.x),vec(t.basis.y),vec(t.basis.z),vec(t.origin)]

func sample() -> Dictionary:
	var rig: Skeleton3D = p.model.rig
	var bones := {}
	# Capture the visual height adjustment as well as the bone pose, relative
	# to the player's feet; facing right is +X in world and +Z in the rig.
	var space := Transform3D(Basis(Vector3.UP,PI/2),p.global_position)
	var from_world := space.affine_inverse()
	var scale: float = p.model.scale.x
	var world_to_source := Transform3D(Basis.IDENTITY.scaled(Vector3.ONE/scale),Vector3.ZERO)*from_world
	for i in rig.get_bone_count():
		bones[rig.get_bone_name(i)] = tf(world_to_source*rig.global_transform*rig.get_bone_global_pose(i))
	var weapon: Node3D = {"stg44":c.stg_model,"mp40":c.mp40_model,"m1911":c.pistol_model,"svt":c.svt_model}[c.gun.weapon_id]
	var row := {"bones":bones,"pivot":tf(world_to_source*c.pivot.global_transform),"weapon_local":tf(weapon.transform)}
	# Record existing game-only object animation as pose data for editing.
	if c.gun.weapon_id=="m1911" and is_instance_valid(c.pistol_rig):
		var parts := {}
		for i in c.pistol_rig.get_bone_count():
			parts[c.pistol_rig.get_bone_name(i)] = {"pose":tf(c.pistol_rig.get_bone_global_pose(i)),"rest":tf(c.pistol_rig.get_bone_global_rest(i))}
		row["pistol_parts"] = parts
		row["pistol_progress"] = c.pistol_animator.current_animation_position/maxf(.001,c.pistol_animator.current_animation_length) if c.pistol_animator.is_playing() else 0.0
	if c.gun.weapon_id=="mp40":
		var parts := {}
		for entry in c.mp40_bolts:
			var node: Node3D = entry.mesh
			parts[String(node.name)] = tf(weapon.global_transform.affine_inverse()*node.global_transform)
		row["mp40_parts"] = parts
	return row

func step() -> void:
	c.cursor_screen = stage.camera.unproject_position(p.position+Vector3(4,1.45,0))
	c._process(DT)
	c.gun.set_physics_process(false)
	p._process(DT)

func prepare(id: String, stance: String, moving: String) -> void:
	Input.action_release("core_aim")
	Input.action_release("core_fire")
	c.equip(id)
	c.gun.tuning.sound_enabled = false
	c.gun.set_physics_process(false)
	c.holstered = stance=="unarmed"
	c.holster_blend = 1.0 if c.holstered else 0.0
	c.alert_left = 0.0 if stance in ["calm","unarmed"] else 100.0
	c.aim_facing = 1.0
	p.facing = 1.0
	p.shown_face = 1.0
	p.sprinting = moving=="sprint"
	p.mode = moving
	p.visual_mode = moving
	p.visual_phase = 0.0
	p.position = Vector3.ZERO
	p.render_offset = Vector3.ZERO
	p.velocity = Vector3.ZERO
	p.model.pose_initialized = false
	p.model.recoil_body = 0.0
	p.model.recoil_speed = 0.0
	stage.developer.suppress_mouse_until_release = false
	if stance=="ads": Input.action_press("core_aim")
	for i in 90: step()
	if stance=="ads":
		assert(c.gun.aiming and c.stance_ads>.95,"ADS did not activate in the sampling scene")

func run() -> void:
	stage = load("res://scenes/core/polygon_3d.tscn").instantiate()
	stage.load_user_settings = false
	stage.set_meta("ubertest_virtual_input",true)
	root.add_child(stage)
	await process_frame
	stage.set_process(false)
	stage.set_physics_process(false)
	c = stage.combat
	p = stage.player
	for node in [c,p,c.gun]:
		node.set_process(false)
		node.set_physics_process(false)
	c.set_process_input(false)
	stage.game_hud.toolbar.position = Vector2(-10000,-10000)
	for enemy in c.enemies:
		enemy.position.x = 500.0
		enemy.set_physics_process(false)
	c.cursor_active = true
	stage.camera.position = Vector3(0,1.4,8)
	stage.camera.look_at(Vector3(0,1.4,0))
	stage.camera.size = 12
	var rest := {}
	for i in p.model.rig.get_bone_count():
		rest[p.model.rig.get_bone_name(i)] = tf(p.model.rig.get_bone_global_rest(i))
	if OS.get_cmdline_user_args().has("--slide-only"):
		prepare("stg44","unarmed","sprint")
		var speed: float = p.value("sprint_speed")
		var stride: float = 85.0*2.85/p.U*p.model.scale.x
		var travel := 0.0
		var rows := []
		p.dash_direction = 1.0
		for i in 8:
			p.velocity.x = speed
			p.visual_phase = fposmod(travel/stride,1.0)
			p.position.x = travel
			step()
			var row := sample()
			row["travel"] = travel/p.model.scale.x
			rows.append(row)
			travel += speed*DT
		var duration: float = p.tuning.slide_duration
		var slide_speed: float = speed*p.tuning.slide_speed_multiplier
		p.sprinting = false
		p.visual_mode = "slide"
		p.mode = "slide"
		for i in range(ceili(duration*60.0)+1):
			p.visual_phase = minf(.999,float(i)*DT/duration)
			p.velocity.x = slide_speed
			p.position.x = travel
			step()
			var row := sample()
			row["travel"] = travel/p.model.scale.x
			rows.append(row)
			var next := maxf(0.0,slide_speed-p.value("slide_braking")*DT)
			travel += (slide_speed+next)*.5*DT
			slide_speed = next
		p.mode = "run"
		p.visual_mode = "run"
		var running_stride: float = 190.0*2.85/p.U*p.model.scale.x
		for i in 14:
			p.velocity.x = slide_speed
			p.visual_phase = fposmod(travel/running_stride,1.0)
			p.position.x = travel
			step()
			var row := sample()
			row["travel"] = travel/p.model.scale.x
			rows.append(row)
			travel += slide_speed*DT
		clips.append({"kind":"move","id":"none","mode":"slide","frames":rows,"duration":float(rows.size()-1)/60.0})
		write_export(rest)
		return
	for armed in [false,true]:
		for moving in ["walk","run","sprint"]:
			prepare("stg44","calm" if armed else "unarmed",moving)
			var stride: float = float({"walk":46.96630859375,"run":190.0,"sprint":85.0}[moving])*2.85/p.U*p.model.scale.x
			var speed: float = p.value({"walk":"slow_walk_speed","run":"run_speed","sprint":"sprint_speed"}[moving])
			var count := maxi(10,roundi(60.0*stride/speed))
			p.velocity.x = speed
			var frames := []
			for i in range(count*2+1):
				p.visual_phase = float(i%count)/count
				p.position.x = float(i-count)/count*stride
				step()
				if i>=count:
					var row := sample()
					row["travel"] = float(i-count)/count*stride/p.model.scale.x
					frames.append(row)
			clips.append({"kind":"move","id":"stg44" if armed else "none","mode":moving,"frames":frames,"duration":float(count)/60.0})
			print("SAMPLED ",moving," armed=",armed," samples=",frames.size())
	for id in ["stg44","mp40","m1911","svt"]:
		for stance in ["calm","hip","ads"]:
			prepare(id,stance,"idle")
			var pose := sample()
			clips.append({"kind":"grip","id":id,"mode":stance,"frames":[pose]})
			if stance=="calm": continue
			# Actual game firing signal and recoil animation. Only one in-game
			# shot is sampled, not a new weapon or firing implementation.
			var frames := []
			for i in 37:
				if i==6:
					c.gun.cooldown = 0.0
					var fired: bool = c.gun.fire(c.pivot.global_position,c.aim_direction)
					assert(fired)
					c.gun.projectiles.clear()
				c.gun._physics_process(DT)
				if id=="m1911" and c.pistol_animator.is_playing(): c.pistol_animator.advance(DT)
				step()
				frames.append(sample())
			clips.append({"kind":"fire","id":id,"mode":stance,"frames":frames,"event_frame":7})
			print("SAMPLED ",id," ",stance," fire")
	Input.action_release("core_aim")
	write_export(rest)

func write_export(rest: Dictionary) -> void:
	var path := OS.get_cmdline_user_args()[0]
	var out := FileAccess.open(path,FileAccess.WRITE)
	assert(out!=null)
	out.store_string(JSON.stringify({"rest":rest,"clips":clips}))
	out.close()
	print("EXPORT ",clips.size()," clips: ",path)
	stage.queue_free()
	await process_frame
	quit()
