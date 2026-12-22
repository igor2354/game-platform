extends Node

const WALK := [preload("res://resources/audio/sofia/walk_a.wav"),preload("res://resources/audio/sofia/walk_b.wav")]
const RUN := [preload("res://resources/audio/sofia/run_a.wav"),preload("res://resources/audio/sofia/run_b.wav")]
const METAL := preload("res://resources/audio/sofia/metal.wav")
const BREATH := [preload("res://resources/audio/sofia/rest.wav"),preload("res://resources/audio/sofia/effort.wav"),preload("res://resources/audio/sofia/sprint.wav")]
var texture_voice := AudioStreamPlayer.new()
var textures := {}
var last_action := ""
var last_surface := ""
var room := AudioEffectReverb.new()
var bus_name: StringName
var probe_left := 0.0
var wet_target := 0.0
var steps := AudioStreamPlayer.new()
var breath := AudioStreamPlayer.new()
var exertion := 0.0
var breath_left := 1.0
var previous_mode := ""
var previous_contact := -1
var previous_position := Vector3.ZERO
var falling := false
var step_count := 0
var fading := false
var breath_age := 0.0
var breath_count := 0
var rng := RandomNumberGenerator.new()

func _ready() -> void:
 preload("res://scripts/ui/sound_mix.gd").setup()
 add_child(texture_voice)
 add_child(foley)
 foley.bus = "Effects"
 for i in 3: ambience.append(make_foley(i))
 for surface in ["soil","mud","wet","stone","wood","metal"]:
  textures[surface] = [texture_layer(surface,0),texture_layer(surface,1),texture_layer(surface,2)]
 bus_name = "Space%d"%get_instance_id()
 AudioServer.add_bus()
 var index := AudioServer.bus_count-1
 AudioServer.set_bus_name(index,bus_name)
 AudioServer.set_bus_send(index,"Effects")
 room.dry = 1
 room.wet = 0
 AudioServer.add_bus_effect(index,room)
 for voice in [steps,texture_voice,breath]: voice.bus = "Effects"
 var audio = get_parent().combat.gun.audio
 for kind in audio.voices:
  audio.voices[kind].bus = bus_name if kind=="shot" else &"Effects"
 audio.inspect_audio.bus = "Effects"
 add_child(steps)
 add_child(breath)
 process_physics_priority = 22
 previous_position = get_parent().player.global_position

