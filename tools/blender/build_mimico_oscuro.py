"""
tools/blender/build_mimico_oscuro.py
Models a stylized low-poly dark-fantasy Abyssal Shadow Hunter ("Mímico Oscuro")
for Supay Chamán's Phase II "Réquiem del Ocaso" melody.

Features:
- Sleek Bloodborne / Colonial-Andean hunter silhouette in dark obsidian & tattered shadow cloak
- Hollow cracked abyssal mask with glowing crimson eyes & stepped shadow hood/collar
- Glowing crimson Chakana fissures across chest & bracers (Runes_Emissive)
- Wields a Shadow Colonial Hunter Sword with crimson abyssal edge (ShadowSword + ShadowSword_Emissive)
- Motor6D-ready separated limbs (< 4,000 triangles)

Exports: assets/exports/MimicoOscuro.fbx
Preview: assets/previews/qa_mimico_oscuro.png
"""

import math
import os
import bpy
import bmesh
from mathutils import Vector

REPO = "/home/diego/Cazadores_Andinos"
FBX_OUT = os.path.join(REPO, "assets", "exports", "MimicoOscuro.fbx")
QA_OUT = os.path.join(REPO, "assets", "previews", "qa_mimico_oscuro.png")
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


def make_mat(name, rgb, rough=0.65, metal=0.18, emit_rgb=None, emit_str=0.0):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    nt.nodes.clear()
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
    bsdf.inputs["Base Color"].default_value = (*rgb, 1.0)
    bsdf.inputs["Roughness"].default_value = rough
    bsdf.inputs["Metallic"].default_value = metal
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


def add_spike(name, loc, scale, mat, rot=(0.0, 0.0, 0.0)):
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=True, cap_tris=False, segments=5, radius1=0.5, radius2=0.03, depth=1.0)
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


