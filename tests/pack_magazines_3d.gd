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
 shot.save_png(preload("res://tools/media_paths.gd").path("docs/packing_17/"+id+".png"))

func run():
 var stage = load("res://scenes/campaign/village_3d.tscn").instantiate()
 stage.load_user_settings = false
 stage.checkpoint_path = "user://mag_test_%s.json"%OS.get_process_id()
 root.add_child(stage)
 stage.start_campaign("m1911")
 var bag = stage.pack
 var gun = stage.combat.gun
 var slots = stage.combat.loadout
 stage.player.relocate(stage.story.holders.W01.position+Vector3(-.5,.1,-.23),false)
 for i in 45: await physics_frame
 gun.magazine = 3
 gun.reserve = 62
 tap(KEY_R)
 check(gun.reload_left>0 and not gun.fast_reload,"single R")
 gun._physics_process(3)
 check(gun.magazine==7 and gun.reserve==58 and bag.ground.is_empty(),"ordinary retains rounds")
 gun.magazine = 4
 tap(KEY_R)
 tap(KEY_R)
 check(gun.fast_reload and gun.reload_duration_active<1.6,"double R")
 gun._physics_process(2)
 check(gun.magazine==7 and gun.reserve==52 and bag.ground.size()==1 and bag.ground.values()[0].rounds==3,"physical magazine")
 for i in 65: await physics_frame
 tap(KEY_E)
 check(gun.reserve==55 and bag.ground.is_empty(),"E retrieves exactly once")
 bag.open()
 await process_frame
 check("W01" in bag.nearby(),"STG in reach")
 if "W01" not in bag.nearby():
  quit(1)
  return
 var click := InputEventMouseButton.new()
 click.button_index = MOUSE_BUTTON_RIGHT
 click.pressed = true
 for btn in bag.vicinity.get_children():
  if btn.text.contains("STG"):
   click.position = btn.get_global_rect().get_center()
   root.push_input(click,true)
 await process_frame
 check(is_instance_valid(bag.menu),"right click commands")
 await capture("commands")
 bag.run_command("stg44","W01",3)
 await process_frame
 check(bag.found.mag==0 and not bag.items.has("stg44") and bag.ground.size()==1,"unload in world")
 await capture("loose")
 for key in bag.near_drops(): bag.transfer(key)
 check(bag.rounds("stg44","reserve")==30,"loose ammo pickup")
 bag.fill("stg44","W01")
 check(bag.found.mag==30 and bag.rounds("stg44","reserve")==0,"load in world")
 bag.found.known = false
 while bag.used()<bag.capacity(): bag.store_item("watch")
 bag.refresh()
 bag.show_commands("stg44","W01",Vector2(1030,245))
 bag.run_command("stg44","W01",2)
 check(slots.active=="m1911" and is_instance_valid(bag.menu),"confirm before dropping")
 await process_frame
 await capture("confirm")
 bag.run_command("stg44","W01",2,true)
 check(slots.active=="stg44" and bag.slot_id(2)=="stg44" and bag.slot_id(1)=="" and bag.ammo("stg44").begins_with("?"),"unknown directly equipped")
 check(bag.ground.size()==2,"replaced weapon and excess reserve on ground")
 stage.save_checkpoint("Test")
 var save = stage.CHECKPOINTS.read(stage.checkpoint_path)
 if save.has("state"):
  stage._restore_equipment(save.state)
 check(save.has("state") and bag.ground.size()==2 and bag.slot_id(2)=="stg44" and gun.unknown.has("stg44"),"restore drops slots and unknown")
 bag.items.clear()
 bag.refresh()
 for key in bag.near_drops():
  if bag.ground[key].has("rounds"): bag.transfer(key)
  else: bag.run_command("m1911",key,1)
 check(slots.primary=="m1911" and slots.secondary=="stg44" and gun.magazine==7 and gun.reserve==55,"pickup to slot 1")
 bag.unload("m1911","")
 check(gun.magazine==0 and gun.reserve==62 and bag.used()==3,"split at sixty")
 bag.fill("m1911","")
 check(gun.magazine==7 and gun.reserve==55 and bag.used()==2,"deduct only from same ammo")
 bag.study("stg44","")
 for i in 105: await process_frame
 check(bag.weapon_data("stg44","").known and bag.ammo("stg44").begins_with("30"),"study reveals on inactive copy")
 await capture("studied")
 bag.items.clear()
 gun.reserve = 59
 while bag.used()<bag.capacity(): bag.store_item("watch")
 bag.place_drop({"id":"m1911","rounds":5,"magazine":true},stage.player.global_position+Vector3.UP*.1)
 var leftover = bag.closest_ammo()
 bag.transfer(leftover)
 check(gun.reserve==60 and bag.ground[leftover].rounds==4,"full bag fills last round only")
 bag.items.clear()
 bag.transfer(leftover)
 check(gun.reserve==64 and bag.ground.is_empty(),"collect remainder once")
 bag.place_drop({"id":"mp40","mag":12,"known":false,"condition":76.0},stage.player.global_position+Vector3.UP*.1)
 var key = bag.ground.keys()[0]
 bag.unload("mp40",key)
 bag.take_together("mp40",key)
 check(bag.items.has("mp40") and bag.rounds("mp40","mag")==0 and bag.rounds("mp40","reserve")==12 and bag.ground.is_empty(),"weapon and loose rounds together")
 bag.close()
 for i in 12: await physics_frame
 for id in ["m1911","svt","mp40","stg44"]:
  slots.debug_equip(id)
  gun.magazine = 3
  gun.reserve = 60
  gun.jams.clear()
  check(gun.begin_reload() and gun.quick_release(),"quick "+id)
  gun._physics_process(gun.reload_duration_active*.45)
  gun.cancel_reload()
  var chamber := 0 if id=="mp40" else 1
  check(gun.magazine==chamber and gun.reserve==60 and bag.ground.values().back().rounds==3-chamber,"cancel after release "+id)
  var drops = bag.ground.size()
  check(gun.begin_reload() and gun.reload_left<gun.reload_duration_active*.6,"resume "+id)
  gun._physics_process(gun.reload_duration_active*.31)
  gun.cancel_reload()
  check(gun.magazine==gun.tuning.magazine_capacity and gun.reserve+gun.magazine==60+chamber and not gun.needs_action,"insert without cycling "+id)
  var reserve = gun.reserve
  check(gun.begin_reload(),"resume return "+id)
  gun._physics_process(3)
  check(gun.reserve==reserve and bag.ground.size()==drops,"no duplicate "+id)
 stage.queue_free()
 for i in 3: await process_frame
 print("PACK failures=",failures)
 quit(int(failures>0))
