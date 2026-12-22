extends SceneTree
func _initialize():
 var ref = load("res://resources/core/zombie_3d/ZombieRig.glb").instantiate()
 var original = ref.find_children("*","MeshInstance3D",true,false)[0]
 var dir = "res://resources/core/zombie_3d/looks/"
 DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(dir))
 for name in ["army0","army1","army2","army3","rural1","rural2","rural3"]:
  var doc = GLTFDocument.new()
  var state = GLTFState.new()
  var err = doc.append_from_file(OS.get_cmdline_user_args()[0]+"/"+name+".glb",state)
  assert(err==OK)
  var root_node = doc.generate_scene(state)
  var source = root_node.find_children("*","MeshInstance3D",true,false)[0]
  var mapping := []
  for i in source.skin.get_bind_count():
   var bone = source.skin.get_bind_name(i)
   if bone=="": bone=root_node.find_children("*","Skeleton3D",true,false)[0].get_bone_name(source.skin.get_bind_bone(i))
   var j := -1
   for k in original.skin.get_bind_count():
    if original.skin.get_bind_name(k)==bone: j=k
   assert(j>=0,str(bone))
   mapping.append(j)
  var a = source.mesh.surface_get_arrays(0)
  var indices:PackedInt32Array = a[Mesh.ARRAY_BONES]
  for i in indices.size(): indices[i]=mapping[indices[i]]
  a[Mesh.ARRAY_BONES]=indices
  var mesh=ArrayMesh.new()
  mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,a)
  mesh.surface_set_material(0,source.mesh.surface_get_material(0))
  var geom = preload("res://scripts/core/zombie_damage_geometry_3d.gd").new()
  var dummy = MeshInstance3D.new()
  dummy.skin=original.skin
  dummy.mesh=mesh
  geom.source=dummy
  geom._partition()
  assert(geom.cached_meshes.size()==14 and geom.section_triangle_count==geom.source_triangle_count)
  mesh.set_meta("sections",geom.cached_meshes)
  dummy.free()
  geom.free()
  print(name," ",mesh.get_aabb()," ",ResourceSaver.save(mesh,dir+name+".res",ResourceSaver.FLAG_COMPRESS))
  root_node.free()
 ref.free()
 quit()
