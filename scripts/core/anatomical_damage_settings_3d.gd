class_name CoreAnatomicalDamageSettings3D
extends Resource
## Native 3D only; kept separate from the shared 2D zombie profile.

const SAVE_PATH := "user://core_anatomical_damage_3d.cfg"
@export var balance_chance := 55.0
@export var partial_head := true
@export var head_piece_ratio := .42
const PARAMS := [
	["balance_chance","Шанс удержаться на ногах, %",0.0,100.0,1.0],
	["head_piece_ratio","Порог фрагмента головы ×",.1,1.0,.01],
	["limb_trauma", "Повреждение конечностей ×", 1.0, 10.0, .25],
	["arm_detach_damage", "Рука: порог отделения", 100.0, 2000.0, 10.0],
	["leg_detach_damage", "Нога: порог отделения", 200.0, 3000.0, 10.0],
	["head_detach_damage", "Голова: порог отделения", 100.0, 1500.0, 10.0],
	["leg_slow_damage", "Нога: начало замедления", 25.0, 1000.0, 5.0],
	["leg_stumble_damage", "Нога: потеря равновесия", 50.0, 1500.0, 5.0],
	["stumble_cooldown", "Перерыв между падениями, с", 0.0, 10.0, .1],
	["fragment_impulse", "Импульс отделённой части", 0.0, 5.0, .1],
	["limb_health_multiplier", "Конечности: множитель потери HP", .1, 1.0, .05],
	["head_health_multiplier", "Голова: множитель потери HP", 1.0, 3.0, .1],
]
@export var enabled := true
@export var dismemberment_enabled := true
@export var penetration_enabled := true
@export var geometric_wounds_enabled := true
@export var corpse_hits_enabled := true
@export var reactions_enabled := true
@export var limb_trauma := 5.0
@export var arm_detach_damage := 480.0
@export var leg_detach_damage := 720.0
@export var head_detach_damage := 300.0
@export var leg_slow_damage := 120.0
@export var leg_stumble_damage := 240.0
@export var stumble_cooldown := 2.0
@export var fragment_impulse := 1.1
@export var limb_health_multiplier := .35
@export var head_health_multiplier := 1.5

func as_dictionary() -> Dictionary:
	var values := {"partial_head":partial_head,"enabled": enabled, "dismemberment_enabled": dismemberment_enabled, "corpse_hits_enabled": corpse_hits_enabled, "reactions_enabled": reactions_enabled,"penetration_enabled":penetration_enabled,"geometric_wounds_enabled":geometric_wounds_enabled}
	for entry in PARAMS: values[entry[0]] = get(entry[0])
	return values

func snapshot() -> Dictionary:
	return as_dictionary()

func apply_values(values: Dictionary) -> void:
	for key in ["partial_head","enabled", "dismemberment_enabled", "corpse_hits_enabled", "reactions_enabled","penetration_enabled","geometric_wounds_enabled"]:
		if values.get(key) is bool: set(key, values[key])
	for entry in PARAMS:
		var value = values.get(entry[0])
		if (value is int or value is float) and is_finite(float(value)):
			set(entry[0], clampf(float(value), entry[2], entry[3]))

func save_saved(path: String = SAVE_PATH) -> Error:
	var config := ConfigFile.new()
	for key in snapshot(): config.set_value("anatomy_3d", key, get(key))
	return config.save(path)

func load_saved(path: String = SAVE_PATH) -> Error:
	var config := ConfigFile.new()
	var result := config.load(path)
	if result != OK: return result
	var values := {}
	for key in snapshot(): values[key] = config.get_value("anatomy_3d", key, get(key))
	apply_values(values)
	return OK
