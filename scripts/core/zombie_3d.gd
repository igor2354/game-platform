extends "res://scripts/core/target_3d.gd"
var target: CharacterBody3D
var tuning: CoreZombieSettings
enum Kind { STANDARD, WALKER, FRAIL, FRESH }
const LABELS := ["Зомби","Ходок","Дряхлый","Хмырь"]
const SPAWN_ORDER := [Kind.FRAIL,Kind.WALKER,Kind.FRESH]
var military := false
var zone := "neutral"
var spawn_kind := Kind.STANDARD
var kind := Kind.STANDARD

func apply_class() -> void:
 kind = spawn_kind if tuning.classes_enabled else Kind.STANDARD
 match kind:
  Kind.WALKER: max_health = tuning.walker_hp
  Kind.FRAIL: max_health = tuning.frail_hp
  Kind.FRESH: max_health = tuning.fresh_hp
  _: max_health = 100.0
 health = max_health

func gait_speed() -> float:
 match kind:
  Kind.WALKER: return tuning.walker_speed
  Kind.FRAIL: return tuning.frail_speed
  Kind.FRESH: return tuning.fresh_speed
 return 1.0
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
var slow_left := 0.0
var pre_hit_speed := 0.0
var revival_used := false
var revival_pending := false
var leg_disabled := false
var twitch_left := 0.0
var survival_rng := RandomNumberGenerator.new()
var voice := AudioStreamPlayer3D.new()
var steps := AudioStreamPlayer3D.new()
var contact_audio := AudioStreamPlayer3D.new()
var audio_rng := RandomNumberGenerator.new()
var voice_left := 0.0
var sound_state := ""
var step_travel := 0.0
var step_origin := Vector3.ZERO
var step_count := 0
var voice_gain := 0.0
var step_gain := 0.0
const STEPS := [preload("res://resources/audio/zombie/step_a.wav"),preload("res://resources/audio/zombie/step_b.wav")]
const DRAG := preload("res://resources/audio/zombie/drag.wav")
var hurt_cooldown := 0.0
const VOICES := {
 "idle":preload("res://resources/audio/zombie/idle.wav"),
 "patrol":preload("res://resources/audio/zombie/patrol.wav"),
 "pursuit":preload("res://resources/audio/zombie/pursuit.wav"),
 "attack":preload("res://resources/audio/zombie/attack.wav"),
 "hurt":preload("res://resources/audio/zombie/hurt.wav"),
 "impact":preload("res://resources/audio/zombie/impact.wav"),
 "growl":preload("res://resources/audio/zombie/growl.wav"),
 "fall":preload("res://resources/audio/zombie/fall.wav")
}
var wait_left := 0.0
var assigned_goal := Vector3.INF
var obstacle: PhysicsBody3D
var ledge_edge := 0.0
var climbed_surface: StaticBody3D
var pulling := false
var obstacle_top := 0.0
var obstacle_side := 1.0
const PROP = preload("res://scripts/core/world_prop_3d.gd")
const MAX_CRAWL_OBSTACLE := .95
const U := 100.97598
func _ready() -> void:
 is_zombie = true
 var chance := tuning.military_skin if zone=="army" else 100.0-tuning.civil_skin if zone=="rural" else tuning.neutral_skin
 military = randf()*100 < chance
 # Use the same deterministic rotation for encounters, waves and the range.
 if spawn_kind==Kind.STANDARD:
  spawn_kind = SPAWN_ORDER[get_parent().enemies.size() % SPAWN_ORDER.size()]
 apply_class()
 super._ready()
 for source in [voice,steps,contact_audio]:
  source.attenuation_model = AudioStreamPlayer3D.ATTENUATION_DISABLED
  source.attenuation_filter_db = 0
  source.panning_strength = 1.35
  add_child(source)
  source.top_level = true
 step_origin = global_position
 voice_left = audio_rng.randf_range(1,5)
 collision_mask = 1|2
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
func position_sound(source: AudioStreamPlayer3D,gain: float) -> void:
 # The listener is the side-view camera. Translate the player-relative
 # offset into its local frame so zoom and camera lead never swap sides.
 var camera := get_viewport().get_camera_3d()
 if not is_instance_valid(camera): return
 var offset := global_position-target.global_position
 source.global_position = camera.global_transform*Vector3(offset.x,offset.y,-2.5)
 source.volume_db = gain-1.6*offset.length()

