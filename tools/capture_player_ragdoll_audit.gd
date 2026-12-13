extends SceneTree
const MEDIA=preload("res://tools/media_paths.gd")
var stage: Node3D
var rendered_globals: Array[Transform3D]=[]
func _initialize(): run.call_deferred()
func frames(n):
 for i in n: await physics_frame
func record_pose():
 var rig=stage.player.model.rig
 rendered_globals.resize(rig.get_bone_count())
 for i in rendered_globals.size(): rendered_globals[i]=rig.global_transform*rig.get_bone_global_pose(i)
func capture(label):
 await process_frame
 await RenderingServer.frame_post_draw
 root.get_texture().get_image().save_png(MEDIA.path("docs/core/player_ragdoll_2026-11-18/"+label+".png"))
func inspect_skin():
 var minimum=INF
 var below=0
 var total=0
 var lowest_bone=""
 for mesh in stage.player.model.model.find_children("*","MeshInstance3D",true,false):
  if mesh.skin==null: continue
  var transforms=[]
  var names=[]
  for bind in mesh.skin.get_bind_count():
   var bone=mesh.skin.get_bind_bone(bind)
   if bone<0: bone=stage.player.model.rig.find_bone(mesh.skin.get_bind_name(bind))
   transforms.append(rendered_globals[bone]*mesh.skin.get_bind_pose(bind))
   names.append(stage.player.model.rig.get_bone_name(bone))
  for surface in mesh.mesh.get_surface_count():
   var arrays=mesh.mesh.surface_get_arrays(surface)
   var vertices=arrays[Mesh.ARRAY_VERTEX]
   var bones=arrays[Mesh.ARRAY_BONES]
   var weights=arrays[Mesh.ARRAY_WEIGHTS]
   var influences=int(bones.size()/vertices.size())
   for vertex in vertices.size():
    var world=Vector3.ZERO
    for influence in influences:
     var offset=vertex*influences+influence
     world+=(transforms[bones[offset]]*vertices[vertex])*weights[offset]
    if world.y<minimum:
     minimum=world.y
     var strongest=0
     for influence in influences:
      if weights[vertex*influences+influence]>weights[vertex*influences+strongest]: strongest=influence
     lowest_bone=names[bones[vertex*influences+strongest]]
    if world.y<-.05: below+=1
    total+=1
 print("SKIN min_y=",minimum," vertices_below_5cm=",below," vertices=",total," lowest_bone=",lowest_bone)
func run():
 stage=load("res://scenes/core/polygon_3d.tscn").instantiate()
 stage.load_user_settings=false
 root.add_child(stage)
 await frames(8)
 for enemy in stage.combat.enemies: enemy.set_test_frozen(true)
 stage.camera_settings.camera_enabled=false
 stage.camera.size=3.1
 var p=stage.player
 p.position=Vector3(-3,.02,0)
 await frames(60)
 stage.combat.set_process(false)
 stage.combat.set_physics_process(false)
 stage.combat.pivot.hide()
 var rag=p.model.death_ragdoll
 rag.simulator.modification_processed.connect(record_pose)
 rag.rng.seed=29
 var blast=OS.get_cmdline_user_args().has("blast")
 if blast:
  var profile=stage.ragdoll_settings.snapshot()
  profile.explosion_damage=40
  profile.explosion_shockwave_damage=15
  profile.explosion_audio_enabled=false
  preload("res://scripts/core/explosion_3d.gd").spawn(stage,p.position+Vector3(-1,.7,0),profile)
 else: p.take_damage(1000)
 var previous=0
 for tick in [4,16,40,90,180,360]:
  await frames(tick-previous)
  previous=tick
  var center=rag.bodies[0].global_position if rag.active else p.global_position+Vector3.UP*.8
  for view in [0,1,2]:
   stage.camera.position=center+([Vector3(0,.4,5),Vector3(3,2,4),Vector3(0,4,.5)][view])
   stage.camera.look_at(center)
   await capture(("final_blast" if blast else "final_death")+"_%03d_%d"%[tick,view])
  print("FRAME ",tick," HP ",p.health," active ",rag.active)
 if rag.active: inspect_skin()
 stage.queue_free()
 await process_frame
 quit()
