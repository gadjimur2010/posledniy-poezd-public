"""Blender procedural TEXTURED GLB generator v2 for "Последний Поезд".

Run headless: blender -b --factory-startup --background --python blender/generate_models_v2.py

Generates into assets/models/generated/:
  conductor_v2.glb        detailed Conductor with cloth texture, spine bumps,
                          tattered coat and a glowing hand lantern
  ticket_machine.glb      ticket machine with phosphor screen textures
  suitcase.glb            leather suitcase with straps and stickers
  bench_detailed.glb      slatted wooden bench with cast-iron sides
  poster_eye.glb          horror poster with a generated eye texture
  poster_train.glb        poster with a night-train silhouette texture
  poster_warning.glb      danger poster with hazard stripes texture
  train_car_textured.glb  passenger car with a drawn side texture
                          (warm windows, rivets, grime, brass stripe)
  wall_clock.glb          station clock with a drawn face texture

All textures are drawn pixel-by-pixel with numpy (noise, stains, windows,
posters, a tiny 5x7 bitmap font) and embedded into the GLBs, so they are
fully self-contained. PBR rule kept: metallic is only 0.0 or 1.0.
"""
import math
import os

import bpy
import numpy as np


# ------------------------------------------------------------------- textures

FONT = {
    "A": ["01110", "10001", "10001", "11111", "10001", "10001", "10001"],
    "C": ["01110", "10001", "10000", "10000", "10000", "10001", "01110"],
    "D": ["11110", "10001", "10001", "10001", "10001", "10001", "11110"],
    "E": ["11111", "10000", "10000", "11110", "10000", "10000", "11111"],
    "G": ["01110", "10001", "10000", "10111", "10001", "10001", "01111"],
    "I": ["01110", "00100", "00100", "00100", "00100", "00100", "01110"],
    "K": ["10001", "10010", "10100", "11000", "10100", "10010", "10001"],
    "L": ["10000", "10000", "10000", "10000", "10000", "10000", "11111"],
    "M": ["10001", "11011", "10101", "10101", "10001", "10001", "10001"],
    "N": ["10001", "11001", "10101", "10011", "10001", "10001", "10001"],
    "O": ["01110", "10001", "10001", "10001", "10001", "10001", "01110"],
    "P": ["11110", "10001", "10001", "11110", "10000", "10000", "10000"],
    "R": ["11110", "10001", "10001", "11110", "10100", "10010", "10001"],
    "S": ["01111", "10000", "10000", "01110", "00001", "00001", "11110"],
    "T": ["11111", "00100", "00100", "00100", "00100", "00100", "00100"],
    "U": ["10001", "10001", "10001", "10001", "10001", "10001", "01110"],
    "X": ["10001", "01010", "00100", "00100", "00100", "01010", "10001"],
    "0": ["01110", "10001", "10011", "10101", "11001", "10001", "01110"],
    "1": ["00100", "01100", "00100", "00100", "00100", "00100", "01110"],
    "2": ["01110", "10001", "00001", "00010", "00100", "01000", "11111"],
    "3": ["11111", "00010", "00100", "00010", "00001", "10001", "01110"],
    "7": ["11111", "00001", "00010", "00100", "01000", "01000", "01000"],
    ":": ["00000", "00100", "00100", "00000", "00100", "00100", "00000"],
    "-": ["00000", "00000", "00000", "01110", "00000", "00000", "00000"],
    " ": ["00000"] * 7,
}


def _blur(a, iterations=6):
    for _ in range(iterations):
        a = (a + np.roll(a, 1, 0) + np.roll(a, -1, 0) + np.roll(a, 1, 1) + np.roll(a, -1, 1)) / 5.0
    return a


def canvas(w, h, color=(0.5, 0.5, 0.5)):
    arr = np.zeros((h, w, 4), dtype=np.float32)
    arr[..., 0], arr[..., 1], arr[..., 2] = color
    arr[..., 3] = 1.0
    return arr


def noise_layer(rng, w, h, blur=10, lo=0.0, hi=1.0):
    a = rng.random((h, w), dtype=np.float32)
    a = _blur(a, blur)
    a = (a - a.min()) / max(a.max() - a.min(), 1e-6)
    return lo + a * (hi - lo)


def add_noise(arr, rng, amount=0.18, blur=8):
    n = noise_layer(rng, arr.shape[1], arr.shape[0], blur, -amount, amount)
    arr[..., 0] += n
    arr[..., 1] += n
    arr[..., 2] += n
    return arr


def rect(arr, x0, y0, x1, y1, color):
    h, w = arr.shape[0], arr.shape[1]
    x0, x1 = max(0, int(x0)), min(w, int(x1))
    y0, y1 = max(0, int(y0)), min(h, int(y1))
    if x1 > x0 and y1 > y0:
        arr[y0:y1, x0:x1, 0:3] = color


def ellipse(arr, cx, cy, rx, ry, color):
    h, w = arr.shape[0], arr.shape[1]
    yy, xx = np.mgrid[0:h, 0:w]
    mask = ((xx - cx) / rx) ** 2 + ((yy - cy) / ry) ** 2 <= 1.0
    arr[mask, 0:3] = color


def ring(arr, cx, cy, r0, r1, color):
    h, w = arr.shape[0], arr.shape[1]
    yy, xx = np.mgrid[0:h, 0:w]
    d = np.sqrt((xx - cx) ** 2 + (yy - cy) ** 2)
    mask = (d >= r0) & (d <= r1)
    arr[mask, 0:3] = color


