extends "res://scripts/core/polygon_3d_geometry.gd"

const DECK := Color("637e86")
const EDGE := Color("f5b858")
const DANGER := Color("ff5348")
const PIT := -3.2
const GAPS := [Vector2(75,76.4),Vector2(83,85.5),Vector2(185,187.4)]
const STATIONS := [
	[2,0,"Допуск к вылазке"],[18,0,"Рельеф"],[42,0,"Барьеры"],[60,0,"Подъём"],
	[70,3,"Разрывы"],[91,3,"Марш"],[110,0,"Сцепление"],[132,0,"Брод"],
	[151,0,"Канал"],[176,0,"Контроль"],[198,0,"Финиш"]
]
var map_id := "movement_course"
var bounds := Rect2(-26*U,760-10*U,252*U,16*U)
var spawn_point := Vector2(2*U,760)
var stair_flights := [PackedVector3Array([Vector3(103,0,0),Vector3(97,3,0)])]
var stair_floors := []

func at(x: float,y: float) -> Vector2:
	return Vector2(x*U,760-y*U)

func block(a: float,b: float,y: float,h: float,color := DECK,kind := 3) -> void:
	box(Rect2(at(a,y),Vector2(b-a,h)*U),TERRAIN_DEPTH,color,true,0,kind)

func stripe(a: float,b: float,y: float,color: Color) -> void:
	box(Rect2(at(a,y+.018),Vector2(b-a,.025)*U),1.85,color,false)

func ramp(a: float,b: float,y: float,end: float) -> void:
	var bottom := minf(y,end)-.65
	prism(PackedVector2Array([at(a,y),at(b,end),at(b,bottom),at(a,bottom)]))

func signboard(x: float,y: float,title: String,color := Color("bbe9e1")) -> void:
	var label := Label3D.new()
	label.position = Vector3(x,y,-.92)
	label.pixel_size = .006
	label.font_size = 34
	label.outline_size = 7
	label.modulate = color
	label.text = title
	add_child(label)

func pool(a: float,b: float,d: float,kind: String,tint: Color) -> void:
	var bank := maxf(1.0,d*1.65)
	ramp(a,a+bank,0,-d)
	block(a+bank,b-bank,-d,.7)
	ramp(b-bank,b,-d,0)
	movement_zones.append({"left":a,"right":b,"top":0.0,"bottom":-d,"kind":kind})
	foot_pads.append({"rect":Rect2(at(a,.07),Vector2(b-a,d+.15)*U),"surface":"wet" if kind=="water" else "mud"})
	var volume := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = Vector3(b-a,d,1.8)
	volume.mesh = mesh
	volume.position = Vector3((a+b)*.5,-d*.5,0)
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://shaders/course_water.gdshader")
	var palette := {"mud":Color("785238"),"water":Color("305664"),"marsh":Color("555636"),"silt":Color("43554b")}
	mat.set_shader_parameter("water_color",palette[kind])
	volume.material_override = mat
	add_child(volume)
	signboard((a+b)*.5,1.65,("%.2f м" % d),tint.lightened(.4))

