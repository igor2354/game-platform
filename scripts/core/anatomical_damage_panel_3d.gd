extends ScrollContainer
## The anatomical prototype has its own 3D profile and does not alter 2D AI.

var settings: Resource
var settings_path: String

func _ready() -> void:
	horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	build()

func build() -> void:
	for child in get_children(): child.queue_free()
	var box := VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_child(box)
	var note := Label.new()
	note.text = "3D зомби · исходная сетка · технический прототип отделения"
	box.add_child(note)
	for item in [
		["enabled", "Анатомические повреждения"],
		["corpse_hits_enabled", "Накопление повреждений мёртвого тела"],
		["reactions_enabled", "Реакции и потеря устойчивости"],
		["penetration_enabled", "Сквозные попадания по анатомическим хитбоксам"],
		["geometric_wounds_enabled", "Локальные повреждения сетки от попаданий"],
		["partial_head","Частичное разрушение головы"],
		["dismemberment_enabled", "Отделение исходной геометрии"]
	]:
		var button := CheckButton.new()
		button.text = item[1]
		button.button_pressed = settings.get(item[0])
		button.toggled.connect(func(value): settings.set(item[0], value))
		box.add_child(button)
	for param in settings.PARAMS:
		var row := HBoxContainer.new()
		box.add_child(row)
		var title := Label.new()
		title.text = param[1]
		title.custom_minimum_size.x = 290
		row.add_child(title)
		var slider := HSlider.new()
		slider.min_value = param[2]
		slider.max_value = param[3]
		slider.step = param[4]
		slider.value = settings.get(param[0])
		slider.custom_minimum_size.x = 170
		row.add_child(slider)
		var value := SpinBox.new()
		value.min_value = param[2]
		value.max_value = param[3]
		value.step = param[4]
		value.value = settings.get(param[0])
		row.add_child(value)
		var key: String = param[0]
		slider.value_changed.connect(func(v): value.set_value_no_signal(v); settings.set(key, v))
		value.value_changed.connect(func(v): slider.set_value_no_signal(v); settings.set(key, v))
	var actions := HBoxContainer.new()
	box.add_child(actions)
	for title in ["Сохранить", "Загрузить", "По умолчанию"]:
		var button := Button.new()
		button.text = title
		button.pressed.connect(action.bind(title))
		actions.add_child(button)

func action(title: String) -> void:
	match title:
		"Сохранить": settings.save_saved(settings_path)
		"Загрузить": settings.load_saved(settings_path)
		"По умолчанию": settings.apply_values(load("res://scripts/core/anatomical_damage_settings_3d.gd").new().snapshot())
	if title != "Сохранить": call_deferred("build")
