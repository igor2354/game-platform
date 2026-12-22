extends Node3D
signal return_to_menu_requested
signal restart_level_requested
@export var load_user_settings := true
@export var settings_path := CoreMovementSettings.SAVE_PATH
@export var shooting_settings_path := CoreShootingSettings.SAVE_PATH
@export var camera_settings_path := CoreCameraSettings.SAVE_PATH
@export var zombie_settings_path := CoreZombieSettings.SAVE_PATH
@export var ragdoll_settings_path := CoreRagdollSettings.SAVE_PATH
@export var anatomical_settings_path := "user://core_anatomical_damage_3d.cfg"
@export var bullet_time_settings_path := CoreBulletTime3D.SAVE_PATH
@onready var geometry = $Geometry
@onready var player = $Player
@onready var camera: Camera3D = $Camera
var ragdoll_settings: CoreRagdollSettings
var ragdoll_overlay: CoreMovementOverlay
var camera_settings: CoreCameraSettings
var movement_overlay: CoreMovementOverlay
var camera_overlay: CoreMovementOverlay
var hud: Label
var inspection := false
var camera_close_blend := 0.0
var pack
var body_loot := preload("res://scripts/campaign/field_loot_3d.gd").new()
var paused := false
var respawns := 0
var look_target := 1.0
var look_direction := 1.0
var look_velocity := 0.0
var camera_fire_left := 0.0
var combat_framing := 0.0
var retreat_framing := 0.0
var sprint_framing := 0.0
var camera_kick := Vector2.ZERO
var camera_shake := 0.0
var camera_phase := 0.0
var camera_center := Vector3.ZERO
const GAMEPLAY_CAMERA_PITCH := PI * 1.65 / 180.0
var camera_initialized := false
var map_panel: Control
var teleport_map: Control
const CONTROLS = preload("res://scripts/ui/control_bindings.gd")
var control_labels := {}
var map_button: Button
var map_was_paused := false
var game_hud: Control
var developer: Node
var combat: Node3D
var props_3d: Node3D
var fog_of_war: Node3D
var indoor_light_3d: Node3D
var doors_3d: CanvasLayer
var sole_effects_3d: Node3D
var prop_prompt: Label
var bullet_time: CoreBulletTime3D
var bullet_time_actions: CanvasLayer
var anatomical_settings: Resource
var death_menu: CanvasLayer

# Decorative stairs are normally traversed by StairMotion3D. A fallen enemy
# needs real treads, then a continuous walking surface as it stands back up.
const TREADS := 1<<20
const RAMP := 1<<21
var enemy_stairs := {}

func stair_support(at:Vector3) -> int:
	if not "stair_flights" in geometry: return 0
	for i in geometry.stair_flights.size():
		var flight:PackedVector3Array = geometry.stair_flights[i]
		var top := flight[0] if flight[0].y>flight[1].y else flight[1]
		var bottom := flight[1] if top==flight[0] else flight[0]
		var span := bottom-top
		if absf(span.x)<.1: continue
		var t := (at.x-top.x)/span.x
		if t< -3.0/absf(span.x) or t>1.0 or at.y<top.lerp(bottom,maxf(0,t)).y-.12: continue
		if not enemy_stairs.has(i):
			enemy_stairs[i] = true
			var step := span/18.0
			for j in 18:
				var center := top+step*j+Vector3(step.x*.5,-.04,0)
				add_stair_shape(TREADS,center,absf(step.x),0)
			var angle := atan(span.y/span.x)
			add_stair_shape(RAMP,(top+bottom)*.5+Vector3.DOWN.rotated(Vector3.BACK,angle)*.04,span.length(),angle)
		return TREADS
	return 0

func add_stair_shape(layer_id:int,center:Vector3,width:float,angle:float) -> void:
	var stair := StaticBody3D.new()
	stair.collision_layer = layer_id
	stair.collision_mask = 0
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(width,.08,1.3)
	shape.shape = box
	stair.add_child(shape)
	stair.position = center
	stair.rotation.z = angle
	add_child(stair)