func _exit_tree() -> void:
 for source in [voice,steps,contact_audio]: source.stop()

func play_voice(cue: String) -> void:
 if not tuning.zombie_voice_enabled or not is_instance_valid(target): return
 var gun = get_parent().gun
 if not gun.tuning.sound_enabled or get_parent().stage.paused: return
 var distance := global_position.distance_to(target.global_position)
 if distance>14: return
 if cue in ["idle","patrol","pursuit","growl"] and (voice.playing or hurt_cooldown>0): return
 voice.bus = "Voices"
 voice.stream = VOICES[cue]
 voice_gain = tuning.zombie_voice_db + {"idle":-8,"patrol":-4,"attack":2}.get(cue,0)
 position_sound(voice,voice_gain)
 voice.pitch_scale = gun.audio.time_pitch()*audio_rng.randf_range(.91,1.04)*(.80 if cue=="attack" else 1.0)
 voice.play()

func update_sounds(dt: float) -> void:
 if not is_instance_valid(target): return
 var paused: bool = get_parent().stage.paused or test_frozen
 var audible := global_position.distance_squared_to(target.global_position)<=196.0
 var gun = get_parent().gun
 if not audible or not tuning.zombie_voice_enabled or not gun.tuning.sound_enabled: voice.stop()
 if not audible or not tuning.zombie_steps_enabled: steps.stop()
 if not audible or not tuning.zombie_steps_enabled: contact_audio.stop()
 if contact_audio.playing or contact_audio.stream_paused:
  contact_audio.stream_paused = paused
  position_sound(contact_audio,step_gain-12)
 if voice.playing or voice.stream_paused:
  voice.stream_paused = paused
  position_sound(voice,voice_gain)
 if steps.playing or steps.stream_paused:
  steps.stream_paused = paused
  position_sound(steps,step_gain)
 if paused: return
 var distance := absf(global_position.x-step_origin.x)
 step_origin = global_position
 if not audible or health<=0 or is_prone() or has_node("BlastRecovery") or stun_left>0 or stagger_left>0:
  step_travel = 0
  sound_state = ""
  return
 var moving := distance>.0001 and distance<.4
 var cue := "attack" if state=="attack" else "pursuit" if state in ["chase","advance","recovery"] else "patrol" if moving else "idle"
 voice_left -= dt
 if cue!=sound_state:
  if cue=="attack" or cue=="pursuit" and sound_state!="attack":
   voice_left = 0
   if voice.stream in [VOICES.idle,VOICES.patrol]: voice.stop()
  elif cue=="patrol": voice_left = minf(voice_left,tuning.patrol_interval)
 if voice_left<=0 and (cue!="attack" or sound_state!="attack"):
  play_voice("growl" if cue=="pursuit" and sound_state not in ["attack","pursuit"] else cue)
  var interval: float = tuning.idle_interval if cue=="idle" else tuning.patrol_interval if cue=="patrol" else tuning.chase_interval
  voice_left = interval*audio_rng.randf_range(.76,1.24)
 sound_state = cue
 if not moving or not is_on_floor() or not tuning.zombie_steps_enabled:
  step_travel = 0
  return
 var crawl := crawling()
 var stride: float = .46 if crawl else $ZombieVisual.stride_length()*.5
 step_travel += distance
 if step_travel<stride: return
 step_travel = fmod(step_travel,stride)
 steps.stream = DRAG if crawl or (kind==Kind.FRAIL and step_count%2==1) else STEPS[step_count%2]
 step_gain = tuning.zombie_steps_db - 3 + (2 if cue=="pursuit" else -2)+audio_rng.randf_range(-2,1)
 var stage = get_parent().stage
 var acoustics = stage.get_node_or_null("SofiaAudio")
 if is_instance_valid(acoustics):
  var ray := PhysicsRayQueryParameters3D.create(global_position+Vector3.UP*.18,global_position-Vector3.UP*.25,1|8)
  var material: String = acoustics.surface_at(stage,get_world_3d().direct_space_state.intersect_ray(ray))
  contact_audio.stream = acoustics.textures[material][audio_rng.randi_range(0,2)]
  steps.bus = "Effects"
  contact_audio.bus = "Effects"
  contact_audio.pitch_scale = gun.audio.time_pitch()*audio_rng.randf_range(.95,1.02)
  position_sound(contact_audio,step_gain-12)
  contact_audio.play()
 position_sound(steps,step_gain)
 steps.pitch_scale = gun.audio.time_pitch()*audio_rng.randf_range(.96,1.02)
 steps.play()
 step_count += 1

