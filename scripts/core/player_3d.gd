extends CharacterBody3D
signal contact_hit(enemy: PhysicsBody3D, damage: float, killed: bool, direction: Vector3)
const U := 100.97598
var tuning: CoreMovementSettings = preload("res://resources/core/movement.tres").duplicate(true)
var geometry: Node3D
var grenades: Node3D
var facing := 1.0
var health := 100.0
var heal_preview := 0.0
var medic_experience := 0

func medic_skill() -> float:
	return 1.0-exp(-medic_experience*tuning.medic_rate) if tuning.field_medic else 0.0

var invulnerable := false
var weapon_movement_multiplier := 1.0
var weapon_busy := false
var weapon_visual_facing := NAN
var weapon_look_facing := NAN
var weapon_aiming := false
var mode := "idle"
var phase := 0.0
var visual_mode := "idle"
var visual_phase := 0.0
var landing_sequence := 0
var landing_speed := 0.0
var run_jump_motion := 0 # 1 in flight, 2 in landing recovery
var get_up_left := 0.0
const GET_UP_SECONDS := .58
var shown_face := 1.0
var backpedal := false
var backpedal_hold := 0.0
const BACKPEDAL_HOLD := .15
var reserve := 1.0
var exhausted := false
var ground_speed := 0.0
var ground_acceleration := 0.0
var air_speed := 0.0
var coyote := 0.0
var buffer := 0.0
var dash_left := 0.0
var dash_lock := 0.0
var air_dash_used := false
var dash_direction := 1.0
var dash_pose_facing := 1.0
var slide_left := 0.0
var slide_lock := 0.0
var skidding := false
var slide_speed := 0.0
var ladder_lock := 0.0
var ladder := Rect2()
var climbing := false
var field_action := ""
var search_x := 0.0
var field_phase := 0.0
var crouching := false
var crouch_requested := false
var crouch_held := false
var slide_held := false
var dash_held := false
var sprinting := false
var walking := false
var shape: CollisionShape3D
var capsule: CapsuleShape3D
var model: Node3D
var height := 1.75
var radius := .395
var traversal := PackedVector3Array()
var traversal_speed := 0.0
var contacts: RefCounted
var parkour: RefCounted
var traversal_adapter: RefCounted

func _ready() -> void:
	process_priority = 10
	collision_layer = 2
	collision_mask = 1|4|8
	contacts = preload("res://scripts/core/player_3d_contact.gd").new(self)
	axis_lock_linear_z = true
	floor_snap_length = .08
	safe_margin = .001
	floor_max_angle = deg_to_rad(46)
	capsule = CapsuleShape3D.new()
	capsule.radius = radius
	capsule.height = height
	shape = CollisionShape3D.new()
	shape.shape = capsule
	shape.position.y = height*.5
	add_child(shape)
	model = preload("res://scripts/core/player_3d_model.gd").new()
	add_child(model)
	traversal_adapter = preload("res://scripts/core/player_3d_traversal_adapter.gd").new(self)
	parkour = preload("res://scripts/core/parkour_3d.gd").new(traversal_adapter)
	air_speed = value("run_speed")

func value(key: String) -> float:
	return float(tuning.get(key))/U

func clear_at(feet: Vector3, h := 1.75, mask := 1) -> bool:
	var test := CapsuleShape3D.new()
	test.radius = radius-.005
	test.height = h
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = test
	query.transform.origin = feet + Vector3.UP*(h*.5+.005)
	query.exclude = [get_rid()]
	query.collision_mask = mask
	return get_world_3d().direct_space_state.intersect_shape(query,1).is_empty()

func relocate(feet: Vector3, short: bool) -> void:
	medium.clear()
	run_jump_motion = 0
	model.clear_landing(landing_sequence)
	model.mantle_clip.reset()
	stairs_3d.clear(self)
	traversal.clear()
	parkour.cancel(false)
	contacts.reset()
	climbing = false
	dash_left = 0
	slide_left = 0
	get_up_left = 0
	ground_speed = 0
	ground_acceleration = 0
	velocity = Vector3.ZERO
	global_position = feet
	restore_crouch(short)

