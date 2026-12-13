"""
MiniBoss_Crimson — LA DONCELLA CARMESÍ (Blender 5.3.0)
Reference: assets/references/10_MiniBoss_Crimson.jpg

Strict specs:
- Stylized low-poly dark fantasy, exact height 3.40 m (Z = 0 at ground, Front = -Y).
- Dark crimson, dried blood red & ash black organic sinew palette (packed .png textures).
- Curved organic horn crown on head + draped dark hair.
- 4 articulated clawed arms: LeftUpperArm/LeftLowerArm, RightUpperArm/RightLowerArm, MidArm_L, MidArm_R.
- Hip carapace with twin lateral clawed appendages.
- Articulated 3-segment whip tail: Tail_1, Tail_2, Tail_3 (for Motor6D sweeping whip animation).
- <= 9,000 triangles total. Exports assets/exports/MiniBoss_Crimson.fbx + Auto-QA renders (front & 3/4).
"""

import math
import os
import random
import bpy
import bmesh
from mathutils import Vector

WORKSPACE = r"c:\Users\Henry\Documents\Cazadores"
EXPORT_FBX = os.path.join(WORKSPACE, "assets", "exports", "MiniBoss_Crimson.fbx")
os.makedirs(os.path.dirname(EXPORT_FBX), exist_ok=True)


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


def make_packed_texture(name, base_rgb, variation=0.045, mode="sinew", size=128, seed=1):
    rng = random.Random(seed)
    img = bpy.data.images.new(name=name, width=size, height=size, alpha=True)
    pixels = [0.0] * (size * size * 4)
    br, bg, bb = base_rgb
    for y in range(size):
        vy = y / size
        for x in range(size):
            n = rng.uniform(-variation, variation)
            if mode == "sinew":
                # Organic muscular crimson striations + dark veins
                fiber = math.sin(x * 0.45 + math.sin(y * 0.20) * 2.2) * variation * 0.65
                d = n * 0.45 + fiber - 0.025 * (1.0 - vy)
                r, g, b = br + d * 1.15, bg + d * 0.6, bb + d * 0.65
            elif mode == "ash":
                grain = math.sin(y * 0.7 + x * 0.2) * variation * 0.4
                d = n * 0.4 + grain
                r, g, b = br + d, bg + d, bb + d
            else:
                d = n * 0.35
                r, g, b = br + d, bg + d, bb + d
            idx = (y * size + x) * 4
            pixels[idx] = max(0.0, min(1.0, r))
            pixels[idx + 1] = max(0.0, min(1.0, g))
            pixels[idx + 2] = max(0.0, min(1.0, b))
            pixels[idx + 3] = 1.0
    img.pixels.foreach_set(pixels)
    img.pack()
    return img


def make_material(name, base_rgb, roughness=0.68, metallic=0.05, emission_rgb=None, emission_strength=0.0, mode="sinew", seed=1):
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
        "crimson_flesh": make_material("Mat_CrimsonFlesh", (0.36, 0.09, 0.11), roughness=0.62, metallic=0.05, mode="sinew", seed=51),
        "blood_dark": make_material("Mat_DriedBlood", (0.21, 0.05, 0.07), roughness=0.70, metallic=0.08, mode="sinew", seed=52),
        "ash_black": make_material("Mat_AshBlack", (0.07, 0.06, 0.07), roughness=0.78, metallic=0.12, mode="ash", seed=53),
        "bone_claw": make_material("Mat_BoneClaw", (0.52, 0.45, 0.42), roughness=0.45, metallic=0.15, mode="ash", seed=54),
        "crimson_glow": make_material("Mat_CrimsonGlow", (0.95, 0.12, 0.18), roughness=0.2, metallic=0.0, emission_rgb=(1.0, 0.12, 0.18), emission_strength=4.5, mode="flat", seed=55),
    }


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


