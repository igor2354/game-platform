extends Node3D
const ASSET = preload("res://resources/core/zombie_3d/ZombieRig.glb")
var host: CharacterBody3D
var model: Node3D
var animator: AnimationPlayer
var skeleton: Skeleton3D
var crawl_arms: Array[Vector3i] = []
var ragdoll: Node
var damage_geometry: Node
var current := ""
var was_paused := false
var resume_after_pause := false
var pose_clock := 0.0
var recovery_from: Array[Transform3D] = []
var recovery_middle: Array[Transform3D] = []
var recovery_to: Array[Transform3D] = []
var recovery_pending := false
var recovery_active := false
func _ready() -> void:
 host = get_parent()
 model = ASSET.instantiate()
 add_child(model)
 animator = model.find_children("*","AnimationPlayer",true,false)[0]
 ragdoll = preload("res://scripts/core/death_ragdoll_3d.gd").new()
 add_child(ragdoll)
 skeleton = model.find_children("*","Skeleton3D",true,false)[0]
 var segments := [["pelvis","spine",9,.15],["spine","chest",8,.14],["chest","neck",9,.17],["head","",4,.1]]
 for side in ["L","R"]:
  segments.append_array([["upper_arm_"+side,"forearm_"+side,2,.065],["forearm_"+side,"hand_"+side,1.5,.05],["thigh_"+side,"shin_"+side,6,.085],["shin_"+side,"foot_"+side,4,.06],["foot_"+side,"",1,.05]])
  crawl_arms.append(Vector3i(skeleton.find_bone("upper_arm_"+side),skeleton.find_bone("forearm_"+side),skeleton.find_bone("hand_"+side)))
 ragdoll.prepare(skeleton,segments)
 var source_mesh: MeshInstance3D = model.find_children("*", "MeshInstance3D", true, false)[0]
 damage_geometry = preload("res://scripts/core/zombie_damage_geometry_3d.gd").new()
 damage_geometry.name = "DamageGeometry"
 add_child(damage_geometry)
 if not damage_geometry.prepare(skeleton, source_mesh):
  push_error("Zombie geometry partition failed")
 if host.is_zombie:
  host.damage_system = preload("res://scripts/core/anatomical_damage_3d.gd").new()
  host.damage_system.name = "AnatomicalDamage"
  host.add_child(host.damage_system)
  host.damage_system.prepare(host, skeleton, damage_geometry, ragdoll)
  host.damage_system.tuning = host.get_parent().stage.anatomical_settings
 for clip in ["idle","shamble","pursuit","stunned"]:
  animator.get_animation(clip).loop_mode = Animation.LOOP_LINEAR
 animator.mixer_applied.connect(func():
  if host.is_zombie and host.crossing_obstacle() and host.health>0 and not ragdoll.active:
   reach_over_obstacle()
  elif host.knockdown_left>0 and host.health>0 and not ragdoll.active and not recovery_active and animator.current_animation_position>.18:
   ground_recovery_limbs(0.0,1.0)
 )
