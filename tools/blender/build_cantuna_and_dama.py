"""
build_cantuna_and_dama.py — 2 Stylized Low-Poly Dark Fantasy Characters (Blender 5.3.0)
1. Cantuna_NPC  (1.85 m): Sombrero con banda y plumas, poncho andino con flecos, faja, bolso cruzado, brazos cruzados, sandalias.
2. LaDamaTapada (2.30 m): Velo negro largo, corona metálica fina, vestido largo desgarrado + espinas de sombra en base,
   garras + incensario metálico con cadena (LeftHand_CenserAttachment).

Separate single-material MeshParts for crisp direct painting in Roblox Studio (Rule #8).
"""

import math
import os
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


def make_mat(name, rgb, rough=0.7, metal=0.0):
    mat = bpy.data.materials.new(name=name)
    mat.use_nodes = True
    nt = mat.node_tree
    nt.nodes.clear()
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
    bsdf.inputs["Base Color"].default_value = (rgb[0], rgb[1], rgb[2], 1.0)
    bsdf.inputs["Roughness"].default_value = rough
    bsdf.inputs["Metallic"].default_value = metal
    nt.links.new(bsdf.outputs["BSDF"], out.inputs["Surface"])
    return mat


def add_loft(bm, rings, cap_s=True, cap_e=True):
    vr = [[bm.verts.new(v) for v in r] for r in rings]
    n = len(vr[0])
    for i in range(len(vr) - 1):
        r0, r1 = vr[i], vr[i + 1]
        for j in range(n):
            jn = (j + 1) % n
            try:
                bm.faces.new((r0[j], r0[jn], r1[jn], r1[j]))
            except ValueError:
                pass
    if cap_s and n >= 3:
        try:
            bm.faces.new(list(reversed(vr[0])))
        except ValueError:
            pass
    if cap_e and n >= 3:
        try:
            bm.faces.new(vr[-1])
        except ValueError:
            pass


def oval(c, rx, ry, segs=8):
    return [Vector((c[0] + math.cos(2 * math.pi * i / segs) * rx, c[1] + math.sin(2 * math.pi * i / segs) * ry, c[2])) for i in range(segs)]


def add_chain(bm, pts, rads, segs=6):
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
    add_loft(bm, rings)


def add_spike(bm, b, t, r=0.02, segs=4):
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
            bm.faces.new((bv[i], bv[(i + 1) % segs], tv))
        except ValueError:
            pass
    try:
        bm.faces.new(list(reversed(bv)))
    except ValueError:
        pass


def add_plate(bm, p0, p1, p2, p3, thick=0.025):
    nv = (p1 - p0).cross(p3 - p0)
    nv = nv.normalized() if nv.length > 1e-6 else Vector((0, -1, 0))
    o = nv * (thick * 0.5)
    v = [bm.verts.new(p + o) for p in (p0, p1, p2, p3)] + [bm.verts.new(p - o) for p in (p0, p1, p2, p3)]
    for fv in [(0,1,2,3),(7,6,5,4),(0,4,5,1),(1,5,6,2),(2,6,7,3),(3,7,4,0)]:
        try:
            bm.faces.new([v[k] for k in fv])
        except ValueError:
            pass


def fin(name, bm, mat, col, bev=0.0):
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
    obj.data.materials.append(mat)
    return obj


def export_and_preview(objs, target_h, fbx_name, prev_name):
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
    fbx_p = os.path.join(EXPORT_DIR, fbx_name)
    bpy.ops.export_scene.fbx(
        filepath=fbx_p,
        use_selection=True,
        apply_scale_options="FBX_SCALE_ALL",
        path_mode="COPY",
        embed_textures=True,
        bake_space_transform=False,
    )

    scene = bpy.context.scene
    scene.render.engine = "BLENDER_EEVEE"
    scene.render.resolution_x = 580
    scene.render.resolution_y = 580
    w = bpy.data.worlds.new("W")
    scene.world = w
    w.use_nodes = True
    bg = w.node_tree.nodes.get("Background")
    if bg:
        bg.inputs["Color"].default_value = (0.14, 0.13, 0.16, 1.0)
        bg.inputs["Strength"].default_value = 0.85
    for ln, loc, en in [("K", (-2.0, -3.2, target_h * 1.1), 220), ("F", (2.4, -2.2, target_h * 0.7), 120)]:
        ld = bpy.data.lights.new(ln, type="POINT")
        ld.energy = en
        lo = bpy.data.objects.new(ln, ld)
        lo.location = loc
        scene.collection.objects.link(lo)
    cd = bpy.data.cameras.new("C")
    cd.lens = 48
    co = bpy.data.objects.new("C", cd)
    scene.collection.objects.link(co)
    scene.camera = co
    co.location = Vector((-target_h * 0.75, -target_h * 1.45, target_h * 0.56))
    co.rotation_euler = (Vector((0, 0, target_h * 0.50)) - co.location).normalized().to_track_quat("-Z", "Y").to_euler()
    qp = os.path.join(PREVIEW_DIR, prev_name)
    scene.render.filepath = qp
    bpy.ops.render.render(write_still=True)
    return {"name": fbx_name, "tris": tris, "height_m": target_h, "parts": len(objs), "qa": qp}


