extends Node3D
const ASSET = preload("res://resources/core/player_mannequin_3d/PlayerMannequin.glb")
const UNITS_PER_METER := 63.42 / 1.61
const SIDES := {"Near":"r_", "Far":"l_"}
var rig: Skeleton3D
var indices: Dictionary[String,int] = {}
var last_points: Dictionary = {}
var death_ragdoll: Node
var model: Node3D
var weapon_grips: Array = []
var grasp_points: Array[Vector3] = []
var palm_axes: Array[Vector3] = []
var weapon_pose: Dictionary = {}
var pose_initialized := false
var rendered_pose: Array[Transform3D] = []
var last_mode := ""
var yaw_speed := 0.0
var weapon_target_yaw := PI/2
var feet = preload("res://scripts/core/player_foot_placement_3d.gd").new()
var recoil_body := 0.0
var recoil_speed := 0.0
var flight_lift := 0.0
var rendered_lift := 0.0
var grenade_blend := 0.0
var transition_left := 0.0
var weight_lean := 0.0
var last_horizontal_velocity := 0.0
var last_fall_speed := 0.0
var landing_compression := 0.0
const TRANSITION_TIME := .18
const SOLE_CLEARANCE := .0174
const HEIGHT_METERS := 1.75
const SOURCE_HEIGHT := 1.610654
func _ready() -> void:
 model = ASSET.instantiate()
 add_child(model)
 rig = model.find_children("*","Skeleton3D",true,false)[0]
 model.position -= rig.global_position
 for i in rig.get_bone_count(): indices[rig.get_bone_name(i)] = i
 for mesh in model.find_children("*","MeshInstance3D",true,false):
  var mat := StandardMaterial3D.new()
  mat.albedo_color = Color("a7a6a0")
  mat.roughness = .9
  mesh.material_override = mat
 model.position.y -= rig.get_bone_global_rest(indices.r_foot).origin.y
 scale = Vector3.ONE*(HEIGHT_METERS/SOURCE_HEIGHT)
 death_ragdoll = preload("res://scripts/core/death_ragdoll_3d.gd").new()
 add_child(death_ragdoll)
 # Genesis pelvis and spine1 are siblings under hip. A physical pelvis alone
 # leaves the entire upper body disconnected from the legs.
 var segments := [["hip","spine1",9,.15],["spine1","neck1",16,.17],["head","",4,.1]]
 for prefix in ["r_","l_"]:
  segments.append_array([[prefix+"upperarm",prefix+"forearm",2,.065],[prefix+"forearm",prefix+"hand",1.2,.05],[prefix+"hand",prefix+"mid3",.3,.04],[prefix+"thigh",prefix+"shin",6,.12],[prefix+"shin",prefix+"foot",4,.06],[prefix+"foot",prefix+"toes",1,.05]])
 death_ragdoll.prepare(rig,segments)
func _joint(name: String) -> Vector3:
 return rig.get_bone_global_pose(indices[name]).origin

func _aim(bone: String, next: String, direction: Vector3) -> void:
 var index := indices[bone]
 var pose := rig.get_bone_global_pose(index)
 var current := _joint(next) - pose.origin
 if current.length_squared() < .000001 or direction.length_squared() < .000001:
  return
 var turn := Quaternion(current.normalized(), direction.normalized())
 pose.basis = Basis(turn) * pose.basis
 rig.set_bone_global_pose(index, pose)

func _target(point: Vector2, depth: float) -> Vector3:
 return Vector3(depth, -point.y / UNITS_PER_METER, point.x / UNITS_PER_METER)

func _limb(upper: String, lower: String, end: String, bend: Vector3, target: Vector3) -> void:
 var start := _joint(upper)
 var middle := _joint(lower)
 var finish := _joint(end)
 var first := middle.distance_to(start)
 var second := finish.distance_to(middle)
 var delta := target - start
 var axis := delta.normalized() if delta.length_squared() > .000001 else Vector3.DOWN
 var distance := clampf(delta.length(), absf(first - second) + .0001, first + second - .0001)
 var along := (first * first - second * second + distance * distance) / (2 * distance)
 var height := sqrt(maxf(0, first * first - along * along))
 var offset := bend - start
 var pole := offset - axis * offset.dot(axis)
 if pole.length_squared() < .000001:
  pole = Vector3.RIGHT
 var elbow := start + axis * along + pole.normalized() * height
 _aim(upper, lower, elbow - start)
 _aim(lower, end, start + axis * distance - _joint(lower))

