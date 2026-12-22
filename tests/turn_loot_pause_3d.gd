extends SceneTree
var failures:=0
func check(ok,label):
 if ok: print("PASS ",label)
 else:
  failures+=1
  push_error("FAIL "+label)
func _initialize(): run.call_deferred()
func tap(code):
 for pressed in [true,false]:
  var event=InputEventKey.new()
  event.physical_keycode=code
  event.keycode=code
  event.pressed=pressed
  root.push_input(event,true)
func run():
 var stage=load("res://scenes/campaign/village_3d.tscn").instantiate()
 stage.load_user_settings=false
 stage.checkpoint_path="user://turn_loot_%s.json"%OS.get_process_id()
 root.add_child(stage)
 stage.start_campaign("m1911")
 for i in 28: await physics_frame
 var p=stage.player
 var ui=stage.developer.developer_mode
 var bag=stage.pack
 var gun=stage.combat.gun
 print("ammo ",stage.game_hud.texts.ammo.text)
 check(stage.game_hud.texts.ammo.text=="Запас %d"%gun.reserve,"persistent reserve excludes magazine")
 stage.pause_game()
 await process_frame
 tap(KEY_F2)
 await process_frame
 check(ui.enabled and ui.is_visible_in_tree() and ui.can_process() and ui.get_parent().layer>stage.death_menu.layer and paused,"F2 above pause")
 tap(KEY_F4)
 await process_frame
 check(stage.combat.overlay.panel.is_visible_in_tree() and stage.combat.overlay.panel.can_process() and paused,"weapon settings usable while paused")
 tap(KEY_ESCAPE)
 await process_frame
 check(not ui.enabled and paused and stage.death_menu.screen.visible,"escape retains pause")
 stage.resume_game()
 var z=stage.story._spawn({"facing":-1},0,p.position+Vector3.RIGHT*.7)
 var loot=stage.story.loot
 z.tuning=stage.combat.zombie_settings.duplicate()
 z.tuning.soldier_gun=100
 z.tuning.soldier_rounds=100
 z.set_meta("look","army1")
 var drops=loot.roll_slots(z)
 check(drops.size()>=2 and drops["0"].has("mag") and drops["1"].has("rounds"),"soldier gun and ammunition")
 z.set_meta("look","rural1")
 for i in 60:
  var items=loot.roll_slots(z)
  assert(items.size()<=1 and (items.is_empty() or not items["0"].has("mag")))
 z.set_meta("look","rural3")
 z.tuning.carrier_gun=100
 z.tuning.carrier_rounds=100
 z.tuning.valuable_drop=100
 drops=loot.roll_slots(z)
 check(drops.size()>=3,"backpack capacity")
 loot.bodies.case=z
 loot.pockets.case=drops
 z.health=0
 z.refresh()
 for i in 120: await physics_frame
 var hip=z.get_node("ZombieVisual").ragdoll.bodies[0]
 p.relocate(Vector3(hip.global_position.x-.45,p.position.y+.02,0),false)
 for i in 20: await physics_frame
 bag.opened["body:case"]=true
 bag.open()
 print("near ",bag.nearby())
 check(bag.pocket_views.size()>=3,"visible pockets")
 if bag.pocket_views.size()>=3:
  var key="pocket:case:0"
  bag.write_mag(drops["0"].id,key,0)
  bag.transfer("pocket:case:1")
  bag.close()
  check(not loot.pockets.case.has("1") and loot.pockets.case["0"].mag==0 and not loot.pockets.case["0"].has("node"),"partial transfer retains weapon")
  bag.open()
  bag.transfer(key)
  check(bag.items.has(bag.acquired) and is_instance_valid(hip),"weapon transfer without deleting body")
 bag.close()
 for ads in [false,true]:
  var r=load("res://scripts/core/shooting_3d_recoil.gd").new()
  r.tuning=gun.tuning.duplicate()
  r.aiming=ads
  r.firing=true
  r._apply_shot_recoil()
  r.consume_manual_recoil(Vector2.DOWN*.1)
  check(r.recoil_manual_grace==0,"no return pause while firing ADS="+str(ads))
  var kick:float = r.recoil_kick_offset.y
  r._tick_recoil(1.0/60)
  var first:float = r.recoil_kick_offset.y/kick
  kick = r.recoil_kick_offset.y
  r._tick_recoil(1.0/60)
  check(first<1 and is_equal_approx(first,r.recoil_kick_offset.y/kick),"same kick decay after mouse stops "+str(ads))
  r.free()
 stage.paused=true
 for fps in [30,60,144]:
  var m=p.model
  m.rotation.y=PI/2
  m.yaw_speed=0
  var gap:float=PI
  var smooth:=true
  for i in fps:
   m.animate("idle",0,-1,1.0/fps)
   var next:=absf(angle_difference(m.rotation.y,-PI/2))
   if gap>.01 and (next>=gap or gap-next>22.0/fps): smooth=false
   gap=next
  check(smooth and gap<.001,"continuous standing turn "+str(fps))
 stage.queue_free()
 for i in 5: await process_frame
 print("TURN_LOOT failures=",failures)
 quit(int(failures>0))
