extends Control
const CONTROLS = preload("res://scripts/ui/control_bindings.gd")
## One live HUD and layout editor for native 3D and every shared 2D map.
const PARAMETERS = preload("res://scripts/core/hud_parameters.gd")
const CATALOG = preload("res://scripts/campaign/catalog.gd")
const TACTICAL_HEALTH_BAR = preload("res://scripts/core/hud_tactical_health_bar.gd")
const TACTICAL_STAMINA_BAR = preload("res://scripts/core/hud_tactical_stamina_bar.gd")
const BACKDROP_STYLE = preload("res://scripts/ui/hud_backdrop_style.gd")
const CARTRIDGES = preload("res://scripts/core/hud_cartridges.gd")
const INSPECT_MS := 420
var stage: Node
var settings: CoreCameraSettings
var display_options: RefCounted
var hud_font: SystemFont
var extra := {}
var blocks: Dictionary = {}
var headings: Dictionary = {}
var texts: Dictionary = {}
var bars: Dictionary = {}
var telemetry_nodes: Array[Control] = []
var toolbar: HBoxContainer
var editor: PanelContainer
var editing := false
var selected := "health"
var dragging := ""
var drag_offset := Vector2.ZERO
var telemetry_button: Button
var edit_button: Button
var choice: OptionButton
var x_number: SpinBox
var y_number: SpinBox
var scale_number: SpinBox
var show_toggle: CheckButton
var status: Label
var syncing := false
var last_data: Dictionary = {}
var cartridges := CARTRIDGES.new()
var last_reload_tap := -10000
var reload_pressed_at := -1
var reload_weapon := ""
var inspected_this_hold := false
func _ready() -> void:
 process_mode = Node.PROCESS_MODE_ALWAYS
 process_priority = 100
 add_to_group("runtime_game_hud")
 set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
 mouse_filter = Control.MOUSE_FILTER_IGNORE
 settings = stage.camera_settings
 display_options = preload("res://scripts/ui/display_options.gd").access(get_tree(),stage.load_user_settings)
 hud_font=SystemFont.new()
 hud_font.font_names=PackedStringArray(["Consolas","Menlo","DejaVu Sans Mono"])
 hud_font.allow_system_fallback=true
 for i in PARAMETERS.IDS.size(): _block(PARAMETERS.IDS[i],PARAMETERS.TITLES[i])
 if stage is Node3D: _block("bullet_time","Замедление времени")
 display_options.changed.connect(_apply_palette)
 _apply_palette()
 _build_toolbar()
 _build_editor()
 CONTROLS.access(get_tree()).changed.connect(_refresh_shortcuts)
 _refresh_shortcuts()
 var hud_page=stage.camera_overlay.tabs.get_tab_control(stage.camera_overlay.groups.find("HUD")).get_child(0)
 var hud_actions:=HBoxContainer.new()
 hud_actions.add_child(_button("Переместить блоки",func(): set_editing(true)))
 hud_actions.add_child(_button("Сохранить HUD",save_layout))
 hud_page.add_child(hud_actions)
 hud_page.move_child(hud_actions,0)
 var dev = stage.developer.developer_mode if stage is Node3D else stage.developer_mode
 var gun := _gun()
 if stage is Node3D:
  gun.shot_fired.connect(func(_origin,_direction): _record_ammo_shot())
  stage.combat.magazine_checked.connect(_show_checked_magazine)
 else:
  gun.shot_fired.connect(func(_origin,_direction,_aimed,_spread): _record_ammo_shot())
 dev.telemetry_toggle.set_pressed_no_signal(settings.hud_telemetry_enabled)
 dev.telemetry_toggle.toggled.connect(set_telemetry_enabled)
 get_viewport().size_changed.connect(_layout)
 get_window().focus_exited.connect(func(): reload_pressed_at = -1)
 _collect_telemetry.call_deferred()
 _layout()
 _process(0)
func _style() -> StyleBoxFlat:
 var style := StyleBoxFlat.new()
 style.bg_color=Color("17232dec")
 style.border_color=Color("58717a")
 style.set_border_width_all(1)
 style.set_corner_radius_all(6)
 style.content_margin_left=12
 style.content_margin_right=12
 style.content_margin_top=7
 style.content_margin_bottom=7
 return style
