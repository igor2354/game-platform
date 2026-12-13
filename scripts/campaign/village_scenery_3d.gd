extends "res://scripts/campaign/village_landscape_3d.gd"

func build(g: Node3D) -> void:
	unit = g.H/g.U
	start = g.ORIGIN.x/g.U
	for item in g.PLAN.OBJECTS:
		if item.kind!="terrain": continue
		for xy in item.points_H:
			var p: Vector3 = g.point(g.world_point(item.panel,Vector2(xy[0],xy[1])))
			ground.append(Vector2(p.x,p.y))
	var sky := MeshInstance3D.new()
	var screen := QuadMesh.new()
	screen.size = Vector2(940,140)
	sky.mesh = screen
	sky.position = Vector3(x_at(160),0,-60)
	var clouds := ShaderMaterial.new()
	clouds.shader = preload("res://shaders/village_sky.gdshader")
	sky.material_override = clouds
	g.add_child(sky)
	distance_layer(g.ridge,true)
	distance_layer(g.tree_line,false)
	roadside(g)
	tower()
	for h in [44,59,75,92,293,305]:
		lamp(Vector3(x_at(h),height(x_at(h))+2.15,-1.34))
	for h in [48,61,75,97,292,300]:
		var x := x_at(h)
		var y := height(x)
		for j in 3:
			part(Vector3(x+j*.88,y+.53,-1.43),Vector3(.84,1.05,.72),BARK)
			beam(Vector3(x-.38+j*.88,y,-1.025),Vector3(x+.38+j*.88,y+1,-1.025),.092,WOOD)
	# Behind the playable plane: hamlets, gaps, ruins and the road into town.
	for h in [120,127,148,157,166,193,199,217,238,269,282,288]:
		cottage(x_at(h),height(x_at(h)),rand(5.1,8.5),rand(3.35,5.5),-9.0)
	house(130,139,1,false)
	house(204,214,2,false)
	house(223,234,1,true)
	chapel()
	windmill(x_at(278),height(x_at(278)))
	for h in [6,12,39,113,125,153,167,190,219,238,273,286,314]:
		var x := x_at(h)
		var y := height(x)
		part(Vector3(x,y+1.32,-1.34),Vector3(.13,2.7,.15),BARK,LOG)
		part(Vector3(x+.33,y+2.42,-1.34),Vector3(.86,.12,.15),WOOD)
		lamp(Vector3(x+.6,y+2.05,-1.34))
	for item in g.PLAN.OBJECTS:
		if item.kind=="solid" and item.id!="I01":
			var rect: Rect2 = g._rectangle(item.panel,item.rect_H)
			var a: Vector3 = g.point(rect.position,1.16)
			var b: Vector3 = g.point(rect.end,1.16)
			if item.id in ["C02","C03"]:
				for x in [a.x+.15,b.x-.15]:
					beam(Vector3(x,height(x),-1.24),Vector3(x,a.y,-1.24),.22,WOOD)
			for x in [a.x+.06,b.x-.06]:
				beam(Vector3(x,a.y,a.z),Vector3(x,b.y,b.z),.11,BARK)
			for y in [a.y-.07,b.y+.07]:
				beam(Vector3(a.x,y,a.z),Vector3(b.x,y,b.z),.13,WOOD)
			beam(a,b,.12,WOOD)
		elif item.kind=="platform" and (item.panel in ["02","03"] or item.id=="P06"):
			var a: Vector3 = g.point(g.world_point(item.panel,g._xy(item.a_H)),-.98)
			var b: Vector3 = g.point(g.world_point(item.panel,g._xy(item.b_H)),-.98)
			for i in ceili((b.x-a.x)/3.2):
				var x := a.x+.12+i*3.2
				beam(Vector3(x,height(x),a.z),Vector3(x,a.y+.8,a.z),.15,WOOD,LOG)
				beam(Vector3(x,a.y-1.6,a.z),Vector3(minf(x+1.34,b.x),a.y,a.z),.125,BARK)
			beam(a+Vector3.UP*.75,b+Vector3.UP*.75,.065,WOOD)
	flush(g)

