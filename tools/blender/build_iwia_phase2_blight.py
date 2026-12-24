"""
tools/blender/build_iwia_phase2_blight.py
Models Iwia Amazónico's Phase II Withered / Corrupted Form ("Iwia Marchita — Estilo Blight")
after consuming her Anaconda's venomous soul at 50% HP.

Features:
- Hunched, twisted, withered silhouette with tattered/shredded Shuar tarach robes & broken tawasap feathers
- Split/shattered mask revealing a horrifying Blight-style gaping mutated jaw dripping glowing jungle venom
- Glowing toxic serum veins, pustules, and dripping venom fissures bursting from chest, shoulder, and arms
- Corrupted venom-dripping chonta spear & cerbatana
- Embedded packed textures (embed_textures=True) for clean Roblox Studio import

Exports: assets/exports/Iwia_Amazonico_P2.fbx
Preview: assets/previews/qa_iwia_p2_blight.png
"""

import math
import os
import bpy
import bmesh
from mathutils import Vector

REPO = "/home/diego/Cazadores_Andinos"
FBX_OUT = os.path.join(REPO, "assets", "exports", "Iwia_Amazonico_P2.fbx")
QA_OUT = os.path.join(REPO, "assets", "previews", "qa_iwia_p2_blight.png")
os.makedirs(os.path.dirname(FBX_OUT), exist_ok=True)
os.makedirs(os.path.dirname(QA_OUT), exist_ok=True)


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


def make_packed_texture(name, base_rgb, variation=0.045, size=64, seed=1):
    img = bpy.data.images.new(name=name, width=size, height=size, alpha=True)
    pixels = [0.0] * (size * size * 4)
    r0, g0, b0 = base_rgb
    for y in range(size):
        for x in range(size):
            n = math.sin((x + seed * 9) * 0.48) * math.cos((y + seed * 13) * 0.48)
            v = n * variation
            idx = (y * size + x) * 4
            pixels[idx + 0] = min(1.0, max(0.0, r0 + v))
            pixels[idx + 1] = min(1.0, max(0.0, g0 + v))
            pixels[idx + 2] = min(1.0, max(0.0, b0 + v))
            pixels[idx + 3] = 1.0
    img.pixels.foreach_set(pixels)
    img.pack()
    return img


def make_mat(name, rgb, rough=0.75, metal=0.08, emit_rgb=None, emit_str=0.0, alpha=1.0, seed=1):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    nt.nodes.clear()
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
    tex = nt.nodes.new("ShaderNodeTexImage")
    tex.image = make_packed_texture(f"Tex_{name}", rgb, variation=0.04, size=64, seed=seed)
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


def add_blister(name, loc, scale, mat):
    bm = bmesh.new()
    bmesh.ops.create_icosphere(bm, subdivisions=1, radius=0.5)
    mesh = bpy.data.meshes.new(name)
    bm.to_mesh(mesh)
    bm.free()
    mesh.materials.append(mat)
    obj = bpy.data.objects.new(name, mesh)
    obj.location = loc
    obj.scale = scale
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


