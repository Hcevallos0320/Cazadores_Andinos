"""
Penitent_Stylized — Stylized Low-Poly Dark Fantasy Character (Blender 5.3.0)
Reference: assets/references/01_Penitente_del_Abismo.jpg

Strict rules:
- Clean angular/tapered low-poly silhouette (NO stacked primitive cylinders/spheres).
- Height: 1.90 m (Roblox R15 scale), A-pose with empty hands.
- 12 exact separate named parts for Motor6D:
  Head, UpperTorso, LowerTorso,
  LeftUpperArm, LeftLowerArm, RightUpperArm, RightLowerArm,
  LeftUpperLeg, LeftLowerLeg, RightUpperLeg, RightLowerLeg,
  RightHand_Attachment
- Packed .png textures (Anti-White Rule) with dark-fantasy contrast:
  matte charcoal cloth, weathered ash-grey torso, dark wrought-iron armor,
  aged bronze trim, dark crimson cloth/medallion, glowing crimson-amber eyes.
- Total triangles <= 8,000.
"""

import math
import os
import random
import bpy
import bmesh
from mathutils import Matrix, Vector

WORKSPACE = r"c:\Users\Henry\Documents\Cazadores"
EXPORT_FBX = os.path.join(WORKSPACE, "assets", "exports", "Penitent_Stylized.fbx")
EXPORT_GLB = os.path.join(WORKSPACE, "assets", "exports", "Penitent_Stylized.glb")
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


def make_packed_texture(name, base_rgb, variation=0.05, streak_dir="v", size=128, seed=1):
    rng = random.Random(seed)
    img = bpy.data.images.new(name=name, width=size, height=size, alpha=True)
    pixels = [0.0] * (size * size * 4)
    br, bg, bb = base_rgb
    for y in range(size):
        vy = (y / size)
        row_n = rng.uniform(-variation * 0.5, variation * 0.5)
        for x in range(size):
            vx = (x / size)
            n = rng.uniform(-variation, variation)
            if streak_dir == "v":
                # Vertical cloth weave / weathering + darker hem gradient
                weave = math.sin(x * 0.65) * variation * 0.35 + math.sin(y * 0.18 + x * 0.05) * variation * 0.45
                hem_darken = -0.04 * (1.0 - vy)
                d = n * 0.55 + weave + hem_darken
            elif streak_dir == "stone":
                # Cracked weathered ash stone/skin
                crack = math.sin(x * 0.25 + math.sin(y * 0.15) * 3.0) * variation * 0.6
                d = n * 0.65 + crack + row_n * 0.3
            elif streak_dir == "metal":
                # Brushed hammered dark iron / aged bronze
                brush = math.sin(y * 0.9 + x * 0.08) * variation * 0.4
                edge = (abs(vx - 0.5) + abs(vy - 0.5)) * variation * 0.5
                d = n * 0.45 + brush + edge
            else:
                d = n * 0.5
            r = max(0.0, min(1.0, br + d))
            g = max(0.0, min(1.0, bg + d))
            b = max(0.0, min(1.0, bb + d))
            idx = (y * size + x) * 4
            pixels[idx] = r
            pixels[idx + 1] = g
            pixels[idx + 2] = b
            pixels[idx + 3] = 1.0
    img.pixels.foreach_set(pixels)
    img.pack()
    return img


def make_material(name, base_rgb, roughness=0.75, metallic=0.0, emission_rgb=None, emission_strength=0.0, streak="v", seed=1):
    mat = bpy.data.materials.new(name=name)
    mat.use_nodes = True
    nt = mat.node_tree
    nt.nodes.clear()

    out = nt.nodes.new("ShaderNodeOutputMaterial")
    bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
    bsdf.inputs["Roughness"].default_value = roughness
    bsdf.inputs["Metallic"].default_value = metallic

    tex_node = nt.nodes.new("ShaderNodeTexImage")
    tex_node.image = make_packed_texture(f"Tex_{name}", base_rgb, variation=0.045, streak_dir=streak, size=128, seed=seed)
    nt.links.new(tex_node.outputs["Color"], bsdf.inputs["Base Color"])

    if emission_rgb is not None and emission_strength > 0.0:
        bsdf.inputs["Emission Color"].default_value = (emission_rgb[0], emission_rgb[1], emission_rgb[2], 1.0)
        bsdf.inputs["Emission Strength"].default_value = emission_strength

    nt.links.new(bsdf.outputs["BSDF"], out.inputs["Surface"])
    return mat


