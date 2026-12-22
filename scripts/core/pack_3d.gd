extends "res://scripts/core/pack_storage_3d.gd"

const INPUT = preload("res://scripts/ui/control_bindings.gd")
var sorted_by_name := false
var grid := Control.new()
var selection := ""
var vicinity := VBoxContainer.new()
var prior_holster := false
var previous_health := 0.0
var discard := false
const PAPER := preload("res://resources/core/inventory/card.png")
const ART := preload("res://resources/core/inventory/items.png")
const REGIONS := {
 "scrap":Rect2(12,58,345,395),"watch":Rect2(380,10,343,440),
 "kit":Rect2(740,40,486,402),"med":Rect2(1240,34,425,411),
 "radio":Rect2(345,457,374,461),"loot":Rect2(737,480,250,416)
}
const INK := Color("231911")
const RED := Color("650c19")
var frame := Control.new()
var board := TextureRect.new()
var typeface := FontVariation.new()
var cutout := ShaderMaterial.new()

func _ready() -> void:
 stage = get_parent()
 add_child(foley)
 stage.combat.loadout.equipped.connect(func():
  stage.game_hud.cartridges.clear_memory()
  foley.play("equip"))
 stage.add_child(search_layer)
 search_layer.layer = 82
 search_layer.add_child(strip)
 strip.add_child(search_caption)
 strip.add_child(countdown)
 strip.hide()
 process_mode = Node.PROCESS_MODE_ALWAYS
 layer = 81
 hide()
 var veil := ColorRect.new()
 veil.color = Color("090e1288")
 veil.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
 add_child(veil)
 frame.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
 add_child(frame)
 board.texture = PAPER
 frame.add_child(board)
 board.size = PAPER.get_size()
 typeface.base_font = ThemeDB.fallback_font
 typeface.variation_embolden = .95
 typeface.variation_transform = Transform2D(Vector2(.79,0),Vector2.DOWN,Vector2.ZERO)
 cutout.shader = Shader.new()
 cutout.shader.code = """shader_type canvas_item;
 void fragment(){
  vec4 c = texture(TEXTURE,UV);
  float warm = max(c.r-c.b,c.g-c.b);
  c.a *= smoothstep(0.0,0.036,warm) + (1.0-smoothstep(0.0,0.036,warm))*smoothstep(0.18,0.28,c.r);
  COLOR = c;
 }"""
 place(board,grid,Rect2(0,0,1672,941))
 grid.mouse_filter = Control.MOUSE_FILTER_IGNORE
 var scroll := ScrollContainer.new()
 scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
 place(board,scroll,Rect2(1358,154,275,374))
 vicinity.size_flags_horizontal = Control.SIZE_EXPAND_FILL
 vicinity.add_theme_constant_override("separation",10)
 scroll.add_child(vicinity)
 frame.resized.connect(fit_panel)
 fit_panel()

func fit_panel() -> void:
 board.scale = Vector2.ONE*minf(frame.size.x/1672,frame.size.y/941)*.81
 board.position = (frame.size-board.size*board.scale)*.5

func place(parent:Control,node:Control,rect:Rect2) -> void:
 parent.add_child(node)
 node.position = rect.position
 node.size = rect.size

func caption(parent:Control,value:String,rect:Rect2,px:int,color:=INK) -> Label:
 var label := Label.new()
 label.text = value
 label.mouse_filter = Control.MOUSE_FILTER_IGNORE
 label.add_theme_font_override("font",typeface)
 label.add_theme_font_size_override("font_size",px)
 label.add_theme_color_override("font_color",color)
 label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
 label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
 label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
 place(parent,label,rect)
 return label

func picture(parent:Control,tex:Texture2D,rect:Rect2) -> TextureRect:
 var image := TextureRect.new()
 image.texture = tex
 image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
 image.mouse_filter = Control.MOUSE_FILTER_IGNORE
 place(parent,image,rect)
 return image

func atlas(source:Texture2D,region:Rect2) -> AtlasTexture:
 var tex := AtlasTexture.new()
 tex.atlas = source
 tex.region = region
 tex.filter_clip = true
 return tex

func icon(parent:Control,id:String,rect:Rect2) -> void:
 if id.begins_with("ammo:") or id in ["part","grenade","knife","tools"]:
  var symbol = preload("res://scripts/core/pack_symbol_3d.gd").new()
  symbol.kind = id
  symbol.mouse_filter = Control.MOUSE_FILTER_IGNORE
  place(parent,symbol,rect)
  return
 id = model(id)
 var art:Texture2D
 if REGIONS.has(id): art = atlas(ART,REGIONS[id])
 else: art = load("res://resources/core/inventory/"+id+".png")
 if id=="m1911": art = atlas(art,Rect2(30,40,373,238))
 if id=="svt": art = atlas(art,Rect2(14,82,740,118))
 if id=="mp40": art = atlas(art,Rect2(15,10,738,262))
 if id=="stg44": art = atlas(art,Rect2(23,5,721,272))
 var image := picture(parent,art,rect)
 image.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
 if REGIONS.has(id): image.material = cutout

func button(parent:Control,rect:Rect2,callback:Callable,border:=0) -> Button:
 var btn := Button.new()
 btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
 for state in ["normal","disabled","focus","hover","pressed"]:
  var style := StyleBoxFlat.new()
  style.bg_color = Color("66081519") if state in ["hover","pressed"] else Color.TRANSPARENT
  style.border_color = RED if border>3 or state=="focus" else INK
  style.set_border_width_all(border)
  style.set_content_margin_all(0)
  btn.add_theme_stylebox_override(state,style)
 btn.pressed.connect(callback)
 place(parent,btn,rect)
 return btn