func resolve_collapse(part: String,direction: Vector3) -> void:
 revival_pending = false
 play_voice("fall")
 if revival_used or not tuning.second_wind_enabled or damage_system.detached.has("head"): return
 if survival_rng.randf()>=(tuning.head_return*.01 if part=="head" else tuning.second_wind_chance): return
 # Keep the encounter live until the actor is finished off or gets back up.
 revival_pending = true
 revival_used = true
 health = 1.0
 attack_left = 0.0
 recovery = 0.0
 knock_down(tuning.second_wind_delay,Vector3.ZERO)
 # Use the same physical bodies and point impulse as an irreversible death.
 preload("res://scripts/core/blast_knockdown_3d.gd").start(self,Vector3.ZERO,tuning.second_wind_delay,death_impulse,death_point)
 damage_system.update_live_hitboxes()
 if survival_rng.randf()<tuning.twitch_chance:
  twitch_left = tuning.second_wind_delay*survival_rng.randf_range(.45,.82)
 label.text = ""

func begin_get_up() -> void:
 twitch_left = 0.0
 if revival_pending and health>0:
  health = maxf(1,maximum_health()*tuning.second_wind_health)
  revival_pending = false
 super.begin_get_up()
 var actions = get_parent().stage.bullet_time_actions
 if actions.grabbing and actions.attacker==self: get_up_left = .15

var hit_drift := 0.0

func take_projectile_hit(damage: float,point: Vector3,direction: Vector3,collider: Object = null,tissue:=1.0) -> void:
 if health<=0 and (not is_instance_valid(damage_system) or not damage_system.tuning.corpse_hits_enabled): return
 var health_damage := damage
 var living := health>0
 var part := "torso"
 if is_instance_valid(damage_system): part = damage_system.resolve_part(point,collider)
 if health>0 and is_instance_valid(damage_system) and damage_system.tuning.enabled:
  if part.begins_with("upper_arm") or part.begins_with("forearm") or part.begins_with("hand") or part.begins_with("thigh") or part.begins_with("shin") or part.begins_with("foot"):
   health_damage *= damage_system.tuning.limb_health_multiplier
  elif part == "head": health_damage *= damage_system.tuning.head_health_multiplier
 if health>0 and damage>0 and part in ["head","torso","chest","spine","pelvis"]:
  if survival_rng.randf()*100 < (tuning.head_crit if part=="head" else tuning.body_crit):
   health_damage = maxf(health_damage,health)
 if health>0: super.take_projectile_hit(health_damage,point,direction)
 var rag = $ZombieVisual.ragdoll
 if rag.active and rag.impulse_delay<=0:
  rag.pending_point = point
  rag.pending_impulse = projectile_push(damage,direction)
  rag.apply_impact()
 elif health>0 and not is_prone():
  hit_drift = clampf(hit_drift+death_impulse.x*.055,-1.15,1.15)
 if health>0 and damage>0 and tuning.hit_pose_enabled and not is_prone():
  $ZombieVisual.react_to_hit(part,direction,damage)
 if is_instance_valid(damage_system): damage_system.receive_hit(damage,point,direction,collider,tissue)
 if living and damage>0:
  if health<=0:
   resolve_collapse(part,direction)
  else:
   if tuning.impact_slow_enabled:
    if slow_left<=0: pre_hit_speed = absf(velocity.x)
    slow_left = tuning.impact_slow_time
   play_voice("hurt" if hurt_cooldown<=0 else "impact")
   hurt_cooldown = .55
 if health>0 and tuning.damage_reaction_enabled and is_instance_valid(target):
  last_known = target.position
  damage_left = tuning.damage_memory_time
  memory = maxf(memory,damage_left)
