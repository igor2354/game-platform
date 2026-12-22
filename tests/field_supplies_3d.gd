extends SceneTree

var failures := 0

func _initialize():
 run.call_deferred()

func check(ok,label):
 print("PASS " if ok else "FAIL ",label)
 if not ok: failures+=1

func tap(code):
 for down in [true,false]:
  var event := InputEventKey.new()
  event.physical_keycode = code
  event.pressed = down
  root.push_input(event,true)

func capture(id):
 if DisplayServer.get_name()=="headless": return
 await RenderingServer.frame_post_draw
 var shot = root.get_texture().get_image()
 shot.resize(1280,720)
 shot.save_png(preload("res://tools/media_paths.gd").path("docs/supplies_17/"+id+".png"))

func run():
 var stage = load("res://scenes/campaign/village_3d.tscn").instantiate()
 stage.load_user_settings = false
 stage.checkpoint_path = "user://field_supplies_%s.json"%OS.get_process_id()
 root.add_child(stage)
 stage.start_campaign("m1911")
 var bag = stage.pack
 var gun = stage.combat.gun
 var slots = stage.combat.loadout
 var p = stage.player
 for i in 20: await physics_frame
 for id in ["m1911","svt","mp40","stg44"]:
  slots.debug_equip(id)
  gun.magazine = 1
  gun.reserve = 21
  var base = gun.tuning.reload_duration
  gun.tuning.set("reload_normal_"+id,1.1)
  gun.tuning.set("reload_drop_"+id,1.3)
  check(gun.begin_reload() and is_equal_approx(gun.reload_left,base/1.1),id+" normal")
  check(gun.quick_release() and is_equal_approx(gun.reload_left,base*.88/1.3),id+" fast")
  gun.cancel_reload()
 p.set_current_health(20)
 bag.medicine = [3,0]
 bag.begin_action("heal")
 Input.action_press("core_right")
 var start = p.position
 for i in 360:
  await physics_frame
  if p.field_phase>=.5: break
 check(absf(p.position.x-start.x)<.01 and p.health==20 and absf(p.heal_preview-27.5)<2,"novice and grey preview")
 await capture("preview")
 for i in 360:
  await physics_frame
  if p.field_action=="": break
 for i in 4: await physics_frame
 Input.action_release("core_right")
 check(p.health>20 and p.health<22 and absf(p.health+p.heal_preview-75)<.02,"start recovery")
 for i in 300:
  await physics_frame
  if p.health>=32: break
 await capture("healing")
 check(p.health>30 and p.health<35 and absf(p.health+p.heal_preview-75)<.02,"shrinking grey")
 bag._physics_process(10)
 p.medic_experience = 30
 bag.begin_action("heal")
 start = p.position
 Input.action_press("core_right")
 for i in 32: await physics_frame
 Input.action_release("core_right")
 check(p.position.x>start.x+.3 and p.field_action=="heal","walk during bandaging")
 bag.finish_action()
 for i in 30: await physics_frame
 check(p.heal_preview==0 and bag.medicine.size()==1,"interruption")
 stage.story.collected.Q01 = true
 stage.story.collected.Q02 = true
 p.grenades.count = 1
 bag.store_item("watch")
 bag.store_item("scrap")
 bag.store_item("kit")
 var existing:int = bag.world_state().drops.size()
 bag.open()
 await process_frame
 await capture("types")
 for key in ["radio","part","watch:0","kit:0","scrap:0","med","grenade","ammo:m1911:0","slot:1"]:
  if key=="slot:1": bag.unequip(1,true)
  else: bag.put_down(key)
 check(bag.ground.size()==9 and not stage.story.carries("radio"),"all drops")
 start = p.position
 p.position.x += 110
 bag.update_drops(1)
 check(bag.ground.is_empty() and bag.world_state().drops.size()==existing+9,"unload")
 stage.save_checkpoint("Distant")
 var save = stage.CHECKPOINTS.read(stage.checkpoint_path)
 stage._restore_equipment(save.state)
 check(bag.ground.is_empty() and bag.world_state().drops.size()==existing+9,"cold checkpoint")
 p.position = start
 bag.update_drops(1)
 check(bag.near_drops().size()==9,"return to cache")
 for i in 5:
  p.position.x += 110
  bag.update_drops(1)
  p.position = start
  bag.update_drops(1)
 check(bag.near_drops().size()==9,"no drift over five more visits")
 for key in bag.near_drops(): bag.transfer(key)
 check(bag.ground.is_empty() and bag.medicine==[0] and p.grenades.count==1 and bag.items.has("watch") and bag.items.has("stg44") and bag.rounds("m1911","reserve")==21 and stage.story.carries("radio"),"all recovered")
 bag.close()
 stage.queue_free()
 for i in 4: await process_frame
 print("SUPPLIES failures=",failures)
 quit(int(failures>0))
