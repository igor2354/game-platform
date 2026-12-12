extends RefCounted

const CLIP = preload("res://resources/core/sofia_3d/sofia_mantle_user.tres")
const RUNNING_CLIP = preload("res://resources/core/sofia_3d/sofia_mantle_running_jump.tres")
const STANDING_CLIP = preload("res://resources/core/sofia_3d/sofia_mantle_standing_jump.tres")
const PARKOUR = preload("res://scripts/core/parkour_3d.gd")
const LANDMARKS := 5
const STAND_TAKEOFF_FRAME := 18.0
const STAND_CATCH_FRAME := 24.0
const STAND_PULL_FRAME := 33.0
const STAND_BODY_ABOVE_FRAME := 67.0
const STAND_CLEAR_FRAME := 89.0
const RUN_CATCH_FRAME := 9.0
const RUN_PULL_FRAME := 33.0
const RUN_BODY_ABOVE_FRAME := 65.0
const RUN_CLEAR_FRAME := 89.0
const HANG_FRAME := 12.0
const BODY_ABOVE_LEDGE_FRAME := 33.0
const CLEAR_LEDGE_FRAME := 57.0

var poses: PackedFloat32Array = CLIP.get_meta("poses")
var bones: PackedStringArray = CLIP.get_meta("bones")
var first_frame: int = CLIP.get_meta("first_frame")
var last_frame: int = CLIP.get_meta("last_frame")
var stride: int = CLIP.get_meta("step")
var indices := PackedInt32Array()
var rests: Array[Basis] = []
var mesh_origin := Vector2.ZERO
var offset := Vector3.ZERO
var weight := 0.0
var frame := 0.0
var a := 0
var b := 0
var fraction := 0.0
var running := false
var standing := false

func bind(model: Node3D) -> void:
	mesh_origin = Vector2(model.model.position.x,model.model.position.z)
	for bone in bones:
		var index: int = model.indices[bone]
		indices.append(index)
		rests.append(model.rig.get_bone_global_rest(index).basis)

func can_play(actor: CharacterBody3D, mode: String) -> bool:
	if mode=="jump": return actor.reaching_ledge()
	return actor.parkour.active and actor.parkour.kind=="mantle" and mode in ["ledge_jump","ledge_hang","mantle"]

func reset() -> void:
	offset = Vector3.ZERO
	weight = 0.0
	frame = 0.0

func begin_frame(model: Node3D, active: bool, delta: float) -> void:
	model.model.position.x = mesh_origin.x
	model.model.position.z = mesh_origin.y
	weight = move_toward(weight,1.0 if active else 0.0,delta/.09 if delta>0.0 else 1.0)
	if not active:
		frame = 0.0
		offset = offset.move_toward(Vector3.ZERO,maxf(0.0,delta)*10.0)

func sample(model: Node3D, actor: CharacterBody3D, mode: String, phase: float) -> void:
	var run_clip: bool = mode=="jump" or actor.parkour.running_grab
	var stand_clip: bool = actor.parkour.standing_grab
	if run_clip!=running or stand_clip!=standing:
		running = run_clip
		standing = stand_clip
		var clip := STANDING_CLIP if standing else RUNNING_CLIP if running else CLIP
		first_frame = clip.get_meta("first_frame")
		last_frame = clip.get_meta("last_frame")
		poses = clip.get_meta("poses")
		stride = clip.get_meta("step")
	var hang_end := STAND_PULL_FRAME if standing else RUN_PULL_FRAME if running else HANG_FRAME
	var body_above := STAND_BODY_ABOVE_FRAME if standing else RUN_BODY_ABOVE_FRAME if running else BODY_ABOVE_LEDGE_FRAME
	var clear_edge := STAND_CLEAR_FRAME if standing else RUN_CLEAR_FRAME if running else CLEAR_LEDGE_FRAME
	if mode=="jump":
		var launch: Vector3 = actor.traversal_adapter.to3(actor.parkour.running_launch)
		var edge: Vector3 = actor.traversal_adapter.to3(actor.parkour.running_target)
		var grab_x: float = edge.x-actor.parkour.running_direction*(actor.radius+actor.value("parkour_reach"))
		var approach := clampf(inverse_lerp(launch.x,grab_x,actor.position.x),0.0,1.0)
		frame = lerpf(first_frame,RUN_CATCH_FRAME,approach)
	elif mode=="ledge_jump":
		if phase<PARKOUR.STANDING_TAKEOFF:
			frame = lerpf(first_frame,STAND_TAKEOFF_FRAME,phase/PARKOUR.STANDING_TAKEOFF)
		else:
			frame = lerpf(STAND_TAKEOFF_FRAME,STAND_CATCH_FRAME,inverse_lerp(PARKOUR.STANDING_TAKEOFF,1.0,phase))
	elif mode=="ledge_hang":
		var hold := 1.0-float(actor.parkour.hang_time)/maxf(.001,actor.parkour.hang_duration)
		var catch_frame: float = STAND_CATCH_FRAME if standing else RUN_CATCH_FRAME if running else first_frame
		frame = lerpf(catch_frame,hang_end,clampf(hold,0.0,1.0))
	else:
		var segment := clampf(phase,0.0,1.0)*3.0
		if segment<1.0: frame = lerpf(hang_end,body_above,segment)
		elif segment<2.0: frame = lerpf(body_above,clear_edge,segment-1.0)
		else: frame = lerpf(clear_edge,last_frame,segment-2.0)

	var sample_index := frame-first_frame
	a = floori(sample_index)*stride
	b = mini(floori(sample_index)+1,last_frame-first_frame)*stride
	fraction = sample_index-floorf(sample_index)
	var rig: Skeleton3D = model.rig
	for slot in range(indices.size()):
		var i := indices[slot]
		var channel := LANDMARKS*3+slot*4
		var rotation := read_rotation(a+channel).slerp(read_rotation(b+channel),fraction)
		var pose := rig.get_bone_global_pose(i)
		pose.basis = Basis(rotation)*rests[slot]
		rig.set_bone_global_pose(i,pose)

