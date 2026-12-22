extends SceneTree
func _initialize(): run.call_deferred()
func run():
 var stage=load("res://scenes/core/movement_course_3d.tscn").instantiate()
 stage.load_user_settings=false
 root.add_child(stage)
 for i in 12: await physics_frame
 var z=preload("res://scripts/core/zombie_3d.gd").new()
 z.tuning=stage.combat.zombie_settings
 z.target=stage.player
 z.position=Vector3(97.65,3.015,0)
 stage.combat.add_child(z)
 stage.combat.enemies.append(z)
 z.facing=-1
 z.stun_left=.5
 for i in 10: await physics_frame
 var rag=z.get_node("ZombieVisual").ragdoll
 z.receive_kick(Vector3.RIGHT*4.4,1.0,.65,1.4)
 var saw_step:=false
 for i in 420:
  await physics_frame
  if not rag.active: break
  var hip:Vector3=rag.bodies[0].global_position
  if hip.x>98.4 and hip.y<3 and hip.y>(103-hip.x)*.5-.2: saw_step=true
 var ok:bool=saw_step and not rag.active and z.get_up_left>0 and z.position.y<2.8 and not (stage.player.collision_mask & (stage.TREADS|stage.RAMP))
 print("stairs ",z.position," ",saw_step," ",z.get_up_left," ", "PASS" if ok else "FAIL stair fall")
 stage.queue_free()
 for i in 4: await process_frame
 quit(int(not ok))