def oval_ring(center, rx, ry, segs=8, front_scale=1.0, back_scale=1.0):
    pts = []
    for i in range(segs):
        a = (2.0 * math.pi * i) / segs
        cx = math.cos(a) * rx
        cy = math.sin(a) * ry
        cy *= front_scale if cy < 0 else back_scale
        pts.append(Vector((center[0] + cx, center[1] + cy, center[2])))
    return pts


def add_chain(bm, points, radii, segs=6, mat_idx=0):
    rings = []
    n_pts = len(points)
    for idx, p in enumerate(points):
        if idx == 0:
            tangent = (points[1] - points[0]).normalized()
        elif idx == n_pts - 1:
            tangent = (points[-1] - points[-2]).normalized()
        else:
            t1 = (points[idx] - points[idx - 1]).normalized()
            t2 = (points[idx + 1] - points[idx]).normalized()
            tangent = (t1 + t2)
            tangent = tangent.normalized() if tangent.length > 1e-4 else t2
        ref = Vector((0, 1, 0)) if abs(tangent.y) < 0.88 else Vector((1, 0, 0))
        x_dir = ref.cross(tangent).normalized()
        y_dir = tangent.cross(x_dir).normalized()
        rx, ry = radii[idx]
        ring = []
        for s in range(segs):
            a = (2.0 * math.pi * s) / segs + math.pi / segs
            ring.append(p + x_dir * (math.cos(a) * rx) + y_dir * (math.sin(a) * ry))
        rings.append(ring)
    add_loft(bm, rings, mat_idx=mat_idx, cap_start=True, cap_end=True)


def add_spike(bm, base_pos, tip_pos, base_r=0.025, segs=4, mat_idx=0):
    axis = tip_pos - base_pos
    if axis.length < 1e-5:
        return
    z_dir = axis.normalized()
    ref = Vector((0, 1, 0)) if abs(z_dir.y) < 0.9 else Vector((1, 0, 0))
    x_dir = ref.cross(z_dir).normalized()
    y_dir = z_dir.cross(x_dir).normalized()
    base_v = [bm.verts.new(base_pos + (x_dir * math.cos(2 * math.pi * i / segs) + y_dir * math.sin(2 * math.pi * i / segs)) * base_r) for i in range(segs)]
    tip_v = bm.verts.new(tip_pos)
    for i in range(segs):
        inext = (i + 1) % segs
        try:
            f = bm.faces.new((base_v[i], base_v[inext], tip_v))
            f.material_index = mat_idx
        except ValueError:
            pass
    try:
        fb = bm.faces.new(list(reversed(base_v)))
        fb.material_index = mat_idx
    except ValueError:
        pass


def finalize_mesh(name, bm, mat_list, col, bevel_w=0.0):
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    if bevel_w > 0.0:
        edges = [e for e in bm.edges if len(e.link_faces) == 2 and e.calc_face_angle(0.0) > math.radians(55)]
        if edges:
            bmesh.ops.bevel(bm, geom=edges, offset=bevel_w, segments=1, affect="EDGES", clamp_overlap=True)
    bmesh.ops.triangulate(bm, faces=bm.faces)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)

    mesh = bpy.data.meshes.new(name)
    bm.to_mesh(mesh)
    bm.free()
    for poly in mesh.polygons:
        poly.use_smooth = False

    obj = bpy.data.objects.new(name, mesh)
    col.objects.link(obj)
    for m in mat_list:
        obj.data.materials.append(m)

    bpy.context.view_layer.objects.active = obj
    obj.select_set(True)
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.smart_project(angle_limit=math.radians(66), island_margin=0.02)
    bpy.ops.object.mode_set(mode="OBJECT")
    obj.select_set(False)
    return obj


# =============================================================================
# PART BUILDERS (Built at ~3.40 m, Z = 0 ground, Front = -Y)
# =============================================================================

