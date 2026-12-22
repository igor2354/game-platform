import bpy,sys,math,pathlib
from mathutils import Quaternion
root=pathlib.Path(sys.argv[-1]).resolve()
template=next(root.glob('Подготовка*/build_zombie_rig.py')).read_text(encoding='utf-8-sig').split('# Pose keys')[0]
out=root/'Подготовка_рига_2026-11-12'/'variants'
out.mkdir(exist_ok=True)
for category,folder in [('rural','Сельские'),('army','Солдаты')]:
 for index,path in enumerate(sorted((root/folder).glob('*.glb'),key=lambda f:f.name.replace(' (+)',''))):
  if category=='rural' and index==0: continue
  name=category+str(index)
  print(name,path,flush=True)
  code=template.replace('factor=1.8/1.0806251764297485','factor=1.8/max(meshes[0].dimensions)')
  angle=math.radians(([0,48,46,49] if category=='rural' else [60,54,59,59])[index])
  code=code.replace('bpy.ops.object.mode_set(mode=\'OBJECT\')',"""for e in arm.edit_bones:
 if e.name.startswith(('upper_arm','forearm','hand')):
  s=1 if e.name.endswith('L') else -1
  pivot=Vector((s*.19,0,1.43))
  q=Quaternion((0,1,0),s*(angle-.17))
  e.head=pivot+q@(e.head-pivot)
  e.tail=pivot+q@(e.tail-pivot)
bpy.ops.object.mode_set(mode='OBJECT')""")
  sys.argv=['prep','--',str(path),str(out)]
  exec(code,globals())
  for side,s in [('L',1),('R',-1)]:
   pb=rig.pose.bones['upper_arm_'+side]
   mat=pb.matrix.copy()
   pb.matrix=Matrix.Translation(mat.translation)@Quaternion((0,1,0),-s*(angle-.17)).to_matrix().to_4x4()@Matrix.Translation(-mat.translation)@mat
  bpy.context.view_layer.update()
  for o in meshes:
   bpy.context.view_layer.objects.active=o
   bpy.ops.object.modifier_apply(modifier=next(m.name for m in o.modifiers if m.type=='ARMATURE'))
  bpy.context.view_layer.objects.active=rig
  bpy.ops.object.mode_set(mode="POSE");bpy.ops.pose.armature_apply();bpy.ops.object.mode_set(mode="OBJECT")
  for o in meshes:o.modifiers.new('Skin','ARMATURE').object=rig
  for image in bpy.data.images:
   if image.size[0]>1024:image.scale(1024,1024)
  print('weights',missing,meshes[0].dimensions,flush=True)
  bpy.ops.export_scene.gltf(filepath=str(pathlib.Path(out)/(name+'.glb')),export_format='GLB',export_animations=False,export_all_influences=False)
