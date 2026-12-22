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
 stage.checkpoint_path = "user://pack_test_%s.json"%OS.get_process_id()
 root.add_child(stage)
 stage.start_campaign("m1911")
 var bag = stage.pack
 var gun = stage.combat.gun
 var slots = stage.combat.loadout
 stage.player.relocate(stage.story.holders.W01.position+Vector3(-.5,.1,-.23),false)
 for i in 45: await physics_frame
 tap(KEY_I)
 await process_frame
 check(bag.visible and stage.player.field_action=="","I opens without searching")
 gun.condition.m1911 = 42.0
 bag.place_drop({"id":"m1911","mag":2,"condition":96.0,"known":false},stage.player.global_position+Vector3.UP*.15)
 var key = bag.ground.keys()[0]
 bag.run_command("m1911",key,1)
 var clone = bag.slot_id(1)
 check(clone!="m1911" and gun.magazine==2 and bag.ammo(clone).begins_with("?") and bag.weapon_data(clone,"").condition==96,"second pistol")
 slots._switch_to("m1911")
 check(gun.magazine==7 and gun.condition.m1911==42 and not gun.unknown.has("m1911"),"original unaffected")
 slots._switch_to(clone)
 bag.store_item("svt")
 bag.refresh()
 bag.turn("svt")
 check(bag.layout.vertical.svt and bag.layout.occupied().size()==bag.used(),"vertical rifle")
 var ammo = "ammo:m1911:0"
 bag.study(ammo,"")
 var first = bag.study_length
 bag._process(2)
 bag.study(ammo,"")
 check(first>bag.study_length,"quick practice")
 bag._process(2)
 bag.study(ammo,"",true)
 bag._process(2)
 bag._process(3)
 var line = bag.narration.text
 await process_frame
 await capture("report")
 bag.study(ammo,"",true)
 bag._process(2)
 check(bag.narration.text!=line and bag.study_length==first,"different reflection")
 bag.dismiss()
 stage.save_checkpoint("Test")
 stage._restore_equipment(stage.CHECKPOINTS.read(stage.checkpoint_path).state)
 bag.refresh()
 check(bag.layout.vertical.svt and bag.slot_id(1)==clone and gun.magazine==2 and bag.weapon_data("m1911","").mag==7 and bag.practice.has("ammo:m1911"),"restore both guns and practice")
 bag.start_sort()
 bag._process(.1)
 check(bag.sorting>0,"timed sort")
 bag._process(5)
 check(bag.sorting==0 and bag.layout.occupied().size()==bag.used(),"sort no overlap")
 await process_frame
 var a = bag.board.get_global_transform()*Vector2(230,419)
 var b = bag.board.get_global_transform()*Vector2(1220,676)
 await drag(bag.board.get_global_transform()*Vector2(1220,267),bag.board.get_global_transform()*Vector2(626,475))
 check(bag.layout.cells[ammo]==4,"drag ammo")
 await drag(a,b)
 check(bag.items.has(clone) and bag.layout.cells.get(clone)==11,"mouse stow at cell 12")
 if bag.slot_id(1)!="": bag.drop_at(Vector2.ZERO,"slot:1",11)
 await process_frame
 await drag(bag.board.get_global_transform()*Vector2(230,620),bag.board.get_global_transform()*Vector2(1480,450))
 check(gun.unarmed and bag.ground.size()==1,"drag last gun to world")
 bag.assign_weapon(clone,"",1,false)
 check(not gun.unarmed and gun.magazine==2,"equip again")
 bag.close()
 for id in stage.story.holders:
  if stage.geometry.markers[id].kind!="loot": continue
  stage.player.relocate(stage.story.holders[id].position+Vector3(-.84,.1,-.23),false)
  for i in 35: await physics_frame
  if id not in bag.nearby(): continue
  bag.open()
  bag.transfer(id)
  check(not stage.story.collected.has(id),"closed container")
  await process_frame
  var btn = bag.vicinity.get_children().filter(func(node): return node is Button and node.text=="Обыскать ящик")[0]
  var event := InputEventMouseButton.new()
  event.position = btn.get_global_rect().get_center()
  event.double_click = true
  event.button_index = MOUSE_BUTTON_LEFT
  event.pressed = true
  root.push_input(event,true)
  event.pressed = false
  root.push_input(event,true)
  await process_frame
  await process_frame
  check(stage.player.field_action=="approach","approach first")
  for i in 130: await physics_frame
  check(bag.visible and bag.opened.has(id),"revealed after search")
  await process_frame
  await capture("container")
  break
 check(not bag.opened.is_empty(),"tested crate")
 for base in ["stg44","svt","mp40","m1911"]:
  bag.place_drop({"id":base,"mag":1,"condition":69.0,"known":false},stage.player.global_position+Vector3.UP*.15)
  var drop = bag.ground.keys().back()
  check(bag.assign_weapon(base,drop,2,false),"equip "+base)
  check(bag.unequip(2,true) and bag.ground.values().back().id==base and bag.ground.values().back().mag==1,"drop "+base)
 check(bag.unequip(1,false),"empty both")
 stage.save_checkpoint("Empty")
 stage._restore_equipment(stage.CHECKPOINTS.read(stage.checkpoint_path).state)
 check(gun.unarmed and bag.slot_id(1)=="" and bag.slot_id(2)=="" and bag.items.has(clone),"restore unarmed")
 print("PACKING failures=",failures)
 quit(int(failures>0))

func drag(a,b):
 var click := InputEventMouseButton.new()
 click.button_index = MOUSE_BUTTON_LEFT
 click.pressed = true
 click.position = a
 click.button_mask = MOUSE_BUTTON_MASK_LEFT
 root.push_input(click,true)
 for i in 6:
  var motion := InputEventMouseMotion.new()
  motion.position = a.lerp(b,(i+1)/6.0)
  motion.relative = (b-a)/6
  motion.button_mask = MOUSE_BUTTON_MASK_LEFT
  root.push_input(motion,true)
  await process_frame
 click.pressed = false
 click.position = b
 click.button_mask = 0
 root.push_input(click,true)
 await process_frame
