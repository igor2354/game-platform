extends RefCounted
signal changed

const ACTIONS := {
	"core_left": ["Движение влево", [KEY_A, KEY_LEFT]],
	"core_right": ["Движение вправо", [KEY_D, KEY_RIGHT]],
	"core_up": ["Лезть вверх", [KEY_W, KEY_UP]],
	"core_down": ["Лезть вниз", [KEY_S, KEY_DOWN]],
	"core_jump": ["Прыжок и паркур", [KEY_SPACE]],
	"core_walk": ["Медленный шаг", [KEY_CTRL]],
	"core_sprint": ["Спринт", [KEY_SHIFT]],
	"core_crouch": ["Присесть", [KEY_C]],
	"core_slide": ["Подкат", [], "Кнопка приседа во время спринта"],
	"core_dash": ["Рывок", [KEY_ALT]],
	"core_inventory": ["Инвентарь", [KEY_I]],
	"core_interact": ["Взаимодействовать и подобрать", [KEY_E]],
	"core_grab": ["Взять или отпустить предмет", [KEY_G]],
	"core_lift": ["Поднять ящик", [KEY_G | KEY_MASK_SHIFT]],
	"core_kick": ["Пинок", [], "Дважды нажмите кнопку захвата или удерживайте для зарядки"],
	"core_fire": ["Огонь и бросок гранаты", [-MOUSE_BUTTON_LEFT]],
	"core_aim": ["Прицеливание", [-MOUSE_BUTTON_RIGHT]],
	"core_reload": ["Перезарядка · дважды — сброс · удержание — проверка", [KEY_R]],
	"core_fire_mode": ["Режим стрельбы", [KEY_B]],
	"core_grenade": ["Граната", [KEY_T]],
	"core_slot_primary": ["Основное оружие", [KEY_1, KEY_KP_1]],
	"core_slot_secondary": ["Запасное оружие", [KEY_2, KEY_KP_2]],
	"core_weapon_special": ["Убрать оружие / лопата в 2D", [KEY_X]],
	"core_heal": ["Аптечка", [KEY_K]],
	"core_bullet_time": ["Замедление времени", [KEY_V]],
	"core_evade": ["Ответ в последний момент", [KEY_Q]],
	"core_finisher": ["Добивание", [KEY_F]],
	"core_camera_view": ["Ближний / дальний ракурс", [KEY_TAB]],
	"core_map": ["Карта уровня", [KEY_M]],
	"core_pause": ["Пауза и назад", [KEY_ESCAPE]],
	"core_reset": ["Начать заново", [KEY_F8]],
	"core_fullscreen": ["Полный экран", [KEY_F11]],
	"core_hud_edit": ["Настроить HUD", [KEY_H]],
	"core_telemetry": ["Телеметрия", [KEY_F12]],
	"core_debug": ["Зоны и отладка", [KEY_F1]],
	"core_developer": ["Режим разработчика", [KEY_F2]],
	"core_tuner": ["Настройки движения", [KEY_F3]],
	"core_weapon_tuner": ["Настройки оружия", [KEY_F4]],
	"core_camera_tuner": ["Настройки камеры", [KEY_F5]],
	"core_zombie_tuner": ["Настройки противников", [KEY_F6]],
	"core_respawn_enemies": ["Возродить противников", [KEY_F7]],
	"core_zombie_test": ["Телепорт к зомби", [KEY_F9]],
	"core_concept_zombie_test": ["Рэгдолл / стенд зомби в 2D", [KEY_F10]],
	"core_map_pan": ["Перемещать карту", [-MOUSE_BUTTON_LEFT]],
	"core_teleport_point": ["Выбрать точку телепортации", [-MOUSE_BUTTON_LEFT]],
	"core_teleport_pan": ["Перемещать карту телепортации", [-MOUSE_BUTTON_RIGHT]],
	"core_map_zoom_in": ["Приблизить карту", [-MOUSE_BUTTON_WHEEL_UP]],
	"core_map_zoom_out": ["Отдалить карту", [-MOUSE_BUTTON_WHEEL_DOWN]],
}
const MODIFIERS := KEY_MASK_SHIFT | KEY_MASK_ALT | KEY_MASK_CTRL | KEY_MASK_META
var settings_path := "user://controls.cfg"
var bindings := {}

static func access(tree: SceneTree, read_saved := true):
	var instance = tree.root.get_meta("ubershrike_controls", null) if tree.root.has_meta("ubershrike_controls") else null
	if instance == null:
		instance = load("res://scripts/ui/control_bindings.gd").new()
		tree.root.set_meta("ubershrike_controls", instance)
		instance.install_defaults()
		if read_saved: instance.load_saved()
	return instance

func defaults() -> Dictionary:
	var result := {}
	for action in ACTIONS:
		var keys: Array = ACTIONS[action][1]
		result[action] = [keys[0] if keys.size()>0 else 0, keys[1] if keys.size()>1 else 0]
	return result

func install_defaults() -> void:
	_apply(defaults())

func _apply(values: Dictionary) -> void:
	for action in ACTIONS:
		if bindings.has(action) and bindings[action]==values[action]: continue
		if not InputMap.has_action(action): InputMap.add_action(action)
		Input.action_release(action)
		InputMap.action_erase_events(action)
		for code: int in values[action]:
			if code!=0: InputMap.action_add_event(action, make_event(code))
	bindings = values
	changed.emit()

