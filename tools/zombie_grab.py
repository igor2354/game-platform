import bpy,sys,pathlib,math
base=pathlib.Path(sys.argv[-1])
prep=next(base.glob('100_*/Зомби/Подготовка*'))
dest=base/'103_Анимации/Враги/Зомби/Зомби — Ложная смерть — Захват при обыске.blend'
assert not dest.exists()
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=str(prep/'ZombieRig.glb'),bone_heuristic='BLENDER')
rig=next(o for o in bpy.data.objects if o.type=='ARMATURE')
rig.animation_data_clear()
for a in list(bpy.data.actions):bpy.data.actions.remove(a)
scene=bpy.context.scene
scene.render.fps=120
scene.frame_start=1
scene.frame_end=121
rig.animation_data_create()
rig.animation_data.action=bpy.data.actions.new('grab')
for f,w in [(1,0),(14,.22),(38,1),(57,.88),(81,1),(103,.93),(121,.96)]:
 for p in rig.pose.bones:
  p.rotation_mode='XYZ'
  p.rotation_euler=(0,0,0)
  p.location=(0,0,0)
 def bend(name,x,y=0,z=0):rig.pose.bones[name].rotation_euler=tuple(map(math.radians,(x,y,z)))
 bend('spine',9+12*w)
 bend('chest',6+18*w,3*w,4*w)
 bend('head',-8+14*w)
 for side,s in [('L',1),('R',-1)]:
  bend('thigh_'+side,35*w+s*7*w)
  bend('shin_'+side,-57*w)
  bend('foot_'+side,22*w)
  bend('upper_arm_'+side,12+54*w+s*5*w,0,-s*(68-9*w))
  bend('forearm_'+side,-18-15*w,0,-s*(8+10*w))
  bend('hand_'+side,8,0,s*12*w)
 rig.pose.bones['pelvis'].location.y=-.12*w
 for p in rig.pose.bones:
  p.keyframe_insert('rotation_euler',frame=f,group=p.name)
  p.keyframe_insert('location',frame=f,group=p.name)
scene.frame_set(38)
bpy.ops.object.select_all(action='DESELECT')
bpy.context.view_layer.objects.active=rig
rig.select_set(True)
rig.show_in_front=True
rig.data.display_type='STICK'
bpy.ops.object.mode_set(mode='POSE')
bpy.ops.pose.select_all(action='SELECT')
bpy.ops.file.pack_all()
bpy.ops.wm.save_as_mainfile(filepath=str(dest))
bpy.ops.object.mode_set(mode='OBJECT')
bpy.ops.export_scene.gltf(filepath=str(prep/'variants/grab.glb'),export_format='GLB',use_selection=True,export_animation_mode='ACTIONS')