func apply_points(points: Dictionary) -> void:
 if not is_instance_valid(rig) or points == last_points: return
 last_points = points
 rig.reset_bone_poses()
 var hip := rig.get_bone_global_pose(indices.hip)
 var pelvis := _target(points.Pelvis, 0)
 hip.origin += pelvis - _joint("pelvis")
 rig.set_bone_global_pose(indices.hip, hip)
 var neck := _target(points.Neck, 0)
 _aim("spine1", "neck1", neck - _joint("spine1"))
 for side: String in SIDES:
  var prefix: String = SIDES[side]
  var upper := prefix + "upperarm"
  var thigh := prefix + "thigh"
  var arm_depth := _joint(upper).x
  var leg_depth := _joint(thigh).x
  var elbow_target := _target(points[side + "Elbow"], arm_depth)
  var grip_target := _target(points[side + "Wrist"], arm_depth)
  var palm_direction := (grip_target - elbow_target).normalized()
  var wrist := grip_target - palm_direction * .063
  _limb(upper, prefix + "forearm", prefix + "hand", elbow_target, wrist)
  _aim(prefix + "hand", prefix + "hand_anchor", grip_target - _joint(prefix + "hand"))
  _limb(thigh, prefix + "shin", prefix + "foot",
   _target(points[side + "Knee"], leg_depth),
   _target(points[side + "Ankle"], leg_depth))
  var foot_axis: Vector2 = points[side + "FootAxis"]
  var foot_rest := rig.get_bone_global_rest(indices[prefix + "foot"]).origin
  var toe_rest := rig.get_bone_global_rest(indices[prefix + "toes"]).origin
  _aim(prefix + "foot", prefix + "toes", (toe_rest - foot_rest).rotated(Vector3.RIGHT, foot_axis.angle()))


