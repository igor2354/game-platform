extends Node3D

const PROP = preload("res://scripts/core/world_prop_3d.gd")
const KICK_CLIP = preload("res://scripts/core/player_kick_clip_3d.gd")
const U := 100.97598
const KICK_SECONDS := KICK_CLIP.DURATION
const KICK_CONTACT := KICK_CLIP.CONTACT_TIME
var stage
var leaks := {}
var patches: Array[Dictionary] = []
var fixtures: Node3D
var grabbed: RigidBody3D
var grab_delay := 0.0
var fuel_clock := 0.0
var grab_available := false
var grab_scan_left := 0.0
var carrying := false
var tip_progress := 0.0
var tip_start := Transform3D.IDENTITY
var pending_grab := -1
var grab_key_left := 0.0
var grab_on_timeout := false
var kick_queued := false
var kick_left := 0.0
var kick_facing := 1.0
var kick_hit := false
var kick_hold := ""
var charging := false
var windup := 0.0
var charge := 0.0
var power := 1.0
var retreat := 0.0

func hold_kick(action:String) -> void:
	if stage.player.tuning.kick_charge_enabled and can_kick() and kick_left<=0:
		kick_hold = action

func holding() -> bool:
	return kick_hold!="" and Input.is_action_pressed(kick_hold) and stage.player.tuning.kick_charge_enabled

func charge_motion(dt:float) -> float:
	var before := retreat
	if charging:
		retreat = move_toward(retreat,.14,dt*.72)
	else:
		retreat = move_toward(retreat,0.0,dt*1.35)
	return before-retreat
var fixture_reset_steps := 0
var fuel_time := 0.0
var puddle_mesh := CylinderMesh.new()
var flame_mesh := CylinderMesh.new()
var flame_material := StandardMaterial3D.new()

func _ready() -> void:
	stage = get_parent()
	puddle_mesh.top_radius = 1.0
	puddle_mesh.bottom_radius = 1.0
	puddle_mesh.height = .012
	flame_mesh.top_radius = .045
	flame_mesh.bottom_radius = .32
	flame_mesh.height = 1.0
	flame_mesh.radial_segments = 5
	flame_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	flame_material.albedo_color = Color("f9a247")
	reset(true)

func reset(immediate := false) -> void:
	cancel_grab_key()
	if is_instance_valid(stage.player) and is_instance_valid(stage.player.model): stage.player.model.grab_crate_clip.cancel()
	kick_left = 0.0
	kick_hit = false
	if is_instance_valid(grabbed): set_grab_collision_exception(false)
	grabbed = null
	carrying = false
	tip_progress = 0.0
	grab_available = false
	grab_scan_left = 0
	fuel_clock = 0
	fuel_time = 0
	leaks.clear()
	patches.clear()
	if is_instance_valid(fixtures):
		remove_child(fixtures)
		fixtures.queue_free()
	fixtures = Node3D.new()
	add_child(fixtures)
	if immediate:
		spawn_fixtures()
	else:
		# Let the physics server discard the old contacts before reusing the positions.
		fixture_reset_steps = 2

func spawn_fixtures() -> void:
	if stage.geometry.has_method("spawn_course_props"):
		stage.geometry.spawn_course_props(self)
	if "map_id" in stage.geometry:
		return
	spawn_prop(PROP.Kind.CRATE,stage.geometry.point(Vector2(-560,590)))
	for spec in [[-1810,732,PROP.Kind.EXPLOSIVE],[-1680,732,PROP.Kind.EXPLOSIVE],[-1940,732,PROP.Kind.EMPTY],[-2070,732,PROP.Kind.INERT],[-2200,732,PROP.Kind.FUEL],[-3260,582,PROP.Kind.FUEL],[-3185,582,PROP.Kind.EMPTY],[-3110,582,PROP.Kind.INERT]]:
		spawn_prop(spec[2],stage.geometry.point(Vector2(spec[0],spec[1])),Vector3(.54,.54,.54))
	spawn_hanging(stage.geometry.point(Vector2(-4560,310)),false)
	spawn_hanging(stage.geometry.point(Vector2(-4060,310)),true)
	spawn_hanging(stage.geometry.point(Vector2(-4760,310)),false,true)

