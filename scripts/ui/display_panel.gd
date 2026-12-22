extends Control
signal closed
const BACKDROP_STYLE = preload("res://scripts/ui/hud_backdrop_style.gd")
const CONTROLS = preload("res://scripts/ui/control_bindings.gd")
const PREVIEW_BACKGROUNDS = [
	preload("res://resources/ui/hud_preview/normal.png"),
	preload("res://resources/ui/hud_preview/dark.png"),
	preload("res://resources/ui/hud_preview/winter.png")
]
var resolution_selector: OptionButton
var fullscreen_toggle: CheckButton
var fps_number: SpinBox
var fps_counter_toggle: CheckButton
var status: Label
var apply_button: Button
var back_button: Button
var tabs: TabContainer
var main_panel: PanelContainer
var hud_color_button: ColorPickerButton
var hud_brightness_slider: HSlider
var hud_brightness_number: SpinBox
var backdrop_toggle: CheckButton
var backdrop_color_button: ColorPickerButton
var backdrop_opacity_slider: HSlider
var backdrop_opacity_number: SpinBox
var backdrop_selector: OptionButton
var preview_image: TextureRect
var preview_panels: Array[PanelContainer] = []
var preview_heading: Label
var preview_value: Label
var preview_weapon: Label
var preview_health: Control
var preview_stamina: Control
var interface_status: Label
var ammo_icons_toggle: CheckButton
var ammo_total_toggle: CheckButton
var ammo_seconds_number: SpinBox
var preview_ammo: PanelContainer
var preview_cartridges: Control
var preview_ammo_heading: Label
var preview_ammo_total: Label
var sensitivity_sliders: Dictionary = {}
var sensitivity_numbers: Dictionary = {}
var controls: RefCounted
var binding_buttons := {}
var binding_status: Label
var controls_status: Label
var cancel_binding: Button
var capture_action := ""
var capture_slot := 0
var capture_modifier := 0
var choices: Array[Vector2i] = [Vector2i.ZERO,Vector2i(1280,720),Vector2i(1600,900),Vector2i(1920,1080),Vector2i(2560,1440),Vector2i(3840,2160)]

var options: RefCounted

func _ready() -> void:
	options = preload("res://scripts/ui/display_options.gd").access(get_tree())
	controls = CONTROLS.access(get_tree())
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var shade := ColorRect.new()
	shade.color = Color(0,0,0,.85)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(shade)
	main_panel = PanelContainer.new()
	var panel:=main_panel
	panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_fit_panel()
	get_viewport().size_changed.connect(_fit_panel)
	var style := StyleBoxFlat.new()
	style.bg_color = Color("171d20")
	style.border_color = Color("968878")
	style.set_border_width_all(2)
	style.content_margin_left = 28; style.content_margin_right = 28
	style.content_margin_top = 24; style.content_margin_bottom = 24
	panel.add_theme_stylebox_override("panel",style)
	add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation",12)
	tabs=TabContainer.new()
	panel.add_child(tabs)
	var scroll:=ScrollContainer.new()
	scroll.name="Экран"
	scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	tabs.add_child(scroll);scroll.add_child(box)
	box.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	var title := Label.new()
	title.text = "НАСТРОЙКИ ИГРЫ"
	title.add_theme_font_size_override("font_size",28)
	box.add_child(title)
	resolution_selector = OptionButton.new()
	resolution_selector.custom_minimum_size.y = 48
	resolution_selector.add_item("Авто · разрешение экрана")
	for size in choices.slice(1): resolution_selector.add_item("%d × %d" % [size.x,size.y])
	box.add_child(resolution_selector)
	fullscreen_toggle = CheckButton.new()
	fullscreen_toggle.text = "Полный экран"
	box.add_child(fullscreen_toggle)
	var fps_row:=HBoxContainer.new();box.add_child(fps_row)
	var fps_label:=Label.new();fps_label.text="Ограничение FPS";fps_label.size_flags_horizontal=Control.SIZE_EXPAND_FILL;fps_row.add_child(fps_label)
	fps_number=SpinBox.new();fps_number.min_value=0;fps_number.max_value=200;fps_number.step=1;fps_number.suffix="FPS";fps_number.custom_minimum_size.x=150;fps_row.add_child(fps_number)
	var fps_hint:=Label.new();fps_hint.text="0 — стандартный потолок 200 FPS. Можно выбрать ниже.";fps_hint.add_theme_font_size_override("font_size",16);box.add_child(fps_hint)
	fps_counter_toggle=CheckButton.new();fps_counter_toggle.text="Показывать счётчик FPS";box.add_child(fps_counter_toggle)
	var hint := Label.new()
	hint.text = "В окне — размер окна. В полном экране — детализация мира.\nИнтерфейс сохраняет чёткость. Пиксельный стиль может\nиспользовать меньшую детализацию, выбранную в F5."
	hint.add_theme_font_size_override("font_size",17)
	box.add_child(hint)
	apply_button = Button.new()
	apply_button.text = "Применить и сохранить"
	apply_button.custom_minimum_size.y = 48
	apply_button.pressed.connect(_apply)
	box.add_child(apply_button)
	back_button = Button.new()
	back_button.text = "Назад"
	back_button.custom_minimum_size.y = 44
	back_button.pressed.connect(close)
	box.add_child(back_button)
	status = Label.new()
	status.add_theme_font_size_override("font_size",16)
	box.add_child(status)
	_build_controls_tab()
	_build_interface_tab()
	preload("res://scripts/ui/sound_mix.gd").add_page(tabs)
	refresh()
	hide()