func _input(event: InputEvent) -> void:
 if not event.is_pressed() or event.is_echo(): return
 if visible and (sorting>0 or (unpacking and examining!="")):
  if event.is_action_pressed("core_pause") or event.is_action_pressed("core_inventory"): close()
  get_viewport().set_input_as_handled()
  return
 if visible and event is InputEventKey and event.keycode==KEY_R:
  if get_viewport().gui_is_dragging(): drag_turn = not drag_turn
  elif layout.cells.has(selection) and layout.span(selection)>1: turn(selection)
  get_viewport().set_input_as_handled()
  return
 if visible and is_instance_valid(focus_card):
  if event.is_action_pressed("core_pause") or event is InputEventMouseButton:
   dismiss()
   get_viewport().set_input_as_handled()
  return
 if visible and is_instance_valid(menu):
  if event.is_action_pressed("core_pause"):
   dismiss()
   get_viewport().set_input_as_handled()
   return
  if event is InputEventMouseButton and not menu.get_global_rect().has_point(event.position): dismiss()
 if not visible and event.is_action_pressed("core_heal") and not medicine.is_empty() and stage.player.health<stage.player.maximum_health():
  begin_action("heal")
  get_viewport().set_input_as_handled()
  return
 if not visible and event.is_action_pressed("core_interact") and not stage.combat.slot_switch_blocked():
  var key := closest_ammo()
  if key!="":
   if room(ground[key].id)>0: foley.play("metal")
   take_rounds(key)
   get_viewport().set_input_as_handled()
   return
  for drop in near_drops():
   search(drop)
   get_viewport().set_input_as_handled()
   return
  var body := other_body()
  if body!="":
   search(body)
   get_viewport().set_input_as_handled()
   return
 if not visible and stage.player.field_action!="" and not stage.paused and event.is_action_pressed("core_pause"):
  finish_action()
  get_viewport().set_input_as_handled()
  return
 if visible:
  if event.is_action_pressed("core_pause") or event.is_action_pressed("core_inventory"):
   get_viewport().set_input_as_handled()
   close()
  elif event is InputEventKey and event.keycode!=KEY_ENTER and event.keycode!=KEY_SPACE:
   get_viewport().set_input_as_handled()
 elif event.is_action_pressed("core_inventory") and not stage.combat.slot_switch_blocked() and stage.combat.gun.reload_left<=0:
  get_viewport().set_input_as_handled()
  open()

var foley = preload("res://scripts/core/pack_foley_3d.gd").new()
var target_key := ""
var approach_left := 0.0
var sorting := 0.0
var sort_length := 0.0
var sort_bar:ProgressBar
var heal_cue := false
var focus_card:PanelContainer
var narration:Label
var drag_turn := false

var search_layer := CanvasLayer.new()
var strip := VBoxContainer.new()
var search_caption := Label.new()
var countdown := ProgressBar.new()

func container_key(key:String) -> bool:
 if key.begins_with("body:"): return true
 var story = stage.get("story")
 return is_instance_valid(story) and story.has_method("surroundings") and stage.geometry.markers.has(key) and stage.geometry.markers[key].kind=="loot"

func search(key:String) -> void:
 var p = stage.player
 if not p.is_on_floor() or p.climbing or p.parkour.active or p.slide_left>0 or p.dash_left>0 or p.get_up_left>0 or p.mode=="kick" or is_instance_valid(stage.props_3d.grabbed):
  if visible:
   message = "Для обыска остановитесь на земле"
   refresh()
  return
 examining = ""
 if key not in nearby(): return
 if visible:
  dismiss()
  release_pockets()
  finish_action()
  stage.resume_game()
  hide()
 target_key = key
 begin_action("search")
 if stage.player.field_action!="search":
  target_key = ""
  return
 strip.position = get_viewport().get_visible_rect().size*Vector2(.73,.38)
 strip.custom_minimum_size.x = get_viewport().get_visible_rect().size.x*.19
 countdown.value = 100
 search_caption.text = "Обыск" if container_key(key) else "Осмотр"
 strip.show()
 var point:Vector3
 if key.begins_with("body:"):
  point = stage.body_loot.bodies[key.trim_prefix("body:")].get_node("ZombieVisual").ragdoll.bodies[0].global_position
 elif ground.has(key): point = ground[key].node.global_position
 else: point = stage.story.holders[key].global_position
 var offset:float = point.x-stage.player.global_position.x
 if absf(offset)>.55:
  var ahead:Vector3 = p.global_position+Vector3(signf(offset)*(absf(offset)-.38),.25,0)
  var ray := PhysicsRayQueryParameters3D.create(ahead,ahead-Vector3.UP*.62,p.collision_mask,[p.get_rid()])
  if p.get_world_3d().direct_space_state.intersect_ray(ray).is_empty():
   finish_action()
   return
  stage.player.search_x = point.x-signf(offset)*.38
  stage.player.field_action = "approach"
  approach_left = 1.3
  search_caption.text = "Подхожу…"
 else: foley.play("search")

func begin_action(kind: String) -> void:
 var p = stage.player
 if kind=="heal" and (medicine.is_empty() or med_cooldown_left>0 or p.heal_preview>0 or p.health>=p.maximum_health()): return
 if stage.combat.slot_switch_blocked() or stage.combat.gun.reload_left>0 or stage.paused or get_tree().paused: return
 if not p.is_on_floor() or p.climbing or p.parkour.active or p.slide_left>0 or p.dash_left>0 or p.get_up_left>0 or p.mode=="kick" or is_instance_valid(stage.props_3d.grabbed): return
 prior_holster = stage.combat.holstered
 previous_health = p.health
 stage.combat.cancel_inspection()
 stage.combat.holstered = true
 p.field_action = kind
 p.field_phase = 0.0
 heal_cue = false
 if kind=="heal": foley.play("tear")
 message = ""

func finish_action() -> void:
 strip.hide()
 if stage.player.field_action=="": return
 if stage.player.field_action=="heal": stage.player.heal_preview = 0
 stage.player.field_action = ""
 stage.combat.holstered = prior_holster
 target_key = ""