def build_materials():
    return {
        "cloth_dark": make_material("Mat_ClothCharcoal", (0.09, 0.09, 0.105), roughness=0.90, metallic=0.0, streak="v", seed=11),
        "cloth_mid": make_material("Mat_ClothAsh", (0.14, 0.14, 0.155), roughness=0.88, metallic=0.0, streak="v", seed=12),
        "void_black": make_material("Mat_VoidShadow", (0.012, 0.010, 0.014), roughness=0.96, metallic=0.0, streak="flat", seed=13),
        "skin_ash": make_material("Mat_AshTorso", (0.36, 0.36, 0.37), roughness=0.80, metallic=0.05, streak="stone", seed=14),
        "iron_dark": make_material("Mat_DarkIron", (0.15, 0.16, 0.18), roughness=0.42, metallic=0.86, streak="metal", seed=15),
        "bronze_aged": make_material("Mat_AgedBronze", (0.42, 0.31, 0.16), roughness=0.45, metallic=0.82, streak="metal", seed=16),
        "crimson_dark": make_material("Mat_DarkCrimson", (0.36, 0.06, 0.07), roughness=0.72, metallic=0.05, streak="v", seed=17),
        "leather_dark": make_material("Mat_DarkLeather", (0.12, 0.08, 0.07), roughness=0.78, metallic=0.05, streak="v", seed=18),
        "eye_glow": make_material("Mat_EyeEmissive", (1.0, 0.32, 0.10), roughness=0.20, metallic=0.0, emission_rgb=(1.0, 0.35, 0.08), emission_strength=6.0, streak="flat", seed=19),
    }


def add_loft(bm, rings, mat_idx=0, cap_start=True, cap_end=True):
    """Build clean angular/tapered loft from a list of rings (each ring = list of Vector)."""
    vert_rings = []
    for ring in rings:
        vert_rings.append([bm.verts.new(v) for v in ring])

    n = len(vert_rings[0])
    for i in range(len(vert_rings) - 1):
        r0 = vert_rings[i]
        r1 = vert_rings[i + 1]
        for j in range(n):
            jn = (j + 1) % n
            try:
                f = bm.faces.new((r0[j], r0[jn], r1[jn], r1[j]))
                f.material_index = mat_idx
            except ValueError:
                pass

    if cap_start and len(vert_rings[0]) >= 3:
        try:
            f = bm.faces.new(list(reversed(vert_rings[0])))
            f.material_index = mat_idx
        except ValueError:
            pass
    if cap_end and len(vert_rings[-1]) >= 3:
        try:
            f = bm.faces.new(vert_rings[-1])
            f.material_index = mat_idx
        except ValueError:
            pass


def oval_ring(center, rx, ry, segs=8, rot_z=0.0, x_bias=0.0, y_bias=0.0, flatten_front=1.0, flatten_back=1.0):
    pts = []
    for i in range(segs):
        a = (2.0 * math.pi * i) / segs + rot_z
        cx = math.cos(a) * rx
        cy = math.sin(a) * ry
        if cy < 0:
            cy *= flatten_front
        else:
            cy *= flatten_back
        pts.append(Vector((center[0] + cx + x_bias, center[1] + cy + y_bias, center[2])))
    return pts


def add_tapered_limb(bm, p0, p1, r0x, r0y, r1x, r1y, segs=6, mid_scale=1.0, mat_idx=0, bend_offset=Vector((0, 0, 0))):
    """Build a sculpted 3-section tapered limb segment between p0 and p1."""
    axis = (p1 - p0)
    length = axis.length
    if length < 1e-5:
        return
    z_dir = axis.normalized()
    ref = Vector((0, 1, 0)) if abs(z_dir.y) < 0.9 else Vector((1, 0, 0))
    x_dir = ref.cross(z_dir).normalized()
    y_dir = z_dir.cross(x_dir).normalized()

    t_vals = [0.0, 0.35, 0.72, 1.0]
    rings = []
    for t in t_vals:
        pos = p0.lerp(p1, t) + bend_offset * math.sin(t * math.pi)
        bulge = 1.0 + (mid_scale - 1.0) * math.sin(t * math.pi)
        rx = (r0x * (1.0 - t) + r1x * t) * bulge
        ry = (r0y * (1.0 - t) + r1y * t) * bulge
        ring = []
        for i in range(segs):
            a = (2.0 * math.pi * i) / segs + math.pi / segs
            v = pos + x_dir * (math.cos(a) * rx) + y_dir * (math.sin(a) * ry)
            ring.append(v)
        rings.append(ring)
    add_loft(bm, rings, mat_idx=mat_idx, cap_start=True, cap_end=True)


def add_spike(bm, base_pos, tip_pos, base_r=0.015, segs=4, mat_idx=0):
    axis = (tip_pos - base_pos)
    if axis.length < 1e-5:
        return
    z_dir = axis.normalized()
    ref = Vector((0, 1, 0)) if abs(z_dir.y) < 0.9 else Vector((1, 0, 0))
    x_dir = ref.cross(z_dir).normalized()
    y_dir = z_dir.cross(x_dir).normalized()

    base_verts = []
    for i in range(segs):
        a = (2.0 * math.pi * i) / segs
        base_verts.append(bm.verts.new(base_pos + (x_dir * math.cos(a) + y_dir * math.sin(a)) * base_r))
    tip_v = bm.verts.new(tip_pos)
    for i in range(segs):
        inext = (i + 1) % segs
        try:
            f = bm.faces.new((base_verts[i], base_verts[inext], tip_v))
            f.material_index = mat_idx
        except ValueError:
            pass
    try:
        fb = bm.faces.new(list(reversed(base_verts)))
        fb.material_index = mat_idx
    except ValueError:
        pass