def build_head(mats, col):
    bm = bmesh.new()
    mat_list = [mats["crimson_flesh"], mats["blood_dark"], mats["ash_black"], mats["crimson_glow"]]

    # Slender demonic feminine head + veiled brow
    rings = [
        oval_ring((0, 0.00, 2.55), 0.075, 0.080, segs=8),
        oval_ring((0, -0.02, 2.66), 0.095, 0.115, segs=8, front_scale=1.12),
        oval_ring((0, -0.02, 2.78), 0.130, 0.145, segs=8),
        oval_ring((0, 0.00, 2.91), 0.135, 0.150, segs=8),
        oval_ring((0, 0.02, 2.99), 0.080, 0.095, segs=8),
    ]
    add_loft(bm, rings, mat_idx=0)

    # Glowing crimson eye slits peeking under organic tendrils
    for sx in (-0.048, 0.048):
        e_rings = [
            oval_ring((sx, -0.140, 2.81), 0.020, 0.009, segs=5),
            oval_ring((sx, -0.154, 2.82), 0.024, 0.011, segs=5),
            oval_ring((sx, -0.140, 2.83), 0.018, 0.009, segs=5),
        ]
        add_loft(bm, e_rings, mat_idx=3)

    # Iconic curved organic horn crown arching over head (like reference!)
    crown_pts = [
        Vector((-0.11, -0.03, 2.92)),
        Vector((-0.15, -0.01, 3.12)),
        Vector((-0.09, 0.02, 3.29)),
        Vector((0.00, 0.03, 3.36)),
        Vector((0.09, 0.02, 3.29)),
        Vector((0.15, -0.01, 3.12)),
        Vector((0.11, -0.03, 2.92)),
    ]
    crown_rads = [(0.042, 0.045), (0.040, 0.042), (0.036, 0.038), (0.032, 0.034), (0.036, 0.038), (0.040, 0.042), (0.042, 0.045)]
    add_chain(bm, crown_pts, crown_rads, segs=6, mat_idx=1)

    # Flowing ash-black tendrils/hair cascading behind head
    for i in range(7):
        a = math.radians(-85 + i * 28.3)
        sx, sy = math.sin(a), math.cos(a)
        add_chain(
            bm,
            [
                Vector((sx * 0.13, sy * 0.14 + 0.03, 2.92)),
                Vector((sx * 0.19, sy * 0.19 + 0.06, 2.55)),
                Vector((sx * 0.22, sy * 0.18 + 0.08, 2.18)),
            ],
            [(0.040, 0.035), (0.045, 0.032), (0.012, 0.010)],
            segs=4,
            mat_idx=2,
        )

    return finalize_mesh("Head", bm, mat_list, col, bevel_w=0.004)


def build_upper_torso(mats, col):
    bm = bmesh.new()
    mat_list = [mats["crimson_flesh"], mats["blood_dark"]]

    # Sculpted slender demonic feminine torso (narrow waist, defined ribs/bust, flared shoulders)
    rings = [
        oval_ring((0, 0.00, 1.82), 0.145, 0.125, segs=10),                     # narrow sculpted waist
        oval_ring((0, -0.01, 2.02), 0.185, 0.150, segs=10),                    # ribcage
        oval_ring((0, -0.03, 2.24), 0.245, 0.185, segs=10, front_scale=1.18),  # chest
        oval_ring((0, -0.01, 2.44), 0.285, 0.165, segs=10),                    # shoulders
        oval_ring((0, 0.00, 2.57), 0.095, 0.095, segs=10),                     # neck base
    ]
    add_loft(bm, rings, mat_idx=0)
    # Shoulder bone spurs
    for s in (-1, 1):
        add_spike(bm, Vector((s * 0.24, 0.0, 2.46)), Vector((s * 0.34, 0.02, 2.58)), base_r=0.028, segs=4, mat_idx=1)
    return finalize_mesh("UpperTorso", bm, mat_list, col, bevel_w=0.005)


