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
var paused := false
var respawns := 0
var look_direction := 1.0
var camera_kick := Vector2.ZERO
var camera_shake := 0.0
var camera_phase := 0.0
var camera_effect_offset := Vector3.ZERO
var camera_view_offset := Vector3.ZERO
var camera_pitch := 0.0
var camera_pitch_initialized := false
var map_panel: Control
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

func campaign_controls_locked() -> bool:
	return false

func _ready() -> void:
	RenderingServer.set_default_clear_color(Color("1c252d"))
	if not InputMap.has_action("core_bullet_time"):
		InputMap.add_action("core_bullet_time")
		var bullet_key := InputEventKey.new()
		bullet_key.physical_keycode = KEY_V
		InputMap.action_add_event("core_bullet_time", bullet_key)
	for action in {"core_left":[KEY_A,KEY_LEFT],"core_right":[KEY_D,KEY_RIGHT],"core_up":[KEY_W,KEY_UP],"core_down":[KEY_S,KEY_DOWN],"core_jump":[KEY_SPACE],"core_walk":[KEY_CTRL],"core_sprint":[KEY_SHIFT],"core_crouch":[KEY_C],"core_dash":[KEY_ALT],"core_reset":[KEY_F8],"core_interact":[KEY_E],"core_pause":[KEY_ESCAPE]}:
		if not InputMap.has_action(action): InputMap.add_action(action)
		for key in {"core_left":[KEY_A,KEY_LEFT],"core_right":[KEY_D,KEY_RIGHT],"core_up":[KEY_W,KEY_UP],"core_down":[KEY_S,KEY_DOWN],"core_jump":[KEY_SPACE],"core_walk":[KEY_CTRL],"core_sprint":[KEY_SHIFT],"core_crouch":[KEY_C],"core_dash":[KEY_ALT],"core_reset":[KEY_F8],"core_interact":[KEY_E],"core_pause":[KEY_ESCAPE]}[action]:
			var event := InputEventKey.new()
			event.physical_keycode = key
			if not InputMap.action_has_event(action,event): InputMap.action_add_event(action,event)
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
	prop_prompt = Label.new()
	prop_prompt.position = Vector2(24,224)
	prop_prompt.hide()
	layer.add_child(prop_prompt)
	build_map(layer)
	developer = preload("res://scripts/core/developer_native_3d.gd").new()
	add_child(developer)
	player.reset()
	var hud_layer := CanvasLayer.new()
	hud_layer.layer = 10
	add_child(hud_layer)
	game_hud = preload("res://scripts/core/game_hud.gd").new()
	game_hud.stage = self
	hud_layer.add_child(game_hud)
	death_menu = preload("res://scripts/ui/pause_menu.gd").new()
	death_menu.handles_keyboard = true
	add_child(death_menu)
	death_menu.resume_requested.connect(resume_game)
	death_menu.restart_requested.connect(_restart_level)
	death_menu.menu_requested.connect(_return_to_menu)
	doors_3d = preload("res://scripts/core/doors_3d.gd").new()
	add_child(doors_3d)
	var visibility_3d=preload("res://scripts/core/blocking_visibility_3d.gd").new()
	add_child(visibility_3d)
	update_camera(1.0)

func _restart_level() -> void:
	resume_game()
	if restart_level_requested.has_connections():
		restart_level_requested.emit()
	else:
		combat.reset_test_world()
		player.reset()
		respawns += 1

func _return_to_menu() -> void:
	resume_game()
	if return_to_menu_requested.has_connections(): return_to_menu_requested.emit()
	else: get_tree().change_scene_to_file("res://scenes/frontend.tscn")

func _input(event: InputEvent) -> void:
	if not is_instance_valid(death_menu) or not death_menu.death_mode: return
	if event.is_action_pressed("core_reset") and not event.is_echo(): _restart_level()
	if event is InputEventKey and event.is_pressed(): get_viewport().set_input_as_handled()

