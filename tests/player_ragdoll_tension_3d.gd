extends SceneTree
class Stand extends Node3D:
 var paused=false
 var ragdoll_settings=CoreRagdollSettings.new()
func _initialize(): run.call_deferred()
func frames(n):
 for i in n: await physics_frame
func deflection(tension,stiffness):
 var stage=Stand.new()
 root.add_child(stage)
 stage.ragdoll_settings.muscle_tension=tension
 stage.ragdoll_settings.muscle_stiffness=stiffness
 var model=preload("res://scripts/core/player_3d_model.gd").new()
 stage.add_child(model)
 model.animate("idle",0,1)
 await frames(3)
 var rag=model.death_ragdoll
 rag.rng.seed=42
 rag.start()
 for body in rag.bodies:
  body.angular_velocity=Vector3.ZERO
  PhysicsServer3D.body_set_param(body.get_rid(),PhysicsServer3D.BODY_PARAM_GRAVITY_SCALE,0)
 var joint=rag.joints[0]
 joint.b.angular_velocity=Vector3(0,0,1.5)
 await frames(12)
 var target=joint.a.global_basis.get_rotation_quaternion()*Quaternion(joint.rest)
 var angle=target.angle_to(joint.b.global_basis.get_rotation_quaternion())
 stage.queue_free()
 await process_frame
 return angle
func run():
 var free=await deflection(0,1000)
 var stiff=await deflection(1,5000)
 var failures=int(stiff>=free)
 print("PLAYER_RAGDOLL_TENSION failures=",failures," free=",free," stiff=",stiff)
 quit(failures)