func campaign_controls_locked() -> bool:
	return false

func _ready() -> void:
	pack = preload("res://scripts/core/pack_3d.gd").new()
	body_loot.pack = pack
	body_loot.inventory = pack.items
	RenderingServer.set_default_clear_color(Color("1c252d"))
	preload("res://scripts/ui/control_bindings.gd").access(get_tree(),load_user_settings)
	player.geometry = geometry
	var defaults: CoreMovementSettings = player.tuning.duplicate(true)
	if load_user_settings: player.tuning.load_saved(settings_path)
	camera_settings = preload("res://resources/core/camera.tres").duplicate(true)
	var camera_defaults := camera_settings.duplicate(true)
	if load_user_settings: camera_settings.load_saved(camera_settings_path)
	var layer := CanvasLayer.new()
	layer.layer = 30
	add_child(layer)
	hud = Label.new()
	hud.position = Vector2(24,70)
	layer.add_child(hud)
	movement_overlay = CoreMovementOverlay.new()
	movement_overlay.hosted = true
	movement_overlay.groups.erase("Здоровье")
	movement_overlay.groups.append("Среда 3D")
	movement_overlay.groups.append("Инвентарь")
	movement_overlay.groups.append("Аптечки")
	movement_overlay.params = CoreMovementSettings.PARAMS.filter(func(p): return p[6] not in ["Здоровье","Частицы и эффекты"])
	movement_overlay.settings = player.tuning
	movement_overlay.defaults = defaults
	movement_overlay.settings_path = settings_path
	layer.add_child(movement_overlay)
	camera_overlay = CoreMovementOverlay.new()
	camera_overlay.settings = camera_settings
	camera_overlay.defaults = camera_defaults
	camera_overlay.settings_path = camera_settings_path
	camera_overlay.params = CoreCameraSettings.PARAMS
	camera_overlay.hosted = true
	camera_overlay.groups = ["Камера","Визуал","Нуар","Окружение","Пиксельный мир","Сетка уровня","Размер героя","HUD"]
	camera_overlay.heading_text = "КАМЕРА 3D · F5"
	layer.add_child(camera_overlay)
	ragdoll_settings = CoreRagdollSettings.new()
	var ragdoll_defaults := ragdoll_settings.duplicate(true)
	if load_user_settings: ragdoll_settings.load_saved(ragdoll_settings_path)
	ragdoll_overlay = CoreMovementOverlay.new()
	ragdoll_overlay.settings = ragdoll_settings
	ragdoll_overlay.defaults = ragdoll_defaults
	ragdoll_overlay.hosted = true
	ragdoll_overlay.params = CoreRagdollSettings.PARAMS
	ragdoll_overlay.groups = ["Манекен","Взрывы","Бочки","Подвесные грузы","Гранаты","Ударная волна"]
	ragdoll_overlay.profile_keys = []
	ragdoll_overlay.settings_path = ragdoll_settings_path
	ragdoll_overlay.heading_text = "РЭГДОЛЛ 3D · F10"
	layer.add_child(ragdoll_overlay)
	anatomical_settings = preload("res://scripts/core/anatomical_damage_settings_3d.gd").new()
	if load_user_settings: anatomical_settings.load_saved(anatomical_settings_path)
	combat = preload("res://scripts/core/polygon_3d_combat.gd").new()
	add_child(combat)
	bullet_time = CoreBulletTime3D.new()
	add_child(bullet_time)
	bullet_time_actions = preload("res://scripts/core/bullet_time_actions_3d.gd").new()
	add_child(bullet_time_actions)
	combat.gun.impact_resolved.connect(_bullet_time_impact)
	player.grenades = preload("res://scripts/core/grenade_controller_3d.gd").new()
	player.grenades.stage = self
	add_child(player.grenades)
	var noise = preload("res://scripts/core/player_noise_3d.gd").new()
	noise.stage = self
	add_child(noise)
	props_3d = preload("res://scripts/core/world_props_3d.gd").new()
	add_child(props_3d)
	indoor_light_3d = preload("res://scripts/core/indoor_light_3d.gd").new()
	add_child(indoor_light_3d)
	fog_of_war = preload("res://scripts/core/fog_of_war_3d.gd").new()
	add_child(fog_of_war)
	sole_effects_3d = preload("res://scripts/core/sole_effects_3d.gd").new()
	add_child(sole_effects_3d)
	var movement_audio = preload("res://scripts/core/sofia_audio_3d.gd").new()
	movement_audio.name = "SofiaAudio"
	add_child(movement_audio)
	prop_prompt = Label.new()
	prop_prompt.position = Vector2(24,224)
	prop_prompt.hide()
	layer.add_child(prop_prompt)
	build_map(layer)
	CONTROLS.access(get_tree()).changed.connect(_refresh_control_labels)
	_refresh_control_labels()
	developer = preload("res://scripts/core/developer_native_3d.gd").new()
	add_child(developer)
	player.reset()
	var hud_layer := CanvasLayer.new()
	hud_layer.layer = 10
	add_child(hud_layer)
	game_hud = preload("res://scripts/core/game_hud.gd").new()
	game_hud.stage = self
	hud_layer.add_child(game_hud)
	var portrait = preload("res://scripts/core/hero_portrait.gd").new()
	portrait.stage = self
	hud_layer.add_child(portrait)
	game_hud.attach_common.call_deferred(portrait)
	death_menu = preload("res://scripts/ui/pause_menu.gd").new()
	death_menu.handles_keyboard = true
	death_menu.console_input = developer.pause_input
	add_child(death_menu)
	death_menu.resume_requested.connect(resume_game)
	death_menu.restart_requested.connect(_restart_level)
	death_menu.menu_requested.connect(_return_to_menu)
	death_menu.add_debug_menu(_open_teleport_map,func():
		return player.health>0 and not player.model.death_ragdoll.active and not campaign_controls_locked()
	)
	death_menu.add_debug_weapons(preload("res://scripts/campaign/catalog.gd").WEAPONS,
		func(): return combat.gun.weapon_id, combat.loadout.debug_equip, combat.gun.refill_ammunition)
	death_menu.add_resource_refill(developer.refill_resources)
	doors_3d = preload("res://scripts/core/doors_3d.gd").new()
	add_child(doors_3d)
	var visibility_3d=preload("res://scripts/core/blocking_visibility_3d.gd").new()
	add_child(visibility_3d)
	add_child(pack)
	update_camera(1.0)