func _hud_style() -> StyleBox:
 return BACKDROP_STYLE.make(display_options.hud_backdrop_enabled,display_options.hud_backdrop_color,display_options.hud_backdrop_opacity)
func _button(title: String,callback: Callable) -> Button:
 var button:=Button.new()
 button.text=title
 button.focus_mode=Control.FOCUS_NONE
 button.pressed.connect(callback)
 return button
func _block(id: String,title: String) -> void:
 var panel:=PanelContainer.new()
 panel.custom_minimum_size=Vector2(250,76)
 panel.size=Vector2(250,76)
 if id=="ammo":
  panel.custom_minimum_size=Vector2(330,96)
  panel.size=Vector2(330,96)
 elif id in ["stamina","bullet_time"]:
  panel.custom_minimum_size=Vector2(250,34)
  panel.size=Vector2(250,34)
 panel.add_theme_stylebox_override("panel",_hud_style())
 panel.mouse_filter=Control.MOUSE_FILTER_IGNORE
 panel.gui_input.connect(_drag_input.bind(id))
 add_child(panel)
 var column:=VBoxContainer.new()
 column.mouse_filter=Control.MOUSE_FILTER_IGNORE
 panel.add_child(column)
 var heading:=Label.new()
 heading.text=title.to_upper()
 heading.add_theme_font_size_override("font_size",14)
 heading.add_theme_font_override("font",hud_font)
 heading.add_theme_color_override("font_color",Color("c8c0aa"))
 heading.add_theme_color_override("font_outline_color",Color("070b0dbb"))
 heading.add_theme_constant_override("outline_size",2)
 heading.mouse_filter=Control.MOUSE_FILTER_IGNORE
 column.add_child(heading)
 headings[id]=heading
 var value:=Label.new()
 value.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
 value.add_theme_font_size_override("font_size",21 if id in ["health","weapon"] else 19)
 value.add_theme_font_override("font",hud_font)
 value.add_theme_color_override("font_color",Color("eee5d3"))
 value.add_theme_color_override("font_outline_color",Color("070b0dcc"))
 value.add_theme_constant_override("outline_size",2)
 value.mouse_filter=Control.MOUSE_FILTER_IGNORE
 column.add_child(value)
 texts[id]=value
 if id=="ammo":
  cartridges.mouse_filter = Control.MOUSE_FILTER_IGNORE
  column.add_child(cartridges)
  column.move_child(cartridges, 1)
 if id=="health":
  heading.visible=false
 if id=="stamina":
  heading.visible=false
  value.visible=false
 if id=="bullet_time": value.visible=false
 if id=="health":
  var health_bar:=TACTICAL_HEALTH_BAR.new()
  column.add_child(health_bar)
  bars[id]=health_bar
 elif id in ["stamina","bullet_time"]:
  var bar:=TACTICAL_STAMINA_BAR.new()
  column.add_child(bar)
  bars[id]=bar
 blocks[id]=panel

func _apply_palette() -> void:
 var accent: Color=display_options.effective_hud_color()
 for heading in headings.values():
  heading.add_theme_color_override("font_color",accent.darkened(0.18))
 for label in texts.values():
  label.add_theme_color_override("font_color",accent)
 bars.health.accent=accent
 bars.stamina.accent=accent
 if bars.has("bullet_time"): bars.bullet_time.accent=accent
 cartridges.accent=accent
 cartridges.queue_redraw()
 for panel in blocks.values():
  if not editing: panel.add_theme_stylebox_override("panel",_hud_style())
func _build_toolbar() -> void:
 toolbar=HBoxContainer.new()
 toolbar.add_theme_constant_override("separation",8)
 add_child(toolbar)
 telemetry_button=_button("Телеметрия · F12",func(): set_telemetry_enabled(not settings.hud_telemetry_enabled))
 telemetry_button.toggle_mode=true
 toolbar.add_child(telemetry_button)
 edit_button=_button("Настроить HUD · H",func(): set_editing(not editing))
 toolbar.add_child(edit_button)
