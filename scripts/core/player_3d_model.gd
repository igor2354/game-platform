extends Node3D
const TRAVERSAL_POSE = preload("res://scripts/core/player_traversal_pose_3d.gd")
const MANTLE_CLIP = preload("res://scripts/core/player_mantle_clip_3d.gd")
var mantle_clip = MANTLE_CLIP.new()
var run_jump_clip = preload("res://scripts/core/player_run_jump_clip_3d.gd").new()
var stg_walk = preload("res://scripts/core/player_run_jump_clip_3d.gd").new()
var kick_clip = preload("res://scripts/core/player_kick_clip_3d.gd").new()
var crouch_clip = preload("res://scripts/core/player_crouch_clip_3d.gd").new()
var grab_crate_clip = preload("res://scripts/core/player_grab_crate_clip_3d.gd").new()
const ASSET = preload("res://resources/core/sofia_3d/Sofia.glb")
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
var landing_seen := 0
var landing_elapsed := .25
var landing_depth := 0.0
var landing_compression := 0.0
var stair_grade := 0.0
var stair_pose_grade := 0.0
var slope_normal := Vector3.UP
var slope_origin := Vector3.ZERO
var slope_offset := 0.0
var slope_pose_grade := Vector2.ZERO
var slope_locks: Array = [null,null]
var slope_step_phase := 0.0
var slope_step_origin := Vector3.ZERO
var slope_step_weight := 0.0
var slope_step_direction := 0.0
const TRANSITION_TIME := .18
const SOLE_CLEARANCE := .0174
const HEIGHT_METERS := 1.75
const SOURCE_HEIGHT := 1.610654
const SLOPE_EPSILON := .002
func _ready() -> void:
 model = ASSET.instantiate()
 add_child(model)
 rig = model.find_children("*","Skeleton3D",true,false)[0]
 model.position -= to_local(rig.global_position)
 for i in rig.get_bone_count(): indices[rig.get_bone_name(i)] = i
 model.position.y -= rig.get_bone_global_rest(indices.r_foot).origin.y
 mantle_clip.bind(self)
 run_jump_clip.bind(self)
 stg_walk.bind(self,preload("res://resources/core/sofia_3d/sofia_stg_walk.tres"))
 kick_clip.bind(self)
 crouch_clip.bind(self)
 grab_crate_clip.bind(self)
 scale = Vector3.ONE*(HEIGHT_METERS/SOURCE_HEIGHT)
 shift_rng.seed = 20261125
 death_ragdoll = preload("res://scripts/core/death_ragdoll_3d.gd").new()
 add_child(death_ragdoll)
 # Use the common hip as root so the pelvis and spine stay connected.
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
  var foot_vector := (toe_rest - foot_rest).rotated(Vector3.RIGHT, foot_axis.angle())
  if slope_pose_grade.length_squared()>SLOPE_EPSILON*SLOPE_EPSILON:
   var local_normal := rig.global_basis.orthonormalized().inverse()*slope_normal
   var slope_turn := Quaternion(Vector3.UP,local_normal.normalized())
   # Keep toe-off and swing in the clip; the settled ankle aligns its sole.
   var other := "Far" if side=="Near" else "Near"
   var clearance: float = points[other+"Ankle"].y-points[side+"Ankle"].y
   clearance -= (points[side+"Ankle"].x-points[other+"Ankle"].x)*slope_pose_grade.y
   var support := 1.0-smoothstep(1.0,6.0,clearance)
   foot_vector = slope_turn * (toe_rest-foot_rest).lerp(foot_vector,1.0-support)
  _aim(prefix + "foot", prefix + "toes", foot_vector)


const REFERENCE = preload("res://resources/core/user_standing/retarget_3d_clips.gd")
const BURST_MODES := ["dash", "dash_back", "slide"]

func burst_points(points: Dictionary, mode: String, phase: float) -> void:
 # Angles in the profile plane, measured forward from the downward axis.
 var amount := lerpf(.55, 1.0, smoothstep(0.0, .26, phase)) * lerpf(1.0, .58, smoothstep(.70, 1.0, phase))
 var lean := -20.0 if mode == "dash_back" else 32.0
 var angles := [[48.0, -22.0, -35.0, 62.0], [-32.0, -42.0, 44.0, 85.0]]
 if mode == "dash_back":
  angles = [[30.0, -8.0, 39.0, 86.0], [-35.0, -52.0, 26.0, 64.0]]
 elif mode == "slide":
  lean = -26.0
  angles = [[78.0, 68.0, -42.0, 38.0], [74.0, 40.0, 42.0, 89.0]]
 var torso: Vector2 = points.Neck - points.Pelvis
 points.Neck = points.Pelvis + torso.lerp(Vector2.UP.rotated(deg_to_rad(lean)) * torso.length(), amount)
 for i in 2:
  var side := "Near" if i == 0 else "Far"
  var legs: Array = angles[i]
  for chain in [["Hip", "Knee", "Ankle", 0], ["Shoulder", "Elbow", "Wrist", 2]]:
   var root: Vector2 = points[side + chain[0]]
   var middle: Vector2 = points[side + chain[1]]
   var end: Vector2 = points[side + chain[2]]
   var first := (middle-root).lerp(Vector2.DOWN.rotated(-deg_to_rad(legs[chain[3]])) * middle.distance_to(root), amount)
   var second := (end-middle).lerp(Vector2.DOWN.rotated(-deg_to_rad(legs[chain[3]+1])) * end.distance_to(middle), amount)
   points[side + chain[1]] = root + first
   points[side + chain[2]] = root + first + second
  var pitch := -24.0 if mode == "slide" and i == 0 else 10.0 if i == 1 else 0.0
  points[side + "FootAxis"] = Vector2.RIGHT.rotated(deg_to_rad(pitch) * amount)