func lamp(p: Vector3) -> void:
	part(p,Vector3(.16,.29,.16),GOLD,LOG,0,LIGHT)
	for side in [-1,1]:
		part(p+Vector3(.087*side,0,.03),Vector3(.023,.32,.035),IRON)
		part(p+Vector3.UP*.16*side,Vector3(.23,.05,.22),DARK,LOG)
	part(p+Vector3.UP*.245,Vector3(.29,.16,.28),DARK,FIR)
	part(p+Vector3.UP*.36,Vector3(.032,.16,.04),BLACK)

func tower() -> void:
	var a := x_at(9)
	var b := x_at(17)
	var top := 7.8*unit
	for x in [a+.24,x_at(11.25),x_at(15.85),b-.25]:
		beam(Vector3(x,height(x)-.27,-1.27),Vector3(x,top+1,-1.27),.31,BARK,LOG)
	for y in [3.4*unit,top]:
		var base := 0.0 if y<top else 3.4*unit
		for interval in [[a+.24,x_at(11.25)],[x_at(11.25),x_at(15.85)],[x_at(15.85),b-.25]]:
			for i in 2:
				beam(Vector3(interval[i],base,-1.43),Vector3(interval[1-i],y,-1.43),.205,WOOD)
		beam(Vector3(a,y+.91,-1.33),Vector3(b,y+.91,-1.33),.10,WOOD)
		lamp(Vector3(x_at(11.25),y-.71,-.87))
	cottage(x_at(14.55),top,5.8,2.7,-2.36)
	var pole := Vector3(x_at(15),top,-.65)
	for s in [-1,1]:
		beam(pole+Vector3.RIGHT*s*.42,pole+Vector3.UP*1.3,.055,IRON)
		part(pole+Vector3(0,1.37,.11*s),Vector3(.17,.61,.17),IRON,LOG,1.72)
	lamp(pole+Vector3(-1.9,2.28,-.48))

func window(p: Vector3,w: float,h: float,lit: bool) -> void:
	part(p,Vector3(w+.21,h+.22,.14),DARK)
	part(p+Vector3.BACK*.08,Vector3(w,h,.05),Color("e69a4b") if lit else Color("273039"),BLOCK,0,LIGHT if lit else 0.)
	part(p+Vector3.BACK*.13,Vector3(.073,h,.07),BARK)
	for y in [-.46,0,.46]:
		part(p+Vector3(0,h*y,.14),Vector3(w+.23,.08,.11),WOOD)

func roof(p: Vector3,w: float,h: float,damaged: bool) -> void:
	part(p+Vector3.UP*h*.48,Vector3(w,h,1.36),BARK,GRASS)
	for side in [-1,1]:
		var eave := p+Vector3(side*w*.54,-.07,.75)
		var ridge := p+Vector3(0,h,.75)
		beam(eave,ridge,.24,DARK)
		for i in ceili(w*1.45):
			var t := i/ceilf(w*1.45)
			if damaged and side==1 and t>.26 and t<.58: continue
			var tile := eave.lerp(ridge,t)
			beam(tile,tile+Vector3(.41*side,-.04,.02),.135,SLATE.darkened(rand(.04,.52)))
	beam(p+Vector3(-w*.54,0,.86),p+Vector3(w*.54,0,.86),.21,WOOD)
	part(p+Vector3(0,h*.46,.89),Vector3(.15,h,.15),WOOD)

func cottage(x: float,y: float,w: float,h: float,z: float) -> void:
	var p := Vector3(x,y,z)
	part(p+Vector3.UP*(h*.5-.3),Vector3(w,h+.6,1.55),Color("645446"))
	part(p+Vector3(w*.29,h+.65,0),Vector3(.68,2.78,.65),ASH)
	for side in [-1,1]:
		window(p+Vector3(side*w*.26,h*.55,.85),.8,1.26,rng.randf()<.2)
		part(p+Vector3(w*.46*side,h*.5,.92),Vector3(.2,h,.18),BARK)
	roof(p+Vector3.UP*h,w+.45,w*.31,true)

