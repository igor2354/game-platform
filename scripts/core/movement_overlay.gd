class_name CoreMovementOverlay
extends Control

signal export_requested
signal import_requested
signal settings_changed
signal toggle_requested

var settings: Resource
var motion_player: CoreMovementPlayer
var displayed_motion_scale := NAN
var defaults: Resource
var profile_owner: CoreMovementOverlay
var profile_keys: Array[String] = [] # Optional independent view of a shared CFG.
var params: Array = CoreMovementSettings.PARAMS
var groups := ["Бег","Прыжок","Дэш","Лестница","Маршевые лестницы","Терраформинг","Лопата","Паркур","Склоны","Приседание","Спринт","Подкат","Ходьба","Движение задом","Разгон","Здоровье","Толкание","Анимация героя"]
var heading_text := "НАСТРОЙКА ДВИЖЕНИЯ · F3"
var help_text := "Изменения применяются сразу. Проверяйте на площадке."
var current_values_text := "Текущие значения · новые тайминги со следующего действия"
var settings_path := CoreMovementSettings.SAVE_PATH
var panel: PanelContainer
var tabs: TabContainer
var rows: Dictionary = {}
var acceleration_preview: CoreAccelerationPreview
var readout: Label
var status: Label
var saved_values: Dictionary = {}
var flash_left := 0.0
var syncing := false
var save_button: Button
var reset_button: Button
var load_button: Button
var pointer_position := Vector2.ZERO
var fire_mode_selector: OptionButton
var character_filter_toggle: CheckButton
var visual_noir_toggle: CheckButton
var camera_limits_toggle: CheckButton
var damage_reaction_toggle: CheckButton
var zombie_toggles: Dictionary = {}
var feature_toggles: Dictionary = {}
var slide_knockdown_toggle: CheckButton
var air_dash_toggle: CheckButton
var export_button: Button
var import_button: Button
var hosted := false
var native_impact := false
var weapon_tabs: TabBar
var preview: CoreShootingSettings

func selected_model() -> String:
	return weapon_tabs.get_tab_metadata(weapon_tabs.current_tab)

func edit_target(key:String) -> Resource:
	if preview and preview.model_values().has(key): return preview
	return settings