func animate(mode: String, phase: float, face: float, delta := 0.0) -> void:
 # Contacts and weapon IK run after the base clip blend. Limit the final pose.
 var previous := rendered_pose
 sample_motion(mode,phase,face,delta)
 if delta<=0 or previous.is_empty() or is_same(previous,rendered_pose): return
 # A constrained hand must stay on the prop. Its target owns the arm motion.
 var constrained := weapon_grips.size()==2 and not weapon_pose.is_empty()
 for prefix in ["l_","r_"]:
  for part in ["thigh","shin","upperarm","forearm"]:
   if (constrained or mode=="vault") and part in ["upperarm","forearm"]: continue
   if slope_step_weight>.0 and part in ["thigh","shin"]:
    rendered_pose[indices[prefix+part]] = rig.get_bone_pose(indices[prefix+part])
    continue
   var i: int = indices[prefix+part]
   var start := previous[i].basis.orthonormalized().get_rotation_quaternion()
   var target := rig.get_bone_pose_rotation(i)
   var turn := start.angle_to(target)
   var limit := deg_to_rad(1080.0 if part=="shin" else 1440.0)*delta
   if turn>limit: rig.set_bone_pose_rotation(i,start.slerp(target,limit/turn))
   rendered_pose[i] = rig.get_bone_pose(i)