func restore_crouch(short: bool) -> void:
	# Restore the latch together with the physical posture (checkpoint/teleport).
	crouch_requested = short and tuning.crouch_enabled
	crouch_held = Input.is_action_pressed("core_crouch")
	posture(crouch_requested)
	model.crouch_clip.reset(crouching)
	mode = "crouch" if crouching else "idle"
	visual_mode = mode
	phase = 0.0
	visual_phase = 0.0

func posture(short: bool) -> void:
	var target := value("slide_height") if slide_left > 0 else value("crouch_height") if short else height
	target = maxf(radius*2,target)
	if target > capsule.height and not clear_at(position,target): return
	capsule.height = target
	shape.position.y = target*.5
	crouching = target < height-.01

func take_damage(amount: float) -> void:
	if invulnerable or not tuning.health_enabled or health<=0 or not is_finite(amount) or amount<=0: return
	set_current_health(health-amount)

func maximum_health() -> float:
	return clampf(tuning.max_health,1,1000)

func set_invulnerable(value: bool) -> void:
	invulnerable = value
	if value and health<=0: set_current_health(maximum_health())

func apply_health_limit() -> void:
	set_current_health(health)

func apply_feature_settings() -> void:
	if not tuning.parkour_enabled and parkour.active: parkour.cancel(false)
	if not tuning.dash_enabled and dash_left>0:
		dash_left = 0
		contacts.dash_end()
		ground_speed = 0
		ground_acceleration = 0
		velocity.x = 0
	if not tuning.slide_enabled and slide_left>0:
		slide_left = 0
		slide_speed = 0
		ground_speed = 0
		velocity.x = 0
	if not tuning.ladder_enabled:
		climbing = false
		traversal.clear()
	if not tuning.crouch_enabled:
		crouch_requested = false
		if slide_left<=0: posture(false)

func set_current_health(value: float) -> void:
	if not is_finite(value): return
	var was_dead := health<=0
	health = clampf(value,0,maximum_health())
	if was_dead and health>0:
		model.death_ragdoll.stop()
		collision_layer = 2
		collision_mask = 1|4|8
		velocity = Vector3.ZERO
	if health<=0:
		stairs_3d.clear(self)
		model.death_ragdoll.start(velocity)
		collision_layer = 0
		collision_mask = 0

func reset() -> void:
	heal_preview = 0
	medium.clear()
	run_jump_motion = 0
	model.clear_landing(landing_sequence)
	model.mantle_clip.reset()
	get_up_left = 0.0
	stairs_3d.clear(self)
	if get_parent() and get_parent().has_method("reset_bullet_time"): get_parent().reset_bullet_time()
	if is_instance_valid(grenades): grenades.reset_state()
	if has_node("BlastRecovery"): get_node("BlastRecovery").queue_free()
	health = maximum_health()
	model.death_ragdoll.stop()
	collision_layer = 2
	collision_mask = 1|4|8
	if contacts: contacts.reset()
	position = geometry.point(geometry.spawn_point if "spawn_point" in geometry else Vector2(160,760)) + Vector3.UP*.015
	velocity = Vector3.ZERO
	climbing = false
	traversal.clear()
	if parkour: parkour.cancel(false)
	dash_left = 0
	slide_left = 0
	ground_speed = 0
	ground_acceleration = 0
	reserve = 1
	exhausted = false
	restore_crouch(false)

func ray(a: Vector3,b: Vector3) -> Dictionary:
	return get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(a,b,1,[get_rid()]))

var medium := preload("res://scripts/core/movement_medium_3d.gd").new()
var stairs_3d=preload("res://scripts/core/stair_motion_3d.gd").new()
var motion_time_factor := 1.0

func advance_motion() -> void:
	velocity *= motion_time_factor
	move_and_slide()
	velocity /= motion_time_factor

