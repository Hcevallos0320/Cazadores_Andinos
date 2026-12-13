"""
build_skull_and_necro_fix.py — Reconstruye el cráneo stylized low-poly real (< 1,200 tris)
y re-exporta SummonedSkeleton.fbx + BellaAurora.fbx con sub-mallas separadas por material
(hueso, madera, túnica, piel, cuernos, vendas y ojos emisivos aparte) para pintado exacto en Roblox.
"""

import math
import os
import random
import bpy
import bmesh
from mathutils import Vector

WORKSPACE = r"c:\Users\Henry\Documents\Cazadores"
EXPORT_DIR = os.path.join(WORKSPACE, "assets", "exports")
PREVIEW_DIR = os.path.join(WORKSPACE, "assets", "previews")
os.makedirs(EXPORT_DIR, exist_ok=True)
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


def make_mat(name, rgb, rough=0.65, metal=0.0, emit=None, emit_s=0.0):
    mat = bpy.data.materials.new(name=name)
    mat.use_nodes = True
    nt = mat.node_tree
    nt.nodes.clear()
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
    bsdf.inputs["Base Color"].default_value = (rgb[0], rgb[1], rgb[2], 1.0)
    bsdf.inputs["Roughness"].default_value = rough
    bsdf.inputs["Metallic"].default_value = metal
    if emit and emit_s > 0:
        bsdf.inputs["Emission Color"].default_value = (emit[0], emit[1], emit[2], 1.0)
        bsdf.inputs["Emission Strength"].default_value = emit_s
    nt.links.new(bsdf.outputs["BSDF"], out.inputs["Surface"])
    return mat


def add_loft(bm, rings, mat_idx=0, cap_s=True, cap_e=True):
    vr = [[bm.verts.new(v) for v in r] for r in rings]
    n = len(vr[0])
    for i in range(len(vr) - 1):
        r0, r1 = vr[i], vr[i + 1]
        for j in range(n):
            jn = (j + 1) % n
            try:
                f = bm.faces.new((r0[j], r0[jn], r1[jn], r1[j]))
                f.material_index = mat_idx
            except ValueError:
                pass
    if cap_s and n >= 3:
        try:
            f = bm.faces.new(list(reversed(vr[0])))
            f.material_index = mat_idx
        except ValueError:
            pass
    if cap_e and n >= 3:
        try:
            f = bm.faces.new(vr[-1])
            f.material_index = mat_idx
        except ValueError:
            pass


def oval(c, rx, ry, segs=8):
    return [Vector((c[0] + math.cos(2 * math.pi * i / segs) * rx, c[1] + math.sin(2 * math.pi * i / segs) * ry, c[2])) for i in range(segs)]


def add_chain(bm, pts, rads, segs=6, mat_idx=0):
    rings = []
    n = len(pts)
    for i, p in enumerate(pts):
        if i == 0:
            t = (pts[1] - pts[0]).normalized()
        elif i == n - 1:
            t = (pts[-1] - pts[-2]).normalized()
        else:
            t = (pts[i] - pts[i - 1]).normalized() + (pts[i + 1] - pts[i]).normalized()
            t = t.normalized() if t.length > 1e-4 else (pts[i + 1] - pts[i]).normalized()
        ref = Vector((0, 1, 0)) if abs(t.y) < 0.88 else Vector((1, 0, 0))
        xd = ref.cross(t).normalized()
        yd = t.cross(xd).normalized()
        rx, ry = rads[i]
        rings.append([p + xd * (math.cos(2 * math.pi * s / segs + math.pi / segs) * rx) + yd * (math.sin(2 * math.pi * s / segs + math.pi / segs) * ry) for s in range(segs)])
    add_loft(bm, rings, mat_idx=mat_idx)


def add_spike(bm, b, t, r=0.02, segs=4, mat_idx=0):
    ax = t - b
    if ax.length < 1e-5:
        return
    zd = ax.normalized()
    ref = Vector((0, 1, 0)) if abs(zd.y) < 0.9 else Vector((1, 0, 0))
    xd = ref.cross(zd).normalized()
    yd = zd.cross(xd).normalized()
    bv = [bm.verts.new(b + (xd * math.cos(2 * math.pi * i / segs) + yd * math.sin(2 * math.pi * i / segs)) * r) for i in range(segs)]
    tv = bm.verts.new(t)
    for i in range(segs):
        try:
            f = bm.faces.new((bv[i], bv[(i + 1) % segs], tv))
            f.material_index = mat_idx
        except ValueError:
            pass
    try:
        fb = bm.faces.new(list(reversed(bv)))
        fb.material_index = mat_idx
    except ValueError:
        pass


