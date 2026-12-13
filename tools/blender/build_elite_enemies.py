"""
build_elite_enemies.py — 3 Stylized Low-Poly Dark Fantasy Enemy Models (Blender 5.3.0)
1. SpikedExecutioner (2.40 m, <= 8,500 tris) -> assets/exports/SpikedExecutioner.fbx
2. BoneNecromancer   (2.00 m, <= 8,500 tris) -> assets/exports/BoneNecromancer.fbx
3. SummonedSkeleton  (1.75 m, <  2,500 tris) -> assets/exports/SummonedSkeleton.fbx

All models use clean angular lofts & bevels (NO stacked primitive spheres/cylinders),
packed .png textures (Anti-White Rule), separated R15 Motor6D parts, and Auto-QA renders.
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


def make_packed_texture(name, base_rgb, variation=0.045, mode="metal", size=96, seed=1):
    rng = random.Random(seed)
    img = bpy.data.images.new(name=name, width=size, height=size, alpha=True)
    pixels = [0.0] * (size * size * 4)
    br, bg, bb = base_rgb
    for y in range(size):
        vy = y / size
        for x in range(size):
            n = rng.uniform(-variation, variation)
            if mode == "rust":
                plate = math.sin(y * 0.6) * variation * 0.5
                d = n * 0.55 + plate
                r, g, b = br + d * 1.2, bg + d * 0.7, bb + d * 0.7
            elif mode == "cloth":
                weave = math.sin(x * 0.8) * variation * 0.35 - 0.025 * (1.0 - vy)
                d = n * 0.45 + weave
                r, g, b = br + d, bg + d, bb + d
            elif mode == "bone":
                grain = math.sin(y * 0.5 + x * 0.15) * variation * 0.45
                d = n * 0.4 + grain
                r, g, b = br + d, bg + d * 0.95, bb + d * 0.85
            else:
                d = n * 0.45
                r, g, b = br + d, bg + d, bb + d
            idx = (y * size + x) * 4
            pixels[idx] = max(0.0, min(1.0, r))
            pixels[idx + 1] = max(0.0, min(1.0, g))
            pixels[idx + 2] = max(0.0, min(1.0, b))
            pixels[idx + 3] = 1.0
    img.pixels.foreach_set(pixels)
    img.pack()
    return img


def make_mat(name, rgb, rough=0.65, metal=0.0, emit=None, emit_s=0.0, mode="metal", seed=1):
    mat = bpy.data.materials.new(name=name)
    mat.use_nodes = True
    nt = mat.node_tree
    nt.nodes.clear()
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
    bsdf.inputs["Roughness"].default_value = rough
    bsdf.inputs["Metallic"].default_value = metal
    tex = nt.nodes.new("ShaderNodeTexImage")
    tex.image = make_packed_texture(f"Tex_{name}", rgb, 0.045, mode, 96, seed)
    nt.links.new(tex.outputs["Color"], bsdf.inputs["Base Color"])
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
    bpy.context.view_layer.objects.active = obj
    obj.select_set(True)
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.smart_project(angle_limit=math.radians(66), island_margin=0.02)
    bpy.ops.object.mode_set(mode="OBJECT")
    obj.select_set(False)
    return obj


def normalize_and_export(objs, target_h, fbx_name, preview_name):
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

    # Quick Auto-QA 3/4 render
    scene = bpy.context.scene
    scene.render.engine = "BLENDER_EEVEE"
    scene.render.resolution_x = 580
    scene.render.resolution_y = 580
    w = bpy.data.worlds.new("QAWorld")
    scene.world = w
    w.use_nodes = True
    bg = w.node_tree.nodes.get("Background")
    if bg:
        bg.inputs["Color"].default_value = (0.14, 0.13, 0.15, 1.0)
        bg.inputs["Strength"].default_value = 0.85
    for lname, loc, en, col in [
        ("K", (-2.2, -3.5, target_h * 1.15), 260, (1.0, 0.94, 0.88)),
        ("F", (2.6, -2.5, target_h * 0.7), 140, (0.78, 0.85, 1.0)),
        ("R", (0.2, 3.0, target_h * 1.1), 200, (1.0, 0.45, 0.35)),
    ]:
        ld = bpy.data.lights.new(lname, type="POINT")
        ld.energy, ld.color = en, col
        lo = bpy.data.objects.new(lname, ld)
        lo.location = loc
        scene.collection.objects.link(lo)
    cd = bpy.data.cameras.new("C")
    cd.lens = 48
    co = bpy.data.objects.new("C", cd)
    scene.collection.objects.link(co)
    scene.camera = co
    co.location = Vector((-target_h * 0.95, -target_h * 1.45, target_h * 0.62))
    co.rotation_euler = (Vector((0, 0, target_h * 0.50)) - co.location).normalized().to_track_quat("-Z", "Y").to_euler()
    qa_path = os.path.join(PREVIEW_DIR, preview_name)
    scene.render.filepath = qa_path
    bpy.ops.render.render(write_still=True)

    return {"name": fbx_name, "tris": tris, "height_m": target_h, "parts": len(objs), "qa": qa_path}


# =============================================================================
# 1. SPIKED EXECUTIONER (2.40 m, Heavy Rust-Blood Segmented Armor + Spiked Greatsword)
# =============================================================================

def build_spiked_executioner():
    clear_scene()
    col = bpy.data.collections.new("SpikedExecutioner")
    bpy.context.scene.collection.children.link(col)
    m_rust = make_mat("Exec_RustBlood", (0.28, 0.08, 0.09), rough=0.45, metal=0.82, mode="rust", seed=61)
    m_iron = make_mat("Exec_DarkIron", (0.11, 0.11, 0.13), rough=0.38, metal=0.90, mode="metal", seed=62)
    m_cloth = make_mat("Exec_DarkCloth", (0.08, 0.08, 0.09), rough=0.90, metal=0.0, mode="cloth", seed=63)
    m_blade = make_mat("Exec_BloodBlade", (0.38, 0.07, 0.08), rough=0.35, metal=0.85, mode="rust", seed=64)

    objs = []
    # Head (closed barred iron executioner helm)
    bm = bmesh.new()
    add_loft(bm, [oval((0, 0, 1.98), 0.11, 0.12, 8), oval((0, -0.01, 2.14), 0.135, 0.15, 8), oval((0, 0, 2.30), 0.12, 0.135, 8), oval((0, 0, 2.38), 0.06, 0.07, 8)], 0)
    for gz in (2.10, 2.15, 2.20):
        add_plate(bm, Vector((-0.09, -0.155, gz + 0.01)), Vector((0.09, -0.155, gz + 0.01)), Vector((0.09, -0.155, gz - 0.01)), Vector((-0.09, -0.155, gz - 0.01)), 0.015, 1)
    objs.append(fin("Head", bm, [m_iron, m_rust], col, 0.004))

    # UpperTorso (massive segmented rust-blood armor + scarf + shoulder/back metal spikes!)
    bm = bmesh.new()
    add_loft(bm, [
        oval((0, 0, 1.32), 0.23, 0.18, 8),
        oval((0, -0.01, 1.56), 0.28, 0.21, 8),
        oval((0, -0.01, 1.82), 0.34, 0.23, 8),
        oval((0, 0, 1.98), 0.22, 0.18, 8),
    ], 0)
    # Shoulder & back iron spikes radiating upward/outward (iconic reference silhouette)
    for s in (-1, 1):
        for idx, (ox, oz, tx, tz) in enumerate([
            (0.16, 1.95, 0.32, 2.24), (0.24, 1.91, 0.48, 2.18), (0.31, 1.84, 0.60, 2.04),
            (0.35, 1.76, 0.64, 1.86), (0.28, 1.88, 0.44, 2.26),
        ]):
            add_spike(bm, Vector((s * ox, 0.02 if idx < 4 else 0.14, oz)), Vector((s * tx, 0.04 if idx < 4 else 0.24, tz)), 0.018, 4, 1)
    # Dark scarf/mantle around neck
    add_loft(bm, [oval((0, 0, 1.88), 0.26, 0.21, 8), oval((0, 0, 1.98), 0.22, 0.19, 8)], 2)
    objs.append(fin("UpperTorso", bm, [m_rust, m_iron, m_cloth], col, 0.005))

    # LowerTorso (segmented faulds + tattered long black surcoat)
    bm = bmesh.new()
    add_loft(bm, [oval((0, 0, 1.05), 0.28, 0.21, 8), oval((0, 0, 1.24), 0.26, 0.20, 8), oval((0, 0, 1.35), 0.24, 0.19, 8)], 0)
    add_plate(bm, Vector((-0.16, -0.21, 1.22)), Vector((0.16, -0.21, 1.22)), Vector((0.20, -0.23, 0.42)), Vector((-0.20, -0.23, 0.42)), 0.028, 1)
    add_plate(bm, Vector((-0.26, 0.21, 1.28)), Vector((0.26, 0.21, 1.28)), Vector((0.34, 0.26, 0.36)), Vector((-0.34, 0.26, 0.36)), 0.030, 1)
    objs.append(fin("LowerTorso", bm, [m_rust, m_cloth], col, 0.004))

    # Arms (segmented armored sleeves + gauntlets)
    for side, prefix in ((1.0, "Left"), (-1.0, "Right")):
        bm = bmesh.new()
        add_chain(bm, [Vector((side * 0.34, 0, 1.84)), Vector((side * 0.44, 0, 1.58)), Vector((side * 0.50, 0, 1.36))], [(0.115, 0.11), (0.095, 0.095), (0.082, 0.082)], 7, 0)
        objs.append(fin(prefix + "UpperArm", bm, [m_rust, m_iron], col, 0.004))

        bm = bmesh.new()
        add_chain(bm, [Vector((side * 0.50, 0, 1.36)), Vector((side * 0.56, -0.02, 1.12)), Vector((side * 0.60, -0.04, 0.92))], [(0.085, 0.085), (0.075, 0.075), (0.062, 0.058)], 7, 0)
        objs.append(fin(prefix + "LowerArm", bm, [m_rust, m_iron], col, 0.004))

    # RightHand_WeaponAttachment: Heavy Flat Spiked Executioner Greatsword!
    bm = bmesh.new()
    grip = Vector((-0.60, -0.04, 0.90))
    sdir = Vector((0.0, -0.92, -0.38)).normalized()
    add_chain(bm, [grip - sdir * 0.42, grip + sdir * 0.22], [(0.032, 0.032), (0.036, 0.036)], 6, 1)
    # Massive flat rectangular blood-rusted cleaver blade
    p_base = grip + sdir * 0.22
    p_tip = grip + sdir * 2.05
    w_vec = Vector((0.025, 0.0, 0.0))
    h_vec = Vector((0.0, -0.38, 0.92)).normalized() * 0.14
    add_plate(bm, p_base - h_vec, p_base + h_vec, p_tip + h_vec * 0.95, p_tip - h_vec * 0.95, 0.042, 0)
    # Brutal iron spikes lining both edges of the flat greatsword!
    for t in (0.18, 0.34, 0.50, 0.66, 0.82, 0.95):
        c = p_base.lerp(p_tip, t)
        add_spike(bm, c + h_vec * 0.9, c + h_vec * 2.1, 0.016, 4, 1)
        add_spike(bm, c - h_vec * 0.9, c - h_vec * 2.0, 0.016, 4, 1)
    objs.append(fin("RightHand_WeaponAttachment", bm, [m_blade, m_iron], col, 0.003))

    # Heavy Armored Legs
    for side, prefix in ((1.0, "Left"), (-1.0, "Right")):
        bm = bmesh.new()
        add_chain(bm, [Vector((side * 0.16, 0, 1.15)), Vector((side * 0.18, -0.01, 0.66))], [(0.115, 0.12), (0.095, 0.10)], 7, 0)
        objs.append(fin(prefix + "UpperLeg", bm, [m_rust, m_iron], col, 0.004))
        bm = bmesh.new()
        add_chain(bm, [Vector((side * 0.18, -0.01, 0.66)), Vector((side * 0.18, 0.01, 0.14))], [(0.098, 0.10), (0.080, 0.085)], 7, 0)
        add_loft(bm, [oval((side * 0.18, 0.0, 0.14), 0.082, 0.09, 6), oval((side * 0.18, -0.06, 0.0), 0.095, 0.16, 6)], 1)
        objs.append(fin(prefix + "LowerLeg", bm, [m_rust, m_iron], col, 0.004))

    return normalize_and_export(objs, 2.40, "SpikedExecutioner.fbx", "qa_spiked_executioner.png")


# =============================================================================
# 2. BONE NECROMANCER (2.00 m, Bandaged Horns + Veil + Scroll + Ribcage/Skull Staff)
# =============================================================================

def build_bone_necromancer():
    clear_scene()
    col = bpy.data.collections.new("BoneNecromancer")
    bpy.context.scene.collection.children.link(col)
    m_robe = make_mat("Necro_BlackRobe", (0.08, 0.08, 0.10), rough=0.88, metal=0.0, mode="cloth", seed=71)
    m_skin = make_mat("Necro_PaleSkin", (0.72, 0.64, 0.66), rough=0.68, metal=0.0, mode="bone", seed=72)
    m_wrap = make_mat("Necro_Bandage", (0.64, 0.60, 0.58), rough=0.85, metal=0.0, mode="cloth", seed=73)
    m_bone = make_mat("Necro_Bone", (0.76, 0.72, 0.66), rough=0.60, metal=0.05, mode="bone", seed=74)
    m_wood = make_mat("Necro_StaffWood", (0.18, 0.15, 0.14), rough=0.78, metal=0.0, mode="cloth", seed=75)
    m_glow = make_mat("Necro_SpectralGlow", (0.35, 0.95, 0.55), rough=0.2, metal=0.0, emit=(0.35, 0.95, 0.55), emit_s=4.5, mode="flat", seed=76)

    objs = []
    # Head: Veiled hood over eyes + curved horns wrapped in bandage cloth + long hair
    bm = bmesh.new()
    add_loft(bm, [oval((0, 0, 1.56), 0.06, 0.065, 8), oval((0, -0.01, 1.68), 0.085, 0.095, 8), oval((0, 0, 1.82), 0.095, 0.105, 8), oval((0, 0, 1.90), 0.05, 0.06, 8)], 1)
    # Dark veil covering upper half of face/eyes
    add_loft(bm, [oval((0, -0.01, 1.70), 0.105, 0.115, 8), oval((0, 0, 1.84), 0.11, 0.118, 8), oval((0, 0.01, 1.92), 0.065, 0.075, 8)], 0)
    # Twin curved horns wrapped with bandage strips
    for s in (-1, 1):
        hpts = [Vector((s * 0.08, 0.0, 1.84)), Vector((s * 0.22, -0.01, 1.88)), Vector((s * 0.34, 0.01, 1.80))]
        add_chain(bm, hpts, [(0.042, 0.044), (0.034, 0.036), (0.012, 0.012)], 6, 2)
        # Hanging bandage cloth tails from horns
        add_plate(bm, Vector((s * 0.27, -0.02, 1.84)), Vector((s * 0.32, -0.02, 1.82)), Vector((s * 0.32, -0.02, 1.66)), Vector((s * 0.27, -0.02, 1.68)), 0.012, 2)
    objs.append(fin("Head", bm, [m_robe, m_skin, m_wrap], col, 0.003))

    # UpperTorso (slender black dress + dark draped shoulder shawl + bone necklace)
    bm = bmesh.new()
    add_loft(bm, [oval((0, 0, 1.14), 0.11, 0.09, 8), oval((0, -0.01, 1.34), 0.15, 0.11, 8), oval((0, 0, 1.50), 0.18, 0.11, 8), oval((0, 0, 1.58), 0.07, 0.07, 8)], 0)
    # Shoulder shawl cloak
    add_loft(bm, [oval((0, 0.01, 1.32), 0.25, 0.17, 10), oval((0, 0.01, 1.48), 0.23, 0.15, 10), oval((0, 0.01, 1.56), 0.11, 0.11, 10)], 0)
    objs.append(fin("UpperTorso", bm, [m_robe, m_bone], col, 0.004))

    # LowerTorso (long slit black robe skirt + rope belt)
    bm = bmesh.new()
    add_loft(bm, [oval((0, 0, 1.00), 0.16, 0.13, 8), oval((0, 0, 1.15), 0.13, 0.11, 8)], 0)
    # Front narrow center panel + back flowing robe (open high side slits like reference)
    add_plate(bm, Vector((-0.09, -0.12, 1.08)), Vector((0.09, -0.12, 1.08)), Vector((0.12, -0.15, 0.16)), Vector((-0.12, -0.15, 0.16)), 0.02, 0)
    add_plate(bm, Vector((-0.18, 0.12, 1.10)), Vector((0.18, 0.12, 1.10)), Vector((0.28, 0.18, 0.10)), Vector((-0.28, 0.18, 0.10)), 0.022, 0)
    objs.append(fin("LowerTorso", bm, [m_robe, m_wrap], col, 0.003))

    # Arms + Right Scroll + LeftHand_StaffAttachment (Ribcage & Skull Staff!)
    for side, prefix in ((1.0, "Left"), (-1.0, "Right")):
        bm = bmesh.new()
        add_chain(bm, [Vector((side * 0.19, 0, 1.48)), Vector((side * 0.30, -0.02, 1.26))], [(0.046, 0.044), (0.036, 0.036)], 6, 0)
        objs.append(fin(prefix + "UpperArm", bm, [m_skin, m_wrap], col, 0.003))
        bm = bmesh.new()
        add_chain(bm, [Vector((side * 0.30, -0.02, 1.26)), Vector((side * 0.38, -0.10, 1.14))], [(0.036, 0.036), (0.028, 0.026)], 6, 0)
        if side < 0:
            # Necromantic ritual scroll in right hand
            add_chain(bm, [Vector((-0.34, -0.15, 1.16)), Vector((-0.46, -0.15, 1.14))], [(0.035, 0.035), (0.035, 0.035)], 6, 1)
        objs.append(fin(prefix + "LowerArm", bm, [m_skin, m_wrap], col, 0.003))

    # LeftHand_StaffAttachment: Tall dark staff topped with skeleton ribcage + bound skull + spectral glow
    bm = bmesh.new()
    sx, sy = 0.40, -0.10
    add_chain(bm, [Vector((sx, sy, 0.02)), Vector((sx, sy, 1.14)), Vector((sx, sy, 1.98))], [(0.020, 0.020), (0.024, 0.024), (0.022, 0.022)], 6, 0)
    # Ribcage on staff
    for rz in (1.58, 1.65, 1.72, 1.78):
        add_loft(bm, [oval((sx, sy, rz - 0.012), 0.09, 0.07, 7), oval((sx, sy, rz + 0.012), 0.095, 0.075, 7)], 1)
    # Skull bound at top of staff + glowing spectral eyes
    add_loft(bm, [oval((sx, sy, 1.88), 0.055, 0.065, 7), oval((sx, sy, 1.98), 0.078, 0.088, 7), oval((sx, sy, 2.06), 0.055, 0.062, 7)], 1)
    add_loft(bm, [oval((sx, sy - 0.075, 1.97), 0.036, 0.016, 6), oval((sx, sy - 0.082, 1.99), 0.036, 0.016, 6)], 2)
    objs.append(fin("LeftHand_StaffAttachment", bm, [m_wood, m_bone, m_glow], col, 0.002))

    # Legs (slender pale legs with cloth ankle wraps)
    for side, prefix in ((1.0, "Left"), (-1.0, "Right")):
        bm = bmesh.new()
        add_chain(bm, [Vector((side * 0.09, 0, 1.04)), Vector((side * 0.10, -0.01, 0.56))], [(0.064, 0.068), (0.048, 0.050)], 6, 0)
        objs.append(fin(prefix + "UpperLeg", bm, [m_skin], col, 0.003))
        bm = bmesh.new()
        add_chain(bm, [Vector((side * 0.10, -0.01, 0.56)), Vector((side * 0.10, 0.0, 0.08)), Vector((side * 0.10, -0.05, 0.0))], [(0.048, 0.050), (0.032, 0.034), (0.034, 0.065)], 6, 0)
        objs.append(fin(prefix + "LowerLeg", bm, [m_skin, m_wrap], col, 0.003))

    return normalize_and_export(objs, 2.00, "BoneNecromancer.fbx", "qa_bone_necromancer.png")


# =============================================================================
# 3. SUMMONED SKELETON (1.75 m, Ultra-Light < 2,500 tris for 5x at 60 FPS)
# =============================================================================

def build_summoned_skeleton():
    clear_scene()
    col = bpy.data.collections.new("SummonedSkeleton")
    bpy.context.scene.collection.children.link(col)
    m_bone = make_mat("Skel_Bone", (0.76, 0.72, 0.64), rough=0.68, metal=0.0, mode="bone", seed=81)
    m_eye = make_mat("Skel_EyeGlow", (0.35, 1.0, 0.55), rough=0.2, metal=0.0, emit=(0.35, 1.0, 0.55), emit_s=5.5, mode="flat", seed=82)
    m_rust = make_mat("Skel_RustDagger", (0.28, 0.24, 0.22), rough=0.55, metal=0.80, mode="rust", seed=83)

    objs = []
    # Skull + glowing green/spectral eyes
    bm = bmesh.new()
    add_loft(bm, [oval((0, 0, 1.44), 0.055, 0.065, 6), oval((0, -0.01, 1.56), 0.085, 0.095, 6), oval((0, 0, 1.66), 0.068, 0.078, 6)], 0)
    for sx in (-0.032, 0.032):
        add_loft(bm, [oval((sx, -0.088, 1.55), 0.015, 0.010, 4), oval((sx, -0.094, 1.57), 0.015, 0.010, 4)], 1)
    objs.append(fin("Head", bm, [m_bone, m_eye], col))

    # Ribcage UpperTorso
    bm = bmesh.new()
    add_chain(bm, [Vector((0, 0, 0.96)), Vector((0, 0, 1.42))], [(0.032, 0.032), (0.032, 0.032)], 5, 0)
    for rz in (1.14, 1.24, 1.34):
        add_loft(bm, [oval((0, 0, rz - 0.018), 0.13, 0.085, 6), oval((0, 0, rz + 0.018), 0.135, 0.088, 6)], 0)
    objs.append(fin("UpperTorso", bm, [m_bone], col))

    # Pelvis LowerTorso
    bm = bmesh.new()
    add_loft(bm, [oval((0, 0, 0.86), 0.11, 0.075, 6), oval((0, 0, 0.96), 0.12, 0.08, 6)], 0)
    objs.append(fin("LowerTorso", bm, [m_bone], col))

    # Skeletal Arms + Rusted Dagger in RightLowerArm
    for side, prefix in ((1.0, "Left"), (-1.0, "Right")):
        bm = bmesh.new()
        add_chain(bm, [Vector((side * 0.16, 0, 1.36)), Vector((side * 0.25, 0, 1.12))], [(0.028, 0.028), (0.024, 0.024)], 5, 0)
        objs.append(fin(prefix + "UpperArm", bm, [m_bone], col))
        bm = bmesh.new()
        add_chain(bm, [Vector((side * 0.25, 0, 1.12)), Vector((side * 0.30, -0.04, 0.88))], [(0.024, 0.024), (0.020, 0.020)], 5, 0)
        if side < 0:
            # Rusted dagger / shortsword
            add_spike(bm, Vector((-0.30, -0.04, 0.88)), Vector((-0.32, -0.52, 0.78)), 0.028, 4, 1)
        objs.append(fin(prefix + "LowerArm", bm, [m_bone, m_rust], col))

    # Skeletal Legs
    for side, prefix in ((1.0, "Left"), (-1.0, "Right")):
        bm = bmesh.new()
        add_chain(bm, [Vector((side * 0.08, 0, 0.88)), Vector((side * 0.09, 0, 0.46))], [(0.032, 0.032), (0.026, 0.026)], 5, 0)
        objs.append(fin(prefix + "UpperLeg", bm, [m_bone], col))
        bm = bmesh.new()
        add_chain(bm, [Vector((side * 0.09, 0, 0.46)), Vector((side * 0.09, 0, 0.04)), Vector((side * 0.09, -0.06, 0.0))], [(0.026, 0.026), (0.022, 0.022), (0.028, 0.055)], 5, 0)
        objs.append(fin(prefix + "LowerLeg", bm, [m_bone], col))

    return normalize_and_export(objs, 1.75, "SummonedSkeleton.fbx", "qa_summoned_skeleton.png")


if __name__ == "__main__":
    r1 = build_spiked_executioner()
    r2 = build_bone_necromancer()
    r3 = build_summoned_skeleton()
    print("ELITE_ENEMIES_RESULT:", [r1, r2, r3])