func _restart_level() -> void:
	resume_game()
	if restart_level_requested.has_connections():
		restart_level_requested.emit()
	else:
		player.reset()
		combat.reset_test_world()
		respawns += 1

func _return_to_menu() -> void:
	resume_game()
	if return_to_menu_requested.has_connections(): return_to_menu_requested.emit()
	else: get_tree().change_scene_to_file("res://scenes/frontend.tscn")

func _input(event: InputEvent) -> void:
	if not is_instance_valid(death_menu) or not death_menu.death_mode: return
	if event.is_action_pressed("core_reset") and not event.is_echo(): _restart_level()
	if event is InputEventKey and event.is_pressed(): get_viewport().set_input_as_handled()

func _unhandled_input(event: InputEvent) -> void:
	if pack.visible: return
	if is_instance_valid(death_menu) and death_menu.death_mode: return
	if map_panel.visible and (event.is_action_pressed("core_map") or event.is_action_pressed("core_pause")):
		close_map()
		get_viewport().set_input_as_handled()
		return
	if map_panel.visible: return
	if event.is_action_pressed("core_bullet_time"):
		if not paused and not campaign_controls_locked() and not game_hud.editing and not developer.developer_mode.enabled:
			bullet_time.begin_manual()
		get_viewport().set_input_as_handled()
		return
	if not event.is_pressed() or event.is_echo(): return
	if is_instance_valid(developer) and developer.handle_key(event):
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("core_fullscreen"):
		preload("res://scripts/ui/display_options.gd").access(get_tree()).toggle_fullscreen()
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("core_map"):
		open_map()
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("core_camera_view"):
		if not paused and not campaign_controls_locked():
			inspection = not inspection
			get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("core_pause"):
		if paused: return
		pause_game()
		get_viewport().set_input_as_handled()
		return
	if not paused and not developer.developer_mode.enabled and not game_hud.editing:
		if event.is_action_pressed("core_kick"):
			props_3d.hold_kick("core_kick")
			props_3d.queue_kick()
			get_viewport().set_input_as_handled()
			return
		if event.is_action_pressed("core_lift",false,true) or event.is_action_pressed("core_grab"):
			props_3d.handle_grab_key(event.is_action_pressed("core_lift",false,true))
			get_viewport().set_input_as_handled()
			return
	if event.is_action_pressed("core_interact"):
		if not doors_3d.nearest().is_empty():
			get_viewport().set_input_as_handled()
			doors_3d.interact()

