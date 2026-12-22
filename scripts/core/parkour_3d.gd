extends RefCounted
## Collision-driven traversal. The player rig follows stage and progress.
const SURFACES := 1 | 8
const SKIN := 0.3
const RUN_GRAB_MIN_RISE := 1.35
const RUN_GRAB_MAX_RISE := 2.08
const RUN_GRAB_HANG_SECONDS := .36
const STANDING_GRAB_MIN_RISE := 1.65
const STANDING_GRAB_MAX_RISE := 2.08
const STANDING_GRAB_MAX_SPEED := .65
const STANDING_LEAP_SECONDS := .48
const STANDING_TAKEOFF := .56
var player: RefCounted
var active := false
var kind := ""
var stage := ""
var progress := 0.0
var direction := 1.0
var cooldown := 0.0
var source: PhysicsBody3D
var prop_origin := Vector3.ZERO
var free_hop := false
const PROP = preload("res://scripts/core/world_prop_3d.gd")
var ledge := Vector2.ZERO
var destination := Vector2.ZERO
var waypoints := PackedVector2Array()
var waypoint := 0
var from := Vector2.ZERO
var entry_feet := Vector2.ZERO
var entry_grounded := false
var running_launch := Vector2.ZERO
var running_target := Vector2.INF
var running_direction := 0.0
var running_grab := false
var standing_grab := false
var standing_launch := Vector2.ZERO
var standing_leap_time := 0.0
var hang_duration := 0.0
var elapsed := 0.0
var duration := 0.0
var segment_duration := 0.0
var vault_width := 0.0
var vault_time := 0.0
var previous_vault_time := 0.0
var hang_time := 0.0
var jump_was_held := true
var climb_requested := false
var jump_rearm_required := false
var sprint_assist := false
var entry_speed := 0.0

func _init(actor: RefCounted) -> void:
 player = actor

func cancel(delay := true) -> void:
 active = false
 free_hop = false
 clear_running_jump()
 standing_grab = false
 standing_leap_time = 0.0
 stage = ""
 progress = 0
 source = null
 waypoints.clear()
 climb_requested = false
 sprint_assist = false
 entry_speed = 0
 player.jump_buffer = 0
 player.coyote = 0
 if delay: cooldown = player.tuning.parkour_regrab_delay
 else:
  cooldown = 0
  jump_rearm_required = false

func _ray(a: Vector2,b: Vector2,mask := SURFACES) -> Dictionary:
 var query := PhysicsRayQueryParameters3D.create(player.to3(a),player.to3(b),mask,[player.actor.get_rid()])
 var hit: Dictionary = player.actor.get_world_3d().direct_space_state.intersect_ray(query)
 if not hit.is_empty():
  hit.position = Vector2(hit.position.x*player.actor.U,760-hit.position.y*player.actor.U)
  hit.normal = Vector2(hit.normal.x,-hit.normal.y)
 return hit
func _surface(hit: Dictionary) -> bool:
 return not hit.is_empty() and hit.collider is StaticBody3D
func _barrier(hit: Dictionary) -> bool:
 if _surface(hit): return true
 var body = hit.get("collider")
 return body is PROP and body.world_interactable() and not body.handled and not body.finish_pending and body.linear_velocity.length_squared()<.09 and body.angular_velocity.length_squared()<.25
func _clear_at(feet: Vector2) -> bool:
 return player.actor.clear_at(player.to3(feet))
func _clear_segment(a: Vector2,b: Vector2) -> bool:
 if not _clear_at(b): return false
 var query := PhysicsShapeQueryParameters3D.new()
 query.shape = player.actor.capsule
 query.transform.origin = player.to3(a)+Vector3.UP*player.actor.height*.5
 query.motion = player.to3(b)-player.to3(a)
 query.collision_mask = SURFACES
 query.exclude = [player.actor.get_rid()]
 query.margin = .0001
 return player.actor.get_world_3d().direct_space_state.cast_motion(query)[0]>=1.0

func _supported(feet: Vector2) -> bool:
 # Both sides need support: no landing on the very tip of a narrow post.
 for offset in [-player.world_radius()+2,player.world_radius()-2]:
  var hit := _ray(feet+Vector2(offset,-2),feet+Vector2(offset,3))
  if not _surface(hit) or hit.normal.y > -.85: return false
 return true

