class_name CoreBulletTime3D
extends Node

signal activated(kind: String)
signal rejected(kind: String, reason: String)
signal finished(kind: String)

const SAVE_PATH := "user://core_bullet_time_3d.cfg"
const KINDS := ["critical_head", "critical_body", "qte", "adrenaline", "finisher", "cinematic", "last_dodge", "manual"]
const DEFAULTS := {
	"critical_head": {"enabled": true, "chance": .35, "duration_min": .4, "duration_max": .7, "scale": .28, "cooldown": 12.0, "priority": 20},
	"critical_body": {"enabled": true, "chance": .20, "duration_min": .3, "duration_max": .6, "scale": .35, "cooldown": 12.0, "priority": 15},
	"qte": {"enabled": true, "chance": 1.0, "duration_min": 1.5, "duration_max": 1.5, "scale": .35, "cooldown": 0.0, "priority": 100},
	"adrenaline": {"enabled": true, "chance": 1.0, "duration_min": .8, "duration_max": .8, "scale": .35, "cooldown": 45.0, "priority": 80},
	"finisher": {"enabled": true, "chance": .6, "duration_min": .4, "duration_max": .8, "scale": .25, "cooldown": 8.0, "priority": 50},
	"cinematic": {"enabled": true, "chance": 1.0, "duration_min": 1.0, "duration_max": 2.0, "scale": .3, "cooldown": 0.0, "priority": 90},
	"last_dodge": {"enabled": true, "chance": .5, "duration_min": .4, "duration_max": .6, "scale": .35, "cooldown": 10.0, "priority": 30},
	"manual": {"enabled": true, "chance": 1.0, "duration_min": 2.5, "duration_max": 2.5, "scale": .4, "cooldown": 6.0, "priority": 60},
}

var stage: Node3D
var enabled := true
var profiles: Dictionary = DEFAULTS.duplicate(true)
var global_cooldown := 45.0
var min_scale := .08
var enter_seconds := .08
var exit_seconds := .18
var health_threshold := .2
var resource_max := 3.0
var resource_drain := 1.0
var resource_recharge := .25
var resource_minimum := .5
var resource := 3.0
var hitstop_enabled := true
var hitstop_scale := .08
var hitstop_seconds := .05
var visual_dim := .06
var camera_zoom := .025
var visual_rect: ColorRect
var active_kind := ""
var active_left := 0.0
var hitstop_left := 0.0
var local_hitstop_left := 0.0
var projectile_time_weight := .45
var audio_pitch_weight := .40
var player_time_weight := .8
var enemy_time_weight := 1.0
var manual_feedback := false
var manual_feedback_until := 0
var current_scale := 1.0
var last_event := ""
var last_rejection := ""
var activations := 0
var last_trigger: Dictionary = {}
var recent: Array[float] = []
var max_per_minute := 3
var _last_health_ratio := 1.0
var _last_ticks := 0

func _ready() -> void:
	stage = get_parent()
	process_mode = Node.PROCESS_MODE_ALWAYS
	_last_ticks = Time.get_ticks_usec()
	Engine.time_scale = 1.0
	if stage.load_user_settings: load_saved(stage.bullet_time_settings_path)
	resource = resource_max
	var visuals := CanvasLayer.new()
	visuals.layer = 9
	add_child(visuals)
	visual_rect = ColorRect.new()
	visual_rect.color = Color(0.08, 0.11, 0.14, 0.0)
	visual_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	visual_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	visuals.add_child(visual_rect)
	_last_health_ratio = stage.player.health / maxf(1.0, stage.player.maximum_health())

func _exit_tree() -> void:
	Engine.time_scale = 1.0

func _process(_delta: float) -> void:
	var now := Time.get_ticks_usec()
	var dt := minf(.1, float(now - _last_ticks) / 1000000.0)
	_last_ticks = now
	if not enabled or stage.paused or stage.player.health <= 0:
		if active_kind != "": cancel()
		return
	var ratio: float = stage.player.health / maxf(1.0, stage.player.maximum_health())
	if _last_health_ratio > health_threshold and ratio <= health_threshold and ratio > 0:
		request("adrenaline", "Порог здоровья")
	_last_health_ratio = ratio
	if active_kind == "manual":
		resource = maxf(0.0, resource - resource_drain * dt)
		if resource <= 0.0: end_active()
	else:
		resource = minf(resource_max, resource + resource_recharge * dt)
	if active_kind != "":
		active_left -= dt
		if active_left <= 0.0: end_active()
	if hitstop_left > 0.0: hitstop_left = maxf(0.0, hitstop_left - dt)
	local_hitstop_left = maxf(0.0,local_hitstop_left-dt)
	var target := 1.0
	if active_kind != "": target = maxf(min_scale, float(profiles[active_kind].scale))
	if hitstop_left > 0.0: target = minf(target, maxf(min_scale, hitstop_scale))
	var transition := enter_seconds if target < current_scale else exit_seconds
	current_scale = move_toward(current_scale, target, dt / maxf(.001, transition))
	Engine.time_scale = clampf(current_scale, min_scale, 1.0)
	if is_instance_valid(visual_rect):
		var tint := Color(.22,.07,.06) if active_kind in ["qte","adrenaline"] else Color(.08,.11,.14)
		tint.a = clampf(visual_dim,0.0,.25)*(1.0-current_scale)
		visual_rect.color = tint

