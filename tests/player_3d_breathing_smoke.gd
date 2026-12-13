extends SceneTree
# Idle breathing layer of the native 3D hero (player_3d_model.gd).
# Uses its own in-memory CoreMovementSettings: no CFG/JSON profile is read or written.
const DT := 1.0/60
var checks := 0
var failures := 0
var model

func _initialize() -> void: run.call_deferred()

func check(ok: bool,text: String) -> void:
 checks += 1
 if not ok:
  failures += 1
  push_error("FAIL "+text)

func chest() -> Vector3:
 return (model._joint("neck1")-model._joint("spine1")).normalized()

func head() -> Quaternion:
 var pose_basis: Basis = model.rig.get_bone_global_pose(model.indices.head).basis
 return pose_basis.orthonormalized().get_rotation_quaternion()

func shoulder_height() -> float:
 return model.rig.to_global(model._joint("r_upperarm")).y

func arm() -> Vector3:
 return (model._joint("r_hand")-model._joint("r_upperarm")).normalized()

func sole_error() -> float:
 var lowest := INF
 for key in ["r_foot","l_foot","r_toes","l_toes"]:
  var p: Vector3 = model.to_local(model.rig.to_global(model._joint(key)))
  lowest = minf(lowest,p.y)
 return absf(lowest-model.SOLE_CLEARANCE-model.rendered_lift)

func frames(seconds: float) -> int:
 return roundi(seconds/DT)

func world(joint: String) -> Vector3:
 return model.rig.to_global(model._joint(joint))

func feet() -> Array[Vector3]:
 var points: Array[Vector3] = []
 for key in ["r_foot","l_foot","r_toes","l_toes"]: points.append(world(key))
 return points

func feet_slip(base: Array[Vector3]) -> float:
 var now := feet()
 var worst := 0.0
 for i in now.size(): worst = maxf(worst,now[i].distance_to(base[i]))
 return worst

# Head forward in the model frame, measured with a head-fixed vector that
# points along the model forward (+Z) in the reference pose.
func head_vector(hero) -> Vector3:
 var frame: Basis = (hero.rig.global_basis.inverse()*hero.global_basis).orthonormalized()
 var head_basis: Basis = hero.rig.get_bone_global_pose(hero.indices.head).basis.orthonormalized()
 return head_basis.inverse()*(frame*Vector3(0,0,1))

func head_pitch(hero,local: Vector3) -> float:
 var frame: Basis = (hero.rig.global_basis.inverse()*hero.global_basis).orthonormalized()
 var head_basis: Basis = hero.rig.get_bone_global_pose(hero.indices.head).basis.orthonormalized()
 var forward: Vector3 = frame.inverse()*(head_basis*local)
 return rad_to_deg(atan2(forward.y,forward.z))

func idle(seconds: float) -> void:
 for i in frames(seconds): model.animate("idle",0.0,1.0,DT)

# Stands idle; returns [phase advance in cycles, min chest tilt, max chest tilt (degrees)].
func measure(seconds: float,base: Vector3) -> Array:
 var advance := 0.0
 var low := INF
 var high := 0.0
 var last: float = model.breath_phase
 for i in frames(seconds):
  model.animate("idle",0.0,1.0,DT)
  var now: float = model.breath_phase
  advance += fposmod(now-last,1.0)
  last = now
  var tilt := rad_to_deg(chest().angle_to(base))
  low = minf(low,tilt)
  high = maxf(high,tilt)
 return [advance,low,high]

