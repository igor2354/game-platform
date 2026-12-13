extends Node3D

const U := 100.97598
var stage
var canvas: Node2D
var explored := {}
var cells := {}
var targets: Array = []
var warnings: Array[String] = []
var build_usec := 0
var update_usec := 0
var rays_last_update := 0
var visible_targets := 0
var masked_cells := 0
var clock := 0.0
var cell_size := 0.0
var cached_auto := false
var cached_room_depth := 0.0
var origin := Vector3.ZERO
var distances := PackedFloat32Array()
var front := Vector2.RIGHT
var current := false

func _ready() -> void:
	stage = get_parent()
	var layer := CanvasLayer.new()
	layer.layer = 2
	add_child(layer)
	canvas = FogCanvas.new()
	canvas.fog = self
	layer.add_child(canvas)
	rebuild()

func rebuild() -> void:
	var start := Time.get_ticks_usec()
	cell_size = stage.camera_settings.fog_cell_size/U
	cached_auto = stage.camera_settings.fog_auto_interiors
	cached_room_depth = stage.camera_settings.fog_room_depth
	cells.clear()
	var rooms: Array[Rect2] = stage.geometry.fog_rooms.duplicate()
	if cached_auto:
		for roof in stage.geometry.map_rects:
			if roof.size.x < 1.6*U or roof.size.y > .55*U:
				continue
			for floor in stage.geometry.map_rects:
				var depth: float = floor.position.y-roof.end.y
				if depth < 1.5*U or depth > stage.camera_settings.fog_room_depth*U:
					continue
				var left: float = maxf(roof.position.x,floor.position.x)
				var right: float = minf(roof.end.x,floor.end.x)
				if right-left < 1.6*U:
					continue
				if has_wall(left,roof.end.y,floor.position.y) and has_wall(right,roof.end.y,floor.position.y):
					rooms.append(Rect2(left,roof.end.y,right-left,depth))
					break
	for room in rooms:
		var a := Vector2(room.position.x/U,(760-room.end.y)/U)
		var b := Vector2(room.end.x/U,(760-room.position.y)/U)
		for y in range(floori(a.y/cell_size),ceili(b.y/cell_size)):
			for x in range(floori(a.x/cell_size),ceili(b.x/cell_size)):
				var square := Rect2(Vector2(x,y)*cell_size,Vector2.ONE*cell_size)
				cells[Vector2i(x,y)] = square.intersection(Rect2(a,b-a))
	build_usec = Time.get_ticks_usec()-start

func has_wall(x: float, top: float, bottom: float) -> bool:
	for wall in stage.geometry.map_rects:
		if wall.size.x <= .7*U and wall.size.y >= (bottom-top)*.65 and x >= wall.position.x-.25*U and x <= wall.end.x+.25*U and wall.position.y <= top+.65*U and wall.end.y >= bottom-1.0*U:
			return true
	return false

func reset() -> void:
	explored.clear()
	clock = 0
	apply_settings()

func apply_settings() -> void:
	var changed_size: bool = not is_equal_approx(cell_size,stage.camera_settings.fog_cell_size/U)
	if changed_size:
		explored.clear()
	if changed_size or cached_auto != stage.camera_settings.fog_auto_interiors or not is_equal_approx(cached_room_depth,stage.camera_settings.fog_room_depth):
		rebuild()
	if not stage.camera_settings.fog_enabled:
		for target in targets:
			if is_instance_valid(target):
				target.show()
		for fragment in get_tree().get_nodes_in_group("anatomical_fragments_3d"):
			if fragment.get_parent()==stage: fragment.show()
		current = false
		canvas.queue_redraw()
	else:
		clock = 1

func _process(_dt: float) -> void:
	if current:
		canvas.queue_redraw()

func _physics_process(dt: float) -> void:
	var settings = stage.camera_settings
	if not settings.fog_enabled:
		if current:
			apply_settings()
		return
	if stage.paused:
		return
	clock += dt
	if clock < 1.0/settings.fog_update_hz:
		return
	clock = 0
	update_fog()

