extends SceneTree
const MEDIA = preload("res://tools/media_paths.gd")

func _initialize() -> void:
 _capture.call_deferred()

func _capture() -> void:
 DisplayServer.window_set_size(Vector2i(1280,720))
 var menu=load("res://scenes/frontend.tscn").instantiate()
 menu.load_user_settings=false
 menu.test_settings_directory=OS.get_environment("TEMP").path_join("hud-tactical-capture-%d" % OS.get_process_id())
 root.add_child(menu)
 for i in 4: await process_frame
 menu.selected_level="native_polygon"
 menu.launch(false,false)
 for i in 8: await process_frame
 if not is_instance_valid(menu.game):
  push_error("Native polygon did not launch")
  quit(1)
  return
 var stage=menu.game
 var stamina_mode: bool="--stamina" in OS.get_cmdline_user_args()
 if stamina_mode: stage.paused=true
 var output_group: String="docs/core/hud_tactical_2026-12-02"
 if "--open-groups" in OS.get_cmdline_user_args(): output_group="docs/core/hud_open_groups_2026-12-02"
 if "--minimal" in OS.get_cmdline_user_args(): output_group="docs/core/hud_minimal_2026-12-04"
 if "--protocol" in OS.get_cmdline_user_args(): output_group="docs/core/hud_protocol_font_2026-12-04"
 if stamina_mode:
  output_group="docs/core/hud_stamina_tactical_no_text_2026-12-02" if "--no-text" in OS.get_cmdline_user_args() else "docs/core/hud_stamina_tactical_2026-12-02"
 var target=MEDIA.path(output_group)
 for entry in [["full",100.0],["mid",55.0],["low",25.0],["critical",8.0]]:
  if stamina_mode: stage.player.reserve=entry[1]/100.0
  else: stage.player.set_current_health(entry[1])
  stage.game_hud._process(0)
  for i in 3: await process_frame
  await RenderingServer.frame_post_draw
  var output=target.path_join(entry[0]+".png")
  root.get_texture().get_image().save_png(output)
  print("CAPTURE ",output)
 if "--open-groups" in OS.get_cmdline_user_args() or "--minimal" in OS.get_cmdline_user_args() or "--protocol" in OS.get_cmdline_user_args():
  stage.game_hud.set_editing(true)
  for i in 3: await process_frame
  await RenderingServer.frame_post_draw
  var editor_output=target.path_join("editor.png")
  root.get_texture().get_image().save_png(editor_output)
  print("CAPTURE ",editor_output)
  stage.game_hud.set_editing(false)
  stage.camera_settings.hud_gadgets_visible=false
  stage.camera_settings.hud_grenades_visible=false
  stage.game_hud._layout()
  for i in 3: await process_frame
  await RenderingServer.frame_post_draw
  var hidden_output=target.path_join("hidden_center.png")
  root.get_texture().get_image().save_png(hidden_output)
  print("CAPTURE ",hidden_output)
 menu.queue_free()
 quit()
