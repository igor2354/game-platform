class_name CoreMovementSettings
extends Resource

const SAVE_PATH := "user://core_movement.cfg"
# Version 2 values are world units at the approved Sofia baseline (new 1.00x).
@export var scale_basis_version := 2
@export var parkour_basis_version := 2
const MANUAL_PARKOUR_KEYS := ["parkour_reach","parkour_ledge_height","parkour_vault_height","parkour_vault_width","parkour_clearance","parkour_drop_limit"]
const RIG_DURATION_KEYS := ["parkour_mantle_time","parkour_vault_time"]
const LOCAL_GEOMETRY_KEYS := ["crouch_height","slide_height","push_hand_height","push_hand_spacing"]
const SCALED_MOTION_KEYS := ["run_speed","sprint_speed","slow_walk_speed","jump_speed",
	"jump_cut_speed","gravity","fall_speed","dash_speed","climb_speed","ladder_snap_speed",
	"push_speed","acceleration","braking","air_acceleration","slow_walk_acceleration",
	"slow_walk_braking","slow_walk_air_acceleration","slide_braking","slide_min_speed",
	"slide_damage_min_speed","slide_knockdown_min_speed"]
const SWITCHES := [
	["field_medic","Навык полевого медика","Инвентарь","С опытом можно идти при перевязке. Выключение сохраняет опыт."],
	["pack_learning","Навык осмотра","Инвентарь","Ускоряет повторный краткий осмотр. Опыт сохраняется при отключении."],
	["pack_sort_timer","Время укладки","Инвентарь","Отключите для мгновенной сортировки."],
	["slip_enabled","Скользкие покрытия","Среда 3D","Снижает сцепление при разгоне и торможении."],
	["wade_enabled","Вязкость и брод","Среда 3D","Сопротивление зависит от погружения и состава."],
	["swim_enabled","Плавание","Среда 3D","Удержание на поверхности в глубине."],
	["terra_bake_enabled","Запекать осевшие обломки","Терраформинг","Контакт с тем же материалом, сохранение формы/полостей, повторное разрушение и падение без опоры. Выключение сохраняет готовые завалы."],
	["terra_fracture_enabled","Надлом под весом","Терраформинг","Тонкие перегруженные соединения ломаются. Независимо от отделения полностью оторванных частей; параметры сохраняются при выключении."],
	["terra_explosions_enabled","Разрушение окружения взрывами","Терраформинг","Отдельно от пуль; выключение сохраняет уже сделанные разрушения."],
	["terra_visuals_enabled","Пыль и сколы окружения","Частицы и эффекты","Выбросы материала от пуль и взрывов, включая неразрушаемые поверхности."],
	["casing_smoke_enabled","Дымок от вылета гильз","Частицы и эффекты","Короткий дымовой след после выброса гильзы."],
	["muzzle_smoke_enabled","Дым из ствола","Частицы и эффекты","Струя при состоявшемся выстреле."],
	["muzzle_residual_enabled","Остаточный дым из ствола","Частицы и эффекты","Тонкая струйка после нескольких магазинов стрельбы с короткими паузами."],
	["sole_effects_enabled","Контакт подошв с поверхностью","Частицы и эффекты","Пыль при торможении и приземлении, следы на размеченной грязи и мокром полу."],
	["grenade_sprites_enabled","Анимация взрыва гранаты","Частицы и эффекты","Использовать покадровые эффекты гранаты."],
	["terra_collapse_enabled","Физическое отделение без опоры","Терраформинг","Изолированные участки падают и сохраняются как физические тела."],
	["terra_bullets_enabled","Разрушение грунта пулями","Терраформинг","Локальное накопление повреждений от попаданий; выключение сохраняет отверстия."],
	["shovel_enabled","Лопата включена","Лопата","Разрешает применять выданную окопную лопату."],
	["terra_enabled","Терраформинг включён","Терраформинг","Выключение сохраняет разрушенный грунт."],
	["stairs_enabled", "Обычные лестницы", "Маршевые лестницы", "A/D + W для входа вверх, A/D + S вниз. На марше A/D; отпускание останавливает."],
	["parkour_hold_move_enabled","Подъём при удержании Пробела и движения","Паркур","Цепочка подъёмов в сторону движения, без повторного нажатия."],
	["parkour_enabled", "Паркур включён", "Паркур", "Лицом к краю удерживайте пробел для хвата. Повторное нажатие — подъём, C — прервать. Низкое узкое препятствие преодолевается сразу."],
	["prop_hop_enabled","Прыжок через низкие предметы","Паркур","По прыжку София подбирает ноги над низким ящиком или бочкой. При автопаркуре сохраняется опора рукой."],
	["sprint_auto_parkour_enabled", "Автопаркур при спринте", "Паркур", "Shift + движение: автоматически преодолевать препятствия от колена до груди. Размеры считаются относительно роста героя; C — прервать."],
	["run_enabled", "Бег включён", "Бег", "Отключает обычный бег. Ходьба, приседание, спринт и специальные действия включаются отдельно."],
	["jump_enabled", "Прыжок включён", "Прыжок", "Запрещает новые прыжки; гравитация и уже начатый полёт сохраняются."],
	["dash_enabled", "Дэш включён", "Дэш", "Запрещает новые дэши и завершает текущий с безопасным восстановлением коллизий."],
	["ladder_enabled", "Лестницы включены", "Лестница", "Отключает захват лестниц; герой отпускает уже захваченную лестницу."],
	["ladder_sprint_enabled", "Ускорение на лестнице", "Лестница", "Shift ускоряет лазание и расходует общий запас выносливости в 3D."],
	["slopes_enabled", "Влияние склонов на скорость", "Склоны", "Отключает замедление вверх и ускорение вниз. Форма поверхности и настройки дэша сохраняются."],
	["crouch_enabled", "Приседание включено", "Приседание", "Отключает приседание; под низким потолком герой встанет только при достаточном месте."],
	["sprint_enabled", "Спринт включён", "Спринт", "Отключает спринт и расход его запаса. Обычное движение сохраняется."],
	["slide_enabled", "Подкат включён", "Подкат", "Отключает подкат, его урон и сбивание. Приседание включается отдельно."],
	["walk_enabled", "Медленная ходьба включена", "Ходьба", "Отключает режим Ctrl, оставляя обычный бег и другие способы движения."],
	["backward_enabled", "Замедление движения задом", "Движение задом", "Выключено: движение задом имеет полный темп выбранного способа передвижения."],
	["acceleration_enabled", "Плавность разгона включена", "Разгон", "Выключено: прежний линейный разгон, без сглаживания. Значения ускорения и торможения сохраняются."],
	["health_enabled", "Получать урон", "Здоровье", "Выключено: входящий урон не уменьшает HP. Ручное изменение HP, лечение и отдельное бессмертие остаются доступны."],
	["fall_damage_enabled", "Урон от падения", "Здоровье", "В 3D приземление после быстрого падения отнимает HP."],
	["push_enabled", "Захват и перемещение включены", "Толкание", "G — взять/отпустить предмет; A/D — толкать и тянуть. Выключение освобождает руки; гравитация и импульсы пуль сохраняются."],
	["kick_charge_enabled", "Зарядка пинка", "Толкание", "Удерживайте G или назначенную кнопку пинка, отпустите для удара."],
	["kick_3d_enabled", "Пинок 3D включён", "Толкание", "Быстрое двойное G отталкивает противника или предмет."],
	["idle_breathing_enabled", "Дыхание в стойке", "Анимация героя", "Вдох и выдох на месте: грудь, плечи и оружие. Выключение сразу возвращает прежнюю стойку."],
	["idle_weight_shift_enabled", "Перенос веса в стойке", "Анимация героя", "На месте таз раз в несколько секунд плавно переходит к одной ноге и обратно. Стопы не сдвигаются."],
	["idle_sway_enabled", "Мелкие движения корпуса", "Анимация героя", "Медленное неровное покачивание груди и плеч на месте. Направление ствола не меняется."],
	["head_look_enabled", "Взгляд за прицелом", "Анимация героя", "С оружием голова и шея с задержкой поворачиваются вверх-вниз за прицелом. В прицеливании (ПКМ) голову ведёт прицел."]
]
@export var parkour_hold_move_enabled := true
@export var parkour_enabled := true
@export var prop_hop_enabled := true
@export var stairs_enabled := true
@export var shovel_enabled := true
@export var shovel_reach := 265.0
@export var shovel_area := 100.0
@export var shovel_width := 80.0
@export var shovel_depth := 37.0
@export var shovel_cycle := .62
@export var shovel_noise := .65
@export var shovel_volume := -18.0
@export var terra_enabled := true
@export var terra_explosions_enabled := true
@export var terra_visuals_enabled := true
@export var casing_smoke_enabled := true
@export var casing_smoke_opacity := 0.72
@export var casing_smoke_size := 1.35
@export var casing_smoke_duration := 0.24
@export var muzzle_smoke_enabled := true
@export var muzzle_residual_enabled := true
@export var muzzle_smoke_size := 1.0
@export var muzzle_smoke_opacity := 0.46
@export var muzzle_smoke_duration := 0.52
@export var muzzle_smoke_rise := 28.0
@export var muzzle_smoke_drift := 9.0
@export var muzzle_smoke_speed := 82.0
@export var muzzle_smoke_length := 18.0
@export var muzzle_smoke_spread := 9.0
@export var muzzle_smoke_heat := 0.31
@export var muzzle_smoke_cooling := 0.72
@export var muzzle_smoke_threshold := 0.4
@export var muzzle_smoke_rate := 9.0
@export var muzzle_residual_magazines := 2.0
@export var muzzle_residual_seconds := 10.0
@export var sole_effects_enabled := true
@export var sole_effects_size := 1.0
@export var sole_effects_opacity := 0.75
@export var muzzle_smoke_stg44 := 1.0
@export var muzzle_smoke_mp40 := 1.0
@export var muzzle_smoke_svt := 1.0
@export var muzzle_smoke_m1911 := 1.0
@export var surface_chip_size := 2.0
@export var surface_dust_size := 1.65
@export var surface_particle_opacity := 1.45
@export var surface_particle_count := 1.0
@export var surface_particle_speed := 1.0
@export var surface_particle_lifetime := 1.0
@export var grenade_sprites_enabled := true
@export var grenade_sprite_size := 1.0
@export var grenade_sprite_opacity := 1.0
@export var grenade_smoke_duration := 0.85
@export var terra_bullets_enabled := true
@export var terra_bullet_power := .12
@export var terra_bullet_size := 1.0
@export var terra_seed := 1042.0
@export var terra_energy := 140.0
@export var terra_sand_strength := 8.0
@export var terra_earth_strength := 16.0
@export var terra_clay_strength := 30.0
@export var terra_rock_strength := 65.0
@export var terra_wood_strength := 45.0
@export var terra_metal_strength := 100.0
@export var terra_collapse_enabled := true
@export var terra_fracture_enabled := true
@export var terra_bake_enabled := true
@export var terra_bake_delay := .8
@export var terra_bake_speed := 5.0
@export var terra_bake_patch_size := 256.0
@export var terra_debris_budget_ms := 1.0
@export var terra_mass_multiplier := 1.0
@export var terra_mass_strength_exponent := .35
@export var terra_joint_strength := .6
@export var terra_joint_section_power := 2.0
@export var terra_joint_damage_power := 1.0
@export var terra_lever_length := 96.0
@export var terra_compression_multiplier := 32.0
@export var terra_support_budget_ms := 2.0
@export var terra_crater_depth := .32
@export var terra_crater_width := .22
@export var terra_resistance := 1.0
@export var terra_radius_multiplier := 2.0
@export var terra_variation := .6
@export var stairs_speed := 160.0
@export var stairs_run_multiplier := 2.0
@export var stairs_sprint_multiplier := 3.0
@export var stairs_entry_radius := 40.0
@export var stairs_entry_height := 18.0
@export var sprint_auto_parkour_enabled := true
@export var run_enabled := true
@export var jump_enabled := true
@export var dash_enabled := true
@export var ladder_enabled := true
@export var ladder_sprint_enabled := true
@export var slopes_enabled := true
@export var crouch_enabled := true
@export var sprint_enabled := true
@export var slide_enabled := true
@export var walk_enabled := true
@export var backward_enabled := true
@export var acceleration_enabled := true
@export var health_enabled := true
@export var fall_damage_enabled := true
@export var push_enabled := true

