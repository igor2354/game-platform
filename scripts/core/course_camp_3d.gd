extends Node3D
## Decorative camp. No physics bodies or AI on the parallel practice lane.
const KIT = preload("res://scripts/campaign/village_scenery_3d.gd")
const RED := Color("bd4b36")
const LINEN := Color("ddc396")
const CANVAS := Color("8b8554")
const SKIN := Color("bb8867")
var kit := KIT.new()
var ridge := Node3D.new()
var forest := Node3D.new()
var people: Array[Dictionary] = []
var clock := 0.0

func build(g: Node3D) -> void:
	kit.unit = 1.79
	add_child(ridge)
	add_child(forest)
	var sky := MeshInstance3D.new()
	var quad := QuadMesh.new()
	quad.size = Vector2(560,130)
	sky.mesh = quad
	sky.position = Vector3(100,0,-60)
	var clouds := ShaderMaterial.new()
	clouds.shader = preload("res://shaders/village_sky.gdshader")
	sky.material_override = clouds
	add_child(sky)
	kit.shader.shader = preload("res://shaders/course_camp.gdshader")
	for layer in 2:
		var far := layer == 0
		for i in range(-40, 100 if far else 155):
			var x := i*1.35+kit.rand(-.52,.52)
			var h := 4.35 + 1.25*sin(x*.13) + kit.rand(-1.6,2.4)
			pine(x, -38 if far else -21, h+(1.6 if far else 0), Color("626d74") if far else Color("37484a"), 13)
		kit.flush(ridge if far else forest)
	for child in g.get_children():
		if not child is StaticBody3D or not child.has_meta("blocking_visual"): continue
		var mesh: MeshInstance3D = child.get_meta("blocking_visual")
		var tint: Color = mesh.material_override.get_shader_parameter("base_color")
		var surface := 0 if mesh.mesh is ArrayMesh or child.get_meta("terra_material")<3 else 1
		if tint==g.EDGE: surface = 3
		var palette := tint
		if tint==g.DECK or mesh.mesh is ArrayMesh:
			surface = 0
			palette = Color('59483c')
		if tint==Color('508e86') or mesh.position.y>2 and mesh.mesh is BoxMesh and mesh.mesh.size.y<.3:
			surface = 1
			palette = Color('946a43')
		var key := [surface,palette]
		if not g.blocking_materials.has(key):
			var mat := ShaderMaterial.new()
			mat.shader = preload("res://shaders/village_surface.gdshader")
			mat.set_shader_parameter("surface",surface)
			mat.set_shader_parameter("camp_bank",surface==0)
			mat.set_shader_parameter("camp_tint",Color(palette,.29 if palette==Color('59483c') else .49))
			g.blocking_materials[key] = mat
		mesh.material_override = g.blocking_materials[key]
		mesh.scale.z = 2.8/g.TERRAIN_DEPTH
	for i in range(-9,62):
		var x := i*4.0
		kit.part(Vector3(x,-3.6,-7),Vector3(4.02,7.1,10),Color("514837"))
		if i%2==0:
			pine(x+kit.rand(-2,2),-14,kit.rand(5.2,9),Color("223334"),28)
		if i%5==0: kit.tree(x+1,-.2,-11,kit.rand(6,10),false)
		if i%4==1:
			if i%12==1: kit.cottage(x,0,6.6,2.95,-8.7)
			else: tent(x,-7.6)
		for j in 17:
			var px := x+j*.236
			var h := 2.92+.46*sin(px*.36)+kit.rand(-.21,.22)
			var wood := Color("655446").darkened(kit.rand(0,.41))
			kit.part(Vector3(px,h*.5-.15,-12),Vector3(.25,h+.3,.25),wood,kit.LOG)
			kit.part(Vector3(px,h+.16,-12),Vector3(.25,.34,.25),wood,kit.FIR)
		for y in [.65,2.45]:
			kit.part(Vector3(x+2,y,-11.83),Vector3(4,.16,.14),kit.BARK)
		for j in 2:
			var post := Vector3(x+j*2,.52,-2.1)
			kit.part(post,Vector3(.14,kit.rand(1.19,1.44),.15),kit.BARK,kit.LOG)
			for y in [.38,.88]:
				kit.part(Vector3(post.x+1,y,-2.13),Vector3(2,.112,.08),kit.WOOD)
				kit.part(Vector3(post.x,y,-2.01),Vector3(.047,.047,.03),kit.IRON,kit.STONE)
				for k in 3:
					kit.part(Vector3(post.x,y+.032*(k-1),-2.1),Vector3(.18,.024,.205),Color("a28962"),kit.LOG)
		for j in 52:
			var px := x+kit.rand(-2,2)
			var h := kit.rand(.13,.56)*(.74+.32*sin(px*5))
			kit.part(Vector3(px,h*.43,-1.69),Vector3(.034,h,.032),CANVAS.darkened(kit.rand(.05,.61)),kit.GRASS,kit.rand(-.53,.53),kit.WIND)
		if i%3==0:
			kit.part(Vector3(x,1.3,-2.38),Vector3(.135,2.8,.135),kit.BARK,kit.LOG)
			kit.beam(Vector3(x,2.6,-2.38),Vector3(x+.57,2.6,-2.38),.082,kit.WOOD)
			kit.beam(Vector3(x,2.21,-2.38),Vector3(x+.36,2.6,-2.38),.068,kit.WOOD)
			kit.lamp(Vector3(x+.46,2.22,-2.38))
	# Rear supports sit behind the playable plane and leave the lower route open.
	for span in [Vector2(132,136),Vector2(137.35,142),Vector2(143.35,149)]:
		for side in [-1,1]:
			var px: float = span.x+.2 if side==1 else span.y-.2
			kit.part(Vector3(px,1,-1.5),Vector3(.18,2.65,.18),kit.WOOD,kit.LOG)
			kit.beam(Vector3(px,1.4,-1.5),Vector3(px+.84*side,2.26,-1.5),.13,kit.BARK)
		kit.part(Vector3((span.x+span.y)*.5,2.18,-1.5),Vector3(span.y-span.x,.15,.15),kit.BARK)
	for x in [9,40,73,105,127,159,184,201]:
		watchtower(x)
	for x in [2,198]:
		for side in [-1,1]:
			kit.part(Vector3(x+side*1.72,1.8,-1.6),Vector3(.18,3.8,.18),kit.WOOD)
		kit.part(Vector3(x,3.53,-1.59),Vector3(3.64,.52,.09),RED)
		for j in 16:
			kit.part(Vector3(x-1.6+j*.21,3.49+.12*(j%2),-1.52),Vector3(.2,.2,.04),LINEN)
	kit.flush(self)
	kit.shader = ShaderMaterial.new()
	kit.shader.shader = preload("res://shaders/village_scenery.gdshader")
	for x in [6,33,54,93,119,150,179,201]:
		for j in (2+x%2): person(x+j*.74,0,-2.85-.15*(j%2),(j+x)%3,false)
	for x in [14,47,83,115,142,171,192]:
		kit.part(Vector3(x,.26,-4.2),Vector3(.48,.52,1.05),kit.WOOD)
		person(x,0,-4.2,1,true)
	for i in 78:
		var x := i*3.4-25
		for j in 5:
			kit.part(Vector3(x+kit.rand(-1.5,1.5),-.19,-1.62),Vector3(kit.rand(.24,.86),kit.rand(.36,.78),.54),kit.ASH.darkened(kit.rand(.1,.55)),kit.STONE)
	kit.flush(self)