func sample_motion(mode: String, phase: float, face: float, delta: float) -> void:
 if death_ragdoll.active: return
 var traversing: bool = mode in ["ledge_jump","ledge_hang","mantle","vault"] and get_parent() is CharacterBody3D and get_parent().parkour.active
 var authored_mantle := (traversing or mode=="jump") and get_parent() is CharacterBody3D and mantle_clip.can_play(get_parent(),mode)
 mantle_clip.begin_frame(self,authored_mantle,delta)
 var on_stairs := mode in ["stairs", "stairs_idle"]
 var burst := mode in BURST_MODES
 var actor: Node = get_parent()
 if actor is CharacterBody3D: crouch_clip.update(mode,delta)
 if actor is CharacterBody3D: run_jump_clip.update(actor,mode,phase,delta,authored_mantle)
 var authored_run_jump: bool = run_jump_clip.weight>0.0
 var authored_stg: bool = authored_run_jump and run_jump_clip.uses_authored_weapon(self)
 stg_walk.weight = 1.0 if mode=="walk" and not authored_run_jump and crouch_clip.weight<=0.0 and actor is CharacterBody3D and actor.mode=="walk" and absf(actor.velocity.x)>.05 else 0.0
 var walking_stg: bool = stg_walk.uses_authored_weapon(self)
 if not walking_stg: stg_walk.weight = 0.0
 if delta > 0 and actor is CharacterBody3D:
  var body := actor as CharacterBody3D
  var acceleration: float = (body.velocity.x-last_horizontal_velocity)/delta
  var wanted_lean := clampf(-acceleration*.006,-.06,.06) if body.is_on_floor() and mode in ["idle","walk","run","sprint"] else 0.0
  weight_lean = move_toward(weight_lean,wanted_lean,delta*1.3)
  last_horizontal_velocity = body.velocity.x
  update_landing(body,mode,delta)
 if delta>0:
  recoil_speed += (-160*recoil_body-22*recoil_speed)*minf(delta,.04)
  recoil_body = clampf(recoil_body+recoil_speed*minf(delta,.04),0,.015)
  if recoil_body<=0 and recoil_speed<0: recoil_speed=0
 if mode in ["run","sprint"] and get_parent() is CharacterBody3D and absf(get_parent().velocity.x)>.05 and (mode=="sprint" or (not weapon_pose.is_empty() and absf(weapon_pose.combat.aim_direction.y)>.65)): face = signf(get_parent().velocity.x)
 if authored_run_jump and (weapon_pose.is_empty() or authored_stg) and absf(actor.velocity.x)>.15:
  face = signf(actor.velocity.x)
 var yaw := PI/2 if face > 0 else -PI/2
 if not weapon_pose.is_empty() and mode not in ["run","sprint","kick"] and not on_stairs and not burst and not traversing and not authored_mantle and not authored_stg and not walking_stg:
  var aim: Vector3 = weapon_pose.combat.aim_direction
  var vertical := 0.0 if not weapon_pose.combat.gun.tuning.vertical_turn_3d or weapon_pose.combat.inspection.active() else smoothstep(.68,.98,absf(aim.y))
  yaw = lerp_angle(yaw,0.0 if aim.y<0 else PI,vertical)
 # Vertical ladders stand behind the gameplay plane: climb facing the rungs.
 if mode == "climb": yaw = PI
 weapon_target_yaw = yaw
 if pose_initialized and delta>0:
  var difference := angle_difference(rotation.y,yaw)
  # Keep the same arc across the +/-PI seam. Absorb a reversal without snapping.
  if absf(difference)>PI-.001 and absf(yaw_speed)>.01: difference = signf(yaw_speed)*absf(difference)
  var rate := 17.0
  var decay := exp(-rate*delta)
  var impulse := yaw_speed-rate*difference
  rotation.y += difference+(-difference+impulse*delta)*decay
  yaw_speed = (yaw_speed-rate*impulse*delta)*decay
 else:
  rotation.y = yaw
  yaw_speed = 0
 if mode != last_mode:
  transition_left = .065 if burst else TRANSITION_TIME
  if traversing and mode=="vault": transition_left = minf(.065,actor.parkour.duration*.13)
  last_mode = mode
 if mode == "swim":
  flight_lift = 0.0
  rig.reset_bone_poses()
  feet.run_turn = false
  actor.medium.stroke(self,phase,actor.velocity.x)
  finish_pose(delta,false,true)
  feet.solve(self,mode,delta)
  run_foot_lock(false)
  slope_foot_lock(false,mode,delta)
  return
 if authored_mantle:
  flight_lift = 0.0
  stair_pose_grade = 0.0
  update_slope(actor,mode,delta)
  rig.reset_bone_poses()
  mantle_clip.sample(self,actor,mode,phase)
  finish_pose(delta,mantle_clip.weight>=1.0)
  mantle_clip.place(self,actor,mode)
  feet.solve(self,mode,delta)
  run_foot_lock(false)
  slope_foot_lock(false,mode,delta)
  return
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
 var clip: String = "run" if mode=="sprint" else "walk" if mode=="stairs" else "idle" if burst else mode if REFERENCE.CLIPS.has(mode) else ("crouch" if mode=="get_up" else "idle")
 var frames: Array = REFERENCE.CLIPS[clip]
 var sample := (clampf(phase,0.0,1.0)*(frames.size()-1)) if mode=="jump" else fposmod(phase,1)*frames.size()*(.5 if mode=="sprint" else 1.0)
 var index := floori(sample)
 var a: Dictionary = frames[index]
 var cycle_frames := frames.size()/2 if mode=="sprint" else frames.size()
 var b: Dictionary = frames[(index+1)%int(cycle_frames)]
 var points := {}
 for key in a: points[key] = a[key].lerp(b[key],sample-index)
 if mode=="skid":
  var lean := clampf(actor.velocity.x*face*.08,-.42,.42)
  for key in points:
   var braced: Vector2 = REFERENCE.CLIPS.crouch[0][key]
   points[key] = points[key].lerp(braced,.28)
   if "Ankle" in key or "Toe" in key: points[key].x += (1 if "Near" in key else -1)*8.0
   elif "Hip" not in key and "Knee" not in key: points[key].x -= lean*7
 if burst: burst_points(points,mode,clampf(phase,0.0,1.0))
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
 var target_grade := stair_grade * global_basis.z.normalized().x if on_stairs else 0.0
 stair_pose_grade = lerpf(stair_pose_grade, target_grade, 1.0-exp(-delta/.045)) if delta > 0 else target_grade
 update_slope(actor, mode, delta)
 var contact := -INF
 for side: String in SIDES:
  var ankle: Vector2 = points[side+"Ankle"]
  contact = maxf(contact,ankle.y-rest_ankle)
  var depth: float = rig.get_bone_global_rest(indices[SIDES[side]+"thigh"]).origin.x
  var slope_height := ankle.x*(stair_pose_grade+slope_pose_grade.y)+depth*UNITS_PER_METER*slope_pose_grade.x
  points[side+"Knee"].y -= slope_height*.5
  points[side+"Ankle"].y -= slope_height
 for key in points:
  if not key.ends_with("FootAxis"): points[key].y -= contact
 if mode in ["idle","crouch"]:
  # Lower the torso in the target pose. The feet keep their terrain targets.
  var bend := .025*UNITS_PER_METER*smoothstep(.08,.58,absf(slope_normal.x))
  for joint in ["Pelvis","Neck","NearElbow","FarElbow","NearWrist","FarWrist"]:
   points[joint].y += bend
 if mode == "climb": points = climb_points(phase)
 if mode=="finisher":
  var finish := sin(clampf(phase,0,1)*PI*.82)
  points.Neck += Vector2(5,4)*finish
  points.NearElbow += Vector2(7,-8)*finish
  points.NearWrist += Vector2(12,-11)*finish
  points.FarWrist += Vector2(-4,-4)*finish
 last_points = {}
 apply_points(points)
 if mode=="kick":
  kick_clip.apply_pose(self,phase)
  var props = actor.get_parent().props_3d
  if props.retreat>0:
   var step:float = clampf(props.retreat/.14,0,1)
   # Keep the lead boot planted as weight transfers onto the rear foot.
   for prefix in ["l_","r_"]:
    var foot:String = prefix+"foot"
    var ankle := rig.get_bone_global_pose(indices[foot])
    var offset:Vector3 = Vector3.RIGHT*props.kick_facing*props.retreat if prefix=="r_" else Vector3.UP*.055*sin(PI*step)
    var goal := rig.to_local(rig.to_global(ankle.origin)+offset)
    var pole := _joint(prefix+"thigh")+Vector3(0,-.35,.45)
    _limb(prefix+"thigh",prefix+"shin",foot,pole,goal)
    ankle.origin = _joint(foot)
    rig.set_bone_global_pose(indices[foot],ankle)
 if mode == "climb": climb_fingers()
 if traversing and mode=="vault":
  var route = actor.parkour
  var t := lerpf(route.previous_vault_time,route.vault_time,Engine.get_physics_interpolation_fraction())/float(route.duration)
  rendered_lift = 0.0
  feet.clear_contacts()
  run_foot_lock(false)
  slope_foot_lock(false,mode,delta)
  TRAVERSAL_POSE.vault(self,actor,t)
  # Blend out the incoming stride before the hand takes weight.
  finish_pose(delta,transition_left<=0.0 or t>=.13,true)
  return
 if mode == "jump" and not authored_run_jump: TRAVERSAL_POSE.jump(self,phase)
 if mode in ["run","sprint"]: run_arms(phase,mode=="sprint")
 elif mode in ["idle","jump","crouch","crouch_walk","stairs_idle"]: free_arms(mode,phase)
 if authored_run_jump: run_jump_clip.apply_pose(self,actor.run_jump_motion==1)
 if walking_stg:
  stg_walk.sample_frame(fposmod(phase,1.0)*stg_walk.last)
  stg_walk.apply_pose(self,false)
 var authored_crouch: bool = crouch_clip.weight>0.0 and not authored_run_jump
 if authored_crouch: crouch_clip.apply_pose(self)
 if grab_crate_clip.active and weapon_grips.size()==2 and mode in ["idle","walk"]:
  grab_crate_clip.apply_pose(self,mode=="walk")
 if not weapon_pose.is_empty() and mode!="kick" and not authored_stg and not walking_stg:
  # Keep the authored lower-body placement during the standing transition.
  preload("res://scripts/core/player_weapon_pose_3d.gd").body(self,"crouch" if authored_crouch and mode=="idle" else mode)
 if not authored_run_jump and not walking_stg and not grab_crate_clip.active and mode!="kick":
  breathing(mode,delta,phase)
  idle_life(mode,delta)
 if actor is CharacterBody3D and actor.get("field_action") in ["search","heal"]:
  field_pose(actor.field_action,actor.field_phase)
 finish_pose(delta,mode=="kick")
 if mode == "jump" and not authored_run_jump and (not actor is CharacterBody3D or not actor.is_on_floor()):
  TRAVERSAL_POSE.align_jump(self,phase)
 mantle_clip.release_offset(self)
 var slope_gait := walking_slope(actor,mode)
 if (walking_stg or (authored_crouch and mode in ["idle","crouch"])) and slope_pose_grade.length_squared()<SLOPE_EPSILON*SLOPE_EPSILON:
  feet.clear_contacts()
 else:
  feet.solve(self,mode,0.0 if mode=="kick" else delta,slope_gait)
 run_foot_lock(not authored_run_jump and not slope_gait and mode in ["run","sprint"] and feet.weight <= 0 and transition_left <= 0)
 slope_foot_lock(slope_gait,mode,delta)
 if landing_compression>.001 and not slope_gait and not authored_run_jump: TRAVERSAL_POSE.absorb_landing(self,landing_compression)
 if walking_stg:
  stg_walk.place_weapon(self,true)
  grenade_hands(delta)
  return
 if authored_stg:
  run_jump_clip.place_weapon(self)
  grenade_hands(delta)
  return
 if not weapon_pose.is_empty():
  preload("res://scripts/core/player_weapon_pose_3d.gd").mount(self,mode,delta)
 if weapon_grips.size()==2 and (mode!="kick" or not weapon_pose.is_empty()):
  for side: String in SIDES:
   var prefix: String = SIDES[side]
   if not weapon_pose.is_empty():
    for part in ["upperarm","forearm","hand"]: rig.reset_bone_pose(indices[prefix+part])
   var hand_slot := 0 if side=="Near" else 1
   if weapon_pose.is_empty():
    var shoulder := _joint(prefix+"upperarm")
    var reach := rig.to_local(weapon_grips[hand_slot])
    if grab_crate_clip.active:
     reach = _joint(prefix+"hand").lerp(reach,smoothstep(.35,.60,grab_crate_clip.elapsed))
    _limb(prefix+"upperarm",prefix+"forearm",prefix+"hand",shoulder+Vector3(.18 if side=="Near" else -.18,-.35,-.28),reach)
   else:
    var c: Node3D = weapon_pose.combat
    var palm: Vector3 = palm_axes[hand_slot]
    var length: float = _joint(prefix+"hand").distance_to(_joint(prefix+"hand_anchor"))*rig.global_basis.get_scale().x
    # Stock in the shoulder: the trigger-hand elbow rises and opens outward.
    var lift: float = preload("res://scripts/core/player_weapon_pose_3d.gd").elbow_lift(self) if side=="Near" else 0.0
    for iteration in 24:
     var wrist: Vector3 = grasp_points[hand_slot]-palm*length
     var aim_y: float = 0.0 if c.inspection.active() else c.aim_direction.y
     var vertical := smoothstep(.55,.95,absf(aim_y))
     var elbow: Vector3 = wrist-palm*.23-c.pivot.global_basis.y*lerpf(.10,.02,lift)+global_basis.orthonormalized().z*(.30*vertical)+c.pivot.global_basis.z*(lerpf(.04,.16,lift) if side=="Near" else -.04)
     var down_weight := smoothstep(.55,.9,-aim_y)
     var low_elbow: Vector3 = rig.to_global(_joint(prefix+"upperarm"))+Vector3.DOWN*.40-global_basis.orthonormalized().z*.12+global_basis.orthonormalized().x*(-.35 if side=="Near" else .35)
     elbow = elbow.lerp(low_elbow,down_weight)
     if aim_y<.5: elbow.y = minf(elbow.y,rig.to_global(_joint(prefix+"upperarm")).y-lerpf(.14,.05,lift))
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
 elif actor is CharacterBody3D and (authored_crouch or mode in ["crouch","crouch_walk"]):
  var combat = actor.get_parent().get("combat")
  if is_instance_valid(combat): combat.place_crouched_holster(self,1.0 if mode in ["crouch","crouch_walk"] else crouch_clip.weight)
 grenade_hands(delta)