func _number(minimum: float,maximum: float,step: float,callback: Callable) -> SpinBox:
 var number:=SpinBox.new()
 number.min_value=minimum
 number.max_value=maximum
 number.step=step
 number.custom_minimum_size.x=100
 number.value_changed.connect(callback)
 number.get_line_edit().text_submitted.connect(func(_value): number.apply(); number.get_line_edit().release_focus())
 return number
func _build_editor() -> void:
 editor=PanelContainer.new()
 editor.add_theme_stylebox_override("panel",_style())
 add_child(editor)
 var column:=VBoxContainer.new()
 editor.add_child(column)
 var hint:=Label.new()
 hint.text="Перетаскивайте блоки мышью. X/Y — положение на экране; размер настраивается отдельно."
 column.add_child(hint)
 var row:=HBoxContainer.new()
 column.add_child(row)
 choice=OptionButton.new()
 for title in PARAMETERS.TITLES: choice.add_item(title)
 if stage is Node3D: choice.add_item("Замедление времени")
 choice.item_selected.connect(func(index): _finish_editing(); selected=blocks.keys()[index]; _sync_editor())
 row.add_child(choice)
 x_number=_number(0,100,.1,func(v): _change("x",v/100))
 y_number=_number(0,100,.1,func(v): _change("y",v/100))
 scale_number=_number(.5,2,.05,func(v): _change("scale",v))
 x_number.prefix="X "
 y_number.prefix="Y "
 x_number.suffix="%"
 y_number.suffix="%"
 scale_number.prefix="× "
 for number in [x_number,y_number,scale_number]: row.add_child(number)
 show_toggle=CheckButton.new()
 show_toggle.text="Показывать"
 show_toggle.toggled.connect(func(value):
  if not syncing: settings.set("hud_"+selected+"_visible",value); _changed())
 row.add_child(show_toggle)
 var actions:=HBoxContainer.new()
 column.add_child(actions)
 actions.add_child(_button("Сохранить HUD",save_layout))
 actions.add_child(_button("Сбросить размещение",reset_layout))
 actions.add_child(_button("Готово",func(): set_editing(false)))
 status=Label.new()
 status.text="Изменения в памяти. Для записи в профиль нажмите «Сохранить HUD»."
 actions.add_child(status)
 editor.hide()
func _finish_editing() -> void:
 for number in [x_number,y_number,scale_number]:
  if number and number.get_line_edit().has_focus(): number.apply(); number.get_line_edit().release_focus()
func _change(suffix: String,value: float) -> void:
 if syncing: return
 settings.set_parameter("hud_"+selected+"_"+suffix,value)
 _changed()
func _changed() -> void:
 status.text="Не сохранено · нажмите «Сохранить HUD»"
 _layout()
 stage.camera_overlay._sync()
func _sync_editor() -> void:
 syncing=true
 choice.select(blocks.keys().find(selected))
 x_number.set_value_no_signal(settings.get("hud_"+selected+"_x")*100)
 y_number.set_value_no_signal(settings.get("hud_"+selected+"_y")*100)
 scale_number.set_value_no_signal(settings.get("hud_"+selected+"_scale"))
 show_toggle.set_pressed_no_signal(settings.get("hud_"+selected+"_visible"))
 syncing=false
func set_editing(value: bool) -> void:
 _finish_editing()
 editing=value
 dragging=""
 if value:
  var dev = stage.developer.developer_mode if stage is Node3D else stage.developer_mode
  dev.set_enabled(false)
 Input.mouse_mode=Input.MOUSE_MODE_VISIBLE
 _suppress_shot()
 editor.visible=value
 _refresh_shortcuts()
 for panel in blocks.values():
  panel.add_theme_stylebox_override("panel",_style() if value else _hud_style())
 _sync_editor()
 _layout()

func _refresh_shortcuts() -> void:
 telemetry_button.text = "Телеметрия · %s" % CONTROLS.caption("core_telemetry")
 edit_button.text = ("%s · %s" % ["Редактор HUD" if editing else "Настроить HUD",CONTROLS.caption("core_hud_edit")])