func take_explosion_hit(damage: float, direction: Vector3, profile: CoreExplosionSettings, direct: bool) -> void:
 var living := health>0
 if health>0 and damage>0:
  super.take_projectile_hit(damage,global_position,direction)
  death_impulse = direction.normalized()*1.5
 if direct and is_instance_valid(damage_system):
  damage_system.receive_blast(damage,direction,profile)
 if living and health<=0: resolve_collapse("torso",direction)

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
 var space := get_world_3d().direct_space_state
 if not space.intersect_ray(ray).is_empty(): return false
 # A crate at waist height still separates the actors below the strike ray.
 return space.intersect_ray(PhysicsRayQueryParameters3D.create(
  global_position+Vector3.UP*.28,target.global_position+Vector3.UP*.28,8,[get_rid()])).is_empty()

func safe_ground(direction: float, dt: float) -> bool:
 if not is_on_floor() or is_zero_approx(direction):
  return true
 var lead := Vector3.RIGHT*direction*(.37+absf(velocity.x)*dt)
 var point := global_position+lead
 var drop := .48
 if is_instance_valid(climbed_surface) and tuning.ledge_climb_enabled and not crawling() and state in ["chase","advance","investigate"]:
  var floor_hit := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(global_position+Vector3.UP*.10,global_position-Vector3.UP*.12,1))
  if floor_hit.get("collider")==climbed_surface or (floor_hit.is_empty() and absf(global_position.y-obstacle_top)<.32):
   drop = tuning.ledge_height+.03
  else:
   climbed_surface = null
 var query := PhysicsRayQueryParameters3D.create(point+Vector3.UP*.32,point+Vector3.DOWN*drop,1|8,[get_rid()])
 var hit := get_world_3d().direct_space_state.intersect_ray(query)
 var slope_threshold := cos(deg_to_rad(tuning.crawl_max_angle)) if crawling() else .62
 return not hit.is_empty() and hit.normal.y>=slope_threshold

func limb_missing(part: String,side: String) -> bool:
 return is_instance_valid(damage_system) and damage_system.detached.has(part+"_"+side)

func crawling() -> bool:
 return leg_disabled or limb_missing("foot","L") or limb_missing("foot","R")

func biting() -> bool:
 return limb_missing("hand","L") and limb_missing("hand","R")

func refresh() -> void:
 super.refresh()
 var capsule := collision_shape.shape as CapsuleShape3D
 capsule.height = .84 if crossing_obstacle() else 1.8
 if crossing_obstacle(): collision_shape.position.y = .42
 if health>0 and crawling() and not crossing_obstacle() and not is_prone() and is_instance_valid(collision_shape):
  collision_shape.rotation.z = PI*.5
  collision_shape.position.y = .30
 if is_instance_valid(label): label.position.y = .9 if crawling() else 2.1
 if has_node("BlastRecovery") and not $BlastRecovery.is_queued_for_deletion(): collision_layer = 0

func crossing_obstacle() -> bool:
 return is_instance_valid(obstacle)

func finish_obstacle() -> void:
 obstacle = null
 refresh()

var balance_time := 0.0
var balance_push := 0.0
var balance_angle := 0.0
var balance_spin := 0.0
var arm_lag := 0.0

func balance_tick(dt:float) -> void:
 if balance_time<=0: return
 if stagger_left<=0 or is_prone() or health<=0:
  balance_time = 0
  balance_angle = 0
  balance_spin = 0
  arm_lag = 0
  return
 var progress := 1.0-stagger_left/balance_time
 knockback.x = balance_push*(1.0-smoothstep(.03,.94,progress))
 # Damped trunk with a delayed arm response. A wall brakes the steps.
 if is_on_wall() and get_wall_normal().x*balance_push<0:
  balance_spin -= balance_push*facing
  balance_push = 0
 for i in ceili(dt*120):
  var h := dt/ceili(dt*120)
  balance_spin -= (86*balance_angle+9*balance_spin)*h
  balance_angle = clampf(balance_angle+balance_spin*h,-.49,.49)
  arm_lag = lerpf(arm_lag,balance_angle,1-exp(-11*h))