def build_mimic():
    clear_scene()

    # Estilo Noob Saibot: silueta negro abisal puro + acentos índigo-sombra + aura espectral violeta/cian oscuro
    mat_shadow = make_mat("MimicShadowBody", (0.015, 0.012, 0.024), rough=0.78, metal=0.12)
    mat_coat = make_mat("MimicTatteredCoat", (0.032, 0.024, 0.055), rough=0.84, metal=0.08)
    mat_steel = make_mat("MimicDarkSteel", (0.07, 0.065, 0.12), rough=0.30, metal=0.88)
    mat_crimson = make_mat("MimicAbyssTrim", (0.16, 0.05, 0.34), rough=0.45, metal=0.35)
    mat_glow = make_mat("MimicAbyssGlow", (0.52, 0.24, 1.0), rough=0.12, metal=0.0, emit_rgb=(0.45, 0.18, 1.0), emit_str=11.0)

    # 1. LowerTorso (hunter belt + tattered shadow trenchcoat tails)
    lt_parts = [
        add_block("lt_core", (0, 0, 0.94), (0.46, 0.30, 0.28), mat_shadow, bevel=0.04),
        add_block("lt_belt", (0, -0.01, 1.02), (0.50, 0.34, 0.10), mat_steel, bevel=0.02),
        add_block("lt_buckle", (0, -0.19, 1.02), (0.14, 0.06, 0.12), mat_crimson, bevel=0.01),
        # Flowing tattered hunter coat tails (Bloodborne-style split tails)
        add_block("lt_tail_b1", (0, 0.18, 0.62), (0.46, 0.07, 0.72), mat_coat, rot=(0.16, 0, 0), bevel=0.02, taper_top=0.82),
        add_block("lt_tail_bl", (-0.22, 0.14, 0.66), (0.20, 0.06, 0.66), mat_shadow, rot=(0.12, -0.14, 0.10), bevel=0.02),
        add_block("lt_tail_br", (0.22, 0.14, 0.66), (0.20, 0.06, 0.66), mat_shadow, rot=(0.12, 0.14, -0.10), bevel=0.02),
        add_block("lt_flap_f", (0, -0.17, 0.72), (0.24, 0.05, 0.44), mat_crimson, rot=(-0.10, 0, 0), bevel=0.01, taper_top=0.80),
    ]
    join_parts(lt_parts, "LowerTorso")

    # 2. UpperTorso (sleek dark-hunter cuirass + high tattered collar + jagged obsidian pauldrons + back wisps)
    ut_parts = [
        add_block("ut_chest", (0, 0.0, 1.38), (0.56, 0.34, 0.64), mat_shadow, bevel=0.05, taper_top=1.18),
        add_block("ut_coat_l", (-0.18, -0.16, 1.36), (0.22, 0.08, 0.56), mat_coat, rot=(0, 0, 0.08), bevel=0.02),
        add_block("ut_coat_r", (0.18, -0.16, 1.36), (0.22, 0.08, 0.56), mat_coat, rot=(0, 0, -0.08), bevel=0.02),
        # High dramatic hunter collar framing the shadow mask
        add_block("ut_collar_b", (0, 0.16, 1.76), (0.52, 0.08, 0.32), mat_coat, rot=(-0.22, 0, 0), bevel=0.02, taper_top=1.22),
        add_block("ut_collar_l", (-0.25, 0.02, 1.75), (0.08, 0.34, 0.28), mat_crimson, rot=(0, -0.22, 0), bevel=0.02),
        add_block("ut_collar_r", (0.25, 0.02, 1.75), (0.08, 0.34, 0.28), mat_crimson, rot=(0, 0.22, 0), bevel=0.02),
        # Shadow wisps / dorsal abyssal spikes
        add_spike("ut_wisp1", (0, 0.24, 1.62), (0.14, 0.14, 0.42), mat_shadow, rot=(0.55, 0, 0)),
        add_spike("ut_wisp2", (-0.18, 0.22, 1.54), (0.12, 0.12, 0.36), mat_coat, rot=(0.48, -0.25, 0)),
        add_spike("ut_wisp3", (0.18, 0.22, 1.54), (0.12, 0.12, 0.36), mat_coat, rot=(0.48, 0.25, 0)),
    ]
    for sx in (-1.0, 1.0):
        ut_parts.extend([
            add_block(f"ut_sh1_{sx}", (sx * 0.38, 0.0, 1.64), (0.28, 0.36, 0.14), mat_steel, rot=(0, sx * 0.28, 0), bevel=0.03),
            add_block(f"ut_sh2_{sx}", (sx * 0.42, 0.0, 1.55), (0.22, 0.32, 0.10), mat_crimson, rot=(0, sx * 0.42, 0), bevel=0.02),
            add_spike(f"ut_sh_spk_{sx}", (sx * 0.48, 0.02, 1.74), (0.10, 0.10, 0.28), mat_steel, rot=(-0.1, sx * 0.52, 0)),
        ])
    join_parts(ut_parts, "UpperTorso")

    # 3. Runes_Emissive (Glowing crimson Chakana heart-crack & abyssal rib fissures)
    rn_parts = [
        add_block("rn_c1", (0, -0.21, 1.44), (0.20, 0.04, 0.055), mat_glow, bevel=0.005),
        add_block("rn_c2", (0, -0.21, 1.44), (0.055, 0.04, 0.20), mat_glow, bevel=0.005),
        add_block("rn_r1", (-0.16, -0.20, 1.24), (0.10, 0.04, 0.03), mat_glow, rot=(0, 0, 0.28), bevel=0.005),
        add_block("rn_r2", (0.16, -0.20, 1.24), (0.10, 0.04, 0.03), mat_glow, rot=(0, 0, -0.28), bevel=0.005),
    ]
    join_parts(rn_parts, "Runes_Emissive")

    # 4. Head (Hollow cracked abyssal hunter mask + shadow tricorn/hood silhouette)
    hd_parts = [
        add_block("hd_skull", (0, -0.02, 1.88), (0.32, 0.34, 0.36), mat_shadow, bevel=0.06, taper_top=0.92),
        add_block("hd_mask", (0, -0.18, 1.86), (0.28, 0.08, 0.30), mat_steel, bevel=0.03, taper_top=0.88),
        # Pointed Bloodborne-Andean shadow hood / hunter tricorne crest
        add_block("hd_hood_top", (0, 0.04, 2.08), (0.40, 0.46, 0.14), mat_coat, rot=(-0.18, 0, 0), bevel=0.04, taper_top=0.72),
        add_spike("hd_hood_tip", (0, 0.26, 2.12), (0.24, 0.24, 0.38), mat_coat, rot=(-1.15, 0, 0)),
        add_block("hd_brim_f", (0, -0.20, 2.02), (0.36, 0.18, 0.05), mat_crimson, rot=(0.24, 0, 0), bevel=0.01),
    ]
    join_parts(hd_parts, "Head")

    ey_parts = [
        add_block("ey_l", (-0.075, -0.23, 1.89), (0.075, 0.04, 0.032), mat_glow, rot=(0, 0, -0.22), bevel=0.005),
        add_block("ey_r", (0.075, -0.23, 1.89), (0.075, 0.04, 0.032), mat_glow, rot=(0, 0, 0.22), bevel=0.005),
    ]
    join_parts(ey_parts, "Eyes_Emissive")

    # 5. Arms (Sleek armored shadow sleeves + clawed hunter gauntlets)
    for side, sx in (("Left", -1.0), ("Right", 1.0)):
        ua_parts = [
            add_block(f"{side}ua1", (sx * 0.42, 0.0, 1.42), (0.18, 0.18, 0.38), mat_shadow, rot=(0, sx * 0.12, 0), bevel=0.04),
            add_block(f"{side}ua_tr", (sx * 0.43, 0.0, 1.32), (0.20, 0.20, 0.06), mat_crimson, rot=(0, sx * 0.12, 0), bevel=0.01),
        ]
        join_parts(ua_parts, f"{side}UpperArm")

        la_parts = [
            add_block(f"{side}la1", (sx * 0.46, -0.08, 1.08), (0.16, 0.17, 0.38), mat_steel, rot=(0.22, 0, 0), bevel=0.03),
            add_block(f"{side}la_hand", (sx * 0.46, -0.14, 0.88), (0.13, 0.14, 0.14), mat_shadow, bevel=0.03),
            add_spike(f"{side}la_spur", (sx * 0.55, 0.0, 1.18), (0.08, 0.08, 0.20), mat_steel, rot=(0.3, sx * 0.85, 0)),
        ]
        join_parts(la_parts, f"{side}LowerArm")

    # 6. Shadow Colonial Hunter Sword (held in right hand extending forward -Y)
    sw_parts = [
        add_block("sw_grip", (0.46, -0.18, 0.86), (0.055, 0.24, 0.055), mat_crimson, rot=(0.25, 0, 0), bevel=0.01),
        add_block("sw_guard", (0.46, -0.30, 0.82), (0.26, 0.06, 0.14), mat_steel, rot=(0.25, 0, 0), bevel=0.01),
        add_block("sw_blade", (0.46, -0.82, 0.68), (0.04, 1.08, 0.11), mat_shadow, rot=(0.25, 0, 0), bevel=0.01),
    ]
    join_parts(sw_parts, "ShadowSword")

    sw_em = [
        add_block("sw_edge", (0.46, -0.82, 0.63), (0.048, 1.04, 0.032), mat_glow, rot=(0.25, 0, 0), bevel=0.005),
    ]
    join_parts(sw_em, "ShadowSword_Emissive")

    # 7. Legs (Dark leather hunter boots + steel greaves)
    for side, sx in (("Left", -1.0), ("Right", 1.0)):
        ul_parts = [
            add_block(f"{side}ul1", (sx * 0.16, 0.0, 0.64), (0.20, 0.22, 0.44), mat_shadow, bevel=0.04),
            add_block(f"{side}ul_kn", (sx * 0.16, -0.12, 0.48), (0.16, 0.08, 0.14), mat_steel, bevel=0.02),
        ]
        join_parts(ul_parts, f"{side}UpperLeg")

        ll_parts = [
            add_block(f"{side}ll1", (sx * 0.16, 0.0, 0.24), (0.18, 0.22, 0.44), mat_steel, bevel=0.04),
            add_block(f"{side}ll_ft", (sx * 0.16, -0.08, 0.07), (0.18, 0.30, 0.13), mat_shadow, bevel=0.03),
        ]
        join_parts(ll_parts, f"{side}LowerLeg")

    # Export FBX
    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.export_scene.fbx(
        filepath=FBX_OUT,
        use_selection=True,
        apply_scale_options="FBX_SCALE_ALL",
        axis_forward="-Z",
        axis_up="Y",
    )
    total_tris = sum(sum(len(p.vertices) - 2 for p in o.data.polygons) for o in bpy.data.objects if o.type == "MESH")
    print(f"Exported: {FBX_OUT} (tris={total_tris})")

    # Quick QA render
    scn = bpy.context.scene
    scn.render.engine = "BLENDER_EEVEE"
    scn.render.resolution_x = 768
    scn.render.resolution_y = 768
    scn.render.image_settings.file_format = "PNG"
    if hasattr(scn.eevee, "taa_render_samples"):
        scn.eevee.taa_render_samples = 16

    ld = bpy.data.lights.new("Key", type="POINT")
    ld.energy = 260
    ld.color = (0.65, 0.72, 1.0)
    lo = bpy.data.objects.new("Key", ld)
    lo.location = (-2.2, -3.4, 2.8)
    scn.collection.objects.link(lo)

    ld2 = bpy.data.lights.new("Rim", type="POINT")
    ld2.energy = 460
    ld2.color = (0.48, 0.18, 1.0)
    lo2 = bpy.data.objects.new("Rim", ld2)
    lo2.location = (2.2, 2.6, 2.8)
    scn.collection.objects.link(lo2)

    cd = bpy.data.cameras.new("QACam")
    cd.lens = 45
    cam = bpy.data.objects.new("QACam", cd)
    cam.location = Vector((1.5, -4.1, 1.45))
    cam.rotation_euler = (Vector((0, 0, 1.12)) - cam.location).normalized().to_track_quat("-Z", "Y").to_euler()
    scn.collection.objects.link(cam)
    scn.camera = cam
    scn.render.filepath = QA_OUT
    bpy.ops.render.render(write_still=True)
    print("Saved QA preview:", QA_OUT)


if __name__ == "__main__":
    build_mimic()
