extends SceneTree
var failures:=0
func check(ok:bool,label:String):
 if not ok:
  failures+=1
  push_error("FAIL "+label)
 else: print("PASS ",label)

func _initialize(): run.call_deferred()
func run():
 var stage=load("res://scenes/campaign/village_3d.tscn").instantiate()
 stage.load_user_settings=false
 stage.checkpoint_path="res://.godot/local_hit_%s.json"%OS.get_process_id()
 root.add_child(stage)
 stage.start_campaign("m1911")
 var gun=stage.combat.gun
 var normal=gun.tissue_factor("svt")
 gun.tuning.explosive_ammo=true
 check(gun.tissue_factor("svt")>normal,"explosive profile")
 gun.tuning.explosive_ammo=false
 check(normal>gun.tissue_factor("mp40"),"cartridge profile")
 var timings=[]
 if DisplayServer.get_name()!="headless":
  for layer in stage.find_children("*","CanvasLayer",true,false): layer.hide()
  var camera:=Camera3D.new()
  camera.projection=Camera3D.PROJECTION_ORTHOGONAL
  camera.size=1.35
  stage.add_child(camera)
  camera.position=Vector3(0,17.4,3)
  camera.look_at(Vector3(0,16.53,0))
  camera.make_current()
 for i in 8:
  var z=load("res://scripts/core/zombie_3d.gd").new()
  var look=("army" if i>=4 else "rural")+str(i%4)
  z.set_meta("look",look)
  z.tuning=stage.combat.zombie_settings.duplicate()
  z.target=stage.player
  z.position=Vector3(i*2,15,0)
  stage.combat.add_child(z)
  z.test_frozen=true
  z.tuning.second_wind_enabled=false
  var d=z.damage_system
  var g=d.geometry
  var sk=g.skeleton
  var head
  var visual=z.get_node("ZombieVisual")
  visual.set_process(false)
  visual.rotation.y=.36
  z.label.hide()
  visual.animator.play("idle")
  visual.animator.advance(.2)
  visual.animator.pause()
  z.health=0
  for body in d.ragdoll.bodies:
   if body.bone_name=="head": head=body
   if body.bone_name in ["pelvis","chest","spine"]:
    for shot in 8: d.receive_hit(130,body.global_position,Vector3.RIGHT,body)
  check(d.detached.is_empty() and d.accumulated.torso==3120,look+" torso")

  var pose=sk.global_transform*sk.get_bone_global_pose(sk.find_bone("head"))
  if i==0 and DisplayServer.get_name()!="headless": gun.tuning.flesh_enabled=false
  for band in [3,2,1]:
   var start=Time.get_ticks_usec()
   d.receive_hit(160,pose*Vector3(0,g.band_height(band)+.01,0),Vector3.RIGHT,head)
   timings.append(Time.get_ticks_usec()-start)
   if i==0 and band==2 and DisplayServer.get_name()!="headless":
    g.wound("torso",pose*Vector3(0,-.25,0),Vector3.FORWARD,.05,false)
    for body in g.detached: body.hide()
    for frame in 4: await RenderingServer.frame_post_draw
    var image=root.get_texture().get_image()
    image.resize(960,540)
    var path=preload("res://tools/media_paths.gd").path("docs/local_damage_21/sections_tissue.png")
    print("Capture ",path)
    image.save_png(path)
   check(g.head_limit==band and g.detached.size()==4-band and g.sections.head.mesh.has_meta("rim"),look+" band "+str(band))
  if i==0 and DisplayServer.get_name()!="headless":
   d.sever_part("upper_arm_L",Vector3.RIGHT)
   for body in g.detached: body.hide()
   for frame in 4: await RenderingServer.frame_post_draw
   var shot=root.get_texture().get_image()
   shot.resize(960,540)
   shot.save_png(preload("res://tools/media_paths.gd").path("docs/local_damage_21/shoulder_tissue.png"))
   gun.tuning.flesh_enabled=true
  d.receive_hit(400,pose.origin,Vector3.RIGHT,head)
  check(d.detached.has("head") and g.stumps.has("head"),look+" neck")
  d.reset()
  if i==0:
   var p:Vector3=pose*Vector3(0,.067,0)
   check(g.wound("head",p,Vector3.FORWARD,.026,false),"lined entry")
   d.receive_hit(160,pose*Vector3(0,.165,0),Vector3.RIGHT,head)
   check(g.head_limit==3 and g.sections.head.mesh.get_surface_count()==3,"rim plus existing wound")
   d.reset()
  check(g.head_limit==4 and g.detached.is_empty(),look+" reset")
 timings.sort()
 print("split us median ",timings[12]," max ",timings.back())
 var enemy=stage.combat.enemies[0]
 enemy.tuning.leg_crawl_chance=0
 var damage=enemy.damage_system
 var leg=damage.ragdoll.bodies[6]
 damage.tuning.balance_chance=100
 damage.receive_hit(52,leg.global_position,Vector3.LEFT,leg)
 check(enemy.balance_time>0 and not enemy.is_prone(),"brace")
 for i in 65:
  enemy.balance_tick(.016)
  enemy.tick_disability(.016)
 check(not enemy.is_prone() and enemy.balance_time==0,"stable")
 damage.stagger_cooldown=0
 damage.tuning.balance_chance=0
 damage.receive_hit(52,leg.global_position,Vector3.RIGHT,leg)
 check(enemy.has_node("BlastRecovery") and damage.ragdoll.active,"physical fall")
 stage.queue_free()
 await process_frame
 print("LOCAL failures=",failures)
 quit(int(failures>0))