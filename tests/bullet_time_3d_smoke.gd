extends SceneTree
var failures := 0
func _initialize() -> void: run.call_deferred()
func check(value: bool, label: String) -> void:
	if value: print("PASS ", label)
	else:
		failures += 1
		push_error("FAIL " + label)
func run() -> void:
	var stage = load("res://scenes/core/polygon_3d.tscn").instantiate()
	stage.load_user_settings = false
	root.add_child(stage)
	await process_frame
	var clock: CoreBulletTime3D = stage.bullet_time
	var tabs: TabContainer = stage.developer.developer_mode.player_tabs
	var bullet_tab := -1
	for index in tabs.get_tab_count():
		if tabs.get_tab_title(index) == "Замедление времени 3D": bullet_tab = index
	check(bullet_tab >= 0, "F2 page connected")
	tabs.current_tab = bullet_tab
	stage.developer.developer_mode._refresh_pages()
	check(stage.developer.developer_mode.current_player_tab == tabs.current_tab, "F2 page opens")
	check(is_equal_approx(Engine.time_scale, 1.0), "starts at normal speed")
	var profile_path := "res://tests/_bullet_time_3d_smoke.cfg"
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
	check(not clock.begin_manual(), "manual resource gate")
	clock.resource = clock.resource_max
	var press := InputEventKey.new()
	press.physical_keycode = KEY_V
	press.pressed = true
	stage._unhandled_key_input(press)
	check(clock.active_kind == "manual", "V starts manual mode")
	press.pressed = false
	stage._unhandled_key_input(press)
	check(clock.active_kind == "", "manual release")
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
