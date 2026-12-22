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

func key(code: Key) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.keycode = code
	event.pressed = true
	Input.parse_input_event(event)

func collect_weapon(stage,drag: bool) -> void:
	await frames(118)
	var bag = stage.pack
	check(bag.visible and stage.player.crouching and bag.nearby().has("W01"),"search crouch and surroundings")
	if not bag.visible: return
	var source: Button
	for child in bag.vicinity.get_children():
		if child is Button and child.text.contains("STG"): source = child
	if source:
		if drag:
			var cell = bag.grid.find_children("*","GridContainer",true,false)[0].get_child(0)
			var press := InputEventMouseButton.new()
			press.button_index = MOUSE_BUTTON_LEFT
			press.pressed = true
			press.position = source.get_global_rect().get_center()
			root.push_input(press,true)
			for dest in [press.position+Vector2(24,0),cell.get_global_rect().get_center()]:
				var move := InputEventMouseMotion.new()
				move.button_mask = MOUSE_BUTTON_MASK_LEFT
				move.relative = dest-press.position
				move.position = dest
				root.push_input(move,true)
				await process_frame
			press.pressed = false
			press.position = cell.get_global_rect().get_center()
			root.push_input(press,true)
			await process_frame
		else:
			var event := InputEventMouseButton.new()
			event.button_index = MOUSE_BUTTON_LEFT
			event.pressed = true
			event.double_click = true
			event.position = source.get_global_rect().get_center()
			root.push_input(event,true)
			await frames(106)
			check(not bag.items.has("stg44") and bag.found.known,"double click studies without pickup")
			bag.transfer("W01")
	check(bag.items.has("stg44") and stage.combat.gun.weapon_id=="m1911","store first")
	bag.equip("stg44")
	bag.close()
	await frames(4)