func _uneven_landing(edge_x: float, top_y: float, feet_y: float, max_height: float) -> Vector2:
 var radius: float = player.world_radius()
 var tolerance := radius * .65
 var floor_limit := -cos(player.floor_max_angle)
 for advance in [0.0, .25, .5, .75]:
  var x: float = edge_x + direction * (radius + 3.0 + radius * advance)
  var center := _ray(Vector2(x, feet_y-max_height-1.0), Vector2(x, top_y+tolerance))
  if not _surface(center) or center.normal.y > floor_limit: continue
  var y: float = center.position.y
  var supported := true
  for offset in [-radius+2.0, radius-2.0]:
   var hit := _ray(Vector2(x+offset,y-tolerance),Vector2(x+offset,y+tolerance))
   if not _surface(hit) or hit.normal.y > floor_limit:
    supported = false
    break
  if not supported: continue
  for lift in [SKIN, 3.0, 7.0, 12.0, 18.0]:
   var feet := Vector2(x, y-lift)
   if _clear_at(feet): return feet
 return Vector2.INF

func clear_running_jump() -> void:
 running_target = Vector2.INF
 running_grab = false
 running_direction = 0.0

func begin_running_jump(axis: float) -> void:
 clear_running_jump()
 if not player.tuning.parkour_enabled or is_zero_approx(axis):
  return
 var metres: float = player.actor.U
 var speed: float = player.velocity.x*signf(axis)/metres
 if speed<maxf(1.05,player.actor.value("run_speed")*.58): return
 var feet: Vector2 = player.global_position
 var reach: float = player.world_radius()+player.motion_value("parkour_reach")
 var flight: float = 2.0*player.actor.value("jump_speed")/maxf(.01,player.actor.value("gravity"))
 var travel := clampf(speed*clampf(flight,.25,.92),.65,3.3)*metres
 var forward := signf(axis)
 var nearest := Vector2.INF
 for height in [1.18,1.34,1.52]:
  var origin := feet-Vector2(0,height*metres)
  var wall := _ray(origin,origin+Vector2(forward*(reach+travel),0))
  if not _surface(wall) or wall.normal.x*forward>-.75: continue
  var x: float = wall.position.x
  if absf(x-feet.x)<=reach or absf(x-feet.x)>=absf(nearest.x-feet.x): continue
  var top := _ray(Vector2(x+forward*2,feet.y-(RUN_GRAB_MAX_RISE+.02)*metres),Vector2(x+forward*2,feet.y-(RUN_GRAB_MIN_RISE-.02)*metres))
  if not _surface(top) or top.collider!=wall.collider or top.normal.y>-.85: continue
  var landing := Vector2(x+forward*(player.world_radius()+3),top.position.y-SKIN)
  if not _supported(landing) or not _clear_at(landing): continue
  nearest = Vector2(x,top.position.y)
 if nearest==Vector2.INF: return
 running_launch = feet
 running_target = nearest
 running_direction = forward

func try_sprint(axis: float) -> bool:
 if not player.tuning.sprint_auto_parkour_enabled or not player.is_on_floor() or not player._can_sprint(axis): return false
 return try_start(axis,true,true)

