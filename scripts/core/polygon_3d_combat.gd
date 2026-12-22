extends Node3D
signal magazine_checked(weapon_id: String, rounds: int)
var inspection = preload("res://scripts/core/magazine_inspection_3d.gd").new()
var stage: Node3D
var gun: Node3D
var pivot: Node3D
var barrel: MeshInstance3D
var overlay: CoreMovementOverlay
var readout: Label
var targets: Array[Node3D] = []
var fire_input_down := false
var aim_direction := Vector3.RIGHT
var aim_facing := 1.0
var mount_side := 1.0
var weapon_roll := 0.0
var stance_ads := 0.0
var stance_calm := 0.0
var display_options: RefCounted
var alert_left := 0.0
var mount_player_position := Vector3.ZERO
var effects: Node3D
var reticle: Node2D
var cursor_projection := Transform2D.IDENTITY
var projection_ready := false
var cursor_active := false
var cursor_screen := Vector2.INF
var reload_facing := 1.0
var reload_start := Vector3.RIGHT
var weapon_parts: Node
var length := .85
var enemies: Array[Node3D] = []
var zombie_settings: CoreZombieSettings
var zombie_overlay: CoreMovementOverlay
var svt_model: Node3D
var pistol_model: Node3D
var pistol_animator: AnimationPlayer
var loadout: Node
var mp40_model: Node3D
var stg_parts: Node
var mp40_parts: Node
var stg_model: Node3D
var rear_grip := Vector3.ZERO
var front_grip := Vector3.ZERO
var muzzle := Vector3.ZERO
var reload_support := Vector3.ZERO
var reload_stance_ads := 0.0
var was_reloading := false
var pistol_parts: Node
var svt_parts: Node
var holstered := false
var holster_blend := 0.0
var action_travel := 0.0
var mp40_bolts: Array[Dictionary] = []
var receiver_actions := {}
var pistol_rig: Skeleton3D
var pistol_slide := -1
var pistol_slide_home := Vector3.ZERO
func _ready() -> void:
	display_options = preload("res://scripts/ui/display_options.gd").access(get_tree(),get_parent().load_user_settings)
	stage = get_parent()
	gun = preload("res://scripts/core/shooting_3d.gd").new()
	stage.player.contact_hit.connect(func(enemy,damage,killed,direction):
		gun.hit_registered.emit(enemy,enemy.global_position+Vector3.UP*.12,damage)
		if damage>0:
			if "is_zombie" in enemy and enemy.is_zombie: gun.audio.flesh()
			else: gun.audio.impact(killed)
			gun.impact_resolved.emit({"collider":enemy,"position":enemy.global_position+Vector3.UP*.12,"normal":-direction},direction,damage,true,killed)
		if killed: gun.target_killed.emit(direction))
	gun.shooter = stage.player
	gun.input_driven = true
	process_physics_priority = -10
	gun.process_physics_priority = -20
	var finisher := FireFinish.new()
	finisher.combat = self
	finisher.process_physics_priority = 20
	add_child(finisher)
	add_child(gun)
	gun.tuning.select_model("stg44")
	if stage.load_user_settings: gun.tuning.load_saved(stage.shooting_settings_path)
	pivot = Node3D.new()
	add_child(pivot)
	barrel = MeshInstance3D.new()
	pivot.add_child(barrel)
	var material := StandardMaterial3D.new()
	material.albedo_color = Color("454d53")
	barrel.material_override = material
	stg_model = preload("res://resources/core/weapons_3d/STG44.glb").instantiate()
	stg_model.name = "STG44Model"
	pivot.add_child(stg_model)
	weapon_parts = preload("res://scripts/core/stg_3d_parts.gd").new()
	add_child(weapon_parts)
	weapon_parts.prepare(stg_model)
	stg_parts = weapon_parts
	mp40_model = preload("res://resources/core/weapons_3d/MP40.glb").instantiate()
	mp40_model.name = "MP40Model"
	pivot.add_child(mp40_model)
	mp40_model.scale = Vector3.ONE*(.833/4.622487)
	mp40_model.rotation.y = PI/2
	mp40_model.position = Vector3(.16,.010,0)
	mp40_parts = preload("res://scripts/core/stg_3d_parts.gd").new()
	add_child(mp40_parts)
	mp40_parts.prepare_named(mp40_model,"magazine")
	for part in mp40_model.find_children("*","MeshInstance3D",true,false):
		if String(part.name).begins_with("bolt"): mp40_bolts.append({"mesh":part,"home":part.transform})
	pistol_model = preload("res://resources/core/weapons_3d/M1911.glb").instantiate()
	pivot.add_child(pistol_model)
	preload("res://scripts/core/pistol_mesh_3d.gd").remove_embedded_round(pistol_model)
	svt_model = preload("res://resources/core/weapons_3d/SVT40.glb").instantiate()
	pivot.add_child(svt_model)
	svt_model.basis = Basis(Vector3.FORWARD,Vector3.UP,Vector3.RIGHT)*(1.226/1.196132)
	svt_model.position = Vector3(.30,-.18,0)
	pistol_model.scale = Vector3.ONE*(.218/23.95461)
	pistol_model.rotation.y = PI
	pistol_model.position = Vector3(.045,0,0)
	pistol_parts = preload("res://scripts/core/stg_3d_parts.gd").new()
	add_child(pistol_parts)
	pistol_parts.prepare_cut(pistol_model,pivot,"m1911")
	svt_parts = preload("res://scripts/core/stg_3d_parts.gd").new()
	add_child(svt_parts)
	svt_parts.prepare_cut(svt_model,pivot,"svt")
	for a in pistol_model.find_children("*","AnimationPlayer",true,false): pistol_animator=a
	if pistol_animator:
		pistol_animator.get_animation("Fire").loop_mode=Animation.LOOP_NONE
		pistol_animator.stop()
	var rigs := pistol_model.find_children("*","Skeleton3D",true,false)
	if not rigs.is_empty():
		pistol_rig = rigs[0]
		for index in pistol_rig.get_bone_count():
			if "slide" in pistol_rig.get_bone_name(index):
				pistol_slide = index
				pistol_slide_home = pistol_rig.get_bone_pose_position(index)
				break
	receiver_actions["stg44"] = make_receiver_action(Vector3(.24,.017,.036),Vector3(.063,.013,.013))
	receiver_actions["svt"] = make_receiver_action(Vector3(.18,-.023,.032),Vector3(.069,.011,.012))
	gun.magazine_dropped.connect(func():
		if not weapon_parts.parts.is_empty(): weapon_parts.drop(stage)
		else: weapon_parts.drop_proxy(stage)
		if gun.dropped_rounds>0:
			stage.pack.track_drop(weapon_parts.dropped.back(),gun.weapon_id,gun.dropped_rounds))
	var layer := CanvasLayer.new()
	layer.layer = 31
	add_child(layer)
	readout = Label.new()
	readout.position = Vector2(24,175)
	layer.add_child(readout)
	reticle = preload("res://scripts/core/shooting_3d_reticle.gd").new()
	reticle.combat = self
	layer.add_child(reticle)
	overlay = CoreMovementOverlay.new()
	overlay.hosted = true
	overlay.settings = gun.tuning
	overlay.defaults = gun.tuning.duplicate(true)
	overlay.native_impact = true
	overlay.params = CoreShootingSettings.PARAMS
	overlay.groups = ["Оружие","От бедра","Прицел","Отдача","Звук","Урон","Магазин","Разброс в движении","Разброс 3D","Импакт","Вспышка","Трассеры"]
	overlay.heading_text = "ОРУЖИЕ 3D · F4"
	overlay.settings_path = stage.shooting_settings_path
	layer.add_child(overlay)
	for x in [2460,2690,2920]:
		var target = preload("res://scripts/core/target_3d.gd").new()
		target.position = stage.geometry.point(Vector2(x,760))
		stage.add_child(target)
		targets.append(target)
	if not "map_id" in stage.geometry:
		var spread_target := preload("res://scripts/core/spread_target_3d.gd").new()
		spread_target.tuning = gun.tuning
		spread_target.position = stage.geometry.point(Vector2(3250,650))
		add_child(spread_target)
	zombie_settings = preload("res://resources/core/zombie.tres").duplicate(true)
	if stage.load_user_settings: zombie_settings.load_saved(stage.zombie_settings_path)
	zombie_overlay = CoreMovementOverlay.new()
	zombie_overlay.hosted = true
	zombie_overlay.settings = zombie_settings
	zombie_overlay.defaults = preload("res://resources/core/zombie.tres").duplicate(true)
	zombie_overlay.params = CoreZombieSettings.PARAMS
	zombie_overlay.groups = ["Зрение","Слух","Движение","Бой","Ползание","Сбрасывание","Попадания","Ошеломление","Освещение","Классы","Облики и лут"]
	zombie_overlay.settings_path = stage.zombie_settings_path
	zombie_overlay.heading_text = "ВРАГИ 3D · F6"
	layer.add_child(zombie_overlay)
	for x in [5400,-5820,6660]:
		var enemy = preload("res://scripts/core/zombie_3d.gd").new()
		enemy.tuning = zombie_settings
		enemy.target = stage.player
		enemy.position = stage.geometry.point(Vector2(x,760))
		add_child(enemy)
		enemies.append(enemy)
	effects = preload("res://scripts/core/shooting_3d_effects.gd").new()
	add_child(effects)
	gun.recoil.shift_callback = shift_recoil
	gun.target_killed.connect(func(direction):
		if gun.tuning.recoil_enabled: stage.weapon_camera_impulse(direction,gun.tuning.camera_kick*gun.tuning.kill_camera_boost,gun.tuning.camera_shake*gun.tuning.kill_camera_boost))
	gun.shot_fired.connect(show_shot)
	equip("stg44")
	loadout = preload("res://scripts/core/weapon_loadout.gd").new()
	add_child(loadout)
	configure_loadout("stg44")