func _physics_process(dt: float) -> void:
 var p = stage.player
 if stage.paused or visible: return
 if stage.bullet_time_actions.grabbing: return
 update_drops(dt)
 med_cooldown_left = maxf(0,med_cooldown_left-dt)
 var heal_dt := maxf(0,dt-med_delay_left)
 med_delay_left = maxf(0,med_delay_left-dt)
 if p.health<=0: p.heal_preview = 0
 if p.field_action!="heal" and p.heal_preview>0 and med_delay_left<=0:
  var amount := minf(p.heal_preview,p.tuning.heal_rate*heal_dt)
  p.set_current_health(p.health+amount)
  p.heal_preview = clampf(p.heal_preview-amount,0,p.maximum_health()-p.health)
 if p.field_action=="": return
 if p.health<previous_health or p.health<=0 or not p.is_on_floor() or p.model.death_ragdoll.active:
  finish_action()
  return
 if p.field_action=="approach":
  approach_left -= dt
  if absf(p.search_x-p.global_position.x)<.05:
   p.field_action = "search"
   search_caption.text = "Обыск" if container_key(target_key) else "Осмотр"
   foley.play("search")
  elif approach_left<=0: finish_action()
  return
 var heal:bool = p.field_action=="heal"
 p.field_phase = minf(1,p.field_phase+dt/(p.tuning.med_use_time if heal else p.tuning.pack_search_seconds))
 if heal: p.heal_preview = minf(dose(med_grade("")),p.maximum_health()-p.health)*p.field_phase
 if not heal: countdown.value = 100*(1-p.field_phase)
 if not heal_cue and p.field_phase>.43:
  heal_cue = true
  foley.play("wrap" if heal else "bag")
 if p.field_phase<1: return
 if not heal:
  if target_key!="" and target_key not in nearby():
   finish_action()
   return
  if target_key.begins_with("body:"):
   var key := target_key.trim_prefix("body:")
   var loot = stage.body_loot
   var actor = loot.bodies[key]
   if actor.revival_pending and not actor.has_meta("grab_roll"):
    actor.set_meta("grab_roll",true)
    if randf()*100<actor.tuning.search_grab and stage.bullet_time_actions.grab(actor):
     strip.hide()
     return
   if loot.contents(key).is_empty():
    loot.searched[key] = true
    message = "Карманы пусты"
  if container_key(target_key): opened[target_key] = true
  var empty := message=="Карманы пусты"
  open()
  if empty:
   message = "Карманы пусты"
   refresh()
 else:
  var story = stage.get("story")
  var pending:float = p.heal_preview
  finish_action()
  if pending>0 and not medicine.is_empty():
   medicine.pop_front()
   p.medic_experience += 1
   p.heal_preview = pending
   med_delay_left = p.tuning.med_delay
   med_cooldown_left = p.tuning.med_cooldown
   if is_instance_valid(story) and story.has_method("inventory_hud"): story._refresh()

func open() -> void:
 strip.hide()
 if stage.paused or get_tree().paused: return
 stage.props_3d.cancel_grab_key()
 stage.bullet_time.cancel()
 stage.game_hud.extra.use.hide()
 stage.paused = true
 get_tree().paused = true
 Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
 discard = false
 message = ""
 foley.play("bag")
 show()
 refresh()

func close() -> void:
 release_pockets()
 unpacking = false
 examining = ""
 sorting = 0
 dismiss()
 finish_action()
 hide()
 stage.resume_game()

func start_sort() -> void:
 if sorting>0: return
 examining = ""
 dismiss()
 var tuning = stage.player.tuning
 sort_length = .45+tuning.pack_sort_seconds*entries().size() if tuning.pack_sort_timer else .001
 sorting = sort_length
 foley.play("search")
 refresh()

var menu:PanelContainer
var examining := ""
var examined_source := ""
var elapsed := 0.0
var timer_bar:ProgressBar
var study_length := 0.0
var deep := false
var inspect_key := ""

func ammo(id:String) -> String:
 var data := weapon_data(id,"")
 return "%s / %d"%[str(int(data.mag)) if data.known else "?",rounds(id,"reserve")]

func dismiss() -> void:
 for widget in [menu,focus_card]:
  if is_instance_valid(widget):
   widget.hide()
   widget.queue_free()
 menu = null
 focus_card = null
 narration = null

var unpacking := false

func unpack_source(key:String,source:String) -> bool:
 if source=="": return open_box(key)
 if source not in nearby(): return false
 var data:Dictionary = ground.get(source,finds.get(source,{}))
 if not data.get("sealed",false) or ammo_symbol(data)!=key or room(data.id)<data.rounds: return false
 if ground.has(source):
  add_rounds(data.id,int(data.rounds))
  consume_ground(source)
  return true
 data.sealed = false
 var taken:bool = stage.story.take_loot(source)
 data.sealed = true
 return taken

func start_unpack(key:String,source:String="") -> void:
 if source=="" and not sealed.has(key): return
 dismiss()
 examining = key
 examined_source = source
 unpacking = true
 elapsed = 0
 study_length = stage.player.tuning.unpack_time
 message = "Вскрываю пачку…"
 foley.play("tear")
 refresh()

func _process(dt:float) -> void:
 if not visible: return
 if is_instance_valid(narration): narration.visible_ratio = minf(1,narration.visible_ratio+dt*.43)
 if sorting>0:
  sorting = maxf(0,sorting-dt)
  sort_bar.value = sorting
  if sorting<=0:
   layout.sync(entries(),capacity(),true)
   message = "Вещи уложены"
   foley.play("take")
   refresh()
  return
 if examining=="": return
 elapsed += dt
 if is_instance_valid(timer_bar): timer_bar.value = maxf(0,study_length-elapsed)
 if elapsed<study_length: return
 var id := examining
 examining = ""
 if unpacking:
  unpacking = false
  if unpack_source(id,examined_source):
   message = "Патроны в запасе · "+str(CATALOG.FEEDS[id.get_slice(":",1)].ammo)
   foley.play("metal")
   selection = ""
  else: message = "Освободите место для патронов"
  refresh()
  return
 if examined_source!="" and examined_source not in nearby(): return
 if gun_key(id): reveal(id,examined_source)
 var summary := facts(id,examined_source)
 if not deep and stage.player.tuning.pack_learning: practice[inspect_key] = int(practice.get(inspect_key,0))+1
 message = summary
 refresh()
 if deep: show_report(id,summary)

func study(id:String,source:String,long_read:=false) -> void:
 unpacking = false
 dismiss()
 examining = id
 examined_source = source
 deep = long_read
 inspect_key = model(id) if gun_key(id) else id.get_slice(":",0)
 if id.begins_with("ammo:"): inspect_key += ":"+id.get_slice(":",1)
 elapsed = 0
 var tuning = stage.player.tuning
 study_length = tuning.pack_study_seconds
 if not deep and tuning.pack_learning:
  study_length *= .2+.8*exp(-tuning.pack_learning_rate*float(practice.get(inspect_key,0)))
 message = "Изучение…"
 foley.play("turn")
 refresh()

