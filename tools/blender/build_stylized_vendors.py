"""
build_stylized_vendors.py — 3 Stylized Low-Poly Dark Fantasy Vendors (1.90 m each, Blender 5.3.0)
1. PotionVendor_Chaman.fbx      (El Chamán: rastas, pintura facial blanca, collar cráneo + cuentas rojas, poncho con plumas, cinturón con aros)
2. WeaponVendor_Espadachin.fbx  (El Espadachín: cabello negro largo, venda roja en ojos, marcas rojas, hakama + faja blanca, katana en espalda, cadenas)
3. ShieldVendor_Monja.fbx       (La Monja Oscura: velo/hábito negro, cabello borgoña con flequillo, piel espectral, ojos ámbar, doble cruz dorada)

STRICT ANTI-GRAY RULE: Every garment/detail is exported as a SEPARATE single-material MeshPart with clear names
(Hair, Skin, Cloak, Chains, Cross, Sword, Eyes, etc.) for guaranteed direct Color3 + Material painting in Roblox Studio.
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


def make_mat(name, rgb, rough=0.72, metal=0.0, emit=None, emit_s=0.0):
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


def add_plate(bm, p0, p1, p2, p3, thick=0.022):
    nv = (p1 - p0).cross(p3 - p0)
    nv = nv.normalized() if nv.length > 1e-6 else Vector((0, -1, 0))
    o = nv * (thick * 0.5)
    v = [bm.verts.new(p + o) for p in (p0, p1, p2, p3)] + [bm.verts.new(p - o) for p in (p0, p1, p2, p3)]
    for fv in [(0,1,2,3),(7,6,5,4),(0,4,5,1),(1,5,6,2),(2,6,7,3),(3,7,4,0)]:
        try:
            bm.faces.new([v[k] for k in fv])
        except ValueError:
            pass


def add_box(bm, c, sx, sy, sz):
    hx, hy, hz = sx * 0.5, sy * 0.5, sz * 0.5
    cx, cy, cz = c
    r0 = [Vector((cx-hx, cy-hy, cz-hz)), Vector((cx+hx, cy-hy, cz-hz)), Vector((cx+hx, cy+hy, cz-hz)), Vector((cx-hx, cy+hy, cz-hz))]
    r1 = [Vector((cx-hx, cy-hy, cz+hz)), Vector((cx+hx, cy-hy, cz+hz)), Vector((cx+hx, cy+hy, cz+hz)), Vector((cx-hx, cy+hy, cz+hz))]
    add_loft(bm, [r0, r1])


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
    scene.render.resolution_x = 560
    scene.render.resolution_y = 560
    w = bpy.data.worlds.new("W")
    scene.world = w
    w.use_nodes = True
    bg = w.node_tree.nodes.get("Background")
    if bg:
        bg.inputs["Color"].default_value = (0.14, 0.13, 0.16, 1.0)
        bg.inputs["Strength"].default_value = 0.85
    for ln, loc, en in [("K", (-1.8, -3.0, 2.2), 200), ("F", (2.2, -2.0, 1.4), 110)]:
        ld = bpy.data.lights.new(ln, type="POINT")
        ld.energy = en
        lo = bpy.data.objects.new(ln, ld)
        lo.location = loc
        scene.collection.objects.link(lo)
    cd = bpy.data.cameras.new("C")
    cd.lens = 50
    co = bpy.data.objects.new("C", cd)
    scene.collection.objects.link(co)
    scene.camera = co
    co.location = Vector((-1.1, -2.75, 1.05))
    co.rotation_euler = (Vector((0, 0, 0.96)) - co.location).normalized().to_track_quat("-Z", "Y").to_euler()
    qp = os.path.join(PREVIEW_DIR, prev_name)
    scene.render.filepath = qp
    bpy.ops.render.render(write_still=True)
    return {"name": fbx_name, "tris": tris, "parts": len(objs), "qa": qp}


# =============================================================================
# 1. EL CHAMÁN — PotionVendor_Chaman (1.90 m)
# =============================================================================
def build_chaman():
    clear_scene()
    col = bpy.data.collections.new("PotionVendor_Chaman")
    bpy.context.scene.collection.children.link(col)
    m_dark = make_mat("Ch_Dark", (0.11, 0.086, 0.078), 0.88)
    m_skin = make_mat("Ch_Skin", (0.57, 0.38, 0.28), 0.68)
    m_paint = make_mat("Ch_FacePaint", (0.88, 0.86, 0.83), 0.72)
    m_bone = make_mat("Ch_Bone", (0.80, 0.78, 0.71), 0.65)
    m_red = make_mat("Ch_RedBeads", (0.71, 0.11, 0.125), 0.45)
    m_gold = make_mat("Ch_Gold", (0.82, 0.65, 0.22), 0.35, 0.85)
    m_leather = make_mat("Ch_Leather", (0.34, 0.19, 0.12), 0.76)

    objs = []
    # Head (warm brown skin) + White Skull Face Paint
    bm = bmesh.new()
    add_loft(bm, [oval((0, 0, 1.48), 0.065, 0.07, 8), oval((0, -0.01, 1.60), 0.095, 0.105, 8), oval((0, 0, 1.74), 0.10, 0.11, 8), oval((0, 0, 1.82), 0.06, 0.07, 8)])
    objs.append(fin("Head", bm, m_skin, col, 0.003))

    bm = bmesh.new()
    add_box(bm, (0, -0.104, 1.62), 0.11, 0.015, 0.09)
    objs.append(fin("FacePaint", bm, m_paint, col))

    # Long dark dreadlocks framing face & shoulders
    bm = bmesh.new()
    for i in range(10):
        a = math.radians(-125 + i * 27.8)
        sx, sy = math.sin(a), math.cos(a)
        add_chain(bm, [Vector((sx*0.10, sy*0.10, 1.78)), Vector((sx*0.17, sy*0.15, 1.42)), Vector((sx*0.20, sy*0.14, 1.05))], [(0.024,0.024),(0.022,0.022),(0.014,0.014)], 5)
    objs.append(fin("Hair", bm, m_dark, col))

    # Tattered Dark Cloak/Poncho with shoulder feathers (UpperTorso)
    bm = bmesh.new()
    add_loft(bm, [oval((0, 0.01, 0.86), 0.30, 0.22, 10), oval((0, 0, 1.15), 0.28, 0.20, 10), oval((0, 0, 1.42), 0.26, 0.18, 10), oval((0, 0, 1.50), 0.11, 0.10, 10)])
    for s in (-1, 1):
        for k in range(3):
            add_spike(bm, Vector((s*(0.24+k*0.03), 0.02, 1.44-k*0.04)), Vector((s*(0.38+k*0.04), 0.08, 1.32-k*0.06)), 0.018, 4)
    objs.append(fin("Cloak", bm, m_dark, col, 0.004))

    # Small Skull Necklace + Ritual Hip Rings (Bone)
    bm = bmesh.new()
    add_loft(bm, [oval((0, -0.17, 1.24), 0.045, 0.04, 7), oval((0, -0.18, 1.32), 0.062, 0.052, 7), oval((0, -0.17, 1.38), 0.042, 0.038, 7)])
    add_loft(bm, [oval((0.12, -0.20, 0.86), 0.065, 0.022, 8), oval((0.12, -0.20, 0.89), 0.065, 0.022, 8)])
    objs.append(fin("SkullNecklace", bm, m_bone, col))

    # Crimson Beads + Gold Earrings/Accents
    bm = bmesh.new()
    add_chain(bm, [Vector((-0.09, -0.13, 1.44)), Vector((-0.07, -0.19, 1.20)), Vector((0.0, -0.20, 1.12)), Vector((0.07, -0.19, 1.20)), Vector((0.09, -0.13, 1.44))], [(0.016,0.016)]*5, 5)
    objs.append(fin("RedBeads", bm, m_red, col))

    bm = bmesh.new()
    for s in (-1, 1):
        add_box(bm, (s*0.115, -0.02, 1.55), 0.02, 0.035, 0.045)
    objs.append(fin("GoldDetails", bm, m_gold, col))

    # Leather Belt
    bm = bmesh.new()
    add_loft(bm, [oval((0, 0, 0.84), 0.25, 0.19, 10), oval((0, 0, 0.94), 0.24, 0.18, 10)])
    objs.append(fin("Belt", bm, m_leather, col))

    # Arms (Skin) + Dark Pants/Boots (LowerTorso)
    bm = bmesh.new()
    for s in (-1, 1):
        add_chain(bm, [Vector((s*0.26, 0, 1.38)), Vector((s*0.33, -0.02, 1.06)), Vector((s*0.36, -0.04, 0.78))], [(0.052,0.052),(0.044,0.044),(0.036,0.034)], 6)
    objs.append(fin("Skin", bm, m_skin, col))

    bm = bmesh.new()
    for s in (-1, 1):
        add_chain(bm, [Vector((s*0.11, 0, 0.88)), Vector((s*0.12, 0, 0.44)), Vector((s*0.12, -0.02, 0.0))], [(0.088,0.092),(0.068,0.070),(0.062,0.11)], 6)
    objs.append(fin("LowerTorso", bm, m_dark, col))

    return export_and_preview(objs, 1.90, "PotionVendor_Chaman.fbx", "qa_vendor_chaman.png")


# =============================================================================
# 2. EL ESPADACHÍN — WeaponVendor_Espadachin (1.90 m)
# =============================================================================
def build_espadachin():
    clear_scene()
    col = bpy.data.collections.new("WeaponVendor_Espadachin")
    bpy.context.scene.collection.children.link(col)
    m_black = make_mat("Es_Black", (0.08, 0.08, 0.095), 0.86)
    m_skin = make_mat("Es_Skin", (0.80, 0.79, 0.78), 0.65)
    m_red = make_mat("Es_BloodRed", (0.53, 0.095, 0.11), 0.75)
    m_white = make_mat("Es_WhiteSash", (0.84, 0.82, 0.79), 0.84)
    m_chain = make_mat("Es_Chains", (0.27, 0.28, 0.31), 0.35, 0.90)
    m_scab = make_mat("Es_Scabbard", (0.23, 0.15, 0.125), 0.65)
    m_hilt = make_mat("Es_PurpleHilt", (0.31, 0.20, 0.37), 0.70)
    m_gold = make_mat("Es_Gold", (0.80, 0.65, 0.24), 0.32, 0.88)

    objs = []
    # Head (pale skin) + Red Eye Blindfold + Very Long Flowing Black Hair
    bm = bmesh.new()
    add_loft(bm, [oval((0, 0, 1.48), 0.06, 0.065, 8), oval((0, -0.01, 1.60), 0.088, 0.098, 8), oval((0, 0, 1.74), 0.095, 0.105, 8), oval((0, 0, 1.82), 0.055, 0.065, 8)])
    objs.append(fin("Head", bm, m_skin, col, 0.003))

    bm = bmesh.new()
    add_loft(bm, [oval((0, -0.01, 1.63), 0.098, 0.106, 8), oval((0, -0.01, 1.69), 0.098, 0.106, 8)])
    # Red neck wrap & forearm wraps
    add_loft(bm, [oval((0, 0, 1.44), 0.08, 0.082, 8), oval((0, 0, 1.52), 0.075, 0.078, 8)])
    for s in (-1, 1):
        add_chain(bm, [Vector((s*0.20, 0, 1.38)), Vector((s*0.26, -0.02, 1.02))], [(0.054,0.054),(0.044,0.044)], 6)
    objs.append(fin("RedBandages", bm, m_red, col))

    bm = bmesh.new()
    for i in range(9):
        a = math.radians(-115 + i * 28.8)
        sx, sy = math.sin(a), math.cos(a)
        add_chain(bm, [Vector((sx*0.10, sy*0.10, 1.78)), Vector((sx*0.24, sy*0.20, 1.15)), Vector((sx*0.42, sy*0.24, 0.45))], [(0.032,0.028),(0.038,0.026),(0.012,0.010)], 4)
    objs.append(fin("Hair", bm, m_black, col))

    # Pale Skin Torso, Hands & Feet
    bm = bmesh.new()
    add_loft(bm, [oval((0, 0, 0.96), 0.13, 0.10, 8), oval((0, -0.01, 1.24), 0.17, 0.12, 8), oval((0, 0, 1.44), 0.19, 0.12, 8)])
    for s in (-1, 1):
        add_chain(bm, [Vector((s*0.26, -0.02, 1.02)), Vector((s*0.27, -0.04, 0.84))], [(0.036,0.032),(0.028,0.022)], 5)
        add_loft(bm, [oval((s*0.12, -0.02, 0.0), 0.055, 0.11, 6), oval((s*0.12, 0.0, 0.12), 0.046, 0.055, 6)])
    objs.append(fin("Skin", bm, m_skin, col))

    # Tattered Black Hakama Skirt (LowerTorso) + Aged White Waist Sash
    bm = bmesh.new()
    add_loft(bm, [oval((0, 0, 0.22), 0.30, 0.22, 10), oval((0, 0, 0.62), 0.22, 0.17, 10), oval((0, 0, 0.98), 0.15, 0.12, 10)])
    objs.append(fin("Hakama", bm, m_black, col, 0.003))

    bm = bmesh.new()
    add_loft(bm, [oval((0, 0, 0.94), 0.17, 0.135, 10), oval((0, 0, 1.03), 0.165, 0.13, 10)])
    for s in (-1, 1):
        add_plate(bm, Vector((s*0.03, -0.14, 0.96)), Vector((s*0.12, -0.13, 0.96)), Vector((s*0.20, -0.18, 0.30)), Vector((s*0.10, -0.19, 0.34)), 0.018)
    objs.append(fin("WhiteSash", bm, m_white, col))

    # Metal Chains hanging from torso & wrists down to ankles
    bm = bmesh.new()
    for s in (-1, 1):
        add_chain(bm, [Vector((s*0.24, -0.04, 0.88)), Vector((s*0.28, -0.04, 0.45)), Vector((s*0.22, -0.02, 0.08))], [(0.018,0.018)]*3, 5)
    add_chain(bm, [Vector((0, -0.13, 1.42)), Vector((0, -0.15, 0.96))], [(0.018,0.018)]*2, 5)
    objs.append(fin("Chains", bm, m_chain, col))

    # Back Katana separated into Scabbard (brown), Hilt (purple), Gold Pommel/Tsuba
    bm = bmesh.new()
    add_chain(bm, [Vector((-0.34, 0.18, 0.18)), Vector((0.18, 0.16, 1.52))], [(0.026,0.018),(0.028,0.020)], 6)
    objs.append(fin("Sword_Scabbard", bm, m_scab, col))

    bm = bmesh.new()
    add_chain(bm, [Vector((0.18, 0.16, 1.52)), Vector((0.30, 0.15, 1.88))], [(0.022,0.018),(0.022,0.018)], 6)
    objs.append(fin("Sword_Hilt", bm, m_hilt, col))

    bm = bmesh.new()
    add_box(bm, (0.18, 0.16, 1.52), 0.085, 0.04, 0.025)
    add_box(bm, (0.30, 0.15, 1.89), 0.032, 0.032, 0.03)
    add_box(bm, (-0.34, 0.18, 0.17), 0.032, 0.026, 0.04)
    objs.append(fin("Sword_Gold", bm, m_gold, col))

    return export_and_preview(objs, 1.90, "WeaponVendor_Espadachin.fbx", "qa_vendor_espadachin.png")


# =============================================================================
# 3. LA MONJA OSCURA — ShieldVendor_Monja (1.90 m)
# =============================================================================
def build_monja():
    clear_scene()
    col = bpy.data.collections.new("ShieldVendor_Monja")
    bpy.context.scene.collection.children.link(col)
    m_black = make_mat("Mo_Black", (0.063, 0.063, 0.078), 0.90)
    m_hair = make_mat("Mo_BurgundyHair", (0.41, 0.095, 0.11), 0.65)
    m_skin = make_mat("Mo_PaleSkin", (0.725, 0.75, 0.775), 0.60)
    m_eye = make_mat("Mo_AmberEyes", (1.0, 0.725, 0.18), 0.15, 0.0, (1.0, 0.725, 0.18), 5.5)
    m_cross = make_mat("Mo_GoldCross", (0.69, 0.55, 0.22), 0.35, 0.88)

    objs = []
    # Pale Spectral Head, Neck, Chest Collar & Hands
    bm = bmesh.new()
    add_loft(bm, [oval((0, 0, 1.48), 0.055, 0.06, 8), oval((0, -0.01, 1.60), 0.082, 0.092, 8), oval((0, 0, 1.72), 0.088, 0.098, 8), oval((0, 0, 1.80), 0.055, 0.062, 8)])
    for s in (-1, 1):
        add_chain(bm, [Vector((s*0.24, -0.02, 0.98)), Vector((s*0.26, -0.04, 0.84))], [(0.032,0.026),(0.022,0.018)], 5)
    objs.append(fin("Skin", bm, m_skin, col, 0.003))

    # Glowing Amber Eyes (SEPARATE MeshPart so ONLY Eyes are Neon!)
    bm = bmesh.new()
    for sx in (-0.034, 0.034):
        add_box(bm, (sx, -0.094, 1.645), 0.020, 0.012, 0.012)
    objs.append(fin("Eyes", bm, m_eye, col))

    # Straight Dark Burgundy Hair with Bangs peeking under veil
    bm = bmesh.new()
    add_box(bm, (0, -0.092, 1.695), 0.145, 0.035, 0.065) # straight bangs
    for s in (-1, 1):
        add_plate(bm, Vector((s*0.065, -0.07, 1.72)), Vector((s*0.095, 0.02, 1.72)), Vector((s*0.115, 0.02, 1.24)), Vector((s*0.075, -0.07, 1.28)), 0.022)
    objs.append(fin("Hair", bm, m_hair, col))

    # Deep Matte Black Nun Veil (recessed behind face so pale face, burgundy bangs & amber eyes are clearly visible!)
    bm = bmesh.new()
    add_loft(bm, [oval((0, 0.10, 1.26), 0.25, 0.14, 10), oval((0, 0.08, 1.56), 0.15, 0.12, 10), oval((0, 0.05, 1.76), 0.115, 0.11, 10), oval((0, 0.03, 1.85), 0.070, 0.075, 10)])
    # Nun headpiece band over forehead
    add_box(bm, (0, -0.088, 1.745), 0.16, 0.045, 0.045)
    # Fitted gothic nun torso & sleeves
    add_loft(bm, [oval((0, 0, 0.98), 0.125, 0.10, 10), oval((0, -0.01, 1.22), 0.175, 0.135, 10), oval((0, 0, 1.44), 0.185, 0.12, 10)])
    for s in (-1, 1):
        add_chain(bm, [Vector((s*0.19, 0, 1.40)), Vector((s*0.24, -0.02, 0.98))], [(0.048,0.046),(0.038,0.036)], 6)
    # Sweeping floor-length skirt touching Z = 0
    add_loft(bm, [oval((0, 0.03, 0.0), 0.36, 0.30, 12), oval((0, 0.02, 0.45), 0.22, 0.19, 12), oval((0, 0, 0.98), 0.145, 0.12, 12)])
    objs.append(fin("Cloak", bm, m_black, col, 0.004))

    # Double Long Aged-Gold Cross hanging from waist
    bm = bmesh.new()
    # Upper smaller cross
    add_box(bm, (0, -0.148, 0.88), 0.024, 0.018, 0.12)
    add_box(bm, (0, -0.148, 0.90), 0.085, 0.018, 0.024)
    # Lower larger long cross
    add_box(bm, (0, -0.172, 0.62), 0.032, 0.022, 0.34)
    add_box(bm, (0, -0.172, 0.70), 0.145, 0.022, 0.032)
    objs.append(fin("Cross", bm, m_cross, col))

    return export_and_preview(objs, 1.90, "ShieldVendor_Monja.fbx", "qa_vendor_monja.png")


if __name__ == "__main__":
    r1 = build_chaman()
    r2 = build_espadachin()
    r3 = build_monja()
    print("VENDORS_REDESIGN_RESULT:", [r1, r2, r3])