func grenade_hands(dt: float) -> void:
 # A model outside the hero (tests, previews) has no grenade controller.
 var controller = get_parent().get("grenades") if get_parent() else null
 var wanted=controller!=null and (controller.preparing() or controller.throw_progress>0.0)
 if last_mode=="climb" and controller!=null and controller.ladder_stowed:
  grenade_blend = 0.0
  return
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


func free_arms(mode: String, phase: float) -> void:
 for side: String in SIDES:
  var prefix: String = SIDES[side]
  var upper := Vector2(-.08,1)
  var lower := Vector2(.12,1)
  if mode == "jump":
   var swing := sin(PI*clampf(phase,0.0,1.0))
   var counter := -.48 if side=="Near" else .45
   upper = Vector2(counter*swing,.95)
   lower = Vector2(.28+.55*swing,.80-.70*swing)
  _aim(prefix+"upperarm",prefix+"forearm",_target(upper,0))
  _aim(prefix+"forearm",prefix+"hand",_target(lower,0))
  _aim(prefix+"hand",prefix+"hand_anchor",_target(lower,0))

func update_slope(actor: Node, mode: String, dt: float) -> void:
 var target_normal := Vector3.UP
 var height := 0.0
 slope_origin = global_position
 if actor is CharacterBody3D and actor.is_on_floor() and mode in ["idle","walk","run","sprint","crouch","crouch_walk","dash","dash_back","slide"]:
  var normal: Vector3 = actor.get_floor_normal()
  if normal.y>.55 and absf(normal.x)>SLOPE_EPSILON and actor.has_method("ray"):
   var hit: Dictionary = actor.ray(global_position+Vector3.UP*.35,global_position-Vector3.UP*.6)
   if not hit.is_empty():
    target_normal = normal
    slope_origin = hit.position
    height = (slope_origin.y-global_position.y)/global_basis.get_scale().y
 var blend := 1.0-exp(-dt/.045) if dt>0.0 else 1.0
 slope_normal = slope_normal.lerp(target_normal,blend).normalized()
 slope_offset = lerpf(slope_offset,height,blend)
 var local_normal := global_basis.orthonormalized().inverse()*slope_normal
 slope_pose_grade = -Vector2(local_normal.x,local_normal.z)/maxf(.55,local_normal.y)

func slope_y(at: Vector3) -> float:
 var offset := at-slope_origin
 return slope_origin.y-(offset.x*slope_normal.x+offset.z*slope_normal.z)/maxf(.55,slope_normal.y)

func walking_slope(actor: Node, mode: String) -> bool:
 if not actor is CharacterBody3D or not actor.is_on_floor() or mode not in ["walk","run","sprint","crouch_walk"] or feet.run_turn: return false
 return absf(actor.get_floor_normal().x)>.025 or absf(slope_normal.x)>.04

