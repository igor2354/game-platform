extends RefCounted
## Map-local effects. Only airborne particles are simulated. Static batches are
## children of the stage so fog, frustum culling and scene teardown still work.
const PAGE := 64
const CELL := 3.0
const U := 100.97598
class Particle:
	var point: Vector3
	var velocity: Vector3
	var radius: float
	var gravity: float
	var age := 0.0
	var stretch_time := .15
	var tint: Color
	var angle := 0.0
	var spin := 0.0
	var flesh := false
	var trail := 0
	var next_drop := .07
	var checked := 0.0
	var slide := 0.0
	var puddle := 0.0

var stage: Node3D
var rng := RandomNumberGenerator.new()
var flying: Array[Particle] = []
var pages := {}
var marks := {}
var bottom := -60.0
var meshes: Array[Mesh] = []
var streams: Array[MultiMesh] = []
var pending: Array[Particle] = []
var landed := 0
var stains := 0
var ray := PhysicsRayQueryParameters3D.new()

func setup(level: Node3D) -> void:
	stage = level
	if "bounds" in level.geometry: bottom = level.geometry.point(level.geometry.bounds.end).y-6
	ray.collision_mask = 1
	for kind in 2:
		var mesh := SphereMesh.new()
		mesh.radial_segments = 14 if kind==0 else 12
		mesh.rings = 3 if kind==0 else 5
		mesh.radius = 1
		mesh.height = 2
		var material := StandardMaterial3D.new()
		material.vertex_color_use_as_albedo = true
		material.vertex_color_is_srgb = true
		material.roughness = .42
		material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_DEPTH_PRE_PASS
		var shape:Mesh = mesh
		if kind==0:
			# Irregular edge, flat upper surface instead of a glossy half-ball.
			var data := mesh.surface_get_arrays(0)
			var points:PackedVector3Array = data[Mesh.ARRAY_VERTEX]
			var normals:PackedVector3Array = data[Mesh.ARRAY_NORMAL]
			for i in points.size():
				var v := points[i]
				var a := atan2(v.z,v.x)
				var radial := 1.0+.12*sin(3*a)+.07*cos(5*a)
				points[i] = Vector3(v.x*radial,v.y,v.z*radial)
				if v.y>.01: normals[i] = Vector3.UP
			data[Mesh.ARRAY_VERTEX] = points
			data[Mesh.ARRAY_NORMAL] = normals
			var fluid := ArrayMesh.new()
			fluid.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,data)
			shape = fluid
		if kind==1:
			# Asymmetric, constricted lobes in one mesh, with a flattened underside.
			var arrays := mesh.surface_get_arrays(0)
			var vertices:PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			for i in vertices.size():
				var p := vertices[i]
				var width := .79-.23*cos(p.x*7.0)+.1*p.x
				vertices[i] = Vector3(p.x,maxf(-.65,p.y*width),p.z*width+.28*sin(p.x*4))
			arrays[Mesh.ARRAY_VERTEX] = vertices
			var organic := ArrayMesh.new()
			organic.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
			shape = organic
		shape.surface_set_material(0,material)
		meshes.append(shape)
		var node := batch(kind,Vector3.ZERO,false)
		streams.append(node.multimesh)

func batch(kind:int, center:Vector3, settled:bool) -> MultiMeshInstance3D:
	var node := MultiMeshInstance3D.new()
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = meshes[kind]
	mm.instance_count = PAGE
	mm.visible_instance_count = 0
	node.multimesh = mm
	stage.add_child(node)
	node.global_position = center
	if settled:
		node.add_to_group("anatomical_fragments_3d")
	return node

func clear() -> void:
	flying.clear()
	pending.clear()
	for mm in streams: mm.visible_instance_count = 0
	for group in pages.values():
		for node in group: node.queue_free()
	pages.clear()
	marks.clear()
	landed = 0
	stains = 0