func facts(id:String,source:String) -> String:
 if gun_key(id):
  var data := weapon_data(id,source)
  var grade := clampi(floori(data.condition/17.0),0,5)
  var story = stage.get("story")
  var tuned:bool = source=="" and is_instance_valid(story) and story.has_method("accuracy_for") and story.accuracy_for(model(id))<1
  return "%s · %d патр. · %s · %.1f%% · %s"%[title(id),data.mag,stage.combat.gun.GRADES[grade],data.condition,"пристреляно" if tuned else "без модификаций"]
 if id.begins_with("ammo:"):
  var weapon := id.get_slice(":",1)
  var count := stack_size(id) if source=="" else int(ammo_find(source).rounds)
  if id.get_slice(":",2)=="box": return "Запечатано · %s × %d · ПКМ → Распаковать"%[CATALOG.FEEDS[weapon].ammo,count]
  return "%s · %d патр. · %s · обычные"%[CATALOG.FEEDS[weapon].ammo,count,title(weapon)]
 var key := id.get_slice(":",0)
 var grade := med_grade(source) if key=="med" else 1
 return {"knife":"Полевой нож · холодное оружие · для обмена","tools":"Набор инструментов · для лагеря","scrap":"Погнутый жетон · 1 шт. · обычный · хлам","watch":"Карманные часы · 1 шт. · редкие · ценность","kit":"Полевая сумка · 1 шт. · обычная · +4 ячейки","med":"%s аптечка · %d шт. · до +%d HP"%[MED_NAMES[grade],1 if source!="" else medicine.size(),dose(grade)],"radio":"Рация · 1 шт. · связь с конвоем","part":"Запчасть · 1 шт. · ремонт двигателя","grenade":"Граната · %d шт. · обычная · осколочная"%[1 if source!="" else stage.player.grenades.count]}.get(key,key)

func show_report(id:String,summary:String) -> void:
 var lines:Array = NOTES.get(inspect_key.get_slice(":",0),NOTES.weapon)
 var n := int(readings.get(inspect_key,0))
 readings[inspect_key] = n+1
 focus_card = paper_panel()
 var page := Control.new()
 page.custom_minimum_size = Vector2(740,355)
 focus_card.add_child(page)
 focus_card.position = Vector2(450,265)
 caption(page,"ОСМОТР     /     %02d"%(n+1),Rect2(18,6,704,48),32,RED)
 var art := model(id).get_slice(":",0)
 if art=="ammo": art = id
 icon(page,art,Rect2(16,77,226,194))
 var heading := caption(page,summary,Rect2(255,60,460,92),25)
 heading.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
 narration = caption(page,"«"+lines[n%lines.size()]+"»",Rect2(254,154,462,155),25,RED)
 narration.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
 narration.visible_ratio = 0
 caption(page,"Нажмите, чтобы закрыть",Rect2(0,306,740,42),20)
 button(page,Rect2(0,0,740,355),dismiss)

const NOTES = {
 "knife":["Полевой нож. На обухе зазубрины."],
 "tools":["Кусачки, отвёртка, ключ. В лагере пригодятся."],
 "scrap":["Фамилию сбили. Номер оставили. Кому теперь по нему писать?", "Опять жетон без цепочки. Не буду гадать, как он здесь оказался.", "Сунуть в отдельный карман. Может, в лагере кто-нибудь узнает номер."],
 "watch":["Ещё идут. Вот только который сейчас час, сверить не с кем.", "Стекло треснуло, а стрелки целы. В лагере за них дадут что-нибудь съестное.", "Тикают громче моих шагов. Заверну в платок."],
 "kit":["Лямку штопали дважды. Хорошо штопали. Выдержит.", "Внутри крошки и табак. А я-то надеялась на сухари.", "Карман под клапаном. Сюда положу то, что нельзя потерять."],
 "ammo":["Сухие. Хорошо. В прошлый раз за мокрый картон я ещё и заплатила.", "Две разные маркировки в одной пачке. Кто-то собирал по карманам, как я.", "Пересчитать сейчас. Потом, когда полезут, мне будет некогда."],
 "med":["Бинт запечатан. Такой я бы приберегла.", "Запах лазарета. Ненавижу этот запах. И как же я ему рада.", "Положу сверху. Одной рукой до дна не добраться."],
 "radio":["Если отвечу, нас услышат. И не только те, кого я хочу услышать.", "Громкость бы убавить до того, как включу.", "В лагере обещали слушать эфир. Посмотрим."],
 "part":["Только бы подошла к этому проклятому мотору.", "Масло ещё свежее. Значит, машину разбирали недавно.", "Заведётся — поедем. Не заведётся… Нет, заведётся."],
 "grenade":["Чеку не зацепить бы за лямку.", "В комнате такую не бросишь. Сама там же и останусь.", "Придержу для тех, кто ходит толпой."],
 "weapon":["Сначала магазин. Потом всё остальное. Красивой гравировкой не отстреляешься.", "Насечки у спуска. Даже знать не хочу, что он считал.", "Ляжет в руку — оставлю. Не ляжет — обменяю на патроны."]
}
func bind_item(btn:Control,id:String,source:String) -> void:
 btn.gui_input.connect(item_click.bind(id,source,btn))
 if source=="" and id in OBJECTS: configure_drag(btn,id,-1)
 if examining==id and examined_source==source:
  timer_bar = ProgressBar.new()
  timer_bar.show_percentage = false
  timer_bar.z_index = 2
  timer_bar.max_value = study_length
  timer_bar.value = study_length
  timer_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
  var dims := btn.size.max(btn.custom_minimum_size)
  place(btn,timer_bar,Rect2(8,dims.y*.48,dims.x-16,16))

func item_click(event:InputEvent,id:String,source:String,btn:Control) -> void:
 if not event is InputEventMouseButton or not event.pressed or sorting>0: return
 if event.button_index==MOUSE_BUTTON_RIGHT:
  show_commands(id,source,board.get_global_transform().affine_inverse()*btn.get_global_transform()*event.position)
  btn.accept_event()
 elif event.button_index==MOUSE_BUTTON_LEFT and event.double_click:
  btn.accept_event()
  if id=="body": search.call_deferred(source)
  else: study.call_deferred(id,source)

func drag(_at:Vector2,key:String,btn:Control) -> Variant:
 if sorting>0 or key=="": return null
 drag_turn = layout.vertical.get(key,false)
 var preview := Label.new()
 preview.text = btn.tooltip_text if btn.tooltip_text!="" else btn.get_meta("caption","Перенос")
 preview.add_theme_color_override("font_shadow_color",Color.BLACK)
 preview.add_theme_color_override("font_color",Color.WHITE)
 btn.set_drag_preview(preview)
 return key

