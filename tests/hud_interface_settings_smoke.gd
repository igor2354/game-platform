extends SceneTree

const OPTIONS = preload("res://scripts/ui/display_options.gd")
const PANEL = preload("res://scripts/ui/display_panel.gd")
const GAME_HUD = preload("res://scripts/core/game_hud.gd")
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var options=OPTIONS.access(self,false)
	options.settings_path=OS.get_temp_dir().path_join("ubershrike-hud-interface-%d.cfg" % OS.get_process_id())
	var panel=PANEL.new()
	root.add_child(panel)
	await process_frame
	_check(panel.tabs.get_tab_title(2)=="Интерфейс","interface tab exists alongside controls")
	panel.hud_color_button.color=Color("80c0ff")
	panel.hud_brightness_slider.value=150
	panel.backdrop_selector.select(1)
	panel._update_preview()
	_check(panel.preview_value.get_theme_color("font_color").b>0.95,"preview responds to brightness")
	_check(panel.preview_image.texture.resource_path.ends_with("dark.png"),"dark artwork selected")
	panel.backdrop_selector.select(2)
	panel._update_preview()
	_check(panel.preview_image.texture.resource_path.ends_with("winter.png"),"winter artwork selected")
	panel.backdrop_toggle.button_pressed=true
	panel.backdrop_color_button.color=Color("243544")
	panel.backdrop_opacity_slider.value=55
	panel._update_preview()
	_check(panel.preview_panels[0].get_theme_stylebox("panel") is StyleBoxFlat,"preview backing enabled")
	_check(panel.preview_cartridges.visible and panel.preview_ammo_total.text=="Запас 24","default ammo preview uses icons and reserve")
	panel.ammo_total_toggle.button_pressed=false
	_check(panel.preview_cartridges.visible and not panel.preview_ammo_total.visible,"total toggle only hides the total")
	panel.ammo_icons_toggle.button_pressed=false
	_check(not panel.preview_ammo.visible,"both toggles hide the preview ammo block")
	panel.ammo_total_toggle.button_pressed=true
	panel.ammo_seconds_number.value=5.5
	panel._apply_hud()
	_check(options.hud_color==Color("80c0ff") and is_equal_approx(options.hud_brightness,1.5),"HUD settings applied")
	_check(options.hud_backdrop_enabled and is_equal_approx(options.hud_backdrop_opacity,.55),"backing applied")
	var saved=OPTIONS.new()
	saved.settings_path=options.settings_path
	_check(saved.load_saved()==OK,"HUD settings reload")
	_check(saved.hud_color==options.hud_color and is_equal_approx(saved.hud_brightness,options.hud_brightness),"HUD settings persist")
	_check(saved.hud_backdrop_enabled and saved.hud_backdrop_color==options.hud_backdrop_color and is_equal_approx(saved.hud_backdrop_opacity,options.hud_backdrop_opacity),"backing persists")
	_check(not saved.hud_ammo_icons and saved.hud_ammo_total and is_equal_approx(saved.hud_ammo_seconds,5.5),"ammo settings persist")
	_check(not options.valid_hud_ammo(true,true,.5),"invalid ammo duration rejected")
	var game_hud=GAME_HUD.new()
	game_hud.display_options=options
	var heading=Label.new();var value=Label.new()
	game_hud.headings["weapon"]=heading
	game_hud.texts["weapon"]=value
	game_hud.bars["health"]=preload("res://scripts/core/hud_tactical_health_bar.gd").new()
	game_hud.bars["stamina"]=preload("res://scripts/core/hud_tactical_stamina_bar.gd").new()
	var runtime_panel:=PanelContainer.new()
	game_hud.blocks["weapon"]=runtime_panel
	game_hud._apply_palette()
	_check(value.get_theme_color("font_color")==options.effective_hud_color(),"runtime HUD uses selected color")
	_check(game_hud.bars.health.accent==options.effective_hud_color(),"health meter uses selected color")
	_check(runtime_panel.get_theme_stylebox("panel") is StyleBoxFlat,"runtime backing enabled")
	_check(options.apply_hud_preferences(Color.WHITE,3.0)==ERR_INVALID_PARAMETER,"invalid brightness rejected")
	_check(options.valid_hud_backdrop(true,Color.BLACK,1.0)==false,"invalid opacity rejected")
	for node in [heading,value,game_hud.bars.health,game_hud.bars.stamina,runtime_panel,game_hud.cartridges]: node.free()
	game_hud.free()
	panel.free()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(options.settings_path))
	print("HUD_INTERFACE_SMOKE ","PASS" if failures==0 else "FAIL %d" % failures)
	quit(0 if failures==0 else 1)

func _check(condition: bool,description: String) -> void:
	if not condition:
		failures+=1
		push_error(description)
