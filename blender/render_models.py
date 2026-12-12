"""Render preview photos of every generated GLB model.

Run headless:
    blender -b --factory-startup --background --python blender/render_models.py

Imports each GLB from assets/models/generated/, frames it by its bounding
box, lights it with a studio sun + dim world, and renders a PNG into
previews/<model-name>.png. Prints RENDERED_ALL at the end so CI can fail
loudly if the script dies halfway.
"""
import math
import os

import bpy
from mathutils import Vector

# модель -> направление камеры относительно центра (куда смотрим = -Y спереди в Blender)
VIEW_DIRS = {
    "conductor_v2.glb": (0.85, -1.45, 0.45),
    "conductor_monster.glb": (0.8, -1.5, 0.4),
    "ticket_machine.glb": (0.9, -1.3, 0.5),
    "suitcase.glb": (0.9, -1.25, 0.85),
    "bench_detailed.glb": (1.0, -1.35, 0.55),
    "poster_eye.glb": (0.12, -1.0, 0.10),
    "poster_train.glb": (0.12, -1.0, 0.10),
    "poster_warning.glb": (0.12, -1.0, 0.10),
    "train_car_textured.glb": (1.55, -0.75, 0.32),
    "broken_train.glb": (1.3, -1.1, 0.4),
    "wall_clock.glb": (0.12, -1.0, 0.08),
    "platform_lantern.glb": (0.95, -1.25, 0.5),
}
DEFAULT_DIR = (0.9, -1.4, 0.5)


def clear():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def setup_world():
    world = bpy.data.worlds.new("PreviewWorld")
    bpy.context.scene.world = world
    world.use_nodes = True
    bg = world.node_tree.nodes["Background"]
    bg.inputs[0].default_value = (0.015, 0.017, 0.028, 1.0)
    bg.inputs[1].default_value = 0.85


def setup_lights():
    sun_data = bpy.data.lights.new("KeySun", type="SUN")
    sun_data.energy = 4.5
    sun_data.angle = math.radians(18.0)
    sun = bpy.data.objects.new("KeySun", sun_data)
    bpy.context.collection.objects.link(sun)
    sun.rotation_euler = (math.radians(52), math.radians(8), math.radians(35))

    fill_data = bpy.data.lights.new("FillSun", type="SUN")
    fill_data.energy = 1.1
    fill_data.color = (0.65, 0.75, 1.0)
    fill = bpy.data.objects.new("FillSun", fill_data)
    bpy.context.collection.objects.link(fill)
    fill.rotation_euler = (math.radians(65), math.radians(-12), math.radians(-135))


def bbox_center_size():
    points = []
    for obj in bpy.context.scene.objects:
        if obj.type == "MESH":
            for corner in obj.bound_box:
                points.append(obj.matrix_world @ Vector(corner))
    if not points:
        return Vector((0, 0, 1)), 1.0
    mins = Vector((min(p.x for p in points), min(p.y for p in points), min(p.z for p in points)))
    maxs = Vector((max(p.x for p in points), max(p.y for p in points), max(p.z for p in points)))
    center = (mins + maxs) * 0.5
    radius = max((maxs - mins).length * 0.5, 0.05)
    return center, radius


def render_one(glb_path, out_path, view_dir):
    clear()
    bpy.ops.import_scene.gltf(filepath=glb_path)
    setup_world()
    setup_lights()

    center, radius = bbox_center_size()
    direction = Vector(view_dir).normalized()
    dist = radius * 4.1 + 0.4
    cam_loc = center + direction * dist

    cam_data = bpy.data.cameras.new("PreviewCamera")
    cam_data.lens = 52
    cam = bpy.data.objects.new("PreviewCamera", cam_data)
    bpy.context.collection.objects.link(cam)
    cam.location = cam_loc
    look = (center - cam_loc)
    cam.rotation_euler = look.to_track_quat("-Z", "Y").to_euler()
    bpy.context.scene.camera = cam

    scene = bpy.context.scene
    # EEVEE next if available, otherwise Cycles
    scene.render.engine = "CYCLES"
    for eng in ("BLENDER_EEVEE_NEXT", "BLENDER_EEVEE"):
        try:
            scene.render.engine = eng
            if scene.render.engine == eng:
                break
        except Exception:
            pass
    if scene.render.engine == "CYCLES":
        scene.cycles.samples = 48
        scene.cycles.use_denoising = True
        scene.cycles.device = "CPU"
    else:
        try:
            scene.eevee.taa_render_samples = 64
        except Exception:
            pass
    scene.render.resolution_x = 920
    scene.render.resolution_y = 660
    scene.render.resolution_percentage = 100
    scene.render.image_settings.file_format = "PNG"
    scene.render.filepath = out_path
    bpy.ops.render.render(write_still=True)
    size = os.path.getsize(out_path) if os.path.exists(out_path) else 0
    print(f"RENDERED {out_path} ({size} bytes) center={tuple(center)} radius={radius:.2f}")


def main():
    project_root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
    models_dir = os.path.join(project_root, "assets", "models", "generated")
    out_dir = os.path.join(project_root, "previews")
    os.makedirs(out_dir, exist_ok=True)
    files = sorted(f for f in os.listdir(models_dir) if f.endswith(".glb"))
    print("MODELS:", files)
    for fname in files:
        stem = os.path.splitext(fname)[0]
        try:
            render_one(
                os.path.join(models_dir, fname),
                os.path.join(out_dir, stem + ".png"),
                VIEW_DIRS.get(fname, DEFAULT_DIR),
            )
        except Exception as exc:  # keep going so one bad model doesn't hide the rest
            print(f"FAILED {fname}: {exc!r}")
    print("RENDERED_ALL")


if __name__ == "__main__":
    main()
