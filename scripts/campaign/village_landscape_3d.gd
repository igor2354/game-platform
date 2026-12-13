extends "res://scripts/campaign/village_meshes_3d.gd"

const BARK := Color("503e32")
const WOOD := Color("806047")
const DARK := Color("302621")
const IRON := Color("394041")
const GOLD := Color("ffc471")
const SLATE := Color("48515a")
const MOSS := Color("686039")
const ASH := Color("746b5c")
const BLACK := Color("191b1d")

var start: float
var unit: float
var ground: Array[Vector2] = []

func x_at(h: float) -> float:
	return start+h*unit

func height(x: float) -> float:
	var index := clampi(ground.bsearch(Vector2(x,INF)),1,ground.size()-1)
	var a := ground[index-1]
	var b := ground[index]
	return lerpf(a.y,b.y,clampf(inverse_lerp(a.x,b.x,x),0,1))

func tree(x: float,y: float,z: float,h: float,pine: bool) -> void:
	var p := Vector3(x,y,z)
	var tilt := rand(-.09,.09)
	beam(p,p+Vector3(tilt,1,0)*h,h*.029,BARK,LOG)
	if pine:
		for i in 16:
			var r := (.175-i*.009)*h
			var a := p+Vector3(tilt,1,0)*h*(.28+i*.047)
			for side: int in [-1,1]:
				var green := Color("131f21").lerp(Color("405048"),rand(0,.82))
				var b := a+Vector3(side*rand(.54,1.3),rand(-.75,.28),rand(-.4,.4))*r
				beam(a,b,h*.005,BARK)
				for j in 6:
					var tip := a.lerp(b,j*.18)+Vector3.DOWN*rand(.03,.24)*r
					part(tip,Vector3(.32*r,.6*r,.4*r),green,FIR,side*rand(.23,1.32),WIND)
	else:
		for i in 9:
			var a := p+Vector3(tilt,1,0)*rand(.23,.89)*h
			var b := a+Vector3(rand(.09,.29)*(-1 if i%2 else 1),rand(.12,.28),0)*h
			beam(a,b,h*.009,BARK)
			for j in 3:
				var tip := a.lerp(b,rand(.48,1))
				var end := tip+Vector3(rand(-.094,.094),rand(.05,.16),0)*h
				beam(tip,end,h*.004,BARK)
				if z> -16 and rng.randf()<.52:
					for leaf in 7:
						var v := Vector3(rand(-.15,.15),rand(-.13,.14),.03)
						part(end+v,Vector3(.08,.15,.06),Color("be6425").darkened(rand(0,.38)),GRASS,rand(-2,2),WIND)

func distance_layer(node: Node3D,far: bool) -> void:
	# The distant ridge and tree line cover the full camera travel, including Tab.
	var depth := -38.0 if far else -21.0
	for i in range(-12,39 if far else 74):
		var x := start+i*5.0
		var world_x := start+(x-start)/(.2 if far else .5)
		var y := 1.05*sin(x*.103)+.53*cos(x*.34)+(.8 if far else -.96)
		y -= (4.7 if far else 5.2)*smoothstep(122.,166.,world_x-start)*(1.-smoothstep(205.,235.,world_x-start))
		part(Vector3(x,y-8,depth-2),Vector3(17,17,5),SLATE,STONE)
		for j in (7 if far else 4):
			var h := rand(.9,3.8) if far else rand(1.7,4.9)
			var root := Vector3(x+rand(-2.5,2.5),y-.25,depth)
			for level in 6:
				var size := h*(.42-.058*level)
				part(root+Vector3.UP*h*(.05+level*.144),Vector3(size,h*.38,size),Color("233236"),FIR,rand(-.16,.16))
		if not far and i%3==0 and world_x>start+unit*110:
			var a := Vector3(x,y+1.15,depth+1)
			part(a,Vector3(4,3.6,2),ASH)
			part(a+Vector3.UP*2.35,Vector3(4.6,1.9,3),DARK,GRASS)
			part(a+Vector3(1.2,2.65,0),Vector3(.42,1.9,.45),DARK)
			for j in [-1,0,1]: part(a+Vector3(j,.83,1.05),Vector3(.37,.58,.12),BLACK)
	flush(node)