func _physics_process(dt: float) -> void:
	var crouch_down := Input.is_action_pressed("core_crouch")
	var crouch_pressed := crouch_down and not crouch_held
	crouch_held = crouch_down
	var manager = get_parent().get("bullet_time")
	motion_time_factor = manager.actor_factor(true) if is_instance_valid(manager) else 1.0
	dt *= motion_time_factor
	physics_previous = position
	if health<=0:
		if not model.death_ragdoll.active:
			model.death_ragdoll.start(velocity)
			collision_layer = 0
			collision_mask = 0
		return
	if model.death_ragdoll.active:
		stairs_3d.clear(self)
		return
	if field_action=="" and get_parent().has_method("campaign_controls_locked") and get_parent().campaign_controls_locked():
		velocity.x = 0.0
		velocity.y = maxf(-30,velocity.y-18*dt)
		advance_motion()
		return
	if get_up_left>0:
		get_up_left = maxf(0,get_up_left-dt)
		velocity = Vector3.DOWN*.5
		advance_motion()
		mode = "get_up"
		visual_mode = mode
		visual_phase = 1.0-get_up_left/GET_UP_SECONDS
		return
	var combat_actions = get_parent().get("bullet_time_actions")
	if is_instance_valid(combat_actions) and combat_actions.finishing():
		velocity = Vector3.DOWN*.5
		advance_motion()
		mode = "finisher"
		visual_mode = mode
		visual_phase = combat_actions.finisher_phase()
		return
	contacts.refresh()
	if field_action=="approach" and is_on_floor():
		var offset := search_x-global_position.x
		facing = signf(offset)
		sprinting = false
		velocity = Vector3(clampf(offset/dt,-1.3,1.3),-.5,0)
		ground_speed = velocity.x
		mode = "walk"
		visual_mode = mode
		advance_motion()
		phase = fposmod(phase+absf(position.x-physics_previous.x)/1.33,1.0)
		visual_phase = phase
		return
	if field_action!="" and is_on_floor():
		var speed := Input.get_axis("core_left","core_right")*medic_skill()*tuning.medic_speed if field_action=="heal" else 0.0
		posture(is_zero_approx(speed))
		ground_speed = move_toward(ground_speed,speed,dt*7) if speed!=0 else 0.0
		if speed!=0: facing = signf(speed)
		velocity = Vector3(ground_speed,-.5,0)
		ground_acceleration = 0
		advance_motion()
		mode = "crouch" if speed==0 else "crouch_walk" if crouching else "walk"
		phase = fposmod(phase+absf(position.x-physics_previous.x)/1.33,1.0)
		visual_phase = phase
		visual_mode = mode
		sprinting = false
		return
	var axis := Input.get_axis("core_left","core_right")
	var vertical := Input.get_axis("core_down","core_up")
	if medium.tick(self,axis,dt): return
	var props = get_parent().get("props_3d")
	if is_instance_valid(props) and props.kick_left>0.0:
		var kick_phase_before: float = 1.0-props.kick_left/props.KICK_SECONDS
		props.tick_kick(dt)
		if props.kick_left>0.0:
			velocity = Vector3.DOWN*.5
			var kick_phase_after: float = 1.0-props.kick_left/props.KICK_SECONDS
			var step_distance: float = props.KICK_CLIP.recovery_step(kick_phase_after)-props.KICK_CLIP.recovery_step(kick_phase_before)
			var prior:float = props.retreat
			step_distance += props.charge_motion(dt)
			var step_motion: Vector3 = Vector3.RIGHT*props.kick_facing*step_distance
			if step_distance<0:
				var at := global_position+step_motion+Vector3.UP*.1
				var floor_check := PhysicsRayQueryParameters3D.create(at,at-Vector3.UP*.28,1|8,[get_rid()])
				if test_move(global_transform,step_motion) or get_world_3d().direct_space_state.intersect_ray(floor_check).is_empty():
					props.retreat = prior
					step_motion = Vector3.ZERO
			if dt>0.0 and not test_move(global_transform,step_motion):
				velocity.x = step_motion.x/dt
			ground_speed = 0.0
			ground_acceleration = 0.0
			advance_motion()
			mode = "kick"
			visual_mode = mode
			visual_phase = 1.0-props.kick_left/props.KICK_SECONDS
			weapon_visual_facing = props.kick_facing
			return
	if get_parent().get("props_3d") and get_parent().props_3d.tick_grab(self,dt,axis): return
	if stairs_3d.tick(self,dt,axis,vertical): return
	var held := Input.is_action_pressed("core_jump")
	var grounded := is_on_floor()
	dash_lock = maxf(0,dash_lock-dt)
	slide_lock = maxf(0,slide_lock-dt)
	ladder_lock = maxf(0,ladder_lock-dt)
	buffer = maxf(0,buffer-dt)
	coyote = maxf(0,coyote-dt)
	if grounded:
		if not parkour.active: parkour.clear_running_jump()
		coyote = tuning.coyote_time
		air_dash_used = false
	if Input.is_action_just_pressed("core_jump"): buffer = maxf(dt,tuning.jump_buffer_time)
	if axis != 0:
		facing = signf(axis)
		if not parkour.active and parkour.running_target.is_finite() and facing!=parkour.running_direction:
			parkour.clear_running_jump()
	if Input.is_action_just_pressed("core_reset"): reset()
	parkour.cooldown = maxf(0,parkour.cooldown-dt)
	if parkour.active:
		parkour.tick(dt,held,Input.is_action_just_pressed("core_crouch"),true)
		mode = parkour.stage if parkour.active else ("idle" if is_on_floor() else "jump")
		if not parkour.active and is_on_floor() and parkour.kind=="vault" and parkour.waypoint==3:
			record_landing(3.0)
	elif not traversal.is_empty():
		var destination := traversal[0]
		velocity = (destination-position).limit_length(traversal_speed*dt)/dt
		advance_motion()
		mode = "mantle"
		if position.distance_to(destination)<.025:
			traversal.remove_at(0)
			if traversal.is_empty():
				velocity = Vector3.ZERO
				ground_speed = 0
				ground_acceleration = 0
		if Input.is_action_just_pressed("core_crouch") or is_on_wall(): traversal.clear()
	elif climbing:
		climb(axis,vertical,dt)
	else:
		if vertical != 0 and tuning.ladder_enabled and ladder_lock <= 0:
			for rect in geometry.ladder_rects:
				var top: Vector3 = geometry.point(rect.position)
				var bottom: Vector3 = geometry.point(rect.end)
				var center: float = rect.get_center().x/U
				if absf(position.x-center) <= (.65+radius if vertical < 0 and absf(position.y-top.y)<.08 else 28/U) and position.y >= bottom.y-.06 and position.y <= top.y+.06:
					if (vertical>0 and position.y < top.y-.04) or (vertical<0 and position.y>bottom.y+.04):
						if grenades and grenades.busy() and not grenades.stow_for_ladder(): break
						ladder = rect
						climbing = true
						velocity = Vector3.ZERO
						break
		if climbing: climb(axis,vertical,dt)
		else: locomotion(axis,held,grounded,dt,crouch_pressed)
	if position.y < -3.56 and not "map_id" in geometry: reset()
	position.z = 0
	var vertical_aim: bool = not model.weapon_pose.is_empty() and absf(model.weapon_pose.combat.aim_direction.y)>.65
	# Gait direction follows the facing the model really shows, not the requested
	# one: fast mouse flicks turn the body over several frames.
	var shown := sin(model.rotation.y)
	if absf(shown) > .35: shown_face = signf(shown)
	var backwards := not sprinting and absf(velocity.x)>.05 and velocity.x*shown_face<0
	# Running away from the shown facing is a quick backpedal on the walk cycle:
	# a reversed run clip moonwalks with forward lean and flight. A short hold
	# stops flicking aim from restarting the run/backpedal blend every frame.
	backpedal_hold += dt
	if (mode=="run" and backwards) != backpedal and backpedal_hold >= BACKPEDAL_HOLD:
		backpedal = not backpedal
		backpedal_hold = 0
	if mode != "run": backpedal = false
	var next_visual := "walk" if mode=="run" and ((weapon_aiming and not vertical_aim) or backpedal) else mode
	# The 16-pose run contains two strides. Walk and sprint contain one.
	# Transfer the supporting leg only while moving, never across a stop.
	if visual_mode=="run" and next_visual in ["walk","sprint"]:
		phase = fposmod(phase*2.0,1.0)
	elif visual_mode in ["walk","sprint"] and next_visual=="run":
		phase *= .5
	var stride := (46.96630859375 if next_visual=="walk" else 190.0 if mode == "run" else 85.0 if mode == "sprint" else 64.0)*2.85/U
	stride *= model.scale.x
	var travel := position-physics_previous
	var distance := Vector2(travel.x,travel.y).length() if grounded and is_on_floor() and absf(get_floor_normal().x)>.02 else absf(velocity.x)*dt
	phase = 0.0 if mode=="idle" else fposmod(phase + distance/stride*(-1.0 if backwards else 1.0),1)
	if parkour.active: mode = parkour.stage
	if climbing: phase = fposmod((position.y*U-760+ladder.position.y+6)/preload("res://scripts/core/player_3d_model.gd").CLIMB_CYCLE,1)
	visual_mode = mode if parkour.active else next_visual
	visual_phase = phase
	if skidding and mode in ["run","walk","sprint"]: visual_mode = "skid"
	if mode == "crouch" and absf(velocity.x)>.05: visual_mode = "crouch_walk"
	if mode == "jump":
		visual_phase = 1.0 if is_on_floor() else clampf(.5-.5*velocity.y/maxf(.01,value("jump_speed")),0.0,1.0)
	if mode == "dash":
		visual_mode = "dash_back" if dash_direction * dash_pose_facing < 0 else "dash"
		visual_phase = clampf(1-dash_left/tuning.dash_duration,0,1)
	if mode == "slide": visual_phase = clampf(1-slide_left/tuning.slide_duration,0,.999)
	if parkour.active: visual_phase = parkour.progress

