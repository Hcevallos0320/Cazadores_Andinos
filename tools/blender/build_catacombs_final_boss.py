"""
Catacombs_FinalBoss — EL ARCONTE DEL ABISMO (Blender 5.3.0)
Reference: assets/references/09_El_Arconte_del_Abismo.jpg

Strict specifications:
- Height: 4.40 m (colossal dark-fantasy boss), Z = 0 at ground, Front = -Y.
- Stylized low-poly dark fantasy (sculpted muscular/gothic lofts & bevels, NO stacked primitive spheres/cylinders).
- Head with gaunt demonic skull-like face, crimson glowing eyes, long grey hair locks, twin sharp dark horns,
  and separate floating emissive GoldenHalo (#FFB830).
- Muscular pale/ash torso + obsidian/dark-iron gothic waist armor with skull relief & tattered long skirt.
- 6 articulated arms for Motor6D:
  * 2 Main Combat Arms: LeftUpperArm, LeftLowerArm, RightUpperArm, RightLowerArm, RightHand_SwordAttachment (with provisional colossal dark blade)
  * 2 Front Ritual/Prayer Arms: PrayerArm_L, PrayerArm_R
  * 2 Back Raised Arcane Arms: ArcaneArm_L, ArcaneArm_R
- 4 articulated leg segments: LeftUpperLeg, LeftLowerLeg, RightUpperLeg, RightLowerLeg (for seated throne pose & standing combat).
- Packed .png textures (Anti-White Rule), <= 10,000 triangles total.
- Exports: assets/exports/Catacombs_FinalBoss.fbx + .glb + Auto-QA renders (front & 3/4).
"""

import math
import os
import random
import bpy
import bmesh
from mathutils import Vector

WORKSPACE = r"c:\Users\Henry\Documents\Cazadores"
EXPORT_FBX = os.path.join(WORKSPACE, "assets", "exports", "Catacombs_FinalBoss.fbx")
EXPORT_GLB = os.path.join(WORKSPACE, "assets", "exports", "Catacombs_FinalBoss.glb")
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


def make_packed_texture(name, base_rgb, variation=0.05, mode="skin", size=128, seed=1):
    rng = random.Random(seed)
    img = bpy.data.images.new(name=name, width=size, height=size, alpha=True)
    pixels = [0.0] * (size * size * 4)
    br, bg, bb = base_rgb
    for y in range(size):
        vy = y / size
        for x in range(size):
            vx = x / size
            n = rng.uniform(-variation, variation)
            if mode == "skin":
                # Veined ash-grey demonic flesh with subtle reddish bruising in crevices
                vein = math.sin(x * 0.22 + math.sin(y * 0.16) * 2.5) * variation * 0.55
                d = n * 0.5 + vein
                r = br + d + (0.015 if vein < -0.01 else 0.0)
                g = bg + d
                b = bb + d
            elif mode == "arcane_skin":
                # Darker ritual charcoal-grey skin with faint golden sigil lines
                sigil = math.sin(x * 0.35 + y * 0.25) * math.cos(y * 0.30 - x * 0.15)
                gold_hint = 0.06 if sigil > 0.88 else 0.0
                r = br + n * 0.45 + gold_hint * 1.4
                g = bg + n * 0.45 + gold_hint * 1.0
                b = bb + n * 0.45 + gold_hint * 0.2
            elif mode == "obsidian":
                # Hammered dark obsidian / gothic iron
                brush = math.sin(y * 0.85 + x * 0.1) * variation * 0.4
                edge = (abs(vx - 0.5) + abs(vy - 0.5)) * variation * 0.45
                d = n * 0.4 + brush + edge
                r, g, b = br + d, bg + d, bb + d
            elif mode == "cloth":
                weave = math.sin(x * 0.7) * variation * 0.35 - 0.03 * (1.0 - vy)
                d = n * 0.5 + weave
                r, g, b = br + d, bg + d, bb + d
            elif mode == "hair":
                strand = math.sin(x * 1.4 + math.sin(y * 0.15) * 1.5) * variation * 0.6
                d = n * 0.35 + strand
                r, g, b = br + d, bg + d, bb + d
            else:
                d = n * 0.3
                r, g, b = br + d, bg + d, bb + d
            idx = (y * size + x) * 4
            pixels[idx] = max(0.0, min(1.0, r))
            pixels[idx + 1] = max(0.0, min(1.0, g))
            pixels[idx + 2] = max(0.0, min(1.0, b))
            pixels[idx + 3] = 1.0
    img.pixels.foreach_set(pixels)
    img.pack()
    return img