func reset_test_world() -> void:
	cancel_inspection()
	holstered = false
	holster_blend = 0.0
	stg_parts.clear()
	mp40_parts.clear()
	pistol_parts.clear()
	svt_parts.clear()
	gun.cancel_reload()
	gun.projectiles.clear()
	gun.effects_reset.emit()
	for target in targets+enemies: target.reset()
	if is_instance_valid(stage.props_3d): stage.props_3d.reset()
	if is_instance_valid(stage.indoor_light_3d): stage.indoor_light_3d.reset()
	if is_instance_valid(stage.fog_of_war): stage.fog_of_war.reset()
	if is_instance_valid(stage.sole_effects_3d): stage.sole_effects_3d.reset()

func configure_loadout(id: String) -> void:
	equip(id)
	loadout.configure(gun,func(next): equip(next,true),id,slot_switch_blocked)

func slot_switch_blocked() -> bool:
	if stage.player.field_action!="" or stage.paused or stage.campaign_controls_locked() or stage.developer.developer_mode.enabled or stage.game_hud.editing or stage.player.health<=0:
		return true
	var grenades = stage.player.grenades
	return is_instance_valid(grenades) and grenades.busy() and not grenades.holster()
func equip(id: String,preserve_projectiles := false) -> void:
	cancel_inspection()
	holstered = false
	holster_blend = 0.0
	action_travel = 0.0
	gun.equip(id,preserve_projectiles)
	var encounter = stage.get("story")
	gun.campaign_accuracy = encounter.accuracy_for(id) if is_instance_valid(encounter) and encounter.has_method("accuracy_for") else 1.0
	weapon_parts = {"mp40":mp40_parts,"stg44":stg_parts,"m1911":pistol_parts,"svt":svt_parts}.get(id,stg_parts)
	weapon_parts.prepare_proxy(id,pivot)
	weapon_parts.proxy.hide()
	var catalog = preload("res://scripts/campaign/catalog.gd")
	var data: Dictionary = catalog.WEAPONS[catalog.index_for(id)]
	length = float(data.length)*2.85/stage.geometry.U
	var mesh := BoxMesh.new()
	mesh.size = Vector3(length,.08,.065)
	barrel.mesh = mesh
	barrel.position.x = length*.4
	barrel.visible = false
	svt_model.visible = id=="svt"
	pistol_model.visible = id=="m1911"
	pistol_model.process_mode = Node.PROCESS_MODE_INHERIT if id=="m1911" else Node.PROCESS_MODE_DISABLED
	mp40_model.visible = id=="mp40"
	stg_model.visible = id == "stg44"
	rear_grip = Vector3(length*.05,-.05,0)
	front_grip = Vector3(length*.45,0,0)
	muzzle = Vector3(length*.9,0,0)
	if id == "stg44":
		length = .94
		var factor := length/1.152458
		stg_model.scale = Vector3.ONE*factor
		stg_model.rotation.y = PI
		stg_model.position = Vector3(.2,-.27,0)
		rear_grip = Vector3(.045,-.107,.022)
		front_grip = Vector3(.22,-.035,-.022)
		muzzle = Vector3(.689,.008,.001)
		weapon_parts.cache_collision()
	if id=="mp40":
		length = .833
		rear_grip = Vector3(.06,-.10,.020)
		front_grip = Vector3(.295,-.035,-.020)
		muzzle = Vector3(.585,0,0)
		weapon_parts.cache_collision()
	if id=="svt":
		length=1.226
		rear_grip=Vector3(.09,-.035,.020)
		front_grip=Vector3(.32,-.02,-.020)
		muzzle=Vector3(.941,0,0)
		weapon_parts.cache_collision()
	if id=="m1911":
		length=.218
		rear_grip=Vector3(0,-.024,.014)
		front_grip=Vector3(.002,-.030,-.016)
		muzzle=Vector3(.155,.045,0)
		weapon_parts.cache_collision()
	overlay.defaults = preload("res://resources/core/shooting.tres").duplicate(true)
	overlay.defaults.select_model(id)
	for index in overlay.weapon_tabs.tab_count:
		if overlay.weapon_tabs.get_tab_metadata(index)==id: overlay.weapon_tabs.current_tab=index
	overlay._sync()
	fire_input_down = Input.is_action_pressed("core_fire")