func roadside(parent: Node3D) -> void:
	for i in range(-32,609):
		var x := start+i
		var h := i/unit
		var y := height(x)
		var forest := h<40
		var trench := (h>=38 and h<100) or (h>=289 and h<309)
		var field := (h>=100 and h<118) or h>=274
		if i%2==0 and ((forest and i%6!=0) or rng.randf()<.28):
			tree(x,y-.8,rand(-12,-5),rand(5,16) if forest else rand(3,10),forest and rng.randf()<.84)
		if i%4==0:
			part(Vector3(x,y-2.55,-6),Vector3(9,5.6,6),Color("514935"),STONE,rand(-.13,.13))
		if trench:
			var top := maxf(y+1.05,rand(-1.6,-.93)+1.15*sin(i*.27))
			var tall := top-y
			for j in ceili(tall/.24):
				part(Vector3(x,y+.12+j*.24,-2.14),Vector3(1.015,.227,.28),WOOD.darkened(rand(.08,.47)),BLOCK,rand(-.035,.035))
			part(Vector3(x-.5,y+tall*.5,-1.89),Vector3(.17,tall+.38,.21),BARK,LOG,rand(-.06,.06))
			for j in 2:
				part(Vector3(x+rand(-.08,.08),top+.14+j*.21,-2),Vector3(1.18,.34,.6),Color("817151").darkened(rand(0,.3)),STONE,rand(-.10,.10))
			if i%5==0: beam(Vector3(x-.4,y,-1.6),Vector3(x+1.3,top,-1.6),.14,BARK)
		elif field or i%16<8:
			if i%2==0:
				part(Vector3(x,y+.51,-2.5),Vector3(.135,1.4,.15),WOOD,BLOCK,rand(-.16,.16))
				for high in [.4,.9]:
					beam(Vector3(x,y+high,-2.55),Vector3(x+2,height(x+2)+high,-2.55),.082,BARK)
		if field and not trench:
			for j in 22:
				var straw := rand(.73,1.64)
				var grain := Color("d9a64e").darkened(rand(.04,.49))
				var stem := Vector3(x+rand(-.5,.5),y+straw*.4,rand(-4,-2.7))
				var angle := rand(-.22,.22)
				part(stem,Vector3(.066,straw,.07),grain,GRASS,angle,WIND)
				part(stem+Vector3.UP.rotated(Vector3.BACK,angle)*straw*.48,Vector3(.086,.26,.09),grain.lightened(.1),STONE,angle,WIND)
			if i%10==0:
				for offset in [Vector3(-.72,.53,0),Vector3(.72,.53,0),Vector3(0,1.62,0)]:
					var bale: Vector3 = Vector3(x,y,-4.55)+offset
					part(bale,Vector3(1.37,1.14,1.37),Color("b0803e"),LOG,0,0,PI*.5)
					part(bale+Vector3.BACK*.58,Vector3(.94,.06,.94),MOSS,LOG,0,0,PI*.5)
					part(bale+Vector3.BACK*.63,Vector3(.82,.06,.82),Color("bd914c"),LOG,0,0,PI*.5)
		for j in 6:
			var dx := x+rand(-.5,.5)
			var base := height(dx)
			var size := rand(.09,.36)
			var tint := MOSS.lerp(ASH,rng.randf()).darkened(rand(.06,.56))
			if not (h>292 and h<301):
				part(Vector3(dx,base-.17,11.99),Vector3(size*3.1,size*1.35,.24),tint.darkened(.56),STONE,rand(-.24,.24))
			part(Vector3(dx,base+size*.22,-1.0),Vector3(size,size,.22),tint,GRASS,rand(-.56,.56),WIND)
			part(Vector3(dx,base-.035,rand(.85,1.65)),Vector3(size*.73,size*.4,.26),tint,STONE,rand(-.3,.3))
		if i%13==0 and not forest:
			var a := Vector3(x,y+4.8,-5.0)
			part(a-Vector3.UP*3,Vector3(.15,6,.16),BARK,LOG)
			part(a-Vector3.UP*.15,Vector3(1.15,.095,.15),BARK)
			if i-13<unit*40: continue
			var b := Vector3(x-13,height(x-13)+4.8,-5.0)
			for j in 8:
				var u := j/8.0
				beam(a.lerp(b,u)-Vector3.UP*sin(u*PI)*.88,a.lerp(b,u+.125)-Vector3.UP*sin((u+.125)*PI)*.88,.028,BLACK)
	flush(parent)
