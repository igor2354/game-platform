extends RefCounted

# Thigh pitch, shin pitch and toe pitch, in degrees. Front and back legs
# separate after push-off, tuck around the apex and extend for landing.
const JUMP_FRONT := [[-13.0,-28.0,-30.0],[29.0,-43.0,-18.0],[53.0,-43.0,6.0],[24.0,-20.0,11.0],[11.0,-2.0,-2.0]]
const JUMP_BACK := [[-24.0,-34.0,-37.0],[-16.0,-73.0,-33.0],[12.0,-76.0,-22.0],[-4.0,-42.0,-10.0],[-8.0,-18.0,-1.0]]

static func shape_legs(model: Node3D, mode: String, phase: float) -> void:
	if mode=="jump":
		_jump_leg(model,"r_",JUMP_FRONT,phase)
		# The trailing foot finishes its push a little later.
		_jump_leg(model,"l_",JUMP_BACK,phase-.035*sin(PI*phase))
		var movement_speed: float = absf(model.last_horizontal_velocity)
		var lean := lerpf(4.0,13.0,smoothstep(.35,4.0,movement_speed))*(1.0-smoothstep(.55,.95,phase))
		if model.last_horizontal_velocity*model.global_basis.z.x<0.0: lean *= -.55
		_lean(model,lean)
		return
	var rise := smoothstep(.10,.39,phase)
	var cross := smoothstep(.27,.69,phase)
	var land := smoothstep(.65,1.0,phase)
	_leg(model,"r_",lerpf(20.0+62.0*rise,14.0,land),lerpf(-44.0-23.0*rise,-12.0,land),lerpf(-22.0,5.0,cross))
	_leg(model,"l_",lerpf(-8.0+52.0*cross,-14.0,land),lerpf(-46.0-35.0*cross,-23.0,land),lerpf(-31.0,0.0,land))
	var transfer := smoothstep(.34,.62,phase)*(1.0-smoothstep(.72,1.0,phase))
	_lean(model,(11.0+25.0*transfer)*(1.0-land))

static func _lean(model: Node3D, degrees: float) -> void:
	var torso: Vector3 = model._joint("neck1")-model._joint("spine1")
	model._aim("spine1","neck1",torso.rotated(Vector3.RIGHT,deg_to_rad(degrees)))

static func _jump_leg(model: Node3D, prefix: String, poses: Array, phase: float) -> void:
	var sample := clampf(phase,0.0,1.0)*(poses.size()-1)
	var index := mini(floori(sample),poses.size()-2)
	var blend := smoothstep(0.0,1.0,sample-index)
	var a: Array = poses[index]
	var b: Array = poses[index+1]
	_leg(model,prefix,lerpf(a[0],b[0],blend),lerpf(a[1],b[1],blend),lerpf(a[2],b[2],blend))

static func _leg(model: Node3D, prefix: String, thigh: float, shin: float, sole: float) -> void:
	model._aim(prefix+"thigh",prefix+"shin",Vector3.DOWN.rotated(Vector3.RIGHT,-deg_to_rad(thigh)))
	model._aim(prefix+"shin",prefix+"foot",Vector3.DOWN.rotated(Vector3.RIGHT,-deg_to_rad(shin)))
	model._aim(prefix+"foot",prefix+"toes",Vector3.BACK.rotated(Vector3.RIGHT,-deg_to_rad(sole)))

static func align_body(model: Node3D, mode: String, phase: float) -> void:
	# The capsule drives the trajectory. Tucking both legs must not raise
	# the mesh to keep a toe aligned to the nominal ground plane.
	var height := .86+.026*smoothstep(0.0,.19,phase)-.055*smoothstep(.55,1.0,phase) if mode=="jump" else .76
	if mode=="vault":
		height -= .13*smoothstep(.20,.53,phase)*(1.0-smoothstep(.69,1.0,phase))
	var scale: float = model.global_basis.get_scale().y/model.HEIGHT_METERS*model.SOURCE_HEIGHT
	var reference_y := model.global_position.y+height*scale
	var pelvis: Vector3 = model.rig.to_global(model._joint("pelvis"))
	var weight := 1.0-clampf((model.transition_left-.075)/.105,0.0,1.0)
	model.model.position.y += (reference_y-pelvis.y)*weight/model.global_basis.get_scale().y

