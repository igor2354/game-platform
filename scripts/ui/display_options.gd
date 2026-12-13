extends RefCounted
signal changed
var settings_path := "user://display.cfg"
var resolution := Vector2i.ZERO # Native/automatic; keeps existing rendering by default.
var fullscreen := true
var hip_sensitivity := 1.0
var ads_sensitivity := 1.0
const FPS_CEILING:=200
var fps_limit := 0 # Zero uses the global 200 FPS ceiling.
var show_fps:=false
var hud_color := Color("eee5d3")
var hud_brightness := 1.0
var hud_backdrop_enabled := false
var hud_backdrop_color := Color("080d11")
var hud_backdrop_opacity := 0.45
var hud_ammo_icons := true
var hud_ammo_total := true
var hud_ammo_seconds := 2.8

var tree: SceneTree
static func access(scene_tree: SceneTree,read_saved := true):
	var instance = scene_tree.root.get_meta("ubershrike_display_options") if scene_tree.root.has_meta("ubershrike_display_options") else null
	if instance == null:
		instance = load("res://scripts/ui/display_options.gd").new()
		instance.tree = scene_tree
		Engine.max_fps=instance.effective_fps_limit()
		scene_tree.root.set_meta("ubershrike_display_options",instance)
		var counter=preload("res://scripts/ui/fps_counter.gd").new();counter.name="FpsCounter";counter.options=instance
		scene_tree.root.add_child.call_deferred(counter)
		if read_saved and DisplayServer.get_name() != "headless" and instance.load_saved() == OK: instance.apply_window()
	return instance

func load_saved() -> Error:
	var config := ConfigFile.new()
	var result := config.load(settings_path)
	if result != OK: return result
	var width = config.get_value("display","width",0)
	var height = config.get_value("display","height",0)
	var full = config.get_value("display","fullscreen",true)
	var hip = config.get_value("input","hip_sensitivity",1.0)
	var ads = config.get_value("input","ads_sensitivity",1.0)
	var cap = config.get_value("display","fps_limit",0)
	var counter = config.get_value("display","show_fps",false)
	var saved_hud_color = config.get_value("interface","hud_color",Color("eee5d3"))
	var saved_hud_brightness = config.get_value("interface","hud_brightness",1.0)
	var saved_backdrop_enabled = config.get_value("interface","hud_backdrop_enabled",false)
	var saved_backdrop_color = config.get_value("interface","hud_backdrop_color",Color("080d11"))
	var saved_backdrop_opacity = config.get_value("interface","hud_backdrop_opacity",0.45)
	var ammo_icons = config.get_value("interface","hud_ammo_icons",true)
	var ammo_total = config.get_value("interface","hud_ammo_total",true)
	var ammo_seconds = config.get_value("interface","hud_ammo_seconds",2.8)
	if not counter is bool:return ERR_INVALID_DATA
	if not cap is int or cap<0 or cap>500:return ERR_INVALID_DATA
	if not width is int or not height is int or not full is bool: return ERR_INVALID_DATA
	if not valid_size(Vector2i(width,height)): return ERR_INVALID_DATA
	if not (hip is float or hip is int) or not (ads is float or ads is int): return ERR_INVALID_DATA
	if not valid_sensitivity(hip) or not valid_sensitivity(ads): return ERR_INVALID_DATA
	if not valid_hud_preferences(saved_hud_color,saved_hud_brightness): return ERR_INVALID_DATA
	if not valid_hud_backdrop(saved_backdrop_enabled,saved_backdrop_color,saved_backdrop_opacity): return ERR_INVALID_DATA
	if not valid_hud_ammo(ammo_icons,ammo_total,ammo_seconds): return ERR_INVALID_DATA
	resolution = Vector2i(width,height)
	fullscreen = full
	hip_sensitivity = hip
	ads_sensitivity = ads
	fps_limit=mini(cap,FPS_CEILING) # Accept old 201–500 settings without exceeding the new ceiling.
	show_fps=counter
	hud_color=Color(saved_hud_color.r,saved_hud_color.g,saved_hud_color.b,1.0)
	hud_brightness=float(saved_hud_brightness)
	hud_backdrop_enabled=saved_backdrop_enabled
	hud_backdrop_color=Color(saved_backdrop_color.r,saved_backdrop_color.g,saved_backdrop_color.b,1.0)
	hud_backdrop_opacity=float(saved_backdrop_opacity)
	hud_ammo_icons=ammo_icons
	hud_ammo_total=ammo_total
	hud_ammo_seconds=float(ammo_seconds)
	return OK

func valid_size(value: Vector2i) -> bool:
	return value == Vector2i.ZERO or (value.x >= 960 and value.y >= 540 and value.x <= 7680 and value.y <= 4320)

func select(value: Vector2i,full: bool) -> Error:
	return apply_preferences(value,full,hip_sensitivity,ads_sensitivity)

func valid_sensitivity(value: float) -> bool:
	return is_finite(value) and value >= .1 and value <= 3.0

func aim_sensitivity(aiming: bool) -> float:
	return ads_sensitivity if aiming else hip_sensitivity

func apply_sensitivity(hip: float, ads: float) -> Error:
	if not valid_sensitivity(hip) or not valid_sensitivity(ads): return ERR_INVALID_PARAMETER
	var previous := Vector2(hip_sensitivity,ads_sensitivity)
	hip_sensitivity = hip
	ads_sensitivity = ads
	var result := _save_settings()
	if result!=OK:
		hip_sensitivity = previous.x
		ads_sensitivity = previous.y
	return result

