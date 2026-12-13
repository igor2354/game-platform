extends RefCounted

const CLIP = preload("res://resources/core/sofia_3d/sofia_run_jump.tres")
const WIDTH := 7
const ENTRY_PHASE := .18

var track: PackedFloat32Array = CLIP.get_meta("poses")
var last: int = CLIP.get_meta("last_frame")
var takeoff: int = CLIP.get_meta("takeoff_frame")
var apex: int = CLIP.get_meta("apex_frame")
var landing: int = CLIP.get_meta("landing_frame")
var slots := PackedInt32Array()
var rest_bases: Array[Basis] = []
var hand_slot := 0
var frame := 0.0
var weight := 0.0
var elapsed := 0.0
var row_a := 0
var row_b := 0
var mix := 0.0

func bind(model: Node3D, source: Resource = CLIP) -> void:
	track = source.get_meta("poses")
	last = source.get_meta("last_frame")
	for name in source.get_meta("bones"):
		var index: int = model.indices[name]
		if name=="r_hand": hand_slot = slots.size()
		slots.append(index)
		rest_bases.append(model.rig.get_bone_global_rest(index).basis)

func update(actor: CharacterBody3D, mode: String, phase: float, dt: float, mantling: bool) -> void:
	weight = 0.0
	if actor.parkour.active: actor.run_jump_motion = 0
	if actor.run_jump_motion==0 or mantling:
		elapsed = 0.0
		return
	if actor.run_jump_motion==1 and mode=="jump":
		elapsed = 0.0
		if phase<ENTRY_PHASE:
			frame = lerpf(0.0,takeoff,phase/ENTRY_PHASE)
		elif phase<.5:
			frame = lerpf(takeoff,apex,inverse_lerp(ENTRY_PHASE,.5,phase))
		else:
			frame = lerpf(apex,landing,inverse_lerp(.5,1.0,phase))
		weight = 1.0
	elif actor.run_jump_motion==2 and actor.is_on_floor() and mode in ["jump","idle","walk","run","sprint"]:
		var speed := absf(actor.velocity.x)
		# Follow the shorter recovery at running speed while allowing the
		# landing pose to settle if the player releases the movement input.
		var recovery_rate := maxf(1.7,speed/.97)
		var recovery := clampf(elapsed,0.0,1.0)
		frame = lerpf(landing,last,recovery)
		weight = 1.0-smoothstep(.70,1.0,recovery)
		elapsed += dt*recovery_rate
		if recovery>=1.0: actor.run_jump_motion = 0
	else:
		actor.run_jump_motion = 0
		elapsed = 0.0
	if weight<=0.0: return
	sample_frame(frame)

func sample_frame(at: float) -> void:
	frame = at
	var stride := (slots.size()+1)*WIDTH
	row_a = floori(frame)*stride
	row_b = mini(floori(frame)+1,last)*stride
	mix = frame-floorf(frame)

func position_at(offset: int) -> Vector3:
	var a := row_a+offset
	var b := row_b+offset
	return Vector3(track[a],track[a+1],track[a+2]).lerp(Vector3(track[b],track[b+1],track[b+2]),mix)

func rotation_at(row: int) -> Quaternion:
	return Quaternion(track[row],track[row+1],track[row+2],track[row+3]).normalized()

func sampled_basis(offset: int) -> Basis:
	return Basis(rotation_at(row_a+offset+3).slerp(rotation_at(row_b+offset+3),mix))

func apply_pose(model: Node3D, airborne: bool) -> void:
	var rig: Skeleton3D = model.rig
	# Snapshot the lower-priority pose before changing parents in this chain.
	var base: Array[Transform3D] = []
	if weight<1.0:
		for index in slots: base.append(rig.get_bone_global_pose(index))
	for slot in slots.size():
		var offset := (slot+1)*WIDTH
		var sampled := Transform3D(sampled_basis(offset)*rest_bases[slot],position_at(offset))
		rig.set_bone_global_pose(slots[slot],base[slot].interpolate_with(sampled,weight) if weight<1.0 else sampled)
	if airborne:
		# Preserve the space under tucked boots without adding a second jump arc.
		var lowest := INF
		for name in ["r_foot","l_foot","r_toes","l_toes"]:
			var boot: Vector3 = model.to_local(rig.to_global(model._joint(name)))
			lowest = minf(lowest,boot.y)
		model.flight_lift = clampf(lowest,0.0,.38)

func uses_authored_weapon(model: Node3D) -> bool:
	if weight<=.01 or model.weapon_pose.is_empty(): return false
	var combat: Node3D = model.weapon_pose.combat
	return (combat.gun.weapon_id=="stg44" and not combat.gun.aiming and not combat.gun.firing
		and not Input.is_action_pressed("core_fire") and combat.gun.reload_left<=0.0 and not combat.inspection.active())

func place_weapon(model: Node3D, pivot_space := false) -> void:
	var combat: Node3D = model.weapon_pose.combat
	var rig: Skeleton3D = model.rig
	var offset := (hand_slot+1)*WIDTH
	var source_hand := Transform3D(sampled_basis(offset)*rest_bases[hand_slot],position_at(offset))
	var source_weapon := Transform3D(sampled_basis(0),position_at(0))
	var live_hand := rig.get_bone_global_pose(slots[hand_slot])
	var world_weapon := rig.global_transform*live_hand*source_hand.affine_inverse()*source_weapon
	if pivot_space:
		combat.pivot.global_transform = world_weapon.orthonormalized()
		return
	var mount: Node3D = combat.stg_model
	var basis := (world_weapon.basis*mount.basis.inverse()).orthonormalized()
	combat.pivot.global_transform = Transform3D(basis,world_weapon.origin-basis*mount.position)
