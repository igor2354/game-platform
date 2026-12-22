extends SceneTree

const MEDIA = preload("res://tools/media_paths.gd")
const Z = preload("res://scripts/core/zombie_3d.gd")
var failures := 0
var export_cycles := "--cycles" in OS.get_cmdline_user_args()

func _initialize(): run.call_deferred()

func check(ok: bool, label: String):
 if not ok:
  failures+=1
  print("FAIL ",label)

func capture(camera: Camera3D,z,frame: int):
 if DisplayServer.get_name()=="headless": return
 camera.global_position=z.global_position+Vector3(0,.92,3.8)
 await RenderingServer.frame_post_draw
 var image=root.get_texture().get_image()
 image.resize(900,506)
 var path=MEDIA.path("docs/zombie_classes_20261215/class%d_%d.png"%[z.kind,frame])
 check(image.save_png(path)==OK,"save "+path)

func run():
 var scene=load("res://scenes/core/polygon_3d.tscn").instantiate()
 scene.load_user_settings=false
 root.add_child(scene)
 scene.player.set_physics_process(false)
 scene.combat.set_process(false)
 # Keep the comparison camera independent of the player's field of view.
 scene.fog_of_war.process_mode=Node.PROCESS_MODE_DISABLED
 scene.player.position=scene.combat.enemies[0].home+Vector3.LEFT*4
 var camera=Camera3D.new()
 scene.add_child(camera)
 camera.fov=34
 camera.make_current()
 var roster=[]
 for z in scene.combat.enemies:
  roster.append(z.kind)
  z.hide()
  z.set_physics_process(false)
  var v=z.get_node("ZombieVisual")
  v.set_process(false)
  v.animator.callback_mode_process=AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
 check(roster==[Z.Kind.FRAIL,Z.Kind.WALKER,Z.Kind.FRESH],"spawn rotation")
 var settings=scene.combat.zombie_settings
 var overlay=scene.combat.zombie_overlay
 check("Классы" in overlay.groups and overlay.rows.has("fresh_speed"),"class controls")
 var copy=CoreZombieSettings.new()
 copy.apply_values(settings.as_dictionary())
 check(copy.as_dictionary()==settings.as_dictionary(),"parameter round trip")
 for z in scene.combat.enemies:
  z.position=scene.combat.enemies[0].home
  z.show()
  check(z.health==[100,60,100,180][z.kind],"HP "+str(z.kind))
  var v=z.get_node("ZombieVisual")
  var s: Skeleton3D=v.skeleton
  v.rotation.y=-PI/2
  v.stride_weight=1
  v.upright_weight=1
  z.state="chase"
  var length: float=v.stride_length()
  v.animator.play("pursuit")
  var drift:=0.0
  var scale_error:=0.0
  var bad:=false
  for i in 16000:
   v.stride_phase=fposmod(i*.0197,1)
   v.animator.advance(1.0/60)
   if i%50!=0 and i!=15999: continue
   for j in s.get_bone_count():
    var pose:=s.get_bone_pose(j)
    if not pose.is_finite(): bad=true
    scale_error=maxf(scale_error,pose.basis.get_scale().distance_to(s.get_bone_rest(j).basis.get_scale()))
    if s.get_bone_name(j)!="pelvis":
     drift=maxf(drift,pose.origin.distance_to(s.get_bone_rest(j).origin))
  print("class ",z.kind," HP ",z.health," scales ",scale_error," offsets ",drift)
  check(not bad and scale_error<.0001 and drift<.0001,"long pursuit")
  var speed: float=settings.chase_speed*z.gait_speed()/z.U
  z.last_known=z.position+Vector3.LEFT*4
  z.seen_left=1
  z.move_awareness(1.0/60,true,false,-1)
  check(is_equal_approx(z.velocity.x,-speed),"chase speed")
  var count:=roundi(120*length/speed)
  var frames: Array=[]
  var heights: Array=[]
  var left_heights: Array=[]
  for i in count+1:
   var phase:=float(i)/count
   v.stride_phase=fposmod(phase,1.0)
   v.animator.seek(v.animator.get_animation("pursuit").length*v.stride_phase,true)
   var row: Dictionary={}
   for j in s.get_bone_count():
    var q:=s.get_bone_pose_rotation(j).normalized()
    var p:=s.get_bone_pose_position(j)
    row[s.get_bone_name(j)]=[p.x,p.y,p.z,q.x,q.y,q.z,q.w]
   frames.append(row)
   heights.append(v.joint_point("foot_R").y)
   left_heights.append(v.joint_point("foot_L").y)
   if i in [roundi(count*.14),roundi(count*.68)]: await capture(camera,z,i)
  print("speed ",speed," length ",length," right lift ",heights.max()-heights.min())
  check(heights.max()-heights.min()>.025,"foot lift")
  match z.kind:
   Z.Kind.WALKER: check(left_heights.max()-left_heights.min()<.06,"short shuffle")
   Z.Kind.FRAIL: check(left_heights.max()>heights.max()+.07,"limp")
   Z.Kind.FRESH: check(heights.max()-heights.min()>.2,"running stride")
  for bone in frames[0]:
   var first=frames[0][bone]
   var last=frames[-1][bone]
   var dot:=0.0
   for k in range(3,7): dot+=first[k]*last[k]
   check(absf(dot)>.9999,"loop "+bone)
  if export_cycles:
   var file=FileAccess.open(MEDIA.path("docs/zombie_classes_20261215/cycle%d.json"%z.kind),FileAccess.WRITE)
   file.store_string(JSON.stringify({"frames":frames,"length":length,"kind":z.LABELS[z.kind]}))
   file.close()
  z.hide()
  settings.classes_enabled=false
  z.reset()
  check(z.kind==0 and z.health==100 and z.gait_speed()==1,"disable")
  settings.classes_enabled=true
  z.reset()
  check(z.kind==z.spawn_kind and z.health==z.maximum_health(),"restore")
 scene.queue_free()
 await physics_frame
 print("ZOMBIE_CLASSES failures=",failures)
 quit(int(failures>0))
