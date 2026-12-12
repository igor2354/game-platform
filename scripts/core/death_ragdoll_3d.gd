extends Node
var native_player := false
var skeleton: Skeleton3D
var simulator: PhysicalBoneSimulator3D
var bodies: Array[PhysicalBone3D] = []
var joints: Array[Dictionary] = []
var settings: CoreRagdollSettings
var last_parameters := Vector3.INF
var rng := RandomNumberGenerator.new()
var pending_impulse := Vector3.ZERO
var pending_point := Vector3.INF
var impulse_delay := 0
var active := false
var disabled_bones: Dictionary = {}
var detached_joint_types := {}
var stage: Node
var frozen := false
var saved_velocities: Array[Vector3] = []
var saved_spins: Array[Vector3] = []
var physical_pose: Array[Transform3D] = []
var finger_contacts: Array[Dictionary] = []
func prepare(rig: Skeleton3D,segments: Array) -> void:
 stage = get_parent()
 while stage!=null and not "paused" in stage: stage = stage.get_parent()
 set_physics_process(false)
 rng.randomize()
 skeleton = rig
 native_player = skeleton.find_bone("r_upperarm")>=0
 var source_pose: Array[Transform3D]=[]
 if native_player:
  for i in rig.get_bone_count(): source_pose.append(rig.get_bone_pose(i))
  rig.reset_bone_poses()
 simulator = PhysicalBoneSimulator3D.new()
 simulator.active = false
 skeleton.add_child(simulator)
 simulator.modification_processed.connect(func():
  if native_player or (active and get_parent().get_parent().has_node("BlastRecovery")):
   capture_physical_pose()
 )
 for entry in segments:
  var index := skeleton.find_bone(entry[0])
  if index<0: continue
  var pose := skeleton.get_bone_global_rest(index)
  var end: Vector3
  var next := skeleton.find_bone(entry[1]) if entry[1]!="" else -1
  end = skeleton.get_bone_global_rest(next).origin if next>=0 else pose.origin+pose.basis.y*.16
  var delta := end-pose.origin
  var length := maxf(.08,delta.length())
  var body := PhysicalBone3D.new()
  body.bone_name = entry[0]
  body.mass = float(entry[2])
  body.linear_damp = .6
  body.angular_damp = 1.8
  body.friction = .8
  body.collision_layer = 0
  body.collision_mask = 0
  body.joint_type = PhysicalBone3D.JOINT_TYPE_NONE if native_player else PhysicalBone3D.JOINT_TYPE_CONE
  var frame := Transform3D(Basis(Quaternion(Vector3.UP,delta.normalized())),(pose.origin+end)*.5)
  body.body_offset = pose.affine_inverse()*frame
  # PhysicalBone strips world scale when entering rigid mode. Carry the
  # inverse uniform model scale in the offset so skin/bone lengths retain
  # their 1.75 m calibration instead of shrinking on the physics hand-off.
  var metric_scale=skeleton.global_basis.get_scale().x if native_player else 1.0
  if native_player:
   var offset=body.body_offset
   offset.basis=offset.basis.scaled(Vector3.ONE/metric_scale)
   body.body_offset=offset
  body.joint_offset = body.body_offset.affine_inverse()
  if "shin" in body.bone_name and not native_player:
   body.joint_type = PhysicalBone3D.JOINT_TYPE_HINGE
   # Hinge Z is anatomical right (+X in both native skeletons).
   var knee_frame := Transform3D(pose.basis.inverse()*Basis(Vector3.UP,Vector3.BACK,Vector3.RIGHT),Vector3.ZERO)
   body.joint_offset = body.body_offset.affine_inverse()*knee_frame
  simulator.add_child(body)
  if not native_player: configure_joint(body)
  var collider := CollisionShape3D.new()
  var capsule := CapsuleShape3D.new()
  capsule.radius = float(entry[3])*metric_scale
  capsule.height = maxf(capsule.radius*2,length*.85*metric_scale)
  collider.shape = capsule
  body.add_child(collider)
  if native_player and body.bone_name.ends_with("hand"):
   var prefix=body.bone_name.substr(0,2)
   for finger in ["thumb","index","mid","ring","pinky"]:
    var finger_index=skeleton.find_bone(prefix+finger+"2")
    if finger_index<0: continue
    var contact=CollisionShape3D.new()
    var sphere=SphereShape3D.new()
    sphere.radius=.016*metric_scale
    contact.shape=sphere
    body.add_child(contact)
    finger_contacts.append({"body":body,"shape":contact,"index":finger_index})
  bodies.append(body)
 # Cache physical parent links, including chains that skip nonphysical neck/hand bones.
 for child in bodies:
  var parent_index := skeleton.get_bone_parent(skeleton.find_bone(child.bone_name))
  while parent_index>=0:
   var parent_body: PhysicalBone3D
   for candidate in bodies:
    if candidate.bone_name==skeleton.get_bone_name(parent_index): parent_body = candidate
   if parent_body!=null:
    var joint={"a":parent_body,"b":child,"rest":Quaternion.IDENTITY,"inertia":segment_inertia(child)}
    if native_player: prepare_anatomy(joint)
    joints.append(joint)
    break
   parent_index = skeleton.get_bone_parent(parent_index)
 # Skin volumes overlap at joints and in some animation poses. Self-contact
 # must not compete with anatomical joints during the hand-off to physics.
 for a in bodies:
  for b in bodies:
   if a!=b: a.add_collision_exception_with(b)
 if native_player:
  for i in source_pose.size(): rig.set_bone_pose(i,source_pose[i])
