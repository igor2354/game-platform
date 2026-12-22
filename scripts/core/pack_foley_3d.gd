extends Node

var clips := {}
var rng := RandomNumberGenerator.new()
var voices := []
var index := 0

func _ready() -> void:
 process_mode = Node.PROCESS_MODE_ALWAYS
 for i in 4:
  var voice := AudioStreamPlayer.new()
  voice.bus = "Effects"
  add_child(voice)
  voices.append(voice)
 for kind in ["bag","search","take","wrap","tear","turn"]:
  clips[kind] = synth(kind)
 clips["equip"] = preload("res://resources/audio/weapons/stg_reload_bolt.wav")
 clips["metal"] = preload("res://resources/audio/weapons/stg_reload_in.wav")

func play(kind:String) -> void:
 var voice:AudioStreamPlayer = voices[index]
 index = (index+1)%voices.size()
 voice.stream = clips[kind]
 voice.pitch_scale = rng.randf_range(.96,1.04)
 voice.volume_db = -18 if kind in ["equip","metal"] else -12
 voice.play()

func synth(kind:String) -> AudioStreamWAV:
 var length:float = {"bag":.48,"search":.62,"take":.18,"wrap":.68,"tear":.26,"turn":.14}[kind]
 var stream := AudioStreamWAV.new()
 stream.mix_rate = 22050
 stream.format = AudioStreamWAV.FORMAT_16_BITS
 var data := PackedByteArray()
 var samples := int(length*stream.mix_rate)
 data.resize(samples*2)
 var low := 0.0
 var mid := 0.0
 for i in samples:
  var x := float(i)/samples
  var t := x*length
  var n := rng.randf_range(-1,1)
  mid += (.64 if kind=="tear" else .28)*(n-mid)
  low += (mid-low)*.065
  var env := pow(sin(x*PI),1.5)
  var grain := sin(t*TAU*(96 if kind=="tear" else 7))
  var sample := (mid-low+.75*low)*env*(.44+.31*grain)
  if kind=="bag": sample += .14*sin(t*TAU*820)*exp(-absf(x-.76)*80)
  if kind in ["take","turn"]: sample += .28*sin(t*TAU*(220 if kind=="take" else 430))*exp(-x*16)
  data.encode_s16(i*2,int(clampf(sample,-1,1)*32760))
 stream.data = data
 return stream