func _suppress_shot() -> void:
 if stage is Node3D: stage.developer.developer_prepare()
 else: stage.suppress_mouse_until_release=true; stage.player.weapon.queued_single_press=false
func set_telemetry_enabled(value: bool) -> void:
 settings.hud_telemetry_enabled=value
 var dev = stage.developer.developer_mode if stage is Node3D else stage.developer_mode
 dev.telemetry_toggle.set_pressed_no_signal(value)
 _apply_telemetry()
 _suppress_shot()
func blocks_mouse_input(point: Vector2) -> bool:
 return editing or (edit_button.visible and edit_button.get_global_rect().has_point(point)) or toolbar.visible and toolbar.get_global_rect().has_point(point)
func _drag_input(event: InputEvent,id: String) -> void:
 if not editing: return
 if event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT:
  if event.pressed:
   _finish_editing()
   selected=id
   dragging=id
   drag_offset=get_global_mouse_position()-blocks[id].position
   _sync_editor()
  else: dragging=""
  accept_event()
func move_block(id: String,point: Vector2) -> void:
 var panel: Control=blocks[id]
 var placement_size: Vector2=Vector2(panel.size.x,76) if id=="stamina" else panel.size
 var available: Vector2=(get_viewport_rect().size-placement_size*panel.scale).max(Vector2.ZERO)
 settings.set_parameter("hud_"+id+"_x",clampf(point.x/maxf(1,available.x),0,1))
 settings.set_parameter("hud_"+id+"_y",clampf(point.y/maxf(1,available.y),0,1))
 _changed()
 _sync_editor()
func _input(event: InputEvent) -> void:
 if stage is Node3D and stage.pack.visible: return
 if event.is_action("core_reload",true):
  if _reload_key(event): get_viewport().set_input_as_handled()
  return
 if event.is_action_pressed("core_reset"):
  reload_pressed_at = -1
  cartridges.clear_memory()
 if editing and event is InputEventMouseMotion and dragging!="":
  move_block(dragging,event.position-drag_offset)
  get_viewport().set_input_as_handled()
 if event is InputEventMouseButton and not event.pressed: dragging=""
 if not event.is_pressed() or event.is_echo(): return
 if (stage.developer.settings_dialog_open if stage is Node3D else stage.settings_dialog_open): return
 var focus:=get_viewport().gui_get_focus_owner()
 if focus is LineEdit or focus is TextEdit:
  if editing and event.is_action_pressed("core_pause"):
   _finish_editing()
   get_viewport().set_input_as_handled()
  return
 if editing and (event.is_action_pressed("core_developer") or event.is_action_pressed("core_tuner") or event.is_action_pressed("core_weapon_tuner") or event.is_action_pressed("core_camera_tuner") or event.is_action_pressed("core_zombie_tuner") or event.is_action_pressed("core_concept_zombie_test")):
  set_editing(false)
 if event.is_action_pressed("core_telemetry"):
  set_telemetry_enabled(not settings.hud_telemetry_enabled)
  get_viewport().set_input_as_handled()
 elif event.is_action_pressed("core_hud_edit") or (editing and event.is_action_pressed("core_pause")):
  set_editing(not editing)
  get_viewport().set_input_as_handled()
func _collect_telemetry() -> void:
 if stage is Node3D: telemetry_nodes.assign([stage.hud,stage.combat.readout])
 else:
  for child in stage.hud.get_parent().get_children():
   if child is Label and child!=stage.interaction_hint: telemetry_nodes.append(child)
  telemetry_nodes.append(stage.ammo_progress)
 for child in get_tree().get_nodes_in_group("gameplay_telemetry"):
  if stage.is_ancestor_of(child) and child is Control: telemetry_nodes.append(child)
 _apply_telemetry()
