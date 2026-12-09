extends Control

const FADE_SECONDS := .24
const MEMORY_FADE_SECONDS := .9
const PITCH := Vector2(9, 20)
var accent := Color.WHITE
var weapon_id := ""
var rounds := 0
var remembered := false
var details_left := 0.0
var last_shot_tick := -1
var fast_intervals := 0
var counted_shots := 0
var memory_fade_left := 0.0
var ejected: Dictionary[int, float] = {}
var preview_count := -1

func clear_memory() -> void:
	if remembered or not ejected.is_empty(): queue_redraw()
	remembered = false
	details_left = 0.0
	last_shot_tick = -1
	fast_intervals = 0
	counted_shots = 0
	memory_fade_left = 0.0
	ejected.clear()

func inspect(id: String, magazine: int, total_seconds: float) -> void:
	clear_memory()
	weapon_id = id
	rounds = magazine
	remembered = magazine > 0
	details_left = total_seconds
	queue_redraw()

func record_shot(id: String, capacity: int, tick: int, settings: CoreCameraSettings) -> void:
	if not remembered or id != weapon_id or memory_fade_left > 0.0 or not settings.hud_ammo_memory_enabled:
		return
	counted_shots += 1
	var rpm_limit := settings.hud_ammo_memory_rpm * sqrt(30.0 / maxf(30.0,capacity))
	if last_shot_tick >= 0:
		var elapsed := float(tick-last_shot_tick) / Engine.physics_ticks_per_second
		fast_intervals = fast_intervals+1 if elapsed+.000001 < 60.0/rpm_limit else 0
	last_shot_tick = tick
	var shot_limit := settings.hud_ammo_memory_rounds
	if fast_intervals>=settings.hud_ammo_memory_intervals or (capacity>shot_limit and counted_shots>shot_limit):
		memory_fade_left = MEMORY_FADE_SECONDS

func advance(id: String, magazine: int, valid: bool, dt: float) -> void:
	if id != weapon_id or magazine != rounds or not ejected.is_empty(): queue_redraw()
	details_left = maxf(0.0, details_left - dt)
	for slot in ejected.keys():
		ejected[slot] -= dt
		if ejected[slot] <= 0.0: ejected.erase(slot)
	if not valid or id != weapon_id or magazine > rounds:
		clear_memory()
	elif remembered and magazine < rounds:
		for slot in range(magazine, rounds):
			ejected[slot] = FADE_SECONDS
		if magazine == 0:
			remembered = false
			memory_fade_left = 0.0
	if memory_fade_left > 0.0:
		memory_fade_left = maxf(0.0, memory_fade_left - dt)
		if memory_fade_left <= 0.0: remembered = false
		queue_redraw()
	weapon_id = id
	rounds = magazine

func display_rounds(count: int, editing: bool, enabled := true) -> void:
	var slots := count if editing or remembered else 0
	for slot in ejected:
		slots = maxi(slots, slot + 1)
	var columns := maxi(1, floori(maxf(size.x,custom_minimum_size.x) / PITCH.x))
	var height := ceilf(float(slots) / columns) * PITCH.y
	if custom_minimum_size.y != height: custom_minimum_size.y = height
	visible = enabled and slots > 0
	var sample := count if editing else -1
	if sample != preview_count:
		preview_count = sample
		queue_redraw()

func _draw() -> void:
	var columns := maxi(1, floori(size.x / PITCH.x))
	var count := preview_count if preview_count >= 0 else rounds if remembered else 0
	var opacity := 1.0
	if preview_count < 0 and memory_fade_left > 0.0:
		opacity = smoothstep(0.0, MEMORY_FADE_SECONDS, memory_fade_left)
	for slot in count:
		draw_cartridge(Vector2(slot % columns, floori(float(slot) / columns)) * PITCH, opacity)
	if preview_count >= 0: return
	for slot in ejected:
		var age := 1.0 - ejected[slot] / FADE_SECONDS
		draw_cartridge(Vector2(slot % columns, floori(float(slot) / columns)) * PITCH - Vector2(0, age * 4.0), (1.0 - age) * maxf(.18, opacity))

func draw_cartridge(position_at: Vector2, opacity: float) -> void:
	var short_round := weapon_id in ["m1911", "mp40"]
	var top := 4.0 if short_round else 1.0
	var shoulder := 9.0 if short_round else 7.0
	var vertices := PackedVector2Array([
		Vector2(1, 17), Vector2(1, shoulder + 1), Vector2(2, shoulder),
		Vector2(2, top + 2), Vector2(3.5, top), Vector2(5, top + 2),
		Vector2(5, shoulder), Vector2(6, shoulder + 1), Vector2(6, 17)
	])
	for i in vertices.size(): vertices[i] += position_at
	draw_colored_polygon(vertices, Color(accent, opacity))
	vertices.append(vertices[0])
	draw_polyline(vertices, Color(.04, .045, .05, opacity * .85), 1.0, true)
	draw_line(position_at + Vector2(1, 15), position_at + Vector2(6, 15), Color(accent.darkened(.44), opacity))
