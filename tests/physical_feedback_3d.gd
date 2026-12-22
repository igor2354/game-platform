extends SceneTree

var failures := 0

func _initialize():
 run.call_deferred()

func frames(n):
 for i in n: await physics_frame

func check(ok,label):
 print("PASS " if ok else "FAIL ",label)
 if not ok: failures+=1

func freedom(rag):
 return PhysicsServer3D.generic_6dof_joint_get_param(rag.joints[0].rid,0,PhysicsServer3D.G6DOF_JOINT_ANGULAR_UPPER_LIMIT)

func run():
 var stage=load("res://scenes/core/polygon_3d.tscn").instantiate()
 stage.load_user_settings=false
 stage.set_meta("ubertest_virtual_input",true)
 root.add_child(stage)
 var p=stage.player
 var z=stage.combat.enemies[0]
 z.tuning.combat_enabled=false
 await frames(20)
 for spec in [[0,.65],[1,.54],[2,.9]]:
  p.relocate(Vector3(-3,.015,0),false)
  var obstacle=stage.props_3d.spawn_prop(spec[0],Vector3(-2.2,spec[1]*.5+.01,0),Vector3(.58,spec[1],.58))
  await frames(34)
  stage.combat.cursor_screen=stage.camera.unproject_position(Vector3(0,1.3,0))
  Input.action_press("core_right")
  Input.action_press("core_jump")
  var vaulted=false
  var hopped=false
  for i in 55:
   await frames(1)
   vaulted= vaulted or p.visual_mode=="vault"
   hopped= hopped or p.parkour.free_hop
   if vaulted and not p.parkour.active: break
  Input.action_release("core_jump")
  Input.action_release("core_right")
  check(vaulted and p.position.x>-1.9,["prop vault",spec,p.position])
  check(hopped==(spec[1]<.74),["adaptive hop",spec,hopped])
  if spec[0]==1:
   p.relocate(Vector3(-4,.015,0),false)
   obstacle.kick_roll(p.tuning.kick_barrel_speed)
   await frames(42)
   check(obstacle.laid_down and obstacle.position.x> -1 and obstacle.fuse<0,["roll",obstacle.global_basis.y,obstacle.position])
  obstacle.queue_free()
  await frames(28)
 var gun=stage.combat.gun
 gun.equip("stg44")
 var recoil=gun.recoil
 recoil.firing=true
 recoil.aiming=true
 stage.combat.cursor_screen=Vector2(840,450)
 var before=stage.combat.cursor_screen
 recoil.point=Vector2(450,0)
 for n in 10:
  recoil._apply_shot_recoil()
  for i in 6: recoil._tick_recoil(1.0/60)
 check(recoil.recoil_climb>.035 and stage.combat.cursor_screen.y<before.y,["burst",recoil.recoil_climb,stage.combat.cursor_screen])
 z.tuning.second_wind_enabled=false
 z.set_physics_process(false)
 z.position=Vector3(2,12,0)
 z.show()
 await frames(4)
 gun.set_physics_process(false)
 for box in z.damage_system.live_hitboxes:
  if box.part!="head": continue
  var origin=box.area.global_position-Vector3.RIGHT*8
  for entry in preload("res://scripts/campaign/catalog.gd").WEAPONS:
   gun.equip(entry.id)
   gun.tuning.sound_enabled=false
   gun.tuning.recoil_enabled=false
   gun.tuning.hip_spread=6.0
   gun.tuning.hip_max_spread=8.0
   gun.tuning.magazine_enabled=false
   gun.tuning.spread_depth_ratio=2
   gun.aiming=false
   for focused in [false,true]:
    gun.tuning.focus_spread_3d=focused
    gun.rng.seed=1234
    var hits=0
    var peak=0.0
    for i in 64:
     gun.cooldown=0
     gun.fire(origin,Vector3.RIGHT)
     var axis=gun.projectiles.back().velocity.normalized()
     peak=maxf(peak,axis.angle_to(Vector3.RIGHT))
     var query=PhysicsRayQueryParameters3D.create(origin,origin+axis*9,CoreAnatomicalDamage3D.LIVE_HIT_LAYER)
     query.collide_with_areas=true
     if z.get_world_3d().direct_space_state.intersect_ray(query).get("collider")==box.area: hits+=1
     gun.projectiles.clear()
    check((peak>0 and peak<.011 and hits==64) if focused else hits<64,[entry.id,focused,peak,hits])
  gun.tuning.sound_enabled=true
  gun.cooldown=0
  gun.fire(origin,Vector3.RIGHT)
  gun.projectiles.back().damage=500
  for i in 80: gun._physics_process(.016)
  check(z.health<=0 and gun.audio.flesh_audio.stream!=null and not gun.audio.kill_audio.playing,"flesh without confirmation")
  break
 if z.health>0: z.take_projectile_hit(500,z.global_position,Vector3.LEFT)
 p.set_current_health(0)
 await frames(5)
 var enemy=z.get_node("ZombieVisual").ragdoll
 var hero=p.model.death_ragdoll
 check(hero.active and enemy.active and hero.settings==stage.ragdoll_settings and enemy.settings==hero.settings,"live F2 settings")
 var a=freedom(enemy)
 var b=freedom(hero)
 stage.ragdoll_settings.set_parameter("muscle_stiffness",5000)
 await frames(3)
 check(freedom(enemy)<a*.5 and freedom(hero)==b,["enemy only",a,freedom(enemy),b,freedom(hero)])
 stage.ragdoll_settings.set_parameter("player_stiffness",5000)
 await frames(3)
 check(freedom(hero)<b*.5,["hero",b,freedom(hero)])
 print("feedback failures=",failures)
 quit(int(failures>0))
