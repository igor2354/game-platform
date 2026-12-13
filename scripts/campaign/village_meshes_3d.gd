extends RefCounted
## Assemble static geometry by shape and spatial cell. Each cell has its own
## bounding box, so the renderer can cull distant parts of the road.
enum { BLOCK, STONE, LOG, FIR, GRASS }
const CELL := 18.0
const LIGHT := 1.0
const WIND := 2.0
var shapes: Array[Mesh] = []
var shader := ShaderMaterial.new()
var cells := {}
var rng := RandomNumberGenerator.new()

func _init() -> void:
	rng.seed = 13122026
	shader.shader = preload("res://shaders/village_scenery.gdshader")
	var cube := BoxMesh.new()
	var stone := SphereMesh.new()
	stone.radial_segments = 7
	stone.rings = 3
	var cylinder := CylinderMesh.new()
	cylinder.height = 1.0
	cylinder.radial_segments = 12
	var fir := CylinderMesh.new()
	fir.top_radius = .008
	fir.height = 1.0
	fir.radial_segments = 9
	var blade := PrismMesh.new()
	shapes = [cube,stone,cylinder,fir,blade]

func rand(a: float,b: float) -> float:
	return rng.randf_range(a,b)

func part(at: Vector3,size: Vector3,tint: Color,shape := BLOCK,roll := 0.0,fx := 0.0,tilt := 0.0) -> void:
	var basis := Basis(Vector3.BACK,roll)*Basis(Vector3.RIGHT,tilt)*Basis.from_scale(size)
	var index := Vector2i(floori(at.x/CELL),shape)
	if not cells.has(index): cells[index] = []
	cells[index].append([Transform3D(basis,at),Color(tint.r,tint.g,tint.b,fx)])

func beam(a: Vector3,b: Vector3,width: float,tint: Color,shape := BLOCK) -> void:
	var v := b-a
	part((a+b)*.5,Vector3(width,v.length(),width),tint,shape,atan2(-v.x,v.y),0.0,atan2(v.z,Vector2(v.x,v.y).length()))

func flush(parent: Node3D) -> void:
	for key in cells:
		var list: Array = cells[key]
		var batch := MultiMesh.new()
		batch.transform_format = MultiMesh.TRANSFORM_3D
		batch.use_custom_data = true
		batch.mesh = shapes[key.y]
		batch.instance_count = list.size()
		for i in list.size():
			batch.set_instance_transform(i,list[i][0])
			batch.set_instance_custom_data(i,list[i][1])
		var display := MultiMeshInstance3D.new()
		display.multimesh = batch
		display.material_override = shader
		display.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(display)
	cells.clear()
