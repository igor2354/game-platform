extends Node
var actor: CharacterBody3D
var ragdoll: Node
var left=0.0
var saved_layer=0
var saved_mask=0
var standing_shape: CapsuleShape3D
static func start(body: CharacterBody3D,velocity: Vector3,duration: float):
 var rag=body.model.death_ragdoll if "model" in body else body.get_node("ZombieVisual").ragdoll
 if body.health<=0:
  if rag.active:
   for part in rag.bodies: part.linear_velocity+=velocity
  else: rag.start(velocity)
  return
 var recovery=body.get_node_or_null("BlastRecovery")
 if recovery:
  recovery.left=maxf(recovery.left,duration)
  for part in rag.bodies: part.linear_velocity+=velocity
  return
 recovery=load("res://scripts/core/blast_knockdown_3d.gd").new()
 recovery.name="BlastRecovery"
 recovery.actor=body
 recovery.ragdoll=rag
 recovery.left=duration
 if "model" in body:
  body.get_up_left=0.0
  # A physical fall interrupts traversal; recovery must not resume a stale
  # ladder/ledge/slide action from a different place in the world.
  body.contacts.reset()
  body.climbing=false
  body.traversal.clear()
  body.parkour.cancel(false)
  body.slide_left=0
  body.slide_speed=0
  body.ground_speed=0
  body.ground_acceleration=0
  body.buffer=0
  body.coyote=0
 recovery.saved_layer=body.collision_layer
 recovery.saved_mask=body.collision_mask
 body.add_child(recovery)
 body.collision_layer=0
 body.collision_mask=0
 rag.start(body.velocity+velocity)
func _physics_process(dt):
 if ragdoll.stage.paused or not ragdoll.settings.simulation_enabled or actor.get("test_frozen")==true: return
 if actor.health<=0 or not ragdoll.active:
  queue_free()
  return
 left-=dt
 if left>0: return
 var pelvis=ragdoll.bodies[0]
 if pelvis.linear_velocity.length()>1.0: return
 var exclude: Array[RID]=[actor.get_rid()]
 for part in ragdoll.bodies: exclude.append(part.get_rid())
 var point=pelvis.global_position
 var hit=actor.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(point+Vector3.UP*.2,point-Vector3.UP*1.1,1|8,exclude))
 if hit.is_empty() or hit.normal.y<.5: return
 var destination=hit.position+Vector3.UP*.015
 destination.z=0
 var shape=actor.shape if "shape" in actor else actor.collision_shape
 var query=PhysicsShapeQueryParameters3D.new()
 query.shape=shape.shape
 if "model" in actor:
  if standing_shape==null: standing_shape=CapsuleShape3D.new()
  standing_shape.radius=actor.radius
  standing_shape.height=actor.height
  query.shape=standing_shape
 var prone: bool = actor.has_method("crawling") and actor.crawling()
 var clearance: float = query.shape.radius if prone else query.shape.height*.5
 var orientation := Basis(Vector3.BACK,PI*.5) if prone else Basis.IDENTITY
 query.transform=Transform3D(orientation,destination+Vector3.UP*(clearance+.015))
 query.collision_mask=1|8
 query.exclude=exclude
 if not actor.get_world_3d().direct_space_state.intersect_shape(query,1).is_empty(): return
 if "model" in actor:
  var m=actor.model
  if ragdoll.physical_pose.size()==m.rig.get_bone_count():
   m.rendered_pose.assign(ragdoll.physical_pose)
   # The animation is local to the old actor root; recovery relocates that
   # root to the support. Compensate so blending starts at the fallen body.
   var root_index=m.rig.find_bone("root")
   var pose: Transform3D=m.rendered_pose[root_index]
   pose.origin+=m.rig.global_basis.inverse()*(actor.global_position-destination)
   m.rendered_pose[root_index]=pose
  m.transition_left=.18
  actor.get_up_left=actor.GET_UP_SECONDS
 elif actor.has_method("begin_get_up") and actor.has_node("ZombieVisual"):
  actor.get_node("ZombieVisual").capture_blast_recovery(destination)
 ragdoll.stop()
 actor.global_position=destination
 if "model" in actor: actor.posture(false)
 actor.velocity=Vector3.ZERO
 actor.collision_layer=saved_layer
 actor.collision_mask=saved_mask
 if actor.has_method("begin_get_up") and not "model" in actor:
  actor.begin_get_up()
 elif prone: actor.refresh()
 queue_free()
