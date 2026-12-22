extends Node3D

# Applied after the clip. Godot restores the base pose after skinning.
class HitPose extends SkeletonModifier3D:
 var bone := -1
 var axis := Vector3.ZERO
 var angle := 0.0
 var phase := 0.0
 func _process_modification() -> void:
  var rig := get_skeleton()
  var pose := rig.get_bone_global_pose(bone)
  var weight := smoothstep(0.0,.18,phase)*(1.0-smoothstep(.18,1.0,phase))
  var local_axis := (rig.global_basis.inverse()*axis).normalized()
  pose.basis = Basis(local_axis,angle*weight)*pose.basis
  rotate_only(rig,bone,pose.basis)

 # Global pose writes decompose parent-relative transforms back into scale
 # and position. Clips without scale tracks then carry that drift forever.
 static func rotate_only(rig: Skeleton3D,index: int,basis: Basis) -> void:
  var parent := rig.get_bone_parent(index)
  if parent>=0:
   basis = rig.get_bone_global_pose(parent).basis.inverse()*basis
  rig.set_bone_pose_rotation(index,basis.orthonormalized().get_rotation_quaternion())

var hit_pose := HitPose.new()

func react_to_hit(part: String,direction: Vector3,damage: float) -> void:
 if ragdoll.active or not direction.is_finite(): return
 var bone := "chest"
 var scale_factor := 1.0
 if part in ["head","neck"]:
  bone = "neck"
 elif part.begins_with("upper_arm") or part.begins_with("forearm") or part.begins_with("hand"):
  bone = "upper_arm_"+part.right(1)
 elif part.begins_with("thigh") or part.begins_with("shin") or part.begins_with("foot"):
  scale_factor = .45
 var axis := (Vector3.DOWN if bone.begins_with("upper_arm") else Vector3.UP).cross(direction)
 if axis.length_squared()<.0001: return
 hit_pose.bone = skeleton.find_bone(bone)
 hit_pose.axis = axis.normalized()
 hit_pose.angle = deg_to_rad(host.tuning.hit_pose_angle)*scale_factor*clampf(damage/25.0,.5,1.0)
 hit_pose.phase = 0.0
 hit_pose.active = hit_pose.bone>=0

const LOOKS = {
 "rural1":preload("res://resources/core/zombie_3d/looks/rural1.res"),
 "rural2":preload("res://resources/core/zombie_3d/looks/rural2.res"),
 "rural3":preload("res://resources/core/zombie_3d/looks/rural3.res"),
 "army0":preload("res://resources/core/zombie_3d/looks/army0.res"),
 "army1":preload("res://resources/core/zombie_3d/looks/army1.res"),
 "army2":preload("res://resources/core/zombie_3d/looks/army2.res"),
 "army3":preload("res://resources/core/zombie_3d/looks/army3.res"),
}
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
var stride_phase := 0.0
var last_feet := Vector3.ZERO
var stride_weight := 0.0
var upright_weight := 0.0
var recovery_from: Array[Transform3D] = []
var recovery_middle: Array[Transform3D] = []
var recovery_to: Array[Transform3D] = []
var recovery_pending := false
var recovery_active := false
var crawl_recovery := false
var crawl_start := Transform3D.IDENTITY
var crawl_pelvis := Vector3.ZERO
const CRAWL_POSE := Transform3D(Basis(Vector3.RIGHT,deg_to_rad(84.0)),Vector3(0,.11,-.82))
func _ready() -> void:
 host = get_parent()
 last_feet = host.global_position
 model = ASSET.instantiate()
 add_child(model)
 animator = model.find_children("*","AnimationPlayer",true,false)[0]
 if host.is_zombie and not animator.has_animation("grab"):
  animator.get_animation_library("").add_animation("grab",preload("res://resources/core/zombie_3d/grab.res"))
 ragdoll = preload("res://scripts/core/death_ragdoll_3d.gd").new()
 add_child(ragdoll)
 skeleton = model.find_children("*","Skeleton3D",true,false)[0]
 hit_pose.active = false
 skeleton.add_child(hit_pose)
 var segments := [["pelvis","spine",9,.21],["spine","chest",8,.18],["chest","neck",9,.20],["head","",4,.1]]
 for side in ["L","R"]:
  segments.append_array([["upper_arm_"+side,"forearm_"+side,2,.065],["forearm_"+side,"hand_"+side,1.5,.05],["thigh_"+side,"shin_"+side,6,.085],["shin_"+side,"foot_"+side,4,.06],["foot_"+side,"",1,.05]])
  crawl_arms.append(Vector3i(skeleton.find_bone("upper_arm_"+side),skeleton.find_bone("forearm_"+side),skeleton.find_bone("hand_"+side)))
 ragdoll.prepare(skeleton,segments)
 var source_mesh: MeshInstance3D = model.find_children("*", "MeshInstance3D", true, false)[0]
 if host.is_zombie:
  var look:String = host.get_meta("look",host.tuning.pick_look(host.military))
  host.set_meta("look",look)
  if look!="rural0":
   source_mesh.mesh = LOOKS[look]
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
  if host.is_zombie and host.pulling and host.health>0 and not ragdoll.active:
   var weight := smoothstep(0,.7,host.shove_charge/host.tuning.shove_delay)
   for side in ["L","R"]:
    var upper: String = "upper_arm_"+side
    var hand: String = "hand_"+side
    var goal: Vector3 = host.target.global_position+Vector3(-host.facing*.12,.16,.09 if side=="L" else -.09)
    var pole := skeleton.to_global(joint_point(upper))+Vector3.DOWN*.36
    ground_limb(upper,"forearm_"+side,hand,joint_point(hand).lerp(skeleton.to_local(goal),weight),skeleton.to_local(pole))
  elif host.is_zombie and host.crossing_obstacle() and host.health>0 and not ragdoll.active:
   reach_over_obstacle()
  elif host.is_zombie and host.crawling() and host.health>0 and not host.is_prone() and not ragdoll.active and model.rotation.x>1.3 and host.state!="attack":
   crawl_on_floor(1.0)
  elif host.knockdown_left>0 and host.health>0 and not ragdoll.active and not recovery_active and animator.current_animation_position>.18:
   ground_recovery_limbs(0.0,1.0)
  elif host.is_zombie and host.health>0 and not ragdoll.active and not recovery_active and upright_weight>0.0:
   upright_pose()
 )