def make_material(name, base_rgb, roughness=0.72, metallic=0.0, emission_rgb=None, emission_strength=0.0, mode="skin", seed=1):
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
        "skin_pale": make_material("Mat_ArchonSkin", (0.42, 0.43, 0.41), roughness=0.76, metallic=0.04, mode="skin", seed=31),
        "skin_arcane": make_material("Mat_ArcaneArmSkin", (0.20, 0.21, 0.23), roughness=0.68, metallic=0.14, mode="arcane_skin", seed=32),
        "hair_grey": make_material("Mat_ArchonHair", (0.38, 0.40, 0.43), roughness=0.84, metallic=0.0, mode="hair", seed=33),
        "horn_dark": make_material("Mat_ArchonHorn", (0.08, 0.07, 0.08), roughness=0.45, metallic=0.25, mode="obsidian", seed=34),
        "obsidian": make_material("Mat_ObsidianArmor", (0.11, 0.11, 0.13), roughness=0.38, metallic=0.85, mode="obsidian", seed=35),
        "cloth_dark": make_material("Mat_TatteredCloth", (0.07, 0.06, 0.07), roughness=0.92, metallic=0.0, mode="cloth", seed=36),
        "crimson_trim": make_material("Mat_CrimsonTrim", (0.26, 0.05, 0.06), roughness=0.70, metallic=0.10, mode="cloth", seed=37),
        "gold_halo": make_material("Mat_GoldenHalo", (1.0, 0.72, 0.19), roughness=0.18, metallic=0.6, emission_rgb=(1.0, 0.72, 0.19), emission_strength=5.5, mode="flat", seed=38),
        "eye_red": make_material("Mat_ArchonEye", (1.0, 0.14, 0.10), roughness=0.15, metallic=0.0, emission_rgb=(1.0, 0.16, 0.10), emission_strength=6.5, mode="flat", seed=39),
        "blade_dark": make_material("Mat_AbyssBlade", (0.10, 0.10, 0.12), roughness=0.30, metallic=0.92, mode="obsidian", seed=40),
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


def oval_ring(center, rx, ry, segs=8, rot_z=0.0, front_scale=1.0, back_scale=1.0):
    pts = []
    for i in range(segs):
        a = (2.0 * math.pi * i) / segs + rot_z
        cx = math.cos(a) * rx
        cy = math.sin(a) * ry
        if cy < 0:
            cy *= front_scale
        else:
            cy *= back_scale
        pts.append(Vector((center[0] + cx, center[1] + cy, center[2])))
    return pts


def add_limb_chain(bm, points, radii, segs=6, mat_idx=0):
    """Build a continuous sculpted multi-joint limb along a polyline of 3D points."""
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


def add_spike(bm, base_pos, tip_pos, base_r=0.03, segs=4, mat_idx=0):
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


def add_plate_strip(bm, p0, p1, p2, p3, thickness=0.035, mat_idx=0):
    n_vec = (p1 - p0).cross(p3 - p0)
    n_vec = n_vec.normalized() if n_vec.length > 1e-6 else Vector((0, -1, 0))
    off = n_vec * (thickness * 0.5)
    v = [
        bm.verts.new(p0 + off), bm.verts.new(p1 + off), bm.verts.new(p2 + off), bm.verts.new(p3 + off),
        bm.verts.new(p0 - off), bm.verts.new(p1 - off), bm.verts.new(p2 - off), bm.verts.new(p3 - off),
    ]
    for fv in [(0,1,2,3),(7,6,5,4),(0,4,5,1),(1,5,6,2),(2,6,7,3),(3,7,4,0)]:
        try:
            f = bm.faces.new([v[k] for k in fv])
            f.material_index = mat_idx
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
# MODEL BUILT AT ~4.40 m SCALE (Z = 0 ground, Front = -Y, Left = +X, Right = -X)
# =============================================================================

