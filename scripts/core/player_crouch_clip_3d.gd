extends RefCounted

const CLIP = preload("res://resources/core/sofia_3d/sofia_crouch.tres")
const WIDTH := 7
const FPS := 60.0
const FIRST := 1.0
const ENTRY_END := 36.0
const HOLD_END := 67.0
const LAST := 102.0
enum Stage { OFF, ENTER, HOLD, EXIT, REVERSE_ENTER, REVERSE_EXIT }

var stage := Stage.OFF
var frame := FIRST
var weight := 0.0
var hold_direction := 1.0
var track: PackedFloat32Array = CLIP.get_meta("poses")
var slots := PackedInt32Array()
var rests: Array[Basis] = []

func bind(model: Node3D) -> void:
	for name in CLIP.get_meta("bones"):
		var index: int = model.indices[name]
		slots.append(index)
		rests.append(model.rig.get_bone_global_rest(index).basis)

func reset(short := false) -> void:
	stage = Stage.HOLD if short else Stage.OFF
	frame = ENTRY_END if short else FIRST
	weight = 1.0 if short else 0.0
	hold_direction = 1.0

func update(mode: String, dt: float) -> void:
	if mode not in ["idle", "walk", "run", "sprint", "crouch", "crouch_walk"]:
		reset()
		return
	var short := mode in ["crouch", "crouch_walk"]
	var moving := mode in ["walk", "run", "sprint", "crouch_walk"]
	var advance := maxf(0.0,dt)*FPS
	if short:
		match stage:
			Stage.OFF:
				stage = Stage.ENTER
				frame = FIRST
			Stage.EXIT: stage = Stage.REVERSE_EXIT
			Stage.REVERSE_ENTER: stage = Stage.ENTER
	else:
		match stage:
			Stage.ENTER: stage = Stage.REVERSE_ENTER
			Stage.HOLD:
				stage = Stage.EXIT
				frame = HOLD_END
			Stage.REVERSE_EXIT: stage = Stage.EXIT
	match stage:
		Stage.ENTER:
			frame = minf(ENTRY_END,frame+advance)
			if frame>=ENTRY_END:
				stage = Stage.HOLD
				hold_direction = 1.0
		Stage.HOLD:
			# Ping-pong only the authored breathing/sway section. Never
			# replay the standing frames while the crouch stays toggled.
			frame += advance*hold_direction
			if frame>=HOLD_END:
				frame = maxf(ENTRY_END,HOLD_END-(frame-HOLD_END))
				hold_direction = -1.0
			elif frame<=ENTRY_END:
				frame = minf(HOLD_END,ENTRY_END+(ENTRY_END-frame))
				hold_direction = 1.0
		Stage.EXIT:
			frame = minf(LAST,frame+advance*(1.7 if moving else 1.0))
			if frame>=LAST: stage = Stage.OFF
		Stage.REVERSE_ENTER:
			frame = maxf(FIRST,frame-advance)
			if frame<=FIRST: stage = Stage.OFF
		Stage.REVERSE_EXIT:
			frame = maxf(HOLD_END,frame-advance)
			if frame<=HOLD_END:
				stage = Stage.HOLD
				hold_direction = -1.0
	var wanted := 1.0
	if stage==Stage.OFF:
		wanted = 0.0
	elif stage==Stage.EXIT:
		wanted = 1.0-smoothstep(LAST-10.0,LAST,frame)
	elif stage==Stage.REVERSE_ENTER:
		wanted = smoothstep(FIRST,FIRST+7.0,frame)
	if moving:
		# The authored clip is stationary; don't drag its planted boots
		# through the world. Preserve the existing moving crouch/stand gait.
		if stage==Stage.ENTER:
			wanted *= 1.0-smoothstep(ENTRY_END-15.0,ENTRY_END,frame)
		else:
			wanted = 0.0
	weight = move_toward(weight,wanted,dt/.12) if dt>0 else wanted
	if stage==Stage.OFF:
		weight = 0.0

func apply_pose(model: Node3D) -> void:
	if weight<=0.0: return
	var sample := clampf(frame-FIRST,0.0,LAST-FIRST)
	var stride := slots.size()*WIDTH
	var a := floori(sample)*stride
	var b := mini(floori(sample)+1,int(LAST-FIRST))*stride
	var blend := sample-floorf(sample)
	var rig: Skeleton3D = model.rig
	var base: Array[Transform3D] = []
	if weight<1.0:
		for index in slots: base.append(rig.get_bone_pose(index))
	for slot in slots.size():
		var offset := slot*WIDTH
		var i := a+offset
		var j := b+offset
		var point := Vector3(track[i],track[i+1],track[i+2]).lerp(Vector3(track[j],track[j+1],track[j+2]),blend)
		var qa := Quaternion(track[i+3],track[i+4],track[i+5],track[i+6]).normalized()
		var qb := Quaternion(track[j+3],track[j+4],track[j+5],track[j+6]).normalized()
		rig.set_bone_global_pose(slots[slot],Transform3D(Basis(qa.slerp(qb,blend))*rests[slot],point))
	if weight<1.0:
		for slot in slots.size():
			rig.set_bone_pose(slots[slot],base[slot].interpolate_with(rig.get_bone_pose(slots[slot]),weight))