func commit_preview() -> void:
	if preview: settings.models[selected_model()]=preview.model_values()

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	pointer_position = get_viewport().get_mouse_position()
	var ui_theme := Theme.new()
	ui_theme.default_font_size = 16
	ui_theme.set_color("font_color","Label",Color("d3dfe3"))
	ui_theme.set_stylebox("normal","Button",_style(Color("334551"),8))
	ui_theme.set_stylebox("hover","Button",_style(Color("465d6b"),8))
	ui_theme.set_stylebox("pressed","Button",_style(Color("273742"),8))
	theme = ui_theme
	panel = PanelContainer.new()
	panel.add_theme_stylebox_override("panel",_style(Color(.075,.115,.15,.97),14))
	panel.size = Vector2(530,700)
	add_child(panel)
	var content := VBoxContainer.new()
	content.add_theme_constant_override("separation",6)
	panel.add_child(content)
	if native_impact:
		weapon_tabs = TabBar.new()
		weapon_tabs.focus_mode=Control.FOCUS_NONE
		content.add_child(weapon_tabs)
		for entry in preload("res://scripts/campaign/catalog.gd").WEAPONS:
			weapon_tabs.add_tab(entry.name)
			weapon_tabs.set_tab_metadata(weapon_tabs.tab_count-1,entry.id)
		weapon_tabs.tab_changed.connect(func(_i): _sync())
	var heading := HBoxContainer.new()
	content.add_child(heading)
	var title := _label(heading_text,19)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	heading.add_child(title)
	if not hosted: heading.add_child(_button("Закрыть",toggle))
	content.add_child(_label(help_text,15))
	if settings is CoreShootingSettings:
		var mode_row := HBoxContainer.new()
		content.add_child(mode_row)
		var mode_label := _label("Режим огня · B",16)
		mode_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		mode_row.add_child(mode_label)
		fire_mode_selector = OptionButton.new()
		fire_mode_selector.focus_mode = Control.FOCUS_NONE
		fire_mode_selector.add_item("Автоматический")
		fire_mode_selector.add_item("Одиночный")
		fire_mode_selector.item_selected.connect(_change_fire_mode)
		mode_row.add_child(fire_mode_selector)
	if settings is CoreCameraSettings and groups.has("Камера"):
		camera_limits_toggle = CheckButton.new()
		camera_limits_toggle.text = "Учитывать края уровня по горизонтали"
		camera_limits_toggle.focus_mode = Control.FOCUS_NONE
		camera_limits_toggle.toggled.connect(_change_camera_limits)
		content.add_child(camera_limits_toggle)
	tabs = TabContainer.new()
	tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	tabs.custom_minimum_size.y = 240 if hosted else 320
	tabs.set_tab_focus_mode(Control.FOCUS_NONE)
	content.add_child(tabs)
	for group in groups:
		var scroll := ScrollContainer.new()
		scroll.name = group
		scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		scroll.focus_mode = Control.FOCUS_NONE
		tabs.add_child(scroll)
		var box := VBoxContainer.new()
		box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		box.add_theme_constant_override("separation",6)
		scroll.add_child(box)
		var switches: Array = []
		if settings is CoreMovementSettings: switches = CoreMovementSettings.SWITCHES
		elif settings is CoreShootingSettings: switches = CoreShootingSettings.SWITCHES
		elif settings is CoreCameraSettings: switches = CoreCameraSettings.SWITCHES
		elif settings is CoreRagdollSettings: switches = CoreRagdollSettings.SWITCHES
		var recoil_options: GridContainer
		if settings is CoreShootingSettings and group == "Прицел":
			var hint := _label("Луч и перекрестие — два варианта отображения одной стрельбы.\nЛуч виден только вам: он не освещает мир и не выдаёт героя.\nУгол соответствует разбросу; в точном ADS линия покачивается.\nМягкость — оформление внутри сектора, а не дополнительный разброс.",14)
			hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			box.add_child(hint)
		for entry in switches:
			if entry[2] != group: continue
			if not native_impact and entry[0] in ["flesh_enabled","impact_pools"]: continue
			var toggle := CheckButton.new()
			toggle.text = entry[1]
			toggle.tooltip_text = entry[3]
			toggle.focus_mode = Control.FOCUS_NONE
			toggle.toggled.connect(_change_feature_switch.bind(entry[0]))
			if settings is CoreShootingSettings and group == "Отдача" and entry[0] != "recoil_enabled":
				if not recoil_options:
					recoil_options = GridContainer.new()
					recoil_options.columns = 2
					recoil_options.add_theme_constant_override("h_separation",6)
					recoil_options.add_theme_constant_override("v_separation",6)
					box.add_child(recoil_options)
				toggle.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				recoil_options.add_child(toggle)
			else: box.add_child(toggle)
			feature_toggles[entry[0]] = toggle
		if settings is CoreCameraSettings and group == "Визуал":
			visual_noir_toggle = CheckButton.new()
			visual_noir_toggle.text = "Чёрно-белый нуар · красные акценты"
			visual_noir_toggle.focus_mode = Control.FOCUS_NONE
			visual_noir_toggle.toggled.connect(_change_feature_switch.bind("noir_enabled"))
			box.add_child(visual_noir_toggle)
			box.move_child(visual_noir_toggle,0)
			box.move_child(feature_toggles.pixel_enabled,1)
			var pixel_hint := _label("1 px — исходная детализация; больше — крупнее пиксели.\nСтабильный режим — во вкладке «Пиксельный мир».",14)
			pixel_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			box.add_child(pixel_hint)
			box.move_child(pixel_hint,2)
			character_filter_toggle = CheckButton.new()
			character_filter_toggle.text = "Сглаживание спрайта тела"
			character_filter_toggle.focus_mode = Control.FOCUS_NONE
			character_filter_toggle.toggled.connect(_change_character_filter)
			box.add_child(character_filter_toggle)
			var hint := _label("Для тестов: интенсивность 0 и сглаживание выключено.\nБлюр затрагивает тело, руки и оружие героя.\nПрицел, интерфейс и окружение остаются чёткими.",14)
			hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			box.add_child(hint)
		if settings is CoreCameraSettings and group == "Сетка уровня":
			var hint := _label("Меньше клетка — больше деталей. Камера показывает постоянную сетку уровня.\nФон закрепляется в мире при первом включении; при зуме он приближается вместе с уровнем.\nУ произвольного зума ширина клетки на экране округляется.\nФизика, анимации и управление прежние. Все меню, HUD и прицел — полное разрешение.\nИмеет приоритет над двумя экранными режимами.",14)
			hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			box.add_child(hint)
		if settings is CoreCameraSettings and group == "Пиксельный мир":
			var hint := _label("Мир рисуется отдельно и увеличивается целыми пикселями.\n360 / 540 — варианты детализации; больше — мельче пиксели.\nHUD, прицел и все меню остаются в полном разрешении.\nСтарый пиксельный фильтр временно обойдён; нуар работает.\nПерсонаж, руки и оружие пока в общем слое мира.",14)
			hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			box.add_child(hint)
		if settings is CoreCameraSettings and group == "Нуар":
			var hint := _label("Мягкий чёрно-белый мир и яркие красные акценты.\nКрасный выделяется по исходному цвету, а не по типу объекта.\nУзкий диапазон помогает не окрашивать кожу и коричневые детали.\nИнтерфейс и прицел сохраняют цвет. Параметры входят в профиль камеры.",14)
			hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			box.add_child(hint)
		if settings is CoreMovementSettings and group == "Разгон":
			var hint := _label("0 с — прежний линейный отклик; выше — мягче.\nУскорение плавно включается и сходит к нулю у цели.\nТемп: «Бег → Разгон» / «Ходьба → Разгон ходьбы».",14)
			hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			box.add_child(hint)
			acceleration_preview = CoreAccelerationPreview.new()
			acceleration_preview.settings = settings
			acceleration_preview.custom_minimum_size = Vector2(0,170)
			acceleration_preview.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			box.add_child(acceleration_preview)
		if settings is CoreMovementSettings and group == "Здоровье":
			var hint := _label("Максимум HP сохраняется в профиле и JSON.\nУменьшение ограничивает текущие HP, увеличение не лечит.\nТекущие HP и бессмертие действуют до конца запуска.",14)
			hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			box.add_child(hint)
		if settings is CoreMovementSettings and group == "Склоны":
			var hint := _label("Множители от скорости движения: 1× — обычный темп.\nВлияет на ходьбу, бег и спринт; лестница — без изменений.\nПараметры дэша на склонах находятся во вкладке «Дэш».",14)
			hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			box.add_child(hint)
		if settings is CoreMovementSettings and group == "Дэш":
			air_dash_toggle = CheckButton.new()
			air_dash_toggle.text = "Дэш в воздухе"
			air_dash_toggle.tooltip_text = "Выключено: начать дэш можно только с земли. Уже начатый дэш завершится по своему таймеру."
			air_dash_toggle.focus_mode = Control.FOCUS_NONE
			air_dash_toggle.toggled.connect(_change_air_dash)
			box.add_child(air_dash_toggle)
		if settings is CoreMovementSettings and group == "Спринт":
			var hint := _label("Shift — спринт; Alt — дэш.\nЗапас восстанавливается при обычном движении и отдыхе.\nПосле истощения нужен полный запас.",14)
			hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			box.add_child(hint)
		if settings is CoreMovementSettings and group == "Движение задом":
			var hint := _label("Назад относительно курсора: 1× — полный темп.\nСтрельба и склоны дополнительно меняют скорость.\nСпринт разворачивает героя по направлению движения.",14)
			hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			box.add_child(hint)
		if settings is CoreMovementSettings and group == "Подкат":
			var hint := _label("C — новое нажатие во время спринта.\nНачальная скорость — множитель от фактического разгона.\nОдин удар по каждому врагу за подкат.",14)
			hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			box.add_child(hint)
		if settings is CoreMovementSettings and group == "Паркур":
			var hint := _label("Shift + движение — автопаркур от колена до груди.\nПробел — ручной хват; повторное нажатие — подъём.\nC — прервать. Нужны свободный путь и опора.\nАнимации паркура будут добавлены позже.",14)
			hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			box.add_child(hint)
		if settings is CoreMovementSettings and group == "Толкание":
			var hint := _label("G рядом с предметом — взять / отпустить.\nA/D — толкать или тянуть; остановка сохраняет захват.\nДля стрельбы и прыжка сначала отпустите предмет.",14)
			hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			box.add_child(hint)
		if settings is CoreMovementSettings and group == "Анимация героя":
			var hint := _label("Дыхание — слой поверх стойки: только на месте, стоя и в приседе.\nГрудь раскрывается, плечи и оружие поднимаются; голова почти неподвижна.\nБег и спринт дают одышку; в прицеле дыхание задерживается.\nНа месте таз переходит с ноги на ногу, корпус слегка покачивается; в прицеле — 40 %.\nС оружием голова с задержкой смотрит вверх-вниз за прицелом.\nДействует на 3D-герое; в 2D-Полигоне значения только сохраняются.",14)
			hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			box.add_child(hint)
		if settings is CoreZombieSettings:
			for entry in CoreZombieSettings.SWITCHES:
				if entry[2] != group: continue
				var switch := CheckButton.new()
				switch.text = entry[1]
				switch.tooltip_text = entry[3]
				switch.focus_mode = Control.FOCUS_NONE
				switch.toggled.connect(_change_feature_switch.bind(entry[0]))
				box.add_child(switch)
				zombie_toggles[entry[0]] = switch
				if entry[0] == "damage_reaction_enabled": damage_reaction_toggle = switch
		if settings is CoreZombieSettings and group == "Ползание":
			var hint := _label("При потере ноги: угол — склон, высота — ступень.",14)
			hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			box.add_child(hint)
		if settings is CoreZombieSettings and group == "Освещение":
			var hint := _label("Войдите в комнату и выстрелите в настенную лампу.\nF1 показывает реальный конус с учётом света.\nСлух, память и ближний контакт не отключаются.\nF7 — враги; F8 или кнопка ниже — ремонт лампы.",14)
			hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			box.add_child(hint)
		if settings is CoreZombieSettings and group == "Попадания":
			var hint := _label("Множитель — к погоне и ползанию до обнаружения.\nУвидев игрока, использует обычную скорость.\nЗрение и слух работают независимо от переключателя.",14)
			hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			box.add_child(hint)
		if settings is CoreZombieSettings and group == "Ошеломление":
			var hint := _label("Дэш сквозь тело прерывает атаку, движение и разворот.\nПовторное наложение обновляет время без сложения.\nУрон проходит; после эффекта зомби снова ищет игрока.",14)
			hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			box.add_child(hint)
		if settings is CoreShootingSettings and group == "Разброс в движении":
			var hint := _label("Вперёд/назад — относительно взгляда, по реальному движению.\nВ прицеле: 0× — точность. Плавность 0 — мгновенно.",14)
			hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			box.add_child(hint)
		if settings is CoreShootingSettings and group == "Отдача":
			var hint := _label("Единый курсор-прицел: мышь компенсирует сам подброс.\nАвтовозврат убирает только некомпенсированный остаток.",14)
			hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			box.add_child(hint)
		for param in params:
			if param[6] != group: continue
			if group=="Импакт":
				if not native_impact and (param[0].begins_with("flesh_") or param[0]=="drop_pool_scale"): continue
				if native_impact and param[0]=="flesh_count":
					_add_section(box,"Плоть и потроха","Куски останавливаются на опоре. Скольжение задаёт максимальное смещение в момент контакта.")
				if native_impact and param[0]=="enemy_impact_count":
					_add_section(box,"Брызги крови","Время рассеивания меняет вытягивание капель в полёте. Следы остаются до выхода с карты.")
			if settings is CoreShootingSettings and group == "Отдача":
				match param[0]:
					"aim_mouse_sensitivity": _add_section(box,"Курсор и автокомпенсация","Чувствительность мыши доступна в настройках управления.\n0× компенсации — только вручную.")
					"recoil_angle": _add_section(box,"Стрельба от бедра","Подброс — толчок; увод накапливается в очереди.")
					"ads_recoil_angle": _add_section(box,"Стрельба в прицеле","Возврат: больше /с — быстрее; 0°/с — удерживать увод.")
					"recoil_back": _add_section(box,"Откат оружия и камера","Откат — назад вдоль ствола. Боковой увод: − влево, + вправо по экрану.")
			if settings is CoreRagdollSettings and group == "Бочки":
				match param[0]:
					"barrel_health": _add_section(box,"Корпус и детонация","Красная — взрывная; коричневая — топливная; серая — пустая; синяя — негорючая.")
					"fuel_projectile_detonation_hits": _add_section(box,"Топливо: взрыв от пуль","Считаются попадания с положительным уроном. Порог утечки независим; запал — общий. Изменение порога действует со следующего попадания.")
					"barrel_leak_hits": _add_section(box,"Топливо и огонь","Пули пробивают бак. Выстрел в лужу поджигает связанный след.")
					"barrel_tip_duration": _add_section(box,"G · укладка и перекатывание","Повторное G отпускает бочку; физика остаётся активной.")
					"barrel_impact_min_speed": _add_section(box,"Столкновения","Медленный контакт безопасен. Скорость определяет урон и сбивание.")
			if param[0] == "aim_mouse_sensitivity": continue
			if settings is CoreRagdollSettings and group == "Гранаты":
				match param[0]:
					"grenade_starting_count": _add_section(box,"Подготовка и бросок · T","T достаёт гранату и запускает запал. ЛКМ — бросок при отпускании; удержание усиливает бросок.
Первая точка столкновения отмечена на дуге. Новые тайминги — со следующей гранаты.")
					"grenade_gravity": _add_section(box,"Полёт и отскоки","Дуга использует ту же гравитацию и размер, что физическое тело. 0 упругости — слабый отскок, 1 — упругий.")
					"grenade_blast_radius": _add_section(box,"Взрыв гранаты","Собственные радиус, урон и импульс. Укрытия, отрыв конечностей и рэгдолл — общие настройки взрывов.")
					"grenade_impact_min_speed": _add_section(box,"Прямое попадание","Быстрая граната наносит урон до детонации. Повторные касания одной цели ограничены таймером.")
			if settings is CoreRagdollSettings and group == "Ударная волна":
				match param[0]:
					"explosion_shockwave_radius": _add_section(box,"Внешняя несмертельная область","За основным радиусом сохраняет минимум 1 HP. Стены и целые предметы закрывают волну.
У гранаты собственный внешний радиус во вкладке «Гранаты».")
					"explosion_ragdoll_min_distance": _add_section(box,"Физический рэгдолл","В основном радиусе игрок падает независимо от минимальной дистанции. Для врагов и внешней волны действует порог ниже. Выживший встаёт после таймера, когда есть земля и свободное место.")
					"explosion_sever_chance": _add_section(box,"Отрыв конечностей","Вероятность проверяется для каждой руки и ноги и уменьшается с расстоянием.")
			if settings is CoreRagdollSettings and group == "Подвесные грузы":
				match param[0]:
					"hanging_scale": _add_section(box,"Подвес и содержимое","Трос или крепление рвутся от пули. Попадание в груз только раскачивает его.\nРазмер и длина применяются при восстановлении; масса и урон — сразу.")
					"hanging_damage_scale": _add_section(box,"Энергия удара","Урон растёт с массой, квадратом скорости, габаритами и опасностью содержимого.")
					"hanging_min_speed": _add_section(box,"Контакт и сбивание","Покоящийся груз не наносит урон. Один удар учитывается один раз на цель.")
					"hanging_net_tear_speed": _add_section(box,"Разрыв и рассыпание","Порог удара = скорость разрыва × √прочности. Прочность также влияет на растяжение оставшихся нитей.\nОбломки и физическая сетка сохраняются до восстановления подвесов.")
					"hanging_spill_scatter": _add_section(box,"Отскоки содержимого","Чем выше разлёт, тем больше энергии сохраняют отскоки. При 0 предметы продолжают осыпаться и сталкиваться, но почти не подпрыгивают. Камень, дерево и металл ведут себя по-разному.")
			if settings is CoreMovementSettings and param[0] == "dash_uphill_multiplier":
				_add_section(box,"Наклонные поверхности","Множители от скорости дэша; 1× — обычный темп.\nСобственные углы; на ровном полу и в воздухе — базовая скорость.")
			if settings is CoreMovementSettings and param[0] == "slide_knockdown_chance":
				_add_section(box,"Сбивание врагов","Отключение сбивания сохраняет урон подката.")
				slide_knockdown_toggle = CheckButton.new()
				slide_knockdown_toggle.text = "Сбивать врага с ног"
				slide_knockdown_toggle.tooltip_text = "Отключение сохраняет урон. Враг, которого не сбило, останавливает подкат. Уже начавшееся падение завершится по своему таймеру."
				slide_knockdown_toggle.focus_mode = Control.FOCUS_NONE
				slide_knockdown_toggle.toggled.connect(_change_slide_knockdown)
				box.add_child(slide_knockdown_toggle)
			_add_row(box,param)
			if settings is CoreCameraSettings and param[0] == "pixel_size": box.move_child(box.get_child(-1),2)
			if settings is CoreCameraSettings and param[0] == "world_pixel_size": box.move_child(box.get_child(-1),1)
	readout = _label("",16)
	readout.add_theme_color_override("font_color",Color("91c6de"))
	content.add_child(readout)
	tabs.tab_changed.connect(func(_index: int): _update_readout())
	content.add_child(_label("Числа — точный ввод. Enter — закончить ввод.",14))
	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation",6)
	content.add_child(buttons)
	save_button = _button("Сохранить",save_profile)
	load_button = _button("Загрузить",load_profile)
	reset_button = _button("Сброс",reset_profile)
	for button in [save_button,load_button,reset_button,_button("Копировать",copy_profile)]:
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		buttons.add_child(button)
	var file_buttons := HBoxContainer.new()
	file_buttons.add_theme_constant_override("separation",6)
	content.add_child(file_buttons)
	file_buttons.visible = not hosted
	export_button = _button("Экспорт в файл",func(): export_requested.emit())
	import_button = _button("Импорт из файла",func(): import_requested.emit())
	for button in [export_button,import_button]:
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.tooltip_text = "Все настройки: движение, стрельба, камера, зомби и физика манекена"
		file_buttons.add_child(button)
	status = _label("",14)
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	status.custom_minimum_size.y = 38
	content.add_child(status)
	saved_values = settings.as_dictionary()
	resized.connect(_layout_panel)
	_layout_panel()
	_sync()

func _style(color: Color,margin: int) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.border_color = Color("526977")
	style.set_border_width_all(1)
	style.set_corner_radius_all(5)
	style.set_content_margin_all(margin)
	return style

func _label(text: String,font_size: int) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size",font_size)
	return label

func _button(text: String,callback: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.focus_mode = Control.FOCUS_NONE
	button.pressed.connect(callback)
	return button

func _add_section(parent: VBoxContainer,title: String,hint: String) -> void:
	parent.add_child(HSeparator.new())
	parent.add_child(_label(title,17))
	var label := _label(hint,14)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	parent.add_child(label)

func _add_row(parent: VBoxContainer,param: Array) -> void:
	var key: String = param[0]
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation",2)
	parent.add_child(box)
	var heading := HBoxContainer.new()
	box.add_child(heading)
	var label := _label(param[1],15)
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	heading.add_child(label)
	var number := SpinBox.new()
	number.min_value = param[2]
	number.max_value = param[3]
	number.step = param[4]
	# Migrated lower bounds need not lie on the parameter step grid.
	# Range otherwise offsets every displayed value by that lower bound.
	var fractional_bound := not is_equal_approx(snappedf(float(param[2]),float(param[4])),float(param[2]))
	if fractional_bound:
		number.step = .0000001
		number.custom_arrow_step = param[4]
	number.suffix = CoreWorldUnits.source_suffix(param[5])
	number.custom_minimum_size.x = 145
	number.value_changed.connect(_change_value.bind(key))
	number.get_line_edit().text_submitted.connect(_finish_editing)
	heading.add_child(number)
	var metric: Label
	var kind := CoreWorldUnits.metric_kind(param[5])
	if not kind.is_empty():
		metric = _label("",14)
		metric.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		metric.add_theme_color_override("font_color",Color("a9d9c8"))
		box.add_child(metric)
		number.tooltip_text = "Ввод — в прежних единицах мира. Подпись ниже: метры; скорости также в км/ч. Рабочая калибровка по базовому масштабу."
	var slider := HSlider.new()
	slider.min_value = param[2]
	slider.max_value = param[3]
	slider.step = 0 if fractional_bound else param[4]
	if settings is CoreMovementSettings and key in ["run_speed","slow_walk_speed","sprint_speed","climb_speed","stairs_speed","dash_speed","ladder_snap_speed"]:
		slider.exp_edit = true
	slider.focus_mode = Control.FOCUS_NONE
	slider.custom_minimum_size.y = 18
	slider.value_changed.connect(_change_value.bind(key))
	box.add_child(slider)
	rows[key] = {"slider":slider,"number":number,"metric":metric,"metric_kind":kind}

func _layout_panel() -> void:
	if not panel: return
	if hosted: return
	panel.position = Vector2(maxf(12,size.x-552),148)
	panel.size = Vector2(530,maxf(500,minf(700,size.y-168)))
	if readout and settings is CoreCameraSettings: _update_readout()

func toggle() -> void:
	_finish_editing("")
	if hosted:
		toggle_requested.emit()
		return
	visible = not visible
	if visible: _sync()

func blocks_gameplay_input() -> bool:
	return visible and get_viewport().gui_get_focus_owner() is LineEdit

func blocks_mouse_input() -> bool:
	return visible and (blocks_gameplay_input() or panel.get_global_rect().has_point(pointer_position))

func _finish_editing(_text: String) -> void:
	var focus := get_viewport().gui_get_focus_owner()
	if focus is LineEdit:
		for row in rows.values():
			if row.number.get_line_edit() == focus:
				row.number.apply()
				focus.release_focus()
				return

func _input(event: InputEvent) -> void:
	if event is InputEventMouseMotion or event is InputEventMouseButton:
		pointer_position = event.position
	if blocks_gameplay_input() and event.is_action_pressed("core_pause"):
		_finish_editing("")
		get_viewport().set_input_as_handled()

func _change_value(value: float,key: String) -> void:
	if syncing: return
	edit_target(key).set_parameter(key,value)
	commit_preview()
	_sync()
	settings_changed.emit()
	flash_left = 0

func _change_fire_mode(index: int) -> void:
	edit_target("fire_mode").set_fire_mode(index)
	commit_preview()
	_sync()
	flash_left = 0

func _change_character_filter(enabled: bool) -> void:
	if syncing: return
	settings.character_linear_filter = enabled
	_sync()
	flash_left = 0

func _change_camera_limits(enabled: bool) -> void:
	if syncing: return
	settings.limit_to_level = enabled
	_sync()
	flash_left = 0

func _change_damage_reaction(enabled: bool) -> void:
	_change_feature_switch(enabled,"damage_reaction_enabled")

func _change_feature_switch(enabled: bool,key: String) -> void:
	if syncing: return
	edit_target(key).set(key,enabled)
	commit_preview()
	_sync()
	settings_changed.emit()
	flash_left = 0

func _change_air_dash(enabled: bool) -> void:
	if syncing: return
	settings.air_dash_enabled = enabled
	_sync()
	settings_changed.emit()
	flash_left = 0

func _change_slide_knockdown(enabled: bool) -> void:
	if syncing: return
	settings.slide_knockdown_enabled = enabled
	_sync()
	settings_changed.emit()
	flash_left = 0

func _sync() -> void:
	syncing = true
	var live := settings
	preview=null
	if weapon_tabs:
		var id := selected_model()
		if id!=settings.current_model:
			preview=CoreShootingSettings.new()
			preview.apply_values(settings.as_dictionary())
			preview.apply_values(settings.models[id])
			settings=preview
		for key in rows:
			if key.begins_with("reload_normal_") or key.begins_with("reload_drop_"):
				rows[key].slider.get_parent().visible=key.ends_with("_"+id)
	if fire_mode_selector: fire_mode_selector.select(settings.fire_mode)
	if camera_limits_toggle: camera_limits_toggle.set_pressed_no_signal(settings.limit_to_level)
	if character_filter_toggle: character_filter_toggle.set_pressed_no_signal(settings.character_linear_filter)
	if visual_noir_toggle: visual_noir_toggle.set_pressed_no_signal(settings.noir_enabled)
	for key in zombie_toggles: zombie_toggles[key].set_pressed_no_signal(settings.get(key))
	for key in feature_toggles: feature_toggles[key].set_pressed_no_signal(settings.get(key))
	if slide_knockdown_toggle: slide_knockdown_toggle.set_pressed_no_signal(settings.slide_knockdown_enabled)
	if air_dash_toggle: air_dash_toggle.set_pressed_no_signal(settings.air_dash_enabled)
	for key in rows:
		rows[key].slider.set_value_no_signal(settings.get(key))
		rows[key].number.set_value_no_signal(settings.get(key))
		if rows[key].metric: rows[key].metric.text = CoreWorldUnits.format(float(settings.get(key)),rows[key].metric_kind)
	syncing = false
	_update_readout()
	settings=live
	_update_status()

func _update_readout() -> void:
	_update_readout_values()
	if not settings is CoreCameraSettings:
		readout.text = readout.text.replace("px/с²","ед./с²").replace("px/с","ед./с").replace(" px"," ед.")
	if is_instance_valid(motion_player):
		displayed_motion_scale = motion_player.motion_scale()
		for key in CoreMovementSettings.SCALED_MOTION_KEYS+CoreMovementSettings.LOCAL_GEOMETRY_KEYS+CoreMovementSettings.MANUAL_PARKOUR_KEYS:
			if not rows.has(key) or not rows[key].metric: continue
			var baseline := CoreWorldUnits.format(float(settings.get(key)),rows[key].metric_kind)
			rows[key].metric.text = baseline if is_equal_approx(displayed_motion_scale,1.0) else "База 1×: %s\nПри %.2f×: %s" % [baseline,displayed_motion_scale,CoreWorldUnits.format(float(settings.get(key))*displayed_motion_scale,rows[key].metric_kind)]
		if not is_equal_approx(displayed_motion_scale,1.0):
			readout.text = "Расчёт при размере %.2f×\n" % displayed_motion_scale+readout.text

func _update_readout_values() -> void:
	if acceleration_preview:
		acceleration_preview.player = motion_player
		acceleration_preview.queue_redraw()
	if settings is CoreRagdollSettings:
		if tabs.get_tab_title(tabs.current_tab) == "Гранаты":
			readout.text = "T — достать · ЛКМ — зарядить и отпустить\nЗапал %.2f с начинается в руке · бросок %.0f–%.0f px/с\nВзрыв %.0f px · внешняя волна %.0f px · F8 — пополнить" % [settings.grenade_fuse,settings.grenade_min_speed,settings.grenade_max_speed,settings.grenade_blast_radius,settings.grenade_shockwave_radius]
			return
		if tabs.get_tab_title(tabs.current_tab) == "Ударная волна":
			readout.text = "Внешняя волна до %.0f px · до %.0f HP, оставляет 1 HP\nРэгдолл от %.0f px · минимум %.2f с\nУкрытия защищают; бессмертие сохраняет физическое отбрасывание." % [settings.explosion_shockwave_radius,settings.explosion_shockwave_damage,settings.explosion_ragdoll_min_distance,settings.explosion_ragdoll_duration]
			return
		if tabs.get_tab_title(tabs.current_tab) == "Подвесные грузы":
			readout.text = "Урон: масса × скорость² × габариты × содержимое\nТрос %.0f HP · крепление %.0f HP · сбивание от %.0f px/с\nВосстановление — здесь или F8. F1 — зоны попаданий." % [settings.hanging_rope_health,settings.hanging_mount_health,settings.hanging_knockdown_speed]
			return
		if tabs.get_tab_title(tabs.current_tab) == "Взрывы":
			readout.text = "Радиус %.0f px · у центра %.0f HP\nОслабление %.2f× · импульс %.0f Н·с\nСтены %s · ошеломление до %.2f с\nПрофиль общий для бочек, гранат и взрывчатки." % [settings.explosion_radius,settings.explosion_damage,settings.explosion_falloff,settings.explosion_impulse,"защищают" if settings.explosion_occlusion_enabled else "не защищают",settings.explosion_stun_duration]
			return
		if tabs.get_tab_title(tabs.current_tab) == "Бочки":
			readout.text = "Красная — взрывная · коричневая — топливная\nТечь после %.0f попаданий · огонь %.0f px/с\nG — уложить / катить / отпустить · урон от %.0f px/с\nСбивание от %.0f px/с · F8 восстанавливает бочки." % [settings.barrel_leak_hits,settings.fuel_spread_speed,settings.barrel_impact_min_speed,settings.barrel_knockdown_speed]
			return
		if "3D" in heading_text:
			readout.text = "Игровой персонаж · %.0f%% · жёсткость %.0f · затухание %.1f /с\nЗомби · %.0f%% · жёсткость %.0f · затухание %.1f /с\nПри нулевом напряжении сопротивление отключено." % [settings.player_tension*100,settings.player_stiffness,settings.player_damping,settings.muscle_tension*100,settings.muscle_stiffness,settings.muscle_damping]
			return
		readout.text = "Напряжение: %.0f%% · жёсткость: %.0f\nЗатухание: %.1f /с\nПолзунки и числа действуют сразу; F8 восстанавливает весь полигон." % [settings.muscle_tension*100,settings.muscle_stiffness,settings.muscle_damping]
		return
	if settings is CoreZombieSettings:
		match tabs.get_tab_title(tabs.current_tab):
			"Классы": readout.text = "Здоровье и включение классов применятся при появлении врага или сбросе через F7.\nСкорость меняется сразу и влияет на патруль и погоню.\nПолзание регулируется отдельно."
			"Зрение": readout.text = "Сектор: %.0f° · Обнаружение: %.0f px\nСмещение X: %.0f px · X+ вперёд, X− назад\nF1 — сектор и слух; со спины может услышать." % [settings.vision_angle,settings.detection_range,settings.vision_offset_x]
			"Освещение": readout.text = "Без света: дальность %.0f px · угол %.1f°\nЛампа %.0f HP · радиус %.0f px · яркость %.2f×\nФоновый свет плавно возвращает обычное зрение.\nВыстрел по лампе остаётся слышен." % [settings.detection_range*settings.dark_vision_range,settings.vision_angle*settings.dark_vision_angle,settings.lamp_health,settings.lamp_radius,settings.lamp_intensity]
			"Слух": readout.text = "Шаги: %.0f px · выстрел: %.0f px\nДэш: %.0f px · через преграду: %.0f%%\nШум запоминается на %.1f с; 0 px — глухой." % [settings.hearing_range*settings.movement_noise_multiplier,settings.hearing_range*settings.shot_noise_multiplier,settings.hearing_range*settings.movement_noise_multiplier*2,settings.noise_occlusion_multiplier*100,settings.noise_memory_time]
			"Движение": readout.text = "Патруль: ±%.0f px · скорость %.0f px/с\nПогоня: %.0f px/с\nПотеря любой ноги: падение и ползание %.0f px/с\nЛёжа реагирует на игрока, шум и попадания." % [settings.patrol_radius,settings.patrol_speed,settings.chase_speed,settings.crawl_speed]
			"Попадания": readout.text = "Реакция на урон: %s · память %.1f с\nК источнику: %.1f px/с · лёжа %.1f px/с\nСкорость и сокращение памяти — сразу.\nБольше памяти — со следующего попадания." % ["включена" if settings.damage_reaction_enabled else "выключена",settings.damage_memory_time,settings.chase_speed*settings.damage_chase_multiplier,settings.crawl_speed*settings.damage_chase_multiplier]
			"Ошеломление": readout.text = "Дэш сквозь зомби: %.1f с без действий\nОдин эффект на врага за дэш; повторный дэш обновляет время.\nНачатый эффект сохраняет свою длительность.\nТумблер снимает эффект сразу; пауза останавливает таймер." % settings.dash_stun_duration
			"Ползание":
				var speeds := PackedStringArray()
				for angle in [20.0,35.0]:
					speeds.append("%.0f°: вверх %.1f · вниз %.1f px/с" % [angle,settings.crawl_speed*settings.crawl_slope_multiplier(angle,true),settings.crawl_speed*settings.crawl_slope_multiplier(angle,false)] if angle <= settings.crawl_max_angle else "%.0f°: склон недоступен" % angle)
				readout.text = "По поверхности: " + "\n".join(speeds) + "\nСтупень ≤ %.0f px · ровный пол %.0f px/с" % [settings.crawl_step_height,settings.crawl_speed]
			"Бой": readout.text = "Удар: %.0f HP · одной рукой: %.2f HP\nЦикл атаки: %.2f с · дальность %.0f px\nПрочность конечностей — F4 → «Урон»." % [settings.attack_damage,settings.attack_damage*.65,settings.attack_windup+settings.attack_recovery,settings.attack_range]
			"Сбрасывание": readout.text = "Сброс через %.2f с на лежащем зомби\nТолчок: %.0f в сторону · %.0f вверх px/с\nУрон: %.0f HP · одной рукой: %.1f HP\nБез рук сброса нет. Прыжок/дэш — уклонение." % [settings.shove_delay,settings.shove_speed,settings.shove_lift,settings.shove_damage,settings.shove_damage*.65]
		for entry in CoreZombieSettings.SWITCHES:
			if entry[2] == tabs.get_tab_title(tabs.current_tab) and not settings.get(entry[0]):
				readout.text = "Механика выключена\n"+readout.text
		return
	if settings is CoreCameraSettings:
		if rows.has("fog_front_range"):
			readout.text = "Обзор от глаз персонажа; разброс оружия независим.\nПамять: %.0f ед. на участок; известное окружение остаётся чётким.\nСохранение в профиль камеры. Загрузка/сброс здесь меняют только туман." % settings.fog_cell_size
			return
		if tabs.get_tab_title(tabs.current_tab) == "Нуар":
			readout.text = "Нуар: %s · сила %.0f%%\nТени: %.3f · предел бликов: %.2f\nКрасный: ±%.0f° · насыщенность от %.0f%%\nСохранение — в профиле камеры и общем JSON." % ["включён" if settings.noir_enabled else "выключен",settings.noir_strength*100,settings.noir_shadow_lift,settings.noir_highlight_cap,settings.noir_red_width,settings.noir_red_saturation*100]
			return
		if tabs.get_tab_title(tabs.current_tab) == "Сетка уровня":
			readout.text = "Сетка уровня: %s · %.2f ед./пиксель\nПлотность не зависит от камеры; меньше — детальнее.\nИнтерфейс и все меню — полное разрешение." % ["вкл." if settings.world_pixel_enabled else "выкл.",settings.world_pixel_size]
			return
		if tabs.get_tab_title(tabs.current_tab) == "Пиксельный мир":
			readout.text = "Стабильный мир: %s · цель %.0f px высоты.\nИнтерфейс, прицел и все меню — полное разрешение." % ["вкл." if settings.stable_pixel_enabled else "выкл.",settings.stable_pixel_height]
			return
		if tabs.get_tab_title(tabs.current_tab) == "Визуал":
			readout.text = "Пиксели: %s · размер %.0f px · Нуар: %s\nБлюр героя: %.0f%% · радиус до %.0f px\nИнтерфейс, прицел и все меню — полное разрешение." % ["вкл." if settings.pixel_enabled else "выкл.",settings.pixel_size,"вкл." if settings.noir_enabled else "выкл.",settings.character_blur_strength*100,settings.character_blur_length]
			return
		if "3D" in heading_text:
			readout.text = "Приближение %.2f×\nПлавная смена стороны за %.2f с · минимум 0,30 с\nСкорость слежения 0 — без задержки за героем." % [settings.zoom,maxf(.30,settings.look_turn_duration)]
			return
		readout.text = "Приближение камеры: %.2f× · Видимая ширина %s\nX+: камера правее героя · Y+: ниже\nДопуск от вертикали вверх/вниз: ±%.0f°\nСмена стороны: %.2f с · 0 — мгновенно\nСкорость слежения 0 — без задержки за героем." % [settings.zoom,CoreWorldUnits.distance(get_viewport_rect().size.x/settings.zoom),settings.vertical_aim_deadzone,settings.look_turn_duration]
		return
	if settings is CoreShootingSettings:
		readout.text = "От бедра: %.1f–%.1f° · Темп: %.0f/мин\nСкорость очереди: %.0f%% · В прицеле: %.0f%%" % [settings.hip_spread,settings.hip_max_spread,settings.rounds_per_minute,settings.hip_move_multiplier*100,settings.ads_move_multiplier*100]
		if tabs.get_tab_title(tabs.current_tab) == "Отдача":
			readout.text = "%s · от бедра: %.3f° + %.3f°\nВ прицеле: %.3f° + %.3f° · %s\nАвтокомпенсация: %s · после мыши %.3f с\nМышь погашает остаток: повторного возврата вниз нет." % ["Включено" if settings.recoil_enabled else "Выключено",settings.recoil_angle,settings.hip_recoil_climb,settings.ads_recoil_angle,settings.ads_recoil_climb,"без углового предела" if settings.recoil_continuous_enabled else "предел %.3f° / %.3f°" % [settings.hip_recoil_max_angle,settings.ads_recoil_max_angle],"вкл." if settings.recoil_auto_enabled else "выкл.",settings.recoil_auto_input_grace]
			return
		if tabs.get_tab_title(tabs.current_tab) == "Разброс в движении":
			readout.text = "%s · вперёд +%.1f° · назад +%.1f°\nШтраф: %.0f–%.0f px/с · в прицеле %.2f×\nБазовый разброс, очередь и движение складываются." % ["Включено" if settings.movement_spread_enabled else "Выключено",settings.movement_spread_forward,settings.movement_spread_backward,settings.movement_spread_start_speed,settings.movement_spread_full_speed,settings.movement_spread_ads_multiplier]
			return
		if tabs.get_tab_title(tabs.current_tab) == "Звук":
			readout.text = "Смена тона с %.0f%% магазина → %.2f×\nАкцент последней пули: %.2f×\nПорог 0 выключает смену тона; акцент 0 — последний щелчок.\nОстаток определяется по магазину, независимо от запаса." % [settings.low_ammo_threshold*100,settings.low_ammo_pitch,settings.last_shot_accent]
			return
		if tabs.get_tab_title(tabs.current_tab) == "Магазин":
			readout.text = "R — перезарядка · магазин %d · запас при старте %d\nПерезарядка: %.2f с · скорость %.0f%%\nЗапас: после F8 или «Пополнить боеприпасы».\nВремя начатой перезарядки сохраняется." % [settings.magazine_capacity,settings.starting_reserve,settings.reload_duration,settings.reload_move_multiplier*100]
			return
		if tabs.get_tab_title(tabs.current_tab) == "Урон":
			readout.text = "Урон: голова %.1f · корпус %.1f HP\nРуки %.1f · ноги %.1f HP в здоровье\nОтрыв: рука %.0f · нога %.0f базового урона\nПрочность снимается без множителя зоны." % [settings.damage*settings.head_damage_multiplier,settings.damage*settings.torso_damage_multiplier,settings.damage*settings.arm_damage_multiplier,settings.damage*settings.leg_damage_multiplier,settings.arm_durability,settings.leg_durability]
			return
		return
	if settings is CoreMovementSettings and tabs.get_tab_title(tabs.current_tab) == "Анимация героя":
		var exertion: float = settings.breathing_exertion
		readout.text = "Дыхание в стойке: %s\nПокой %.0f вдохов/мин · после спринта до %.0f/мин\nГлубина после спринта до %.0f%% · успокоение %.1f с\nГрудь %.1f° · плечи %.1f мм · в прицеле %.0f%%" % ["включено" if settings.idle_breathing_enabled else "выключено",settings.breathing_rate,minf(CoreMovementSettings.BREATHING_MAX_RATE,settings.breathing_rate*(1.0+exertion)),(1.0+CoreMovementSettings.BREATHING_DEPTH_GAIN*exertion)*100,settings.breathing_recovery_time,settings.breathing_chest_angle,settings.breathing_shoulder_lift,settings.breathing_ads_share*100]
		readout.text += "\nПеренос веса: %s · %.2f см · раз в %.1f с за %.1f с\nПокачивание: %s · %.2f° · темп %.2f×\nВзгляд за прицелом: %s · до %.0f° · задержка %.2f с" % ["вкл." if settings.idle_weight_shift_enabled else "выкл.",settings.weight_shift_amount,settings.weight_shift_interval,settings.weight_shift_time,"вкл." if settings.idle_sway_enabled else "выкл.",settings.idle_sway_angle,settings.idle_sway_speed,"вкл." if settings.head_look_enabled else "выкл.",settings.head_look_max_angle,settings.head_look_lag]
		return
	var size_factor: float = motion_player.motion_scale() if is_instance_valid(motion_player) else 1.0
	var height: float = settings.jump_speed*settings.jump_speed/(2*settings.gravity)*size_factor
	if tabs.get_tab_title(tabs.current_tab) == "Паркур" and is_instance_valid(motion_player):
		readout.text = "Ручной захват: %s\nАвтопаркур: от %s до %s\nШирина насквозь: %s · время %.2f с\nРучной подъём %.2f с · перелезание %.2f с" % [CoreWorldUnits.distance(settings.parkour_ledge_height*size_factor),CoreWorldUnits.distance(motion_player.HEIGHT*motion_player.body_scale*settings.sprint_auto_min_height_ratio),CoreWorldUnits.distance(motion_player.HEIGHT*motion_player.body_scale*settings.sprint_auto_max_height_ratio),CoreWorldUnits.distance(settings.sprint_auto_max_width*size_factor),settings.sprint_auto_vault_time,settings.parkour_mantle_time/size_factor,settings.parkour_vault_time/size_factor]
		return
	if tabs.get_tab_title(tabs.current_tab) == "Толкание":
		readout.text = "Скорость до %.0f px/с · усилие до %.0f Н\nG — взять / отпустить · A/D — толкать / тянуть\nВес и трение влияют на фактическую скорость.\nДва цикла по восемь кадров; обе руки на предмете." % [settings.push_speed*size_factor,settings.push_force]
		return
	var distance: float = settings.dash_speed*settings.dash_duration*size_factor
	var braking: float = settings.run_speed*settings.run_speed/(2*settings.braking)*size_factor
	readout.text = "Высота прыжка %s\nДэш %s\nРазгон ≈ %.2f с · Тормозной путь %s" % [CoreWorldUnits.distance(height),CoreWorldUnits.distance(distance),settings.acceleration_time(settings.run_speed,settings.acceleration),CoreWorldUnits.distance(braking)]
	if tabs.get_tab_title(tabs.current_tab) == "Дэш":
		readout.text = "Дэш в воздухе: %s · Дэш ≈ %.0f px\n%s\n20°: вверх ≈ %.0f · вниз ≈ %.0f px/с\n35°: вверх ≈ %.0f · вниз ≈ %.0f px/с\nДлительность общая: %.2f с; начатый дэш сохраняет её." % ["включён" if settings.air_dash_enabled else "выключен",distance,"Один дэш до приземления, с учётом восстановления." if settings.air_dash_enabled else "Начать дэш можно только с земли.",settings.dash_speed*size_factor*settings.dash_slope_multiplier(20,true),settings.dash_speed*size_factor*settings.dash_slope_multiplier(20,false),settings.dash_speed*size_factor*settings.dash_slope_multiplier(35,true),settings.dash_speed*size_factor*settings.dash_slope_multiplier(35,false),settings.dash_duration]
	if tabs.get_tab_title(tabs.current_tab) in ["Бег","Спринт"]:
		readout.text = "Бег: %s\nСпринт: %s\nПрыжок X: бег %s · спринт %s\nВысота: %s" % [CoreWorldUnits.speed(settings.run_speed*size_factor),CoreWorldUnits.speed(settings.sprint_speed*size_factor),CoreWorldUnits.distance(settings.jump_range(false)*size_factor),CoreWorldUnits.distance(settings.jump_range(true)*size_factor),CoreWorldUnits.distance(height)]
		if tabs.get_tab_title(tabs.current_tab) == "Спринт":
			readout.text += "\nЗапас %.1f с · восстановление %.1f с" % [settings.sprint_duration,settings.sprint_recovery_time]
	if tabs.get_tab_title(tabs.current_tab) == "Ходьба":
		readout.text = "Ctrl — ходьба стоя; C — присед; шум шагов %.0f%%\nСкорость: %s\nРазгон ≈ %.2f с · тормозной путь %s\nПрыжок X: %s · высота: %s" % [settings.slow_walk_noise_multiplier*100,CoreWorldUnits.speed(settings.slow_walk_speed*size_factor),settings.acceleration_time(settings.slow_walk_speed,settings.slow_walk_acceleration),CoreWorldUnits.distance(settings.slow_walk_speed*settings.slow_walk_speed/(2*settings.slow_walk_braking)*size_factor),CoreWorldUnits.distance(settings.slow_walk_jump_range()*size_factor),CoreWorldUnits.distance(height)]
	if tabs.get_tab_title(tabs.current_tab) == "Движение задом":
		readout.text = "На ровном полу задом, без стрельбы:\nБег %.0f · ходьба %.0f · присед %.1f px/с\nИтог: скорость × движение задом × стрельба × склон.\nСпринт: %.0f px/с, всегда лицом по движению." % [settings.run_speed*size_factor*settings.run_backward_multiplier,settings.slow_walk_speed*size_factor*settings.slow_walk_backward_multiplier,settings.run_speed*size_factor*settings.crouch_speed_multiplier*settings.crouch_backward_multiplier,settings.sprint_speed*size_factor]
	if tabs.get_tab_title(tabs.current_tab) == "Разгон":
		readout.text = "Разгон с места на ровном полу, без стрельбы:\nБег ≈ %.2f с · спринт ≈ %.2f с · ходьба ≈ %.2f с\nПлавность общая; темп у бега и ходьбы раздельный.\nГрафик: скорость по времени; серый — бег при 0 с." % [settings.acceleration_time(settings.run_speed,settings.acceleration),settings.acceleration_time(settings.sprint_speed,settings.acceleration),settings.acceleration_time(settings.slow_walk_speed,settings.slow_walk_acceleration)]
	if tabs.get_tab_title(tabs.current_tab) == "Здоровье":
		readout.text = "Возрождение: %.0f HP\nТекущее здоровье не сохраняется в профиле.\nБессмертие — временный инструмент тестирования." % settings.max_health
	if tabs.get_tab_title(tabs.current_tab) == "Приседание":
		readout.text = "C — удерживать приседание\nВысота капсулы: %s\nСкорость: %s\nШум шагов: %.0f%% · под потолком встать нельзя." % [CoreWorldUnits.distance(settings.crouch_height*size_factor),CoreWorldUnits.speed(settings.run_speed*settings.crouch_speed_multiplier*size_factor),settings.crouch_noise_multiplier*100]
	if tabs.get_tab_title(tabs.current_tab) == "Склоны":
		readout.text = "Скорость по поверхности, без стрельбы:\n20°: вверх ≈ %.0f · вниз ≈ %.0f px/с\n35°: вверх ≈ %.0f · вниз ≈ %.0f px/с\nЗамедление от стрельбы умножается на эти скорости." % [settings.run_speed*size_factor*settings.slope_multiplier(20,true),settings.run_speed*size_factor*settings.slope_multiplier(20,false),settings.run_speed*size_factor*settings.slope_multiplier(35,true),settings.run_speed*size_factor*settings.slope_multiplier(35,false)]
	if tabs.get_tab_title(tabs.current_tab) == "Подкат":
		var speed: float = settings.sprint_speed*settings.slide_speed_multiplier*size_factor
		var time: float = minf(settings.slide_duration,speed/(settings.slide_braking*size_factor)) if settings.slide_braking > 0 else settings.slide_duration
		readout.text = "С полного спринта: %.0f px/с · путь ≈ %.0f px\nДлительность %.2f с · восстановление %.2f с\nВысота %.0f px · урон %.0f HP от %.0f px/с\nСбивание: %s · шанс %.0f%% · от %.0f px/с\nЛежит: человек %.1f с · зомби %.1f с · толчок %.0f px/с" % [speed,speed*time-settings.slide_braking*size_factor*time*time*.5,settings.slide_duration,settings.slide_cooldown,settings.slide_height*size_factor,settings.slide_damage,settings.slide_damage_min_speed*size_factor,"включено" if settings.slide_knockdown_enabled else "выключено",settings.slide_knockdown_chance*100,settings.slide_knockdown_min_speed*size_factor,settings.slide_knockdown_duration,settings.slide_zombie_knockdown_duration,settings.slide_knockback_speed]

func _update_status() -> void:
	if flash_left > 0: return
	var profile_values := profile_owner.saved_values if profile_owner else saved_values
	status.text = "Изменения не сохранены" if settings.as_dictionary() != profile_values else current_values_text

func _process(delta: float) -> void:
	if not visible: return
	if is_instance_valid(motion_player) and not is_equal_approx(displayed_motion_scale,motion_player.motion_scale()): _update_readout()
	flash_left = maxf(0,flash_left-delta)
	_update_status()

func _flash(message: String) -> void:
	status.text = message
	flash_left = 3.5

func save_profile() -> void:
	_finish_editing("")
	if profile_owner:
		profile_owner.save_profile()
		_flash(profile_owner.status.text)
		return
	var result: int = settings.save_saved(settings_path)
	if result == OK:
		saved_values = settings.as_dictionary()
		_flash("Сохранено. Эти значения загрузятся при следующем запуске.")
	else: _flash("Не удалось сохранить (%d)" % result)

func load_profile() -> void:
	_finish_editing("")
	if not profile_keys.is_empty():
		var candidate: Resource = settings.duplicate()
		var result: int = candidate.load_saved(settings_path)
		if result != OK:
			_flash("Сохранённого профиля пока нет" if result == ERR_FILE_NOT_FOUND else "Не удалось загрузить (%d)" % result)
			return
		var values: Dictionary = settings.as_dictionary()
		for key in profile_keys: values[key] = candidate.get(key)
		settings.apply_values(values)
		if profile_owner: profile_owner.saved_values = candidate.as_dictionary()
		_sync()
		settings_changed.emit()
		_flash("Параметры раздела загружены.")
		return
	if profile_owner:
		profile_owner.load_profile()
		_sync()
		_flash(profile_owner.status.text)
		return
	var result: int = settings.load_saved(settings_path)
	if result == OK:
		saved_values = settings.as_dictionary()
		_sync()
		settings_changed.emit()
		_flash("Сохранённые значения загружены")
	else: _flash("Сохранённого профиля пока нет" if result == ERR_FILE_NOT_FOUND else "Не удалось загрузить (%d)" % result)

func reset_profile() -> void:
	_finish_editing("")
	if not profile_keys.is_empty():
		var values: Dictionary = settings.as_dictionary()
		for key in profile_keys: values[key] = defaults.get(key)
		settings.apply_values(values)
		_sync()
		settings_changed.emit()
		_flash("Сброшены только параметры этого раздела.")
		return
	if profile_owner:
		profile_owner.reset_profile()
		_sync()
		_flash(profile_owner.status.text)
		return
	settings.apply_values(defaults.as_dictionary())
	_sync()
	settings_changed.emit()
	_flash("Базовые значения восстановлены. Сохраните, чтобы оставить их.")

func copy_profile() -> void:
	if profile_owner:
		profile_owner.copy_profile()
		_flash(profile_owner.status.text)
		return
	DisplayServer.clipboard_set(settings.as_text())
	_flash("Значения скопированы")