func valid_hud_preferences(color: Variant,brightness: Variant) -> bool:
	if not color is Color or not (brightness is float or brightness is int): return false
	if not is_finite(float(brightness)) or brightness < .25 or brightness > 2.0: return false
	return color.r >= 0.0 and color.r <= 1.0 and color.g >= 0.0 and color.g <= 1.0 and color.b >= 0.0 and color.b <= 1.0

func effective_hud_color() -> Color:
	return Color(minf(hud_color.r*hud_brightness,1.0),minf(hud_color.g*hud_brightness,1.0),minf(hud_color.b*hud_brightness,1.0),1.0)

func valid_hud_backdrop(enabled: Variant,color: Variant,opacity: Variant) -> bool:
	if not enabled is bool or not color is Color or not (opacity is float or opacity is int): return false
	if not is_finite(float(opacity)) or opacity < 0.0 or opacity > 0.85: return false
	return color.r >= 0.0 and color.r <= 1.0 and color.g >= 0.0 and color.g <= 1.0 and color.b >= 0.0 and color.b <= 1.0

func valid_hud_ammo(icons: Variant,total: Variant,seconds: Variant) -> bool:
	return icons is bool and total is bool and (seconds is float or seconds is int) and is_finite(float(seconds)) and seconds>=1.0 and seconds<=10.0

func apply_hud_preferences(color: Color,brightness: float,backdrop_enabled: bool=false,backdrop_color: Color=Color("080d11"),backdrop_opacity: float=0.45,ammo: Dictionary={}) -> Error:
	if not valid_hud_preferences(color,brightness) or not valid_hud_backdrop(backdrop_enabled,backdrop_color,backdrop_opacity): return ERR_INVALID_PARAMETER
	var icons = ammo.get("icons",hud_ammo_icons)
	var total = ammo.get("total",hud_ammo_total)
	var seconds = ammo.get("seconds",hud_ammo_seconds)
	if not valid_hud_ammo(icons,total,seconds): return ERR_INVALID_PARAMETER
	hud_color=Color(color.r,color.g,color.b,1.0)
	hud_brightness=brightness
	hud_backdrop_enabled=backdrop_enabled
	hud_backdrop_color=Color(backdrop_color.r,backdrop_color.g,backdrop_color.b,1.0)
	hud_backdrop_opacity=backdrop_opacity
	hud_ammo_icons=icons
	hud_ammo_total=total
	hud_ammo_seconds=float(seconds)
	changed.emit()
	return _save_settings()

func apply_preferences(value: Vector2i,full: bool,hip: float,ads: float,cap: int=-1,counter_visible: Variant=null) -> Error:
	if counter_visible!=null and not counter_visible is bool:return ERR_INVALID_PARAMETER
	if cap< -1 or cap>FPS_CEILING:return ERR_INVALID_PARAMETER
	if not valid_size(value) or not valid_sensitivity(hip) or not valid_sensitivity(ads): return ERR_INVALID_PARAMETER
	resolution = value
	fullscreen = full
	hip_sensitivity = hip
	ads_sensitivity = ads
	if cap>=0:fps_limit=cap
	if counter_visible!=null:show_fps=counter_visible
	apply_window()
	return _save_settings()

func _save_settings() -> Error:
	var config := ConfigFile.new()
	config.set_value("display","width",resolution.x)
	config.set_value("display","height",resolution.y)
	config.set_value("display","fullscreen",fullscreen)
	config.set_value("display","fps_limit",fps_limit)
	config.set_value("display","show_fps",show_fps)
	config.set_value("input","hip_sensitivity",hip_sensitivity)
	config.set_value("input","ads_sensitivity",ads_sensitivity)
	config.set_value("interface","hud_color",hud_color)
	config.set_value("interface","hud_brightness",hud_brightness)
	config.set_value("interface","hud_backdrop_enabled",hud_backdrop_enabled)
	config.set_value("interface","hud_backdrop_color",hud_backdrop_color)
	config.set_value("interface","hud_backdrop_opacity",hud_backdrop_opacity)
	config.set_value("interface","hud_ammo_icons",hud_ammo_icons)
	config.set_value("interface","hud_ammo_total",hud_ammo_total)
	config.set_value("interface","hud_ammo_seconds",hud_ammo_seconds)
	return config.save(settings_path)

func effective_fps_limit() -> int:
	return FPS_CEILING if fps_limit<=0 else mini(fps_limit,FPS_CEILING)

func apply_window() -> void:
	Engine.max_fps=effective_fps_limit()
	if DisplayServer.get_name() != "headless":
		var window := tree.root
		window.mode = Window.MODE_FULLSCREEN if fullscreen else Window.MODE_WINDOWED
		if not fullscreen:
			var usable := DisplayServer.screen_get_usable_rect(window.current_screen)
			var requested := resolution if resolution != Vector2i.ZERO else Vector2i(1280,720)
			window.size = requested.min((usable.size-Vector2i(24,64)).max(Vector2i(960,540)))
			window.position = usable.position+(usable.size-window.size)/2
	changed.emit()

func render_limit() -> Vector2i:
	return resolution

func toggle_fullscreen() -> void:
	fullscreen = tree.root.mode not in [Window.MODE_FULLSCREEN,Window.MODE_EXCLUSIVE_FULLSCREEN]
	apply_window() # F11 is temporary; persistence is explicit via Apply in settings.