func _apply_telemetry() -> void:
 var enabled: bool=settings.hud_telemetry_enabled
 var dev = stage.developer.developer_mode if stage is Node3D else stage.developer_mode
 dev.telemetry_toggle.set_pressed_no_signal(enabled)
 telemetry_button.set_pressed_no_signal(enabled)
 if stage is Node3D:
  for enemy in stage.combat.targets+stage.combat.enemies: enemy.label.visible=enabled
 else:
  for enemy in stage.level.enemies:
   if enemy.has_method("set_telemetry_enabled"): enemy.set_telemetry_enabled(enabled)
 for node in telemetry_nodes:
  if is_instance_valid(node):
   if stage is Node2D and node==stage.ammo_progress: node.visible=enabled and stage.player.weapon.reloading
   else: node.visible=enabled
func _gun() -> Node:
 return stage.combat.gun if stage is Node3D else stage.player.weapon

func _can_use_reload() -> bool:
 if editing or stage.player.health <= 0 or get_tree().paused: return false
 if stage is Node2D:
  var player = stage.player
  return not stage.transition_active and not stage._blocks_keyboard() and not player.weapon.shovel_selected() and not player.grenades.busy() and not player.pushing and not player.climbing and not player.parkour_active() and player.dash_left<=0 and player.slide_left<=0 and not (player.blast_ragdoll and player.blast_ragdoll.active)
 var focus := get_viewport().gui_get_focus_owner()
 return not (focus is LineEdit or focus is TextEdit) and not stage.paused and not stage.map_panel.visible and not stage.campaign_controls_locked() and not stage.developer.developer_mode.enabled and not stage.developer.settings_dialog_open and not stage.combat.holstered and stage.combat.holster_blend<=.01 and not stage.player.model.death_ragdoll.active and not stage.player.climbing and not stage.player.parkour.active and stage.player.dash_left<=0 and stage.player.slide_left<=0 and stage.player.get_up_left<=0 and not stage.player.grenades.busy() and not is_instance_valid(stage.props_3d.grabbed)

func _update_hold(data: Dictionary) -> void:
 if reload_pressed_at < 0: return
 if not _can_use_reload() or reload_weapon != data.weapon_id or not data.ammo_enabled or data.reloading:
  reload_pressed_at = -1
  return
 if not inspected_this_hold and Time.get_ticks_msec()-reload_pressed_at >= INSPECT_MS:
  inspected_this_hold = true
  if stage is Node3D: stage.combat.begin_inspection()
  else: _show_checked_magazine(data.weapon_id,data.magazine)

func _show_checked_magazine(weapon_id: String, rounds: int) -> void:
 if stage is Node3D: stage.combat.gun.unknown.erase(weapon_id)
 cartridges.inspect(weapon_id,rounds,display_options.hud_ammo_seconds)

func _reload_key(event: InputEvent) -> bool:
 if event.is_echo(): return reload_pressed_at >= 0
 if event.is_pressed():
  if reload_pressed_at>=0: return true
  if stage is Node3D and stage.combat.inspection.active(): return true
  if not _can_use_reload(): return false
  var data := read_data()
  if stage is Node3D and data.reloading and reload_weapon==data.weapon_id and Time.get_ticks_msec()-last_reload_tap<=stage.combat.gun.tuning.reload_double_ms:
   last_reload_tap = -10000
   stage.combat.gun.quick_release()
   return true
  if not data.ammo_enabled or data.reloading: return false
  reload_pressed_at = Time.get_ticks_msec()
  reload_weapon = data.weapon_id
  inspected_this_hold = false
  return true
 if reload_pressed_at < 0: return false
 if Input.is_action_pressed("core_reload"): return true
 _update_hold(read_data())
 if reload_pressed_at >= 0 and not inspected_this_hold:
  if stage is Node3D:
   if stage.combat.gun.begin_reload():
    last_reload_tap = Time.get_ticks_msec()
    stage.combat.reload_start = stage.combat.aim_direction
    stage.combat.reload_facing = stage.combat.aim_facing
  else: stage.player.weapon.request_reload()
 reload_pressed_at = -1
 return true

