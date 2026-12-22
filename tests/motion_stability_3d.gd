extends SceneTree
var failures := 0
func _initialize(): run.call_deferred()
func run():
 var stage = load("res://scenes/core/movement_course_3d.tscn").instantiate()
 stage.load_user_settings=false
 root.add_child(stage)
 var p = stage.player
 p.position=Vector3(104,.02,0)
 for i in 12: await physics_frame
 Input.action_press("core_left")
 var reached := false
 var step := 0.0
 for i in 400:
  var before: Vector3 = p.position
  await physics_frame
  step=maxf(step,p.position.distance_to(before))
  if p.position.x<96.8:
   reached=p.position.y>2.95
   break
 Input.action_release("core_left")
 print("ascent ",reached," max step ",step," ",p.position)
 if not reached or step>.15: failures+=1
 var m = p.model
 m.weapon_pose = {}
 m.weapon_grips.clear()
 var modes: Array = m.REFERENCE.CLIPS.keys()
 modes.append_array(["idle","walk","run","sprint","jump","climb","stairs","stairs_idle","ledge_hang","mantle","vault","get_up","slide","dash","swim","idle"])
 for fps in [30,60,120]:
  var peak := 0.0
  for mode in modes:
   for j in fps:
    var old: Array=m.rendered_pose
    m.animate(mode,float(j)/fps,1.0,1.0/fps)
    for bone in ["r_thigh","l_thigh","r_shin","l_shin","r_upperarm","l_upperarm","r_forearm","l_forearm"]:
     var i: int=m.indices[bone]
     var angle: float=old[i].basis.get_rotation_quaternion().angle_to(m.rendered_pose[i].basis.get_rotation_quaternion())
     peak=maxf(peak,rad_to_deg(angle)*fps)
  print(fps," Hz peak ",peak," deg/s ",modes)
  if peak>1442: failures+=1
 stage.queue_free()
 await physics_frame
 stage=load("res://scenes/core/polygon_3d.tscn").instantiate()
 stage.load_user_settings=false
 root.add_child(stage)
 for i in 8: await physics_frame
 var enemy=stage.combat.enemies[0]
 var rag=enemy.damage_system.ragdoll
 for part in ["forearm_L","thigh_R","head",""]:
  enemy.reset()
  for i in 6: await physics_frame
  var start: Vector3=enemy.position
  if part!="": enemy.damage_system.sever_part(part,Vector3.RIGHT)
  enemy.health=0
  enemy.refresh()
  var extent:=0.0
  for i in 200:
   await physics_frame
   for b in rag.bodies:
    if rag.disabled_bones.has(b.bone_name): continue
    extent=maxf(extent,b.global_position.distance_to(start))
    if not b.global_transform.is_finite(): failures+=1
  print("corpse ",part," extent ",extent)
  if not rag.active or extent>4: failures+=1
 stage.queue_free()
 await process_frame
 print("motion stability failures=",failures)
 quit(int(failures>0))