# The positive Z axis is the rig's front. During stance the foot moves back
# exactly as far as the actor advanced. Only the returning foot lifts.
func stride_length() -> float:
 if not host.is_zombie: return .88
 match host.kind:
  host.Kind.WALKER: return .64
  host.Kind.FRESH: return 1.28
 return .88

func upright_pose() -> void:
 var walker: bool = host.kind==host.Kind.WALKER
 var frail: bool = host.kind==host.Kind.FRAIL
 var fresh: bool = host.kind==host.Kind.FRESH
 var length := stride_length()
 var stance := .43 if fresh else .56 if walker else .5
 var pelvis := skeleton.find_bone("pelvis")
 var p := skeleton.get_bone_pose_position(pelvis)
 var sway := sin(TAU*stride_phase)
 var bob := cos(TAU*2*stride_phase)
 var lateral := .052 if frail else .018 if fresh else .032
 var rise := .877-.026*stride_weight*bob
 if walker: rise = .872-.014*stride_weight*bob
 if frail: rise -= .036*stride_weight*maxf(0,sway)
 if fresh: rise = .868-.045*stride_weight*cos(TAU*2*(stride_phase-.19))
 p.x = lerpf(p.x,lateral*sway*stride_weight,upright_weight)
 p.y = lerpf(p.y,rise,upright_weight)
 p.z = lerpf(p.z,0.0,upright_weight)
 skeleton.set_bone_pose_position(pelvis,p)
 var bracing:bool = host.balance_time>0 and host.stagger_left>0
 if walker or frail or fresh or bracing:
  var spine := skeleton.find_bone("spine")
  var lean := .21 if walker else .16 if fresh else .10
  if bracing: lean = .09+host.balance_angle
  var tilt := .11*sway if frail else .025*sway
  var base := skeleton.get_bone_rest(spine).basis.get_rotation_quaternion()
  var target := Quaternion(Vector3.RIGHT,lean)*Quaternion(Vector3.BACK,tilt)*base
  skeleton.set_bone_pose_rotation(spine,skeleton.get_bone_pose_rotation(spine).slerp(target,upright_weight*(1.0 if bracing else stride_weight)))
 var normal := host.get_floor_normal() if host.is_on_floor() else Vector3.UP
 var slope := 0.0
 if host.is_on_floor():
  slope = -normal.x*host.facing/maxf(.55,normal.y)
 for side in ["L","R"]:
  var sign_side := 1.0 if side=="L" else -1.0
  var phase := fposmod(stride_phase+(0.0 if side=="L" else .5),1.0)
  var swing := maxf(0,(phase-stance)/(1.0-stance))
  var extent := length*stance*.5
  var forward := extent-length*phase if phase<stance else lerpf(-extent,extent,smoothstep(0,1,swing))
  if fresh: forward -= .10*sin(TAU*swing)
  forward = lerpf(.07*sign_side,forward,stride_weight)
  var height := .105 if side=="L" else .069
  if walker: height = .04
  if frail: height = .128 if side=="L" else .033
  if fresh: height = .24
  var lift := height*sin(PI*swing)*stride_weight
  var foot: String = "foot_"+side
  var goal := Vector3(sign_side*.119,.09+lift+slope*forward,forward)
  ground_limb("thigh_"+side,"shin_"+side,foot,joint_point(foot).lerp(goal,upright_weight),Vector3(sign_side*.16,.49,.8))
  var index := skeleton.find_bone(foot)
  var pose := skeleton.get_bone_global_pose(index)
  var flat := Basis(Vector3.RIGHT,-atan(slope)+lift*1.6)*skeleton.get_bone_global_rest(index).basis
  pose.basis = pose.basis.orthonormalized().slerp(flat,upright_weight)
  HitPose.rotate_only(skeleton,index,pose.basis)
  var shoulder := joint_point("upper_arm_"+side)
  var hand: String = "hand_"+side
  var chase: bool = host.state=="chase" or host.state=="advance"
  var reach := (.29 if chase else .10)+sign_side*.055
  var swing_arm := -sign_side*stride_weight*cos(TAU*stride_phase)
  var wrist := shoulder+Vector3(.048*sign_side,-.406+.11*reach+.046*swing_arm,reach+.115*swing_arm)
  if walker: wrist = shoulder+Vector3(.055*sign_side,-.48,.065+.07*swing_arm)
  if frail and side=="R": wrist = shoulder+Vector3(-.085,-.45,.12+.065*swing_arm)
  if fresh: wrist = shoulder+Vector3(.07*sign_side,-.27+.11*swing_arm,.205+.215*swing_arm)
  if bracing:
   var spread:float = minf(1,absf(host.arm_lag)*3+absf(host.velocity.x)*.18)
   wrist += Vector3(sign_side*.23*spread,.20*spread,-host.arm_lag*.45)
  var elbow := shoulder+Vector3(.16*sign_side,-.28,-.35)
  ground_limb("upper_arm_"+side,"forearm_"+side,hand,joint_point(hand).lerp(wrist,upright_weight),elbow)