func _process(_dt: float) -> void:
 if host.health<=0:
  if not ragdoll.active:
   animator.pause()
   ragdoll.start(host.velocity,host.death_impulse,host.death_point)
  return
 elif ragdoll.active and host.has_node("BlastRecovery"):
  animator.pause()
  return
 elif ragdoll.active:
  ragdoll.stop()
  current = ""
 var paused: bool = ragdoll.stage.paused or host.test_frozen
 if paused:
  if not was_paused: resume_after_pause = animator.is_playing()
  was_paused = true
  animator.pause()
  return
 if was_paused and resume_after_pause: animator.play()
 was_paused = false
 if host.get_up_left>0:
  if not recovery_active: prepare_recovery()
  play_recovery(1.0-host.get_up_left/host.GET_UP_SECONDS)
  return
 elif recovery_active:
  cancel_recovery()
  current = ""
 var crossing: bool = host.is_zombie and host.crossing_obstacle()
 var crawler: bool = host.is_zombie and (host.crawling() or crossing) and host.knockdown_left<=0
 var bite: bool = host.is_zombie and host.biting() and host.state=="attack"
 pose_clock += _dt
 var crawl_angle := deg_to_rad(84.0) if crawler else 0.0
 if crawler and absf(host.velocity.x)>.02: crawl_angle += .045*sin(pose_clock*8.0)
 if bite: crawl_angle += .18*sin(PI*clampf(1.0-host.attack_left/maxf(.01,host.tuning.attack_windup),0,1))
 model.rotation.x = lerp_angle(model.rotation.x,crawl_angle,1-exp(-_dt/.11))
 # The imported rig pivots at the feet. Center the inclined torso over
 # the collision body and keep it close to the top of the obstacle.
 model.position.y = lerpf(model.position.y,.10 if crossing else (.32 if crawler else 0.0),1-exp(-_dt/.11))
 model.position.z = lerpf(model.position.z,-.74 if crossing else 0.0,1-exp(-_dt/.11))
 var clip := "idle"
 if host.health<=0: clip = "dead"
 elif host.knockdown_left>0: clip = "knocked_down"
 elif host.stun_left>0 or host.stagger_left>0: clip = "stunned"
 elif host.state=="attack" and not bite: clip = "attack"
 elif absf(host.velocity.x)>.02: clip = "pursuit" if host.state=="chase" else "shamble"
 if current!=clip:
  animator.play(clip,.18)
  current = clip
 elif not animator.is_playing() and clip in ["idle","shamble","pursuit","stunned"]: animator.play()
 if clip in ["shamble","pursuit"]:
  animator.speed_scale = clampf(absf(host.velocity.x)*animator.get_animation(clip).length/.9,.1,3)
 elif clip=="attack": animator.speed_scale = animator.get_animation(clip).length/maxf(.1,host.tuning.attack_windup)
 else: animator.speed_scale = 1
 animator.speed_scale *= host.motion_time_factor
 var wanted := PI/2 if host.facing>0 else -PI/2
 rotation.y = lerp_angle(rotation.y,wanted,1-exp(-_dt/.12))

func cancel_recovery() -> void:
 recovery_from.clear()
 recovery_middle.clear()
 recovery_to.clear()
 recovery_pending = false
 recovery_active = false
 current = ""

func capture_blast_recovery(destination: Vector3) -> void:
 # Preserve the final physical pose in the new actor coordinates, so the
 # visual never jumps from the fallen body to the standing spawn origin.
 recovery_from.clear()
 var shift := skeleton.global_basis.inverse()*(host.global_position-destination)
 for i in skeleton.get_bone_count():
  var pose: Transform3D = ragdoll.physical_pose[i] if ragdoll.physical_pose.size()==skeleton.get_bone_count() else skeleton.get_bone_pose(i)
  if skeleton.get_bone_parent(i)<0: pose.origin += shift
  recovery_from.append(pose)
 recovery_pending = true
 recovery_active = false

func sample_animation(clip: String, fraction: float) -> Array[Transform3D]:
 animator.play(clip)
 animator.seek(animator.get_animation(clip).length*fraction,true)
 animator.pause()
 var poses: Array[Transform3D] = []
 for i in skeleton.get_bone_count(): poses.append(skeleton.get_bone_pose(i))
 return poses

func prepare_recovery() -> void:
 if not recovery_pending:
  recovery_from.clear()
  for i in skeleton.get_bone_count(): recovery_from.append(skeleton.get_bone_pose(i))
 # Use the existing native poses; the intermediate support position has
 # bent legs and a lifted torso rather than a rigid rotation of the corpse.
 var support := sample_animation("shamble",.28)
 recovery_to = sample_animation("idle",0.0)
 recovery_middle.clear()
 for i in skeleton.get_bone_count():
  var name := skeleton.get_bone_name(i)
  var middle := recovery_from[i].interpolate_with(recovery_to[i],.48)
  if name=="pelvis":
   # Stay low until the feet are drawn underneath the body.
   middle.origin = recovery_from[i].origin.lerp(recovery_to[i].origin,.32)
  if name.begins_with("thigh_") or name.begins_with("shin_") or name.begins_with("foot_"):
   middle.basis = middle.basis.orthonormalized().slerp(support[i].basis.orthonormalized(),.55)
  recovery_middle.append(middle)
 recovery_pending = false
 recovery_active = true
 current = "getting_up"

