"""
SupayChaman — GUARDIÁN DE LA LLAVE (Demonio Chamán Inca con Espada Colonial Española)
Blender 5.3.0 | Reference: assets/references/18_Guardian_Inca_Demonio_Llave.webp

Specs:
- Stylized low-poly dark fantasy, exact height 3.15 m (Z = 0 at ground, Front = -Y).
- Capra-like elongated horned beast skull + Inca solar forehead crest + separate Eyes_Emissive.
- Lean sinewy dark-ash muscular torso with carved ribs + separate glowing Inca_Tattoos_Emissive
  (chakana / step-fret geometric ritual markings) + golden Inca pectoral collar.
- Predominantly crimson-red Inca shaman war-skirt/loincloth, sash, hanging ritual cloths & leg wraps
  with engraved golden geometric trims.
- Authentic 1700s-1800s Spanish Colonial Cup-Hilt Sword (espada de cazoleta) in right hand:
  separate Sword_Blade (steel) and Sword_Guard (ornate brass cup-hilt + knuckle-bow + quillons).
- Segmented bone-ridged demonic tail: Tail_1, Tail_2, Tail_3.
- <= 9,000 triangles total. Exports assets/exports/SupayChaman.fbx + Auto-QA renders.
"""

import math
import os
import random
import bpy
import bmesh
from mathutils import Vector, Matrix

WORKSPACE = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
EXPORT_FBX = os.path.join(WORKSPACE, "assets", "exports", "SupayChaman.fbx")
PREVIEW_DIR = os.path.join(WORKSPACE, "assets", "previews")
os.makedirs(os.path.dirname(EXPORT_FBX), exist_ok=True)
os.makedirs(PREVIEW_DIR, exist_ok=True)


def clear_scene():
    if bpy.context.active_object and bpy.context.active_object.mode != "OBJECT":
        bpy.ops.object.mode_set(mode="OBJECT")
    for obj in list(bpy.data.objects):
        bpy.data.objects.remove(obj, do_unlink=True)
    for col in list(bpy.data.collections):
        bpy.data.collections.remove(col)
    for m in list(bpy.data.meshes):
        bpy.data.meshes.remove(m)
    for mat in list(bpy.data.materials):
        bpy.data.materials.remove(mat)
    for img in list(bpy.data.images):
        bpy.data.images.remove(img)


def make_packed_texture(name, base_rgb, variation=0.05, mode="sinew", size=128, seed=1):
    rng = random.Random(seed)
    img = bpy.data.images.new(name=name, width=size, height=size, alpha=True)
    pixels = [0.0] * (size * size * 4)
    br, bg, bb = base_rgb
    for y in range(size):
        vy = y / size
        for x in range(size):
            n = rng.uniform(-variation, variation)
            if mode == "sinew":
                fiber = math.sin(x * 0.42 + math.sin(y * 0.22) * 2.0) * variation * 0.65
                d = n * 0.45 + fiber - 0.02 * (1.0 - vy)
                r, g, b = br + d, bg + d * 0.85, bb + d * 0.85
            elif mode == "weave":
                # Andean crimson textile weave with subtle geometric band
                warp = math.sin(x * 1.1) * variation * 0.35
                weft = math.sin(y * 1.1) * variation * 0.35
                band = 0.04 if (y % 24 < 3) else 0.0
                d = n * 0.3 + warp + weft
                r, g, b = br + d + band, bg + d * 0.5 + band * 0.4, bb + d * 0.4
            elif mode == "bone":
                grain = math.sin(y * 0.5 + x * 0.15) * variation * 0.5
                d = n * 0.4 + grain - 0.03 * vy
                r, g, b = br + d, bg + d * 0.95, bb + d * 0.85
            else:
                d = n * 0.25
                r, g, b = br + d, bg + d, bb + d
            idx = (y * size + x) * 4
            pixels[idx] = max(0.0, min(1.0, r))
            pixels[idx + 1] = max(0.0, min(1.0, g))
            pixels[idx + 2] = max(0.0, min(1.0, b))
            pixels[idx + 3] = 1.0
    img.pixels.foreach_set(pixels)
    img.pack()
    return img


def make_material(name, base_rgb, roughness=0.65, metallic=0.05, emission_rgb=None, emission_strength=0.0, mode="sinew", seed=1):
    mat = bpy.data.materials.new(name=name)
    mat.use_nodes = True
    nt = mat.node_tree
    nt.nodes.clear()
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
    bsdf.inputs["Roughness"].default_value = roughness
    bsdf.inputs["Metallic"].default_value = metallic
    tex = nt.nodes.new("ShaderNodeTexImage")
    tex.image = make_packed_texture(f"Tex_{name}", base_rgb, variation=0.045, mode=mode, size=128, seed=seed)
    nt.links.new(tex.outputs["Color"], bsdf.inputs["Base Color"])
    if emission_rgb is not None and emission_strength > 0.0:
        bsdf.inputs["Emission Color"].default_value = (emission_rgb[0], emission_rgb[1], emission_rgb[2], 1.0)
        bsdf.inputs["Emission Strength"].default_value = emission_strength
    nt.links.new(bsdf.outputs["BSDF"], out.inputs["Surface"])
    return mat


