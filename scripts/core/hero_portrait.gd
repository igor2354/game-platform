extends HBoxContainer
const SHEET = preload("res://resources/core/sofia_3d/expressions.png")
const EXTRA = preload("res://resources/core/sofia_3d/expressions_extra.png")
var stage
var face := TextureRect.new()
var thought := Label.new()
var marker := Label.new()
var atlas := AtlasTexture.new()
var timer := 0.0
var cooldown := 0.0
var scan := 0.0
var condition := -1
var expression_left := 0.0
var last_line := ""
var last_health := -1.0
var rng := RandomNumberGenerator.new()

func _ready() -> void:
 name = "HeroPortrait"
 mouse_filter = Control.MOUSE_FILTER_IGNORE
 atlas.atlas = SHEET
 face.texture = atlas
 face.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
 face.custom_minimum_size = Vector2(96,106)
 face.mouse_filter = Control.MOUSE_FILTER_IGNORE
 add_child(face)
 thought.custom_minimum_size.x = 280
 thought.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
 marker.text = "  • • •  "
 var bubble := StyleBoxFlat.new()
 bubble.bg_color = Color("10191def")
 bubble.border_color = Color("dfbb77")
 bubble.set_corner_radius_all(10)
 bubble.set_border_width_all(1)
 marker.add_theme_stylebox_override("normal",bubble)
 var tail := Polygon2D.new()
 tail.color = bubble.border_color
 tail.polygon = PackedVector2Array([Vector2(12,0),Vector2(22,0),Vector2(14,7)])
 marker.add_child(tail)
 marker.resized.connect(func(): tail.position.y = marker.size.y-1)
 marker.add_theme_font_size_override("font_size",17)
 marker.add_theme_color_override("font_color",Color("ffdb83"))
 for item in [thought,marker]:
  item.mouse_filter = Control.MOUSE_FILTER_IGNORE
  item.add_theme_constant_override("outline_size",6)
  item.add_theme_color_override("font_outline_color",Color("101619"))
  get_parent().add_child.call_deferred(item)
 expression(0)

func expression(index: int) -> void:
 atlas.atlas = EXTRA if index>=8 else SHEET
 if index>=8:
  atlas.region = Rect2(59+(index%4)*390,2+floori((index-8)/4.0)*452,368,430)
 else: atlas.region = Rect2(26+(index%4)*409,15+floori(index/4.0)*453,396,437)
 expression_left = rng.randf_range(6,12)

func say(line: String,index := 2) -> void:
 if last_line==line:
  line = {"Чёрт! Задело…":"Жить буду.", "Надо перевязаться…":"Где же аптечка?", "Только бы не окружили.":"Надо выбираться из кольца.", "Этот гудок собрал всю округу!":"Сколько же вас тут…", "Двое. По одному, твари!":"Один за другим…", "Сверху будет виднее.":"Только не сорваться.", "Нужно отдышаться…":"Дай мне секунду…", "Ну и время для перезарядки…":"Счёт на патроны."}.get(line,line)
 last_line = line
 thought.text = line
 timer = 4
 cooldown = 18
 expression(13 if line in ["Нужно отдышаться…","Дай мне секунду…"] else 14 if index==5 and rng.randf()>.5 else index)

func _process(dt: float) -> void:
 if not marker.is_inside_tree(): return
 if stage.game_hud.editing:
  marker.hide()
  return
 if stage.paused: return
 timer -= dt
 cooldown -= dt
 scan -= dt
 expression_left -= dt
 marker.visible = timer>0
 if marker.visible:
  var at: Vector2 = stage.camera.unproject_position(stage.player.global_position+Vector3.UP*(stage.player.height+.2))
  marker.visible = stage.get_viewport().get_visible_rect().has_point(at)
  marker.set_meta("anchor",at-marker.size*.5)
  marker.self_modulate.a = .75+.25*sin(timer*8)
 else: thought.text = ""
 if scan>0: return
 scan = .2
 var ratio: float = stage.player.health/stage.player.maximum_health()
 var next := 3 if ratio<=0 else 2 if ratio<.3 else 1 if ratio<.65 else 0
 if next!=condition or (expression_left<=0 and timer<=0):
  condition = next
  expression(15 if next==3 else [15,6].pick_random() if next==2 else [12,3,14].pick_random() if next==1 else [0,4,7,1,8,9,10,11].pick_random())
 var hurt := last_health>ratio
 last_health = ratio
 if condition==3:
  timer = 0
  thought.text = ""
  return
 if cooldown>0: return
 var gun = stage.combat.gun
 var nearby := 0
 for enemy in stage.combat.enemies:
  if is_instance_valid(enemy) and enemy.health>0 and enemy.global_position.distance_squared_to(stage.player.global_position)<49: nearby += 1
 if hurt: say("Чёрт! Задело…",5)
 elif not gun.unarmed and not gun.unknown.has(gun.weapon_id) and gun.magazine<=3 and not stage.combat.holstered and nearby>0:
  say("Пусто. Надо уходить!" if gun.reserve==0 and gun.magazine==0 else "Ну и время для перезарядки…",3)
 elif condition==2: say("Надо перевязаться…",6)
 elif nearby>=3: say("Только бы не окружили.",3)
 elif nearby==2: say("Двое. По одному, твари!",5)
 elif stage.player.climbing: say("Сверху будет виднее.",4)
 elif stage.player.sprinting and stage.player.reserve<.24: say("Нужно отдышаться…",6)
 elif "story" in stage and is_instance_valid(stage.story) and stage.story.get("defense_active")==true:
  say("Этот гудок собрал всю округу!",1)
