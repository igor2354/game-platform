extends SceneTree

const FRONTEND := preload("res://scenes/frontend.tscn")
var failures := 0

func _initialize() -> void:
	call_deferred("run")

func check(condition: bool,message: String) -> void:
	print(("PASS " if condition else "FAIL ")+message)
	if not condition: failures += 1

func frames(count: int) -> void:
	for i in count: await physics_frame

func tap_e() -> void:
	var event := InputEventKey.new()
	event.physical_keycode = KEY_E
	event.pressed = true
	Input.parse_input_event(event)

func run() -> void:
	var menu := FRONTEND.instantiate()
	menu.checkpoint_path = "user://hub_smoke_%d.json" % OS.get_process_id()
	menu.load_user_settings = false
	root.add_child(menu)
	menu.select_level("hub")
	menu.launch(true)
	await frames(15)
	var stage = menu.game
	if not is_instance_valid(stage) or not is_instance_valid(stage.story):
		check(false,"Hub launches from the campaign menu")
		quit(1)
		return
	var story: Node = stage.story
	check(stage.geometry.hub_rooms.size()==13 and stage.doors_3d.entries.size()==32,"Hub registers rooms and service interactions")
	var geometry := preload("res://scripts/campaign/hub_geometry.gd")
	stage.player.position = stage.geometry.point(geometry.point(59,0))+Vector3.UP*.015
	await frames(8)
	tap_e()
	await frames(40)
	check(story.menu.visible and story.buttons.size()==2,"E opens the Hub duty officer")
	if story.menu.visible: story.buttons[0].pressed.emit()
	check(story.job==1 and story.unlocked.U1,"accepting the job unlocks U1")
	var room: Dictionary = stage.geometry.hub_rooms.filter(func(item): return item.id=="U1")[0]
	stage.player.position = stage.geometry.point(room.entry)+Vector3.UP*.02
	await frames(8)
	tap_e()
	await frames(40)
	check(stage.player.position.distance_to(stage.geometry.point(room.exit))<.15,"U1 door crosses to the playable interior")
	tap_e()
	await frames(40)
	check(stage.player.position.distance_to(stage.geometry.point(room.entry))<.15,"U1 exit returns to its landing")
	stage.player.position = stage.geometry.point(geometry.point(41,0))+Vector3.UP*.02
	stage.player.set_current_health(57)
	var old_stock: int = stage.combat.gun.reserve
	await frames(8)
	tap_e()
	await frames(40)
	if story.menu.visible: story.buttons[0].pressed.emit()
	check(stage.player.health==stage.player.maximum_health() and stage.combat.gun.reserve==old_stock-10,"the health service applies treatment and the price")
	stage.player.position = stage.geometry.point(geometry.point(59,0))+Vector3.UP*.02
	await frames(8)
	tap_e()
	await frames(40)
	if story.menu.visible: story.buttons[0].pressed.emit()
	check(story.job==2 and story.unlocked.U3 and story.barricades.size()==3,"preparation opens the workshop and places three physical barricades")
	stage.player.set_invulnerable(true)
	for i in 3:
		story.wave_delay = 0
		await frames(4)
		for enemy in story.enemies:
			if enemy.health<=0: continue
			var x: float = stage.camera.unproject_position(enemy.global_position).x
			check(x<0 or x>root.get_visible_rect().size.x,"siege enters offscreen")
			enemy.set_current_health(0)
	check(story.job==3 and story.unlocked.U2 and story.enemies.size()==7,"clearing the two siege groups unlocks the ward")
	menu.return_to_menu()
	await frames(5)
	menu.continue_campaign()
	await frames(12)
	check(menu.game.story.job==3 and menu.game.story.unlocked.U2 and menu.game.story.unlocked.U3,"Hub reload restores access and the completed job")
	quit(0 if failures==0 else 1)