func receive_leg_impact(point:Vector3,direction:Vector3,force:float,forced:bool) -> void:
 if health<=0 or has_node("BlastRecovery"): return
 var support := clampf(absf(velocity.x)*.12+absf(balance_angle),0,.55)
 var chance:float = damage_system.tuning.balance_chance*.01
 if chance<1: chance*=1.0-support
 var fall := forced or survival_rng.randf()>=chance
 var speed := clampf(force*.018,.55,2.1)*survival_rng.randf_range(.8,1.22)
 var push := Vector3(direction.x*speed+velocity.x*.34,survival_rng.randf_range(.04,.31),0)
 if absf(push.x)<.22: push.x=facing*survival_rng.randf_range(.35,.8)
 receive_kick(push,1.0 if fall else 0.0,survival_rng.randf_range(.48,.88),survival_rng.randf_range(.85,1.55),point)

func receive_kick(impulse: Vector3,chance := .45,stagger_duration := .65,down_duration := 1.0,contact := Vector3.INF) -> bool:
 if health<=0 or has_node("BlastRecovery"): return false
 if crossing_obstacle(): finish_obstacle()
 attack_left = 0.0
 recovery = 0.0
 shove_charge = 0.0
 if is_prone() or randf()<clampf(chance,0,1):
  knock_down(down_duration,impulse)
  if get_parent().stage.ragdoll_settings.simulation_enabled:
   var point := contact if contact.is_finite() else global_position+Vector3.UP*1.03
   var momentum := impulse*2.5
   var launch := impulse*.48+Vector3.UP*impulse.length()*.04
   preload("res://scripts/core/blast_knockdown_3d.gd").start(self,launch,down_duration,momentum,point)
  state = "knocked_down"
 else:
  stagger(stagger_duration,impulse)
  balance_time = stagger_left
  balance_push = impulse.x
  balance_spin = clampf(impulse.x*facing*2.15,-9,9)
  $ZombieVisual.react_to_hit("chest",impulse.normalized(),15)
  state = "staggered"
 return true

func on_top_shove(dt: float) -> bool:
 if can_pull_down():
  facing = signf(target.position.x-position.x)
  pulling = true
  state = "attack"
  shove_charge += dt
  if shove_charge>=tuning.shove_delay:
   shove_charge = 0
   pulling = false
   shove_cooldown = tuning.shove_cooldown
   target.take_damage(tuning.shove_damage)
   preload("res://scripts/core/blast_knockdown_3d.gd").start(target,Vector3(-facing*tuning.shove_speed,tuning.shove_lift*.45,0)/U,.65)
  return true
 if pulling:
  pulling = false
  shove_charge = 0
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

func can_pull_down() -> bool:
 if not tuning.ledge_pull_enabled or not tuning.combat_enabled or crawling() or biting() or shove_cooldown>0 or target.health<=0 or target.model.death_ragdoll.active: return false
 if not is_on_floor() or not target.is_on_floor(): return false
 var delta := target.global_position-global_position
 if delta.y<.65 or delta.y>1.92 or absf(delta.x)<.12: return false
 var shoulder := global_position+Vector3.UP*1.45
 var ankle := target.global_position+Vector3.UP*clampf(1.45-delta.y,.08,.42)
 if shoulder.distance_to(ankle)>tuning.ledge_reach: return false
 var space := get_world_3d().direct_space_state
 var rim := Vector3(shoulder.x,maxf(shoulder.y,ankle.y),shoulder.z)
 if not space.intersect_ray(PhysicsRayQueryParameters3D.create(rim,ankle,1|8,[get_rid()])).is_empty(): return false
 # Require a real raised support. Standing on the zombie uses the old shove.
 return not space.intersect_ray(PhysicsRayQueryParameters3D.create(ankle,target.global_position-Vector3.UP*.1,1|8,[get_rid()])).is_empty()

