extends Control
## Code-drawn health meter based on the approved tactical line-bar reference.
var accent := Color("eee5d3"):
 set(next):
  accent=next
  queue_redraw()
var preview := 0.0:
 set(next):
  if is_equal_approx(preview,next): return
  preview = next
  queue_redraw()
var value := 1.0:
 set(next):
  var bounded := clampf(next,0.0,1.0)
  if is_equal_approx(value,bounded): return
  value=bounded
  queue_redraw()

func _ready() -> void:
 custom_minimum_size.y=18
 mouse_filter=Control.MOUSE_FILTER_IGNORE

func _draw() -> void:
 var width := size.x
 if width < 50.0: return
 var metal := _tinted(Color("a59e8e"))
 var track := Color("080b0c")
 var start := 2.0
 var finish := width-4.0
 var top := 3.0
 var bottom := 16.0
 var outline := PackedVector2Array([Vector2(start+10,top),Vector2(finish,top),Vector2(finish-12,bottom),Vector2(start,bottom),Vector2(start+10,top)])
 draw_colored_polygon(outline,track)
 draw_polyline(outline,metal,1.0,true)
 var inner_start := start+4.0
 var inner_end := finish-3.0
 var fill_width := (inner_end-inner_start)*value
 if preview>0:
  var target := (inner_end-inner_start)*minf(value+preview,1)
  var bevel := minf(8,target*.45)
  draw_colored_polygon(PackedVector2Array([Vector2(inner_start+bevel,top+3),Vector2(inner_start+target,top+3),Vector2(inner_start+target-bevel,bottom-3),Vector2(inner_start,bottom-3)]),Color("e2e2e2"))
 if fill_width <= 0.0: return
 var fill_color := _tinted(Color("9da985")) if value > 0.6 else _tinted(Color("c4bbaa")) if value > 0.3 else Color("a25d5a") if value > 0.12 else Color("dc5350")
 var left := inner_start
 var right := minf(inner_end,left+fill_width)
 var slant := minf(8.0,fill_width*0.45)
 draw_colored_polygon(PackedVector2Array([Vector2(left+slant,top+3),Vector2(right,top+3),Vector2(right-slant,bottom-3),Vector2(left,bottom-3)]),fill_color)
 if preview>0.005:
  draw_line(Vector2(right,top+3),Vector2(right-slant,bottom-3),track,1.4,true)
 if value <= 0.12:
  draw_line(Vector2(left+8,top+3),Vector2(minf(right,left+19),top+3),Color("ff9790"),1.0,true)

func _tinted(base: Color) -> Color:
 var reference:=Color("eee5d3")
 return Color(minf(base.r*accent.r/reference.r,1.0),minf(base.g*accent.g/reference.g,1.0),minf(base.b*accent.b/reference.b,1.0))