def build_lower_torso(mats, col):
    """Hips + iconic twin lateral clawed appendages sweeping outward & down."""
    bm = bmesh.new()
    mat_list = [mats["crimson_flesh"], mats["blood_dark"], mats["ash_black"], mats["bone_claw"]]

    hip_rings = [
        oval_ring((0, 0.00, 1.48), 0.245, 0.195, segs=10),
        oval_ring((0, 0.00, 1.66), 0.265, 0.205, segs=10),
        oval_ring((0, 0.00, 1.84), 0.165, 0.135, segs=10),
    ]
    add_loft(bm, hip_rings, mat_idx=0)

    # Dark sinew center sash
    sash_rings = [
        oval_ring((0, -0.175, 1.48), 0.065, 0.035, segs=6),
        oval_ring((0, -0.180, 1.72), 0.085, 0.040, segs=6),
        oval_ring((0, -0.135, 1.92), 0.055, 0.030, segs=6),
    ]
    add_loft(bm, sash_rings, mat_idx=2)

    # Twin sweeping lateral clawed hip appendages (iconic silhouette from reference!)
    for s in (-1, 1):
        # Main outer scythe-claw limb
        pts1 = [
            Vector((s * 0.22, 0.02, 1.68)),
            Vector((s * 0.56, 0.04, 1.62)),
            Vector((s * 0.78, 0.00, 1.24)),
            Vector((s * 0.88, -0.05, 0.78)),
            Vector((s * 0.94, -0.08, 0.45)),
        ]
        rads1 = [(0.095, 0.085), (0.088, 0.078), (0.065, 0.058), (0.038, 0.035), (0.008, 0.008)]
        add_chain(bm, pts1, rads1, segs=6, mat_idx=1)
        # Ivory bone claw tip
        add_spike(bm, pts1[3], pts1[4] + Vector((s * 0.03, -0.04, -0.12)), base_r=0.025, segs=4, mat_idx=3)

        # Secondary inner curved claw spur
        pts2 = [
            Vector((s * 0.48, 0.03, 1.56)),
            Vector((s * 0.62, -0.02, 1.18)),
            Vector((s * 0.68, -0.06, 0.74)),
        ]
        add_chain(bm, pts2, [(0.052, 0.048), (0.036, 0.032), (0.008, 0.008)], segs=5, mat_idx=2)
        add_spike(bm, pts2[1], pts2[2] + Vector((0, -0.03, -0.10)), base_r=0.020, segs=4, mat_idx=3)

    return finalize_mesh("LowerTorso", bm, mat_list, col, bevel_w=0.005)


def build_upper_arm(name, side, mats, col):
    bm = bmesh.new()
    mat_list = [mats["crimson_flesh"], mats["blood_dark"]]
    pts = [
        Vector((side * 0.27, 0.00, 2.38)),
        Vector((side * 0.52, -0.02, 2.26)),
        Vector((side * 0.74, -0.04, 2.18)),
    ]
    add_chain(bm, pts, [(0.078, 0.074), (0.062, 0.058), (0.050, 0.048)], segs=6, mat_idx=0)
    return finalize_mesh(name, bm, mat_list, col, bevel_w=0.003)


def build_lower_arm(name, side, mats, col):
    bm = bmesh.new()
    mat_list = [mats["crimson_flesh"], mats["ash_black"], mats["bone_claw"]]
    pts = [
        Vector((side * 0.74, -0.04, 2.18)),
        Vector((side * 0.96, -0.08, 2.16)),
        Vector((side * 1.12, -0.10, 2.22)),
    ]
    add_chain(bm, pts, [(0.050, 0.048), (0.042, 0.040), (0.036, 0.026)], segs=6, mat_idx=1)
    # 4 elongated clawed fingers fanning outward
    hand = pts[2]
    for fi, z_off in enumerate((-0.025, -0.008, 0.010, 0.028)):
        fb = hand + Vector((0, 0, z_off))
        ft = fb + Vector((side * 0.16, -0.04, 0.04 + z_off * 1.5))
        add_spike(bm, fb, ft, base_r=0.011, segs=4, mat_idx=2)
    return finalize_mesh(name, bm, mat_list, col, bevel_w=0.003)