func _physics_process(dt: float) -> void:
 var manager: CoreBulletTime3D = get_parent().stage.bullet_time
 motion_time_factor = manager.actor_factor(false) if is_instance_valid(manager) else 1.0
 dt *= motion_time_factor
 if is_instance_valid(damage_system): damage_system.tick(dt)
 update_sounds(dt)
 if (health<=0 or revival_pending) and not loot_registered:
  var loot = get_parent().stage.body_loot
  if loot.bodies.find_key(self)==null:
   var key := "enemy_"+str(get_instance_id())
   loot.bodies[key] = self
   tree_exiting.connect(loot.forget_body.bind(key),CONNECT_ONE_SHOT)
  loot_registered = true
 if test_frozen or not is_instance_valid(target) or get_parent().stage.paused: return
 var actions = get_parent().stage.bullet_time_actions
 if actions.grabbing and actions.attacker==self and get_up_left<=0: return
 slow_left = maxf(0,slow_left-dt)
 hurt_cooldown = maxf(0,hurt_cooldown-dt)
 if health<=0:
  revival_pending = false
  twitch_left = 0.0
  if crossing_obstacle(): finish_obstacle()
  state = "dead"
  return
 if crossing_obstacle() and (is_prone() or stagger_left>0.0 or stun_left>0.0 or has_node("BlastRecovery")):
  finish_obstacle()
 if revival_pending and twitch_left>0 and has_node("BlastRecovery") and not $ZombieVisual.ragdoll.frozen:
  twitch_left -= dt
  if twitch_left<=0:
   var rag = $ZombieVisual.ragdoll
   for bone in rag.bodies:
    if bone.bone_name.begins_with("forearm") and not rag.disabled_bones.has(bone.bone_name):
     bone.apply_central_impulse(Vector3(.08,.38,0))
     break
 balance_tick(dt)
 if has_node("BlastRecovery") or tick_disability(dt):
  pulling = false
  shove_charge = 0
  attack_left = 0
  state = "knocked_down" if has_node("BlastRecovery") or knockdown_left>0 else "getting_up" if get_up_left>0 else "staggered" if stagger_left>0 else "stunned"
  return
 if crossing_obstacle() and crawl_over_prop(dt): return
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
 if not is_zero_approx(velocity.x):
  if try_prop_obstacle(signf(velocity.x),dt): return
  if not safe_ground(facing,dt): velocity.x = 0
 velocity.x += hit_drift
 hit_drift *= exp(-dt*11)
 advance_motion()
 position.z = 0
 label.text = "%s · %s · %d HP" % [LABELS[kind],state,health]

func try_prop_obstacle(direction: float, dt: float) -> bool:
 var ahead := Vector3.RIGHT*direction
 var space := get_world_3d().direct_space_state
 var front := {}
 for height: float in [.07,.24]:
  var origin := global_position+Vector3.UP*height
  var probe := space.intersect_ray(PhysicsRayQueryParameters3D.create(
   origin,origin+ahead*(.49+absf(velocity.x)*dt),1|8,[get_rid()]))
  if probe.is_empty(): continue
  if front.is_empty() or absf(probe.position.x-position.x)<absf(front.position.x-position.x): front = probe
 if front.is_empty(): return false
 var ledge := front.collider is StaticBody3D
 if ledge:
  if not tuning.ledge_climb_enabled or state not in ["chase","advance","investigate"] or crawling() or biting() or not is_on_floor() or absf(front.normal.x)<.85: return false
 elif not front.collider is PROP: return false
 var limit: float = tuning.ledge_height if ledge else MAX_CRAWL_OBSTACLE
 var edge: Vector3 = front.position+ahead*.035
 var top := space.intersect_ray(PhysicsRayQueryParameters3D.create(
  Vector3(edge.x,global_position.y+limit+.001,edge.z),edge,1|8,[get_rid()]))
 if not top.is_empty() and top.collider==front.collider and top.normal.y>.65:
  if ledge:
   var landing: Vector3 = top.position+ahead*.36
   var support := space.intersect_ray(PhysicsRayQueryParameters3D.create(landing+Vector3.UP*.06,landing-Vector3.UP*.06,1))
   if support.is_empty() or support.normal.y<.7: return false
   var rise: Vector3 = Vector3.UP*(top.position.y-global_position.y+.012)
   if test_move(global_transform,rise) or test_move(global_transform.translated(rise),Vector3.RIGHT*(landing.x-global_position.x)): return false
   ledge_edge = front.position.x
  velocity.x = 0.0
  obstacle = front.collider
  obstacle_top = top.position.y+.012
  obstacle_side = direction
  refresh()
  crawl_over_prop(dt)
 else:
  if ledge: return false
  velocity.x = 0.0
  advance_motion()
 return true

