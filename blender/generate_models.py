"""Blender procedural GLB generator for "Последний Поезд".

Run headless on GitHub Actions (see .github/workflows/build-models-artifacts.yml):

    blender -b --factory-startup --background --python blender/generate_models.py

Creates, in assets/models/generated/:
  - conductor_monster.glb   tall hunched figure with long arms, glowing eyes
  - platform_lantern.glb    ornate standing lantern prop
  - broken_train.glb        locomotive silhouette prop

Materials follow the PBR switch rule: metallic is 0.0 or 1.0 only.
"""
import math
import os

import bpy
from mathutils import Vector


def clear_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def make_material(name, base_color, metallic=0.0, roughness=0.85,
                  emission=None, emission_strength=0.0):
    mat = bpy.data.materials.new(name=name)
    mat.use_nodes = True
    bsdf = mat.node_tree.nodes["Principled BSDF"]
    bsdf.inputs["Base Color"].default_value = (*base_color, 1.0)
    bsdf.inputs["Metallic"].default_value = metallic
    bsdf.inputs["Roughness"].default_value = roughness
    if emission is not None:
        for inp_name in ("Emission Color", "Emission"):
            if inp_name in bsdf.inputs:
                try:
                    bsdf.inputs[inp_name].default_value = (*emission, 1.0)
                except Exception:
                    pass
                break
        if "Emission Strength" in bsdf.inputs:
            bsdf.inputs["Emission Strength"].default_value = emission_strength
    return mat


def assign(obj, mat):
    if obj.data is not None and hasattr(obj.data, "materials"):
        if obj.data.materials:
            obj.data.materials[0] = mat
        else:
            obj.data.materials.append(mat)


def parent_to(child, parent):
    child.parent = parent
    child.matrix_parent_inverse = parent.matrix_world.inverted()


def add_box(name, size, location, mat, parent=None, rot=(0.0, 0.0, 0.0)):
    bpy.ops.mesh.primitive_cube_add(location=location, rotation=rot)
    obj = bpy.context.active_object
    obj.name = name
    obj.dimensions = size
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    assign(obj, mat)
    if parent is not None:
        parent_to(obj, parent)
    return obj


def add_cylinder(name, radius, depth, location, mat, parent=None,
                 rot=(0.0, 0.0, 0.0), vertices=20):
    bpy.ops.mesh.primitive_cylinder_add(
        radius=radius, depth=depth, vertices=vertices,
        location=location, rotation=rot,
    )
    obj = bpy.context.active_object
    obj.name = name
    assign(obj, mat)
    bpy.ops.object.shade_smooth()
    if parent is not None:
        parent_to(obj, parent)
    return obj


def add_sphere(name, radius, location, mat, parent=None,
               scale=(1.0, 1.0, 1.0)):
    bpy.ops.mesh.primitive_uv_sphere_add(
        radius=radius, segments=24, ring_count=16, location=location,
    )
    obj = bpy.context.active_object
    obj.name = name
    obj.scale = scale
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    assign(obj, mat)
    bpy.ops.object.shade_smooth()
    if parent is not None:
        parent_to(obj, parent)
    return obj


def add_bevel(obj, width=0.02, segments=2):
    mod = obj.modifiers.new(name="Bevel", type="BEVEL")
    mod.width = width
    mod.segments = segments
    mod.limit_method = "ANGLE"
    mod.angle_limit = math.radians(30.0)


def export_glb(path):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.export_scene.gltf(
        filepath=path,
        export_format="GLB",
        export_apply=True,
    )
    print(f"EXPORTED {path} ({os.path.getsize(path)} bytes)")


# ---------------------------------------------------------------- conductor