func _process(_dt: float) -> void:
 if hit_pose.active:
  if not ragdoll.stage.paused and not host.test_frozen:
   hit_pose.phase += _dt/host.tuning.hit_pose_duration
  if hit_pose.phase>=1.0 or host.health<=0 or host.is_prone() or not host.tuning.hit_pose_enabled:
   hit_pose.active = false
 if host.health<=0:
  upright_weight = 0.0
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
 var actions = ragdoll.stage.bullet_time_actions
 if host.is_zombie and actions.grabbing and actions.attacker==host and host.get_up_left<=0:
  if recovery_active: cancel_recovery()
  upright_weight = 0
  if current!="grab":
   current = "grab"
   animator.play("grab",.09,2.4)
  rotation.y = lerp_angle(rotation.y,PI/2 if host.facing>0 else -PI/2,1-exp(-_dt/.05))
  return
 if host.get_up_left>0:
  if not recovery_active: prepare_recovery()
  play_recovery(1.0-host.get_up_left/(.15 if actions.grabbing and actions.attacker==host else host.GET_UP_SECONDS))
  return
 elif recovery_active:
  cancel_recovery()
  current = ""
 var crossing: bool = host.is_zombie and host.crossing_obstacle()
 var climbing: bool = crossing and host.obstacle is StaticBody3D
 var crawler: bool = host.is_zombie and (host.crawling() or crossing) and host.knockdown_left<=0
 var bite: bool = host.is_zombie and host.biting() and host.state=="attack"
 var step := (host.global_position.x-last_feet.x)*float(host.facing)
 last_feet = host.global_position
 var standing: bool = host.is_zombie and not crawler and not host.is_prone() and host.state!="attack" and host.stun_left<=0 and (host.stagger_left<=0 or host.balance_time>0)
 # Between two physics ticks a high-refresh display can render the same
 # position twice. Keep the stride weight, advancing only by measured travel.
 var moving := standing and absf(host.velocity.x)>.01 and absf(step)<.4
 if moving: stride_phase = fposmod(stride_phase+step/stride_length(),1.0)
 stride_weight = move_toward(stride_weight,1.0 if moving else 0.0,_dt*7)
 upright_weight = move_toward(upright_weight,1.0 if standing else 0.0,_dt*8)
 pose_clock += _dt
 var crawl_angle := deg_to_rad(84.0) if crawler else 0.0
 if climbing:
  var remaining: float = host.obstacle_top-host.global_position.y
  var over: float = (host.global_position.x-host.ledge_edge)*host.facing
  crawl_angle = lerpf(.33,1.10,smoothstep(1.34,.18,remaining))*(1.0-smoothstep(-.1,.42,over))
 if crawler and absf(host.velocity.x)>.02: crawl_angle += .045*sin(pose_clock*8.0)
 if bite: crawl_angle += .18*sin(PI*clampf(1.0-host.attack_left/maxf(.01,host.tuning.attack_windup),0,1))
 model.rotation.x = lerp_angle(model.rotation.x,crawl_angle,1-exp(-_dt/.11))
 # The imported rig pivots at the feet. Center the inclined torso over
 # the collision body and keep it close to the top of the obstacle.
 model.position.y = lerpf(model.position.y,0.0 if climbing else .10 if crossing else (CRAWL_POSE.origin.y if crawler else 0.0),1-exp(-_dt/.11))
 model.position.z = lerpf(model.position.z,-.85*sin(model.rotation.x) if climbing else -.74 if crossing else CRAWL_POSE.origin.z if crawler else 0.0,1-exp(-_dt/.11))
 var clip := "idle"
 if host.health<=0: clip = "dead"
 elif host.knockdown_left>0: clip = "knocked_down"
 elif host.is_zombie and host.balance_time>0 and host.stagger_left>0: clip = "shamble"
 elif host.stun_left>0 or host.stagger_left>0: clip = "stunned"
 elif host.state=="attack" and not bite: clip = "attack"
 elif absf(host.velocity.x)>.02: clip = "pursuit" if host.state=="chase" else "shamble"
 if current!=clip:
  animator.play(clip,.18)
  current = clip
 elif not animator.is_playing() and clip in ["idle","shamble","pursuit","stunned"]: animator.play()
 if clip in ["shamble","pursuit"]:
  animator.speed_scale = clampf(absf(host.velocity.x)*animator.get_animation(clip).length/stride_length(),.1,6)
 elif clip=="attack": animator.speed_scale = animator.get_animation(clip).length/maxf(.1,host.tuning.attack_windup)
 else: animator.speed_scale = 1
 animator.speed_scale *= host.motion_time_factor
 var wanted := PI/2 if host.facing>0 else -PI/2
 rotation.y = lerp_angle(rotation.y,wanted,1-exp(-_dt/.12))

