"""
Nine Armors Pack (6 Unlockable Common + 3 Situational Robux Premium) — Blender 5.3.0
Cazadores Andinos: La Basílica

Exports 9 modular R15-ready .fbx armor models into assets/exports/:
  Common (Colonial Spanish / Indigenous Ecuadorian x Dark Souls / Bloodborne):
    1. Armor_01_RondadorQuito.fbx       (Capote del Rondador Nocturno - Bloodborne Colonial)
    2. Armor_02_GuerreroCaranqui.fbx    (Atuendo del Centinela Caranqui - Andean Warrior)
    3. Armor_03_TercioReal.fbx          (Coraza del Tercio Marchito - Withered Spanish Conquistador)
    4. Armor_04_ChamanYachak.fbx        (Manto Ritual del Yachak - Andean Shaman + Emissive)
    5. Armor_05_InquisidorVoto.fbx      (Hábito Negro del Inquisidor - Gothic Bloodborne Cleric)
    6. Armor_06_CaciqueAbismo.fbx       (Armadura del Cacique del Abismo - Obsidian Inca + Emissive)
  Premium (Robux Exclusive, Visually Iconic):
    7. Armor_07_IntiReySol.fbx          (Inti, Rey del Sol - Radiant Golden Sun King + Emissive)
    8. Armor_08_ConquistadorReal.fbx    (Gala Áurea del Gran Hidalgo - Noble Spanish Conquistador)
    9. Armor_09_SincretismoDemoniaco.fbx(Pacto Mestizo - Half Spanish / Half Inca + Demonic Runes Emissive)

Each FBX contains R15-named meshes centered on standard R15 body proportions (Front = -Y, Z = up):
  - Helmet_Head (+ optional HelmetRunes_Emissive)
  - Chest_UpperTorso (+ optional ArmorRunes_Emissive)
  - Belt_LowerTorso
  - Pauldron_LeftUpperArm
  - Pauldron_RightUpperArm
"""

import math
import os
import random
import bpy
import bmesh
from mathutils import Vector, Matrix

WORKSPACE = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
EXPORT_DIR = os.path.join(WORKSPACE, "assets", "exports")
PREVIEW_DIR = os.path.join(WORKSPACE, "assets", "previews")
os.makedirs(EXPORT_DIR, exist_ok=True)
os.makedirs(PREVIEW_DIR, exist_ok=True)

# R15 canonical body centers in Blender meters (1 m = ~3.57 studs; scaled cleanly per limb in Roblox)
HEAD_C = Vector((0.0, 0.0, 1.52))
UPPER_C = Vector((0.0, 0.0, 1.12))
LOWER_C = Vector((0.0, 0.0, 0.78))
L_ARM_C = Vector((-0.36, 0.0, 1.18))
R_ARM_C = Vector((0.36, 0.0, 1.18))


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


def make_tex(name, rgb, var=0.04, seed=1):
    rng = random.Random(seed)
    size = 64
    img = bpy.data.images.new(name=name, width=size, height=size, alpha=True)
    px = [0.0] * (size * size * 4)
    br, bg, bb = rgb
    for i in range(size * size):
        d = rng.uniform(-var, var)
        px[i * 4] = max(0.0, min(1.0, br + d))
        px[i * 4 + 1] = max(0.0, min(1.0, bg + d))
        px[i * 4 + 2] = max(0.0, min(1.0, bb + d))
        px[i * 4 + 3] = 1.0
    img.pixels.foreach_set(px)
    img.pack()
    return img


def make_mat(name, rgb, rough=0.55, metal=0.25, emit=None, emit_str=0.0, seed=1):
    mat = bpy.data.materials.new(name=name)
    mat.use_nodes = True
    nt = mat.node_tree
    nt.nodes.clear()
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
    bsdf.inputs["Roughness"].default_value = rough
    bsdf.inputs["Metallic"].default_value = metal
    tex = nt.nodes.new("ShaderNodeTexImage")
    tex.image = make_tex(f"T_{name}", rgb, seed=seed)
    nt.links.new(tex.outputs["Color"], bsdf.inputs["Base Color"])
    if emit is not None and emit_str > 0:
        bsdf.inputs["Emission Color"].default_value = (emit[0], emit[1], emit[2], 1.0)
        bsdf.inputs["Emission Strength"].default_value = emit_str
    nt.links.new(bsdf.outputs["BSDF"], out.inputs["Surface"])
    return mat


def add_box(bm, center, size, rot=(0.0, 0.0, 0.0), mat_idx=0):
    m = (
        Matrix.Translation(Vector(center))
        @ Matrix.Rotation(rot[2], 4, "Z")
        @ Matrix.Rotation(rot[1], 4, "Y")
        @ Matrix.Rotation(rot[0], 4, "X")
        @ Matrix.Diagonal((size[0], size[1], size[2], 1.0))
    )
    ret = bmesh.ops.create_cube(bm, size=1.0, matrix=m)
    verts = set(ret["verts"])
    for f in bm.faces:
        if all(v in verts for v in f.verts):
            f.material_index = mat_idx


