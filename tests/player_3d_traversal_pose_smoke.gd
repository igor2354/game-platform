extends SceneTree

var failures := 0

func _initialize() -> void:
	run.call_deferred()

func check(condition: bool, label: String) -> void:
	print("PASS " if condition else "FAIL ", label)
	if not condition: failures += 1

func run() -> void:
	var hub = load("res://scenes/campaign/hub_3d.tscn").instantiate()
	hub.load_user_settings = false
	root.add_child(hub)
	var player = hub.player
	var flight: PackedVector3Array = hub.geometry.stair_flights[0]
	player.position = flight[0] + Vector3.UP * .02
	for i in 12: await physics_frame
	var ascent := "core_right" if flight[1].x > flight[0].x else "core_left"
	var descent := "core_left" if ascent == "core_right" else "core_right"
	Input.action_press("core_up")
	Input.action_press(ascent)
	for i in 12: await physics_frame
	var up_phase: float = player.visual_phase
	var up_y: float = player.position.y
	check(player.visual_mode == "stairs" and up_y > flight[0].y + .10, "Hub input enters first stair flight and displays stair gait")
	for i in 6: await physics_frame
	check(absf(angle_difference(player.visual_phase * TAU, up_phase * TAU)) > .2, "stair gait advances while climbing")
	Input.action_release("core_up")
	Input.action_release(ascent)
	for i in 8: await physics_frame
	var stopped: float = player.visual_phase
	for i in 4: await physics_frame
	check(player.visual_mode == "stairs_idle" and is_equal_approx(stopped, player.visual_phase), "stopping on flight settles to stance and holds phase")
	up_y = player.position.y
	Input.action_press(descent)
	for i in 8: await physics_frame
	Input.action_release(descent)
	check(player.visual_mode == "stairs" and player.position.y < up_y - .08, "reversing partway descends with stair gait")
	for direction in [1.0, -1.0]:
		player.stairs_3d.clear(player)
		player.reset()
		player.position = flight[0] + Vector3.UP * .02
		for i in 12: await physics_frame
		player.facing = direction
		player.shown_face = 1.0
		Input.action_press("core_dash")
		await physics_frame
		await physics_frame
		Input.action_release("core_dash")
		var expected := "dash" if direction > 0 else "dash_back"
		check(player.mode == "dash" and player.visual_mode == expected, "dash direction selects " + expected)
		for i in 30: await physics_frame
		check(player.visual_mode != expected, expected + " returns to locomotion")
	hub.queue_free()
	await process_frame

	var model = load("res://scripts/core/player_3d_model.gd").new()
	root.add_child(model)
	for facing in [-1.0, 1.0]:
		for mode in ["dash", "dash_back", "slide"]:
			model.animate(mode, .08, facing)
			var start: Vector3 = model._joint("r_foot")
			model.animate(mode, .42, facing)
			var peak: Vector3 = model._joint("r_foot")
			model.animate(mode, 1.0, facing)
			check(start.distance_to(peak) > .04 and model._joint("r_foot").distance_to(peak) > .04, mode + " legs change at entry and exit")
	model.queue_free()
	await process_frame
	await jump_and_parkour()
	print("TRAVERSAL_POSE failures=", failures)
	quit(int(failures > 0))

class TraversalGeometry extends Node3D:
	var ladder_rects: Array[Rect2] = []
	func point(p: Vector2) -> Vector3:
		return Vector3(p.x,760.0-p.y,0)/100.97598

func rendered_frame() -> void:
	await physics_frame
	await create_timer(0.0).timeout

func fixture(parent: Node3D, at: Vector3, size: Vector3, tint: Color) -> void:
	var body := StaticBody3D.new()
	body.position = at
	var collision := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	collision.shape = shape
	body.add_child(collision)
	var visual := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	visual.mesh = box
	var material := StandardMaterial3D.new()
	material.albedo_color = tint
	visual.material_override = material
	body.add_child(visual)
	parent.add_child(body)

func capture(camera: Camera3D, player: CharacterBody3D, label: String) -> void:
	var args := OS.get_cmdline_user_args()
	if args.is_empty() or DisplayServer.get_name()=="headless": return
	var target := player.position+Vector3(0,.95,0)
	camera.position = target+Vector3(1.0,1.1,7)
	camera.look_at(target)
	await RenderingServer.frame_post_draw
	check(root.get_texture().get_image().save_png(args[0].path_join(label+".png"))==OK,"saved "+label)