def add_plate(bm, p0, p1, p2, p3, thick=0.025, mat_idx=0):
    nv = (p1 - p0).cross(p3 - p0)
    nv = nv.normalized() if nv.length > 1e-6 else Vector((0, -1, 0))
    o = nv * (thick * 0.5)
    v = [bm.verts.new(p + o) for p in (p0, p1, p2, p3)] + [bm.verts.new(p - o) for p in (p0, p1, p2, p3)]
    for fv in [(0,1,2,3),(7,6,5,4),(0,4,5,1),(1,5,6,2),(2,6,7,3),(3,7,4,0)]:
        try:
            f = bm.faces.new([v[k] for k in fv])
            f.material_index = mat_idx
        except ValueError:
            pass


def add_box(bm, center, sx, sy, sz, mat_idx=0):
    hx, hy, hz = sx * 0.5, sy * 0.5, sz * 0.5
    cx, cy, cz = center
    r0 = [Vector((cx - hx, cy - hy, cz - hz)), Vector((cx + hx, cy - hy, cz - hz)), Vector((cx + hx, cy + hy, cz - hz)), Vector((cx - hx, cy + hy, cz - hz))]
    r1 = [Vector((cx - hx, cy - hy, cz + hz)), Vector((cx + hx, cy - hy, cz + hz)), Vector((cx + hx, cy + hy, cz + hz)), Vector((cx - hx, cy + hy, cz + hz))]
    add_loft(bm, [r0, r1], mat_idx=mat_idx)


def fin(name, bm, mats, col, bev=0.0):
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    if bev > 0:
        es = [e for e in bm.edges if len(e.link_faces) == 2 and e.calc_face_angle(0.0) > math.radians(56)]
        if es:
            bmesh.ops.bevel(bm, geom=es, offset=bev, segments=1, affect="EDGES", clamp_overlap=True)
    bmesh.ops.triangulate(bm, faces=bm.faces)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    mesh = bpy.data.meshes.new(name)
    bm.to_mesh(mesh)
    bm.free()
    for p in mesh.polygons:
        p.use_smooth = False
    obj = bpy.data.objects.new(name, mesh)
    col.objects.link(obj)
    for m in mats:
        obj.data.materials.append(m)
    return obj