func can_inspect_magazine() -> bool:
	var player = stage.player
	return not gun.unarmed and not gun.magazine_detached and gun.tuning.weapon_enabled and gun.tuning.magazine_enabled and gun.reload_left<=0.0 \
		and not holstered and holster_blend<=.01 and player.health>0 and not player.model.death_ragdoll.active \
		and player.is_on_floor() and not player.sprinting and player.visual_mode not in ["sprint","kick"] and player.dash_left<=0.0 and player.slide_left<=0.0 \
		and not player.medium.swimming and not player.climbing and not player.parkour.active and not player.reaching_ledge() and player.traversal.is_empty() and player.get_up_left<=0.0 \
		and not player.grenades.busy() and not is_instance_valid(stage.props_3d.grabbed) and not stage.props_3d.kick_queued and stage.props_3d.kick_left<=0.0 \
		and not stage.campaign_controls_locked() and not stage.bullet_time_actions.finishing() and not stage.developer.developer_mode.enabled \
		and not stage.developer.settings_dialog_open and not stage.game_hud.editing \
		and not Input.is_action_pressed("core_fire") and not gun.queued_single_press

func begin_inspection() -> bool:
	return not stage.paused and can_inspect_magazine() and inspection.start(gun.weapon_id)

func cancel_inspection() -> void:
	if not inspection.active(): return
	inspection.clear()
	gun.audio.stop_inspection()
	weapon_parts.set_offset(pivot,Vector3.ZERO)
	weapon_parts.proxy.position = Vector3(.22,-.16,0)
	weapon_parts.proxy.hide()

func inspection_magazine(offset: Vector3) -> Vector3:
	weapon_parts.set_offset(pivot,offset)
	if weapon_parts.parts.is_empty():
		var anchor := Vector3(0,-.065,0) if gun.weapon_id=="m1911" else Vector3(.23,-.098,0)
		weapon_parts.proxy.position = anchor+offset
		weapon_parts.proxy.visible = offset.length_squared()>.0004
		return weapon_parts.proxy.position+weapon_parts.proxy_center
	var piece: MeshInstance3D = weapon_parts.parts[0]
	return pivot.to_local(piece.to_global(weapon_parts.mag_center))
func _unhandled_input(event: InputEvent) -> void:
	if not event.is_pressed() or event.is_echo(): return
	if stage.campaign_controls_locked(): return
	if stage.player.grenades and stage.player.grenades.busy(): return
	if is_instance_valid(stage.props_3d) and is_instance_valid(stage.props_3d.grabbed): return
	if is_instance_valid(stage.developer):
		var focus := get_viewport().gui_get_focus_owner()
		if focus is LineEdit or focus is TextEdit or stage.developer.settings_dialog_open: return
		if (event.is_action_pressed("core_weapon_tuner") or event.is_action_pressed("core_zombie_tuner") or event.is_action_pressed("core_respawn_enemies") or event.is_action_pressed("core_reset") or event.is_action_pressed("core_zombie_test")): return
	if event.is_action_pressed("core_zombie_test"):
		stage.player.position = stage.geometry.point(Vector2(4980,760))+Vector3.UP*.02
		stage.player.velocity = Vector3.ZERO
	if event.is_action_pressed("core_zombie_tuner"): zombie_overlay.visible = not zombie_overlay.visible
	if event.is_action_pressed("core_weapon_tuner"): overlay.visible = not overlay.visible
	if event.is_action_pressed("core_reset"):
		stg_parts.clear()
		mp40_parts.clear()
		gun.cancel_reload()
		gun.projectiles.clear()
		gun.effects_reset.emit()
	if event.is_action_pressed("core_respawn_enemies") or event.is_action_pressed("core_reset"):
		for target in targets: target.reset()
		for enemy in enemies: enemy.reset()
	if event.is_action_pressed("core_fire_mode"):
		gun.tuning.fire_mode = 1 if gun.tuning.fire_mode==0 else 0
	if event.is_action_pressed("core_weapon_special") and not stage.paused and not stage.player.medium.swimming and not stage.player.climbing and not stage.player.parkour.active and not stage.player.reaching_ledge() and stage.player.get_up_left<=0 and not stage.player.model.death_ragdoll.active and not stage.player.grenades.busy():
		holstered = not holstered
		gun.cancel_reload()
		gun.queued_single_press = false
		get_viewport().set_input_as_handled()