def add_plate_strip(bm, p_top_l, p_top_r, p_bot_r, p_bot_l, thickness=0.016, mat_idx=0):
    """Create a solid stylized cloth/armor panel with thickness."""
    n_vec = (p_top_r - p_top_l).cross(p_bot_l - p_top_l)
    if n_vec.length < 1e-6:
        n_vec = Vector((0, -1, 0))
    else:
        n_vec.normalize()
    off = n_vec * (thickness * 0.5)
    v0 = bm.verts.new(p_top_l + off)
    v1 = bm.verts.new(p_top_r + off)
    v2 = bm.verts.new(p_bot_r + off)
    v3 = bm.verts.new(p_bot_l + off)
    v4 = bm.verts.new(p_top_l - off)
    v5 = bm.verts.new(p_top_r - off)
    v6 = bm.verts.new(p_bot_r - off)
    v7 = bm.verts.new(p_bot_l - off)
    faces = [
        (v0, v1, v2, v3),
        (v7, v6, v5, v4),
        (v0, v4, v5, v1),
        (v1, v5, v6, v2),
        (v2, v6, v7, v3),
        (v3, v7, v4, v0),
    ]
    for fv in faces:
        try:
            f = bm.faces.new(fv)
            f.material_index = mat_idx
        except ValueError:
            pass


def finalize_mesh(name, bm, mat_list, collection, bevel_width=0.0):
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    if bevel_width > 0.0:
        sharp_edges = [e for e in bm.edges if len(e.link_faces) == 2 and e.calc_face_angle(0.0) > math.radians(52)]
        if sharp_edges:
            bmesh.ops.bevel(
                bm,
                geom=sharp_edges,
                offset=bevel_width,
                segments=1,
                affect="EDGES",
                clamp_overlap=True,
            )
    bmesh.ops.triangulate(bm, faces=bm.faces)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)

    mesh = bpy.data.meshes.new(name)
    bm.to_mesh(mesh)
    bm.free()

    # Flat-faceted stylized look (clean dark-fantasy planes)
    for poly in mesh.polygons:
        poly.use_smooth = False

    obj = bpy.data.objects.new(name, mesh)
    collection.objects.link(obj)
    for m in mat_list:
        obj.data.materials.append(m)

    # Smart UV unwrap so packed .png textures map cleanly
    bpy.context.view_layer.objects.active = obj
    obj.select_set(True)
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.smart_project(angle_limit=math.radians(66), island_margin=0.02)
    bpy.ops.object.mode_set(mode="OBJECT")
    obj.select_set(False)
    return obj


# =============================================================================
# PART BUILDERS (Height = 1.90 m total, Z = 0 at ground, Front = -Y)
# =============================================================================