# =============================================================================
# CRÁNEO STYLIZED LOW-POLY REAL (< 1,200 tris, reutilizable para Esqueletos y Báculo)
# =============================================================================
def build_real_skull_parts(center, scale, prefix, m_bone, m_dark, m_eye, col):
    """
    Creates 3 clean sub-meshes:
      - {prefix}        : Bone cranium + sculpted cheekbones + brow ridge + jaw + stylized teeth
      - {prefix}_Sockets: Deep dark eye sockets + triangular nasal cavity
      - {prefix}_Eyes   : Two small glowing spectral green eye pupils
    """
    cx, cy, cz = center
    s = scale

    # 1. Bone Skull (Cranium + Brow + Cheekbones + Maxilla + Mandible + Teeth)
    bm_bone = bmesh.new()
    # Cranial dome (rounded/faceted skull profile, wider at temples, narrower at jaw)
    dome_rings = [
        oval((cx, cy + 0.01 * s, cz + 0.02 * s), 0.072 * s, 0.088 * s, 10),  # skull base
        oval((cx, cy - 0.005 * s, cz + 0.07 * s), 0.095 * s, 0.108 * s, 10), # cheekbones / zygomatic
        oval((cx, cy - 0.008 * s, cz + 0.125 * s), 0.102 * s, 0.116 * s, 10),# brow ridge
        oval((cx, cy + 0.005 * s, cz + 0.185 * s), 0.104 * s, 0.118 * s, 10),# forehead / temples
        oval((cx, cy + 0.015 * s, cz + 0.230 * s), 0.082 * s, 0.095 * s, 10),# upper cranium
        oval((cx, cy + 0.020 * s, cz + 0.255 * s), 0.042 * s, 0.050 * s, 10),# crown
    ]
    add_loft(bm_bone, dome_rings, 0)

    # Prominent brow ridge overhang
    add_box(bm_bone, (cx, cy - 0.108 * s, cz + 0.145 * s), 0.155 * s, 0.036 * s, 0.026 * s, 0)
    # Sculpted cheekbones (left & right zygomatic arches)
    for side in (-1, 1):
        add_box(bm_bone, (cx + side * 0.078 * s, cy - 0.092 * s, cz + 0.078 * s), 0.048 * s, 0.045 * s, 0.034 * s, 0)

    # Upper jaw (maxilla) & nasal bridge
    add_box(bm_bone, (cx, cy - 0.098 * s, cz + 0.035 * s), 0.098 * s, 0.048 * s, 0.032 * s, 0)
    add_box(bm_bone, (cx, cy - 0.112 * s, cz + 0.110 * s), 0.022 * s, 0.030 * s, 0.050 * s, 0)

    # Lower jaw (mandible) + stylized teeth row
    add_box(bm_bone, (cx, cy - 0.088 * s, cz - 0.024 * s), 0.086 * s, 0.068 * s, 0.024 * s, 0)
    for side in (-1, 1):
        # Jaw hinge arms
        add_box(bm_bone, (cx + side * 0.056 * s, cy - 0.035 * s, cz + 0.008 * s), 0.020 * s, 0.052 * s, 0.064 * s, 0)
    # 5 stylized upper & lower teeth
    for ti in range(-2, 3):
        tx = cx + ti * 0.019 * s
        add_box(bm_bone, (tx, cy - 0.116 * s, cz + 0.014 * s), 0.012 * s, 0.014 * s, 0.018 * s, 0)
        add_box(bm_bone, (tx, cy - 0.112 * s, cz - 0.008 * s), 0.012 * s, 0.014 * s, 0.016 * s, 0)

    skull_obj = fin(prefix, bm_bone, [m_bone], col, bev=0.002 * s)

    # 2. Deep Black Eye Sockets + Triangular Nasal Cavity
    bm_sock = bmesh.new()
    for side in (-1, 1):
        add_box(bm_sock, (cx + side * 0.044 * s, cy - 0.112 * s, cz + 0.112 * s), 0.044 * s, 0.024 * s, 0.038 * s, 0)
    # Triangular nasal cavity
    add_spike(bm_sock, Vector((cx, cy - 0.118 * s, cz + 0.056 * s)), Vector((cx, cy - 0.118 * s, cz + 0.095 * s)), 0.018 * s, 4, 0)
    # Dark mouth gap between teeth
    add_box(bm_sock, (cx, cy - 0.106 * s, cz + 0.003 * s), 0.082 * s, 0.018 * s, 0.020 * s, 0)
    sock_obj = fin(prefix + "_Sockets", bm_sock, [m_dark], col)

    # 3. Two Small Glowing Spectral Green Eye Pupils
    bm_eye = bmesh.new()
    for side in (-1, 1):
        add_box(bm_eye, (cx + side * 0.044 * s, cy - 0.125 * s, cz + 0.112 * s), 0.016 * s, 0.010 * s, 0.016 * s, 0)
    eye_obj = fin(prefix + "_Eyes", bm_eye, [m_eye], col)

    return [skull_obj, sock_obj, eye_obj]


def normalize_and_export(objs, target_h, fbx_name):
    all_z = [(o.matrix_world @ v.co).z for o in objs for v in o.data.vertices]
    min_z, max_z = min(all_z), max(all_z)
    sf = target_h / (max_z - min_z) if (max_z - min_z) > 0.01 else 1.0
    for o in objs:
        o.location.z -= min_z
    bpy.context.view_layer.update()
    for o in objs:
        o.scale = (sf, sf, sf)
        o.location *= sf
    bpy.context.view_layer.update()
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)

    tris = sum(sum(len(p.vertices) - 2 for p in o.data.polygons) for o in objs)
    fbx_path = os.path.join(EXPORT_DIR, fbx_name)
    bpy.ops.export_scene.fbx(
        filepath=fbx_path,
        use_selection=True,
        apply_scale_options="FBX_SCALE_ALL",
        path_mode="COPY",
        embed_textures=True,
        bake_space_transform=False,
    )
    return tris


