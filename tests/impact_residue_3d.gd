extends SceneTree
var failures:=0
func _initialize(): run.call_deferred()
func check(ok:bool,label:String):
 print(("PASS " if ok else "FAIL ")+label)
 if not ok: failures+=1
func run():
 for map in ["core/polygon_3d","campaign/village_3d"]:
  var stage=load("res://scenes/"+map+".tscn").instantiate()
  stage.load_user_settings=false
  if "checkpoint_path" in stage: stage.checkpoint_path="user://residue_%s.json"%OS.get_process_id()
  root.add_child(stage)
  if map.begins_with("campaign"): stage.start_campaign("m1911")
  for i in 12: await physics_frame
  var fx=stage.combat.effects
  fx.set_physics_process(false)
  var r=fx.residue
  r.rng.seed=1234
  var s=stage.combat.gun.tuning
  var loc:Vector3=stage.player.global_position+Vector3.RIGHT*2.0
  var support=PhysicsRayQueryParameters3D.create(loc+Vector3.UP*2,loc+Vector3.DOWN*4,1)
  var hit=stage.get_world_3d().direct_space_state.intersect_ray(support)
  check(not hit.is_empty(),map+" ground support")
  var point:Vector3=hit.position+Vector3.UP*1.1
  check(stage.combat.overlay.rows.has("flesh_slide") and stage.combat.overlay.rows.has("flesh_count"),"F2 controls")
  s.flesh_enabled=false
  r.scatter(point,Vector3.RIGHT,s)
  check(r.flying.is_empty(),"disabled fragments")
  s.flesh_enabled=true
  s.flesh_count=7
  s.flesh_reach=.6
  s.flesh_trail=0
  s.enemy_impact_duration=.05
  var copy=CoreShootingSettings.new()
  copy.apply_values(s.as_dictionary())
  check(copy.flesh_count==7 and copy.flesh_enabled,"profile")
  fx.impact({"position":point},Vector3.DOWN,20,true,false)
  for i in 5: r.tick(1.0/60,s)
  check(r.flying.size()==int(s.enemy_impact_count),"airborne past old timeout")
  for i in 100: r.tick(1.0/60,s)
  check(r.flying.is_empty() and r.stains>0,"drops land as pools")
  var first:int=r.stains
  r.scatter(point,Vector3.RIGHT,s)
  for i in 70: r.tick(1.0/60,s)
  check(r.flying.is_empty() and r.landed==7 and r.stains>first,"pieces stop on contact with new pools")
  var total:int=r.stains
  s.flesh_trail=4
  r.scatter(point,Vector3.LEFT,s)
  for i in 15: r.tick(1.0/60,s)
  check(r.flying.size()>7,"flying pieces shed drops")
  for i in 180: r.tick(1.0/60,s)
  check(r.stains>total and r.landed==14 and r.flying.is_empty(),"blood trails settle")
  var visible:=0
  for group in r.pages.values():
   for node in group: visible+=node.multimesh.visible_instance_count
  check(visible==r.stains+14,"batched visible instances")
  var saved:int=r.stains
  var start:=Time.get_ticks_usec()
  for i in 3600: r.tick(1.0/60,s)
  print("idle minute us=",Time.get_ticks_usec()-start)
  check(r.stains==saved and r.landed==14 and r.streams[0].visible_instance_count==0,"persistent traces without airborne simulation")
  if DisplayServer.get_name()!="headless" and map.begins_with("core"):
   stage.camera_settings.fog_enabled=false
   stage.fog_of_war.apply_settings()
   var cam:=Camera3D.new()
   stage.add_child(cam)
   cam.position=hit.position+Vector3(0,1.35,1.95)
   cam.look_at(hit.position)
   cam.make_current()
   for i in 5: await RenderingServer.frame_post_draw
   var path=preload("res://tools/media_paths.gd").path("docs/residue21/ground.png")
   print("capture ",path)
   var shot=root.get_texture().get_image()
   shot.resize(1000,600)
   shot.save_png(path)
  var wall:=StaticBody3D.new()
  var solid:=CollisionShape3D.new()
  solid.shape=BoxShape3D.new()
  solid.shape.size=Vector3(.1,2.4,2)
  wall.add_child(solid)
  stage.add_child(wall)
  wall.global_position=point+Vector3.RIGHT*.32
  await physics_frame
  s.enemy_impact_spread=5
  r.spray(point,Vector3.RIGHT,s)
  for i in 12: r.tick(1.0/60,s)
  check(r.stains>saved,"wall spray")
  fx.clear()
  check(r.pages.is_empty() and r.flying.is_empty() and r.stains==0,"reset")
  stage.queue_free()
  for i in 5: await process_frame
 print("RESIDUE failures=",failures)
 quit(int(failures>0))