def build_materials():
    return {
        "demon_skin": make_material("Mat_DemonSkin", (0.16, 0.11, 0.13), roughness=0.62, metallic=0.08, mode="sinew", seed=71),
        "bone_skull": make_material("Mat_BoneSkull", (0.86, 0.80, 0.68), roughness=0.48, metallic=0.05, mode="bone", seed=72),
        "horn_dark": make_material("Mat_HornDark", (0.16, 0.12, 0.10), roughness=0.44, metallic=0.14, mode="bone", seed=73),
        "inca_red": make_material("Mat_IncaRed", (0.76, 0.06, 0.08), roughness=0.70, metallic=0.04, mode="weave", seed=74),
        "inca_crimson_dark": make_material("Mat_IncaCrimsonDark", (0.44, 0.03, 0.06), roughness=0.76, metallic=0.04, mode="weave", seed=75),
        "inca_gold": make_material("Mat_IncaGold", (0.96, 0.72, 0.16), roughness=0.24, metallic=0.92, mode="flat", seed=76),
        "spanish_steel": make_material("Mat_SpanishSteel", (0.82, 0.84, 0.88), roughness=0.20, metallic=0.95, mode="flat", seed=77),
        "spanish_brass": make_material("Mat_SpanishBrass", (0.90, 0.66, 0.18), roughness=0.26, metallic=0.90, mode="flat", seed=78),
        "leather_grip": make_material("Mat_LeatherGrip", (0.28, 0.07, 0.05), roughness=0.68, metallic=0.06, mode="weave", seed=79),
        "eye_glow": make_material("Mat_EyeGlow", (1.0, 0.42, 0.06), roughness=0.15, metallic=0.0, emission_rgb=(1.0, 0.36, 0.04), emission_strength=7.5, mode="flat", seed=80),
        "tattoo_glow": make_material("Mat_TattooGlow", (1.0, 0.28, 0.06), roughness=0.20, metallic=0.0, emission_rgb=(1.0, 0.30, 0.06), emission_strength=6.0, mode="flat", seed=81),
    }


def ring_ellipse(center, rx, ry, segs=10, tilt_x=0.0, tilt_y=0.0):
    pts = []
    cx, cy, cz = center
    ct_x, st_x = math.cos(tilt_x), math.sin(tilt_x)
    ct_y, st_y = math.cos(tilt_y), math.sin(tilt_y)
    for i in range(segs):
        a = 2.0 * math.pi * i / segs
        px = math.cos(a) * rx
        py = math.sin(a) * ry
        pz = 0.0
        # tilt around X then Y
        y1 = py * ct_x - pz * st_x
        z1 = py * st_x + pz * ct_x
        x2 = px * ct_y + z1 * st_y
        z2 = -px * st_y + z1 * ct_y
        pts.append(Vector((cx + x2, cy + y1, cz + z2)))
    return pts


def add_loft(bm, rings, mat_idx=0, cap_start=True, cap_end=True):
    v_rings = [[bm.verts.new(v) for v in r] for r in rings]
    n = len(v_rings[0])
    for i in range(len(v_rings) - 1):
        r0, r1 = v_rings[i], v_rings[i + 1]
        for j in range(n):
            jn = (j + 1) % n
            try:
                f = bm.faces.new((r0[j], r0[jn], r1[jn], r1[j]))
                f.material_index = mat_idx
            except ValueError:
                pass
    if cap_start and n >= 3:
        try:
            f = bm.faces.new(list(reversed(v_rings[0])))
            f.material_index = mat_idx
        except ValueError:
            pass
    if cap_end and n >= 3:
        try:
            f = bm.faces.new(v_rings[-1])
            f.material_index = mat_idx
        except ValueError:
            pass


def add_box(bm, center, size, rot_euler=(0.0, 0.0, 0.0), mat_idx=0):
    mat = (
        Matrix.Translation(Vector(center))
        @ Matrix.Rotation(rot_euler[2], 4, "Z")
        @ Matrix.Rotation(rot_euler[1], 4, "Y")
        @ Matrix.Rotation(rot_euler[0], 4, "X")
        @ Matrix.Diagonal((size[0], size[1], size[2], 1.0))
    )
    ret = bmesh.ops.create_cube(bm, size=1.0, matrix=mat)
    verts = set(ret["verts"])
    for f in bm.faces:
        if all(v in verts for v in f.verts):
            f.material_index = mat_idx


def add_tube_path(bm, points, radii, segs=8, mat_idx=0, cap_start=True, cap_end=True):
    rings = []
    for idx, (pt, rad) in enumerate(zip(points, radii)):
        p = Vector(pt)
        if idx == 0:
            tangent = (Vector(points[1]) - p).normalized()
        elif idx == len(points) - 1:
            tangent = (p - Vector(points[-2])).normalized()
        else:
            tangent = (Vector(points[idx + 1]) - Vector(points[idx - 1])).normalized()
        up = Vector((0, 0, 1)) if abs(tangent.z) < 0.92 else Vector((1, 0, 0))
        side = tangent.cross(up).normalized()
        ortho = side.cross(tangent).normalized()
        ring = []
        for s in range(segs):
            a = 2.0 * math.pi * s / segs
            rx, ry = (rad, rad) if isinstance(rad, (int, float)) else rad
            v = p + side * (math.cos(a) * rx) + ortho * (math.sin(a) * ry)
            ring.append(v)
        rings.append(ring)
    add_loft(bm, rings, mat_idx=mat_idx, cap_start=cap_start, cap_end=cap_end)


def finalize_mesh(name, bm, mat_list, pivot=None):
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    mesh = bpy.data.meshes.new(name)
    bm.to_mesh(mesh)
    bm.free()
    for m in mat_list:
        mesh.materials.append(m)
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.scene.collection.objects.link(obj)
    for p in mesh.polygons:
        p.use_smooth = False
    if pivot is not None:
        pv = Vector(pivot)
        for v in mesh.vertices:
            v.co -= pv
        obj.location = pv
    return obj