func read_data() -> Dictionary:
 var native:=stage is Node3D
 var player=stage.player
 var gun=_gun()
 var id: String=("" if gun.unarmed else gun.weapon_id) if native else gun.equipped_weapon_id
 var mag: int=gun.magazine if native else gun.magazine_ammo
 var reserve: int=gun.reserve if native else gun.reserve_ammo
 var capacity: int=gun.tuning.magazine_capacity if native else gun.capacity()
 var fraction: float=player.reserve if native else player.sprint_reserve
 var grenades: Variant=null
 var held:=false
 if "grenades" in player and is_instance_valid(player.grenades):
  grenades="∞" if player.grenades.tuning.grenades_infinite else player.grenades.count
  held=player.grenades.preparing()
 var gadgets: Variant=stage.get_hud_gadgets() if stage.has_method("get_hud_gadgets") else null
 var ammo_enabled: bool = gun.tuning.weapon_enabled and gun.tuning.magazine_enabled and (id!="" if native else not gun.shovel_selected())
 return {"health":player.health,"max_health":player.maximum_health(),"stamina":fraction,"stamina_seconds":fraction*player.tuning.sprint_duration,"stamina_duration":player.tuning.sprint_duration,"stamina_enabled":player.tuning.sprint_enabled,"weapon_id":id,"weapon":CATALOG.WEAPONS[CATALOG.index_for(id)].name if id!="" else "Нет оружия","magazine":mag,"capacity":capacity,"reserve":reserve,"total":mag+reserve,"reloading":gun.reload_left>0 if native else gun.reloading,"grenades":grenades,"held_grenade":held,"gadgets":gadgets,"rpm":gun.tuning.rounds_per_minute,"ammo_enabled":ammo_enabled}

func _record_ammo_shot() -> void:
 if not cartridges.remembered: return
 var gun := _gun()
 if not gun.tuning.magazine_enabled: return
 var native := stage is Node3D
 var id: String = gun.weapon_id if native else gun.equipped_weapon_id
 var capacity: int = gun.tuning.magazine_capacity if native else gun.capacity()
 cartridges.record_shot(id,capacity,Engine.get_physics_frames(),settings)

func _process(dt: float) -> void:
 last_data=read_data()
 var d:=last_data
 texts.health.text=String.num(d.health,3)+" / "+String.num(d.max_health,3)+" HP"
 bars.health.preview = stage.player.heal_preview/maxf(1,d.max_health) if "heal_preview" in stage.player else 0.0
 bars.health.value=clampf(d.health/maxf(1,d.max_health),0,1)
 bars.stamina.value=d.stamina
 if bars.has("bullet_time"):
  var clock: CoreBulletTime3D = stage.bullet_time
  bars.bullet_time.value = clock.resource/maxf(.001,clock.resource_max)
  texts.bullet_time.text = clock.manual_feedback_text()
  texts.bullet_time.visible = not texts.bullet_time.text.is_empty()
 texts.weapon.text=d.weapon
 if stage is Node3D:
  var gun = stage.combat.gun
  if not gun.unarmed: texts.weapon.text += " · АВТ" if gun.tuning.fire_mode==0 else " · ОДН"
  texts.weapon.self_modulate = gun.TINT[gun.grade(gun.weapon_id)]
  if gun.jammed(): texts.weapon.text += " · КЛИН ["+CONTROLS.caption("core_reload")+"]"
 var paused: bool = stage.paused if stage is Node3D else get_tree().paused
 cartridges.advance(d.weapon_id,d.magazine,d.ammo_enabled and d.health>0 and not d.reloading,0.0 if paused else dt)
 _update_hold(d)
 var show_total: bool = display_options.hud_ammo_total and (editing or d.ammo_enabled)
 var status := "Перезарядка" if d.reloading else ""
 if stage is Node3D and stage.combat.gun.clearing: status = "Клин"
 texts.ammo.text = ("Запас %d"%d.reserve+(" · " if status!="" else "") if show_total else "")+status
 texts.ammo.visible = not texts.ammo.text.is_empty()
 cartridges.display_rounds(d.magazine,editing,display_options.hud_ammo_icons)
 headings.ammo.visible = editing or texts.ammo.visible or cartridges.visible
 texts.grenades.text="Не подключены" if d.grenades==null else str(d.grenades)+(" + 1 в руке" if d.held_grenade else "")
 texts.gadgets.text="Не подключены" if d.gadgets==null else str(d.gadgets)
 _layout()
 _apply_telemetry()
