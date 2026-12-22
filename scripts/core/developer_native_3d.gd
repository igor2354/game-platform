extends Node
## Adapter: the existing F2 workspace owns the same live resources and panels.
var stage: Node3D
var player: CharacterBody3D
var movement_overlay: CoreMovementOverlay
var shooting_overlay: CoreMovementOverlay
var camera_overlay: CoreMovementOverlay
var zombie_overlay: CoreMovementOverlay
var ragdoll_overlay: CoreMovementOverlay
var health_overlay: CoreMovementOverlay
var fog_overlay: CoreMovementOverlay
var particle_overlay: CoreMovementOverlay
var developer_mode: CoreDeveloperMode
var respawn_enemies_button: Button
var fog_of_war: Node
var fog_readout: Label
var dialog: FileDialog
var settings_dialog_open := false
var dialog_exporting := false
var bullet_page: Control
var damage_page: Control
var dialog_was_paused := false
var suppress_mouse_until_release := true
var debug_view: Node3D
var paused: bool:
 get: return stage.paused

func _ready() -> void:
 stage = get_parent()
 player = stage.player
 movement_overlay = stage.movement_overlay
 shooting_overlay = stage.combat.overlay
 camera_overlay = stage.camera_overlay
 zombie_overlay = stage.combat.zombie_overlay
 ragdoll_overlay = stage.ragdoll_overlay
 var layer := CanvasLayer.new()
 layer.layer = 90
 layer.process_mode = Node.PROCESS_MODE_ALWAYS
 add_child(layer)
 health_overlay = _view(player.tuning,movement_overlay,["Здоровье"],CoreMovementSettings.PARAMS,layer)
 particle_overlay = _view(player.tuning,movement_overlay,["Частицы и эффекты"],CoreMovementSettings.PARAMS,layer)
 fog_overlay = _view(stage.camera_settings,camera_overlay,CoreCameraSettings.FOG.GROUPS.duplicate(),CoreCameraSettings.FOG.PARAMS,layer)
 fog_of_war = stage.fog_of_war
 var diagnostics = fog_overlay.tabs.get_tab_control(fog_overlay.groups.find("Диагностика")).get_child(0)
 fog_readout = Label.new()
 diagnostics.add_child(fog_readout)
 var clear_fog := Button.new()
 clear_fog.text = "Очистить разведку"
 clear_fog.pressed.connect(fog_of_war.reset)
 diagnostics.add_child(clear_fog)
 for overlay in _ui_overlays():
  overlay.hosted = true
  overlay.export_requested.connect(_open_settings_dialog.bind(true))
  overlay.import_requested.connect(_open_settings_dialog.bind(false))
  overlay.settings_changed.connect(_settings_changed)
 respawn_enemies_button = Button.new()
 respawn_enemies_button.text = "Возродить всех врагов · F7"
 respawn_enemies_button.pressed.connect(_respawn_enemies)
 layer.add_child(respawn_enemies_button)
 debug_view = preload("res://scripts/core/developer_debug_3d.gd").new()
 debug_view.stage = stage
 stage.add_child(debug_view)
 developer_mode = CoreDeveloperMode.new()
 developer_mode.lab = self
 layer.add_child(developer_mode)
 developer_mode.debug_toggle.button_pressed=stage.camera_settings.debug_zones_3d
 developer_mode.debug_toggle.toggled.connect(func(on): stage.camera_settings.debug_zones_3d=on)
 bullet_page = preload("res://scripts/core/bullet_time_panel_3d.gd").new()
 bullet_page.name = "Замедление времени 3D"
 bullet_page.manager = stage.bullet_time
 bullet_page.settings_path = stage.bullet_time_settings_path
 developer_mode.player_tabs.add_child(bullet_page)
 damage_page = preload("res://scripts/core/anatomical_damage_panel_3d.gd").new()
 damage_page.name = "Повреждения 3D"
 damage_page.settings = stage.anatomical_settings
 damage_page.settings_path = stage.anatomical_settings_path
 var injuries := TabContainer.new()
 injuries.name="Повреждения 3D"
 developer_mode.weapon_tabs.add_child(injuries)
 damage_page.name="Анатомия"
 injuries.add_child(damage_page)
 shooting_overlay.tabs.get_node("Импакт").reparent(injuries)
 var arsenal := VBoxContainer.new()
 arsenal.name = "Выдача и боезапас"
 developer_mode.weapon_tabs.add_child(arsenal)
 developer_mode.ammo_button.reparent(arsenal)
 var refill := Button.new()
 refill.text = "Пополнить все ресурсы"
 refill.pressed.connect(refill_resources)
 arsenal.add_child(refill)
 for entry in preload("res://scripts/campaign/catalog.gd").WEAPONS:
  var issue := Button.new()
  issue.text = "Выбрать   ·   "+entry.name
  issue.pressed.connect(stage.combat.loadout.debug_equip.bind(entry.id))
  arsenal.add_child(issue)
 get_viewport().size_changed.connect(func(): developer_mode.size = get_viewport().get_visible_rect().size)
 var workspace_content := developer_mode.panel.get_child(0)
 var workspace_scroll := ScrollContainer.new()
 workspace_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
 developer_mode.panel.add_child(workspace_scroll)
 workspace_content.reparent(workspace_scroll)
 workspace_content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
 developer_mode.enemy_tools.invulnerable_toggle.tooltip_text = "Урон не уменьшает HP. Включение оживляет погибших на месте. В профили не записывается."
 _mark_capabilities()
 var grenade_refill=Button.new()
 grenade_refill.text="Пополнить запас гранат"
 grenade_refill.pressed.connect(func(): developer_prepare(); player.grenades.refill())
 ragdoll_overlay.tabs.get_tab_control(ragdoll_overlay.groups.find("Гранаты")).get_child(0).add_child(grenade_refill)
 if not "map_id" in stage.geometry:
  _fixture_button(movement_overlay,"Толкание","К ящику",Vector2(-460,760))
  _fixture_button(ragdoll_overlay,"Бочки","К бочкам",CoreMovementLevel.EXPLOSION_TEST_SPAWN)
  _fixture_button(ragdoll_overlay,"Подвесные грузы","К подвесным грузам",CoreMovementLevel.HANGING_TEST_SPAWN)
 dialog = FileDialog.new()
 dialog.access = FileDialog.ACCESS_FILESYSTEM
 dialog.filters = PackedStringArray(["*.json ; Настройки UBERSHRIKE"])
 dialog.process_mode = Node.PROCESS_MODE_ALWAYS
 dialog.file_selected.connect(_file_selected)
 dialog.canceled.connect(_close_settings_dialog)
 layer.add_child(dialog)
 var button := Button.new()
 var controls = preload("res://scripts/ui/control_bindings.gd")
 var refresh_caption := func(): button.text = "Разработчик · %s" % controls.caption("core_developer")
 controls.access(get_tree()).changed.connect(refresh_caption)
 refresh_caption.call()
 button.position = Vector2(24,24)
 button.hide()
 button.pressed.connect(developer_mode.toggle)
 layer.add_child(button)

