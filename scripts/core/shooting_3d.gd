extends Node3D
## Native 3D ballistic foundation; preserves catalogue values and finite travel time.
signal projectile_spawned(bullet: Dictionary)
signal impact_resolved(hit: Dictionary,direction: Vector3,damage: float,target_hit: bool,killed: bool)
signal effects_reset
signal shot_fired(origin: Vector3, direction: Vector3)
signal hit_registered(collider: Object, point: Vector3, damage: float)
var tuning: CoreShootingSettings = preload("res://resources/core/shooting.tres").duplicate(true)
var weapon_id := ""
var magazine := 0
var reserve := 0
var cooldown := 0.0
var reload_left := 0.0
var projectiles: Array[Dictionary] = []
var aiming := false
var bloom := 0.0
var ads_bloom := 0.0
var movement_spread := 0.0
var recoil_angle := 0.0
var rng := RandomNumberGenerator.new()
var recoil: Node
var movement_multiplier := 1.0
var burst_time := 0.0
var reload_duration_active := 2.4
var reload_started_empty := false
signal target_killed(direction: Vector3)
signal magazine_dropped
var magazine_detached := false
var audio: Node
var reload_cues := 0
var input_driven := false
var firing := false
var trigger_held := false
var trigger_needs_release := false
var queued_single_press := false
var last_fire_mode := 0
var dry_clicks := 0
var shots_fired := 0
var shooter: CollisionObject3D
const U := 100.97598
var campaign_accuracy := 1.0
var spread_rest := 0.0
var spread_sum := 0.0
var spread_peak := 0.0
var rounds_on_target := 0
const WEAPON_SPREAD_3D := {"stg44":Vector2(1.0,1.0),"mp40":Vector2(1.15,1.18),"m1911":Vector2(1.08,1.08),"svt":Vector2(.88,.82)}

func _ready() -> void:
 rng.randomize()
 audio = preload("res://scripts/core/shooting_3d_audio.gd").new()
 audio.gun = self
 add_child(audio)
 recoil = preload("res://scripts/core/shooting_3d_recoil.gd").new()
 recoil.tuning = tuning
 add_child(recoil)

func equip(id: String,preserve_projectiles := false) -> void:
 var catalog = preload("res://scripts/campaign/catalog.gd")
 var entry: Dictionary = catalog.WEAPONS[catalog.index_for(id)]
 weapon_id = entry.id
 tuning.apply_values(entry.values)
 magazine = tuning.magazine_capacity
 reserve = tuning.starting_reserve
 cooldown = 0
 reload_left = 0
 if not preserve_projectiles:
  for bullet in projectiles: bullet.finished = true
  projectiles.clear()
 firing = false
 trigger_held = Input.is_action_pressed("core_fire")
 trigger_needs_release = false
 queued_single_press = false
 last_fire_mode = tuning.fire_mode

func refill_ammunition() -> void:
 cancel_reload()
 magazine = tuning.magazine_capacity
 reserve = tuning.starting_reserve

func begin_reload() -> bool:
 if not tuning.weapon_enabled or (is_instance_valid(shooter) and (shooter.health<=0 or shooter.climbing or shooter.parkour.active or shooter.dash_left>0 or shooter.slide_left>0 or shooter.mode=="kick")) or get_tree().paused: return false
 if not tuning.magazine_enabled or reload_left>0 or reserve<=0 or magazine>=tuning.magazine_capacity: return false
 queued_single_press = false
 firing = false
 reload_cues = 0
 reload_started_empty = magazine==0
 magazine_detached = false
 aiming = false
 burst_time = 0
 reload_duration_active = clampf(tuning.reload_duration,.5,6)
 reload_left = reload_duration_active
 return true

func cancel_reload() -> void:
 reload_left = 0
 magazine_detached = false
 queued_single_press = false
 if audio: audio.reload_audio.stop()