func run() -> void:
	var menu := FRONTEND.instantiate()
	menu.load_user_settings = false
	menu.checkpoint_path = "user://village_smoke_%d.json" % OS.get_process_id()
	root.add_child(menu)
	menu.buttons.campaign.pressed.emit()
	await frames(15)
	var stage = menu.game
	if not is_instance_valid(stage) or not is_instance_valid(stage.story):
		check(false,"village launches from the campaign menu")
		quit(1)
		return
	var story: Node = stage.story
	check(stage.geometry.map_rects.size()>20 and stage.geometry.ladder_rects.size()==24,"village builds the blueprint geometry")
	check(stage.player.is_on_floor() and stage.combat.gun.weapon_id=="m1911","village begins on the road with the pistol")
	var binocular: Vector2 = stage.geometry.markers.O01.position
	var ladder: Rect2 = stage.geometry.ladder_rects[0]
	var ladder_x: float = ladder.get_center().x/stage.geometry.U
	Input.action_press("core_right")
	for step in 600:
		if stage.player.position.x>=ladder_x-.1: break
		await physics_frame
	Input.action_release("core_right")
	Input.action_press("core_up")
	var landing: Vector3 = stage.geometry.point(ladder.position)
	for step in 900:
		if stage.player.position.y>=landing.y-.05 and not stage.player.climbing: break
		await physics_frame
	Input.action_release("core_up")
	check(stage.player.position.y>=landing.y-.05 and not stage.player.climbing,"the player reaches the tower deck using the authored ladder")
	Input.action_press("core_right")
	for step in 230:
		if stage.player.position.x>binocular.x/stage.geometry.U-.7: break
		await physics_frame
	Input.action_release("core_right")
	await frames(5)
	key(KEY_E)
	await frames(175)
	check(story.progress==1,"binocular interaction identifies the convoy")
	stage.player.position = stage.geometry.point(stage.geometry.markers.W01.position+Vector2(0,.6*stage.geometry.H))+Vector3.UP*.015
	await frames(7)
	key(KEY_E)
	await collect_weapon(stage,false)
	check(story.progress==2 and stage.combat.gun.weapon_id=="stg44","STG pickup uses the interaction key")
	stage.combat.gun.reserve = 23
	check(stage.save_checkpoint("В деревне"),"checkpoint writes a second revision")
	menu.return_to_menu()
	await frames(5)
	menu.continue_campaign()
	await frames(15)
	stage = menu.game
	check(is_instance_valid(stage) and stage.story.progress==2 and stage.combat.gun.reserve==23,"continue restores saved objective and ammunition")
	key(KEY_ESCAPE)
	await frames(4)
	check(paused and stage.death_menu.screen.visible,"Escape opens the native pause menu")
	stage.death_menu.settings_button.pressed.emit()
	key(KEY_ESCAPE)
	await frames(4)
	check(paused and not stage.death_menu.settings.visible,"Escape closes nested settings and keeps the menu open")
	key(KEY_ESCAPE)
	await frames(4)
	check(not paused and not stage.death_menu.screen.visible,"Escape resumes from the pause menu")
	stage.player.set_current_health(0)
	await frames(4)
	check(stage.death_menu.death_mode,"death shows the restart controls")
	key(KEY_F8)
	await frames(15)
	stage = menu.game
	check(stage.player.health>0 and stage.story.progress==2 and stage.combat.gun.reserve==23,"death restart restores the last checkpoint of this map")
	story = stage.story
	stage.player.set_invulnerable(true)
	move_to_marker(stage,"O02")
	await frames(3)
	key(KEY_E)
	await frames(4)
	check(story.progress==3 and story.collected.has("Q01") and story.signal_voice.playing,"E takes the radio and sounds the vehicle alarm")
	var totals := [0,0,0]
	var defeated := {}
	story.wave_delay = 0.0
	await frames(4)
	if not story.wave_enemies.is_empty():
		var lead: Node3D = story.wave_enemies[0]
		var entry_x := lead.position.x
		await frames(100)
		# After relocation the camera can still cover the left entry. Both flanks
		# are legal but the first enemy must close distance under its own motion.
		var goal_x: float = lead.assigned_goal.x
		check(absf(lead.position.x-goal_x)<absf(entry_x-goal_x)-.12,"wave closes on convoy: %.2f -> %.2f toward %.2f"%[entry_x,lead.position.x,goal_x])
	else: check(false,"the first wave has an advancing enemy")
	for step in 20:
		if story.progress!=3: break
		story.wave_delay=0.0
		await frames(3)
		for enemy in story.wave_enemies:
			if defeated.has(enemy): continue
			defeated[enemy] = true
			totals[story.wave-1] += 1
			enemy.set_current_health(0)
	check(totals==[3,4,4] and story.progress==4,"convoy defense creates waves of 3, 4 and 4 and releases the objective after clearance")
	for id in ["Q01","Q02"]:
		move_to_marker(stage,id)
		await frames(3)
		key(KEY_E)
		await frames(5)
	check(story.progress==5 and story.collected.has("Q01") and story.collected.has("Q02"),"story items can be picked up after the defense")
	move_to_marker(stage,"O03")
	await frames(3)
	key(KEY_E)
	await frames(156)
	check(story.progress==6 and not story.radio.visible,"engine repair completes before the radio is placed")
	key(KEY_E)
	await frames(100)
	check(story.progress==7 and story.radio.visible,"radio stays in the repaired truck")
	key(KEY_E)
	await frames(12)
	check(story.departing and stage.campaign_controls_locked(),"boarding locks gameplay")
	key(KEY_F8)
	await frames(305)
	check(story.progress==8,"repair, radio and boarding complete the evacuation")
	check(stage.geometry.evacuation_truck.position.x*stage.geometry.U>stage.geometry.bounds.end.x,"truck exits the level before the ending screen")
	check(stage.camera.unproject_position(stage.geometry.evacuation_truck.global_position).x>root.get_visible_rect().end.x,"truck exits the camera frame")
	check(story.evacuation.visible and stage.paused,"the evacuation screen stops the completed run")
	menu.return_to_menu()
	await frames(5)
	menu.continue_campaign()
	await frames(15)
	stage = menu.game
	check(stage.story.progress==8 and stage.story.evacuation.visible,"continue restores the completed evacuation")
	menu.return_to_menu()
	await frames(5)
	menu.buttons.campaign.pressed.emit()
	await frames(15)
	stage = menu.game
	story = stage.story
	stage.player.set_invulnerable(true)
	var marks: Array = stage.geometry.map_landmarks.filter(func(mark): return mark.has("category"))
	check(marks.size()==18 and marks.filter(stage.map_panel.marker_visible).size()==3,"normal map shows interactions only")
	stage.map_panel.teleport_mode = true
	check(marks.all(stage.map_panel.marker_visible),"debug map retains all pickups")
	stage.map_panel.teleport_mode = false
	key(KEY_M)
	await frames(4)
	check(stage.map_panel.visible and stage.map_panel.shapes.size()>20,"the gameplay map opens with the level geometry")
	key(KEY_M)
	await frames(4)
	move_to_marker(stage,"Q02")
	await frames(3)
	key(KEY_E)
	await frames(5)
	check(story.collected.has("Q02") and not story.collected.has("Q01"),"engine part is available before radio and defense")
	move_to_marker(stage,"O02")
	await frames(3)
	key(KEY_E)
	await frames(5)
	check(story.defense_active and not story.collected.has("O01") and stage.combat.gun.weapon_id=="m1911","defense starts without binoculars or STG")
	stage.player.relocate(stage.geometry.point(stage.geometry.markers.W01.position+Vector2(0,.6*stage.geometry.H))+Vector3.UP*.015,false)
	await frames(18)
	key(KEY_E)
	await collect_weapon(stage,true)
	check(story.progress==5 and story.defense_active and not story.collected.has("O01") and stage.combat.gun.weapon_id=="stg44","STG pickup works after defense starts without rolling back objectives")
	check(not stage.map_panel.marker_visible(marks.filter(func(mark): return mark.id=="W01")[0]),"collected weapon disappears from the map")
	move_to_marker(stage,"O03")
	await frames(3)
	key(KEY_E)
	await frames(156)
	check(story.progress==6 and not story.radio.visible and story.defense_active,"engine repair can precede the radio and does not discard started defense")
	quit(0 if failures==0 else 1)

func move_to_marker(stage,id: String) -> void:
	stage.player.position = stage.geometry.point(stage.geometry.markers[id].position)+Vector3.DOWN*.45
	stage.player.velocity = Vector3.ZERO