func _process(dt: float) -> void:
	gun.apply_tuning()
	if gun.reload_left>0 and not was_reloading: reload_stance_ads = stance_ads
	was_reloading = gun.reload_left>0
	var wanted: bool = not stage.paused and not (is_instance_valid(stage.developer) and stage.developer.developer_mode.enabled) and not (is_instance_valid(stage.game_hud) and stage.game_hud.editing)
	if wanted != cursor_active:
		cursor_active = wanted
		if wanted:
			if not cursor_screen.is_finite(): cursor_screen = get_viewport().get_mouse_position()
			if not stage.get_meta("ubertest_virtual_input",false): Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		else:
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
			if cursor_screen.is_finite() and not stage.get_meta("ubertest_virtual_input",false): Input.warp_mouse(cursor_screen.clamp(Vector2.ONE,get_viewport().get_visible_rect().size-Vector2.ONE))
	# Freeze the complete attachment, not only the animated skeleton.
	gun.set_physics_process(not stage.paused)
	if gun.audio.inspect_audio.stream_paused!=stage.paused: gun.audio.inspect_audio.stream_paused = stage.paused
	if pistol_animator: pistol_animator.active=not stage.paused
	if stage.paused: return
	if inspection.active():
		if can_inspect_magazine(): inspection.advance(dt,self)
		else: cancel_inspection()
	var blocked: bool = not cursor_active if not is_instance_valid(stage.developer) else stage.developer.blocks_mouse()
	sync_recoil_projection()
	var mouse := cursor_screen if cursor_screen.is_finite() else stage.get_viewport().get_mouse_position()
	var origin: Vector3 = stage.camera.project_ray_origin(mouse)
	var direction: Vector3 = stage.camera.project_ray_normal(mouse)
	var hit = Plane(Vector3.BACK,0).intersects_ray(origin,direction)
	if hit!=null:
		var side_delta: Vector3 = hit-(stage.player.position+Vector3(0,1.4,0))
		if absf(side_delta.x)>.3: aim_facing = signf(side_delta.x)
	mount_side = lerpf(mount_side,aim_facing,1-exp(-dt/.09))
	pivot.position = stage.player.position+stage.player.render_offset+Vector3(mount_side*.25,1.4,0)
	if hit!=null:
		# Aim from the physics pivot: the drawn offset must not tilt the shot.
		var delta: Vector3 = hit-(pivot.position-stage.player.render_offset)
		delta.z = 0
		if delta.length()>.01: aim_direction = delta.normalized()
	gun.aiming = Input.is_action_pressed("core_aim") and gun.tuning.ads_enabled and gun.tuning.weapon_enabled and gun.reload_left<=0 and not inspection.active() and not blocked and not stage.player.grenades.busy()
	var face := aim_facing
	gun.recoil.pivot_point = world2(pivot.global_position-stage.player.render_offset)
	if hit!=null: gun.recoil.point = world2(hit)
	gun.recoil.screen_scale = stage.camera_framing_zoom()
	stage.player.weapon_look_facing = aim_facing
	stage.player.weapon_aiming = gun.aiming
	stage.player.weapon_movement_multiplier = stage.ragdoll_settings.grenade_move_multiplier if stage.player.grenades and stage.player.grenades.busy() else gun.movement_multiplier
	stage.player.weapon_busy = gun.aiming or gun.firing or gun.reload_left>0
	stage.player.weapon_visual_facing = stage.player.facing if stage.player.sprinting else aim_facing
	if not stage.player.sprinting and gun.reload_left<=0: set_weapon_direction(aim_direction,face,dt)
	if stage.player.sprinting:
		var carry := Vector3(stage.player.facing,-.25,0).normalized()
		pivot.position = stage.player.position+stage.player.render_offset+Vector3(stage.player.facing*.18,1.25+.025*sin(stage.player.phase*TAU*2),0)
		set_weapon_direction(carry,stage.player.facing,dt)
	var disabled: bool = (is_instance_valid(stage.props_3d) and is_instance_valid(stage.props_3d.grabbed)) or (stage.player.grenades and stage.player.grenades.busy()) or stage.player.model.death_ragdoll.active or not gun.tuning.weapon_enabled or stage.player.health<=0 or stage.player.medium.swimming or stage.player.climbing or not stage.player.traversal.is_empty() or stage.player.parkour.active or stage.player.reaching_ledge() or stage.player.dash_left>0 or stage.player.slide_left>0 or stage.player.get_up_left>0
	disabled = disabled or stage.bullet_time_actions.finishing()
	var traversing_burst: bool = stage.player.visual_mode in ["dash", "dash_back", "slide"]
	var hide_weapon:bool = gun.unarmed or disabled or traversing_burst
	pivot.visible = not hide_weapon
	if gun.weapon_id in ["stg44","mp40","m1911","svt"] and not disabled and not stage.player.sprinting:
		if gun.aiming or gun.firing or Input.is_action_pressed("core_fire"): alert_left = gun.tuning.relaxed_carry_3d_delay
		alert_left = maxf(0,alert_left-dt)
		var danger := false
		for enemy in enemies:
			if enemy.health>0 and enemy.global_position.distance_squared_to(stage.player.global_position)<pow(gun.tuning.relaxed_carry_3d_radius,2): danger = true
		var quiet: bool = gun.tuning.relaxed_carry_3d_enabled and not danger and alert_left<=0 and not gun.aiming and gun.reload_left<=0
		var weight := 1-exp(-dt/maxf(.05,gun.tuning.weapon_pose_3d_blend))
		stance_ads = lerpf(stance_ads,1.0 if gun.aiming else 0.0,weight)
		stance_calm = lerpf(stance_calm,1.0 if quiet else 0.0,weight)
		var carry := Vector3(aim_facing*cos(deg_to_rad(48)),-sin(deg_to_rad(48)),0)
		set_weapon_direction(aim_direction.lerp(carry,0.0 if gun.firing or Input.is_action_pressed("core_fire") else stance_calm).normalized(),face,dt)
	var support := front_grip
	var action_stroke := 0.0
	if gun.reload_left>0:
		var progress: float = 1-gun.reload_left/gun.reload_duration_active
		var release: bool = gun.action_type()=="release" and gun.reload_started_empty
		if gun.reload_started_empty and (release or progress>.76):
			action_stroke = 1.0-smoothstep(.78,.84,progress) if release else sin(PI*smoothstep(.76,.91,progress))
		var raised := Vector3(aim_facing*cos(deg_to_rad(38)),sin(deg_to_rad(38)),0)
		var reload_direction := reload_start.lerp(raised,smoothstep(0,.16,progress)).normalized()
		if progress>.9: reload_direction = reload_direction.lerp(aim_direction if aim_direction.x*reload_start.x>=0 else reload_start,smoothstep(.9,1,progress)).normalized()
		set_weapon_direction(reload_direction,aim_facing,dt)
		var mag := Vector3(0,-.065,0) if gun.weapon_id=="m1911" else Vector3(.22,-.16,0)
		var pouch := Vector3(-.18,-.34,-.065) if gun.weapon_id=="m1911" else Vector3(-.2,-.55,0)
		var bolt := Vector3(.035,.075,-.022) if gun.weapon_id=="m1911" else Vector3(.18,.03,0)
		var drop := Vector3(-.07,-.20,0) if gun.weapon_id=="m1911" else Vector3(-.08,-.35,0)
		if progress<.17: support = front_grip.lerp(mag,smoothstep(0,.17,progress))
		elif progress<=.42: support = mag+drop*smoothstep(.24,.42,progress)
		elif progress<.52: support = (mag+drop).lerp(pouch,smoothstep(.42,.52,progress))
		elif progress<.7: support = pouch.lerp(mag,smoothstep(.52,.7,progress))
		elif not gun.reload_started_empty: support = mag.lerp(front_grip,smoothstep(.70,1,progress))
		elif release: support = mag.lerp(front_grip,smoothstep(.78,.97,progress))
		elif progress<.8: support = mag.lerp(bolt,smoothstep(.73,.8,progress))
		elif progress<.9: support = bolt+Vector3((-.04 if gun.weapon_id=="m1911" else -.12)*sin(smoothstep(.8,.9,progress)*PI),0,0)
		else: support = bolt.lerp(front_grip,smoothstep(.9,1,progress))
		var mag_offset := Vector3.ZERO
		if progress>=.24 and progress<=.42: mag_offset = drop*smoothstep(.24,.42,progress)
		elif progress<.52 and progress>.42: mag_offset = drop.lerp(pouch-mag,smoothstep(.42,.52,progress))
		elif progress>=.52 and progress<.7: mag_offset = (pouch-mag).lerp(Vector3.ZERO,smoothstep(.52,.7,progress))
		if gun.clearing:
			mag_offset = Vector3.ZERO
			action_stroke = sin(PI*smoothstep(.35,.68,progress))
			support = front_grip.lerp(bolt,smoothstep(.08,.35,progress)*(1-smoothstep(.68,.95,progress)))
			support.x -= (.04 if gun.weapon_id=="m1911" else .12)*action_stroke
		weapon_parts.set_offset(pivot,mag_offset)
		weapon_parts.proxy.position = mag+mag_offset
		weapon_parts.proxy.visible = weapon_parts.parts.is_empty() and (not gun.magazine_detached or progress>=.52)
		weapon_parts.set_attached(not gun.magazine_detached or progress>=.52)
	else:
		weapon_parts.set_attached(not gun.magazine_detached)
		weapon_parts.set_offset(pivot,Vector3.ZERO)
		weapon_parts.proxy.position = Vector3(.22,-.16,0)
		weapon_parts.proxy.visible = gun.weapon_id not in ["stg44","mp40","m1911","svt"]
	if gun.reload_left<=0 and (gun.magazine==0 or gun.needs_action) and gun.action_type()=="release": action_stroke=1.0
	update_receiver_action(dt,action_stroke)
	pivot.position -= aim_direction*gun.recoil.recoil_back*2.85/stage.geometry.U
	reload_support = support
	holster_blend = move_toward(holster_blend,1.0 if holstered else 0.0,dt/.32)
	if holster_blend>0.0 and not disabled:
		var sidearm: bool = gun.weapon_id=="m1911"
		var avatar: Node3D = stage.player.model
		var holster: Vector3 = avatar.to_global(Vector3(.22,.82,-.06) if sidearm else Vector3(-.18,1.35,-.20))
		var axis: Vector3 = avatar.global_basis.orthonormalized().z
		axis = (axis*.12+Vector3.DOWN).normalized() if sidearm else (axis*.72+Vector3.DOWN*.7).normalized()
		var lateral := axis.cross(avatar.global_basis.orthonormalized().x).normalized()
		var mount := Basis(axis,lateral.cross(axis),lateral).orthonormalized()
		pivot.global_transform = pivot.global_transform.interpolate_with(Transform3D(mount,holster),smoothstep(0,1,holster_blend))
	stage.player.model.weapon_grips = [] if hide_weapon or holster_blend>.72 else [pivot.to_global(rear_grip),pivot.to_global(support)]
	if is_instance_valid(stage.props_3d) and is_instance_valid(stage.props_3d.grabbed):
		stage.player.model.weapon_grips = stage.props_3d.grip_points()
		stage.player.weapon_visual_facing = signf(stage.props_3d.grabbed.global_position.x-stage.player.global_position.x)
	stage.player.model.weapon_pose = {"combat":self,"ads":reload_stance_ads if gun.reload_left>0 else stance_ads,"calm":stance_calm,"support":pivot.to_global(support)} if gun.weapon_id in ["stg44","mp40","m1911","svt"] and not hide_weapon and holster_blend<=.01 else {}
	gun.set_physics_process(not stage.paused)
	if disabled: gun.cancel_reload()
	if stage.player.grenades and (stage.player.grenades.preparing() or stage.player.grenades.throw_progress>0.0) and stage.player.health>0 and gun.tuning.weapon_enabled:
		pivot.visible=true
		pivot.global_position=stage.player.model.to_global(Vector3(0,.95,-.23))
		var axis=Vector3.DOWN
		var up=stage.player.model.global_basis.x.normalized()
		pivot.global_basis=Basis(axis,up,axis.cross(up)).orthonormalized()
	var trigger := Input.is_action_pressed("core_fire")
	# Trigger scheduling runs only on physics ticks; rendering never fires.
	readout.text = "HP %d · %s · %s / %d · %s%s\n1 основное · 2 вторичное · ЛКМ огонь · мышь направление · R перезарядка · B режим · F4 настройки · F7 мишени" % [stage.player.health,gun.weapon_id,"?" if gun.unknown.has(gun.weapon_id) else str(gun.magazine),gun.reserve,"АВТО" if gun.tuning.fire_mode==0 else "ОДИНОЧНЫЙ"," · ПЕРЕЗАРЯДКА" if gun.reload_left>0 else ""]
