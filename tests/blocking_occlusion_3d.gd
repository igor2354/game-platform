extends SceneTree
var failures=0
func check(ok,label):
 if not ok: failures+=1;push_error("FAIL "+label)
 else: print("PASS ",label)
func _initialize(): run.call_deferred()
func frames():
 for i in 4: await physics_frame;await process_frame
func run():
 var stage=load("res://scenes/core/polygon_3d.tscn").instantiate()
 stage.load_user_settings=false
 root.add_child(stage)
 await frames()
 stage.player.set_physics_process(false)
 stage.player.position=Vector3(0,20,0)
 stage.camera_settings.follow_speed=0
 stage.camera_settings.camera_pitch_3d=0
 stage.update_camera(1)
 var controller
 for child in stage.get_children():
  if "obstructed" in child: controller=child
 stage.geometry.box(Rect2(-40,760-22*stage.geometry.U,80,200),.2,Color.RED,true,-2)
 var behind=stage.geometry.get_child(-2)
 stage.geometry.box(Rect2(250,760-22*stage.geometry.U,80,200),.2,Color.RED,true,2)
 var adjacent=stage.geometry.get_child(-2)
 await frames()
 check(not controller.obstructed.has(behind) and not controller.obstructed.has(adjacent),"background and adjacent object remain intact")
 stage.geometry.box(Rect2(-40,760-22*stage.geometry.U,80,200),.2,Color.RED,true,2)
 var front=stage.geometry.get_child(-2)
 await frames()
 check(controller.obstructed.has(front),"foreground overlap activates cutaway")
 check(not controller.obstructed.has(behind) and not controller.obstructed.has(adjacent),"only obstructing object receives cutaway")
 stage.player.position.x=8
 await frames()
 check(not controller.obstructed.has(front) and not front.material_override.get_shader_parameter("cutaway"),"cutaway stops after leaving overlap")
 stage.queue_free()
 await process_frame
 print("OCCLUSION failures=",failures)
 quit(int(failures>0))