func fire(origin: Vector3, direction: Vector3, breech := Vector3.INF) -> bool:
 if weapon_id.is_empty() or not tuning.weapon_enabled or cooldown>0 or reload_left>0: return false
 if not aiming and not tuning.hip_enabled: return false
 if tuning.magazine_enabled and magazine<=0: return false
 if not origin.is_finite() or not direction.is_finite() or direction.length_squared()<.000001: return false
 var rounds_before := magazine
 var spread := spread_degrees()
 var intended := direction.normalized()
 if tuning.spread_3d_enabled:
  direction = preload("res://scripts/core/bullet_spread_3d.gd").sample_direction(direction,spread,tuning,rng,depth_spread_multiplier())
 else:
  direction = direction.rotated(Vector3.BACK,deg_to_rad(rng.randf_range(-spread,spread)))
 var error := rad_to_deg(intended.angle_to(direction.normalized()))
 spread_sum += error
 spread_peak = maxf(error,spread_peak)
 spread_rest = .32
 if tuning.magazine_enabled: magazine -= 1
 cooldown += 60.0/maxf(1,tuning.rounds_per_minute)
 var exclusions: Array[RID] = []
 if is_instance_valid(shooter): exclusions.append(shooter.get_rid())
 var start := origin
 if breech.is_finite():
  var obstruction := PhysicsRayQueryParameters3D.create(breech,origin,1|4|8,exclusions)
  obstruction.hit_from_inside = true
  if not get_world_3d().direct_space_state.intersect_ray(obstruction).is_empty(): start = breech
 var bullet := {"position":start,"origin":start,"velocity":direction.normalized()*tuning.bullet_speed/U,"life":5.0,"damage":tuning.damage,"exclude":exclusions,"distance":0.0,"finished":false,"weapon_id":weapon_id}
 projectiles.append(bullet)
 projectile_spawned.emit(bullet)
 if aiming:
  ads_bloom = minf(tuning.ads_max_spread-tuning.ads_spread,ads_bloom+tuning.ads_spread_per_shot)
 else: bloom = minf(tuning.hip_max_spread-tuning.hip_spread,bloom+tuning.spread_per_shot)
 if tuning.recoil_enabled:
  recoil.tuning = tuning
  recoil.aiming = aiming
  recoil.firing = firing
  recoil._apply_shot_recoil()
  recoil_angle = rad_to_deg(recoil.recoil_angle)
 if audio: audio._play_shot_sound(rounds_before)
 shots_fired += 1
 shot_fired.emit(origin,direction.normalized())
 return true

