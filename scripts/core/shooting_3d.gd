extends Node3D
## Native 3D ballistic foundation; preserves catalogue values and finite travel time.
signal projectile_spawned(bullet: Dictionary)
signal impact_resolved(hit: Dictionary,direction: Vector3,damage: float,target_hit: bool,killed: bool)
signal effects_reset
signal shot_fired(origin: Vector3, direction: Vector3)
signal hit_registered(collider: Object, point: Vector3, damage: float)
var tuning: CoreShootingSettings = preload("res://resources/core/shooting.tres").duplicate(true)
var weapon_id := ""
var unarmed := false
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
 tuning.select_model(weapon_id)
 restore_reload({})
 magazine = tuning.magazine_capacity
 reserve = tuning.starting_reserve
 cooldown = 0
 reload_left = 0
 clearing = false
 if not preserve_projectiles:
  for bullet in projectiles: bullet.finished = true
  projectiles.clear()
 firing = false
 trigger_held = InputMap.has_action("core_fire") and Input.is_action_pressed("core_fire")
 trigger_needs_release = false
 queued_single_press = false
 last_fire_mode = tuning.fire_mode

const GRADES := ["Разбитое","Изношенное","Полевое","Усиленное","Именное","Уникальное"]
const TINT := [Color("999da4"),Color.WHITE,Color("91d692"),Color("78baff"),Color("ce96ff"),Color("ffcd60")]
var condition := {}
var jams := {}
var clearing := false
var reliability := RandomNumberGenerator.new()

func grade(id: String) -> int:
 return clampi(floori(condition.get(id,48.0)/17.0),0,5)

func jammed() -> bool:
 return tuning.jams_enabled and jams.get(weapon_id,false)

func power(id: String) -> float:
 if not tuning.quality_enabled: return 1.0
 return 1.0+float([-.25,-.12,0,.1,.2,.3][grade(id)])*tuning.grade_power

func jam_chance() -> float:
 return float([.14,.045,0,0,0,0][grade(weapon_id)])*tuning.jam_multiplier if tuning.jams_enabled else 0.0

func refill_ammunition() -> void:
 cancel_reload()
 restore_reload({})
 magazine = tuning.magazine_capacity
 reserve = tuning.starting_reserve

var fast_reload := false
# Loaded count includes the chamber. MP-40 fires from an open bolt.
var checkpoint := 0
var retained := 0
var needs_action := false

func reload_state() -> Dictionary:
 return {"phase":checkpoint,"held":retained,"bolt":needs_action,"fast":fast_reload,"empty":reload_started_empty}

func restore_reload(data:Dictionary) -> void:
 checkpoint=clampi(int(data.get("phase",0)),0,3)
 retained=clampi(int(data.get("held",0)),0,150) if checkpoint==1 else 0
 needs_action=data.get("bolt",false)
 fast_reload=data.get("fast",false)
 reload_started_empty=data.get("empty",false)
 magazine_detached=checkpoint==1

func action_type() -> String:
 return preload("res://scripts/campaign/catalog.gd").FEEDS.get(weapon_id,{}).get("action","rack")

func chamber_count() -> int:
 return 1 if action_type()!="open" and magazine>0 and not needs_action else 0

func advance_feed(progress:float) -> void:
 if progress>=.42 and checkpoint==0:
  var left := chamber_count()
  var removed := magazine-left
  magazine=left
  magazine_detached=true
  checkpoint=1
  if fast_reload or reload_started_empty:
   dropped_rounds=removed
   magazine_dropped.emit()
  else:
   retained=removed
 if progress>=.70 and checkpoint==1:
  magazine+=retained
  retained=0
  var count := clampi(tuning.magazine_capacity-magazine,0,reserve)
  magazine+=count
  reserve-=count
  magazine_detached=false
  checkpoint=2
  if count>0: unknown.erase(weapon_id)
 if checkpoint==2 and (not needs_action or progress>=.84):
  needs_action=false
  checkpoint=3

func reload_time(drop:bool) -> float:
 var rate := 1.0
 if weapon_id in ["m1911","svt","stg44","mp40"]:
  rate = tuning.get(("reload_drop_" if drop else "reload_normal_")+weapon_id)
 return clampf(tuning.reload_duration,.5,6)*(1.0-tuning.quick_reload_bonus*.01 if drop else 1.0)/rate

var dropped_rounds := 0
var unknown := {}

func quick_release() -> bool:
 if checkpoint!=0 or not tuning.discard_mag or clearing or fast_reload or reload_left<=0 or magazine_detached: return false
 if not preload("res://scripts/campaign/catalog.gd").FEEDS.get(weapon_id,{}).get("detachable",false): return false
 var remaining := reload_left/reload_duration_active
 if remaining<=.58: return false
 fast_reload = true
 reload_duration_active = reload_time(true)
 reload_left = remaining*reload_duration_active
 return true