func play_recovery(progress: float) -> void:
 var phase := clampf(progress,0.0,1.0)
 var first := phase<.58
 var mix := smoothstep(0.0,.58,phase) if first else smoothstep(.58,1.0,phase)
 for i in skeleton.get_bone_count():
  var a := recovery_from[i] if first else recovery_middle[i]
  var b := recovery_middle[i] if first else recovery_to[i]
  skeleton.set_bone_pose(i,a.interpolate_with(b,mix))
 ground_recovery_limbs(phase,smoothstep(0.0,.16,phase)*(1.0-smoothstep(.84,1.0,phase)))
 # The rig's source has a feet-level root. Keep the transitional support
 # above the floor without changing segment lengths.
 var lowest := INF
 for name in ["foot_L","foot_R","shin_L","shin_R","hand_L","hand_R","pelvis","chest"]:
  var index := skeleton.find_bone(name)
  if index>=0: lowest = minf(lowest,skeleton.to_global(skeleton.get_bone_global_pose(index).origin).y-host.global_position.y)
 var offset := clampf(.04-lowest,0.0,.22)*sin(PI*phase)
 if offset>.0001:
  for i in skeleton.get_bone_count():
   if skeleton.get_bone_parent(i)<0:
    var pose := skeleton.get_bone_pose(i)
    pose.origin += skeleton.global_basis.inverse()*Vector3.UP*offset
    skeleton.set_bone_pose(i,pose)

func joint_point(name: String) -> Vector3:
 return skeleton.get_bone_global_pose(skeleton.find_bone(name)).origin

func aim_segment(index: int,child: int,target: Vector3) -> void:
 var pose := skeleton.get_bone_global_pose(index)
 var old := skeleton.get_bone_global_pose(child).origin-pose.origin
 var wanted := target-pose.origin
 if old.length_squared()<.000001 or wanted.length_squared()<.000001: return
 pose.basis = Basis(Quaternion(old.normalized(),wanted.normalized()))*pose.basis
 skeleton.set_bone_global_pose(index,pose)

func ground_limb(upper_name: String,joint_name: String,end_name: String,goal: Vector3,pole: Vector3) -> void:
 var upper := skeleton.find_bone(upper_name)
 var joint := skeleton.find_bone(joint_name)
 var end := skeleton.find_bone(end_name)
 var a := skeleton.get_bone_global_pose(upper).origin
 var b := skeleton.get_bone_global_pose(joint).origin
 var c := skeleton.get_bone_global_pose(end).origin
 var first := a.distance_to(b)
 var second := b.distance_to(c)
 var ray := goal-a
 if ray.length_squared()<.000001: return
 var direction := ray.normalized()
 var distance := clampf(ray.length(),absf(first-second)+.004,first+second-.004)
 var bend := pole-a
 bend -= direction*bend.dot(direction)
 if bend.length_squared()<.000001: bend = direction.cross(Vector3.RIGHT)
 if bend.length_squared()<.000001: bend = direction.cross(Vector3.UP)
 bend = bend.normalized()
 var along := (first*first+distance*distance-second*second)/(2.0*distance)
 var mid := a+direction*along+bend*sqrt(maxf(0.0,first*first-along*along))
 aim_segment(upper,joint,mid)
 aim_segment(joint,end,a+direction*distance)