func _process(dt: float) -> void:
	game_hud.update_interaction()
	map_button.visible = false
	if map_panel.visible and not camera_settings.map_enabled: close_map()
	if player.health <= 0 and not death_menu.screen.visible:
		death_menu.open_death()
	elif player.health > 0 and death_menu.death_mode:
		death_menu.close()
	var focus := get_viewport().gui_get_focus_owner()
	player.set_physics_process(not paused and not (is_instance_valid(game_hud) and game_hud.editing) and not (focus is LineEdit or focus is TextEdit))
	player.update_render_offset()
	if not paused: update_camera(dt)
	var carrying := is_instance_valid(props_3d.grabbed)
	prop_prompt.visible = not paused and player.health>0 and not developer.developer_mode.enabled and not game_hud.editing and (carrying or props_3d.grab_available)
	if carrying:
		prop_prompt.text = "%s — нести · %s — поставить" % [control_labels.move,control_labels.grab] if props_3d.carrying else "%s — двигать · %s — отпустить" % [control_labels.move,control_labels.grab]
	else:
		prop_prompt.text = "%s — взять · %s — поднять ящик" % [control_labels.grab,control_labels.lift]
		if player.tuning.kick_3d_enabled: prop_prompt.text += " · %s — пинок" % control_labels.kick
	hud.text = "ПОЛИГОН 3D · %s · %.2f м/с · Спринт %.1f / %.1f%s\n%s" % [player.mode,absf(player.velocity.x),player.reserve*player.tuning.sprint_duration,player.tuning.sprint_duration," · ПАУЗА" if paused else "",control_labels.help]

func _refresh_control_labels() -> void:
	control_labels.move = "%s / %s" % [CONTROLS.caption("core_left"),CONTROLS.caption("core_right")]
	control_labels.grab = CONTROLS.caption("core_grab")
	control_labels.lift = CONTROLS.caption("core_lift")
	control_labels.kick = CONTROLS.caption("core_kick") if CONTROLS.has_binding("core_kick") else "%s дважды" % control_labels.grab
	if player.tuning.kick_charge_enabled: control_labels.kick += " / удержание"
	control_labels.help = "%s движение · %s присесть/встать · %s подкат · %s ракурс · %s переход · %s старт" % [
		control_labels.move,CONTROLS.caption("core_crouch"),CONTROLS.caption("core_slide") if CONTROLS.has_binding("core_slide") else CONTROLS.caption("core_crouch"),CONTROLS.caption("core_camera_view"),CONTROLS.caption("core_interact"),CONTROLS.caption("core_reset")]
	map_button.text = "Карта уровня · %s" % CONTROLS.caption("core_map")

func _bullet_time_impact(hit: Dictionary, _direction: Vector3, damage: float, target_hit: bool, killed: bool) -> void:
	if not target_hit or damage <= 0.0: return
	# A lethal hit has a meaningful physical reaction; ordinary headshots do not qualify.
	var victim: Object = hit.collider.get_meta("damage_owner") if hit.collider.has_meta("damage_owner") else hit.collider
	if not killed or not victim in combat.enemies: return
	var high_hit: bool = hit.position.y > victim.global_position.y + 1.25
	if bullet_time.request("critical_head" if high_hit else "critical_body", "Смертельное попадание"):
		bullet_time.trigger_hitstop()