func slope_foot_lock(active: bool, mode: String, delta: float) -> void:
 var travel := global_position-slope_step_origin
 slope_step_origin = global_position
 if not active:
  slope_locks.fill(null)
  slope_step_weight = 0.0
  if mode=="idle": slope_step_phase = 0.0
  return
 var actor := get_parent() as CharacterBody3D
 var direction := signf(actor.velocity.x)
 if direction!=slope_step_direction or travel.length()>.35:
  slope_locks.fill(null)
  slope_step_phase = 0.0
  slope_step_weight = 0.0
 slope_step_direction = direction
 var uphill := slope_normal.x*direction < 0.0
 var size_ratio := scale.x/(HEIGHT_METERS/SOURCE_HEIGHT)
 var stride := (.69 if mode=="walk" else .58 if mode=="crouch_walk" else 1.26 if mode=="sprint" else 1.02)*size_ratio
 var steep := smoothstep(.12,.66,absf(slope_normal.x))
 stride *= lerpf(1.0,.68 if uphill else .73,steep)
 var stance := .61 if mode in ["walk","crouch_walk"] else .47 if mode=="sprint" else .52
 var forward := Vector3(slope_normal.y,-slope_normal.x,0).normalized()*direction
 slope_step_phase = fposmod(slope_step_phase+maxf(0.0,travel.dot(forward))/stride,1.0)
 var ground_grade := maxf(absf(slope_normal.x),absf(actor.get_floor_normal().x))
 var target_weight := smoothstep(.025,.16,ground_grade)
 slope_step_weight = move_toward(slope_step_weight,target_weight,delta*12.0)
 # Reserve reach for the uphill leg without scaling either leg bone.
 var hip_pose := rig.get_bone_global_pose(indices.hip)
 var pelvis_height := .61 if mode=="crouch_walk" else (.91 if mode=="walk" else .875)-steep*.065
 var pelvis_y := rig.to_global(hip_pose.origin).y
 var lower := clampf(pelvis_y-global_position.y-pelvis_height*size_ratio,-.065,.095)
 var targets := []
 for i in 2:
  var prefix := "r_" if i==0 else "l_"
  var phase := fposmod(slope_step_phase+i*.5,1.0)
  var planted := phase < stance
  var swing := smoothstep(0.0,1.0,inverse_lerp(stance,1.0,phase))
  var half_step := stride*stance*.48
  var hip := rig.to_global(_joint(prefix+"thigh"))
  var sample := Vector3(hip.x,global_position.y,hip.z)+global_basis.orthonormalized().z*.11+forward*(lerpf(half_step,-half_step,phase/stance) if planted else lerpf(-half_step,half_step,swing))
  if not planted: slope_locks[i] = null
  var lock = slope_locks[i]
  if lock==null:
   var hit: Dictionary = actor.ray(sample+Vector3.UP*.4,sample-Vector3.UP*.42)
   if hit.is_empty() or hit.normal.y<.65: continue
   lock = {"point":hit.position+Vector3.UP*SOLE_CLEARANCE,"normal":hit.normal}
  var target: Vector3 = lock.point
  if not planted: target.y += sin(swing*PI)*((.10 if mode=="sprint" else .075 if mode=="run" else .053)+steep*.025)
  var foot := rig.get_bone_global_pose(indices[prefix+"foot"])
  var local_normal: Vector3 = rig.global_basis.orthonormalized().inverse()*lock.normal
  var toe_rest := rig.get_bone_global_rest(indices[prefix+"toes"])
  var foot_rest := rig.get_bone_global_rest(indices[prefix+"foot"])
  var toe_offset := foot_rest.affine_inverse()*toe_rest.origin
  var foot_basis := Basis(Quaternion(Vector3.UP,local_normal.normalized()))*foot_rest.basis
  foot_basis = foot.basis.slerp(foot_basis,slope_step_weight)
  var ankle := foot.origin.lerp(rig.to_local(target)-foot_basis*toe_offset,slope_step_weight)
  # Use only the compression needed to reach the lower contact.
  var shin := rig.to_global(_joint(prefix+"shin"))
  var reach := hip.distance_to(shin)+shin.distance_to(rig.to_global(foot.origin))-.006*size_ratio
  var offset := hip-rig.to_global(ankle)
  var vertical := sqrt(maxf(0,reach*reach-offset.x*offset.x-offset.z*offset.z))
  lower = maxf(lower,offset.y-vertical)
  targets.append([prefix,ankle,foot_basis])
  if planted: slope_locks[i] = lock
 hip_pose.origin -= rig.to_local(rig.global_position+Vector3.UP*lower*slope_step_weight)
 rig.set_bone_global_pose(indices.hip,hip_pose)
 for item in targets:
  var prefix: String = item[0]
  var ankle: Vector3 = item[1]
  var foot_basis: Basis = item[2]
  var knee := _joint(prefix+"thigh")+Vector3(0,-.20,.32)
  _limb(prefix+"thigh",prefix+"shin",prefix+"foot",knee,ankle)
  var solved := rig.get_bone_global_pose(indices[prefix+"foot"])
  solved.basis = foot_basis
  rig.set_bone_global_pose(indices[prefix+"foot"],solved)


func clear_landing(sequence: int) -> void:
 landing_seen = sequence
 landing_elapsed = .25
 landing_compression = 0.0

func update_landing(body: CharacterBody3D, mode: String, delta: float) -> void:
 if not body.is_on_floor() or mode not in ["jump","idle","walk","run","sprint","crouch","crouch_walk"]:
  clear_landing(body.landing_sequence)
  return
 if landing_seen!=body.landing_sequence:
  landing_seen = body.landing_sequence
  landing_depth = clampf(body.landing_speed*.022,.028,.13)
  landing_elapsed = 0.0
 landing_elapsed = minf(.25,landing_elapsed+delta)
 landing_compression = landing_depth*smoothstep(0.0,.052,landing_elapsed)*(1.0-smoothstep(.058,.24,landing_elapsed))

func finish_pose(delta: float, use_sample_directly := false, world_contacts := false) -> void:
 # Blend local rotations/translations, preserving inherited bone lengths.
 var weight := 1.0
 if pose_initialized and delta>0:
  weight = minf(1.0,delta/maxf(delta,transition_left)) if transition_left>0 else 1-exp(-delta/.025)
  # Ladder contacts are world-anchored targets; extra lag would slide them.
  if transition_left<=0 and (use_sample_directly or last_mode=="climb"): weight = 1.0
 var next: Array[Transform3D] = []
 for i in rig.get_bone_count():
  var target := rig.get_bone_pose(i)
  if pose_initialized and delta>0: target = rendered_pose[i].interpolate_with(target,weight)
  next.append(target)
  rig.set_bone_pose(i,target)
 rendered_pose = next
 pose_initialized = true
 transition_left = maxf(0,transition_left-delta)
 # Ladder and vault targets already include the offset from the capsule.
 if last_mode == "climb" or world_contacts: return
 # Feet of the visual rest on the CharacterBody3D foot origin, not ankle pivots.
 var lowest := INF
 for name in ["r_foot","l_foot","r_toes","l_toes"]:
  var p := to_local(rig.to_global(_joint(name)))
  lowest = minf(lowest,p.y-p.z*(stair_pose_grade+slope_pose_grade.y)-p.x*slope_pose_grade.x)
 rendered_lift = lerpf(rendered_lift,flight_lift,weight)
 model.position.y += SOLE_CLEARANCE+rendered_lift-lowest+slope_offset

