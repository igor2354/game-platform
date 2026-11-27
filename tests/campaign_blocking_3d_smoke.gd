extends SceneTree
var failures=0
func check(ok,label):
 if not ok: failures+=1;push_error("FAIL "+label)
func _initialize(): run.call_deferred()
func run():
 for id in ["prologue","prologue_v2","hub","terra"]:
  var stage=load("res://scenes/campaign/"+id+"_3d.tscn").instantiate()
  stage.load_user_settings=false
  root.add_child(stage)
  for i in 12: await physics_frame
  var g=stage.geometry
  check(g.surface_count>0,id+" has physical geometry")
  check(stage.player.position.distance_to(g.point(g.spawn_point))<.1,id+" source spawn")
  check(stage.player.grenades!=null and stage.bullet_time!=null,id+" common systems")
  check(stage.combat.enemies.is_empty() and stage.combat.targets.is_empty(),id+" no polygon fixtures")
  if id in ["prologue","prologue_v2"]:
   var source=load("res://scripts/campaign/forest_prologue"+("_v2" if id=="prologue_v2" else "")+".gd").new()
   check(g.ladder_rects==source.ladders,id+" exact source ladders")
   for rect in source.obstacles:
    var point=g.point(rect.get_center())
    var hit=stage.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(point+Vector3.BACK*15,point-Vector3.BACK*15,1))
    check(not hit.is_empty(),id+" source obstacle collision")
   source.free()
  if id=="hub":
   check(g.stair_flights.size()==14,"hub stair flights")
   var p=stage.player
   p.position=g.stair_flights[0][0]+Vector3.UP*.01
   p.velocity=Vector3.ZERO
   for i in 5: await physics_frame
   p.set_physics_process(false)
   for i in 180: p.stairs_3d.tick(p,1.0/60,1,1)
   check(p.position.y>1,"hub stairs raise player")
  print("MAP ",id," surfaces=",g.surface_count," player=",stage.player.position)
  stage.queue_free()
  await process_frame
 print("CAMPAIGN_BLOCKING failures=",failures)
 quit(int(failures>0))