func start(velocity := Vector3.ZERO,impulse := Vector3.ZERO,point := Vector3.INF) -> void:
 if active: return
 active = true
 frozen = false
 saved_velocities.clear()
 saved_spins.clear()
 settings = stage.get("ragdoll_settings") if is_instance_valid(stage) else null
 if settings==null: settings = CoreRagdollSettings.new()
 last_parameters = Vector3.INF
 apply_settings()
 for joint in joints:
  var a: PhysicalBone3D = joint.a
  var b: PhysicalBone3D = joint.b
  var a_basis := skeleton.global_basis*skeleton.get_bone_global_pose(skeleton.find_bone(a.bone_name)).basis*a.body_offset.basis
  var b_basis := skeleton.global_basis*skeleton.get_bone_global_pose(skeleton.find_bone(b.bone_name)).basis*b.body_offset.basis
  joint.rest = a_basis.orthonormalized().get_rotation_quaternion().inverse()*b_basis.orthonormalized().get_rotation_quaternion()
 set_physics_process(true)
 simulator.active = true
 for body in bodies:
  body.collision_layer = 0 if disabled_bones.has(body.bone_name) else 16
  body.collision_mask = 0 if disabled_bones.has(body.bone_name) else 1|8|16
 for body in bodies: PhysicsServer3D.body_set_mode(body.get_rid(),PhysicsServer3D.BODY_MODE_RIGID)
 simulator.physical_bones_start_simulation()
 if native_player:
  # Fingers keep their captured pose relative to the physical hand. Small
  # prepared contacts support that actual curl, without adding finger bodies.
  for contact in finger_contacts:
   contact.shape.position=contact.body.to_local(skeleton.to_global(skeleton.get_bone_global_pose(contact.index).origin))
 if native_player: capture_joint_limits()
 for body in bodies: body.linear_velocity = velocity
 # A tiny isotropic perturbation breaks an exactly balanced pose. No camera/player bias.
 var spin := Vector3(rng.randf_range(-.12,.12),rng.randf_range(-.12,.12),rng.randf_range(-.12,.12))
 for body in bodies: body.angular_velocity = spin
 # The server must finish entering rigid mode and calculate inertia before a hit.
 pending_impulse = impulse
 pending_point = point
 impulse_delay = 2

