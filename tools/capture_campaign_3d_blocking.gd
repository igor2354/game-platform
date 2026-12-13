extends SceneTree
func _initialize(): run.call_deferred()
func run():
 for id in ["prologue","prologue_v2","hub","terra"]:
  var stage=load("res://scenes/campaign/"+id+"_3d.tscn").instantiate()
  stage.load_user_settings=false
  root.add_child(stage)
  stage.game_hud.hide()
  for i in 90: await physics_frame
  await RenderingServer.frame_post_draw
  var path=ProjectSettings.globalize_path("res://../../../5_Проверки и отчёты/blocking_occlusion_2026-11-27/"+id+".png")
  get_root().get_texture().get_image().save_png(path)
  for angle in [-25.0,25.0]:
   stage.inspection=true
   stage.camera_settings.camera_yaw_3d=angle
   stage.camera_settings.follow_speed=0
   stage.update_camera(1.0)
   await process_frame
   await RenderingServer.frame_post_draw
   get_root().get_texture().get_image().save_png(path.replace(".png","_angle_"+str(int(angle))+".png"))
  stage.queue_free()
  await process_frame
 quit()
