extends SceneTree

var failures := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, label: String) -> void:
	print(("PASS " if ok else "FAIL ")+label)
	if not ok: failures += 1

func run() -> void:
	var menu := preload("res://scenes/frontend.tscn").instantiate()
	menu.load_user_settings = false
	menu.checkpoint_path = "user://village_encounters_%d.json"%OS.get_process_id()
	root.add_child(menu)
	menu.select_level("village")
	var stage = menu.game
	var g = stage.geometry
	var story = stage.story
	var p = stage.player
	for i in 55: await physics_frame
	check(story.threats.size()==18,"18 regular enemies")
	for id in story.threats:
		var e = story.threats[id]
		check(e.is_on_floor() and e.target==p and e.health>0,"patrol on ground "+id)
	story.threats.E10_1.set_current_health(0)
	stage.save_checkpoint("test")
	await menu.return_to_menu()
	menu.continue_campaign()
	for i in 12: await physics_frame
	stage = menu.game
	p = stage.player
	story = stage.story
	g = stage.geometry
	check(story.threats.size()==17 and not story.threats.has("E10_1"),"checkpoint remembers defeated patrol")
	p.relocate(g.point(g.markers.O02.position)+Vector3.DOWN*1.04,false)
	p.set_invulnerable(true)
	for i in 12: await physics_frame
	check(story._nearest()=="O02","convoy is accessible")
	story._activate("O02")
	var contacts := {}
	var totals := [0,0,0]
	var checked := {}
	for step in 5800:
		await physics_frame
		for enemy in story.wave_enemies:
			if not is_instance_valid(enemy) or enemy.health<=0: continue
			if not checked.has(enemy):
				checked[enemy]=true
				var x: float = stage.camera.unproject_position(enemy.global_position).x
				check(x<0 or x>root.get_visible_rect().size.x,"wave enters offscreen "+str(x))
			if enemy.state=="attack" or enemy.attack_left>0:
				totals[story.wave-1]+=1
				contacts[signf(enemy.home.x-p.position.x)] = true
				enemy.set_current_health(0)
		if not story.defense_active: break
	for enemy in story.wave_enemies:
		if is_instance_valid(enemy) and enemy.health>0: print("remaining ",enemy.position," ",enemy.state)
	check(contacts.size()==2 and totals==[3,4,4],"both approaches reach player "+str(totals))
	check(story.progress==4 and not story.defense_active,"defense completes")
	quit(int(failures>0))