# key, label, minimum, maximum, step, unit, group
@export var vault_rate_3d := 1.4
@export var mantle_rate_3d := 1.0
@export var slide_drag_3d := .56
@export var slide_grade_3d := 1.0
@export var glide_3d := .65
@export var field_medic := true
@export var medic_rate := .08
@export var medic_speed := 1.65
@export var med_use_time := 2.20
@export var med_delay := 0.00
@export var med_cooldown := 0.00
@export var med_hp_0 := 25.00
@export var med_hp_1 := 35.00
@export var med_hp_2 := 45.00
@export var med_hp_3 := 55.00
@export var unpack_time := 1.4
@export var heal_rate := 7.0
@export var pack_learning := true
@export var pack_sort_timer := true
@export var pack_study_seconds := 1.6
@export var pack_learning_rate := .10
@export var pack_sort_seconds := .16
@export var pack_search_seconds := 1.15
@export var slip_enabled := true
@export var wade_enabled := true
@export var swim_enabled := true
@export var slip_grip := .16
@export var wade_drag := 1.0
@export var swim_speed := 2.45
@export var swim_response := 6.0

const PARAMS := [
	["medic_rate","Рост навыка медика",.01,.3,.01,"×","Инвентарь"],
	["medic_speed","Шаг при перевязке",.1,2.0,.05,"м/с","Инвентарь"],
	["med_use_time","Применение аптечки",0.4,10,0.05,"с","Аптечки"],
	["med_delay","Пауза до восстановления",0,10,0.05,"с","Аптечки"],
	["med_cooldown","Пауза между перевязками",0,60,0.1,"с","Аптечки"],
	["med_hp_0","Походная",1,1000,1,"HP","Аптечки"],
	["med_hp_1","Полевая",1,1000,1,"HP","Аптечки"],
	["med_hp_2","Улучшенная",1,1000,1,"HP","Аптечки"],
	["med_hp_3","Госпитальная",1,1000,1,"HP","Аптечки"],
	["heal_rate","Восстановление здоровья",1,100,.5,"HP/с","Аптечки"],
	["unpack_time","Вскрытие пачки",.2,8,.05,"с","Инвентарь"],
	["pack_study_seconds","Осмотр без опыта",.4,6.0,.05,"с","Инвентарь"],
	["pack_learning_rate","Рост навыка",.01,.5,.01,"×","Инвентарь"],
	["pack_sort_seconds","Укладка одной вещи",.04,1.0,.01,"с","Инвентарь"],
	["pack_search_seconds","Обыск",.5,5.0,.05,"с","Инвентарь"],
	["vault_rate_3d","Темп низкого перелезания",.15,4.0,.01,"×","Среда 3D"],
	["mantle_rate_3d","Темп подтягивания",.15,4.0,.01,"×","Среда 3D"],
	["slide_drag_3d","Трение подката",.05,2.0,.01,"×","Среда 3D"],
	["slide_grade_3d","Влияние склона на подкат",0.0,2.0,.01,"×","Среда 3D"],
	["glide_3d","Инерция на скорости",0.0,2.0,.01,"×","Среда 3D"],
	["slip_grip","Сцепление на масле",.03,1.0,.01,"×","Среда 3D"],
	["wade_drag","Сопротивление среды",.1,2.0,.05,"×","Среда 3D"],
	["swim_speed","Скорость плавания",0.1,12,0.01,"м/с","Среда 3D"],
	["swim_response","Разгон в воде",1.0,12.0,.1,"м/с²","Среда 3D"],
	["casing_smoke_opacity","Непрозрачность дымка гильз",0.0,1.0,.05,"×","Частицы и эффекты"],
	["casing_smoke_size","Размер дымка гильз",.25,3.0,.05,"×","Частицы и эффекты"],
	["casing_smoke_duration","Время рассеивания дымка гильз",.05,1.0,.01,"с","Частицы и эффекты"],
	["muzzle_smoke_size","Размер дыма из ствола",0.25,3.0,0.05,"×","Частицы и эффекты"],
	["muzzle_smoke_opacity","Непрозрачность дыма из ствола",0.0,1.0,0.01,"×","Частицы и эффекты"],
	["muzzle_smoke_duration","Рассеивание дыма из ствола",0.1,2.0,0.05,"с","Частицы и эффекты"],
	["muzzle_smoke_rise","Подъём дыма",0.0,100.0,1.0,"ед./с","Частицы и эффекты"],
	["muzzle_smoke_drift","Дрейф дыма",0.0,60.0,1.0,"ед./с","Частицы и эффекты"],
	["muzzle_smoke_speed","Начальная скорость струи",10.0,300.0,1.0,"ед./с","Частицы и эффекты"],
	["muzzle_smoke_length","Длина начальной струи",2.0,60.0,1.0,"ед.","Частицы и эффекты"],
	["muzzle_smoke_spread","Разброс направления дыма",0.0,40.0,1.0,"°","Частицы и эффекты"],
	["muzzle_smoke_heat","Нагрев за выстрел",0.05,1.0,0.01,"×","Частицы и эффекты"],
	["muzzle_smoke_cooling","Скорость остывания",0.1,3.0,0.05,"×/с","Частицы и эффекты"],
	["muzzle_smoke_threshold","Плотность дыма при остывании",0.05,0.95,0.01,"×","Частицы и эффекты"],
	["muzzle_smoke_rate","Частота остаточного дыма",1.0,18.0,1.0,"/с","Частицы и эффекты"],
	["muzzle_residual_magazines","Нагрузка до остаточного дыма",1.0,5.0,0.25,"магаз.","Частицы и эффекты"],
	["muzzle_residual_seconds","Остывание дымящегося ствола",2.0,20.0,0.5,"с","Частицы и эффекты"],
	["sole_effects_size","Размер эффектов подошв",0.4,2.5,0.05,"×","Частицы и эффекты"],
	["sole_effects_opacity","Видимость эффектов подошв",0.0,1.0,0.05,"×","Частицы и эффекты"],
	["muzzle_smoke_stg44","STG-44 · интенсивность дыма",0.1,3.0,0.05,"×","Частицы и эффекты"],
	["muzzle_smoke_mp40","MP-40 · интенсивность дыма",0.1,3.0,0.05,"×","Частицы и эффекты"],
	["muzzle_smoke_svt","СВТ · интенсивность дыма",0.1,3.0,0.05,"×","Частицы и эффекты"],
	["muzzle_smoke_m1911","1911 · интенсивность дыма",0.1,3.0,0.05,"×","Частицы и эффекты"],
	["surface_chip_size","Размер сколов",.25,5.0,.05,"×","Частицы и эффекты"],
	["surface_dust_size","Размер пылевого облака",.25,5.0,.05,"×","Частицы и эффекты"],
	["surface_particle_opacity","Плотность пыли и сколов",0.0,4.0,.05,"×","Частицы и эффекты"],
	["surface_particle_count","Количество частиц",.25,3.0,.05,"×","Частицы и эффекты"],
	["surface_particle_speed","Скорость разлёта",.25,3.0,.05,"×","Частицы и эффекты"],
	["surface_particle_lifetime","Длительность частиц",.25,3.0,.05,"×","Частицы и эффекты"],
	["grenade_sprite_size","Размер взрыва гранаты",.25,3.0,.05,"×","Частицы и эффекты"],
	["grenade_sprite_opacity","Непрозрачность взрыва гранаты",0.0,1.0,.05,"×","Частицы и эффекты"],
	["grenade_smoke_duration","Длительность остаточной дымки",0.0,6.0,.05,"с","Частицы и эффекты"],
	["terra_bake_delay","Покой перед запеканием",.2,5.0,.1,"с","Терраформинг"],
	["terra_bake_speed","Предельная скорость для запекания",.1,20.0,.1,"px/с","Терраформинг"],
	["terra_bake_patch_size","Размер локального объединения",64.0,512.0,16.0,"px","Терраформинг"],
	["terra_debris_budget_ms","Бюджет завалов за кадр",.25,4.0,.25,"мс","Терраформинг"],
	["terra_mass_multiplier","Масса грунта / новых обломков",.05,10.0,.05,"×","Терраформинг"],
	["terra_mass_strength_exponent","Рост массы с прочностью",0.0,1.0,.05,"степень","Терраформинг"],
	["terra_joint_strength","Несущая способность соединений",.01,10.0,.01,"× прочности","Терраформинг"],
	["terra_joint_section_power","Влияние толщины перемычки",1.0,4.0,.1,"степень","Терраформинг"],
	["terra_joint_damage_power","Ослабление повреждённой связи",0.0,3.0,.1,"степень","Терраформинг"],
	["terra_lever_length","Длина рычага навеса",16.0,512.0,8.0,"px","Терраформинг"],
	["terra_compression_multiplier","Опора снизу · сжатие",1.0,100.0,1.0,"×","Терраформинг"],
	["terra_support_budget_ms","Общий бюджет опор за кадр",.25,8.0,.25,"мс","Терраформинг"],
	["terra_wood_strength","Прочность дерева · новый материал",1.0,200.0,1.0,"","Терраформинг"],
	["terra_metal_strength","Прочность металла · вагон",1.0,400.0,1.0,"","Терраформинг"],
	["terra_crater_depth","Относительная глубина кратера",.1,1.0,.02,"× радиуса","Терраформинг"],
	["terra_crater_width","Расширение на прочном материале",0.0,.6,.02,"×","Терраформинг"],
	["terra_bullet_power","Пули · урон окружению",.01,3.0,.01,"× урона","Терраформинг"],
	["terra_bullet_size","Пули · размер пробоин",.25,6.0,.05,"×","Терраформинг"],
	["terra_sand_strength","Прочность песка · новый грунт",1.0,100.0,1.0,"","Терраформинг"],
	["terra_earth_strength","Прочность земли · новый грунт",1.0,150.0,1.0,"","Терраформинг"],
	["terra_clay_strength","Прочность глины · новый грунт",1.0,200.0,1.0,"","Терраформинг"],
	["terra_rock_strength","Прочность камня · новый грунт",1.0,300.0,1.0,"","Терраформинг"],
	["terra_seed","Seed · применяется при восстановлении",0.0,99999.0,1.0,"","Терраформинг"],
	["terra_energy","Взрывы · энергия разрушения",10.0,1000.0,5.0,"","Терраформинг"],
	["terra_resistance","Сопротивление материалов",.1,5.0,.05,"×","Терраформинг"],
	["shovel_reach","Досягаемость",80.0,420.0,1.0,"ед.","Лопата"],
	["shovel_area","Площадь выемки",25.0,100.0,1.0,"%","Лопата"],
	["shovel_width","Ширина выемки",16.0,80.0,1.0,"ед.","Лопата"],
	["shovel_depth","Глубина выемки",16.0,37.0,1.0,"ед.","Лопата"],
	["shovel_cycle","Длительность цикла",.25,2.0,.01,"с","Лопата"],
	["shovel_noise","Шум для зомби",0.0,3.0,.05,"×","Лопата"],
	["shovel_volume","Громкость для игрока",-60.0,0.0,1.0,"дБ","Лопата"],
	["terra_radius_multiplier","Взрывы · размер зоны разрушения",.5,6.0,.1,"×","Терраформинг"],
	["terra_variation","Неоднородность плотности",0.0,.95,.05,"×","Терраформинг"],
	["stairs_speed","Ходьба Ctrl по маршу",5,1600,0.01,"px/с","Маршевые лестницы"],
	["stairs_run_multiplier","Множитель бега по маршу",0.1,8,0.01,"×","Маршевые лестницы"],
	["stairs_sprint_multiplier","Множитель спринта по маршу",0.1,10,0.01,"×","Маршевые лестницы"],
	["stairs_entry_radius","Дальность входа",10.0,80.0,1.0,"px","Маршевые лестницы"],
	["stairs_entry_height","Допуск высоты входа",2.0,35.0,1.0,"px","Маршевые лестницы"],
	["sprint_auto_min_height_ratio","Автопаркур · нижняя граница",.10,.50,.01,"× роста","Паркур"],
	["sprint_auto_max_height_ratio","Автопаркур · верхняя граница",.50,.95,.01,"× роста","Паркур"],
	["sprint_auto_max_width","Автопаркур · ширина при 1×",79.8,456.0,0.01,"px","Паркур"],
	["sprint_auto_vault_time","Автопаркур · время преодоления",0.06,5,0.001,"с","Паркур"],
	["parkour_reach","Дистанция захвата от тела · при 1×",5.7,68.4,.01,"px","Паркур"],
	["parkour_ledge_height","Высота досягаемого уступа · при 1×",136.8,285.0,.01,"px","Паркур"],
	["parkour_vault_height","Предел низкого препятствия · при 1×",68.4,159.6,.01,"px","Паркур"],
	["prop_hop_ratio","Прыжок без опоры · до",.25,.58,.01,"× роста","Паркур"],
	["parkour_vault_width","Предел ширины препятствия · при 1×",79.8,456.0,.01,"px","Паркур"],
	["parkour_clearance","Зазор над препятствием · при 1×",5.7,45.6,.01,"px","Паркур"],
	["parkour_hang_time","Минимальное время фиксации хвата",0,4,0.001,"с","Паркур"],
	["parkour_mantle_time","Время подъёма",0.06,6,0.001,"с","Паркур"],
	["parkour_vault_time","Время преодоления",0.06,5,0.001,"с","Паркур"],
	["parkour_regrab_delay","Задержка повторного захвата",0.1,1.0,0.05,"с","Паркур"],
	["parkour_drop_limit","Допустимый спуск за препятствием · при 1×",0.0,228.0,.01,"px","Паркур"],
	["run_speed","Скорость бега",10,4000,0.01,"px/с","Бег"],
	["acceleration","Разгон",570.0,17100.0,0.01,"px/с²","Бег"],
	["braking","Торможение",570.0,22800.0,0.01,"px/с²","Бег"],
	["air_acceleration","Управление в воздухе",57.0,11400.0,0.01,"px/с²","Бег"],
	["jump_speed","Сила прыжка",114.0,3420.0,0.01,"px/с","Прыжок"],
	["jump_cut_speed","Импульс после отпускания",57.0,3420.0,0.01,"px/с","Прыжок"],
	["gravity","Гравитация",285.0,11400.0,0.01,"px/с²","Прыжок"],
	["fall_speed","Максимальная скорость падения",855.0,6840.0,0.01,"px/с","Прыжок"],
	["coyote_time","Прыжок после края",0.0,.30,.01,"с","Прыжок"],
	["jump_buffer_time","Буфер перед приземлением",0.0,.30,.01,"с","Прыжок"],
	["dash_speed","Скорость дэша",50,6500,0.01,"px/с","Дэш"],
	["dash_duration","Длительность дэша",.06,.60,.01,"с","Дэш"],
	["dash_cooldown","Восстановление от старта",.10,2.0,.01,"с","Дэш"],
	["climb_speed","Скорость подъёма и спуска",10,4000,0.01,"px/с","Лестница"],
	["ladder_sprint_multiplier","Скорость с Shift",0.1,6,0.01,"×","Лестница"],
	["ladder_snap_speed","Скорость притягивания",10,4000,0.01,"px/с","Лестница"],
	["ladder_regrab_delay","Задержка повторного захвата",.05,.80,.01,"с","Лестница"],
	["uphill_multiplier","Скорость на крутом подъёме",.20,1.0,.01,"×","Склоны"],
	["downhill_multiplier","Скорость на крутом спуске",1.0,1.50,.01,"×","Склоны"],
	["slope_start_angle","Угол начала эффекта",0.0,15.0,1.0,"°","Склоны"],
	["slope_full_angle","Угол полного эффекта",16.0,45.0,1.0,"°","Склоны"],
	["crouch_height","Высота в приседе",91.2,159.6,0.01,"px","Приседание"],
	["crouch_speed_multiplier","Скорость в приседе",.1,1.0,.05,"×","Приседание"],
	["crouch_noise_multiplier","Шум шагов в приседе",0.0,1.0,.05,"×","Приседание"],
	["walk_jump_multiplier","Дальность прыжка · бег",.25,2.0,.05,"×","Бег"],
	["sprint_duration","Максимальное время спринта",.2,15.0,.1,"с","Спринт"],
	["sprint_recovery_time","Полное восстановление спринта",.2,15.0,.1,"с","Спринт"],
	["sprint_speed","Скорость спринта",10,6000,0.01,"px/с","Спринт"],
	["sprint_jump_multiplier","Дальность прыжка · спринт",.25,2.0,.05,"×","Спринт"],
	["sprint_noise_multiplier","Шум шагов в спринте",0.0,3.0,.05,"×","Спринт"],
	["dash_uphill_multiplier","Скорость дэша вверх",.2,2.0,.05,"×","Дэш"],
	["dash_downhill_multiplier","Скорость дэша вниз",.2,2.0,.05,"×","Дэш"],
	["dash_slope_start_angle","Угол начала эффекта дэша",0.0,15.0,1.0,"°","Дэш"],
	["dash_slope_full_angle","Угол полного эффекта дэша",16.0,45.0,1.0,"°","Дэш"],
	["slide_speed_multiplier","Начальная скорость подката",0.1,5,0.01,"×","Подкат"],
	["slide_min_speed","Минимальная скорость старта",142.5,2850.0,0.01,"px/с","Подкат"],
	["slide_duration","Длительность подката",0.05,5,0.01,"с","Подкат"],
	["slide_braking","Торможение подката",0.0,8550.0,0.01,"px/с²","Подкат"],
	["slide_cooldown","Восстановление от старта",.1,3.0,.05,"с","Подкат"],
	["slide_height","Высота в подкате",79.8,119.7,0.01,"px","Подкат"],
	["slide_damage","Урон при столкновении",0.0,100.0,1.0,"HP","Подкат"],
	["slide_damage_min_speed","Минимальная скорость урона",0.0,2850.0,0.01,"px/с","Подкат"],
	["slide_knockdown_chance","Шанс сбивания",0.0,1.0,.05,"×","Подкат"],
	["slide_knockdown_min_speed","Минимальная скорость сбивания",0.0,2850.0,0.01,"px/с","Подкат"],
	["slide_knockdown_duration","Время на земле · люди",.2,5.0,.1,"с","Подкат"],
	["slide_zombie_knockdown_duration","Время на земле · зомби",.2,5.0,.1,"с","Подкат"],
	["slide_knockback_speed","Сила отбрасывания",0.0,600.0,10.0,"px/с","Подкат"],
	["slow_walk_speed","Скорость ходьбы",5,3000,0.01,"px/с","Ходьба"],
	["slow_walk_acceleration","Разгон ходьбы",570.0,17100.0,0.01,"px/с²","Ходьба"],
	["slow_walk_braking","Торможение ходьбы",570.0,22800.0,0.01,"px/с²","Ходьба"],
	["slow_walk_air_acceleration","Управление в воздухе",57.0,11400.0,0.01,"px/с²","Ходьба"],
	["slow_walk_jump_multiplier","Дальность прыжка · ходьба",.25,2.0,.05,"×","Ходьба"],
	["slow_walk_noise_multiplier","Шум шагов при ходьбе",0.0,3.0,.05,"×","Ходьба"],
	["run_backward_multiplier","Скорость бега задом",.1,1.0,.05,"×","Движение задом"],
	["slow_walk_backward_multiplier","Скорость ходьбы задом",.1,1.0,.05,"×","Движение задом"],
	["crouch_backward_multiplier","Скорость в приседе задом",.1,1.0,.05,"×","Движение задом"],
	["acceleration_smoothing","Плавность разгона",0.0,1.0,.01,"с","Разгон"],
	["max_health","Максимальное здоровье героя",1.0,1000.0,1.0,"HP","Здоровье"],
	["fall_damage_safe_speed","Безопасная скорость падения",0.0,25.0,.1,"м/с","Здоровье"],
	["fall_damage_per_speed","Дополнительный урон на каждый м/с",0.0,100.0,.5,"HP","Здоровье"],
	["fall_damage_cap","Максимальный урон за падение",0.0,1000.0,1.0,"HP","Здоровье"],
	["push_speed","Скорость толкания и тяги",57.0,684.0,0.01,"px/с","Толкание"],
	["push_force","Максимальное усилие",0.0,40000.0,500.0,"Н","Толкание"],
	["push_response","Сила выхода на скорость",10.0,500.0,10.0,"×","Толкание"],
	["push_activation_delay","Задержка усилия после захвата",0.0,.5,.01,"с","Толкание"],
	["kick_3d_double_tap","Интервал двойного G",.12,.4,.01,"с","Толкание"],
	["kick_3d_reach","Дальность пинка от края тела",.6,1.3,.01,"м","Толкание"],
	["kick_3d_push_speed","Скорость от пинка",.5,6.0,.1,"м/с","Толкание"],
	["kick_barrel_speed","Пинок бочки",.5,8.0,.1,"м/с","Толкание"],
	["kick_charge_time","Полная зарядка пинка",.3,2.5,.05,"с","Толкание"],
	["kick_charge_power","Сила заряженного пинка",1.0,2.5,.05,"×","Толкание"],
	["kick_3d_knockdown_chance","Шанс падения от пинка",0.0,1.0,.05,"×","Толкание"],
	["kick_3d_stagger_duration","Время пошатывания от пинка",.2,1.5,.05,"с","Толкание"],
	["kick_3d_knockdown_duration","Время на земле от пинка",.5,3.0,.05,"с","Толкание"],
	["push_contact_distance","Свободный ход захвата",0.0,12.0,.5,"px","Толкание"],
	["push_animation_rate","Темп шагов с предметом",.25,2.5,.05,"×","Толкание"],
	["push_hand_height","Высота захвата руками",57.0,153.9,0.01,"px","Толкание"],
	["push_hand_spacing","Разнос кистей по высоте",0.0,57.0,0.01,"px","Толкание"],
	["breathing_rate","Частота дыхания в покое",6.0,30.0,1.0,"/мин","Анимация героя"],
	["breathing_chest_angle","Раскрытие груди на вдохе",0.0,5.0,.1,"°","Анимация героя"],
	["breathing_shoulder_lift","Подъём плеч на вдохе",0.0,15.0,.5,"мм","Анимация героя"],
	["breathing_exertion","Одышка после бега и спринта",0.0,2.0,.05,"×","Анимация героя"],
	["breathing_recovery_time","Успокоение дыхания",1.0,30.0,.5,"с","Анимация героя"],
	["breathing_ads_share","Дыхание в прицеле",0.0,1.0,.05,"×","Анимация героя"],
	["weight_shift_amount","Смещение таза к опорной ноге",0.0,6.0,.25,"см","Анимация героя"],
	["weight_shift_interval","Пауза между переносами веса",2.0,20.0,.5,"с","Анимация героя"],
	["weight_shift_time","Длительность переноса веса",.4,4.0,.1,"с","Анимация героя"],
	["idle_sway_angle","Размах покачивания корпуса",0.0,2.0,.05,"°","Анимация героя"],
	["idle_sway_speed","Темп покачивания",.25,3.0,.05,"×","Анимация героя"],
	["head_look_max_angle","Предел поворота головы",0.0,60.0,1.0,"°","Анимация героя"],
	["head_look_lag","Задержка взгляда",0.0,.6,.01,"с","Анимация героя"]
]