func place_crouched_holster(avatar: Node3D,weight: float) -> void:
	# A deep authored kneel lowers the torso by over half a metre. The
	# holstered prop must ride the animated backpack/hip, not the fixed
	# standing-height root. Called after the current skeleton pose is solved.
	if holster_blend<.99 or not pivot.visible or stage.player.grenades.busy(): return
	var sidearm: bool = gun.weapon_id=="m1911"
	var rig: Skeleton3D = avatar.rig
	var index: int = avatar.indices.hip if sidearm else avatar.indices.spine1
	var bind := rig.get_bone_global_rest(index)
	var pose := rig.get_bone_global_pose(index)
	var turn := pose.basis.orthonormalized()*bind.basis.orthonormalized().inverse()
	var reference := Vector3(.22,.82,-.06) if sidearm else Vector3(-.22,1.35,-.29)
	var anchor := rig.to_global(pose.origin+turn*(reference-bind.origin))
	var frame := rig.global_basis.orthonormalized()*turn
	var axis := (frame.z*.12-frame.y).normalized() if sidearm else (frame.z*.72-frame.y*.70).normalized()
	var lateral := axis.cross(frame.x).normalized()
	var mount := Basis(axis,lateral.cross(axis),lateral).orthonormalized()
	pivot.global_transform = pivot.global_transform.interpolate_with(Transform3D(mount,anchor),clampf(weight,0.0,1.0))