func _fixture_button(overlay: CoreMovementOverlay, group: String, title: String, point: Vector2) -> void:
 var index := overlay.groups.find(group)
 if index < 0:
  return
 var button := Button.new()
 button.text = title
 button.pressed.connect(func():
  developer_prepare()
  stage.props_3d.release_grab()
  player.position = stage.geometry.point(point)+Vector3.UP*.02
  player.velocity = Vector3.ZERO
  developer_mode.set_enabled(false)
 )
 overlay.tabs.get_tab_control(index).get_child(0).add_child(button)

func _view(resource: Resource,owner_overlay: CoreMovementOverlay,groups: Array,params: Array,layer: CanvasLayer) -> CoreMovementOverlay:
 var overlay := CoreMovementOverlay.new()
 overlay.hosted = true
 overlay.settings = resource
 overlay.defaults = owner_overlay.defaults
 overlay.profile_owner = owner_overlay
 overlay.settings_path = owner_overlay.settings_path
 overlay.groups.assign(groups)
 overlay.params = params.filter(func(p): return p[6] in groups)
 for p in overlay.params: overlay.profile_keys.append(p[0])
 var switches: Array = CoreMovementSettings.SWITCHES if resource is CoreMovementSettings else CoreCameraSettings.FOG.SWITCHES
 for p in switches:
  if p[2] in groups: overlay.profile_keys.append(p[0])
 layer.add_child(overlay)
 return overlay

