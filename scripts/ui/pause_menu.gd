extends CanvasLayer
signal resume_requested
signal restart_requested
signal menu_requested
var screen: Control
var settings: Control
var resume_button: Button
var settings_button: Button
var title_label: Label
var restart_button: Button
var death_mode := false
var handles_keyboard := false
var button_box: VBoxContainer
var save_button: Button
var can_save: Callable

func _ready() -> void:
	layer = 80
	process_mode = Node.PROCESS_MODE_ALWAYS
	screen = Control.new()
	screen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(screen)
	var shade := ColorRect.new()
	shade.color = Color(0,0,0,.78)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	screen.add_child(shade)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	screen.add_child(center)
	var box := VBoxContainer.new()
	box.custom_minimum_size.x = 370
	box.add_theme_constant_override("separation",16)
	center.add_child(box)
	button_box = box
	title_label = Label.new()
	title_label.text = "ПАУЗА"
	title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title_label.add_theme_font_size_override("font_size",36)
	box.add_child(title_label)
	resume_button = _button(box,"Продолжить",func(): resume_requested.emit())
	settings_button = _button(box,"Настройки",func(): settings.open())
	restart_button = _button(box,"Начать заново · F8",func(): restart_requested.emit())
	_button(box,"В главное меню",func(): menu_requested.emit())
	settings = preload("res://scripts/ui/display_panel.gd").new()
	screen.add_child(settings)
	settings.closed.connect(func(): settings_button.grab_focus())
	screen.hide()

func _button(box: VBoxContainer,text: String,action: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size.y = 50
	button.add_theme_font_size_override("font_size",23)
	button.pressed.connect(action)
	box.add_child(button)
	return button

func open() -> void:
	death_mode = false
	title_label.text = "ПАУЗА"
	resume_button.show()
	settings_button.show()
	if is_instance_valid(save_button):
		save_button.show()
		save_button.text = "Сохранить контрольную точку"
		save_button.disabled = not can_save.call()
	screen.show()
	resume_button.grab_focus()

func open_death() -> void:
	if death_mode and screen.visible: return
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	death_mode = true
	title_label.text = "ПОГИБ"
	resume_button.hide()
	settings_button.hide()
	if is_instance_valid(save_button): save_button.hide()
	settings.hide()
	screen.show()
	restart_button.grab_focus()

func close() -> void:
	death_mode = false
	settings.hide()
	screen.hide()

func add_save_action(save: Callable,available: Callable) -> void:
	can_save = available
	save_button = _button(button_box,"Сохранить контрольную точку",func():
		save_button.text = "Контрольная точка сохранена" if save.call() else "Ошибка сохранения"
	)
	button_box.move_child(save_button,settings_button.get_index()+1)

func _unhandled_key_input(event: InputEvent) -> void:
	if not handles_keyboard or not screen.visible or settings.visible or event.is_echo(): return
	if event.is_action_pressed("ui_cancel") and not death_mode:
		get_viewport().set_input_as_handled()
		resume_requested.emit()
	elif event.is_action_pressed("core_reset"):
		get_viewport().set_input_as_handled()
		restart_requested.emit()
