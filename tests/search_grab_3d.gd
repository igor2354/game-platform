extends SceneTree
func _initialize(): run.call_deferred()
func run():
 var stage=load("res://scenes/campaign/village_3d.tscn").instantiate()
 stage.load_user_settings=false
 stage.checkpoint_path="user://grab_%s.json"%OS.get_process_id()
 root.add_child(stage)
 stage.start_campaign("m1911")
 var p=stage.player
 for i in 30: await physics_frame
 var z=stage.story._spawn({"facing":-1},0,p.position+Vector3.RIGHT*.87)
 z.tuning=stage.combat.zombie_settings.duplicate()
 z.tuning.head_return=100
 z.tuning.head_crit=100
 z.tuning.search_grab=100
 z.tuning.second_wind_delay=15
 stage.story.loot.bodies["case"]=z
 for box in z.damage_system.live_hitboxes:
  if box.part=="head":
   z.take_projectile_hit(1,box.area.global_position,Vector3.LEFT,box.area)
   break
 assert(z.revival_pending)
 for i in 120: await physics_frame
 var hip=z.get_node("ZombieVisual").ragdoll.bodies[0]
 p.relocate(Vector3(hip.global_position.x-.52,p.position.y+.02,0),false)
 for i in 20: await physics_frame
 print("near ",stage.pack.nearby())
 stage.pack.search("body:case")
 var a=stage.bullet_time_actions
 for i in 350:
  await physics_frame
  if a.grabbing: break
 print("grabbing ",a.grabbing," ",p.field_action)
 assert(a.grabbing)
 var hp=p.health
 for i in 70:
  await physics_frame
  if z.get_node("ZombieVisual").current=="grab": break
 print("clip ",z.get_node("ZombieVisual").current," ",z.get_up_left)
 assert(z.get_node("ZombieVisual").current=="grab")
 var event=InputEventKey.new()
 event.physical_keycode=KEY_Q
 event.pressed=true
 root.push_input(event,true)
 await process_frame
 assert(not a.grabbing and hp==p.health and p.field_action=="")
 print("PASS search and evade")
 stage.queue_free()
 for i in 4: await process_frame
 quit()