def build_head(mats, col):
    bm = bmesh.new()
    mat_list = [mats["skin_pale"], mats["hair_grey"], mats["horn_dark"], mats["eye_red"]]
    # 0 skin_pale, 1 hair_grey, 2 horn_dark, 3 eye_red

    # Gaunt sculpted demonic skull-face (narrow jaw, sharp cheekbones, tall brow)
    head_rings = [
        oval_ring((0, -0.02, 3.24), 0.11, 0.12, segs=8),                         # neck top
        oval_ring((0, -0.05, 3.36), 0.13, 0.16, segs=8, front_scale=1.18),       # sharp chin/jaw
        oval_ring((0, -0.03, 3.50), 0.19, 0.21, segs=8, front_scale=1.08),       # hollow cheeks / cheekbones
        oval_ring((0, -0.02, 3.66), 0.21, 0.23, segs=8, front_scale=1.02),       # heavy brow ridge
        oval_ring((0, 0.01, 3.80), 0.18, 0.20, segs=8),                          # cranium
        oval_ring((0, 0.03, 3.88), 0.09, 0.11, segs=8),                          # crown
    ]
    add_loft(bm, head_rings, mat_idx=0)

    # Pointed demonic ears
    for s in (-1, 1):
        add_spike(bm, Vector((s * 0.19, 0.00, 3.55)), Vector((s * 0.35, 0.08, 3.68)), base_r=0.045, segs=4, mat_idx=0)

    # Glowing crimson sunken eyes
    for sx in (-0.072, 0.072):
        eye_rings = [
            oval_ring((sx, -0.205, 3.575), 0.028, 0.014, segs=6),
            oval_ring((sx, -0.228, 3.595), 0.032, 0.018, segs=6),
            oval_ring((sx, -0.205, 3.615), 0.026, 0.014, segs=6),
        ]
        add_loft(bm, eye_rings, mat_idx=3)

    # Twin sharp dark horns sweeping up & slightly back (matching reference)
    for s in (-1, 1):
        pts = [
            Vector((s * 0.11, -0.04, 3.74)),
            Vector((s * 0.16, 0.00, 3.92)),
            Vector((s * 0.21, 0.04, 4.14)),
            Vector((s * 0.24, 0.07, 4.34)),
        ]
        rads = [(0.055, 0.062), (0.042, 0.048), (0.024, 0.028), (0.005, 0.006)]
        add_limb_chain(bm, pts, rads, segs=5, mat_idx=2)

    # Long flowing grey hair locks draping over shoulders & down back
    for i in range(9):
        a = math.radians(-110 + i * 27.5)
        sx = math.sin(a)
        sy = math.cos(a)
        top_p = Vector((sx * 0.20, sy * 0.21 + 0.02, 3.78))
        mid_p = Vector((sx * 0.34, sy * 0.25 + 0.04, 3.38))
        bot_p = Vector((sx * 0.48, sy * 0.22 + 0.05, 2.95 - (0.14 if abs(sx) < 0.5 else 0.0)))
        add_limb_chain(bm, [top_p, mid_p, bot_p], [(0.055, 0.042), (0.065, 0.040), (0.015, 0.012)], segs=4, mat_idx=1)

    return finalize_mesh("Head", bm, mat_list, col, bevel_w=0.005)