@export_category("Паркур")
@export var parkour_reach := 34.2
@export var parkour_ledge_height := 216.6
@export var parkour_vault_height := 136.8
@export var prop_hop_ratio := .42
@export var parkour_vault_width := 273.6
@export var parkour_clearance := 11.4
@export var parkour_hang_time := 0.14
@export var parkour_mantle_time := 0.65
@export var parkour_vault_time := 0.5
@export var parkour_regrab_delay := 0.25
@export var parkour_drop_limit := 91.2
@export var sprint_auto_min_height_ratio := .25
@export var sprint_auto_max_height_ratio := .75
@export var sprint_auto_max_width := 273.6
@export var sprint_auto_vault_time := .32
@export_category("Здоровье")
@export var max_health := 100.0
@export var fall_damage_safe_speed := 8.0
@export var fall_damage_per_speed := 12.0
@export var fall_damage_cap := 100.0
@export_category("Бег")
@export var run_speed := 912.0
@export var acceleration := 6840.0
@export var acceleration_smoothing := .15
@export var braking := 8550.0
@export var air_acceleration := 4275.0
# Legacy profile key: this is the default run's jump factor.
@export var walk_jump_multiplier := 1.0
@export_category("Ходьба")
@export var slow_walk_speed := 399.0
@export var slow_walk_acceleration := 2850.0
@export var slow_walk_braking := 5130.0
@export var slow_walk_air_acceleration := 2565.0
@export var slow_walk_jump_multiplier := 1.0
@export var slow_walk_noise_multiplier := .5
@export_category("Движение задом")
@export var run_backward_multiplier := .7
@export var slow_walk_backward_multiplier := .8
@export var crouch_backward_multiplier := .8
@export_category("Спринт")
@export var sprint_speed := 1482.0
@export var sprint_jump_multiplier := 1.15
@export var sprint_noise_multiplier := 1.5
@export var sprint_duration := 3.0
@export var sprint_recovery_time := 2.0
@export_category("Прыжок")
@export var gravity := 5415.0
@export var fall_speed := 3135.0
@export var jump_speed := 2052.0
@export var jump_cut_speed := 741.0
@export var coyote_time := .10
@export var jump_buffer_time := .12
@export_category("Дэш")
@export var air_dash_enabled := true
@export var dash_speed := 2166.0
@export var dash_duration := .16
@export var dash_cooldown := .42
@export_category("Дэш на склонах")
@export var dash_uphill_multiplier := 1.0
@export var dash_downhill_multiplier := 1.0
@export var dash_slope_start_angle := 3.0
@export var dash_slope_full_angle := 35.0
@export_category("Лестница")
@export var climb_speed := 513.0
@export var ladder_sprint_multiplier := 1.5
@export var ladder_snap_speed := 513.0
@export var ladder_regrab_delay := .22
@export_category("Склоны")
@export var uphill_multiplier := .70
@export var downhill_multiplier := 1.15
@export var slope_start_angle := 3.0
@export var slope_full_angle := 35.0
@export_category("Приседание")
@export var crouch_height := 119.7
@export var crouch_speed_multiplier := .45
@export var crouch_noise_multiplier := .4
@export_category("Подкат")
@export var slide_speed_multiplier := 1.35
@export var slide_min_speed := 712.5
@export var slide_duration := .65
@export var slide_braking := 1710.0
@export var slide_cooldown := .8
@export var slide_height := 91.2
@export var slide_damage := 25.0
@export var slide_damage_min_speed := 285.0
@export_category("Сбивание подкатом")
@export var slide_knockdown_enabled := true
@export var slide_knockdown_chance := 1.0
@export var slide_knockdown_min_speed := 570.0
# Keep the legacy profile key for the human timer.
@export var slide_knockdown_duration := 1.5
@export var slide_zombie_knockdown_duration := 3.0
@export var slide_knockback_speed := 180.0
@export_category("Толкание")
@export var push_speed := 285.0
@export var push_force := 16000.0
@export var push_response := 250.0
@export var push_activation_delay := .08
@export var kick_charge_enabled := true
@export var kick_charge_time := .85
@export var kick_charge_power := 1.8
@export var kick_3d_enabled := true
@export var kick_3d_double_tap := .24
@export var kick_3d_reach := .95
@export var kick_3d_push_speed := 2.8
@export var kick_barrel_speed := 4.8
@export var kick_3d_knockdown_chance := .45
@export var kick_3d_stagger_duration := .65
@export var kick_3d_knockdown_duration := 1.0
@export var push_contact_distance := 4.0
@export var push_animation_rate := 1.0
@export var push_hand_height := 114.0
@export var push_hand_spacing := 22.8
@export_category("Анимация героя")
# Idle breathing layer of the native 3D hero (player_3d_model.gd).
@export var idle_breathing_enabled := true
@export var breathing_rate := 14.0 # breaths per minute at rest
@export var breathing_chest_angle := 3.5 # degrees of chest opening at the full inhale; readable in the game camera
@export var breathing_shoulder_lift := 10.0 # millimetres in the world at the full inhale
@export var breathing_exertion := 1.0 # 1× doubles the rate right after a full sprint
@export var breathing_recovery_time := 8.0 # seconds from full exertion to calm breathing
@export var breathing_ads_share := .35 # share of the movement kept while aiming
# Shortness of breath: sprint fills it, ordinary running up to a ceiling.
const BREATHING_SPRINT_FILL := 3.0 # seconds of sprint to full exertion; ordinary run is twice as slow
const BREATHING_RUN_LEVEL := .45 # exertion ceiling reached by ordinary running
const BREATHING_MAX_RATE := 48.0 # breaths per minute, upper bound after a sprint
const BREATHING_DEPTH_GAIN := .9 # extra depth at full exertion and 1× shortness of breath
# Living stance layers of the native 3D hero (player_3d_model.gd -> idle_life()).
@export var idle_weight_shift_enabled := true
@export var weight_shift_amount := 2.5 # centimetres of hip travel toward the loaded foot
@export var weight_shift_interval := 7.0 # seconds of rest between shifts (±30 %)
@export var weight_shift_time := 1.6 # seconds one shift takes
@export var idle_sway_enabled := true
@export var idle_sway_angle := .6 # degrees, peak chest sway on each axis
@export var idle_sway_speed := 1.0 # tempo multiplier of the sway
@export var head_look_enabled := true
@export var head_look_max_angle := 35.0 # degrees of head pitch toward the aim
@export var head_look_lag := .12 # seconds, time constant of the head following the aim