func spawn_hanging(point: Vector3, net: bool, metal := false) -> void:
	var profile = stage.ragdoll_settings
	var length: float = profile.hanging_rope_length/U
	var size := Vector3(1.38,1.08,.75) if net else Vector3(.95,.83,.7)
	size *= profile.hanging_scale
	var base_size := Vector3(size.x,.075,size.z) if net else size
	var body := spawn_prop(PROP.Kind.CRATE,point-Vector3.UP*length,base_size)
	body.mass = profile.hanging_base_mass
	body.is_hanging_load = true
	body.is_net_load = net
	body.is_metal_load = metal
	if metal: body.get_child(0).material_override.albedo_color = Color("74808a")
	var mount = preload("res://scripts/core/hanging_load_3d.gd").new()
	mount.stage = stage
	mount.load_body = body
	mount.position = fixtures.to_local(point)
	mount.durability = profile.hanging_rope_health
	mount.mount_durability = profile.hanging_mount_health
	mount.rope_length = length
	fixtures.add_child(mount)
	if net:
		body.get_child(0).material_override.albedo_color = Color("b69769")
		var net_body := preload("res://scripts/core/hanging_net_3d.gd").new()
		fixtures.add_child(net_body)
		net_body.build(body,size,stage)

func spawn_prop(kind: int, position_world: Vector3, size := Vector3(.634,.634,.634)) -> RigidBody3D:
	var body := PROP.new()
	body.stage = stage
	body.kind = kind
	body.dimensions = size
	body.position = to_local(position_world)
	fixtures.add_child(body)
	return body

func break_prop(body: RigidBody3D) -> void:
	if not is_instance_valid(body) or body.get_parent() != fixtures:
		return
	var center := body.global_position
	body.collision_layer = 0
	for y in 2:
		for x in 3:
			var offset := Vector3((x-1)*.18,(y-.5)*.22,0)
			var debris := spawn_prop(PROP.Kind.DEBRIS,center+offset,Vector3(.16,.2,.24))
			debris.mass = body.mass/6
			debris.linear_velocity = body.linear_velocity+offset*4
			get_tree().create_timer(8.0,false).timeout.connect(debris.queue_free)
	body.queue_free()

func release_grab() -> void:
	if is_instance_valid(stage.player) and is_instance_valid(stage.player.model): stage.player.model.grab_crate_clip.cancel()
	if is_instance_valid(grabbed):
		if tip_progress>0.0 and grabbed.is_inside_tree(): grabbed.global_transform = tip_start
		set_grab_collision_exception(false)
		grabbed.set_handled(false)
	grabbed = null
	carrying = false
	tip_progress = 0.0

func set_grab_collision_exception(enabled: bool) -> void:
	if enabled:
		stage.player.add_collision_exception_with(grabbed)
		grabbed.add_collision_exception_with(stage.player)
	else:
		stage.player.remove_collision_exception_with(grabbed)
		grabbed.remove_collision_exception_with(stage.player)

func queue_grab(lift: bool) -> void:
	pending_grab = 1 if lift else 0

func cancel_grab_key() -> void:
	grab_key_left = 0.0
	kick_hold = ""
	if charging: kick_left = 0.0
	charging = false
	grab_on_timeout = false
	kick_queued = false
	pending_grab = -1

func handle_grab_key(lift: bool) -> void:
	if lift or not stage.player.tuning.kick_3d_enabled or preload("res://scripts/ui/control_bindings.gd").has_binding("core_kick"):
		cancel_grab_key()
		queue_grab(lift)
	elif grab_key_left>0.0:
		queue_kick()
	elif not kick_queued and kick_left<=0.0:
		hold_kick("core_grab")
		grab_key_left = stage.player.tuning.kick_3d_double_tap
		grab_on_timeout = not is_instance_valid(grabbed)
		if not grab_on_timeout: queue_grab(false)