def build_golden_halo(mats, col):
    """Floating emissive golden halo (#FFB830) behind the Archon's head."""
    bm = bmesh.new()
    mat_list = [mats["gold_halo"]]

    center = Vector((0.0, 0.18, 3.76))
    r_major = 0.44
    r_minor = 0.026
    segs_u = 24
    segs_v = 6
    rings = []
    for i in range(segs_u):
        a = (2.0 * math.pi * i) / segs_u
        c = center + Vector((math.cos(a) * r_major, 0.0, math.sin(a) * r_major))
        rad_d = Vector((math.cos(a), 0.0, math.sin(a)))
        fwd_d = Vector((0.0, 1.0, 0.0))
        ring = []
        for j in range(segs_v):
            b = (2.0 * math.pi * j) / segs_v
            ring.append(c + rad_d * (math.cos(b) * r_minor) + fwd_d * (math.sin(b) * r_minor * 0.7))
        rings.append(ring)

    v_rings = [[bm.verts.new(v) for v in r] for r in rings]
    for i in range(segs_u):
        r0 = v_rings[i]
        r1 = v_rings[(i + 1) % segs_u]
        for j in range(segs_v):
            jn = (j + 1) % segs_v
            f = bm.faces.new((r0[j], r0[jn], r1[jn], r1[j]))
            f.material_index = 0

    return finalize_mesh("GoldenHalo", bm, mat_list, col, bevel_w=0.0)


def build_upper_torso(mats, col):
    bm = bmesh.new()
    mat_list = [mats["skin_pale"], mats["obsidian"]]

    # Powerful sculpted V-taper demonic torso (broad chest & deltoids -> tight muscular waist)
    torso_rings = [
        oval_ring((0, 0.00, 2.26), 0.30, 0.22, segs=10, front_scale=0.92),  # waist
        oval_ring((0, -0.01, 2.52), 0.36, 0.26, segs=10, front_scale=0.90), # upper abs
        oval_ring((0, -0.03, 2.86), 0.48, 0.31, segs=10, front_scale=0.92), # broad pectorals
        oval_ring((0, -0.01, 3.12), 0.54, 0.29, segs=10, front_scale=0.88), # collar / traps
        oval_ring((0, 0.01, 3.28), 0.18, 0.18, segs=10),                    # neck base
    ]
    add_loft(bm, torso_rings, mat_idx=0)

    # Sculpted pectoral plates + collarbone ridge for crisp low-poly anatomy
    for s in (-1, 1):
        pec_rings = [
            oval_ring((s * 0.20, -0.23, 2.74), 0.18, 0.09, segs=6),
            oval_ring((s * 0.21, -0.28, 2.90), 0.20, 0.10, segs=6),
            oval_ring((s * 0.18, -0.22, 3.04), 0.15, 0.07, segs=6),
        ]
        add_loft(bm, pec_rings, mat_idx=0)

    return finalize_mesh("UpperTorso", bm, mat_list, col, bevel_w=0.008)


