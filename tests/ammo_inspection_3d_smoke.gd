extends SceneTree

var failures := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, label: String) -> void:
	print("PASS " if ok else "FAIL ", label)
	if not ok: failures += 1

func reload_key(pressed: bool) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = KEY_R
	event.pressed = pressed
	root.push_input(event, true)

func inspect() -> void:
	reload_key(true)
	var hud = get_first_node_in_group("runtime_game_hud")
	if hud.reload_pressed_at>=0:
		hud.reload_pressed_at = Time.get_ticks_msec()-hud.INSPECT_MS-1
	await process_frame
	reload_key(false)
	await process_frame
	var combat = hud.stage.combat
	for frame in 100:
		if not combat.inspection.active(): break
		await process_frame

func shoot(gun, origin: Vector3, count: int, interval_ticks: int) -> void:
	for i in count:
		gun.cooldown = 0.0
		gun.fire(origin,Vector3.UP)
		for frame in interval_ticks: await physics_frame
		await process_frame

func run() -> void:
	var stage = load("res://scenes/core/polygon_3d.tscn").instantiate()
	stage.load_user_settings = false
	root.add_child(stage)
	await process_frame
	var player = stage.player
	var gun = stage.combat.gun
	gun.tuning.sound_enabled = false
	var hud = stage.game_hud
	player.position = Vector3(-4, .02, 0)
	for i in 12: await physics_frame
	Input.action_press("core_right")
	Input.action_press("core_sprint")
	for i in 60:
		await physics_frame
		if player.sprinting and absf(player.ground_speed)>=player.value("sprint_speed")*.88: break
	check(player.sprinting and absf(player.ground_speed)>=player.value("sprint_speed")*.88, "stock sprint reaches slide threshold without injected speed (%s, %.2f m/s at %s)" % [player.mode, player.ground_speed, player.position])
	Input.action_press("core_crouch")
	for i in 4: await physics_frame
	check(player.slide_left>0 and player.visual_mode=="slide", "Shift+C enters slide with stock settings")
	for action in ["core_right","core_sprint","core_crouch"]: Input.action_release(action)
	for i in 75: await physics_frame

	stage.combat.equip("stg44")
	gun.magazine = 10
	gun.reserve = 24
	await process_frame
	hud._process(.01)
	check(hud.blocks.ammo.visible and not hud.cartridges.visible and hud.texts.ammo.text=="Запас 24", "reserve visible without magazine")
	await inspect()
	var strip = hud.cartridges
	check(strip.visible and strip.remembered and strip.rounds==10 and hud.texts.ammo.text=="Запас 24" and gun.reload_left==0, "holding R reveals ten icons and the reserve without a second magazine count")
	hud.display_options.hud_ammo_icons = false
	hud._process(0.0)
	check(not strip.visible and hud.texts.ammo.visible, "runtime icon toggle leaves total visible")
	hud.display_options.hud_ammo_icons = true
	hud.display_options.hud_ammo_total = false
	hud._process(0.0)
	check(strip.visible and not hud.texts.ammo.visible, "runtime total toggle leaves icons visible")
	hud.display_options.hud_ammo_total = true
	hud.display_options.hud_ammo_seconds = 5.5
	await inspect()
	var elapsed_after_glance: float = stage.combat.inspection.duration*(1.0-stage.combat.inspection.GLANCE)
	check(strip.details_left >= 5.5-elapsed_after_glance-.09, "inspection uses the configured duration")
	strip.details_left = .005
	hud._process(.01)
	check(strip.visible and hud.texts.ammo.visible and hud.texts.ammo.text=="Запас 24", "reserve remains after inspection")
	for i in 2:
		gun.cooldown = 0.0
		gun.fire(player.global_position + Vector3.UP, Vector3.UP)
	hud._process(.01)
	check(strip.rounds==8 and strip.ejected.size()==2, "fired slots begin to fade")
	hud._process(.25)
	check(strip.ejected.is_empty(), "fired slots clear after animation")
	reload_key(true)
	reload_key(false)
	await process_frame
	check(gun.reload_left>0 and not strip.remembered, "a short tap reloads and clears old magazine memory")

	stage.combat.equip("m1911")
	await process_frame
	await inspect()
	while gun.magazine>1:
		gun.magazine -= 1
		hud._process(.08)
	check(strip.remembered and strip.rounds==1, "pistol counter remembers until the final round")
	gun.magazine = 0
	hud._process(.25)
	hud._process(.25)
	check(not strip.remembered and not strip.visible, "empty magazine clears the icons")

	stage.combat.equip("stg44")
	gun.tuning.magazine_capacity = 30
	gun.tuning.rounds_per_minute = 1000
	gun.magazine = 30
	var origin: Vector3 = player.global_position+Vector3.UP
	await process_frame
	await inspect()
	gun.tuning.fire_mode = CoreShootingSettings.FireMode.SINGLE
	await shoot(gun,origin,12,12)
	gun.tuning.fire_mode = CoreShootingSettings.FireMode.AUTO
	await shoot(gun,origin,17,12)
	check(strip.remembered and strip.memory_fade_left==0 and gun.magazine==1, "deliberate shots count to the last round across both selector modes")
	for mode in [CoreShootingSettings.FireMode.SINGLE,CoreShootingSettings.FireMode.AUTO]:
		gun.tuning.fire_mode = mode
		gun.magazine = 30
		await process_frame
		await inspect()
		await shoot(gun,origin,2,4)
		check(strip.memory_fade_left==0,"a single short interval keeps memory")
		await shoot(gun,origin,2,4)
		check(strip.memory_fade_left>0,"real cadence hides the icons in fire mode %s" % mode)

	gun.tuning.magazine_capacity = 100
	gun.tuning.rounds_per_minute = 1000
	gun.magazine = 100
	await process_frame
	await inspect()
	await shoot(gun,origin,9,4)
	check(strip.memory_fade_left>0.0 and gun.magazine>80, "rapid fire from large magazine starts fading early")
	var fade_at_release: float = strip.memory_fade_left
	hud._process(.25)
	check(strip.visible and strip.memory_fade_left<fade_at_release, "remaining icons keep fading without more shots")
	hud._process(1.0)
	check(not strip.remembered and not strip.visible, "remaining icons disappear with the magazine count unchanged")
	await inspect()
	check(strip.remembered and strip.rounds==gun.magazine, "holding R restores an accurate count")
	stage.combat.equip("m1911")
	hud._process(.01)
	check(not strip.remembered and strip.details_left==0, "slot change clears icons and numeric readout")
	var profile := CoreCameraSettings.new()
	profile.hud_ammo_memory_rounds = 15
	strip.inspect("stg44",100,2.8)
	for i in 16: strip.record_shot("stg44",100,i*Engine.physics_ticks_per_second,profile)
	check(strip.memory_fade_left>0,"oversized magazine can exhaust counting budget even at 60 RPM")
	profile.hud_ammo_memory_enabled = false
	strip.inspect("stg44",100,2.8)
	for i in 20: strip.record_shot("stg44",100,i,profile)
	check(strip.memory_fade_left==0,"developer switch disables memory loss")
	stage.queue_free()
	await process_frame
	print("AMMO_INSPECTION_3D failures=",failures)
	quit(int(failures>0))