func begin_reload() -> bool:
 if unarmed: return false
 if not tuning.weapon_enabled or (is_instance_valid(shooter) and (shooter.health<=0 or shooter.climbing or shooter.parkour.active or shooter.dash_left>0 or shooter.slide_left>0 or shooter.mode=="kick")) or get_tree().paused: return false
 if not tuning.magazine_enabled or reload_left>0: return false
 clearing = jammed()
 if checkpoint==0 and not clearing and (reserve<=0 or magazine>=tuning.magazine_capacity): return false
 queued_single_press = false
 firing = false
 reload_cues = checkpoint
 if checkpoint==0 and not clearing:
  fast_reload=false
  reload_started_empty=magazine==0
  needs_action=reload_started_empty
 aiming = false
 burst_time = 0
 reload_duration_active = .86 if clearing else reload_time(fast_reload)
 var resume := float([0,.42,.70,.84][checkpoint])
 if checkpoint==3 and not reload_started_empty: resume=.70
 reload_left = reload_duration_active if clearing else reload_duration_active*(1.0-resume)
 return true

func cancel_reload() -> void:
 clearing = false
 reload_left = 0
 queued_single_press = false
 if audio: audio.reload_audio.stop()

func fire(origin: Vector3, direction: Vector3, breech := Vector3.INF) -> bool:
 if unarmed or weapon_id.is_empty() or not tuning.weapon_enabled or cooldown>0 or reload_left>0: return false
 if not aiming and not tuning.hip_enabled: return false
 if tuning.magazine_enabled and magazine<=0: return false
 if not origin.is_finite() or not direction.is_finite() or direction.length_squared()<.000001: return false
 if jammed() or needs_action: return false
 if tuning.magazine_enabled and reliability.randf()<jam_chance():
  jams[weapon_id] = true
  firing = false
  if audio: audio._play_reload_sound("dry")
  return false
 var shot_power := power(weapon_id)
 if tuning.magazine_enabled: record_wear()
 var rounds_before := magazine
 var spread := spread_degrees()
 var intended := direction.normalized()
 var depth := depth_spread_multiplier()
 if tuning.focus_spread_3d and spread>0 and is_instance_valid(shooter):
  # Constrain only an already aligned ray. No redirection or hit override.
  var probe := PhysicsRayQueryParameters3D.create(origin,origin+intended*80,1|8|CoreAnatomicalDamage3D.LIVE_HIT_LAYER,[shooter.get_rid()])
  probe.collide_with_areas = true
  var contact := get_world_3d().direct_space_state.intersect_ray(probe)
  if not contact.is_empty() and contact.collider is Area3D and contact.collider.has_meta("damage_part"):
   var shape := contact.collider.get_child(0) as CollisionShape3D
   if shape and shape.shape is CapsuleShape3D:
    var radius: float = shape.shape.radius*tuning.focus_radius_3d
    spread = minf(spread,rad_to_deg(atan2(radius,origin.distance_to(contact.position))))
    depth = minf(depth,1.0/maxf(.001,tuning.spread_depth_ratio))
 if tuning.spread_3d_enabled:
  direction = preload("res://scripts/core/bullet_spread_3d.gd").sample_direction(direction,spread,tuning,rng,depth)
 else:
  direction = direction.rotated(Vector3.BACK,deg_to_rad(rng.randf_range(-spread,spread)))
 var error := rad_to_deg(intended.angle_to(direction.normalized()))
 spread_sum += error
 spread_peak = maxf(error,spread_peak)
 spread_rest = .32
 if tuning.magazine_enabled:
  magazine -= 1
  if checkpoint==1:
   needs_action=action_type()!="open"
   reload_started_empty=needs_action
  elif checkpoint>=2:
   restore_reload({})
 cooldown += 60.0/maxf(1,tuning.rounds_per_minute)
 var exclusions: Array[RID] = []
 if is_instance_valid(shooter): exclusions.append(shooter.get_rid())
 var start := origin
 if breech.is_finite():
  var obstruction := PhysicsRayQueryParameters3D.create(breech,origin,1|4|8,exclusions)
  obstruction.hit_from_inside = true
  if not get_world_3d().direct_space_state.intersect_ray(obstruction).is_empty(): start = breech
 var bullet := {"position":start,"origin":start,"velocity":direction.normalized()*tuning.bullet_speed/U,"life":5.0,"damage":tuning.damage*shot_power,"exclude":exclusions,"distance":0.0,"finished":false,"weapon_id":weapon_id,"tissue":tissue_factor(weapon_id)}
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

var wear_clock := 0.0
var heat_by_weapon := {}