def add_cyl(bm, center, rx, ry, h, segs=12, rot=(0.0, 0.0, 0.0), mat_idx=0, taper=1.0):
    rot_m = (
        Matrix.Translation(Vector(center))
        @ Matrix.Rotation(rot[2], 4, "Z")
        @ Matrix.Rotation(rot[1], 4, "Y")
        @ Matrix.Rotation(rot[0], 4, "X")
    )
    bot, top = [], []
    for i in range(segs):
        a = 2.0 * math.pi * i / segs
        ca, sa = math.cos(a), math.sin(a)
        bot.append(bm.verts.new(rot_m @ Vector((ca * rx, sa * ry, -h * 0.5))))
        top.append(bm.verts.new(rot_m @ Vector((ca * rx * taper, sa * ry * taper, h * 0.5))))
    for i in range(segs):
        jn = (i + 1) % segs
        f = bm.faces.new((bot[i], bot[jn], top[jn], top[i]))
        f.material_index = mat_idx
    f1 = bm.faces.new(list(reversed(bot)))
    f1.material_index = mat_idx
    f2 = bm.faces.new(top)
    f2.material_index = mat_idx


def finish_part(name, bm, mats, pivot):
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    mesh = bpy.data.meshes.new(name)
    bm.to_mesh(mesh)
    bm.free()
    for m in mats:
        mesh.materials.append(m)
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.scene.collection.objects.link(obj)
    for p in mesh.polygons:
        p.use_smooth = False
    pv = Vector(pivot)
    for v in mesh.vertices:
        v.co -= pv
    obj.location = pv
    return obj


def export_armor(objs, fbx_filename):
    bpy.context.view_layer.update()
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
    out_fbx = os.path.join(EXPORT_DIR, fbx_filename)
    bpy.ops.export_scene.fbx(
        filepath=out_fbx,
        use_selection=True,
        apply_scale_options="FBX_SCALE_ALL",
        path_mode="COPY",
        embed_textures=True,
        bake_space_transform=False,
    )
    return out_fbx


def build_base_cuirass_and_belt(bm_chest, bm_belt, mat_main=0, mat_trim=1, mat_cloth=2, skirt_len=0.34):
    # Base sculpted chestplate around UPPER_C
    add_cyl(bm_chest, UPPER_C, 0.25, 0.17, 0.42, segs=10, mat_idx=mat_main, taper=1.08)
    # Collar / gorget
    add_cyl(bm_chest, UPPER_C + Vector((0, 0, 0.22)), 0.18, 0.15, 0.08, segs=10, mat_idx=mat_trim)
    # Belt + tassets / war-skirt around LOWER_C
    add_cyl(bm_belt, LOWER_C + Vector((0, 0, 0.08)), 0.24, 0.17, 0.11, segs=10, mat_idx=mat_trim)
    add_box(bm_belt, LOWER_C + Vector((0, -0.17, 0.08)), (0.12, 0.05, 0.12), mat_idx=mat_trim)
    # Front, back & side tassets/skirt panels
    add_box(bm_belt, LOWER_C + Vector((0, -0.16, -skirt_len * 0.45)), (0.20, 0.04, skirt_len), (-0.08, 0, 0), mat_idx=mat_cloth)
    add_box(bm_belt, LOWER_C + Vector((0, 0.16, -skirt_len * 0.45)), (0.28, 0.04, skirt_len), (0.10, 0, 0), mat_idx=mat_cloth)
    for s in (-1, 1):
        add_box(bm_belt, LOWER_C + Vector((s * 0.22, 0, -skirt_len * 0.42)), (0.05, 0.26, skirt_len * 0.92), (0, s * -0.12, 0), mat_idx=mat_cloth)


# ============================================================================
# 1. ARMOR 01 — CAPOTE DEL RONDADOR NOCTURNO (Bloodborne x Guardia Colonial Quito)
# ============================================================================
def build_armor_01():
    clear_scene()
    leather = make_mat("RondLeather", (0.13, 0.10, 0.10), rough=0.68, metal=0.08, seed=101)
    bronze = make_mat("RondBronze", (0.58, 0.42, 0.18), rough=0.38, metal=0.82, seed=102)
    cloak = make_mat("RondCloak", (0.20, 0.07, 0.08), rough=0.82, metal=0.02, seed=103)
    mats = [leather, bronze, cloak]

    # Tricorne Bloodborne hunter hat + collar mask
    bm_h = bmesh.new()
    add_cyl(bm_h, HEAD_C + Vector((0, 0, 0.10)), 0.17, 0.18, 0.16, segs=10, mat_idx=0, taper=0.82)
    # 3 folded tricorne brims
    add_box(bm_h, HEAD_C + Vector((0, -0.16, 0.06)), (0.34, 0.18, 0.04), (0.35, 0, 0), mat_idx=0)
    for s in (-1, 1):
        add_box(bm_h, HEAD_C + Vector((s * 0.17, 0.05, 0.07)), (0.14, 0.36, 0.04), (-0.1, s * -0.45, s * 0.3), mat_idx=0)
    # High hunter face scarf
    add_cyl(bm_h, HEAD_C + Vector((0, -0.02, -0.10)), 0.16, 0.17, 0.12, segs=10, mat_idx=2)
    helmet = finish_part("Helmet_Head", bm_h, mats, HEAD_C)

    bm_c, bm_b = bmesh.new(), bmesh.new()
    build_base_cuirass_and_belt(bm_c, bm_b, 0, 1, 2, skirt_len=0.38)
    # Layered Bloodborne shoulder capelet + brass buckles
    add_cyl(bm_c, UPPER_C + Vector((0, 0, 0.12)), 0.31, 0.22, 0.22, segs=10, mat_idx=2, taper=0.78)
    for z_off in (-0.06, 0.04, 0.14):
        add_box(bm_c, UPPER_C + Vector((0, -0.19, z_off)), (0.09, 0.04, 0.035), mat_idx=1)
    chest = finish_part("Chest_UpperTorso", bm_c, mats, UPPER_C)
    belt = finish_part("Belt_LowerTorso", bm_b, mats, LOWER_C)

    arms = []
    for s, name, piv in [(-1, "Pauldron_LeftUpperArm", L_ARM_C), (1, "Pauldron_RightUpperArm", R_ARM_C)]:
        bm_a = bmesh.new()
        add_box(bm_a, piv + Vector((s * 0.02, 0, 0.06)), (0.18, 0.22, 0.18), (0, s * 0.25, 0), mat_idx=2)
        add_box(bm_a, piv + Vector((s * 0.04, 0, 0.01)), (0.16, 0.20, 0.05), (0, s * 0.25, 0), mat_idx=1)
        arms.append(finish_part(name, bm_a, mats, piv))

    return [helmet, chest, belt] + arms, "Armor_01_RondadorQuito.fbx"