func acceleration_step(speed: float,target: float,current_acceleration: float,rate: float,delta: float) -> Vector2:
	# Limit jerk while ramping up; taper acceleration using the remaining
	# velocity distance needed to stop that acceleration at the target.
	if not acceleration_enabled or acceleration_smoothing <= 0 or delta <= 0:
		return Vector2(move_toward(speed,target,rate*delta),0)
	var error := target-speed
	if absf(error) < .00001: return Vector2(target,0)
	var jerk := rate/acceleration_smoothing
	var desired := signf(error)*minf(rate,sqrt(2*jerk*absf(error)))
	var next_acceleration := move_toward(current_acceleration,desired,jerk*delta)
	var next_speed := speed+(current_acceleration+next_acceleration)*.5*delta
	# Monotonic response for live target changes; never overshoot a speed cap.
	next_speed = clampf(next_speed,minf(speed,target),maxf(speed,target))
	if is_equal_approx(next_speed,target): return Vector2(target,0)
	return Vector2(next_speed,next_acceleration)

func acceleration_time(speed: float,rate: float) -> float:
	var base := absf(speed)/rate
	if not acceleration_enabled or acceleration_smoothing <= 0: return base
	return base+acceleration_smoothing if base >= acceleration_smoothing else 2*sqrt(base*acceleration_smoothing)

