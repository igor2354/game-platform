extends "res://scripts/core/polygon_3d_geometry.gd"

const PLAN := preload("res://scripts/campaign/village_blueprint_3d.gd")
const H := 1.79*U
const PANEL_WIDTH := 40.0
const ORIGIN := Vector2(12000,760)
const GROUND_BOTTOM := 9.0
const LABELS := ["Башня лесника","Учебные траншеи","Первые окопы","Деревня","Конвой","Ферма","Церковь","Эвакуация"]

var map_id := "village"
var spawn_point := ORIGIN+Vector2(1.5*H,0)
var bounds := Rect2(ORIGIN+Vector2(0,-13*H),Vector2(8*PANEL_WIDTH*H,24*H))
var lethal_rect := Rect2()
var markers := {}

func world_point(panel: String,xy: Vector2) -> Vector2:
	return ORIGIN+(Vector2(PLAN.PANELS.find(panel)*PANEL_WIDTH,0)+xy)*H

func _ready() -> void:
	var platforms: Array[Rect2] = []
	var voids: Array[Rect2] = []
	for index in PLAN.PANELS.size():
		map_landmarks.append({"id":PLAN.PANELS[index],"position":world_point(PLAN.PANELS[index],Vector2(2,-.8)),"label":LABELS[index]})
	for item in PLAN.OBJECTS:
		var panel: String = item.panel
		match item.kind:
			"void": voids.append(_rectangle(panel,item.rect_H))
			"platform":
				var a := world_point(panel,_xy(item.a_H))
				platforms.append(Rect2(a,Vector2((item.b_H[0]-item.a_H[0])*H,.14*H)))
			"solid":
				if item.id!="I01": box(_rectangle(panel,item.rect_H),TERRAIN_DEPTH,Color("687783"))
				else: markers[item.id] = {"kind":"barrier","rect":_rectangle(panel,item.rect_H)}
			"ladder": ladder_rects.append(Rect2(world_point(panel,Vector2(item.x_H-.14,item.top_H)),Vector2(.28*H,(item.bottom_H-item.top_H)*H)))
			"opening":
				var opening := _rectangle(panel,item.rect_H)
				box(Rect2(opening.position+Vector2(.49*H,-2.1*H),Vector2(.12*H,2.1*H)),TERRAIN_DEPTH,Color("687783"))
			"vehicle": _vehicle(item)
			_:
				if item.has("position_H"):
					var offset := _xy(item.position_H)
					if item.id=="O03": offset = Vector2(37.6,-.5)
					markers[item.id] = item.merged({"position":world_point(panel,offset)})
	for item in PLAN.OBJECTS:
		if item.kind == "terrain": _terrain(item,voids)
	for platform in platforms:
		for segment in SURFACES.split(platform,ladder_rects):
			box(segment,TERRAIN_DEPTH,Color("508e86"))
	for rect in ladder_rects:
		for x in [rect.position.x,rect.end.x]: box(Rect2(x-2,rect.position.y-72,4,rect.size.y+72),.08,Color("ab985f"),false,-.45)
		for y in preload("res://scripts/core/ladder_geometry.gd").rung_levels(rect): box(Rect2(rect.position.x,y,rect.size.x,2),.08,Color("ab985f"),false,-.45)
	box(Rect2(bounds.position.x-.2*H,bounds.position.y,.2*H,bounds.size.y),TERRAIN_DEPTH,Color("526874"))
	box(Rect2(bounds.end.x,bounds.position.y,.2*H,bounds.size.y),TERRAIN_DEPTH,Color("526874"))
	var boundary: StaticBody3D = get_child(-1)
	boundary.get_meta("blocking_visual").hide()

func _xy(values: Array) -> Vector2:
	return Vector2(values[0],values[1])

func _rectangle(panel: String,values: Array) -> Rect2:
	return Rect2(world_point(panel,Vector2(values[0],values[1])),Vector2(values[2],values[3])*H)

var evacuation_truck: Node3D

func _vehicle(item: Dictionary) -> void:
	var first := get_child_count()
	var corner := world_point(item.panel,Vector2(item.x_H,item.y_H))
	var width: float = item.width_H*H
	var height: float = item.height_H*H
	box(Rect2(corner-Vector2(0,height*.48),Vector2(width,height*.38)),1.9,Color("576756"),false,-1.1)
	box(Rect2(corner+Vector2(width*.74,-height),Vector2(width*.26,height*.52)),1.9,Color("748170"),false,-1.1)
	for fraction in [.15,.82]:
		var wheel := CylinderMesh.new()
		wheel.top_radius = height/U*.22
		wheel.bottom_radius = wheel.top_radius
		wheel.height = .3
		var visual := MeshInstance3D.new()
		visual.mesh = wheel
		visual.rotation.x = PI*.5
		visual.position = point(corner+Vector2(width*fraction,-height*.22),-.2)
		visual.material_override = material(Color("343d3c"))
		add_child(visual)
	if item.id=="V03":
		var parts := get_children().slice(first)
		evacuation_truck = Node3D.new()
		evacuation_truck.position = point(corner)
		add_child(evacuation_truck)
		for part in parts: part.reparent(evacuation_truck)
		box(Rect2(bounds.end.x,760,3600,100),TERRAIN_DEPTH,Color("637c63"),false)

func _terrain(item: Dictionary,voids: Array[Rect2]) -> void:
	var bottom := ORIGIN.y+GROUND_BOTTOM*H
	for i in range(1,item.points_H.size()):
		var a := world_point(item.panel,_xy(item.points_H[i-1]))
		var b := world_point(item.panel,_xy(item.points_H[i]))
		if is_equal_approx(a.x,b.x): continue
		var cuts: Array[float] = [a.x,b.x]
		for hole in voids:
			for x in [hole.position.x,hole.end.x]:
				if x>a.x and x<b.x and not x in cuts: cuts.append(x)
		cuts.sort()
		for j in range(1,cuts.size()):
			var x1 := cuts[j-1]
			var x2 := cuts[j]
			var pieces := [PackedVector2Array([a.lerp(b,inverse_lerp(a.x,b.x,x1)),b.lerp(a,inverse_lerp(b.x,a.x,x2)),Vector2(x2,bottom),Vector2(x1,bottom)])]
			for hole in voids:
				if hole.position.x>(x1+x2)*.5 or hole.end.x<(x1+x2)*.5: continue
				var mask := PackedVector2Array([Vector2(x1-1,hole.position.y),Vector2(x2+1,hole.position.y),Vector2(x2+1,hole.end.y),Vector2(x1-1,hole.end.y)])
				var remaining := []
				for piece in pieces: remaining.append_array(Geometry2D.clip_polygons(piece,mask))
				pieces = remaining
			for piece in pieces:
				for convex in Geometry2D.decompose_polygon_in_convex(piece): prism(convex,1)