func house(left: float,right: float,levels: int,barn: bool) -> void:
	var w := (right-left)*unit
	var x := x_at((left+right)*.5)
	var high := 3.4*unit
	for floor_index in levels:
		var y := floor_index*high
		var p := Vector3(x,y,-2.12)
		if levels==2:
			part(p+Vector3(0,high*.5,-.4),Vector3(w,high,.38),Color("978a75"))
			for row in (4 if floor_index==0 else 1):
				for stone in ceili(w/.75):
					var dx := -w*.5+.32+stone*.75+.19*(row%2)
					part(p+Vector3(dx,.156+row*.32,-.13),Vector3(.73,.30,.15),ASH.darkened(rand(.04,.44)))
			for i in 12:
				var patch := p+Vector3(rand(-w*.45,w*.45),rand(1.7,high-.8),-.2)
				for k in 6:
					part(patch+Vector3(.43*(k%3)+.21*floorf(k/3.),.19*floorf(k/3.),0),Vector3(.413,.174,.046),Color("815039").darkened(rand(0,.35)))
		for j in (0 if levels==2 else ceili(w/.26)):
			var offset := -w*.5+j*.26
			var col := Color("783d2a") if barn else Color("88715b")
			part(p+Vector3(offset,high*.5,-.35),Vector3(.256,high,.32),col.darkened(rand(.06,.32)))
		for j in 6:
			var post := p+Vector3(w*(j/5.0-.5),0,0)
			part(post+Vector3.UP*high*.5,Vector3(.27,high,.32),BARK)
			for s in [-1,1]:
				if (j==0 and s<0) or (j==5 and s>0): continue
				beam(post+Vector3.UP*(high-1.7),post+Vector3(1.46*s,high-.28,0),.18,WOOD)
			if j==5: break
			var mid := post+Vector3.RIGHT*w*.1
			if j==2:
				part(mid+Vector3.UP*1.46,Vector3(2.42,2.92,.17),DARK)
				for slat in 10:
					part(mid+Vector3(-1.04+slat*.23,1.4,.11),Vector3(.219,2.8,.12),BARK.darkened(rand(0,.3)))
				for y1 in [.32,2.52]:
					part(mid+Vector3(0,y1,.22),Vector3(2.28,.15,.11),WOOD)
				beam(mid+Vector3(-1.1,.35,.21),mid+Vector3(1.1,2.55,.21),.15,WOOD)
				part(mid+Vector3(.86,1.26,.28),Vector3(.16,.29,.12),IRON)
				lamp(mid+Vector3(0,3.54,.18))
			else:
				if barn:
					part(mid+Vector3.UP*1.44,Vector3(3,2.86,.19),BLACK)
					for k in 12:
						part(mid+Vector3(-1.32+.24*k,.65,.16),Vector3(.217,rand(1.22,1.42),.15),WOOD.darkened(rand(.06,.41)))
					for y1 in [.2,1.17]:
						part(mid+Vector3(0,y1,.27),Vector3(3,.12,.12),BARK)
					beam(mid+Vector3(-1.37,.16,.28),mid+Vector3(1.37,1.18,.28),.12,BARK)
					continue
				window(mid+Vector3.UP*2.35,1.36,2.16,j==3)
				if levels==2 and j==1:
					for dy in [1.71,2.12,2.88]:
						part(mid+Vector3(0,dy,.31),Vector3(2.19,.22,.11),WOOD,BLOCK,rand(-.31,.31))
				for s in [-1,1]:
					part(mid+Vector3(.99*s,2.35,.04),Vector3(.39,2.25,.13),BARK,BLOCK,s*.072)
		for y1 in [.15,high-.29,high-.78]:
			part(p+Vector3.UP*y1,Vector3(w,.20,.33),DARK)
	var cap := Vector3(x,levels*high,-2.2)
	roof(cap,w+1,3.85,not barn)
	if not barn:
		part(cap+Vector3(-w*.32,1.74,0),Vector3(.94,4.92,1),ASH)
		for i in 12:
			var a := cap+Vector3(rand(1,w*.5),0,1.12)
			beam(a,a+Vector3(rand(-1.3,1.3),rand(.12,1.8),0),.11,DARK)
	else:
		for i in 6:
			part(Vector3(x+w*.28+i*.7,.4,-1.18),Vector3(.94,.88,.84),Color("a5844e"),LOG,0,0,PI*.5)