const REFERENCE = preload("res://resources/core/user_standing/retarget_3d_clips.gd")
func animate(mode: String, phase: float, face: float, delta := 0.0) -> void:
 if death_ragdoll.active: return
 var actor: Node = get_parent()
 if delta > 0 and actor is CharacterBody3D:
  var body := actor as CharacterBody3D
  var acceleration: float = (body.velocity.x-last_horizontal_velocity)/delta
  var wanted_lean := clampf(-acceleration*.006,-.06,.06) if body.is_on_floor() and mode in ["idle","walk","run","sprint"] else 0.0
  weight_lean = move_toward(weight_lean,wanted_lean,delta*1.3)
  last_horizontal_velocity = body.velocity.x
  if mode == "jump": last_fall_speed = maxf(last_fall_speed,-body.velocity.y)
  elif last_mode == "jump" and body.is_on_floor():
   landing_compression = clampf(last_fall_speed*.01,.015,.055)
   last_fall_speed = 0.0
  landing_compression = move_toward(landing_compression,0.0,delta*.35)
 if delta>0:
  recoil_speed += (-160*recoil_body-22*recoil_speed)*minf(delta,.04)
  recoil_body = clampf(recoil_body+recoil_speed*minf(delta,.04),0,.015)
  if recoil_body<=0 and recoil_speed<0: recoil_speed=0
 if mode in ["run","sprint"] and get_parent() is CharacterBody3D and absf(get_parent().velocity.x)>.05 and (mode=="sprint" or (not weapon_pose.is_empty() and absf(weapon_pose.combat.aim_direction.y)>.65)): face = signf(get_parent().velocity.x)
 var yaw := PI/2 if face > 0 else -PI/2
 if not weapon_pose.is_empty() and mode not in ["run","sprint"]:
  var aim: Vector3 = weapon_pose.combat.aim_direction
  var vertical := smoothstep(.68,.98,absf(aim.y))
  yaw = lerp_angle(yaw,0.0 if aim.y<0 else PI,vertical)
 # Vertical ladders stand behind the gameplay plane: climb facing the rungs.
 if mode == "climb": yaw = PI
 weapon_target_yaw = yaw
 if pose_initialized and delta>0:
  var difference := angle_difference(rotation.y,yaw)
  # A new mouse direction must not keep turning with the old momentum.
  yaw_speed = clampf(difference*18,-TAU*1.5,TAU*1.5)
  var step := yaw_speed*delta
  if signf(step)==signf(difference) and absf(step)>absf(difference):
   step = difference
   yaw_speed = 0
  rotation.y = feet.limit_yaw(rotation.y+step) if feet.weight>.5 and mode not in ["run","sprint"] else rotation.y+step
 else:
  rotation.y = yaw
  yaw_speed = 0
 if mode != last_mode:
  transition_left = TRANSITION_TIME
  last_mode = mode
 if mode == "crouch_walk": phase = fposmod(-phase,1.0)
 flight_lift = 0
 if mode in ["run","sprint"]:
  var keys: Array = preload("res://resources/core/user_standing/run_poses.gd").KEYS
  var count := 8 if mode=="sprint" else keys.size()
  var lift_sample := fposmod(phase,1)*count
  var lift_index := floori(lift_sample)
  flight_lift = lerpf(keys[lift_index][7],keys[(lift_index+1)%count][7],lift_sample-lift_index)/UNITS_PER_METER
  if mode in ["run","sprint"]: flight_lift = run_flight(phase,mode=="sprint")
 # While the body is still turning to a new side during a run, the feet step
 # around on planted contacts instead of spinning in a running stride.
 var running: bool = mode == "run" or (mode == "walk" and get_parent() is CharacterBody3D and get_parent().get("mode") == "run")
 # Only near a stop: at running speed planted steps would have to fly half a
 # metre per tenth of a second; there the gait cycle carries the turn.
 var slow: bool = get_parent() is CharacterBody3D and absf(get_parent().velocity.x) < RUN_TURN_SPEED
 feet.run_turn = running and slow and absf(angle_difference(rotation.y,yaw)) > RUN_TURN_START
 if feet.run_turn: flight_lift = 0
 var clip: String = "run" if mode=="sprint" else mode if REFERENCE.CLIPS.has(mode) else ("crouch" if mode=="get_up" else "idle")
 var frames: Array = REFERENCE.CLIPS[clip]
 var sample := fposmod(phase,1)*frames.size()*(.5 if mode=="sprint" else 1.0)
 var index := floori(sample)
 var a: Dictionary = frames[index]
 var cycle_frames := frames.size()/2 if mode=="sprint" else frames.size()
 var b: Dictionary = frames[(index+1)%int(cycle_frames)]
 var points := {}
 for key in a: points[key] = a[key].lerp(b[key],sample-index)
 if mode=="get_up":
  var ground: Dictionary = REFERENCE.CLIPS.crouch[0]
  var upright: Dictionary = REFERENCE.CLIPS.idle[0]
  for key in ground: points[key] = ground[key].lerp(upright[key],smoothstep(.24,1,phase))
 var neutral: Dictionary = REFERENCE.CLIPS.idle[0]
 var source_torso: float = neutral.Pelvis.distance_to(neutral.Neck)
 var native_pelvis := rig.get_bone_global_rest(indices.pelvis).origin
 var native_neck := rig.get_bone_global_rest(indices.neck1).origin
 var ratio := native_pelvis.distance_to(native_neck)*UNITS_PER_METER/source_torso
 var anchor := Vector2(native_pelvis.z,-native_pelvis.y)*UNITS_PER_METER
 var origin: Vector2 = neutral.Pelvis
 var source: Dictionary = points.duplicate(true)
 for key in points:
  if not key.ends_with("FootAxis"): points[key] = anchor+(points[key]-origin)*ratio
 points.Pelvis.y += landing_compression*UNITS_PER_METER
 var torso: Vector2 = (source.Neck-source.Pelvis).normalized()
 if mode in ["run","sprint"]: torso = run_torso(phase,neutral,mode=="sprint")
 if mode in ["idle","walk","run","sprint"]: torso = torso.rotated(weight_lean)
 points.Neck = points.Pelvis+torso*native_pelvis.distance_to(native_neck)*UNITS_PER_METER
 for side: String in SIDES:
  var prefix: String = SIDES[side]
  for chain in [["Hip","Knee","Ankle","thigh","shin","foot"],["Shoulder","Elbow","Wrist","upperarm","forearm","hand"]]:
   var start: Vector3 = rig.get_bone_global_rest(indices[prefix+chain[3]]).origin
   var middle: Vector3 = rig.get_bone_global_rest(indices[prefix+chain[4]]).origin
   var end: Vector3 = rig.get_bone_global_rest(indices[prefix+chain[5]]).origin
   var base: Vector2 = points.Pelvis+Vector2(start.z-native_pelvis.z,-start.y+native_pelvis.y)*UNITS_PER_METER
   if chain[0] == "Shoulder":
    var offset := Vector2(start.z-native_neck.z,-start.y+native_neck.y)*UNITS_PER_METER
    base = points.Neck+offset.rotated(torso.angle()-Vector2.UP.angle())
   points[side+chain[1]] = base+(source[side+chain[1]]-source[side+chain[0]]).normalized()*start.distance_to(middle)*UNITS_PER_METER
   points[side+chain[2]] = points[side+chain[1]]+(source[side+chain[2]]-source[side+chain[1]]).normalized()*middle.distance_to(end)*UNITS_PER_METER
 var rest_ankle := -rig.get_bone_global_rest(indices.r_foot).origin.y*UNITS_PER_METER
 var contact: float = maxf(points.NearAnkle.y,points.FarAnkle.y)-rest_ankle
 for key in points:
  if not key.ends_with("FootAxis"): points[key].y -= contact
 if mode == "climb": points = climb_points(phase)
 if mode in ["ledge_hang","mantle","vault"]:
  var traversal: RefCounted = actor.parkour
  if traversal.active:
   var ledge: Vector3 = actor.traversal_adapter.to3(traversal.ledge)
   for side: String in SIDES:
    var sign := 1.0 if side=="Near" else -1.0
    var hand_contact := rig.to_local(ledge+Vector3(0,.04,.15*sign))
    var hand := Vector2(hand_contact.z,-hand_contact.y)*UNITS_PER_METER
    var reach := 1.0-smoothstep(.45,.85,phase) if mode!="ledge_hang" else 1.0
    points[side+"Wrist"] = points[side+"Wrist"].lerp(hand,reach)
    points[side+"Elbow"] = points[side+"Elbow"].lerp(hand+Vector2(-9,12),reach)
    points[side+"Knee"] += Vector2(8,-8)*reach
 if mode=="finisher":
  var finish := sin(clampf(phase,0,1)*PI*.82)
  points.Neck += Vector2(5,4)*finish
  points.NearElbow += Vector2(8,-10)*finish
  points.NearWrist += Vector2(17,-16)*finish
  points.FarWrist += Vector2(-4,-5)*finish
 last_points = {}
 apply_points(points)
 if mode == "climb": climb_fingers()
 if mode in ["run","sprint"]: run_arms(phase,mode=="sprint")
 elif mode in ["idle","jump","crouch","crouch_walk","slide","dash","dash_back"]: free_arms(mode)
 if not weapon_pose.is_empty():
  preload("res://scripts/core/player_weapon_pose_3d.gd").body(self,mode)
 finish_pose(delta)
 feet.solve(self,mode,delta)
 run_foot_lock(mode in ["run","sprint"] and feet.weight <= 0 and transition_left <= 0)
 if not weapon_pose.is_empty():
  preload("res://scripts/core/player_weapon_pose_3d.gd").mount(self,mode,delta)
 if weapon_grips.size()==2:
  for side: String in SIDES:
   var prefix: String = SIDES[side]
   if not weapon_pose.is_empty():
    for part in ["upperarm","forearm","hand"]: rig.reset_bone_pose(indices[prefix+part])
   var hand_slot := 0 if side=="Near" else 1
   if weapon_pose.is_empty():
    var shoulder := _joint(prefix+"upperarm")
    _limb(prefix+"upperarm",prefix+"forearm",prefix+"hand",shoulder+Vector3(.18 if side=="Near" else -.18,-.35,-.28),rig.to_local(weapon_grips[hand_slot]))
   else:
    var c: Node3D = weapon_pose.combat
    var palm: Vector3 = palm_axes[hand_slot]
    var length: float = _joint(prefix+"hand").distance_to(_joint(prefix+"hand_anchor"))*rig.global_basis.get_scale().x
    for iteration in 24:
     var wrist: Vector3 = grasp_points[hand_slot]-palm*length
     var vertical := smoothstep(.55,.95,absf(c.aim_direction.y))
     var elbow: Vector3 = wrist-palm*.23-c.pivot.global_basis.y*.10+global_basis.orthonormalized().z*(.30*vertical)+c.pivot.global_basis.z*(.04 if side=="Near" else -.04)
     var down_weight := smoothstep(.55,.9,-c.aim_direction.y)
     var low_elbow: Vector3 = rig.to_global(_joint(prefix+"upperarm"))+Vector3.DOWN*.40-global_basis.orthonormalized().z*.12+global_basis.orthonormalized().x*(-.35 if side=="Near" else .35)
     elbow = elbow.lerp(low_elbow,down_weight)
     if c.aim_direction.y<.5: elbow.y = minf(elbow.y,rig.to_global(_joint(prefix+"upperarm")).y-.14)
     _limb(prefix+"upperarm",prefix+"forearm",prefix+"hand",rig.to_local(elbow),rig.to_local(wrist))
     # Clear the torso before the wrist check, so the palm follows the final forearm.
     arm_body_clearance(prefix,wrist,elbow)
     weapon_grips[hand_slot] = wrist
     var forearm: Vector3 = (rig.to_global(_joint(prefix+"hand"))-rig.to_global(_joint(prefix+"forearm"))).normalized()
     var angle := forearm.angle_to(palm)
     if angle<=deg_to_rad(48) or iteration==23: break
     palm = palm.slerp(forearm.slerp(palm,deg_to_rad(45)/angle),.5).normalized()
    palm_axes[hand_slot] = palm

 if not weapon_pose.is_empty():
  preload("res://scripts/core/player_weapon_pose_3d.gd").hands(self)
  for i in rig.get_bone_count(): rendered_pose[i] = rig.get_bone_pose(i)
 grenade_hands(delta)

