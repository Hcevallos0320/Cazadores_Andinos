"""
tools/blender/build_golem_pacha.py
Models an ornate, stylized low-poly dark-fantasy Andean Earth/Stone Golem ("Golem Pacha")
inspired by ancient Inca/Chavín monoliths, with terraced stone shoulders, moss ledges,
obsidian back spikes, carved stone mask, glowing Chakana magma veins, and spiked boulder fists.

Exports: assets/exports/GolemPacha.fbx
Preview: assets/previews/qa_golem_pacha.png
"""

import math
import os
import bpy
import bmesh
from mathutils import Vector

REPO = "/home/diego/Cazadores_Andinos"
FBX_OUT = os.path.join(REPO, "assets", "exports", "GolemPacha.fbx")
QA_OUT = os.path.join(REPO, "assets", "previews", "qa_golem_pacha.png")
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


def make_mat(name, rgb, rough=0.78, metal=0.1, emit_rgb=None, emit_str=0.0):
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


def add_rock_block(name, loc, scale, mat, rot=(0.0, 0.0, 0.0), bevel=0.06, taper_top=1.0):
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
    bmesh.ops.create_cone(bm, cap_ends=True, cap_tris=False, segments=5, radius1=0.5, radius2=0.04, depth=1.0)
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


def build_golem():
    clear_scene()

    mat_stone = make_mat("PachaAndesite", (0.36, 0.29, 0.24), rough=0.82, metal=0.08)
    mat_dark = make_mat("PachaObsidian", (0.10, 0.09, 0.13), rough=0.48, metal=0.28)
    mat_moss = make_mat("PachaMoss", (0.14, 0.44, 0.14), rough=0.88, metal=0.02)
    mat_red = make_mat("PachaIncaRed", (0.72, 0.07, 0.08), rough=0.72, metal=0.05)
    mat_gold = make_mat("PachaIncaGold", (0.95, 0.70, 0.15), rough=0.25, metal=0.92)
    mat_rune = make_mat("PachaRunesEmit", (1.0, 0.52, 0.06), rough=0.15, metal=0.0, emit_rgb=(1.0, 0.46, 0.04), emit_str=9.5)

    # 1. LowerTorso (terraced basalt pelvis + ceremonial Inca gold/red loin plates + side hip boulders)
    lt_parts = [
        add_rock_block("lt1", (0, 0, 1.06), (0.94, 0.62, 0.48), mat_dark, bevel=0.07, taper_top=1.14),
        add_rock_block("lt_belt", (0, -0.02, 1.24), (1.02, 0.68, 0.14), mat_gold, bevel=0.03),
        add_rock_block("lt_buckle", (0, -0.37, 1.24), (0.28, 0.10, 0.24), mat_red, bevel=0.02),
        # Stepped front & back ceremonial stone/gold loincloth slabs
        add_rock_block("lt_front1", (0, -0.31, 0.88), (0.46, 0.12, 0.56), mat_red, rot=(-0.10, 0, 0), bevel=0.03, taper_top=0.86),
        add_rock_block("lt_front2", (0, -0.35, 0.64), (0.48, 0.13, 0.10), mat_gold, rot=(-0.10, 0, 0), bevel=0.02),
        add_rock_block("lt_front_dia", (0, -0.36, 0.92), (0.22, 0.08, 0.22), mat_gold, rot=(-0.10, 0, math.radians(45)), bevel=0.02),
        add_rock_block("lt_back", (0, 0.30, 0.90), (0.56, 0.14, 0.52), mat_stone, rot=(0.12, 0, 0), bevel=0.04),
    ]
    for sx in (-1.0, 1.0):
        lt_parts.append(add_rock_block(f"lt_hip_{sx}", (sx * 0.54, 0.0, 1.02), (0.22, 0.46, 0.42), mat_stone, rot=(0, sx * -0.18, 0), bevel=0.05))
        lt_parts.append(add_rock_block(f"lt_hipg_{sx}", (sx * 0.57, 0.0, 0.85), (0.24, 0.48, 0.08), mat_gold, rot=(0, sx * -0.18, 0), bevel=0.02))
    join_parts(lt_parts, "LowerTorso")

    # 2. UpperTorso (colossal terraced Inca temple torso + mossy shoulder ledges + obsidian monolith back crystals)
    ut_parts = [
        add_rock_block("ut_core", (0, 0.02, 1.76), (1.44, 0.92, 1.02), mat_stone, bevel=0.08, taper_top=1.22),
        # Stepped Inca masonry chest armor plates
        add_rock_block("ut_chest_top", (0, -0.42, 2.08), (1.18, 0.20, 0.26), mat_dark, rot=(0.12, 0, 0), bevel=0.04),
        add_rock_block("ut_chest_gold", (0, -0.47, 2.12), (1.06, 0.14, 0.10), mat_gold, rot=(0.12, 0, 0), bevel=0.02),
        add_rock_block("ut_frame_l", (-0.42, -0.45, 1.72), (0.22, 0.18, 0.56), mat_dark, bevel=0.04),
        add_rock_block("ut_frame_r", (0.42, -0.45, 1.72), (0.22, 0.18, 0.56), mat_dark, bevel=0.04),
        # Hunched obsidian temple monolith spine on back
        add_rock_block("ut_back", (0, 0.44, 1.94), (0.86, 0.46, 0.82), mat_dark, rot=(0.22, 0, 0), bevel=0.06, taper_top=0.85),
        add_spike("ut_sp_c", (0, 0.52, 2.52), (0.36, 0.36, 0.78), mat_dark, rot=(0.28, 0, 0)),
        add_spike("ut_sp_l", (-0.42, 0.44, 2.38), (0.28, 0.28, 0.62), mat_dark, rot=(0.24, -0.35, 0)),
        add_spike("ut_sp_r", (0.42, 0.44, 2.38), (0.28, 0.28, 0.62), mat_dark, rot=(0.24, 0.35, 0)),
    ]
    # Terraced mossy shoulder boulders + gold corner caps
    for sx in (-1.0, 1.0):
        ut_parts.extend([
            add_rock_block(f"ut_sh1_{sx}", (sx * 0.72, 0.04, 2.18), (0.64, 0.76, 0.38), mat_stone, rot=(0, sx * 0.22, 0), bevel=0.06),
            add_rock_block(f"ut_sh_moss_{sx}", (sx * 0.74, 0.05, 2.38), (0.58, 0.68, 0.16), mat_moss, rot=(0, sx * 0.22, 0), bevel=0.05),
            add_rock_block(f"ut_sh_gold_{sx}", (sx * 0.86, -0.02, 2.12), (0.34, 0.64, 0.12), mat_gold, rot=(0, sx * 0.32, 0), bevel=0.02),
            add_spike(f"ut_sh_spk_{sx}", (sx * 0.94, 0.08, 2.48), (0.24, 0.24, 0.46), mat_dark, rot=(-0.1, sx * 0.48, 0)),
        ])
    join_parts(ut_parts, "UpperTorso")

    # 3. Runes_Emissive (Deep carved Chakana chest core + radiating magma fissures + shoulder/back runes)
    rn_parts = [
        # Central stepped Chakana cross
        add_rock_block("rn_c1", (0, -0.49, 1.76), (0.48, 0.09, 0.15), mat_rune, bevel=0.01),
        add_rock_block("rn_c2", (0, -0.49, 1.76), (0.15, 0.09, 0.48), mat_rune, bevel=0.01),
        add_rock_block("rn_c3", (0, -0.49, 1.76), (0.30, 0.09, 0.30), mat_rune, bevel=0.01),
        # Shoulder & back magma veins
        add_rock_block("rn_sl", (-0.54, -0.44, 1.94), (0.26, 0.07, 0.07), mat_rune, rot=(0, 0.28, 0), bevel=0.01),
        add_rock_block("rn_sr", (0.54, -0.44, 1.94), (0.26, 0.07, 0.07), mat_rune, rot=(0, -0.28, 0), bevel=0.01),
        add_rock_block("rn_bl", (-0.36, -0.42, 1.48), (0.20, 0.07, 0.06), mat_rune, rot=(0, -0.22, 0), bevel=0.01),
        add_rock_block("rn_br", (0.36, -0.42, 1.48), (0.20, 0.07, 0.06), mat_rune, rot=(0, 0.22, 0), bevel=0.01),
        add_rock_block("rn_bk", (0, 0.67, 1.98), (0.18, 0.08, 0.42), mat_rune, rot=(0.22, 0, 0), bevel=0.01),
    ]
    join_parts(rn_parts, "Runes_Emissive")

    # 4. Head (Carved Chavín/Tiwanaku Monolith Mask + stepped gold sun-crown + stone jaw & fangs)
    hd_parts = [
        add_rock_block("hd_main", (0, -0.10, 2.42), (0.64, 0.60, 0.64), mat_dark, bevel=0.06, taper_top=0.88),
        add_rock_block("hd_brow", (0, -0.38, 2.58), (0.68, 0.18, 0.16), mat_stone, rot=(0.14, 0, 0), bevel=0.03),
        add_rock_block("hd_nose", (0, -0.42, 2.40), (0.14, 0.16, 0.26), mat_stone, bevel=0.03),
        add_rock_block("hd_jaw", (0, -0.34, 2.16), (0.52, 0.26, 0.18), mat_stone, bevel=0.04),
        # Stepped Inca Temple Sun-Crown
        add_rock_block("hd_cr1", (0, -0.10, 2.76), (0.74, 0.46, 0.14), mat_gold, bevel=0.02),
        add_rock_block("hd_cr2", (0, -0.10, 2.90), (0.48, 0.34, 0.14), mat_gold, bevel=0.02),
        add_rock_block("hd_cr3", (0, -0.12, 3.04), (0.22, 0.24, 0.14), mat_red, bevel=0.02),
    ]
    # Carved fangs + ear monolith slabs
    for sx in (-1.0, 1.0):
        hd_parts.append(add_spike(f"hd_fang_{sx}", (sx * 0.14, -0.44, 2.18), (0.07, 0.07, 0.14), mat_gold, rot=(math.pi, 0, 0)))
        hd_parts.append(add_rock_block(f"hd_ear_{sx}", (sx * 0.36, -0.12, 2.42), (0.14, 0.28, 0.36), mat_gold, bevel=0.02))
    join_parts(hd_parts, "Head")

    ey_parts = [
        add_rock_block("ey1", (-0.17, -0.42, 2.46), (0.15, 0.07, 0.07), mat_rune, rot=(0, 0, -0.18), bevel=0.01),
        add_rock_block("ey2", (0.17, -0.42, 2.46), (0.15, 0.07, 0.07), mat_rune, rot=(0, 0, 0.18), bevel=0.01),
        add_rock_block("ey_m", (0.0, -0.44, 2.24), (0.28, 0.06, 0.05), mat_rune, bevel=0.01),
    ]
    join_parts(ey_parts, "Eyes_Emissive")

    # 5. Arms (Massive faceted boulder arms + Inca gold bands + spiked obsidian slam-gauntlets)
    for side, sx in (("Left", -1.0), ("Right", 1.0)):
        ua_parts = [
            add_rock_block(f"{side}ua1", (sx * 1.04, 0.0, 1.78), (0.54, 0.54, 0.70), mat_stone, rot=(0, sx * 0.14, 0), bevel=0.07),
            add_rock_block(f"{side}ua_g", (sx * 1.06, 0.0, 1.62), (0.58, 0.58, 0.14), mat_gold, rot=(0, sx * 0.14, 0), bevel=0.03),
            add_rock_block(f"{side}ua_m", (sx * 1.12, 0.04, 1.98), (0.42, 0.44, 0.18), mat_moss, rot=(0, sx * 0.24, 0), bevel=0.04),
        ]
        join_parts(ua_parts, f"{side}UpperArm")

        la_parts = [
            add_rock_block(f"{side}la1", (sx * 1.14, -0.08, 1.04), (0.66, 0.66, 0.80), mat_dark, bevel=0.08, taper_top=0.84),
            add_rock_block(f"{side}la_gold", (sx * 1.14, -0.08, 0.86), (0.72, 0.72, 0.16), mat_gold, bevel=0.03),
            add_rock_block(f"{side}la_red", (sx * 1.14, -0.08, 1.24), (0.64, 0.64, 0.12), mat_red, bevel=0.02),
            # Jagged knuckle spikes for seismic ground slams
            add_spike(f"{side}kn1", (sx * 1.24, -0.24, 0.66), (0.18, 0.18, 0.30), mat_stone, rot=(math.pi + 0.25, 0, sx * -0.25)),
            add_spike(f"{side}kn2", (sx * 1.14, -0.34, 0.66), (0.18, 0.18, 0.32), mat_stone, rot=(math.pi + 0.30, 0, 0)),
            add_spike(f"{side}kn3", (sx * 1.02, -0.24, 0.66), (0.18, 0.18, 0.30), mat_stone, rot=(math.pi + 0.25, 0, sx * 0.25)),
            # Elbow obsidian spur
            add_spike(f"{side}elb", (sx * 1.38, 0.12, 1.34), (0.22, 0.22, 0.40), mat_dark, rot=(0.2, sx * 0.95, 0)),
        ]
        join_parts(la_parts, f"{side}LowerArm")

    # 6. Legs (Thick carved stone temple pillars + Inca gold knee-plates & armored basalt feet)
    for side, sx in (("Left", -1.0), ("Right", 1.0)):
        ul_parts = [
            add_rock_block(f"{side}ul1", (sx * 0.38, 0.0, 0.70), (0.46, 0.48, 0.50), mat_stone, bevel=0.06),
            add_rock_block(f"{side}ul_knee", (sx * 0.38, -0.26, 0.56), (0.34, 0.14, 0.26), mat_gold, bevel=0.03),
        ]
        join_parts(ul_parts, f"{side}UpperLeg")

        ll_parts = [
            add_rock_block(f"{side}ll1", (sx * 0.40, 0.0, 0.26), (0.52, 0.56, 0.50), mat_dark, bevel=0.07, taper_top=0.88),
            add_rock_block(f"{side}ll_g", (sx * 0.40, -0.02, 0.38), (0.56, 0.60, 0.10), mat_gold, bevel=0.02),
            add_rock_block(f"{side}ll_toe1", (sx * 0.32, -0.32, 0.12), (0.18, 0.26, 0.18), mat_stone, bevel=0.04),
            add_rock_block(f"{side}ll_toe2", (sx * 0.48, -0.32, 0.12), (0.18, 0.26, 0.18), mat_stone, bevel=0.04),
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
    ld.energy = 320
    ld.color = (1.0, 0.84, 0.60)
    lo = bpy.data.objects.new("Key", ld)
    lo.location = (-2.6, -3.6, 3.4)
    scn.collection.objects.link(lo)

    ld2 = bpy.data.lights.new("Rim", type="POINT")
    ld2.energy = 360
    ld2.color = (1.0, 0.35, 0.14)
    lo2 = bpy.data.objects.new("Rim", ld2)
    lo2.location = (2.6, 2.8, 3.2)
    scn.collection.objects.link(lo2)

    cd = bpy.data.cameras.new("QACam")
    cd.lens = 42
    cam = bpy.data.objects.new("QACam", cd)
    cam.location = Vector((1.8, -5.0, 1.9))
    cam.rotation_euler = (Vector((0, 0, 1.48)) - cam.location).normalized().to_track_quat("-Z", "Y").to_euler()
    scn.collection.objects.link(cam)
    scn.camera = cam
    scn.render.filepath = QA_OUT
    bpy.ops.render.render(write_still=True)
    print("Saved QA preview:", QA_OUT)


if __name__ == "__main__":
    build_golem()
