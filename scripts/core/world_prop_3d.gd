extends RigidBody3D

enum Kind { CRATE, EXPLOSIVE, FUEL, EMPTY, INERT, DEBRIS }
var stage
var kind := Kind.CRATE
var durability := 100.0
var blast_radius_multiplier := 1.0
var fuse := -1.0
var bullet_hits := 0
var dimensions := Vector3(.634,.634,.634)
var finish_pending := false
var is_hanging_load := false
var is_net_load := false
var is_metal_load := false
var impact_speed := 0.0
var impact_cooldown := 0.0
var pause_velocity := Vector3.ZERO
var pause_spin := Vector3.ZERO
var was_paused := false
var handled := false
var laid_down := false
var tipping_after_kick := false

func kick_roll(speed: float) -> void:
	sleeping = false
	if not laid_down:
		tipping_after_kick = true
		axis_lock_angular_x = false
		axis_lock_angular_z = true
		angular_velocity = Vector3(8.5,0,0)
	else:
		angular_velocity.z = -speed/(dimensions.x*.5)
	apply_central_impulse(Vector3(speed,.25 if laid_down else 1.8,0)*mass)

func is_barrel() -> bool:
	return kind != Kind.CRATE and kind != Kind.DEBRIS

func _ready() -> void:
	var barrel := is_barrel()
	mass = 10.0 if barrel else 8.0
	collision_layer = 8
	collision_mask = 1|2|4|8|16
	if not barrel: set_collision_mask_value(3,false)
	axis_lock_linear_z = kind != Kind.DEBRIS
	axis_lock_angular_x = kind != Kind.DEBRIS
	axis_lock_angular_y = kind != Kind.DEBRIS
	continuous_cd = true
	contact_monitor = true
	max_contacts_reported = 4
	body_entered.connect(_on_contact)
	linear_damp = .5
	angular_damp = 2.0
	physics_material_override = PhysicsMaterial.new()
	physics_material_override.friction = .7
	physics_material_override.bounce = .08
	var visual := MeshInstance3D.new()
	var shape := CollisionShape3D.new()
	if barrel:
		var mesh := CylinderMesh.new()
		mesh.top_radius = dimensions.x*.5
		mesh.bottom_radius = mesh.top_radius
		mesh.height = dimensions.y
		visual.mesh = mesh
		var cylinder := CylinderShape3D.new()
		cylinder.radius = mesh.top_radius
		cylinder.height = mesh.height
		shape.shape = cylinder
		durability = stage.ragdoll_settings.barrel_health
	else:
		var mesh := BoxMesh.new()
		mesh.size = dimensions
		visual.mesh = mesh
		var box := BoxShape3D.new()
		box.size = dimensions
		shape.shape = box
	var material := StandardMaterial3D.new()
	material.albedo_color = [Color("96724c"),Color("963a39"),Color("72563b"),Color("737b7e"),Color("416078"),Color("957750")][kind]
	visual.material_override = material
	add_child(visual)
	add_child(shape)
	set_meta("terra_material",3 if not barrel else 4)
	if barrel:
		var label := Label3D.new()
		label.text = ["Ящик","Взрывная","Топливо","Пустая","Негорючая",""][kind]
		label.position.y = dimensions.y*.75
		label.font_size = 36
		label.pixel_size = .003
		label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		add_child(label)

func _physics_process(dt: float) -> void:
	if tipping_after_kick and not stage.paused and not was_paused:
		if absf(global_basis.y.z)>.995:
			tipping_after_kick = false
			laid_down = true
			axis_lock_angular_x = true
			axis_lock_angular_z = false
			global_basis = Basis(Vector3.RIGHT,signf(global_basis.y.z)*PI*.5)
			angular_velocity = Vector3(0,0,-linear_velocity.x/(dimensions.x*.5))
		elif sleeping:
			tipping_after_kick = false
			axis_lock_angular_x = true
			axis_lock_angular_z = false
	impact_cooldown = maxf(0,impact_cooldown-dt)
	if not was_paused:
		impact_speed = linear_velocity.length()
	var should_pause: bool = stage.paused or (is_hanging_load and not stage.ragdoll_settings.hanging_enabled)
	if should_pause != was_paused:
		was_paused = should_pause
		if was_paused:
			pause_velocity = linear_velocity
			pause_spin = angular_velocity
			freeze = true
		else:
			freeze = handled
			linear_velocity = pause_velocity
			angular_velocity = pause_spin
	if was_paused or fuse < 0 or not stage.ragdoll_settings.barrels_enabled or not stage.ragdoll_settings.explosions_enabled:
		return
	fuse -= dt
	if fuse <= 0:
		finish_pending = true
		detonate.call_deferred()
		fuse = -1