func grenade_hands(dt: float) -> void:
 var controller=get_parent().grenades if "grenades" in get_parent() else null
 var wanted=controller!=null and controller.busy()
 grenade_blend=move_toward(grenade_blend,1.0 if wanted else 0.0,dt*7)
 if grenade_blend<=0 or not controller: return
 var hand=controller.hand_point()+get_parent().render_offset
 if controller.throw_progress>0:
  hand+=controller.launch_velocity().normalized()*.28*sin((1-controller.throw_progress/.32)*PI)
 for prefix in ["r_","l_"]:
  var target=hand+global_basis.x*(.035 if prefix=="l_" else 0)
  var elbow=rig.to_global(_joint(prefix+"upperarm"))+Vector3.DOWN*.25+global_basis.x*(-.18 if prefix=="r_" else .18)
  var axis=global_basis.z.normalized()
  var wrist=target-axis*.075
  var current=rig.to_global(_joint(prefix+"hand"))
  _limb(prefix+"upperarm",prefix+"forearm",prefix+"hand",rig.to_local(elbow),rig.to_local(current.lerp(wrist,grenade_blend)))
  preload("res://scripts/core/player_weapon_pose_3d.gd").orient_hand(self,prefix,axis,Vector3.UP)
  for finger in ["index","mid","ring","pinky"]:
   var base_pose=rig.get_bone_global_pose(indices[prefix+finger+"1"])
   var sign_bend=1.0 if base_pose.basis.x.cross(base_pose.basis.y).dot(rig.to_local(hand)-base_pose.origin)>=0 else -1.0
   for segment in [1,2,3]:
    rig.set_bone_pose_rotation(indices[prefix+finger+str(segment)],Quaternion(Vector3.RIGHT,(.7 if segment==1 else .85)*sign_bend*grenade_blend))
 for i in rig.get_bone_count(): rendered_pose[i]=rig.get_bone_pose(i)