def line(arr, x0, y0, x1, y1, color, thick=2):
    steps = int(max(abs(x1 - x0), abs(y1 - y0))) + 1
    for i in range(steps + 1):
        t = i / max(steps, 1)
        x = x0 + (x1 - x0) * t
        y = y0 + (y1 - y0) * t
        rect(arr, x - thick / 2, y - thick / 2, x + thick / 2, y + thick / 2, color)


def text(arr, x, y, s, scale=4, color=(0.9, 0.85, 0.7)):
    cx = x
    for ch in s.upper():
        glyph = FONT.get(ch, FONT[" "])
        for gy, row in enumerate(glyph):
            for gx, bit in enumerate(row):
                if bit == "1":
                    rect(arr, cx + gx * scale, y + gy * scale,
                         cx + (gx + 1) * scale, y + (gy + 1) * scale, color)
        cx += 6 * scale
    return cx - x


def text_width(s, scale=4):
    return len(s) * 6 * scale - scale


def to_image(name, arr):
    arr = np.flipud(arr).copy()
    np.clip(arr, 0.0, 1.0, out=arr)
    arr[..., 3] = 1.0
    h, w = arr.shape[0], arr.shape[1]
    img = bpy.data.images.new(name=name, width=w, height=h, alpha=False)
    img.pixels.foreach_set(arr.reshape(-1).tolist())
    img.pack()
    return img


def tex_paper(rng, w, h, base=(0.72, 0.64, 0.47)):
    arr = canvas(w, h, base)
    add_noise(arr, rng, 0.16, 6)
    # stains
    for _ in range(26):
        ellipse(arr, rng.integers(0, w), rng.integers(0, h),
                rng.integers(8, 60), rng.integers(6, 40),
                tuple(np.array(base) * rng.uniform(0.72, 0.92)))
    return arr


def make_poster_eye_img():
    rng = np.random.default_rng(11)
    w, h = 512, 768
    arr = tex_paper(rng, w, h, (0.68, 0.60, 0.44))
    # dark vignette
    yy, xx = np.mgrid[0:h, 0:w]
    d = np.sqrt(((xx - w / 2) / (w * 0.72)) ** 2 + ((yy - h / 2) / (h * 0.72)) ** 2)
    shade = np.clip(1.15 - d * 0.55, 0.45, 1.0)
    arr[..., 0:3] *= shade[..., None]
    # huge eye
    ellipse(arr, w / 2, 350, 190, 105, (0.88, 0.84, 0.76))
    ellipse(arr, w / 2, 350, 78, 78, (0.62, 0.08, 0.06))
    ellipse(arr, w / 2, 350, 34, 34, (0.02, 0.02, 0.02))
    ellipse(arr, w / 2 - 14, 336, 12, 12, (0.95, 0.93, 0.88))
    line(arr, w / 2 - 190, 320, w / 2 - 230, 280, (0.12, 0.10, 0.08), 7)
    line(arr, w / 2 + 190, 320, w / 2 + 230, 280, (0.12, 0.10, 0.08), 7)
    # blood drip from the eye
    for dx in (-46, 8, 58):
        rect(arr, w / 2 + dx, 420, w / 2 + dx + 9, 420 + int(rng.integers(30, 120)), (0.45, 0.05, 0.05))
    text(arr, (w - text_width("LAST TRAIN", 6)) / 2, 92, "LAST TRAIN", 6, (0.16, 0.12, 0.10))
    text(arr, (w - text_width("NO EXIT", 5)) / 2, 640, "NO EXIT", 5, (0.55, 0.08, 0.07))
    text(arr, (w - text_width("357", 4)) / 2, 585, "357", 4, (0.2, 0.16, 0.12))
    rect(arr, 14, 14, w - 14, 20, (0.16, 0.12, 0.10))
    rect(arr, 14, h - 20, w - 14, h - 14, (0.16, 0.12, 0.10))
    rect(arr, 14, 14, 20, h - 14, (0.16, 0.12, 0.10))
    rect(arr, w - 20, 14, w - 14, h - 14, (0.16, 0.12, 0.10))
    return to_image("poster_eye", arr)


