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
 elif host.stun_left>0: clip = "stunned"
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