def build_conductor(out_dir):
    clear_scene()
    root = bpy.data.objects.new("ConductorRoot", None)
    bpy.context.collection.objects.link(root)

    cloth = make_material("MAT-cloth_black", (0.035, 0.035, 0.045), roughness=0.92)
    cloth_dark = make_material("MAT-cloth_dark", (0.06, 0.055, 0.06), roughness=0.95)
    skin = make_material("MAT-skin_pale", (0.62, 0.55, 0.48), roughness=0.55)
    bone = make_material("MAT-bone", (0.78, 0.72, 0.60), roughness=0.6)
    brass = make_material("MAT-brass_worn", (0.72, 0.52, 0.22), metallic=1.0, roughness=0.35)
    eye = make_material("MAT-eye_glow", (1.0, 0.08, 0.05), roughness=0.25,
                        emission=(1.0, 0.10, 0.06), emission_strength=4.0)
    mouth_mat = make_material("MAT-mouth_black", (0.01, 0.01, 0.01), roughness=0.9)

    torso = add_cylinder("GEO-torso", 0.30, 1.15, (0, 0, 1.55), cloth, root, vertices=18)
    torso.scale = (1.15, 0.62, 1.0)
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)

    hips = add_sphere("GEO-hips", 0.34, (0, 0, 0.98), cloth_dark, root, scale=(1.05, 0.72, 0.72))

    # Coat skirt, slightly flared cones per leg gap
    add_cylinder("GEO-coat_left", 0.16, 0.55, (-0.17, 0, 0.78), cloth_dark, root)
    add_cylinder("GEO-coat_right", 0.16, 0.55, (0.17, 0, 0.78), cloth_dark, root)

    # Long arms hanging past the knees. Joints overlap deeply to hide seams.
    for side, sx in (("left", -1), ("right", 1)):
        shoulder = add_sphere(f"GEO-shoulder_{side}", 0.20, (sx * 0.42, 0, 2.0), cloth, root,
                              scale=(1.0, 0.85, 1.15))
        upper = add_cylinder(f"GEO-arm_upper_{side}", 0.105, 0.85,
                             (sx * 0.52, 0.02, 1.55), cloth, root,
                             rot=(math.radians(6), 0, math.radians(sx * 8)))
        elbow = add_sphere(f"GEO-elbow_{side}", 0.11, (sx * 0.60, 0.03, 1.14), cloth_dark, root)
        forearm = add_cylinder(f"GEO-arm_lower_{side}", 0.085, 0.95,
                               (sx * 0.64, 0.05, 0.68), cloth, root,
                               rot=(math.radians(4), 0, math.radians(sx * 4)))
        hand = add_sphere(f"GEO-hand_{side}", 0.13, (sx * 0.66, 0.06, 0.18), skin, root,
                          scale=(0.9, 0.75, 1.35))
        # claw fingers
        for fi, fx in enumerate((-0.07, -0.025, 0.025, 0.07)):
            add_cylinder(f"GEO-finger_{side}_{fi}", 0.018, 0.20,
                         (sx * 0.66 + fx * 0.8, 0.06, 0.02), skin, root,
                         rot=(math.radians(18), 0, 0), vertices=8)

    # Legs and boots
    for side, sx in (("left", -1), ("right", 1)):
        add_cylinder(f"GEO-leg_{side}", 0.13, 0.85, (sx * 0.18, 0, 0.52), cloth_dark, root)
        add_box(f"GEO-boot_{side}", (0.20, 0.34, 0.12), (sx * 0.18, 0.06, 0.06), mouth_mat, root)

    # Hunched neck and head tilted down
    neck = add_cylinder("GEO-neck", 0.13, 0.30, (0, 0.02, 2.20), skin, root,
                        rot=(math.radians(22), 0, 0))
    head = add_sphere("GEO-head", 0.27, (0, -0.03, 2.48), skin, root,
                      scale=(0.88, 0.95, 1.08))
    # jaw
    add_sphere("GEO-jaw", 0.17, (0, -0.09, 2.30), skin, root, scale=(0.85, 0.9, 0.7))
    # open black mouth
    add_sphere("GEO-mouth", 0.10, (0, -0.235, 2.38), mouth_mat, root, scale=(0.9, 0.45, 1.1))
    # teeth row
    for ti in range(-2, 3):
        add_box(f"GEO-tooth_{ti}", (0.035, 0.03, 0.09), (ti * 0.055, -0.25, 2.33), bone, root)

    # Eyes (glow), brows
    add_sphere("GEO-eye_left", 0.045, (-0.115, -0.225, 2.55), eye, root)
    add_sphere("GEO-eye_right", 0.045, (0.115, -0.225, 2.55), eye, root)
    add_box("GEO-brow_left", (0.13, 0.04, 0.05), (-0.12, -0.24, 2.63), cloth_dark, root,
            rot=(0, 0, math.radians(18)))
    add_box("GEO-brow_right", (0.13, 0.04, 0.05), (0.12, -0.24, 2.63), cloth_dark, root,
            rot=(0, 0, math.radians(-18)))

    # Conductor cap with a brass band
    add_cylinder("GEO-cap_top", 0.24, 0.13, (0, -0.02, 2.72), cloth_dark, root, vertices=20)
    add_cylinder("GEO-cap_band", 0.255, 0.07, (0, -0.02, 2.65), brass, root, vertices=20)
    add_box("GEO-cap_brim", (0.34, 0.20, 0.03), (0, -0.26, 2.64), mouth_mat, root,
            rot=(math.radians(12), 0, 0))

    # Long coat tails at the back (+Y is back here)
    for ti, tx in enumerate((-0.16, 0.0, 0.16)):
        add_box(f"GEO-coattail_{ti}", (0.18, 0.05, 0.95), (tx, 0.20, 0.72), cloth, root,
                rot=(math.radians(-8), 0, 0))

    # Brass buttons down the chest (facing -Y)
    for bi in range(4):
        add_sphere(f"GEO-button_{bi}", 0.035, (0.0, -0.205, 1.95 - bi * 0.28), brass, root)

    export_glb(os.path.join(out_dir, "conductor_monster.glb"))