func queue_kick() -> void:
	if kick_left>0.0 or kick_queued: return
	grab_key_left = 0.0
	kick_facing = stage.player.shown_face
	kick_queued = true

func can_kick() -> bool:
	var player = stage.player
	return player.tuning.kick_3d_enabled and player.is_on_floor() and player.health>0 \
		and player.field_action=="" and not player.model.death_ragdoll.active and not player.climbing and not player.parkour.active \
		and player.traversal.is_empty() and player.dash_left<=0 and player.slide_left<=0 \
		and player.get_up_left<=0 and not player.crouching and not player.grenades.busy() \
		and not is_instance_valid(grabbed) and not stage.bullet_time_actions.finishing() \
		and not stage.campaign_controls_locked() and not stage.developer.developer_mode.enabled \
		and not stage.game_hud.editing

func tick_kick(dt: float) -> void:
	if kick_left<=0.0: return
	if not can_kick():
		kick_left = 0.0
		cancel_grab_key()
		return
	if KICK_SECONDS-kick_left>=.12 and holding():
		charging = true
		windup += dt
		if windup<.19: return
		charge = minf(1,charge+dt/maxf(.3,stage.player.tuning.kick_charge_time))
		power = lerpf(1,stage.player.tuning.kick_charge_power,charge)
		return
	charging = false
	if not holding(): kick_hold = ""
	var elapsed_before := KICK_SECONDS-kick_left
	kick_left = maxf(0.0,kick_left-dt)
	var elapsed := KICK_SECONDS-kick_left
	if not kick_hit and elapsed>=KICK_CLIP.ACTIVE_START_TIME and elapsed_before<=KICK_CLIP.ACTIVE_END_TIME:
		var sample := minf(elapsed,KICK_CLIP.ACTIVE_END_TIME)
		kick_hit = kick_contact(sample)

func kick_contact(elapsed := KICK_CONTACT) -> bool:
	var player = stage.player
	# The configured reach is measured outward from the player's capsule.
	# Grow the reach along the actual extension; the follow-through can
	# catch an approaching zombie between physics frames.
	var extension := smoothstep(KICK_CLIP.ACTIVE_START_TIME,KICK_CONTACT,elapsed)
	var reach: float = player.radius+player.tuning.kick_3d_reach*lerpf(.72,1.0,extension)
	var direction := Vector3.RIGHT*kick_facing
	var space := get_world_3d().direct_space_state
	var hit := {}
	var distance := INF
	for height in [1.05,.85,1.20,.65,.43,.22]:
		var origin: Vector3 = player.global_position+Vector3.UP*height
		var query := PhysicsRayQueryParameters3D.create(origin,origin+direction*reach,1|4|8,[player.get_rid()])
		query.hit_from_inside = true
		var probe := space.intersect_ray(query)
		if not probe.is_empty() and origin.distance_squared_to(probe.position)<distance:
			hit = probe
			distance = origin.distance_squared_to(probe.position)
	if hit.is_empty(): return false
	var body = hit.collider
	var speed: float = player.tuning.kick_3d_push_speed*power
	if body is PROP and not body.freeze and not body.finish_pending and body.world_interactable():
		if elapsed<KICK_CONTACT: return false
		# Use the rigid-body impulse only. Barrel damage and ignition stay on their own paths.
		if body.is_barrel():
			body.kick_roll(direction.x*player.tuning.kick_barrel_speed*power)
		else:
			body.apply_central_impulse(direction*minf(body.mass*speed,24.0*power))
		return true
	elif body is CharacterBody3D and body.has_method("receive_kick"):
		return body.receive_kick(direction*speed,player.tuning.kick_3d_knockdown_chance*power,player.tuning.kick_3d_stagger_duration,player.tuning.kick_3d_knockdown_duration,hit.position)
	return false