# Idle breathing: an additive layer on top of the stance and the weapon body
# pose, applied before the blend. The inhale opens the chest (thoracic
# extension around its own lateral axis) and lifts the shoulder girdle through
# a small spine1 shift (the rig has no clavicles); the neck takes back most of
# the chest tilt so the head stays level. The weapon mount reads the shoulder
# afterwards, so the stock rises with it while the barrel keeps the aim. Free
# arms are re-aimed and keep hanging; legs and soles are untouched.
# Settings: CoreMovementSettings, F3 -> "Анимация героя".
const BREATH_FADE := .35 # seconds to fade the layer in or out
const BREATH_INHALE := .42 # share of the cycle spent inhaling
const BREATH_NECK_KEEP := .85 # share of the chest tilt cancelled by the neck
const BREATH_REST_SPEED := .2 # m/s; a faster body is not at rest
const BREATH_REST_MODES := ["idle","crouch"]
var breathing_settings: CoreMovementSettings # tests; otherwise the hero profile
var breath_phase := 0.0
var breath_weight := 0.0
var breath_exertion := 0.0
var breath_clock := 0.0

func breathing_profile() -> CoreMovementSettings:
 if breathing_settings: return breathing_settings
 var parent := get_parent()
 if parent == null: return null
 return parent.get("tuning") as CoreMovementSettings

# Mean height of both shoulder joints in skeleton space.
func shoulder_line() -> float:
 return (_joint("r_upperarm").y+_joint("l_upperarm").y)*.5

func breathing(mode: String,delta: float,phase: float) -> void:
 var profile := breathing_profile()
 if profile == null or not profile.idle_breathing_enabled:
  breath_weight = 0.0
  breath_exertion = 0.0
  return
 if delta > 0:
  var step := minf(delta,.1)
  # Sprint and ordinary running build up shortness of breath; any other
  # state lets it calm down over the recovery time.
  if mode == "sprint":
   breath_exertion = minf(1.0,breath_exertion+step/CoreMovementSettings.BREATHING_SPRINT_FILL)
  elif mode == "run" and breath_exertion < CoreMovementSettings.BREATHING_RUN_LEVEL:
   breath_exertion = minf(CoreMovementSettings.BREATHING_RUN_LEVEL,breath_exertion+step/(2.0*CoreMovementSettings.BREATHING_SPRINT_FILL))
  else:
   breath_exertion = maxf(0.0,breath_exertion-step/maxf(.1,profile.breathing_recovery_time))
  var resting: bool = mode in BREATH_REST_MODES
  if get_parent() is CharacterBody3D:
   var velocity: Vector3 = get_parent().velocity
   if Vector2(velocity.x,velocity.z).length() > BREATH_REST_SPEED: resting = false
  breath_weight = move_toward(breath_weight,1.0 if resting else 0.0,step/BREATH_FADE)
  breath_clock = fmod(breath_clock+step,1000.0)
  var exertion := breath_exertion*profile.breathing_exertion
  # A slow irregular drift keeps the rhythm from reading as a metronome.
  var drift := 1.0+.05*sin(breath_clock*TAU*.23)+.03*sin(breath_clock*TAU*.61)
  var rate := minf(CoreMovementSettings.BREATHING_MAX_RATE,profile.breathing_rate*(1.0+exertion))*drift
  breath_phase = fposmod(breath_phase+step*rate/60.0,1.0)
 # Ladder hands are world-anchored to rungs: no chest motion under them.
 if mode == "climb": breath_weight = 0.0
 if breath_weight <= 0.0: return
 var p := breath_phase
 var inhale := smoothstep(0.0,BREATH_INHALE,p) if p < BREATH_INHALE else 1.0-smoothstep(BREATH_INHALE,1.0,p)
 var depth := breath_weight*inhale*(1.0+CoreMovementSettings.BREATHING_DEPTH_GAIN*breath_exertion*profile.breathing_exertion)
 if not weapon_pose.is_empty():
  # Aiming holds the breath: only a share of the movement stays in ADS.
  depth *= lerpf(1.0,profile.breathing_ads_share,clampf(float(weapon_pose.get("ads",0.0)),0.0,1.0))
 if depth <= .00001: return
 var tilt := deg_to_rad(profile.breathing_chest_angle)*depth
 var lift := profile.breathing_shoulder_lift*.001*depth/maxf(.0001,rig.global_basis.get_scale().x)
 var spine: int = indices.spine1
 var chest := rig.get_bone_global_pose(spine)
 var up := _joint("neck1")-chest.origin
 if up.length_squared() < .000001: return
 up = up.normalized()
 # The chest's own forward: follows the weapon chest turn of the body layer.
 var turn := (chest.basis*rig.get_bone_global_rest(spine).basis.inverse()).orthonormalized()
 var forward := turn*Vector3(0,0,1)
 forward -= up*forward.dot(up)
 if forward.length_squared() < .000001: return
 var axis := up.cross(forward.normalized()).normalized()
 var shoulders_before := shoulder_line()
 chest.basis = Basis(axis,-tilt)*chest.basis
 chest.origin += Vector3.UP*lift
 rig.set_bone_global_pose(spine,chest)
 var neck := rig.get_bone_global_pose(indices.neck1)
 neck.basis = Basis(axis,tilt*BREATH_NECK_KEEP)*neck.basis
 rig.set_bone_global_pose(indices.neck1,neck)
 # The shoulder joints sit off the chest axis, so the backward tilt alone
 # lowers them (≈30 % of the lift at the old 1.5°). Top the spine1 shift up
 # until the shoulder line rises exactly by the configured lift.
 var shortfall := shoulders_before+lift-shoulder_line()
 if absf(shortfall) > .00001:
  chest = rig.get_bone_global_pose(spine)
  chest.origin += Vector3.UP*shortfall
  rig.set_bone_global_pose(spine,chest)
 if mode in ["idle","jump","crouch","crouch_walk","stairs_idle"]: free_arms(mode,phase)