def build_head(mats, col):
    bm = bmesh.new()
    mat_list = [mats["cloth_dark"], mats["void_black"], mats["eye_glow"], mats["iron_dark"], mats["cloth_mid"]]
    # Indices: 0 cloth_dark, 1 void_black, 2 eye_glow, 3 iron_dark, 4 cloth_mid

    # 1. Deep void inner head / shadowed face column (tall narrow gothic silhouette like reference)
    face_rings = [
        oval_ring((0, 0.00, 1.43), 0.058, 0.062, segs=8),
        oval_ring((0, -0.01, 1.56), 0.066, 0.072, segs=8),
        oval_ring((0, -0.01, 1.68), 0.068, 0.076, segs=8),
        oval_ring((0, 0.00, 1.75), 0.048, 0.056, segs=8),
    ]
    add_loft(bm, face_rings, mat_idx=1)

    # 2. Flowing long draped gothic veil/hood (narrow peak at top, draping wide over shoulders)
    hood_rings = []
    # Define open-front horseshoe drape wrapping back & sides, narrowing at peak
    z_levels = [
        (1.24, 0.21, 0.14, 0.02, 1.05),   # tattered bottom drape over shoulders
        (1.36, 0.175, 0.125, 0.015, 1.0), # upper chest drape
        (1.48, 0.125, 0.115, 0.01, 1.0),  # neck frame
        (1.62, 0.105, 0.118, 0.00, 1.0),  # face frame
        (1.74, 0.088, 0.105, 0.005, 1.0), # upper hood
        (1.81, 0.045, 0.062, 0.015, 1.0), # pointed hood peak
    ]
    segs = 10
    for z, rx, ry, y_off, wave in z_levels:
        ring = []
        for i in range(segs):
            # Angle from -120 deg to +120 deg around +Y (back) so front (-Y) is recessed
            a = (2.0 * math.pi * i) / segs
            cx = math.sin(a) * rx
            cy = math.cos(a) * ry + y_off
            # Pull front-center vertices inward to carve the deep vertical face opening!
            if cy < -0.02 and z < 1.73:
                front_fac = max(0.0, (-cy) / ry)
                cx *= (0.72 + 0.18 * (1.0 - front_fac))
                cy = -0.055 if abs(cx) < 0.055 else cy * 0.92
            # Subtle angular cloth pleat ripple
            pleat = 1.0 + 0.07 * math.cos(i * 3.0) * (1.0 if z < 1.50 else 0.3)
            z_jag = z - (0.045 * abs(math.sin(i * 2.5)) if z < 1.26 else 0.0)
            ring.append(Vector((cx * pleat, cy * pleat, z_jag)))
        hood_rings.append(ring)
    add_loft(bm, hood_rings, mat_idx=0, cap_start=False, cap_end=True)

    # Extra jagged cloth veil tails draping down the shoulders (matching reference silhouette)
    for side in (-1, 1):
        add_plate_strip(
            bm,
            Vector((side * 0.085, -0.055, 1.64)),
            Vector((side * 0.135, 0.020, 1.62)),
            Vector((side * 0.225, 0.035, 1.25)),
            Vector((side * 0.145, -0.075, 1.29)),
            thickness=0.018,
            mat_idx=4,
        )
        add_plate_strip(
            bm,
            Vector((side * 0.115, 0.020, 1.58)),
            Vector((side * 0.055, 0.110, 1.56)),
            Vector((side * 0.110, 0.145, 1.18)),
            Vector((side * 0.210, 0.055, 1.22)),
            thickness=0.018,
            mat_idx=0,
        )

    # 3. Two sharp emissive crimson-amber eyes deep inside the hood
    for sx in (-0.024, 0.024):
        eye_c = Vector((sx, -0.070, 1.675))
        e_rings = [
            oval_ring((eye_c.x, eye_c.y + 0.008, eye_c.z - 0.010), 0.009, 0.006, segs=6),
            oval_ring((eye_c.x, eye_c.y - 0.008, eye_c.z), 0.011, 0.007, segs=6),
            oval_ring((eye_c.x, eye_c.y + 0.008, eye_c.z + 0.010), 0.009, 0.006, segs=6),
        ]
        add_loft(bm, e_rings, mat_idx=2)

    # 4. Iconic Wrought-Iron Spiked Halo behind the hood (angled slightly back, thin gothic ring + spikes)
    halo_center = Vector((0.0, 0.068, 1.755))
    halo_r = 0.145
    halo_segs = 14
    tube_r = 0.011
    halo_rings = []
    for i in range(halo_segs):
        a = (2.0 * math.pi * i) / halo_segs
        p = halo_center + Vector((math.cos(a) * halo_r, 0.0, math.sin(a) * halo_r))
        rad_dir = Vector((math.cos(a), 0.0, math.sin(a)))
        fwd_dir = Vector((0.0, 1.0, 0.0))
        ring = []
        for j in range(4):
            b = (2.0 * math.pi * j) / 4 + math.pi / 4
            ring.append(p + rad_dir * (math.cos(b) * tube_r) + fwd_dir * (math.sin(b) * tube_r * 0.7))
        halo_rings.append(ring)
    # Close torus manually
    vert_rings = [[bm.verts.new(v) for v in r] for r in halo_rings]
    for i in range(halo_segs):
        r0 = vert_rings[i]
        r1 = vert_rings[(i + 1) % halo_segs]
        for j in range(4):
            jn = (j + 1) % 4
            try:
                f = bm.faces.new((r0[j], r0[jn], r1[jn], r1[j]))
                f.material_index = 3
            except ValueError:
                pass

    # Asymmetric gothic spikes radiating from the halo (like reference: long side spears + crown spikes)
    spike_specs = [
        (0, 0.14), (18, 0.04), (42, 0.11), (78, 0.08), (90, 0.13),
        (102, 0.08), (138, 0.11), (162, 0.04), (180, 0.14),
        (215, 0.04), (325, 0.04),
    ]
    for deg, slen in spike_specs:
        a = math.radians(deg)
        d = Vector((math.cos(a), 0.0, math.sin(a)))
        base = halo_center + d * (halo_r + 0.004)
        tip = halo_center + d * (halo_r + slen)
        add_spike(bm, base, tip, base_r=0.011, segs=4, mat_idx=3)

    return finalize_mesh("Head", bm, mat_list, col, bevel_width=0.003)


