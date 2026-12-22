extends SceneTree
var failures=0
func _initialize(): run.call_deferred()
func frames(n):
 for i in n: await physics_frame
func bone_position(rag,name):
 for part in rag.bodies:
  if part.bone_name==name: return (part.global_transform*part.body_offset.affine_inverse()).origin
 return Vector3.INF
func run():
 var stage=load("res://scenes/core/polygon_3d.tscn").instantiate()
 stage.load_user_settings=false
 root.add_child(stage)
 await frames(8)
 for enemy in stage.combat.enemies: enemy.set_test_frozen(true)
 var p=stage.player
 var rag=p.model.death_ragdoll
 # Every physical segment must belong to one tree. Genesis pelvis/spine1
 # are siblings; a pelvis root silently left the upper body disconnected.
 if rag.joints.size()!=rag.bodies.size()-1: failures+=1
 var max_stretch=0.0
 var worst_limit=0.0
 var worst_name=""
 var settled_limit=0.0
 for seed_value in [17,29,43,71,101,137,-71,-101,-137]:
  stage.ragdoll_settings.player_tension=0.0 if seed_value==-71 else 1.0
  stage.ragdoll_settings.player_stiffness=5000.0 if seed_value==-101 else 1000.0
  stage.ragdoll_settings.player_damping=0.0 if seed_value==-137 else 5.0
  p.reset()
  p.position=Vector3(3,.02,0)
  await frames(3)
  var lengths={}
  for prefix in ["r_","l_"]:
   for pair in [["upperarm","forearm"],["thigh","shin"],["shin","foot"]]:
    var a=prefix+pair[0]
    var b=prefix+pair[1]
    lengths[a]={"end":b,"length":p.model._joint(a).distance_to(p.model._joint(b))*p.model.rig.global_basis.get_scale().x}
  rag.rng.seed=absi(seed_value)
  p.take_damage(1000)
  for tick in 240:
   await frames(1)
   for name in lengths:
    var entry=lengths[name]
    var delta=absf(bone_position(rag,name).distance_to(bone_position(rag,entry.end))-entry.length)
    if delta>max_stretch:
     max_stretch=delta
     if delta>.07: print("STRETCH ",name," tick ",tick," error ",delta," expected ",entry.length," actual ",bone_position(rag,name).distance_to(bone_position(rag,entry.end)))
   if tick>20:
    for joint in rag.joints:
     var relative=(joint.a.global_basis*joint.frame_a.basis).inverse()*(joint.b.global_basis*joint.frame_b.basis)
     var angles=relative.inverse().get_euler(EULER_ORDER_XYZ)
     for axis in 3:
      var lower=PhysicsServer3D.generic_6dof_joint_get_param(joint.rid,axis,PhysicsServer3D.G6DOF_JOINT_ANGULAR_LOWER_LIMIT)
      var upper=PhysicsServer3D.generic_6dof_joint_get_param(joint.rid,axis,PhysicsServer3D.G6DOF_JOINT_ANGULAR_UPPER_LIMIT)
      var excess=absf(angles[axis]-clampf(angles[axis],lower,upper))
      if tick>120: settled_limit=maxf(settled_limit,excess)
      if excess>worst_limit:
       worst_limit=excess
       worst_name=joint.b.bone_name
  for part in rag.bodies:
   if not part.global_transform.is_finite(): failures+=1
   var world_bone=part.global_transform*part.body_offset.affine_inverse()
   if world_bone.basis.get_scale().distance_to(p.model.rig.global_basis.get_scale())>.001: failures+=1
 if max_stretch>.07: failures+=1
 if settled_limit>deg_to_rad(8): failures+=1
 print("PLAYER_ANATOMY failures=",failures," max_joint_length_error_m=",max_stretch," max_limit_overshoot_degrees=",rad_to_deg(worst_limit)," part=",worst_name," settled_limit_degrees=",rad_to_deg(settled_limit))
 stage.queue_free()
 await process_frame
 quit(int(failures>0))