# Living stance: three additive layers after the breathing, before the blend.
# - Weight shift: at rest the hips drift toward one foot and back every few
#   seconds. Ankles and toes keep their place (the legs are re-solved); the
#   hips sink just enough for the far leg to keep reaching its foot.
# - Sway: a slow irregular chest rotation (incommensurate sines). The neck takes
#   back part of it; the barrel keeps the aim, the stock follows the shoulder
#   through mount().
# - Head look: with a weapon and outside ADS the neck and head pitch toward the
#   aim with a lag and a limit; in ADS sight_head() sets the head afterwards.
# Settings: CoreMovementSettings, F3 -> "Анимация героя".
const LIFE_FADE := .5 # seconds to fade a layer in or out
const LIFE_ADS_SHARE := .4 # share of weight shift and sway kept while aiming
const SHIFT_FOOT_LIMIT := .4 # hips never travel more than this share of the foot spacing
const SWAY_NECK_KEEP := .6 # share of the chest sway cancelled by the neck
const LOOK_NECK_SHARE := .35 # share of the head look taken by the neck
const LOOK_MODES := ["idle","walk","crouch","crouch_walk","jump"]
var shift_rng := RandomNumberGenerator.new()
var shift_weight := 0.0
var shift_value := 0.0 # -1 far foot (l_) .. +1 near foot (r_)
var shift_from := 0.0
var shift_to := 0.0
var shift_progress := 1.0
var shift_hold := 1.0
var shift_offset := Vector3.ZERO # hip offset applied this frame, skeleton space
var sway_weight := 0.0
var sway_clock := 0.0
var look_weight := 0.0
var look_angle := 0.0 # radians, smoothed head pitch toward the aim

func at_rest(mode: String) -> bool:
 if mode not in BREATH_REST_MODES: return false
 if get_parent() is CharacterBody3D:
  var velocity: Vector3 = get_parent().velocity
  if Vector2(velocity.x,velocity.z).length() > BREATH_REST_SPEED: return false
 return true

func idle_life(mode: String,delta: float) -> void:
 shift_offset = Vector3.ZERO
 var profile := breathing_profile()
 if profile == null:
  shift_weight = 0.0
  sway_weight = 0.0
  look_weight = 0.0
  return
 var step := minf(delta,.1) if delta > 0 else 0.0
 var resting := at_rest(mode)
 shift_weight = move_toward(shift_weight,1.0 if resting else 0.0,step/LIFE_FADE) if profile.idle_weight_shift_enabled else 0.0
 sway_weight = move_toward(sway_weight,1.0 if resting else 0.0,step/LIFE_FADE) if profile.idle_sway_enabled else 0.0
 var ads := 0.0
 if not weapon_pose.is_empty(): ads = clampf(float(weapon_pose.get("ads",0.0)),0.0,1.0)
 var share := lerpf(1.0,LIFE_ADS_SHARE,ads)
 if step > 0:
  if shift_progress < 1.0:
   shift_progress = minf(1.0,shift_progress+step/maxf(.05,profile.weight_shift_time))
  else:
   shift_hold -= step
   if shift_hold <= 0.0:
    shift_from = shift_value
    shift_to = (-1.0 if shift_to > 0.0 else 1.0)*shift_rng.randf_range(.6,1.0)
    shift_progress = 0.0
    shift_hold = profile.weight_shift_interval*shift_rng.randf_range(.7,1.3)
  shift_value = lerpf(shift_from,shift_to,smoothstep(0.0,1.0,shift_progress))
  sway_clock = fmod(sway_clock+step*profile.idle_sway_speed,1000.0)
 var shift := shift_weight*shift_value*share*profile.weight_shift_amount*.01/maxf(.0001,rig.global_basis.get_scale().x)
 if absf(shift) > .000001: shift_hips(shift)
 var sway := deg_to_rad(profile.idle_sway_angle)*sway_weight*share
 if sway > .000001: sway_chest(sway,mode)
 head_look(mode,step,delta,profile)

# Moves the hips toward the near (+) or far (-) foot by `amount` skeleton units.
func shift_hips(amount: float) -> void:
 var prefixes := ["r_","l_"]
 var ankles: Array[Vector3] = []
 var toes: Array[Vector3] = []
 var knees: Array[Vector3] = []
 var reach: Array[float] = []
 for prefix: String in prefixes:
  ankles.append(_joint(prefix+"foot"))
  toes.append(_joint(prefix+"toes"))
  knees.append(_joint(prefix+"shin"))
  reach.append(_joint(prefix+"thigh").distance_to(_joint(prefix+"foot")))
 var across := ankles[0]-ankles[1]
 across.y = 0.0
 if across.length() < .02:
  across = rig.get_bone_global_rest(indices.r_foot).origin-rig.get_bone_global_rest(indices.l_foot).origin
  across.y = 0.0
 if across.length_squared() < .000001: return
 var limit := across.length()*SHIFT_FOOT_LIMIT
 var offset := across.normalized()*clampf(amount,-limit,limit)
 # Keep every thigh-to-ankle distance: lower the hips where a leg would stretch.
 var drop := 0.0
 for i in 2:
  var leg: Vector3 = ankles[i]-(_joint(prefixes[i]+"thigh")+offset)
  if leg.length() <= reach[i]: continue
  var flat := Vector2(leg.x,leg.z).length()
  if flat >= reach[i]: continue
  drop = maxf(drop,-leg.y-sqrt(reach[i]*reach[i]-flat*flat))
 offset.y -= drop
 var hip := rig.get_bone_global_pose(indices.hip)
 hip.origin += offset
 rig.set_bone_global_pose(indices.hip,hip)
 for i in 2:
  var prefix: String = prefixes[i]
  var forward := toes[i]-ankles[i]
  forward.y = 0.0
  forward = forward.normalized() if forward.length_squared() > .000001 else Vector3(0,0,1)
  # Knees keep their bend plane and point over the toes.
  _limb(prefix+"thigh",prefix+"shin",prefix+"foot",knees[i]+offset+forward*.1,ankles[i])
  _aim(prefix+"foot",prefix+"toes",toes[i]-ankles[i])
 shift_offset = offset

