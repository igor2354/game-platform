extends SceneTree
func _initialize(): run.call_deferred()
func run():
 var stage=load("res://scenes/campaign/village_3d.tscn").instantiate()
 stage.load_user_settings=false
 stage.checkpoint_path="user://looks_%s.json"%OS.get_process_id()
 root.add_child(stage)
 stage.start_campaign("m1911")
 var cam=Camera3D.new()
 cam.projection=Camera3D.PROJECTION_ORTHOGONAL
 cam.size=5.1
 stage.add_child(cam)
 cam.position=Vector3(0,31,6)
 cam.make_current()
 for layer in stage.find_children("*","CanvasLayer",true,false): layer.hide()
 var actors=[]
 for i in 8:
  var z=load("res://scripts/core/zombie_3d.gd").new()
  var look=("army" if i>=4 else "rural")+str(i%4)
  z.set_meta("look",look)
  z.position=Vector3((i%4-1.5)*2,31.2 if i<4 else 28.95,0)
  z.tuning=stage.combat.zombie_settings.duplicate()
  z.target=stage.player
  stage.combat.add_child(z)
  z.set_physics_process(false)
  z.label.hide()
  var vis=z.get_node("ZombieVisual")
  vis.set_process(false)
  vis.rotation.y=.25
  vis.animator.play("idle")
  vis.animator.advance(.2)
  actors.append(z)
  var g=vis.damage_geometry
  print(look," ",g.sections.size()," ",g.source_triangle_count," ",g.section_triangle_count)
  assert(g.sections.size()>=10 and g.source_triangle_count==g.section_triangle_count)
 for i in 6: await process_frame
 if DisplayServer.get_name()!="headless":
  await RenderingServer.frame_post_draw
  var shot=root.get_texture().get_image()
  shot.resize(1040,585)
  shot.save_png(preload("res://tools/media_paths.gd").path("docs/looks20/roster.png"))
 for z in actors:
  var vis=z.get_node("ZombieVisual")
  vis.animator.play("grab")
  vis.animator.advance(.5)
  z.tuning.second_wind_enabled=true
  z.tuning.head_return=100
  z.resolve_collapse("head",Vector3.LEFT)
  assert(z.revival_pending)
  assert(stage.bullet_time_actions.grab(z))
  var hp=stage.player.health
  if z==actors[-2]:
   stage.bullet_time_actions.timer.start(.01)
   for i in 3: await process_frame
   assert(stage.player.health<hp and not stage.bullet_time_actions.grabbing)
  elif z==actors[-1]:
   var wrong=InputEventKey.new()
   wrong.keycode=KEY_F
   wrong.pressed=true
   stage.bullet_time_actions._input(wrong)
   assert(stage.player.health<hp)
  else:
   stage.bullet_time_actions._resolve(true)
   assert(stage.player.health==hp)
 var story=stage.story
 stage.combat.gun.magazine=0
 stage.combat.gun.reserve=0
 story.had_ammo=true
 stage.camera.make_current()
 await physics_frame
 story.check_reserve(2)
 print("aid ",story.aid_id)
 if story.aid_id>0:
  story.loot.search("aid1")
  assert(stage.combat.gun.reserve==6)
  story.loot.search("aid1")
  assert(stage.combat.gun.reserve==6)
 var tuning=stage.combat.zombie_settings
 var cfg="user://looks_%s.cfg"%OS.get_process_id()
 tuning.head_crit=77
 tuning.apply_values({"second_wind_chance":.42})
 assert(is_equal_approx(tuning.body_return,42))
 for i in 4: tuning.set("army%d_weight"%i,1 if i==2 else 0)
 for i in 50: assert(tuning.pick_look(true)=="army2")
 var pool={}
 for record in stage.pack.sleeping.values():
  for item in record: pool[item.id]=true
 for item in stage.pack.ground.values(): pool[item.id]=true
 print("weapons ",pool)
 assert(pool.has("mp40") and pool.has("svt") and pool.has("m1911"))
 tuning.equipped_ammo=0
 for i in 20: assert(stage.pack.ammo_find("other"+str(i)).id!="m1911")
 tuning.equipped_ammo=100
 for i in 20: assert(stage.pack.ammo_find("slot"+str(i)).id=="m1911")
 assert(tuning.save_saved(cfg)==OK)
 var restored=CoreZombieSettings.new()
 assert(restored.load_saved(cfg)==OK and restored.head_crit==77)
 print("PASS looks and grab")
 stage.queue_free()
 for i in 5: await process_frame
 quit()