func slope_multiplier(angle_degrees: float,uphill: bool) -> float:
	if not slopes_enabled: return 1.0
	# Ease the angle contribution at both ends; acceleration handles changes
	# in the target speed, including direction reversals and flat crests.
	var weight := smoothstep(slope_start_angle,slope_full_angle,absf(angle_degrees))
	return lerpf(1.0,uphill_multiplier if uphill else downhill_multiplier,weight)

func dash_slope_multiplier(angle_degrees: float,uphill: bool) -> float:
	var weight := smoothstep(dash_slope_start_angle,dash_slope_full_angle,absf(angle_degrees))
	return lerpf(1.0,dash_uphill_multiplier if uphill else dash_downhill_multiplier,weight)

func as_dictionary() -> Dictionary:
	var values := {"scale_basis_version":2,"parkour_basis_version":2,"slide_knockdown_enabled":slide_knockdown_enabled,"air_dash_enabled":air_dash_enabled}
	for entry in SWITCHES: values[entry[0]] = get(entry[0])
	for param in PARAMS: values[param[0]] = get(param[0])
	return values

func apply_values(values: Dictionary) -> void:
	for entry in SWITCHES:
		if values.get(entry[0]) is bool: set(entry[0],values[entry[0]])
	if values.get("air_dash_enabled") is bool: air_dash_enabled = values.air_dash_enabled
	if values.get("slide_knockdown_enabled") is bool: slide_knockdown_enabled = values.slide_knockdown_enabled
	for param in PARAMS:
		var value = values.get(param[0],get(param[0]))
		if (value is float or value is int) and is_finite(float(value)):
			set(param[0],clampf(float(value),float(param[2]),float(param[3])))
	_normalize()