func reaching_ledge() -> bool:
	return visual_mode=="jump" and parkour.running_target.is_finite()

func _process(dt: float) -> void:
	if "paused" in get_parent() and get_parent().paused: return
	# The stage refreshes render_offset first; the visual is drawn between the
	# last two physics positions. Contacts on a ladder follow that same height.
	model.position = render_offset
	var shown_phase := visual_phase
	if climbing and ladder != Rect2(): shown_phase = fposmod(((position.y+render_offset.y)*U-760+ladder.position.y+6)/preload("res://scripts/core/player_3d_model.gd").CLIMB_CYCLE,1)
	# Mount/grips are solved by combat earlier in this render frame.
	var visual_face := weapon_visual_facing if is_finite(weapon_visual_facing) else facing
	match visual_mode:
		"dash", "dash_back": visual_face = dash_pose_facing
		"slide": visual_face = dash_direction
		"swim": visual_face = facing
		"kick": visual_face = get_parent().props_3d.kick_facing
		"stairs", "stairs_idle": visual_face = stairs_3d.visual_face
		"ledge_jump", "ledge_hang", "mantle", "vault":
			if parkour.active: visual_face = parkour.direction
		"jump":
			if parkour.running_target.is_finite(): visual_face = parkour.running_direction
	model.animate(visual_mode,shown_phase,visual_face,dt)