func _overlays() -> Array[CoreMovementOverlay]:
 return [movement_overlay,shooting_overlay,camera_overlay,zombie_overlay,ragdoll_overlay]
func _ui_overlays() -> Array[CoreMovementOverlay]:
 return [movement_overlay,shooting_overlay,camera_overlay,zombie_overlay,ragdoll_overlay,health_overlay,fog_overlay,particle_overlay]
func developer_enemies() -> Array:
 return stage.combat.targets+stage.combat.enemies
func developer_prepare() -> void:
 suppress_mouse_until_release = true
 stage.combat.gun.queued_single_press = false
 stage.combat.gun.trigger_needs_release = true
 if player.grenades: player.grenades.cancel_charge()
 player.buffer = 0
 player.dash_held = Input.is_action_pressed("core_dash")
func refill_resources() -> void:
 developer_prepare()
 var bag = stage.pack
 var gun = stage.combat.gun
 if player.field_action=="heal": bag.finish_action()
 player.set_current_health(player.maximum_health())
 player.heal_preview = 0
 bag.med_delay_left = 0
 bag.med_cooldown_left = 0
 player.reserve = 1
 player.exhausted = false
 player.dash_lock = 0
 player.slide_lock = 0
 player.air_dash_used = false
 var clock = stage.bullet_time
 clock.cancel()
 clock.resource = clock.resource_max
 clock.last_trigger.clear()
 clock.recent.clear()
 player.grenades.count = maxi(player.grenades.count,maxi(5,roundi(player.grenades.tuning.grenade_starting_count)))
 for grade in 4:
  if not bag.medicine.has(grade): bag.medicine.append(grade)
 gun.cancel_reload()
 var owned := [bag.slot_id(1),bag.slot_id(2)]
 owned.append_array(bag.items.keys())
 for key in owned:
  if not bag.gun_key(key): continue
  var base:String = bag.model(key)
  var cap:int = bag.defaults(base).magazine_capacity
  bag.write_mag(key,"",cap)
  if key==stage.combat.loadout.active:
   gun.condition[base] = 100.0
   gun.jams.erase(base)
  else:
   var data:Dictionary = stage.combat.loadout.copies[key]
   data.condition = 100.0
   data.jam = false
 # Fill one stack per calibre first, then distribute the remaining cells.
 var ids := [gun.weapon_id]
 for base in bag.CATALOG.FEEDS:
  if base!=gun.weapon_id: ids.append(base)
 for pass_index in 4:
  for base in ids:
   var goal:int = gun.tuning.starting_reserve if gun.weapon_id==base else bag.defaults(base).starting_reserve
   var missing:int = mini(maxi(goal,bag.STACK),(pass_index+1)*bag.STACK)-bag.rounds(base,"reserve")
   if missing>0: bag.add_rounds(base,missing)

func developer_refill() -> void:
 var gun = stage.combat.gun
 gun.refill_ammunition()
 if player.grenades: player.grenades.refill()
func pause_input(event:InputEvent) -> bool:
 if not event.is_pressed() or settings_dialog_open: return false
 if developer_mode.enabled and event.is_action_pressed("core_pause"):
  developer_mode.set_enabled(false)
  return true
 for action in ["core_developer","core_tuner","core_weapon_tuner","core_camera_tuner","core_zombie_tuner","core_concept_zombie_test"]:
  if event.is_action_pressed(action): return handle_key(event)
 return false

func developer_pause() -> void:
 if stage.death_menu.screen.visible:
  stage.resume_game()
  return
 stage.paused = not stage.paused
func developer_debug(zones: bool,telemetry: bool) -> void:
 if is_instance_valid(debug_view): debug_view.visible = zones
 stage.hud.visible = telemetry
 stage.combat.readout.visible = telemetry
func _recover() -> void:
 developer_prepare()
 player.reset()
 stage.combat.reset_test_world()
 stage.camera_kick = Vector2.ZERO
 stage.camera_shake = 0
func _respawn_enemies() -> void:
 developer_prepare()
 stage.combat.gun.projectiles.clear()
 for enemy in developer_enemies(): enemy.reset()
