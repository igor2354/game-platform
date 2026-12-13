extends ScrollContainer
## Native 3D only. Lives inside the existing F2 player tabs.

var manager: CoreBulletTime3D
var settings_path := CoreBulletTime3D.SAVE_PATH
var readout: Label
const TITLES := {"critical_head":"Критическое попадание · голова", "critical_body":"Критическое попадание · тело", "qte":"Последний шанс · Q", "adrenaline":"Предсмертное состояние", "finisher":"Добивание · F", "cinematic":"Сценарное событие", "last_dodge":"Уклонение перед ударом", "manual":"Ручное замедление"}

func _ready() -> void:
	horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_build()

func _build() -> void:
	var box := VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_child(box)
	readout = Label.new()
	box.add_child(readout)
	_bool(box, "Система включена", manager.enabled, func(v): manager.enabled = v; if not v: manager.cancel())
	_number(box, "Общий кулдаун автоматических событий, с", manager.global_cooldown, 0, 120, 1, func(v): manager.global_cooldown = v)
	_number(box, "Лимит событий за минуту", manager.max_per_minute, 0, 20, 1, func(v): manager.max_per_minute = int(v))
	_number(box, "Минимальная скорость времени", manager.min_scale, .02, 1, .01, func(v): manager.min_scale = v)
	_number(box, "Вход, с", manager.enter_seconds, .01, 2, .01, func(v): manager.enter_seconds = v)
	_number(box, "Выход, с", manager.exit_seconds, .01, 2, .01, func(v): manager.exit_seconds = v)
	_number(box, "Порог адреналина, доля HP", manager.health_threshold, .01, .3, .01, func(v): manager.health_threshold = v)
	_number(box, "Запас ручного замедления, с", manager.resource_max, .1, 20, .1, func(v): manager.resource_max = v; manager.resource = minf(manager.resource,v))
	_number(box, "Расход ресурса, ед/с", manager.resource_drain, .1, 5, .1, func(v): manager.resource_drain = v)
	_number(box, "Восстановление ресурса, ед/с", manager.resource_recharge, 0, 5, .05, func(v): manager.resource_recharge = v)
	_number(box, "Минимум для включения", manager.resource_minimum, 0, 5, .05, func(v): manager.resource_minimum = v)
	_bool(box, "Hitstop включён", manager.hitstop_enabled, func(v): manager.hitstop_enabled = v)
	_number(box, "Hitstop: скорость", manager.hitstop_scale, .02, 1, .01, func(v): manager.hitstop_scale = v)
	_number(box, "Hitstop: длительность, с", manager.hitstop_seconds, .01, .2, .01, func(v): manager.hitstop_seconds = v)
	_number(box, "Затемнение экрана", manager.visual_dim, 0, .25, .01, func(v): manager.visual_dim = v)
	_number(box, "Приближение камеры", manager.camera_zoom, 0, .08, .005, func(v): manager.camera_zoom = v)
	_number(box, "Дополнительное замедление пуль", manager.projectile_time_weight, 0, 1, .01, func(v): manager.projectile_time_weight = v)
	_number(box, "Понижение тона оружия", manager.audio_pitch_weight, 0, 1, .01, func(v): manager.audio_pitch_weight = v)
	_number(box, "Доля замедления игрока", manager.player_time_weight, 0, 1, .01, func(v): manager.player_time_weight = v)
	_number(box, "Доля замедления зомби", manager.enemy_time_weight, 0, 1, .01, func(v): manager.enemy_time_weight = v)
	for kind in ["manual"] + CoreBulletTime3D.KINDS.filter(func(id): return id != "manual"):
		var section := VBoxContainer.new()
		box.add_child(section)
		var heading := Label.new()
		heading.text = "── %s ──" % TITLES[kind]
		section.add_child(heading)
		_bool(section, "Включено", manager.profiles[kind].enabled, func(v): manager.profiles[kind].enabled = v)
		_number(section, "Вероятность", manager.profiles[kind].chance, 0, 1, .01, func(v): manager.profiles[kind].chance = v)
		_number(section, "Минимальная длительность, с", manager.profiles[kind].duration_min, .05, 5, .05, func(v): manager.profiles[kind].duration_min = v)
		_number(section, "Максимальная длительность, с", manager.profiles[kind].duration_max, .05, 5, .05, func(v): manager.profiles[kind].duration_max = v)
		_number(section, "Скорость времени", manager.profiles[kind].scale, .02, 1, .01, func(v): manager.profiles[kind].scale = v)
		_number(section, "Кулдаун, с", manager.profiles[kind].cooldown, 0, 120, .5, func(v): manager.profiles[kind].cooldown = v)
		_number(section, "Приоритет", manager.profiles[kind].priority, 0, 200, 1, func(v): manager.profiles[kind].priority = int(v))
		var test := Button.new()
		test.text = "Проверить %s" % kind
		test.pressed.connect(func(): manager.request(kind, "Тест F2", true))
		section.add_child(test)
	var actions := HBoxContainer.new()
	box.add_child(actions)
	for label in ["Сохранить", "Загрузить", "Сбросить"]:
		var button := Button.new()
		button.text = label
		button.pressed.connect(_profile_action.bind(label))
		actions.add_child(button)

func _process(_dt: float) -> void:
	if not is_visible_in_tree(): return
	var shortcut: String = preload("res://scripts/ui/control_bindings.gd").caption("core_bullet_time")
	var wait := manager.manual_wait_seconds()
	var availability := "Недоступно" if is_inf(wait) else "Готово" if wait <= 0.0 else "До активации %d с" % ceili(wait)
	readout.text = "%s · одиночное нажатие · %s\n%s · %.2f× · осталось %.2f с · ресурс %.1f/%.1f\nСрабатываний: %d · последнее: %s · отклонено: %s" % [shortcut, availability, manager.active_kind if manager.active_kind != "" else "обычное время", manager.current_scale, manager.active_left, manager.resource, manager.resource_max, manager.activations, manager.last_event, manager.last_rejection]

func _bool(parent: Control, title: String, value: bool, change: Callable) -> void:
	var button := CheckButton.new()
	button.text = title
	button.button_pressed = value
	button.toggled.connect(change)
	parent.add_child(button)

func _number(parent: Control, title: String, value: float, low: float, high: float, step: float, change: Callable) -> void:
	var row := HBoxContainer.new()
	parent.add_child(row)
	var label := Label.new()
	label.text = title
	label.custom_minimum_size.x = 295
	row.add_child(label)
	var slider := HSlider.new()
	slider.min_value = low
	slider.max_value = high
	slider.step = step
	slider.value = value
	slider.custom_minimum_size.x = 180
	row.add_child(slider)
	var number := SpinBox.new()
	number.min_value = low
	number.max_value = high
	number.step = step
	number.value = value
	row.add_child(number)
	slider.value_changed.connect(func(v): number.set_value_no_signal(v); change.call(v))
	number.value_changed.connect(func(v): slider.set_value_no_signal(v); change.call(v))

func _profile_action(action: String) -> void:
	match action:
		"Сохранить": manager.save_saved(settings_path)
		"Загрузить": manager.load_saved(settings_path)
		"Сбросить": manager.reset_defaults()
	if action != "Сохранить": call_deferred("_rebuild")

func _rebuild() -> void:
	for child in get_children(): child.free()
	_build()
