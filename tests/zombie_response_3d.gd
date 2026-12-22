extends SceneTree

var failures := 0
var z
var v
var camera: Camera3D
var samples := 0
var worst_radius := 0.0
var bad_joint := 0.0

func _initialize(): run.call_deferred()

func frames(n):
 for i in n: await physics_frame

func check(ok,label):
 print("PASS " if ok else "FAIL ",label)
 if not ok: failures+=1

func hit(part,amount):
 for box in z.damage_system.live_hitboxes:
  if box.part==part:
   z.take_projectile_hit(amount,box.area.global_position,Vector3.RIGHT,box.area)
   return
 check(false,"hitbox "+part)

func capture(label):
 if DisplayServer.get_name()=="headless": return
 camera.global_position=z.global_position+Vector3(0,.94,4)
 await RenderingServer.frame_post_draw
 var path=preload("res://tools/media_paths.gd").path("docs/zombie_response_20261215/"+label+".png")
 var image=root.get_texture().get_image()
 image.resize(900,506)
 image.save_png(path)

func inspect_skin():
 var rig: Skeleton3D=v.skeleton
 var mesh: MeshInstance3D=v.damage_geometry.source
 var pelvis: Vector3=v.joint_point("pelvis")
 for i in rig.get_bone_count():
  if rig.get_bone_name(i)!="pelvis":
   bad_joint=maxf(bad_joint,rig.get_bone_pose_position(i).distance_to(rig.get_bone_rest(i).origin))
 samples+=1
 if samples%12!=1: return
 var skin: Array[Transform3D]=[]
 for bind in mesh.skin.get_bind_count():
  var bone=rig.find_bone(mesh.skin.get_bind_name(bind))
  skin.append(rig.get_bone_global_pose(bone)*mesh.skin.get_bind_pose(bind))
 var arrays=mesh.mesh.surface_get_arrays(0)
 var vertices: PackedVector3Array=arrays[Mesh.ARRAY_VERTEX]
 var weights: PackedFloat32Array=arrays[Mesh.ARRAY_WEIGHTS]
 var ids: PackedInt32Array=arrays[Mesh.ARRAY_BONES]
 for i in range(0,vertices.size(),1 if samples==1 else 71):
  var point:=Vector3.ZERO
  for j in 4:
   var slot:=4*i+j
   point+=weights[slot]*(skin[ids[slot]]*vertices[i])
  if not point.is_finite(): failures+=1
  worst_radius=maxf(worst_radius,point.distance_to(pelvis))

func run():
 var stage=load("res://scenes/core/polygon_3d.tscn").instantiate()
 stage.load_user_settings=false
 root.add_child(stage)
 stage.player.set_physics_process(false)
 stage.combat.set_process(false)
 stage.combat.gun.input_driven=false
 z=stage.combat.enemies[0]
 v=z.get_node("ZombieVisual")
 stage.player.position=z.position-Vector3.RIGHT*4
 camera=Camera3D.new()
 stage.add_child(camera)
 camera.fov=33
 camera.make_current()
 z.tuning.combat_enabled=false
 z.tuning.head_return=0
 z.tuning.body_crit=0
 z.tuning.head_crit=0
 z.tuning.second_wind_chance=1
 z.tuning.second_wind_delay=1
 await frames(36)
 z.play_voice("growl")
 check(z.voice.stream==z.VOICES.growl and z.voice.playing,"growl stream")
 z.voice.stop()
 var full_speed: float=absf(z.velocity.x)
 var contacts:=0
 var drift:=0.0
 var old: Vector3=v.skeleton.to_global(v.joint_point("foot_L"))
 for i in 55:
  await physics_frame
  var foot: Vector3=v.skeleton.to_global(v.joint_point("foot_L"))
  if v.stride_phase>.05 and v.stride_phase<.45:
   drift=maxf(drift,absf(foot.x-old.x))
   contacts+=1
  old=foot
  if i==9 or i==34: await capture("walk"+str(i))
 check(contacts>=8 and drift<.008 and full_speed>.2,"stance contacts %d max drift %.4f m"%[contacts,drift])
 check(v.joint_point("hand_L").y<v.joint_point("upper_arm_L").y-.18,"arms lowered")
 full_speed = absf(z.velocity.x)
 hit("torso",12)
 check(z.voice.stream==z.VOICES.hurt and z.voice.playing,"hit voice")
 await frames(4)
 check(absf(z.velocity.x)<full_speed*.5,"slowdown %.3f -> %.3f"%[full_speed,z.velocity.x])
 hit("upper_arm_L",35)
 check(z.voice.stream==z.VOICES.impact and z.voice.playing,"impact stream")
 hit("forearm_L",35)
 hit("forearm_L",35)
 check(not z.damage_system.detached.has("forearm_L"),"upper arm trauma stays local")
 hit("forearm_L",35)
 check(z.damage_system.detached.has("forearm_L") and z.health>0,"direct forearm trauma")
 z.reset()
 await frames(5)
 for i in 5: hit("thigh_R",30)
 check(z.crawling() and z.health>0,"leg loss")
 z.reset()
 z.tuning.movement_enabled=false
 await frames(20)
 # Exercise the actual projectile query, including the broad capsule exclusion.
 var gun=stage.combat.gun
 for box in z.damage_system.live_hitboxes:
  if box.part!="shin_L": continue
  for shot in 4:
   var origin: Vector3=box.area.global_position+Vector3.BACK
   gun.projectiles.append({"position":origin,"origin":origin,"velocity":Vector3.FORWARD*120,"life":1.0,"damage":35.0,"exclude":[],"distance":0.0,"finished":false,"weapon_id":"test"})
   await frames(2)
 check(z.crawling() and z.damage_system.detached.has("shin_L"),"projectile hitboxes "+str(z.damage_system.detached))
 z.reset()
 z.tuning.movement_enabled=true
 await frames(5)
 hit("torso",110)
 check(z.revival_pending and z.is_prone() and z.voice.stream==z.VOICES.fall and z.voice.playing,"fall")
 await frames(48)
 await capture("down")
 await frames(95)
 check(not z.revival_pending and not z.is_prone() and is_equal_approx(z.health,25),"revival")
 hit("torso",60)
 check(z.health<=0,"only once")
 z.reset()
 await frames(6)
 hit("torso",110)
 hit("head",10)
 check(z.health<=0 and not z.revival_pending,"finish on floor")
 z.reset()
 await frames(6)
 hit("head",110)
 check(z.health<=0,"fatal head hit")
 z.reset()
 z.tuning.second_wind_chance=0
 await frames(12)
 hit("torso",110)
 check(z.health<=0,"no revival")
 var rag=v.ragdoll
 rag.simulator.modification_processed.connect(inspect_skin)
 await frames(35)
 await capture("dead")
 stage.paused=true
 await frames(8)
 stage.paused=false
 await frames(100)
 await capture("settled")
 check(rag.bodies[0].global_position.distance_to(z.global_position)<3,"remains on stage after pause")
 rag.bodies[5].global_position+=Vector3.RIGHT*4
 await frames(8)
 z.damage_system.sever_part("upper_arm_L",Vector3.RIGHT)
 await frames(105)
 await capture("after")
 check(samples>20 and worst_radius<1.6 and bad_joint<.002,"skin samples %d radius %.3f joint error %.4f"%[samples,worst_radius,bad_joint])
 print("ZOMBIE_RESPONSE failures=",failures)
 stage.queue_free()
 await frames(5)
 quit(int(failures>0))