func jump_and_parkour() -> void:
	var geometry := TraversalGeometry.new()
	root.add_child(geometry)
	fixture(geometry,Vector3(0,-.4,0),Vector3(34,.8,4),Color("5c7381"))
	fixture(geometry,Vector3(0,.785,0),Vector3(4,1.57,2),Color("507c77"))
	fixture(geometry,Vector3(8,.42,0),Vector3(.58,.84,2),Color("927749"))
	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 3.45
	geometry.add_child(camera)
	var key_light := DirectionalLight3D.new()
	key_light.rotation_degrees = Vector3(-38,-27,0)
	key_light.light_energy = 1.35
	geometry.add_child(key_light)
	var player := preload("res://scripts/core/player_3d.gd").new()
	player.geometry = geometry
	player.position = Vector3(-7,.025,0)
	geometry.add_child(player)
	for i in 12: await rendered_frame()
	Input.action_press("core_jump")
	var bent := false
	var extended := false
	var sample := Vector3.ZERO
	for i in 100:
		await rendered_frame()
		if player.visual_mode!="jump": continue
		var knee: Vector3 = player.model._joint("r_shin")
		var hip: Vector3 = player.model._joint("r_thigh")
		var boot: Vector3 = player.model._joint("r_foot")
		if not bent and absf(player.visual_phase-.5)<.065:
			bent = knee.z > hip.z+.16
			sample = boot-hip
			if bent: await capture(camera,player,"01-jump")
		if bent and player.visual_phase>.86:
			extended = (boot-hip).distance_to(sample)>.17
			break
	Input.action_release("core_jump")
	check(bent and extended,"real jump tucks the lead knee then extends the foot")
	for direction: float in [1.0,-1.0]:
		player.reset()
		player.tuning.parkour_hold_move_enabled = false
		player.relocate(Vector3(-direction*2.52,.025,0),false)
		player.facing = direction
		for i in 12: await rendered_frame()
		Input.action_press("core_jump")
		for i in 30: await rendered_frame()
		check(player.visual_mode=="ledge_hang","Space catches a ledge toward %.0f" % direction)
		var ledge: Vector3 = player.traversal_adapter.to3(player.parkour.ledge)
		var gap := 0.0
		for slot in 2:
			var prefix := "r_" if slot==0 else "l_"
			var side := -1.0 if slot==0 else 1.0
			var target := ledge+Vector3(.035*direction,.026,side*.17*direction)
			gap = maxf(gap,player.model.rig.to_global(player.model._joint(prefix+"hand_anchor")).distance_to(target))
		check(gap<.08,"both palms reach the physical ledge (%.3f m)" % gap)
		if direction>0.0: await capture(camera,player,"02-hang")
		Input.action_release("core_jump")
		await rendered_frame()
		Input.action_press("core_jump")
		var pulled := false
		for i in 85:
			await rendered_frame()
			if not pulled and player.visual_mode=="mantle" and player.visual_phase>.56 and player.visual_phase<.72:
				pulled = true
				var toe: Vector3 = player.model.rig.to_global(player.model._joint("r_toes"))
				check(absf(toe.y-ledge.y)<.085,"front boot takes support on the top (%.3f m)" % absf(toe.y-ledge.y))
				if direction>0.0: await capture(camera,player,"03-mantle")
			if pulled and not player.parkour.active: break
		Input.action_release("core_jump")
		for i in 10: await rendered_frame()
		check(pulled and player.is_on_floor() and player.position.y>1.5,"repress pulls up and returns to locomotion")
	player.reset()
	player.facing = 1.0
	player.relocate(Vector3(7.21,.025,0),false)
	for i in 12: await rendered_frame()
	Input.action_press("core_jump")
	var crossed := false
	for i in 75:
		await rendered_frame()
		if not crossed and player.visual_mode=="vault" and player.visual_phase>.47 and player.visual_phase<.64:
			crossed = true
			var model := player.model
			check(model._joint("r_shin").z>model._joint("r_thigh").z+.19,"vault leads with a tucked knee")
			await capture(camera,player,"04-vault")
		if crossed and not player.parkour.active: break
	Input.action_release("core_jump")
	for i in 10: await rendered_frame()
	check(crossed and player.is_on_floor() and player.position.x>8.5,"vault crosses the rail and lands on the far side")
	geometry.queue_free()
	await process_frame