func allow_drop(_at:Vector2,key:Variant,dest:int) -> bool:
 if sorting>0 or not key is String: return false
 if dest==-1: return key.begins_with("slot:") or layout.cells.has(key) or key in OBJECTS
 if dest<0: return gun_key(key) or key.begins_with("slot:") or key=="W01" or (ground.has(key) and ground[key].has("mag"))
 return key in nearby() or key.begins_with("slot:") or layout.cells.has(key)

func drop_at(_at:Vector2,key:Variant,dest:int) -> void:
 examining = ""
 message = ""
 if dest==-1 and not key.begins_with("slot:"):
  lay_down(key)
  return
 if dest<-1:
  var id:String = slot_id(int(key.get_slice(":",1))) if key.begins_with("slot:") else key
  var source:String = key if key in nearby() else ""
  if source!="": id = weapon_data("",key).id
  run_command(id,source,-dest-1)
  return
 if key.begins_with("slot:"):
  var index := int(key.get_slice(":",1))
  var id := slot_id(index)
  if dest>=0: layout.vertical[id] = drag_turn
  if dest>=0 and not layout.fit(id,capacity(),dest):
   message = "Здесь недостаточно места"
  elif not unequip(index,dest<0): message = "Рюкзак полон"
  else: foley.play("metal")
 elif key in nearby():
  var before := entries()
  transfer(key)
  for added in entries():
   if not added in before:
    if not layout.move(added,dest,drag_turn,capacity()): layout.move(added,dest,not drag_turn,capacity())
    break
 elif layout.move(key,dest,drag_turn,capacity()): foley.play("take")
 else: message = "Недостаточно места · поверните предмет"
 refresh()

func lay_down(key:String) -> void:
 examining = ""
 selection = ""
 var count := ground.size()
 put_down(key)
 if ground.size()>count:
  message = "Выложено"
  foley.play("take")
 else: message = "Сначала освободите место в рюкзаке"
 refresh()

func configure_drag(btn:Control,key:String,dest:int) -> void:
 var source := Callable() if key=="" else drag.bind(key,btn)
 btn.set_drag_forwarding(source,allow_drop.bind(dest),drop_at.bind(dest))

func turn(key:String) -> void:
 dismiss()
 var pos := int(layout.cells.get(key,-1))
 var rotate:bool = not layout.vertical.get(key,false)
 if not layout.move(key,pos,rotate,capacity()):
  var busy:Dictionary = layout.occupied([key])
  var best := -1
  var score := 100
  for i in capacity():
   if not layout.free_at(key,i,rotate,capacity(),busy): continue
   var dist := absi(i%4-pos%4)+absi(floori(i/4.0)-floori(pos/4.0))
   if dist<score:
    score=dist
    best=i
  if best>=0: layout.move(key,best,rotate,capacity())
  else: message = "Нет места для поворота"
 foley.play("turn")
 refresh()

func draw_cells() -> void:
 layout.sync(entries(),capacity())
 var cells := GridContainer.new()
 cells.columns = 4
 for axis in ["h_separation","v_separation"]: cells.add_theme_constant_override(axis,16)
 var surface := Control.new()
 var h := 183 if gear=="" else 133
 var count := capacity()
 for pos in layout.occupied(): count=maxi(count,int(pos)+1)
 if count>capacity():
  var scroll := ScrollContainer.new()
  scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
  place(grid,scroll,Rect2(533,174,801,599))
  surface.custom_minimum_size = Vector2(780,ceili(count/4.0)*(h+16))
  scroll.add_child(surface)
 else: place(grid,surface,Rect2(533,174,780,599))
 surface.add_child(cells)
 for i in count:
  var tile := button(cells,Rect2(0,0,183,h),func(): pass,3)
  tile.custom_minimum_size = Vector2(183,h)
  configure_drag(tile,"",i)
 for key in layout.cells:
  var pos := int(layout.cells[key])
  var vertical:bool = layout.vertical.get(key,false)
  var extra:int = layout.span(key)-1
  var size := Vector2(183 if vertical else 183+extra*199,h+extra*(h+16) if vertical else h)
  var rect := Rect2(Vector2(pos%4*199,floori(pos/4.0)*(h+16)),size)
  var cell := button(surface,rect,func(): selection=key; discard=false; message=""; refresh(),6 if selection==key else 3)
  for state in ["normal","disabled","focus","hover","pressed"]:
   cell.get_theme_stylebox(state).bg_color = Color("e1caa9") if state=="hover" else Color("efdfc8")
  var id:String = key.get_slice(":",0)
  var art:String = model(id)
  var label:String
  if id=="ammo":
   art = key
   label = CATALOG.FEEDS[key.get_slice(":",1)].ammo+" × "+str(stack_size(key))
  else:
   label = {"scrap":"Жетон","watch":"Часы"}.get(id,title(id))
  cell.tooltip_text = "Пачка · ПКМ → Распаковать" if sealed.has(key) else label
  var bounds := Rect2(11,14,size.x-22,size.y-55)
  if gun_key(id) and extra>0:
   bounds = Rect2(6,15,size.x-12,size.y-48)
  if vertical and extra>0:
   icon(cell,art,Rect2(bounds.get_center()-Vector2(bounds.size.y,bounds.size.x)*.5,Vector2(bounds.size.y,bounds.size.x)))
   var image = cell.get_child(0)
   image.pivot_offset = image.size*.5
   image.rotation = -PI*.5
  else: icon(cell,art,bounds)
  if gun_key(id) and extra>0:
   var sprite:TextureRect = cell.get_child(0)
   var ratio := sprite.texture.get_size().aspect()
   if sprite.size.aspect()>ratio:
    sprite.size.y = sprite.size.x/ratio
    sprite.position = bounds.get_center()-sprite.size*.5
    sprite.pivot_offset = sprite.size*.5
    sprite.scale.y = minf(1,(bounds.size.x if vertical else bounds.size.y)/sprite.size.y)
  caption(cell,label,Rect2(6,size.y-40,size.x-12,32),22)
  if gun_key(id):
   cell.tooltip_text = title(id)+" · "+quality(id)
   caption(cell,ammo(id).get_slice(" / ",0),Rect2(size.x-66,size.y-40 if extra>0 and not vertical else 8,55,32),22,RED)
   var stripe := ColorRect.new()
   stripe.color = tint(id)
   stripe.mouse_filter = Control.MOUSE_FILTER_IGNORE
   place(cell,stripe,Rect2(11,10,size.x-22,5))
  bind_item(cell,key,"")
  configure_drag(cell,key,pos)

