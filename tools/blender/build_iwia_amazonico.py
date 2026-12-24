"""
tools/blender/build_iwia_amazonico.py
Models TWO stylized low-poly dark-fantasy assets based on the approved Option 3C
("Iwia — Chamán Uwishin Shuar Real"):
  1. assets/exports/Iwia_Amazonico.fbx  (< 6,000 tris, Motor6D-ready limbs + Spear + Cerbatana)
  2. assets/exports/Iwia_Anaconda.fbx   (< 4,500 tris, segmented bone-skulled flaring-finned Abyssal Anaconda)

Also renders QA previews:
  - assets/previews/qa_iwia_amazonico.png
  - assets/previews/qa_iwia_anaconda.png
"""

import math
import os
import bpy
import bmesh
from mathutils import Vector

REPO = "/home/diego/Cazadores_Andinos"
FBX_IWIA = os.path.join(REPO, "assets", "exports", "Iwia_Amazonico.fbx")
FBX_SNAKE = os.path.join(REPO, "assets", "exports", "Iwia_Anaconda.fbx")
QA_IWIA = os.path.join(REPO, "assets", "previews", "qa_iwia_amazonico.png")
QA_SNAKE = os.path.join(REPO, "assets", "previews", "qa_iwia_anaconda.png")
os.makedirs(os.path.dirname(FBX_IWIA), exist_ok=True)
os.makedirs(os.path.dirname(QA_IWIA), exist_ok=True)


def clear_scene():
    if bpy.context.active_object and bpy.context.active_object.mode != "OBJECT":
        bpy.ops.object.mode_set(mode="OBJECT")
    for coll in (
        bpy.data.objects,
        bpy.data.collections,
        bpy.data.meshes,
        bpy.data.materials,
        bpy.data.lights,
        bpy.data.cameras,
    ):
        for item in list(coll):
            coll.remove(item)


def make_packed_texture(name, base_rgb, variation=0.05, size=64, seed=1):
    img = bpy.data.images.new(name=name, width=size, height=size, alpha=True)
    pixels = [0.0] * (size * size * 4)
    r0, g0, b0 = base_rgb
    for y in range(size):
        for x in range(size):
            n = math.sin((x + seed * 7) * 0.42) * math.cos((y + seed * 11) * 0.42)
            v = n * variation
            idx = (y * size + x) * 4
            pixels[idx + 0] = min(1.0, max(0.0, r0 + v))
            pixels[idx + 1] = min(1.0, max(0.0, g0 + v))
            pixels[idx + 2] = min(1.0, max(0.0, b0 + v))
            pixels[idx + 3] = 1.0
    img.pixels.foreach_set(pixels)
    img.pack()
    return img


def make_mat(name, rgb, rough=0.62, metal=0.10, emit_rgb=None, emit_str=0.0, alpha=1.0, seed=1):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    nt.nodes.clear()
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
    tex = nt.nodes.new("ShaderNodeTexImage")
    tex.image = make_packed_texture(f"Tex_{name}", rgb, variation=0.035, size=64, seed=seed)
    nt.links.new(tex.outputs["Color"], bsdf.inputs["Base Color"])
    bsdf.inputs["Roughness"].default_value = rough
    bsdf.inputs["Metallic"].default_value = metal
    if alpha < 1.0 and "Alpha" in bsdf.inputs:
        bsdf.inputs["Alpha"].default_value = alpha
    if emit_rgb and emit_str > 0:
        bsdf.inputs["Emission Color"].default_value = (*emit_rgb, 1.0)
        bsdf.inputs["Emission Strength"].default_value = emit_str
    nt.links.new(bsdf.outputs["BSDF"], out.inputs["Surface"])
    return m


def add_block(name, loc, scale, mat, rot=(0.0, 0.0, 0.0), bevel=0.03, taper_top=1.0):
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    if taper_top != 1.0:
        for v in bm.verts:
            if v.co.z > 0:
                v.co.x *= taper_top
                v.co.y *= taper_top
    bmesh.ops.bevel(bm, geom=list(bm.edges), offset=bevel, segments=1, affect="EDGES")
    mesh = bpy.data.meshes.new(name)
    bm.to_mesh(mesh)
    bm.free()
    mesh.materials.append(mat)
    obj = bpy.data.objects.new(name, mesh)
    obj.location = loc
    obj.scale = scale
    obj.rotation_euler = rot
    bpy.context.scene.collection.objects.link(obj)
    return obj