# ============================================================================
# 2. ARMOR 02 — ATUENDO DEL CENTINELA CARANQUI (Indígena Andino x Dark Souls)
# ============================================================================
def build_armor_02():
    clear_scene()
    hide = make_mat("CarHide", (0.24, 0.16, 0.12), rough=0.74, metal=0.05, seed=201)
    copper = make_mat("CarCopper", (0.68, 0.42, 0.20), rough=0.35, metal=0.84, seed=202)
    crimson = make_mat("CarWeave", (0.48, 0.08, 0.09), rough=0.80, metal=0.02, seed=203)
    mats = [hide, copper, crimson]

    bm_h = bmesh.new()
    add_cyl(bm_h, HEAD_C + Vector((0, 0, 0.06)), 0.17, 0.17, 0.10, segs=10, mat_idx=1)
    add_box(bm_h, HEAD_C + Vector((0, -0.17, 0.09)), (0.12, 0.04, 0.12), (0, math.radians(45), 0), mat_idx=1)
    for s in (-1, 0, 1):
        add_box(bm_h, HEAD_C + Vector((s * 0.06, 0.04, 0.24)), (0.045, 0.03, 0.22), (-0.22, s * 0.2, 0), mat_idx=2)
    helmet = finish_part("Helmet_Head", bm_h, mats, HEAD_C)

    bm_c, bm_b = bmesh.new(), bmesh.new()
    build_base_cuirass_and_belt(bm_c, bm_b, 0, 1, 2, skirt_len=0.36)
    # Andean stepped copper pectoral
    add_box(bm_c, UPPER_C + Vector((0, -0.18, 0.08)), (0.30, 0.05, 0.16), mat_idx=1)
    add_box(bm_c, UPPER_C + Vector((0, -0.19, 0.08)), (0.16, 0.05, 0.24), mat_idx=1)
    chest = finish_part("Chest_UpperTorso", bm_c, mats, UPPER_C)
    belt = finish_part("Belt_LowerTorso", bm_b, mats, LOWER_C)

    arms = []
    for s, name, piv in [(-1, "Pauldron_LeftUpperArm", L_ARM_C), (1, "Pauldron_RightUpperArm", R_ARM_C)]:
        bm_a = bmesh.new()
        add_box(bm_a, piv + Vector((s * 0.02, 0, 0.06)), (0.18, 0.21, 0.15), (0, s * 0.2, 0), mat_idx=1)
        add_box(bm_a, piv + Vector((s * 0.03, 0, -0.02)), (0.16, 0.19, 0.10), (0, s * 0.2, 0), mat_idx=2)
        arms.append(finish_part(name, bm_a, mats, piv))

    return [helmet, chest, belt] + arms, "Armor_02_GuerreroCaranqui.fbx"