func cancel_recovery() -> void:
 crawl_recovery = false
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
 crawl_recovery = host.is_zombie and host.crawling()
 if crawl_recovery:
  crawl_start = model.transform
  var root := skeleton.find_bone("root")
  var pelvis := skeleton.find_bone("pelvis")
  crawl_pelvis = skeleton.to_global(recovery_from[root]*recovery_from[pelvis].origin)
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
 if crawl_recovery:
  # Interpolate in world space so the torso never swings through standing.
  var weight := smoothstep(0,1,phase)
  model.transform = crawl_start.interpolate_with(CRAWL_POSE,weight)
  var pelvis := skeleton.find_bone("pelvis")
  var root := skeleton.get_bone_global_pose(skeleton.find_bone("root"))
  var destination := to_global(CRAWL_POSE*recovery_to[pelvis].origin)
  skeleton.set_bone_pose_position(pelvis,root.affine_inverse()*skeleton.to_local(crawl_pelvis.lerp(destination,weight)))
  crawl_on_floor(smoothstep(.15,.64,phase))
  return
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

func crawl_on_floor(weight: float) -> void:
 if weight<=0: return
 # Lift the face and chest, keeping the hips and trailing leg near the floor.
 for key in ["spine","chest","neck","head"]:
  var index := skeleton.find_bone(key)
  var angle := -.23 if key=="spine" else -.12 if key=="chest" else -.50
  var rest := skeleton.get_bone_rest(index).basis.get_rotation_quaternion()
  skeleton.set_bone_pose_rotation(index,skeleton.get_bone_pose_rotation(index).slerp(Quaternion(Vector3.RIGHT,angle)*rest,weight))
 for side in ["L","R"]:
  var sign_side := 1.0 if side=="L" else -1.0
  var pull := sin(host.position.x*8.0)*sign_side
  var lateral: float = sign_side*host.facing
  if not host.limb_missing("foot",side):
   var thigh: String = "thigh_"+side
   var hip := skeleton.to_global(joint_point(thigh))
   var foot := hip+Vector3(-host.facing*(.735+.07*pull),0,.085*lateral)
   foot.y = host.global_position.y+.095
   var knee := hip+Vector3(-host.facing*.3,-.17,.37*lateral)
   var ankle: String = "foot_"+side
   ground_limb(thigh,"shin_"+side,ankle,joint_point(ankle).lerp(skeleton.to_local(foot),weight),skeleton.to_local(knee))
  if host.limb_missing("hand",side): continue
  var upper: String = "upper_arm_"+side
  var shoulder := skeleton.to_global(joint_point(upper))
  var hand := shoulder+Vector3(host.facing*(.18+.13*pull),0,.05*lateral)
  hand.y = host.global_position.y+.065
  var elbow := shoulder+Vector3(-host.facing*.2,-.18,.18*lateral)
  ground_limb(upper,"forearm_"+side,"hand_"+side,joint_point("hand_"+side).lerp(skeleton.to_local(hand),weight),skeleton.to_local(elbow))