func read_rotation(i: int) -> Quaternion:
	return Quaternion(poses[i],poses[i+1],poses[i+2],poses[i+3]).normalized()

func landmark(slot: int) -> Vector3:
	var x := a+slot*3
	var y := b+slot*3
	return Vector3(poses[x],poses[x+1],poses[x+2]).lerp(Vector3(poses[y],poses[y+1],poses[y+2]),fraction)

func place(model: Node3D, actor: CharacterBody3D, mode: String) -> void:
	if mode=="jump":
		var edge: Vector3 = actor.traversal_adapter.to3(actor.parkour.running_target)
		var size: float = model.global_basis.get_scale().x*model.SOURCE_HEIGHT/model.HEIGHT_METERS
		var target := model.global_position+Vector3.UP*(.83*size)
		var ledge_height := edge.y+landmark(0).y*size
		target.y = lerpf(target.y,clampf(ledge_height,target.y-.28,target.y+.28),smoothstep(4.0,RUN_CATCH_FRAME,frame))
		place_hip(model,target)
		return
	var edge: Vector3 = actor.traversal_adapter.to3(actor.parkour.ledge)
	var entry: Vector3 = actor.traversal_adapter.to3(actor.parkour.entry_feet)
	var destination: Vector3 = actor.traversal_adapter.to3(actor.parkour.destination)
	var direction: float = actor.parkour.direction
	# Use the actual wall direction, independent of temporary visual yaw or aim.
	var orientation := Basis(Vector3.UP,PI*.5*direction)
	var size: float = model.global_basis.get_scale().x*model.SOURCE_HEIGHT/model.HEIGHT_METERS
	var hip := landmark(0)
	var base := edge
	# Match the clip's end to the controller's actual target, including an
	# uneven landing. Bring in this correction after the reach over the edge.
	var tail := (last_frame-first_frame)*stride
	var source_end := Vector3(poses[tail],poses[tail+1],poses[tail+2])*size
	var clear_edge := STAND_CLEAR_FRAME if standing else RUN_CLEAR_FRAME if running else CLEAR_LEDGE_FRAME
	var exit_blend := smoothstep(clear_edge,last_frame,frame)
	base += (destination-edge-Vector3(direction*source_end.z,0,0))*exit_blend
	if not running and not standing:
		var initial_blend := 1.0-smoothstep(HANG_FRAME,24.0,frame)
		var source_hang_forward := poses[(int(HANG_FRAME)-first_frame)*stride+2]*size
		base.x += clampf(entry.x-edge.x-direction*source_hang_forward,-.19,.19)*initial_blend
	var target := base+orientation*(hip*size)
	if mode=="ledge_jump":
		var launch: Vector3 = actor.traversal_adapter.to3(actor.parkour.standing_launch)
		var source_start := orientation*(Vector3(poses[0],poses[1],poses[2])*size)
		var start_correction := launch+Vector3.UP*(.88*size)-edge-source_start
		target += start_correction*(1.0-smoothstep(STAND_TAKEOFF_FRAME,STAND_CATCH_FRAME,frame))
	elif not standing and not running and actor.parkour.entry_grounded and frame<25.0:
		var boot_floor := base.y+minf(landmark(3).y,landmark(4).y)*size
		target.y += clampf(entry.y+.018-boot_floor,0.0,.38)*(1.0-smoothstep(12.0,25.0,frame))
	place_hip(model,target)
	# Keep the authored wrist motion relative to the real edge during support.
	var grip := weight*(1.0-smoothstep(72.0,81.0,frame)) if running else weight*smoothstep(1.0,9.0,frame)*(1.0-smoothstep(40.0,49.0,frame))
	if standing: grip = weight*smoothstep(21.0,STAND_CATCH_FRAME,frame)*(1.0-smoothstep(70.0,75.0,frame))
	if grip>.001:
		keep_grip(model,"r_",edge+orientation*(landmark(1)*size),grip)
		keep_grip(model,"l_",edge+orientation*(landmark(2)*size),grip)

func place_hip(model: Node3D, position: Vector3) -> void:
	var neutral_hip: Vector3 = model.rig.to_global(model._joint("hip"))
	offset = model.global_basis.inverse()*(position-neutral_hip)*weight
	model.model.position += offset

func keep_grip(model: Node3D, prefix: String, target: Vector3, strength: float) -> void:
	var rig: Skeleton3D = model.rig
	var index: int = model.indices[prefix+"hand"]
	var pose := rig.get_bone_global_pose(index)
	var elbow: Vector3 = model._joint(prefix+"forearm")
	var wrist := pose.origin.lerp(rig.to_local(target),strength)
	if wrist.distance_squared_to(pose.origin)<.000001: return
	model._limb(prefix+"upperarm",prefix+"forearm",prefix+"hand",elbow,wrist)
	pose.origin = model._joint(prefix+"hand")
	rig.set_bone_global_pose(index,pose)

func release_offset(model: Node3D) -> void:
	model.model.position += offset