def build_mid_arm(name, side, mats, col):
    """Lower secondary pair of clawed arms emerging below main shoulders."""
    bm = bmesh.new()
    mat_list = [mats["blood_dark"], mats["ash_black"], mats["bone_claw"]]
    pts = [
        Vector((side * 0.24, -0.02, 2.16)),
        Vector((side * 0.48, -0.06, 1.98)),
        Vector((side * 0.78, -0.10, 1.92)),
        Vector((side * 0.94, -0.12, 1.98)),
    ]
    add_chain(bm, pts, [(0.062, 0.058), (0.050, 0.048), (0.040, 0.038), (0.032, 0.024)], segs=6, mat_idx=0)
    hand = pts[3]
    for z_off in (-0.018, 0.0, 0.018):
        add_spike(bm, hand + Vector((0, 0, z_off)), hand + Vector((side * 0.14, -0.04, 0.03 + z_off)), base_r=0.010, segs=4, mat_idx=2)
    return finalize_mesh(name, bm, mat_list, col, bevel_w=0.003)


def build_upper_leg(name, side, mats, col):
    bm = bmesh.new()
    mat_list = [mats["crimson_flesh"], mats["blood_dark"]]
    pts = [
        Vector((side * 0.14, 0.00, 1.54)),
        Vector((side * 0.16, -0.02, 1.18)),
        Vector((side * 0.15, -0.03, 0.84)),
    ]
    add_chain(bm, pts, [(0.115, 0.120), (0.095, 0.100), (0.070, 0.074)], segs=7, mat_idx=0)
    return finalize_mesh(name, bm, mat_list, col, bevel_w=0.004)


def build_lower_leg(name, side, mats, col):
    bm = bmesh.new()
    mat_list = [mats["crimson_flesh"], mats["ash_black"], mats["bone_claw"]]
    pts = [
        Vector((side * 0.15, -0.03, 0.84)),
        Vector((side * 0.15, 0.01, 0.44)),
        Vector((side * 0.15, -0.02, 0.12)),
        Vector((side * 0.15, -0.06, 0.00)),
    ]
    add_chain(bm, pts, [(0.072, 0.076), (0.056, 0.060), (0.042, 0.048), (0.036, 0.072)], segs=7, mat_idx=1)
    # Iconic demonic heel spur (like reference!)
    add_spike(bm, Vector((side * 0.15, 0.04, 0.22)), Vector((side * 0.15, 0.18, 0.30)), base_r=0.024, segs=4, mat_idx=2)
    return finalize_mesh(name, bm, mat_list, col, bevel_w=0.003)


# --- ARTICULATED 3-SEGMENT WHIP TAIL (Tail_1, Tail_2, Tail_3) ---

def build_tail_segment(name, pts, rads, add_whip_tips, mats, col):
    bm = bmesh.new()
    mat_list = [mats["blood_dark"], mats["ash_black"], mats["crimson_glow"]]
    add_chain(bm, pts, rads, segs=6, mat_idx=0)
    if add_whip_tips:
        end_p = pts[-1]
        add_spike(bm, end_p, end_p + Vector((0.35, 0.55, 0.12)), base_r=0.026, segs=4, mat_idx=1)
        add_spike(bm, end_p, end_p + Vector((-0.18, 0.48, 0.06)), base_r=0.020, segs=4, mat_idx=2)
    return finalize_mesh(name, bm, mat_list, col, bevel_w=0.003)