func _ready() -> void:
	block(-26.6,-26,6,9)
	block(-26,0,0,1)
	block(226,226.6,6,9)
	var materials := preload("res://scripts/core/terra_materials.gd").COLORS
	var names := ["Песок","Земля","Глина","Камень","Дерево","Металл"]
	for i in 6:
		block(i*3,i*3+3,0,1,materials[i],i)
		signboard(i*3+1.5,1.8,names[i])
	var x := 18.0
	for angle in [10,20,30,40]:
		var rise := 2.5*tan(deg_to_rad(angle))
		ramp(x,x+2.5,0,rise)
		block(x+2.5,x+3.5,rise,rise+.6)
		ramp(x+3.5,x+6,rise,0)
		signboard(x+3,rise+2," %d°" % angle)
		x += 6
	block(42,52,0,1)
	block(45,45.55,.84,.84,EDGE,4)
	block(49,49.6,2.5,1.14,DECK)
	block(52,56,1.9,2.9)
	block(56,58,1.0,2)
	block(58,62,0,1)
	add_ladder(61.575,3)
	block(62,75,3,4)
	block(76.4,83,3,4)
	block(85.5,96,3,4)
	block(96,98,3,.25)
	stair_floors.append(get_child(-1))
	block(96,114,0,1)
	for i in 18:
		var step_x := 97+i/3.0
		box(Rect2(at(step_x,3-i/6.0),Vector2(.34,.08)*U),.95,EDGE,false,-.55)
	block(114,122,0,1,Color("3c647a"))
	block(122,130,0,1,Color("443b57"))
	block(130,132,0,1)
	for pad in [[114,"wet"],[122,"oil"]]:
		movement_zones.append({"left":pad[0],"right":pad[0]+8,"top":0.0,"bottom":-.08,"kind":pad[1]})
		foot_pads.append({"rect":Rect2(at(pad[0],.06),Vector2(8,.12)*U),"surface":"wet"})
	pool(132,137,.32,"mud",Color("ac7854"))
	pool(137,143,.78,"water",Color("45b9da"))
	pool(143,149,1.15,"marsh",Color("8da554"))
	block(149,152,0,1)
	pool(152,165,2.8,"water",Color("45b9da"))
	pool(165,176,2.1,"silt",Color("65a592"))
	block(176,185,0,1)
	block(179,179.6,.84,.84,EDGE,4)
	block(187.4,191,0,1)
	block(191,195,1.85,2.85)
	ramp(195,197.5,1.85,0)
	block(197.5,226,0,1)
	# Optional dry line over the ford. The gaps drop back into the shallow course.
	add_ladder(131.46,2.4)
	block(132,136,2.4,.18,Color("508e86"))
	block(137.35,142,2.4,.18,Color("508e86"))
	block(143.35,149,2.4,.18,Color("508e86"))
	add_ladder(149.44,2.4)
	signboard(134,3.8,"Обход по настилам",EDGE)
	signboard(-6,2.6,"Свободная практика   /   Ящик и бочка",EDGE)
	block(-24,-12,4.6,.24)
	signboard(-18,5.3,"Подвесные грузы",EDGE)
	map_landmarks.append({"id":"practice","label":"Грузы","position":at(-18,3)})
	for gap in GAPS:
		var y := 3 if gap.x<100 else 0
		stripe(gap.x-.65,gap.x,y,DANGER)
		stripe(gap.y,gap.y+.65,y,DANGER)
		signboard((gap.x+gap.y)*.5,y-.64,"СМЕРТЕЛЬНО",DANGER)
		map_landmarks.append({"id":"gap_%d"%gap.x,"label":"Обрыв","position":at(gap.x,y-1)})
	for i in STATIONS.size():
		var s: Array = STATIONS[i]
		var label := "%02d   /   %s"%[i+1,s[2]]
		map_landmarks.append({"id":"course_%d"%i,"label":label,"position":at(s[0],s[1]+3)})
		signboard(s[0]+1,s[1]+3.05,label,EDGE)
		stripe(s[0],s[0]+.25,s[1],EDGE)

	var camp := preload("res://scripts/core/course_camp_3d.gd").new()
	add_child(camp)
	camp.build(self)

func add_ladder(center: float,top: float) -> void:
	var ladder := Rect2(at(center-.255,top),Vector2(.51,top)*U)
	ladder_rects.append(ladder)
	for rail in [ladder.position.x,ladder.end.x]:
		box(Rect2(rail-2,ladder.position.y-72,4,ladder.size.y+72),.08,EDGE,false,-.45)
	for level in preload("res://scripts/core/ladder_geometry.gd").rung_levels(ladder):
		box(Rect2(ladder.position.x,level,ladder.size.x,2),.08,EDGE,false,-.45)

func spawn_course_props(host) -> void:
	host.spawn_prop(host.PROP.Kind.CRATE,Vector3(-4,.34,0))
	host.spawn_prop(host.PROP.Kind.EMPTY,Vector3(-9,.40,0),Vector3(.54,.72,.54))
	host.spawn_hanging(Vector3(-15,4.6,0),false)
	host.spawn_hanging(Vector3(-21,4.6,0),true)