def build_head_and_eyes(mats):
    # Capra-style elongated horned goat/bull beast skull + Inca solar forehead crest
    bm = bmesh.new()
    # Cranium back-to-snout loft (elongated downward/forward toward -Y)
    skull_pts = [
        (0.0, 0.14, 2.52),
        (0.0, 0.04, 2.58),
        (0.0, -0.08, 2.50),
        (0.0, -0.20, 2.34),
        (0.0, -0.28, 2.16),
        (0.0, -0.32, 2.02),
    ]
    skull_rads = [
        (0.16, 0.16),
        (0.21, 0.22),
        (0.19, 0.18),
        (0.13, 0.14),
        (0.095, 0.105),
        (0.075, 0.07),
    ]
    add_tube_path(bm, skull_pts, skull_rads, segs=10, mat_idx=0)

    # Prominent cheekbones & brow ridges
    for s in (-1, 1):
        add_box(bm, (s * 0.14, -0.14, 2.46), (0.12, 0.16, 0.08), (0.25, s * 0.15, s * 0.25), mat_idx=0)
        add_box(bm, (s * 0.12, -0.20, 2.32), (0.08, 0.14, 0.06), (0.35, 0.0, s * 0.2), mat_idx=0)

    # Lower jaw with fangs
    jaw_pts = [
        (0.0, -0.06, 2.26),
        (0.0, -0.20, 2.12),
        (0.0, -0.29, 2.00),
    ]
    add_tube_path(bm, jaw_pts, [(0.11, 0.07), (0.08, 0.055), (0.055, 0.04)], segs=8, mat_idx=0)
    for s in (-1, 1):
        for k in range(3):
            add_box(bm, (s * (0.048 - k * 0.008), -0.25 - k * 0.028, 2.05 - k * 0.02), (0.018, 0.018, 0.045), (0.2, 0, 0), mat_idx=0)

    # Sweeping massive ridged Capra horns (wide horizontal sweep + backward/upward curl)
    for s in (-1, 1):
        horn_pts = [
            (s * 0.13, 0.02, 2.62),
            (s * 0.30, 0.05, 2.70),
            (s * 0.52, 0.08, 2.73),
            (s * 0.72, 0.14, 2.70),
            (s * 0.88, 0.22, 2.63),
            (s * 0.98, 0.28, 2.57),
        ]
        horn_rads = [0.105, 0.095, 0.08, 0.062, 0.042, 0.018]
        add_tube_path(bm, horn_pts, horn_rads, segs=8, mat_idx=1)
        # Golden Inca horn rings + crimson war-cloth bands
        for ring_i in (1, 2, 3):
            hp = horn_pts[ring_i]
            add_box(bm, hp, (0.055, 0.20 - ring_i * 0.02, 0.20 - ring_i * 0.02), (0, s * 0.15, 0), mat_idx=2)
        add_box(bm, horn_pts[1], (0.03, 0.21, 0.05), (0.3, s * 0.2, 0), mat_idx=3)
        # Hanging Inca gold ear-discs (Orejeras ceremoniales) + dangling tassels
        add_box(bm, (s * 0.22, -0.02, 2.34), (0.04, 0.13, 0.13), (0, 0, s * 0.25), mat_idx=2)
        add_box(bm, (s * 0.23, -0.02, 2.20), (0.035, 0.05, 0.14), (0, 0, s * 0.12), mat_idx=3)

    # Grand Golden Inca Solar Forehead Crest (Inti sun disk + stepped Chakana crown + layered condor plumes)
    add_box(bm, (0.0, -0.14, 2.58), (0.20, 0.045, 0.16), (0.25, 0, 0), mat_idx=2)
    add_box(bm, (0.0, -0.155, 2.68), (0.14, 0.045, 0.10), (0.20, 0, 0), mat_idx=2)
    add_box(bm, (0.0, -0.165, 2.60), (0.08, 0.04, 0.08), (0.25, 0, math.radians(45)), mat_idx=3)  # central crimson gem
    for ang_deg in (-68, -45, -22, 0, 22, 45, 68):
        a = math.radians(ang_deg)
        rx = math.sin(a) * 0.19
        rz = math.cos(a) * 0.19
        ray_h = 0.22 if ang_deg == 0 else (0.19 if abs(ang_deg) <= 22 else 0.15)
        add_box(bm, (rx, -0.11, 2.66 + rz * 0.78), (0.036, 0.03, ray_h), (0.15, a, 0), mat_idx=2)
    # Layered crimson & obsidian condor headdress plumes behind crown
    for ang_deg in (-42, -21, 0, 21, 42):
        a = math.radians(ang_deg)
        px = math.sin(a) * 0.18
        pz = math.cos(a) * 0.12
        mat_p = 3 if (ang_deg // 21) % 2 == 0 else 1
        add_box(bm, (px, 0.03, 2.78 + pz), (0.055, 0.03, 0.34), (-0.28, a * 0.85, 0), mat_idx=mat_p)
        # Gold feather tip
        add_box(bm, (px * 1.15, 0.07, 2.94 + pz), (0.045, 0.028, 0.06), (-0.28, a * 0.85, 0), mat_idx=2)

    head_obj = finalize_mesh(
        "Head",
        bm,
        [mats["bone_skull"], mats["horn_dark"], mats["inca_gold"], mats["inca_red"]],
        pivot=(0.0, 0.0, 2.32),
    )

    # Separate Emissive Eyes Sub-Mesh (Regla 8 — fiercer glowing sockets visible from front & 3/4)
    bm_e = bmesh.new()
    for s in (-1, 1):
        add_box(bm_e, (s * 0.115, -0.225, 2.40), (0.055, 0.045, 0.036), (0.15, s * 0.35, s * 0.18), mat_idx=0)
    eyes_obj = finalize_mesh("Eyes_Emissive", bm_e, [mats["eye_glow"]], pivot=(0.0, 0.0, 2.32))
    return head_obj, eyes_obj


def build_upper_torso_and_tattoos(mats):
    bm = bmesh.new()
    # Lean muscular demonic torso (narrow waist, broad ribbed chest & heavy shoulders)
    rings = [
        ring_ellipse((0.0, 0.02, 1.44), 0.22, 0.16, 10),
        ring_ellipse((0.0, 0.01, 1.64), 0.25, 0.18, 10),
        ring_ellipse((0.0, -0.02, 1.88), 0.34, 0.23, 10),
        ring_ellipse((0.0, -0.02, 2.12), 0.42, 0.24, 10),
        ring_ellipse((0.0, 0.01, 2.26), 0.26, 0.19, 10),
        ring_ellipse((0.0, 0.02, 2.36), 0.15, 0.14, 10),
    ]
    add_loft(bm, rings, mat_idx=0)

    # Sculpted ribcage ridges + demonic dorsal spine spikes
    for r_i in range(4):
        rz = 1.68 + r_i * 0.11
        for s in (-1, 1):
            add_box(bm, (s * 0.21, -0.17, rz), (0.18, 0.06, 0.045), (0.0, s * -0.18, s * 0.35), mat_idx=0)
        # Dorsal spine ridge
        add_box(bm, (0.0, 0.22, rz + 0.06), (0.06, 0.12, 0.08), (0.35, 0, 0), mat_idx=0)

    # Ornate Golden Inca Pectoral Collar (stepped ceremonial Inti gorget + dangling gold/crimson tassels)
    add_box(bm, (0.0, -0.22, 2.16), (0.52, 0.075, 0.14), (0.22, 0, 0), mat_idx=2)
    add_box(bm, (0.0, -0.245, 2.04), (0.28, 0.065, 0.15), (0.10, 0, 0), mat_idx=2)
    add_box(bm, (0.0, -0.27, 2.08), (0.12, 0.045, 0.12), (0.10, 0, math.radians(45)), mat_idx=1)
    for ti in (-2, -1, 1, 2):
        add_box(bm, (ti * 0.10, -0.24, 2.06), (0.03, 0.03, 0.11), (0.14, 0, 0), mat_idx=2)

    # Ornate Layered Inca Pauldrons + Bone Spikes + Flowing Tattered Crimson Shaman Mantle
    for s in (-1, 1):
        # Upper crimson & gold tiered pauldron
        add_box(bm, (s * 0.40, 0.0, 2.22), (0.26, 0.38, 0.11), (0.08, s * 0.30, 0), mat_idx=1)
        add_box(bm, (s * 0.47, 0.01, 2.15), (0.14, 0.34, 0.08), (0.08, s * 0.48, 0), mat_idx=2)
        add_box(bm, (s * 0.42, -0.02, 2.28), (0.16, 0.12, 0.06), (0.05, s * 0.22, 0), mat_idx=2)
        # Protruding curved demon shoulder spike
        add_box(bm, (s * 0.50, 0.04, 2.32), (0.06, 0.06, 0.22), (-0.25, s * 0.55, 0), mat_idx=3)
        # Layered crimson ritual cape ribbons down back
        add_box(bm, (s * 0.22, 0.24, 1.78), (0.18, 0.055, 0.82), (-0.14, s * 0.10, 0), mat_idx=1)
        add_box(bm, (s * 0.24, 0.29, 1.38), (0.19, 0.06, 0.10), (-0.14, s * 0.10, 0), mat_idx=2)
    # Central tattered crimson shaman back-banner
    add_box(bm, (0.0, 0.26, 1.72), (0.22, 0.05, 0.92), (-0.16, 0, 0), mat_idx=1)
    add_box(bm, (0.0, 0.32, 1.28), (0.23, 0.055, 0.10), (-0.16, 0, 0), mat_idx=2)

    torso_obj = finalize_mesh(
        "UpperTorso",
        bm,
        [mats["demon_skin"], mats["inca_red"], mats["inca_gold"], mats["bone_skull"]],
        pivot=(0.0, 0.0, 1.52),
    )

    # Separate Emissive Inca Tattoos Sub-Mesh (Chakana + step-fret markings on chest & back)
    bm_t = bmesh.new()
    # Stepped Inca Chakana cross on sternum/abs
    add_box(bm_t, (0.0, -0.245, 1.84), (0.18, 0.025, 0.055), (0, 0, 0), mat_idx=0)
    add_box(bm_t, (0.0, -0.245, 1.84), (0.055, 0.025, 0.18), (0, 0, 0), mat_idx=0)
    add_box(bm_t, (0.0, -0.245, 1.84), (0.12, 0.025, 0.12), (0, 0, 0), mat_idx=0)
    # Geometric Inca step-fret tattoo stripes on ribs & abs
    for s in (-1, 1):
        add_box(bm_t, (s * 0.17, -0.22, 1.94), (0.11, 0.025, 0.032), (0, 0, s * 0.28), mat_idx=0)
        add_box(bm_t, (s * 0.15, -0.20, 1.72), (0.10, 0.025, 0.030), (0, 0, s * -0.22), mat_idx=0)
        add_box(bm_t, (s * 0.12, -0.185, 1.58), (0.08, 0.025, 0.028), (0, 0, s * 0.15), mat_idx=0)
        # Back shoulder blade ritual sigils
        add_box(bm_t, (s * 0.18, 0.22, 2.02), (0.12, 0.025, 0.035), (0, 0, s * -0.35), mat_idx=0)

    tattoos_obj = finalize_mesh("Inca_Tattoos_Emissive", bm_t, [mats["tattoo_glow"]], pivot=(0.0, 0.0, 1.52))
    return torso_obj, tattoos_obj


def build_lower_torso(mats):
    # Predominantly RED Inca shaman war-skirt / loincloth + golden engraved sash belt + layered panels
    bm = bmesh.new()
    # Pelvis core
    rings = [
        ring_ellipse((0.0, 0.02, 1.24), 0.26, 0.19, 10),
        ring_ellipse((0.0, 0.02, 1.46), 0.25, 0.18, 10),
    ]
    add_loft(bm, rings, mat_idx=0)

    # Wide crimson & gold ceremonial Inca waist belt (chumpi)
    belt_rings = [
        ring_ellipse((0.0, 0.01, 1.36), 0.30, 0.23, 12),
        ring_ellipse((0.0, 0.01, 1.50), 0.28, 0.21, 12),
    ]
    add_loft(bm, belt_rings, mat_idx=1)
    # Golden geometric belt buckle (Chakana puma relief) & side ritual bone charms
    add_box(bm, (0.0, -0.235, 1.43), (0.21, 0.07, 0.17), (0, 0, 0), mat_idx=3)
    add_box(bm, (0.0, -0.26, 1.43), (0.10, 0.04, 0.10), (0, 0, math.radians(45)), mat_idx=1)
    for s in (-1, 1):
        add_box(bm, (s * 0.23, -0.15, 1.43), (0.09, 0.07, 0.11), (0, 0, s * 0.6), mat_idx=3)
        # Hanging shamanic fetish charm & gold beads at hip
        add_box(bm, (s * 0.28, -0.18, 1.24), (0.055, 0.055, 0.18), (0.1, s * -0.15, 0), mat_idx=3)

    # Front & Back long crimson loincloth panels (predominant red with Inca Tocapu gold trim!)
    add_box(bm, (0.0, -0.22, 0.98), (0.28, 0.058, 0.78), (-0.08, 0, 0), mat_idx=1)
    add_box(bm, (0.0, -0.255, 0.64), (0.30, 0.065, 0.10), (-0.08, 0, 0), mat_idx=3)  # gold hem
    add_box(bm, (0.0, -0.248, 0.98), (0.16, 0.065, 0.16), (-0.08, math.radians(45), 0), mat_idx=3)  # gold Inca diamond
    add_box(bm, (0.0, -0.255, 0.98), (0.08, 0.065, 0.08), (-0.08, 0, 0), mat_idx=2)
    for s in (-1, 1):
        add_box(bm, (s * 0.125, -0.225, 0.98), (0.032, 0.062, 0.72), (-0.08, 0, 0), mat_idx=3)  # vertical gold border trim

    # Layered lateral red war-skirt panels (tattered dark crimson + bright Inca red + gold borders)
    for s in (-1, 1):
        add_box(bm, (s * 0.27, -0.05, 1.06), (0.07, 0.34, 0.62), (0.0, s * -0.14, 0.12 * s), mat_idx=1)
        add_box(bm, (s * 0.31, -0.05, 0.78), (0.075, 0.35, 0.08), (0.0, s * -0.14, 0.12 * s), mat_idx=3)
        add_box(bm, (s * 0.24, 0.14, 1.02), (0.07, 0.28, 0.68), (0.08, s * -0.12, -0.18 * s), mat_idx=2)

    # Back red tunic skirt panel
    add_box(bm, (0.0, 0.23, 1.04), (0.34, 0.06, 0.66), (0.12, 0, 0), mat_idx=2)
    add_box(bm, (0.0, 0.27, 0.74), (0.35, 0.065, 0.08), (0.12, 0, 0), mat_idx=3)

    return finalize_mesh(
        "LowerTorso",
        bm,
        [mats["demon_skin"], mats["inca_red"], mats["inca_crimson_dark"], mats["inca_gold"]],
        pivot=(0.0, 0.0, 1.38),
    )


def build_arm(side, mats):
    # side = -1 (Left) or +1 (Right)
    s = side
    prefix = "Left" if s < 0 else "Right"

    # Upper arm (starts solidly inside shoulder deltoid to prevent any seam gap)
    bm_u = bmesh.new()
    pts_u = [
        (s * 0.36, 0.0, 2.13),
        (s * 0.48, 0.0, 2.02),
        (s * 0.55, -0.01, 1.84),
        (s * 0.58, -0.02, 1.66),
    ]
    add_tube_path(bm_u, pts_u, [0.145, 0.135, 0.112, 0.095], segs=8, mat_idx=0)
    # Golden Inca upper armband + red wrap
    add_tube_path(bm_u, [(s * 0.52, 0.0, 1.94), (s * 0.55, -0.01, 1.82)], [0.125, 0.12], segs=8, mat_idx=2)
    add_tube_path(bm_u, [(s * 0.55, -0.01, 1.82), (s * 0.57, -0.015, 1.74)], [0.112, 0.106], segs=8, mat_idx=1)

    upper_obj = finalize_mesh(
        f"{prefix}UpperArm",
        bm_u,
        [mats["demon_skin"], mats["inca_red"], mats["inca_gold"]],
        pivot=(s * 0.40, 0.0, 2.12),
    )

    # Lower arm + forearm bracer + clawed hand
    bm_l = bmesh.new()
    pts_l = [
        (s * 0.58, -0.02, 1.66),
        (s * 0.60, -0.07, 1.42),
        (s * 0.60, -0.12, 1.20),
    ]
    add_tube_path(bm_l, pts_l, [0.095, 0.088, 0.072], segs=8, mat_idx=0)
    # Red shamanic wrist wraps + engraved gold bracer
    add_tube_path(bm_l, [(s * 0.60, -0.07, 1.44), (s * 0.60, -0.10, 1.28)], [0.096, 0.088], segs=8, mat_idx=1)
    add_tube_path(bm_l, [(s * 0.60, -0.08, 1.40), (s * 0.60, -0.09, 1.33)], [0.103, 0.098], segs=8, mat_idx=2)

    # Clawed demonic hand
    add_box(bm_l, (s * 0.60, -0.14, 1.13), (0.10, 0.11, 0.13), (0.15, 0, 0), mat_idx=0)
    for f_i in range(4):
        ox = s * (0.56 + f_i * 0.028)
        add_box(bm_l, (ox, -0.19, 1.03), (0.022, 0.026, 0.11), (0.35, 0, 0), mat_idx=3)

    lower_obj = finalize_mesh(
        f"{prefix}LowerArm",
        bm_l,
        [mats["demon_skin"], mats["inca_red"], mats["inca_gold"], mats["horn_dark"]],
        pivot=(s * 0.58, -0.02, 1.66),
    )
    return upper_obj, lower_obj


def build_phase2_music_arms_and_flute(mats):
    """
    Phase II Awakening: Second pair of demonic arms emerging from mid-ribcage,
    holding an Andean Pan Flute (Rondador) carved from bone, gold, and crimson cord.
    Hidden in Phase I (Transparency=1 in Luau) and revealed in Phase II.
    """
    objs = []
    for s in (-1, 1):
        prefix = "Left" if s < 0 else "Right"
        bm = bmesh.new()
        pts = [
            (s * 0.28, -0.02, 1.82),
            (s * 0.44, -0.10, 1.74),
            (s * 0.40, -0.25, 1.86),
            (s * 0.24, -0.37, 2.04),
            (s * 0.16, -0.41, 2.11),
        ]
        add_tube_path(bm, pts, [0.105, 0.092, 0.078, 0.068, 0.056], segs=7, mat_idx=0)
        # Golden Inca armband & red wrap
        add_tube_path(bm, [(s * 0.41, -0.17, 1.79), (s * 0.36, -0.27, 1.90)], [0.092, 0.084], segs=7, mat_idx=1)
        add_tube_path(bm, [(s * 0.31, -0.32, 1.96), (s * 0.25, -0.37, 2.03)], [0.082, 0.076], segs=7, mat_idx=2)
        # Clawed hand holding the side of the Pan Flute
        add_box(bm, (s * 0.15, -0.42, 2.12), (0.08, 0.09, 0.10), (0.15, 0, s * -0.25), mat_idx=0)
        for fi in range(3):
            add_box(bm, (s * (0.12 + fi * 0.018), -0.46, 2.13 + (fi - 1) * 0.022), (0.02, 0.06, 0.02), (0, 0, 0), mat_idx=3)

        arm_obj = finalize_mesh(
            f"{prefix}MusicArm",
            bm,
            [mats["demon_skin"], mats["inca_red"], mats["inca_gold"], mats["horn_dark"]],
            pivot=(s * 0.28, -0.02, 1.82),
        )
        objs.append(arm_obj)

    # Andean Pan Flute (Rondador): 11 graded bone/reed pipes + crimson cord + condor-wing gold guards + hanging tassels
    bm_flute = bmesh.new()
    bm_runes = bmesh.new()
    num_pipes = 11
    flute_y = -0.44
    top_z = 2.23
    for i in range(num_pipes):
        t = i / (num_pipes - 1)
        px = -0.165 + t * 0.33
        pipe_len = 0.40 - t * 0.19
        bot_z = top_z - pipe_len
        add_tube_path(
            bm_flute,
            [(px, flute_y, top_z), (px, flute_y, bot_z)],
            [0.016, 0.014],
            segs=6,
            mat_idx=0,
        )
        # Gold mouth collar at top
        add_tube_path(
            bm_flute,
            [(px, flute_y, top_z + 0.006), (px, flute_y, top_z - 0.022)],
            [0.019, 0.019],
            segs=6,
            mat_idx=2,
        )
        # Glowing rune ring on alternating pipes
        if i % 2 == 0:
            add_tube_path(
                bm_runes,
                [(px, flute_y, top_z - 0.07), (px, flute_y, top_z - 0.095)],
                [0.020, 0.020],
                segs=6,
                mat_idx=0,
            )

    # Ornate cross-bars (crimson weave + gold Inca stepped binding + condor wing side-caps)
    add_box(bm_flute, (0.0, flute_y, top_z - 0.055), (0.37, 0.048, 0.036), (0, 0, 0), mat_idx=1)
    add_box(bm_flute, (0.0, flute_y, top_z - 0.145), (0.35, 0.046, 0.028), (0, 0.14, 0), mat_idx=2)
    for s in (-1, 1):
        add_box(bm_flute, (s * 0.19, flute_y, top_z - 0.08), (0.04, 0.055, 0.14), (0, s * -0.25, 0), mat_idx=2)
        # Hanging crimson ritual tassel from flute ends
        add_box(bm_flute, (s * 0.18, flute_y, top_z - 0.22), (0.032, 0.032, 0.14), (0, 0, 0), mat_idx=1)
    # Central glowing Chakana emblem on the flute
    add_box(bm_runes, (0.0, flute_y - 0.026, top_z - 0.10), (0.075, 0.016, 0.026), (0, 0, 0), mat_idx=0)
    add_box(bm_runes, (0.0, flute_y - 0.026, top_z - 0.10), (0.026, 0.016, 0.075), (0, 0, 0), mat_idx=0)

    flute_obj = finalize_mesh(
        "PanFlute",
        bm_flute,
        [mats["bone_skull"], mats["inca_red"], mats["inca_gold"]],
        pivot=(0.0, flute_y, top_z - 0.10),
    )
    runes_obj = finalize_mesh(
        "PanFluteRunes_Emissive",
        bm_runes,
        [mats["tattoo_glow"]],
        pivot=(0.0, flute_y, top_z - 0.10),
    )
    objs.extend([flute_obj, runes_obj])
    return objs


def build_spanish_colonial_sword(mats):
    """
    Authentic 1700s-1800s Spanish Colonial Cup-Hilt Sword (Espada de Cazoleta / Sable Colonial)
    Positioned cleanly in the right hand at (0.60, -0.15, 1.12), extending forward (-Y) and slightly down.
    """
    hand = Vector((0.60, -0.15, 1.12))
    # Direction: forward (-Y) and slightly down (-Z)
    # 1. Sword Guard + Grip + Pommel (ornate brass cup-hilt, knuckle-bow, straight quillons)
    bm_g = bmesh.new()

    # Leather-wrapped grip behind guard (extending toward +Y)
    add_tube_path(
        bm_g,
        [hand + Vector((0, 0.14, 0.04)), hand + Vector((0, -0.06, -0.02))],
        [0.026, 0.028],
        segs=8,
        mat_idx=1,
    )
    # Brass pommel (bulbous 18th-century Spanish pommel)
    add_box(bm_g, hand + Vector((0, 0.17, 0.05)), (0.065, 0.075, 0.065), (0.25, 0, 0), mat_idx=0)

    # Classic Spanish Cup-Hilt ("Cazoleta") bowl around the hand
    cup_rings = [
        ring_ellipse(hand + Vector((0, -0.10, -0.03)), 0.045, 0.045, 12, tilt_x=math.radians(74)),
        ring_ellipse(hand + Vector((0, -0.05, -0.015)), 0.105, 0.105, 12, tilt_x=math.radians(74)),
        ring_ellipse(hand + Vector((0, 0.01, 0.005)), 0.125, 0.125, 12, tilt_x=math.radians(74)),
    ]
    add_loft(bm_g, cup_rings, mat_idx=0, cap_start=True, cap_end=False)

    # Straight crossguard quillons (classic Spanish rapier/smallsword quillons)
    add_box(bm_g, hand + Vector((0, -0.07, -0.02)), (0.34, 0.028, 0.028), (0, 0, 0), mat_idx=0)
    for qs in (-1, 1):
        add_box(bm_g, hand + Vector((qs * 0.175, -0.07, -0.02)), (0.04, 0.042, 0.042), (0, 0, 0), mat_idx=0)

    # Sweeping knuckle-bow (guardamano) from cup-hilt to pommel
    bow_pts = [
        hand + Vector((0, -0.07, -0.08)),
        hand + Vector((0, -0.01, -0.12)),
        hand + Vector((0, 0.08, -0.10)),
        hand + Vector((0, 0.15, 0.01)),
    ]
    add_tube_path(bm_g, bow_pts, [0.016, 0.018, 0.016, 0.014], segs=6, mat_idx=0)

    guard_obj = finalize_mesh(
        "Sword_Guard",
        bm_g,
        [mats["spanish_brass"], mats["leather_grip"]],
        pivot=(0.60, -0.15, 1.12),
    )

    # 2. Slender 1700s-1800s Spanish Steel Blade (diamond cross-section with gentle taper to sharp tip)
    bm_b = bmesh.new()
    blade_specs = [
        (hand + Vector((0, -0.10, -0.03)), 0.046, 0.016),
        (hand + Vector((0, -0.55, -0.16)), 0.038, 0.014),
        (hand + Vector((0, -1.05, -0.31)), 0.028, 0.011),
        (hand + Vector((0, -1.42, -0.42)), 0.016, 0.008),
        (hand + Vector((0, -1.62, -0.48)), 0.003, 0.003),
    ]
    blade_rings = []
    for pt, w, th in blade_specs:
        # 4-point diamond blade cross section
        blade_rings.append([
            pt + Vector((0.0, 0.0, w)),
            pt + Vector((th, 0.0, 0.0)),
            pt + Vector((0.0, 0.0, -w)),
            pt + Vector((-th, 0.0, 0.0)),
        ])
    add_loft(bm_b, blade_rings, mat_idx=0, cap_start=True, cap_end=True)

    blade_obj = finalize_mesh(
        "Sword_Blade",
        bm_b,
        [mats["spanish_steel"]],
        pivot=(0.60, -0.15, 1.12),
    )
    return guard_obj, blade_obj


def build_leg(side, mats):
    s = side
    prefix = "Left" if s < 0 else "Right"

    # Upper leg
    bm_u = bmesh.new()
    pts_u = [
        (s * 0.18, 0.02, 1.32),
        (s * 0.21, -0.03, 1.02),
        (s * 0.22, -0.05, 0.72),
    ]
    add_tube_path(bm_u, pts_u, [0.145, 0.125, 0.10], segs=8, mat_idx=0)
    upper_obj = finalize_mesh(f"{prefix}UpperLeg", bm_u, [mats["demon_skin"]], pivot=(s * 0.18, 0.02, 1.32))

    # Lower leg with red Andean leg wraps, gold shin guard & clawed foot
    bm_l = bmesh.new()
    pts_l = [
        (s * 0.22, -0.05, 0.72),
        (s * 0.22, 0.03, 0.44),
        (s * 0.22, 0.02, 0.14),
    ]
    add_tube_path(bm_l, pts_l, [0.10, 0.088, 0.072], segs=8, mat_idx=0)
    # Red shamanic shin wraps + gold bands
    add_tube_path(bm_l, [(s * 0.22, 0.02, 0.56), (s * 0.22, 0.02, 0.24)], [0.098, 0.084], segs=8, mat_idx=1)
    add_tube_path(bm_l, [(s * 0.22, 0.02, 0.58), (s * 0.22, 0.02, 0.52)], [0.105, 0.103], segs=8, mat_idx=2)
    add_tube_path(bm_l, [(s * 0.22, 0.02, 0.26), (s * 0.22, 0.02, 0.20)], [0.092, 0.090], segs=8, mat_idx=2)

    # Clawed demonic foot
    add_box(bm_l, (s * 0.22, -0.06, 0.06), (0.14, 0.26, 0.10), (0, 0, 0), mat_idx=0)
    for t_i in (-1, 0, 1):
        add_box(bm_l, (s * 0.22 + t_i * 0.045, -0.21, 0.035), (0.028, 0.10, 0.045), (0.15, 0, 0), mat_idx=3)

    lower_obj = finalize_mesh(
        f"{prefix}LowerLeg",
        bm_l,
        [mats["demon_skin"], mats["inca_red"], mats["inca_gold"], mats["horn_dark"]],
        pivot=(s * 0.22, -0.05, 0.72),
    )
    return upper_obj, lower_obj


def build_tail(mats):
    # Segmented bone-ridged demonic tail (like Capra Demon reference): Tail_1, Tail_2, Tail_3
    segs_spec = [
        ("Tail_1", [(0.0, 0.20, 1.30), (0.0, 0.36, 1.06), (0.0, 0.44, 0.80)], [0.095, 0.082, 0.068], (0.0, 0.20, 1.30)),
        ("Tail_2", [(0.0, 0.44, 0.80), (0.0, 0.42, 0.54), (0.0, 0.32, 0.34)], [0.068, 0.054, 0.042], (0.0, 0.44, 0.80)),
        ("Tail_3", [(0.0, 0.32, 0.34), (0.0, 0.22, 0.20), (0.0, 0.14, 0.12)], [0.042, 0.028, 0.012], (0.0, 0.32, 0.34)),
    ]
    out = []
    for name, pts, rads, piv in segs_spec:
        bm = bmesh.new()
        add_tube_path(bm, pts, rads, segs=8, mat_idx=0)
        # Vertebrae bone ridges along the tail
        for i in range(len(pts)):
            p = Vector(pts[i])
            r = rads[i]
            add_box(bm, p + Vector((0, r * 0.7, 0)), (r * 1.4, r * 0.9, r * 0.7), (0.2, 0, 0), mat_idx=1)
        out.append(finalize_mesh(name, bm, [mats["demon_skin"], mats["bone_skull"]], pivot=piv))
    return out


def build_all():
    clear_scene()
    mats = build_materials()

    objs = []
    head, eyes = build_head_and_eyes(mats)
    objs.extend([head, eyes])
    torso, tattoos = build_upper_torso_and_tattoos(mats)
    objs.extend([torso, tattoos])
    objs.append(build_lower_torso(mats))

    for s in (-1, 1):
        u_arm, l_arm = build_arm(s, mats)
        objs.extend([u_arm, l_arm])
        u_leg, l_leg = build_leg(s, mats)
        objs.extend([u_leg, l_leg])

    guard, blade = build_spanish_colonial_sword(mats)
    objs.extend([guard, blade])
    objs.extend(build_phase2_music_arms_and_flute(mats))
    objs.extend(build_tail(mats))

    # Normalize height to exact 3.15 m with Z=0 at feet
    bpy.context.view_layer.update()
    min_z, max_z = 1e9, -1e9
    for o in objs:
        for v in o.data.vertices:
            wz = (o.matrix_world @ v.co).z
            min_z = min(min_z, wz)
            max_z = max(max_z, wz)

    scale_f = 3.15 / max(0.01, max_z - min_z)
    for o in objs:
        o.location.z -= min_z
    bpy.context.view_layer.update()
    for o in objs:
        o.scale = (scale_f, scale_f, scale_f)
        o.location *= scale_f
    bpy.context.view_layer.update()

    bpy.ops.object.select_all(action="DESELECT")
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)

    per_part = {}
    total_tris = 0
    z_min_f, z_max_f = 1e9, -1e9
    for o in objs:
        tris = sum(len(p.vertices) - 2 for p in o.data.polygons)
        per_part[o.name] = tris
        total_tris += tris
        for v in o.data.vertices:
            wz = (o.matrix_world @ v.co).z
            z_min_f = min(z_min_f, wz)
            z_max_f = max(z_max_f, wz)

    bpy.ops.export_scene.fbx(
        filepath=EXPORT_FBX,
        use_selection=True,
        apply_scale_options="FBX_SCALE_ALL",
        path_mode="COPY",
        embed_textures=True,
        bake_space_transform=False,
    )

    return {
        "total_triangles": total_tris,
        "under_9000": total_tris <= 9000,
        "height_m": round(z_max_f - z_min_f, 3),
        "min_z": round(z_min_f, 4),
        "parts_count": len(per_part),
        "parts": per_part,
        "fbx": EXPORT_FBX,
    }