# ============================================================================
# 3. ARMOR 03 — CORAZA DEL TERCIO MARCHITO (Soldado Español Colonial x Dark Souls)
# ============================================================================
def build_armor_03():
    clear_scene()
    iron = make_mat("TercioIron", (0.28, 0.29, 0.32), rough=0.42, metal=0.86, seed=301)
    brass = make_mat("TercioBrass", (0.64, 0.48, 0.20), rough=0.36, metal=0.84, seed=302)
    cloth = make_mat("TercioCloth", (0.26, 0.07, 0.08), rough=0.82, metal=0.02, seed=303)
    mats = [iron, brass, cloth]

    # Classic Spanish Morion Helmet (swept brim + high comb crest)
    bm_h = bmesh.new()
    add_cyl(bm_h, HEAD_C + Vector((0, 0, 0.09)), 0.17, 0.19, 0.18, segs=10, mat_idx=0, taper=0.72)
    add_box(bm_h, HEAD_C + Vector((0, 0, 0.20)), (0.04, 0.36, 0.12), mat_idx=0)  # morion crest
    add_box(bm_h, HEAD_C + Vector((0, -0.16, 0.02)), (0.34, 0.16, 0.035), (0.35, 0, 0), mat_idx=0)
    add_box(bm_h, HEAD_C + Vector((0, 0.17, 0.02)), (0.34, 0.16, 0.035), (-0.35, 0, 0), mat_idx=0)
    helmet = finish_part("Helmet_Head", bm_h, mats, HEAD_C)

    bm_c, bm_b = bmesh.new(), bmesh.new()
    build_base_cuirass_and_belt(bm_c, bm_b, 0, 1, 2, skirt_len=0.32)
    # Peascod Spanish breastplate ridge + engraved brass cross
    add_box(bm_c, UPPER_C + Vector((0, -0.19, 0.04)), (0.05, 0.04, 0.28), mat_idx=1)
    add_box(bm_c, UPPER_C + Vector((0, -0.19, 0.10)), (0.18, 0.04, 0.05), mat_idx=1)
    chest = finish_part("Chest_UpperTorso", bm_c, mats, UPPER_C)
    belt = finish_part("Belt_LowerTorso", bm_b, mats, LOWER_C)

    arms = []
    for s, name, piv in [(-1, "Pauldron_LeftUpperArm", L_ARM_C), (1, "Pauldron_RightUpperArm", R_ARM_C)]:
        bm_a = bmesh.new()
        add_box(bm_a, piv + Vector((s * 0.03, 0, 0.07)), (0.20, 0.23, 0.14), (0, s * 0.28, 0), mat_idx=0)
        add_box(bm_a, piv + Vector((s * 0.04, 0, 0.0)), (0.18, 0.21, 0.08), (0, s * 0.28, 0), mat_idx=1)
        arms.append(finish_part(name, bm_a, mats, piv))

    return [helmet, chest, belt] + arms, "Armor_03_TercioReal.fbx"


# ============================================================================
# 4. ARMOR 04 — MANTO RITUAL DEL YACHAK (Chamán del Páramo + Emissive)
# ============================================================================
def build_armor_04():
    clear_scene()
    wood = make_mat("YachakWood", (0.18, 0.12, 0.10), rough=0.72, metal=0.05, seed=401)
    bone = make_mat("YachakBone", (0.74, 0.68, 0.58), rough=0.52, metal=0.05, seed=402)
    poncho = make_mat("YachakPoncho", (0.38, 0.06, 0.08), rough=0.84, metal=0.02, seed=403)
    glow = make_mat("YachakGlow", (1.0, 0.45, 0.12), rough=0.2, metal=0.0, emit=(1.0, 0.42, 0.10), emit_str=5.0, seed=404)
    mats = [wood, bone, poncho]

    bm_h = bmesh.new()
    add_box(bm_h, HEAD_C + Vector((0, -0.15, 0.02)), (0.28, 0.08, 0.32), mat_idx=0)
    for s in (-1, 1):
        add_box(bm_h, HEAD_C + Vector((s * 0.18, -0.06, 0.18)), (0.14, 0.07, 0.16), (0, s * -0.45, 0), mat_idx=1)
    helmet = finish_part("Helmet_Head", bm_h, mats, HEAD_C)

    bm_he = bmesh.new()
    for s in (-1, 1):
        add_box(bm_he, HEAD_C + Vector((s * 0.07, -0.195, 0.04)), (0.055, 0.02, 0.03), mat_idx=0)
    h_emit = finish_part("HelmetRunes_Emissive", bm_he, [glow], HEAD_C)

    bm_c, bm_b = bmesh.new(), bmesh.new()
    build_base_cuirass_and_belt(bm_c, bm_b, 2, 1, 2, skirt_len=0.40)
    # Ritual bone fangs necklace across poncho
    for k in range(-2, 3):
        add_box(bm_c, UPPER_C + Vector((k * 0.065, -0.19, 0.12 - abs(k) * 0.015)), (0.03, 0.04, 0.09), mat_idx=1)
    chest = finish_part("Chest_UpperTorso", bm_c, mats, UPPER_C)
    belt = finish_part("Belt_LowerTorso", bm_b, mats, LOWER_C)

    arms = []
    for s, name, piv in [(-1, "Pauldron_LeftUpperArm", L_ARM_C), (1, "Pauldron_RightUpperArm", R_ARM_C)]:
        bm_a = bmesh.new()
        add_box(bm_a, piv + Vector((s * 0.02, 0, 0.05)), (0.19, 0.24, 0.20), (0, s * 0.2, 0), mat_idx=2)
        add_box(bm_a, piv + Vector((s * 0.05, 0, 0.12)), (0.08, 0.08, 0.10), (0, s * 0.3, 0), mat_idx=1)
        arms.append(finish_part(name, bm_a, mats, piv))

    return [helmet, h_emit, chest, belt] + arms, "Armor_04_ChamanYachak.fbx"