func crawl_over_prop(dt: float) -> bool:
 var ledge := obstacle is StaticBody3D
 if obstacle.is_queued_for_deletion() or (ledge and not tuning.ledge_climb_enabled) or (not ledge and (obstacle.linear_velocity.length_squared()>1.0 or obstacle_top>global_position.y+MAX_CRAWL_OBSTACLE)):
  finish_obstacle()
  return false
 state = "crawl_obstacle"
 facing = obstacle_side
 var lift := obstacle_top-global_position.y
 var direction := Vector3.RIGHT*obstacle_side
 var exit_x: float = ledge_edge+obstacle_side*.395 if ledge else obstacle.global_position.x+obstacle_side*(obstacle.dimensions.x*.5+.32)
 var remaining := (exit_x-global_position.x)*obstacle_side
 if remaining<=.003:
  if ledge: climbed_surface = obstacle
  finish_obstacle()
  velocity = Vector3.ZERO
  return false
 var step := Vector3.UP*minf((tuning.ledge_speed if ledge else 1.7)*dt,lift) if lift>.002 else direction*minf(dt*.85,remaining)
 if test_move(global_transform,step,null,.001,true):
  velocity = Vector3.ZERO
  if lift>.002 or ledge: finish_obstacle()
  return true
 move_and_collide(step,false,.001)
 velocity = step/maxf(dt,.001)
 return true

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
 var factor: float = damage_system.movement_factor if is_instance_valid(damage_system) else 1.0
 if crawling():
  var normal := get_floor_normal() if is_on_floor() else Vector3.UP
  var angle := rad_to_deg(normal.angle_to(Vector3.UP))
  speed = tuning.crawl_speed*tuning.crawl_slope_multiplier(angle,normal.x*facing<0)
  factor = .66 if biting() else 1.0
 else:
  speed *= gait_speed()
 if slow_left>0 and tuning.impact_slow_enabled:
  var slowdown := smoothstep(0,.65,slow_left/tuning.impact_slow_time)
  # A hit can switch patrol to pursuit. Do not accelerate through the reaction.
  var base := minf(speed*factor,pre_hit_speed*U) if pre_hit_speed>.01 else speed*factor
  speed = lerpf(speed*factor,base*tuning.impact_slow_factor,slowdown)
  factor = 1.0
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

var loot_registered := false

func reset() -> void:
 balance_time = 0
 balance_angle = 0
 arm_lag = 0
 if loot_registered:
  var loot = get_parent().stage.body_loot
  var key = loot.bodies.find_key(self)
  loot.searched.erase(key)
  loot.pockets.erase(key)
  loot.pack.opened.erase("body:"+str(key))
 if has_node("BlastRecovery"):
  collision_mask = $BlastRecovery.saved_mask
  $BlastRecovery.queue_free()
  remove_child($BlastRecovery)
 collision_mask &= ~get_parent().stage.RAMP
 $ZombieVisual.model.transform = Transform3D.IDENTITY
 $ZombieVisual.last_feet = home
 leg_disabled = false
 climbed_surface = null
 pulling = false
 twitch_left = 0.0
 apply_class()
 revival_used = false
 if has_meta("grab_roll"): remove_meta("grab_roll")
 revival_pending = false
 slow_left = 0
 voice_left = audio_rng.randf_range(1,5)
 step_origin = home
 step_travel = 0
 sound_state = ""
 steps.stop()
 contact_audio.stop()
 hit_drift = 0
 hurt_cooldown = 0
 voice.stop()
 if has_node("ZombieVisual"): $ZombieVisual.hit_pose.active = false
 if crossing_obstacle(): finish_obstacle()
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
 var living := health>0
 var killed := super.take_slide_hit(damage,direction,origin)
 if living and killed:
  resolve_collapse("torso",direction)
  return health<=0
 if not killed and damage>0 and tuning.damage_reaction_enabled:
  last_known = origin
  damage_left = tuning.damage_memory_time
  memory = maxf(memory,damage_left)
 return killed