func _fit_panel() -> void:
	var panel_width:=minf(1140,get_viewport_rect().size.x-32)
	var panel_height:=minf(740,get_viewport_rect().size.y-32)
	main_panel.offset_left = -panel_width/2; main_panel.offset_right = panel_width/2
	main_panel.offset_top = -panel_height/2; main_panel.offset_bottom = panel_height/2

func _build_interface_tab() -> void:
	var page:=ScrollContainer.new()
	page.name="Интерфейс"
	page.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_AUTO
	tabs.add_child(page)
	var content:=HBoxContainer.new()
	content.add_theme_constant_override("separation",24)
	page.add_child(content)
	var controls:=VBoxContainer.new()
	controls.custom_minimum_size.x=310
	controls.add_theme_constant_override("separation",14)
	content.add_child(controls)
	var title:=Label.new();title.text="ОФОРМЛЕНИЕ HUD";title.add_theme_font_size_override("font_size",23);controls.add_child(title)
	var hint:=Label.new();hint.text="Изменения видны в примере сразу.\nСостояния здоровья и выносливости\nсохраняют предупреждающий красный.";controls.add_child(hint)
	var color_label:=Label.new();color_label.text="Основной цвет";controls.add_child(color_label)
	hud_color_button=ColorPickerButton.new()
	hud_color_button.custom_minimum_size=Vector2(250,46)
	hud_color_button.edit_alpha=false
	hud_color_button.color_changed.connect(func(_color): _update_preview())
	controls.add_child(hud_color_button)
	var brightness_label:=Label.new();brightness_label.text="Яркость";controls.add_child(brightness_label)
	var row:=HBoxContainer.new();controls.add_child(row)
	hud_brightness_slider=HSlider.new()
	hud_brightness_slider.min_value=25;hud_brightness_slider.max_value=200;hud_brightness_slider.step=1
	hud_brightness_slider.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	row.add_child(hud_brightness_slider)
	hud_brightness_number=SpinBox.new()
	hud_brightness_number.min_value=25;hud_brightness_number.max_value=200;hud_brightness_number.step=1
	hud_brightness_number.suffix="%";hud_brightness_number.custom_minimum_size.x=110
	row.add_child(hud_brightness_number)
	hud_brightness_slider.value_changed.connect(func(value: float): hud_brightness_number.set_value_no_signal(value); _update_preview())
	hud_brightness_number.value_changed.connect(func(value: float): hud_brightness_slider.set_value_no_signal(value); _update_preview())
	var reset:=Button.new();reset.text="Вернуть исходный цвет";reset.pressed.connect(func(): hud_color_button.color=Color("eee5d3");hud_brightness_slider.value=100;hud_brightness_number.value=100;_update_preview());controls.add_child(reset)
	var backing_title:=Label.new();backing_title.text="Подложка элементов";backing_title.add_theme_font_size_override("font_size",20);controls.add_child(backing_title)
	backdrop_toggle=CheckButton.new();backdrop_toggle.text="Показывать подложку";backdrop_toggle.toggled.connect(func(_value): _update_preview());controls.add_child(backdrop_toggle)
	var backing_color_label:=Label.new();backing_color_label.text="Цвет подложки";controls.add_child(backing_color_label)
	backdrop_color_button=ColorPickerButton.new();backdrop_color_button.edit_alpha=false;backdrop_color_button.custom_minimum_size=Vector2(250,40);backdrop_color_button.color_changed.connect(func(_color): _update_preview());controls.add_child(backdrop_color_button)
	var opacity_label:=Label.new();opacity_label.text="Непрозрачность";controls.add_child(opacity_label)
	var opacity_row:=HBoxContainer.new();controls.add_child(opacity_row)
	backdrop_opacity_slider=HSlider.new();backdrop_opacity_slider.min_value=0;backdrop_opacity_slider.max_value=85;backdrop_opacity_slider.step=1;backdrop_opacity_slider.size_flags_horizontal=Control.SIZE_EXPAND_FILL;opacity_row.add_child(backdrop_opacity_slider)
	backdrop_opacity_number=SpinBox.new();backdrop_opacity_number.min_value=0;backdrop_opacity_number.max_value=85;backdrop_opacity_number.step=1;backdrop_opacity_number.suffix="%";backdrop_opacity_number.custom_minimum_size.x=110;opacity_row.add_child(backdrop_opacity_number)
	backdrop_opacity_slider.value_changed.connect(func(value: float): backdrop_opacity_number.set_value_no_signal(value); _update_preview())
	backdrop_opacity_number.value_changed.connect(func(value: float): backdrop_opacity_slider.set_value_no_signal(value); _update_preview())
	var ammo_title := Label.new()
	ammo_title.text = "Боеприпасы"
	ammo_title.add_theme_font_size_override("font_size",20)
	controls.add_child(ammo_title)
	ammo_icons_toggle = CheckButton.new()
	ammo_icons_toggle.text = "Иконки патронов"
	ammo_icons_toggle.toggled.connect(func(_value): _update_preview())
	controls.add_child(ammo_icons_toggle)
	ammo_total_toggle = CheckButton.new()
	ammo_total_toggle.text = "Запас патронов"
	ammo_total_toggle.toggled.connect(func(_value): _update_preview())
	controls.add_child(ammo_total_toggle)
	var ammo_seconds_row := HBoxContainer.new()
	controls.add_child(ammo_seconds_row)
	ammo_seconds_row.hide() # Legacy profile value, reserve stays visible.
	var ammo_seconds_label := Label.new()
	ammo_seconds_label.text = "Показ общего счёта"
	ammo_seconds_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ammo_seconds_row.add_child(ammo_seconds_label)
	ammo_seconds_number = SpinBox.new()
	ammo_seconds_number.min_value = 1.0
	ammo_seconds_number.max_value = 10.0
	ammo_seconds_number.step = .1
	ammo_seconds_number.suffix = "с"
	ammo_seconds_number.custom_minimum_size.x = 100
	ammo_seconds_row.add_child(ammo_seconds_number)
	var save:=Button.new();save.text="Применить и сохранить";save.custom_minimum_size.y=48;save.pressed.connect(_apply_hud);controls.add_child(save)
	interface_status=Label.new();interface_status.add_theme_font_size_override("font_size",15);controls.add_child(interface_status)
	var back:=Button.new();back.text="Назад";back.pressed.connect(close);controls.add_child(back)
	var preview_column:=VBoxContainer.new()
	preview_column.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	preview_column.add_theme_constant_override("separation",10)
	content.add_child(preview_column)
	var background_label:=Label.new();background_label.text="Проверка читаемости на фоне локации";preview_column.add_child(background_label)
	backdrop_selector=OptionButton.new()
	backdrop_selector.add_item("Обычный свет")
	backdrop_selector.add_item("Тёмная сцена")
	backdrop_selector.add_item("Зимний свет")
	backdrop_selector.item_selected.connect(func(_index): _update_preview())
	preview_column.add_child(backdrop_selector)
	var frame:=Control.new();frame.custom_minimum_size=Vector2(700,470);frame.size_flags_vertical=Control.SIZE_EXPAND_FILL;preview_column.add_child(frame)
	preview_image=TextureRect.new()
	preview_image.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	preview_image.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	preview_image.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_COVERED
	preview_image.texture=PREVIEW_BACKGROUNDS[0]
	frame.add_child(preview_image)
	var hud:=VBoxContainer.new();hud.position=Vector2(22,24);hud.custom_minimum_size.x=240;frame.add_child(hud)
	var font:=SystemFont.new();font.font_names=PackedStringArray(["Consolas","Menlo","DejaVu Sans Mono"]);font.allow_system_fallback=true
	var vitals:=PanelContainer.new();hud.add_child(vitals);preview_panels.append(vitals)
	var vitals_column:=VBoxContainer.new();vitals.add_child(vitals_column)
	preview_value=Label.new();preview_value.text="100.0 / 100.0 HP";preview_value.add_theme_font_override("font",font);preview_value.add_theme_font_size_override("font_size",21);preview_value.add_theme_color_override("font_outline_color",Color("070b0dcc"));preview_value.add_theme_constant_override("outline_size",2);vitals_column.add_child(preview_value)
	preview_health=preload("res://scripts/core/hud_tactical_health_bar.gd").new();preview_health.custom_minimum_size.x=240;vitals_column.add_child(preview_health)
	var stamina_panel:=PanelContainer.new();hud.add_child(stamina_panel);preview_panels.append(stamina_panel)
	preview_stamina=preload("res://scripts/core/hud_tactical_stamina_bar.gd").new();preview_stamina.custom_minimum_size.x=240;stamina_panel.add_child(preview_stamina)
	var weapon_panel:=PanelContainer.new();hud.add_child(weapon_panel);preview_panels.append(weapon_panel)
	var weapon_column:=VBoxContainer.new();weapon_panel.add_child(weapon_column)
	preview_heading=Label.new();preview_heading.text="ОРУЖИЕ";preview_heading.add_theme_font_override("font",font);preview_heading.add_theme_font_size_override("font_size",14);preview_heading.add_theme_color_override("font_outline_color",Color("070b0dbb"));preview_heading.add_theme_constant_override("outline_size",2);weapon_column.add_child(preview_heading)
	preview_weapon=Label.new();preview_weapon.text="STG-44";preview_weapon.add_theme_font_override("font",font);preview_weapon.add_theme_font_size_override("font_size",21);preview_weapon.add_theme_color_override("font_outline_color",Color("070b0dcc"));preview_weapon.add_theme_constant_override("outline_size",2);weapon_column.add_child(preview_weapon)
	preview_ammo = PanelContainer.new()
	hud.add_child(preview_ammo)
	preview_panels.append(preview_ammo)
	var ammo_column := VBoxContainer.new()
	preview_ammo.add_child(ammo_column)
	preview_ammo_heading = preview_heading.duplicate() as Label
	preview_ammo_heading.text = "БОЕПРИПАСЫ"
	ammo_column.add_child(preview_ammo_heading)
	preview_cartridges = preload("res://scripts/core/hud_cartridges.gd").new()
	preview_cartridges.weapon_id = "stg44"
	preview_cartridges.custom_minimum_size.x = 120
	ammo_column.add_child(preview_cartridges)
	preview_ammo_total = preview_weapon.duplicate() as Label
	preview_ammo_total.text = "Запас 24"
	preview_ammo_total.add_theme_font_size_override("font_size",19)
	ammo_column.add_child(preview_ammo_total)
	var note:=Label.new();note.text="Три варианта одного концепта локации для проверки читаемости.";note.add_theme_font_size_override("font_size",14);preview_column.add_child(note)

