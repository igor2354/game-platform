extends Node3D

const U := 100.97598
var stage
var room := Rect2()
var lamp: StaticBody3D
var fixtures: Array[Dictionary] = []
var shade: Node2D
var settings_sample := Vector4.INF

func _ready() -> void:
	stage = get_parent()
	if not "map_id" in stage.geometry:
		room = CoreIndoorLighting.BOUNDS
		lamp = add_room(room,Vector2(6460,566))
	else:
		for interior in stage.geometry.fog_rooms:
			add_room(interior,Vector2(interior.get_center().x,interior.position.y+24))
	if fixtures.is_empty(): return
	var layer := CanvasLayer.new()
	layer.layer = 1
	add_child(layer)
	shade = RoomShade.new()
	shade.service = self
	layer.add_child(shade)

func add_room(interior: Rect2,at: Vector2) -> StaticBody3D:
	var fixture = preload("res://scripts/core/indoor_lamp_3d.gd").new()
	fixture.tuning = stage.combat.zombie_settings
	fixture.position = stage.geometry.point(at,-.35)
	add_child(fixture)
	fixtures.append({"room":interior,"lamp":fixture})
	return fixture

func reset() -> void:
	for fixture in fixtures: fixture.lamp.reset()

func vision_factors(observer: Vector3) -> Vector2:
	var profile = stage.combat.zombie_settings
	if not profile.lighting_enabled: return Vector2.ONE
	var point := Vector2(observer.x*U,760-observer.y*U)
	for fixture in fixtures:
		if not fixture.room.has_point(point): continue
		var energy := light_at(observer,fixture.lamp)
		return Vector2(lerpf(profile.dark_vision_range,1,energy),lerpf(profile.dark_vision_angle,1,energy))
	return Vector2.ONE

func light_at(point: Vector3, emitter: StaticBody3D = null) -> float:
	if emitter == null: emitter = lamp
	if emitter == null: return 1.0
	var profile = stage.combat.zombie_settings
	var radius: float = profile.lamp_radius/U
	var distance := point.distance_to(emitter.position)
	var lamp_energy: float = profile.lamp_intensity*(1-smoothstep(radius*.65,radius,distance)) if emitter.hp>0 else 0.0
	return clampf(profile.indoor_ambient+lamp_energy,0,1)

func _process(_dt: float) -> void:
	if fixtures.is_empty():
		return
	var p = stage.combat.zombie_settings
	var sample := Vector4(p.lamp_radius,p.lamp_intensity,float(p.lighting_enabled),p.lamp_health)
	if sample != settings_sample:
		settings_sample = sample
		for fixture in fixtures: fixture.lamp.refresh()
	shade.visible = p.lighting_enabled
	if shade.visible:
		shade.queue_redraw()

class RoomShade extends Node2D:
	var service
	func _draw() -> void:
		var stage = service.stage
		var viewport := get_viewport_rect()
		for fixture in service.fixtures:
			var room: Rect2 = fixture.room
			var corners := PackedVector2Array([room.position,Vector2(room.end.x,room.position.y),room.end,Vector2(room.position.x,room.end.y)])
			var projected := Rect2(stage.camera.unproject_position(stage.geometry.point(corners[0])),Vector2.ZERO)
			for corner in corners: projected = projected.expand(stage.camera.unproject_position(stage.geometry.point(corner)))
			if projected.intersects(viewport): paint_room(room,fixture.lamp)
	func paint_room(room: Rect2,emitter: StaticBody3D) -> void:
		var stage = service.stage
		# A small fixed grid renders light falloff on the room's gameplay plane.
		for row in 3:
			for col in 12:
				var step := room.size/Vector2(12,3)
				var corner := room.position+Vector2(col,row)*step
				var a: Vector3 = stage.geometry.point(corner)
				var b: Vector3 = stage.geometry.point(corner+Vector2(step.x,0))
				var c: Vector3 = stage.geometry.point(corner+step)
				var d: Vector3 = stage.geometry.point(corner+Vector2(0,step.y))
				var light: float = service.light_at((a+c)*.5,emitter)
				draw_colored_polygon(PackedVector2Array([stage.camera.unproject_position(a),stage.camera.unproject_position(b),stage.camera.unproject_position(c),stage.camera.unproject_position(d)]),Color(.02,.025,.04,(1-light)*.64))
