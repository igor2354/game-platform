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
var console_input: Callable
var button_box: VBoxContainer
var save_button: Button
var can_save: Callable
var debug_button: Button
var debug_box: VBoxContainer
var weapons_box: VBoxContainer
var weapon_choice: OptionButton
var debug_available: Callable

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
	var controls = preload("res://scripts/ui/control_bindings.gd").access(get_tree())
	controls.changed.connect(_refresh_shortcuts)
	_refresh_shortcuts()
	_button(box,"В главное меню",func(): menu_requested.emit())
	settings = preload("res://scripts/ui/display_panel.gd").new()
	screen.add_child(settings)
	settings.closed.connect(func(): settings_button.grab_focus())
	screen.hide()

func _refresh_shortcuts() -> void:
	restart_button.text = "Начать заново · %s" % preload("res://scripts/ui/control_bindings.gd").caption("core_reset")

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
	button_box.show()
	if is_instance_valid(debug_box):
		debug_box.hide()
		if is_instance_valid(weapons_box): weapons_box.hide()
		debug_button.visible = debug_available.call()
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
	button_box.show()
	if is_instance_valid(debug_box):
		debug_box.hide()
		if is_instance_valid(weapons_box): weapons_box.hide()
		debug_button.hide()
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

func add_debug_menu(teleport: Callable, available: Callable) -> void:
	debug_available = available
	debug_box = VBoxContainer.new()
	debug_box.custom_minimum_size.x = button_box.custom_minimum_size.x
	debug_box.add_theme_constant_override("separation",16)
	button_box.get_parent().add_child(debug_box)
	debug_box.hide()
	var teleport_button := _button(debug_box,"Телепортация",teleport)
	_button(debug_box,"Назад",_close_debug)
	debug_button = _button(button_box,"Дебаг-меню",func():
		button_box.hide()
		debug_box.show()
		teleport_button.grab_focus()
	)
	button_box.move_child(debug_button,settings_button.get_index()+1)

func _close_debug() -> void:
	debug_box.hide()
	button_box.show()
	debug_button.grab_focus()

func add_resource_refill(refill: Callable) -> void:
	var all := _button(debug_box,"Пополнить все ресурсы",refill)
	debug_box.move_child(all,2)

func add_debug_weapons(catalog: Array, current: Callable, equip: Callable, refill: Callable) -> void:
	weapons_box = VBoxContainer.new()
	weapons_box.custom_minimum_size.x = debug_box.custom_minimum_size.x
	weapons_box.add_theme_constant_override("separation", 10)
	debug_box.get_parent().add_child(weapons_box)
	weapons_box.hide()
	var choice := OptionButton.new()
	weapon_choice = choice
	choice.custom_minimum_size.y = 50
	choice.add_theme_font_size_override("font_size", 23)
	for entry: Dictionary in catalog: choice.add_item(entry.name)
	weapons_box.add_child(choice)
	choice.item_selected.connect(func(index: int): equip.call(catalog[index].id))
	_button(weapons_box, "Восстановить патроны", refill)
	var open_weapons := _button(debug_box, "Оружие", func():
		for i in catalog.size():
			if catalog[i].id == current.call(): choice.select(i)
		debug_box.hide()
		weapons_box.show()
		choice.grab_focus()
	)
	debug_box.move_child(open_weapons, 1)
	_button(weapons_box, "Назад", func(): _close_weapons())

func _close_weapons() -> void:
	weapons_box.hide()
	debug_box.show()
	debug_box.get_child(1).grab_focus()

func _input(event: InputEvent) -> void:
	if not handles_keyboard or not screen.visible or settings.visible or event.is_echo(): return
	if not death_mode and console_input.is_valid() and console_input.call(event):
		get_viewport().set_input_as_handled()
		return
	# GUI controls may consume side and middle buttons even when they don't
	# activate a button. Handle shortcuts before GUI dispatch, but keep clicks
	# on controls usable if the primary mouse button is also assigned.
	if event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT and get_viewport().gui_get_hovered_control() is BaseButton: return
	if event.is_action_pressed("core_pause") and not death_mode:
		get_viewport().set_input_as_handled()
		if is_instance_valid(weapon_choice) and weapon_choice.get_popup().visible:
			weapon_choice.get_popup().hide()
			return
		if is_instance_valid(weapons_box) and weapons_box.visible: _close_weapons()
		elif is_instance_valid(debug_box) and debug_box.visible: _close_debug()
		else: resume_requested.emit()
	elif event.is_action_pressed("core_reset"):
		get_viewport().set_input_as_handled()
		restart_requested.emit()