func _layout() -> void:
 if not toolbar: return
 var viewport:=get_viewport_rect().size
 if not extra.has("tools"): toolbar.position=Vector2(maxf(8,(viewport.x-toolbar.size.x)*.5),12)
 editor.position=Vector2(maxf(8,(viewport.x-editor.size.x)*.5),62)
 for id in blocks:
  var panel: Control=blocks[id]
  if extra.has(id):
   var item: Control = extra[id]
   if not is_instance_valid(item): continue
   var extent := item.size.max(item.get_combined_minimum_size()).max(Vector2(82,30))
   var zoom: float = minf(settings.get("hud_"+id+"_scale"),minf(viewport.x/extent.x,viewport.y/extent.y))
   var pos := Vector2(settings.get("hud_"+id+"_x"),settings.get("hud_"+id+"_y"))
   panel.size = extent
   panel.scale = Vector2.ONE*zoom
   panel.position = (viewport-extent*zoom)*pos
   panel.visible = editing
   item.scale = panel.scale
   if id=="cue" and not editing:
    item.position = (item.get_meta("anchor",Vector2.ZERO)+viewport*(pos-Vector2(.5,.4))).clamp(Vector2.ZERO,viewport-extent*zoom)
   else: item.position = panel.position
   var enabled: bool = settings.hud_enabled and settings.get("hud_"+id+"_visible")
   item.modulate.a = (1.0 if editing else settings.hud_opacity if enabled else 0.0)
   if id in ["tools","editor_key","back"]: item.visible = enabled and not editing
   continue
  # Wrapped labels can report a transient tall minimum before receiving width.
  panel.size=Vector2(330,96) if id=="ammo" else Vector2(250,34) if id in ["stamina","bullet_time"] else Vector2(250,76)
  var factor: float=settings.get("hud_"+id+"_scale")
  factor=minf(factor,minf(viewport.x/maxf(1,panel.size.x),viewport.y/maxf(1,panel.size.y)))
  panel.scale=Vector2.ONE*factor
  var placement_size: Vector2=Vector2(panel.size.x,76) if id=="stamina" else panel.size
  var available: Vector2=(viewport-placement_size*factor).max(Vector2.ZERO)
  panel.position=available*Vector2(settings.get("hud_"+id+"_x"),settings.get("hud_"+id+"_y"))
  panel.visible=editing or (settings.hud_enabled and settings.get("hud_"+id+"_visible"))
  if id=="ammo" and not editing: panel.visible = panel.visible and headings.ammo.visible
  if id=="bullet_time" and not editing:
   var clock: CoreBulletTime3D = stage.bullet_time
   panel.visible = panel.visible and stage.player.health>0 and (texts.bullet_time.visible or (clock.enabled and (not clock.active_kind.is_empty() or clock.resource<clock.resource_max)))
  panel.modulate.a=1.0 if editing else settings.hud_opacity
  panel.mouse_filter=Control.MOUSE_FILTER_STOP if editing else Control.MOUSE_FILTER_IGNORE
func save_layout() -> void:
 _finish_editing()
 var config:=ConfigFile.new()
 var result:=config.load(stage.camera_settings_path)
 if result not in [OK,ERR_FILE_NOT_FOUND]:
  status.text="Ошибка чтения профиля (%d), файл не изменён" % result
  return
 if result==ERR_FILE_NOT_FOUND:
  for key in settings.as_dictionary(): config.set_value("camera",key,settings.get(key))
 for entry in PARAMETERS.PARAMS+PARAMETERS.SWITCHES: config.set_value("camera",entry[0],settings.get(entry[0]))
 result=config.save(stage.camera_settings_path)
 status.text="HUD сохранён в профиль камеры" if result==OK else "Не удалось сохранить HUD (%d)" % result
 if result==OK:
  for entry in PARAMETERS.PARAMS+PARAMETERS.SWITCHES: stage.camera_overlay.saved_values[entry[0]]=settings.get(entry[0])