# ------------------------------------------------------------------- lantern

def build_lantern(out_dir):
    clear_scene()
    root = bpy.data.objects.new("LanternRoot", None)
    bpy.context.collection.objects.link(root)

    iron = make_material("MAT-iron_black", (0.08, 0.08, 0.09), metallic=1.0, roughness=0.5)
    brass = make_material("MAT-brass_worn", (0.72, 0.52, 0.22), metallic=1.0, roughness=0.32)
    glass = make_material("MAT-glass_warm", (1.0, 0.85, 0.55), roughness=0.25,
                          emission=(1.0, 0.75, 0.38), emission_strength=2.2)
    wax = make_material("MAT-wax", (0.85, 0.78, 0.62), roughness=0.6)

    add_cylinder("GEO-base", 0.22, 0.16, (0, 0, 0.08), iron, root, vertices=18)
    add_cylinder("GEO-stem", 0.045, 0.30, (0, 0, 0.30), iron, root)
    add_cylinder("GEO-tank", 0.16, 0.18, (0, 0, 0.52), brass, root, vertices=18)
    # glass globe (slightly bulged sphere)
    add_sphere("GEO-globe", 0.20, (0, 0, 0.78), glass, root, scale=(1.0, 1.0, 1.18))
    # candle core inside the globe
    add_cylinder("GEO-candle", 0.035, 0.20, (0, 0, 0.72), wax, root)
    add_sphere("GEO-flame", 0.035, (0, 0, 0.86), glass, root, scale=(0.7, 0.7, 1.5))
    # cage bars
    for bi in range(4):
        ang = math.radians(bi * 90 + 45)
        bx = math.cos(ang) * 0.215
        by = math.sin(ang) * 0.215
        add_cylinder(f"GEO-bar_{bi}", 0.014, 0.52, (bx, by, 0.78), iron, root, vertices=8)
    # cap + handle
    add_cylinder("GEO-cap", 0.10, 0.16, (0, 0, 1.06), iron, root)
    add_cylinder("GEO-chimney", 0.055, 0.12, (0, 0, 1.18), brass, root)
    bpy.ops.mesh.primitive_torus_add(
        major_radius=0.13, minor_radius=0.02, major_segments=20, minor_segments=8,
        location=(0, 0, 1.30), rotation=(0, 0, 0),
    )
    handle = bpy.context.active_object
    handle.name = "GEO-handle"
    assign(handle, iron)
    parent_to(handle, root)

    export_glb(os.path.join(out_dir, "platform_lantern.glb"))


# --------------------------------------------------------------------- train