func reset_bullet_time() -> void:
	if is_instance_valid(bullet_time): bullet_time.cancel()
	if is_instance_valid(bullet_time_actions): bullet_time_actions.reset()

func framed_x(x: float, zoom: float) -> float:
	if not camera_settings.limit_to_level:
		return x
	var half_width := get_viewport().get_visible_rect().size.x*.5/zoom
	var bounds: Vector2 = Vector2(geometry.bounds.position.x, geometry.bounds.end.x) if "bounds" in geometry else Vector2(-6500,7100)
	var left: float = (bounds.x+half_width)/geometry.U
	var right: float = (bounds.y-half_width)/geometry.U
	return clampf(x,left,right) if left <= right else (left+right)*.5

func camera_framing_zoom() -> float:
	return maxf(.1,camera_settings.zoom)*lerpf(1.0,camera_settings.camera_close_zoom_3d,camera_close_blend)

var vertical_bias := 0.0

func update_camera(dt: float) -> void:
	if not camera_settings.camera_enabled: return
	var snap := not camera_initialized or dt>=1.0
	dt = minf(dt,.05)
	camera_fire_left = 0.0 if snap else maxf(0.0,camera_fire_left-dt)
	var moving: bool = absf(player.velocity.x)>.15
	var view_direction := signf(player.velocity.x) if moving else 0.0
	var sprint_view: bool = moving and player.mode=="sprint"
	var combat_view: bool = is_instance_valid(combat) and player.health>0 and not player.model.death_ragdoll.active and (combat.gun.firing or camera_fire_left>0.0 or combat.gun.aiming)
	var can_retreat: bool = is_instance_valid(combat) and player.health>0 and not player.model.death_ragdoll.active and not combat.holstered and combat.gun.tuning.weapon_enabled and not player.climbing and not player.grenades.busy() and not sprint_view
	var retreat_view: bool = can_retreat and ((moving and player.velocity.x*combat.aim_facing<0.0) or (not moving and retreat_framing>.5))
	if (combat_view or retreat_view) and not sprint_view: view_direction = combat.aim_facing
	if player.climbing and is_instance_valid(combat):
		# Ignore the horizontal snap to the ladder centre.
		view_direction = combat.aim_facing
	var combat_target := 1.0 if combat_view else 0.0
	combat_framing = combat_target if snap else move_toward(combat_framing,combat_target,dt/.15)
	retreat_framing = (1.0 if retreat_view else 0.0) if snap else move_toward(retreat_framing,1.0 if retreat_view else 0.0,dt/.20)
	sprint_framing = (1.0 if sprint_view else 0.0) if snap else move_toward(sprint_framing,1.0 if sprint_view else 0.0,dt/.20)
	if view_direction != 0.0: look_target = view_direction
	if snap:
		look_direction = look_target
		look_velocity = 0
	else:
		var turn_time := maxf(.46,camera_settings.look_turn_duration)
		var gap := look_target-look_direction
		var rate := 6.0/turn_time
		var decay := exp(-rate*dt)
		var impulse := look_velocity-rate*gap
		look_direction = clampf(look_target+(-gap+impulse*dt)*decay,-1,1)
		look_velocity = (look_velocity-rate*impulse*dt)*decay
	var close_target := 1.0 if inspection else 0.0
	camera_close_blend = close_target if snap else lerpf(camera_close_blend,close_target,1-exp(-10*dt))
	if absf(camera_close_blend-close_target)<.001: camera_close_blend = close_target
	var zoom := camera_framing_zoom()
	var follow_position: Vector3 = player.position + player.render_offset
	var following_ragdoll: bool = camera_settings.camera_follow_ragdoll and player.model.death_ragdoll.active
	if following_ragdoll:
		for body in player.model.death_ragdoll.bodies:
			if body.bone_name == "hip":
				follow_position = body.global_position
				break
	var ahead := camera_settings.look_ahead*lerpf(1.0,.55,camera_close_blend)
	var normal_offset := camera_settings.offset_x+ahead
	var screen_width := get_viewport().get_visible_rect().size.x
	var retreat_offset := clampf(ahead,screen_width*.025,screen_width*.05)
	var sprint_offset := maxf(normal_offset,screen_width*.16)
	var horizontal := lerpf(lerpf(normal_offset,retreat_offset,retreat_framing),sprint_offset,sprint_framing)
	var center: Vector3 = follow_position + Vector3(look_direction*horizontal/geometry.U/zoom,-camera_settings.offset_y/geometry.U/zoom,0)
	var vertical_target := 0.0
	if camera_settings.vertical_lead_enabled and not following_ragdoll and player.health>0:
		if player.climbing:
			vertical_target = clampf(player.velocity.y/1.6,-1,1)
		elif combat_view and can_retreat:
			var elevation: float = combat.aim_direction.y
			vertical_target = signf(elevation)*smoothstep(.15,.95,absf(elevation))
	vertical_bias = vertical_target if snap else lerpf(vertical_bias,vertical_target,1-exp(-dt*5))
	center.y += vertical_bias*camera_settings.vertical_lead*get_viewport().get_visible_rect().size.y/geometry.U/zoom
	var precise_framing := maxf(combat_framing,retreat_framing)
	# Reserve the combat sightline even at a map edge (the Village starts
	# very close to one). Ordinary exploration still uses the level bounds.
	center.x = lerpf(framed_x(center.x,zoom),center.x,precise_framing)

	camera_initialized = true
	var view_basis := Basis(Vector3.RIGHT,-GAMEPLAY_CAMERA_PITCH)
	if snap or camera_settings.follow_speed<=0:
		camera_center = center
	else:
		var vertical_gap := center.y-camera_center.y
		var deadband := 0.0 if following_ragdoll else .04
		center.y -= clampf(vertical_gap,-deadband,deadband)
		var weight := 1-exp(-camera_settings.follow_speed*dt)
		camera_center = camera_center.lerp(center,weight)
		# Follow the interpolated avatar directly in combat. A world-space spring
		# would add a different horizontal lag when retreating at the same speed.
		camera_center.x = lerpf(camera_center.x,center.x,1.0-pow(1.0-precise_framing,dt*60.0))
		# The target is already bounded. Clamping the interpolated centre again
		# snaps the camera at the last frame of the retreat/aim transition.
	camera.position = camera_center+view_basis.z*camera_settings.camera_distance_3d
	camera.basis = view_basis
	camera.size = get_viewport().get_visible_rect().size.y/geometry.U/zoom
	if is_instance_valid(bullet_time): camera.size *= 1.0 - bullet_time.camera_zoom * (1.0 - bullet_time.current_scale)
	if is_instance_valid(combat) and not paused:
		if not combat.gun.tuning.recoil_enabled:
			camera_kick = Vector2.ZERO
			camera_shake = 0
		var decay := exp(-combat.gun.tuning.camera_return*dt)
		camera_kick *= decay
		camera_shake *= decay
		camera_phase += dt
		var effect := camera_kick+Vector2(sin(camera_phase*83)*.65,sin(camera_phase*127+1.2))*camera_shake
		if effect.length_squared()>.0001:
			camera.position += Vector3(effect.x,-effect.y,0)/geometry.U