func set_parameter(key: String,value: float) -> void:
	if not is_finite(value): return
	for param in PARAMS:
		if param[0] == key:
			set(key,clampf(snappedf(value,float(param[4])),float(param[2]),float(param[3])))
			_normalize()
			return

func _normalize() -> void:
	sprint_speed = maxf(sprint_speed,run_speed)
	slow_walk_speed = minf(slow_walk_speed,run_speed)
	jump_cut_speed = minf(jump_cut_speed,jump_speed)
	dash_cooldown = maxf(dash_cooldown,dash_duration)
	slide_cooldown = maxf(slide_cooldown,slide_duration)

func slow_walk_jump_range() -> float:
	return slow_walk_speed*slow_walk_jump_multiplier*2*jump_speed/gravity

func jump_range(sprint: bool) -> float:
	var speed := sprint_speed if sprint else run_speed
	var multiplier := sprint_jump_multiplier if sprint else walk_jump_multiplier
	return speed*multiplier*2*jump_speed/gravity

func save_saved(path := SAVE_PATH) -> Error:
	var config := ConfigFile.new()
	for key in as_dictionary(): config.set_value("movement",key,get(key))
	config.set_value("movement","run_speed_balance_version",1)
	return config.save(path)

func load_saved(path := SAVE_PATH) -> Error:
	var config := ConfigFile.new()
	var result := config.load(path)
	if result != OK: return result
	var version = config.get_value("movement","scale_basis_version",1)
	if version != 1 and version != 2: return ERR_INVALID_DATA
	var parkour_version = config.get_value("movement","parkour_basis_version",1)
	if parkour_version != 1 and parkour_version != 2: return ERR_INVALID_DATA
	var values := {"scale_basis_version":version,"parkour_basis_version":parkour_version}
	for key in as_dictionary():
		if config.has_section_key("movement",key): values[key] = config.get_value("movement",key)
	# Existing profiles that still use the old stock run speed take the new
	# balance value. A deliberately tuned speed stays unchanged.
	if version == 2 and not config.has_section_key("movement","run_speed_balance_version") and (values.get("run_speed") is float or values.get("run_speed") is int) and is_equal_approx(float(values.run_speed),327.75):
		values.run_speed = 306.0
	for entry in SWITCHES: values[entry[0]] = config.get_value("movement",entry[0],true)
	apply_values(migrate_profile(values))
	return OK