func aim_segment(index: int,child: int,target: Vector3) -> void:
 var pose := skeleton.get_bone_global_pose(index)
 var old := skeleton.get_bone_global_pose(child).origin-pose.origin
 var wanted := target-pose.origin
 if old.length_squared()<.000001 or wanted.length_squared()<.000001: return
 pose.basis = Basis(Quaternion(old.normalized(),wanted.normalized()))*pose.basis
 HitPose.rotate_only(skeleton,index,pose.basis)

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
   HitPose.rotate_only(skeleton,index,pose.basis)
  var hand_weight := weight*(1.0-smoothstep(.43,.72,phase))
  if hand_weight>.001 and (not host.is_zombie or not host.limb_missing("hand",side)):
   var shoulder := joint_point("upper_arm_"+side)
   var hand := joint_point("hand_"+side)
   var support := Vector3(shoulder.x+(.05 if side=="L" else -.05),maxf(floor_y+.09,shoulder.y-.43),shoulder.z+.16)
   ground_limb("upper_arm_"+side,"forearm_"+side,"hand_"+side,hand.lerp(support,hand_weight),shoulder+Vector3(.12 if side=="L" else -.12,-.1,-.35))

func reach_over_obstacle() -> void:
 var ahead: Vector3 = Vector3.RIGHT*host.facing
 var obstacle: PhysicsBody3D = host.obstacle
 var ledge := obstacle is StaticBody3D
 var center_x: float = host.ledge_edge+host.facing*.46 if ledge else obstacle.global_position.x
 var half_width: float = .44 if ledge else obstacle.dimensions.x*.46
 if ledge:
  var remaining: float = host.obstacle_top-host.global_position.y
  for side in ["L","R"]:
   var thigh: String = "thigh_"+side
   var hip := skeleton.to_global(joint_point(thigh))
   var lift := smoothstep(.85,.12,remaining)*(1.0-smoothstep(.0,.35,(host.global_position.x-host.ledge_edge)*host.facing)) if side=="L" else 0.0
   var ankle := hip+ahead*(.38*lift-.15)
   ankle.y = host.global_position.y+.12+.4*lift
   ground_limb(thigh,"shin_"+side,"foot_"+side,skeleton.to_local(ankle),skeleton.to_local(hip+ahead*.4))
 for i in crawl_arms.size():
  var arm := crawl_arms[i]
  var shoulder := skeleton.to_global(skeleton.get_bone_global_pose(arm.x).origin)
  var wave := sin(host.position.x*12+i*PI)
  var target := shoulder+ahead*(.21+.115*wave)
  target.x = clampf(target.x,center_x-half_width,center_x+half_width)
  target.y = maxf(host.obstacle_top+.035+.07*maxf(0.0,wave),shoulder.y-.27)
  if ledge:
   target.x = clampf(shoulder.x,center_x-half_width,center_x+half_width)
   target.y = host.obstacle_top+.045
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
 HitPose.rotate_only(skeleton,index,pose.basis)
