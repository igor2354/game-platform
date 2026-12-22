extends Control

var kind := ""
const EDGE = Color("372c24")
const STEEL = Color("75726a")
const BRASS = Color("c29b54")

func magazine(id:String,origin:Vector2,zoom:float) -> void:
 draw_set_transform(origin,-.12,Vector2.ONE*zoom)
 var width:float = {"m1911":23,"mp40":27,"stg44":39,"svt":49}[id]
 var h:float = {"m1911":75,"mp40":94,"stg44":88,"svt":54}[id]
 var curve := 15.0 if id=="stg44" else 4.0 if id=="svt" else 0.0
 var top := -h*.5
 for i in 12:
  var y := i/11.0
  var x := curve*y*y-width*.5
  draw_rect(Rect2(x,top+y*h,width,h/11+1),EDGE)
  draw_rect(Rect2(x+2,top+y*h,width-4,h/11+1),Color("44474a"))
  for groove in [.24,.49,.74]:
   draw_rect(Rect2(x+width*groove,top+y*h,2,h/11+1),Color("90918a"))
   draw_rect(Rect2(x+width*groove+2,top+y*h,2,h/11+1),Color("222428"))
 draw_rect(Rect2(-width*.5-2,top,width+4,6),STEEL)
 draw_rect(Rect2(curve-width*.5-2,h*.5+3,width+4,5),EDGE)
 draw_line(Vector2(-width*.36,top),Vector2(width*.36,top),BRASS,5,true)

func _draw() -> void:
 var scale_factor := minf(size.x/138.0,size.y/100.0)
 draw_set_transform(size*.5,0,Vector2.ONE*scale_factor)
 match kind:
  "knife":
   draw_colored_polygon(PackedVector2Array([Vector2(-12,1),Vector2(56,-44),Vector2(42,-15),Vector2(-3,15)]),STEEL)
   draw_line(Vector2(-50,37),Vector2(-5,7),Color("613a25"),18,true)
   draw_line(Vector2(-18,-6),Vector2(3,22),EDGE,6,true)
  "tools":
   draw_rect(Rect2(-52,-24,104,62),EDGE)
   draw_rect(Rect2(-49,-21,98,56),Color("766b48"))
   draw_rect(Rect2(-20,-38,40,15),EDGE,false,6)
   draw_line(Vector2(-50,0),Vector2(50,0),EDGE,4)
   for x in [-30,20]: draw_rect(Rect2(x,-7,11,18),BRASS)
  "part":
   for i in 12:
    var angle := TAU*i/12
    draw_line(Vector2.from_angle(angle)*30,Vector2.from_angle(angle)*46,EDGE,13,true)
   draw_circle(Vector2.ZERO,39,EDGE)
   draw_circle(Vector2.ZERO,34,STEEL)
   draw_circle(Vector2.ZERO,25,EDGE)
   draw_circle(Vector2.ZERO,18,BRASS)
   draw_circle(Vector2.ZERO,11,EDGE)
  "grenade":
   draw_arc(Vector2(15,-32),13,0,TAU,32,EDGE,4,true)
   draw_rect(Rect2(-10,-44,20,22),EDGE)
   draw_circle(Vector2(0,8),36,EDGE)
   draw_circle(Vector2(0,8),32,Color("696642"))
   for x in [-12,12]: draw_line(Vector2(x,-23),Vector2(x,39),EDGE,3)
   for y in [-7,8,23]: draw_line(Vector2(-30,y),Vector2(30,y),EDGE,3)
  _:
   if not kind.begins_with("ammo:"): return
   var id := kind.get_slice(":",1)
   var form := kind.get_slice(":",2)
   if form=="box":
    var ink:Color = {"m1911":Color("572a22"),"mp40":Color("27483f"),"stg44":Color("23394a"),"svt":Color("7d2530")}[id]
    draw_colored_polygon(PackedVector2Array([Vector2(-59,-26),Vector2(-40,-43),Vector2(62,-43),Vector2(43,-26)]),Color("dec19b"))
    draw_colored_polygon(PackedVector2Array([Vector2(43,-26),Vector2(62,-43),Vector2(62,23),Vector2(43,40)]),Color("755039"))
    draw_rect(Rect2(-59,-26,103,66),Color("bd9663"))
    draw_rect(Rect2(-59,-26,103,66),EDGE,false,2)
    draw_rect(Rect2(-53,-20,91,54),Color("ebdbb7"))
    draw_rect(Rect2(-53,-20,91,11),ink)
    draw_rect(Rect2(-53,25,91,9),ink)
    var feeds = preload("res://scripts/campaign/catalog.gd").FEEDS
    draw_string(ThemeDB.fallback_font,Vector2(-52,14),feeds[id].ammo,HORIZONTAL_ALIGNMENT_CENTER,89,17,ink)
    return
   if form=="clip":
    magazine(id,size*.5,scale_factor*.9)
    return
   if form!="loose":
    magazine(id,size*.5+Vector2(-42,0)*scale_factor,scale_factor*.88)
    draw_set_transform(size*.5+Vector2(24,7)*scale_factor,0,Vector2.ONE*scale_factor*.73)
   var n:int = {"m1911":2,"mp40":4,"stg44":3,"svt":2}[id]
   var w:float = {"m1911":34,"mp40":22,"stg44":20,"svt":16}[id]
   var h:float = {"m1911":67,"mp40":57,"stg44":85,"svt":97}[id]
   if form=="loose": n = 1
   for i in n:
    var x := (i-(n-1)*.5)*(w+5)
    var y := -h*.5
    var rifle := id in ["svt","stg44"]
    var length := h*(.63 if rifle else .7)
    var top := y+h-length
    var metal := STEEL if id=="stg44" else BRASS
    if rifle:
     var tip := PackedVector2Array([Vector2(x,y),Vector2(x+w*.39,top+3),Vector2(x-w*.39,top+3)])
     draw_colored_polygon(tip,Color("8b452a"))
     draw_colored_polygon(PackedVector2Array([tip[0],Vector2(x-1,top+3),tip[2]]),Color("d8945d"))
     draw_line(tip[0],tip[2],EDGE,1,true)
     draw_line(Vector2(x-w*.25,top-5),Vector2(x-w*.09,y+10),Color("ffd496"),1,true)
    else:
     draw_circle(Vector2(x,y+w*.46),w*.46,EDGE)
     for layer in 10:
      draw_circle(Vector2(x-layer*w*.018,y+w*.46-layer*w*.016),w*(.41-layer*.033),Color("73351f").lerp(Color("f0af79"),layer*.1))
    draw_rect(Rect2(x-w*.5,top,w,length),EDGE)
    for j in 28:
     var u := j/28.0
     var light := .56*sin(PI*u)+.62*exp(-pow((u-.29)*9,2))+.28*exp(-pow((u-.86)*16,2))
     var shade := metal.darkened(.64).lerp(metal.lightened(.36),light)
     draw_rect(Rect2(x-w*.5+1+u*(w-2),top+1,(w-2)/28.0+.2,length-3),shade)
    draw_line(Vector2(x-w*.45,top+1),Vector2(x+w*.45,top+1),metal.lightened(.48),1,true)
    draw_line(Vector2(x-w*.5,h*.5-7),Vector2(x+w*.5,h*.5-7),EDGE,2)
