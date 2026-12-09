extends SceneTree

const POSE = preload("res://scripts/core/magazine_inspection_3d.gd")
var failures := 0
var reveals := 0

func _initialize() -> void: run.call_deferred()

func check(ok: bool, label: String) -> void:
	print(("PASS " if ok else "FAIL ")+label)
	if not ok: failures += 1

func frames(n: int) -> void:
	for i in n:
		await physics_frame
		await process_frame

func reload_key(pressed: bool) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = KEY_R
	event.pressed = pressed
	root.push_input(event,true)

func hold_to_inspect(stage: Node3D) -> void:
	reload_key(true)
	stage.game_hud.reload_pressed_at = Time.get_ticks_msec()-stage.game_hud.INSPECT_MS-1
	await frames(2)
	reload_key(false)

func run() -> void:
	var stage := preload("res://scenes/core/polygon_3d.tscn").instantiate()
	stage.load_user_settings = false
	stage.set_meta("ubertest_virtual_input",true)
	root.add_child(stage)
	var combat = stage.combat
	var gun = combat.gun
	var player = stage.player
	player.relocate(Vector3(-3,.016,0),false)
	combat.magazine_checked.connect(func(_id,_rounds): reveals += 1)
	await frames(12)
	var render_path := OS.get_cmdline_user_args()
	if not render_path.is_empty() and DisplayServer.get_name()!="headless":
		stage.set_process(false)
		var target := Vector3(-3.0,1.08,0)
		stage.camera.position = target+Vector3(0,0,6)
		stage.camera.look_at(target)
		stage.camera.size = 2.45
	for id in POSE.PROFILES:
		for side in [1.0,-1.0]:
			combat.configure_loadout(id)
			gun.magazine = 3 if side>0 else 0
			var rounds: int = gun.magazine
			var reserve: int = gun.reserve
			var cues: int = gun.audio.inspection_cue_played
			var observed := reveals
			for i in 28:
				combat.cursor_screen = stage.camera.unproject_position(player.global_position+Vector3(side*3,1.3,0))
				await frames(1)
			await hold_to_inspect(stage)
			check(combat.inspection.active() and reveals==observed and gun.reload_left<=0.0,"%s side %s starts inspection before revealing ammo" % [id,side])
			if not combat.inspection.active(): continue
			var maximum_offset := 0.0
			var max_right_gap := 0.0
			var max_left_gap := 0.0
			var saved := false
			for i in 105:
				if not combat.inspection.active(): break
				combat.cursor_screen = stage.camera.unproject_position(player.global_position+Vector3(side*3,1.3,0))
				await frames(1)
				if not combat.inspection.active(): break
				var phase: float = combat.inspection.elapsed/combat.inspection.duration
				maximum_offset = maxf(maximum_offset,combat.inspection.visual_offset().length())
				if player.model.grasp_points.size()==2 and phase>.18 and phase<.87:
					var rig: Skeleton3D = player.model.rig
					max_right_gap = maxf(max_right_gap,rig.to_global(player.model._joint("r_hand_anchor")).distance_to(player.model.grasp_points[0]))
					max_left_gap = maxf(max_left_gap,rig.to_global(player.model._joint("l_hand_anchor")).distance_to(player.model.grasp_points[1]))
				if not saved and phase>=.50 and not render_path.is_empty() and DisplayServer.get_name()!="headless":
					saved = true
					await RenderingServer.frame_post_draw
					var image := root.get_texture().get_image()
					image.resize(1280,720,Image.INTERPOLATE_LANCZOS)
					image.save_png(render_path[0].path_join("%s_%s.png" % [id,"right" if side>0.0 else "left"]))
			check(not combat.inspection.active() and maximum_offset>.065,"%s side %s moves its magazine and returns to idle" % [id,side])
			check(max_right_gap<.023 and max_left_gap<.035,"%s side %s hands stay on the contacts (%.3f / %.3f m)" % [id,side,max_right_gap,max_left_gap])
			check(reveals==observed+1 and gun.audio.inspection_cue_played==cues+3,"%s side %s reveals once and plays three cues" % [id,side])
			check(gun.magazine==rounds and gun.reserve==reserve and gun.reload_left<=0.0,"%s side %s ammunition is unchanged" % [id,side])
	combat.configure_loadout("stg44")
	await hold_to_inspect(stage)
	await frames(7)
	var frozen: float = combat.inspection.elapsed
	stage.pause_game()
	await frames(8)
	check(combat.inspection.active() and is_equal_approx(combat.inspection.elapsed,frozen),"pause freezes the inspection")
	stage.resume_game()
	await frames(2)
	var fire := InputEventMouseButton.new()
	fire.button_index = MOUSE_BUTTON_LEFT
	fire.pressed = true
	var before: int = gun.shots_fired
	Input.parse_input_event(fire)
	await frames(9)
	fire.pressed = false
	Input.parse_input_event(fire)
	check(not combat.inspection.active() and gun.shots_fired>before,"fire interrupts inspection and uses the weapon")
	await frames(5)
	await hold_to_inspect(stage)
	combat.loadout.switch_slot(2)
	check(not combat.inspection.active() and gun.weapon_id=="m1911","slot switch cancels inspection")
	await frames(4)
	gun.magazine = 3
	reload_key(true)
	reload_key(false)
	check(gun.reload_left>0.0 and not combat.inspection.active(),"quick press still reloads")
	gun.cancel_reload()
	gun.tuning.sound_enabled = false
	var cue_count: int = gun.audio.inspection_cue_played
	check(combat.begin_inspection(),"silent profile still starts inspection")
	await frames(32)
	check(gun.audio.inspection_cue_played==cue_count and not gun.audio.inspect_audio.playing,"inspection follows the weapon sound toggle")
	var aim := InputEventMouseButton.new()
	aim.button_index = MOUSE_BUTTON_RIGHT
	aim.pressed = true
	Input.parse_input_event(aim)
	await frames(4)
	check(not combat.inspection.active() and gun.aiming,"a new aim input cancels inspection")
	await hold_to_inspect(stage)
	check(combat.inspection.active() and not gun.aiming,"holding check lowers an already aimed weapon")
	aim.pressed = false
	Input.parse_input_event(aim)
	for id in POSE.PROFILES:
		combat.configure_loadout(id)
		player.relocate(Vector3(-3.2,.018,0),false)
		combat.cursor_screen = stage.camera.unproject_position(Vector3(0,1.3,0))
		await frames(9)
		Input.action_press("core_right")
		await frames(20)
		var from_x: float = player.position.x
		var observed := reveals
		await hold_to_inspect(stage)
		await frames(47)
		check(player.position.x>from_x+.5 and reveals==observed+1,"%s checks the magazine during ordinary movement" % id)
		Input.action_release("core_right")
		combat.cancel_inspection()
	player.relocate(Vector3(-3.5,.018,0),false)
	await frames(8)
	await hold_to_inspect(stage)
	check(combat.inspection.active(),"inspection starts before sprint")
	Input.action_press("core_right")
	Input.action_press("core_sprint")
	await frames(8)
	check(player.sprinting and not combat.inspection.active(),"starting sprint cancels an active inspection")
	await frames(30)
	var before_sprint := reveals
	await hold_to_inspect(stage)
	await frames(12)
	check(player.sprinting and not combat.inspection.active() and reveals==before_sprint,"sprint refuses a new inspection")
	Input.action_release("core_sprint")
	Input.action_release("core_right")
	stage.queue_free()
	await frames(2)
	for id in ["hub","village"]:
		var campaign: Node3D = load("res://scenes/campaign/%s_3d.tscn" % id).instantiate()
		campaign.load_user_settings = false
		root.add_child(campaign)
		await frames(24)
		await hold_to_inspect(campaign)
		check(campaign.combat.inspection.active(),"%s uses the shared inspection from its normal controls" % id)
		campaign.queue_free()
		await frames(2)
	quit(int(failures>0))