# Physics runs at 60 Hz while the screen may draw 100-120 frames: without this
# the hero steps forward and back against the smoothly following camera and
# looks smeared while running. Gameplay and ballistics keep the physics position.
var physics_previous := Vector3.ZERO
var render_offset := Vector3.ZERO
func update_render_offset() -> void:
	var step := position-physics_previous
	if step.length() > .5 or health <= 0 or model.death_ragdoll.active: render_offset = Vector3.ZERO
	else: render_offset = -step*(1.0-Engine.get_physics_interpolation_fraction())

func tangent() -> Vector3:
	var normal := get_floor_normal()
	return Vector3(normal.y,-normal.x,0).normalized() if is_on_floor() else Vector3.RIGHT

func locomotion(axis: float,held: bool,grounded: bool,dt: float,crouch_pressed: bool) -> void:
	skidding = false
	var walk_requested := tuning.walk_enabled and Input.is_action_pressed("core_walk")
	var sprint_requested := medium.drag < .3 and tuning.sprint_enabled and Input.is_action_pressed("core_sprint") and axis != 0 and not walk_requested and not exhausted and not weapon_busy
	walking = walk_requested and not crouching
	sprinting = sprint_requested and not crouching
	if not tuning.crouch_enabled: crouch_requested = false
	var assigned_slide := preload("res://scripts/ui/control_bindings.gd").has_binding("core_slide")
	var slide_down := assigned_slide and Input.is_action_pressed("core_slide")
	var slide_pressed := slide_down and not slide_held if assigned_slide else tuning.crouch_enabled and crouch_pressed
	slide_held = slide_down
	var can_slide: bool = slide_pressed and sprinting and grounded and tuning.slide_enabled and slide_lock<=0 and dash_left<=0 and not (grenades and grenades.busy())
	if can_slide and medium.drag>.2: can_slide = false
	if can_slide:
		var slope := tuning.slope_multiplier(rad_to_deg(get_floor_angle()),tangent().y*axis>0)
		var reachable := value("sprint_speed") * slope * weapon_movement_multiplier
		can_slide = absf(ground_speed) >= minf(value("slide_min_speed"),reachable*.88)
	if can_slide:
		crouch_requested = false
		contacts.slide_hits.clear()
		slide_left = tuning.slide_duration
		slide_lock = tuning.slide_cooldown
		slide_speed = absf(ground_speed)*tuning.slide_speed_multiplier
		dash_direction = facing
	elif crouch_pressed and tuning.crouch_enabled:
		crouch_requested = not crouch_requested
	# Sprint cancels the toggle only when the actor can actually stand. Under
	# a ceiling the short capsule and authored hold remain in effect.
	if sprint_requested and slide_left<=0 and dash_left<=0:
		posture(false)
		if not crouching: crouch_requested = false
	else:
		posture((crouch_requested or slide_left>0) and dash_left<=0)
	walking = walk_requested and not crouching
	sprinting = sprint_requested and not crouching
	if medium.drag<.3 and not (grenades and grenades.busy()) and Input.is_action_pressed("core_dash") and not dash_held and tuning.dash_enabled and dash_lock<=0 and (grounded or (tuning.air_dash_enabled and not air_dash_used)):
		posture(false)
		contacts.dash_begin()
		if is_instance_valid(get_parent().get("bullet_time_actions")): get_parent().bullet_time_actions.dash_started()
		dash_left = tuning.dash_duration
		dash_lock = tuning.dash_cooldown
		dash_direction = facing
		dash_pose_facing = shown_face
		if not model.pose_initialized or sprinting: dash_pose_facing = dash_direction
		air_dash_used = true
		buffer = 0
	dash_held = Input.is_action_pressed("core_dash")
	var impact_speed := slide_speed
	if dash_left>0:
		var along := tangent()
		var factor := tuning.dash_slope_multiplier(rad_to_deg(get_floor_angle()),along.y*dash_direction>0) if grounded else 1.0
		velocity = along*dash_direction*value("dash_speed")*factor*minf(dt,dash_left)/dt
		dash_left = maxf(0,dash_left-dt)
		mode = "dash"
	elif slide_left>0 and buffer<=0 and grounded:
		var slope := tangent()
		var grade := slope.y*dash_direction*tuning.slide_grade_3d
		var resistance := medium.grip*tuning.slide_drag_3d+medium.drag*2.0
		var deceleration := value("slide_braking")*resistance+grade*value("gravity")
		var next := clampf(slide_speed-deceleration*dt,0,maxf(slide_speed,value("sprint_speed")*2.0))
		velocity = slope*dash_direction*(slide_speed+next)*.5
		slide_speed = next
		slide_left = maxf(0,slide_left-dt*clampf(medium.grip+grade+medium.drag,.35,2.0)) if next>.05 else 0.0
		ground_speed = dash_direction*next
		mode = "slide"
	else:
		slide_left = 0
		if grounded:
			air_speed = value("sprint_speed") if sprinting else value("slow_walk_speed") if walking else value("run_speed")
			if tuning.backward_enabled and not sprinting and is_finite(weapon_look_facing) and axis*weapon_look_facing<0:
				air_speed *= tuning.crouch_backward_multiplier if crouching else tuning.slow_walk_backward_multiplier if walking else tuning.run_backward_multiplier
		var carry_multiplier := 1.0 if sprinting and grenades and grenades.preparing() else weapon_movement_multiplier
		var speed := air_speed*carry_multiplier*(tuning.crouch_speed_multiplier if crouching else 1.0)
		if not tuning.run_enabled and not walking and not sprinting and not crouching: axis = 0
		if grounded:
			var along := tangent()
			speed *= (1.0-medium.drag) * tuning.slope_multiplier(rad_to_deg(get_floor_angle()),along.y*axis>0)
			var rate := value("slow_walk_acceleration") if walking else value("acceleration")
			var braking_on_film := medium.grip<.99 and medium.drag<.05 and ground_speed*axis<=0 and absf(ground_speed)>.08
			if braking_on_film:
				var excess := maxf(0,absf(ground_speed)-2.0)
				var brake := value("braking")*medium.grip/(1.0+tuning.glide_3d*excess*(1.0-medium.grip))
				ground_speed = move_toward(ground_speed,0,brake*dt)
				ground_acceleration = 0
				skidding = not crouching and ground_speed!=0
			elif axis == 0:
				rate = value("slow_walk_braking") if walking else value("braking")
				ground_speed = move_toward(ground_speed,0,rate*medium.grip*dt)
				ground_acceleration = 0
			else:
				var step := tuning.acceleration_step(ground_speed*U,axis*speed*U,ground_acceleration*U,rate*U*medium.grip,dt)/U
				ground_speed = step.x
				ground_acceleration = step.y
			velocity = along*ground_speed
		else:
			velocity.x = move_toward(velocity.x,axis*speed,(value("slow_walk_air_acceleration") if walking else value("air_acceleration"))*dt)
			velocity.y = maxf(velocity.y-value("gravity")*dt,-value("fall_speed"))
			ground_speed = velocity.x
		if not (grenades and grenades.busy()) and (parkour.try_start(axis,held) or parkour.try_sprint(axis)): return
		if buffer>0 and (grounded or coyote>0) and tuning.jump_enabled:
			parkour.begin_running_jump(axis)
			var running := not sprinting and not walking and not crouching and velocity.x*axis>=value("run_speed")*.55
			run_jump_motion = 1 if running else 0
			posture(false)
			velocity.y = value("jump_speed")*(1.0-medium.drag*.8)
			var factor := tuning.sprint_jump_multiplier if sprinting else tuning.slow_walk_jump_multiplier if walking else tuning.walk_jump_multiplier
			velocity.x *= factor
			air_speed *= factor
			buffer = 0
			coyote = 0
			grounded = false
		if not grounded and not held: velocity.y = minf(velocity.y,value("jump_cut_speed"))
		# Releasing Ctrl and direction together must not insert a run during braking.
		var walk_pose := walking if axis!=0 else mode=="walk"
		mode = "crouch" if crouching else "sprint" if sprinting else "walk" if walk_pose else "run"
		if not grounded: mode = "jump"
	var snap := floor_snap_length
	if grounded and (mode in ["dash","slide"]): floor_snap_length = maxf(snap,velocity.length()*dt+.002)
	var from := position
	var downward_speed := maxf(0.0,-velocity.y)
	advance_motion()
	# Ctrl requests a speed. Only actual ground travel selects a gait,
	# including when a wall stops the body with input still held.
	if mode in ["walk","run","sprint"] and is_on_floor() and (absf(velocity.x)<=.05 or absf(position.x-from.x)<=.05*dt):
		mode = "idle"
	if not grounded and is_on_floor():
		var impact := downward_speed*get_floor_normal().y
		if mode=="jump":
			record_landing(impact)
			if run_jump_motion==1: run_jump_motion = 2
		if tuning.fall_damage_enabled:
			var excess := impact-tuning.fall_damage_safe_speed
			take_damage(minf(tuning.fall_damage_cap,maxf(0.0,excess)*tuning.fall_damage_per_speed))
			if health<=0.0:
				floor_snap_length = snap
				return
	if mode=="dash":
		contacts.dash_crossing(from)
		if is_on_wall(): dash_left = 0
		if dash_left<=0:
			contacts.dash_end()
			if is_on_floor():
				air_speed = value("sprint_speed") if sprinting else value("slow_walk_speed") if walking else value("run_speed")
			ground_speed = dash_direction*air_speed
			velocity = tangent()*ground_speed if is_on_floor() else Vector3(ground_speed,0,0)
	if mode=="slide":
		var blocked := false
		for i in get_slide_collision_count():
			var collision := get_slide_collision(i)
			var body := collision.get_collider()
			if body.has_method("take_slide_hit"):
				if not contacts.slide_impact(body,impact_speed): blocked = true
			elif absf(collision.get_normal().x)>.7 and collision.get_normal().y<.5: blocked = true
		if blocked:
			slide_left = 0
			slide_speed = 0
			velocity = Vector3.ZERO
	if grounded: apply_floor_snap()
	floor_snap_length = snap
	if mode == "slide" and is_on_wall(): slide_left = 0
	if grounded and mode not in ["dash","slide"]:
		update_stamina(sprinting and absf(velocity.x)>.05,dt)