func _physics_process(dt: float) -> void:
 var stage = get_parent()
 var p = stage.player
 var gun = stage.combat.gun
 var cfg = gun.tuning
 foley.stream_paused = stage.paused
 texture_voice.stream_paused = stage.paused
 steps.stream_paused = stage.paused
 breath.stream_paused = stage.paused
 if stage.paused: return
 update_space(p,dt)
 foley_left -= dt
 if foley_left<=0:
  foley_left = rng.randf_range(5,13)
  foley.stream = ambience[2 if wet_target>.1 else rng.randi_range(0,1)]
  foley.volume_db = rng.randf_range(-32,-26)
  foley.pitch_scale = rng.randf_range(.85,1.08)
  foley.play()
 var delta: Vector3 = p.global_position-previous_position
 previous_position = p.global_position
 if not cfg.player_steps_enabled or p.health<=0: steps.stop()
 if not cfg.player_breath_enabled or p.health<=0: breath.stop()
 if p.health<=0 or delta.length_squared()>1:
  breath.stop()
  steps.stop()
  texture_voice.stop()
  last_action = ""
  previous_mode = ""
  falling = false
  exertion = 0
  breath_left = 1
  return
 if not cfg.player_steps_enabled: texture_voice.stop()
 var mode: String = p.visual_mode
 var grounded: bool = p.is_on_floor() and not p.climbing and not p.model.death_ragdoll.active and not p.medium.swimming
 var rung: bool = p.climbing and mode=="climb" and absf(delta.y)>.0001
 var moving: bool = rung or (grounded and absf(delta.x)>.0001 and mode in ["crouch_walk","walk","run","sprint"])
 # The running clip has two gait cycles. Walk and sprint have one.
 var contact := floori(p.visual_phase*(4 if mode=="run" else 2))
 var landing: bool = grounded and falling
 if cfg.player_steps_enabled and (landing or (moving and previous_mode==mode and previous_contact!=contact)):
  last_surface = "metal"
  if not rung:
   var at: Vector3 = p.global_position
   var floor_hit: Dictionary = p.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(at+Vector3.UP*.15,at-Vector3.UP*.20,1|8))
   last_surface = surface_at(stage,floor_hit)
  var quick := landing or mode in ["run","sprint"]
  var bank: Array = RUN if quick else WALK
  steps.stream = METAL if last_surface=="metal" else bank[rng.randi_range(0,1)]
  steps.volume_db = cfg.player_steps_db - 4 + (2 if landing else -11 if p.crouching else 0 if quick else -4)+rng.randf_range(-2,1)
  steps.pitch_scale = gun.audio.time_pitch()*rng.randf_range(.97,1.03)
  steps.play(rng.randf_range(0,.012))
  texture_voice.stream = textures[last_surface][rng.randi_range(0,2)]
  texture_voice.volume_db = steps.volume_db+rng.randf_range(-14,-10)
  texture_voice.pitch_scale = gun.audio.time_pitch()*rng.randf_range(.96,1.04)
  texture_voice.play()
  step_count += 1
 previous_contact = contact
 previous_mode = mode if moving else ""
 falling = not grounded and not p.climbing and p.velocity.y < -1.7
 var action := "slide" if p.slide_left>0 else "vault" if p.parkour.active else "jump" if mode=="jump" else "ladder" if rung else "sprint" if moving and mode=="sprint" else "run" if moving and mode=="run" else "rest"
 var load_level: float = {"sprint":1.0,"run":.68,"ladder":.55,"vault":.65,"jump":.45,"slide":.35,"rest":0.0}[action]
 var tau: float = (.95 if action=="sprint" else cfg.breathing_rise) if load_level>exertion else cfg.breathing_recovery
 exertion = lerpf(exertion,load_level,1-exp(-dt/tau))
 var accent := action in ["slide","vault","jump"]
 if action!=last_action:
  if action=="run" or accent or last_action in ["run","slide","vault","jump"]:
   fading = breath.playing
   breath_left = .0 if accent else .32
  elif action=="sprint" and exertion<.3:
   breath_left = minf(.7,breath_left)
  last_action = action
 breath_left -= dt
 if not cfg.player_breath_enabled: return
 if fading:
  breath.volume_db = move_toward(breath.volume_db,-70,dt*320)
  if breath.volume_db<=-69 or not breath.playing:
   breath.stop()
   fading = false
  else: return
 if action=="run": return
 var gain: float = cfg.player_breath_db+lerpf(-32,-9,smoothstep(.02,.9,exertion))
 if accent: gain = cfg.player_breath_db-16
 if breath.playing:
  if breath.stream==BREATH[0]:
   # The second half of the source recording peaks much louder than the inhale.
   gain -= 7*smoothstep(.67,.85,breath.get_playback_position())
  breath_age += dt
  var left := (breath.stream.get_length()-breath.get_playback_position())/maxf(.1,breath.pitch_scale)
  var envelope := smoothstep(0,.22,breath_age)*smoothstep(0,.26,left)
  breath.volume_db = lerpf(breath.volume_db,maxf(-72,gain+linear_to_db(maxf(.001,envelope))),1-exp(-dt*18))
 elif breath_left<=0:
  var intensity := 1 if accent else 2 if exertion>rng.randf_range(.69,.81) else 1 if exertion>rng.randf_range(.29,.44) else 0
  breath.stream = BREATH[intensity]
  var pitch := lerpf(.94,1.04,exertion)*rng.randf_range(.98,1.02)
  if accent: pitch = .91 if action=="slide" else 1.08
  breath.pitch_scale = gun.audio.time_pitch()*pitch
  breath_age = 0
  breath.volume_db = -72
  breath.play()
  breath_count += 1
  # The effort recording is shorter than the sprint recording. Schedule
  # the onset from exertion so a harder run never slows the rhythm.
  var cycle := lerpf(2.64,1.14,exertion)*rng.randf_range(.96,1.04)
  breath_left = INF if accent else maxf(cycle,breath.stream.get_length()/pitch)