def add_cone(name, loc, scale, mat, rot=(0.0, 0.0, 0.0), segs=6, r1=0.5, r2=0.04):
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=True, cap_tris=False, segments=segs, radius1=r1, radius2=r2, depth=1.0)
    mesh = bpy.data.meshes.new(name)
    bm.to_mesh(mesh)
    bm.free()
    mesh.materials.append(mat)
    obj = bpy.data.objects.new(name, mesh)
    obj.location = loc
    obj.scale = scale
    obj.rotation_euler = rot
    bpy.context.scene.collection.objects.link(obj)
    return obj


def add_cyl(name, loc, scale, mat, rot=(0.0, 0.0, 0.0), segs=8):
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=True, cap_tris=False, segments=segs, radius1=0.5, radius2=0.5, depth=1.0)
    mesh = bpy.data.meshes.new(name)
    bm.to_mesh(mesh)
    bm.free()
    mesh.materials.append(mat)
    obj = bpy.data.objects.new(name, mesh)
    obj.location = loc
    obj.scale = scale
    obj.rotation_euler = rot
    bpy.context.scene.collection.objects.link(obj)
    return obj


def join_parts(parts, target_name):
    bpy.ops.object.select_all(action="DESELECT")
    for p in parts:
        p.select_set(True)
    bpy.context.view_layer.objects.active = parts[0]
    bpy.ops.object.join()
    obj = bpy.context.active_object
    obj.name = target_name
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
    return obj


def render_qa(out_path, cam_loc, target_loc, key_col, rim_col):
    scn = bpy.context.scene
    scn.render.engine = "BLENDER_EEVEE"
    scn.render.resolution_x = 768
    scn.render.resolution_y = 768
    scn.render.image_settings.file_format = "PNG"
    if hasattr(scn.eevee, "taa_render_samples"):
        scn.eevee.taa_render_samples = 16

    ld = bpy.data.lights.new("Key", type="POINT")
    ld.energy = 320
    ld.color = key_col
    lo = bpy.data.objects.new("Key", ld)
    lo.location = (-2.6, -4.0, 3.6)
    scn.collection.objects.link(lo)

    ld2 = bpy.data.lights.new("Rim", type="POINT")
    ld2.energy = 420
    ld2.color = rim_col
    lo2 = bpy.data.objects.new("Rim", ld2)
    lo2.location = (2.8, 2.8, 3.4)
    scn.collection.objects.link(lo2)

    cd = bpy.data.cameras.new("QACam")
    cd.lens = 45
    cam = bpy.data.objects.new("QACam", cd)
    cam.location = Vector(cam_loc)
    cam.rotation_euler = (Vector(target_loc) - cam.location).normalized().to_track_quat("-Z", "Y").to_euler()
    scn.collection.objects.link(cam)
    scn.camera = cam
    scn.render.filepath = out_path
    bpy.ops.render.render(write_still=True)
    print("Saved QA preview:", out_path)