# Shoulder/elbow/wrist landmarks read from the 16 cells of Бег_1-2.png.
# Values are pixel offsets; only directions are transferred to Genesis9.
const RUN_ARMS = [
 [[-62,42],[6,82]],[[ -43,65],[37,64]],[[0,83],[89,5]],[[21,77],[65,-26]],
 [[11,80],[83,0]],[[-28,78],[66,42]],[[-59,45],[26,83]],[[-64,37],[7,85]],
 [[-65,42],[10,85]],[[-43,67],[43,57]],[[0,83],[88,3]],[[17,78],[70,-19]],
 [[12,81],[85,-2]],[[-29,76],[63,40]],[[-61,46],[22,83]],[[-64,40],[7,84]]
]
func atlas_arms(phase: float,sprint_cycle := false) -> void:
 for side: String in SIDES:
  var period := 8 if sprint_cycle else RUN_ARMS.size()
  var opposite := .5 if sprint_cycle else .25
  var sample := fposmod(phase+(0.0 if side=="Near" else opposite),1)*period
  var i := floori(sample)
  var next := (i+1)%period
  var prefix: String = SIDES[side]
  var upper := Vector2(RUN_ARMS[i][0][0],RUN_ARMS[i][0][1]).lerp(Vector2(RUN_ARMS[next][0][0],RUN_ARMS[next][0][1]),sample-i)
  var lower := Vector2(RUN_ARMS[i][1][0],RUN_ARMS[i][1][1]).lerp(Vector2(RUN_ARMS[next][1][0],RUN_ARMS[next][1][1]),sample-i)
  _aim(prefix+"upperarm",prefix+"forearm",_target(upper,0))
  _aim(prefix+"forearm",prefix+"hand",_target(lower,0))
  _aim(prefix+"hand",prefix+"hand_anchor",_target(lower,0))


func free_arms(mode: String) -> void:
 for side: String in SIDES:
  var prefix: String = SIDES[side]
  var upper := Vector2(-.08,1)
  var lower := Vector2(.12,1)
  if mode == "jump":
   upper = Vector2(-.45,.9) if side == "Near" else Vector2(.3,1)
   lower = Vector2(.8,.45) if side == "Near" else Vector2(.85,-.1)
  _aim(prefix+"upperarm",prefix+"forearm",_target(upper,0))
  _aim(prefix+"forearm",prefix+"hand",_target(lower,0))
  _aim(prefix+"hand",prefix+"hand_anchor",_target(lower,0))

func finish_pose(delta: float) -> void:
 # Blend local rotations/translations, preserving inherited bone lengths.
 var weight := 1.0
 if pose_initialized and delta>0:
  weight = minf(1.0,delta/maxf(delta,transition_left)) if transition_left>0 else 1-exp(-delta/.025)
  # Ladder contacts are world-anchored targets; extra lag would slide them.
  if last_mode == "climb" and transition_left <= 0: weight = 1.0
 var next: Array[Transform3D] = []
 for i in rig.get_bone_count():
  var target := rig.get_bone_pose(i)
  if pose_initialized and delta>0: target = rendered_pose[i].interpolate_with(target,weight)
  if pose_initialized and delta>0 and i in [indices.r_shin,indices.l_shin]:
   var previous_rotation := rendered_pose[i].basis.orthonormalized().get_rotation_quaternion()
   var next_rotation := target.basis.orthonormalized().get_rotation_quaternion()
   var turn := previous_rotation.angle_to(next_rotation)
   if turn > deg_to_rad(18.0):
    target.basis = Basis(previous_rotation.slerp(next_rotation,deg_to_rad(18.0)/turn))
  next.append(target)
  rig.set_bone_pose(i,target)
 rendered_pose = next
 pose_initialized = true
 transition_left = maxf(0,transition_left-delta)
 # On a ladder hands/feet already target world rungs; the floor snap below
 # would pull the lowest rung contact down to the body origin.
 if last_mode == "climb": return
 # Feet of the visual rest on the CharacterBody3D foot origin, not ankle pivots.
 var lowest := INF
 for name in ["r_foot","l_foot","r_toes","l_toes"]:
  var p := to_local(rig.to_global(_joint(name)))
  lowest = minf(lowest,p.y)
 rendered_lift = lerpf(rendered_lift,flight_lift,weight)
 model.position.y += SOLE_CLEARANCE+rendered_lift-lowest