func build_map(layer: CanvasLayer) -> void:
	map_button = Button.new()
	map_button.hide()
	map_button.text = "Карта уровня · M"
	map_button.focus_mode = Control.FOCUS_NONE
	layer.add_child(map_button)
	map_button.position = Vector2(24,64)
	map_button.pressed.connect(open_map)
	map_panel = preload("res://scripts/core/level_map_3d.gd").new()
	map_panel.stage = self
	layer.add_child(map_panel)
	map_panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	map_panel.offset_left = 32
	map_panel.offset_right = -32
	map_panel.offset_top = 85
	map_panel.offset_bottom = -32
	map_panel.close_requested.connect(close_map)

func _open_teleport_map() -> void:
	if not is_instance_valid(teleport_map):
		teleport_map = preload("res://scripts/core/level_map_3d.gd").new()
		teleport_map.stage = self
		teleport_map.teleport_mode = true
		death_menu.add_child(teleport_map)
		teleport_map.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		teleport_map.close_requested.connect(func():
			teleport_map.hide()
			death_menu.debug_box.show()
			death_menu.debug_box.get_child(0).grab_focus()
		)
		teleport_map.point_selected.connect(_teleport_to_map_point)
	death_menu.debug_box.hide()
	teleport_map.zoom = 1.0
	teleport_map.pan = Vector2.ZERO
	teleport_map.dragging = false
	teleport_map.refresh_controls()
	teleport_map.show()