func request(kind: String, reason := "", force := false) -> bool:
	last_event = kind
	var now := Time.get_ticks_msec() / 1000.0
	var why := ""
	if not enabled: why = "Система выключена"
	elif not profiles.has(kind): why = "Неизвестное событие"
	elif not profiles[kind].enabled: why = "Профиль выключен"
	elif stage.paused or stage.player.health <= 0: why = "Пауза или смерть"
	elif kind == "manual" and resource < manual_minimum_charge() and not force: why = "Недостаточно ресурса"
	elif active_kind == kind and not force: why = "Уже активно"
	elif active_kind != "" and int(profiles[kind].priority) <= int(profiles[active_kind].priority) and not force: why = "Приоритет текущего эффекта"
	elif not force and cooldown_remaining(kind, now) > 0.0: why = "Кулдаун события"
	elif not force and kind not in ["qte", "cinematic", "manual"] and now - float(last_trigger.get("automatic", -10000.0)) < global_cooldown: why = "Общий кулдаун"
	else:
		while not recent.is_empty() and now - recent[0] > 60.0: recent.pop_front()
		if not force and kind not in ["qte", "cinematic", "manual"] and recent.size() >= max_per_minute: why = "Лимит за минуту"
		elif not force and randf() > float(profiles[kind].chance): why = "Вероятность"
	if why != "":
		last_rejection = "%s: %s" % [kind, why]
		rejected.emit(kind, why)
		return false
	if active_kind != "": finished.emit(active_kind)
	active_kind = kind
	active_left = randf_range(minf(profiles[kind].duration_min, profiles[kind].duration_max), maxf(profiles[kind].duration_min, profiles[kind].duration_max))
	last_trigger[kind] = now
	if kind not in ["qte", "cinematic", "manual"]:
		last_trigger["automatic"] = now
		recent.append(now)
	activations += 1
	activated.emit(kind)
	return true

func trigger_hitstop() -> void:
	if enabled and hitstop_enabled and not stage.paused:
		hitstop_left = maxf(hitstop_left, hitstop_seconds)

func trigger_local_hitstop() -> void:
	if enabled and hitstop_enabled and not stage.paused: local_hitstop_left = hitstop_seconds

func projectile_delta(delta: float) -> float:
	return delta*lerpf(1.0,current_scale,projectile_time_weight)*(maxf(min_scale,hitstop_scale) if local_hitstop_left>0 else 1.0)

func audio_pitch() -> float:
	return lerpf(1.0,current_scale,audio_pitch_weight)

func actor_factor(is_player: bool) -> float:
	var participation := player_time_weight if is_player else enemy_time_weight
	return lerpf(1.0,current_scale,participation)/maxf(.02,current_scale)

func cooldown_remaining(kind: String, now: float) -> float:
	return maxf(0.0, float(profiles[kind].cooldown) - (now - float(last_trigger.get(kind, -10000.0))))

func manual_minimum_charge() -> float:
	return clampf(resource_minimum, .001, resource_max)

func manual_wait_seconds() -> float:
	if not enabled or not profiles.manual.enabled: return INF
	var effect_time := 0.0
	var charge_when_free := resource
	if active_kind == "manual":
		effect_time = minf(active_left, resource / resource_drain) if resource_drain > 0.0 else active_left
		charge_when_free -= effect_time * resource_drain
	elif active_kind != "" and int(profiles.manual.priority) <= int(profiles[active_kind].priority):
		effect_time = active_left
		charge_when_free = minf(resource_max, resource + effect_time * resource_recharge)
	var deficit := maxf(0.0, manual_minimum_charge() - charge_when_free)
	if deficit > 0.0 and resource_recharge <= 0.0: return INF
	var recharge_time := deficit / resource_recharge if deficit > 0.0 else 0.0
	return maxf(effect_time + recharge_time, cooldown_remaining("manual", Time.get_ticks_msec() / 1000.0))

func begin_manual() -> bool:
	var started := request("manual", "Ручная активация")
	manual_feedback = not started and manual_wait_seconds() > 0.0
	manual_feedback_until = Time.get_ticks_msec() + 2000 if manual_feedback else 0
	return started

func manual_feedback_text() -> String:
	if not manual_feedback: return ""
	var wait := manual_wait_seconds()
	if is_finite(wait) and wait > 0.0:
		return "До активации %d с" % ceili(wait)
	if is_inf(wait) and Time.get_ticks_msec() < manual_feedback_until:
		return "Выключено" if not enabled or not profiles.manual.enabled else "Заряд не восстанавливается"
	manual_feedback = false
	return ""