# Native vertical ladder: diagonal pairs (near hand + far foot, far hand + near
# foot) alternate. Stance contacts stay on world rungs because the phase comes
# from the body height over the rung grid; only the swinging pair moves.
const CLIMB_CYCLE := 72.0 # polygon units per full cycle, a multiple of the 12-unit rung step
const CLIMB_UNITS := 100.97598
const CLIMB_RUNG_DEPTH := .45 # rung centre behind the gameplay plane, see polygon_3d_geometry
var climb_grip: Array[float] = [1.0,1.0]
var climb_rungs: Array[Vector3] = [Vector3.ZERO,Vector3.ZERO]
var climb_foot_swing: Array[float] = [0.0,0.0] # r_ (near), l_ (far)

func _climb_limb(phase: float,base: float,swing_first: bool) -> Vector2:
 # x: contact height over the body origin (polygon units), y: swing weight 0..1.
 var p := fposmod(phase,1)
 var t := p*2 if swing_first else p*2-1
 var height := base-CLIMB_CYCLE*p
 if swing_first: height += CLIMB_CYCLE*(smoothstep(0,1,t) if p<.5 else 1.0)
 elif p>=.5: height += CLIMB_CYCLE*smoothstep(0,1,t)
 var swing := sin(PI*t) if (p<.5) == swing_first else 0.0
 return Vector2(height,swing)

func _climb_point(local: Vector2) -> Vector2:
 # local: (towards the ladder, up) in world metres from the body origin.
 var s := rig.to_local(global_position+Vector3(0,local.y,-local.x))
 return Vector2(s.z,-s.y)*UNITS_PER_METER

func climb_points(phase: float) -> Dictionary:
 var k := scale.x/(HEIGHT_METERS/SOURCE_HEIGHT)
 var pelvis := Vector2(.13*k,.96*k+.012*k*cos(phase*TAU*2))
 var lean := deg_to_rad(3)
 var neck := pelvis+Vector2(sin(lean),cos(lean))*.43*k
 var shoulder := neck+Vector2(0,-.057*k)
 var thigh := pelvis+Vector2(0,-.106*k)
 var points := {"Pelvis":_climb_point(pelvis),"Neck":_climb_point(neck)}
 var foot_rest := rig.get_bone_global_rest(indices.r_foot).origin
 var toe_rest := rig.get_bone_global_rest(indices.r_toes).origin
 for entry in [["Far",0.0,true],["Near",CLIMB_CYCLE*.5,false]]:
  var limb := _climb_limb(phase,entry[1],entry[2])
  climb_foot_swing[0 if entry[0]=="Near" else 1] = limb.y
  var toe := Vector2(CLIMB_RUNG_DEPTH-.01-.10*limb.y,limb.x/CLIMB_UNITS+SOLE_CLEARANCE*scale.x+.04*limb.y)
  var toe_skeleton := rig.to_local(global_position+Vector3(0,toe.y,-toe.x))
  var ankle_skeleton := toe_skeleton-(toe_rest-foot_rest)
  points[entry[0]+"Ankle"] = Vector2(ankle_skeleton.z,-ankle_skeleton.y)*UNITS_PER_METER
  var ankle := toe-Vector2(.134,-.052)*k
  points[entry[0]+"Knee"] = _climb_point((thigh+ankle)*.5+Vector2(.25,.25)*k)
  points[entry[0]+"FootAxis"] = Vector2(1,0)
 for entry in [["Near",132.0,true,0],["Far",132.0+CLIMB_CYCLE*.5,false,1]]:
  var limb := _climb_limb(phase,entry[1],entry[2])
  var grip := Vector2(CLIMB_RUNG_DEPTH-.07*limb.y,(limb.x-1)/CLIMB_UNITS+.03*limb.y)
  points[entry[0]+"Wrist"] = _climb_point(grip)
  points[entry[0]+"Elbow"] = _climb_point((shoulder+grip)*.5+Vector2(-.05,-.17)*k)
  climb_grip[entry[3]] = 1-limb.y
  climb_rungs[entry[3]] = global_position+Vector3(0,grip.y,-grip.x)
 return points

