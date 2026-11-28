extends SceneTree

const POLYGON := preload("res://scenes/core/polygon_3d.tscn")
var failures := 0

func _initialize() -> void:
	call_deferred("run")

func check(condition: bool,message: String) -> void:
	print(("PASS " if condition else "FAIL ")+message)
	if not condition: failures += 1

func run() -> void:
	var stage := POLYGON.instantiate()
	stage.load_user_settings = false
	var directory := "user://native_%d" % OS.get_process_id()
	DirAccess.make_dir_recursive_absolute(directory)
	for key in ["settings","shooting_settings","camera_settings","zombie_settings","ragdoll_settings","bullet_time_settings","anatomical_settings"]:
		stage.set(key+"_path",directory.path_join(key+".cfg"))
	root.add_child(stage)
	for i in 12: await physics_frame
	var lamp: StaticBody3D = stage.indoor_light_3d.lamp
	var lit: Vector2 = stage.indoor_light_3d.vision_factors(lamp.global_position)
	lamp.take_projectile_hit(lamp.hp+1,lamp.global_position,Vector3.LEFT)
	check(stage.indoor_light_3d.vision_factors(lamp.global_position).x<lit.x and not lamp.light.visible,"destroying a lamp reduces detection range")
	var mud: Vector3 = stage.geometry.point(Vector2(-1140,759.9))
	stage.sole_effects_3d.contact(mud,false,false)
	check(stage.sole_effects_3d.effects.size()==1,"mud leaves a surface mark")
	var enemy: Node3D = stage.combat.enemies[0]
	check(not enemy.visible,"fog hides a target outside the visible area")
	stage.camera_settings.fog_enabled = false
	stage.fog_of_war.apply_settings()
	check(enemy.visible,"disabling fog reveals targets again")
	stage.open_map()
	check(stage.map_panel.visible and stage.paused and stage.map_panel.shapes.size()>10,"M map shows blocking geometry and pauses gameplay")
	stage.close_map()
	check(not stage.map_panel.visible and not stage.paused,"closing map restores gameplay")
	var file := directory.path_join("profiles.json")
	stage.bullet_time.profiles.qte.scale = .41
	stage.anatomical_settings.penetration_enabled = false
	check(stage.developer.export_settings_file(file),"F2 exports the seven profiles")
	stage.bullet_time.profiles.qte.scale = .6
	stage.anatomical_settings.penetration_enabled = true
	check(stage.developer.import_settings_file(file) and is_equal_approx(stage.bullet_time.profiles.qte.scale,.41) and not stage.anatomical_settings.penetration_enabled,"F2 restores nested Bullet Time and anatomy settings")
	check(FileAccess.file_exists(stage.bullet_time_settings_path) and FileAccess.file_exists(stage.anatomical_settings_path),"F2 saves both imported CFG profiles")
	stage.player.set_current_health(5)
	stage.bullet_time_actions.resolve_strike(enemy,15.0)
	check(stage.bullet_time.active_kind=="qte" and stage.player.health==5,"a lethal close attack opens the QTE window")
	var event := InputEventKey.new()
	event.physical_keycode = KEY_Q
	event.pressed = true
	Input.parse_input_event(event)
	for i in 4: await physics_frame
	check(stage.player.health==5 and not stage.bullet_time_actions.hint.visible,"Q consumes the active QTE and prevents the hit")
	enemy.set_test_frozen(true)
	enemy.position = stage.player.position+Vector3(.88,0,0)
	enemy.stun_left = 2.0
	for i in 4: await physics_frame
	var finish := InputEventKey.new()
	finish.physical_keycode = KEY_F
	finish.pressed = true
	Input.parse_input_event(finish)
	for i in 4: await physics_frame
	check(stage.bullet_time_actions.finishing(),"F starts the wind-up against a stunned nearby zombie")
	for i in 90: await physics_frame
	check(enemy.health<=0 and not stage.bullet_time_actions.finishing(),"the finisher resolves the hit after the wind-up")
	quit(0 if failures==0 else 1)
