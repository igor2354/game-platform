extends SceneTree
func _initialize(): run.call_deferred()
func run():
 var menu=load("res://scenes/frontend.tscn").instantiate()
 menu.load_user_settings=false
 root.add_child(menu)
 await process_frame
 for id in ["prologue","prologue_v2","hub","terra"]:
  menu.selected_level=id
  menu.selected_weapon="stg44"
  menu.launch(true)
  for i in 10: await physics_frame
  if not menu.game is Node3D: push_error("FAIL native route "+id);quit(1);return
  print("PASS frontend ",id)
  await menu.return_to_menu()
 menu.queue_free()
 await process_frame
 quit()
