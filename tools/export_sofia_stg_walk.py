"""Bake the edited 120 Hz Sofia walk in rig space, with the prop pivot in slot zero."""
import math
import sys
from pathlib import Path
import bpy
from mathutils import Matrix, Vector

out = Path(sys.argv[sys.argv.index("--") + 1])
scene = bpy.context.scene
rig = next(o for o in scene.objects if o.type == "ARMATURE")
pivot = scene.objects["STG-44 • отдельный предмет"]
assert (scene.frame_start, scene.frame_end, scene.render.fps, scene.render.fps_base) == (1, 99, 120, 1)
bones = [b.name for b in rig.data.bones if b.use_deform]
assert len(bones) == 61
# Inverse of build_missing_sofia_clips.py. The source already uses unscaled rig units.
convert = Matrix(((1, 0, 0), (0, 0, 1), (0, -1, 0)))
scene.frame_set(1)
start = rig.pose.bones["hip"].head.copy()
scene.frame_set(scene.frame_end)
travel = start.y - rig.pose.bones["hip"].head.y
assert 1.30 < travel < 1.35
rows = []
previous = {}
for i in range(99):
    scene.frame_set(i + 1)
    pose = rig.evaluated_get(bpy.context.evaluated_depsgraph_get()).pose.bones
    row = []
    for name in [None, *bones]:
        m = pose[name].matrix if name else pivot.matrix_world
        point = convert @ (m.translation + Vector((0, travel * i / 98, 0)))
        basis = m.to_3x3()
        if name:
            basis = basis @ rig.data.bones[name].matrix_local.to_3x3().inverted()
        q = (convert @ basis @ convert.transposed()).to_quaternion().normalized()
        if name in previous:
            q.make_compatible(previous[name])
        previous[name] = q.copy()
        row.extend((*point, q.x, q.y, q.z, q.w))
    assert all(map(math.isfinite, row))
    rows.append(row)
print("cycle seam", max(abs(a-b) for a,b in zip(rows[0],rows[-1])), "pivot",rows[0][:7])
out.write_text(
    '[gd_resource type="Resource" format=3]\n\n[resource]\n'
    + 'metadata/bones = PackedStringArray(' + ', '.join(f'"{n}"' for n in bones) + ')\n'
    + 'metadata/last_frame = 98\nmetadata/fps = 120\n'
    + 'metadata/poses = PackedFloat32Array(\n'
    + ',\n'.join(', '.join(f'{v:.6f}' for v in row) for row in rows) + '\n)\n',
    encoding="utf-8",
)
