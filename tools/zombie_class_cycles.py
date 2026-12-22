"""Run Blender in background after tests/zombie_classes_3d.gd -- --cycles.
One editable FK action per file. Existing artist files are never overwritten.
"""
import json
import math
import os
import struct
from pathlib import Path

import bpy
from mathutils import Matrix, Quaternion, Vector

project = Path(__file__).resolve().parents[1]
library = Path(os.environ.get("UBERSHRIKE_MEDIA_ROOT", project.parents[2]))
output = library / "103_Анимации/Враги/Зомби"
samples = library / "5_Проверки и отчёты/Архив кадров/zombie_classes_20261215"
source = project / "resources/core/zombie_3d/ZombieRig.glb"
with source.open("rb") as f:
    f.seek(12)
    size = struct.unpack("<I", f.read(4))[0]
    f.seek(20)
    nodes = json.loads(f.read(size))["nodes"]
convert = Matrix.Rotation(math.pi / 2, 4, 'X')
names = ["Шаркающая ходьба", "Хромающая походка", "Бег"]


def transforms(frame, distance):
    result = {}

    def visit(i, parent):
        node = nodes[i]
        key = node["name"]
        if frame is None:
            data = node.get("translation", [0, 0, 0]) + node.get("rotation", [0, 0, 0, 1])
        else:
            data = frame[key]
        local = Matrix.LocRotScale(Vector(data[:3]), Quaternion((data[6], *data[3:6])), None)
        if key == "root":
            local.translation.z += distance
        result[key] = parent @ local
        for child in node.get("children", []):
            visit(child, result[key])

    visit(next(i for i, n in enumerate(nodes) if n["name"] == "root"), convert)
    return result


def controls(rig):
    mesh = bpy.data.meshes.new("Кольца FK")
    verts, edges = [], []
    for axis in range(3):
        start = len(verts)
        for i in range(24):
            a = math.tau*i/24
            p = [math.cos(a), math.sin(a), 0]
            verts.append(p[axis:] + p[:axis])
            edges.append((start+i, start+(i+1)%24))
    mesh.from_pydata(verts, edges, [])
    shape = bpy.data.objects.new("FK", mesh)
    rig.show_in_front = True
    for bone in rig.pose.bones:
        bone.custom_shape = shape
        bone.use_custom_shape_bone_size = False
        radius = .042 if bone.name.endswith(("_L", "_R")) else .062
        bone.custom_shape_scale_xyz = (radius,) * 3
        bone.color.palette = "THEME04" if bone.name.endswith("_L") else "THEME03" if bone.name.endswith("_R") else "THEME01"
        bone.lock_scale = (True,) * 3
        bone.lock_location = (bone.name not in ("root", "pelvis"),) * 3
    bpy.ops.object.select_all(action="DESELECT")
    bpy.context.view_layer.objects.active = rig
    rig.select_set(True)
    bpy.ops.object.mode_set(mode="POSE")
    bpy.ops.pose.select_all(action="DESELECT")
    rig.data.bones.active = rig.data.bones["pelvis"]
    rig.data.bones.active.select = True
    for area in bpy.context.screen.areas:
        if area.type == "VIEW_3D":
            space = area.spaces.active
            space.overlay.show_relationship_lines = False
            space.shading.color_type = "TEXTURE"
            view = space.region_3d
            view.view_perspective = "ORTHO"
            view.view_rotation = Vector((-1, -.18, -.07)).to_track_quat("-Z", "Y")
            view.view_location = (0, -.45, .90)
            view.view_distance = 3.2


def check(rig, poses):
    sc = bpy.context.scene
    assert sc.render.fps == 120 and len(bpy.data.actions) == 1
    assert rig.mode == "POSE" and all(b.custom_shape for b in rig.pose.bones)
    assert all(im.packed_file for im in bpy.data.images if im.source == "FILE" and im.type == "IMAGE")
    action = rig.animation_data.action
    paths = {f.data_path for f in action.fcurves}
    assert all(b.path_from_id("rotation_quaternion") in paths for b in rig.pose.bones)
    error = 0
    for i, pose in enumerate(poses):
        sc.frame_set(i)
        for b in rig.pose.bones:
            error = max(error, (rig.matrix_world @ b.head - pose[b.name].translation).length)
    print("FK CHECK", sc.name, len(poses), error, flush=True)
    assert error < .0002, error
    sc.frame_set(0)


def build(index, label):
    cycle = json.loads((samples / f"cycle{index}.json").read_text(encoding="utf-8"))
    kind = cycle["kind"]
    path = output / kind / f"Зомби — {kind} — {label}.blend"
    if path.exists():
        raise FileExistsError(path)
    bpy.ops.wm.read_factory_settings(use_empty=True)
    sc = bpy.context.scene
    sc.name = kind + " — " + label
    sc.render.fps = 120
    sc.frame_start = 0
    sc.frame_end = len(cycle["frames"]) - 1
    bpy.ops.import_scene.gltf(filepath=str(source), import_pack_images=True)
    rig = next(o for o in sc.objects if o.type == "ARMATURE")
    rig.animation_data_clear()
    for action in list(bpy.data.actions):
        bpy.data.actions.remove(action)
    bpy.context.view_layer.update()
    rest = transforms(None, 0)
    inv = rig.matrix_world.inverted()
    correction = {b.name: rest[b.name].inverted() @ rig.matrix_world @ b.matrix_local for b in rig.data.bones}
    poses = []
    previous = {}
    for i, frame in enumerate(cycle["frames"]):
        pose = transforms(frame, cycle["length"]*i/sc.frame_end)
        poses.append(pose)
        for b in rig.pose.bones:
            local = inv @ pose[b.name] @ correction[b.name]
            bind = b.bone.matrix_local
            if b.parent:
                key = b.parent.name
                local = (inv @ pose[key] @ correction[key]).inverted() @ local
                bind = b.parent.bone.matrix_local.inverted() @ bind
            delta = bind.inverted() @ local
            q = delta.to_quaternion()
            if b.name in previous and previous[b.name].dot(q) < 0:
                q.negate()
            previous[b.name] = q
            b.rotation_mode = "QUATERNION"
            b.rotation_quaternion = q
            b.scale = (1, 1, 1)
            b.location = (0, 0, 0)
            b.keyframe_insert("rotation_quaternion", frame=i, group=b.name)
            if b.name in ("root", "pelvis"):
                b.location = delta.translation
                b.keyframe_insert("location", frame=i, group=b.name)
    action = rig.animation_data.action
    action.name = sc.name
    for f in action.fcurves:
        for pt in f.keyframe_points:
            pt.interpolation = "LINEAR"
    controls(rig)
    check(rig, poses)
    path.parent.mkdir(parents=True, exist_ok=True)
    bpy.ops.wm.save_as_mainfile(filepath=str(path), compress=True)
    bpy.ops.wm.open_mainfile(filepath=str(path))
    check(next(o for o in bpy.context.scene.objects if o.type == "ARMATURE"), poses)


for num, name in enumerate(names, 1):
    build(num, name)