func record_landing(impact: float) -> void:
	if impact < .8: return
	landing_speed = impact
	landing_sequence += 1

func update_stamina(consuming: bool,dt: float) -> void:
	if consuming:
		reserve = maxf(0,reserve-dt/tuning.sprint_duration)
		if reserve<=.00001: exhausted = true
	else:
		reserve = minf(1,reserve+dt/tuning.sprint_recovery_time)
		if reserve>=.99999: exhausted = false

func climb(axis: float,vertical: float,dt: float) -> void:
	var top: Vector3 = geometry.point(ladder.position)
	var bottom: Vector3 = geometry.point(ladder.end)
	if buffer>0:
		leave_ladder()
		velocity = Vector3(axis*value("run_speed"),value("jump_speed")*.85,0)
		buffer = 0
		advance_motion()
		return
	var center := ladder.get_center().x/U
	if axis!=0.0 and vertical==0.0 and try_ladder_side_step(signf(axis)):
		return
	sprinting = tuning.ladder_sprint_enabled and tuning.sprint_enabled and not exhausted and reserve>0.0 and vertical!=0.0 and Input.is_action_pressed("core_sprint")
	if sprinting: crouch_requested = false
	var multiplier := tuning.ladder_sprint_multiplier if sprinting else 1.0
	var climb_speed := value("climb_speed")*multiplier
	var previous_y := position.y
	velocity = Vector3(clampf((center-position.x)/dt,-value("ladder_snap_speed"),value("ladder_snap_speed")),vertical*climb_speed,0)
	advance_motion()
	update_stamina(sprinting and absf(position.y-previous_y)>.001,dt)
	mode = "climb"
	if vertical>0 and position.y >= top.y:
		position.y = top.y+.005
		leave_ladder()
		var preferred := signf(axis) if axis!=0 else facing
		for direction in [preferred,-preferred]:
			for offset in range(8,401,8):
				var target := Vector3(center+direction*offset/U,top.y+.025,0)
				if clear_at(target) and supported(target):
					traversal = PackedVector3Array([target])
					traversal_speed = value("ladder_snap_speed")
					break
			if not traversal.is_empty(): break
	elif vertical<0 and (position.y<=bottom.y+.035 or (is_on_floor() and position.y<=bottom.y+.22 and absf(previous_y-position.y)<.005)):
		leave_ladder()
		velocity = Vector3.ZERO

