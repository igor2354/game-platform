extends SceneTree

var failures := 0

func _initialize() -> void:
	run.call_deferred()

func check(condition: bool, label: String) -> void:
	if not condition:
		failures += 1
		push_error("FAIL " + label)
	else:
		print("PASS ", label)

func wait_frames() -> void:
	for i in 8: await process_frame

func run() -> void:
	var menu = load("res://scenes/frontend.tscn").instantiate()
	menu.load_user_settings = false
	root.add_child(menu)
	await wait_frames()
	menu.launch(false)
	await wait_frames()
	var old_3d: Node = menu.game
	old_3d.player.set_current_health(0)
	await wait_frames()
	check(old_3d.death_menu.death_mode and old_3d.death_menu.screen.visible, "3D death menu opens")
	check(not old_3d.paused and old_3d.player.model.death_ragdoll.active, "3D ragdoll continues")
	old_3d.death_menu.restart_requested.emit()
	await wait_frames()
	check(menu.game != old_3d and menu.game.player.health > 0, "3D level reloads")
	menu.return_to_menu()
	await wait_frames()
	menu.launch(false,true)
	await wait_frames()
	var old_2d: Node = menu.game
	old_2d.player.set_current_health(0)
	await wait_frames()
	check(old_2d.pause_menu.death_mode and old_2d.pause_menu.screen.visible, "2D death menu opens")
	old_2d.pause_menu.restart_requested.emit()
	await wait_frames()
	check(menu.game != old_2d and menu.game.player.health > 0, "2D level reloads")
	menu.return_to_menu()
	await wait_frames()
	menu.selected_mode = "campaign"
	menu.selected_level = "terra"
	menu.launch(true)
	await wait_frames()
	var old_terra: Node = menu.game
	old_terra.player.set_current_health(0)
	await wait_frames()
	check(old_terra.pause_menu.death_mode and old_terra.pause_menu.screen.visible, "Terra death menu opens")
	old_terra.pause_menu.restart_requested.emit()
	await wait_frames()
	check(menu.game != old_terra and menu.game.player.health > 0, "Terra level reloads")
	print("PLAYER_DEATH_MENU failures=", failures)
	quit(int(failures > 0))