func show_shot(origin: Vector3,direction: Vector3) -> void:
	stage.camera_fire_left = maxf(.24,stage.camera_settings.look_turn_duration)
	action_travel = 1.0
	if gun.weapon_id=="m1911" and pistol_animator:
		pistol_animator.stop()
		var clip: Animation=pistol_animator.get_animation("Fire")
		var cycle := minf(.12,60.0/maxf(1,gun.tuning.rounds_per_minute)*.8)
		pistol_animator.speed_scale=clip.length/cycle
		pistol_animator.play("Fire")
		pistol_animator.advance(0)
	if gun.tuning.recoil_enabled and gun.tuning.body_recoil_3d_enabled:
		var impulse: float = {"stg44":.07,"mp40":.035,"m1911":.045,"svt":.11}.get(gun.weapon_id,.07)
		stage.player.model.recoil_speed += impulse*gun.tuning.body_recoil_3d_strength*gun.tuning.body_recoil_3d_ammo*lerpf(gun.tuning.body_recoil_3d_hip_multiplier,1.0,stance_ads)
	if gun.tuning.recoil_enabled:
		var multiplier: float = gun.tuning.ads_recoil_camera_multiplier if gun.aiming else 1.0
		stage.weapon_camera_impulse(direction,gun.tuning.camera_kick*multiplier,gun.tuning.camera_shake*multiplier)
	for enemy in enemies: enemy.hear(origin,zombie_settings.shot_noise_multiplier)

func make_receiver_action(center: Vector3,dimensions: Vector3) -> MeshInstance3D:
	var shape := BoxMesh.new()
	shape.size = dimensions
	var finish := StandardMaterial3D.new()
	finish.albedo_color = Color("48494a")
	finish.metallic = .48
	var part := MeshInstance3D.new()
	part.mesh = shape
	part.material_override = finish
	part.position = center
	part.set_meta("rest_position",center)
	part.hide()
	pivot.add_child(part)
	return part

func update_receiver_action(delta: float,load_stroke: float) -> void:
	action_travel = maxf(0.0,action_travel-delta*13.0)
	var stroke := maxf(load_stroke,sin(PI*action_travel))
	for id in receiver_actions:
		var part: MeshInstance3D = receiver_actions[id]
		part.visible = gun.weapon_id==id and stroke>.04
		if part.visible: part.position = part.get_meta("rest_position")-Vector3.RIGHT*.042*stroke
	for entry in mp40_bolts:
		var part: MeshInstance3D = entry.mesh
		part.transform = entry.home
		if gun.weapon_id=="mp40" and stroke>.01: part.global_position -= pivot.global_basis.x*.036*stroke
	if pistol_slide>=0 and gun.weapon_id=="m1911" and is_instance_valid(pistol_animator) and not pistol_animator.is_playing():
		pistol_rig.set_bone_pose_position(pistol_slide,pistol_slide_home+Vector3.RIGHT*(load_stroke*2.8))