func _teleport_zombie() -> void:
 developer_prepare()
 player.position = stage.geometry.point(Vector2(4980,760))+Vector3.UP*.02
 player.velocity = Vector3.ZERO
func _teleport_player(_point: Vector2) -> void:
 developer_prepare()
 player.position = stage.geometry.point(Vector2(2460,760))+Vector3.UP*.02
 player.velocity = Vector3.ZERO
func _update_camera(_instant := false) -> void:
 _settings_changed()
 stage.update_camera(1.0)
func _settings_changed() -> void:
 if is_instance_valid(developer_mode):
  developer_mode.debug_toggle.button_pressed=stage.camera_settings.debug_zones_3d
 player.apply_health_limit()
 player.apply_feature_settings()
 stage.combat.gun.apply_tuning()
 if is_instance_valid(fog_of_war): fog_of_war.apply_settings()

func handle_key(event: InputEvent) -> bool:
 if not event.is_pressed() or event.is_echo(): return false
 var focus := get_viewport().gui_get_focus_owner()
 if focus is LineEdit or focus is TextEdit:
  if event.is_action_pressed("core_pause"):
   for overlay in _ui_overlays(): overlay._finish_editing("")
   developer_mode.finish_health_edit()
  return true
 if settings_dialog_open: return true
 if event.is_action_pressed("core_developer"): developer_mode.toggle()
 elif event.is_action_pressed("core_tuner"): developer_mode.toggle_overlay(0)
 elif event.is_action_pressed("core_weapon_tuner"): developer_mode.toggle_overlay(1)
 elif event.is_action_pressed("core_camera_tuner"): developer_mode.toggle_overlay(2)
 elif event.is_action_pressed("core_zombie_tuner"): developer_mode.toggle_overlay(3)
 elif event.is_action_pressed("core_concept_zombie_test"): developer_mode.toggle_overlay(4)
 elif event.is_action_pressed("core_debug"): developer_mode.toggle_debug()
 elif event.is_action_pressed("core_respawn_enemies"): _respawn_enemies()
 elif event.is_action_pressed("core_reset"): _recover()
 elif event.is_action_pressed("core_zombie_test"): _teleport_zombie()
 else: return false
 return true
func _input(event: InputEvent) -> void:
 if event is InputEventMouseButton and event.pressed and developer_mode.blocks_mouse_input(event.position): developer_prepare()

func blocks_mouse() -> bool:
 var focus := get_viewport().gui_get_focus_owner()
 return (is_instance_valid(stage.game_hud) and stage.game_hud.blocks_mouse_input(get_viewport().get_mouse_position())) or settings_dialog_open or suppress_mouse_until_release or focus is LineEdit or focus is TextEdit or developer_mode.blocks_mouse_input(get_viewport().get_mouse_position())
func _process(_dt: float) -> void:
 if suppress_mouse_until_release and not Input.is_action_pressed("core_fire") and not Input.is_action_pressed("core_aim"): suppress_mouse_until_release = false

func _resources() -> Dictionary:
 return {"movement":player.tuning,"shooting":stage.combat.gun.tuning,"camera":stage.camera_settings,"zombie":stage.combat.zombie_settings,"ragdoll":stage.ragdoll_settings}
func _open_settings_dialog(exporting: bool) -> void:
 if settings_dialog_open: return
 developer_mode._prepare_action()
 dialog_was_paused = stage.paused
 dialog_exporting = exporting
 settings_dialog_open = true
 stage.paused = true
 dialog.file_mode = FileDialog.FILE_MODE_SAVE_FILE if exporting else FileDialog.FILE_MODE_OPEN_FILE
 dialog.title = "Экспорт всех настроек" if exporting else "Импорт всех настроек"
 dialog.current_file = "ubershrike-settings.json" if exporting else ""
 dialog.popup_centered_clamped(Vector2i(860,560))
func _close_settings_dialog() -> void:
 dialog.hide()
 if not settings_dialog_open: return
 settings_dialog_open = false
 stage.paused = dialog_was_paused
 developer_prepare()
func _file_selected(path: String) -> void:
 if dialog_exporting: export_settings_file(path)
 else: import_settings_file(path)
 _close_settings_dialog()
