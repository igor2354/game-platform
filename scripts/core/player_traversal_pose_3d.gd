extends RefCounted

# Thigh pitch, shin pitch and toe pitch, in degrees. Front and back legs
# separate after push-off, tuck around the apex and extend for landing.
const JUMP_FRONT := [[-13.0,-28.0,-30.0],[29.0,-43.0,-18.0],[53.0,-43.0,6.0],[24.0,-20.0,11.0],[11.0,-2.0,-2.0]]
const JUMP_BACK := [[-24.0,-34.0,-37.0],[-16.0,-73.0,-33.0],[12.0,-76.0,-22.0],[-4.0,-42.0,-10.0],[-8.0,-18.0,-1.0]]

static func jump(model: Node3D, phase: float) -> void:
	_jump_leg(model,"r_",JUMP_FRONT,phase)
	# The trailing foot finishes its push a little later.
	_jump_leg(model,"l_",JUMP_BACK,phase-.035*sin(PI*phase))
	var movement_speed: float = absf(model.last_horizontal_velocity)
	var lean := lerpf(4.0,13.0,smoothstep(.35,4.0,movement_speed))*(1.0-smoothstep(.55,.95,phase))
	if model.last_horizontal_velocity*model.global_basis.z.x<0.0: lean *= -.55
	_lean(model,lean)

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

static func align_jump(model: Node3D, phase: float) -> void:
	# The capsule drives the trajectory. Tucking both legs must not raise
	# the mesh to keep a toe aligned to the nominal ground plane.
	var height := .86+.026*smoothstep(0.0,.19,phase)-.055*smoothstep(.55,1.0,phase)
	var scale: float = model.global_basis.get_scale().y/model.HEIGHT_METERS*model.SOURCE_HEIGHT
	var reference_y := model.global_position.y+height*scale
	var pelvis: Vector3 = model.rig.to_global(model._joint("pelvis"))
	var weight := 1.0-clampf((model.transition_left-.075)/.105,0.0,1.0)
	model.model.position.y += (reference_y-pelvis.y)*weight/model.global_basis.get_scale().y

static func vault(model: Node3D, actor: CharacterBody3D, t: float) -> void:
	var route = actor.parkour
	var entry: Vector3 = actor.traversal_adapter.to3(route.entry_feet)
	var edge: Vector3 = actor.traversal_adapter.to3(route.ledge)
	var exit: Vector3 = actor.traversal_adapter.to3(route.destination)
	var forward := Vector3.RIGHT * float(route.direction)
	var size: float = model.global_basis.get_scale().y * model.SOURCE_HEIGHT / model.HEIGHT_METERS
	var load := smoothstep(.0,.17,t)
	var rise := smoothstep(.19,.49,t)
	var land := smoothstep(.70,1.0,t)
	var reach := smoothstep(.0,.25,t) * (1.0-smoothstep(.33,.72,t))
	var low := 1.0-smoothstep(.50,1.05,(edge.y-entry.y)/size)
	var lean := (43.0+low*30.0)*reach + 14.0*smoothstep(.12,.48,t)
	if route.free_hop: lean = 18.0*reach+12.0*sin(PI*t)
	var torso := Basis(Vector3.RIGHT,deg_to_rad(lean))
	# Drop the right shoulder toward the support, with the head looking ahead.
	if not route.free_hop: torso = torso * Basis(Vector3.BACK,deg_to_rad(17.0*reach))
	model._aim("spine1","neck1",torso.y)
	var neck: Transform3D = model.rig.get_bone_global_pose(model.indices.neck1)
	neck.basis = Basis(Vector3.RIGHT,deg_to_rad(-lean*.68))*neck.basis
	model.rig.set_bone_global_pose(model.indices.neck1,neck)

	# Approach the near edge before sweeping across a wide obstacle.
	var span := absf(exit.x-entry.x)
	var approach := absf(edge.x-entry.x)
	var advance := approach-.37*size
	var hip := entry + forward*(advance*smoothstep(.03,.43,t)+(span-advance)*smoothstep(.29,.92,t))
	var crouched := entry.y+size*(.97-(.14+.135*low)*load)
	var peak := maxf(edge.y+.60*size,entry.y+1.08*size)
	if route.free_hop:
		crouched = entry.y+size*(.96-.13*load)
		peak += .065*size
		hip.x = lerpf(entry.x,exit.x,smoothstep(.11,.95,t))
	hip.y = lerpf(lerpf(crouched,peak,rise),exit.y+.89*size,land)
	var pelvis: Vector3 = model.rig.to_global(model._joint("pelvis"))
	model.model.position += model.global_basis.inverse()*(hip-pelvis)

	var width: float = route.vault_width / actor.U
	for leading in [true,false]:
		var prefix := "r_" if leading else "l_"
		var side := Vector3.BACK * (1.0 if leading else -1.0) * forward.x
		_vault_boot(model,prefix,leading,hip,forward,side,entry,exit,edge,width,size,t)
		if route.free_hop:
			var swing := sin(PI*t)*(.32 if leading else -.28)
			model._aim(prefix+"upperarm",prefix+"forearm",Vector3(0,-.28,swing))
			model._aim(prefix+"forearm",prefix+"hand",Vector3(0,.1+swing,.29))
			model._aim(prefix+"hand",prefix+"hand_anchor",Vector3(0,.06+swing,.29))
		else:
			_vault_arm(model,prefix,leading,forward,side,edge,width,size,t)