func chapel() -> void:
	var mid := x_at(259.5)
	var top := 6.8*unit
	var z := -2.35
	for j in 49:
		part(Vector3(mid,j*.25+.1,z-.38),Vector3(.245,unit*29,.43),WOOD.darkened(rand(.17,.39)),LOG,PI*.5)
	for i in 11:
		var x := x_at(245)+i*unit*2.9
		part(Vector3(x,top*.5,z),Vector3(.34,top,.35),DARK)
		if i<10:
			var center := Vector3(x+unit*1.45,0,z)
			for base in [0.,3.4*unit]:
				var w: Vector3 = center+Vector3.UP*(base+2.86)
				window(w,1.35,3.24,false)
				roof(w+Vector3.UP*1.7,1.89,1.2,false)
				for side in [-1,1]:
					beam(w+Vector3(.62*side,-1.62,.16),w+Vector3(0,1.61,.16),.07,ASH)
			lamp(center+Vector3(-1.84,2.65,.43))
	var altar := Vector3(mid,0,-1.48)
	for i in 3:
		part(altar+Vector3.UP*(.11+i*.21),Vector3(5.3-.46*i,.2,.86),ASH)
	part(altar+Vector3.UP*1.09,Vector3(2.86,.91,.68),DARK)
	part(altar+Vector3.UP*1.57,Vector3(3.21,.13,.8),Color("bea47f"))
	part(altar+Vector3(0,1.08,.38),Vector3(1.16,.94,.06),Color("782520"))
	for s in [-1,1]:
		for i in 4:
			var candle := altar+Vector3((.74+i*.22)*s,1.79+i*.045,.24)
			part(candle,Vector3(.054,.3+i*.09,.054),Color("e5c785"),LOG)
			part(candle+Vector3.UP*(.21+i*.045),Vector3(.065,.14,.065),GOLD,FIR,0,LIGHT)
	var halo := altar+Vector3.UP*3.94
	for i in 16:
		var ray := Vector3.UP.rotated(Vector3.BACK,i*PI/8.)
		part(halo+ray*1.03,Vector3(.07,.36,.06),Color("c3934a"),BLOCK,i*PI/8.)
	part(halo+Vector3.BACK*.14,Vector3(.22,3.56,.23),Color("b88743"))
	part(halo+Vector3(0,.36,.14),Vector3(1.74,.22,.24),Color("b88743"))
	for i in 3: roof(Vector3(x_at(250+i*9.5),top,z),17.3,3.7,false)
	var p := Vector3(x_at(262),top,-1.43)
	for side in [-1,1]:
		part(p+Vector3(3.48*side,3.17,0),Vector3(.39,6.32,.44),WOOD)
		beam(p+Vector3(3.48*side,3.95,0),p+Vector3(1.3*side,6,0),.27,BARK)
	roof(p+Vector3.UP*6.28,8.2,5.25,false)
	part(p+Vector3(-1.72,5.75,0),Vector3(.1,1.52,.12),IRON)
	part(p+Vector3(-1.72,4.25,0),Vector3(1.89,2.28,1.66),Color("947441"),FIR)
	part(p+Vector3(-1.72,3.32,0),Vector3(1.99,.23,1.97),Color("af8c56"),LOG)
	part(p+Vector3(-1.72,2.95,0),Vector3(.43,.64,.41),IRON,STONE)
	beam(p+Vector3.UP*11,p+Vector3.UP*13.4,.15,IRON)
	part(p+Vector3.UP*12.54,Vector3(1.26,.15,.15),IRON)