func export_settings_file(path: String) -> bool:
 developer_mode._prepare_action()
 var profiles := _resources()
 profiles["bullet_time"] = stage.bullet_time
 profiles["anatomical_damage"] = stage.anatomical_settings
 var result := preload("res://scripts/core/settings_file.gd").write_file(path,profiles)
 developer_mode.status.text = "Все семь разделов экспортированы." if result==OK else "Ошибка экспорта: %d" % result
 return result==OK
func import_settings_file(path: String) -> bool:
 developer_mode._prepare_action()
 var defaults := {}
 var names := ["movement","shooting","camera","zombie","ragdoll"]
 for i in 5: defaults[names[i]] = _overlays()[i].defaults
 var bullet_defaults := CoreBulletTime3D.new()
 defaults["bullet_time"] = bullet_defaults
 defaults["anatomical_damage"] = preload("res://scripts/core/anatomical_damage_settings_3d.gd").new()
 var result := preload("res://scripts/core/settings_file.gd").read_file(path,defaults)
 bullet_defaults.free()
 if result.has("error"):
  developer_mode.status.text = result.error
  return false
 var resources := _resources()
 for key in resources: resources[key].apply_values(result.values[key])
 stage.bullet_time.apply_values(result.values.bullet_time)
 stage.anatomical_settings.apply_values(result.values.anatomical_damage)
 _settings_changed()
 developer_mode.save_all()
 for overlay in _ui_overlays(): overlay._sync()
 return true

func extra_profiles(save:bool) -> Array[String]:
 var failures:Array[String]=[]
 if stage.load_user_settings or stage.bullet_time_settings_path != CoreBulletTime3D.SAVE_PATH:
  var result:int = stage.bullet_time.save_saved(stage.bullet_time_settings_path) if save else stage.bullet_time.load_saved(stage.bullet_time_settings_path)
  if result!=OK and (save or result!=ERR_FILE_NOT_FOUND): failures.append("Замедление времени")
 if stage.load_user_settings or stage.anatomical_settings_path != "user://core_anatomical_damage_3d.cfg":
  var result:int = stage.anatomical_settings.save_saved(stage.anatomical_settings_path) if save else stage.anatomical_settings.load_saved(stage.anatomical_settings_path)
  if result!=OK and (save or result!=ERR_FILE_NOT_FOUND): failures.append("Повреждения 3D")
 bullet_page.call_deferred("_rebuild")
 damage_page.call_deferred("build")
 return failures

func _disable_tree(node: Node) -> void:
 if node is BaseButton: node.disabled = true
 if node is SpinBox or node is Slider: node.editable = false
 for child in node.get_children(): _disable_tree(child)
func _mark_capabilities() -> void:
 # Keep the entire compatible profile; unsupported world systems are explicit.
 var absent := {movement_overlay:["Терраформинг","Лопата"],camera_overlay:["Визуал","Нуар","Окружение","Пиксельный мир","Сетка уровня","Размер героя"]}
 for overlay in absent:
  for i in overlay.tabs.get_tab_count():
   if overlay.tabs.get_tab_title(i) not in absent[overlay]: continue
   var page = overlay.tabs.get_tab_control(i)
   _disable_tree(page)
   var box = page.get_child(0)
   var note := Label.new()
   note.text = "В 3D ещё не подключено. Значения сохранены в общем профиле."
   note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
   box.add_child(note)
   box.move_child(note,0)
 _disable_keys(shooting_overlay,["head_damage_multiplier","torso_damage_multiplier","arm_damage_multiplier","leg_damage_multiplier","arm_durability","leg_durability"])
 _disable_keys(camera_overlay,["vertical_aim_deadzone"])
 camera_overlay.feature_toggles.map_enabled.disabled = false
 developer_mode.status.text = "Общие профили 2D/3D. Серые страницы ещё не действуют в 3D; их значения сохраняются."

func _disable_keys(overlay: CoreMovementOverlay,keys: Array) -> void:
 for key in keys:
  if not overlay.rows.has(key): continue
  var row: Dictionary = overlay.rows[key]
  row.number.editable = false
  row.slider.editable = false
  row.number.tooltip_text = "В 3D ещё не подключено. Значение сохранено для совместимости профиля."