func _physics_process(dt: float) -> void:
 spread_rest = maxf(0.0,spread_rest-dt)
 apply_tuning()
 if reload_left>0 and is_instance_valid(shooter) and (shooter.health<=0 or shooter.climbing or shooter.parkour.active or shooter.dash_left>0 or shooter.slide_left>0): cancel_reload()
 if not input_driven: cooldown = maxf(0,cooldown-dt)
 bloom = maxf(0,bloom-tuning.spread_recovery*dt)
 ads_bloom = maxf(0,ads_bloom-tuning.ads_spread_recovery*dt)
 recoil.tuning = tuning
 recoil.aiming = aiming
 recoil.firing = firing
 recoil._tick_recoil(dt)
 recoil_angle = rad_to_deg(recoil.recoil_angle)
 tick_movement_spread(dt)
 if reload_left>0:
  reload_left = maxf(0,reload_left-dt)
  var progress := 1-reload_left/maxf(.01,reload_duration_active)
  for cue in 3:
   if progress>=[.17,.70,.84][cue] and reload_cues<=cue:
    if audio: audio._play_reload_sound(["reload_out","reload_in","reload_bolt"][cue])
    reload_cues = cue+1
  if progress>=.42 and reload_started_empty and not magazine_detached:
   magazine_detached = true
   magazine_dropped.emit()
  if reload_left<=0:
   magazine_detached = false
   var count := mini(tuning.magazine_capacity-magazine,reserve)
   magazine += count
   reserve -= count
 for i in range(projectiles.size()-1,-1,-1):
  var bullet: Dictionary = projectiles[i]
  var bullet_step := dt
  if is_instance_valid(shooter) and is_instance_valid(shooter.get_parent().get("bullet_time")):
   bullet_step = shooter.get_parent().bullet_time.projectile_delta(dt)
  var destination: Vector3 = bullet.position+bullet.velocity*bullet_step
  var query := PhysicsRayQueryParameters3D.create(bullet.position,destination,1|4|8|16|CoreAnatomicalDamage3D.LIVE_HIT_LAYER,bullet.exclude)
  query.collide_with_areas = true
  query.hit_from_inside = true
  var space := get_world_3d().direct_space_state
  var hit := space.intersect_ray(query)
  while not hit.is_empty() and hit.collider is CharacterBody3D and "damage_system" in hit.collider and is_instance_valid(hit.collider.damage_system) and hit.collider.damage_system.tuning.enabled and hit.collider.health>0 and not hit.collider.damage_system.ragdoll.active:
   var excluded := query.exclude
   excluded.append(hit.rid)
   query.exclude = excluded
   hit = space.intersect_ray(query)
  if is_instance_valid(shooter):
   var props = shooter.get_parent().get("props_3d")
   if is_instance_valid(props): props.ignite_segment(bullet.position,destination if hit.is_empty() else hit.position)
  if not hit.is_empty():
   var damage: float = bullet.damage if tuning.damage_enabled else 0.0
   var travel: Vector3 = bullet.velocity.normalized()
   var exit_distance := _anatomical_exit(hit,travel,bullet) if damage>0 else 0.0
   var victim: Object = hit.collider.get_meta("damage_owner") if hit.collider.has_meta("damage_owner") else hit.collider
   var detached_fragment: bool = hit.collider.get_meta("detached_fragment", false)
   var had_health: bool = "health" in victim and not detached_fragment
   var previous_health: float = victim.health if had_health else 0.0
   if damage>0 and not detached_fragment and hit.collider.has_meta("damage_part") and "damage_system" in victim and is_instance_valid(victim.damage_system):
    _apply_wound(victim.damage_system,hit,travel,bullet.weapon_id,exit_distance)
   if detached_fragment:
    hit.collider.set_meta("fragment_damage", hit.collider.get_meta("fragment_damage", 0.0) + damage)
   elif victim.has_method("take_projectile_hit"):
    if hit.collider != victim and "is_zombie" in victim and victim.is_zombie:
     victim.take_projectile_hit(damage,hit.position,bullet.velocity.normalized(),hit.collider)
    else: victim.take_projectile_hit(damage,hit.position,bullet.velocity.normalized())
   if hit.collider is RigidBody3D and hit.collider.has_meta("damage_owner"):
    hit.collider.apply_impulse(bullet.velocity.normalized()*minf(1.5,damage*.025),hit.position-hit.collider.global_position)
   var killed: bool = had_health and previous_health>0 and victim.health<=0
   var target_hit: bool = (had_health or detached_fragment) and victim.has_method("take_projectile_hit")
   if target_hit and not bullet.get("registered_target",false):
    rounds_on_target += 1
    bullet["registered_target"] = true
   bullet.distance += bullet.position.distance_to(hit.position)
   bullet.position = hit.position
   bullet.finished = exit_distance<=0
   impact_resolved.emit(hit,bullet.velocity.normalized(),damage,target_hit,killed)
   if killed: target_killed.emit(bullet.velocity.normalized())
   if audio and target_hit: audio.impact(killed)
   hit_registered.emit(victim,hit.position,damage)
   if exit_distance>0:
    var exit_point: Vector3 = hit.position+travel*exit_distance
    bullet.position = exit_point+travel*.002
    bullet.distance += exit_distance
    bullet.velocity *= .66
    bullet.damage *= .53
    bullet["penetrated"] = true
    bullet.exclude.append(victim.get_rid())
    for hitbox in victim.damage_system.live_hitboxes: bullet.exclude.append(hitbox.area.get_rid())
    impact_resolved.emit(hit.merged({"position":exit_point,"normal":travel,"exit":true},true),travel,damage*.53,true,false)
    continue
   projectiles.remove_at(i)
   continue
  bullet.distance += bullet.position.distance_to(destination)
  bullet.position = destination
  bullet.life -= bullet_step
  if bullet.life<=0:
   bullet.finished = true
   projectiles.remove_at(i)

func _anatomical_exit(hit: Dictionary,direction: Vector3,bullet: Dictionary) -> float:
 if bullet.get("penetrated",false) or not hit.collider is Area3D or not hit.collider.has_meta("damage_owner"): return 0.0
 var actor: Object = hit.collider.get_meta("damage_owner")
 if not actor.damage_system.tuning.penetration_enabled: return 0.0
 var calibration: Dictionary = preload("res://scripts/campaign/catalog.gd").terrain_ballistics(bullet.weapon_id)
 var energy := float(calibration.power)*.21
 if energy<=.14: return 0.0
 var area: Area3D = hit.collider
 var capsule: CapsuleShape3D = area.get_child(0).shape
 var local := area.to_local(hit.position)
 var local_direction := area.global_basis.inverse()*direction
 var inner_half := capsule.height*.5-capsule.radius
 var check := local+local_direction*energy
 if check.distance_squared_to(Vector3(0,clampf(check.y,-inner_half,inner_half),0))<capsule.radius*capsule.radius: return 0.0
 var lo := 0.0
 var hi := energy
 for iteration in 10:
  var distance := (lo+hi)*.5
  var at := local+local_direction*distance
  if at.distance_squared_to(Vector3(0,clampf(at.y,-inner_half,inner_half),0))<capsule.radius*capsule.radius: lo = distance
  else: hi = distance
 return hi if hi>.012 else 0.0