func climb_fingers() -> void:
 # Hook grip: the wrist sits below/behind the rung, the hand reaches over it
 # towards the ladder and the fingers close around it; they open in flight.
 var hook := Vector3(0,.55,-1).normalized()
 for slot in 2:
  var prefix := "r_" if slot==0 else "l_"
  var outward := global_basis.orthonormalized().x*(-1.0 if slot==0 else 1.0)
  var shoulder := rig.to_global(_joint(prefix+"upperarm"))
  var grip := climb_rungs[slot]
  grip.x = shoulder.x
  var length: float = _joint(prefix+"hand").distance_to(_joint(prefix+"hand_anchor"))*rig.global_basis.get_scale().x
  var axis := hook.slerp(Vector3.UP,.45*(1-climb_grip[slot])).normalized()
  var wrist := grip-axis*length
  var elbow := (shoulder+wrist)*.5+Vector3(0,-.2,.06)+outward*.04
  _limb(prefix+"upperarm",prefix+"forearm",prefix+"hand",rig.to_local(elbow),rig.to_local(wrist))
  preload("res://scripts/core/player_weapon_pose_3d.gd").orient_hand(self,prefix,axis,Vector3.UP)
  var target := rig.to_local(grip)
  for finger in ["index","mid","ring","pinky"]:
   var base_pose := rig.get_bone_global_pose(indices[prefix+finger+"1"])
   var sign_bend := 1.0 if base_pose.basis.x.cross(base_pose.basis.y).dot(target-base_pose.origin)>=0 else -1.0
   for segment in [1,2,3]:
    rig.set_bone_pose_rotation(indices[prefix+finger+str(segment)],Quaternion(Vector3.RIGHT,(.75 if segment==1 else .9)*sign_bend*climb_grip[slot]))

# Run and sprint: the clip keeps the atlas legs; three corrections follow the
# same atlas rows. Torso lean takes the atlas angle relative to the neutral
# stance, each step gets a flight, free arms swing against the opposite leg
# with closed fists. Sprint plays one atlas period (8 cells) per cycle with a
# deeper lean, a wider swing and a higher flight; ordinary run stays moderate.
const RUN_FLIGHT_HEIGHT := .078 # model-local metres at the flight peak (about 8.5 cm in the world)
const RUN_ARM_FORWARD := 25.0 # shoulder swing relative to the torso, degrees
const RUN_ARM_BACK := 62.0
const SPRINT_FLIGHT_HEIGHT := .1 # about 11 cm in the world
const SPRINT_EXTRA_LEAN := 7.0 # degrees on top of the atlas lean
const SPRINT_ARM_FORWARD := 28.0
const SPRINT_ARM_BACK := 72.0
func _run_key(phase: float,column: int,sprint := false) -> float:
 var keys: Array = preload("res://resources/core/user_standing/run_poses.gd").KEYS
 var sample := fposmod(phase,1)*keys.size()*(.5 if sprint else 1.0)
 var i := floori(sample)
 return lerpf(keys[i][column],keys[(i+1)%keys.size()][column],sample-i)

func run_flight(phase: float,sprint := false) -> float:
 # Atlas flight rows sit near cells 3, 7.5 and 12 of 16: one flight per step.
 var cell := fposmod(phase,1)*(8.0 if sprint else 16.0)
 var offset := fposmod(cell-3.5+2.0,4.0)-2.0
 return (SPRINT_FLIGHT_HEIGHT if sprint else RUN_FLIGHT_HEIGHT)*pow(maxf(0,cos(clampf(offset/1.5,-1,1)*PI*.5)),2)

func run_torso(phase: float,neutral: Dictionary,sprint := false) -> Vector2:
 var upright: Vector2 = (neutral.Neck-neutral.Pelvis).normalized()
 return upright.rotated(deg_to_rad(_run_key(phase,6,sprint)+(SPRINT_EXTRA_LEAN if sprint else 0.0)))