def render_closeup(target_pos, cam_pos, fname):
    scene = bpy.context.scene
    scene.render.engine = "BLENDER_EEVEE"
    scene.render.resolution_x = 600
    scene.render.resolution_y = 600
    w = bpy.data.worlds.new("W")
    scene.world = w
    w.use_nodes = True
    bg = w.node_tree.nodes.get("Background")
    if bg:
        bg.inputs["Color"].default_value = (0.14, 0.13, 0.16, 1.0)
        bg.inputs["Strength"].default_value = 0.85
    for lname, loc, en in [("K", (-1.0, -2.0, target_pos.z + 0.6), 90), ("F", (1.2, -1.5, target_pos.z), 45)]:
        ld = bpy.data.lights.new(lname, type="POINT")
        ld.energy = en
        lo = bpy.data.objects.new(lname, ld)
        lo.location = loc
        scene.collection.objects.link(lo)
    cd = bpy.data.cameras.new("C")
    cd.lens = 55
    co = bpy.data.objects.new("C", cd)
    scene.collection.objects.link(co)
    scene.camera = co
    co.location = cam_pos
    co.rotation_euler = (target_pos - cam_pos).normalized().to_track_quat("-Z", "Y").to_euler()
    out_p = os.path.join(PREVIEW_DIR, fname)
    scene.render.filepath = out_p
    bpy.ops.render.render(write_still=True)
    return out_p


def rebuild_summoned_skeleton():
    clear_scene()
    col = bpy.data.collections.new("SummonedSkeleton")
    bpy.context.scene.collection.children.link(col)
    m_bone = make_mat("Skel_Bone", (0.80, 0.77, 0.70), rough=0.60)
    m_dark = make_mat("Skel_Socket", (0.04, 0.04, 0.05), rough=0.95)
    m_eye = make_mat("Skel_EyeGreen", (0.27, 1.0, 0.55), rough=0.2, emit=(0.27, 1.0, 0.55), emit_s=5.5)
    m_rust = make_mat("Skel_Dagger", (0.28, 0.24, 0.22), rough=0.50, metal=0.82)

    objs = []
    # Real sculpted skull (Head + Head_Sockets + Head_Eyes)
    skull_parts = build_real_skull_parts((0, 0, 1.48), 1.05, "Head", m_bone, m_dark, m_eye, col)
    head_tris = sum(sum(len(p.vertices) - 2 for p in o.data.polygons) for o in skull_parts)
    objs.extend(skull_parts)

    # Ribcage UpperTorso
    bm = bmesh.new()
    add_chain(bm, [Vector((0, 0, 0.96)), Vector((0, 0, 1.44))], [(0.030, 0.030), (0.030, 0.030)], 5, 0)
    for rz in (1.14, 1.24, 1.34):
        add_loft(bm, [oval((0, 0, rz - 0.016), 0.13, 0.085, 6), oval((0, 0, rz + 0.016), 0.135, 0.088, 6)], 0)
    objs.append(fin("UpperTorso", bm, [m_bone], col))

    bm = bmesh.new()
    add_loft(bm, [oval((0, 0, 0.86), 0.11, 0.075, 6), oval((0, 0, 0.96), 0.12, 0.08, 6)], 0)
    objs.append(fin("LowerTorso", bm, [m_bone], col))

    for side, prefix in ((1.0, "Left"), (-1.0, "Right")):
        bm = bmesh.new()
        add_chain(bm, [Vector((side * 0.16, 0, 1.36)), Vector((side * 0.25, 0, 1.12))], [(0.028, 0.028), (0.024, 0.024)], 5, 0)
        objs.append(fin(prefix + "UpperArm", bm, [m_bone], col))
        bm = bmesh.new()
        add_chain(bm, [Vector((side * 0.25, 0, 1.12)), Vector((side * 0.30, -0.04, 0.88))], [(0.024, 0.024), (0.020, 0.020)], 5, 0)
        objs.append(fin(prefix + "LowerArm", bm, [m_bone], col))

    bm = bmesh.new()
    add_spike(bm, Vector((-0.30, -0.04, 0.88)), Vector((-0.32, -0.52, 0.78)), 0.028, 4, 0)
    objs.append(fin("RightHand_Dagger", bm, [m_rust], col))

    for side, prefix in ((1.0, "Left"), (-1.0, "Right")):
        bm = bmesh.new()
        add_chain(bm, [Vector((side * 0.08, 0, 0.88)), Vector((side * 0.09, 0, 0.46))], [(0.032, 0.032), (0.026, 0.026)], 5, 0)
        objs.append(fin(prefix + "UpperLeg", bm, [m_bone], col))
        bm = bmesh.new()
        add_chain(bm, [Vector((side * 0.09, 0, 0.46)), Vector((side * 0.09, 0, 0.04)), Vector((side * 0.09, -0.06, 0.0))], [(0.026, 0.026), (0.022, 0.022), (0.028, 0.055)], 5, 0)
        objs.append(fin(prefix + "LowerLeg", bm, [m_bone], col))

    total_tris = normalize_and_export(objs, 1.75, "SummonedSkeleton.fbx")
    qa_skull = render_closeup(Vector((0, 0, 1.56)), Vector((0.0, -0.78, 1.56)), "qa_skull_closeup.png")
    return {"total_tris": total_tris, "head_tris": head_tris, "qa_skull": qa_skull}


