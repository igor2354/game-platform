class_name CoreAnatomicalDamage3D
extends Node
const Geometry = preload("res://scripts/core/zombie_damage_geometry_3d.gd")
## Independent anatomical integrity for the native 3D zombie. Health remains
## owned by its actor; dead bodies keep these values and accept further hits.

const PARTS := ["torso", "head", "upper_arm_L", "forearm_L", "hand_L", "upper_arm_R", "forearm_R", "hand_R", "thigh_L", "shin_L", "foot_L", "thigh_R", "shin_R", "foot_R"]
const BONES := {"torso": "chest", "head": "head", "upper_arm_L": "upper_arm_L", "forearm_L": "forearm_L", "hand_L": "hand_L", "upper_arm_R": "upper_arm_R", "forearm_R": "forearm_R", "hand_R": "hand_R", "thigh_L": "thigh_L", "shin_L": "shin_L", "foot_L": "foot_L", "thigh_R": "thigh_R", "shin_R": "shin_R", "foot_R": "foot_R"}
var host: CharacterBody3D
var skeleton: Skeleton3D
var geometry: Node
var ragdoll: Node
var accumulated: Dictionary = {}
var detached: Dictionary = {}
var hit_count := 0
var stagger_cooldown := 0.0
var movement_factor := 1.0
var tuning: Resource

func prepare(actor: CharacterBody3D, rig: Skeleton3D, mesh: Node, physics_rig: Node) -> void:
	host = actor
	skeleton = rig
	geometry = mesh
	ragdoll = physics_rig
	reset()
	for bone in ragdoll.bodies:
		bone.set_meta("damage_owner", host)
		bone.set_meta("damage_part", bone.bone_name)

func reset() -> void:
	accumulated.clear()
	detached.clear()
	if is_instance_valid(ragdoll): ragdoll.disabled_bones.clear()
	hit_count = 0
	stagger_cooldown = 0.0
	movement_factor = 1.0
	for part in PARTS: accumulated[part] = 0.0
	if is_instance_valid(geometry): geometry.reset()

func tick(dt: float) -> void:
	stagger_cooldown = maxf(0.0, stagger_cooldown - dt)
	if is_instance_valid(tuning) and (not tuning.enabled or not tuning.reactions_enabled):
		movement_factor = 1.0

func resolve_part(point: Vector3, collider: Object = null) -> String:
	if collider == null and point.is_finite() and point.distance_squared_to(host.global_position) < .0001:
		return "torso" # Legacy direct damage calls without an anatomical hit.
	if collider != null and collider.has_meta("damage_part"):
		var named: String = collider.get_meta("damage_part")
		if named in PARTS: return named
	if not point.is_finite(): return "torso"
	var nearest := "torso"
	var distance := INF
	for part in PARTS:
		if detached.has(part): continue
		var index := skeleton.find_bone(BONES[part])
		if index < 0: continue
		var center := skeleton.to_global(skeleton.get_bone_global_pose(index).origin)
		var d := center.distance_squared_to(point)
		if d < distance:
			distance = d
			nearest = part
	return nearest

func receive_hit(amount: float, point: Vector3, direction: Vector3, collider: Object = null) -> String:
	var part := resolve_part(point, collider)
	if not is_instance_valid(tuning) or not tuning.enabled or (host.health <= 0.0 and not tuning.corpse_hits_enabled): return part
	if not is_finite(amount) or amount <= 0.0: return part
	if detached.has(part): return part
	hit_count += 1
	accumulated[part] += amount
	if tuning.reactions_enabled and (part.begins_with("thigh") or part.begins_with("shin")):
		if accumulated[part] >= tuning.leg_slow_damage:
			movement_factor = minf(movement_factor, 0.85)
		if accumulated[part] >= tuning.leg_stumble_damage:
			movement_factor = minf(movement_factor, 0.65)
			if host.health > 0.0 and stagger_cooldown <= 0.0:
				host.knock_down(0.65, direction.normalized() * 0.6)
				stagger_cooldown = tuning.stumble_cooldown
	if tuning.reactions_enabled and part == "head" and accumulated[part] >= tuning.head_detach_damage * .55 and host.health > 0.0:
		host.stun_left = maxf(host.stun_left, 0.35)
	if tuning.dismemberment_enabled and detach_limit(part) < INF and accumulated[part] >= detach_limit(part):
		geometry.fragment_impulse = tuning.fragment_impulse
		var fragment: RigidBody3D = geometry.sever(part, direction)
		if fragment != null:
			fragment.set_meta("damage_owner", host)
			fragment.set_meta("damage_part", part)
			fragment.set_meta("detached_fragment", true)
			fragment.set_meta("fragment_damage", 0.0)
			detached[part] = true
			for child in Geometry.CHILDREN.get(part, []): detached[child] = true
			for missing in detached:
				ragdoll.disabled_bones[missing] = true
				for body in ragdoll.bodies:
					if body.bone_name == missing:
						body.collision_layer = 0
						body.collision_mask = 0
			if part == "head" and host.health > 0.0:
				host.health = 0.0
				host.refresh()
			if part.begins_with("thigh") or part.begins_with("shin"):
				movement_factor = minf(movement_factor, 0.35)
				if host.health > 0.0: host.knock_down(1.5, direction.normalized() * 0.5)
	return part

func detach_limit(part: String) -> float:
	if part == "head": return tuning.head_detach_damage
	if part.begins_with("upper_arm"): return tuning.arm_detach_damage
	if part.begins_with("forearm"): return tuning.arm_detach_damage * .83
	if part.begins_with("hand"): return tuning.arm_detach_damage * .55
	if part.begins_with("thigh"): return tuning.leg_detach_damage
	if part.begins_with("shin"): return tuning.leg_detach_damage * .83
	if part.begins_with("foot"): return tuning.leg_detach_damage * .5
	return INF