func tint(id:String) -> Color:
 return stage.combat.gun.TINT[clampi(floori(weapon_data(id,"").condition/17.0),0,5)]

func status_panel() -> void:
 var p = stage.player
 var ratio:float = p.health/p.maximum_health()
 var portrait = stage.find_child("HeroPortrait",true,false)
 if portrait: picture(grid,portrait.face.texture,Rect2(53,155,130,144))
 caption(grid,"СОФИЯ ШОЛЬ",Rect2(192,147,274,47),32)
 caption(grid,"%d / %d HP"%[ceil(p.health),p.maximum_health()],Rect2(192,195,274,42),27,RED)
 var injury := "Без травм" if ratio>=1 else "Лёгкое ранение" if ratio>.65 else "Ранена" if ratio>.3 else "Тяжёлое ранение"
 caption(grid,injury,Rect2(185,253,290,38),24,RED)
 for fraction in [1.0,ratio]:
  var bar := ColorRect.new()
  bar.color = Color("a6977e") if fraction==1 and ratio<1 else RED
  place(grid,bar,Rect2(208,238,240*fraction,9))

func paper_panel() -> PanelContainer:
 var panel := PanelContainer.new()
 board.add_child(panel)
 var paper := StyleBoxFlat.new()
 paper.bg_color = Color("efe1c9")
 paper.set_border_width_all(4)
 paper.border_color = RED
 paper.set_content_margin_all(12)
 paper.shadow_size = 12
 panel.add_theme_stylebox_override("panel",paper)
 return panel

func show_commands(id:String,source:String,point:Vector2,confirm:=0) -> void:
 dismiss()
 menu = paper_panel()
 var list := VBoxContainer.new()
 menu.add_child(list)
 var data := weapon_data(id,source) if gun_key(id) else {}
 if not gun_key(id):
  if id=="body": option(list,"Обыскать",search.bind(source))
  else:
   if sealed.has(id) or (source!="" and id.begins_with("ammo:") and id.ends_with(":box")): option(list,"Распаковать",start_unpack.bind(id,source))
   option(list,"Изучить",study.bind(id,source,true))
   if source!="": option(list,"В рюкзак",transfer.bind(source))
   else: option(list,"Положить на землю",lay_down.bind(id))
   if layout.cells.has(id) and layout.span(id)>1: option(list,"Повернуть",turn.bind(id))
  menu.position = point.clamp(Vector2(24,22),Vector2(1270,710))
  return
 var header := Label.new()
 header.add_theme_color_override("font_color",RED)
 header.add_theme_font_override("font",typeface)
 header.add_theme_font_size_override("font_size",25)
 header.text = title(id)+"    ·    "+(str(int(data.mag))+" патр." if data.known else "Не изучено")
 list.add_child(header)
 if confirm:
  header.text = "Рюкзак полон\n"+title(slot_id(confirm))+" упадёт на землю"
  option(list,"Заменить и сбросить",run_command.bind(id,source,confirm,true))
  option(list,"Отмена",dismiss)
 else:
  option(list,"Изучить",study.bind(id,source,true))
  if layout.cells.has(id) and layout.span(id)>1: option(list,"Повернуть",turn.bind(id))
  if items.has(id) and source=="": option(list,"Положить на землю",lay_down.bind(id))
  if source=="" and id in [slot_id(1),slot_id(2)]:
   var which := 1 if slot_id(1)==id else 2
   option(list,"Убрать в рюкзак",stow.bind(which,false))
   option(list,"Положить на землю",stow.bind(which,true))
  option(list,"Разрядить оружие",run_command.bind(id,source,3),data.known and data.mag==0)
  option(list,"Зарядить оружие",run_command.bind(id,source,4),data.mag>0 or rounds(id,"reserve")==0)
  for index in [1,2]:
   option(list,"Экипировать в слот "+str(index),run_command.bind(id,source,index))
  if source!="":
   option(list,"В рюкзак",transfer.bind(source))
   if not loose_for(id).is_empty(): option(list,"Взять вместе с патронами",take_together.bind(id,source))
 menu.position = point.clamp(Vector2(24,22),Vector2(1270,421))

func stow(index:int,drop:bool) -> void:
 if not unequip(index,drop): message = "Освободите место в рюкзаке"
 else: foley.play("metal")
 refresh()

func take_together(id:String,source:String) -> void:
 if source not in nearby():
  message = "Оружие недоступно"
  refresh()
  return
 var keys := loose_for(id)
 var total := 0
 for key in keys: total += int(ground[key].rounds)
 if room(id)-STACK*layout.span(id)<total:
  message = "Освободите место для оружия и патронов"
  refresh()
  return
 for key in keys: take_rounds(key)
 transfer(source)

func option(list:VBoxContainer,value:String,callback:Callable,disabled:=false) -> void:
 var btn := button(list,Rect2(0,0,350,49),callback,1)
 btn.custom_minimum_size = Vector2(350,49)
 btn.disabled = disabled
 caption(btn,value,Rect2(0,0,350,49),24,Color("968877") if disabled else INK)

func run_command(id:String,source:String,op:int,confirmed:=false) -> void:
 if source!="" and source not in nearby():
  dismiss()
  return
 message = ""
 examining = ""
 if op in [3,4]: foley.play("metal")
 if op==3: unload(id,source)
 elif op==4: fill(id,source)
 elif source!="" and slot_id(op)!="" and used()+layout.span(slot_id(op))>capacity() and not confirmed:
  show_commands(id,source,menu.position if is_instance_valid(menu) else Vector2(640,320),op)
  return
 else: assign_weapon(id,source,op,confirmed)
 refresh()

func nearby() -> Array:
 var story = stage.get("story")
 var ids := near_drops()
 if is_instance_valid(story) and story.has_method("surroundings"): ids.append_array(story.surroundings())
 var body:String = stage.body_loot.nearby(stage.player)
 if body!="" and not ids.has(body): ids.append(body)
 return expose_pockets(ids)

func transfer(id: String) -> void:
 if not visible or not id in nearby(): return
 if container_key(id) and not opened.has(id): return
 message = ""
 examining = ""
 selection = ""
 if ground.has(id):
  if ground[id].id in OBJECTS:
   if not recover_object(id): message = "Рюкзак полон"
  elif ground[id].has("rounds"): take_rounds(id)
  elif not take_weapon(id,true) and message=="": message = "Рюкзак полон"
 elif not stage.story.take_loot(id):
  if message=="": message = "Рюкзак полон"
 elif id=="W01": selection = acquired
 if message=="": foley.play("take")
 refresh()