func scatter(at:Vector3,direction:Vector3,s:CoreShootingSettings,tissue:=1.0) -> void:
	if not s.flesh_enabled: return
	var axis := direction.normalized() if direction.length_squared()>.001 else Vector3.RIGHT
	for i in int(s.flesh_count):
		var p := Particle.new()
		p.flesh = true
		p.point = at
		p.velocity = axis.rotated(Vector3.BACK,deg_to_rad(rng.randf_range(-s.flesh_spread,s.flesh_spread)))*s.flesh_reach*rng.randf_range(.54,1.24)
		p.velocity += Vector3(0,s.flesh_lift*rng.randf_range(.4,1.4),rng.randf_range(-.44,.44))
		p.gravity = s.flesh_gravity
		p.radius = rng.randf_range(.044,.094)*s.flesh_size*tissue
		p.spin = rng.randf_range(-1,1)*s.flesh_spin
		p.angle = rng.randf_range(-PI,PI)
		p.slide = s.flesh_slide
		p.trail = int(s.flesh_trail) if s.enemy_impact_enabled else 0
		p.next_drop = rng.randf_range(.025,.11)
		p.puddle = s.flesh_pool*rng.randf_range(.73,1.21) if s.impact_pools and s.enemy_impact_enabled else 0
		p.tint = Color("751b20").lerp(Color("ac5042"),rng.randf()*.65)
		p.tint.a = s.flesh_opacity
		flying.append(p)

func droplet(at:Vector3,v:Vector3,r:float,s:CoreShootingSettings) -> Particle:
	var p := Particle.new()
	p.point = at
	p.velocity = v
	p.gravity = s.enemy_impact_gravity/U
	p.stretch_time = s.enemy_impact_duration
	p.radius = r
	p.tint = Color("91101a").lerp(Color("500309"),rng.randf())
	p.tint.a = s.enemy_impact_opacity
	p.puddle = maxf(.012,r*2.6)*s.drop_pool_scale if s.impact_pools else 0
	return p

func spray(at:Vector3,direction:Vector3,s:CoreShootingSettings) -> void:
	var axis := Vector2(direction.x,direction.y).normalized()
	if axis.is_zero_approx(): axis = Vector2.RIGHT
	for i in int(s.enemy_impact_count):
		var dir := axis.rotated(deg_to_rad(rng.randf_range(-s.enemy_impact_spread,s.enemy_impact_spread)))
		var speed := rng.randf_range(90,370)*s.enemy_impact_reach/U
		if i%5==0: speed *= -.35
		var r := rng.randf_range(.003,.0085)*s.enemy_impact_size
		flying.append(droplet(at,Vector3(dir.x*speed,dir.y*speed,rng.randf_range(-.36,.36)),r*2 if i%4==0 else r,s))

func deposit(at:Vector3,normal:Vector3,size:Vector3,color:Color,kind:int) -> void:
	var cell := Vector3i((at/CELL).floor())
	var key := Vector4i(cell.x,cell.y,cell.z,kind)
	var center := (Vector3(cell)+Vector3.ONE*.5)*CELL
	var tangent := normal.cross(Vector3.BACK)
	if tangent.length_squared()<.001: tangent = normal.cross(Vector3.RIGHT)
	tangent = tangent.normalized()
	var basis := Basis(tangent,normal,tangent.cross(normal))
	basis = basis.rotated(normal,rng.randf_range(-.65,.65)).scaled_local(size)
	var pose := Transform3D(basis,at-center+normal*(size.y*.65))
	if not pages.has(key): pages[key] = []
	var group:Array = pages[key]
	if group.is_empty() or group.back().multimesh.visible_instance_count==PAGE:
		group.append(batch(kind,center,true))
	var mm:MultiMesh = group.back().multimesh
	var slot := mm.visible_instance_count
	mm.set_instance_transform(slot,pose)
	mm.set_instance_color(slot,color)
	mm.visible_instance_count = slot+1

func stain(at:Vector3,n:Vector3,r:float,alpha:float) -> void:
	if r<=0: return
	# Skip spots already covered by a larger stain on the same surface.
	var pos := Vector3i((at/.026).floor())
	var key := Vector4i(pos.x,pos.y,pos.z,n.abs().max_axis_index())
	if marks.get(key,0.0)>=r: return
	marks[key] = r
	var tint := Color("590911").lerp(Color("810d12"),rng.randf())
	tint.a = alpha
	deposit(at,n,Vector3(r,clampf(r*.12,.002,.006),r*rng.randf_range(.58,.98)),tint,0)
	stains += 1