func toggle_grab(lift := false) -> void:
	if is_instance_valid(grabbed):
		if lift and not carrying and lift_crate():
			return
		release_grab()
		return
	grabbed = find_grabbable()
	if not is_instance_valid(grabbed):
		return
	if grabbed.kind==PROP.Kind.CRATE: stage.player.model.grab_crate_clip.start()
	grab_delay = stage.player.tuning.push_activation_delay
	stage.combat.gun.cancel_reload()
	if lift:
		if not lift_crate():
			release_grab()
	elif grabbed.is_barrel() and not grabbed.laid_down:
		tip_start = grabbed.global_transform
		tip_progress = .001
		set_grab_collision_exception(true)
		grabbed.set_handled(true)

func lift_crate() -> bool:
	if grabbed.kind != PROP.Kind.CRATE or grabbed.is_hanging_load or grabbed.finish_pending:
		return false
	var wanted_y: float = stage.player.global_position.y+.91
	if grabbed.test_move(grabbed.global_transform,Vector3.UP*(wanted_y-grabbed.global_position.y)):
		return false
	set_grab_collision_exception(true)
	grabbed.set_handled(true)
	carrying = true
	if not stage.player.model.grab_crate_clip.active:
		stage.player.model.grab_crate_clip.start()
	return true

func tick_tip(dt: float) -> void:
	var duration: float = stage.ragdoll_settings.barrel_tip_duration
	tip_progress = minf(1.0,tip_progress+dt/maxf(.01,duration))
	var angle := smoothstep(0,1,tip_progress)*PI*.5
	var candidate := Transform3D(tip_start.basis.rotated(Vector3.RIGHT,angle),tip_start.origin)
	# Keep the lower rim above the original support as the cylinder turns.
	var dimensions: Vector3 = grabbed.dimensions
	candidate.origin.y += (cos(angle)-1)*dimensions.y*.5+sin(angle)*dimensions.x*.5
	if grabbed.test_move(candidate,Vector3.ZERO,null,.002,true):
		candidate.origin.y += .025
		if grabbed.test_move(candidate,Vector3.ZERO,null,.002,true):
			release_grab()
			return
	grabbed.global_transform = candidate
	if tip_progress >= 1:
		grabbed.laid_down = true
		tip_progress = 0.0
		set_grab_collision_exception(false)
		grabbed.set_handled(false)

func find_grabbable() -> RigidBody3D:
	var p = stage.player
	if kick_left>0.0 or not p.tuning.push_enabled or not p.is_on_floor() or p.health <= 0 or p.model.death_ragdoll.active or p.climbing or p.parkour.active or p.dash_left > 0 or p.slide_left > 0 or p.grenades.busy():
		return null
	# Aim and body facing can disagree in this side view. Prefer the nearest
	# reachable surface, with both rays stopped by walls and other bodies.
	var best: RigidBody3D
	var distance := INF
	var space := get_world_3d().direct_space_state
	for height in [.22,.48]:
		var origin: Vector3 = p.global_position+Vector3.UP*height
		for side in [p.facing,-p.facing]:
			var ray := PhysicsRayQueryParameters3D.create(origin,origin+Vector3.RIGHT*side*(p.radius+.7),1|8)
			var hit := space.intersect_ray(ray)
			if hit.is_empty() or not hit.collider is PROP or hit.collider.kind == PROP.Kind.DEBRIS or hit.collider.is_net_load or hit.collider.finish_pending or hit.collider.freeze or hit.collider.fuse >= 0:
				continue
			var hit_distance := origin.distance_squared_to(hit.position)
			if hit_distance < distance:
				best = hit.collider
				distance = hit_distance
	return best

