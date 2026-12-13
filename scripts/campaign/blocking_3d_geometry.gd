extends "res://scripts/core/polygon_3d_geometry.gd"
@export var map_id := "hub"
var spawn_point=Vector2(12128,760)
var bounds=Rect2(12000,-1000,25000,3000)
var stair_flights=[]
var stair_floors=[]
var lethal_rect=Rect2()
var hub_rooms: Array[Dictionary]=[]
var encounters: Array[Dictionary]=[]
func _ready():
 var source = preload("res://scripts/campaign/hub_geometry.gd").new()
 bounds=source.BOUNDS
 map_landmarks.assign(source.map_landmarks())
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
 source.free()
