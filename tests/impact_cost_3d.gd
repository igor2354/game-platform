extends SceneTree
func _initialize(): run.call_deferred()
func run():
 var scene=load("res://scenes/core/polygon_3d.tscn").instantiate()
 scene.load_user_settings=false
 root.add_child(scene)
 for i in 25: await physics_frame
 var d=scene.combat.enemies[0].damage_system
 var fx=scene.combat.effects
 var r=fx.residue
 r.rng.seed=1234
 var base:Array[int]=[]
 for i in 120:
  var begin:=Time.get_ticks_usec()
  await physics_frame
  base.append(Time.get_ticks_usec()-begin)
 base.sort()
 print("control us median=",base[60]," p95=",base[114])
 var count:=get_node_count()
 var start:=Time.get_ticks_usec()
 for i in 40:
  d.debris(Vector3(-3+(i%10)*.15,1,0),Vector3.RIGHT)
 print("40 emissions us=",Time.get_ticks_usec()-start," nodes=",get_node_count()-count)
 var times:Array[int]=[]
 for i in 120:
  start=Time.get_ticks_usec()
  await physics_frame
  times.append(Time.get_ticks_usec()-start)
 times.sort()
 print("physics intervals us median=",times[60]," p95=",times[114]," max=",times.back()," node delta=",get_node_count()-count)
 print("landed ",r.landed," pools ",r.stains," still airborne ",r.flying.size())
 fx.clear()
 for i in 40: d.debris(Vector3(-3+(i%10)*.15,1,0),Vector3.RIGHT)
 var costs:Array[int]=[]
 for i in 60:
  start=Time.get_ticks_usec()
  r.tick(1.0/60,scene.combat.gun.tuning)
  costs.append(Time.get_ticks_usec()-start)
 costs.sort()
 print("isolated effect tick us median=",costs[30]," p95=",costs[57]," max=",costs.back())
 scene.queue_free()
 for i in 4: await process_frame
 quit()