func tick_grab(player, dt: float, axis: float) -> bool:
	if not is_instance_valid(grabbed):
		if player.model.grab_crate_clip.active: release_grab()
		return false
	if not player.tuning.push_enabled or not player.is_on_floor() or player.health <= 0 or player.model.death_ragdoll.active or grabbed.finish_pending or grabbed.fuse>=0 or grabbed.global_position.distance_to(player.global_position)>1.65:
		release_grab()
		return false
	grab_delay = maxf(0,grab_delay-dt)
	player.model.grab_crate_clip.advance(dt)
	if tip_progress>0:
		tick_tip(dt)
		player.velocity.x = 0
		player.velocity.y = -.1
		player.move_and_slide()
		return true
	if carrying:
		return tick_carry(player,dt,axis)
	var desired: float = axis*player.tuning.push_speed/U
	if grabbed.is_barrel():
		desired = axis*stage.ragdoll_settings.barrel_roll_speed/U
	if grab_delay > 0:
		desired = 0
	var response: float = 1.0-exp(-player.tuning.push_response*dt)
	var force: float = (desired-grabbed.linear_velocity.x)*grabbed.mass*response/maxf(dt,.001)
	force = clampf(force,-player.tuning.push_force,player.tuning.push_force)
	grabbed.apply_central_force(Vector3.RIGHT*force)
	if grabbed.is_barrel() and absf(axis)>0 and grab_delay<=0:
		grabbed.apply_torque(Vector3.BACK*(-force*grabbed.dimensions.x*.35))
	player.velocity.x = clampf(grabbed.linear_velocity.x,-absf(desired),absf(desired))
	player.velocity.y = minf(player.velocity.y,-.1)
	player.move_and_slide()
	update_grab_pose(player,dt)
	return true

func tick_carry(player, dt: float, axis: float) -> bool:
	var clip = player.model.grab_crate_clip
	if clip.active and clip.elapsed<clip.DURATION:
		player.velocity = Vector3.DOWN*.1
		player.move_and_slide()
		update_grab_pose(player,dt)
		return true
	var lift := Vector3.UP*clampf(player.global_position.y+.91-grabbed.global_position.y,-dt*3,dt*3)
	if not grabbed.test_move(grabbed.global_transform,lift):
		grabbed.global_position += lift
	var step: Vector3 = Vector3.RIGHT*(axis*player.tuning.push_speed/U*dt*.55)
	if grabbed.test_move(grabbed.global_transform,step):
		step = Vector3.ZERO
	var before: Vector3 = player.global_position
	player.velocity = step/maxf(dt,.001) + Vector3.DOWN*.1
	player.move_and_slide()
	var follow: Vector3 = player.global_position-before
	if grabbed.test_move(grabbed.global_transform,follow):
		release_grab()
		return true
	grabbed.global_position += follow
	update_grab_pose(player,dt)
	return true

func update_grab_pose(player, dt: float) -> void:
	player.mode = "walk" if absf(player.velocity.x)>.05 else "idle"
	player.visual_mode = player.mode
	player.phase = fposmod(player.phase+absf(player.velocity.x)*dt*player.tuning.push_animation_rate,1.0)
	player.visual_phase = player.phase
	player.weapon_visual_facing = signf(grabbed.global_position.x-player.global_position.x)

func grip_points() -> Array:
	if not is_instance_valid(grabbed):
		return []
	var player = stage.player
	var side := signf(player.global_position.x-grabbed.global_position.x)
	var center := grabbed.global_position
	center.x += side*grabbed.dimensions.x*.5
	center.y = clampf(player.global_position.y+player.tuning.push_hand_height/U,center.y-grabbed.dimensions.y*.38,center.y+grabbed.dimensions.y*.38)
	var spacing: float = minf(player.tuning.push_hand_spacing/U,grabbed.dimensions.y*.22)
	return [center+Vector3(0,spacing*.5,.14),center+Vector3(0,-spacing*.5,-.14)]