func collide(p:Particle,hit:Dictionary,space:PhysicsDirectSpaceState3D) -> bool:
	var n:Vector3 = hit.normal
	var at:Vector3 = hit.position
	if n.length_squared()<.5: return false
	if p.flesh and n.y<.46:
		stain(at,n,p.puddle*.42,p.tint.a)
		p.point = at+n*.006
		p.velocity = p.velocity.slide(n)*.42
		return false
	if p.flesh:
		# A heavy, soft piece loses its energy on the first supporting contact.
		# Check the short smear against the actual floor to avoid crossing a ledge.
		var end := at+p.velocity.slide(n).limit_length(1)*p.slide
		ray.from = end+n*.04
		ray.to = end-n*.04
		var support := space.intersect_ray(ray)
		if not support.is_empty() and support.normal.dot(n)>.95:
			at = support.position
			n = support.normal
		deposit(at,n,Vector3(1,.34,.49)*p.radius,p.tint,1)
		landed += 1
	stain(at,n,p.puddle,p.tint.a)
	return true

func tick(dt:float,s:CoreShootingSettings) -> void:
	if flying.is_empty() or dt<=0: return
	var space := stage.get_world_3d().direct_space_state
	var counts := Vector2i.ZERO
	# Allocate only on peak growth. Draw the same pass that advances the
	# flight. Newly shed droplets start on the next physics step.
	for stream in streams:
		if stream.instance_count<flying.size():
			stream.instance_count = maxi(flying.size(),stream.instance_count*2)
	for i in range(flying.size()-1,-1,-1):
		var p := flying[i]
		var kind := int(p.flesh)
		p.age += dt
		# The old fade duration now controls initial stretching. Even very low
		# gravity presets settle under normal gravity after the initial spray.
		var gravity := p.gravity if p.flesh or p.age<p.stretch_time else maxf(9.81,p.gravity)
		p.velocity.y -= gravity*dt
		var next := p.point+p.velocity*dt
		p.checked -= dt
		var remove := false
		if p.checked<dt:
			# Check several future steps at once on static scenery. Near contact,
			# fall back to one swept step. Never skip the apex or gravity change.
			var ahead := clampi(floori(.078/dt),1,6)
			if p.age<=dt: ahead = rng.randi_range(1,ahead)
			if p.velocity.y>0 and p.velocity.y<gravity*dt*ahead: ahead = 1
			if not p.flesh and p.age<p.stretch_time and p.age+dt*ahead>=p.stretch_time: ahead = 1
			ray.from = p.point
			ray.to = p.point+p.velocity*(dt*ahead)-Vector3.UP*(.5*gravity*dt*dt*ahead*(ahead-1))
			var hit := space.intersect_ray(ray)
			if hit.is_empty():
				p.checked = dt*ahead
			else:
				if ahead>1:
					ray.to = next
					hit = space.intersect_ray(ray)
				if not hit.is_empty():
					remove = collide(p,hit,space)
					next = p.point
		p.point = next
		if remove or p.point.y<bottom:
			flying[i] = flying.back()
			flying.pop_back()
			continue
		if p.trail>0 and p.age>=p.next_drop:
			p.trail -= 1
			p.next_drop += rng.randf_range(.06,.12)
			if s.enemy_impact_enabled:
				pending.append(droplet(p.point,p.velocity*.34+Vector3.DOWN*.3,p.radius*.13,s))
		var size := Vector3(1,.44,.53)*p.radius
		if p.flesh: p.angle += p.spin*dt
		else:
			p.angle = atan2(p.velocity.y,p.velocity.x)
			size = Vector3(1.3+1.9*maxf(0,1-p.age/p.stretch_time),1,1)*p.radius
		var pose := Transform3D(Basis(Vector3.BACK,p.angle).scaled_local(size),p.point)
		streams[kind].set_instance_transform(counts[kind],pose)
		streams[kind].set_instance_color(counts[kind],p.tint)
		counts[kind] += 1
	for k in 2:
		streams[k].visible_instance_count = counts[k]
	if not pending.is_empty():
		flying.append_array(pending)
		pending.clear()