func try_start(axis: float,held: bool,automatic := false) -> bool:
 if not held: jump_rearm_required = false
 if jump_rearm_required: return false
 if not held or cooldown > 0 or not player.tuning.parkour_enabled: return false
 if player.health <= 0 or player.climbing or player.pushing or player.dash_left > 0 or player.slide_left > 0 or player.shove_left > 0 or player.barrel_knockdown_left > 0 or player.grenades.busy() or player.blast_ragdoll.active: return false
 var held_move: bool = not automatic and player.tuning.parkour_hold_move_enabled and not is_zero_approx(axis)
 direction = signf(axis) if automatic or held_move else player.weapon.look_facing()
 if axis != 0 and signf(axis) != direction: return false
 var feet: Vector2 = player.global_position
 var reach: float = player.world_radius()+player.motion_value("parkour_reach")
 var max_height: float = player.HEIGHT*player.body_scale*player.tuning.sprint_auto_max_height_ratio if automatic else player.motion_value("parkour_ledge_height")
 var min_height: float = player.HEIGHT*player.body_scale*player.tuning.sprint_auto_min_height_ratio if automatic else (16 if player.is_on_floor() else 40)*player.body_scale
 # Several short probes also catch the vertical edge of thin one-way decks.
 var visited := {}
 var probes: Array = range(8,ceili(max_height)+8,8)
 if held_move: probes.push_front(3.0)
 # A fractional-height thin deck can lie entirely between the horizontal rays.
 var ahead := _ray(feet+Vector2(direction*reach,-max_height-1),feet+Vector2(direction*reach,-8))
 if _surface(ahead) and ahead.normal.y < -.85:
  probes.push_front(clampf(feet.y-ahead.position.y-.25,1,max_height))
 for height_probe in probes:
  var origin := feet-Vector2(0,minf(height_probe,max_height))
  var wall := _ray(origin,origin+Vector2(direction*reach,0))
  if not _barrier(wall) or wall.normal.x*direction > (-.42 if held_move else -.85): continue
  var edge_x: float = wall.position.x
  var id: int = wall.collider.get_instance_id()
  var key := Vector2i(id, roundi(edge_x/3.0)) if held_move else Vector2i(id, 0)
  if visited.has(key) and (held_move or is_equal_approx(visited[key],edge_x)): continue
  visited[key] = edge_x
  var damaged_terrain: bool = held_move and wall.collider.has_meta("terra_owner")
  var top := _ray(Vector2(edge_x+direction*2,feet.y-max_height-1),Vector2(edge_x+direction*2,feet.y-(2.0 if damaged_terrain else 8.0)))
  if not _barrier(top) or top.normal.y > (-cos(player.floor_max_angle) if held_move else -.85): continue
  if (wall.collider is PROP or top.collider is PROP) and top.collider != wall.collider: continue
  if not held_move and top.collider != wall.collider: continue
  if held_move and top.collider != wall.collider and absf(top.position.y-wall.position.y) > player.world_radius(): continue
  ledge = Vector2(edge_x,top.position.y)
  var height: float = feet.y-ledge.y
  var tolerance := .01 if automatic else 0.0
  var minimum := min_height
  if damaged_terrain and wall.normal.y > -cos(player.floor_max_angle):
   # An eroded lip can stop ordinary walking even when it is much
   # shorter than the minimum height for a full mantle.
   minimum = minf(min_height, 3.0 * player.motion_scale())
  if height < minimum-tolerance or height > max_height+tolerance: continue
  var landing := Vector2(edge_x+direction*(player.world_radius()+3),ledge.y-SKIN)
  source = wall.collider
  if source is PROP: prop_origin = source.global_position
  kind = "mantle"
  destination = landing
  if player.is_on_floor() and height >= min_height-tolerance and (automatic or height <= player.motion_value("parkour_vault_height")):
   var other := _vault_landing(automatic)
   if other != Vector2.INF:
    kind = "vault"
    destination = other
  # Vaulting needs a safe landing beyond the rail, not a full standing
  # footprint on its narrow top. Mantling still requires that footprint.
  if kind == "mantle":
   if source is PROP: continue
   if held_move:
    destination = _uneven_landing(edge_x, ledge.y, feet.y, max_height)
    if destination == Vector2.INF: continue
    if height < min_height and destination.y >= feet.y-SKIN: continue
   elif not _supported(landing) or not _clear_at(landing): continue
  var start := feet
  if kind == "mantle" and not held_move:
   start = Vector2(edge_x-direction*(player.world_radius()+SKIN),maxf(feet.y,ledge.y+(player.HEIGHT*player.body_scale)*.85))
   # Don't pull a grounded actor down through its floor to create a hang.
   if player.is_on_floor(): start.y = feet.y-SKIN
   if not _clear_segment(feet,start): continue
  var up := Vector2(start.x,minf(ledge.y,destination.y)-player.motion_value("parkour_clearance")) if held_move else Vector2(start.x,ledge.y-player.motion_value("parkour_clearance"))
  var across := Vector2(destination.x,up.y)
  if not _clear_segment(start,up) or not _clear_segment(up,across) or not _clear_segment(across,destination): continue
  var rise: float = height/player.actor.U
  var standing: bool = kind=="mantle" and not automatic and player.is_on_floor() and player.jump_buffer>0 \
   and player.tuning.jump_enabled and absf(player.velocity.x)<=STANDING_GRAB_MAX_SPEED*player.actor.U \
   and rise>=STANDING_GRAB_MIN_RISE and rise<=STANDING_GRAB_MAX_RISE
  if standing:
   var hang_feet := Vector2(start.x,maxf(up.y,feet.y-(rise-1.54)*player.actor.U))
   if _clear_segment(feet,hang_feet) and _clear_segment(hang_feet,up):
    start = hang_feet
   else: standing = false
  # Searching must not repeatedly stand up a crouching actor away from edges.
  if not player._try_stand(): continue
  waypoints = PackedVector2Array([up,across,destination])
  running_grab = kind=="mantle" and not automatic and not player.is_on_floor() and running_target.is_finite() \
   and direction==running_direction and ledge.distance_to(running_target)<player.actor.U*.18
  sprint_assist = automatic
  entry_speed = absf(player.velocity.x)
  entry_grounded = player.is_on_floor()
  # A high ledge can become reachable only after an ordinary jump has begun.
  # Continue the authored standing clip at contact without replaying takeoff.
  standing_grab = standing or (kind=="mantle" and not entry_grounded and not running_grab)
  standing_launch = feet
  standing_leap_time = 0.0
  if not standing: player.move_and_collide(start-feet)
  entry_feet = start if standing else player.global_position
  player.velocity = Vector2.ZERO
  player.ground_speed = 0
  player.ground_acceleration = 0
  player.jump_buffer = 0
  player.coyote = 0
  player.sprinting = false
  player.walking = false
  player.weapon.cancel_reload()
  active = true
  stage = "ledge_hang" if running_grab or standing_grab or (kind=="mantle" and not automatic and not held_move) else kind
  if standing: stage = "ledge_jump"
  progress = 0
  jump_was_held = true
  climb_requested = false
  hang_duration = player.tuning.parkour_hang_time if kind=="mantle" else 0.0
  if running_grab: hang_duration = maxf(hang_duration,RUN_GRAB_HANG_SECONDS)
  hang_time = hang_duration
  duration = (player.tuning.parkour_mantle_time if kind == "mantle" else player.tuning.parkour_vault_time)/player.motion_scale()
  if automatic: duration = player.tuning.sprint_auto_vault_time
  var tempo: float = player.tuning.mantle_rate_3d
  if kind=="vault":
   # Keep enough contact time across wide barriers and the shorter sprint clip.
   var width: float = vault_width/player.actor.U
   var fast: float = player.tuning.vault_rate_3d
   var gain := 1.0-smoothstep(.6,1.65,width)
   tempo = lerpf(1.0,1.0+(fast-1.0)*.25 if automatic else fast,gain) if fast>1.0 else fast
  duration = maxf(.075,duration/tempo)
  free_hop = kind=="vault" and source is PROP and not automatic and player.tuning.prop_hop_enabled and height<=player.HEIGHT*player.body_scale*player.tuning.prop_hop_ratio
  if kind=="vault":
   duration *= 1.18 + .16*smoothstep(.7,1.6,vault_width/player.actor.U)
   if free_hop: duration *= .90
  vault_time = 0.0
  previous_vault_time = 0.0
  waypoint = 0
  if not standing: _begin_segment()
  return true
 source = null
 return false

