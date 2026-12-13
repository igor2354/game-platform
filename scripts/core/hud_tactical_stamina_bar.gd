extends Control
## Thin tactical-line stamina meter from the selected reference.
var accent := Color("eee5d3"):
 set(next):
  accent=next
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
 var start := 2.0
 var finish := size.x-2.0
 if finish <= start: return
 var y := 10.0
 draw_line(Vector2(start,y),Vector2(finish,y),Color("4a4741"),3.0,true)
 var end := start+(finish-start)*value
 if end <= start: return
 var fill_color := _tinted(Color("cbc5b6")) if value > 0.3 else Color("aa5953") if value > 0.12 else Color("f0514b")
 if value <= 0.12:
  draw_line(Vector2(start,y),Vector2(end,y),Color("f0514b40"),10.0,true)
 draw_line(Vector2(start,y),Vector2(end,y),fill_color,3.0,true)
 draw_line(Vector2(start,y-1),Vector2(end,y-1),fill_color.lightened(0.18),1.0,true)

func _tinted(base: Color) -> Color:
 var reference:=Color("eee5d3")
 return Color(minf(base.r*accent.r/reference.r,1.0),minf(base.g*accent.g/reference.g,1.0),minf(base.b*accent.b/reference.b,1.0))