func pine(x: float,z: float,h: float,tint: Color,levels: int) -> void:
	kit.part(Vector3(x,h*.48,z),Vector3(h*.018,h,.15),tint.darkened(.24),kit.LOG)
	for j in levels:
		var t := float(j)/levels
		for side in [-1,1]:
			var r := h*(.21-.182*t)*kit.rand(.73,1.24)
			var p := Vector3(x+side*r*.41,h*(.18+t*.82)+kit.rand(-.13,.13),z+kit.rand(-.3,.3))
			kit.part(p,Vector3(r*.94,r*1.52,.06),tint.darkened(kit.rand(0,.27)),kit.GRASS,-side*kit.rand(1.28,2.04),3.)
	kit.part(Vector3(x,h*.96,z),Vector3(h*.043,h*.16,.3),tint,kit.GRASS,0,3.)

func tent(x: float,z: float) -> void:
	var p := Vector3(x,0,z)
	kit.part(p+Vector3(0,1.23,-1.7),Vector3(7,2.52,.08),Color("493832"),kit.BLOCK,0,4.)
	for row in 2:
		var y := 1.49+row*.48
		kit.part(p+Vector3(0,y,-1.38),Vector3(4.7,.057,.52),kit.BARK)
		for i in 16:
			var h := kit.rand(.12,.39)
			var bottle := p+Vector3(kit.rand(-2.2,2.2),y+.03,-1.35)
			var color := kit.IRON.lerp(kit.MOSS,kit.rand(0,1))
			kit.part(bottle+Vector3.UP*h*.5,Vector3(.125,h,.125),color,kit.LOG)
			kit.part(bottle+Vector3.UP*h,Vector3(.052,.126,.052),color,kit.LOG)
	for side in [-1,1]:
		for i in 12:
			var u := (i+.5)/12.
			var y := 3.9-1.42*u-.32*sin(u*PI)
			var angle: float = -side*atan((1.42+1.01*cos(u*PI))/3.86)
			kit.part(p+Vector3(side*u*3.86,y,0),Vector3(.326/cos(angle),.12,3.54),Color("958368"),kit.BLOCK,angle,4.)
			kit.part(p+Vector3(side*u*3.86,y-.086,1.78),Vector3(.33/cos(angle),.22,.04),Color("796650"),kit.BLOCK,angle,4.)
		kit.part(p+Vector3(side*3.48,1.25,1.72),Vector3(.13,2.7,.13),kit.WOOD,kit.LOG)
		kit.beam(p+Vector3(side*4.74,0,1.7),p+Vector3(side*3.48,2.55,1.7),.023,LINEN)
		kit.part(p+Vector3(side*2.99,1.23,1.61),Vector3(1.02,2.57,.14),CANVAS,kit.BLOCK,0,4.)
		for j in 3:
			kit.part(p+Vector3(side*1.78,.21+j*.43,.7),Vector3(.8,.41,.69),kit.BARK)
			kit.part(p+Vector3(side*1.78,.36+j*.43,1.05),Vector3(.82,.07,.07),kit.WOOD)
	kit.part(p+Vector3(0,2.69,1.56),Vector3(6.9,.12,.12),kit.BARK)
	kit.part(p+Vector3(0,2.5,1.66),Vector3(.024,.43,.024),kit.IRON)
	kit.lamp(p+Vector3(0,2.06,1.7))
	kit.part(p+Vector3(0,.86,1),Vector3(2.72,.13,.86),kit.WOOD)
	for side in [-1,1]:
		kit.part(p+Vector3(side*1.18,.4,1),Vector3(.14,.86,.54),kit.BARK)
		kit.part(p+Vector3(side*.82,1.07,1),Vector3(.19,.29,.19),kit.SLATE,kit.LOG)