def build_upper_torso(mats, col):
    bm = bmesh.new()
    mat_list = [mats["skin_ash"], mats["iron_dark"], mats["crimson_dark"], mats["bronze_aged"], mats["cloth_dark"]]
    # 0 skin_ash, 1 iron_dark, 2 crimson_dark, 3 bronze_aged, 4 cloth_dark

    # Sculpted lean weathered torso: broad angular clavicles tapering sharply to narrow gaunt waist
    torso_rings = [
        oval_ring((0, 0.00, 1.07), 0.112, 0.088, segs=8, flatten_front=0.88),  # narrow waist
        oval_ring((0, -0.005, 1.19), 0.132, 0.102, segs=8, flatten_front=0.85), # lower ribcage
        oval_ring((0, -0.010, 1.33), 0.172, 0.116, segs=8, flatten_front=0.82), # chest
        oval_ring((0, -0.005, 1.43), 0.188, 0.106, segs=8, flatten_front=0.85), # shoulders
        oval_ring((0, 0.005, 1.49), 0.072, 0.072, segs=8),                      # neck base
    ]
    add_loft(bm, torso_rings, mat_idx=0)

    # Dark tattered back cape flowing down behind upper torso
    add_plate_strip(
        bm,
        Vector((-0.17, 0.105, 1.43)),
        Vector((0.17, 0.105, 1.43)),
        Vector((0.20, 0.135, 1.04)),
        Vector((-0.20, 0.135, 1.04)),
        thickness=0.020,
        mat_idx=4,
    )

    # Gothic Chest Medallion + V-chain + vertical iron strap (iconic detail from reference)
    med_c = Vector((0.0, -0.106, 1.29))
    med_rings = [
        oval_ring((med_c.x, med_c.y + 0.012, med_c.z), 0.044, 0.014, segs=8),
        oval_ring((med_c.x, med_c.y - 0.012, med_c.z), 0.040, 0.012, segs=8),
    ]
    # Rotate medallion ring to face -Y (vertical disk)
    m_ring_back = []
    m_ring_front = []
    for i in range(8):
        a = (2.0 * math.pi * i) / 8
        m_ring_back.append(Vector((math.cos(a) * 0.042, med_c.y + 0.010, med_c.z + math.sin(a) * 0.046)))
        m_ring_front.append(Vector((math.cos(a) * 0.036, med_c.y - 0.014, med_c.z + math.sin(a) * 0.040)))
    add_loft(bm, [m_ring_back, m_ring_front], mat_idx=1)

    # Crimson core jewel inside medallion
    c_back, c_front = [], []
    for i in range(6):
        a = (2.0 * math.pi * i) / 6
        c_back.append(Vector((math.cos(a) * 0.022, med_c.y - 0.010, med_c.z + math.sin(a) * 0.025)))
        c_front.append(Vector((math.cos(a) * 0.016, med_c.y - 0.020, med_c.z + math.sin(a) * 0.018)))
    add_loft(bm, [c_back, c_front], mat_idx=2)

    # V-chain straps up to neck & vertical pendant strap down to belt
    add_tapered_limb(bm, Vector((-0.075, -0.075, 1.44)), Vector((-0.012, -0.106, 1.33)), 0.008, 0.006, 0.007, 0.006, segs=4, mat_idx=3)
    add_tapered_limb(bm, Vector((0.075, -0.075, 1.44)), Vector((0.012, -0.106, 1.33)), 0.008, 0.006, 0.007, 0.006, segs=4, mat_idx=3)
    add_tapered_limb(bm, Vector((0.0, -0.104, 1.25)), Vector((0.0, -0.092, 1.07)), 0.011, 0.007, 0.009, 0.006, segs=4, mat_idx=1)

    return finalize_mesh("UpperTorso", bm, mat_list, col, bevel_width=0.004)


def build_lower_torso(mats, col):
    bm = bmesh.new()
    mat_list = [mats["cloth_dark"], mats["leather_dark"], mats["bronze_aged"], mats["crimson_dark"], mats["cloth_mid"]]
    # 0 cloth_dark, 1 leather_dark, 2 bronze_aged, 3 crimson_dark, 4 cloth_mid

    # Heavy angled waist belt + dark hip sash
    belt_rings = [
        oval_ring((0, 0.0, 0.99), 0.132, 0.106, segs=8),
        oval_ring((0, 0.0, 1.065), 0.128, 0.102, segs=8),
        oval_ring((0, 0.0, 1.095), 0.118, 0.094, segs=8),
    ]
    add_loft(bm, belt_rings, mat_idx=1)

    # Diagonal sword belt strap across hips (like reference)
    add_plate_strip(
        bm,
        Vector((-0.142, -0.100, 1.04)),
        Vector((0.145, -0.095, 1.08)),
        Vector((0.145, -0.105, 1.03)),
        Vector((-0.142, -0.110, 0.99)),
        thickness=0.018,
        mat_idx=2,
    )

    # Hip leather pouch on right hip (-X)
    pouch_rings = [
        oval_ring((-0.155, -0.015, 0.78), 0.042, 0.056, segs=6),
        oval_ring((-0.150, -0.010, 0.94), 0.036, 0.048, segs=6),
        oval_ring((-0.140, -0.005, 1.00), 0.025, 0.036, segs=6),
    ]
    add_loft(bm, pouch_rings, mat_idx=1)

    # Dramatic layered tattered robe skirt with deep angular folds (open slight slit at front-right for leg movement)
    skirt_z = [
        (0.24, 0.30, 0.23, 0.040),   # ragged flared hem
        (0.46, 0.255, 0.195, 0.025),
        (0.72, 0.195, 0.150, 0.014),
        (0.99, 0.136, 0.108, 0.004),
    ]
    segs = 12
    skirt_rings = []
    for z, rx, ry, jag in skirt_z:
        ring = []
        for i in range(segs):
            a = (2.0 * math.pi * i) / segs
            # Pleat modulation for crisp low-poly gothic cloth folds
            fold = 1.0 + 0.10 * math.cos(i * 3.0) * (1.0 - (z - 0.24) / 0.75)
            z_off = -jag * ((i % 3) - 1) if z < 0.30 else 0.0
            ring.append(Vector((math.sin(a) * rx * fold, math.cos(a) * ry * fold, z + z_off)))
        skirt_rings.append(ring)
    add_loft(bm, skirt_rings, mat_idx=0, cap_start=False, cap_end=True)

    # Front crimson penance tabard strip hanging from belt
    add_plate_strip(
        bm,
        Vector((-0.040, -0.112, 1.02)),
        Vector((0.040, -0.112, 1.02)),
        Vector((0.028, -0.155, 0.66)),
        Vector((-0.028, -0.155, 0.66)),
        thickness=0.014,
        mat_idx=3,
    )

    # Secondary layered cloth panels on sides for richer dark-fantasy silhouette
    for side in (-1, 1):
        add_plate_strip(
            bm,
            Vector((side * 0.130, -0.055, 1.00)),
            Vector((side * 0.125, 0.075, 1.00)),
            Vector((side * 0.275, 0.095, 0.36)),
            Vector((side * 0.260, -0.095, 0.42)),
            thickness=0.016,
            mat_idx=4,
        )

    return finalize_mesh("LowerTorso", bm, mat_list, col, bevel_width=0.004)