def build_all():
    clear_scene()
    col = bpy.data.collections.new("MiniBoss_Crimson")
    bpy.context.scene.collection.children.link(col)
    mats = build_materials()

    objs = [
        build_head(mats, col),
        build_upper_torso(mats, col),
        build_lower_torso(mats, col),
        build_upper_arm("LeftUpperArm", 1.0, mats, col),
        build_lower_arm("LeftLowerArm", 1.0, mats, col),
        build_upper_arm("RightUpperArm", -1.0, mats, col),
        build_lower_arm("RightLowerArm", -1.0, mats, col),
        build_mid_arm("MidArm_L", 1.0, mats, col),
        build_mid_arm("MidArm_R", -1.0, mats, col),
        build_upper_leg("LeftUpperLeg", 1.0, mats, col),
        build_lower_leg("LeftLowerLeg", 1.0, mats, col),
        build_upper_leg("RightUpperLeg", -1.0, mats, col),
        build_lower_leg("RightLowerLeg", -1.0, mats, col),
        # 3 articulated tail segments falling to ground & sweeping backward for whip attacks
        build_tail_segment(
            "Tail_1",
            [Vector((0.0, 0.18, 1.56)), Vector((0.02, 0.34, 1.15)), Vector((0.06, 0.48, 0.72))],
            [(0.115, 0.095), (0.095, 0.080), (0.078, 0.065)],
            False, mats, col,
        ),
        build_tail_segment(
            "Tail_2",
            [Vector((0.06, 0.48, 0.72)), Vector((0.14, 0.72, 0.32)), Vector((0.26, 1.06, 0.14))],
            [(0.078, 0.065), (0.062, 0.052), (0.048, 0.040)],
            False, mats, col,
        ),
        build_tail_segment(
            "Tail_3",
            [Vector((0.26, 1.06, 0.14)), Vector((0.46, 1.48, 0.12)), Vector((0.72, 1.92, 0.18))],
            [(0.048, 0.040), (0.032, 0.026), (0.016, 0.014)],
            True, mats, col,
        ),
    ]

    # Normalize exact grounding Z = 0 and height = 3.40 m
    all_z = [(o.matrix_world @ v.co).z for o in objs for v in o.data.vertices]
    min_z, max_z = min(all_z), max(all_z)
    scale_f = 3.40 / (max_z - min_z) if (max_z - min_z) > 0.01 else 1.0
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
    preview_dir = os.path.join(WORKSPACE, "assets", "previews")
    os.makedirs(preview_dir, exist_ok=True)
    scene = bpy.context.scene
    scene.render.engine = "BLENDER_EEVEE"
    scene.render.resolution_x = 680
    scene.render.resolution_y = 680

    world = bpy.data.worlds.new("CrimsonQAWorld")
    scene.world = world
    world.use_nodes = True
    bg = world.node_tree.nodes.get("Background")
    if bg:
        bg.inputs["Color"].default_value = (0.12, 0.11, 0.13, 1.0)
        bg.inputs["Strength"].default_value = 0.8

    def add_light(name, loc, energy, color=(1, 1, 1)):
        ld = bpy.data.lights.new(name, type="POINT")
        ld.energy = energy
        ld.color = color
        lo = bpy.data.objects.new(name, ld)
        lo.location = loc
        scene.collection.objects.link(lo)

    add_light("Key", (-2.6, -4.4, 4.0), 420, (1.0, 0.92, 0.88))
    add_light("Fill", (3.2, -3.2, 2.4), 220, (0.85, 0.75, 0.88))
    add_light("Rim", (0.5, 3.6, 3.2), 380, (1.0, 0.25, 0.25))

    cam_data = bpy.data.cameras.new("CrimsonQACam")
    cam_data.lens = 45
    cam_obj = bpy.data.objects.new("CrimsonQACam", cam_data)
    scene.collection.objects.link(cam_obj)
    scene.camera = cam_obj

    target = Vector((0.0, 0.2, 1.70))
    views = {
        "miniboss_crimson_front.png": Vector((0.0, -5.4, 1.85)),
        "miniboss_crimson_3q.png": Vector((-4.2, -3.8, 2.15)),
    }
    paths = []
    for fname, loc in views.items():
        cam_obj.location = loc
        direction = (target - loc).normalized()
        cam_obj.rotation_euler = direction.to_track_quat("-Z", "Y").to_euler()
        out_path = os.path.join(preview_dir, fname)
        scene.render.filepath = out_path
        bpy.ops.render.render(write_still=True)
        paths.append(out_path)
    return paths


if __name__ == "__main__":
    res = build_all()
    res["qa_renders"] = render_qa_views()
    print("MINIBOSS_CRIMSON_RESULT:", res)
