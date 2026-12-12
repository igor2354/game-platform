extends RefCounted

const CLIP = preload("res://resources/core/sofia_3d/sofia_grab_crate.tres")
const FPS := 60.0
const LAST := 37.0
const DURATION := (LAST-1.0)/FPS
const WIDTH := 7

var elapsed := 0.0
var active := false
var track: PackedFloat32Array = CLIP.get_meta("poses")
var slots := PackedInt32Array()
var rests: Array[Basis] = []

func bind(model: Node3D) -> void:
	for name in CLIP.get_meta("bones"):
		var index: int = model.indices[name]
		slots.append(index)
		rests.append(model.rig.get_bone_global_rest(index).basis)

func start() -> void:
	elapsed = 0.0
	active = true

func cancel() -> void:
	active = false
	elapsed = 0.0

func advance(delta: float) -> void:
	if not active: return
	elapsed += delta
	if elapsed>=DURATION+.34: cancel()

func apply_pose(model: Node3D, moving: bool) -> void:
	var sample := clampf(elapsed*FPS,0.0,LAST-1.0)
	var row_a := floori(sample)
	var row_b := mini(row_a+1,int(LAST-1.0))
	var blend := sample-float(row_a)
	var rig: Skeleton3D = model.rig
	var weight := smoothstep(0.0,.10,elapsed)*(1.0-smoothstep(DURATION,DURATION+.34,elapsed))
	var base: Array[Transform3D] = []
	for index in slots: base.append(rig.get_bone_pose(index))
	for slot in slots.size():
		var index := slots[slot]
		var offset := slot*WIDTH
		var a := row_a*slots.size()*WIDTH+offset
		var b := row_b*slots.size()*WIDTH+offset
		var point := Vector3(track[a],track[a+1],track[a+2]).lerp(Vector3(track[b],track[b+1],track[b+2]),blend)
		var qa := Quaternion(track[a+3],track[a+4],track[a+5],track[a+6]).normalized()
		var qb := Quaternion(track[b+3],track[b+4],track[b+5],track[b+6]).normalized()
		rig.set_bone_global_pose(index,Transform3D(Basis(qa.slerp(qb,blend))*rests[slot],point))
	for slot in slots.size():
		var index := slots[slot]
		# Restore the moving gait only after deriving local chest/arm transforms
		# against the sampled pelvis. Otherwise the spine stretches during a push.
		var keep_gait := moving and rig.get_bone_name(index) in ["hip","pelvis","r_thigh","l_thigh","r_shin","l_shin","r_foot","l_foot","r_toes","l_toes"]
		rig.set_bone_pose(index,base[slot] if keep_gait else base[slot].interpolate_with(rig.get_bone_pose(index),weight))