static func migrate_profile(source: Dictionary) -> Dictionary:
	var values := source.duplicate(true)
	if values.get("parkour_basis_version",1) == 1:
		for key in MANUAL_PARKOUR_KEYS:
			if values.get(key) is float or values.get(key) is int:
				values[key] = float(values[key])*CoreWorldUnits.LEGACY_SOFIA_SCALE
	values["parkour_basis_version"] = 2
	if values.get("scale_basis_version",1) == 1:
		for key in SCALED_MOTION_KEYS+LOCAL_GEOMETRY_KEYS+["sprint_auto_max_width"]:
			if values.get(key) is float or values.get(key) is int:
				values[key] = float(values[key])*CoreWorldUnits.LEGACY_SOFIA_SCALE
		for key in RIG_DURATION_KEYS:
			if values.get(key) is float or values.get(key) is int:
				values[key] = float(values[key])/CoreWorldUnits.LEGACY_SOFIA_SCALE
	values["scale_basis_version"] = 2
	return values

func local_value(key: String) -> float:
	return float(get(key))/CoreWorldUnits.LEGACY_SOFIA_SCALE

func as_text() -> String:
	var lines := PackedStringArray()
	for key in as_dictionary(): lines.append("%s = %s" % [key,str(get(key))])
	return "\n".join(lines)
