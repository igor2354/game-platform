extends PanelContainer

signal close_requested
signal point_selected(point: Vector2)
const CHUNK := 600.0
const CONTROLS = preload("res://scripts/ui/control_bindings.gd")
const MARKERS := {
	"loot":["Патроны",Color("84d7ff")],
	"med":["Аптечки",Color("82f8ae")],
	"weapon":["Оружие",Color("ffd47c")],
	"story":["Сюжетные предметы",Color("ffacff")],
	"interact":["Взаимодействия",Color("f3ad72")],
}
var stage
var area: Control
var visited := {}
var shapes: Array[Dictionary] = []
var routes: Array[PackedVector2Array] = []
var bounds := Rect2()
var zoom := 1.0
var pan := Vector2.ZERO
var dragging := false
var campaign := false
var teleport_mode := false
var help: Label
var close_button: Button

func _ready() -> void:
	campaign = "map_id" in stage.geometry
	bounds = stage.geometry.bounds if campaign else Rect2(-6500,-980,13600,2180)
	var layout := VBoxContainer.new()
	add_child(layout)
	var header := HBoxContainer.new()
	layout.add_child(header)
	var title := Label.new()
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title)
	title.text = "Телепортация" if teleport_mode else "Карта уровня"
	help = Label.new()
	header.add_child(help)
	close_button = Button.new()
	close_button.pressed.connect(func(): close_requested.emit())
	header.add_child(close_button)
	CONTROLS.access(get_tree()).changed.connect(refresh_controls)
	refresh_controls()
	var legend := HFlowContainer.new()
	legend.add_theme_constant_override("h_separation",16)
	layout.add_child(legend)
	for entry in MARKERS.values():
		var key := Label.new()
		key.text = "◆  "+entry[0]
		key.add_theme_color_override("font_color",entry[1])
		legend.add_child(key)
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

func refresh_controls() -> void:
	var pan_caption := CONTROLS.caption("core_teleport_pan" if teleport_mode else "core_map_pan")
	var zoom_caption := "%s / %s" % [CONTROLS.caption("core_map_zoom_in"),CONTROLS.caption("core_map_zoom_out")]
	help.text = "%s — обзор · %s — масштаб" % [pan_caption,zoom_caption]
	if teleport_mode: help.text = "%s — выбрать точку · %s" % [CONTROLS.caption("core_teleport_point"),help.text]
	close_button.text = "Закрыть · %s" % CONTROLS.caption("core_pause")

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

func marker_visible(mark: Dictionary) -> bool:
	if not teleport_mode and mark.get("category","") in ["loot","med","weapon","story"]: return false
	if mark.get("category","") not in ["loot","med","weapon","story"]: return true
	var story = stage.get("story") if "story" in stage else null
	return not is_instance_valid(story) or not ("collected" in story) or not story.collected.has(mark.id)

func map_scale() -> float:
	return maxf(.001,minf((area.size.x-50)/bounds.size.x,(area.size.y-70)/bounds.size.y))*zoom

func _input(event: InputEvent) -> void:
	if teleport_mode and is_visible_in_tree() and event.is_action_pressed("core_pause") and not event.is_echo():
		get_viewport().set_input_as_handled()
		close_requested.emit()
	elif is_visible_in_tree() and event is InputEventKey:
		var pointer := area.get_local_mouse_position()
		if (dragging or Rect2(Vector2.ZERO,area.size).has_point(pointer)) and area.map_action(event,pointer):
			get_viewport().set_input_as_handled()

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
		for item in map.shapes:
			draw_colored_polygon(map.project(item.polygon),item.color)
		for route in map.routes:
			draw_polyline(map.project(route),Color("d2ad66"),2)
		var font := ThemeDB.fallback_font
		var hover := ""
		var hover_distance := 18.0
		var pointer := get_local_mouse_position()
		for mark in stage.geometry.map_landmarks:
			if not map.marker_visible(mark): continue
			var at: Vector2 = map.location_on_map(mark.position)
			var category: String = mark.get("category","")
			if MARKERS.has(category):
				draw_circle(at,6,Color("101821"))
				draw_colored_polygon(PackedVector2Array([at+Vector2(0,-5),at+Vector2(5,0),at+Vector2(0,5),at+Vector2(-5,0)]),MARKERS[category][1])
				var distance := pointer.distance_to(at)
				if distance<hover_distance:
					hover = mark.label
					hover_distance = distance
			else:
				draw_circle(at,3,Color("d9bd86"))
				draw_string(font,at+Vector2(5,-11),mark.label,HORIZONTAL_ALIGNMENT_LEFT,-1,13,Color("e9d4a8"))
		var hero: Vector2 = map.location_on_map(map.player_point())
		var width: float = stage.camera.size*stage.geometry.U*get_viewport_rect().size.aspect()*map.map_scale()
		draw_rect(Rect2(hero-Vector2(width*.5,14),Vector2(width,28)),Color(.35,.8,.85,.6),false)
		draw_circle(hero,5,Color("a5edf1"))
		if not hover.is_empty():
			var width_text := font.get_string_size(hover,HORIZONTAL_ALIGNMENT_LEFT,-1,15).x
			var start := (pointer+Vector2(12,14)).clamp(Vector2(5,5),Vector2(maxf(5,size.x-width_text-17),maxf(5,size.y-30)))
			draw_rect(Rect2(start,Vector2(width_text+14,24)),Color("101821"))
			draw_string(font,start+Vector2(7,17),hover,HORIZONTAL_ALIGNMENT_LEFT,-1,15,Color.WHITE)

	func _gui_input(event: InputEvent) -> void:
		if event is InputEventMouseButton and map_action(event,event.position):
			accept_event()
		elif event is InputEventMouseMotion and owner_map.dragging:
			owner_map.pan += event.relative
			accept_event()

	func map_action(event: InputEvent, pointer: Vector2) -> bool:
		if owner_map.teleport_mode and event.is_action_pressed("core_teleport_point"):
			var point: Vector2 = (pointer-size*.5-owner_map.pan)/owner_map.map_scale()+owner_map.bounds.get_center()
			owner_map.point_selected.emit(point)
		elif event.is_action("core_teleport_pan" if owner_map.teleport_mode else "core_map_pan"):
			owner_map.dragging = event.is_pressed() or Input.is_action_pressed("core_teleport_pan" if owner_map.teleport_mode else "core_map_pan")
		elif event.is_action_pressed("core_map_zoom_in") or event.is_action_pressed("core_map_zoom_out"):
			var factor := 1.18 if event.is_action_pressed("core_map_zoom_in") else 1.0/1.18
			owner_map.zoom = clampf(owner_map.zoom*factor,1,12)
		else: return false
		return true