func set_handled(value: bool) -> void:
	handled = value
	# Manual carrying and tipping already sweep for obstacles. Treat each pose as
	# stationary so resuming rigid physics doesn't inherit a synthetic velocity.
	freeze_mode = RigidBody3D.FREEZE_MODE_STATIC
	linear_velocity = Vector3.ZERO
	angular_velocity = Vector3.ZERO
	freeze = handled or was_paused
	if not freeze:
		sleeping = false

func world_interactable() -> bool:
	return kind!=Kind.DEBRIS and not is_net_load and not is_hanging_load

func take_projectile_hit(damage: float, point: Vector3, direction: Vector3) -> void:
	if damage <= 0 or finish_pending:
		return
	apply_impulse(direction*minf(1.5,damage*.025),point-global_position)
	if kind == Kind.DEBRIS or is_net_load or (kind != Kind.CRATE and not stage.ragdoll_settings.barrels_enabled):
		return
	bullet_hits += 1
	if kind == Kind.FUEL:
		if bullet_hits >= stage.ragdoll_settings.barrel_leak_hits:
			if not stage.props_3d.leaks.has(self): stage.props_3d.leaks[self] = stage.ragdoll_settings.fuel_capacity
		if stage.ragdoll_settings.fuel_projectile_detonation_enabled and bullet_hits >= stage.ragdoll_settings.fuel_projectile_detonation_hits:
			arm()
		return
	apply_damage(damage)

func take_blast_hit(damage: float, chain: bool) -> void:
	if kind == Kind.EXPLOSIVE or kind == Kind.FUEL:
		if chain and damage > 0:
			apply_damage(damage)
	else:
		apply_damage(damage)

func apply_damage(damage: float) -> void:
	if finish_pending or kind == Kind.DEBRIS or is_net_load or (kind != Kind.CRATE and not stage.ragdoll_settings.barrels_enabled):
		return
	durability -= damage
	if durability > 0:
		return
	if kind == Kind.EXPLOSIVE or kind == Kind.FUEL:
		arm()
	else:
		finish_pending = true
		stage.props_3d.break_prop.call_deferred(self)

func arm() -> void:
	if fuse < 0 and not finish_pending:
		fuse = stage.ragdoll_settings.barrel_fuse

func detonate() -> void:
	if is_queued_for_deletion():
		return
	if stage.paused or not stage.ragdoll_settings.barrels_enabled or not stage.ragdoll_settings.explosions_enabled:
		finish_pending = false
		fuse = 0
		return
	collision_layer = 0
	var profile := stage.ragdoll_settings.snapshot() as CoreExplosionSettings
	profile.explosion_radius *= blast_radius_multiplier
	preload("res://scripts/core/explosion_3d.gd").spawn(stage,global_position,profile,self)
	queue_free()

func _on_contact(body: Node) -> void:
	if stage.paused or impact_cooldown>0:
		return
	var profile: CoreRagdollSettings = stage.ragdoll_settings
	var speed := impact_speed*100.97598
	if not body is CharacterBody3D or not "health" in body or body.health<=0:
		return
	if is_hanging_load and profile.hanging_enabled and profile.hanging_impact_enabled and speed >= profile.hanging_min_speed:
		impact_cooldown = profile.hanging_hit_cooldown
		var material: float = profile.hanging_metal_damage if is_metal_load else (profile.hanging_rubble_damage if is_net_load else profile.hanging_wood_damage)
		var area := pow(maxf(.05,dimensions.x*dimensions.y),profile.hanging_size_influence)
		var damage := minf(profile.hanging_max_damage,.5*mass*impact_speed*impact_speed*profile.hanging_damage_scale*material*area)
		strike_actor.call_deferred(body,damage,speed>=profile.hanging_knockdown_speed,profile.hanging_knockdown_duration)
	elif kind != Kind.CRATE and kind != Kind.DEBRIS and profile.barrels_enabled and profile.barrel_impact_enabled and speed>=profile.barrel_impact_min_speed:
		impact_cooldown = profile.barrel_impact_cooldown
		var damage := speed*profile.barrel_impact_damage_scale
		strike_actor.call_deferred(body,damage,speed>=profile.barrel_knockdown_speed,profile.barrel_knockdown_duration)

func strike_actor(body: CharacterBody3D, damage: float, knockdown: bool, duration: float) -> void:
	if not is_inside_tree() or is_queued_for_deletion() or not is_instance_valid(body) or not body.is_inside_tree() or body.health<=0:
		return
	var direction := (body.global_position-global_position).normalized()
	if body == stage.player:
		body.take_damage(damage)
	else:
		body.take_projectile_hit(damage,global_position,direction)
	if knockdown:
		preload("res://scripts/core/blast_knockdown_3d.gd").start(body,direction*impact_speed,duration)