func stop() -> void:
 if not active: return
 simulator.physical_bones_stop_simulation()
 simulator.active = false
 if native_player:
  for joint in joints: PhysicsServer3D.joint_clear(joint.rid)
 for body in bodies:
  body.collision_layer = 0
  body.collision_mask = 0
 active = false
 set_physics_process(false)
 frozen = false
 saved_velocities.clear()
 saved_spins.clear()
 pending_impulse = Vector3.ZERO
 impulse_delay = 0

func detach_segment(bone_name: String) -> void:
 if disabled_bones.has(bone_name): return
 disabled_bones[bone_name] = true
 for body in bodies:
  if body.bone_name!=bone_name: continue
  detached_joint_types[bone_name] = body.joint_type
  body.joint_type = PhysicalBone3D.JOINT_TYPE_NONE
  body.collision_layer = 0
  body.collision_mask = 0
  break

func restore_segments() -> void:
 for body in bodies:
  if not detached_joint_types.has(body.bone_name): continue
  body.joint_type = detached_joint_types[body.bone_name]
  configure_joint(body)
 detached_joint_types.clear()
 disabled_bones.clear()

func capture_physical_pose() -> void:
 if not active: return
 physical_pose.resize(skeleton.get_bone_count())
 for i in physical_pose.size():
  physical_pose[i]=skeleton.get_bone_pose(i)

func _physics_process(_dt: float) -> void:
 apply_settings()
 var paused: bool = (is_instance_valid(stage) and stage.paused) or not settings.simulation_enabled or get_meta("test_frozen",false)
 if paused==frozen:
  if not paused:
   resist_joints()
   if impulse_delay>0:
    impulse_delay -= 1
    if impulse_delay==0: apply_impact()
  return
 frozen = paused
 if paused:
  saved_velocities.clear()
  saved_spins.clear()
  for body in bodies:
   saved_velocities.append(body.linear_velocity)
   saved_spins.append(body.angular_velocity)
   PhysicsServer3D.body_set_mode(body.get_rid(),PhysicsServer3D.BODY_MODE_STATIC)
 else:
  for i in bodies.size():
   PhysicsServer3D.body_set_mode(bodies[i].get_rid(),PhysicsServer3D.BODY_MODE_RIGID)
   bodies[i].linear_velocity = saved_velocities[i]
   bodies[i].angular_velocity = saved_spins[i]

func apply_settings() -> void:
 var parameters := Vector3(settings.muscle_tension,settings.muscle_stiffness,settings.muscle_damping)
 if parameters==last_parameters: return
 last_parameters = parameters
 for body in bodies:
  body.angular_damp = lerpf(3.0,settings.muscle_damping,settings.muscle_tension)
  PhysicsServer3D.body_set_state(body.get_rid(),PhysicsServer3D.BODY_STATE_SLEEPING,false)