# =============================================================================
# 1. CANTUÑA (1.85 m, Sombrero con banda/plumas, Poncho andino, Faja, Bolso, Brazos cruzados)
# =============================================================================
def build_cantuna():
    clear_scene()
    col = bpy.data.collections.new("Cantuna_NPC")
    bpy.context.scene.collection.children.link(col)
    m_skin = make_mat("C_Skin", (0.72, 0.51, 0.37), 0.68)
    m_poncho = make_mat("C_Poncho", (0.57, 0.125, 0.125), 0.88)
    m_trim = make_mat("C_Trim", (0.75, 0.58, 0.22), 0.75)
    m_shirt = make_mat("C_Shirt", (0.86, 0.83, 0.77), 0.82)
    m_dark = make_mat("C_DarkBrown", (0.18, 0.13, 0.11), 0.82)

    objs = []
    # Head (warm face + dark curly hair behind)
    bm = bmesh.new()
    add_loft(bm, [oval((0, 0, 1.38), 0.068, 0.072, 8), oval((0, -0.01, 1.49), 0.095, 0.105, 8), oval((0, 0, 1.61), 0.102, 0.112, 8), oval((0, 0, 1.69), 0.068, 0.075, 8)])
    objs.append(fin("Head", bm, m_skin, col, 0.003))

    bm = bmesh.new()
    add_loft(bm, [oval((0, 0.03, 1.42), 0.115, 0.095, 8), oval((0, 0.02, 1.56), 0.118, 0.105, 8), oval((0, 0.01, 1.66), 0.105, 0.105, 8)])
    objs.append(fin("Head_Hair", bm, m_dark, col))

    # Andean Hat (brim + crown) + Decorated Band + Small Feathers
    bm = bmesh.new()
    add_loft(bm, [oval((0, 0, 1.63), 0.23, 0.24, 12), oval((0, 0, 1.655), 0.23, 0.24, 12), oval((0, 0, 1.66), 0.125, 0.135, 12), oval((0, 0, 1.79), 0.112, 0.122, 12), oval((0, 0, 1.83), 0.06, 0.07, 12)])
    objs.append(fin("Hat", bm, m_dark, col, 0.003))

    bm = bmesh.new()
    add_loft(bm, [oval((0, 0, 1.665), 0.128, 0.138, 12), oval((0, 0, 1.705), 0.125, 0.135, 12)])
    add_spike(bm, Vector((-0.12, -0.02, 1.69)), Vector((-0.24, -0.04, 1.82)), 0.018, 4)
    add_spike(bm, Vector((-0.11, 0.01, 1.69)), Vector((-0.20, 0.02, 1.84)), 0.016, 4)
    objs.append(fin("Hat_BandAndFeathers", bm, m_trim, col))

    # Poncho Andino con flecos (UpperTorso)
    bm = bmesh.new()
    add_loft(bm, [
        oval((0, 0.02, 0.78), 0.34, 0.24, 10),
        oval((0, 0.01, 1.04), 0.30, 0.21, 10),
        oval((0, 0.00, 1.28), 0.26, 0.18, 10),
        oval((0, 0.00, 1.39), 0.12, 0.11, 10),
    ])
    objs.append(fin("UpperTorso", bm, m_poncho, col, 0.004))

    # Shirt + Crossed Arms in front of chest (relaxed iconic pose)
    bm = bmesh.new()
    add_chain(bm, [Vector((-0.22, -0.06, 1.24)), Vector((-0.24, -0.14, 1.08)), Vector((0.12, -0.20, 1.08))], [(0.058, 0.058), (0.052, 0.052), (0.044, 0.044)], 6)
    add_chain(bm, [Vector((0.22, -0.06, 1.24)), Vector((0.24, -0.14, 1.12)), Vector((-0.12, -0.21, 1.12))], [(0.058, 0.058), (0.052, 0.052), (0.044, 0.044)], 6)
    objs.append(fin("CrossedArms_Shirt", bm, m_shirt, col, 0.003))

    # Faja decorada + Bolso cruzado lateral
    bm = bmesh.new()
    add_loft(bm, [oval((0, 0, 0.88), 0.23, 0.18, 10), oval((0, 0, 0.98), 0.22, 0.17, 10)])
    add_plate(bm, Vector((-0.06, -0.19, 0.92)), Vector((0.06, -0.19, 0.92)), Vector((0.07, -0.21, 0.56)), Vector((-0.07, -0.21, 0.56)), 0.02)
    # Crossbody Andean woven bag on left hip (+X)
    add_loft(bm, [oval((0.26, -0.02, 0.58), 0.06, 0.11, 6), oval((0.25, -0.02, 0.78), 0.05, 0.10, 6)])
    objs.append(fin("SashAndBag", bm, m_trim, col))

    # Pants + Leg Warmers + Sandals
    bm = bmesh.new()
    for s in (-1, 1):
        add_chain(bm, [Vector((s * 0.11, 0, 0.88)), Vector((s * 0.12, 0, 0.42))], [(0.088, 0.092), (0.068, 0.070)], 7)
    objs.append(fin("LowerTorso", bm, m_dark, col, 0.003))

    bm = bmesh.new()
    for s in (-1, 1):
        add_chain(bm, [Vector((s * 0.12, 0, 0.42)), Vector((s * 0.12, 0, 0.14))], [(0.074, 0.076), (0.070, 0.072)], 7)
    objs.append(fin("LegWarmers", bm, m_shirt, col))

    bm = bmesh.new()
    for s in (-1, 1):
        add_loft(bm, [oval((s * 0.12, -0.02, 0.00), 0.062, 0.12, 6), oval((s * 0.12, -0.01, 0.06), 0.058, 0.10, 6)])
    objs.append(fin("Sandals", bm, m_dark, col))

    return export_and_preview(objs, 1.85, "Cantuna_NPC.fbx", "qa_cantuna_npc.png")