func _unhandled_key_input(event: InputEvent) -> void:
	if is_instance_valid(death_menu) and death_menu.death_mode: return
	if map_panel.visible and event.is_pressed() and not event.is_echo() and event.physical_keycode in [KEY_M,KEY_ESCAPE]:
		close_map()
		get_viewport().set_input_as_handled()
		return
	if map_panel.visible: return
	if event.is_action("core_bullet_time") and not event.is_echo():
		if event.is_pressed() and not paused and not (is_instance_valid(developer) and developer.developer_mode.enabled): bullet_time.begin_manual()
		elif not event.is_pressed(): bullet_time.release_manual()
		get_viewport().set_input_as_handled()
		return
	if not event.is_pressed() or event.is_echo(): return
	if is_instance_valid(developer) and developer.handle_key(event):
		get_viewport().set_input_as_handled()
		return
	if event.physical_keycode == KEY_M:
		open_map()
		get_viewport().set_input_as_handled()
		return
	if event.physical_keycode == KEY_TAB: inspection = not inspection
	if event.physical_keycode == KEY_ESCAPE:
		if paused: return
		pause_game()
		get_viewport().set_input_as_handled()
		return
	if event.physical_keycode == KEY_G and not paused and not developer.developer_mode.enabled and not game_hud.editing:
		props_3d.toggle_grab(event.shift_pressed)
		get_viewport().set_input_as_handled()
		return
	if event.physical_keycode == KEY_E:
		if not doors_3d.nearest().is_empty():
			get_viewport().set_input_as_handled()
			doors_3d.interact()

func _process(dt: float) -> void:
	map_button.visible = camera_settings.map_enabled and not map_panel.visible and player.health>0
	if map_panel.visible and not camera_settings.map_enabled: close_map()
	if player.health <= 0 and not death_menu.screen.visible:
		death_menu.open_death()
	elif player.health > 0 and death_menu.death_mode:
		death_menu.close()
	var focus := get_viewport().gui_get_focus_owner()
	player.set_physics_process(not paused and not (is_instance_valid(game_hud) and game_hud.editing) and not (focus is LineEdit or focus is TextEdit))
	player.update_render_offset()
	update_camera(dt)
	var carrying := is_instance_valid(props_3d.grabbed)
	prop_prompt.visible = not paused and player.health>0 and not developer.developer_mode.enabled and not game_hud.editing and (carrying or props_3d.grab_available)
	if carrying:
		prop_prompt.text = "A/D — нести · G — поставить" if props_3d.carrying else "A/D — двигать · G — отпустить"
	else:
		prop_prompt.text = "G — взять предмет · Shift+G — поднять ящик"
	hud.text = "ПОЛИГОН 3D · %s · %.2f м/с · Спринт %.1f / %.1f\nA/D · Ctrl ходьба · Shift спринт · C присед/подкат · Alt дэш · W/S лестница\nSpace прыжок/подъём · F3 движение · F5 камера · F10 рэгдолл · Tab ракурс · E переход · F8 старт%s" % [player.mode,absf(player.velocity.x),player.reserve*player.tuning.sprint_duration,player.tuning.sprint_duration," · ПАУЗА" if paused else ""]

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

func roof_safe_pitch(anchor: Vector3, yaw: float, desired: float) -> float:
	if not camera_settings.camera_roof_adapt_3d or desired <= 0.0:
		return desired
	var space := get_world_3d().direct_space_state
	var head: Vector3 = anchor + Vector3.UP * (.15 if player.model.death_ragdoll.active and camera_settings.camera_follow_ragdoll else player.capsule.height + .12)
	var depth := camera_settings.camera_distance_3d
	var sideways := Vector3(sin(yaw),0,cos(yaw))
	var limit := roof_pitch_at(space,head,sideways,desired,depth)
	if is_zero_approx(limit): return limit
	# Widen the look-ahead with speed so the change starts before a fast entry.
	var ahead := clampf(absf(player.velocity.x)*.7+1.0,2.5,9.0)
	var side: float = signf(player.velocity.x) if absf(player.velocity.x)>.1 else player.facing
	for span in [ahead,-2.5]:
		for fraction in [.25,.5,.75,1.0]:
			var weight := smoothstep(0.0,1.0,fraction)
			if desired*weight>=limit: break
			var probe: Vector3 = head + Vector3.RIGHT*(side*span*fraction)
			var ceiling := roof_pitch_at(space,probe,sideways,desired,depth)
			limit = minf(limit,lerpf(ceiling,desired,weight))
	return limit

