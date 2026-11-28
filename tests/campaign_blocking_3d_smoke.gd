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
  var expected_enemies: int = {"prologue":7,"prologue_v2":6,"hub":0,"terra":0}[id]
  check(stage.combat.enemies.size()==expected_enemies and stage.combat.targets.is_empty(),id+" authored encounters without polygon fixtures")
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
   for flight_range in [[0,6],[6,14]]:
    for upward in [true,false]:
     var indices := range(flight_range[0],flight_range[1])
     if not upward: indices.reverse()
     var entry: int = 0 if upward else 1
     var exit: int = 1-entry
     p.reset()
     p.position=g.stair_flights[indices[0]][entry]+Vector3.UP*.015
     p.velocity=Vector3.ZERO
     for i in 5: await physics_frame
     p.set_physics_process(false)
     for index in indices:
      var flight: PackedVector3Array = g.stair_flights[index]
      var side := signf(flight[exit].x-flight[entry].x)
      for tick in 210:
       p.stairs_3d.tick(p,1.0/60,side,1 if upward else -1)
       if p.position.distance_to(flight[exit])<.014 and (p.stairs_3d.flight.is_empty() or is_equal_approx(p.stairs_3d.progress,float(exit))): break
      check(p.position.distance_to(flight[exit])<.014,"hub stair flight %s %s at %s expected %s, progress %.3f" % [index,"up" if upward else "down",p.position,flight[exit],p.stairs_3d.progress])
     p.set_physics_process(true)
   check(g.stair_flights.all(func(flight): return flight.size()==2),"entering and leaving stairs preserves the authored routes")
  print("MAP ",id," surfaces=",g.surface_count," player=",stage.player.position)
  stage.queue_free()
  await process_frame
 print("CAMPAIGN_BLOCKING failures=",failures)
 quit(int(failures>0))