func resist_joints() -> void:
 if settings.muscle_tension<=0 and not native_player: return
 # Mass/inertia-scaled angular spring, the 3D counterpart of the 2D muscle braces.
 # Equal/opposite torques resist bending without adding net rotation to the body.
 var strength := settings.muscle_tension*settings.muscle_stiffness/1000.0
 for joint in joints:
  var a: PhysicalBone3D = joint.a
  var b: PhysicalBone3D = joint.b
  if disabled_bones.has(a.bone_name) or disabled_bones.has(b.bone_name): continue
  if PhysicsServer3D.body_get_state(a.get_rid(),PhysicsServer3D.BODY_STATE_SLEEPING) and PhysicsServer3D.body_get_state(b.get_rid(),PhysicsServer3D.BODY_STATE_SLEEPING): continue
  var target := a.global_basis.orthonormalized().get_rotation_quaternion()*Quaternion(joint.rest)
  var error := (target*b.global_basis.orthonormalized().get_rotation_quaternion().inverse()).normalized()
  if error.w<0: error = -error
  var angle := error.get_angle()
  if angle<.0001: continue
  var relative_spin := b.angular_velocity-a.angular_velocity
  var parent_inertia := segment_inertia(a)
  var effective_inertia := 1.0/(1.0/float(joint.inertia)+1.0/parent_inertia)
  var acceleration: Vector3=error.get_axis()*angle*(90.0 if native_player else 45.0)*strength-relative_spin*settings.muscle_damping*settings.muscle_tension
  var torque: Vector3
  if native_player:
   if impulse_delay>0: continue
   var state_a=PhysicsServer3D.body_get_direct_state(a.get_rid())
   var state_b=PhysicsServer3D.body_get_direct_state(b.get_rid())
   if state_a==null or state_b==null: continue
   var ia=state_a.inverse_inertia_tensor
   var ib=state_b.inverse_inertia_tensor
   var inverse_inertia=Basis(ia.x+ib.x,ia.y+ib.y,ia.z+ib.z)
   if absf(inverse_inertia.determinant())<.000001: continue
   # A long capsule is much easier to twist than to bend. A scalar bending
   # inertia overdrives its twist axis and creates flips at strong settings.
   var reduced_inertia=inverse_inertia.inverse()
   # Limit articulation speed, not whole-body tumbling. Equal/opposite
   # angular impulses preserve momentum while preventing one-tick joint flips.
   var limited_spin=relative_spin.limit_length(6.0)
   var braking=reduced_inertia*(limited_spin-relative_spin)
   if braking.length_squared()>.000001:
    PhysicsServer3D.body_apply_torque_impulse(b.get_rid(),braking)
    PhysicsServer3D.body_apply_torque_impulse(a.get_rid(),-braking)
   torque=reduced_inertia*acceleration.limit_length(120)
  else:
   torque=(acceleration*effective_inertia).limit_length(effective_inertia*120)
  PhysicsServer3D.body_apply_torque(b.get_rid(),torque)
  PhysicsServer3D.body_apply_torque(a.get_rid(),-torque)

func prepare_anatomy(joint: Dictionary) -> void:
 var b: PhysicalBone3D=joint.b
 joint.hinge="shin" in b.bone_name or "forearm" in b.bone_name
 joint.span=deg_to_rad(18 if b.bone_name in ["spine1","head"] else 45 if "thigh" in b.bone_name else 35 if "foot" in b.bone_name else 25 if "hand" in b.bone_name else 65)
 joint.rid=PhysicsServer3D.joint_create()
