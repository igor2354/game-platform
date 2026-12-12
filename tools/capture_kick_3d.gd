extends SceneTree

const KICK = preload("res://scripts/core/player_kick_clip_3d.gd")
const MEDIA = preload("res://tools/media_paths.gd")

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var stage := preload("res://scenes/core/polygon_3d.tscn").instantiate()
	stage.load_user_settings = false
	root.add_child(stage)
	await process_frame
	stage.set_process(false)
	var player = stage.player
	var combat = stage.combat
	player.set_process(false)
	player.set_physics_process(false)
	combat.set_process(false)
	combat.set_physics_process(false)
	for enemy in combat.enemies: enemy.hide()
	player.position = Vector3.ZERO
	player.render_offset = Vector3.ZERO
	stage.camera.position = Vector3(.25,1.05,6)
	stage.camera.look_at(Vector3(.25,1.05,0))
	stage.camera.size = 2.65
	for layer in stage.find_children("*","CanvasLayer",true,false): layer.hide()
	combat.gun.tuning.sound_enabled = false
	for armed in [false,true]:
		combat.holstered = not armed
		combat.holster_blend = 0.0 if armed else 1.0
		for direction in [1.0,-1.0]:
			player.visual_mode = "kick"
			stage.props_3d.kick_facing = direction
			player.model.pose_initialized = false
			combat.cursor_screen = stage.camera.unproject_position(Vector3(direction*3,1.1,0))
			for frame in range(KICK.FIRST_FRAME,KICK.LAST_FRAME+1):
				player.visual_phase = KICK.phase_for_frame(frame)
				player.position.x = direction*KICK.recovery_step(player.visual_phase)
				combat._process(1.0/KICK.FPS)
				combat.gun.set_physics_process(false)
				player._process(1.0/KICK.FPS)
				if frame in [KICK.CONTACT_FRAME,47,76]:
					await process_frame
					await RenderingServer.frame_post_draw
					var name := "%s_%s_%d.png" % ["armed" if armed else "holstered","right" if direction>0 else "left",frame]
					var path := MEDIA.path("docs/core/sofia_kick_master_2026-12-12/"+name)
					print("CAPTURE ",path," result ",root.get_texture().get_image().save_png(path))
	stage.queue_free()
	await process_frame
	quit()