func run() -> void:
 model = load("res://scripts/core/player_3d_model.gd").new()
 root.add_child(model)
 # Outside the hero (no tuning on the parent) the layer stays off.
 idle(1.0)
 var bare := chest()
 var bare_drift := 0.0
 for i in frames(3.0):
  model.animate("idle",0.0,1.0,DT)
  bare_drift = maxf(bare_drift,rad_to_deg(chest().angle_to(bare)))
 check(bare_drift < .01,"model without a hero profile does not breathe: %.4f°" % bare_drift)

 var profile := CoreMovementSettings.new()
 profile.idle_breathing_enabled = false
 # Living stance layers have their own test (player_3d_idle_life_smoke).
 profile.idle_weight_shift_enabled = false
 profile.idle_sway_enabled = false
 profile.head_look_enabled = false
 model.breathing_settings = profile
 idle(.5)
 var base_chest := chest()
 var base_head := head()
 var base_shoulder := shoulder_height()
 var base_arm := arm()

 profile.idle_breathing_enabled = true
 var peak := 0.0
 var lift := 0.0
 var head_turn := 0.0
 var arm_swing := 0.0
 var soles := 0.0
 var breaths := 0
 var inhaling := false
 for i in frames(30.0):
  model.animate("idle",0.0,1.0,DT)
  var tilt := rad_to_deg(chest().angle_to(base_chest))
  peak = maxf(peak,tilt)
  lift = maxf(lift,shoulder_height()-base_shoulder)
  head_turn = maxf(head_turn,rad_to_deg(head().angle_to(base_head)))
  arm_swing = maxf(arm_swing,rad_to_deg(arm().angle_to(base_arm)))
  soles = maxf(soles,sole_error())
  if not inhaling and tilt > profile.breathing_chest_angle*.6:
   inhaling = true
   breaths += 1
  elif inhaling and tilt < profile.breathing_chest_angle*.25:
   inhaling = false
 print("IDLE_BREATHING rest breaths=%d chest=%.3f° shoulders=%.2f mm head=%.3f° free_arm=%.3f° sole=%.5f m" % [breaths,peak,lift*1000,head_turn,arm_swing,soles])
 check(breaths >= 6 and breaths <= 8,"14 breaths per minute give 6-8 inhales in 30 s: %d" % breaths)
 var angle := profile.breathing_chest_angle
 var wanted_lift := profile.breathing_shoulder_lift*.001
 check(peak > angle*.85 and peak < angle*1.1,"chest opens about %.1f° on the inhale: %.3f°" % [angle,peak])
 check(lift > wanted_lift*.85 and lift < wanted_lift*1.15,"shoulders rise the configured %.1f mm: %.2f mm" % [wanted_lift*1000,lift*1000])
 check(head_turn < angle*.2,"neck keeps the head almost still: %.3f° (limit %.2f°)" % [head_turn,angle*.2])
 check(arm_swing < .3,"free arms keep hanging: %.3f°" % arm_swing)
 check(soles < .001,"soles stay on the floor: %.5f m" % soles)

 profile.idle_breathing_enabled = false
 idle(1.0)
 var off_tilt := rad_to_deg(chest().angle_to(base_chest))
 var off_shoulder := absf(shoulder_height()-base_shoulder)
 check(off_tilt < .02 and off_shoulder < .0002,"switch returns the previous stance: %.4f° · %.3f mm" % [off_tilt,off_shoulder*1000])

 profile.idle_breathing_enabled = true
 var rest: Array = measure(7.5,base_chest)
 for i in frames(4.0): model.animate("sprint",fposmod(i*DT*1.6,1.0),1.0,DT)
 var filled: float = model.breath_exertion
 check(filled > .99,"sprint fills the shortness of breath: %.2f" % filled)
 idle(.5)
 var tired: Array = measure(7.5,base_chest)
 var rest_depth: float = rest[2]-rest[1]
 var tired_depth: float = tired[2]-tired[1]
 print("IDLE_BREATHING exertion rest=%.2f cycles %.2f° · after sprint=%.2f cycles %.2f°" % [rest[0],rest_depth,tired[0],tired_depth])
 check(tired[0] > rest[0]*1.3,"after a sprint breathing is faster: %.2f vs %.2f cycles" % [tired[0],rest[0]])
 check(tired_depth > rest_depth*1.25,"after a sprint breathing is deeper: %.2f° vs %.2f°" % [tired_depth,rest_depth])
 idle(1.0)
 var calm: float = model.breath_exertion
 check(calm < .001,"breathing calms down within the recovery time: %.3f" % calm)

 var values: Dictionary = profile.as_dictionary()
 check(values.has("idle_breathing_enabled") and values.has("breathing_rate") and values.has("breathing_ads_share"),"breathing values belong to the movement profile")
 values.breathing_rate = 99.0
 var copy := CoreMovementSettings.new()
 copy.apply_values(values)
 check(is_equal_approx(copy.breathing_rate,30.0),"rate is clamped to the slider range: %.1f" % copy.breathing_rate)

 # Living stance: weight shift and sway on the bare model with its own profile.
 var life := CoreMovementSettings.new()
 life.idle_breathing_enabled = false
 life.idle_weight_shift_enabled = false
 life.idle_sway_enabled = false
 life.head_look_enabled = false
 life.weight_shift_interval = 2.0
 life.weight_shift_time = 1.0
 model.breathing_settings = life
 idle(1.0)
 var base_pelvis := world("pelvis")
 var base_feet := feet()
 life.idle_weight_shift_enabled = true
 var shift_peak := 0.0
 var slip := 0.0
 var shift_soles := 0.0
 var sides := 0
 var last_side := 0
 for i in frames(20.0):
  model.animate("idle",0.0,1.0,DT)
  var travel := world("pelvis")-base_pelvis
  shift_peak = maxf(shift_peak,Vector2(travel.x,travel.z).length())
  slip = maxf(slip,feet_slip(base_feet))
  shift_soles = maxf(shift_soles,sole_error())
  var side := 0
  if absf(model.shift_value) > .5: side = 1 if model.shift_value > 0 else -1
  if side != 0 and side != last_side:
   sides += 1
   last_side = side
 print("IDLE_LIFE weight shift peak=%.1f mm sides=%d feet slip=%.2f mm sole=%.5f m" % [shift_peak*1000,sides,slip*1000,shift_soles])
 var amount := life.weight_shift_amount*.01
 check(shift_peak > amount*.5 and shift_peak < amount*1.08,"hips travel up to %.1f cm toward a foot: %.1f mm" % [amount*100,shift_peak*1000])
 check(sides >= 4,"weight goes from foot to foot every few seconds: %d shifts in 20 s" % sides)
 check(slip < .002,"ankles and toes keep their place: %.2f mm" % (slip*1000))
 check(shift_soles < .001,"soles stay on the floor during the shift: %.5f m" % shift_soles)
 life.idle_weight_shift_enabled = false
 idle(1.0)
 var back := world("pelvis").distance_to(base_pelvis)
 check(back < .0005,"weight shift switch returns the hips: %.2f mm" % (back*1000))

 var sway_chest := chest()
 var sway_arm := arm()
 var sway_feet := feet()
 life.idle_sway_enabled = true
 var sway_peak := 0.0
 var sway_arm_turn := 0.0
 var sway_slip := 0.0
 for i in frames(20.0):
  model.animate("idle",0.0,1.0,DT)
  sway_peak = maxf(sway_peak,rad_to_deg(chest().angle_to(sway_chest)))
  sway_arm_turn = maxf(sway_arm_turn,rad_to_deg(arm().angle_to(sway_arm)))
  sway_slip = maxf(sway_slip,feet_slip(sway_feet))
 print("IDLE_LIFE sway chest=%.3f° free_arm=%.3f° feet=%.2f mm" % [sway_peak,sway_arm_turn,sway_slip*1000])
 check(sway_peak > life.idle_sway_angle*.3 and sway_peak < life.idle_sway_angle*1.6,"chest sways about %.2f°: %.3f°" % [life.idle_sway_angle,sway_peak])
 check(sway_arm_turn < .3,"free arms keep hanging under the sway: %.3f°" % sway_arm_turn)
 check(sway_slip < .001,"sway leaves the feet in place: %.2f mm" % (sway_slip*1000))
 life.idle_sway_enabled = false
 idle(1.0)
 var sway_back := rad_to_deg(chest().angle_to(sway_chest))
 check(sway_back < .02,"sway switch returns the chest: %.4f°" % sway_back)
 model.queue_free()
 await process_frame

 # Head look needs a weapon: the real Polygon 3D with built-in defaults; all
 # five profile paths point to a temporary folder.
 var temporary := OS.get_temp_dir().path_join("ubershrike-idle-life-%d" % OS.get_process_id())
 DirAccess.make_dir_recursive_absolute(temporary)
 var scene = load("res://scenes/core/polygon_3d.tscn").instantiate()
 scene.load_user_settings = false
 for key in ["settings_path","shooting_settings_path","camera_settings_path","zombie_settings_path","ragdoll_settings_path"]:
  if key in scene: scene.set(key,temporary.path_join(key+".cfg"))
 root.add_child(scene)
 for i in 10: await physics_frame
 var combat = scene.combat
 var player = scene.player
 var hero = player.model
 for node in [scene,combat,player]:
  node.set_process(false)
  node.set_physics_process(false)
 combat.zombie_settings.movement_enabled = false
 combat.zombie_settings.combat_enabled = false
 combat.gun.tuning.relaxed_carry_3d_enabled = false
 # A shouldered ready stance already lays the head on the sight pitch
 # (player_weapon_pose_3d.aim_head); the look layer is measured on its own.
 combat.gun.tuning.shoulder_fire_3d_enabled = false
 combat.stance_calm = 0
 combat.gun.tuning.recoil_enabled = false
 combat.gun.tuning.sound_enabled = false
 var tuning: CoreMovementSettings = player.tuning
 tuning.idle_breathing_enabled = false
 tuning.idle_weight_shift_enabled = false
 tuning.idle_sway_enabled = false
 tuning.head_look_enabled = false
 player.position = Vector3(-4,0,0)
 scene.camera.position = Vector3(-4,1.2,15)
 scene.camera.look_at(Vector3(-4,1.2,0))
 combat.cursor_active = true
 for degrees in [25.0,-20.0]:
  var target: Vector3 = player.position+Vector3(0,1.4,0)+Vector3(cos(deg_to_rad(degrees)),sin(deg_to_rad(degrees)),0)*3
  tuning.head_look_enabled = false
  for i in frames(1.0):
   combat.cursor_screen = scene.camera.unproject_position(target)
   combat._process(DT)
   player._process(DT)
  var local := head_vector(hero)
  var aim: Vector3 = combat.aim_direction
  var wanted := clampf(rad_to_deg(atan2(aim.y,absf(aim.x))),-tuning.head_look_max_angle,tuning.head_look_max_angle)
  tuning.head_look_enabled = true
  for i in frames(1.0):
   combat.cursor_screen = scene.camera.unproject_position(target)
   combat._process(DT)
   player._process(DT)
  var got := head_pitch(hero,local)
  print("IDLE_LIFE head look aim=%.1f° head=%.2f° (mode %s)" % [wanted,got,player.mode])
  check(absf(got-wanted) < 2.5,"head pitches toward the aim %.1f°: %.2f°" % [wanted,got])
 # Limit and lag: from a level aim to 25° with a 10° limit.
 tuning.head_look_max_angle = 10.0
 var level: Vector3 = player.position+Vector3(3,1.4,0)
 for i in frames(1.0):
  combat.cursor_screen = scene.camera.unproject_position(level)
  combat._process(DT)
  player._process(DT)
 var start: float = hero.look_angle
 var high: Vector3 = player.position+Vector3(0,1.4,0)+Vector3(cos(deg_to_rad(25.0)),sin(deg_to_rad(25.0)),0)*3
 for i in frames(tuning.head_look_lag):
  combat.cursor_screen = scene.camera.unproject_position(high)
  combat._process(DT)
  player._process(DT)
 var share: float = (hero.look_angle-start)/(deg_to_rad(10.0)-start)
 for i in frames(1.0):
  combat.cursor_screen = scene.camera.unproject_position(high)
  combat._process(DT)
  player._process(DT)
 var limited := rad_to_deg(hero.look_angle)
 print("IDLE_LIFE head look lag share=%.2f after %.2f s · limited=%.2f°" % [share,tuning.head_look_lag,limited])
 check(share > .45 and share < .8,"head follows with the configured lag: %.2f of the way" % share)
 check(absf(limited-10.0) < .3,"head look stops at the limit: %.2f°" % limited)
 var values_life: Dictionary = tuning.as_dictionary()
 check(values_life.has("idle_weight_shift_enabled") and values_life.has("idle_sway_angle") and values_life.has("head_look_lag"),"living stance values belong to the movement profile")
 scene.queue_free()
 await process_frame
 for file in DirAccess.get_files_at(temporary): DirAccess.remove_absolute(temporary.path_join(file))
 DirAccess.remove_absolute(temporary)

 print("IDLE_BREATHING_3D checks=%d failures=%d" % [checks,failures])
 quit(int(failures>0))
