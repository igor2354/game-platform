extends SceneTree

var failures := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, message: String) -> void:
	print(("PASS " if ok else "FAIL ") + message)
	if not ok: failures += 1

func run() -> void:
	var stage = load("res://scenes/core/polygon_3d.tscn").instantiate()
	stage.load_user_settings = false
	root.add_child(stage)
	for i in 25: await physics_frame
	var z = stage.combat.enemies[0]
	var rag = z.get_node("ZombieVisual").ragdoll
	for enemy in stage.combat.enemies:
		if enemy != z:
			enemy.test_frozen = true
			enemy.position.x = 300
	for power in [2.8, 5.04]:
		z.reset()
		z.global_position = Vector3(-2, .015, 0)
		z.velocity = Vector3.ZERO
		z.test_frozen = true
		for i in 3: await physics_frame
		var start_x: float = z.global_position.x
		var farthest_x := start_x
		check(z.receive_kick(Vector3.RIGHT * power, 1.0, .65, 1.0, z.global_position + Vector3.UP * .85), "kick enters physical fall at %.2f m/s" % power)
		for i in 90:
			await physics_frame
			await process_frame
			farthest_x = maxf(farthest_x, rag.bodies[0].global_position.x)
			if i == 12:
				check(rag.bodies[0].global_position.y < .9, "kick has no excessive upward launch at %.2f m/s" % power)
		check(rag.active and farthest_x > start_x + .45, "fallen enemy travels away at %.2f m/s" % power)
		check(rag.bodies[0].global_position.y >= .17, "pelvis stays supported above the flat floor at %.2f m/s" % power)
		z.test_frozen = false
		for i in 240:
			if not rag.active and z.get_up_left > 0: break
			await physics_frame
		check(not rag.active and z.get_up_left > 0, "enemy recovers after kick at %.2f m/s" % power)
	stage.queue_free()
	await process_frame
	quit(int(failures > 0))