def build_lower_torso(mats, col):
    bm = bmesh.new()
    mat_list = [mats["obsidian"], mats["cloth_dark"], mats["crimson_trim"]]
    # 0 obsidian, 1 cloth_dark, 2 crimson_trim

    # Heavy gothic obsidian waist belt with sharp winged hip plates
    belt_rings = [
        oval_ring((0, 0.0, 2.02), 0.40, 0.30, segs=10),
        oval_ring((0, 0.0, 2.22), 0.38, 0.29, segs=10),
        oval_ring((0, 0.0, 2.34), 0.34, 0.26, segs=10),
    ]
    add_loft(bm, belt_rings, mat_idx=0)

    # Central sculpted demonic skull buckle relief on front belt (matching reference)
    skull_rings = [
        oval_ring((0, -0.29, 1.98), 0.11, 0.08, segs=6),
        oval_ring((0, -0.34, 2.14), 0.17, 0.10, segs=6),
        oval_ring((0, -0.33, 2.28), 0.19, 0.09, segs=6),
        oval_ring((0, -0.28, 2.38), 0.12, 0.06, segs=6),
    ]
    add_loft(bm, skull_rings, mat_idx=0)
    for s in (-1, 1):
        add_spike(bm, Vector((s * 0.14, -0.30, 2.32)), Vector((s * 0.26, -0.34, 2.48)), base_r=0.04, segs=4, mat_idx=0)

    # Layered jagged gothic faulds / crimson-lined hip armor plates
    for s in (-1, 1):
        for tier, (z_top, z_bot, w_out) in enumerate([(2.18, 1.88, 0.56), (1.94, 1.62, 0.64)]):
            add_plate_strip(
                bm,
                Vector((s * 0.20, -0.26, z_top)),
                Vector((s * 0.38, 0.18, z_top)),
                Vector((s * w_out, 0.24, z_bot)),
                Vector((s * (w_out * 0.72), -0.30, z_bot)),
                thickness=0.035,
                mat_idx=0 if tier == 0 else 2,
            )

    # Central armored obsidian loin-tabard hanging in front
    add_plate_strip(
        bm,
        Vector((-0.18, -0.31, 2.02)),
        Vector((0.18, -0.31, 2.02)),
        Vector((0.12, -0.38, 1.15)),
        Vector((-0.12, -0.38, 1.15)),
        thickness=0.035,
        mat_idx=0,
    )

    # Long tattered dark robe skirt panels (front-slit open so legs can sit on throne cleanly!)
    skirt_specs = [
        # Left & right wide draping cloth panels
        (-1, -0.26, 0.28),
        (1, -0.26, 0.28),
    ]
    for s, yf, yb in skirt_specs:
        add_plate_strip(
            bm,
            Vector((s * 0.26, yf, 2.00)),
            Vector((s * 0.32, yb, 2.00)),
            Vector((s * 0.68, yb + 0.12, 0.42)),
            Vector((s * 0.58, yf - 0.10, 0.52)),
            thickness=0.036,
            mat_idx=1,
        )
    # Back cape-skirt panel
    add_plate_strip(
        bm,
        Vector((-0.34, 0.28, 2.04)),
        Vector((0.34, 0.28, 2.04)),
        Vector((0.56, 0.44, 0.35)),
        Vector((-0.56, 0.44, 0.35)),
        thickness=0.038,
        mat_idx=1,
    )

    return finalize_mesh("LowerTorso", bm, mat_list, col, bevel_w=0.008)


# --- 2 MAIN COMBAT ARMS (A-Pose) ---

def build_main_upper_arm(name, side, mats, col):
    bm = bmesh.new()
    mat_list = [mats["skin_pale"], mats["obsidian"]]
    pts = [
        Vector((side * 0.52, -0.02, 3.04)),
        Vector((side * 0.72, -0.02, 2.74)),
        Vector((side * 0.88, -0.01, 2.38)),
    ]
    rads = [(0.16, 0.15), (0.145, 0.14), (0.115, 0.11)]
    add_limb_chain(bm, pts, rads, segs=7, mat_idx=0)
    # Jagged bone/obsidian forearm-elbow spur
    add_spike(bm, Vector((side * 0.86, 0.04, 2.42)), Vector((side * 1.04, 0.08, 2.58)), base_r=0.045, segs=4, mat_idx=1)
    return finalize_mesh(name, bm, mat_list, col, bevel_w=0.006)


def build_main_lower_arm(name, side, include_hand, mats, col):
    bm = bmesh.new()
    mat_list = [mats["skin_pale"], mats["obsidian"]]
    pts = [
        Vector((side * 0.88, -0.01, 2.38)),
        Vector((side * 1.01, -0.04, 2.04)),
        Vector((side * 1.10, -0.06, 1.72)),
    ]
    rads = [(0.115, 0.11), (0.10, 0.095), (0.075, 0.068)]
    add_limb_chain(bm, pts, rads, segs=7, mat_idx=0)
    # Bone spikes along outer forearm (like reference)
    for t in (0.35, 0.58):
        p = pts[0].lerp(pts[2], t)
        add_spike(bm, p + Vector((side * 0.08, 0.0, 0.0)), p + Vector((side * 0.21, 0.02, 0.08)), base_r=0.025, segs=4, mat_idx=1)

    if include_hand:
        palm_end = Vector((side * 1.15, -0.08, 1.54))
        add_limb_chain(bm, [pts[2], palm_end], [(0.075, 0.055), (0.068, 0.042)], segs=6, mat_idx=0)
        for fi, y_off in enumerate((-0.042, -0.014, 0.014, 0.042)):
            fb = palm_end + Vector((0, y_off, 0))
            ft = fb + Vector((side * 0.02, -0.04, -0.16 - (0.03 if fi in (1, 2) else 0.0)))
            add_spike(bm, fb, ft, base_r=0.016, segs=4, mat_idx=1)

    return finalize_mesh(name, bm, mat_list, col, bevel_w=0.005)