def build_left_upper_arm(mats, col):
    """Left arm (+X): Iconic oversized asymmetric spiked dark-iron gothic pauldron + armored bicep."""
    bm = bmesh.new()
    mat_list = [mats["iron_dark"], mats["bronze_aged"], mats["cloth_dark"], mats["crimson_dark"]]
    # 0 iron_dark, 1 bronze_aged, 2 cloth_dark, 3 crimson_dark

    # Sculpted armored upper arm in A-pose
    sh = Vector((0.185, 0.0, 1.38))
    el = Vector((0.315, 0.005, 1.11))
    add_tapered_limb(bm, sh, el, 0.054, 0.052, 0.040, 0.039, segs=6, mid_scale=1.08, mat_idx=0)

    # Tiered sculpted gothic pauldron (curved/faceted dome + overlapping lower lames, NOT a box!)
    p_rings = [
        oval_ring((0.235, 0.00, 1.29), 0.118, 0.115, segs=8),
        oval_ring((0.230, 0.00, 1.37), 0.126, 0.118, segs=8),
        oval_ring((0.215, 0.00, 1.45), 0.098, 0.092, segs=8),
        oval_ring((0.195, 0.00, 1.50), 0.048, 0.048, segs=8),
    ]
    add_loft(bm, p_rings, mat_idx=0)

    # Second overlapping lower shoulder lame
    lame_rings = [
        oval_ring((0.265, 0.00, 1.21), 0.088, 0.084, segs=8),
        oval_ring((0.252, 0.00, 1.28), 0.096, 0.090, segs=8),
    ]
    add_loft(bm, lame_rings, mat_idx=0)

    # Aged bronze ridge trim & crimson eye rivets on pauldron (matching reference)
    add_plate_strip(
        bm,
        Vector((0.205, -0.095, 1.46)),
        Vector((0.205, 0.095, 1.46)),
        Vector((0.335, 0.080, 1.31)),
        Vector((0.335, -0.080, 1.31)),
        thickness=0.012,
        mat_idx=1,
    )

    # Three sharp gothic spikes jutting from the pauldron (tall upward + angled outward like reference)
    add_spike(bm, Vector((0.245, -0.01, 1.47)), Vector((0.285, -0.02, 1.66)), base_r=0.022, segs=4, mat_idx=0)
    add_spike(bm, Vector((0.290, 0.01, 1.43)), Vector((0.390, 0.01, 1.57)), base_r=0.019, segs=4, mat_idx=0)
    add_spike(bm, Vector((0.315, -0.02, 1.35)), Vector((0.405, -0.03, 1.42)), base_r=0.015, segs=4, mat_idx=1)

    # Tattered cloth strips hanging under the pauldron
    for y_off in (-0.045, 0.015, 0.060):
        add_plate_strip(
            bm,
            Vector((0.285, y_off - 0.018, 1.25)),
            Vector((0.285, y_off + 0.018, 1.25)),
            Vector((0.325, y_off + 0.010, 1.07)),
            Vector((0.325, y_off - 0.010, 1.07)),
            thickness=0.008,
            mat_idx=2,
        )

    return finalize_mesh("LeftUpperArm", bm, mat_list, col, bevel_width=0.004)


