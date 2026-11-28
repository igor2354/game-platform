extends StaticBody3D

var load_body: RigidBody3D
var joint: PinJoint3D
var durability: float
var mount_durability: float
var rope_length: float
var stage
var rope_mesh: MeshInstance3D
var rope_collision: CollisionShape3D

func _ready() -> void:
	collision_layer = 8
	collision_mask = 0
	var rope := CylinderMesh.new()
	rope.top_radius = .018
	rope.bottom_radius = .018
	rope.height = rope_length
	rope_mesh = MeshInstance3D.new()
	rope_mesh.mesh = rope
	var material := StandardMaterial3D.new()
	material.albedo_color = Color("b69769")
	rope_mesh.material_override = material
	add_child(rope_mesh)
	rope_collision = CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(.065,rope_length,.065)
	rope_collision.shape = shape
	add_child(rope_collision)
	update_rope()
	joint = PinJoint3D.new()
	add_child(joint)
	joint.node_a = joint.get_path_to(self)
	joint.node_b = joint.get_path_to(load_body)

func _physics_process(_dt: float) -> void:
	if not is_instance_valid(load_body) or not is_instance_valid(joint):
		queue_free()
		return
	update_rope()
	if not stage.ragdoll_settings.hanging_enabled:
		return
	# The hub of the joint stays fixed while an impact can release the load.
	if load_body.finish_pending:
		release()

func update_rope() -> void:
	var direction := global_position-load_body.global_position
	var middle := (global_position+load_body.global_position)*.5
	var orientation := Basis(Quaternion(Vector3.UP,direction.normalized())) if direction.length_squared()>.001 else Basis.IDENTITY
	rope_mesh.global_transform = Transform3D(orientation,middle)
	rope_collision.global_transform = rope_mesh.global_transform

func take_projectile_hit(damage: float, point: Vector3, _direction: Vector3) -> void:
	if not stage.ragdoll_settings.hanging_enabled:
		return
	if point.distance_to(global_position)<.18:
		mount_durability -= damage
	else:
		durability -= damage
	if durability<=0 or mount_durability<=0:
		release()

func release() -> void:
	if is_instance_valid(joint):
		joint.queue_free()
	if is_instance_valid(load_body):
		load_body.sleeping = false
	queue_free()
