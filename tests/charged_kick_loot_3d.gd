extends SceneTree
var failures := 0
func _initialize(): run.call_deferred()
func check(ok:bool,label:String):
 print(("PASS " if ok else "FAIL ")+label)
 if not ok: failures+=1
func key(code:Key,down:bool):
 var e:=InputEventKey.new()
 e.physical_keycode=code
 e.pressed=down
 Input.parse_input_event(e)
func run():
 var stage=load("res://scenes/core/polygon_3d.tscn").instantiate()
 stage.load_user_settings=false
 stage.set_meta("ubertest_virtual_input",true)
 root.add_child(stage)
 for i in 30: await physics_frame
 var p=stage.player
 var props=stage.props_3d
 var z=stage.combat.enemies[0]
 for enemy in stage.combat.enemies:
  enemy.test_frozen=true
  enemy.position.x=300
 p.relocate(Vector3(-3,.015,0),false)
 stage.combat.holstered=true
 stage.combat.cursor_screen=stage.camera.unproject_position(p.position+Vector3(3,1.3,0))
 p.tuning.kick_3d_knockdown_chance=1
 for i in 10: await physics_frame
 var x:float=p.position.x
 p.shown_face=1
 p.facing=1
 key(KEY_G,true)
 for i in 44: await physics_frame
 check(props.charging and props.charge>0 and props.charge<1 and not props.kick_hit,"partial charge before contact")
 print("charge ",props.kick_facing," step ",p.position.x-x," gauge ",stage.game_hud.extra.use.get_node("KickPower").is_visible_in_tree())
 check(stage.game_hud.extra.use.get_node("KickPower").is_visible_in_tree() and (p.position.x-x)*props.kick_facing<-.06,"visible gauge and back step")
 for i in 46: await physics_frame
 check(props.charging and is_equal_approx(props.power,p.tuning.kick_charge_power),"full power capped")
 z.position=p.position+Vector3(props.kick_facing*1.1,0,0)
 z.facing=-1
 z.test_frozen=false
 key(KEY_G,false)
 for i in 18: await physics_frame
 var rag=z.get_node("ZombieVisual").ragdoll
 check(props.kick_hit and rag.active and not props.charging and z.health>0,"release starts live ragdoll")
 var hip=rag.bodies[0]
 check(hip.linear_velocity.x*props.kick_facing>.25 and z.collision_layer==0,"positive momentum and disabled living capsule")
 for i in 300:
  if not z.has_node("BlastRecovery"): break
  await physics_frame
 print("recovery ",z.position," ",hip.global_position," ",hip.linear_velocity," ",z.get_up_left," ",z.has_node("BlastRecovery"))
 check(not rag.active and z.get_up_left>0,"settled body starts recovery")
 for i in 80: await physics_frame
 z.health=0
 z.refresh()
 for i in 140: await physics_frame
 var loot=stage.body_loot
 var id=loot.bodies.find_key(z)
 check(id!=null,"generic map registers corpse")
 if id!=null:
  loot.pockets[id]={"0":{"id":"knife"},"1":{"id":"tools"}}
  p.relocate(Vector3(hip.global_position.x-.38,.025,0),false)
  for i in 20: await physics_frame
  check(stage.pack.nearby().has("body:"+id),"body listed on Polygon")
  key(KEY_E,true)
  key(KEY_E,false)
  for i in 180:
   await process_frame
   if stage.pack.visible: break
  check(stage.pack.visible and stage.pack.pocket_views.size()==2,"E opens both pockets without story")
  if stage.pack.visible:
   stage.pack.transfer("pocket:"+id+":0")
   stage.pack.close()
   check(stage.pack.items.has("knife") and loot.pockets[id].size()==1,"partial transfer")
 stage.queue_free()
 for i in 4: await process_frame
 print("CHARGED failures=",failures)
 quit(int(failures>0))