func _teleport_to_map_point(point: Vector2) -> void:
	var bounds: Rect2 = teleport_map.bounds
	var target: Vector3 = geometry.point(point.clamp(bounds.position,bounds.end))
	var top: float = geometry.point(bounds.position).y+1.0
	var bottom: float = geometry.point(bounds.end).y
	var space := get_world_3d().direct_space_state
	var best_distance := INF
	var best := Vector3.ZERO
	var crouch := false
	var low_height: float = maxf(player.radius*2.0,player.value("crouch_height"))
	var step: float = player.radius
	for column in range(ceili(bounds.size.x/geometry.U/step)+1):
		var offset := column*step
		if offset*offset>=best_distance: break
		for direction in ([0] if column==0 else [-1,1]):
			var x: float = target.x+offset*direction
			if x<bounds.position.x/geometry.U or x>bounds.end.x/geometry.U: continue
			var query := PhysicsRayQueryParameters3D.create(Vector3(x,top,0),Vector3(x,bottom,0),1)
			while query.from.y>bottom:
				var hit := space.intersect_ray(query)
				if hit.is_empty(): break
				var feet: Vector3 = hit.position+Vector3.UP*.025
				query.from.y = hit.position.y-.01
				if hit.normal.y<cos(player.floor_max_angle): continue
				if "lethal_rect" in geometry and geometry.lethal_rect.has_point(Vector2(x*geometry.U,760-feet.y*geometry.U)): continue
				var distance := target.distance_squared_to(feet)
				if distance>=best_distance: continue
				var stands: bool = player.clear_at(feet,player.height,1|4|8)
				if not stands and (not player.tuning.crouch_enabled or not player.clear_at(feet,low_height,1|4|8)): continue
				best = feet
				crouch = not stands
				best_distance = distance
	if is_inf(best_distance):
		teleport_map.help.text = "Нет свободного места на игровом пути"
		return
	props_3d.release_grab()
	props_3d.kick_left = 0.0
	player.relocate(best,crouch)
	teleport_map.hide()
	resume_game()
	update_camera(1.0)

func pause_game() -> void:
	props_3d.cancel_grab_key()
	paused = true
	bullet_time.cancel()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	death_menu.open()
	get_tree().paused = true

func resume_game() -> void:
	if death_menu.screen.visible and developer.developer_mode.enabled: developer.developer_mode.set_enabled(false)
	paused = false
	get_tree().paused = false
	death_menu.close()
	developer.developer_prepare()

func open_map() -> void:
	if not camera_settings.map_enabled or map_panel.visible or player.health<=0:
		return
	props_3d.cancel_grab_key()
	map_was_paused = paused
	paused = true
	bullet_time.cancel()
	map_panel.show()

func close_map() -> void:
	if not map_panel.visible:
		return
	map_panel.dragging = false
	map_panel.hide()
	paused = map_was_paused
	if is_instance_valid(developer): developer.developer_prepare()

func weapon_camera_impulse(direction: Vector3,kick: float,shake: float) -> void:
	var d := Vector2(direction.x,-direction.y)
	var impulse := Vector2(d.x*.5,d.y*.5-absf(d.x)*.75)*kick
	camera_kick = (camera_kick+impulse).limit_length(12)
	camera_shake = minf(5,camera_shake+shake)
