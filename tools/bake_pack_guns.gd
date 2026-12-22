extends SceneTree

func _initialize():
 bake.call_deferred()

func bake():
 var view := SubViewport.new()
 view.size = Vector2i(768,280)
 view.transparent_bg = true
 view.own_world_3d = true
 root.add_child(view)
 var camera := Camera3D.new()
 camera.projection = Camera3D.PROJECTION_ORTHOGONAL
 camera.keep_aspect = Camera3D.KEEP_WIDTH
 camera.near = .001
 camera.far = 10000
 camera.environment = Environment.new()
 camera.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
 camera.environment.ambient_light_color = Color.WHITE
 camera.environment.ambient_light_energy = 1.15
 view.add_child(camera)
 var light := DirectionalLight3D.new()
 light.rotation_degrees = Vector3(-40,-20,0)
 light.light_energy = 2.2
 view.add_child(light)
 var files := {"m1911":"M1911","svt":"SVT40","mp40":"MP40","stg44":"STG44"}
 for id in files:
  var gun = load("res://resources/core/weapons_3d/"+files[id]+".glb").instantiate()
  view.add_child(gun)
  gun.rotation.y = PI*.5 if id=="mp40" else PI
  if id=="svt": gun.basis = Basis(Vector3.FORWARD,Vector3.UP,Vector3.RIGHT)
  var box := AABB()
  for mesh in gun.find_children("*","MeshInstance3D",true,false):
   var bounds: AABB = mesh.global_transform*mesh.get_aabb()
   box = bounds if box.size==Vector3.ZERO else box.merge(bounds)
  camera.size = maxf(box.size.x,box.size.y*768/280)*1.05
  camera.position = box.get_center()+Vector3.BACK*box.size.length()*2
  view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
  for i in 3: await RenderingServer.frame_post_draw
  var result := view.get_texture().get_image().save_png("res://resources/core/inventory/"+id+".png")
  if result!=OK:
   quit(1)
   return
  gun.free()
 quit()
