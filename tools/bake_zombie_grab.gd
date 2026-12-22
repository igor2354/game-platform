extends SceneTree
func _initialize():
 var doc = GLTFDocument.new()
 var state = GLTFState.new()
 var err = doc.append_from_file(OS.get_cmdline_user_args()[0]+"/grab.glb",state)
 assert(err==OK)
 var model = doc.generate_scene(state)
 var animator = model.find_children("*","AnimationPlayer",true,false)[0]
 var ref = load("res://resources/core/zombie_3d/ZombieRig.glb").instantiate()
 var original = ref.find_children("*","AnimationPlayer",true,false)[0].get_animation("attack")
 print(animator.get_animation_list())
 var clip = animator.get_animation(animator.get_animation_list()[0])
 var rig_path:String = original.track_get_path(0).get_concatenated_names()
 for i in clip.get_track_count():
  clip.track_set_path(i,NodePath(rig_path+":"+str(clip.track_get_path(i).get_concatenated_subnames())))
 print(clip.track_get_path(0)," ",clip.length," ",ResourceSaver.save(clip,"res://resources/core/zombie_3d/grab.res"))
 model.free()
 ref.free()
 quit()
