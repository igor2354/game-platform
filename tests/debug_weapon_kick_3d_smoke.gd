extends SceneTree

var failures := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, label: String) -> void:
	print(("PASS " if ok else "FAIL ")+label)
	if not ok: failures += 1

func frames(count: int) -> void:
	for i in count:
		await physics_frame
		await process_frame

func press(key: Key, shift := false) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = key
	event.shift_pressed = shift
	event.pressed = true
	Input.parse_input_event(event)
	var release := event.duplicate() as InputEventKey
	release.pressed = false
	Input.parse_input_event(release)

func run() -> void:
	var stage := preload("res://scenes/core/polygon_3d.tscn").instantiate()
	stage.load_user_settings = false
	stage.set_meta("ubertest_virtual_input",true)
	root.add_child(stage)
	await frames(12)
	var gun = stage.combat.gun
	var props = stage.props_3d
	var menu = stage.death_menu
	stage.combat.configure_loadout("stg44")
	gun.magazine = 3
	press(KEY_ESCAPE)
	await frames(2)
	menu.debug_button.pressed.emit()
	menu.debug_box.get_child(1).pressed.emit()
	check(paused and menu.weapons_box.visible and not menu.debug_box.visible,"Escape → debug → weapons")
	var choice := menu.weapons_box.get_child(0) as OptionButton
	check(choice.item_count==4,"debug menu contains the complete catalogue")
	for i in [1,2,3,0]:
		choice.select(i)
		choice.item_selected.emit(i)
		check(gun.weapon_id==preload("res://scripts/campaign/catalog.gd").WEAPONS[i].id,"debug equips catalogue item "+str(i))
	check(gun.magazine==3,"debug selection preserves the magazine per weapon")
	gun.reserve = 0
	menu.weapons_box.get_child(1).pressed.emit()
	check(gun.magazine==gun.tuning.magazine_capacity and gun.reserve==gun.tuning.starting_reserve,"debug restores magazine and reserve")
	press(KEY_ESCAPE)
	await frames(2)
	check(menu.debug_box.visible and not menu.weapons_box.visible and paused,"Escape returns to the debug menu")
	stage.resume_game()

	var player = stage.player
	player.relocate(Vector3(-3,.012,0),false)
	var barrel = props.spawn_prop(1,Vector3(-2.22,.28,0),Vector3(.54,.54,.54))
	stage.combat.cursor_screen = stage.camera.unproject_position(Vector3(0,1.3,0))
	await frames(12)
	player.facing = 1.0
	var barrel_hp: float = barrel.durability
	var barrel_x: float = barrel.position.x
	press(KEY_G)
	await frames(4)
	check(not is_instance_valid(props.grabbed),"first tap waits for the double-tap window")
	player.shown_face = 1.0
	press(KEY_G)
	await frames(12)
	check(player.visual_mode=="kick" and not is_instance_valid(props.grabbed),"double G plays a kick without grabbing")
	check(absf(barrel.position.x-barrel_x)<.025,"kick has no impulse during the authored preparation")
	await frames(ceili(props.KICK_CONTACT*60.0)+3-12)
	check(barrel.position.x>barrel_x+.025 and barrel.fuse<0.0 and barrel.durability==barrel_hp and barrel.bullet_hits==0,"kick moves explosive barrel without priming or damaging it (side %s, dx %.3f)" % [props.kick_facing,barrel.position.x-barrel_x])
	var kick_toe: Vector3 = player.model._joint("r_toes")
	var support_toe: Vector3 = player.model._joint("l_toes")
	check(kick_toe.z>.75 and kick_toe.y>support_toe.y+.3,"authored kick extends the right boot while the left remains the support")
	await frames(ceili((props.KICK_SECONDS-props.KICK_CONTACT)*60.0)+8)
	barrel.queue_free()
	await frames(2)
	var grab_crate = props.spawn_prop(0,Vector3(-2.20,.32,0))
	await frames(12)
	press(KEY_G)
	await frames(18)
	check(props.grabbed==grab_crate,"single G still grabs after the tap window")
	press(KEY_G)
	await frames(3)
	check(not is_instance_valid(props.grabbed),"G releases a held item immediately")
	grab_crate.queue_free()
	await frames(18)
	check(not is_instance_valid(props.grabbed) and props.kick_left<=0.0,"release alone does not kick or grab again")

	var zombie = stage.combat.enemies[0]
	player.tuning.kick_3d_knockdown_chance = 1.0
	zombie.position = Vector3(-2.18,.012,0)
	zombie.test_frozen = false
	var old_hp: float = zombie.health
	await frames(2)
	press(KEY_G)
	await frames(4)
	player.shown_face = 1.0
	press(KEY_G)
	await frames(ceili(props.KICK_CONTACT*60.0)+2)
	check(zombie.knockdown_left>0.0 and zombie.knockback.x>0.0 and zombie.health==old_hp,"kick physically knocks back a live zombie (side %s, knockdown %.2f)" % [props.kick_facing,zombie.knockdown_left])
	await frames(ceili((props.KICK_SECONDS-props.KICK_CONTACT)*60.0)+4)

	zombie.reset()
	zombie.position = Vector3(47.8,.012,0)
	zombie.assigned_goal = Vector3(53,0,0)
	zombie.tuning.combat_enabled = false
	zombie.tuning.vision_enabled = false
	zombie.tuning.hearing_enabled = false
	player.relocate(Vector3(50.9,.012,0),false)
	var crate = props.spawn_prop(0,Vector3(49.55,.43,0),Vector3(.86,.86,.86))
	var rubble = props.spawn_prop(5,Vector3(48.45,.075,0),Vector3(.20,.15,.28))
	zombie.test_frozen = true
	await frames(18)
	var player_x: float = player.position.x
	var crate_x: float = crate.position.x
	zombie.test_frozen = false
	var traversed := false
	var high := false
	for i in 220:
		await frames(1)
		traversed = traversed or zombie.crossing_obstacle()
		high = high or zombie.position.y>.8
	check(traversed and high and zombie.position.x>crate.position.x,"zombie climbs and crawls across a crate (high %s, x %.3f)" % [high,zombie.position.x])
	check(absf(crate.position.x-crate_x)<.05 and absf(player.position.x-player_x)<.05,
		"zombie does not shove the crate-player stack (crate %.3f, player %.3f, rubble %.3f)" % [crate.position.x-crate_x,player.position.x-player_x,rubble.position.x-48.45])
	player.relocate(Vector3(53,.015,0),false)
	await frames(75)
	check(not zombie.crossing_obstacle() and zombie.position.x>50.8 and zombie.position.y<.10,"zombie finishes the crossing and returns to the floor")
	quit(1 if failures else 0)
