extends "res://scripts/core/polygon_3d_geometry.gd"
@export_enum("prologue","prologue_v2","hub","terra") var map_id="prologue"
var spawn_point=Vector2(12128,760)
var bounds=Rect2(12000,-1000,25000,3000)
var stair_flights=[]
var stair_floors=[]
var lethal_rect=Rect2()
var hub_rooms: Array[Dictionary]=[]
var encounters: Array[Dictionary]=[]
func _ready():
 var source
 if map_id=="terra":
  spawn_point=Vector2(32128,760)
  bounds=Rect2(32000,60,6144,2400)
  map_landmarks.append({"id":"terra_start","label":"Терра · старт","position":spawn_point})
  box(Rect2(32000,760,6144,1600),TERRAIN_DEPTH,Color("637c63"),true,0,1)
  box(Rect2(31968,0,32,2500),TERRAIN_DEPTH,Color("526874"))
  box(Rect2(38144,0,32,2500),TERRAIN_DEPTH,Color("526874"))
  return
 if map_id=="hub": source=preload("res://scripts/campaign/hub_geometry.gd").new()
 elif map_id=="prologue_v2": source=preload("res://scripts/campaign/forest_prologue_v2.gd").new()
 else: source=preload("res://scripts/campaign/forest_prologue.gd").new()
 bounds=source.BOUNDS
 map_landmarks.assign(source.map_landmarks())
 if map_id=="hub":
  spawn_point=source.point(49,0)
  for room in source.room_boxes:
   var interior: Rect2 = room.rect
   interior.position.y += 27*U
   var entry := Vector2(room.rect.get_center().x,room.rect.end.y)
   if room.id=="R01": entry.y = 760
   hub_rooms.append(room.merged({"entry":entry,"interior":interior,"exit":Vector2(interior.position.x+.9*U,interior.end.y)}))
   fog_rooms.append(interior)
   box(Rect2(interior.position+Vector2(0,-.24*U),Vector2(interior.size.x,.24*U)),TERRAIN_DEPTH,Color("5d747d"))
   box(Rect2(Vector2(interior.position.x,interior.end.y),Vector2(interior.size.x,.25*U)),TERRAIN_DEPTH,Color("5d747d"))
   for x in [interior.position.x,interior.end.x-.16*U]:
    box(Rect2(Vector2(x,interior.position.y),Vector2(.16*U,interior.size.y)),TERRAIN_DEPTH,Color("5d747d"))
  bounds=bounds.expand(Vector2(bounds.end.x,bounds.end.y+27*U))
  for rect in source.floor_rects:
   box(rect,TERRAIN_DEPTH,Color("526874"))
   stair_floors.append(get_child(-1))
  for rect in source.wall_rects: box(rect,TERRAIN_DEPTH,Color("526874"))
  for flight in source.stair_flights:
   stair_flights.append(PackedVector3Array([point(flight[0]),point(flight[1])]))
   for i in 18:
    var p=flight[0].lerp(flight[1],float(i)/17)
    box(Rect2(p,Vector2(18,3)),1.0,Color("ab985f"),false,-.45)
 else:
  spawn_point=source.point(2,0)
  if map_id=="prologue_v2":
   for encounter in preload("res://scripts/campaign/prologue_v2_encounters.gd").PLACEMENTS:
    encounters.append({"id":encounter.id,"position":source.point(encounter.x_m,encounter.height_m)})
  else:
   for segment in source.DATA.PLAN.nodes:
    for i in segment.enemies.size():
     var point_data: Array = segment.enemies[i]
     encounters.append({"id":"P1_%s_%d" % [segment.id,i],"position":source.point(segment.start_m+float(point_data[0]),float(point_data[1]))})
  lethal_rect=source.lethal_rect
  ladder_rects.assign(source.ladders)
  for polygon in source.terrain:
   for convex in Geometry2D.decompose_polygon_in_convex(polygon): prism(convex,1)
  for rect in source.obstacles: box(rect,TERRAIN_DEPTH,Color("526874"))
  for rect in source.platforms:
   for segment in SURFACES.split(rect,ladder_rects): box(segment,TERRAIN_DEPTH,Color("508e86"))
 for rect in ladder_rects:
  for x in [rect.position.x,rect.end.x]: box(Rect2(x-2,rect.position.y-72,4,rect.size.y+72),.08,Color("ab985f"),false,-.45)
  for y in preload("res://scripts/core/ladder_geometry.gd").rung_levels(rect): box(Rect2(rect.position.x,y,rect.size.x,2),.08,Color("ab985f"),false,-.45)
 source.free()
