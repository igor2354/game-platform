extends SceneTree
func _initialize(): run.call_deferred()
func run():
 var stage=load("res://scenes/core/polygon_3d.tscn").instantiate()
 stage.load_user_settings=false
 root.add_child(stage)
 for i in 12: await physics_frame
 var z=stage.combat.enemies[0]
 var slope:=StaticBody3D.new()
 var shape:=CollisionShape3D.new()
 shape.shape=BoxShape3D.new()
 shape.shape.size=Vector3(24,.3,5)
 shape.position.y=-.15
 slope.add_child(shape)
 slope.rotation.z=deg_to_rad(-26)
 slope.position=Vector3(20,12,0)
 stage.add_child(slope)
 z.position=slope.position+Vector3.UP*.1
 z.velocity=Vector3.ZERO
 z.facing=-1
 z.stun_left=.5
 for i in 12: await physics_frame
 var rag=z.get_node("ZombieVisual").ragdoll
 var start:Vector3=z.position
 z.receive_kick(Vector3.RIGHT*3.2,1.0,.65,1.2)
 var spin:=0.0
 var traveled:=0.0
 var drop:=0.0
 for i in 420:
  await physics_frame
  if not rag.active: break
  var hip=rag.bodies[0]
  traveled=maxf(traveled,hip.global_position.x-start.x)
  drop=maxf(drop,start.y-hip.global_position.y)
  for part in rag.bodies:
   spin=maxf(spin,part.angular_velocity.length())
 var ok:bool=traveled>.55 and drop>.04 and spin>1 and not rag.active and z.get_up_left>0
 print("Slope dx=",traveled," drop=",drop," spin=",spin," up=",z.get_up_left," ", "PASS" if ok else "FAIL slope")
 stage.queue_free()
 for i in 4: await process_frame
 quit(int(not ok))