func run_arms(phase: float,sprint := false) -> void:
 var lean := deg_to_rad(_run_key(phase,6,sprint)+(SPRINT_EXTRA_LEAN if sprint else 0.0))
 # Columns 0/3: near/far hip angles. Each arm follows the opposite leg.
 var hips := {"Near":_run_key(phase,3,sprint)+12.4,"Far":_run_key(phase,0,sprint)+15.4}
 for side: String in SIDES:
  var prefix: String = SIDES[side]
  var n := clampf(hips[side]/38.0,-1,1)
  var relative := n*((SPRINT_ARM_FORWARD if sprint else RUN_ARM_FORWARD) if n>0 else (SPRINT_ARM_BACK if sprint else RUN_ARM_BACK))
  var swing := deg_to_rad(relative)+lean
  # Elbow about 85 deg: opens slightly in front (barely in a sprint, so the
  # fist stays at chin height), closes behind the body.
  var elbow := deg_to_rad(85-(5.0 if sprint else 20.0)*n if n>0 else 85-15*n)
  var upper := Vector2(sin(swing),cos(swing))
  var lower := Vector2(sin(swing+elbow),cos(swing+elbow))
  _aim(prefix+"upperarm",prefix+"forearm",_target(upper,0))
  _aim(prefix+"forearm",prefix+"hand",_target(lower,0))
  _aim(prefix+"hand",prefix+"hand_anchor",_target(lower.rotated(.25),0))
  if weapon_grips.size() == 2: continue
  var palm := _joint(prefix+"hand_anchor")
  for finger in ["index","mid","ring","pinky"]:
   var base_pose := rig.get_bone_global_pose(indices[prefix+finger+"1"])
   var sign_bend := 1.0 if base_pose.basis.x.cross(base_pose.basis.y).dot(palm-base_pose.origin)>=0 else -1.0
   for segment in [1,2,3]:
    rig.set_bone_pose_rotation(indices[prefix+finger+str(segment)],Quaternion(Vector3.RIGHT,(1.2 if segment==1 else 1.35)*sign_bend))

# Planted run contact: the clip foot touching the floor stays where it landed
# in the world; the leg IK absorbs the residual slip, the foot keeps its angle.
const RUN_TURN_START := .2 # radians between the shown and the wanted facing
const RUN_TURN_SPEED := 1.4 # m/s; faster turns stay in the gait cycle
const RUN_CONTACT := .03 # toe joint height over the floor counted as contact
var run_locks: Array = [null,null] # r_, l_ world toe anchors
func run_foot_lock(active: bool) -> void:
 var ground: float = get_parent().global_position.y if get_parent() is Node3D else global_position.y
 var forward := global_basis.orthonormalized().z
 for i in 2:
  var prefix := "r_" if i==0 else "l_"
  var toe := rig.to_global(_joint(prefix+"toes"))
  var height := toe.y-ground
  if not active or height > RUN_CONTACT:
   run_locks[i] = null
   continue
  if run_locks[i] == null:
   run_locks[i] = toe
   continue
  var anchor: Vector3 = run_locks[i]
  var weight := 1.0-smoothstep(RUN_CONTACT*.4,RUN_CONTACT,height)
  var shift := Vector3(anchor.x-toe.x,0,anchor.z-toe.z)*weight
  if shift.length_squared() < .0000001: continue
  var foot_pose := rig.get_bone_global_pose(indices[prefix+"foot"])
  var ankle := rig.to_global(foot_pose.origin)+shift
  var knee := rig.to_global(_joint(prefix+"shin"))+forward*.25
  _limb(prefix+"thigh",prefix+"shin",prefix+"foot",rig.to_local(knee),rig.to_local(ankle))
  var solved := rig.get_bone_global_pose(indices[prefix+"foot"])
  solved.basis = foot_pose.basis
  rig.set_bone_global_pose(indices[prefix+"foot"],solved)

# A hand that reaches across the chest (support hand on a right-shoulder
# carry, low aims) must pass in front of the torso, not through it. The grip
# stays fixed; only the elbow swings forward around the shoulder-wrist line.
# Volumes approximate chest/breasts and hips plus the arm's own thickness.
func arm_body_clearance(prefix: String,wrist_world: Vector3,elbow_world: Vector3) -> void:
 var pole := rig.to_local(elbow_world)
 var wrist := rig.to_local(wrist_world)
 for attempt in 16:
  var depth := arm_body_depth(prefix)
  if depth <= .002: return
  # Down along the own flank and slightly forward: the upper arm hangs past
  # the ribs and the forearm crosses below the chest towards the grip.
  pole += Vector3(1.0 if prefix=="l_" else -1.0,-1,.45).normalized()*(depth+.03)
  _limb(prefix+"upperarm",prefix+"forearm",prefix+"hand",pole,wrist)

# Deepest entry (metres, along the body depth) of the outer upper arm and the
# forearm into the chest/breast and hip volumes; 0 when the arm is clear.
func arm_body_depth(prefix: String) -> float:
 var pelvis := _joint("pelvis")
 var volumes := [[_joint("neck1").lerp(pelvis,.38),Vector3(.15,.19,.175)],[pelvis+Vector3(0,.03,0),Vector3(.18,.15,.165)]]
 var shoulder := _joint(prefix+"upperarm")
 var elbow := _joint(prefix+"forearm")
 var hand := _joint(prefix+"hand")
 var depth := 0.0
 for point: Vector3 in [shoulder.lerp(elbow,.7),shoulder.lerp(elbow,.85),elbow,elbow.lerp(hand,.3),elbow.lerp(hand,.6),elbow.lerp(hand,.85)]:
  for volume in volumes:
   var inside: float = 1.0-((point-volume[0])/volume[1]).length()
   if inside > 0: depth = maxf(depth,inside*volume[1].z)
 return depth