func _update_preview() -> void:
	if not is_instance_valid(preview_value): return
	var base: Color=hud_color_button.color
	var brightness:=hud_brightness_slider.value/100.0
	var accent:=Color(minf(base.r*brightness,1.0),minf(base.g*brightness,1.0),minf(base.b*brightness,1.0))
	preview_value.add_theme_color_override("font_color",accent)
	preview_weapon.add_theme_color_override("font_color",accent)
	preview_heading.add_theme_color_override("font_color",accent.darkened(.18))
	preview_health.accent=accent
	preview_stamina.accent=accent
	preview_ammo_heading.add_theme_color_override("font_color",accent.darkened(.18))
	preview_ammo_total.add_theme_color_override("font_color",accent)
	preview_ammo_total.visible = ammo_total_toggle.button_pressed
	preview_cartridges.accent = accent
	preview_cartridges.display_rounds(10,true,ammo_icons_toggle.button_pressed)
	preview_cartridges.queue_redraw()
	preview_ammo.visible = ammo_icons_toggle.button_pressed or ammo_total_toggle.button_pressed
	ammo_seconds_number.editable = ammo_total_toggle.button_pressed
	preview_image.texture=PREVIEW_BACKGROUNDS[backdrop_selector.selected]
	for panel in preview_panels:
		panel.add_theme_stylebox_override("panel",BACKDROP_STYLE.make(backdrop_toggle.button_pressed,backdrop_color_button.color,backdrop_opacity_slider.value/100.0))

