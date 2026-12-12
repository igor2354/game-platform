"""Bake the user's complete crouch sequence from Blender, without editing it.

Run Blender in background on the authored .blend:
    blender -b source.blend --python tools/export_sofia_crouch.py -- output.tres
"""
import math
import sys
from pathlib import Path

import bpy
from mathutils import Matrix, Vector

out = Path(sys.argv[sys.argv.index("--") + 1])
scene = bpy.context.scene
rig = next(o for o in scene.objects if o.type == "ARMATURE" and o.pose.bones.get("hip"))
bones = [b.name for b in rig.data.bones if b.use_deform]
assert len(bones) == 61
# Runtime sample indices stay on the original 60 Hz timeline.
assert scene.render.fps in (60, 120) and scene.render.fps_base == 1
step = scene.render.fps // 60
assert (scene.frame_start, scene.frame_end) == (1, 1 + (102 - 1) * step)
ENTRY_END, HOLD_END = 36, 67
# The authored file faces +X and uses a 1.75 m figure. The game skeleton
# faces +Z and is scaled from 1.610654 m by the player model.
blender_to_game = Matrix(((1, 0, 0), (0, 0, 1), (0, -1, 0)))
facing = Matrix.Rotation(-math.pi / 2, 3, "Y") @ blender_to_game
export_rotation = facing.to_quaternion()
rest_conversion = blender_to_game.to_quaternion().inverted()
scale = 1.75 / 1.610654
def evaluated(frame):
    scene.frame_set(1 + (frame - 1) * step)
    bpy.context.view_layer.update()
    return rig.evaluated_get(bpy.context.evaluated_depsgraph_get())

initial = evaluated(1)
feet = [initial.matrix_world @ initial.pose.bones[n].head for n in ("r_foot", "l_foot")]
center = (feet[0] + feet[1]) * .5
origin = Vector((center.x, center.y, 0))
rest = {n: (rig.matrix_world @ rig.data.bones[n].matrix_local).to_quaternion().inverted() for n in bones}
rows = []
previous = {}
for frame in range(1, 103):
    pose = evaluated(frame)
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
    assert all(math.isfinite(value) for value in row), frame
    assert pose.pose.bones["head"].head.z > pose.pose.bones["hip"].head.z + .35, frame
    rows.append(", ".join(f"{value:.6f}" for value in row))
out.write_text(
    '[gd_resource type="Resource" format=3]\n\n[resource]\n'
    + 'metadata/bones = PackedStringArray(' + ', '.join(f'"{n}"' for n in bones) + ')\n'
    + 'metadata/first_frame = 1\nmetadata/last_frame = 102\nmetadata/fps = 60\n'
    + f'metadata/entry_end = {ENTRY_END}\nmetadata/hold_end = {HOLD_END}\n'
    + 'metadata/poses = PackedFloat32Array(\n' + ',\n'.join(rows) + '\n)\n',
    encoding="utf-8",
)
print("BAKED", len(rows), "frames", len(bones), "bones; entry 1-36, hold 36-67, exit 67-102")