def make_poster_train_img():
    rng = np.random.default_rng(23)
    w, h = 512, 768
    arr = canvas(w, h, (0.05, 0.07, 0.12))
    add_noise(arr, rng, 0.05, 10)
    # moon
    ellipse(arr, 392, 120, 58, 58, (0.85, 0.84, 0.72))
    ellipse(arr, 416, 104, 52, 52, (0.05, 0.07, 0.12))
    # stars
    for _ in range(90):
        x, y = int(rng.integers(0, w)), int(rng.integers(0, 330))
        rect(arr, x, y, x + 3, y + 3, (0.8, 0.82, 0.8))
    # hills
    for x in range(w):
        y = 470 - int(60 * math.sin(x / 90.0)) - int(18 * math.sin(x / 23.0))
        rect(arr, x, y, x + 1, h, (0.03, 0.04, 0.05))
    # train silhouette
    rect(arr, 60, 430, 470, 520, (0.02, 0.02, 0.03))
    rect(arr, 60, 400, 150, 435, (0.02, 0.02, 0.03))
    rect(arr, 84, 368, 116, 404, (0.02, 0.02, 0.03))  # chimney
    for i in range(6):  # smoke puffs
        ellipse(arr, 110 + i * 26, 340 - i * 14, 16 + i * 3, 12 + i * 2, (0.35, 0.37, 0.42))
    for i, wx in enumerate(range(170, 450, 62)):  # lit windows
        rect(arr, wx, 452, wx + 34, 492, (0.95, 0.72, 0.32))
        if i % 2 == 0:  # passenger silhouette
            ellipse(arr, wx + 17, 470, 8, 10, (0.05, 0.04, 0.03))
            rect(arr, wx + 10, 478, wx + 24, 492, (0.05, 0.04, 0.03))
    for wx in range(80, 470, 46):  # wheels
        ellipse(arr, wx, 528, 15, 15, (0.02, 0.02, 0.03))
    rect(arr, 0, 540, w, 546, (0.4, 0.38, 0.34))  # rails shine
    text(arr, (w - text_width("MIND THE GAP", 5)) / 2, 610, "MIND THE GAP", 5, (0.82, 0.78, 0.66))
    text(arr, (w - text_width("LAST TRAIN 357", 3)) / 2, 700, "LAST TRAIN 357", 3, (0.55, 0.57, 0.62))
    return to_image("poster_train", arr)