# Dynamic reinforcements enter on foot. Only search along the authored
# approach, at road height, never on a roof or in an occupied volume.
func wave_entry(origin: Vector3, side: float, extension: float) -> Vector3:
	var camera: Camera3D = get_viewport().get_camera_3d()
	if not is_instance_valid(camera): return Vector3.INF
	var size := get_viewport().get_visible_rect().size
	var edge := camera.project_position(Vector2(size.x if side>0 else 0.0,size.y*.5),camera.near).x
	var shift := maxf(0,(edge-origin.x)*side+1.35)
	if shift>extension: return Vector3.INF
	var space := camera.get_world_3d().direct_space_state
	var body := PhysicsShapeQueryParameters3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = .34
	capsule.height = 1.85
	body.shape = capsule
	body.collision_mask = 1|2|4|8
	while shift<=extension:
		var point := origin+Vector3.RIGHT*side*shift
		shift += .8
		var floor_hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(point+Vector3.UP*.15,point-Vector3.UP*.65,1))
		if floor_hit.is_empty() or floor_hit.normal.y<.85: continue
		point = floor_hit.position+Vector3.UP*.02
		body.transform = Transform3D(Basis.IDENTITY,point+Vector3.UP*.94)
		if space.intersect_shape(body,1).is_empty(): return point
	return Vector3.INF

func _input(event: InputEvent) -> void:
	if inspection.active() and not stage.paused and event.is_action_pressed("core_aim"): cancel_inspection()
	if event is InputEventMouseMotion and is_instance_valid(stage.developer) and stage.developer.developer_mode.enabled:
		cursor_screen = event.position
	if event is InputEventMouseMotion and cursor_active:
		var before: Vector2 = cursor_screen if cursor_screen.is_finite() else event.position-event.relative
		cursor_screen = before+event.relative*gun.tuning.aim_mouse_sensitivity*display_options.aim_sensitivity(gun.aiming)
		cursor_screen = cursor_screen.clamp(Vector2.ONE,get_viewport().get_visible_rect().size-Vector2.ONE)
		var motion := screen_world(cursor_screen)-screen_world(before)
		gun.recoil.consume_manual_recoil(motion)
	if event.is_action("core_fire"):
		var down := event.is_pressed() or Input.is_action_pressed("core_fire")
		if down and not fire_input_down and event.is_action_pressed("core_fire") and not stage.paused and not stage.map_panel.visible:
			gun.queued_single_press = true
		fire_input_down = down
func _physics_process(dt: float) -> void:
	if stage.paused: return
	if inspection.active() and not can_inspect_magazine():
		cancel_inspection()
		if not stage.player.model.weapon_pose.is_empty():
			preload("res://scripts/core/player_weapon_pose_3d.gd").mount(stage.player.model,stage.player.visual_mode,0.0)
	var focus := get_viewport().gui_get_focus_owner()
	var blocked: bool = (is_instance_valid(stage.props_3d) and is_instance_valid(stage.props_3d.grabbed)) or (stage.player.grenades and stage.player.grenades.busy()) or stage.player.model.death_ragdoll.active or stage.player.health<=0 or (stage.developer.blocks_mouse() if is_instance_valid(stage.developer) else not cursor_active) or focus is LineEdit or focus is TextEdit or stage.player.medium.swimming or stage.player.climbing or stage.player.parkour.active or stage.player.reaching_ledge() or stage.player.dash_left>0 or stage.player.slide_left>0
	blocked = blocked or stage.props_3d.kick_left>0.0 or inspection.active()
	blocked = blocked or gun.unarmed or stage.player.field_action!="" or holstered or holster_blend>.01 or stage.player.get_up_left>0 or not stage.player.traversal.is_empty() or stage.bullet_time_actions.finishing() or stage.campaign_controls_locked()
	gun.aiming = gun.tuning.weapon_enabled and gun.tuning.ads_enabled and gun.reload_left<=0 and not blocked and Input.is_action_pressed("core_aim")
	fire_input_down = Input.is_action_pressed("core_fire")
	gun.tick_trigger(dt,fire_input_down,blocked,pivot.to_global(muzzle)-stage.player.render_offset,shot_direction(),pivot.global_position-stage.player.render_offset,true)
	stage.player.weapon_movement_multiplier = stage.ragdoll_settings.grenade_move_multiplier if stage.player.grenades and stage.player.grenades.busy() else gun.movement_multiplier
	stage.player.weapon_busy = gun.aiming or gun.firing or gun.reload_left>0

func world2(p: Vector3) -> Vector2: return Vector2(p.x,-p.y)*stage.geometry.U
func screen_world(p: Vector2) -> Vector2:
	var hit = Plane(Vector3.BACK,0).intersects_ray(stage.camera.project_ray_origin(p),stage.camera.project_ray_normal(p))
	return world2(hit) if hit!=null else Vector2.ZERO
func shift_recoil(motion: Vector2) -> Vector2:
	if not cursor_screen.is_finite(): cursor_screen = get_viewport().get_mouse_position()
	var before := screen_world(cursor_screen)
	var world := Vector3((before.x+motion.x)/stage.geometry.U,-(before.y+motion.y)/stage.geometry.U,0)
	var screen: Vector2 = stage.camera.unproject_position(world)
	# Manual motion and shot impulses share the same screen bounds.
	var size := get_viewport().get_visible_rect().size
	screen = screen.clamp(Vector2.ONE,size-Vector2.ONE)
	cursor_screen = screen
	return screen_world(cursor_screen)-before