def build_left_lower_arm(mats, col):
    """Left forearm + gauntleted claw hand (+X, empty)."""
    bm = bmesh.new()
    mat_list = [mats["iron_dark"], mats["bronze_aged"], mats["skin_ash"]]

    el = Vector((0.315, 0.005, 1.11))
    wr = Vector((0.415, -0.015, 0.85))
    add_tapered_limb(bm, el, wr, 0.048, 0.046, 0.032, 0.030, segs=6, mid_scale=1.10, mat_idx=0)

    # Sharp gothic elbow fin (couter)
    add_spike(bm, Vector((0.335, 0.030, 1.10)), Vector((0.415, 0.070, 1.17)), base_r=0.022, segs=4, mat_idx=0)
    # Aged bronze cuff ring
    add_tapered_limb(bm, Vector((0.400, -0.012, 0.89)), Vector((0.418, -0.016, 0.845)), 0.037, 0.036, 0.036, 0.035, segs=6, mat_idx=1)

    # Gauntleted hand with elongated gothic fingers (empty, relaxed A-pose)
    hand_end = Vector((0.448, -0.024, 0.77))
    add_tapered_limb(bm, wr, hand_end, 0.030, 0.022, 0.024, 0.014, segs=6, mat_idx=0)
    for fi, y_off in enumerate((-0.015, -0.005, 0.005, 0.015)):
        fb = hand_end + Vector((0.0, y_off, 0.0))
        ft = fb + Vector((0.018, y_off * 0.4, -0.055 - (0.012 if fi in (1, 2) else 0.0)))
        add_spike(bm, fb, ft, base_r=0.006, segs=4, mat_idx=0)

    return finalize_mesh("LeftLowerArm", bm, mat_list, col, bevel_width=0.003)


def build_right_upper_arm(mats, col):
    """Right arm (-X): Lean weathered ash-grey arm + tattered sleeve cuff at shoulder."""
    bm = bmesh.new()
    mat_list = [mats["skin_ash"], mats["cloth_dark"], mats["iron_dark"]]

    sh = Vector((-0.185, 0.0, 1.38))
    el = Vector((-0.315, 0.005, 1.11))
    add_tapered_limb(bm, sh, el, 0.052, 0.048, 0.037, 0.036, segs=6, mid_scale=1.06, mat_idx=0)

    # Draped cloth shoulder wrap
    cap_rings = [
        oval_ring((-0.220, 0.0, 1.30), 0.068, 0.066, segs=7),
        oval_ring((-0.205, 0.0, 1.38), 0.076, 0.072, segs=7),
        oval_ring((-0.185, 0.0, 1.44), 0.058, 0.056, segs=7),
    ]
    add_loft(bm, cap_rings, mat_idx=1)

    return finalize_mesh("RightUpperArm", bm, mat_list, col, bevel_width=0.003)


def build_right_lower_arm(mats, col):
    """Right forearm (-X): Dark iron vambrace + bronze trim."""
    bm = bmesh.new()
    mat_list = [mats["iron_dark"], mats["bronze_aged"], mats["leather_dark"]]

    el = Vector((-0.315, 0.005, 1.11))
    wr = Vector((-0.415, -0.015, 0.85))
    add_tapered_limb(bm, el, wr, 0.044, 0.042, 0.030, 0.028, segs=6, mid_scale=1.06, mat_idx=0)
    # Bronze wrist guard band
    add_tapered_limb(bm, Vector((-0.398, -0.012, 0.895)), Vector((-0.415, -0.015, 0.85)), 0.035, 0.034, 0.033, 0.032, segs=6, mat_idx=1)

    return finalize_mesh("RightLowerArm", bm, mat_list, col, bevel_width=0.003)


def build_right_hand_attachment(mats, col):
    """RightHand_Attachment (-X): Empty armored hand/grip socket where weapon attaches."""
    bm = bmesh.new()
    mat_list = [mats["iron_dark"], mats["bronze_aged"]]

    wr = Vector((-0.415, -0.015, 0.85))
    palm_end = Vector((-0.448, -0.024, 0.775))
    add_tapered_limb(bm, wr, palm_end, 0.028, 0.022, 0.024, 0.016, segs=6, mat_idx=0)
    # Semi-curled empty gauntlet fingers ready to grip greatsword
    for fi, y_off in enumerate((-0.014, -0.004, 0.005, 0.014)):
        fb = palm_end + Vector((0.0, y_off, 0.0))
        ft = fb + Vector((-0.010, -0.016, -0.044))
        add_spike(bm, fb, ft, base_r=0.006, segs=4, mat_idx=0)

    return finalize_mesh("RightHand_Attachment", bm, mat_list, col, bevel_width=0.002)


def build_leg_upper(name, side_x, mats, col):
    bm = bmesh.new()
    mat_list = [mats["cloth_dark"], mats["iron_dark"]]
    hip = Vector((side_x * 0.098, 0.0, 0.94))
    knee = Vector((side_x * 0.105, -0.008, 0.50))
    add_tapered_limb(bm, hip, knee, 0.066, 0.068, 0.048, 0.050, segs=6, mid_scale=1.04, mat_idx=0)
    return finalize_mesh(name, bm, mat_list, col, bevel_width=0.003)


