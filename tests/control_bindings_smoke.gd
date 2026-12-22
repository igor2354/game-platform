extends SceneTree

const CONTROLS = preload("res://scripts/ui/control_bindings.gd")
var failures := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, label: String) -> void:
	print(("PASS " if ok else "FAIL ")+label)
	if not ok: failures += 1

func input(code: int, state: bool) -> void:
	var event := CONTROLS.make_event(code)
	event.set("pressed",state)
	if event is InputEventMouseButton: event.position = Vector2(740,450)
	Input.parse_input_event(event)

func tap(code: int) -> void:
	input(code,true)
	input(code,false)

func frames(count: int) -> void:
	for i in count:
		await physics_frame
		await process_frame

func run() -> void:
	var app := preload("res://scenes/frontend.tscn").instantiate()
	app.load_user_settings = false
	root.add_child(app)
	var options = app.display_options
	options.settings_path = "user://controls_display_smoke.cfg"
	var service = CONTROLS.access(self)
	service.settings_path = "user://controls_bindings_smoke.cfg"
	var settings = app.display_panel
	settings.open()
	check(settings.tabs.get_tab_title(1)=="Управление" and settings.binding_buttons.size()==CONTROLS.ACTIONS.size(),"settings lists the full command catalogue")
	settings.sensitivity_numbers.hip.value = 140
	settings.sensitivity_numbers.ads.value = 65
	settings._apply_sensitivity()
	check(is_equal_approx(options.hip_sensitivity,1.4) and is_equal_approx(options.ads_sensitivity,.65),"menu applies independent sensitivities")
	settings.binding_buttons.core_kick[0].pressed.emit()
	tap(-MOUSE_BUTTON_XBUTTON1)
	await frames(2)
	check(service.bindings.core_kick[0]==-MOUSE_BUTTON_XBUTTON1,"menu captures first side mouse button")
	settings.binding_buttons.core_slide[0].pressed.emit()
	tap(-MOUSE_BUTTON_XBUTTON2)
	await frames(2)
	check(service.bindings.core_slide[0]==-MOUSE_BUTTON_XBUTTON2,"menu captures second side mouse button")
	check(service.bindings.core_inventory[0]==KEY_I and not service.conflict("core_heal",KEY_I|KEY_MASK_CTRL).is_empty(),"inventory reserves I")
	settings.binding_buttons.core_heal[1].pressed.emit()
	input(KEY_CTRL,true)
	await frames(2)
	tap(KEY_O|KEY_MASK_CTRL)
	input(KEY_CTRL,false)
	await frames(2)
	check(service.bindings.core_heal[1]==(KEY_O|KEY_MASK_CTRL),"control editor records the complete modifier chord")
	check(service.set_binding("core_heal",0,-MOUSE_BUTTON_XBUTTON1)==ERR_INVALID_PARAMETER,"conflict with an occupied button is rejected")
	check(service.set_binding("core_pause",0,0)==ERR_INVALID_PARAMETER,"pause keeps at least one shortcut")
	check(service.set_binding("core_pause",0,KEY_P)==OK and service.set_binding("core_fire",0,KEY_J)==OK and service.set_binding("core_aim",0,-MOUSE_BUTTON_MIDDLE)==OK,"pause, fire and aim accept new input types")
	service.install_defaults()
	check(service.load_saved()==OK and service.bindings.core_kick[0]==-MOUSE_BUTTON_XBUTTON1,"custom controls survive a profile reload")
	tap(KEY_P)
	await frames(2)
	check(not settings.visible,"custom pause shortcut closes settings")
	app.launch(false)
	await frames(12)
	var stage = app.game
	stage.set_meta("ubertest_virtual_input",true)
	stage.combat.gun.tuning.sound_enabled = false
	stage.player.relocate(Vector3(-3,.01,0),false)
	await frames(10)
	tap(-MOUSE_BUTTON_XBUTTON1)
	await frames(5)
	check(stage.player.visual_mode=="kick","side button triggers a kick from the normal gameplay entry point")
	await frames(35)
	input(KEY_SHIFT,true)
	input(KEY_D,true)
	await frames(65)
	input(-MOUSE_BUTTON_XBUTTON2,true)
	await frames(3)
	check(stage.player.slide_left>0,"second side button triggers a slide from sprint (mode %s, speed %.2f)" % [stage.player.mode,stage.player.ground_speed])
	input(-MOUSE_BUTTON_XBUTTON2,false)
	input(KEY_SHIFT,false)
	input(KEY_D,false)
	await frames(45)
	stage.player.relocate(Vector3(-3,.01,0),false)
	await frames(12)
	tap(KEY_P)
	await frames(3)
	check(paused and stage.death_menu.screen.visible,"remapped pause opens gameplay pause")
	tap(KEY_P)
	await frames(5)
	check(not paused,"remapped pause resumes gameplay")
	var gun = stage.combat.gun
	var fired: int = gun.shots_fired
	input(-MOUSE_BUTTON_LEFT,true)
	await frames(8)
	input(-MOUSE_BUTTON_LEFT,false)
	check(gun.shots_fired==fired,"old fire button is released from gameplay")
	input(KEY_J,true)
	await frames(9)
	input(KEY_J,false)
	check(gun.shots_fired>fired,"new keyboard binding fires")
	input(-MOUSE_BUTTON_MIDDLE,true)
	await frames(7)
	check(gun.aiming,"middle button aims")
	var start := Vector2(480,380)
	stage.combat.cursor_screen = start
	var motion := InputEventMouseMotion.new()
	motion.relative = Vector2(20,0)
	stage.combat._input(motion)
	check(is_equal_approx(stage.combat.cursor_screen.x-start.x,13.0),"native 3D uses saved ADS sensitivity")
	input(-MOUSE_BUTTON_MIDDLE,false)
	await frames(3)
	stage.combat.cursor_screen = start
	stage.combat._input(motion)
	check(is_equal_approx(stage.combat.cursor_screen.x-start.x,28.0),"native 3D uses saved hip sensitivity")
	check(service.set_binding("core_aim",0,-MOUSE_BUTTON_RIGHT)==OK and service.set_binding("core_pause",0,-MOUSE_BUTTON_MIDDLE)==OK,"pause accepts an unused mouse button")
	tap(-MOUSE_BUTTON_MIDDLE)
	await frames(3)
	check(paused,"mouse binding opens pause")
	tap(-MOUSE_BUTTON_MIDDLE)
	await frames(3)
	check(not paused,"mouse binding dismisses pause")
	check(service.set_binding("core_reload",1,KEY_Y)==OK,"reload accepts a second binding")
	gun.magazine = 3
	input(KEY_R,true)
	await frames(2)
	input(KEY_Y,true)
	await frames(2)
	input(KEY_R,false)
	await frames(2)
	check(gun.reload_left<=0.0,"releasing one shortcut does not reload while the other is held")
	input(KEY_Y,false)
	await frames(3)
	check(gun.reload_left>0.0,"reloading begins after the last shortcut is released")
	gun.cancel_reload()
	check(service.set_binding("core_fire",1,KEY_U)==OK,"fire accepts a second binding")
	gun.tuning.fire_mode = 1
	gun.cooldown = 0.0
	var single_shots: int = gun.shots_fired
	input(KEY_J,true)
	await frames(19)
	input(KEY_U,true)
	await frames(4)
	check(gun.shots_fired==single_shots+1,"two held fire shortcuts count as a single press in semi-automatic mode")
	input(KEY_J,false)
	input(KEY_U,false)
	await frames(3)
	tap(KEY_T)
	await frames(4)
	var grenades = stage.player.grenades
	var throws: int = grenades.throws
	input(KEY_J,true)
	await frames(3)
	input(KEY_U,true)
	await frames(3)
	input(KEY_J,false)
	await frames(3)
	check(grenades.charging and grenades.throws==throws,"releasing the first fire binding keeps charging a grenade")
	input(KEY_U,false)
	await frames(3)
	check(grenades.throws==throws+1,"the final fire release throws exactly one grenade")
	var corrupt := ConfigFile.new()
	corrupt.set_value("bindings","core_pause",[KEY_T,0])
	var previous: Array = service.bindings.core_pause.duplicate()
	corrupt.save(service.settings_path)
	check(service.load_saved()==ERR_INVALID_DATA and service.bindings.core_pause==previous,"conflicting profile preserves existing shortcuts")
	check(service.reset_all()==OK and service.bindings.core_kick==[0,0] and service.bindings.core_pause[0]==KEY_ESCAPE,"reset restores defaults and double-tap fallback")
	quit(int(failures>0))
