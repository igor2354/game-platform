extends "res://scripts/core/target_3d.gd"
var target: CharacterBody3D
var tuning: CoreZombieSettings
var memory := 0.0
var last_known := Vector3.ZERO
var last_heard := Vector3.ZERO
var seen_left := 0.0
var heard_left := 0.0
var contact_left := 0.0
var damage_left := 0.0
var search_left := 0.0
var shove_charge := 0.0
var shove_cooldown := 0.0
var attack_left := 0.0
var recovery := 0.0
var committed_direction := 1.0
var damage_system: Node
var wait_left := 0.0
var assigned_goal := Vector3.INF
const U := 100.97598
func _ready() -> void:
 is_zombie = true
 super._ready()
 body_visual.hide()
 label.font_size = 24

func apply_dash_stun() -> bool:
 if health<=0 or not tuning.stun_enabled or tuning.dash_stun_duration<=0: return false
 stun_left = maxf(stun_left,tuning.dash_stun_duration)
 attack_left = 0
 recovery = 0
 state = "stunned"
 return true

func sees_player(tracked := false) -> bool:
 if not tuning.vision_enabled or not is_instance_valid(target) or target.health<=0: return false
 var from := global_position+Vector3(tuning.vision_offset_x/U*facing,.47 if crawling() else 1.55,0)
 var to := target.global_position+Vector3(0,1.0,0)
 var delta := to-from
 var lighting: Node3D = get_parent().stage.indoor_light_3d
 var factors: Vector2 = lighting.vision_factors(from) if is_instance_valid(lighting) else Vector2.ONE
 var distance := maxf(tuning.detection_range,tuning.forget_range) if tracked else tuning.detection_range
 if delta.length()>distance/U*factors.x: return false
 if delta.normalized().dot(Vector3.RIGHT*facing)<cos(deg_to_rad(tuning.vision_angle*.5*factors.y)): return false
 var hit := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from,to,1|8,[get_rid()]))
 return hit.is_empty() or hit.collider==target
func hear(point: Vector3,loudness: float) -> void:
 if health<=0 or test_frozen or not tuning.hearing_enabled or not is_instance_valid(target) or target.health<=0 or not point.is_finite() or not is_finite(loudness) or loudness<=0 or get_parent().stage.paused: return
 var hit := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(position+Vector3.UP,point,1|8,[get_rid()]))
 var radius := tuning.hearing_range/U*loudness*(1.0 if hit.is_empty() else tuning.noise_occlusion_multiplier)
 if position.distance_to(point)<=radius:
  last_heard = point
  heard_left = tuning.noise_memory_time
  search_left = 0.0
  memory = maxf(memory,heard_left)
func take_projectile_hit(damage: float,point: Vector3,direction: Vector3,collider: Object = null) -> void:
 if health<=0 and (not is_instance_valid(damage_system) or not damage_system.tuning.corpse_hits_enabled): return
 var health_damage := damage
 if health>0 and is_instance_valid(damage_system) and damage_system.tuning.enabled:
  var part: String = damage_system.resolve_part(point,collider)
  if part.begins_with("upper_arm") or part.begins_with("forearm") or part.begins_with("hand") or part.begins_with("thigh") or part.begins_with("shin") or part.begins_with("foot"):
   health_damage *= damage_system.tuning.limb_health_multiplier
  elif part == "head": health_damage *= damage_system.tuning.head_health_multiplier
 if health>0: super.take_projectile_hit(health_damage,point,direction)
 if is_instance_valid(damage_system): damage_system.receive_hit(damage,point,direction,collider)
 if health>0 and tuning.damage_reaction_enabled and is_instance_valid(target):
  last_known = target.position
  damage_left = tuning.damage_memory_time
  memory = maxf(memory,damage_left)
func take_explosion_hit(damage: float, direction: Vector3, profile: CoreExplosionSettings, direct: bool) -> void:
 if health>0 and damage>0:
  super.take_projectile_hit(damage,global_position,direction)
 if direct and is_instance_valid(damage_system):
  damage_system.receive_blast(damage,direction,profile)

