extends SceneTree

var failures := 0
var head_hits := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, prompt: String) -> void:
	print(("PASS " if ok else "FAIL ")+prompt)
	if not ok: failures += 1

func frames(count: int) -> void:
	for frame in count:
		await physics_frame
		await process_frame

func button(index: MouseButton, pressed: bool) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = index
	event.pressed = pressed
	Input.parse_input_event(event)

func run() -> void:
	var stage := preload("res://scenes/core/polygon_3d.tscn").instantiate()
	stage.load_user_settings = false
	stage.set_meta("ubertest_virtual_input",true)
	root.add_child(stage)
	var combat = stage.combat
	var victim = combat.enemies[0]
	victim.test_frozen = true
	var head: Dictionary = victim.damage_system.live_hitboxes.filter(func(zone): return zone.part=="head")[0]
	combat.gun.impact_resolved.connect(func(hit,_direction,_damage,_target,_killed):
		if not hit.get("exit",false) and hit.collider==head.area: head_hits += 1
	)
	for spec in [[false,false,1.0],[true,true,1.0],[true,true,-1.0]]:
		combat.configure_loadout("stg44")
		var gun = combat.gun
		gun.tuning.sound_enabled = false
		gun.tuning.recoil_enabled = false
		gun.tuning.movement_spread_enabled = false
		gun.tuning.spread_3d_enabled = spec[1]
		gun.tuning.spread_depth_enabled = spec[1]
		gun.tuning.ads_spread = .12 if spec[1] else 0.0
		gun.tuning.ads_spread_per_shot = 0.0
		stage.inspection = spec[0]
		stage.player.position = Vector3(32 if spec[2]>0 else 36.5,.015,0)
		stage.player.velocity = Vector3.ZERO
		victim.reset()
		victim.position = stage.player.position+Vector3.RIGHT*(spec[2]*(4.5 if spec[2]>0 else 3.7))
		victim.facing = -spec[2]
		stage.update_camera(1.0)
		button(MOUSE_BUTTON_RIGHT,true)
		for frame in 25:
			combat.cursor_screen = stage.camera.unproject_position(head.area.global_position)
			await frames(1)
		var previous := head_hits
		var shots: int = gun.shots_fired
		check(root.get_visible_rect().has_point(combat.cursor_screen),"head cursor is inside the viewport")
		button(MOUSE_BUTTON_LEFT,true)
		await frames(2)
		button(MOUSE_BUTTON_LEFT,false)
		await frames(22)
		button(MOUSE_BUTTON_RIGHT,false)
		check(gun.shots_fired>shots and head_hits>previous,"STG head impact through cursor, zoom=%s, depth=%s, side=%s" % spec)
		await frames(3)
	# Keep the head under the cursor, but block the muzzle-to-head path.
	var block := Rect2(34*stage.geometry.U,760-3*stage.geometry.U,.3*stage.geometry.U,3*stage.geometry.U)
	stage.geometry.box(block,3.0,Color.GRAY)
	victim.reset()
	victim.position = Vector3(32.8,.015,0)
	button(MOUSE_BUTTON_RIGHT,true)
	await frames(8)
	combat.cursor_screen = stage.camera.unproject_position(head.area.global_position)
	await frames(5)
	var previous := head_hits
	var shots: int = combat.gun.shots_fired
	button(MOUSE_BUTTON_LEFT,true)
	await frames(2)
	button(MOUSE_BUTTON_LEFT,false)
	await frames(22)
	button(MOUSE_BUTTON_RIGHT,false)
	check(combat.gun.shots_fired>shots and head_hits==previous,"wall blocks a shot even with the head under the cursor")
	quit(int(failures>0))