def build_iwia_phase2_blight():
    clear_scene()

    # Paleta marchita estilo Blight (Dead by Daylight) fusionada con veneno selvático abismal
    mat_wither_skin = make_mat("BlightWitherSkin", (0.22, 0.17, 0.16), rough=0.86, metal=0.04, seed=31)
    mat_rot_flesh = make_mat("BlightRotFlesh", (0.34, 0.09, 0.08), rough=0.72, metal=0.05, seed=32)
    mat_tattered_robe = make_mat("BlightTatteredTarach", (0.20, 0.15, 0.22), rough=0.92, metal=0.02, seed=33)
    mat_burlap_veil = make_mat("BlightRaggedVeil", (0.28, 0.24, 0.22), rough=0.95, metal=0.0, alpha=0.72, seed=34)
    mat_tarnish_gold = make_mat("BlightTarnishedGold", (0.56, 0.44, 0.18), rough=0.52, metal=0.72, seed=35)
    mat_dead_wood = make_mat("BlightDeadChonta", (0.16, 0.12, 0.10), rough=0.85, metal=0.04, seed=36)
    # Suero/Veneno tóxico brillante (estilo Blight naranja-ámbar + veneno cian-esmeralda selvático)
    mat_blight_glow = make_mat("BlightVenomSerumEmit", (1.0, 0.62, 0.08), rough=0.14, metal=0.0, emit_rgb=(1.0, 0.54, 0.05), emit_str=11.0, seed=37)
    mat_jungle_glow = make_mat("BlightJunglePoisonEmit", (0.24, 0.98, 0.72), rough=0.14, metal=0.0, emit_rgb=(0.20, 0.96, 0.68), emit_str=10.5, seed=38)

    # 1. LowerTorso (tattered, shredded tarach strips hanging unevenly + rusted shakap sash)
    lt_parts = [
        add_block("lt_pelvis", (0, 0.02, 1.32), (0.46, 0.30, 0.30), mat_tattered_robe, rot=(0.10, 0, 0), bevel=0.04),
        add_block("lt_sash", (0, 0.0, 1.42), (0.52, 0.36, 0.14), mat_burlap_veil, rot=(0.08, 0, -0.06), bevel=0.03),
        add_block("lt_sash_g", (0, -0.01, 1.42), (0.50, 0.37, 0.05), mat_tarnish_gold, rot=(0.08, 0, -0.08), bevel=0.01),
        # Shredded uneven cloth strips
        add_block("lt_shred1", (-0.08, -0.18, 0.88), (0.20, 0.06, 0.88), mat_tattered_robe, rot=(-0.10, 0, 0.08), bevel=0.02, taper_top=0.65),
        add_block("lt_shred2", (0.12, -0.17, 0.96), (0.16, 0.06, 0.68), mat_burlap_veil, rot=(-0.06, 0, -0.12), bevel=0.02, taper_top=0.55),
        add_block("lt_back", (0, 0.22, 0.86), (0.42, 0.06, 0.92), mat_tattered_robe, rot=(0.18, 0, 0.05), bevel=0.02, taper_top=0.72),
    ]
    join_parts(lt_parts, "LowerTorso")

    # 2. UpperTorso (HUNCHED Blight posture leaning forward + torn chest exposing glowing venom ribs/pustules!)
    ut_parts = [
        add_block("ut_core", (0, -0.06, 1.84), (0.54, 0.36, 0.78), mat_tattered_robe, rot=(0.24, 0, -0.04), bevel=0.06, taper_top=1.22),
        # Hunched mutated dorsal hump (Blight-like hunched back with protruding bone/rot)
        add_block("ut_hump", (0.04, 0.16, 2.08), (0.56, 0.36, 0.44), mat_burlap_veil, rot=(0.35, 0, 0.08), bevel=0.08),
        add_block("ut_sh_rot_r", (0.30, -0.04, 2.12), (0.26, 0.28, 0.24), mat_rot_flesh, rot=(0.2, 0.15, 0), bevel=0.05),
        add_block("ut_sh_rag_l", (-0.32, -0.02, 2.14), (0.30, 0.34, 0.22), mat_burlap_veil, rot=(0.15, -0.22, 0), bevel=0.04),
        # Broken tarnished pectoral remnants
        add_block("ut_col_br", (-0.08, -0.24, 2.06), (0.38, 0.08, 0.10), mat_tarnish_gold, rot=(0.28, 0, -0.18), bevel=0.01),
    ]
    join_parts(ut_parts, "UpperTorso")

    # 3. Veil_Cape (ragged, decayed burlap & tattered mist hood-shroud draped over hunched shoulders)
    vl_parts = [
        add_block("vl_hood_l", (-0.28, -0.04, 2.38), (0.14, 0.44, 0.54), mat_burlap_veil, rot=(0.28, -0.18, 0.12), bevel=0.03),
        add_block("vl_hood_r", (0.28, -0.04, 2.38), (0.14, 0.44, 0.54), mat_burlap_veil, rot=(0.28, 0.18, -0.12), bevel=0.03),
        add_block("vl_cape1", (-0.14, 0.28, 1.62), (0.44, 0.06, 1.56), mat_burlap_veil, rot=(0.26, -0.10, 0.06), bevel=0.02, taper_top=0.65),
        add_block("vl_cape2", (0.18, 0.30, 1.54), (0.38, 0.06, 1.42), mat_tattered_robe, rot=(0.30, 0.12, -0.08), bevel=0.02, taper_top=0.58),
    ]
    join_parts(vl_parts, "Veil_Cape")

    # 4. Head (Hunched forward + SHATTERED mask + horrifying Blight elongated split jaw + broken Tawasap feathers!)
    hd_parts = [
        add_block("hd_cranium", (0, -0.22, 2.48), (0.34, 0.36, 0.36), mat_wither_skin, rot=(0.18, 0, 0.06), bevel=0.07),
        # Ragged cowl/hood over withered brow
        add_block("hd_cowl", (0, -0.16, 2.66), (0.44, 0.46, 0.16), mat_burlap_veil, rot=(0.10, 0, 0.05), bevel=0.04, taper_top=0.80),
        # Shattered upper mask fragment
        add_block("hd_mask_top", (0, -0.39, 2.52), (0.30, 0.08, 0.16), mat_tattered_robe, rot=(0.18, 0, 0.06), bevel=0.02),
        # HORRIFYING BLIGHT MUTATED ELONGATED SPLIT JAW (hanging open, decayed crimson flesh + jagged fangs)
        add_block("hd_jaw_l", (-0.11, -0.38, 2.24), (0.09, 0.18, 0.34), mat_rot_flesh, rot=(0.12, 0, 0.18), bevel=0.02),
        add_block("hd_jaw_r", (0.11, -0.38, 2.24), (0.09, 0.18, 0.34), mat_rot_flesh, rot=(0.12, 0, -0.18), bevel=0.02),
        add_block("hd_chin", (0.0, -0.39, 2.08), (0.16, 0.18, 0.14), mat_rot_flesh, rot=(0.25, 0, 0), bevel=0.03),
        # Crooked tarnished headband
        add_block("hd_band", (0, -0.20, 2.68), (0.38, 0.40, 0.08), mat_tarnish_gold, rot=(0.12, 0, -0.12), bevel=0.02),
    ]
    # Broken/wilted Tawasap feathers (crooked, half snapped)
    for ang_deg, h_scale, tilt in ((-60, 0.65, 0.35), (-32, 0.90, 0.15), (-8, 0.50, -0.25), (18, 0.85, -0.20), (48, 0.60, -0.40)):
        a = math.radians(ang_deg)
        fx = math.sin(a) * 0.26
        fz = math.cos(a) * 0.22
        hd_parts.append(add_block(f"hd_wf_{ang_deg}", (fx, -0.12, 2.74 + fz * 0.75), (0.06, 0.03, 0.40 * h_scale), mat_tattered_robe, rot=(-0.15, a + tilt, 0), bevel=0.01))
    # Jagged jaw fangs
    for sx in (-1.0, 1.0):
        for fi in range(3):
            hd_parts.append(add_cone(f"hd_t_{sx}_{fi}", (sx * 0.09, -0.44, 2.34 - fi * 0.07), (0.035, 0.035, 0.09), mat_wither_skin, rot=(0, sx * -0.9, 0)))
    join_parts(hd_parts, "Head")

    # 5. Eyes_Emissive (piercing Blight amber-gold burning eyes)
    ey_parts = [
        add_blister("ey_l", (-0.085, -0.41, 2.52), (0.075, 0.075, 0.075), mat_blight_glow),
        add_blister("ey_r", (0.085, -0.41, 2.52), (0.075, 0.075, 0.075), mat_blight_glow),
    ]
    join_parts(ey_parts, "Eyes_Emissive")

    # 6. BlightVenom_Emissive (Overflowing glowing Blight serum in the gaping jaw + dripping strands + chest/shoulder pustules!)
    bv_parts = [
        # Glowing molten serum filling the gaping mutated mouth
        add_block("bv_mouth", (0.0, -0.40, 2.26), (0.14, 0.12, 0.34), mat_blight_glow, rot=(0.15, 0, 0), bevel=0.04),
        # Dripping glowing serum strands hanging from mutated jaw (signature Blight look!)
        add_cyl("bv_drip1", (-0.04, -0.44, 1.98), (0.022, 0.022, 0.28), mat_blight_glow),
        add_cyl("bv_drip2", (0.03, -0.45, 1.94), (0.026, 0.026, 0.34), mat_blight_glow),
        add_cyl("bv_drip3", (0.08, -0.43, 2.02), (0.018, 0.018, 0.22), mat_jungle_glow),
        # Bursting chest & shoulder venom pustules/veins
        add_blister("bv_p1", (0.06, -0.25, 1.88), (0.18, 0.10, 0.18), mat_blight_glow),
        add_blister("bv_p2", (-0.10, -0.24, 1.74), (0.14, 0.09, 0.14), mat_jungle_glow),
        add_blister("bv_p3", (0.34, -0.10, 2.16), (0.18, 0.16, 0.16), mat_blight_glow),
        add_block("bv_cr1", (0.02, -0.26, 1.66), (0.22, 0.05, 0.04), mat_blight_glow, rot=(0.2, 0, 0.35), bevel=0.01),
        add_block("bv_cr2", (0.36, -0.14, 1.96), (0.05, 0.06, 0.26), mat_blight_glow, rot=(0.1, 0, -0.12), bevel=0.01),
    ]
    join_parts(bv_parts, "BlightVenom_Emissive")

    # 7. Arms (twisted hunched withered arms with ragged bandages & bulging pustules)
    for side, sx in (("Left", -1.0), ("Right", 1.0)):
        ua_parts = [
            add_block(f"{side}ua", (sx * 0.40, -0.06, 1.90), (0.16, 0.16, 0.56), mat_burlap_veil, rot=(0.18, sx * 0.16, 0), bevel=0.04),
        ]
        join_parts(ua_parts, f"{side}UpperArm")

        la_parts = [
            add_block(f"{side}la", (sx * 0.46, -0.20, 1.42), (0.14, 0.15, 0.56), mat_wither_skin, rot=(0.32, 0, 0), bevel=0.03),
            add_block(f"{side}la_wrap", (sx * 0.46, -0.22, 1.34), (0.16, 0.17, 0.16), mat_tattered_robe, rot=(0.32, 0, 0), bevel=0.02),
            add_block(f"{side}la_h", (sx * 0.47, -0.28, 1.14), (0.12, 0.14, 0.15), mat_rot_flesh, bevel=0.03),
        ]
        join_parts(la_parts, f"{side}LowerArm")

    # 8. Corrupted Venom-Dripping Spear (Right hand) + Withered Cerbatana (Left hand)
    sp_hand = Vector((0.47, -0.28, 1.14))
    sp_dir = Vector((0.0, -0.94, -0.34)).normalized()
    sp_rot = sp_dir.to_track_quat("Z", "X").to_euler()
    sp_parts = [
        add_cyl("sp_shaft", sp_hand + sp_dir * 0.25, (0.052, 0.052, 2.38), mat_dead_wood, rot=sp_rot),
        add_cyl("sp_band", sp_hand + sp_dir * 1.18, (0.075, 0.075, 0.14), mat_tarnish_gold, rot=sp_rot),
        add_cone("sp_head", sp_hand + sp_dir * 1.54, (0.22, 0.09, 0.66), mat_rot_flesh, rot=sp_rot, segs=4),
    ]
    join_parts(sp_parts, "Spear")

    sp_em = [
        add_cone("sp_glow", sp_hand + sp_dir * 1.58, (0.15, 0.11, 0.60), mat_jungle_glow, rot=sp_rot, segs=4),
        add_blister("sp_pust", sp_hand + sp_dir * 1.28, (0.14, 0.14, 0.14), mat_blight_glow),
    ]
    join_parts(sp_em, "Spear_Emissive")

    cb_hand = Vector((-0.47, -0.28, 1.14))
    cb_dir = Vector((0.12, -0.96, -0.25)).normalized()
    cb_rot = cb_dir.to_track_quat("Z", "X").to_euler()
    cb_parts = [
        add_cyl("cb_tube", cb_hand + cb_dir * 0.15, (0.054, 0.054, 1.72), mat_dead_wood, rot=cb_rot),
        add_cyl("cb_g1", cb_hand + cb_dir * 0.90, (0.072, 0.072, 0.10), mat_tarnish_gold, rot=cb_rot),
    ]
    join_parts(cb_parts, "Cerbatana")

    # 9. Legs (withered hunched legs with ragged wraps)
    for side, sx in (("Left", -1.0), ("Right", 1.0)):
        ul_parts = [
            add_block(f"{side}ul", (sx * 0.16, 0.02, 0.90), (0.18, 0.20, 0.62), mat_wither_skin, rot=(-0.10, 0, 0), bevel=0.05),
        ]
        join_parts(ul_parts, f"{side}UpperLeg")

        ll_parts = [
            add_block(f"{side}ll", (sx * 0.16, 0.04, 0.34), (0.16, 0.18, 0.62), mat_tattered_robe, rot=(0.08, 0, 0), bevel=0.04),
            add_block(f"{side}ll_ft", (sx * 0.16, -0.06, 0.06), (0.15, 0.28, 0.12), mat_wither_skin, bevel=0.03),
        ]
        join_parts(ll_parts, f"{side}LowerLeg")

    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.export_scene.fbx(
        filepath=FBX_OUT,
        use_selection=True,
        apply_scale_options="FBX_SCALE_ALL",
        path_mode="COPY",
        embed_textures=True,
        axis_forward="-Z",
        axis_up="Y",
    )
    tris = sum(sum(len(p.vertices) - 2 for p in o.data.polygons) for o in bpy.data.objects if o.type == "MESH")
    print(f"Exported Iwia_Amazonico_P2: {FBX_OUT} (tris={tris})")

    # Render QA Preview
    scn = bpy.context.scene
    scn.render.engine = "BLENDER_EEVEE"
    scn.render.resolution_x = 768
    scn.render.resolution_y = 768
    scn.render.image_settings.file_format = "PNG"
    if hasattr(scn.eevee, "taa_render_samples"):
        scn.eevee.taa_render_samples = 16

    ld = bpy.data.lights.new("Key", type="POINT")
    ld.energy = 320
    ld.color = (1.0, 0.90, 0.78)
    lo = bpy.data.objects.new("Key", ld)
    lo.location = (-2.4, -3.8, 3.2)
    scn.collection.objects.link(lo)

    ld2 = bpy.data.lights.new("Rim", type="POINT")
    ld2.energy = 380
    ld2.color = (0.30, 0.95, 0.72)
    lo2 = bpy.data.objects.new("Rim", ld2)
    lo2.location = (2.6, 2.4, 3.0)
    scn.collection.objects.link(lo2)

    cd = bpy.data.cameras.new("QACam")
    cd.lens = 45
    cam = bpy.data.objects.new("QACam", cd)
    cam.location = Vector((1.7, -4.7, 1.85))
    cam.rotation_euler = (Vector((0, -0.1, 1.65)) - cam.location).normalized().to_track_quat("-Z", "Y").to_euler()
    scn.collection.objects.link(cam)
    scn.camera = cam
    scn.render.filepath = QA_OUT
    bpy.ops.render.render(write_still=True)
    print("Saved QA preview:", QA_OUT)


if __name__ == "__main__":
    build_iwia_phase2_blight()