func ignite(point: Vector3, radius: float) -> void:
	if not stage.ragdoll_settings.fuel_fire_enabled:
		return
	for patch in patches:
		if not patch.spent and patch.fire<=0 and patch.mesh.position.distance_to(point)<=radius:
			_start_fire(patch)

func ignite_segment(a: Vector3,b: Vector3) -> void:
	if not stage.ragdoll_settings.fuel_fire_enabled or patches.is_empty(): return
	var nearest: Dictionary = {}
	var distance := INF
	for patch in patches:
		if patch.spent or patch.fire>0: continue
		var point: Vector3 = patch.mesh.position
		var near := Geometry3D.get_closest_point_to_segment(point,a,b)
		if near.distance_to(point)>maxf(.08,patch.radius*.45): continue
		if near.distance_squared_to(a)>=distance: continue
		nearest = patch
		distance = near.distance_squared_to(a)
	if not nearest.is_empty(): _start_fire(nearest)

func _start_fire(patch: Dictionary) -> void:
	patch.fire = stage.ragdoll_settings.fuel_burn_duration
	patch.ignite_at = INF
	patch.mesh.material_override.albedo_color = Color("8f451d")
	if not is_instance_valid(patch.flame):
		var visual := MeshInstance3D.new()
		visual.mesh = flame_mesh
		visual.material_override = flame_material
		visual.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		fixtures.add_child(visual)
		patch.flame = visual
	patch.flame.show()

func _fuel_path(a: Vector3,b: Vector3,except: Array[RID] = []) -> bool:
	if a.distance_squared_to(b)<.0001: return true
	return get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(a,b,1|8,except)).is_empty()