def build_leg_lower(name, side_x, armored, mats, col):
    bm = bmesh.new()
    mat_list = [mats["iron_dark"], mats["bronze_aged"], mats["leather_dark"]]
    m_main = 0 if armored else 2

    knee = Vector((side_x * 0.105, -0.008, 0.50))
    ankle = Vector((side_x * 0.108, 0.005, 0.095))
    add_tapered_limb(bm, knee, ankle, 0.052, 0.054, 0.036, 0.038, segs=6, mid_scale=1.08, mat_idx=m_main)

    # Sharp knee guard
    if armored:
        add_spike(bm, Vector((side_x * 0.105, -0.050, 0.50)), Vector((side_x * 0.105, -0.088, 0.52)), base_r=0.026, segs=4, mat_idx=1)

    # Tapered dark-fantasy sabaton / pointed boot touching Z = 0.0
    boot_rings = [
        oval_ring((side_x * 0.108, 0.010, 0.095), 0.040, 0.048, segs=6),
        oval_ring((side_x * 0.108, -0.025, 0.045), 0.046, 0.088, segs=6),
        oval_ring((side_x * 0.108, -0.040, 0.000), 0.044, 0.105, segs=6),
    ]
    add_loft(bm, boot_rings, mat_idx=0)

    return finalize_mesh(name, bm, mat_list, col, bevel_width=0.003)


def build_all():
    clear_scene()
    col = bpy.data.collections.new("Penitent_Stylized")
    bpy.context.scene.collection.children.link(col)
    mats = build_materials()

    objs = [
        build_head(mats, col),
        build_upper_torso(mats, col),
        build_lower_torso(mats, col),
        build_left_upper_arm(mats, col),
        build_left_lower_arm(mats, col),
        build_right_upper_arm(mats, col),
        build_right_lower_arm(mats, col),
        build_right_hand_attachment(mats, col),
        build_leg_upper("LeftUpperLeg", 1.0, mats, col),
        build_leg_lower("LeftLowerLeg", 1.0, True, mats, col),
        build_leg_upper("RightUpperLeg", -1.0, mats, col),
        build_leg_lower("RightLowerLeg", -1.0, False, mats, col),
    ]

    # Normalize exact grounding at Z = 0 and scale to exact 1.90 m height
    all_z = []
    for o in objs:
        for v in o.data.vertices:
            all_z.append((o.matrix_world @ v.co).z)
    min_z = min(all_z)
    max_z = max(all_z)
    cur_h = max_z - min_z
    scale_f = 1.90 / cur_h if cur_h > 0.01 else 1.0

    for o in objs:
        o.location.z -= min_z
    bpy.context.view_layer.update()
    for o in objs:
        o.scale = (scale_f, scale_f, scale_f)
        o.location *= scale_f
    bpy.context.view_layer.update()

    # Apply transforms cleanly
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)

    # Stats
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

    # Export FBX (with embedded textures) and GLB backup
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
        "under_8000": total_tris <= 8000,
        "height_m": round(z_max_f - z_min_f, 3),
        "min_z": round(z_min_f, 4),
        "parts": per_part,
        "fbx": EXPORT_FBX,
        "glb": EXPORT_GLB,
    }


def render_qa_views():
    preview_dir = os.path.join(WORKSPACE, "assets", "previews")
    os.makedirs(preview_dir, exist_ok=True)
    scene = bpy.context.scene
    scene.render.engine = "BLENDER_EEVEE"
    scene.render.resolution_x = 640
    scene.render.resolution_y = 640
    scene.render.film_transparent = False

    world = bpy.data.worlds.new("QAWorld")
    scene.world = world
    world.use_nodes = True
    bg = world.node_tree.nodes.get("Background")
    if bg:
        bg.inputs["Color"].default_value = (0.14, 0.13, 0.15, 1.0)
        bg.inputs["Strength"].default_value = 0.8

    # Key + rim lights
    def add_light(name, loc, energy, color=(1, 1, 1)):
        ld = bpy.data.lights.new(name, type="POINT")
        ld.energy = energy
        ld.color = color
        lo = bpy.data.objects.new(name, ld)
        lo.location = loc
        scene.collection.objects.link(lo)

    add_light("Key", (-1.8, -2.6, 2.5), 140, (1.0, 0.94, 0.88))
    add_light("Fill", (2.0, -1.8, 1.5), 65, (0.75, 0.82, 1.0))
    add_light("Rim", (0.2, 2.2, 2.4), 110, (1.0, 0.45, 0.25))

    cam_data = bpy.data.cameras.new("QACam")
    cam_data.lens = 50
    cam_obj = bpy.data.objects.new("QACam", cam_data)
    scene.collection.objects.link(cam_obj)
    scene.camera = cam_obj

    target = Vector((0.0, 0.0, 0.96))
    views = {
        "penitent_stylized_front.png": Vector((0.0, -2.85, 1.05)),
        "penitent_stylized_side.png": Vector((2.85, 0.0, 1.05)),
        "penitent_stylized_3q.png": Vector((-2.15, -2.15, 1.25)),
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
    qa_paths = render_qa_views()
    res["qa_renders"] = qa_paths
    print("PENITENT_STYLIZED_RESULT:", res)
