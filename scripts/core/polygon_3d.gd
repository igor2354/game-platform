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
var map_panel: PanelContainer
var game_hud: Control
var developer: Node
var combat: Node3D
var bullet_time: CoreBulletTime3D
var anatomical_settings: Resource
var death_menu: CanvasLayer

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
	combat.gun.impact_resolved.connect(_bullet_time_impact)
	player.grenades = preload("res://scripts/core/grenade_controller_3d.gd").new()
	player.grenades.stage = self
	add_child(player.grenades)
	var noise = preload("res://scripts/core/player_noise_3d.gd").new()
	noise.stage = self
	add_child(noise)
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
	add_child(death_menu)
	death_menu.restart_requested.connect(_restart_level)
	death_menu.menu_requested.connect(_return_to_menu)
	var visibility_3d=preload("res://scripts/core/blocking_visibility_3d.gd").new()
	add_child(visibility_3d)
	update_camera(1.0)

func _restart_level() -> void:
	death_menu.close()
	if restart_level_requested.has_connections():
		restart_level_requested.emit()
	else:
		combat.reset_test_world()
		player.reset()
		respawns += 1

func _return_to_menu() -> void:
	death_menu.close()
	if return_to_menu_requested.has_connections(): return_to_menu_requested.emit()
	else: get_tree().change_scene_to_file("res://scenes/frontend.tscn")

func _input(event: InputEvent) -> void:
	if not is_instance_valid(death_menu) or not death_menu.death_mode: return
	if event.is_action_pressed("core_reset") and not event.is_echo(): _restart_level()
	if event is InputEventKey and event.is_pressed(): get_viewport().set_input_as_handled()

func _unhandled_key_input(event: InputEvent) -> void:
	if is_instance_valid(death_menu) and death_menu.death_mode: return
	if event.is_action("core_bullet_time") and not event.is_echo():
		if event.is_pressed() and not paused and not (is_instance_valid(developer) and developer.developer_mode.enabled): bullet_time.begin_manual()
		elif not event.is_pressed(): bullet_time.release_manual()
		get_viewport().set_input_as_handled()
		return
	if not event.is_pressed() or event.is_echo(): return
	if is_instance_valid(developer) and developer.handle_key(event):
		get_viewport().set_input_as_handled()
		return
	if event.physical_keycode == KEY_M and camera_settings.map_enabled: map_panel.visible = not map_panel.visible
	if event.physical_keycode == KEY_TAB: inspection = not inspection
	if event.physical_keycode == KEY_ESCAPE:
		paused = not paused
		if paused: bullet_time.cancel()
		player.set_physics_process(not paused)
	if event.physical_keycode == KEY_E:
		var pairs := [[-80.0,-6320.0],[400.0,5720.0],[-6320.0,-80.0],[5720.0,400.0]]
		for pair in pairs:
			if absf(player.position.x-pair[0]/geometry.U)<.9:
				player.position = geometry.point(Vector2(pair[1],760))+Vector3.UP*.015
				player.velocity = Vector3.ZERO
				break

func _process(dt: float) -> void:
	if player.health <= 0 and not death_menu.screen.visible:
		death_menu.open_death()
	elif player.health > 0 and death_menu.death_mode:
		death_menu.close()
	var focus := get_viewport().gui_get_focus_owner()
	player.set_physics_process(not paused and not (is_instance_valid(game_hud) and game_hud.editing) and not (focus is LineEdit or focus is TextEdit))
	player.update_render_offset()
	update_camera(dt)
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
	if camera_settings.limit_to_level:
		var half_width: float = get_viewport().get_visible_rect().size.x*.5/geometry.U/zoom
		var left: float = -6500/geometry.U+half_width
		var right: float = 7100/geometry.U-half_width
		center.x = clampf(center.x,left,right) if left<=right else 300.0/geometry.U
	var yaw=deg_to_rad(camera_settings.camera_yaw_3d if inspection else 0.0)
	var pitch=deg_to_rad(camera_settings.camera_pitch_3d)
	var offset: Vector3=Vector3(sin(yaw)*cos(pitch),sin(pitch),cos(yaw)*cos(pitch))*camera_settings.camera_distance_3d
	var target := center+offset
	camera.position = camera.position.lerp(target,1-exp(-camera_settings.follow_speed*dt)) if camera_settings.follow_speed>0 else target
	if camera_settings.limit_to_level:
		var half_width: float = get_viewport().get_visible_rect().size.x*.5/geometry.U/zoom
		var left: float = -6500/geometry.U+half_width
		var right: float = 7100/geometry.U-half_width
		camera.position.x = (clampf(camera.position.x-offset.x,left,right) if left<=right else 300.0/geometry.U)+offset.x
	camera.look_at(camera.position-offset)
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
	map_panel = PanelContainer.new()
	map_panel.position = Vector2(80,200)
	var column := VBoxContainer.new()
	map_panel.add_child(column)
	var title := Label.new()
	title.text = "ПОЛИГОН · участки слева направо · M закрыть"
	column.add_child(title)
	var source = preload("res://scripts/core/level.gd").new()
	var entries: Array = source.map_landmarks()
	entries.sort_custom(func(a,b): return a.position.x<b.position.x)
	for entry in entries:
		var label := Label.new()
		label.text = "%s · %s · %.1f м" % [entry.id,entry.label,entry.position.x/geometry.U]
		column.add_child(label)
	source.free()
	layer.add_child(map_panel)
	map_panel.hide()


func weapon_camera_impulse(direction: Vector3,kick: float,shake: float) -> void:
	var d := Vector2(direction.x,-direction.y)
	var impulse := Vector2(d.x*.5,d.y*.5-absf(d.x)*.75)*kick
	camera_kick = (camera_kick+impulse).limit_length(12)
	camera_shake = minf(5,camera_shake+shake)