func leave_ladder() -> void:
	climbing = false
	sprinting = false
	ladder_lock = tuning.ladder_regrab_delay

func try_ladder_side_step(direction: float) -> bool:
	if is_on_floor():
		leave_ladder()
		return true
	for distance in [.32,.48,.64,.80]:
		var probe: Vector3 = position+Vector3.RIGHT*direction*distance
		var floor_hit := ray(probe+Vector3.UP*.13,probe-Vector3.UP*.22)
		if floor_hit.is_empty() or floor_hit.normal.y<.85: continue
		var landing: Vector3 = floor_hit.position+Vector3.UP*.025
		if not clear_at(landing) or not supported(landing): continue
		var raised := global_transform
		raised.origin.y = maxf(raised.origin.y,landing.y)
		if test_move(raised,Vector3(landing.x-position.x,0,0)): continue
		leave_ladder()
		traversal = PackedVector3Array([landing])
		traversal_speed = value("ladder_snap_speed")
		velocity = Vector3.ZERO
		return true
	return false

func supported(feet: Vector3) -> bool:
	for offset in [-radius+.02,radius-.02]:
		var p: Vector3 = feet+Vector3.RIGHT*offset
		var hit := ray(p+Vector3.UP*.02,p-Vector3.UP*.08)
		if hit.is_empty() or hit.normal.y<.85: return false
	return true