func end_active() -> void:
	if active_kind != "": finished.emit(active_kind)
	active_kind = ""
	active_left = 0.0

func cancel() -> void:
	end_active()
	manual_feedback = false
	hitstop_left = 0.0
	local_hitstop_left = 0.0
	current_scale = 1.0
	Engine.time_scale = 1.0
	if is_instance_valid(visual_rect): visual_rect.color.a = 0.0

func as_dictionary() -> Dictionary:
	return {"enabled": enabled, "profiles": profiles.duplicate(true), "global_cooldown": global_cooldown, "min_scale": min_scale, "enter_seconds": enter_seconds, "exit_seconds": exit_seconds, "health_threshold": health_threshold, "resource_max": resource_max, "resource_drain": resource_drain, "resource_recharge": resource_recharge, "resource_minimum": resource_minimum, "hitstop_enabled": hitstop_enabled, "hitstop_scale": hitstop_scale, "hitstop_seconds": hitstop_seconds, "max_per_minute": max_per_minute, "visual_dim": visual_dim, "camera_zoom": camera_zoom,"projectile_time_weight":projectile_time_weight,"audio_pitch_weight":audio_pitch_weight,"player_time_weight":player_time_weight,"enemy_time_weight":enemy_time_weight}

func apply_values(values: Dictionary) -> void:
	for key in as_dictionary():
		if key == "profiles": continue
		if values.has(key) and typeof(values[key]) == typeof(get(key)): set(key, values[key])
	for kind in KINDS:
		if not values.get("profiles", {}).has(kind): continue
		for key in DEFAULTS[kind]:
			var value = values.profiles[kind].get(key)
			if typeof(value) == typeof(DEFAULTS[kind][key]): profiles[kind][key] = value
		profiles[kind].chance = clampf(profiles[kind].chance, 0.0, 1.0)
		profiles[kind].duration_min = clampf(profiles[kind].duration_min, .05, 5.0)
		profiles[kind].duration_max = clampf(profiles[kind].duration_max, .05, 5.0)
		profiles[kind].scale = clampf(profiles[kind].scale, .02, 1.0)
		profiles[kind].cooldown = clampf(profiles[kind].cooldown, 0.0, 120.0)
		profiles[kind].priority = clampi(profiles[kind].priority, 0, 200)
	min_scale = clampf(min_scale, .02, 1.0)
	global_cooldown = clampf(global_cooldown, 0.0, 120.0)
	enter_seconds = clampf(enter_seconds, .01, 2.0)
	exit_seconds = clampf(exit_seconds, .01, 2.0)
	health_threshold = clampf(health_threshold, .01, .3)
	hitstop_seconds = clampf(hitstop_seconds, .01, .2)
	hitstop_scale = clampf(hitstop_scale, .02, 1.0)
	visual_dim = clampf(visual_dim, 0.0, .25)
	camera_zoom = clampf(camera_zoom, 0.0, .08)
	projectile_time_weight = clampf(projectile_time_weight,0,1)
	audio_pitch_weight = clampf(audio_pitch_weight,0,1)
	player_time_weight = clampf(player_time_weight,0,1)
	enemy_time_weight = clampf(enemy_time_weight,0,1)
	max_per_minute = clampi(max_per_minute, 0, 20)
	resource_max = maxf(.1, resource_max)
	resource_drain = maxf(0.0, resource_drain)
	resource_recharge = maxf(0.0, resource_recharge)
	resource = minf(resource, resource_max)
	if not enabled: cancel()

func reset_defaults() -> void:
	profiles = DEFAULTS.duplicate(true)
	enabled = true
	global_cooldown = 45.0
	min_scale = .08
	enter_seconds = .08
	exit_seconds = .18
	health_threshold = .2
	resource_max = 3.0
	resource_drain = 1.0
	resource_recharge = .25
	resource_minimum = .5
	hitstop_enabled = true
	hitstop_scale = .08
	hitstop_seconds = .05
	visual_dim = .06
	camera_zoom = .025
	projectile_time_weight = .45
	audio_pitch_weight = .40
	player_time_weight = .80
	enemy_time_weight = 1.0
	max_per_minute = 3
	resource = resource_max
	cancel()

func save_saved(path := SAVE_PATH) -> Error:
	var config := ConfigFile.new()
	for key in as_dictionary(): config.set_value("bullet_time", key, as_dictionary()[key])
	return config.save(path)

func load_saved(path := SAVE_PATH) -> Error:
	var config := ConfigFile.new()
	var result := config.load(path)
	if result != OK: return result
	var values := {}
	for key in as_dictionary(): values[key] = config.get_value("bullet_time", key, get(key))
	apply_values(values)
	return OK