def build_train(out_dir):
    clear_scene()
    root = bpy.data.objects.new("TrainRoot", None)
    bpy.context.collection.objects.link(root)

    body_mat = make_material("MAT-train_green", (0.08, 0.14, 0.11), metallic=0.6, roughness=0.5)
    roof_mat = make_material("MAT-train_roof", (0.06, 0.06, 0.07), metallic=0.5, roughness=0.6)
    black = make_material("MAT-iron_black", (0.07, 0.07, 0.08), metallic=1.0, roughness=0.55)
    brass = make_material("MAT-brass_worn", (0.72, 0.52, 0.22), metallic=1.0, roughness=0.3)
    win_mat = make_material("MAT-window_warm", (1.0, 0.80, 0.45), roughness=0.4,
                            emission=(1.0, 0.72, 0.35), emission_strength=1.4)
    wood = make_material("MAT-wood_dark", (0.22, 0.15, 0.09), roughness=0.85)

    hull = add_box("GEO-hull", (2.9, 12.0, 2.5), (0, 0, 2.0), body_mat, root)
    add_bevel(hull, 0.06, 2)
    roof = add_box("GEO-roof", (2.7, 11.4, 0.4), (0, 0, 3.4), roof_mat, root)
    add_bevel(roof, 0.08, 2)
    add_box("GEO-skirt", (2.6, 11.0, 0.6), (0, 0, 0.55), black, root)
    add_box("GEO-trim", (3.0, 12.1, 0.18), (0, 0, 3.18), brass, root)

    # Cab at the back (+Y end), chimney at the front (-Y end)
    add_box("GEO-cab", (2.7, 2.2, 2.9), (0, 5.4, 2.2), body_mat, root)
    add_box("GEO-cab_roof", (2.9, 2.5, 0.3), (0, 5.4, 3.75), roof_mat, root)
    add_cylinder("GEO-chimney", 0.20, 0.85, (0, -5.2, 3.9), black, root)
    add_sphere("GEO-dome", 0.42, (0, -3.4, 3.75), brass, root, scale=(1, 1, 0.75))
    add_sphere("GEO-headlamp", 0.26, (0, -6.05, 2.3), win_mat, root)

    # Wheels with spokes, both sides
    for side, sx in (("left", -1.35), ("right", 1.35)):
        for wi, wz in enumerate((-4.4, -2.2, 2.2, 4.4)):
            wheel = add_cylinder(f"GEO-wheel_{side}_{wi}", 0.55, 0.18, (sx, wz, 0.55),
                                 black, root, rot=(0, math.radians(90), 0), vertices=24)
            add_cylinder(f"GEO-hub_{side}_{wi}", 0.16, 0.24, (sx, wz, 0.55),
                         brass, root, rot=(0, math.radians(90), 0), vertices=14)
            for si in range(3):
                add_box(f"GEO-spoke_{side}_{wi}_{si}", (0.06, 0.95, 0.08),
                        (sx, wz, 0.55), black, root,
                        rot=(math.radians(si * 60), 0, 0))

    # Warm windows along both sides
    for side, sx in (("left", -1.48), ("right", 1.48)):
        for wi, wz in enumerate((-4.6, -2.8, -1.0, 0.8, 2.6)):
            win = add_box(f"GEO-window_{side}_{wi}", (0.06, 1.05, 0.85), (sx, wz, 2.45), win_mat, root)

    # Coupler beams + buffers at both ends
    for end, ey in (("front", -6.05), ("back", 6.05)):
        add_box(f"GEO-bufferbeam_{end}", (2.9, 0.25, 0.5), (0, ey, 0.9), wood, root)
        for bx in (-1.05, 1.05):
            add_cylinder(f"GEO-buffer_{end}_{bx}", 0.14, 0.30, (bx, ey + (0.15 if ey > 0 else -0.15), 0.9),
                         black, root, rot=(math.radians(90), 0, 0), vertices=14)

    export_glb(os.path.join(out_dir, "broken_train.glb"))


def main():
    project_root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
    out_dir = os.path.join(project_root, "assets", "models", "generated")
    build_conductor(out_dir)
    build_lantern(out_dir)
    build_train(out_dir)
    print("ALL_MODELS_DONE")


if __name__ == "__main__":
    main()