func refresh() -> void:
 dismiss()
 fit_panel()
 for parent in [grid,vicinity]:
  for child in parent.get_children():
   parent.remove_child(child)
   child.queue_free()
 var gun = stage.combat.gun
 var slots = stage.combat.loadout
 var blank := atlas(PAPER,Rect2(1350,160,287,642))
 picture(grid,blank,Rect2(37,149,452,655))
 status_panel()
 var world_zone := Control.new()
 place(grid,world_zone,Rect2(1343,26,302,790))
 configure_drag(world_zone,"",-1)
 configure_drag(vicinity,"",-1)
 configure_drag(vicinity.get_parent(),"",-1)
 picture(grid,blank,Rect2(514,149,812,658))
 picture(grid,atlas(PAPER,Rect2(1350,40,210,72)),Rect2(1115,41,210,72))
 caption(grid,"%d / %d"%[used(),capacity()],Rect2(1130,33,185,85),55)
 caption(grid,"ОКРУЖЕНИЕ",Rect2(1343,37,300,75),43)
 var bar := ColorRect.new()
 bar.color = RED
 place(grid,bar,Rect2(1362,125,262,6))
 var ids := nearby()
 if ids.is_empty():
  caption(grid,"Ничего поблизости",Rect2(1350,165,290,48),26)
 else:
  caption(grid,"ПКМ · Действия\n2× ЛКМ · Осмотр",Rect2(1350,537,290,54),20)
 for id in ids:
  var art_id:String = id
  var inspect_id := ""
  var name_text:String
  var host:Control = vicinity
  if pocket_views.has(id) or (container_key(id) and opened.has(id)):
   var pocket := PanelContainer.new()
   var paper := StyleBoxFlat.new()
   paper.bg_color = Color("ddc7ad")
   paper.border_color = RED
   paper.set_border_width_all(2)
   paper.set_content_margin_all(4)
   pocket.add_theme_stylebox_override("panel",paper)
   vicinity.add_child(pocket)
   configure_drag(pocket,"",-1)
   host = VBoxContainer.new()
   pocket.add_child(host)
   var heading := Label.new()
   heading.text = "КАРМАНЫ" if pocket_views.has(id) or id.begins_with("body:") else "СОДЕРЖИМОЕ ЯЩИКА"
   heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
   heading.add_theme_font_override("font",typeface)
   heading.add_theme_font_size_override("font_size",24)
   heading.add_theme_color_override("font_color",RED)
   host.add_child(heading)
  if container_key(id) and not opened.has(id):
   art_id = "kit"
   inspect_id = "body"
   name_text = "Обыскать тело" if id.begins_with("body:") else "Обыскать ящик"
  elif ground.has(id):
   var data:Dictionary = ground[id]
   if data.id in OBJECTS:
    art_id = data.id
    name_text = object_name(art_id)
   elif data.has("rounds"):
    name_text = drop_name(data)
    art_id = "loot"
    inspect_id = ammo_symbol(data)
   else:
    art_id = data.id
    name_text = title(art_id)+" · "+(str(int(data.mag))+" патр." if data.known else "?")
  elif id.begins_with("body:"):
   art_id = stage.body_loot.contents(id.trim_prefix("body:"))
   if art_id.begins_with("ammo:"):
    inspect_id = art_id
    name_text = str(CATALOG.FEEDS[art_id.get_slice(":",1)].ammo)+" × 6"
    art_id = "loot"
   else: name_text = title(art_id)
  elif id=="W01":
   name_text = "STG-44 · "+(str(int(found.mag))+" патр." if found.known else "?")
   art_id = "stg44"
  else:
   var mark:Dictionary = stage.geometry.markers[id]
   name_text = mark.label
   if mark.kind=="loot":
    var ammo_data := ammo_find(id)
    name_text = drop_name(ammo_data)
    inspect_id = ammo_symbol(ammo_data)
   if mark.kind!="goods": art_id = mark.kind
  if art_id=="med": name_text = MED_NAMES[med_grade(id)]+" · +%d HP"%dose(med_grade(id))
  if inspect_id=="": inspect_id = art_id
  var btn := button(host,Rect2(0,0,250,124),func(): pass,2)
  btn.custom_minimum_size = Vector2(250,124)
  btn.text = name_text
  btn.clip_text = true
  btn.add_theme_font_override("font",typeface)
  btn.add_theme_font_size_override("font_size",18 if inspect_id.begins_with("ammo:") else 22)
  for state in ["font_color","font_hover_color","font_pressed_color","font_focus_color"]:
   btn.add_theme_color_override(state,INK)
  btn.add_theme_constant_override("h_separation",0)
  for state in ["normal","hover","pressed","focus"]:
   btn.get_theme_stylebox(state).content_margin_top = 82
  icon(btn,inspect_id if inspect_id.begins_with("ammo:") else art_id,Rect2(18,6,218,78))
  btn.tooltip_text = name_text
  if art_id=="med":
   var stripe := ColorRect.new()
   stripe.color = gun.TINT[med_grade(id)+1]
   stripe.mouse_filter = Control.MOUSE_FILTER_IGNORE
   place(btn,stripe,Rect2(10,6,6,76))
  bind_item(btn,inspect_id,id)
  configure_drag(btn,"" if inspect_id=="body" else id,-1)
 for index in 2:
  var id:String = slot_id(index+1)
  var empty:bool = id==""
  var key := INPUT.caption("core_slot_primary" if index==0 else "core_slot_secondary").get_slice(" / ",0)
  var slot := button(grid,Rect2(44,322+219*index,436,208),func(): slots._switch_to(id); refresh(),3)
  caption(slot,"[ "+key+" ]",Rect2(325,1,100,34),24,RED)
  configure_drag(slot,"" if empty else "slot:"+str(index+1),-2-index)
  caption(slot,"ОСНОВНОЕ" if index==0 else "ВТОРИЧНОЕ",Rect2(7,3,179,34),23,RED)
  slot.disabled = empty
  if empty:
   caption(slot,"Свободно",Rect2(0,88,436,43),29,Color("897761"))
   continue
  bind_item(slot,id,"")
  slot.tooltip_text = quality(id)
  icon(slot,id,Rect2(14,35,408,99))
  caption(slot,title(id)+"    ·    "+ammo(id),Rect2(1,137,434,37),27)
  caption(slot,quality(id),Rect2(1,173,434,29),20)
  var tag := ColorRect.new()
  tag.color = tint(id)
  tag.mouse_filter = Control.MOUSE_FILTER_IGNORE
  place(slot,tag,Rect2(9,143,10,47))
  if id==slots.active: caption(slot,"В РУКАХ",Rect2(202,0,115,31),20,RED)
 var story = stage.get("story")
 var status := "Гранаты   × %d"%stage.player.grenades.count
 if is_instance_valid(story) and story.has_method("inventory_hud"):
  status += "\n"+story.inventory_hud()

  if story.has_method("carries") and story.carries("radio"):
   icon(grid,"radio",Rect2(1538,644,72,64))
   bind_item(button(grid,Rect2(1538,644,72,64),func(): pass),"radio","")
  if story.has_method("carries") and story.carries("part"):
   var part_button := button(grid,Rect2(1358,586,90,54),func(): pass)
   icon(part_button,"part",Rect2(0,0,90,54))
   bind_item(part_button,"part","")
 if not medicine.is_empty():
  var med_btn := button(grid,Rect2(1448,644,90,64),func(): pass)
  icon(med_btn,"med",Rect2(0,0,90,64))
  bind_item(med_btn,"med","")
  var grade := med_grade("")
  med_btn.tooltip_text = facts("med","")
  var stripe := ColorRect.new()
  stripe.color = stage.combat.gun.TINT[grade+1]
  stripe.mouse_filter = Control.MOUSE_FILTER_IGNORE
  place(med_btn,stripe,Rect2(3,60,84,4))
  if not is_instance_valid(story) or not story.has_method("inventory_hud"): status += "\nАптечки × %d"%medicine.size()
 if stage.player.grenades.count>0:
  var gren := button(grid,Rect2(1450,586,90,54),func(): pass)
  icon(gren,"grenade",Rect2(0,0,90,54))
  bind_item(gren,"grenade","")
 var info := caption(grid,status,Rect2(1358,710,273,104),22)
 info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
 draw_cells()
 var selected := selection.get_slice(":",0)
 var detail := "Полевая сумка   +4" if gear!="" else ""
 if sealed.has(selection): detail = "Запечатанная пачка · ПКМ → Распаковать"
 elif selection.begins_with("ammo:"): detail = title(selection.get_slice(":",1))+" · до %d патронов в ячейке"%STACK
 if items.has(selected):
  detail = title(selected)+"   /   "+(str(GOODS[selected][1]) if GOODS.has(selected) else ammo(selection)+"    "+quality(selection))
 caption(grid,message if message!="" else detail,Rect2(525,778,800,40),23,RED)
 var order := button(grid,Rect2(45,839,313,68),start_sort)
 order.tooltip_text = "Уложить вещи автоматически"
 caption(grid,"R · Поворот",Rect2(62,763,365,45),24,RED)
 if sorting>0:
  sort_bar = ProgressBar.new()
  sort_bar.max_value = sort_length
  sort_bar.show_percentage = false
  place(grid,sort_bar,Rect2(532,780,780,31))
 button(grid,Rect2(1343,840,284,66),close)
 var actions := HBoxContainer.new()
 actions.alignment = BoxContainer.ALIGNMENT_CENTER
 actions.add_theme_constant_override("separation",18)
 place(grid,actions,Rect2(377,847,948,52))
 if layout.cells.has(selection) and layout.span(selection)>1: command(actions,"Повернуть",turn.bind(selection))
 if gear!="":
  var worn := button(grid,Rect2(1358,644,88,64),func(): pass)
  icon(worn,"kit",Rect2(0,0,88,64))
  worn.tooltip_text = "Полевая сумка · +4 ячейки"
  bind_item(worn,"kit","")
 if gear!="" and used()+layout.span("kit")<=LIMIT:
  command(actions,"Снять сумку",func(): gear = ""; store_item("kit"); refresh())
 if items.has(selected):
  if (not GOODS.has(selected) and selection!=slots.primary) or (selected=="kit" and gear==""):
   command(actions,"Экипировать",func(): equip(selected); refresh())
  if GOODS.has(selected): command(actions,"Убрать навсегда?" if discard else "Удалить",discard_item)