func sway_chest(angle: float,mode: String) -> void:
 var spine: int = indices.spine1
 var chest := rig.get_bone_global_pose(spine)
 var up := _joint("neck1")-chest.origin
 if up.length_squared() < .000001: return
 up = up.normalized()
 var turn := (chest.basis*rig.get_bone_global_rest(spine).basis.inverse()).orthonormalized()
 var forward := turn*Vector3(0,0,1)
 forward -= up*forward.dot(up)
 if forward.length_squared() < .000001: return
 forward = forward.normalized()
 var lateral := up.cross(forward).normalized()
 var t := sway_clock
 var twist := (.6*sin(t*TAU*.17+.7)+.4*sin(t*TAU*.41+2.1))*angle
 var roll := (.6*sin(t*TAU*.13)+.4*sin(t*TAU*.31+1.3))*angle
 var bow := (.6*sin(t*TAU*.11+2.4)+.4*sin(t*TAU*.29+.4))*angle*.5
 chest.basis = Basis(up,twist)*Basis(forward,roll)*Basis(lateral,bow)*chest.basis
 rig.set_bone_global_pose(spine,chest)
 var keep := SWAY_NECK_KEEP
 var neck := rig.get_bone_global_pose(indices.neck1)
 neck.basis = Basis(lateral,-bow*keep)*Basis(forward,-roll*keep)*Basis(up,-twist*keep)*neck.basis
 rig.set_bone_global_pose(indices.neck1,neck)
 if weapon_pose.is_empty() and mode in ["idle","crouch"]: free_arms(mode,0.0)

func head_look(mode: String,step: float,delta: float,profile: CoreMovementSettings) -> void:
 var allowed: bool = profile.head_look_enabled and not weapon_pose.is_empty() and mode in LOOK_MODES
 var target := 0.0
 if allowed:
  var aim: Vector3 = weapon_pose.combat.aim_direction
  var limit := deg_to_rad(profile.head_look_max_angle)
  # Steep aim already bends the whole chest (player_weapon_pose_3d.body()).
  target = clampf(atan2(aim.y,absf(aim.x)),-limit,limit)*(1.0-smoothstep(.68,.98,absf(aim.y)))
 if delta <= 0.0 or profile.head_look_lag <= 0.0: look_angle = target
 else: look_angle = lerpf(look_angle,target,1.0-exp(-step/profile.head_look_lag))
 look_weight = move_toward(look_weight,1.0 if allowed else 0.0,step/LIFE_FADE) if profile.head_look_enabled else 0.0
 var angle := look_angle*look_weight
 if absf(angle) < .00001: return
 # The model's lateral axis in skeleton space; -angle pitches forward (+Z) up.
 var axis := ((rig.global_basis.inverse()*global_basis)*Vector3.RIGHT).normalized()
 var neck := rig.get_bone_global_pose(indices.neck1)
 neck.basis = Basis(axis,-angle*LOOK_NECK_SHARE)*neck.basis
 rig.set_bone_global_pose(indices.neck1,neck)
 var head := rig.get_bone_global_pose(indices.head)
 head.basis = Basis(axis,-angle*(1.0-LOOK_NECK_SHARE))*head.basis
 rig.set_bone_global_pose(indices.head,head)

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
 var pelvis := Vector2(.13*k,.905*k+.012*k*cos(phase*TAU*2))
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

func field_pose(action: String,t: float) -> void:
 var treating := action=="heal"
 var weight := smoothstep(.16,.42,t)*(1.0-smoothstep(.82,1,t) if treating else 1.0)
 if weight<=0: return
 for side in SIDES:
  var prefix: String = SIDES[side]
  var near: bool = side=="Near"
  var sweep := sin((t-.38)*TAU*2.5+(0 if near else PI))
  var inward := -signf(_joint(prefix+"upperarm").x)
  var upper := Vector3(inward*.14,-.94,.27 if treating else .53+.26*sweep)
  var lower := Vector3(inward*.68,.48+.17*sweep if near else .08,.49) if treating else Vector3(inward*.24,-.48+.2*sweep,.85)
  for pair in [["upperarm","forearm",upper],["forearm","hand",lower],["hand","hand_anchor",lower]]:
   var current := (_joint(prefix+pair[1])-_joint(prefix+pair[0])).normalized()
   _aim(prefix+pair[0],prefix+pair[1],current.slerp(pair[2].normalized(),weight))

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
  var sloped := slope_pose_grade.length_squared()>SLOPE_EPSILON*SLOPE_EPSILON
  var height := toe.y-(slope_y(toe) if sloped else ground)
  if not active or height > RUN_CONTACT:
   run_locks[i] = null
   continue
  if run_locks[i] == null:
   run_locks[i] = toe
   continue
  var anchor: Vector3 = run_locks[i]
  var weight := 1.0-smoothstep(RUN_CONTACT*.4,RUN_CONTACT,height)
  var shift := Vector3(anchor.x-toe.x,0,anchor.z-toe.z)*weight
  if sloped: shift.y = slope_y(toe+shift)-slope_y(toe)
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
 var upper := prefix+"upperarm"
 var lower := prefix+"forearm"
 var hand := prefix+"hand"
 var shoulder_world := rig.to_global(_joint(upper))
 var max_elbow_y := maxf(shoulder_world.y-.015,wrist_world.y-.12)
 var initial_depth := arm_body_depth(prefix)
 var initial_rise := maxf(0.0,rig.to_global(_joint(lower)).y-max_elbow_y)
 if initial_depth <= .002 and initial_rise <= .001: return
 var wrist := rig.to_local(wrist_world)
 var shoulder := _joint(upper)
 var axis := (wrist-shoulder).normalized()
 if axis.is_zero_approx(): return
 var toward := rig.to_local(elbow_world)-shoulder
 var best := toward
 var best_cost := initial_depth+initial_rise*3.0
 for degrees in [15,-15,30,-30,45,-45,60,-60,75,-75,90,-90,105,-105,135,-135,180]:
  var candidate := toward.rotated(axis,deg_to_rad(degrees))
  _limb(upper,lower,hand,shoulder+candidate,wrist)
  var depth := arm_body_depth(prefix)
  var rise := maxf(0.0,rig.to_global(_joint(lower)).y-max_elbow_y)
  if depth <= .002 and rise <= .001: return
  var cost := depth+rise*3.0
  if cost < best_cost:
   best_cost = cost
   best = candidate
 _limb(upper,lower,hand,shoulder+best,wrist)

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
