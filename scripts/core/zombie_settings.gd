class_name CoreZombieSettings
extends Resource

const SAVE_PATH := "user://core_zombie.cfg"
const SWITCHES := [
	["ammo_rescue","Запасной труп с патронами","Облики и лут","При полном расходе боезапаса создаёт одну находку за пределами кадра."],
	["ledge_climb_enabled","Забираться на уступы","Движение","Медленный подъём на невысокие неподвижные препятствия."],
	["ledge_pull_enabled","Стаскивать с уступа","Сбрасывание","Зомби тянется к ногам игрока на краю."],
	["leg_crawl_enabled","Ползание после ранения","Ползание","При травме ноги зомби может окончательно потерять способность ходить, даже если нога цела."],
	["zombie_steps_enabled","Звуки движения зомби","Бой","Шаги и шорох при ползании."],
	["classes_enabled","Классы зомби в 3D","Классы","Применяется при создании и сбросе врага. Без классов у всех 100 HP и базовая походка."],
	["second_wind_enabled","Повторный подъём в 3D","Попадания","Один шанс пережить смертельное попадание. Лежащего можно добить."],
	["impact_slow_enabled","Задержка шага в 3D","Попадания","Короткое замедление при попадании."],
	["zombie_voice_enabled","Голос зомби в 3D","Бой","Рычание при обнаружении, реакции на ранения и падение."],
	["vision_enabled","Замечать игрока зрением","Зрение","Выключение прекращает зрительное преследование. Слух и попадания остаются независимыми."],
	["hearing_enabled","Слышать игрока","Слух","Выключение очищает память шума и прекращает его поиск. Зрение и попадания остаются независимыми."],
	["movement_enabled","Двигаться самостоятельно","Движение","Выключает патруль, погоню и поиск, включая ползание. Обнаружение и атаки продолжают работать; гравитация и внешние толчки сохраняются."],
	["combat_enabled","Атаковать в ближнем бою","Бой","Выключение отменяет текущий замах и новые удары. Сбрасывание игрока настраивается отдельно."],
	["crawl_enabled","Ползать при потере ноги","Ползание","Выключает самостоятельное ползание. Зомби остаётся лежать, но может замечать и атаковать игрока. Для ползания также нужно включить движение."],
	["shove_enabled","Сбрасывать игрока","Сбрасывание","Выключение отменяет подготовку сбрасывания. Обычная ближняя атака настраивается отдельно."],
	["hit_pose_enabled","Отклик тела в 3D","Попадания","Короткое движение при попадании без остановки атаки или движения."],
	["damage_reaction_enabled","Реагировать на попадания игрока","Попадания","Выключает реакцию ИИ на попадания. Урон и потеря конечностей продолжают работать."],
	["stun_enabled","Поддаваться ошеломлению","Ошеломление","Дэш сквозь зомби прерывает его действия. Выключение сразу снимает ошеломление; остальные настройки сохраняются."],
	["lighting_enabled","Освещение влияет на зрение","Освещение","В помещении темнота сокращает дальность и угол зрения. Слух, контакт и память цели сохраняются. Выключение убирает затемнение и влияние света без ремонта лампы."]
]
@export var vision_enabled := true
@export var hearing_enabled := true
@export var movement_enabled := true
@export var combat_enabled := true
@export var crawl_enabled := true
@export var shove_enabled := true
@export var ledge_climb_enabled := true
@export var ledge_pull_enabled := true
@export var ledge_height := 1.44
@export var ledge_speed := .92
@export var ledge_reach := .84
@export var stun_enabled := true
@export var lighting_enabled := true
const PARAMS := [
	["leg_crawl_chance","Шанс перейти на ползание",0.0,1.0,.05,"доля","Ползание"],
	["twitch_chance","Шанс шевельнуться при падении",0.0,1.0,.05,"доля","Попадания"],
	["zombie_steps_db","Громкость шагов",-45.0,0.0,1.0,"дБ","Бой"],
	["idle_interval","Интервал голоса в ожидании",2.0,40.0,.5,"с","Бой"],
	["patrol_interval","Интервал голоса в патруле",1.0,30.0,.5,"с","Бой"],
	["chase_interval","Интервал голоса в погоне",1.0,15.0,.25,"с","Бой"],
	["walker_hp","Ходок · здоровье",1.0,1000.0,1.0,"HP","Классы"],
	["frail_hp","Дряхлый · здоровье",1.0,1000.0,1.0,"HP","Классы"],
	["fresh_hp","Хмырь · здоровье",1.0,1000.0,1.0,"HP","Классы"],
	["walker_speed","Ходок · скорость",.2,3.0,.05,"×","Классы"],
	["frail_speed","Дряхлый · скорость",.2,3.0,.05,"×","Классы"],
	["fresh_speed","Хмырь · скорость",.2,3.0,.05,"×","Классы"],
	["rural0_weight","Сельский 1 · вес",0,10,.1,"×","Облики и лут"],
	["rural1_weight","Сельская 2 · вес",0,10,.1,"×","Облики и лут"],
	["rural2_weight","Сельский 3 · вес",0,10,.1,"×","Облики и лут"],
	["rural3_weight","Сельский 4 · вес",0,10,.1,"×","Облики и лут"],
	["army0_weight","Солдат · вес",0,10,.1,"×","Облики и лут"],
	["army1_weight","Медик · вес",0,10,.1,"×","Облики и лут"],
	["army2_weight","Радист 1-2 · вес",0,10,.1,"×","Облики и лут"],
	["army3_weight","Радист 1 · вес",0,10,.1,"×","Облики и лут"],
	["military_skin","Солдат в военной зоне",0,100,1,"%","Облики и лут"],
	["civil_skin","Сельский в деревне",0,100,1,"%","Облики и лут"],
	["neutral_skin","Солдат вне зоны",0,100,1,"%","Облики и лут"],
	["head_crit","Крит в голову",0,100,1,"%","Попадания"],
	["body_crit","Крит в корпус",0,100,1,"%","Попадания"],
	["head_return","Подъём после попадания в голову",0,100,1,"%","Попадания"],
	["search_grab","Захват при обыске",0,100,1,"%","Облики и лут"],
	["equipped_ammo","Приоритет патронов слотов",0,100,1,"%","Облики и лут"],
	["soldier_gun","Оружие · солдат",0,100,1,"%","Облики и лут"],
	["soldier_rounds","Патроны · солдат",0,100,1,"%","Облики и лут"],
	["carrier_gun","Оружие · с рюкзаком",0,100,1,"%","Облики и лут"],
	["carrier_rounds","Патроны · с рюкзаком",0,100,1,"%","Облики и лут"],
	["farmer_rounds","Патроны · сельский",0,100,1,"%","Облики и лут"],
	["valuable_drop","Ценность в карманах",0,100,1,"%","Облики и лут"],
	["body_return","Подъём после попадания в тело",0,100,1,"%","Попадания"],
	["second_wind_delay","До подъёма",1.0,15.0,.25,"с","Попадания"],
	["second_wind_health","Здоровье после подъёма",.05,1.0,.05,"доля","Попадания"],
	["impact_slow_time","Задержка шага",.1,2.0,.05,"с","Попадания"],
	["impact_slow_factor","Скорость после удара",0.0,1.0,.05,"×","Попадания"],
	["zombie_voice_db","Громкость голоса",-40.0,0.0,1.0,"дБ","Бой"],
	["detection_range","Дальность обнаружения",32.0,1200.0,1.0,"px","Зрение"],
	["vision_angle","Угол обзора перед собой",20.0,180.0,5.0,"°","Зрение"],
	["vision_offset_x","Смещение конуса · X",-120.0,120.0,1.0,"px","Зрение"],
	["forget_range","Дальность удержания цели",32.0,1600.0,1.0,"px","Зрение"],
	["lose_sight_delay","Время до потери цели",.1,10.0,.1,"с","Зрение"],
	["hearing_range","Радиус слуха · 360°",0.0,800.0,1.0,"px","Слух"],
	["shot_noise_multiplier","Шум выстрела",0.0,10.0,.1,"×","Слух"],
	["movement_noise_multiplier","Шум движения",0.0,3.0,.05,"×","Слух"],
	["noise_occlusion_multiplier","Слышимость через преграду",0.0,1.0,.05,"×","Слух"],
	["noise_memory_time","Память услышанного шума",.1,15.0,.1,"с","Слух"],
	["patrol_radius","Радиус патруля от старта",32.0,600.0,1.0,"px","Движение"],
	["patrol_speed","Скорость патруля и возврата",10.0,240.0,1.0,"px/с","Движение"],
	["chase_speed","Скорость преследования",10.0,320.0,1.0,"px/с","Движение"],
	["crawl_speed","Скорость на ровной поверхности",0.0,100.0,1.0,"px/с","Ползание"],
	["crawl_max_angle","Допустимый угол склона",0.0,60.0,1.0,"°","Ползание"],
	["crawl_uphill_multiplier","Скорость вверх",.1,2.0,.05,"×","Ползание"],
	["crawl_downhill_multiplier","Скорость вниз",.1,2.0,.05,"×","Ползание"],
	["crawl_step_height","Высота небольшой ступени",0.0,24.0,1.0,"px","Ползание"],
	["attack_range","Дальность удара",30.0,120.0,1.0,"px","Бой"],
	["attack_damage","Урон удара двумя руками",1.0,100.0,1.0,"HP","Бой"],
	["attack_windup","Время замаха",.1,2.0,.05,"с","Бой"],
	["attack_recovery","Восстановление после удара",.2,3.0,.05,"с","Бой"],
	["shove_delay","Задержка сбрасывания",.15,1.5,.05,"с","Сбрасывание"],
	["ledge_reach","Досягаемость на уступе",.4,1.1,.02,"м","Сбрасывание"],
	["ledge_height","Высота уступа",.4,1.45,.02,"м","Движение"],
	["ledge_speed","Скорость подъёма на уступ",.3,1.6,.02,"м/с","Движение"],
	["shove_speed","Толчок в сторону",100.0,600.0,10.0,"px/с","Сбрасывание"],
	["shove_lift","Толчок вверх",80.0,360.0,10.0,"px/с","Сбрасывание"],
	["shove_damage","Урон при сбрасывании",0.0,100.0,1.0,"HP","Сбрасывание"],
	["shove_cooldown","Перерыв между толчками",.4,3.0,.1,"с","Сбрасывание"],
	["hit_pose_angle","Отклонение тела",1.0,20.0,.5,"°","Попадания"],
	["hit_pose_duration","Возврат в позу",.08,.5,.01,"с","Попадания"],
	["damage_memory_time","Память источника урона",.1,15.0,.1,"с","Попадания"],
	["damage_chase_multiplier","Скорость к источнику урона",.1,3.0,.05,"×","Попадания"],
	["dash_stun_duration","Ошеломление от дэша",.1,10.0,.1,"с","Ошеломление"],
	["dark_vision_range","Дальность зрения в темноте",.05,1.0,.01,"×","Освещение"],
	["dark_vision_angle","Угол зрения в темноте",.1,1.0,.01,"×","Освещение"],
	["lamp_health","Прочность лампы",1.0,300.0,1.0,"HP","Освещение"],
	["lamp_radius","Радиус света лампы",80.0,1800.0,10.0,"px","Освещение"],
	["lamp_intensity","Яркость лампы",0.0,2.0,.01,"×","Освещение"],
	["indoor_ambient","Фоновый свет помещения",0.0,1.0,.01,"×","Освещение"]
]
@export var detection_range := 360.0
@export var vision_angle := 120.0
@export var vision_offset_x := 0.0
@export var forget_range := 540.0
@export var lose_sight_delay := 1.5
@export var hearing_range := 180.0
@export var shot_noise_multiplier := 4.0
@export var movement_noise_multiplier := 1.0
@export var noise_occlusion_multiplier := .5
@export var noise_memory_time := 5.0
@export var patrol_radius := 180.0
@export var patrol_speed := 55.0
@export var classes_enabled := true
@export var walker_hp := 60.0
@export var frail_hp := 100.0
@export var fresh_hp := 180.0
@export var walker_speed := .60
@export var frail_speed := 1.0
@export var fresh_speed := 1.95
@export var chase_speed := 105.0
@export var crawl_speed := 22.0
@export var crawl_max_angle := 45.0
@export var crawl_uphill_multiplier := .65
@export var crawl_downhill_multiplier := 1.15
@export var crawl_step_height := 12.0
@export var attack_range := 58.0
@export var attack_damage := 15.0
@export var attack_windup := .4
@export var attack_recovery := .8
@export var shove_delay := .45
@export var shove_speed := 260.0
@export var shove_lift := 180.0
@export var shove_damage := 10.0
@export var shove_cooldown := 1.2
@export var second_wind_enabled := true
@export var leg_crawl_enabled := true
@export var leg_crawl_chance := .35
@export var twitch_chance := .25
@export var zombie_steps_enabled := true
@export var zombie_steps_db := -14.0
@export var idle_interval := 16.0
@export var patrol_interval := 7.0
@export var chase_interval := 3.0
@export var ammo_rescue := true
@export var military_skin := 85.0
@export var civil_skin := 85.0
@export var neutral_skin := 30.0
@export var head_crit := 32.0
@export var body_crit := 4.0
@export var head_return := 12.0
@export var search_grab := 55.0
@export var equipped_ammo := 70.0
@export var soldier_gun := 12.0
@export var soldier_rounds := 48.0
@export var carrier_gun := 4.0
@export var carrier_rounds := 19.0
@export var farmer_rounds := 4.0
@export var valuable_drop := 8.0
@export var second_wind_chance := .3
var body_return: float:
	get: return second_wind_chance*100
	set(value): second_wind_chance = value*.01