func update_fog() -> void:
	var start := Time.get_ticks_usec()
	var p = stage.player
	var profile = stage.camera_settings
	origin = p.global_position+Vector3.UP*(p.capsule.height*.86)
	if p.model.death_ragdoll.active:
		for body in p.model.death_ragdoll.bodies:
			if body.bone_name == "head":
				origin = body.global_position
				break
	origin.z = 0
	front = Vector2(stage.combat.aim_direction.x,stage.combat.aim_direction.y).normalized()
	var space := get_world_3d().direct_space_state
	var count := int(profile.fog_ray_count)
	distances.resize(count)
	rays_last_update = 0
	for i in count:
		var angle := TAU*i/count
		var direction := Vector2.from_angle(angle)
		var reach := range_at(direction)
		distances[i] = reach
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(origin,origin+Vector3(direction.x,direction.y,0)*reach,1|8))
		rays_last_update += 1
		if not hit.is_empty():
			distances[i] = origin.distance_to(hit.position)
	if profile.fog_interiors:
		var reach: float = maxf(profile.fog_near_range,maxf(profile.fog_front_range,profile.fog_rear_range))
		var center := Vector2(origin.x,origin.y)
		var lo := Vector2i(((center-Vector2.ONE*reach)/cell_size).floor())
		var hi := Vector2i(((center+Vector2.ONE*reach)/cell_size).ceil())
		for y in range(lo.y,hi.y):
			for x in range(lo.x,hi.x):
				var key := Vector2i(x,y)
				if cells.has(key) and not explored.has(key) and sampled_visible(cells[key].get_center()-center):
					explored[key] = true
	targets.assign(stage.combat.enemies)
	visible_targets = 0
	var budget := int(profile.fog_target_budget)
	for actor in targets:
		var visible_now := false
		var center: Vector3 = actor.global_position+Vector3.UP*.85
		var rag = actor.get_node("ZombieVisual").ragdoll
		if rag.active and not rag.bodies.is_empty():
			center = rag.bodies[0].global_position
		for offset in [Vector3.ZERO,Vector3.UP*.57,Vector3.DOWN*.53]:
			var destination: Vector3 = center+offset
			var delta := Vector2(destination.x-origin.x,destination.y-origin.y)
			if delta.length()>range_at(delta.normalized()) or budget<=0:
				continue
			budget -= 1
			rays_last_update += 1
			if space.intersect_ray(PhysicsRayQueryParameters3D.create(origin,destination,1|8)).is_empty():
				visible_now = true
				break
		actor.visible = visible_now
		if visible_now:
			visible_targets += 1
	for fragment in get_tree().get_nodes_in_group("anatomical_fragments_3d"):
		if fragment.get_parent()!=stage: continue
		var delta: Vector3 = fragment.global_position-origin
		fragment.visible = sampled_visible(Vector2(delta.x,delta.y))
	masked_cells = maxi(0,cells.size()-explored.size())
	update_usec = Time.get_ticks_usec()-start
	current = true

func range_at(direction: Vector2) -> float:
	var profile = stage.camera_settings
	var forward := front.dot(direction)
	var result: float = profile.fog_near_range
	if forward>=cos(deg_to_rad(profile.fog_front_angle*.5)):
		result = maxf(result,profile.fog_front_range)
	if -forward>=cos(deg_to_rad(profile.fog_rear_angle*.5)):
		result = maxf(result,profile.fog_rear_range)
	return result

func sampled_visible(delta: Vector2) -> bool:
	var index := posmod(roundi(delta.angle()/TAU*distances.size()),distances.size())
	return delta.length() <= distances[index]

class FogCanvas extends Node2D:
	var fog
	func _draw() -> void:
		if not fog.current:
			return
		var camera: Camera3D = fog.stage.camera
		var settings = fog.stage.camera_settings
		if settings.fog_interiors:
			var screen := get_viewport_rect().grow(8)
			for key in camera_cells(camera,screen):
				if fog.explored.has(key):
					continue
				var rect: Rect2 = fog.cells[key]
				var middle := rect.get_center()
				if not screen.has_point(camera.unproject_position(Vector3(middle.x,middle.y,0))):
					continue
				var p := rect.position
				var e := rect.end
				var polygon := PackedVector2Array()
				for point: Vector2 in [p,Vector2(e.x,p.y),e,Vector2(p.x,e.y)]:
					polygon.append(camera.unproject_position(Vector3(point.x,point.y,0)))
				draw_colored_polygon(polygon,Color(.045,.06,.085,settings.fog_unknown_opacity))
		if settings.fog_debug and fog.distances.size()>2:
			var outline := PackedVector2Array()
			for i in fog.distances.size()+1:
				var angle: float = TAU*i/fog.distances.size()
				var direction := Vector3(cos(angle),sin(angle),0)
				outline.append(camera.unproject_position(fog.origin+direction*fog.distances[i%fog.distances.size()]))
			draw_polyline(outline,Color("85eacc"),1.5,true)

	func camera_cells(camera: Camera3D,screen: Rect2) -> Array:
		var projected := Rect2()
		var first := true
		for corner in [screen.position,Vector2(screen.end.x,screen.position.y),screen.end,Vector2(screen.position.x,screen.end.y)]:
			var result: Variant = Plane(Vector3.BACK,0).intersects_ray(camera.project_ray_origin(corner),camera.project_ray_normal(corner))
			if not result is Vector3: return fog.cells.keys()
			var point := Vector2(result.x,result.y)
			projected = Rect2(point,Vector2.ZERO) if first else projected.expand(point)
			first = false
		var lo := Vector2i((projected.position/fog.cell_size).floor())-Vector2i.ONE
		var hi := Vector2i((projected.end/fog.cell_size).ceil())+Vector2i.ONE
		if (hi.x-lo.x)*(hi.y-lo.y)>fog.cells.size(): return fog.cells.keys()
		var result := []
		for y in range(lo.y,hi.y):
			for x in range(lo.x,hi.x):
				var key := Vector2i(x,y)
				if fog.cells.has(key): result.append(key)
		return result
