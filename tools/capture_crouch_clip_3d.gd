extends SceneTree

const MEDIA = preload("res://tools/media_paths.gd")
var stage
var player

func _initialize() -> void:
	run.call_deferred()

func frames(count: int) -> void:
	for i in count:
		await physics_frame
		await process_frame

func capture(label: String) -> void:
	await RenderingServer.frame_post_draw
	var path := MEDIA.path("docs/core/sofia_crouch_2026-12-12/"+label+".png")
	print("CAPTURE ",path," ",root.get_texture().get_image().save_png(path))

func run() -> void:
	stage = load("res://scenes/core/polygon_3d.tscn").instantiate()
	stage.load_user_settings = false
	stage.set_meta("ubertest_virtual_input",true)
	root.add_child(stage)
	await frames(20)
	stage.set_process(false)
	player = stage.player
	player.invulnerable = true
	player.relocate(Vector3(-3,.015,0),false)
	for enemy in stage.combat.enemies:
		enemy.hide()
		enemy.set_physics_process(false)
	for layer in stage.find_children("*","CanvasLayer",true,false): layer.hide()
	stage.camera.position = Vector3(-3,1.0,6)
	stage.camera.look_at(Vector3(-3,1.0,0))
	stage.camera.size = 2.35
	stage.combat.cursor_active = true
	stage.combat.cursor_screen = stage.camera.unproject_position(Vector3(1,1.35,0))
	stage.combat.gun.tuning.sound_enabled = false
	stage.combat.holstered = true
	await frames(30)
	await capture("game_standing")
	Input.action_press("core_crouch")
	await frames(2)
	Input.action_release("core_crouch")
	await frames(20)
	await capture("game_entry")
	await frames(20)
	await capture("game_hold")
	await frames(20)
	await capture("game_sway")
	Input.action_press("core_crouch")
	await frames(2)
	Input.action_release("core_crouch")
	await frames(15)
	await capture("game_exit")
	await frames(30)
	await capture("game_standing_again")
	stage.combat.holstered = false
	stage.combat.configure_loadout("stg44")
	await frames(30)
	Input.action_press("core_crouch")
	await frames(2)
	Input.action_release("core_crouch")
	await frames(40)
	await capture("game_armed")
	stage.queue_free()
	await process_frame
	quit()