static func vault_contact(model: Node3D, phase: float, actor: CharacterBody3D) -> void:
	var ledge: Vector3 = actor.traversal_adapter.to3(actor.parkour.ledge)
	var direction: float = actor.parkour.direction
	var forward := Vector3.RIGHT*direction
	var entering := 1.0-clampf((model.transition_left-.02)/.13,0.0,1.0)
	var transfer := smoothstep(.31,.60,phase)*(1.0-smoothstep(.73,1.0,phase))
	var load_shift := (.045+.045*transfer)*entering
	var hip: Transform3D = model.rig.get_bone_global_pose(model.indices.hip)
	hip.origin += model.rig.to_local(model.rig.global_position+forward*load_shift)
	model.rig.set_bone_global_pose(model.indices.hip,hip)
	for slot in 2:
		var prefix := "r_" if slot==0 else "l_"
		var side := -1.0 if slot==0 else 1.0
		var grip := entering*(1.0-smoothstep(.40,.59,phase)) if slot==0 else 0.0
		var palm := ledge+forward*.035+Vector3(0,.026,side*.17*direction)
		var swing := model.global_position+forward*(.25 if slot==0 else .13)+Vector3(0,1.03,side*.32*direction)
		var hand_axis := (forward+Vector3.DOWN*.28).normalized()
		var palm_length: float = model._joint(prefix+"hand").distance_to(model._joint(prefix+"hand_anchor"))*model.rig.global_basis.get_scale().x
		var wrist := swing.lerp(palm,grip)-hand_axis*palm_length
		if slot==1:
			wrist = swing+Vector3.UP*.13*sin(phase*PI)
		var shoulder: Vector3 = model.rig.to_global(model._joint(prefix+"upperarm"))
		var elbow := (shoulder+wrist)*.5+Vector3.DOWN*.25-forward*.12+Vector3.BACK*side*.17*direction
		model._limb(prefix+"upperarm",prefix+"forearm",prefix+"hand",model.rig.to_local(elbow),model.rig.to_local(wrist))
		var forearm: Vector3 = (model.rig.to_global(model._joint(prefix+"hand"))-model.rig.to_global(model._joint(prefix+"forearm"))).normalized()
		var free_axis := (forearm+forward*.30+Vector3.DOWN*.20).normalized()
		preload("res://scripts/core/player_weapon_pose_3d.gd").orient_hand(model,prefix,free_axis.slerp(hand_axis,grip),Vector3.UP)
		if grip>.001: _curl(model,prefix,palm,grip)

static func _curl(model: Node3D, prefix: String, palm: Vector3, weight: float) -> void:
	var local_palm: Vector3 = model.rig.to_local(palm)
	for finger in ["index","mid","ring","pinky"]:
		var base: Transform3D = model.rig.get_bone_global_pose(model.indices[prefix+finger+"1"])
		var inward := 1.0 if base.basis.z.dot(local_palm-base.origin)>=0 else -1.0
		for segment in [1,2,3]:
			model.rig.set_bone_pose_rotation(model.indices[prefix+finger+str(segment)],Quaternion(Vector3.RIGHT,inward*.75*weight))

static func absorb_landing(model: Node3D, depth: float) -> void:
	var r_boot: Transform3D = model.rig.get_bone_global_pose(model.indices.r_foot)
	var l_boot: Transform3D = model.rig.get_bone_global_pose(model.indices.l_foot)
	var hip: Transform3D = model.rig.get_bone_global_pose(model.indices.hip)
	hip.origin.y -= depth
	model.rig.set_bone_global_pose(model.indices.hip,hip)
	_lean(model,depth*95.0)
	_keep_boot(model,"r_",r_boot)
	_keep_boot(model,"l_",l_boot)

static func _keep_boot(model: Node3D, prefix: String, original: Transform3D) -> void:
	var knee: Vector3 = model._joint(prefix+"shin")+Vector3.BACK*.20
	model._limb(prefix+"thigh",prefix+"shin",prefix+"foot",knee,original.origin)
	var boot: Transform3D = model.rig.get_bone_global_pose(model.indices[prefix+"foot"])
	boot.basis = original.basis
	model.rig.set_bone_global_pose(model.indices[prefix+"foot"],boot)
