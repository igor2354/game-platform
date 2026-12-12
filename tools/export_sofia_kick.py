"""Bake Sofia's authored kick into the native 3D skeleton's coordinates.

Run with Blender in background mode on the approved source .blend:
    blender -b source.blend --python tools/export_sofia_kick.py -- output.tres
"""
import math
import sys
from pathlib import Path

import bpy
from mathutils import Matrix, Vector


output = Path(sys.argv[sys.argv.index("--") + 1])
scene = bpy.context.scene
rig = next(obj for obj in scene.objects if obj.type == "ARMATURE" and obj.pose.bones.get("hip"))
bones = [bone.name for bone in rig.data.bones if bone.use_deform]
assert len(bones) == len(set(bones)) == 61
# Runtime sample indices stay on the original 60 Hz timeline.
assert scene.render.fps in (60, 120) and scene.render.fps_base == 1
step = scene.render.fps // 60
assert (scene.frame_start, scene.frame_end) == (1, 1 + (88 - 1) * step)

# Blender +X is the author's direction of travel. The game avatar faces +Z.
blender_to_game = Matrix(((1, 0, 0), (0, 0, 1), (0, -1, 0)))
facing = Matrix.Rotation(-math.pi / 2, 3, "Y") @ blender_to_game
export_rotation = facing.to_quaternion()
rest_conversion = blender_to_game.to_quaternion().inverted()
scale = 1.75 / 1.610654


def evaluated_pose(frame):
    scene.frame_set(1 + (frame - 1) * step)
    bpy.context.view_layer.update()
    return rig.evaluated_get(bpy.context.evaluated_depsgraph_get())


initial = evaluated_pose(scene.frame_start)
feet = [initial.matrix_world @ initial.pose.bones[name].head for name in ("r_foot", "l_foot")]
center = (feet[0] + feet[1]) * .5
origin = Vector((center.x, center.y, 0))
rest = {name: (rig.matrix_world @ rig.data.bones[name].matrix_local).to_quaternion().inverted()
        for name in bones}
rows = []
previous = {}
for frame in range(1, 89):
    pose = evaluated_pose(frame)
    row = []
    for name in bones:
        bone = pose.pose.bones[name]
        point = facing @ (pose.matrix_world @ bone.head - origin) / scale
        rotation = (export_rotation @ (pose.matrix_world @ bone.matrix).to_quaternion()
                    @ rest[name] @ rest_conversion).normalized()
        if name in previous:
            rotation.make_compatible(previous[name])
        previous[name] = rotation.copy()
        row.extend((*point, rotation.x, rotation.y, rotation.z, rotation.w))
    assert all(math.isfinite(value) for value in row)
    rows.append(", ".join(f"{value:.6f}" for value in row))

output.write_text(
    '[gd_resource type="Resource" format=3]\n\n[resource]\n'
    + 'metadata/bones = PackedStringArray(' + ', '.join(f'"{name}"' for name in bones) + ')\n'
    + 'metadata/first_frame = 1\nmetadata/last_frame = 88\n'
    + 'metadata/fps = 60\nmetadata/contact_frame = 43\n'
    + 'metadata/poses = PackedFloat32Array(\n' + ',\n'.join(rows) + '\n)\n',
    encoding="utf-8",
)
print("BAKED", len(rows), "frames,", len(bones), "bones")