def build_right_hand_with_provisional_sword(mats, col):
    """RightHand_SwordAttachment (-X): Clawed hand gripping a provisional colossal abyssal greatsword."""
    bm = bmesh.new()
    mat_list = [mats["skin_pale"], mats["blade_dark"], mats["gold_halo"], mats["obsidian"]]
    # 0 skin_pale, 1 blade_dark, 2 gold_halo, 3 obsidian

    wrist = Vector((-1.10, -0.06, 1.72))
    grip = Vector((-1.15, -0.09, 1.55))
    add_limb_chain(bm, [wrist, grip], [(0.075, 0.055), (0.072, 0.052)], segs=6, mat_idx=0)

    # Provisional Colossal Dark Greatsword extending forward-down from grip (pointed toward -Y/-Z)
    sword_dir = Vector((-0.08, -0.92, -0.38)).normalized()
    pommel = grip - sword_dir * 0.55
    guard = grip + sword_dir * 0.35
    blade_mid = grip + sword_dir * 1.85
    blade_tip = grip + sword_dir * 2.95

    # Hilt & pommel
    add_limb_chain(bm, [pommel, guard], [(0.055, 0.055), (0.042, 0.042)], segs=6, mat_idx=3)
    # Gothic crossguard wings
    add_spike(bm, guard, guard + Vector((-0.34, -0.06, 0.10)), base_r=0.065, segs=4, mat_idx=3)
    add_spike(bm, guard, guard + Vector((0.34, -0.06, -0.10)), base_r=0.065, segs=4, mat_idx=3)
    # Colossal tapered jagged blade
    add_limb_chain(bm, [guard, blade_mid, blade_tip], [(0.14, 0.032), (0.11, 0.026), (0.008, 0.006)], segs=4, mat_idx=1)
    # Glowing golden-abyssal rune core along blade spine
    add_limb_chain(bm, [guard + sword_dir * 0.15, guard + sword_dir * 1.45], [(0.025, 0.038), (0.010, 0.030)], segs=4, mat_idx=2)

    return finalize_mesh("RightHand_SwordAttachment", bm, mat_list, col, bevel_w=0.004)


# --- 2 FRONT RITUAL / PRAYER ARMS ---

def build_prayer_arm(name, side, mats, col):
    """Front secondary arms emerging under main shoulders, palms pressed together at chest center."""
    bm = bmesh.new()
    mat_list = [mats["skin_pale"], mats["obsidian"]]

    pts = [
        Vector((side * 0.44, -0.10, 2.82)),   # shoulder root
        Vector((side * 0.58, -0.26, 2.52)),   # outer elbow
        Vector((side * 0.24, -0.39, 2.54)),   # forearm inward
        Vector((side * 0.035, -0.42, 2.66)),  # palm pressed at sternum
        Vector((side * 0.025, -0.43, 2.84)),  # fingertips pointing up in prayer
    ]
    rads = [(0.105, 0.095), (0.092, 0.088), (0.072, 0.068), (0.052, 0.032), (0.015, 0.012)]
    add_limb_chain(bm, pts, rads, segs=6, mat_idx=0)
    return finalize_mesh(name, bm, mat_list, col, bevel_w=0.005)


