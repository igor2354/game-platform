extends StaticBody3D

var tuning: CoreShootingSettings
var impacts: Array[Vector2] = []
var label: Label3D
var chart: MeshInstance3D
var material := StandardMaterial3D.new()

func _ready() -> void:
	collision_layer = 0
	collision_mask = 0
	var shape := CollisionShape3D.new()
	var plate := BoxShape3D.new()
	plate.size = Vector3(.04,2.3,2.3)
	shape.shape = plate
	add_child(shape)
	for radius in [.18,.46,.78,1.09]:
		var ring := TorusMesh.new()
		ring.inner_radius = radius-.022
		ring.outer_radius = radius
		ring.rings = 32
		ring.ring_segments = 5
		var draw := MeshInstance3D.new()
		draw.mesh = ring
		draw.rotation.z = PI*.5
		add_child(draw)
	label = Label3D.new()
	label.position.y = 1.45
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.pixel_size = .007
	add_child(label)
	material.albedo_color = Color("f48c56")
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	chart = MeshInstance3D.new()
	add_child(chart)

func _process(_dt: float) -> void:
	visible = tuning.spread_cone_debug_3d and tuning.spread_3d_enabled
	var layer := 8 if visible else 0
	if layer!=collision_layer: collision_layer = layer

func take_projectile_hit(damage: float,point: Vector3,_direction: Vector3) -> void:
	if damage<=0: return
	var offset := to_local(point)
	if impacts.size()>=64: impacts.pop_front()
	impacts.append(Vector2(offset.z,offset.y))
	var mesh := ImmediateMesh.new()
	mesh.surface_begin(Mesh.PRIMITIVE_LINES,material)
	var squared := 0.0
	for mark in impacts:
		squared += mark.length_squared()
		for sign in [-1,1]:
			var x: float = .03*sign
			mesh.surface_add_vertex(Vector3(x,mark.y-.018,mark.x))
			mesh.surface_add_vertex(Vector3(x,mark.y+.018,mark.x))
			mesh.surface_add_vertex(Vector3(x,mark.y,mark.x-.018))
			mesh.surface_add_vertex(Vector3(x,mark.y,mark.x+.018))
	mesh.surface_end()
	chart.mesh = mesh
	label.text = "Мишень разброса · %d · СКО %.2f м" % [impacts.size(),sqrt(squared/impacts.size())]
