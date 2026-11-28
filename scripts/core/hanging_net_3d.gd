extends Node3D

const PANEL = preload("res://scripts/core/net_panel_3d.gd")
var stage
var base: RigidBody3D
var dimensions: Vector3
var panels: Array[RigidBody3D] = []
var stones: Array[RigidBody3D] = []
var rope_material := StandardMaterial3D.new()
var stone_material := StandardMaterial3D.new()

func build(body: RigidBody3D, size: Vector3, host: Node3D) -> void:
	base = body
	dimensions = size
	stage = host
	rope_material.albedo_color = Color("b69769")
	stone_material.albedo_color = Color("747b7c")
	base.contact_monitor = true
	base.max_contacts_reported = 6
	base.body_entered.connect(on_contact)
	for side in [Vector3.RIGHT,Vector3.LEFT,Vector3.BACK,Vector3.FORWARD]:
		make_panel(side)
	for z in 3:
		for x in 4:
			make_stone(x,z)

func make_panel(side: Vector3) -> void:
	var horizontal := Vector3.UP.cross(side)
	var span: float = dimensions.z if absf(side.x)>.5 else dimensions.x
	var depth: float = dimensions.x if absf(side.x)>.5 else dimensions.z
	var height := dimensions.y*.7
	var panel := PANEL.new()
	panel.stage = stage
	panel.strength *= stage.ragdoll_settings.hanging_net_strength
	panel.mass = maxf(.6,base.mass*.08)
	panel.collision_layer = 8
	panel.collision_mask = 1|2|4|8
	panel.linear_damp = 1.0
	panel.angular_damp = 2.0
	add_child(panel)
	panel.global_position = base.global_position+side*depth*.5+Vector3.UP*height*.5
	panel.add_collision_exception_with(base)
	for other in panels:
		panel.add_collision_exception_with(other)
	for i in 6:
		var offset := span*(float(i)/5-.5)
		rope(panel,horizontal*offset-Vector3.UP*height*.5,horizontal*offset+Vector3.UP*height*.5)
	for i in 5:
		var offset := height*(float(i)/4-.5)
		rope(panel,Vector3.UP*offset-horizontal*span*.5,Vector3.UP*offset+horizontal*span*.5)
	var hinge := HingeJoint3D.new()
	add_child(hinge)
	hinge.global_transform = Transform3D(Basis(Vector3.UP,side,horizontal).orthonormalized(),base.global_position+side*depth*.5)
	hinge.set_flag(HingeJoint3D.FLAG_USE_LIMIT,true)
	hinge.set_param(HingeJoint3D.PARAM_LIMIT_LOWER,-.12)
	hinge.set_param(HingeJoint3D.PARAM_LIMIT_UPPER,.12)
	hinge.node_a = hinge.get_path_to(base)
	hinge.node_b = hinge.get_path_to(panel)
	panel.connection = hinge
	panels.append(panel)

func rope(panel: RigidBody3D, start: Vector3, end: Vector3) -> void:
	var segment := end-start
	var basis := Basis(Quaternion(Vector3.UP,segment.normalized()))
	var pose := Transform3D(basis,(start+end)*.5)
	var cylinder := CylinderMesh.new()
	cylinder.top_radius = .017
	cylinder.bottom_radius = .017
	cylinder.height = segment.length()
	var mesh := MeshInstance3D.new()
	mesh.mesh = cylinder
	mesh.material_override = rope_material
	mesh.transform = pose
	panel.add_child(mesh)
	var capsule := CapsuleShape3D.new()
	capsule.radius = .027
	capsule.height = segment.length()+.054
	var collider := CollisionShape3D.new()
	collider.shape = capsule
	collider.transform = pose
	panel.add_child(collider)

func make_stone(x: int, z: int) -> void:
	var stone := RigidBody3D.new()
	stone.mass = maxf(.4,base.mass/12)
	stone.collision_layer = 8
	stone.collision_mask = 1|2|4|8
	stone.continuous_cd = true
	stone.contact_monitor = true
	stone.max_contacts_reported = 4
	var radius := minf(dimensions.x/9,dimensions.z/7)
	var shape := SphereShape3D.new()
	shape.radius = radius
	var collider := CollisionShape3D.new()
	collider.shape = shape
	stone.add_child(collider)
	var sphere := SphereMesh.new()
	sphere.radial_segments = 6
	sphere.rings = 3
	sphere.radius = radius
	sphere.height = radius*2
	var visual := MeshInstance3D.new()
	visual.mesh = sphere
	visual.material_override = stone_material
	stone.add_child(visual)
	add_child(stone)
	stone.global_position = base.global_position+Vector3((x-1.5)*dimensions.x/4.35,radius+.06,(z-1)*dimensions.z/3.35)
	stone.body_entered.connect(_stone_contact.bind(stone,radius))
	stones.append(stone)

func _stone_contact(actor: Node,stone: RigidBody3D,radius: float) -> void:
	if not actor is CharacterBody3D or not "health" in actor or actor.health<=0 or stage.paused: return
	var profile = stage.ragdoll_settings
	if not profile.hanging_enabled or not profile.hanging_impact_enabled: return
	var speed := stone.linear_velocity.length()
	if speed*100.97598 < profile.hanging_min_speed: return
	var damage := minf(profile.hanging_max_damage,.5*stone.mass*speed*speed*profile.hanging_damage_scale*profile.hanging_rubble_damage*pow(PI*radius*radius,profile.hanging_size_influence))
	var direction: Vector3 = stone.linear_velocity.normalized()
	if actor==stage.player: actor.take_damage.call_deferred(damage)
	else: actor.take_projectile_hit.call_deferred(damage,stone.global_position,direction)

func on_contact(body: Node) -> void:
	var profile = stage.ragdoll_settings
	if stage.paused or not profile.hanging_enabled or not profile.hanging_net_tear_enabled or not body is StaticBody3D:
		return
	var threshold: float = profile.hanging_net_tear_speed*profile.hanging_net_strength/100.97598
	if base.impact_speed < threshold:
		return
	for panel in panels:
		if is_instance_valid(panel.connection):
			panel.tear()
			var outward := (panel.global_position-base.global_position).normalized()
			panel.apply_central_impulse(outward*panel.mass*profile.hanging_spill_scatter)
			break

func _physics_process(_dt: float) -> void:
	var frozen: bool = stage.paused or not stage.ragdoll_settings.hanging_enabled
	for body in panels+stones:
		if body.freeze != frozen:
			body.freeze = frozen