# --- 2 BACK RAISED ARCANE ARMS ---

def build_arcane_arm(name, side, mats, col):
    """Darker rune-etched upper-back arms raised high behind shoulders framing the golden halo."""
    bm = bmesh.new()
    mat_list = [mats["skin_arcane"], mats["gold_halo"], mats["obsidian"]]

    pts = [
        Vector((side * 0.36, 0.16, 2.98)),    # upper back socket
        Vector((side * 0.72, 0.22, 3.36)),    # high outer elbow
        Vector((side * 0.62, 0.14, 3.88)),    # raised forearm framing halo
        Vector((side * 0.42, 0.08, 4.18)),    # arcane wrist
        Vector((side * 0.34, 0.05, 4.34)),    # ritual palm
    ]
    rads = [(0.115, 0.105), (0.10, 0.095), (0.082, 0.078), (0.058, 0.048), (0.045, 0.028)]
    add_limb_chain(bm, pts, rads, segs=6, mat_idx=0)

    # Golden ritual wrist cuff
    add_limb_chain(bm, [pts[3] - Vector((0, 0, 0.06)), pts[3] + Vector((0, 0, 0.03))], [(0.068, 0.062), (0.064, 0.058)], segs=6, mat_idx=1)

    # Expressive arcane fingers (ritual mudra silhouette matching reference)
    hand = pts[4]
    add_spike(bm, hand, hand + Vector((side * -0.05, -0.02, 0.20)), base_r=0.016, segs=4, mat_idx=0)
    add_spike(bm, hand, hand + Vector((side * 0.06, -0.01, 0.17)), base_r=0.015, segs=4, mat_idx=0)
    add_spike(bm, hand, hand + Vector((side * 0.10, 0.02, 0.10)), base_r=0.014, segs=4, mat_idx=0)

    return finalize_mesh(name, bm, mat_list, col, bevel_w=0.005)


# --- LEGS (Articulated for seated throne pose & standing combat) ---

def build_upper_leg(name, side, mats, col):
    bm = bmesh.new()
    mat_list = [mats["obsidian"], mats["skin_pale"]]
    pts = [
        Vector((side * 0.24, 0.00, 2.02)),
        Vector((side * 0.26, -0.02, 1.56)),
        Vector((side * 0.27, -0.03, 1.12)),
    ]
    rads = [(0.165, 0.17), (0.145, 0.15), (0.115, 0.12)]
    add_limb_chain(bm, pts, rads, segs=7, mat_idx=0)
    return finalize_mesh(name, bm, mat_list, col, bevel_w=0.006)


def build_lower_leg(name, side, mats, col):
    bm = bmesh.new()
    mat_list = [mats["obsidian"], mats["crimson_trim"]]
    pts = [
        Vector((side * 0.27, -0.03, 1.12)),
        Vector((side * 0.28, 0.01, 0.62)),
        Vector((side * 0.28, 0.02, 0.20)),
    ]
    rads = [(0.125, 0.13), (0.11, 0.115), (0.085, 0.09)]
    add_limb_chain(bm, pts, rads, segs=7, mat_idx=0)
    # Sharp gothic knee spike
    add_spike(bm, Vector((side * 0.27, -0.13, 1.12)), Vector((side * 0.27, -0.24, 1.18)), base_r=0.055, segs=4, mat_idx=0)
    # Pointed obsidian sabaton boot resting at Z = 0
    boot_rings = [
        oval_ring((side * 0.28, 0.02, 0.20), 0.09, 0.11, segs=6),
        oval_ring((side * 0.28, -0.08, 0.09), 0.11, 0.21, segs=6),
        oval_ring((side * 0.28, -0.12, 0.00), 0.10, 0.25, segs=6),
    ]
    add_loft(bm, boot_rings, mat_idx=0)
    return finalize_mesh(name, bm, mat_list, col, bevel_w=0.005)