func surface_at(stage,hit: Dictionary) -> String:
 if hit.is_empty(): return "stone"
 for pad in stage.geometry.foot_pads:
  if pad.rect.has_point(Vector2(hit.position.x*stage.geometry.U,760-hit.position.y*stage.geometry.U)): return pad.surface
 var tag: String = hit.collider.get_meta("foot_surface","")
 if textures.has(tag): return tag
 if "kind" in hit.collider and hit.collider is RigidBody3D: return "wood" if hit.collider.kind==preload("res://scripts/core/world_prop_3d.gd").Kind.CRATE else "metal"
 return ["soil","soil","mud","stone","wood","metal"][clampi(hit.collider.get_meta("terra_material",3),0,5)]

# One short contact layer per sole strike, cached outside the movement loop.
func texture_layer(surface: String,variant: int) -> AudioStreamWAV:
 var tone: float = {"soil":78,"mud":58,"wet":330,"stone":190,"wood":115,"metal":690}[surface]
 var data := PackedByteArray()
 data.resize(9600)
 var low := 0.0
 for i in 4800:
  var t := i/16000.0
  var noise := rng.randf_range(-1,1)
  low = lerpf(low,noise,.12)
  var sample := low*1.6
  if surface in ["wet","soil","mud"]:
   sample += noise*(.45 if surface=="wet" else .18)*absf(sin(t*(130+variant*21)))
  else:
   sample += .42*sin(TAU*t*tone*(1+.05*variant))+.21*sin(TAU*t*tone*2.39)
  data.encode_s16(i*2,roundi(4400*clampf(sample,-1,1)*smoothstep(0,.006,t)*exp(-t*(17+variant*4))))
 var clip := AudioStreamWAV.new()
 clip.mix_rate = 16000
 clip.format = AudioStreamWAV.FORMAT_16_BITS
 clip.data = data
 return clip

func update_space(p,dt: float) -> void:
 probe_left -= dt
 if probe_left<=0:
  probe_left = .25
  var at: Vector3 = p.global_position+Vector3.UP*1.2
  var space: PhysicsDirectSpaceState3D = p.get_world_3d().direct_space_state
  var ceiling := space.intersect_ray(PhysicsRayQueryParameters3D.create(at,at+Vector3.UP*6,1))
  wet_target = 0
  if not ceiling.is_empty():
   var span := 0.0
   var walls := 0
   for side in [Vector3.LEFT,Vector3.RIGHT]:
    var wall := space.intersect_ray(PhysicsRayQueryParameters3D.create(at,at+side*12,1))
    if not wall.is_empty(): walls += 1
    span += at.distance_to(wall.position) if not wall.is_empty() else 12.0
   room.room_size = .85 if span>13 else .38
   room.predelay_msec = 55 if span>13 else 14
   if walls==2: wet_target = .13 if span>13 else .075
 var cfg = get_parent().combat.gun.tuning
 room.wet = lerpf(room.wet,wet_target*cfg.room_audio_mix,1-exp(-dt*5)) if cfg.room_audio_enabled and wet_target>0 else 0.0

func _exit_tree() -> void:
 for player in [steps,texture_voice,breath,foley]: player.stop()
 var index := AudioServer.get_bus_index(bus_name)
 if index>0: AudioServer.remove_bus(index)

var foley := AudioStreamPlayer.new()
var foley_left := 2.0
var ambience: Array[AudioStreamWAV] = []

# Filtered leaf movement, a wind gust or a settling beam under cover.
func make_foley(kind: int) -> AudioStreamWAV:
 var bytes := PackedByteArray()
 bytes.resize(64000)
 var wind := 0.0
 var soft := 0.0
 for i in 32000:
  var t := i/16000.0
  wind = lerpf(wind,rng.randf_range(-1,1),.065)
  soft = lerpf(soft,wind,.12)
  var sample := soft*3.0
  if kind==0: sample = (wind-soft)*(.9+.7*sin(t*31))
  if kind==2: sample = sin(TAU*(146*t+13*sin(t*3)))*.21*exp(-t*1.7)+wind*.35
  bytes.encode_s16(i*2,roundi(25000*clampf(sample,-1,1)*pow(sin(PI*t*.5),2)))
 var result := AudioStreamWAV.new()
 result.mix_rate = 16000
 result.format = AudioStreamWAV.FORMAT_16_BITS
 result.data = bytes
 return result