func reset_layout() -> void:
 var defaults:=CoreCameraSettings.new()
 for entry in PARAMETERS.PARAMS:
  if entry[0]!="hud_opacity": settings.set(entry[0],defaults.get(entry[0]))
 _sync_editor()
 _changed()

func attach(id: String,title: String,item: Control) -> void:
 if blocks.has(id): return
 extra[id] = item
 var proxy := PanelContainer.new()
 proxy.add_theme_stylebox_override("panel",_style())
 var caption := Label.new()
 caption.text = title
 caption.mouse_filter = Control.MOUSE_FILTER_IGNORE
 proxy.add_child(caption)
 proxy.gui_input.connect(_drag_input.bind(id))
 add_child(proxy)
 proxy.hide()
 blocks[id] = proxy
 choice.add_item(title)
 move_child(editor,-1)

func attach_common(portrait) -> void:
 attach("face","Портрет",portrait)
 attach("line","Реплика",portrait.thought)
 attach("cue","Знак речи",portrait.marker)
 edit_button.reparent(self,false)
 toolbar.reset_size()
 edit_button.reset_size()
 attach("tools","Телеметрия",toolbar)
 attach("editor_key","Настройка HUD",edit_button)
 attach("locked","Недоступный проход",stage.doors_3d.hint)
 attach("qte","Последний шанс",stage.bullet_time_actions.hint)
 attach("props","Предметы",stage.prop_prompt)
 attach("motion","Телеметрия движения",stage.hud)
 attach("guninfo","Телеметрия оружия",stage.combat.readout)
 var fps = get_tree().root.get_node_or_null("FpsCounter")
 if fps: attach("fps","Частота кадров",fps.label)
 var action := Label.new()
 action.name = "Interaction"
 var charge := ProgressBar.new()
 charge.name = "KickPower"
 charge.show_percentage = false
 charge.mouse_filter = Control.MOUSE_FILTER_IGNORE
 charge.position = Vector2(0,27)
 charge.size = Vector2(186,9)
 charge.add_theme_stylebox_override("fill",_style().duplicate())
 charge.get_theme_stylebox("fill").bg_color = Color("ffce79")
 charge.hide()
 action.add_child(charge)
 action.mouse_filter = Control.MOUSE_FILTER_IGNORE
 action.add_theme_color_override("font_color",Color("ffdc91"))
 action.add_theme_font_size_override("font_size",18)
 action.add_theme_stylebox_override("normal",_style())
 add_child(action)
 attach("use","Действие",action)
 _layout()

func update_interaction() -> void:
 if not extra.has("use"): return
 var action: Label = extra["use"]
 action.hide()
 var bar:ProgressBar = action.get_node("KickPower")
 bar.hide()
 if editing or stage.paused or stage.player.health<=0: return
 if stage.props_3d.charging:
  if stage.props_3d.charge<=0: return
  bar.value = stage.props_3d.charge*100
  action.text = "  ПИНОК   ×%.2f  " % stage.props_3d.power
  bar.show()
  action.show()
  return
 if stage.player.field_action in ["approach","search"]: return
 if stage.player.field_action!="":
  action.text = "  %s   %d %%  "%["Перевязка" if stage.player.field_action=="heal" else "Обыск",stage.player.field_phase*100]
  action.show()
  return
 if stage.campaign_controls_locked(): return
 var door: Dictionary = stage.doors_3d.nearest()
 var title: String = stage.pack.pickup_hint()
 if title!="": pass
 elif not door.is_empty():
  var reason: String = stage.doors_3d._reason(door)
  if reason!="": return
  title = door.label
 elif "story" in stage and is_instance_valid(stage.story) and stage.story.has_method("_nearest") and stage.story._can_act():
  var key: String = stage.story._nearest()
  if key!="": title = stage.story._action_label(key)
 if title!="":
  action.text = "  [ %s ]   %s  "%[CONTROLS.caption("core_interact"),title]
  action.reset_size()
  action.show()