func _exit_tree() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

class FireFinish extends Node:
	var combat: Node3D
	func _physics_process(_dt: float) -> void: combat.finish_tick()
func finish_tick() -> void:
	if stage.paused: return
	if stage.props_3d.kick_left>0.0:
		gun.firing = false
		return
	if (stage.player.grenades and stage.player.grenades.busy()) or stage.player.health<=0 or stage.player.model.death_ragdoll.active or stage.player.medium.swimming or stage.player.climbing or not stage.player.traversal.is_empty() or stage.player.parkour.active or stage.player.reaching_ledge() or stage.player.dash_left>0 or stage.player.slide_left>0:
		gun.cancel_reload()
		gun.aiming = false
		gun.firing = false
		gun.burst_time = 0
		return
	if gun.firing:
		if gun.weapon_id in ["stg44","mp40","m1911","svt"]:
			if stance_calm>.01 and not stage.player.model.weapon_pose.is_empty():
				preload("res://scripts/core/player_weapon_pose_3d.gd").mount(stage.player.model,stage.player.visual_mode,0)
			pivot.position += stage.player.position-mount_player_position
			mount_player_position = stage.player.position
		else: pivot.position = stage.player.position+Vector3(mount_side*.25,1.4,0)-aim_direction*gun.recoil.recoil_back*2.85/stage.geometry.U
		if gun.weapon_id not in ["stg44","mp40","m1911","svt"]:
			var up := Vector3(-aim_direction.y,aim_direction.x,0).rotated(aim_direction,weapon_roll)
			pivot.basis = Basis(aim_direction,up,aim_direction.cross(up)).orthonormalized()
	# The drawn weapon follows the hero between physics ticks; shots keep the
	# physics position (a non-mounted firing pivot above is already rebuilt there).
	var drawn: Vector3 = Vector3.ZERO if gun.firing and gun.weapon_id not in ["stg44","mp40","m1911","svt"] else stage.player.render_offset
	if gun.firing and gun.cooldown<=0:
		align_weapon_to_cursor(pivot.global_position,drawn)
		var origin := pivot.to_global(muzzle)-drawn
		gun.finish_trigger(origin,shot_direction(),pivot.global_position-drawn)

func sync_recoil_projection() -> void:
	var origin := screen_world(Vector2.ZERO)
	var dx := screen_world(Vector2.RIGHT)-origin
	var dy := screen_world(Vector2.DOWN)-origin
	var projection := Transform2D(dx,dy,origin).affine_inverse()
	if projection_ready and not projection.is_equal_approx(cursor_projection):
		var conversion := projection.affine_inverse()*cursor_projection
		gun.recoil.recoil_kick_offset = conversion.basis_xform(gun.recoil.recoil_kick_offset)
		gun.recoil.recoil_drift_offset = conversion.basis_xform(gun.recoil.recoil_drift_offset)
		gun.recoil.recoil_retarget_motion = conversion.basis_xform(gun.recoil.recoil_retarget_motion)
	cursor_projection = projection
	projection_ready = true
	gun.recoil.screen_projection = projection

func set_weapon_direction(direction: Vector3,face: float,dt: float) -> void:
	# Explicit barrel axis avoids the mirrored Euler pitch reversal on the left.
	var axis := direction.normalized()
	var target_roll := 0.0 if face>0 else PI
	weapon_roll = lerp_angle(weapon_roll,target_roll,1-exp(-dt/.09)) if dt>0 else target_roll
	var up := Vector3(-axis.y,axis.x,0).rotated(axis,weapon_roll)
	pivot.basis = Basis(axis,up,axis.cross(up)).orthonormalized()

func shot_direction() -> Vector3:
	return pivot.global_basis.x.normalized()

func ballistic_target() -> Variant:
	var mouse := cursor_screen if cursor_screen.is_finite() else get_viewport().get_mouse_position()
	var camera: Camera3D = stage.camera
	var ray_origin := camera.project_ray_origin(mouse)
	var ray_direction := camera.project_ray_normal(mouse)
	var query := PhysicsRayQueryParameters3D.create(ray_origin,ray_origin+ray_direction*camera.far,CoreAnatomicalDamage3D.LIVE_HIT_LAYER)
	query.collide_with_areas = true
	query.collide_with_bodies = false
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	# Keep the same screen point and aim through the selected part's depth,
	# rather than grazing its camera-facing skin. World collisions still apply.
	var point: Variant = Plane(Vector3.BACK,stage.player.global_position.z).intersects_ray(ray_origin,ray_direction)
	if not hit.is_empty():
		var hit_area: Area3D = hit.collider
		point = hit.position+ray_direction*(hit_area.global_position-hit.position).dot(ray_direction)
	return point

func ballistic_direction(origin: Vector3) -> Vector3:
	var point: Variant = ballistic_target()
	if point==null: return shot_direction()
	var delta: Vector3 = point-origin
	return delta.normalized() if delta.dot(aim_direction)>.015 else shot_direction()

func align_weapon_to_cursor(anchor: Vector3, drawn := Vector3.ZERO) -> void:
	var point: Variant = ballistic_target()
	if point==null: return
	var local_anchor := pivot.to_local(anchor)
	var world_target: Vector3 = point-(anchor-drawn)
	var offset := muzzle-local_anchor
	var axial := sqrt(maxf(0.0,world_target.length_squared()-offset.y*offset.y-offset.z*offset.z))
	if axial<=offset.x+.015 or world_target.dot(aim_direction)<=.015: return
	# Rotate the entire local muzzle ray about the mount point. Matching a
	# point on that ray preserves the muzzle offset and solves in one pass.
	var before := pivot.global_basis*Vector3(axial,offset.y,offset.z)
	var correction := Basis(Quaternion(before.normalized(),world_target.normalized()))
	pivot.global_basis = (correction*pivot.global_basis).orthonormalized()
	pivot.global_position = anchor-pivot.global_basis*local_anchor