# ============================================================================
# 1. IWIA AMAZÓNICO (OPCIÓN 3C — CHAMÁN UWISHIN SHUAR REAL)
# ============================================================================
def build_iwia_amazonico():
    clear_scene()

    # Paleta fiel a la Opción 3C (Chamán Uwishin Shuar Real) con texturas embebidas para Roblox Studio
    mat_skin = make_mat("IwiaObsidianSkin", (0.14, 0.12, 0.18), rough=0.55, metal=0.18, seed=11)
    mat_robe = make_mat("IwiaTarachViolet", (0.28, 0.11, 0.40), rough=0.72, metal=0.06, seed=12)
    mat_robe_dark = make_mat("IwiaTarachDark", (0.11, 0.06, 0.19), rough=0.76, metal=0.08, seed=13)
    mat_gold = make_mat("IwiaAntiqueGold", (0.95, 0.74, 0.22), rough=0.24, metal=0.92, seed=14)
    mat_emerald = make_mat("IwiaBeetleEmerald", (0.08, 0.82, 0.68), rough=0.22, metal=0.65, seed=15)
    mat_wood = make_mat("IwiaChontaWood", (0.34, 0.19, 0.12), rough=0.68, metal=0.05, seed=16)
    mat_veil = make_mat("IwiaSpectralVeil", (0.68, 0.56, 0.94), rough=0.32, metal=0.0, alpha=0.55, seed=17)
    mat_cyan_glow = make_mat("IwiaVenomCyanEmit", (0.22, 0.98, 0.96), rough=0.14, metal=0.0, emit_rgb=(0.22, 0.98, 0.96), emit_str=9.5, seed=18)
    mat_violet_glow = make_mat("IwiaAbyssVioletEmit", (0.68, 0.30, 1.0), rough=0.14, metal=0.0, emit_rgb=(0.65, 0.26, 1.0), emit_str=8.5, seed=19)

    # 1. LowerTorso (flowing Shuar tarach skirt + antique gold embroidery + shakap waist sash with hanging charms)
    lt_parts = [
        add_block("lt_pelvis", (0, 0, 1.38), (0.48, 0.30, 0.32), mat_robe, bevel=0.04),
        # Woven shakap waist sash + antique gold buckle
        add_block("lt_sash", (0, -0.01, 1.48), (0.54, 0.36, 0.16), mat_robe_dark, bevel=0.03),
        add_block("lt_sash_gold", (0, -0.01, 1.48), (0.56, 0.38, 0.05), mat_gold, bevel=0.01),
        # Layered long tarach ceremonial robe panels (front, sides, back)
        add_block("lt_front", (0, -0.18, 0.88), (0.34, 0.07, 0.98), mat_robe, rot=(-0.06, 0, 0), bevel=0.02, taper_top=0.86),
        add_block("lt_front_hem", (0, -0.21, 0.42), (0.36, 0.08, 0.10), mat_gold, rot=(-0.06, 0, 0), bevel=0.01),
        add_block("lt_back", (0, 0.19, 0.88), (0.44, 0.07, 1.02), mat_robe_dark, rot=(0.08, 0, 0), bevel=0.02, taper_top=0.84),
        add_block("lt_back_hem", (0, 0.23, 0.40), (0.46, 0.08, 0.10), mat_gold, rot=(0.08, 0, 0), bevel=0.01),
    ]
    for sx in (-1.0, 1.0):
        lt_parts.append(add_block(f"lt_side_{sx}", (sx * 0.26, 0.0, 0.98), (0.08, 0.34, 0.82), mat_robe, rot=(0, sx * -0.10, 0), bevel=0.02))
        lt_parts.append(add_block(f"lt_side_g_{sx}", (sx * 0.29, 0.0, 0.60), (0.09, 0.35, 0.08), mat_gold, rot=(0, sx * -0.10, 0), bevel=0.01))
        # Hanging shakap bone/gold charms
        for ci in range(3):
            lt_parts.append(add_cone(f"lt_ch_{sx}_{ci}", (sx * (0.14 + ci * 0.07), -0.20 + ci * 0.06, 1.28), (0.04, 0.04, 0.16), mat_gold, rot=(math.pi, 0, 0)))
    join_parts(lt_parts, "LowerTorso")

    # 2. UpperTorso (slender elongated Uwishin torso + ornate beaded shauk pectoral collar with emerald beetle wings)
    ut_parts = [
        add_block("ut_core", (0, 0, 1.92), (0.50, 0.30, 0.80), mat_robe, bevel=0.06, taper_top=1.18),
        add_block("ut_neck", (0, 0.0, 2.38), (0.18, 0.18, 0.24), mat_skin, bevel=0.04),
        # Ornate Shuar beaded pectoral collar (shauk) in antique gold & iridescent emerald
        add_block("ut_col1", (0, -0.17, 2.18), (0.56, 0.10, 0.14), mat_gold, rot=(0.18, 0, 0), bevel=0.02),
        add_block("ut_col2", (0, -0.19, 2.06), (0.42, 0.08, 0.12), mat_emerald, rot=(0.14, 0, 0), bevel=0.02),
        add_block("ut_col3", (0, -0.20, 1.94), (0.24, 0.07, 0.12), mat_gold, rot=(0.10, 0, math.radians(45)), bevel=0.01),
    ]
    # Iridescent emerald beetle-wing tassels along shoulders
    for sx in (-1.0, 1.0):
        for bi in range(4):
            ut_parts.append(add_cone(f"ut_bw_{sx}_{bi}", (sx * (0.18 + bi * 0.06), -0.17 + bi * 0.03, 2.02), (0.045, 0.045, 0.14), mat_emerald, rot=(math.pi, 0, 0)))
    join_parts(ut_parts, "UpperTorso")

    # 3. Veil_Cape (flowing spectral violet-cyan translucent veil draped from head/shoulders)
    vl_parts = [
        add_block("vl_main", (0, 0.26, 1.68), (0.86, 0.06, 1.84), mat_veil, rot=(0.18, 0, 0), bevel=0.02, taper_top=0.68),
        add_block("vl_l", (-0.38, 0.14, 1.82), (0.24, 0.05, 1.48), mat_veil, rot=(0.12, -0.22, 0.14), bevel=0.02),
        add_block("vl_r", (0.38, 0.14, 1.82), (0.24, 0.05, 1.48), mat_veil, rot=(0.12, 0.22, -0.14), bevel=0.02),
    ]
    join_parts(vl_parts, "Veil_Cape")

    # 4. Head (dark elongated carved mask + majestic Shuar Tawasap feathered crown with antique gold crest)
    hd_parts = [
        add_block("hd_skull", (0, -0.02, 2.60), (0.30, 0.34, 0.40), mat_skin, bevel=0.07, taper_top=0.90),
        add_block("hd_mask", (0, -0.18, 2.58), (0.26, 0.08, 0.34), mat_robe_dark, bevel=0.04, taper_top=0.86),
        # Antique gold Tawasap headband & forehead crest
        add_block("hd_band", (0, -0.03, 2.78), (0.36, 0.38, 0.10), mat_gold, bevel=0.02),
        add_cone("hd_crest", (0, -0.21, 2.90), (0.18, 0.08, 0.24), mat_gold, rot=(0.15, 0, 0), segs=4),
    ]
    # Grand radial Shuar Tawasap feather headdress (indigo, obsidian & emerald-cyan plumes)
    for ang_deg in range(-75, 76, 15):
        a = math.radians(ang_deg)
        fx = math.sin(a) * 0.28
        fz = math.cos(a) * 0.26
        fmat = mat_robe if (abs(ang_deg) // 15) % 2 == 0 else mat_emerald
        hd_parts.append(add_block(f"hd_f_{ang_deg}", (fx, 0.04, 2.86 + fz * 0.85), (0.07, 0.03, 0.44), fmat, rot=(-0.22, a * 0.9, 0), bevel=0.01))
        hd_parts.append(add_block(f"hd_ft_{ang_deg}", (fx * 1.25, 0.08, 3.04 + fz * 0.95), (0.055, 0.025, 0.08), mat_gold, rot=(-0.22, a * 0.9, 0), bevel=0.005))
    join_parts(hd_parts, "Head")

    ey_parts = [
        add_block("ey_l", (-0.065, -0.225, 2.62), (0.065, 0.04, 0.032), mat_cyan_glow, rot=(0, 0, -0.18), bevel=0.005),
        add_block("ey_r", (0.065, -0.225, 2.62), (0.065, 0.04, 0.032), mat_cyan_glow, rot=(0, 0, 0.18), bevel=0.005),
    ]
    join_parts(ey_parts, "Eyes_Emissive")

    # 5. Arms (slender elongated Dancer-like arms with gold armbands & woven forearm wraps)
    for side, sx in (("Left", -1.0), ("Right", 1.0)):
        ua_parts = [
            add_block(f"{side}ua", (sx * 0.38, 0.0, 2.02), (0.14, 0.14, 0.56), mat_skin, rot=(0, sx * 0.12, 0), bevel=0.04),
            add_block(f"{side}ua_g", (sx * 0.39, 0.0, 2.08), (0.17, 0.17, 0.10), mat_gold, rot=(0, sx * 0.12, 0), bevel=0.01),
        ]
        join_parts(ua_parts, f"{side}UpperArm")

        la_parts = [
            add_block(f"{side}la", (sx * 0.44, -0.08, 1.52), (0.12, 0.13, 0.56), mat_robe, rot=(0.18, 0, 0), bevel=0.03),
            add_block(f"{side}la_g", (sx * 0.44, -0.10, 1.38), (0.14, 0.15, 0.08), mat_gold, rot=(0.18, 0, 0), bevel=0.01),
            add_block(f"{side}la_h", (sx * 0.45, -0.14, 1.22), (0.10, 0.12, 0.14), mat_skin, bevel=0.03),
        ]
        join_parts(la_parts, f"{side}LowerArm")

    # 6. Weapons: Ornate Chonta Venom Spear (Right hand, aligned cleanly along one vector) + Carved Cerbatana (Left hand)
    # Spear direction: forward (-Y) and slightly downward (-Z) from right hand (0.45, -0.14, 1.22)
    sp_hand = Vector((0.45, -0.14, 1.22))
    sp_dir = Vector((0.0, -0.94, -0.34)).normalized()
    sp_rot = sp_dir.to_track_quat("Z", "X").to_euler()
    sp_parts = [
        add_cyl("sp_shaft", sp_hand + sp_dir * 0.25, (0.048, 0.048, 2.35), mat_wood, rot=sp_rot),
        add_cyl("sp_band1", sp_hand + sp_dir * 1.18, (0.072, 0.072, 0.14), mat_gold, rot=sp_rot),
        add_cyl("sp_band2", sp_hand - sp_dir * 0.85, (0.065, 0.065, 0.10), mat_gold, rot=sp_rot),
        add_cone("sp_head", sp_hand + sp_dir * 1.54, (0.20, 0.08, 0.62), mat_robe_dark, rot=sp_rot, segs=4),
    ]
    join_parts(sp_parts, "Spear")

    sp_em = [
        add_cone("sp_glow", sp_hand + sp_dir * 1.58, (0.14, 0.10, 0.56), mat_cyan_glow, rot=sp_rot, segs=4),
    ]
    join_parts(sp_em, "Spear_Emissive")

    # Cerbatana direction: forward (-Y) and slightly inward/downward from left hand (-0.45, -0.14, 1.22)
    cb_hand = Vector((-0.45, -0.14, 1.22))
    cb_dir = Vector((0.12, -0.96, -0.25)).normalized()
    cb_rot = cb_dir.to_track_quat("Z", "X").to_euler()
    cb_parts = [
        add_cyl("cb_tube", cb_hand + cb_dir * 0.15, (0.052, 0.052, 1.72), mat_wood, rot=cb_rot),
        add_cyl("cb_g1", cb_hand + cb_dir * 0.92, (0.072, 0.072, 0.10), mat_gold, rot=cb_rot),
        add_cyl("cb_g2", cb_hand - cb_dir * 0.62, (0.072, 0.072, 0.10), mat_gold, rot=cb_rot),
        add_cyl("cb_mid", cb_hand + cb_dir * 0.15, (0.066, 0.066, 0.14), mat_robe, rot=cb_rot),
    ]
    join_parts(cb_parts, "Cerbatana")

    # 7. Legs (tall slender Dancer-like legs with woven Amazonian shin bindings)
    for side, sx in (("Left", -1.0), ("Right", 1.0)):
        ul_parts = [
            add_block(f"{side}ul", (sx * 0.15, 0.0, 0.94), (0.18, 0.20, 0.64), mat_skin, bevel=0.05),
        ]
        join_parts(ul_parts, f"{side}UpperLeg")

        ll_parts = [
            add_block(f"{side}ll", (sx * 0.15, 0.0, 0.36), (0.16, 0.18, 0.64), mat_robe_dark, bevel=0.04),
            add_block(f"{side}ll_g", (sx * 0.15, 0.0, 0.56), (0.18, 0.20, 0.07), mat_gold, bevel=0.01),
            add_block(f"{side}ll_ft", (sx * 0.15, -0.08, 0.06), (0.14, 0.28, 0.12), mat_skin, bevel=0.03),
        ]
        join_parts(ll_parts, f"{side}LowerLeg")

    # 8. Runes_Emissive (glowing violet-cyan Amazonian markings on chest/arms)
    rn_parts = [
        add_block("rn_c", (0, -0.21, 1.94), (0.10, 0.04, 0.10), mat_violet_glow, rot=(0, 0, math.radians(45)), bevel=0.005),
        add_block("rn_l", (-0.40, -0.07, 1.76), (0.04, 0.04, 0.18), mat_cyan_glow, bevel=0.005),
        add_block("rn_r", (0.40, -0.07, 1.76), (0.04, 0.04, 0.18), mat_cyan_glow, bevel=0.005),
    ]
    join_parts(rn_parts, "Runes_Emissive")

    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.export_scene.fbx(
        filepath=FBX_IWIA,
        use_selection=True,
        apply_scale_options="FBX_SCALE_ALL",
        path_mode="COPY",
        embed_textures=True,
        axis_forward="-Z",
        axis_up="Y",
    )
    tris = sum(sum(len(p.vertices) - 2 for p in o.data.polygons) for o in bpy.data.objects if o.type == "MESH")
    print(f"Exported Iwia_Amazonico: {FBX_IWIA} (tris={tris})")
    render_qa(QA_IWIA, (1.8, -5.0, 1.85), (0, 0, 1.65), (1.0, 0.98, 0.95), (0.65, 0.45, 1.0))


# ============================================================================
# 2. ANACONDA ABISMAL DE IWIA (CRÁNEO ÓSEO + ALETAS LATERALES + RUNAS CIAN)
# ============================================================================
def build_iwia_anaconda():
    clear_scene()

    # Paleta fiel a la Opción 3C: cráneo marfil/hueso cálido, escamas violeta-amatista y esmeralda, vientre ocre dorado, anillos de oro y runas cian
    mat_scale = make_mat("AnaDarkEmerald", (0.11, 0.42, 0.34), rough=0.46, metal=0.20, seed=21)
    mat_violet = make_mat("AnaAbyssViolet", (0.32, 0.14, 0.48), rough=0.50, metal=0.18, seed=22)
    mat_belly = make_mat("AnaBellyOchre", (0.72, 0.62, 0.34), rough=0.64, metal=0.06, seed=23)
    mat_bone = make_mat("AnaPaleBone", (0.90, 0.85, 0.72), rough=0.42, metal=0.05, seed=24)
    mat_gold = make_mat("AnaRitualGold", (0.96, 0.74, 0.20), rough=0.22, metal=0.92, seed=25)
    mat_cyan = make_mat("AnaCyanEmit", (0.18, 0.98, 0.95), rough=0.12, metal=0.0, emit_rgb=(0.18, 0.98, 0.95), emit_str=10.5, seed=26)

    # 1. Head (Terrifying pale bone-armored skull + wide flaring lateral bone cheek-fins + gaping fanged jaw!)
    hd_parts = [
        add_block("ana_cranium", (0, -0.55, 1.65), (0.66, 0.84, 0.42), mat_bone, rot=(0.12, 0, 0), bevel=0.06, taper_top=0.82),
        add_block("ana_snout", (0, -1.02, 1.60), (0.46, 0.46, 0.26), mat_bone, rot=(0.18, 0, 0), bevel=0.04, taper_top=0.75),
        # Gaping lower jaw
        add_block("ana_jaw", (0, -0.82, 1.24), (0.48, 0.76, 0.18), mat_bone, rot=(-0.48, 0, 0), bevel=0.04, taper_top=0.80),
        # Crown bone crest spikes
        add_cone("ana_cr1", (0, -0.35, 1.96), (0.18, 0.18, 0.42), mat_bone, rot=(-0.45, 0, 0)),
    ]
    # Wide flaring lateral bone cheek-fins (signature silhouette from user's reference!) + needle fangs
    for sx in (-1.0, 1.0):
        hd_parts.extend([
            add_cone(f"ana_fin_{sx}", (sx * 0.72, -0.52, 1.66), (0.34, 0.24, 0.98), mat_bone, rot=(0.15, sx * 1.48, 0), segs=4),
            add_cone(f"ana_fin2_{sx}", (sx * 0.56, -0.34, 1.82), (0.20, 0.16, 0.56), mat_bone, rot=(-0.20, sx * 1.15, 0), segs=4),
            # Upper & lower long venom fangs
            add_cone(f"ana_uf_{sx}", (sx * 0.18, -1.08, 1.42), (0.07, 0.07, 0.28), mat_bone, rot=(math.pi, 0, 0)),
            add_cone(f"ana_lf_{sx}", (sx * 0.14, -1.02, 1.18), (0.055, 0.055, 0.20), mat_bone, rot=(0, 0, 0)),
        ])
    join_parts(hd_parts, "Head")

    ey_parts = [
        add_block("ana_ey_l", (-0.22, -0.88, 1.72), (0.12, 0.10, 0.10), mat_cyan, bevel=0.02),
        add_block("ana_ey_r", (0.22, -0.88, 1.72), (0.12, 0.10, 0.10), mat_cyan, bevel=0.02),
    ]
    join_parts(ey_parts, "Eyes_Emissive")

    # 2. Neck (massive coiled upper neck with antique gold ritual rings + dorsal bone spines)
    nk_parts = [
        add_block("nk_main", (0, 0.05, 1.44), (0.64, 0.78, 0.62), mat_scale, rot=(0.28, 0, 0), bevel=0.10),
        add_block("nk_belly", (0, -0.02, 1.18), (0.48, 0.72, 0.20), mat_belly, rot=(0.28, 0, 0), bevel=0.04),
        # Ceremonial antique gold neck rings
        add_cyl("nk_ring1", (0, -0.10, 1.48), (0.72, 0.72, 0.14), mat_gold, rot=(1.30, 0, 0), segs=10),
        add_cyl("nk_ring2", (0, 0.18, 1.38), (0.76, 0.76, 0.14), mat_gold, rot=(1.22, 0, 0), segs=10),
        add_cone("nk_sp1", (0, 0.08, 1.86), (0.14, 0.14, 0.36), mat_bone, rot=(-0.4, 0, 0)),
    ]
    join_parts(nk_parts, "Neck")

    # 3. Segmented sinuous Body_1 .. Body_4 + Tail (Motor6D-ready overlapped S-coil segments!)
    segs_spec = [
        ("Body_1", (0.12, 0.62, 1.08), (0.68, 0.94, 0.64), (0.38, 0, -0.20), mat_violet),
        ("Body_2", (0.38, 1.22, 0.62), (0.72, 0.98, 0.62), (0.28, 0, -0.32), mat_scale),
        ("Body_3", (0.20, 1.88, 0.36), (0.66, 0.98, 0.54), (0.08, 0, 0.28), mat_violet),
        ("Body_4", (-0.26, 2.52, 0.28), (0.52, 0.94, 0.44), (0.0, 0, 0.38), mat_scale),
        ("Tail", (-0.72, 3.12, 0.20), (0.30, 0.98, 0.26), (0.0, 0, 0.28), mat_violet),
    ]
    rn_parts = []
    for name, loc, sc, rot, mat in segs_spec:
        parts = [
            add_block(f"{name}_c", loc, sc, mat, rot=rot, bevel=0.10),
            add_block(f"{name}_b", (loc[0], loc[1], loc[2] - sc[2] * 0.34), (sc[0] * 0.75, sc[1] * 0.92, sc[2] * 0.32), mat_belly, rot=rot, bevel=0.04),
            add_cone(f"{name}_sp", (loc[0], loc[1], loc[2] + sc[2] * 0.56), (0.14, 0.14, 0.34), mat_bone, rot=(-0.35, 0, rot[2])),
        ]
        join_parts(parts, name)
        # Glowing cyan scale runes on each side
        rn_parts.append(add_block(f"rn_{name}_l", (loc[0] - sc[0] * 0.48, loc[1], loc[2] + 0.04), (0.07, 0.22, 0.08), mat_cyan, rot=rot, bevel=0.01))
        rn_parts.append(add_block(f"rn_{name}_r", (loc[0] + sc[0] * 0.48, loc[1], loc[2] + 0.04), (0.07, 0.22, 0.08), mat_cyan, rot=rot, bevel=0.01))

    join_parts(rn_parts, "Runes_Emissive")

    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.export_scene.fbx(
        filepath=FBX_SNAKE,
        use_selection=True,
        apply_scale_options="FBX_SCALE_ALL",
        path_mode="COPY",
        embed_textures=True,
        axis_forward="-Z",
        axis_up="Y",
    )
    tris = sum(sum(len(p.vertices) - 2 for p in o.data.polygons) for o in bpy.data.objects if o.type == "MESH")
    print(f"Exported Iwia_Anaconda: {FBX_SNAKE} (tris={tris})")
    render_qa(QA_SNAKE, (2.6, -4.4, 2.2), (0, 0.5, 0.95), (1.0, 0.98, 0.94), (0.35, 0.85, 1.0))


if __name__ == "__main__":
    build_iwia_amazonico()
    build_iwia_anaconda()
