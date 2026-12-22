extends "res://scripts/core/polygon_3d_geometry.gd"

const PLAN := preload("res://scripts/campaign/village_blueprint_3d.gd")
const H := 1.79*U
const PANEL_WIDTH := 40.0
const ORIGIN := Vector2(12000,760)
const GROUND_BOTTOM := 9.0
const SCENERY := preload("res://scripts/campaign/village_scenery_3d.gd")
var ridge := Node3D.new()
var tree_line := Node3D.new()
var evacuation_truck: Node3D
var scenery := SCENERY.new()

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
	for index in PLAN.SECTIONS.size():
		var section: Array = PLAN.SECTIONS[index]
		map_landmarks.append({"id":"section_%02d"%index,"position":ORIGIN+Vector2(mini(section[0]+1,300),-4 if index%2 else -10)*H,"label":section[1]})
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
		# A ladder starting on this floor needs firm footing. Only cut shafts
		# for ladders that pass through the deck or arrive from below.
		var shafts: Array[Rect2] = ladder_rects.filter(func(r: Rect2): return r.end.y>platform.end.y)
		for segment in SURFACES.split(platform,shafts):
			box(segment,TERRAIN_DEPTH,Color("508e86"))
			var on_truck := is_equal_approx(platform.position.y,ORIGIN.y-1.9*H)
			get_child(-1).set_meta("foot_surface","metal" if on_truck else "wood")
	for rect in ladder_rects:
		for x in [rect.position.x,rect.end.x]: box(Rect2(x-2,rect.position.y-72,4,rect.size.y+72),.08,Color("ab985f"),false,-.45)
		for y in preload("res://scripts/core/ladder_geometry.gd").rung_levels(rect): box(Rect2(rect.position.x,y,rect.size.x,2),.08,Color("ab985f"),false,-.45)
	box(Rect2(bounds.position.x-.2*H,bounds.position.y,.2*H,bounds.size.y),TERRAIN_DEPTH,Color("526874"))
	get_child(-1).get_meta("blocking_visual").hide()
	box(Rect2(bounds.end.x,bounds.position.y,.2*H,bounds.size.y),TERRAIN_DEPTH,Color("526874"))
	var boundary: StaticBody3D = get_child(-1)
	boundary.get_meta("blocking_visual").hide()
	box(Rect2(bounds.position.x-3600,ORIGIN.y,3600,GROUND_BOTTOM*H),TERRAIN_DEPTH,Color("637c63"),false)
	add_child(ridge)
	add_child(tree_line)
	scenery.build(self)
	scenery = null

func _process(_delta: float) -> void:
	var camera := get_viewport().get_camera_3d()
	if not camera: return
	var offset := camera.global_position.x-ORIGIN.x/U
	ridge.position.x = offset*.8
	tree_line.position.x = offset*.5

# Keep full collision depth, with a shallower visible edge on platforms and crates.
func box(rect: Rect2,depth: float,color: Color,solid := true,z := 0.0,kind := 3) -> void:
	super.box(rect,depth,color,solid,z,kind)
	if solid and (color==Color("687783") or color==Color("508e86")):
		var visual: MeshInstance3D = get_child(-1).get_meta("blocking_visual")
		visual.scale.z = 2.2/depth

func material(color: Color, _show_play_plane := false) -> ShaderMaterial:
	var surface := 1
	if color==Color("637c63"): surface = 0
	elif color==Color("ab985f"): surface = 2
	elif color==Color("687783"): surface = 3
	if not blocking_materials.has(surface):
		var mat := ShaderMaterial.new()
		mat.shader = preload("res://shaders/village_surface.gdshader")
		mat.set_shader_parameter("surface",surface)
		blocking_materials[surface] = mat
	return blocking_materials[surface]

func _xy(values: Array) -> Vector2:
	return Vector2(values[0],values[1])

func _rectangle(panel: String,values: Array) -> Rect2:
	return Rect2(world_point(panel,Vector2(values[0],values[1])),Vector2(values[2],values[3])*H)

func _vehicle(item: Dictionary) -> void:
	var truck := Node3D.new()
	truck.name = item.id
	truck.position = point(world_point(item.panel,Vector2(item.x_H,item.y_H)))
	add_child(truck)
	scenery.truck(truck,item.width_H*H/U,item.height_H*H/U)
	if item.id=="V03":
		evacuation_truck = truck
		box(Rect2(bounds.end.x,ORIGIN.y,3600,GROUND_BOTTOM*H),TERRAIN_DEPTH,Color("637c63"),false)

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