# ============================================================================
# 5. ARMOR 05 — HÁBITO NEGRO DEL INQUISIDOR (Gótico Colonial / Bloodborne)
# ============================================================================
def build_armor_05():
    clear_scene()
    black_cloth = make_mat("InqBlack", (0.08, 0.08, 0.10), rough=0.76, metal=0.06, seed=501)
    silver = make_mat("InqSilver", (0.68, 0.70, 0.75), rough=0.28, metal=0.90, seed=502)
    crimson = make_mat("InqStola", (0.52, 0.05, 0.09), rough=0.72, metal=0.04, seed=503)
    mats = [black_cloth, silver, crimson]

    # Wide-brimmed Inquisitor hat + silver half-mask
    bm_h = bmesh.new()
    add_cyl(bm_h, HEAD_C + Vector((0, 0, 0.05)), 0.34, 0.34, 0.03, segs=12, mat_idx=0)
    add_cyl(bm_h, HEAD_C + Vector((0, 0, 0.16)), 0.16, 0.16, 0.20, segs=12, mat_idx=0, taper=0.82)
    add_cyl(bm_h, HEAD_C + Vector((0, 0, 0.08)), 0.168, 0.168, 0.04, segs=12, mat_idx=2)
    add_box(bm_h, HEAD_C + Vector((0, -0.15, -0.04)), (0.22, 0.06, 0.14), mat_idx=1)
    helmet = finish_part("Helmet_Head", bm_h, mats, HEAD_C)

    bm_c, bm_b = bmesh.new(), bmesh.new()
    build_base_cuirass_and_belt(bm_c, bm_b, 0, 1, 0, skirt_len=0.44)
    # Crimson liturgical stole + silver reliquary cross
    for s in (-1, 1):
        add_box(bm_c, UPPER_C + Vector((s * 0.10, -0.18, 0.0)), (0.06, 0.04, 0.38), mat_idx=2)
    add_box(bm_c, UPPER_C + Vector((0, -0.19, 0.06)), (0.04, 0.04, 0.22), mat_idx=1)
    add_box(bm_c, UPPER_C + Vector((0, -0.19, 0.11)), (0.14, 0.04, 0.04), mat_idx=1)
    chest = finish_part("Chest_UpperTorso", bm_c, mats, UPPER_C)
    belt = finish_part("Belt_LowerTorso", bm_b, mats, LOWER_C)

    arms = []
    for s, name, piv in [(-1, "Pauldron_LeftUpperArm", L_ARM_C), (1, "Pauldron_RightUpperArm", R_ARM_C)]:
        bm_a = bmesh.new()
        add_box(bm_a, piv + Vector((s * 0.03, 0, 0.07)), (0.21, 0.23, 0.16), (0, s * 0.32, 0), mat_idx=0)
        add_box(bm_a, piv + Vector((s * 0.08, 0, 0.14)), (0.08, 0.18, 0.08), (0, s * 0.45, 0), mat_idx=1)
        arms.append(finish_part(name, bm_a, mats, piv))

    return [helmet, chest, belt] + arms, "Armor_05_InquisidorVoto.fbx"


# ============================================================================
# 6. ARMOR 06 — ARMADURA DEL CACIQUE DEL ABISMO (Obsidiana Inca + Emissive)
# ============================================================================
def build_armor_06():
    clear_scene()
    obsidian = make_mat("CacObs", (0.10, 0.09, 0.12), rough=0.34, metal=0.78, seed=601)
    old_gold = make_mat("CacGold", (0.72, 0.54, 0.18), rough=0.32, metal=0.88, seed=602)
    abyss_red = make_mat("CacRed", (0.34, 0.05, 0.08), rough=0.76, metal=0.05, seed=603)
    lava = make_mat("CacLava", (1.0, 0.26, 0.06), rough=0.18, metal=0.0, emit=(1.0, 0.24, 0.05), emit_str=5.5, seed=604)
    mats = [obsidian, old_gold, abyss_red]

    bm_h = bmesh.new()
    add_cyl(bm_h, HEAD_C + Vector((0, 0, 0.06)), 0.18, 0.19, 0.24, segs=10, mat_idx=0)
    add_box(bm_h, HEAD_C + Vector((0, -0.02, 0.24)), (0.08, 0.30, 0.14), mat_idx=1)  # condor crest
    helmet = finish_part("Helmet_Head", bm_h, mats, HEAD_C)

    bm_c, bm_b = bmesh.new(), bmesh.new()
    build_base_cuirass_and_belt(bm_c, bm_b, 0, 1, 2, skirt_len=0.38)
    add_box(bm_c, UPPER_C + Vector((0, -0.185, 0.06)), (0.32, 0.05, 0.26), mat_idx=0)
    chest = finish_part("Chest_UpperTorso", bm_c, mats, UPPER_C)
    belt = finish_part("Belt_LowerTorso", bm_b, mats, LOWER_C)

    bm_ce = bmesh.new()
    add_box(bm_ce, UPPER_C + Vector((0, -0.215, 0.06)), (0.14, 0.02, 0.14), (0, math.radians(45), 0), mat_idx=0)
    c_emit = finish_part("ArmorRunes_Emissive", bm_ce, [lava], UPPER_C)

    arms = []
    for s, name, piv in [(-1, "Pauldron_LeftUpperArm", L_ARM_C), (1, "Pauldron_RightUpperArm", R_ARM_C)]:
        bm_a = bmesh.new()
        add_box(bm_a, piv + Vector((s * 0.04, 0, 0.07)), (0.22, 0.24, 0.17), (0, s * 0.3, 0), mat_idx=0)
        add_box(bm_a, piv + Vector((s * 0.11, 0, 0.16)), (0.10, 0.10, 0.14), (0, s * -0.4, 0), mat_idx=1)
        arms.append(finish_part(name, bm_a, mats, piv))

    return [helmet, chest, c_emit, belt] + arms, "Armor_06_CaciqueAbismo.fbx"