func capture_joint_limits() -> void:
 for joint in joints:
  var a: PhysicalBone3D=joint.a
  var b: PhysicalBone3D=joint.b
  var frame=Basis.IDENTITY
  if joint.hinge:
   var index=skeleton.find_bone(b.bone_name)
   var origin=(skeleton.global_transform*skeleton.get_bone_global_pose(index)).origin
   var parent=skeleton.get_bone_parent(index)
   var end=skeleton.find_bone(b.bone_name.replace("shin","foot").replace("forearm","hand"))
   var upper=(origin-(skeleton.global_transform*skeleton.get_bone_global_pose(parent)).origin).normalized()
   var lower=((skeleton.global_transform*skeleton.get_bone_global_pose(end)).origin-origin).normalized()
   var axis=upper.cross(lower).normalized()
   if axis.length_squared()<.5: axis=a.global_basis*Vector3.RIGHT
   frame=Basis(upper,axis.cross(upper).normalized(),axis)
   joint.lower=-upper.angle_to(lower)
   joint.upper=deg_to_rad(120 if "shin" in b.bone_name else 145)+joint.lower
  var world=Transform3D(frame,(b.global_transform*b.body_offset.affine_inverse()).origin)
  joint.frame_a=a.global_transform.affine_inverse()*world
  joint.frame_b=b.global_transform.affine_inverse()*world
  PhysicsServer3D.joint_make_generic_6dof(joint.rid,a.get_rid(),joint.frame_a,b.get_rid(),joint.frame_b)
  PhysicsServer3D.joint_set_solver_priority(joint.rid,2)
  for axis in 3:
   PhysicsServer3D.generic_6dof_joint_set_flag(joint.rid,axis,PhysicsServer3D.G6DOF_JOINT_FLAG_ENABLE_LINEAR_LIMIT,true)
   PhysicsServer3D.generic_6dof_joint_set_param(joint.rid,axis,PhysicsServer3D.G6DOF_JOINT_LINEAR_LOWER_LIMIT,0)
   PhysicsServer3D.generic_6dof_joint_set_param(joint.rid,axis,PhysicsServer3D.G6DOF_JOINT_LINEAR_UPPER_LIMIT,0)
   PhysicsServer3D.generic_6dof_joint_set_flag(joint.rid,axis,PhysicsServer3D.G6DOF_JOINT_FLAG_ENABLE_ANGULAR_LIMIT,true)
   var lower=-deg_to_rad(6) if joint.hinge else -joint.span
   var upper=deg_to_rad(6) if joint.hinge else joint.span
   if joint.hinge and axis==2:
    lower=-joint.upper
    upper=-joint.lower
   PhysicsServer3D.generic_6dof_joint_set_param(joint.rid,axis,PhysicsServer3D.G6DOF_JOINT_ANGULAR_LOWER_LIMIT,lower)
   PhysicsServer3D.generic_6dof_joint_set_param(joint.rid,axis,PhysicsServer3D.G6DOF_JOINT_ANGULAR_UPPER_LIMIT,upper)
   PhysicsServer3D.generic_6dof_joint_set_param(joint.rid,axis,PhysicsServer3D.G6DOF_JOINT_ANGULAR_ERP,.3)
   PhysicsServer3D.generic_6dof_joint_set_param(joint.rid,axis,PhysicsServer3D.G6DOF_JOINT_ANGULAR_FORCE_LIMIT,300)

func _exit_tree() -> void:
 if native_player:
  for joint in joints: PhysicsServer3D.free_rid(joint.rid)

func configure_joint(body: PhysicalBone3D) -> void:
 if body.joint_type==PhysicalBone3D.JOINT_TYPE_HINGE:
  body.set("joint_constraints/angular_limit_enabled",true)
  body.set("joint_constraints/angular_limit_lower",(-120.0 if native_player else -145.0) if "shin" in body.bone_name else 0.0)
  body.set("joint_constraints/angular_limit_upper",0.0 if "shin" in body.bone_name else 135.0)
  body.set("joint_constraints/angular_limit_bias",.3)
  body.set("joint_constraints/angular_limit_softness",.9)
  body.set("joint_constraints/angular_limit_relaxation",1.0)
  return
 var span := (18.0 if native_player else 25.0) if body.bone_name in ["spine","chest","spine1","head"] else 45.0 if native_player and ("thigh" in body.bone_name or "forearm" in body.bone_name) else 65.0
 # PhysicalBone3D dynamic joint properties accept degrees (unlike PhysicsServer3D).
 body.set("joint_constraints/swing_span",span)
 body.set("joint_constraints/twist_span",20.0)
 body.set("joint_constraints/bias",.3)
 body.set("joint_constraints/softness",.8)
 body.set("joint_constraints/relaxation",1.0)

func apply_impact() -> void:
 if bodies.is_empty() or pending_impulse.length_squared()==0: return
 var hit_body := bodies[0]
 if pending_point.is_finite():
  for body in bodies:
   if body.global_position.distance_squared_to(pending_point)<hit_body.global_position.distance_squared_to(pending_point): hit_body = body
  hit_body.apply_impulse(pending_impulse,pending_point-hit_body.global_position)
 else: hit_body.apply_central_impulse(pending_impulse)
 pending_impulse = Vector3.ZERO

func segment_inertia(body: PhysicalBone3D) -> float:
 var capsule: CapsuleShape3D = body.get_child(0).shape
 return maxf(.00001,body.mass*(capsule.height*capsule.height+3*capsule.radius*capsule.radius)/12.0 if native_player else body.mass*capsule.radius*capsule.radius*.5)
