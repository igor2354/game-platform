extends "res://scripts/core/polygon_3d.gd"
func _physics_process(_dt):
 if paused or player.health<=0: return
 var p=Vector2(player.position.x*geometry.U,760-player.position.y*geometry.U)
 if geometry.lethal_rect.has_point(p) or player.position.y<(760-geometry.bounds.end.y)/geometry.U-3:
  player.set_current_health(0)
func _ready():
 super._ready()
 for actor in combat.targets+combat.enemies: actor.queue_free()
 combat.targets.clear()
 combat.enemies.clear()
func build_map(layer: CanvasLayer):
 super.build_map(layer)
 for child in map_panel.get_child(0).get_children(): child.queue_free()
 var title=Label.new()
 title.text=geometry.map_id+" · 3D блокинг"
 map_panel.get_child(0).add_child(title)
func update_camera(dt: float):
 var old_limit=camera_settings.limit_to_level
 camera_settings.limit_to_level=false
 super.update_camera(dt)
 camera_settings.limit_to_level=old_limit
 if old_limit:
  var half=get_viewport().get_visible_rect().size.x*.5/geometry.U/maxf(.1,camera_settings.zoom)
  var left=geometry.bounds.position.x/geometry.U+half
  var right=geometry.bounds.end.x/geometry.U-half
  camera.position.x=clampf(camera.position.x,left,right) if left<=right else geometry.bounds.get_center().x/geometry.U
func _unhandled_key_input(event: InputEvent):
 if event is InputEventKey and event.physical_keycode==KEY_E: return
 super._unhandled_key_input(event)