# ============================================================================
# 7. ARMOR 07 [PREMIUM] — INTI, REY DEL SOL (Radiant Imperial Sun King)
# ============================================================================
def build_armor_07_premium_inti():
    clear_scene()
    sun_gold = make_mat("IntiGold", (0.94, 0.72, 0.18), rough=0.20, metal=0.94, seed=701)
    turq = make_mat("IntiTurquoise", (0.10, 0.62, 0.58), rough=0.30, metal=0.35, seed=702)
    imp_red = make_mat("IntiCrimson", (0.68, 0.08, 0.10), rough=0.72, metal=0.05, seed=703)
    sun_glow = make_mat("IntiSunGlow", (1.0, 0.82, 0.24), rough=0.12, metal=0.0, emit=(1.0, 0.78, 0.20), emit_str=7.0, seed=704)
    mats = [sun_gold, turq, imp_red]

    # Radiant 9-ray Imperial Inti Solar Crown + Golden Visor
    bm_h = bmesh.new()
    add_cyl(bm_h, HEAD_C + Vector((0, 0, 0.05)), 0.18, 0.18, 0.18, segs=12, mat_idx=0)
    for deg in range(-80, 81, 20):
        a = math.radians(deg)
        rx, rz = math.sin(a) * 0.26, math.cos(a) * 0.26
        add_box(bm_h, HEAD_C + Vector((rx, -0.02, 0.08 + rz)), (0.045, 0.03, 0.22), (0, a, 0), mat_idx=0)
    add_box(bm_h, HEAD_C + Vector((0, -0.18, 0.10)), (0.10, 0.04, 0.10), (0, math.radians(45), 0), mat_idx=1)
    helmet = finish_part("Helmet_Head", bm_h, mats, HEAD_C)

    bm_c, bm_b = bmesh.new(), bmesh.new()
    build_base_cuirass_and_belt(bm_c, bm_b, 0, 1, 2, skirt_len=0.40)
    # Sculpted Sun Disk Pectoral + Golden Back Mantle
    add_cyl(bm_c, UPPER_C + Vector((0, -0.18, 0.06)), 0.17, 0.17, 0.05, segs=12, rot=(math.radians(90), 0, 0), mat_idx=0)
    add_box(bm_c, UPPER_C + Vector((0, 0.20, -0.06)), (0.44, 0.04, 0.56), (0.12, 0, 0), mat_idx=2)
    chest = finish_part("Chest_UpperTorso", bm_c, mats, UPPER_C)
    belt = finish_part("Belt_LowerTorso", bm_b, mats, LOWER_C)

    # Emissive blazing sun core on chest
    bm_ce = bmesh.new()
    add_cyl(bm_ce, UPPER_C + Vector((0, -0.21, 0.06)), 0.10, 0.10, 0.03, segs=12, rot=(math.radians(90), 0, 0), mat_idx=0)
    c_emit = finish_part("ArmorRunes_Emissive", bm_ce, [sun_glow], UPPER_C)

    # Golden Condor-Wing Pauldrons
    arms = []
    for s, name, piv in [(-1, "Pauldron_LeftUpperArm", L_ARM_C), (1, "Pauldron_RightUpperArm", R_ARM_C)]:
        bm_a = bmesh.new()
        add_box(bm_a, piv + Vector((s * 0.04, 0, 0.07)), (0.22, 0.24, 0.15), (0, s * 0.25, 0), mat_idx=0)
        for k in range(3):
            add_box(bm_a, piv + Vector((s * (0.12 + k * 0.05), 0.02, 0.14 + k * 0.04)), (0.14, 0.06, 0.05), (0, s * -0.45, 0), mat_idx=0)
        arms.append(finish_part(name, bm_a, mats, piv))

    return [helmet, chest, c_emit, belt] + arms, "Armor_07_IntiReySol.fbx"


