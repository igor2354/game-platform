extends RefCounted

const PATH := "user://sound_mix.cfg"
const CHANNELS := {"Effects":"Эффекты", "Voices":"Разговоры и голоса", "Music":"Музыка"}

static func setup() -> void:
 var cfg := ConfigFile.new()
 cfg.load(PATH)
 for key in CHANNELS:
  if AudioServer.get_bus_index(key)>=0: continue
  AudioServer.add_bus()
  AudioServer.set_bus_name(AudioServer.bus_count-1,key)
  set_gain(key,clampf(float(cfg.get_value("mix",key,1.0)),0,1))

static func set_gain(key: String,value: float) -> void:
 var index := AudioServer.get_bus_index(key)
 AudioServer.set_bus_mute(index,value<=0)
 AudioServer.set_bus_volume_db(index,linear_to_db(maxf(.0001,value)))

static func add_page(tabs: TabContainer) -> void:
 setup()
 var page := VBoxContainer.new()
 page.name = "Звук"
 page.add_theme_constant_override("separation",18)
 tabs.add_child(page)
 for channel in CHANNELS:
  var row := HBoxContainer.new()
  page.add_child(row)
  var label := Label.new()
  label.custom_minimum_size.x = 215
  label.text = CHANNELS[channel]
  row.add_child(label)
  var slider := HSlider.new()
  slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
  var percent := Label.new()
  percent.custom_minimum_size.x = 68
  row.add_child(slider)
  row.add_child(percent)
  var index := AudioServer.get_bus_index(channel)
  slider.value = 0 if AudioServer.is_bus_mute(index) else roundf(db_to_linear(AudioServer.get_bus_volume_db(index))*100)
  percent.text = "%d %%"%slider.value
  slider.value_changed.connect(func(value):
   percent.text = "%d %%"%value
   set_gain(channel,value*.01)
   var cfg := ConfigFile.new()
   cfg.load(PATH)
   cfg.set_value("mix",channel,value*.01)
   if cfg.save(PATH)!=OK: percent.text = "Ошибка записи")