func _vault_landing(automatic := false) -> Vector2:
 # Find the far edge of the same obstacle, with bounded work per attempt.
 var previous := 2.0
 var distance := 8.0
 var limit: float = player.motion_value("sprint_auto_max_width" if automatic else "parkour_vault_width")
 while distance <= limit+8:
  var x := ledge.x+direction*distance
  var hit := _ray(Vector2(x,ledge.y-2),Vector2(x,ledge.y+4))
  if hit.get("collider") != source:
   var low := previous
   var high := distance
   for i in 6:
    var mid := (low+high)*.5
    var probe := _ray(Vector2(ledge.x+direction*mid,ledge.y-2),Vector2(ledge.x+direction*mid,ledge.y+4))
    if probe.get("collider") == source: low = mid
    else: high = mid
   if high > limit: return Vector2.INF
   var landing_x: float = ledge.x+direction*(high+player.world_radius()+3)
   var drop: float = player.motion_value("parkour_drop_limit")
   var ground := _ray(Vector2(landing_x,ledge.y-2),Vector2(landing_x,player.global_position.y+drop))
   if not _surface(ground) or ground.normal.y > -.85: return Vector2.INF
   var feet := Vector2(landing_x,ground.position.y-SKIN)
   if _supported(feet) and _clear_at(feet):
    vault_width = high
    return feet
   return Vector2.INF
  previous = distance
  distance += 8
 return Vector2.INF

