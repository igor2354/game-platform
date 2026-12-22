extends SceneTree
var failures := 0

func _initialize():
 run.call_deferred()

func check(ok,label):
 print("PASS " if ok else "FAIL ",label)
 if not ok: failures+=1

func capture(id):
 if DisplayServer.get_name()=="headless": return
 await RenderingServer.frame_post_draw
 var shot = root.get_texture().get_image()
 shot.resize(1280,720)
 shot.save_png(preload("res://tools/media_paths.gd").path("docs/packing_17/"+id+".png"))

func run():
 var stage = load("res://scenes/campaign/village_3d.tscn").instantiate()
 stage.load_user_settings = false
 stage.checkpoint_path = "user://care_%s.json"%OS.get_process_id()
 root.add_child(stage)
 stage.start_campaign("m1911")
 for i in 12: await physics_frame
 var gun = stage.combat.gun
 var p = stage.player
 var story = stage.story
 story.medkits = 2
 p.set_current_health(41)
 var event := InputEventKey.new()
 event.physical_keycode = KEY_K
 event.pressed = true
 root.push_input(event,true)
 for i in 70: await physics_frame
 await capture("heal")
 check(p.crouching and p.field_action=="heal" and story.medkits==2 and p.health==41,"healing windup")
 check(p.heal_preview>15 and p.heal_preview<21,"preview follows animation")
 for i in 80: await physics_frame
 check(p.health>41 and p.health<45 and absf(p.health+p.heal_preview-76)<.01,"gradual recovery")
 for i in 310: await physics_frame
 check(p.medic_experience==1 and p.medic_skill()>0 and p.heal_preview==0 and absf(p.health-76)<.01 and story.medkits==1 and p.field_action=="","one kit")
 p.set_current_health(65)
 stage.pack.begin_action("heal")
 for i in 16: await physics_frame
 p.set_current_health(60)
 await physics_frame
 await physics_frame
 check(story.medkits==1 and p.field_action=="" and p.heal_preview==0,"damage interrupts")
 p.relocate(story.holders.W01.position+Vector3(-.5,.1,-.23),false)
 stage.update_camera(1)
 for i in 45: await physics_frame
 stage.pack.begin_action("search")
 for i in 57: await physics_frame
 await capture("search")
 for i in 25: await physics_frame
 check(stage.pack.visible,"open pack")
 await capture("loot")
 if stage.pack.visible:
  stage.pack.transfer("W01")
  stage.pack.equip("stg44")
  for item in ["scrap","watch","kit","svt","mp40"]: stage.pack.store_item(item)
  stage.pack.selection = "kit:0"
  stage.pack.refresh()
  await process_frame
  await capture("card")
  stage.pack.equip("kit")
  stage.pack.selection = "mp40"
  stage.pack.refresh()
  await process_frame
  await capture("expanded")
 if stage.pack.visible: stage.pack.close()
 for id in ["m1911","stg44","mp40","svt"]:
  stage.combat.loadout.debug_equip(id)
  for grade in 6:
   gun.condition[id] = grade*17+5
   check(gun.grade(id)==grade and (gun.jam_chance()>0)==(grade<2),[id,grade])
  gun.condition[id] = 4
  gun.reliability.seed = 123
  gun.tuning.jam_multiplier = 5
  gun.magazine = 5
  gun.reserve = 0
  gun.aiming = true
  for i in 4:
   gun.cooldown = 0
   if not gun.fire(Vector3.UP*30,Vector3.RIGHT): break
  var left = gun.magazine
  check(gun.jammed() and gun.begin_reload(),"jam "+id)
  gun._physics_process(1)
  check(not gun.jammed() and gun.magazine==left,"clear "+id)
  gun.reserve = 14
  gun.magazine = 3
  check(gun.begin_reload() and gun.quick_release(),"partial reload")
  gun._physics_process(gun.reload_duration_active*.45)
  check(gun.magazine==0 and gun.reserve==14,"discard once")
  gun._physics_process(gun.reload_duration_active)
  check(gun.magazine+gun.reserve==14,"ammo accounting")
 gun.condition.stg44 = 16.9
 gun.jams.stg44 = true
 var data = stage.pack.snapshot()
 gun.condition.clear()
 gun.jams.clear()
 stage.pack.restore(data)
 check(gun.grade("stg44")==0 and gun.jams.has("stg44"),"wear and jam restored")
 gun.tuning.apply_values({"wear_per_shot":.025})
 for sample in [[200,.5],[200,.08],[1000,.08]]:
  var count = sample[0]
  gun.condition[gun.weapon_id] = 100.0
  gun.heat_by_weapon.clear()
  for i in count:
   gun.wear_clock += sample[1]
   gun.record_wear()
  var loss = 100-gun.condition[gun.weapon_id]
  check((absf(loss-1.3)<.001 if sample[1]==.5 else (loss>1.8 and loss<2 if count==200 else loss>9)),[count,loss])
 gun.tuning.wear_enabled = false
 var before = gun.condition[gun.weapon_id]
 gun.record_wear()
 check(gun.condition[gun.weapon_id]==before,"disabled wear")
 var audio = stage.get_node("SofiaAudio")
 check(audio.steps.bus=="Effects" and audio.breath.bus=="Effects" and audio.texture_voice.bus=="Effects","dry personal sound")
 stage.queue_free()
 for i in 4: await process_frame
 print("CARE failures=",failures)
 quit(int(failures>0))