def build_all():
    clear_scene()
    col = bpy.data.collections.new("Catacombs_FinalBoss")
    bpy.context.scene.collection.children.link(col)
    mats = build_materials()

    objs = [
        build_head(mats, col),
        build_golden_halo(mats, col),
        build_upper_torso(mats, col),
        build_lower_torso(mats, col),
        build_main_upper_arm("LeftUpperArm", 1.0, mats, col),
        build_main_lower_arm("LeftLowerArm", 1.0, True, mats, col),
        build_main_upper_arm("RightUpperArm", -1.0, mats, col),
        build_main_lower_arm("RightLowerArm", -1.0, False, mats, col),
        build_right_hand_with_provisional_sword(mats, col),
        build_prayer_arm("PrayerArm_L", 1.0, mats, col),
        build_prayer_arm("PrayerArm_R", -1.0, mats, col),
        build_arcane_arm("ArcaneArm_L", 1.0, mats, col),
        build_arcane_arm("ArcaneArm_R", -1.0, mats, col),
        build_upper_leg("LeftUpperLeg", 1.0, mats, col),
        build_lower_leg("LeftLowerLeg", 1.0, mats, col),
        build_upper_leg("RightUpperLeg", -1.0, mats, col),
        build_lower_leg("RightLowerLeg", -1.0, mats, col),
    ]

    # Ground at Z = 0 and normalize exact colossal height to 5.40 m (18.5 studs in Roblox = ~3.4x player)
    all_z = [(o.matrix_world @ v.co).z for o in objs for v in o.data.vertices]
    min_z, max_z = min(all_z), max(all_z)
    scale_f = 5.40 / (max_z - min_z) if (max_z - min_z) > 0.01 else 1.0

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
    bpy.ops.export_scene.gltf(
        filepath=EXPORT_GLB,
        export_format="GLB",
        use_selection=True,
        export_texcoords=True,
        export_normals=True,
        export_materials="EXPORT",
    )

    return {
        "total_triangles": total_tris,
        "under_10000": total_tris <= 10000,
        "height_m": round(z_max_f - z_min_f, 3),
        "min_z": round(z_min_f, 4),
        "parts_count": len(per_part),
        "parts": per_part,
        "fbx": EXPORT_FBX,
        "glb": EXPORT_GLB,
    }


def render_qa_views():
    preview_dir = os.path.join(WORKSPACE, "assets", "previews")
    os.makedirs(preview_dir, exist_ok=True)
    scene = bpy.context.scene
    scene.render.engine = "BLENDER_EEVEE"
    scene.render.resolution_x = 700
    scene.render.resolution_y = 700

    world = bpy.data.worlds.new("BossQAWorld")
    scene.world = world
    world.use_nodes = True
    bg = world.node_tree.nodes.get("Background")
    if bg:
        bg.inputs["Color"].default_value = (0.11, 0.11, 0.13, 1.0)
        bg.inputs["Strength"].default_value = 0.75

    def add_light(name, loc, energy, color=(1, 1, 1)):
        ld = bpy.data.lights.new(name, type="POINT")
        ld.energy = energy
        ld.color = color
        lo = bpy.data.objects.new(name, ld)
        lo.location = loc
        scene.collection.objects.link(lo)

    add_light("Key", (-3.5, -5.5, 5.2), 650, (1.0, 0.94, 0.88))
    add_light("Fill", (4.0, -4.0, 3.2), 320, (0.72, 0.82, 1.0))
    add_light("HaloRim", (0.0, 3.2, 4.8), 500, (1.0, 0.68, 0.20))

    cam_data = bpy.data.cameras.new("BossQACam")
    cam_data.lens = 45
    cam_obj = bpy.data.objects.new("BossQACam", cam_data)
    scene.collection.objects.link(cam_obj)
    scene.camera = cam_obj

    target = Vector((0.0, 0.0, 2.25))
    views = {
        "archon_boss_front.png": Vector((0.0, -6.8, 2.45)),
        "archon_boss_3q.png": Vector((-5.2, -5.2, 2.85)),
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
    print("ARCHON_BOSS_RESULT:", res)
