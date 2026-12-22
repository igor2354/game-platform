extends "res://scripts/core/polygon_3d.gd"

var briefing := Label.new()
var checkpoint := 0
var finished := false
var departed := false
var exit_speed := 0.0
var cruise := 0.0

func campaign_controls_locked() -> bool:
	return finished

func update_camera(dt: float) -> void:
	if not finished: super.update_camera(dt)

func _process(dt: float) -> void:
	super._process(dt)
	if finished:
		player.set_physics_process(false)
		map_button.hide()

func leave_course(dt: float) -> void:
	if departed: return
	player.physics_previous = player.position
	exit_speed = move_toward(exit_speed,cruise,dt*maxf(1.0,cruise*.65))
	player.velocity = Vector3(exit_speed,-.6,0)
	player.facing = 1.0
	player.sprinting = true
	player.move_and_slide()
	player.mode = "run"
	player.visual_mode = "run"
	player.phase = fposmod(player.phase+exit_speed*dt/(190.0*2.85/geometry.U*player.model.scale.x),1)
	player.visual_phase = player.phase
	var screen_x := camera.unproject_position(player.position+Vector3.UP).x
	if screen_x>get_viewport().get_visible_rect().size.x*1.1 or player.position.x>225:
		departed = true
		player.velocity = Vector3.ZERO
		player.hide()
		combat.hide()
		briefing.text = "ЗАЧЁТ   /   Допуск к вылазке получен\nПовторов — %d     ·     %s — меню"%[respawns,CONTROLS.caption("core_pause")]

var previous_hint := -1

func _ready() -> void:
	super._ready()
	for actor in combat.targets+combat.enemies: actor.queue_free()
	combat.targets.clear()
	combat.enemies.clear()
	var layer := CanvasLayer.new()
	layer.layer = 9
	add_child(layer)
	layer.add_child(briefing)
	game_hud.attach("objective","Задача",briefing)
	briefing.set_anchors_preset(Control.PRESET_CENTER_TOP)
	briefing.offset_left = -380
	briefing.offset_right = 380
	briefing.offset_top = 68
	briefing.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	briefing.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	briefing.mouse_filter = Control.MOUSE_FILTER_IGNORE
	briefing.add_theme_color_override("font_color",Color("ffdc99"))
	briefing.add_theme_constant_override("outline_size",6)
	briefing.add_theme_font_size_override("font_size",19)
	CONTROLS.access(get_tree()).changed.connect(func(): previous_hint = -1)

func _restart_level() -> void:
	if player.health>0:
		super._restart_level()
		return
	resume_game()
	player.reset()
	combat.reset_test_world()
	respawns += 1
	camera_initialized = false
	update_camera(1.0)

func _physics_process(dt: float) -> void:
	briefing.visible = not paused and player.health>0 and not developer.developer_mode.enabled and not game_hud.editing
	if paused or player.health<=0: return
	if finished:
		leave_course(dt)
		return
	var pos: Vector3 = player.position
	if pos.y<geometry.PIT:
		player.set_current_health(0)
		return
	for gap in geometry.GAPS:
		if pos.x>gap.x and pos.x<gap.y and pos.y<(1.0 if gap.x<100 else -2.0):
			player.set_current_health(0)
			return
	var current := 0
	for i in geometry.STATIONS.size():
		var marker: Array = geometry.STATIONS[i]
		if pos.x<marker[0]: break
		current = i
		if i==checkpoint+1 and (i==10 or pos.x<marker[0]+2) and pos.y>=marker[1]-.15 and (i<10 or player.is_on_floor()):
			checkpoint = i
			geometry.spawn_point = geometry.at(marker[0],marker[1])
			finished = i==geometry.STATIONS.size()-1
			if finished:
				player.set_physics_process(false)
				player.slide_left = 0
				player.dash_left = 0
				player.posture(false)
				exit_speed = clampf(player.velocity.x,1.8,8.0)
				cruise = exit_speed*.76
				briefing.text = "ФИНИШ   /   Проверка завершена"
				return
	var hint := current
	if pos.x>=46 and pos.x<51: hint = 11
	elif pos.x>=51 and pos.x<58: hint = 12
	elif pos.x>=121 and pos.x<129: hint = 13
	elif pos.x>=164 and pos.x<176: hint = 14
	elif pos.x>=129 and pos.x<132: hint = 16
	elif pos.x>=132 and pos.x<150 and pos.y>1.8: hint = 17
	elif pos.x<0: hint = 18
	if current==10 and not finished: hint = 15
	if hint==previous_hint: return
	previous_hint = hint
	var jump := CONTROLS.caption("core_jump")
	var right := CONTROLS.caption("core_right")
	var sprint := CONTROLS.caption("core_sprint")
	var lines := [
		"Проверка перед вылазкой. Пройди все отметки. Шаг — %s, бег — %s."%[CONTROLS.caption("core_walk"),right],
		"Сравни разгон на подъёме и торможение на спуске.",
		"Разгонись с %s или нажми %s перед барьером."%[sprint,jump],
		"У перекладин удерживай %s, наверху двигайся вправо."%CONTROLS.caption("core_up"),
		"Красные края — смертельный обрыв. Разгон %s, прыжок %s."%[sprint,jump],
		"Спуск по маршу — %s. Для подъёма иди обратно."%right,
		"Мокрый настил. Отпусти направление и проверь тормозной путь.",
		"Грязь, брод и топь. Сравни сопротивление на разной глубине.",
		"На глубине плыви вправо. Отпусти направление, чтобы держаться на воде.",
		"Без подсказок. Преодолей барьер, разрыв и стенку.",
		"Зачёт. Допуск к вылазке получен. Повторов — %d."%respawns,
		"Под балкой — приседание %s. Для подката нажми %s в спринте."%[CONTROLS.caption("core_crouch"),CONTROLS.caption("core_slide") if CONTROLS.has_binding("core_slide") else CONTROLS.caption("core_crouch")],
		"Удерживай %s у края стенки для захвата и подтягивания."%jump,
		"Масло. Начинай тормозить заранее.",
		"Илистый канал. Гребки медленнее, на отмели снова иди пешком.",
		"Пропущена отметка — "+geometry.STATIONS[mini(checkpoint+1,10)][2],
		"Выбор маршрута. Иди прямо в брод или поднимись на настил по лестнице.",
		"Перепрыгни разрывы. В конце спустись по лестнице или спрыгни.",
		"Свободная практика. Захват — %s. Проверь перемещение грузов."%CONTROLS.caption("core_grab")
	]
	briefing.text = "%02d   /   %s\n%s"%[current+1,geometry.STATIONS[current][2],lines[hint]]
