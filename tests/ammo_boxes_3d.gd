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
 shot.save_png(preload("res://tools/media_paths.gd").path("docs/ammo_18/"+id+".png"))

func run():
 var stage = load("res://scenes/campaign/village_3d.tscn").instantiate()
 stage.load_user_settings = false
 stage.checkpoint_path = "user://ammo_boxes_%s.json"%OS.get_process_id()
 root.add_child(stage)
 stage.start_campaign("m1911")
 stage.combat.zombie_settings.equipped_ammo=100
 var bag = stage.pack
 var gun = stage.combat.gun
 var slots = stage.combat.loadout
 var p = stage.player
 for i in 20: await physics_frame

 p.set_current_health(42)
 p.reserve = 0
 p.exhausted = true
 stage.bullet_time.resource = 0
 p.grenades.count = 0
 gun.magazine = 0
 gun.reserve = 0
 stage.death_menu.debug_box.get_child(2).pressed.emit()
 check(p.health==100 and p.reserve==1 and not p.exhausted and stage.bullet_time.resource==stage.bullet_time.resource_max,"debug vitals")
 check(p.grenades.count>=5 and bag.medicine.size()==4 and gun.magazine==7,"debug consumables")
 for id in bag.CATALOG.FEEDS:
  check(bag.rounds(id,"reserve")>=60,"debug "+id)
  bag.change(id,"reserve",0)
 p.tuning.med_hp_0 = 18
 p.tuning.med_delay = .5
 p.tuning.med_cooldown = 3
 p.tuning.med_use_time = 1.0
 p.tuning.heal_rate = 12
 p.set_current_health(55)
 bag.begin_action("heal")
 bag._physics_process(.5)
 check(is_equal_approx(p.heal_preview,9) and p.health==55,"custom windup")
 bag._physics_process(.5)
 bag._physics_process(.3)
 check(p.health==55 and p.heal_preview==18 and bag.medicine.size()==3,"post delay")
 bag._physics_process(.2)
 check(is_equal_approx(p.health,55),"delay boundary")
 bag._physics_process(1.6)
 check(is_equal_approx(p.health,73),"custom dose")
 bag.begin_action("heal")
 check(p.field_action=="","cooldown")
 bag._physics_process(2)
 p.relocate(stage.story.holders.A03.position+Vector3(-.4,.15,-.23),false)
 for i in 30: await physics_frame
 bag.open()
 bag.opened.A03 = true
 bag.refresh()
 bag.transfer("A03")
 check(bag.sealed.size()==1 and gun.reserve==0,"sealed pickup")
 if bag.sealed.is_empty():
  quit(1)
  return
 var key = bag.sealed.keys()[0]
 check(bag.ammo_find("A02").rounds==1 and bag.ammo_find("A01").magazine,"single and magazine")
 bag.put_down(key)
 check(bag.closest_ammo()=="" and gun.reserve==0,"no bypass on ground")
 bag.transfer(bag.ground.keys()[0])
 bag.restore(bag.snapshot())
 key = bag.sealed.keys()[0]
 gun.reserve = 55
 bag.keep_box("mp40",32)
 bag.keep_box("svt",20)
 bag.keep_box("stg44",30)
 for id in ["mp40","svt","stg44"]: bag.add_rounds(id,12)
 for data in [{"id":"svt","rounds":1},{"id":"mp40","rounds":32,"magazine":true},{"id":"stg44","rounds":30,"sealed":true}]:
  bag.place_drop(data,p.position+Vector3.UP*.1)
 bag.refresh()
 await process_frame
 await capture("forms")
 bag.show_commands(key,"",Vector2(660,320))
 bag.menu.get_child(0).get_child(0).pressed.emit()
 bag._process(.4)
 check(bag.sealed.has(key) and gun.reserve==55 and bag.timer_bar.value>0,"timed unpack")
 bag.close()
 bag.open()
 check(bag.sealed.has(key) and gun.reserve==55,"cancel safe")
 bag.start_unpack(key)
 bag._process(2)
 check(gun.reserve==75 and bag.stack_size("ammo:m1911:0")==60 and bag.stack_size("ammo:m1911:1")==15 and not bag.sealed.has(key),"split and merge")
 check(not bag.open_box(key) and gun.reserve==75,"no duplication")
 var box = bag.ground.keys()[-1]
 bag.show_commands("ammo:stg44:box",box,Vector2(660,320))
 bag.menu.get_child(0).get_child(0).pressed.emit()
 bag._process(2)
 check(not bag.ground.has(box) and bag.rounds("stg44","reserve")==42,"open on ground")
 bag.close()
 stage.queue_free()
 for i in 4: await process_frame
 print("AMMO_BOXES failures=",failures)
 quit(int(failures>0))