# ============================================================================
# 8. ARMOR 08 [PREMIUM] — GALA ÁUREA DEL GRAN HIDALGO (Noble Spanish Conquistador)
# ============================================================================
def build_armor_08_premium_hidalgo():
    clear_scene()
    black_steel = make_mat("HidSteel", (0.14, 0.15, 0.18), rough=0.22, metal=0.92, seed=801)
    filigree_gold = make_mat("HidGold", (0.90, 0.68, 0.22), rough=0.22, metal=0.92, seed=802)
    velvet = make_mat("HidVelvet", (0.46, 0.05, 0.12), rough=0.72, metal=0.04, seed=803)
    plume = make_mat("HidPlume", (0.92, 0.88, 0.82), rough=0.78, metal=0.02, seed=804)
    mats = [black_steel, filigree_gold, velvet, plume]

    # Noble Burgonet/Morion with Gold Filigree + Royal Feather Plume + Imperial Gorget
    bm_h = bmesh.new()
    add_cyl(bm_h, HEAD_C + Vector((0, 0, 0.08)), 0.18, 0.20, 0.20, segs=12, mat_idx=0, taper=0.76)
    add_box(bm_h, HEAD_C + Vector((0, 0, 0.21)), (0.05, 0.38, 0.13), mat_idx=1)  # gilded comb
    add_box(bm_h, HEAD_C + Vector((0, -0.17, 0.04)), (0.35, 0.16, 0.035), (0.32, 0, 0), mat_idx=1)
    # Sweeping noble plumes on back-side
    add_box(bm_h, HEAD_C + Vector((0.08, 0.16, 0.22)), (0.07, 0.24, 0.18), (-0.45, 0.2, 0), mat_idx=3)
    add_box(bm_h, HEAD_C + Vector((-0.06, 0.17, 0.20)), (0.06, 0.22, 0.16), (-0.45, -0.2, 0), mat_idx=2)
    helmet = finish_part("Helmet_Head", bm_h, mats, HEAD_C)

    bm_c, bm_b = bmesh.new(), bmesh.new()
    build_base_cuirass_and_belt(bm_c, bm_b, 0, 1, 2, skirt_len=0.38)
    # Baroque gold filigree ribs + asymmetric burgundy velvet noble cape
    for sx in (-0.12, 0.0, 0.12):
        add_box(bm_c, UPPER_C + Vector((sx, -0.185, 0.04)), (0.035, 0.035, 0.34), mat_idx=1)
    add_cyl(bm_c, UPPER_C + Vector((0, 0, 0.23)), 0.21, 0.18, 0.09, segs=12, mat_idx=3)  # noble ruff collar
    add_box(bm_c, UPPER_C + Vector((-0.10, 0.20, -0.10)), (0.38, 0.045, 0.64), (0.14, 0, 0.06), mat_idx=2)
    chest = finish_part("Chest_UpperTorso", bm_c, mats, UPPER_C)
    belt = finish_part("Belt_LowerTorso", bm_b, mats, LOWER_C)

    arms = []
    for s, name, piv in [(-1, "Pauldron_LeftUpperArm", L_ARM_C), (1, "Pauldron_RightUpperArm", R_ARM_C)]:
        bm_a = bmesh.new()
        add_cyl(bm_a, piv + Vector((s * 0.03, 0, 0.06)), 0.13, 0.13, 0.18, segs=10, mat_idx=0)
        add_box(bm_a, piv + Vector((s * 0.04, 0, 0.12)), (0.22, 0.24, 0.05), (0, s * 0.22, 0), mat_idx=1)
        arms.append(finish_part(name, bm_a, mats, piv))

    return [helmet, chest, belt] + arms, "Armor_08_ConquistadorReal.fbx"


