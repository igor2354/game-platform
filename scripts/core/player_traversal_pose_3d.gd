extends RefCounted

# Thigh pitch, shin pitch and toe pitch, in degrees. Front and back legs
# separate after push-off, tuck around the apex and extend for landing.
const JUMP_FRONT := [[-16.0,-52.0,-25.0],[34.0,-48.0,-12.0],[54.0,-40.0,5.0],[31.0,-18.0,14.0],[12.0,-8.0,3.0]]
const JUMP_BACK := [[-24.0,-37.0,-32.0],[-13.0,-78.0,-29.0],[16.0,-85.0,-24.0],[-9.0,-45.0,-13.0],[-12.0,-25.0,3.0]]

static func shape_legs(model: Node3D, mode: String, phase: float) -> void:
	if mode=="jump":
		_jump_leg(model,"r_",JUMP_FRONT,phase)
		_jump_leg(model,"l_",JUMP_BACK,phase)
		return
	var rise := smoothstep(0.0,.38,phase)
	var cross := smoothstep(.30,.66,phase)
	var land := smoothstep(.65,1.0,phase)
	var vault := mode=="vault"
	_leg(model,"r_",lerpf(20.0+(62.0 if vault else 57.0)*rise,14.0,land),lerpf(-44.0-23.0*rise,-12.0,land),lerpf(-22.0,5.0,cross))
	_leg(model,"l_",lerpf(-8.0+(52.0 if vault else 38.0)*cross,-14.0,land),lerpf(-46.0-35.0*cross,-23.0,land),lerpf(-31.0,0.0,land))
	var torso: Vector3 = model._joint("neck1")-model._joint("spine1")
	var lean := (lerpf(10.0,28.0,cross) if vault else lerpf(19.0,33.0,cross))*(1.0-land)
	model._aim("spine1","neck1",torso.rotated(Vector3.RIGHT,deg_to_rad(lean)))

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
	var height := .86-.06*smoothstep(.72,1.0,phase) if mode=="jump" else .75
	if mode=="ledge_hang" or mode=="mantle":
		height += .17*(1.0-smoothstep(0.0,.38,phase))
	if mode in ["mantle","vault"]:
		height -= .14*sin(PI*smoothstep(.05,.97,phase))
	var scale: float = model.global_basis.get_scale().y/model.HEIGHT_METERS*model.SOURCE_HEIGHT
	var reference_y := model.global_position.y+height*scale
	var pelvis: Vector3 = model.rig.to_global(model._joint("pelvis"))
	var weight := 1.0-clampf(model.transition_left/model.TRANSITION_TIME,0.0,1.0)
	model.model.position.y += (reference_y-pelvis.y)*weight/model.global_basis.get_scale().y

static func contact(model: Node3D, mode: String, phase: float, actor: CharacterBody3D) -> void:
	var ledge: Vector3 = actor.traversal_adapter.to3(actor.parkour.ledge)
	var direction: float = actor.parkour.direction
	var forward := Vector3.RIGHT*direction
	var entering := 1.0-clampf(model.transition_left/.12,0.0,1.0)
	var vault := mode=="vault"
	for slot in 2:
		var prefix := "r_" if slot==0 else "l_"
		var side := -1.0 if slot==0 else 1.0
		var release := .54 if slot==0 else .44
		var grip := entering*(1.0-smoothstep(release,release+.19,phase))
		var palm := ledge+forward*.035+Vector3(0,.026,side*.17*direction)
		var swing := model.global_position+forward*(.25 if slot==0 else .13)+Vector3(0,1.03,side*.32*direction)
		var hand_axis := (forward+Vector3.DOWN*.28).normalized()
		var palm_length: float = model._joint(prefix+"hand").distance_to(model._joint(prefix+"hand_anchor"))*model.rig.global_basis.get_scale().x
		var wrist := swing.lerp(palm,grip)-hand_axis*palm_length
		if vault and slot==1:
			wrist = swing+Vector3.UP*.13*sin(phase*PI)
			grip = 0.0
		var shoulder: Vector3 = model.rig.to_global(model._joint(prefix+"upperarm"))
		var elbow := (shoulder+wrist)*.5+Vector3.DOWN*.25-forward*.12+Vector3.BACK*side*.17*direction
		model._limb(prefix+"upperarm",prefix+"forearm",prefix+"hand",model.rig.to_local(elbow),model.rig.to_local(wrist))
		var forearm: Vector3 = (model.rig.to_global(model._joint(prefix+"hand"))-model.rig.to_global(model._joint(prefix+"forearm"))).normalized()
		var free_axis := (forearm+forward*.30+Vector3.DOWN*.20).normalized()
		preload("res://scripts/core/player_weapon_pose_3d.gd").orient_hand(model,prefix,free_axis.slerp(hand_axis,grip),Vector3.UP)
		if grip>.001: _curl(model,prefix,palm,grip)
	if mode=="mantle":
		var plant := smoothstep(.39,.55,phase)*(1.0-smoothstep(.72,.93,phase))
		if plant>.001: _plant_front_foot(model,actor,ledge,forward,plant)

static func _curl(model: Node3D, prefix: String, palm: Vector3, weight: float) -> void:
	var local_palm: Vector3 = model.rig.to_local(palm)
	for finger in ["index","mid","ring","pinky"]:
		var base: Transform3D = model.rig.get_bone_global_pose(model.indices[prefix+finger+"1"])
		var inward := 1.0 if base.basis.z.dot(local_palm-base.origin)>=0 else -1.0
		for segment in [1,2,3]:
			model.rig.set_bone_pose_rotation(model.indices[prefix+finger+str(segment)],Quaternion(Vector3.RIGHT,inward*.75*weight))

static func _plant_front_foot(model: Node3D, actor: CharacterBody3D, ledge: Vector3, forward: Vector3, weight: float) -> void:
	var rest: Transform3D = model.rig.get_bone_global_rest(model.indices.r_foot)
	var tip: Vector3 = model.rig.get_bone_global_rest(model.indices.r_toes).origin
	var toe_offset := rest.affine_inverse()*tip
	var contact: Vector3 = ledge+forward*.29-Vector3.BACK*.10*actor.parkour.direction
	var hit: Dictionary = actor.ray(contact+Vector3.UP*.22,contact-Vector3.UP*.16)
	if hit.is_empty() or hit.normal.y<.65: return
	var aim: Vector3 = model.rig.to_local(hit.position+Vector3.UP*.025)-rest.basis*toe_offset
	var ankle: Vector3 = model._joint("r_foot")
	var knee: Vector3 = model._joint("r_thigh")+Vector3(0,-.25,.36)
	model._limb("r_thigh","r_shin","r_foot",knee,ankle.lerp(aim,weight))
	var pose: Transform3D = model.rig.get_bone_global_pose(model.indices.r_foot)
	pose.basis = pose.basis.slerp(rest.basis,weight)
	model.rig.set_bone_global_pose(model.indices.r_foot,pose)