static func make_event(code: int) -> InputEvent:
	if code<0:
		var button := InputEventMouseButton.new()
		button.button_index = -code
		return button
	var key := InputEventKey.new()
	key.physical_keycode = code & ~MODIFIERS
	key.shift_pressed = bool(code & KEY_MASK_SHIFT)
	key.alt_pressed = bool(code & KEY_MASK_ALT)
	key.ctrl_pressed = bool(code & KEY_MASK_CTRL)
	key.meta_pressed = bool(code & KEY_MASK_META)
	return key

static func code_for(event: InputEvent) -> int:
	if event is InputEventMouseButton: return -event.button_index
	if not event is InputEventKey: return 0
	var key: int = event.physical_keycode if event.physical_keycode!=0 else event.keycode
	if key==0: return 0
	return key | (KEY_MASK_SHIFT if event.shift_pressed and key!=KEY_SHIFT else 0) \
		| (KEY_MASK_CTRL if event.ctrl_pressed and key!=KEY_CTRL else 0) \
		| (KEY_MASK_ALT if event.alt_pressed and key!=KEY_ALT else 0) \
		| (KEY_MASK_META if event.meta_pressed and key!=KEY_META else 0)

static func key_name(code: int) -> String:
	match code:
		0: return "—"
		-MOUSE_BUTTON_LEFT: return "ЛКМ"
		-MOUSE_BUTTON_RIGHT: return "ПКМ"
		-MOUSE_BUTTON_MIDDLE: return "Средняя кнопка мыши"
		-MOUSE_BUTTON_WHEEL_UP: return "Колесо ↑"
		-MOUSE_BUTTON_WHEEL_DOWN: return "Колесо ↓"
		-MOUSE_BUTTON_WHEEL_LEFT: return "Колесо ←"
		-MOUSE_BUTTON_WHEEL_RIGHT: return "Колесо →"
		-MOUSE_BUTTON_XBUTTON1: return "Боковая кнопка 1"
		-MOUSE_BUTTON_XBUTTON2: return "Боковая кнопка 2"
	var key := make_event(code) as InputEventKey
	var layout_key := key.physical_keycode
	if DisplayServer.get_name()!="headless":
		var translated := DisplayServer.keyboard_get_keycode_from_physical(layout_key)
		if translated!=0: layout_key = translated
	return OS.get_keycode_string(layout_key | (code & MODIFIERS))

static func caption(action: String) -> String:
	var names := PackedStringArray()
	for event in InputMap.action_get_events(action):
		names.append(key_name(code_for(event)))
	return " / ".join(names) if not names.is_empty() else "—"

func conflict(action: String, code: int) -> String:
	return _conflict_in(bindings,action,code)

func _conflict_in(values: Dictionary, action: String, code: int) -> String:
	if code==0: return ""
	for other in ACTIONS:
		if other==action or not (contexts(action) & contexts(other)): continue
		for assigned: int in values[other]:
			if assigned==0: continue
			if code==assigned: return ACTIONS[other][0]
			var lift_pair: bool = (action=="core_grab" and other=="core_lift") or (action=="core_lift" and other=="core_grab")
			if not lift_pair and code>0 and assigned>0 and (code & ~MODIFIERS)==(assigned & ~MODIFIERS):
				return ACTIONS[other][0]
	return ""

static func contexts(action: String) -> int:
	match action:
		"core_map_pan": return 2
		"core_teleport_pan", "core_teleport_point": return 4
		"core_map_zoom_in", "core_map_zoom_out": return 2|4
		"core_pause", "core_fullscreen", "core_map": return 1|2|4
	return 1

func set_binding(action: String, slot: int, code: int) -> Error:
	if not ACTIONS.has(action) or slot not in [0,1] or not valid_code(code) or not conflict(action,code).is_empty():
		return ERR_INVALID_PARAMETER
	var updated := bindings.duplicate(true)
	updated[action][slot] = code
	if code!=0 and updated[action][1-slot]==code: updated[action][1-slot] = 0
	if action=="core_pause" and updated[action]==[0,0]: return ERR_INVALID_PARAMETER
	return _save(updated)

func reset_all() -> Error:
	return _save(defaults())

func _save(values: Dictionary) -> Error:
	var file := ConfigFile.new()
	for action in ACTIONS: file.set_value("bindings",action,values[action])
	var result := file.save(settings_path)
	if result==OK: _apply(values)
	return result

static func valid_code(code: int) -> bool:
	if code<0: return code>=-MOUSE_BUTTON_XBUTTON2
	var physical := code & ~MODIFIERS
	return code==0 or (physical>0 and physical<KEY_UNKNOWN)

func load_saved() -> Error:
	var file := ConfigFile.new()
	var result := file.load(settings_path)
	if result!=OK: return result
	var values := defaults()
	for action in ACTIONS:
		var pair = file.get_value("bindings",action,values[action])
		if not pair is Array or pair.size()!=2: return ERR_INVALID_DATA
		if not pair[0] is int or not pair[1] is int or not valid_code(pair[0]) or not valid_code(pair[1]): return ERR_INVALID_DATA
		if action=="core_pause" and pair==[0,0]: return ERR_INVALID_DATA
		if pair[0]!=0 and pair[0]==pair[1]: return ERR_INVALID_DATA
		values[action] = pair
	# Preserve older profiles which already used I or a chord with I.
	if not file.has_section_key("bindings","core_inventory") and not _conflict_in(values,"core_inventory",KEY_I).is_empty():
		values.core_inventory = [0,0]
	for action: String in ACTIONS:
		for code: int in values[action]:
			if not _conflict_in(values,action,code).is_empty(): return ERR_INVALID_DATA
	_apply(values)
	return OK

static func has_binding(action: String) -> bool:
	return InputMap.has_action(action) and not InputMap.action_get_events(action).is_empty()