func ground_recovery_limbs(phase: float,weight: float) -> void:
 if weight<=.001: return
 var floor_y := skeleton.to_local(host.global_position).y
 var pelvis := joint_point("pelvis")
 for side: String in ["L","R"]:
  if not host.is_zombie or not host.limb_missing("foot",side):
   var foot_name: String = "foot_"+side
   var foot := joint_point(foot_name)
   var target := foot
   target.y = floor_y+.095
   # Draw one foot forward and the other under the pelvis before rising.
   var tuck := smoothstep(.06,.43,phase)*(1.0-smoothstep(.62,1.0,phase))
   target.z = lerpf(foot.z,pelvis.z+(.22 if side=="L" else -.13),tuck)
   ground_limb("thigh_"+side,"shin_"+side,foot_name,foot.lerp(target,weight),pelvis+Vector3(0,-.15,.65))
   var index := skeleton.find_bone(foot_name)
   var pose := skeleton.get_bone_global_pose(index)
   pose.basis = pose.basis.orthonormalized().slerp(skeleton.get_bone_global_rest(index).basis.orthonormalized(),weight*.75)
   skeleton.set_bone_global_pose(index,pose)
  var hand_weight := weight*(1.0-smoothstep(.43,.72,phase))
  if hand_weight>.001 and (not host.is_zombie or not host.limb_missing("hand",side)):
   var shoulder := joint_point("upper_arm_"+side)
   var hand := joint_point("hand_"+side)
   var support := Vector3(shoulder.x+(.05 if side=="L" else -.05),maxf(floor_y+.09,shoulder.y-.43),shoulder.z+.16)
   ground_limb("upper_arm_"+side,"forearm_"+side,"hand_"+side,hand.lerp(support,hand_weight),shoulder+Vector3(.12 if side=="L" else -.12,-.1,-.35))

func reach_over_obstacle() -> void:
 var ahead: Vector3 = Vector3.RIGHT*host.facing
 var obstacle: RigidBody3D = host.obstacle
 var center_x := obstacle.global_position.x
 var half_width: float = obstacle.dimensions.x*.46
 for i in crawl_arms.size():
  var arm := crawl_arms[i]
  var shoulder := skeleton.to_global(skeleton.get_bone_global_pose(arm.x).origin)
  var wave := sin(host.position.x*12+i*PI)
  var target := shoulder+ahead*(.21+.115*wave)
  target.x = clampf(target.x,center_x-half_width,center_x+half_width)
  target.y = maxf(host.obstacle_top+.035+.07*maxf(0.0,wave),shoulder.y-.27)
  var from := skeleton.get_bone_global_pose(arm.x).origin
  var elbow := skeleton.get_bone_global_pose(arm.y).origin
  var wrist := skeleton.get_bone_global_pose(arm.z).origin
  var upper := from.distance_to(elbow)
  var lower := elbow.distance_to(wrist)
  var reach := skeleton.to_local(target)-from
  var direction := reach.normalized()
  var distance := clampf(reach.length(),absf(upper-lower)+.005,upper+lower-.005)
  var along := (upper*upper-lower*lower+distance*distance)/(2.0*distance)
  var side := signf(shoulder.z-host.global_position.z)
  var elbow_hint := skeleton.global_basis.inverse()*(-ahead+Vector3.BACK*side*.8+Vector3.DOWN*.18)
  var bend := (elbow_hint-direction*elbow_hint.dot(direction)).normalized()
  var elbow_target := from+direction*along+bend*sqrt(maxf(0.0,upper*upper-along*along))
  aim_crawl_bone(arm.x,arm.y,elbow_target)
  aim_crawl_bone(arm.y,arm.z,from+direction*distance)

func aim_crawl_bone(index: int, child: int, target: Vector3) -> void:
 var pose := skeleton.get_bone_global_pose(index)
 var forward := skeleton.get_bone_global_pose(child).origin-pose.origin
 var desired := target-pose.origin
 if forward.length_squared()<.00001 or desired.length_squared()<.00001: return
 pose.basis = Basis(Quaternion(forward.normalized(),desired.normalized()))*pose.basis
 skeleton.set_bone_global_pose(index,pose)