# =============================================================================
# 2. LA DAMA TAPADA (2.30 m, Velo negro, Corona plata, Espinas sombra, Incensario)
# =============================================================================
def build_dama_tapada():
    clear_scene()
    col = bpy.data.collections.new("LaDamaTapada")
    bpy.context.scene.collection.children.link(col)
    m_black = make_mat("D_BlackVeil", (0.07, 0.07, 0.086), 0.88)
    m_pale = make_mat("D_Pale", (0.68, 0.68, 0.72), 0.70)
    m_silver = make_mat("D_Silver", (0.45, 0.46, 0.49), 0.35, 0.88)

    objs = []
    # Head (completely veiled in deep black cloth)
    bm = bmesh.new()
    add_loft(bm, [
        oval((0, 0.0, 1.82), 0.13, 0.12, 8),
        oval((0, -0.01, 1.98), 0.115, 0.125, 8),
        oval((0, 0.0, 2.14), 0.105, 0.118, 8),
        oval((0, 0.01, 2.24), 0.06, 0.07, 8),
    ])
    objs.append(fin("Head", bm, m_black, col, 0.003))

    # Thin aged silver crown on head
    bm = bmesh.new()
    add_loft(bm, [oval((0, 0, 2.14), 0.118, 0.128, 10), oval((0, 0, 2.165), 0.116, 0.126, 10)])
    for deg in (-50, -25, 0, 25, 50):
        a = math.radians(deg)
        b = Vector((math.sin(a) * 0.115, -math.cos(a) * 0.122, 2.16))
        add_spike(bm, b, b + Vector((math.sin(a) * 0.02, -0.01, 0.09 - abs(deg) * 0.0008)), 0.008, 4)
    objs.append(fin("Head_Crown", bm, m_silver, col))

    # Long pale spectral hair streaming behind veil
    bm = bmesh.new()
    for s in (-1, 1):
        add_chain(bm, [Vector((s * 0.09, 0.08, 2.08)), Vector((s * 0.22, 0.18, 1.65)), Vector((s * 0.34, 0.26, 1.22))], [(0.045, 0.035), (0.040, 0.030), (0.010, 0.008)], 5)
    objs.append(fin("Head_Hair", bm, m_pale, col))

    # Elongated spectral torso
    bm = bmesh.new()
    add_loft(bm, [oval((0, 0, 1.32), 0.12, 0.10, 8), oval((0, -0.01, 1.56), 0.16, 0.12, 8), oval((0, 0, 1.78), 0.18, 0.12, 8), oval((0, 0, 1.86), 0.08, 0.08, 8)])
    objs.append(fin("UpperTorso", bm, m_black, col, 0.003))

    # Long sweeping tattered black gown down to ground
    bm = bmesh.new()
    add_loft(bm, [
        oval((0, 0.04, 0.02), 0.44, 0.36, 12),
        oval((0, 0.02, 0.48), 0.26, 0.22, 12),
        oval((0, 0.00, 0.96), 0.19, 0.16, 12),
        oval((0, 0.00, 1.34), 0.14, 0.12, 12),
    ])
    objs.append(fin("LowerTorso", bm, m_black, col, 0.004))

    # Jagged grey-black shadow spikes rising around base of gown (iconic reference!)
    bm = bmesh.new()
    for i in range(14):
        a = (2 * math.pi * i) / 14
        bx = math.cos(a) * 0.42
        by = math.sin(a) * 0.36 + 0.04
        h = 0.26 + (i % 3) * 0.14
        add_spike(bm, Vector((bx, by, 0.0)), Vector((bx * 1.38, by * 1.38, h)), 0.032, 4)
    objs.append(fin("ShadowSpikes", bm, m_pale, col))

    # Right Arm (clawed tattered sleeve)
    bm = bmesh.new()
    add_chain(bm, [Vector((-0.19, 0, 1.74)), Vector((-0.30, -0.02, 1.42))], [(0.055, 0.052), (0.045, 0.045)], 6)
    objs.append(fin("RightUpperArm", bm, m_black, col))
    bm = bmesh.new()
    add_chain(bm, [Vector((-0.30, -0.02, 1.42)), Vector((-0.38, -0.06, 1.08))], [(0.048, 0.048), (0.030, 0.026)], 6)
    for dy in (-0.02, 0.0, 0.02):
        add_spike(bm, Vector((-0.38, -0.06 + dy, 1.08)), Vector((-0.44, -0.10 + dy, 0.92)), 0.010, 4)
    objs.append(fin("RightLowerArm", bm, m_black, col))

    # Left Arm extended outward holding hanging silver censer!
    bm = bmesh.new()
    add_chain(bm, [Vector((0.19, 0, 1.74)), Vector((0.40, -0.02, 1.56))], [(0.055, 0.052), (0.044, 0.044)], 6)
    objs.append(fin("LeftUpperArm", bm, m_black, col))
    bm = bmesh.new()
    add_chain(bm, [Vector((0.40, -0.02, 1.56)), Vector((0.64, -0.06, 1.46))], [(0.045, 0.045), (0.030, 0.025)], 6)
    for dz in (-0.02, 0.0, 0.02):
        add_spike(bm, Vector((0.64, -0.06, 1.46 + dz)), Vector((0.80, -0.08, 1.44 + dz * 1.6)), 0.010, 4)
    objs.append(fin("LeftLowerArm", bm, m_black, col))

    # LeftHand_CenserAttachment: Hanging Chain + Silver Gothic Censer
    bm = bmesh.new()
    cx, cy = 0.64, -0.06
    add_chain(bm, [Vector((cx, cy, 1.44)), Vector((cx, cy, 0.94))], [(0.012, 0.012), (0.012, 0.012)], 5)
    add_loft(bm, [
        oval((cx, cy, 0.72), 0.015, 0.015, 8),
        oval((cx, cy, 0.80), 0.075, 0.075, 8),
        oval((cx, cy, 0.88), 0.090, 0.090, 8),
        oval((cx, cy, 0.96), 0.045, 0.045, 8),
    ])
    objs.append(fin("LeftHand_CenserAttachment", bm, m_silver, col))

    return export_and_preview(objs, 2.30, "LaDamaTapada.fbx", "qa_la_dama_tapada.png")


if __name__ == "__main__":
    r1 = build_cantuna()
    r2 = build_dama_tapada()
    print("CANTUNA_AND_DAMA_RESULT:", [r1, r2])