func roof_pitch_at(space: PhysicsDirectSpaceState3D, head: Vector3, sideways: Vector3, desired: float, depth: float) -> float:
	var roof := space.intersect_ray(PhysicsRayQueryParameters3D.create(head,head+Vector3.UP*(sin(desired)*depth),1))
	if roof.is_empty() or roof.normal.y > -.4:
		return desired
	var ray := PhysicsRayQueryParameters3D.create(head,head,1)
	ray.to = head + (sideways*cos(desired)+Vector3.UP*sin(desired))*depth
	if space.intersect_ray(ray).is_empty(): return desired
	var low := 0.0
	var high := desired
	for step in 5:
		var angle := (low+high)*.5
		ray.to = head + (sideways*cos(angle)+Vector3.UP*sin(angle))*depth
		if space.intersect_ray(ray).is_empty(): low = angle
		else: high = angle
	return low

func framed_x(x: float, zoom: float) -> float:
	if not camera_settings.limit_to_level:
		return x
	var half_width := get_viewport().get_visible_rect().size.x*.5/zoom
	var bounds: Vector2 = Vector2(geometry.bounds.position.x, geometry.bounds.end.x) if "bounds" in geometry else Vector2(-6500,7100)
	var left: float = (bounds.x+half_width)/geometry.U
	var right: float = (bounds.y-half_width)/geometry.U
	return clampf(x,left,right) if left <= right else (left+right)*.5

func update_camera(dt: float) -> void:
	camera.position -= camera_effect_offset
	camera_effect_offset = Vector3.ZERO
	if not camera_settings.camera_enabled: return
	look_direction = move_toward(look_direction,player.facing,2*dt/maxf(.001,camera_settings.look_turn_duration))
	var zoom := maxf(.1,camera_settings.zoom)
	var follow_position: Vector3 = player.position + player.render_offset
	if camera_settings.camera_follow_ragdoll and player.model.death_ragdoll.active:
		for body in player.model.death_ragdoll.bodies:
			if body.bone_name == "hip":
				follow_position = body.global_position
				break
	var center: Vector3 = follow_position + Vector3((camera_settings.offset_x+look_direction*camera_settings.look_ahead)/geometry.U/zoom,-camera_settings.offset_y/geometry.U/zoom,0)
	center.y -= player.model.landing_compression*.18
	center.x = framed_x(center.x,zoom)
	var yaw := deg_to_rad(camera_settings.camera_yaw_3d if inspection else 0.0)
	var limit := roof_safe_pitch(follow_position,yaw,deg_to_rad(camera_settings.camera_pitch_3d))
	if not camera_pitch_initialized or not camera_settings.camera_roof_adapt_3d:
		camera_pitch = limit
		camera_pitch_initialized = true
	else:
		var max_step := deg_to_rad(42.0 if limit<camera_pitch else 30.0)*dt
		camera_pitch = move_toward(camera_pitch,limit,max_step)
	var offset := Vector3(sin(yaw)*cos(camera_pitch),sin(camera_pitch),cos(yaw)*cos(camera_pitch))*camera_settings.camera_distance_3d
	var previous_center := camera.position-camera_view_offset
	var rendered_center := previous_center.lerp(center,1-exp(-camera_settings.follow_speed*dt)) if camera_settings.follow_speed>0 else center
	rendered_center.x = framed_x(rendered_center.x,zoom)
	camera_view_offset = offset
	camera.position = rendered_center+offset
	camera.look_at(rendered_center)
	camera.size = get_viewport().get_visible_rect().size.y/geometry.U/maxf(.1,camera_settings.zoom)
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
		camera_effect_offset = Vector3(effect.x,-effect.y,0)/geometry.U
		camera.position += camera_effect_offset

func build_map(layer: CanvasLayer) -> void:
	map_button = Button.new()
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

func pause_game() -> void:
	paused = true
	bullet_time.cancel()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	death_menu.open()
	get_tree().paused = true

func resume_game() -> void:
	paused = false
	get_tree().paused = false
	death_menu.close()
	developer.developer_prepare()

func open_map() -> void:
	if not camera_settings.map_enabled or map_panel.visible or player.health<=0:
		return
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
