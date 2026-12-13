extends StaticBody3D
## The destructible emitter owns light and health. The room service owns vision.
var tuning: CoreZombieSettings
var hp := 0.0
var light: OmniLight3D
var bulb: MeshInstance3D

func _ready() -> void:
	collision_layer = 8
	collision_mask = 0
	var sphere := SphereShape3D.new()
	sphere.radius = .12
	var shape := CollisionShape3D.new()
	shape.shape = sphere
	add_child(shape)
	bulb = MeshInstance3D.new()
	var mesh := SphereMesh.new()
	mesh.radius = .12
	mesh.height = .24
	bulb.mesh = mesh
	bulb.material_override = StandardMaterial3D.new()
	add_child(bulb)
	light = OmniLight3D.new()
	light.light_color = Color("ffdb9d")
	add_child(light)
	reset()

func reset() -> void:
	hp = tuning.lamp_health
	refresh()

func take_projectile_hit(damage: float, _point: Vector3, _direction: Vector3) -> void:
	hp = maxf(0,hp-damage)
	refresh()

func refresh() -> void:
	var active := tuning.lighting_enabled and hp>0
	light.visible = active
	light.omni_range = tuning.lamp_radius/100.97598
	light.light_energy = tuning.lamp_intensity
	bulb.material_override.albedo_color = Color("ffdb9d") if active else Color("484748")
	bulb.material_override.emission_enabled = active
	bulb.material_override.emission = Color("ffdb9d")