func _physics_process(dt: float) -> void:
	if fixture_reset_steps>0:
		fixture_reset_steps -= 1
		if fixture_reset_steps==0: spawn_fixtures()
	if stage.player.health <= 0 or stage.player.model.death_ragdoll.active:
		release_grab()
	if stage.paused or stage.player.health<=0 or stage.player.model.death_ragdoll.active:
		cancel_grab_key()
		if not stage.paused: kick_left = 0.0
		return
	if stage.campaign_controls_locked() or stage.developer.developer_mode.enabled or stage.game_hud.editing:
		cancel_grab_key()
	if kick_queued:
		kick_queued = false
		if pending_grab==0 and is_instance_valid(grabbed):
			pending_grab = -1
			release_grab()
		if can_kick() and kick_left<=0.0:
			windup = 0
			charge = 0
			power = 1
			retreat = 0
			charging = false
			kick_left = KICK_SECONDS
			kick_hit = false
	if grab_key_left>0.0:
		grab_key_left = maxf(0.0,grab_key_left-dt)
		if grab_key_left<=0.0 and grab_on_timeout:
			if holding() and can_kick(): queue_kick()
			else:
				kick_hold = ""
				queue_grab(false)
	if pending_grab>=0:
		var lift := pending_grab==1
		pending_grab = -1
		toggle_grab(lift)
	grab_scan_left -= dt
	if grab_scan_left <= 0:
		grab_scan_left = .12
		grab_available = not is_instance_valid(grabbed) and fixtures.get_child_count()>0 and is_instance_valid(find_grabbable())
	if not stage.ragdoll_settings.barrels_enabled:
		return
	fuel_clock += dt
	if fuel_clock < .2:
		return
	var elapsed := fuel_clock
	fuel_clock = 0
	var profile = stage.ragdoll_settings
	for barrel in leaks.keys():
		if not is_instance_valid(barrel) or barrel.is_queued_for_deletion():
			leaks.erase(barrel)
			continue
		if not profile.fuel_leak_enabled:
			continue
		var ray := PhysicsRayQueryParameters3D.create(barrel.global_position,barrel.global_position+Vector3.DOWN*3,1)
		var hit := get_world_3d().direct_space_state.intersect_ray(ray)
		if hit.is_empty():
			continue
		var amount: float = profile.fuel_leak_rate*elapsed
		if profile.fuel_capacity > 0:
			amount = minf(amount,leaks[barrel])
			leaks[barrel] -= amount
		if amount>0:
			deposit(hit.position,amount/U,hit.normal)
	if not profile.fuel_fire_enabled:
		for patch in patches:
			if is_instance_valid(patch.flame): patch.flame.hide()
		return
	fuel_time += elapsed
	var touched := {}
	for patch in patches:
		if not patch.spent and patch.ignite_at<=fuel_time: _start_fire(patch)
		if patch.fire <= 0:
			continue
		patch.fire -= elapsed
		if patch.fire <= 0:
			patch.spent = true
			patch.mesh.material_override.albedo_color = Color("272321")
			patch.flame.hide()
			continue
		var center: Vector3 = patch.mesh.position
		var actual_height: float = profile.fuel_fire_height/U
		var flicker := .84+.16*sin(fuel_time*29.7+center.x*7.5)
		patch.flame.scale = Vector3(patch.radius*1.5,actual_height*flicker,patch.radius*.8)
		patch.flame.position = center+Vector3.UP*actual_height*flicker*.47
		patch.flame.show()
		for neighbour in patches:
			if neighbour.spent or neighbour.fire>0 or neighbour.ignite_at<INF: continue
			var distance: float = neighbour.mesh.position.distance_to(center)
			if distance<=patch.radius+neighbour.radius+.12 and _fuel_path(center+Vector3.UP*.04,neighbour.mesh.position+Vector3.UP*.04):
				neighbour.ignite_at = fuel_time+distance/maxf(.01,profile.fuel_spread_speed/U)
		for actor in [stage.player]+stage.combat.enemies:
			if not is_instance_valid(actor) or actor.health<=0 or touched.has(actor): continue
			var separation: Vector3 = actor.global_position-center
			if separation.y >= -.12 and separation.y <= actual_height and Vector2(separation.x,separation.z).length() <= maxf(.28,patch.radius) and _fuel_path(center+Vector3.UP*.06,actor.global_position+Vector3.UP*.1):
				touched[actor] = true
				if actor == stage.player:
					actor.take_damage(profile.fuel_fire_damage*elapsed)
				else:
					actor.take_projectile_hit(profile.fuel_fire_damage*elapsed,actor.global_position,Vector3.UP)
		for body in leaks.keys():
			if is_instance_valid(body) and body.global_position.distance_to(center)<.75 and _fuel_path(center+Vector3.UP*.06,body.global_position,[body.get_rid()]):
				body.arm()

func deposit(point: Vector3, amount: float,normal := Vector3.UP) -> void:
	var limit: float = stage.ragdoll_settings.fuel_pool_radius/U
	for patch in patches:
		if patch.mesh.position.distance_to(point)<.22:
			if patch.spent:
				patch.spent = false
				patch.mesh.material_override.albedo_color = Color("342b22")
			patch.radius = minf(limit,patch.radius+amount)
			patch.mesh.scale = Vector3(patch.radius,1,patch.radius*.55)
			return
	if patches.size()>=128:
		var discard := patches.find_custom(func(patch): return patch.spent)
		if discard<0: return
		patches[discard].mesh.queue_free()
		if is_instance_valid(patches[discard].flame): patches[discard].flame.queue_free()
		patches.remove_at(discard)
	var puddle := MeshInstance3D.new()
	puddle.mesh = puddle_mesh
	var material := StandardMaterial3D.new()
	material.albedo_color = Color("342b22")
	puddle.material_override = material
	puddle.transform = Transform3D(Basis(Quaternion(Vector3.UP,normal)),point+normal*.012)
	puddle.scale = Vector3(.12,1,.08)
	fixtures.add_child(puddle)
	patches.append({"mesh":puddle,"radius":.12,"fire":0.0,"spent":false,"ignite_at":INF,"flame":null})
