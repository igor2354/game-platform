extends RefCounted

const CLIP = preload("res://resources/core/sofia_3d/sofia_kick.tres")
const WIDTH := 7
const FPS := 60.0
const FIRST_FRAME := 1
const LAST_FRAME := 88
const CONTACT_FRAME := 43
# The authored preparation lasted .70 s, longer than a zombie's normal
# .40 s attack. Retiming only the lead-in makes it a responsive defence.
const CONTACT_TIME := .30
const ACTIVE_START_FRAME := 30.0
const ACTIVE_END_FRAME := 48.0
const ACTIVE_START_TIME := CONTACT_TIME*(ACTIVE_START_FRAME-FIRST_FRAME)/(CONTACT_FRAME-FIRST_FRAME)
const ACTIVE_END_TIME := CONTACT_TIME+(ACTIVE_END_FRAME-CONTACT_FRAME)/FPS
const DURATION := CONTACT_TIME+(LAST_FRAME-CONTACT_FRAME)/FPS
const STEP_METERS := .625

static func frame_at_time(elapsed: float) -> float:
	if elapsed<=CONTACT_TIME:
		return lerpf(FIRST_FRAME,CONTACT_FRAME,clampf(elapsed/CONTACT_TIME,0,1))
	return minf(LAST_FRAME,CONTACT_FRAME+(elapsed-CONTACT_TIME)*FPS)

static func phase_for_frame(frame: float) -> float:
	var elapsed := CONTACT_TIME*(frame-FIRST_FRAME)/(CONTACT_FRAME-FIRST_FRAME) if frame<=CONTACT_FRAME else CONTACT_TIME+(frame-CONTACT_FRAME)/FPS
	return clampf(elapsed/DURATION,0,1)

static func recovery_step(phase: float) -> float:
	var frame := frame_at_time(clampf(phase,0.0,1.0)*DURATION)
	return STEP_METERS*smoothstep(47.0,76.0,frame)

var track: PackedFloat32Array = CLIP.get_meta("poses")
var slots := PackedInt32Array()
var rests: Array[Basis] = []

func bind(model: Node3D) -> void:
	for name in CLIP.get_meta("bones"):
		var index: int = model.indices[name]
		slots.append(index)
		rests.append(model.rig.get_bone_global_rest(index).basis)

func apply_pose(model: Node3D, phase: float) -> void:
	var sample := frame_at_time(clampf(phase,0.0,1.0)*DURATION)-FIRST_FRAME
	var stride := slots.size()*WIDTH
	var row_a := floori(sample)*stride
	var row_b := mini(floori(sample)+1,LAST_FRAME-FIRST_FRAME)*stride
	var mix := sample-floorf(sample)
	# Merge the authored starting and ending stances with the live stance.
	# The extension and contact use the retimed authored trajectory.
	var weight := smoothstep(0.0,.10,phase)*(1.0-smoothstep(.82,1.0,phase))
	var rig: Skeleton3D = model.rig
	var base: Array[Transform3D] = []
	if weight<1.0:
		for index in slots: base.append(rig.get_bone_pose(index))
	for slot in slots.size():
		var a := row_a+slot*WIDTH
		var b := row_b+slot*WIDTH
		var point := Vector3(track[a],track[a+1],track[a+2]).lerp(Vector3(track[b],track[b+1],track[b+2]),mix)
		point.z -= recovery_step(phase)/model.scale.x
		var qa := Quaternion(track[a+3],track[a+4],track[a+5],track[a+6]).normalized()
		var qb := Quaternion(track[b+3],track[b+4],track[b+5],track[b+6]).normalized()
		var target := Transform3D(Basis(qa.slerp(qb,mix))*rests[slot],point)
		rig.set_bone_global_pose(slots[slot],target)
	# Blend local poses to keep the skeleton connected at both transitions.
	if weight<1.0:
		for slot in slots.size():
			rig.set_bone_pose(slots[slot],base[slot].interpolate_with(rig.get_bone_pose(slots[slot]),weight))
