extends SceneTree
var failures := 0
func _initialize() -> void: run.call_deferred()
func check(value: bool, label: String) -> void:
	if value: print("PASS ", label)
	else:
		failures += 1
		push_error("FAIL " + label)
func tap(key: int) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = key
	event.pressed = true
	root.push_input(event)
	event.pressed = false
	root.push_input(event)
	await process_frame
	await create_timer(0.0).timeout

func run() -> void:
	var stage = load("res://scenes/core/polygon_3d.tscn").instantiate()
	stage.load_user_settings = false
	root.add_child(stage)
	await process_frame
	var clock: CoreBulletTime3D = stage.bullet_time
	var meter: Control = stage.game_hud.blocks.bullet_time
	check(not meter.visible,"full idle resource is hidden")
	var tabs: TabContainer = stage.developer.developer_mode.player_tabs
	var bullet_tab := -1
	for index in tabs.get_tab_count():
		if tabs.get_tab_title(index) == "Замедление времени 3D": bullet_tab = index
	check(bullet_tab >= 0, "F2 page connected")
	tabs.current_tab = bullet_tab
	stage.developer.developer_mode._refresh_pages()
	check(stage.developer.developer_mode.current_player_tab == tabs.current_tab, "F2 page opens")
	check(is_equal_approx(Engine.time_scale, 1.0), "starts at normal speed")
	var profile_path := "user://bullet_time_3d_smoke.cfg"
	clock.profiles.manual.scale = .31
	check(clock.save_saved(profile_path) == OK, "isolated profile saves")
	clock.profiles.manual.scale = .4
	check(clock.load_saved(profile_path) == OK and is_equal_approx(clock.profiles.manual.scale, .31), "isolated profile loads")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(profile_path))
	clock.reset_defaults()
	check(clock.request("cinematic", "test"), "cinematic connection accepts event")
	check(clock.active_kind == "cinematic", "cinematic active")
	check(not clock.request("critical_body", "test"), "lower priority rejected")
	check(clock.request("qte", "test"), "higher priority QTE replaces")
	clock._last_ticks -= 50000
	clock._process(0.0)
	check(Engine.time_scale < 1.0, "world slows")
	clock.cancel()
	check(is_equal_approx(Engine.time_scale, 1.0), "cancel restores speed")
	clock.trigger_hitstop()
	clock._last_ticks -= 10000
	clock._process(0.0)
	check(Engine.time_scale < 1.0, "independent hitstop slows world")
	clock.cancel()
	clock.resource = 0.0
	clock.last_trigger.clear()
	var controls = preload("res://scripts/ui/control_bindings.gd").access(self)
	controls.settings_path = "user://bullet_time_bindings_smoke.cfg"
	check(controls.set_binding("core_bullet_time",1,KEY_U)==OK,"manual mode accepts alternate key")
	await tap(KEY_V)
	stage.game_hud._process(0.0)
	check(clock.active_kind.is_empty() and meter.visible and stage.game_hud.texts.bullet_time.text.begins_with("До активации"),"press with no charge shows recharge countdown")
	check(clock.manual_wait_seconds()>1.5 and clock.manual_wait_seconds()<=2.0,"charge countdown follows the activation threshold")
	clock.resource = clock.resource_max
	await tap(KEY_U)
	check(clock.active_kind == "manual" and Engine.time_scale < 1.0, "a tap with the alternate key starts manual mode and release does not end it")
	stage.game_hud._process(0.0)
	check(meter.visible and not stage.game_hud.texts.bullet_time.visible,"activation reveals the bar and clears the countdown")
	var started := clock.activations
	var echo := InputEventKey.new()
	echo.physical_keycode = KEY_U
	echo.pressed = true
	echo.echo = true
	root.push_input(echo)
	check(clock.activations == started and not clock.manual_feedback,"keyboard repeat does not submit a request")
	clock._last_ticks -= 50000
	clock._process(0.0)
	stage.game_hud._process(0.0)
	check(stage.game_hud.bars.bullet_time.value<1.0,"HUD tracks the consumed resource")
	clock.active_left = .005
	clock._last_ticks -= 50000
	clock._process(0.0)
	check(clock.active_kind.is_empty(), "configured duration ends manual mode")
	clock.resource = clock.resource_max
	await tap(KEY_V)
	stage.game_hud._process(0.0)
	check(clock.active_kind.is_empty() and meter.visible and stage.game_hud.texts.bullet_time.visible,"a full meter still shows the remaining cooldown after a rejected press")
	clock.last_trigger.manual = Time.get_ticks_msec()/1000.0-10.0
	stage.game_hud._process(0.0)
	check(not meter.visible and not stage.game_hud.texts.bullet_time.visible,"countdown and full meter hide at readiness")
	await tap(KEY_V)
	clock.resource = .001
	clock._last_ticks -= 50000
	clock._process(0.0)
	check(clock.active_kind.is_empty(),"empty charge ends manual mode before its time limit")
	stage.game_hud._process(0.0)
	check(meter.visible,"bar remains visible while charge recovers")
	clock.resource = clock.resource_max-.00001
	stage.game_hud._process(0.0)
	check(meter.visible,"the bar remains visible until the resource is exactly full")
	clock._last_ticks -= 50000
	clock._process(0.0)
	stage.game_hud._process(0.0)
	check(not meter.visible,"full recharge hides the HUD bar when no countdown was requested")
	stage.player.set_current_health(stage.player.maximum_health() * .15)
	clock._last_ticks -= 50000
	clock._process(0.0)
	check(clock.active_kind == "adrenaline", "health threshold activates once")
	clock.cancel()
	clock._last_ticks -= 50000
	clock._process(0.0)
	check(clock.active_kind == "", "low health does not retrigger")
	stage.paused = true
	clock._last_ticks -= 50000
	clock._process(0.0)
	check(is_equal_approx(Engine.time_scale, 1.0), "pause restores speed")
	stage.paused = false
	stage.player.reset()
	check(is_equal_approx(Engine.time_scale, 1.0), "reset restores speed")
	stage.queue_free()
	await process_frame
	check(is_equal_approx(Engine.time_scale, 1.0), "scene exit restores speed")
	print("BULLET TIME: %d failures" % failures)
	quit(1 if failures else 0)
