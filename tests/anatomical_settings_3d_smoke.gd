extends SceneTree

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var profile = load("res://scripts/core/anatomical_damage_settings_3d.gd").new()
	var failures := 0
	if not profile.dismemberment_enabled: failures += 1
	profile.apply_values({"dismemberment_enabled": true, "leg_detach_damage": 900.0})
	if not profile.dismemberment_enabled or profile.leg_detach_damage != 900.0: failures += 1
	var path: String = OS.get_environment("TEMP").path_join("ubershrike_anatomical_damage_3d_test.cfg")
	if profile.save_saved(path) != OK: failures += 1
	var loaded = load("res://scripts/core/anatomical_damage_settings_3d.gd").new()
	if loaded.load_saved(path) != OK or not loaded.dismemberment_enabled or loaded.leg_detach_damage != 900.0: failures += 1
	DirAccess.remove_absolute(path)
	var stage = load("res://scenes/core/polygon_3d.tscn").instantiate()
	stage.load_user_settings = false
	root.add_child(stage)
	var tabs: TabContainer = stage.developer.developer_mode.player_tabs
	var page = tabs.find_child("Повреждения 3D", false, false)
	if page == null or page.settings != stage.anatomical_settings: failures += 1
	print("ANATOMICAL_SETTINGS_3D failures=", failures)
	stage.queue_free()
	await process_frame
	quit(int(failures > 0))