func _apply_hud() -> void:
	var ammo := {"icons":ammo_icons_toggle.button_pressed,"total":ammo_total_toggle.button_pressed,"seconds":ammo_seconds_number.value}
	var result: int=options.apply_hud_preferences(hud_color_button.color,hud_brightness_slider.value/100.0,backdrop_toggle.button_pressed,backdrop_color_button.color,backdrop_opacity_slider.value/100.0,ammo)
	interface_status.text="Настройки HUD сохранены." if result==OK else "Не удалось сохранить настройки HUD (%d)." % result

func _build_controls_tab() -> void:
	var page := TabContainer.new()
	page.name = "Управление"
	tabs.add_child(page)
	var mouse := VBoxContainer.new()
	mouse.name = "Чувствительность мыши"
	page.add_child(mouse)
	_sensitivity_row(mouse,"От бедра","hip")
	_sensitivity_row(mouse,"В прицеливании","ads")
	_control_button(mouse,"Сохранить чувствительность",_apply_sensitivity)
	_control_button(mouse,"Назад",close)
	controls_status = Label.new()
	mouse.add_child(controls_status)

	var keys := VBoxContainer.new()
	keys.name = "Клавиши и кнопки"
	page.add_child(keys)
	binding_status = Label.new()
	binding_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	keys.add_child(binding_status)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	keys.add_child(scroll)
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(list)
	for action: String in CONTROLS.ACTIONS:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation",8)
		list.add_child(row)
		var name := Label.new()
		name.text = CONTROLS.ACTIONS[action][0]
		name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		name.custom_minimum_size.x = 195
		name.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		row.add_child(name)
		var buttons: Array[Button] = []
		for slot in 2:
			var assign := _control_button(row,"",_start_binding.bind(action,slot))
			assign.custom_minimum_size.x = 145
			buttons.append(assign)
			var clear := _control_button(row,"×",_assign_binding.bind(action,slot,0))
			clear.tooltip_text = "Очистить привязку"
		binding_buttons[action] = buttons
	var footer := HBoxContainer.new()
	keys.add_child(footer)
	cancel_binding = _control_button(footer,"Отменить ввод",_cancel_binding)
	cancel_binding.hide()
	_control_button(footer,"Сбросить привязки",_reset_bindings)
	_control_button(footer,"Назад",close)