func command(row:Control,value:String,callback:Callable) -> void:
 var btn := button(row,Rect2(0,0,218,52),callback,2)
 btn.custom_minimum_size = Vector2(218,52)
 caption(btn,value,Rect2(0,0,218,52),21,RED)

func discard_item() -> void:
 if discard:
  remove_one(selection.get_slice(":",0))
  selection = ""
 discard = not discard
 refresh()

func quality(id: String) -> String:
 var gun = stage.combat.gun
 var data := weapon_data(id,"")
 var grade := clampi(floori(data.condition/17.0),0,5)
 var power:float = 1.0+[-.25,-.12,0,.1,.2,.3][grade]*gun.tuning.grade_power if gun.tuning.quality_enabled else 1.0
 return "%s · %.1f%% · урон ×%.2f"%[gun.GRADES[grade],data.condition,power] + (" · КЛИН" if data.get("jam",false) else "")

func snapshot() -> Dictionary:
 var gun = stage.combat.gun
 return {"layout":save_layout(),"unknown":gun.unknown.duplicate(),"world":world_state(),"condition":gun.condition.duplicate(),"jams":gun.jams.duplicate(),"items":items.duplicate(),"gear":gear,"order":sorted_by_name}

func restore(data: Dictionary) -> void:
 items.clear()
 var gun = stage.combat.gun
 if data.get("unknown") is Dictionary: gun.unknown = data.unknown.duplicate()
 if data.get("world") is Dictionary: restore_world(data.world)
 for key in ["condition","jams"]:
  if not data.get(key) is Dictionary: continue
  gun.get(key).clear()
  for id in ["m1911","mp40","svt","stg44"]:
   var value = data[key].get(id)
   if key=="condition" and (value is int or value is float): gun.condition[id] = clampf(value,0,100)
   elif key=="jams" and value==true: gun.jams[id] = true
 gear = "kit" if data.get("gear")== "kit" else ""
 sorted_by_name = data.get("order")==true
 if data.get("items") is Dictionary:
  for id in data.items:
   if not (data.items[id] is float or data.items[id] is int): continue
   if (GOODS.has(id) or gun_key(id)) and data.items[id]>0: items[id] = mini(int(data.items[id]),capacity())
 if data.get("layout") is Dictionary: load_layout(data.layout)
