extends SceneTree

var failures := 0

func _initialize() -> void: run.call_deferred()

func check(ok: bool,label: String) -> void:
 if not ok:
  failures += 1
  print("FAIL ",label)

func frames(n: int) -> void:
 for i in n: await physics_frame

func run() -> void:
 for path in ["core/polygon","campaign/village","campaign/hub","core/movement_course"]:
  var stage = load("res://scenes/"+path+"_3d.tscn").instantiate()
  stage.load_user_settings = false
  stage.set_meta("ubertest_virtual_input",true)
  root.add_child(stage)
  await frames(5)
  var c = stage.combat
  var z = preload("res://scripts/core/zombie_3d.gd").new()
  z.tuning = c.zombie_settings.duplicate()
  z.tuning.body_crit=0
  z.tuning.head_crit=0
  z.target = stage.player
  z.position = stage.player.position+Vector3(2,30,0)
  c.add_child(z)
  z.set_physics_process(false)
  var v = z.get_node("ZombieVisual")
  var pose = v.hit_pose
  var rig = v.skeleton
  var chest: int = rig.find_bone("chest")
  var samples := []
  pose.modification_processed.connect(func(): samples.append(rig.get_bone_global_pose(chest).basis))
  await frames(3)
  var fx = c.effects
  var gun = c.gun
  gun.input_driven = false
  gun.tuning.sound_enabled = false
  z.damage_system.update_live_hitboxes()
  await frames(2)
  gun.tuning.hip_spread = 0
  gun.tuning.hip_max_spread = 0
  gun.tuning.bullet_speed = 2400
  var p: Vector3 = rig.global_transform*rig.get_bone_global_pose(chest).origin
  var capture: bool = DisplayServer.get_name()!="headless" and path=="core/polygon"
  if capture:
   var cam := Camera3D.new()
   stage.add_child(cam)
   cam.position = p+Vector3.BACK*2
   cam.fov = 46
   cam.make_current()
  check(gun.fire(p-Vector3.RIGHT,Vector3.RIGHT),path+" shot")
  await frames(5)
  check(z.health>0 and z.health<100 and pose.active and not fx.bursts.is_empty(),path+" shot feedback "+str([z.health,pose.active,fx.last_impact]))
  if capture:
   await RenderingServer.frame_post_draw
   var output = preload("res://tools/media_paths.gd").path("docs/zombie_impact_20261215/hit.png")
   print(output)
   check(root.get_texture().get_image().save_png(output)==OK,"capture")
  z.take_projectile_hit(5,z.global_position,Vector3.LEFT)
  samples.clear()
  await frames(4)
  check(not samples.is_empty() and not samples.back().is_equal_approx(rig.get_bone_global_pose(chest).basis),path+" modified chest")
  check(pose.axis.z>0 and pose.bone==chest,path+" direction")
  stage.paused = true
  var phase: float = pose.phase
  await frames(4)
  check(pose.phase==phase,path+" pause")
  stage.paused = false
  await frames(20)
  check(not pose.active and fx.bursts.is_empty(),path+" decay")
  for box in z.damage_system.live_hitboxes:
   if box.part in ["head","forearm_L","forearm_R"]:
    z.take_projectile_hit(1,box.area.global_position,Vector3.RIGHT,box.area)
    var expected := "neck" if box.part=="head" else "upper_arm_"+str(box.part).right(1)
    check(pose.active and rig.get_bone_name(pose.bone)==expected,path+" "+box.part)
  z.reset()
  z.tuning.hit_pose_enabled = false
  z.take_projectile_hit(1,z.global_position,Vector3.RIGHT)
  check(not pose.active,path+" disabled")
  z.tuning.hit_pose_enabled = true
  z.take_projectile_hit(1,z.global_position,Vector3.RIGHT)
  z.reset()
  check(not pose.active,path+" reset")
  print(path," cumulative failures ",failures)
  stage.queue_free()
  await frames(12)
 await frames(90)
 quit(1 if failures else 0)