static func _vault_boot(model: Node3D, prefix: String, leading: bool, hip: Vector3,
		forward: Vector3, side: Vector3, entry: Vector3, exit: Vector3, edge: Vector3,
		width: float, size: float, t: float) -> void:
	# Knees lead the ankles. Lift before crossing the lip, then unfold
	# the leading leg while the trailing heel still clears the far edge.
	var lift := smoothstep(.115,.39,t) if leading else smoothstep(.18,.48,t)
	var lower := smoothstep(.73,.98,t) if leading else smoothstep(.82,1.0,t)
	var fold := lift*(1.0-lower)
	var stride := lerpf(-.09,.27,smoothstep(.31,.60,t)) if leading else lerpf(-.32,.08,smoothstep(.48,.81,t))
	var ankle := entry-forward*.05*size
	var landing := exit+forward*(.10 if leading else -.14)*size
	ankle = ankle.lerp(hip+forward*stride*size,lift).lerp(landing,lower)
	ankle += side*size*(.10+.05*fold)
	var pitch := lerpf(-33.0,-13.0 if leading else -50.0,fold)
	var toe := Vector3.BACK.rotated(Vector3.RIGHT,-deg_to_rad(pitch))
	var top := edge.y+size*(.080-toe.y*.165)
	var folded_y := maxf(top,hip.y-(.33 if leading else .38)*size)
	ankle.y = lerpf(lerpf(entry.y+.16*size,folded_y,lift),exit.y+.16*size,lower)
	# Keep the boot behind the front face until the toes can pass above it.
	var along := (ankle-edge).dot(forward)
	var before := 1.0-smoothstep(top-.15*size,top,ankle.y)
	if t<.55:
		ankle -= forward*maxf(0.0,along+.23*size)*before
	else:
		ankle += forward*maxf(0.0,width+.10*size-along)*before
	var thigh: Vector3 = model.rig.to_global(model._joint(prefix+"thigh"))
	# Keep the shin folding behind the thigh on higher rails.
	ankle.y = minf(ankle.y,thigh.y-.175*size)
	var offset := ankle-thigh
	var pole := forward*(-offset.y)+Vector3.UP*offset.dot(forward)
	var knee := thigh+pole.normalized()*.40*size+side*.08*size
	model._limb(prefix+"thigh",prefix+"shin",prefix+"foot",model.rig.to_local(knee),model.rig.to_local(ankle))
	model._aim(prefix+"foot",prefix+"toes",toe)

static func _vault_arm(model: Node3D, prefix: String, support: bool, forward: Vector3,
		side: Vector3, edge: Vector3, width: float, size: float, t: float) -> void:
	var shoulder: Vector3 = model.rig.to_global(model._joint(prefix+"upperarm"))
	var swing := smoothstep(.08,.46,t)*(1.0-smoothstep(.52,1.0,t))
	var reach := smoothstep(.54,.87,t)
	var fore := -.29*swing+.13*reach if support else .32*swing-.06*reach
	var wrist := shoulder+size*(forward*fore+side*(.04+.16*swing)+Vector3.DOWN*(.49-.27*swing-.09*reach))
	var grip := smoothstep(.0,.16,t)*(1.0-smoothstep(.38,.54,t)) if support else 0.0
	var palm := edge+forward*minf(width*.5,.10*size)+(side*.30+Vector3.UP*.035)*size
	var axis := (forward+Vector3.DOWN*.25).normalized()
	var length: float = model._joint(prefix+"hand").distance_to(model._joint(prefix+"hand_anchor"))*model.rig.global_basis.get_scale().x
	wrist = wrist.lerp(palm-axis*length,grip)
	if support:
		wrist.y += .14*size*sin(grip*PI)
	else:
		wrist.y += .22*size*smoothstep(.03,.24,t)*(1.0-smoothstep(.25,.55,t))
	var arm := wrist-shoulder
	var pole := forward*arm.y-Vector3.UP*arm.dot(forward)
	var elbow := shoulder+pole+side*.19*size
	model._limb(prefix+"upperarm",prefix+"forearm",prefix+"hand",model.rig.to_local(elbow),model.rig.to_local(wrist))
	var forearm: Vector3 = model._joint(prefix+"hand")-model._joint(prefix+"forearm")
	var planted: Vector3 = model.rig.global_basis.inverse()*axis
	model._aim(prefix+"hand",prefix+"hand_anchor",forearm.normalized().slerp(planted.normalized(),grip))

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