func _apply_wound(anatomy: Node,hit: Dictionary,direction: Vector3,id: String,exit_distance: float) -> void:
 if not anatomy.tuning.enabled or not anatomy.tuning.geometric_wounds_enabled: return
 if anatomy.host.health<=0 and not anatomy.tuning.corpse_hits_enabled: return
 var part: String = anatomy.resolve_part(hit.position,hit.collider)
 var size_factor: float = {"m1911":.030,"mp40":.024,"stg44":.025,"svt":.034}.get(id,.024)
 anatomy.geometry.wound(part,hit.position,direction,size_factor,false)
 if exit_distance>0: anatomy.geometry.wound(part,hit.position+direction*exit_distance,direction,size_factor*1.3,true)

func spread_degrees() -> float:
 var moving := movement_spread if tuning.movement_spread_enabled else 0.0
 var multiplier := campaign_accuracy*(tuning.spread_first_shot_3d if tuning.spread_3d_enabled and spread_rest<=0 else 1.0)
 if tuning.spread_3d_enabled: multiplier *= WEAPON_SPREAD_3D.get(weapon_id,Vector2.ONE).x
 if aiming: return ((minf(tuning.ads_max_spread,tuning.ads_spread+ads_bloom) if tuning.ads_spread_enabled else 0.0)+moving*tuning.movement_spread_ads_multiplier)*multiplier
 return (minf(tuning.hip_max_spread,tuning.hip_spread+bloom)+moving)*multiplier

func depth_spread_multiplier() -> float:
 return WEAPON_SPREAD_3D.get(weapon_id,Vector2.ONE).y
func tick_movement_spread(dt: float) -> void:
 var target := 0.0
 if tuning.movement_spread_enabled and is_instance_valid(shooter) and shooter.is_on_floor():
  var speed: float = shooter.velocity.length()*U/2.85
  var weight := clampf((speed-tuning.movement_spread_start_speed)/maxf(1,tuning.movement_spread_full_speed-tuning.movement_spread_start_speed),0,1)
  target = (tuning.movement_spread_forward if shooter.velocity.x*shooter.facing>=0 else tuning.movement_spread_backward)*weight
 var response := tuning.movement_spread_rise_time if target>movement_spread else tuning.movement_spread_recovery_time
 movement_spread = target if response<=0 else lerpf(movement_spread,target,1-exp(-dt/response))

func tick_trigger(dt: float, pressed: bool, blocked: bool, origin: Vector3, direction: Vector3, breech := Vector3.INF, defer_fire := false) -> void:
 # Same ordering/conditions as CoreShootingController.update_state + finish_tick.
 cooldown = cooldown-dt if firing else maxf(0,cooldown-dt)
 var trigger := tuning.weapon_enabled and pressed
 if tuning.fire_mode != last_fire_mode:
  trigger_needs_release = trigger and trigger_held
  last_fire_mode = tuning.fire_mode
 if not trigger: trigger_needs_release = false
 var new_press := trigger and not trigger_held
 trigger_held = trigger
 var single_press := new_press or queued_single_press
 queued_single_press = false
 if tuning.magazine_enabled and not blocked and reload_left<=0 and magazine<=0 and single_press:
  if audio: audio.dry()
  dry_clicks += 1
 firing = not blocked and tuning.weapon_enabled and (aiming or tuning.hip_enabled) and reload_left<=0 and (magazine>0 or not tuning.magazine_enabled) and not trigger_needs_release and (trigger if tuning.fire_mode==0 else single_press)
 if not firing: cooldown = clampf(cooldown,0,60.0/tuning.rounds_per_minute)
 burst_time = burst_time+dt if firing and not aiming else 0.0
 movement_multiplier = tuning.reload_move_multiplier if reload_left>0 else tuning.ads_move_multiplier if aiming else lerpf(1,tuning.hip_move_multiplier,minf(1,burst_time/tuning.hip_slow_ramp))
 if not defer_fire: finish_trigger(origin,direction,breech)

func apply_tuning() -> void:
 if not tuning.weapon_enabled or not tuning.magazine_enabled:
  if reload_left>0: cancel_reload()
 if not tuning.weapon_enabled or not tuning.ads_enabled: aiming = false
 if not tuning.recoil_enabled:
  for key in ["recoil_angle","recoil_climb","recoil_horizontal","recoil_back"]: recoil.set(key,0.0)
  recoil.recoil_idle_time = 1000
  recoil.recoil_kick_offset = Vector2.ZERO
  recoil.recoil_drift_offset = Vector2.ZERO
  recoil_angle = 0
 if not tuning.sound_enabled and audio:
  for player in audio.voices.values():
   if player.playing: player.stop()
 var capacity := clampi(tuning.magazine_capacity,1,150)
 if magazine>capacity:
  reserve += magazine-capacity
  magazine = capacity

func finish_trigger(origin: Vector3,direction: Vector3,breech: Vector3) -> void:
 if firing and cooldown<=0: fire(origin,direction,breech)