@export var rural0_weight := 1.0
@export var rural1_weight := 1.0
@export var rural2_weight := 1.0
@export var rural3_weight := 1.0
@export var army0_weight := 1.0
@export var army1_weight := 1.0
@export var army2_weight := 1.0
@export var army3_weight := 1.0
@export var second_wind_delay := 4.0
@export var second_wind_health := .25
@export var impact_slow_enabled := true
@export var impact_slow_time := .48
@export var impact_slow_factor := .27
@export var zombie_voice_enabled := true
@export var zombie_voice_db := -10.0
@export var hit_pose_enabled := true
@export var hit_pose_angle := 11.0
@export var hit_pose_duration := .22
@export var damage_reaction_enabled := true
@export var damage_memory_time := 1.5
@export var damage_chase_multiplier := 1.0
@export var dash_stun_duration := 1.5
@export var dark_vision_range := .25
@export var dark_vision_angle := .65
@export var lamp_health := 25.0
@export var lamp_radius := 680.0
@export var lamp_intensity := 1.0
@export var indoor_ambient := 0.0

func as_dictionary() -> Dictionary:
	var values := {}
	for entry in SWITCHES: values[entry[0]] = get(entry[0])
	for param in PARAMS: values[param[0]] = get(param[0])
	return values
func crawl_slope_multiplier(angle: float,uphill: bool) -> float:
	if angle < .01: return 1.0
	var weight := clampf(angle/maxf(.01,crawl_max_angle),0,1)
	return lerpf(1.0,crawl_uphill_multiplier if uphill else crawl_downhill_multiplier,weight)
