extends SceneTree
var failures := 0
var z
var v
var camera: Camera3D
var stage
func _initialize(): run.call_deferred()
func frames(n):
 for i in n: await physics_frame
func check(ok,label):
 print("PASS " if ok else "FAIL ",label)
 if not ok: failures+=1
func hit(part,amount):
 for box in z.damage_system.live_hitboxes:
  if box.part==part:
   z.take_projectile_hit(amount,box.area.global_position,Vector3.LEFT,box.area)
   return
 check(false,"hitbox "+part)
func capture(label):
 if DisplayServer.get_name()=="headless": return
 camera.global_position=z.global_position+Vector3(0,.70,4.4)
 await RenderingServer.frame_post_draw
 var path=preload("res://tools/media_paths.gd").path("docs/zombie_survival_20261215/"+label+".png")
 var image=root.get_texture().get_image()
 image.resize(900,506)
 image.save_png(path)
func run():
 stage=load("res://scenes/core/polygon_3d.tscn").instantiate()
 stage.load_user_settings=false
 stage.set_meta("ubertest_virtual_input",true)
 root.add_child(stage)
 var p=stage.player
 var hero=stage.get_node("SofiaAudio")
 await frames(24)
 var track:=StaticBody3D.new()
 var shape:=CollisionShape3D.new()
 shape.shape=BoxShape3D.new()
 shape.shape.size=Vector3(40,.2,3)
 track.add_child(shape)
 track.position.y=19.9
 stage.add_child(track)
 p.relocate(Vector3(-7,20.015,0),false)
 await frames(10)
 Input.action_press("core_right")
 Input.action_press("core_sprint")
 await frames(95)
 Input.action_release("core_right")
 Input.action_release("core_sprint")
 check(hero.step_count>=3 and hero.breath_count>0 and hero.exertion>.65,"sprint steps %d breaths %d effort %.2f"%[hero.step_count,hero.breath_count,hero.exertion])
 await frames(45)
 var count=hero.step_count
 await frames(70)
 check(hero.step_count==count and hero.exertion<.74,"rest and cooldown")
 p.set_physics_process(false)
 p.climbing=true
 p.visual_mode="climb"
 p.visual_phase=.43
 p.position.y+=.02
 await frames(1)
 p.visual_phase=.52
 p.position.y+=.02
 await frames(1)
 check(hero.steps.stream==hero.METAL and hero.step_count==count+1,"ladder rung")
 p.climbing=false
 stage.combat.set_process(false)
 stage.combat.gun.input_driven=false
 z=stage.combat.enemies[0]
 v=z.get_node("ZombieVisual")
 z.reset()
 z.tuning.combat_enabled=false
 p.position=z.position+Vector3.LEFT*4
 camera=Camera3D.new()
 stage.add_child(camera)
 camera.fov=33
 camera.make_current()
 stage.fog_of_war.process_mode=Node.PROCESS_MODE_DISABLED
 z.show()
 await frames(12)
 z.set_physics_process(false)
 z.voice.stop()
 z.state="wait"
 z.voice_left=0
 z.step_origin=z.position
 z.update_sounds(.01)
 var idle: float=z.voice_left
 check(z.voice.stream==z.VOICES.idle and camera.to_local(z.voice.global_position).x>0,"idle, source right")
 z.voice.stop()
 z.state="patrol"
 z.step_origin.x+=.1
 z.voice_left=0
 z.update_sounds(.01)
 var patrol: float=z.voice_left
 check(z.voice.stream==z.VOICES.patrol and patrol<idle,"patrol")
 z.state="chase"
 z.update_sounds(.01)
 check(z.voice.stream==z.VOICES.growl and z.voice_left<patrol,"alert")
 z.voice.stop()
 z.voice_left=0
 z.update_sounds(.01)
 check(z.voice.stream==z.VOICES.pursuit,"pursuit")
 z.state="attack"
 p.position=z.position+Vector3.RIGHT*3
 z.update_sounds(.01)
 check(z.voice.stream==z.VOICES.attack and camera.to_local(z.voice.global_position).x<0,"attack, source left")
 await frames(3)
 stage.paused=true
 z.update_sounds(.1)
 check(z.voice.stream_paused,"pause")
 stage.paused=false
 z.tuning.zombie_voice_enabled=false
 z.update_sounds(.01)
 check(not z.voice.playing,"voice mute")
 z.tuning.zombie_voice_enabled=true
 z.set_physics_process(true)
 z.reset()
 z.facing=-1
 p.position=z.position+Vector3.LEFT*4
 await frames(64)
 check(z.step_count>0,"enemy footsteps")
 z.tuning.leg_crawl_chance=0
 hit("shin_R",28)
 check(not z.crawling(),"leg chance zero")
 z.tuning.leg_crawl_chance=1
 hit("shin_L",28)
 check(z.crawling() and z.damage_system.detached.is_empty() and z.is_prone(),"injury with both feet")
 await frames(55)
 var highest:=0.0
 for i in 82:
  await physics_frame
  # Outside the skeleton modifier the skeleton can still contain the old animation.
  var head_y:float=v.ragdoll.bodies[3].global_position.y if v.ragdoll.active else v.skeleton.to_global(v.joint_point("head")).y
  highest=maxf(highest,head_y-z.global_position.y)
  if i==40: await capture("transition")
 var start: float=z.position.x
 await frames(62)
 await capture("crawl")
 check(highest<1.10 and not z.is_prone() and z.crawling() and z.position.x<start-.1,"low pursuit height %.3f travel %.3f"%[highest,start-z.position.x])
 z.reset()
 z.tuning.movement_enabled=false
 z.tuning.second_wind_chance=1
 z.tuning.second_wind_delay=2.0
 z.tuning.twitch_chance=0
 await frames(10)
 check(not z.crawling(),"reset")
 hit("torso",120)
 await frames(66)
 check(v.ragdoll.active and z.revival_pending and z.twitch_left==0 and z.collision_layer==0,"physical collapse without twitch")
 await capture("still")
 var head=v.ragdoll.bodies[3]
 z.take_projectile_hit(10,head.global_position,Vector3.LEFT,head)
 await frames(5)
 check(z.health<=0 and not z.revival_pending and v.ragdoll.active,"finish on physical bone")
 z.reset()
 z.tuning.twitch_chance=1
 await frames(10)
 hit("torso",120)
 check(z.twitch_left>0,"twitch scheduled")
 await frames(105)
 check(z.revival_pending and z.twitch_left<=0,"twitch complete")
 await capture("twitch")
 await frames(115)
 check(z.health==25 and not z.is_prone() and not v.ragdoll.active and z.collision_layer==4 and z.collision_mask==3 and z.is_on_floor(),"recovered with collision")
 stage.queue_free()
 await frames(6)
 for path in ["campaign/village","campaign/hub","core/movement_course"]:
  stage=load("res://scenes/"+path+"_3d.tscn").instantiate()
  stage.load_user_settings=false
  stage.set_meta("ubertest_virtual_input",true)
  root.add_child(stage)
  var listener=stage.get_node("SofiaAudio")
  await frames(8)
  listener.breath_left=0
  z=preload("res://scripts/core/zombie_3d.gd").new()
  z.tuning=stage.combat.zombie_settings.duplicate()
  z.target=stage.player
  z.position=stage.player.position+Vector3.RIGHT*3
  stage.combat.add_child(z)
  z.tuning.second_wind_chance=1
  z.tuning.combat_enabled=false
  await frames(8)
  hit("torso",300)
  await frames(3)
  check(listener.breath_count>0,path+" breathing")
  check(z.voice.stream==z.VOICES.fall,path+" voice")
  check(z.revival_pending and z.get_node("ZombieVisual").ragdoll.active,path+" physical fall")
  stage.queue_free()
  await frames(8)
 print("SURVIVAL_AUDIO failures=",failures)
 quit(int(failures>0))