func windmill(x: float,y: float) -> void:
	var p := Vector3(x,y,-4)
	for side in [-1,1]:
		beam(p+Vector3.RIGHT*side*1.45,p+Vector3.UP*5.7,.23,BARK)
	for j in 5: part(p+Vector3.UP*(j+.35),Vector3(2.8-j*.51,.13,.21),WOOD)
	var center := p+Vector3(0,5.6,.33)
	for i in 12:
		var v := Vector3.UP.rotated(Vector3.BACK,i*PI/6+.14)
		beam(center,center+v*2.8,.081,IRON)
		part(center+v*2.12,Vector3(.57,1.47,.15),ASH,BLOCK,i*PI/6+.23)
	part(center+Vector3.BACK*.14,Vector3(.57,.4,.57),BARK,LOG,0,0,PI*.5)

func truck(parent: Node3D,w: float,h: float) -> void:
	var paint := Color("55523b")
	var body := Vector3(0,0,-1.34)
	var axle := h*.198
	part(body+Vector3(w*.5,h*.31,0),Vector3(w,.4,1.52),DARK)
	part(body+Vector3(w*.34,h*.49,0),Vector3(w*.66,h*.32,1.72),paint)
	for i in 4:
		part(body+Vector3(w*.34,h*(.42+.065*i),.895),Vector3(w*.65,h*.058,.105),WOOD.darkened(rand(.28,.62)))
	for i in 6:
		part(body+Vector3(w*(.025+i*.126),h*.51,.98),Vector3(.09,h*.32,.09),IRON)
	var tarp := Color("655646")
	part(body+Vector3(w*.34,h*.75,0),Vector3(w*.65,h*.35,1.66),tarp)
	part(body+Vector3(w*.34,h*.91,0),Vector3(.66*w,h*.16,1.83),tarp)
	for i in 6:
		var x := w*(.021+i*.127)
		part(body+Vector3(x,h*.78,.87),Vector3(.076,h*.396,.088),BARK)
		if i<5:
			beam(body+Vector3(x,h*.61,.88),body+Vector3(x+w*.126,h*.87,.88),.052,DARK)
	part(body+Vector3(w*.787,h*.55,0),Vector3(w*.208,h*.48,1.71),paint)
	part(body+Vector3(w*.787,h*.76,0),Vector3(w*.197,h*.25,1.76),Color("273439"))
	part(body+Vector3(w*.787,h*.89,0),Vector3(w*.234,.127,1.9),paint)
	for s in [-1,1]:
		part(body+Vector3(w*(.787+s*.096),h*.735,.902),Vector3(.092,h*.28,.115),paint,BLOCK,s*.12)
	part(body+Vector3(.93*w,h*.5,0),Vector3(.15*w,h*.26,1.6),paint)
	for i in 7:
		part(body+Vector3(w*(.91+i*.012),h*.53,.81),Vector3(.041,.26,.048),DARK)
	part(body+Vector3(w*.745,h*.588,.895),Vector3(.22,.047,.048),IRON)
	part(body+Vector3(w*.99,h*.45,.822),Vector3(.18,.15,.1),GOLD,BLOCK,0,LIGHT)
	part(body+Vector3(w*.98,h*.29,.83),Vector3(.68,.21,.23),IRON)
	for f in [.137,.302,.853]:
		var center := Vector3(w*f,axle,-.35)
		for j in 4:
			part(center+Vector3.BACK*(.106*j),Vector3(axle*2, .26,axle*2)*[1.0,.76,.53,.27][j],[BLACK,Color("282629"),paint,IRON][j],LOG,0,0,PI*.5)
		for j in 6:
			var v := Vector3.RIGHT.rotated(Vector3.BACK,j*PI/3.)
			part(center+v*axle*.39+Vector3.BACK*.31,Vector3(.065,.065,.06),BLACK)
	flush(parent)