func pick_look(military:bool) -> String:
	var prefix := "army" if military else "rural"
	var weights := PackedFloat32Array()
	for i in 4: weights.append(get(prefix+str(i)+"_weight"))
	if weights==PackedFloat32Array([0,0,0,0]): return prefix+str(randi_range(0,3))
	return prefix+str(RandomNumberGenerator.new().rand_weighted(weights))

func apply_values(values: Dictionary) -> void:
	if not values.has("body_return") and values.has("second_wind_chance"):
		second_wind_chance = clampf(float(values.second_wind_chance),0,1)
	for param in PARAMS:
		var value = values.get(param[0],get(param[0]))
		if (value is float or value is int) and is_finite(float(value)):
			set(param[0],clampf(float(value),float(param[2]),float(param[3])))
	forget_range = maxf(detection_range,forget_range)
	for entry in SWITCHES:
		if values.get(entry[0]) is bool: set(entry[0],values[entry[0]])
func set_parameter(key: String,value: float) -> void:
	if not is_finite(value): return
	for param in PARAMS:
		if param[0] == key:
			apply_values({key:snappedf(value,float(param[4]))})
			return
func save_saved(path := SAVE_PATH) -> Error:
	var config := ConfigFile.new()
	for key in as_dictionary(): config.set_value("zombie",key,get(key))
	return config.save(path)
func load_saved(path := SAVE_PATH) -> Error:
	var config := ConfigFile.new()
	var result := config.load(path)
	if result != OK: return result
	if config.has_section_key("zombie","second_wind_chance") and not config.has_section_key("zombie","body_return"):
		second_wind_chance = clampf(float(config.get_value("zombie","second_wind_chance")),0,1)
	var values := {}
	for key in as_dictionary(): values[key] = config.get_value("zombie",key,get(key))
	apply_values(values)
	return OK
func as_text() -> String:
	var lines := PackedStringArray()
	for key in as_dictionary(): lines.append("%s = %s" % [key,str(get(key))])
	return "\n".join(lines)