func watchtower(x: float) -> void:
	var p := Vector3(x,0,-8)
	for s in [-1,1]:
		kit.beam(p+Vector3(s*1.56,0,0),p+Vector3(s*1.22,5.7,0),.21,kit.WOOD)
		kit.beam(p+Vector3(s*1.5,0,0),p+Vector3(-s*1.2,4.3,0),.15,kit.BARK)
		kit.part(p+Vector3(s*1.35,5.4,0),Vector3(.14,2.6,.14),kit.WOOD)
	kit.part(p+Vector3.UP*4.8,Vector3(3.12,.18,2.6),kit.BARK)
	for i in 16:
		kit.part(p+Vector3(-1.45+i*.194,5.17,1.29),Vector3(.184,kit.rand(.83,.97),.09),kit.WOOD.darkened(kit.rand(.08,.38)))
	for y in [4.85,5.48]: kit.part(p+Vector3(0,y,1.37),Vector3(3.21,.097,.12),kit.BARK)
	kit.part(p+Vector3.UP*7,Vector3(3.7,1.3,3.2),kit.SLATE,kit.GRASS)
	kit.lamp(p+Vector3(0,5.97,.2))

func person(x: float,y: float,z: float,index: int,running: bool) -> void:
	var root := Node3D.new()
	add_child(root)
	root.position = Vector3(x,y,z)
	var coat: Color = [Color("536050"),Color("805343"),Color("394550")][index]
	var body := Node3D.new()
	root.add_child(body)
	var limbs := []
	if not running: root.rotation.y = kit.rand(-.62,.62)
	# One small mesh batch for each moving limb. Distant actors do not tick.
	kit.flush(self)
	kit.part(Vector3(0,.22,0),Vector3(.43,.58,.29),coat,kit.STONE)
	kit.part(Vector3(0,.03,0),Vector3(.39,.25,.27),coat)
	kit.part(Vector3(0,.08,0),Vector3(.40,.062,.28),kit.DARK)
	kit.part(Vector3(0,.51,0),Vector3(.27,.115,.25),RED if index==0 else kit.BARK,kit.STONE)
	kit.part(Vector3(0,.68,0),Vector3(.235,.31,.23),SKIN,kit.STONE)
	kit.part(Vector3(0,.68,.11),Vector3(.048,.062,.047),SKIN.darkened(.12),kit.STONE)
	for side in [-1,1]:
		kit.part(Vector3(side*.054,.705,.099),Vector3(.032,.016,.018),kit.DARK)
	if index==1:
		kit.part(Vector3(0,.619,.049),Vector3(.214,.142,.165),kit.BARK,kit.STONE)
	kit.part(Vector3(0,.78,0),Vector3(.27,.17,.265),coat.darkened(.4),kit.STONE)
	kit.part(Vector3(.035,.75,.03),Vector3(.27,.04,.29),coat.darkened(.48))
	kit.flush(body)
	for i in 4:
		var arm := i>=2
		var side := 1 if i%2 else -1
		var joint := Node3D.new()
		body.add_child(joint)
		limbs.append(joint)
		joint.position = Vector3(side*(.21 if arm else .106),.41 if arm else 0,0)
		var lower := Node3D.new()
		joint.add_child(lower)
		lower.position.y = -.30 if arm else -.405
		var w := .117 if arm else .15
		kit.part(Vector3.DOWN*.19,Vector3(w,-lower.position.y+.12,w),coat if arm else kit.IRON,kit.STONE)
		kit.flush(joint)
		kit.part(Vector3.DOWN*.17,Vector3(w*.89,.41,w),coat if arm else kit.DARK,kit.STONE)
		kit.part(Vector3(.02,-.35,.024),Vector3(.10,.14,.10) if arm else Vector3(.155,.14,.26),SKIN if arm else kit.BLACK,kit.STONE)
		kit.flush(lower)
	root.position.y = -.057
	root.scale = Vector3.ONE*kit.rand(.94,1.05)
	if running: root.rotation.y = PI*.5
	people.append({"root":root,"body":body,"limbs":limbs,"x":x,"runner":running,"seed":kit.rand(0,6),"wave":index==0 and not running})