func within_melee(direction: float) -> bool:
 if not is_instance_valid(target) or target.health<=0:
  return false
 var delta := target.global_position-global_position
 var reach: float = (.88 if crawling() else 1.0)*tuning.attack_range/U+.3+target.radius
 if biting(): reach *= .82
 if delta.length()>reach or delta.x*direction<0:
  return false
 var height := .43 if crawling() else .92
 var from := global_position+Vector3.UP*height
 var to := target.global_position+Vector3.UP*minf(height,target.capsule.height*.7)
 var ray := PhysicsRayQueryParameters3D.create(from,to,1|8,[get_rid()])
 return get_world_3d().direct_space_state.intersect_ray(ray).is_empty()

func safe_ground(direction: float, dt: float) -> bool:
 if not is_on_floor() or is_zero_approx(direction):
  return true
 var lead := Vector3.RIGHT*direction*(.37+absf(velocity.x)*dt)
 var point := global_position+lead
 var query := PhysicsRayQueryParameters3D.create(point+Vector3.UP*.32,point+Vector3.DOWN*.48,1|8,[get_rid()])
 var hit := get_world_3d().direct_space_state.intersect_ray(query)
 var slope_threshold := cos(deg_to_rad(tuning.crawl_max_angle)) if crawling() else .62
 return not hit.is_empty() and hit.normal.y>=slope_threshold

func limb_missing(part: String,side: String) -> bool:
 return is_instance_valid(damage_system) and damage_system.detached.has(part+"_"+side)

func crawling() -> bool:
 return limb_missing("foot","L") or limb_missing("foot","R")

func biting() -> bool:
 return limb_missing("hand","L") and limb_missing("hand","R")

func refresh() -> void:
 super.refresh()
 if health>0 and crawling() and knockdown_left<=0 and is_instance_valid(collision_shape):
  collision_shape.rotation.z = PI*.5
  collision_shape.position.y = .30
 if is_instance_valid(label): label.position.y = .9 if crawling() else 2.1

func on_top_shove(dt: float) -> bool:
 if crawling() or biting() or not tuning.combat_enabled or not tuning.shove_enabled or shove_cooldown>0 or target.health<=0 or not is_on_floor() or not target.is_on_floor() or target.position.y-position.y<1.3 or target.position.y-position.y>2.0 or absf(target.position.x-position.x)>.39:
  shove_charge = 0
  return false
 shove_charge += dt
 state = "attack"
 if shove_charge < tuning.shove_delay:
  return true
 shove_charge = 0
 shove_cooldown = tuning.shove_cooldown
 var side := signf(target.position.x-position.x)
 if side == 0:
  side = facing
 target.take_damage(tuning.shove_damage)
 preload("res://scripts/core/blast_knockdown_3d.gd").start(target,Vector3(side*tuning.shove_speed,tuning.shove_lift,0)/U,.45)
 return true

func _physics_process(dt: float) -> void:
 var manager: CoreBulletTime3D = get_parent().stage.bullet_time
 motion_time_factor = manager.actor_factor(false) if is_instance_valid(manager) else 1.0
 dt *= motion_time_factor
 if is_instance_valid(damage_system): damage_system.tick(dt)
 if test_frozen or not is_instance_valid(target) or get_parent().stage.paused: return
 if health<=0:
  state = "dead"
  return
 if has_node("BlastRecovery") or tick_disability(dt):
  attack_left = 0
  state = "knocked_down" if has_node("BlastRecovery") or knockdown_left>0 else "stunned"
  return
 velocity.y = maxf(-30,velocity.y-18*dt)
 velocity.x = 0
 recovery = maxf(0,recovery-dt)
 shove_cooldown = maxf(0,shove_cooldown-dt)
 seen_left = maxf(0,minf(seen_left,tuning.lose_sight_delay)-dt) if tuning.vision_enabled else 0
 heard_left = maxf(0,minf(heard_left,tuning.noise_memory_time)-dt) if tuning.hearing_enabled else 0
 contact_left = maxf(0,contact_left-dt) if tuning.combat_enabled else 0
 damage_left = maxf(0,minf(damage_left,tuning.damage_memory_time)-dt) if tuning.damage_reaction_enabled else 0
 var direction := signf(target.global_position.x-global_position.x)
 var visible_target := sees_player(seen_left>0)
 if visible_target:
  seen_left = tuning.lose_sight_delay
  last_known = target.global_position
 var close_contact := tuning.combat_enabled and (heard_left>0 or contact_left>0) and within_melee(direction)
 if close_contact:
  contact_left = tuning.lose_sight_delay
  last_known = target.global_position
 memory = maxf(maxf(seen_left,heard_left),maxf(contact_left,damage_left))
 if attack_left>0 and tuning.combat_enabled:
  attack_left = maxf(0,attack_left-dt)
  state = "attack"
  if attack_left<=0:
   recovery = tuning.attack_recovery
   if within_melee(committed_direction):
    var strength := .5 if biting() else (.72 if limb_missing("hand","L") or limb_missing("hand","R") else 1.0)
    get_parent().stage.bullet_time_actions.resolve_strike(self,tuning.attack_damage*strength)
 elif recovery>0:
  state = "recovery"
 else:
  attack_left = 0
  if not on_top_shove(dt):
   move_awareness(dt,visible_target,close_contact,direction)
 if crawling(): try_crawl_step(dt)
 advance_motion()
 position.z = 0
 label.text = "%s · %d HP" % [state,health]