func _control_button(container: Container, title: String, action: Callable) -> Button:
	var control := Button.new()
	control.text = title
	control.custom_minimum_size.y = 36
	container.add_child(control)
	control.pressed.connect(action)
	return control

func _apply_sensitivity() -> void:
	var result: int = options.apply_sensitivity(sensitivity_sliders.hip.value/100.0,sensitivity_sliders.ads.value/100.0)
	controls_status.text = "Чувствительность сохранена." if result==OK else "Не удалось сохранить чувствительность."

func _refresh_bindings() -> void:
	for action: String in binding_buttons:
		var pair: Array = controls.bindings[action]
		for slot in 2:
			var button: Button = binding_buttons[action][slot]
			button.text = CONTROLS.key_name(pair[slot])
			if pair==[0,0] and slot==0 and CONTROLS.ACTIONS[action].size()>2:
				button.text = "%s дважды" % CONTROLS.caption("core_grab") if action=="core_kick" else "%s в спринте" % CONTROLS.caption("core_crouch")
				button.tooltip_text = CONTROLS.ACTIONS[action][2]
			else: button.tooltip_text = button.text

func _start_binding(action: String, slot: int) -> void:
	capture_action = action
	capture_slot = slot
	capture_modifier = 0
	cancel_binding.show()
	binding_status.text = "Назначение для «%s». Нажмите клавишу или кнопку мыши." % CONTROLS.ACTIONS[action][0]

func _cancel_binding() -> void:
	capture_action = ""
	capture_modifier = 0
	cancel_binding.hide()
	binding_status.text = "Выберите ячейку, чтобы поменять привязку."

func _assign_binding(action: String, slot: int, code: int) -> void:
	_cancel_binding()
	var conflict: String = controls.conflict(action,code)
	if not conflict.is_empty():
		binding_status.text = "Эта кнопка уже назначена действию «%s»." % conflict
		return
	var result: int = controls.set_binding(action,slot,code)
	binding_status.text = "Привязка сохранена." if result==OK else ("Для паузы нужна хотя бы одна кнопка." if result==ERR_INVALID_PARAMETER else "Не удалось сохранить привязку.")
	_refresh_bindings()