func record_wear() -> void:
 if not tuning.quality_enabled or not tuning.wear_enabled: return
 var previous: Vector2 = heat_by_weapon.get(weapon_id,Vector2.ZERO)
 var heat := maxf(0,previous.x-(wear_clock-previous.y)/tuning.wear_cooling)
 var loss := tuning.wear_per_shot*(1.0+heat*tuning.wear_heat_bonus*.01)
 condition[weapon_id] = maxf(0,condition.get(weapon_id,48.0)-loss)
 heat_by_weapon[weapon_id] = Vector2(minf(1,heat+.05),wear_clock)

func _physics_process(dt: float) -> void:
 wear_clock += dt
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
  if clearing and reload_left<=0:
   jams.erase(weapon_id)
   if audio: audio._play_reload_sound("reload_bolt")
  for cue in (0 if clearing else 3):
   if progress>=[.17,.70,.84][cue] and reload_cues<=cue:
    if audio and (cue!=2 or needs_action): audio._play_reload_sound(["reload_out","reload_in","reload_bolt"][cue])
    reload_cues = cue+1
  if not clearing: advance_feed(progress)
  if reload_left<=0:
   if not clearing: restore_reload({})
   clearing=false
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
  while not hit.is_empty() and skip_anatomical_hit(hit):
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
   var anatomy:Node = victim.get("damage_system") if damage>0 and not detached_fragment and hit.collider.has_meta("damage_part") else null
   var pieces_before:int = anatomy.geometry.detached.size() if is_instance_valid(anatomy) else 0
   if detached_fragment:
    hit.collider.set_meta("fragment_damage", hit.collider.get_meta("fragment_damage", 0.0) + damage)
   elif victim.has_method("take_projectile_hit"):
    if hit.collider != victim and "is_zombie" in victim and victim.is_zombie:
     if victim.has_method("receive_leg_impact"):
      victim.take_projectile_hit(damage,hit.position,travel,hit.collider,bullet.get("tissue",1.0))
     else: victim.take_projectile_hit(damage,hit.position,travel,hit.collider)
    else: victim.take_projectile_hit(damage,hit.position,bullet.velocity.normalized())
   # A cut already replaces the impact surface. Avoid rebuilding it twice.
   if is_instance_valid(anatomy) and anatomy.geometry.detached.size()==pieces_before:
    _apply_wound(anatomy,hit,travel,bullet.weapon_id,exit_distance,bullet.get("tissue",1.0))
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
   hit["suppress_blood"] = detached_fragment or (had_health and previous_health<=0)
   impact_resolved.emit(hit,bullet.velocity.normalized(),damage,target_hit,killed)
   if killed: target_killed.emit(bullet.velocity.normalized())
   if audio and target_hit:
    if "is_zombie" in victim and victim.is_zombie: audio.flesh()
    else: audio.impact(killed)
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

func skip_anatomical_hit(hit:Dictionary) -> bool:
 var body:Object=hit.collider
 if body is CharacterBody3D:
  return "damage_system" in body and is_instance_valid(body.damage_system) and body.damage_system.tuning.enabled and body.health>0 and not body.damage_system.ragdoll.active
 if body is PhysicalBone3D and body.bone_name=="head" and body.has_meta("damage_owner"):
  var owner_actor=body.get_meta("damage_owner")
  if is_instance_valid(owner_actor) and is_instance_valid(owner_actor.damage_system):
   var mesh=owner_actor.damage_system.geometry
   return mesh.head_limit<4 and mesh.head_band(hit.position)>=mesh.head_limit
 return false

func tissue_factor(id:String) -> float:
 var spec := preload("res://scripts/campaign/catalog.gd").terrain_ballistics(id)
 var scale := sqrt(float(spec.power))*pow(float(spec.caliber_mm)/8.0,.65)
 return clampf(scale*tuning.tissue_multiplier*(1.65 if tuning.explosive_ammo else 1.0),.3,2.7)

func _apply_wound(anatomy: Node,hit: Dictionary,direction: Vector3,id: String,exit_distance: float,tissue:=1.0) -> void:
 if not anatomy.tuning.enabled or not anatomy.tuning.geometric_wounds_enabled: return
 if anatomy.host.health<=0 and not anatomy.tuning.corpse_hits_enabled: return
 var part: String = anatomy.resolve_part(hit.position,hit.collider)
 var size_factor: float = {"m1911":.030,"mp40":.024,"stg44":.025,"svt":.034}.get(id,.024)
 anatomy.geometry.wound(part,hit.position,direction,size_factor*sqrt(tissue),false,exit_distance)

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
 firing = not blocked and not jammed() and not needs_action and tuning.weapon_enabled and (aiming or tuning.hip_enabled) and reload_left<=0 and (magazine>0 or not tuning.magazine_enabled) and not trigger_needs_release and (trigger if tuning.fire_mode==0 else single_press)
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
