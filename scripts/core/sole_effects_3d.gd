extends Node3D

const COLORS = preload("res://scripts/core/terra_materials.gd").COLORS
const MAX_EFFECTS := 48
var stage
var previous := Vector3.ZERO
var prior_velocity := Vector3.ZERO
var grounded := false
var travel := 0.0
var wake_delay := 0.0
var wet_steps := 0
var brake_cooldown := 0.0
var step_side := 1.0
var effects: Array[Dictionary] = []
var imprint := SphereMesh.new()
var dust := SphereMesh.new()

func _ready() -> void:
	stage = get_parent()
	previous = stage.player.global_position
	process_physics_priority = 21
	imprint.radius = .5
	imprint.height = 1
	imprint.radial_segments = 8
	imprint.rings = 4
	dust.radius = .5
	dust.height = 1
	dust.radial_segments = 5
	dust.rings = 3

func reset() -> void:
	for effect in effects:
		effect.mesh.queue_free()
	effects.clear()
	previous = stage.player.global_position
	travel = 0
	wet_steps = 0
	wake_delay = 0.0
	grounded = false
	prior_velocity = Vector3.ZERO
	brake_cooldown = 0

func _physics_process(dt: float) -> void:
	if stage.paused:
		return
	var player = stage.player
	var point: Vector3 = player.global_position
	var displacement := absf(point.x-previous.x)
	previous = point
	if not player.tuning.sole_effects_enabled:
		if not effects.is_empty() or wet_steps>0:
			reset()
		return
	for i in range(effects.size()-1,-1,-1):
		var effect := effects[i]
		effect.age += dt
		if effect.age>=effect.duration:
			effect.mesh.queue_free()
			effects.remove_at(i)
			continue
		effect.mesh.position += effect.velocity*dt
		var opacity: float = effect.tint.a*(1.0-effect.age/effect.duration)*player.tuning.sole_effects_opacity
		effect.mesh.material_override.albedo_color.a = opacity
	var on_floor: bool = player.is_on_floor() and not player.climbing and not player.model.death_ragdoll.active and player.health>0
	var velocity: Vector3 = player.get_real_velocity()
	wake_delay = maxf(0,wake_delay-dt)
	if player.medium.depth>.08 and player.medium.kind in ["water","marsh","silt"] and player.health>0 and not player.model.death_ragdoll.active:
		if wake_delay<=0 and (displacement>.002 or player.medium.swimming):
			wake_delay = .18 if displacement>.002 else .55
			var center := Vector3(point.x,player.medium.surface_y+.032,0)
			for side in [-1,1]:
				add_effect(center,Vector3.UP,Vector3(side*.74,0,0),.48,Color(.75,.95,1,.75),false)
				effects.back().mesh.scale = Vector3(.28,.047,.30)*player.tuning.sole_effects_size
	var landing := on_floor and not grounded and prior_velocity.y< -1.8
	brake_cooldown = maxf(0,brake_cooldown-dt)
	var braking := on_floor and grounded and brake_cooldown<=0 and absf(prior_velocity.x)>1.05 and absf(prior_velocity.x)-velocity.x*signf(prior_velocity.x)>.18
	if on_floor and displacement<1.5:
		travel += displacement
		if landing or braking or travel>=.455:
			travel = 0
			contact(point,landing,braking)
	else:
		travel = 0
	grounded = on_floor
	prior_velocity = velocity

func contact(point: Vector3, landing: bool, braking: bool) -> void:
	var foot := point+Vector3(0,0,step_side*.115)
	step_side = -step_side
	var hit := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(foot+Vector3.UP*.22,foot+Vector3.DOWN*.2,1|8))
	if hit.is_empty() or hit.normal.y<.6:
		return
	var surface: String = hit.collider.get_meta("foot_surface","")
	for pad in stage.geometry.foot_pads:
		if pad.rect.has_point(Vector2(hit.position.x*100.97598,760-hit.position.y*100.97598)):
			surface = pad.surface
			break
	if surface=="wet":
		wet_steps = 3
	if surface=="mud" or wet_steps>0:
		var tint := Color(.23,.17,.12,.48) if surface=="mud" else Color(.17,.21,.23,.14*wet_steps)
		add_effect(hit.position+hit.normal*.012,hit.normal,Vector3.ZERO,7.0 if surface=="mud" else 2.5,tint,true)
		if surface!="wet":
			wet_steps = maxi(0,wet_steps-1)
		return
	var kind: int = hit.collider.get_meta("terra_material",3)
	if kind<0 or kind>2 or not (landing or braking):
		return
	if braking:
		brake_cooldown = .25
	var tint: Color = COLORS[kind].lightened(.3)
	tint.a = .62
	for part in (5 if landing else 3):
		var side := float(part%3-1)
		add_effect(hit.position+hit.normal*.035,hit.normal,Vector3.RIGHT*side*.42+hit.normal*.22,.3,tint,false)

func add_effect(point: Vector3, normal: Vector3, velocity: Vector3, duration: float, tint: Color, mark: bool) -> void:
	if effects.size()>=MAX_EFFECTS:
		effects.pop_front().mesh.queue_free()
	var mesh := MeshInstance3D.new()
	mesh.mesh = imprint if mark else dust
	mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var material := StandardMaterial3D.new()
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = tint
	mesh.material_override = material
	add_child(mesh)
	mesh.global_transform = Transform3D(Basis(Quaternion(Vector3.UP,normal)),point)
	mesh.scale = (Vector3(.22,.01,.105) if mark else Vector3(.11,.095,.11))*stage.player.tuning.sole_effects_size
	effects.append({"mesh":mesh,"velocity":velocity,"age":0.0,"duration":duration,"tint":tint})