func _process(dt: float) -> void:
	var camera := get_viewport().get_camera_3d()
	if not camera: return
	var eye := camera.global_position.x
	ridge.position.x = eye*.8
	forest.position.x = eye*.5
	clock += dt
	for person_data in people:
		var root: Node3D = person_data.root
		var near := absf(eye-person_data.x)<maxf(24,camera.size*get_viewport().get_visible_rect().size.aspect()+10)
		if root.visible!=near: root.visible = near
		if not near: continue
		var t: float = clock+person_data.seed
		var run: bool = person_data.runner
		var step := sin(t*10)
		var hop := 0.0
		if run:
			var distance := pingpong(t*2.8,12.0)-6
			root.position.x = person_data.x+distance
			root.rotation.y = PI*.5 if fmod(t*2.8,24)<12 else -PI*.5
			hop = maxf(0,1-distance*distance*.65)
		person_data.body.position.y = .827+(.054*absf(step)+.76*hop if run else .012*sin(t*2))
		person_data.body.rotation.x = .18 if run else .035*sin(t)
		for i in 4:
			var limb: Node3D = person_data.limbs[i]
			var side := 1 if i%2 else -1
			var arm := i>=2
			var swing := step*side
			limb.rotation.x = swing*(.64 if arm else -.77)-hop*.45 if run else 0.0
			limb.rotation.z = 0.0 if run else side*(.18+.10*sin(t*2) if arm else .10)
			if person_data.wave and i==3:
				limb.rotation.z = 2.4+.34*sin(t*4)
			limb.get_child(0).rotation.x = (-1.1 if arm else .21+.73*maxf(0,-swing)+hop*.58) if run else (-.92+.40*sin(t*2) if arm else 0.0)