def rebuild_bella_aurora():
    clear_scene()
    col = bpy.data.collections.new("BellaAurora")
    bpy.context.scene.collection.children.link(col)
    m_robe = make_mat("BA_Robe", (0.11, 0.10, 0.125), rough=0.88)
    m_skin = make_mat("BA_Skin", (0.70, 0.66, 0.67), rough=0.65)
    m_horn = make_mat("BA_Horn", (0.27, 0.24, 0.23), rough=0.72)
    m_wrap = make_mat("BA_Bandage", (0.51, 0.48, 0.44), rough=0.85)
    m_wood = make_mat("BA_Wood", (0.23, 0.16, 0.13), rough=0.78)
    m_bone = make_mat("BA_Bone", (0.76, 0.74, 0.67), rough=0.58)
    m_dark = make_mat("BA_Socket", (0.05, 0.05, 0.06), rough=0.95)
    m_eye = make_mat("BA_EyeGreen", (0.27, 1.0, 0.55), rough=0.2, emit=(0.27, 1.0, 0.55), emit_s=5.5)

    objs = []
    # Separate single-material MeshParts so Roblox Studio paints every single part cleanly!
    bm = bmesh.new()
    add_loft(bm, [oval((0, 0, 1.56), 0.06, 0.065, 8), oval((0, -0.01, 1.68), 0.085, 0.095, 8), oval((0, 0, 1.82), 0.095, 0.105, 8), oval((0, 0, 1.90), 0.05, 0.06, 8)], 0)
    objs.append(fin("Head", bm, [m_skin], col, 0.003))

    bm = bmesh.new()
    add_loft(bm, [oval((0, -0.01, 1.70), 0.105, 0.115, 8), oval((0, 0, 1.84), 0.11, 0.118, 8), oval((0, 0.01, 1.92), 0.065, 0.075, 8)], 0)
    objs.append(fin("Head_Veil", bm, [m_robe], col, 0.003))

    bm = bmesh.new()
    for s in (-1, 1):
        add_chain(bm, [Vector((s * 0.08, 0.0, 1.84)), Vector((s * 0.22, -0.01, 1.88)), Vector((s * 0.34, 0.01, 1.80))], [(0.042, 0.044), (0.034, 0.036), (0.012, 0.012)], 6, 0)
    objs.append(fin("Head_Horns", bm, [m_horn], col, 0.002))

    bm = bmesh.new()
    for s in (-1, 1):
        add_plate(bm, Vector((s * 0.27, -0.02, 1.84)), Vector((s * 0.32, -0.02, 1.82)), Vector((s * 0.32, -0.02, 1.66)), Vector((s * 0.27, -0.02, 1.68)), 0.012, 0)
    objs.append(fin("Head_Bandages", bm, [m_wrap], col))

    bm = bmesh.new()
    add_loft(bm, [oval((0, 0, 1.14), 0.11, 0.09, 8), oval((0, -0.01, 1.34), 0.15, 0.11, 8), oval((0, 0, 1.50), 0.18, 0.11, 8), oval((0, 0, 1.58), 0.07, 0.07, 8)], 0)
    add_loft(bm, [oval((0, 0.01, 1.32), 0.25, 0.17, 10), oval((0, 0.01, 1.48), 0.23, 0.15, 10), oval((0, 0.01, 1.56), 0.11, 0.11, 10)], 0)
    objs.append(fin("UpperTorso", bm, [m_robe], col, 0.004))

    bm = bmesh.new()
    add_loft(bm, [oval((0, 0, 1.00), 0.16, 0.13, 8), oval((0, 0, 1.15), 0.13, 0.11, 8)], 0)
    add_plate(bm, Vector((-0.09, -0.12, 1.08)), Vector((0.09, -0.12, 1.08)), Vector((0.12, -0.15, 0.16)), Vector((-0.12, -0.15, 0.16)), 0.02, 0)
    add_plate(bm, Vector((-0.18, 0.12, 1.10)), Vector((0.18, 0.12, 1.10)), Vector((0.28, 0.18, 0.10)), Vector((-0.28, 0.18, 0.10)), 0.022, 0)
    objs.append(fin("LowerTorso", bm, [m_robe], col, 0.003))

    for side, prefix in ((1.0, "Left"), (-1.0, "Right")):
        bm = bmesh.new()
        add_chain(bm, [Vector((side * 0.19, 0, 1.48)), Vector((side * 0.30, -0.02, 1.26))], [(0.046, 0.044), (0.036, 0.036)], 6, 0)
        objs.append(fin(prefix + "UpperArm", bm, [m_skin], col, 0.003))
        bm = bmesh.new()
        add_chain(bm, [Vector((side * 0.30, -0.02, 1.26)), Vector((side * 0.38, -0.10, 1.14))], [(0.036, 0.036), (0.028, 0.026)], 6, 0)
        objs.append(fin(prefix + "LowerArm", bm, [m_skin], col, 0.003))

    bm = bmesh.new()
    add_chain(bm, [Vector((-0.34, -0.15, 1.16)), Vector((-0.46, -0.15, 1.14))], [(0.035, 0.035), (0.035, 0.035)], 6, 0)
    objs.append(fin("RightHand_Scroll", bm, [m_wrap], col))

    # Staff separated into Wood Pole + Ribcage Bones + Real Sculpted Skull + Eyes!
    sx, sy = 0.40, -0.10
    bm = bmesh.new()
    add_chain(bm, [Vector((sx, sy, 0.02)), Vector((sx, sy, 1.14)), Vector((sx, sy, 1.88))], [(0.020, 0.020), (0.024, 0.024), (0.022, 0.022)], 6, 0)
    objs.append(fin("LeftHand_StaffWood", bm, [m_wood], col))

    bm = bmesh.new()
    for rz in (1.56, 1.63, 1.70, 1.77):
        add_loft(bm, [oval((sx, sy, rz - 0.012), 0.09, 0.07, 7), oval((sx, sy, rz + 0.012), 0.095, 0.075, 7)], 0)
    objs.append(fin("LeftHand_StaffRibs", bm, [m_bone], col))

    # Reuse the EXACT same real sculpted skull on top of Bella Aurora's staff!
    objs.extend(build_real_skull_parts((sx, sy, 1.88), 0.85, "LeftHand_StaffSkull", m_bone, m_dark, m_eye, col))

    for side, prefix in ((1.0, "Left"), (-1.0, "Right")):
        bm = bmesh.new()
        add_chain(bm, [Vector((side * 0.09, 0, 1.04)), Vector((side * 0.10, -0.01, 0.56))], [(0.064, 0.068), (0.048, 0.050)], 6, 0)
        objs.append(fin(prefix + "UpperLeg", bm, [m_skin], col, 0.003))
        bm = bmesh.new()
        add_chain(bm, [Vector((side * 0.10, -0.01, 0.56)), Vector((side * 0.10, 0.0, 0.08)), Vector((side * 0.10, -0.05, 0.0))], [(0.048, 0.050), (0.032, 0.034), (0.034, 0.065)], 6, 0)
        objs.append(fin(prefix + "LowerLeg", bm, [m_skin], col, 0.003))

    total_tris = normalize_and_export(objs, 2.00, "BellaAurora.fbx")
    return {"total_tris": total_tris, "parts": len(objs)}


if __name__ == "__main__":
    s_res = rebuild_summoned_skeleton()
    b_res = rebuild_bella_aurora()
    print("SKULL_AND_BELLA_FIX:", {"skeleton": s_res, "bella_aurora": b_res})