def render_qa_views():
    scene = bpy.context.scene
    scene.render.engine = "BLENDER_EEVEE"
    scene.render.resolution_x = 680
    scene.render.resolution_y = 680

    world = bpy.data.worlds.new("SupayQAWorld")
    scene.world = world
    world.use_nodes = True
    bg = world.node_tree.nodes.get("Background")
    if bg:
        bg.inputs["Color"].default_value = (0.10, 0.09, 0.12, 1.0)
        bg.inputs["Strength"].default_value = 0.85

    def add_light(name, loc, energy, color=(1, 1, 1)):
        ld = bpy.data.lights.new(name, type="POINT")
        ld.energy = energy
        ld.color = color
        lo = bpy.data.objects.new(name, ld)
        lo.location = loc
        scene.collection.objects.link(lo)

    add_light("Key", (-2.6, -4.6, 4.0), 460, (1.0, 0.92, 0.85))
    add_light("Fill", (3.2, -3.2, 2.5), 240, (0.95, 0.72, 0.65))
    add_light("Rim", (0.5, 3.8, 3.2), 400, (1.0, 0.35, 0.18))

    cam_data = bpy.data.cameras.new("SupayQACam")
    cam_data.lens = 45
    cam_obj = bpy.data.objects.new("SupayQACam", cam_data)
    scene.collection.objects.link(cam_obj)
    scene.camera = cam_obj

    target = Vector((0.0, -0.15, 1.62))
    views = {
        "qa_supay_chaman_front.png": Vector((0.0, -5.6, 1.75)),
        "qa_supay_chaman_3q.png": Vector((3.8, -4.4, 2.05)),
    }
    paths = []
    for fname, loc in views.items():
        cam_obj.location = loc
        direction = (target - loc).normalized()
        cam_obj.rotation_euler = direction.to_track_quat("-Z", "Y").to_euler()
        out_path = os.path.join(PREVIEW_DIR, fname)
        scene.render.filepath = out_path
        bpy.ops.render.render(write_still=True)
        paths.append(out_path)
    return paths


if __name__ == "__main__":
    res = build_all()
    res["qa_renders"] = render_qa_views()
    print("SUPAY_CHAMAN_RESULT:", res)
