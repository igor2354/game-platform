extends RigidBody3D
## A load-bearing rope panel. Its collider consists of individual strands.
var stage
var connection: HingeJoint3D
var strength := 15.0

func take_projectile_hit(damage: float, point: Vector3, direction: Vector3) -> void:
	if not stage.ragdoll_settings.hanging_enabled or damage <= 0.0:
		return
	strength -= damage
	apply_impulse(direction*minf(1.5,damage*.025),point-global_position)
	if strength <= 0.0:
		tear()

func tear() -> void:
	if is_instance_valid(connection):
		connection.queue_free()
		connection = null
		sleeping = false
