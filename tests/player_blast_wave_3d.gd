extends SceneTree
const BLAST=preload("res://scripts/core/explosion_3d.gd")
var checks=0
var failures=0
func _initialize(): run.call_deferred()
func frames(n):
 for i in n: await physics_frame
func check(ok,label):
 checks+=1
 if not ok:
  failures+=1
  push_error("FAIL "+label)
 else: print("PASS ",label)
func ready_player(stage):
 stage.player.reset()
 stage.player.invulnerable=false
 stage.player.position=Vector3(-3,.02,0)
 await frames(5)
func run():
 var stage=load("res://scenes/core/polygon_3d.tscn").instantiate()
 stage.load_user_settings=false
 root.add_child(stage)
 await frames(8)
 for enemy in stage.combat.enemies: enemy.set_test_frozen(true)
 var p=stage.player
 var rag=p.model.death_ragdoll
 var profile=stage.ragdoll_settings.snapshot()
 profile.explosion_visuals_enabled=false
 profile.explosion_audio_enabled=false
 profile.explosion_camera_enabled=false
 profile.explosion_radius=100
 profile.explosion_full_damage_radius=20
 profile.explosion_damage=80
 profile.explosion_shockwave_radius=420
 profile.explosion_shockwave_damage=25
 profile.explosion_ragdoll_min_distance=0
 profile.explosion_ragdoll_duration=.3
 var damages=[]
 var speeds=[]
 for distance in [.5,1.5,3.5]:
  await ready_player(stage)
  var point=p.global_position+Vector3(-distance,.8,0)
  var blast=BLAST.spawn(stage,point,profile)
  damages.append(p.maximum_health()-p.health)
  speeds.append(rag.bodies[0].linear_velocity.length())
  check(p.health>0 and p.health<p.maximum_health(),"survives with damage at %.1f m"%distance)
  check(rag.active and p.has_node("BlastRecovery"),"wave starts physical fall at %.1f m"%distance)
  check(rag.bodies[0].linear_velocity.x>0,"push away from epicenter at %.1f m"%distance)
  check(blast.affected.has(p.get_instance_id()),"player registered once")
  await frames(60)
  for body in rag.bodies: check(body.global_transform.is_finite(),"finite "+body.bone_name)
 check(damages[0]>damages[1] and damages[1]>damages[2],"damage decreases with distance")
 check(speeds[0]>speeds[1] and speeds[1]>speeds[2],"physical push decreases with distance")
 await ready_player(stage)
 p.health=3
 BLAST.spawn(stage,p.position+Vector3(-2,.8,0),profile)
 check(is_equal_approx(p.health,1),"outer wave preserves last HP")
 await ready_player(stage)
 var lethal=profile.snapshot()
 lethal.explosion_damage=500
 BLAST.spawn(stage,p.position+Vector3(-.1,.8,0),lethal)
 check(p.health==0 and rag.active,"strong primary blast can kill")
 await ready_player(stage)
 var weak=profile.snapshot()
 weak.explosion_damage=10
 weak.explosion_shockwave_damage=0
 BLAST.spawn(stage,p.position+Vector3(-.1,.8,0),weak)
 check(p.health>0 and p.health<p.maximum_health() and rag.active,"weak profile damages and knocks down at same point")
 await ready_player(stage)
 p.health=3
 profile.explosion_player_damage_enabled=false
 BLAST.spawn(stage,p.position+Vector3(-.5,.8,0),profile)
 check(p.health==3 and rag.active,"damage switch preserves physical wave")
 await frames(8)
 stage.paused=true
 await frames(3)
 var held=rag.bodies[0].global_position
 var timer=p.get_node("BlastRecovery").left
 await frames(20)
 check(held.distance_to(rag.bodies[0].global_position)<.001,"pause freezes physical fall")
 check(is_equal_approx(timer,p.get_node("BlastRecovery").left),"pause freezes recovery")
 stage.paused=false
 # Move the actor root away without moving its already top-level bones.
 # The next blast must push the fallen body away from the actual epicenter.
 p.position.x=-10
 var current=rag.bodies[0].global_position
 stage.camera_settings.follow_speed=0
 stage.update_camera(1.0/60)
 var physical_camera_x=stage.camera.position.x
 stage.camera_settings.camera_follow_ragdoll=false
 stage.update_camera(1.0/60)
 check(absf((physical_camera_x-stage.camera.position.x)-(current.x-p.position.x))<.05,"surviving ragdoll camera follows physical model")
 stage.camera_settings.camera_follow_ragdoll=true
 var previous=rag.bodies[0].linear_velocity
 BLAST.spawn(stage,current+Vector3(-.4,0,0),profile)
 check(rag.bodies[0].linear_velocity.x>previous.x,"repeat blast follows physical body, not stale actor root")
 check(p.get_node("BlastRecovery").left>=profile.explosion_ragdoll_duration,"repeat blast postpones recovery")
 await frames(900)
 print("RECOVERY ",rag.bodies[0].global_position," speed ",rag.bodies[0].linear_velocity," active ",rag.active)
 check(p.health>0 and not rag.active and not p.has_node("BlastRecovery"),"survivor settles and recovers")
 await ready_player(stage)
 profile.explosion_player_damage_enabled=true
 var wall=StaticBody3D.new()
 var collider=CollisionShape3D.new()
 var box=BoxShape3D.new()
 box.size=Vector3(.2,3,3)
 collider.shape=box
 wall.add_child(collider)
 stage.add_child(wall)
 wall.position=p.position+Vector3(-1,1,0)
 await frames(2)
 BLAST.spawn(stage,p.position+Vector3(-2,.8,0),profile)
 check(p.health==p.maximum_health() and not rag.active,"cover blocks damage and knockdown")
 wall.queue_free()
 await frames(2)
 profile.explosion_ragdoll_enabled=false
 BLAST.spawn(stage,p.position+Vector3(-2,.8,0),profile)
 check(p.health<p.maximum_health() and not rag.active and p.velocity.x>0,"ragdoll switch preserves damage and push")
 await ready_player(stage)
 profile.explosion_ragdoll_enabled=true
 profile.explosion_player_damage_enabled=false
 profile.explosion_ragdoll_duration=3.0
 p.climbing=true
 p.traversal.append(p.position+Vector3.UP)
 p.slide_left=.5
 p.posture(true)
 check(p.capsule.height<p.height,"starts knockdown from a short capsule")
 BLAST.spawn(stage,p.position+Vector3(-.5,.8,0),profile)
 check(rag.active and not p.climbing and p.traversal.is_empty() and p.slide_left==0,"knockdown interrupts old traversal and slide")
 await frames(60)
 var ceiling=StaticBody3D.new()
 var ceiling_shape=CollisionShape3D.new()
 var ceiling_box=BoxShape3D.new()
 ceiling_box.size=Vector3(6,.1,4)
 ceiling_shape.shape=ceiling_box
 ceiling.add_child(ceiling_shape)
 stage.add_child(ceiling)
 ceiling.position=Vector3(rag.bodies[0].global_position.x,1.15,0)
 await frames(180)
 check(rag.active and p.has_node("BlastRecovery"),"low ceiling blocks standing even after a short-capsule fall")
 ceiling.queue_free()
 await frames(900)
 check(not rag.active and not p.crouching and is_equal_approx(p.capsule.height,p.height),"recovers into clear standing capsule")
 await ready_player(stage)
 var carry=profile.snapshot()
 carry.explosion_character_push=0
 carry.explosion_shockwave_push=0
 carry.explosion_ragdoll_lift=0
 var inherited=Vector3(-2,.3,0)
 p.velocity=inherited
 BLAST.spawn(stage,p.position+Vector3(-.5,.8,0),carry)
 check(rag.bodies[0].linear_velocity.distance_to(inherited)<.001,"live knockdown preserves preexisting velocity")
 await ready_player(stage)
 profile.explosion_player_damage_enabled=true
 # The dead body must also receive the next impulse from its real position.
 p.take_damage(1000)
 await frames(15)
 p.position.x=-10
 current=rag.bodies[0].global_position
 previous=rag.bodies[0].linear_velocity
 BLAST.spawn(stage,current+Vector3(-.4,0,0),profile)
 check(p.health==0 and rag.bodies[0].linear_velocity.x>previous.x,"corpse push uses real body position without resurrection")
 print("PLAYER_BLAST_WAVE checks=",checks," failures=",failures," damage=",damages," speed=",speeds)
 stage.queue_free()
 await process_frame
 quit(int(failures>0))