func _begin_segment() -> void:
 from = player.global_position
 elapsed = 0
 # Vertical lift, crossing, controlled landing; timings are frozen at entry.
 segment_duration = duration*[.40,.45,.15][waypoint]

func tick(delta: float,held: bool,cancel_requested: bool,input_allowed: bool) -> void:
 player.velocity = Vector2.ZERO
 var jump_pressed := held and not jump_was_held
 jump_was_held = held
 if not is_instance_valid(source) or source.collision_layer & SURFACES == 0 or (source is PROP and (not _barrier({"collider":source}) or source.global_position.distance_to(prop_origin)>.08)) or not player.tuning.parkour_enabled or (sprint_assist and not player.tuning.sprint_auto_parkour_enabled):
  cancel()
  return
 if not input_allowed: return
 if sprint_assist:
  player.sprint_reserve = maxf(0,player.sprint_reserve-delta/player.tuning.sprint_duration)
  if player.sprint_reserve <= .00001: player.sprint_exhausted = true
 if cancel_requested:
  cancel()
  # A held Jump must not immediately catch the same ledge after dropping.
  jump_rearm_required = held
  return
 if stage == "ledge_jump":
  climb_requested = climb_requested or jump_pressed
  standing_leap_time = minf(standing_leap_time+delta*player.tuning.mantle_rate_3d,STANDING_LEAP_SECONDS)
  progress = standing_leap_time/STANDING_LEAP_SECONDS
  var next := standing_launch.lerp(entry_feet,smoothstep(STANDING_TAKEOFF,1.0,progress))
  if player.move_and_collide(next-player.global_position):
   cancel()
   jump_rearm_required = held
  elif progress>=1.0:
   stage = "ledge_hang"
   progress = 0.0
   _begin_segment()
  return
 if stage == "ledge_hang":
  hang_time = maxf(0,hang_time-delta*player.tuning.mantle_rate_3d)
  var axis := Input.get_axis("core_left","core_right")
  if jump_pressed or (not running_grab and held and player.tuning.parkour_hold_move_enabled and signf(axis)==direction):
   climb_requested = true
  if not climb_requested or hang_time > 0: return
  stage = "mantle"
 # Moving props/enemies can block a previously clear route: sweep every tick.
 # Keep visual time continuous across the three eased collision sweeps.
 if kind == "vault":
  previous_vault_time = vault_time
  vault_time = minf(duration,vault_time+delta)
 elapsed = minf(elapsed+delta,segment_duration)
 var weight := smoothstep(0,1,elapsed/segment_duration)
 var next := from.lerp(waypoints[waypoint],weight)
 var collision = player.move_and_collide(next-player.global_position)
 if collision:
  cancel()
  return
 progress = (waypoint+weight)/3.0
 if elapsed < segment_duration: return
 waypoint += 1
 if waypoint < waypoints.size():
  _begin_segment()
  return
 var axis := Input.get_axis("core_left","core_right")
 var resume: bool = sprint_assist and player._can_sprint(axis) and signf(axis)==direction
 var outgoing := direction*minf(entry_speed,player.motion_value("sprint_speed")) if resume else 0.0
 cancel()
 player.velocity = Vector2(outgoing,1)
 player.move_and_slide()
 player.apply_floor_snap()
 player.velocity = Vector2(outgoing,0)
 if resume:
  player.ground_speed = outgoing
  player.sprinting = true