func move_awareness(dt: float, visible_target: bool, close_contact: bool, direction: float) -> void:
 var desired := home
 var speed := tuning.patrol_speed
 if target.health>0 and (seen_left>0 or contact_left>0 or damage_left>0):
  state = "chase"
  desired = last_known
  speed = tuning.chase_speed*(tuning.damage_chase_multiplier if damage_left>0 and not visible_target else 1.0)
  if tuning.combat_enabled and (visible_target or close_contact or damage_left>0) and within_melee(direction):
   facing = direction if direction!=0 else facing
   committed_direction = facing
   attack_left = tuning.attack_windup
   state = "attack"
   return
 elif target.health>0 and heard_left>0:
  state = "investigate"
  desired = last_heard
  if absf(desired.x-position.x)<.09:
   search_left -= dt
   if search_left<=0:
    facing = -facing
    search_left = .3
   return
 elif assigned_goal.is_finite():
  state = "advance"
  desired = assigned_goal
  speed = tuning.chase_speed
 elif absf(home.x-position.x)>.1 and state not in ["patrol","wait"]:
  state = "return"
 elif state=="return" or wait_left>0:
  if state=="return": wait_left = .7
  state = "wait"
  wait_left = maxf(0,wait_left-dt)
  return
 else:
  state = "patrol"
  desired = home+Vector3.RIGHT*facing*tuning.patrol_radius/U
 if not tuning.movement_enabled:
  state = "wait"
  return
 var offset := desired.x-position.x
 if crawling() and not tuning.crawl_enabled: return
 if state=="patrol" and (absf(offset)<.08 or is_on_wall() or not safe_ground(facing,dt)):
  facing = -facing
  offset = facing
 if absf(offset)<.04:
  return
 facing = signf(offset)
 if not safe_ground(facing,dt):
  return
 var factor: float = damage_system.movement_factor if is_instance_valid(damage_system) else 1.0
 if crawling():
  var normal := get_floor_normal() if is_on_floor() else Vector3.UP
  var angle := rad_to_deg(normal.angle_to(Vector3.UP))
  speed = tuning.crawl_speed*tuning.crawl_slope_multiplier(angle,normal.x*facing<0)
  factor = .66 if biting() else 1.0
 velocity.x = facing*speed*factor/U

func try_crawl_step(dt: float) -> void:
 if not is_on_floor() or not is_on_wall() or biting() or tuning.crawl_step_height<=0 or absf(velocity.x)<.01: return
 var lift := Vector3.UP*(tuning.crawl_step_height/U+.002)
 var stride := Vector3.RIGHT*signf(velocity.x)*maxf(.035,absf(velocity.x)*dt)
 if test_move(global_transform,lift): return
 var raised := global_transform.translated(lift)
 if test_move(raised,stride): return
 if not test_move(raised.translated(stride),-lift*1.4): return
 global_position += lift
 velocity.y = 0.0

func reset() -> void:
 super.reset()
 if is_instance_valid(damage_system): damage_system.reset()
 velocity = Vector3.ZERO
 attack_left = 0
 recovery = 0
 memory = 0
 seen_left = 0
 heard_left = 0
 contact_left = 0
 damage_left = 0
 shove_charge = 0
 shove_cooldown = 0
 search_left = 0
 wait_left = 0
 state = "patrol"
 refresh()





func take_slide_hit(damage: float,direction: Vector3,origin: Vector3) -> bool:
 var killed := super.take_slide_hit(damage,direction,origin)
 if not killed and damage>0 and tuning.damage_reaction_enabled:
  last_known = origin
  damage_left = tuning.damage_memory_time
  memory = maxf(memory,damage_left)
 return killed
