extends PanelContainer

signal close_requested
const CHUNK := 600.0
var stage
var area: Control
var visited := {}
var shapes: Array[Dictionary] = []
var discovered_shapes: Array[Dictionary] = []
var routes: Array[PackedVector2Array] = []
var bounds := Rect2()
var zoom := 1.0
var pan := Vector2.ZERO
var dragging := false
var campaign := false

func _ready() -> void:
	campaign = "map_id" in stage.geometry
	bounds = stage.geometry.bounds if campaign else Rect2(-6500,-980,13600,2180)
	var layout := VBoxContainer.new()
	add_child(layout)
	var header := HBoxContainer.new()
	layout.add_child(header)
	var title := Label.new()
	title.text = "Карта уровня"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title)
	var help := Label.new()
	help.text = "Колесо — масштаб · ЛКМ — перемещение"
	header.add_child(help)
	var close := Button.new()
	close.text = "Закрыть · M / Esc"
	close.pressed.connect(func(): close_requested.emit())
	header.add_child(close)
	area = MapView.new()
	area.owner_map = self
	area.size_flags_vertical = Control.SIZE_EXPAND_FILL
	area.clip_contents = true
	layout.add_child(area)
	for rect in stage.geometry.map_rects:
		add_rect(rect,Color("78919e"))
	for polygon in stage.geometry.map_polygons:
		shapes.append({"polygon":polygon,"color":Color("6e856b")})
	for rect in stage.geometry.ladder_rects:
		add_rect(rect,Color("d2ad66"))
	if "stair_flights" in stage.geometry:
		for flight in stage.geometry.stair_flights:
			var line := PackedVector2Array()
			for point in flight: line.append(Vector2(point.x*stage.geometry.U,760-point.y*stage.geometry.U))
			routes.append(line)
	hide()

func add_rect(rect: Rect2,color: Color) -> void:
	shapes.append({"polygon":PackedVector2Array([rect.position,Vector2(rect.end.x,rect.position.y),rect.end,Vector2(rect.position.x,rect.end.y)]),"color":color})

func player_point() -> Vector2:
	var p: Vector3 = stage.player.global_position
	return Vector2(p.x*stage.geometry.U,760-p.y*stage.geometry.U)

func _process(_dt: float) -> void:
	if campaign and not stage.paused:
		discover(floori((player_point().x-bounds.position.x)/CHUNK))
	if visible:
		area.queue_redraw()

func discover(chunk: int) -> void:
	if chunk<0 or chunk*CHUNK>=bounds.size.x or visited.has(chunk): return
	visited[chunk] = true
	var left := bounds.position.x+chunk*CHUNK
	var right := minf(left+CHUNK,bounds.end.x)
	var clip := PackedVector2Array([Vector2(left,bounds.position.y),Vector2(right,bounds.position.y),Vector2(right,bounds.end.y),Vector2(left,bounds.end.y)])
	for item in shapes:
		for piece in Geometry2D.intersect_polygons(item.polygon,clip):
			discovered_shapes.append({"polygon":piece,"color":item.color})

func map_scale() -> float:
	return minf((area.size.x-50)/bounds.size.x,(area.size.y-70)/bounds.size.y)*zoom

func location_on_map(point: Vector2) -> Vector2:
	return area.size*.5+pan+(point-bounds.get_center())*map_scale()

func project(polygon: PackedVector2Array) -> PackedVector2Array:
	var result := PackedVector2Array()
	for p in polygon:
		result.append(location_on_map(p))
	return result

class MapView extends Control:
	var owner_map
	func _draw() -> void:
		var map = owner_map
		var stage = map.stage
		draw_rect(Rect2(Vector2.ZERO,size),Color("161f29"))
		for item in map.discovered_shapes if map.campaign else map.shapes:
			draw_colored_polygon(map.project(item.polygon),item.color)
		for route in map.routes:
			if map.visited.has(floori((route[0].x-map.bounds.position.x)/CHUNK)):
				draw_polyline(map.project(route),Color("d2ad66"),2)
		var font := ThemeDB.fallback_font
		for mark in stage.geometry.map_landmarks:
			var chunk := floori((mark.position.x-map.bounds.position.x)/CHUNK)
			if map.campaign and not map.visited.has(chunk):
				continue
			var at: Vector2 = map.location_on_map(mark.position)
			draw_circle(at,3,Color("d9bd86"))
			draw_string(font,at+Vector2(5,-6),str(mark.label),HORIZONTAL_ALIGNMENT_LEFT,-1,14,Color("e9d4a8"))
		var hero: Vector2 = map.location_on_map(map.player_point())
		var width: float = get_viewport_rect().size.x/stage.camera_settings.zoom*map.map_scale()
		draw_rect(Rect2(hero-Vector2(width*.5,14),Vector2(width,28)),Color(.35,.8,.85,.6),false)
		draw_circle(hero,5,Color("a5edf1"))

	func _gui_input(event: InputEvent) -> void:
		if event is InputEventMouseButton:
			if event.button_index==MOUSE_BUTTON_LEFT:
				owner_map.dragging = event.pressed
				accept_event()
			elif event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]:
				var factor := 1.18 if event.button_index==MOUSE_BUTTON_WHEEL_UP else 1.0/1.18
				owner_map.zoom = clampf(owner_map.zoom*factor,1,12)
				accept_event()
		elif event is InputEventMouseMotion and owner_map.dragging:
			owner_map.pan += event.relative
			accept_event()
