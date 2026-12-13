extends RefCounted
## Shared appearance of the optional HUD backing in the game and its preview.

static func make(enabled: bool,color: Color,opacity: float) -> StyleBox:
 var style: StyleBox
 if enabled and opacity > 0.0:
  var fill:=StyleBoxFlat.new()
  fill.bg_color=Color(color.r,color.g,color.b,opacity)
  fill.set_corner_radius_all(4)
  style=fill
 else:
  style=StyleBoxEmpty.new()
 style.content_margin_left=12
 style.content_margin_right=12
 style.content_margin_top=7
 style.content_margin_bottom=7
 return style