func _reset_bindings() -> void:
	_cancel_binding()
	binding_status.text = "Стандартные привязки восстановлены." if controls.reset_all()==OK else "Не удалось сохранить привязки."
	_refresh_bindings()

func _sensitivity_row(box: VBoxContainer,text: String,key: String) -> void:
	var row := HBoxContainer.new()
	row.custom_minimum_size.y = 40
	row.add_theme_constant_override("separation",12)
	box.add_child(row)
	var label := Label.new()
	label.text = text
	label.custom_minimum_size.x = 200
	label.add_theme_font_size_override("font_size",18)
	row.add_child(label)
	var slider := HSlider.new()
	slider.min_value = 10; slider.max_value = 300; slider.step = 1
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(slider)
	var number := SpinBox.new()
	number.min_value = 10; number.max_value = 300; number.step = 1
	number.suffix = "%"
	number.custom_minimum_size.x = 115
	row.add_child(number)
	slider.value_changed.connect(func(value: float): number.set_value_no_signal(value))
	number.value_changed.connect(func(value: float): slider.set_value_no_signal(value))
	sensitivity_sliders[key] = slider
	sensitivity_numbers[key] = number

func refresh() -> void:
	if not choices.has(options.resolution):
		choices.append(options.resolution)
		resolution_selector.add_item("%d × %d" % [options.resolution.x,options.resolution.y])
	resolution_selector.select(choices.find(options.resolution))
	fullscreen_toggle.set_pressed_no_signal(options.fullscreen)
	fps_number.set_value_no_signal(options.fps_limit)
	fps_counter_toggle.set_pressed_no_signal(options.show_fps)
	for key in ["hip","ads"]:
		var value: float = options.aim_sensitivity(key == "ads")*100.0
		sensitivity_sliders[key].set_value_no_signal(value)
		sensitivity_numbers[key].set_value_no_signal(value)
	hud_color_button.color=options.hud_color
	hud_brightness_slider.set_value_no_signal(options.hud_brightness*100.0)
	hud_brightness_number.set_value_no_signal(options.hud_brightness*100.0)
	backdrop_toggle.set_pressed_no_signal(options.hud_backdrop_enabled)
	backdrop_color_button.color=options.hud_backdrop_color
	backdrop_opacity_slider.set_value_no_signal(options.hud_backdrop_opacity*100.0)
	backdrop_opacity_number.set_value_no_signal(options.hud_backdrop_opacity*100.0)
	ammo_icons_toggle.set_pressed_no_signal(options.hud_ammo_icons)
	ammo_total_toggle.set_pressed_no_signal(options.hud_ammo_total)
	ammo_seconds_number.set_value_no_signal(options.hud_ammo_seconds)
	interface_status.text=""
	_update_preview()
	status.text = "Выбор сохраняется для следующих запусков."
	controls_status.text = ""
	_cancel_binding()
	_refresh_bindings()

func open() -> void:
	refresh()
	show()
	if apply_button.is_visible_in_tree(): apply_button.grab_focus()
	else: tabs.grab_focus()

func close() -> void:
	_cancel_binding()
	hide()
	closed.emit()

func _apply() -> void:
	var result: int = options.apply_preferences(choices[resolution_selector.selected],fullscreen_toggle.button_pressed,options.hip_sensitivity,options.ads_sensitivity,int(fps_number.value),fps_counter_toggle.button_pressed)
	status.text = "Применено и сохранено." if result == OK else "Применено, но сохранить не удалось (%d)." % result

func _input(event: InputEvent) -> void:
	if not is_visible_in_tree(): return
	if not capture_action.is_empty():
		if event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT and cancel_binding.get_global_rect().has_point(event.position): return
		var code := CONTROLS.code_for(event)
		if code==0: return
		get_viewport().set_input_as_handled()
		var physical := code & ~CONTROLS.MODIFIERS
		if event is InputEventKey and physical in [KEY_SHIFT,KEY_ALT,KEY_CTRL,KEY_META]:
			if event.is_pressed() and not event.is_echo(): capture_modifier = physical
			elif not event.is_pressed() and capture_modifier==physical: _assign_binding(capture_action,capture_slot,physical)
		elif event.is_pressed() and not event.is_echo():
			_assign_binding(capture_action,capture_slot,code)
		return
	if resolution_selector and resolution_selector.get_popup().visible: return
	if event.is_action_pressed("core_pause"):
		close()
		get_viewport().set_input_as_handled()