# ============================================================================
# 9. ARMOR 09 [PREMIUM] — PACTO MESTIZO (Spanish + Indigenous + Demonic Runes)
# ============================================================================
def build_armor_09_premium_mestizo():
    clear_scene()
    charred_steel = make_mat("MestSteel", (0.12, 0.10, 0.12), rough=0.38, metal=0.82, seed=901)
    inca_gold = make_mat("MestGold", (0.82, 0.58, 0.16), rough=0.28, metal=0.88, seed=902)
    blood_weave = make_mat("MestWeave", (0.54, 0.06, 0.08), rough=0.78, metal=0.03, seed=903)
    skull_bone = make_mat("MestBone", (0.76, 0.70, 0.60), rough=0.50, metal=0.05, seed=904)
    demon_rune = make_mat("MestRuneGlow", (1.0, 0.18, 0.08), rough=0.14, metal=0.0, emit=(1.0, 0.16, 0.06), emit_str=7.5, seed=905)
    mats = [charred_steel, inca_gold, blood_weave, skull_bone]

    # Asymmetric Hybrid Helmet: Right half fractured Spanish Morion + Left half Horned Inca Demon Skull!
    bm_h = bmesh.new()
    add_box(bm_h, HEAD_C + Vector((0.08, 0, 0.08)), (0.18, 0.24, 0.22), mat_idx=0)  # Spanish steel half
    add_box(bm_h, HEAD_C + Vector((0.06, 0, 0.21)), (0.04, 0.34, 0.11), mat_idx=1)  # Broken gold morion crest
    add_box(bm_h, HEAD_C + Vector((-0.08, -0.02, 0.06)), (0.18, 0.24, 0.22), mat_idx=3)  # Inca demon skull half
    # Sweeping demonic horn on left + broken horn stump on right
    add_box(bm_h, HEAD_C + Vector((-0.24, 0.02, 0.18)), (0.24, 0.08, 0.08), (0, 0.45, 0.2), mat_idx=0)
    add_box(bm_h, HEAD_C + Vector((-0.36, 0.06, 0.28)), (0.16, 0.06, 0.06), (0, 0.85, 0.2), mat_idx=0)
    helmet = finish_part("Helmet_Head", bm_h, mats, HEAD_C)

    bm_he = bmesh.new()
    add_box(bm_he, HEAD_C + Vector((-0.09, -0.15, 0.06)), (0.06, 0.025, 0.035), mat_idx=0)
    h_emit = finish_part("HelmetRunes_Emissive", bm_he, [demon_rune], HEAD_C)

    bm_c, bm_b = bmesh.new(), bmesh.new()
    build_base_cuirass_and_belt(bm_c, bm_b, 0, 1, 2, skirt_len=0.42)
    # Half conquistador plate / half crimson Andean ritual mantle
    add_box(bm_c, UPPER_C + Vector((-0.10, -0.18, 0.04)), (0.22, 0.05, 0.36), mat_idx=2)
    add_box(bm_c, UPPER_C + Vector((0.10, -0.18, 0.04)), (0.22, 0.05, 0.36), mat_idx=0)
    chest = finish_part("Chest_UpperTorso", bm_c, mats, UPPER_C)
    belt = finish_part("Belt_LowerTorso", bm_b, mats, LOWER_C)

    # Separate blazing Demonic Inca/Colonial Runes across chest (Regla 8)
    bm_ce = bmesh.new()
    add_box(bm_ce, UPPER_C + Vector((0, -0.215, 0.06)), (0.22, 0.025, 0.05), mat_idx=0)
    add_box(bm_ce, UPPER_C + Vector((0, -0.215, 0.06)), (0.05, 0.025, 0.24), mat_idx=0)
    add_box(bm_ce, UPPER_C + Vector((0, -0.215, 0.06)), (0.14, 0.025, 0.14), (0, math.radians(45), 0), mat_idx=0)
    c_emit = finish_part("ArmorRunes_Emissive", bm_ce, [demon_rune], UPPER_C)

    # Asymmetric pauldrons: Left = Inca Demon Skull Pauldron, Right = Spiked Conquistador Steel Pauldron
    bm_al = bmesh.new()
    add_box(bm_al, L_ARM_C + Vector((-0.04, 0, 0.07)), (0.22, 0.24, 0.17), (0, -0.28, 0), mat_idx=3)
    add_box(bm_al, L_ARM_C + Vector((-0.13, 0, 0.16)), (0.14, 0.07, 0.07), (0, 0.5, 0), mat_idx=2)
    arm_l = finish_part("Pauldron_LeftUpperArm", bm_al, mats, L_ARM_C)

    bm_ar = bmesh.new()
    add_box(bm_ar, R_ARM_C + Vector((0.04, 0, 0.07)), (0.22, 0.24, 0.17), (0, 0.28, 0), mat_idx=0)
    add_box(bm_ar, R_ARM_C + Vector((0.06, 0, 0.15)), (0.18, 0.20, 0.05), (0, 0.28, 0), mat_idx=1)
    arm_r = finish_part("Pauldron_RightUpperArm", bm_ar, mats, R_ARM_C)

    return [helmet, h_emit, chest, c_emit, belt, arm_l, arm_r], "Armor_09_SincretismoDemoniaco.fbx"


def render_premium_preview(preview_name):
    scene = bpy.context.scene
    scene.render.engine = "BLENDER_EEVEE"
    scene.render.resolution_x = 540
    scene.render.resolution_y = 540
    world = bpy.data.worlds.new("ArmorQAWorld")
    scene.world = world
    world.use_nodes = True
    bg = world.node_tree.nodes.get("Background")
    if bg:
        bg.inputs["Color"].default_value = (0.09, 0.08, 0.11, 1.0)
        bg.inputs["Strength"].default_value = 0.85

    for name, loc, energy, col in [
        ("Key", (-1.8, -2.8, 2.4), 260, (1.0, 0.93, 0.85)),
        ("Rim", (1.8, 2.2, 2.0), 220, (1.0, 0.40, 0.22)),
    ]:
        ld = bpy.data.lights.new(name, type="POINT")
        ld.energy = energy
        ld.color = col
        lo = bpy.data.objects.new(name, ld)
        lo.location = loc
        scene.collection.objects.link(lo)

    cd = bpy.data.cameras.new("ArmorCam")
    cd.lens = 45
    co = bpy.data.objects.new("ArmorCam", cd)
    scene.collection.objects.link(co)
    scene.camera = co
    loc = Vector((0.65, -2.35, 1.28))
    target = Vector((0.0, 0.0, 1.08))
    co.location = loc
    co.rotation_euler = (target - loc).normalized().to_track_quat("-Z", "Y").to_euler()
    out_png = os.path.join(PREVIEW_DIR, preview_name)
    scene.render.filepath = out_png
    bpy.ops.render.render(write_still=True)
    return out_png


if __name__ == "__main__":
    builders = [
        (build_armor_01, None),
        (build_armor_02, None),
        (build_armor_03, None),
        (build_armor_04, None),
        (build_armor_05, None),
        (build_armor_06, None),
        (build_armor_07_premium_inti, "qa_armor_07_inti.png"),
        (build_armor_08_premium_hidalgo, "qa_armor_08_hidalgo.png"),
        (build_armor_09_premium_mestizo, "qa_armor_09_mestizo.png"),
    ]
    exported = []
    for fn, preview in builders:
        objs, fname = fn()
        fbx_p = export_armor(objs, fname)
        png_p = render_premium_preview(preview) if preview else None
        exported.append((fname, fbx_p, png_p))
    print("NINE_ARMORS_EXPORTED:", len(exported))
    for item in exported:
        print(" ->", item[0])