def make_poster_warning_img():
    rng = np.random.default_rng(37)
    w, h = 512, 768
    arr = tex_paper(rng, w, h, (0.76, 0.62, 0.20))
    # hazard stripes top and bottom
    for i in range(-2, 18):
        x = i * 64
        for yy in range(0, 54):
            rect(arr, x + (yy // 3) % 64, yy, x + 32 + (yy // 3) % 64, yy + 1, (0.08, 0.08, 0.08))
        for yy in range(h - 54, h):
            rect(arr, x + ((yy - (h - 54)) // 3) % 64, yy, x + 32 + ((yy - (h - 54)) // 3) % 64, yy + 1, (0.08, 0.08, 0.08))
    # warning triangle
    cx, cy, r = w / 2, 330, 120
    for yy in range(cy - r, cy + r):
        half = int(r * (1 - (yy - (cy - r)) / (2 * r)))
        rect(arr, cx - half, yy, cx + half, yy + 1, (0.85, 0.62, 0.10))
    ring(arr, cx, cy, r - 18, r, (0.08, 0.08, 0.08))
    text(arr, cx - 8 * 0 - text_width("!", 10) / 2 + 6, cy - 38, "!", 10, (0.08, 0.08, 0.08))
    text(arr, (w - text_width("DANGER", 8)) / 2, 540, "DANGER", 8, (0.10, 0.10, 0.10))
    text(arr, (w - text_width("KEEP OUT", 6)) / 2, 630, "KEEP OUT", 6, (0.45, 0.06, 0.05))
    return to_image("poster_warning", arr)


def make_train_side_img():
    rng = np.random.default_rng(41)
    w, h = 1024, 256
    arr = canvas(w, h, (0.09, 0.17, 0.13))
    add_noise(arr, rng, 0.05, 8)
    # panel seams
    for x in range(0, w, 128):
        rect(arr, x, 0, x + 3, h, (0.04, 0.07, 0.05))
    # brass stripe + rivets
    rect(arr, 0, 30, w, 40, (0.62, 0.44, 0.18))
    for x in range(8, w, 16):
        ellipse(arr, x, 35, 3, 3, (0.75, 0.58, 0.26))
        ellipse(arr, x, 205, 3, 3, (0.05, 0.09, 0.06))
    # windows with warm light and silhouettes
    for i, wx in enumerate(range(46, w - 90, 128)):
        rect(arr, wx, 72, wx + 78, 168, (0.95, 0.74, 0.34))
        rect(arr, wx, 72, wx + 78, 80, (0.30, 0.22, 0.10))
        rect(arr, wx - 5, 66, wx + 83, 74, (0.03, 0.03, 0.03))
        rect(arr, wx - 3, 162, wx + 81, 172, (0.03, 0.03, 0.03))
        if i in (1, 4, 6):
            ellipse(arr, wx + 30, 116, 13, 15, (0.04, 0.03, 0.03))
            rect(arr, wx + 16, 128, wx + 44, 168, (0.04, 0.03, 0.03))
        if i in (2, 5):  # something taller, wrong-shaped in the window
            ellipse(arr, wx + 42, 104, 10, 22, (0.04, 0.03, 0.03))
            rect(arr, wx + 30, 122, wx + 54, 168, (0.04, 0.03, 0.03))
            ellipse(arr, wx + 38, 100, 3, 3, (0.95, 0.74, 0.34))
            ellipse(arr, wx + 47, 100, 3, 3, (0.95, 0.74, 0.34))
        add_noise(arr[72:168, wx:wx+78], rng, 0.03, 4)
    # grime at the bottom
    for y in range(h - 70, h):
        t = (y - (h - 70)) / 70.0
        arr[y:y+1, :, 0:3] *= (1.0 - t * 0.6)
    for _ in range(60):
        x = int(rng.integers(0, w))
        ln = int(rng.integers(20, 110))
        rect(arr, x, 150, x + 3, 150 + ln, (0.05, 0.06, 0.05))
    return to_image("train_side", arr)


def make_screen_img():
    rng = np.random.default_rng(53)
    w, h = 512, 384
    arr = canvas(w, h, (0.02, 0.10, 0.05))
    for y in range(0, h, 4):  # scanlines
        rect(arr, 0, y, w, y + 2, (0.01, 0.05, 0.03))
    text(arr, 36, 44, "TICKETS", 7, (0.45, 1.0, 0.55))
    rect(arr, 36, 118, 476, 126, (0.30, 0.85, 0.42))
    text(arr, 36, 150, "INSERT COIN", 5, (0.40, 0.95, 0.50))
    text(arr, 36, 224, "LAST TRAIN", 5, (0.40, 0.95, 0.50))
    text(arr, 36, 284, "0307", 6, (0.95, 0.55, 0.30))
    for _ in range(300):  # phosphor speckle
        x, y = int(rng.integers(0, w)), int(rng.integers(0, h))
        rect(arr, x, y, x + 2, y + 2, (0.2, 0.6, 0.3))
    return to_image("ticket_screen", arr)


def make_clock_img():
    rng = np.random.default_rng(67)
    w, h = 512, 512
    arr = tex_paper(rng, w, h, (0.80, 0.76, 0.66))
    cx = cy = w / 2
    ring(arr, cx, cy, 232, 252, (0.10, 0.10, 0.11))
    ring(arr, cx, cy, 196, 204, (0.25, 0.24, 0.22))
    for i in range(12):
        a = i * math.pi / 6.0
        r0, r1 = (172, 204) if i % 3 == 0 else (186, 204)
        line(arr, cx + r0 * math.cos(a), cy + r0 * math.sin(a),
             cx + r1 * math.cos(a), cy + r1 * math.sin(a), (0.08, 0.08, 0.09), 7)
    # hands stopped at 3:07 — the station's eternal time
    line(arr, cx, cy, cx + 118, cy - 6, (0.05, 0.05, 0.06), 11)   # minute ~3 min past
    a7 = math.radians(187)
    line(arr, cx, cy, cx + 150 * math.cos(a7), cy + 150 * math.sin(a7), (0.05, 0.05, 0.06), 14)
    ellipse(arr, cx, cy, 16, 16, (0.45, 0.06, 0.05))
    text(arr, cx - text_width("357", 4) / 2, cy + 120, "357", 4, (0.3, 0.16, 0.10))
    return to_image("clock_face", arr)


def generic_noise_tex(name, base, amount=0.14, blur=8, seed=7, streaks=False):
    rng = np.random.default_rng(seed)
    w = h = 512
    arr = canvas(w, h, base)
    add_noise(arr, rng, amount, blur)
    if streaks:
        for _ in range(140):
            x = int(rng.integers(0, w))
            y = int(rng.integers(0, h))
            ln = int(rng.integers(10, 90))
            c = tuple(np.clip(np.array(base) * rng.uniform(0.75, 1.25), 0, 1))
            rect(arr, x, y, x + 2, y + ln, c)
    return to_image(name, arr)


# --------------------------------------------------------------------- models

def clear_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def plain_mat(name, color, metallic=0.0, roughness=0.85, emission=None, estr=0.0):
    mat = bpy.data.materials.new(name=name)
    mat.use_nodes = True
    bsdf = mat.node_tree.nodes["Principled BSDF"]
    bsdf.inputs["Base Color"].default_value = (*color, 1.0)
    bsdf.inputs["Metallic"].default_value = metallic
    bsdf.inputs["Roughness"].default_value = roughness
    if emission is not None:
        for n in ("Emission Color", "Emission"):
            if n in bsdf.inputs:
                bsdf.inputs[n].default_value = (*emission, 1.0)
                break
        if "Emission Strength" in bsdf.inputs:
            bsdf.inputs["Emission Strength"].default_value = estr
    return mat


def tex_mat(name, img, metallic=0.0, roughness=0.8, emission_strength=0.0):
    mat = bpy.data.materials.new(name=name)
    mat.use_nodes = True
    nodes = mat.node_tree.nodes
    links = mat.node_tree.links
    bsdf = nodes["Principled BSDF"]
    tex = nodes.new("ShaderNodeTexImage")
    tex.image = img
    links.new(tex.outputs["Color"], bsdf.inputs["Base Color"])
    bsdf.inputs["Metallic"].default_value = metallic
    bsdf.inputs["Roughness"].default_value = roughness
    if emission_strength > 0.0:
        for n in ("Emission Color", "Emission"):
            if n in bsdf.inputs:
                links.new(tex.outputs["Color"], bsdf.inputs[n])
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


def root_obj(name):
    r = bpy.data.objects.new(name, None)
    bpy.context.collection.objects.link(r)
    return r


def add_box(name, size, loc, mat, parent=None, rot=(0, 0, 0)):
    bpy.ops.mesh.primitive_cube_add(location=loc, rotation=rot)
    o = bpy.context.active_object
    o.name = name
    o.dimensions = size
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    assign(o, mat)
    if parent:
        parent_to(o, parent)
    return o


def add_cyl(name, r_top, r_bot, depth, loc, mat, parent=None, rot=(0, 0, 0), verts=20):
    bpy.ops.mesh.primitive_cylinder_add(radius=r_bot, depth=depth, vertices=verts,
                                        location=loc, rotation=rot)
    o = bpy.context.active_object
    o.name = name
    if abs(r_top - r_bot) > 1e-6:
        # taper via scale on top ring is complex; use cone primitive instead
        bpy.ops.object.select_all(action="DESELECT")
        o.select_set(True)
        bpy.context.view_layer.objects.active = o
        bpy.ops.object.delete()
        bpy.ops.mesh.primitive_cone_add(radius1=r_bot, radius2=r_top, depth=depth,
                                        vertices=verts, location=loc, rotation=rot)
        o = bpy.context.active_object
        o.name = name
    assign(o, mat)
    bpy.ops.object.shade_smooth()
    if parent:
        parent_to(o, parent)
    return o


def add_sphere(name, radius, loc, mat, parent=None, scale=(1, 1, 1)):
    bpy.ops.mesh.primitive_uv_sphere_add(radius=radius, segments=24, ring_count=16, location=loc)
    o = bpy.context.active_object
    o.name = name
    o.scale = scale
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    assign(o, mat)
    bpy.ops.object.shade_smooth()
    if parent:
        parent_to(o, parent)
    return o


def add_plane_tex(name, size_xy, loc, mat, parent=None, rot=(0, 0, 0)):
    bpy.ops.mesh.primitive_plane_add(size=1.0, location=loc, rotation=rot)
    o = bpy.context.active_object
    o.name = name
    o.scale = (size_xy[0], size_xy[1], 1.0)
    assign(o, mat)
    if parent:
        parent_to(o, parent)
    return o


def add_torus(name, major, minor, loc, mat, parent=None, rot=(0, 0, 0), scale=(1, 1, 1)):
    bpy.ops.mesh.primitive_torus_add(major_radius=major, minor_radius=minor,
                                     major_segments=24, minor_segments=10,
                                     location=loc, rotation=rot)
    o = bpy.context.active_object
    o.name = name
    o.scale = scale
    assign(o, mat)
    bpy.ops.object.shade_smooth()
    if parent:
        parent_to(o, parent)
    return o


def bevel(obj, width=0.02, segments=2):
    m = obj.modifiers.new("Bevel", "BEVEL")
    m.width = width
    m.segments = segments
    m.limit_method = "ANGLE"
    m.angle_limit = math.radians(30)


def export_glb(path):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", export_apply=True)
    print(f"EXPORTED {path} ({os.path.getsize(path)} bytes)")


# ------------------------------------------------------------------- builders

def build_conductor_v2(out):
    clear_scene()
    root = root_obj("ConductorRoot")
    cloth_img = generic_noise_tex("cloth_navy", (0.05, 0.055, 0.075), 0.05, 5, 3)
    cloth = tex_mat("MAT-cloth_textured", cloth_img, roughness=0.92)
    cloth2 = tex_mat("MAT-cloth_dark2", generic_noise_tex("cloth_dark", (0.035, 0.033, 0.04), 0.04, 5, 5), roughness=0.95)
    skin = tex_mat("MAT-skin_pale_tex", generic_noise_tex("skin_pale", (0.58, 0.50, 0.43), 0.10, 12, 9), roughness=0.55)
    bone = plain_mat("MAT-bone", (0.78, 0.72, 0.60), roughness=0.6)
    brass = plain_mat("MAT-brass", (0.72, 0.52, 0.22), metallic=1.0, roughness=0.32)
    iron = plain_mat("MAT-iron", (0.09, 0.09, 0.10), metallic=1.0, roughness=0.45)
    eye = plain_mat("MAT-eye_glow", (1.0, 0.08, 0.05), roughness=0.25, emission=(1.0, 0.1, 0.06), estr=4.0)
    mouth_m = plain_mat("MAT-mouth", (0.01, 0.01, 0.01), roughness=0.9)
    lamp_glow = plain_mat("MAT-lamp_core", (1.0, 0.8, 0.45), roughness=0.3, emission=(1.0, 0.72, 0.35), estr=2.5)

    torso = add_cyl("GEO-torso", 0.27, 0.34, 1.2, (0, 0, 1.55), cloth, root, verts=18)
    torso.scale = (1.18, 0.64, 1.0)
    add_sphere("GEO-hips", 0.35, (0, 0, 0.98), cloth2, root, scale=(1.05, 0.72, 0.72))
    # spine bumps down the back (+Y)
    for i in range(5):
        add_sphere(f"GEO-spine_{i}", 0.055, (0, 0.20, 2.05 - i * 0.24), skin, root, scale=(1.3, 0.7, 0.8))
    # tattered coat skirt: tapered cones around the waist
    for i, ang in enumerate(range(0, 360, 45)):
        a = math.radians(ang)
        x, y = math.cos(a) * 0.30, math.sin(a) * 0.20
        add_cyl(f"GEO-coattail_{i}", 0.02, 0.11, 0.62,
                (x * 1.15, y * 1.3 + 0.04, 0.74), cloth, root,
                rot=(math.radians(6 * math.sin(a)), math.radians(-6 * math.cos(a)), 0), verts=10)

    for side, sx in (("left", -1), ("right", 1)):
        add_sphere(f"GEO-shoulder_{side}", 0.20, (sx * 0.42, 0, 2.0), cloth, root, scale=(1.0, 0.85, 1.15))
        add_cyl(f"GEO-arm_upper_{side}", 0.09, 0.11, 0.88, (sx * 0.53, 0.02, 1.54), cloth, root,
                rot=(math.radians(6), 0, math.radians(sx * 8)))
        add_sphere(f"GEO-elbow_{side}", 0.11, (sx * 0.61, 0.03, 1.13), cloth2, root)
        add_cyl(f"GEO-arm_lower_{side}", 0.07, 0.09, 0.98, (sx * 0.65, 0.05, 0.66), cloth, root,
                rot=(math.radians(4), 0, math.radians(sx * 4)))
        add_sphere(f"GEO-hand_{side}", 0.13, (sx * 0.67, 0.06, 0.17), skin, root, scale=(0.9, 0.75, 1.4))
        for fi, fx in enumerate((-0.075, -0.025, 0.025, 0.075)):
            add_cyl(f"GEO-finger_{side}_{fi}", 0.004, 0.02, 0.24,
                    (sx * 0.67 + fx * 0.85, 0.055, -0.02), skin, root,
                    rot=(math.radians(16), 0, 0), verts=8)
        add_cyl(f"GEO-leg_{side}", 0.12, 0.14, 0.88, (sx * 0.18, 0, 0.50), cloth2, root)
        add_box(f"GEO-boot_{side}", (0.21, 0.36, 0.13), (sx * 0.18, 0.07, 0.065), iron, root)

    # glowing hand lantern in the right hand
    lx, ly = 0.70, -0.06
    add_cyl("GEO-lantern_handle", 0.015, 0.015, 0.16, (lx, ly, 0.10), iron, root, verts=8)
    add_cyl("GEO-lantern_cap", 0.05, 0.10, 0.07, (lx, ly, 0.005), brass, root, verts=12)
    add_sphere("GEO-lantern_core", 0.075, (lx, ly, -0.12), lamp_glow, root, scale=(1, 1, 1.25))
    for i in range(3):
        a = math.radians(i * 120)
        add_cyl(f"GEO-lantern_bar_{i}", 0.008, 0.008, 0.20,
                (lx + math.cos(a) * 0.09, ly + math.sin(a) * 0.09, -0.12), iron, root, verts=6)
    add_cyl("GEO-lantern_base", 0.10, 0.07, 0.05, (lx, ly, -0.24), brass, root, verts=12)

    # neck, head, jaw, mouth, teeth
    add_cyl("GEO-neck", 0.12, 0.14, 0.30, (0, 0.02, 2.20), skin, root, rot=(math.radians(22), 0, 0))
    add_sphere("GEO-head", 0.27, (0, -0.03, 2.48), skin, root, scale=(0.88, 0.95, 1.08))
    add_sphere("GEO-jaw", 0.17, (0, -0.09, 2.30), skin, root, scale=(0.85, 0.9, 0.7))
    add_sphere("GEO-mouth", 0.10, (0, -0.235, 2.38), mouth_m, root, scale=(0.9, 0.45, 1.15))
    for ti in range(-2, 3):
        add_box(f"GEO-tooth_{ti}", (0.035, 0.03, 0.10), (ti * 0.055, -0.255, 2.33), bone, root)
    add_sphere("GEO-eye_left", 0.045, (-0.115, -0.228, 2.55), eye, root)
    add_sphere("GEO-eye_right", 0.045, (0.115, -0.228, 2.55), eye, root)
    add_box("GEO-brow_left", (0.14, 0.04, 0.05), (-0.12, -0.24, 2.64), cloth2, root, rot=(0, 0, math.radians(18)))
    add_box("GEO-brow_right", (0.14, 0.04, 0.05), (0.12, -0.24, 2.64), cloth2, root, rot=(0, 0, math.radians(-18)))
    # cap with brass band + brim
    add_cyl("GEO-cap_top", 0.22, 0.25, 0.14, (0, -0.02, 2.73), cloth2, root, verts=20)
    add_cyl("GEO-cap_band", 0.26, 0.26, 0.07, (0, -0.02, 2.66), brass, root, verts=20)
    add_box("GEO-cap_brim", (0.36, 0.21, 0.03), (0, -0.27, 2.65), iron, root, rot=(math.radians(12), 0, 0))
    # buttons + satchel with strap
    for bi in range(4):
        add_sphere(f"GEO-button_{bi}", 0.035, (0.0, -0.215, 1.95 - bi * 0.28), brass, root)
    add_box("GEO-satchel", (0.34, 0.10, 0.28), (0.38, 0.05, 1.08), cloth2, root, rot=(0, math.radians(10), 0))
    add_torus("GEO-strap", 0.42, 0.025, (0.05, -0.05, 1.55), cloth2, root,
              rot=(math.radians(78), 0, math.radians(38)), scale=(1, 1, 0.55))

    export_glb(os.path.join(out, "conductor_v2.glb"))


def build_ticket_machine(out):
    clear_scene()
    root = root_obj("TicketMachine")
    metal = tex_mat("MAT-machine_metal", generic_noise_tex("painted_metal", (0.16, 0.20, 0.20), 0.10, 7, 13, streaks=True), metallic=0.85, roughness=0.5)
    dark = plain_mat("MAT-machine_dark", (0.05, 0.05, 0.06), metallic=0.6, roughness=0.6)
    brass = plain_mat("MAT-brass", (0.72, 0.52, 0.22), metallic=1.0, roughness=0.3)
    red = plain_mat("MAT-btn_red", (0.55, 0.08, 0.07), roughness=0.4)
    screen = tex_mat("MAT-screen", make_screen_img(), roughness=0.35, emission_strength=1.1)

    body = add_box("GEO-body", (0.95, 0.55, 1.72), (0, 0, 0.98), metal, root)
    bevel(body, 0.03, 2)
    add_box("GEO-base", (1.05, 0.65, 0.22), (0, 0, 0.11), dark, root)
    add_box("GEO-top", (0.98, 0.58, 0.12), (0, 0, 1.90), dark, root)
    # screens on BOTH faces (front -Y and back +Y), so orientation never matters
    add_plane_tex("GEO-screen_front", (0.66, 0.50), (0, -0.285, 1.48), screen, root, rot=(math.radians(90), 0, 0))
    add_plane_tex("GEO-screen_back", (0.66, 0.50), (0, 0.285, 1.48), screen, root, rot=(math.radians(-90), 0, 0))
    for sgn, yy in (("front", -0.29), ("back", 0.29)):
        add_box(f"GEO-slot_{sgn}", (0.44, 0.04, 0.05), (0, yy, 1.08), dark, root)
        add_box(f"GEO-tray_{sgn}", (0.56, 0.06, 0.22), (0, yy, 0.72), brass, root)
        for bi, bx in enumerate((-0.24, 0.0, 0.24)):
            add_cyl(f"GEO-btn_{sgn}_{bi}", 0.045, 0.045, 0.05, (bx, yy, 1.24), red if bi == 1 else brass, root,
                    rot=(math.radians(90), 0, 0), verts=12)
    export_glb(os.path.join(out, "ticket_machine.glb"))


def build_suitcase(out):
    clear_scene()
    root = root_obj("Suitcase")
    leather = tex_mat("MAT-leather", generic_noise_tex("leather_brown", (0.30, 0.19, 0.11), 0.12, 9, 17), roughness=0.65)
    strap_m = plain_mat("MAT-strap", (0.12, 0.08, 0.05), roughness=0.8)
    brass = plain_mat("MAT-brass", (0.72, 0.52, 0.22), metallic=1.0, roughness=0.35)
    body = add_box("GEO-case", (0.66, 0.20, 0.46), (0, 0, 0.23), leather, root)
    bevel(body, 0.035, 3)
    for sx in (-0.20, 0.20):
        add_box(f"GEO-strap_{sx}", (0.07, 0.225, 0.485), (sx, 0, 0.23), strap_m, root)
        add_box(f"GEO-buckle_{sx}", (0.09, 0.03, 0.09), (sx, -0.115, 0.30), brass, root)
    add_torus("GEO-handle", 0.11, 0.022, (0, 0, 0.48), strap_m, root, rot=(0, 0, 0), scale=(1, 0.45, 0.8))
    for sx in (-0.28, 0.28):
        for sz in (0.05, 0.41):
            add_sphere(f"GEO-corner_{sx}_{sz}", 0.045, (sx, 0.09, sz), brass, root)
    # travel stickers
    stickers = [((0.55, 0.10, 0.08), (-0.18, -0.105, 0.30)), ((0.75, 0.72, 0.55), (0.16, -0.105, 0.16)),
                ((0.20, 0.35, 0.55), (-0.05, 0.105, 0.26))]
    for i, (col, loc) in enumerate(stickers):
        add_plane_tex(f"GEO-sticker_{i}", (0.13, 0.10), loc, plain_mat(f"MAT-sticker_{i}", col, roughness=0.7), root,
                      rot=(math.radians(90 if loc[1] < 0 else -90), 0, 0))
    export_glb(os.path.join(out, "suitcase.glb"))


def build_bench(out):
    clear_scene()
    root = root_obj("Bench")
    wood = tex_mat("MAT-bench_wood", generic_noise_tex("bench_wood", (0.34, 0.23, 0.13), 0.13, 6, 19, streaks=True), roughness=0.8)
    iron = plain_mat("MAT-bench_iron", (0.07, 0.08, 0.09), metallic=1.0, roughness=0.5)
    for i in range(4):
        add_box(f"GEO-seat_{i}", (2.4, 0.11, 0.035), (0, -0.19 + i * 0.13, 0.46), wood, root)
    for i in range(3):
        add_box(f"GEO-back_{i}", (2.4, 0.05, 0.12), (0, 0.26, 0.72 + i * 0.19), wood, root,
                rot=(math.radians(-12), 0, 0))
    for sx in (-1.05, 1.05):
        add_box(f"GEO-leg_{sx}", (0.09, 0.52, 0.46), (sx, 0.02, 0.23), iron, root)
        add_box(f"GEO-foot_{sx}", (0.14, 0.62, 0.07), (sx, 0.02, 0.035), iron, root)
        add_cyl(f"GEO-arm_{sx}", 0.035, 0.035, 0.58, (sx, -0.02, 0.68), iron, root,
                rot=(math.radians(90), 0, 0), verts=10)
        add_cyl(f"GEO-armup_{sx}", 0.03, 0.03, 0.24, (sx, -0.26, 0.56), iron, root, verts=10)
        add_torus(f"GEO-side_{sx}", 0.24, 0.032, (sx, 0.24, 0.62), iron, root,
                  rot=(0, math.radians(90), 0))
    export_glb(os.path.join(out, "bench_detailed.glb"))


def build_poster(out, filename, img_factory):
    """img_factory is a callable invoked AFTER clear_scene(), so the image
    it creates belongs to the current scene and is not wiped by the reset."""
    clear_scene()
    img = img_factory()
    root = root_obj("Poster")
    frame = plain_mat("MAT-poster_frame", (0.16, 0.12, 0.09), roughness=0.85)
    mat = tex_mat("MAT-poster", img, roughness=0.9)
    add_box("GEO-frame", (1.24, 0.06, 1.84), (0, 0, 0.92), frame, root)
    add_plane_tex("GEO-art", (1.08, 1.68), (0, -0.035, 0.92), mat, root, rot=(math.radians(90), 0, 0))
    # torn corner: small dark triangle-ish flap at bottom right
    add_plane_tex("GEO-tear", (0.30, 0.24), (0.42, -0.045, 0.14), frame, root, rot=(math.radians(90), 0, math.radians(24)))
    export_glb(os.path.join(out, filename))


def build_train_car(out):
    clear_scene()
    root = root_obj("TrainCar")
    side = tex_mat("MAT-train_side", make_train_side_img(), metallic=0.55, roughness=0.5)
    green = tex_mat("MAT-train_green", generic_noise_tex("train_green", (0.08, 0.15, 0.11), 0.06, 8, 29), metallic=0.6, roughness=0.5)
    roof_m = plain_mat("MAT-roof", (0.06, 0.06, 0.07), metallic=0.5, roughness=0.6)
    black = plain_mat("MAT-iron", (0.07, 0.07, 0.08), metallic=1.0, roughness=0.55)
    brass = plain_mat("MAT-brass", (0.72, 0.52, 0.22), metallic=1.0, roughness=0.3)
    wood = plain_mat("MAT-wood", (0.20, 0.14, 0.09), roughness=0.9)

    hull = add_box("GEO-hull", (2.9, 11.0, 2.5), (0, 0, 2.0), green, root)
    bevel(hull, 0.05, 2)
    roof = add_box("GEO-roof", (2.7, 10.6, 0.42), (0, 0, 3.42), roof_m, root)
    bevel(roof, 0.09, 2)
    add_box("GEO-skirt", (2.6, 10.4, 0.6), (0, 0, 0.55), black, root)
    add_box("GEO-trim", (3.0, 11.1, 0.16), (0, 0, 3.15), brass, root)
    # textured side panels with drawn windows, on both flanks
    add_plane_tex("GEO-side_left", (10.8, 2.35), (-1.465, 0, 1.95), side, root, rot=(0, math.radians(-90), 0))
    add_plane_tex("GEO-side_right", (10.8, 2.35), (1.465, 0, 1.95), side, root, rot=(0, math.radians(90), math.radians(180)))
    # end doors + gangway bellows
    for ey in (-5.55, 5.55):
        add_box(f"GEO-end_{ey}", (2.2, 0.18, 2.3), (0, ey, 1.95), black, root)
        add_box(f"GEO-enddoor_{ey}", (0.95, 0.10, 2.0), (0, ey + (0.12 if ey > 0 else -0.12), 1.95), green, root)
        add_box(f"GEO-bufferbeam_{ey}", (2.8, 0.24, 0.45), (0, ey + (0.1 if ey > 0 else -0.1), 0.85), wood, root)
    # wheels with hubs
    for sx in (-1.35, 1.35):
        for wy in (-4.2, -2.0, 2.0, 4.2):
            add_cyl(f"GEO-wheel_{sx}_{wy}", 0.55, 0.55, 0.18, (sx, wy, 0.55), black, root,
                    rot=(0, math.radians(90), 0), verts=24)
            add_cyl(f"GEO-hub_{sx}_{wy}", 0.16, 0.16, 0.24, (sx, wy, 0.55), brass, root,
                    rot=(0, math.radians(90), 0), verts=12)
    # roof vents
    for vy in (-3.5, 0.0, 3.5):
        add_cyl(f"GEO-vent_{vy}", 0.34, 0.42, 0.22, (0, vy, 3.72), black, root, verts=16)
    export_glb(os.path.join(out, "train_car_textured.glb"))


def build_clock(out):
    clear_scene()
    root = root_obj("WallClock")
    frame = plain_mat("MAT-clock_frame", (0.10, 0.10, 0.11), metallic=0.8, roughness=0.45)
    face = tex_mat("MAT-clock_face", make_clock_img(), roughness=0.6)
    add_cyl("GEO-case", 0.62, 0.62, 0.12, (0, 0, 0), frame, root, rot=(math.radians(90), 0, 0), verts=32)
    add_plane_tex("GEO-face", (1.08, 1.08), (0, -0.07, 0), face, root, rot=(math.radians(90), 0, 0))
    export_glb(os.path.join(out, "wall_clock.glb"))


def main():
    project_root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
    out = os.path.join(project_root, "assets", "models", "generated")
    build_conductor_v2(out)
    build_ticket_machine(out)
    build_suitcase(out)
    build_bench(out)
    build_poster(out, "poster_eye.glb", make_poster_eye_img)
    build_poster(out, "poster_train.glb", make_poster_train_img)
    build_poster(out, "poster_warning.glb", make_poster_warning_img)
    build_train_car(out)
    build_clock(out)
    print("ALL_MODELS_V2_DONE")


if __name__ == "__main__":
    main()
