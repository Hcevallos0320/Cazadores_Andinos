"""
Sacred Weapons & Shields Pack — Cazadores Andinos: La Basílica (Blender 5.3.0)
Builds and exports 4 stylized low-poly dark-fantasy 3D assets + QA preview renders:
  1. assets/exports/EspadaSolAndino.fbx     (Andean Sun Sacred Sword + BladeRunes_Emissive)
  2. assets/exports/EspadaIwia.fbx          (Colossal Abyssal Greatsword of Iwia + LavaCore_Emissive)
  3. assets/exports/EscudoBronceAndino.fbx  (Andean Bronze Sun Buckler)
  4. assets/exports/EgidaBasilica.fbx       (Gothic Basilica Aegis + AegisRunes_Emissive)

All weapons aligned vertically (+Z blade tip, grip at origin) matching HunterSword orientation.
All shields centered at origin facing -Y with forearm handle on +Y.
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


def make_packed_texture(name, base_rgb, variation=0.04, size=64, seed=1):
    rng = random.Random(seed)
    img = bpy.data.images.new(name=name, width=size, height=size, alpha=True)
    pixels = [0.0] * (size * size * 4)
    br, bg, bb = base_rgb
    for y in range(size):
        for x in range(size):
            d = rng.uniform(-variation, variation)
            idx = (y * size + x) * 4
            pixels[idx] = max(0.0, min(1.0, br + d))
            pixels[idx + 1] = max(0.0, min(1.0, bg + d))
            pixels[idx + 2] = max(0.0, min(1.0, bb + d))
            pixels[idx + 3] = 1.0
    img.pixels.foreach_set(pixels)
    img.pack()
    return img


def make_mat(name, rgb, roughness=0.35, metallic=0.85, emit=None, emit_str=0.0, seed=1):
    mat = bpy.data.materials.new(name=name)
    mat.use_nodes = True
    nt = mat.node_tree
    nt.nodes.clear()
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
    bsdf.inputs["Roughness"].default_value = roughness
    bsdf.inputs["Metallic"].default_value = metallic
    tex = nt.nodes.new("ShaderNodeTexImage")
    tex.image = make_packed_texture(f"Tex_{name}", rgb, seed=seed)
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


def add_loft(bm, rings, mat_idx=0):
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
    try:
        f = bm.faces.new(list(reversed(vr[0])))
        f.material_index = mat_idx
    except ValueError:
        pass
    try:
        f = bm.faces.new(vr[-1])
        f.material_index = mat_idx
    except ValueError:
        pass


def finish_mesh(name, bm, mats):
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
    return obj


def export_and_render(objs, fbx_name, preview_name, cam_loc, cam_target):
    bpy.context.view_layer.update()
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)

    fbx_path = os.path.join(EXPORT_DIR, fbx_name)
    bpy.ops.export_scene.fbx(
        filepath=fbx_path,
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
    world = bpy.data.worlds.new("QAWorld")
    scene.world = world
    world.use_nodes = True
    bg = world.node_tree.nodes.get("Background")
    if bg:
        bg.inputs["Color"].default_value = (0.09, 0.08, 0.11, 1.0)
        bg.inputs["Strength"].default_value = 0.8

    for name, loc, energy, col in [
        ("Key", (-2.2, -3.2, 2.8), 320, (1.0, 0.94, 0.86)),
        ("Rim", (2.2, 2.4, 2.0), 260, (1.0, 0.45, 0.25)),
    ]:
        ld = bpy.data.lights.new(name, type="POINT")
        ld.energy = energy
        ld.color = col
        lo = bpy.data.objects.new(name, ld)
        lo.location = loc
        scene.collection.objects.link(lo)

    cd = bpy.data.cameras.new("QACam")
    cd.lens = 45
    co = bpy.data.objects.new("QACam", cd)
    scene.collection.objects.link(co)
    scene.camera = co
    co.location = Vector(cam_loc)
    co.rotation_euler = (Vector(cam_target) - Vector(cam_loc)).normalized().to_track_quat("-Z", "Y").to_euler()
    out_png = os.path.join(PREVIEW_DIR, preview_name)
    scene.render.filepath = out_png
    bpy.ops.render.render(write_still=True)
    return fbx_path, out_png


def build_espada_sol_andino():
    clear_scene()
    steel = make_mat("SolSteel", (0.82, 0.80, 0.76), roughness=0.22, metallic=0.92, seed=1)
    gold = make_mat("SolGold", (0.88, 0.66, 0.18), roughness=0.25, metallic=0.90, seed=2)
    red_grip = make_mat("SolGrip", (0.48, 0.06, 0.08), roughness=0.75, metallic=0.05, seed=3)
    glow = make_mat("SolGlow", (1.0, 0.78, 0.20), roughness=0.15, metallic=0.0, emit=(1.0, 0.75, 0.18), emit_str=6.0, seed=4)

    bm = bmesh.new()
    # Grip + Pommel around Z = -0.35 .. +0.05
    add_box(bm, (0, 0, -0.16), (0.055, 0.042, 0.34), mat_idx=2)
    add_box(bm, (0, 0, -0.36), (0.11, 0.09, 0.10), (0, math.radians(45), 0), mat_idx=1)

    # Condor-wing golden crossguard + solar center disk
    add_box(bm, (0, 0, 0.04), (0.48, 0.075, 0.075), mat_idx=1)
    for s in (-1, 1):
        add_box(bm, (s * 0.28, 0, 0.11), (0.16, 0.06, 0.055), (0, s * -0.45, 0), mat_idx=1)
        add_box(bm, (s * 0.36, 0, 0.17), (0.12, 0.045, 0.045), (0, s * -0.65, 0), mat_idx=1)

    # Consecrated double-edged diamond blade (Z = 0.08 .. 1.55)
    specs = [
        (0.08, 0.095, 0.028),
        (0.45, 0.088, 0.025),
        (1.05, 0.072, 0.020),
        (1.38, 0.045, 0.014),
        (1.58, 0.004, 0.004),
    ]
    rings = []
    for z, w, t in specs:
        rings.append([Vector((w, 0, z)), Vector((0, t, z)), Vector((-w, 0, z)), Vector((0, -t, z))])
    add_loft(bm, rings, mat_idx=0)
    sword = finish_mesh("EspadaSolAndino_Body", bm, [steel, gold, red_grip])

    # Separate emissive solar runes + core jewel (Regla 8)
    bm_e = bmesh.new()
    add_box(bm_e, (0, 0, 0.05), (0.10, 0.095, 0.10), (0, math.radians(45), 0), mat_idx=0)
    for rz in (0.28, 0.52, 0.76, 1.00):
        add_box(bm_e, (0, 0, rz), (0.028, 0.056, 0.14), mat_idx=0)
    runes = finish_mesh("BladeRunes_Emissive", bm_e, [glow])

    return export_and_render([sword, runes], "EspadaSolAndino.fbx", "qa_espada_sol_andino.png", (0.7, -2.5, 0.65), (0, 0, 0.62))


def build_espada_iwia():
    clear_scene()
    obsidian = make_mat("IwiaObsidian", (0.10, 0.08, 0.11), roughness=0.32, metallic=0.72, seed=11)
    bronze = make_mat("IwiaBronze", (0.42, 0.28, 0.16), roughness=0.45, metallic=0.80, seed=12)
    bone = make_mat("IwiaBone", (0.68, 0.62, 0.54), roughness=0.55, metallic=0.05, seed=13)
    lava = make_mat("IwiaLava", (1.0, 0.22, 0.04), roughness=0.15, metallic=0.0, emit=(1.0, 0.20, 0.03), emit_str=7.0, seed=14)

    bm = bmesh.new()
    # Heavy two-handed grip + horned pommel
    add_box(bm, (0, 0, -0.22), (0.07, 0.055, 0.46), mat_idx=1)
    add_box(bm, (0, 0, -0.48), (0.16, 0.12, 0.12), mat_idx=2)

    # Massive jagged abyssal crossguard with bone spikes
    add_box(bm, (0, 0, 0.05), (0.66, 0.11, 0.12), mat_idx=1)
    for s in (-1, 1):
        add_box(bm, (s * 0.36, 0, 0.15), (0.18, 0.08, 0.08), (0, s * -0.55, 0), mat_idx=2)
        add_box(bm, (s * 0.22, 0, -0.06), (0.09, 0.07, 0.12), (0, s * 0.4, 0), mat_idx=2)

    # Colossal serrated obsidian greatsword blade (Z = 0.10 .. 1.92)
    specs = [
        (0.10, 0.16, 0.042),
        (0.65, 0.18, 0.040),
        (1.25, 0.15, 0.034),
        (1.68, 0.10, 0.024),
        (1.94, 0.006, 0.006),
    ]
    rings = []
    for z, w, t in specs:
        rings.append([Vector((w, 0, z)), Vector((0, t, z)), Vector((-w, 0, z)), Vector((0, -t, z))])
    add_loft(bm, rings, mat_idx=0)
    # Abyssal edge teeth
    for tz in (0.42, 0.85, 1.28):
        for s in (-1, 1):
            add_box(bm, (s * 0.18, 0, tz), (0.09, 0.028, 0.09), (0, s * 0.5, 0), mat_idx=0)
    body = finish_mesh("EspadaIwia_Body", bm, [obsidian, bronze, bone])

    # Separate emissive volcanic core channel (Regla 8)
    bm_e = bmesh.new()
    add_box(bm_e, (0, 0, 0.06), (0.14, 0.13, 0.14), (0, math.radians(45), 0), mat_idx=0)
    add_box(bm_e, (0, 0, 0.86), (0.05, 0.088, 1.25), mat_idx=0)
    core = finish_mesh("LavaCore_Emissive", bm_e, [lava])

    return export_and_render([body, core], "EspadaIwia.fbx", "qa_espada_iwia.png", (0.85, -3.1, 0.82), (0, 0, 0.78))


def build_escudo_bronce_andino():
    clear_scene()
    bronze = make_mat("AndeanBronze", (0.58, 0.40, 0.18), roughness=0.38, metallic=0.84, seed=21)
    gold = make_mat("AndeanGold", (0.86, 0.66, 0.20), roughness=0.26, metallic=0.90, seed=22)
    red_wood = make_mat("AndeanRedWood", (0.44, 0.08, 0.08), roughness=0.72, metallic=0.05, seed=23)

    bm = bmesh.new()
    # Octagonal/12-sided domed Andean sun shield facing -Y
    segs = 12
    back_ring, rim_ring, dome_ring, boss_ring = [], [], [], []
    for i in range(segs):
        a = 2.0 * math.pi * i / segs
        ca, sa = math.cos(a), math.sin(a)
        back_ring.append(Vector((ca * 0.52, 0.06, sa * 0.52)))
        rim_ring.append(Vector((ca * 0.56, -0.02, sa * 0.56)))
        dome_ring.append(Vector((ca * 0.36, -0.09, sa * 0.36)))
        boss_ring.append(Vector((ca * 0.16, -0.14, sa * 0.16)))
    add_loft(bm, [back_ring, rim_ring, dome_ring, boss_ring], mat_idx=0)

    # Crimson recessed inner ring + golden Inti sun rays
    for i in range(segs):
        a = 2.0 * math.pi * i / segs
        ca, sa = math.cos(a), math.sin(a)
        add_box(bm, (ca * 0.48, -0.045, sa * 0.48), (0.08, 0.05, 0.08), (0, a, 0), mat_idx=1)
        if i % 2 == 0:
            add_box(bm, (ca * 0.28, -0.11, sa * 0.28), (0.16, 0.04, 0.045), (0, -a, 0), mat_idx=1)
    # Central Inti boss + forearm grip on +Y
    add_box(bm, (0, -0.15, 0), (0.20, 0.07, 0.20), (0, math.radians(45), 0), mat_idx=1)
    add_box(bm, (0, 0.12, 0), (0.08, 0.14, 0.34), mat_idx=2)

    shield = finish_mesh("EscudoBronceAndino_Body", bm, [bronze, gold, red_wood])
    return export_and_render([shield], "EscudoBronceAndino.fbx", "qa_escudo_bronce_andino.png", (0.6, -1.85, 0.22), (0, 0, 0))


def build_egida_basilica():
    clear_scene()
    dark_steel = make_mat("AegisSteel", (0.16, 0.15, 0.18), roughness=0.35, metallic=0.82, seed=31)
    gold = make_mat("AegisGold", (0.85, 0.64, 0.20), roughness=0.25, metallic=0.90, seed=32)
    crimson = make_mat("AegisCrimson", (0.48, 0.06, 0.09), roughness=0.68, metallic=0.08, seed=33)
    glow = make_mat("AegisGlow", (1.0, 0.68, 0.22), roughness=0.15, metallic=0.0, emit=(1.0, 0.62, 0.18), emit_str=5.5, seed=34)

    bm = bmesh.new()
    # Gothic kite / heater shield silhouette facing -Y
    contour = [
        (-0.46, 0.56),
        (0.0, 0.64),
        (0.46, 0.56),
        (0.44, 0.06),
        (0.28, -0.40),
        (0.0, -0.72),
        (-0.28, -0.40),
        (-0.44, 0.06),
    ]
    back = [Vector((x, 0.07, z)) for (x, z) in contour]
    front = [Vector((x * 1.03, -0.05, z * 1.03)) for (x, z) in contour]
    bevel = [Vector((x * 0.88, -0.10, z * 0.88)) for (x, z) in contour]
    add_loft(bm, [back, front, bevel], mat_idx=0)

    # Crimson gothic inner plate + golden frame ribs
    add_box(bm, (0, -0.10, 0.04), (0.64, 0.03, 0.86), mat_idx=2)
    add_box(bm, (0, -0.115, 0.54), (0.88, 0.06, 0.08), mat_idx=1)
    add_box(bm, (0, -0.115, -0.48), (0.34, 0.06, 0.34), (0, math.radians(45), 0), mat_idx=1)
    # Grip on back (+Y)
    add_box(bm, (0, 0.14, 0.05), (0.09, 0.15, 0.42), mat_idx=1)

    body = finish_mesh("EgidaBasilica_Body", bm, [dark_steel, gold, crimson])

    # Separate emissive Basilica Cross + Inca Chakana emblem (Regla 8)
    bm_e = bmesh.new()
    add_box(bm_e, (0, -0.135, 0.05), (0.10, 0.04, 0.68), mat_idx=0)
    add_box(bm_e, (0, -0.135, 0.16), (0.44, 0.04, 0.10), mat_idx=0)
    add_box(bm_e, (0, -0.145, 0.16), (0.20, 0.04, 0.20), mat_idx=0)
    emblem = finish_mesh("AegisRunes_Emissive", bm_e, [glow])

    return export_and_render([body, emblem], "EgidaBasilica.fbx", "qa_egida_basilica.png", (0.7, -2.2, 0.20), (0, 0, 0))


if __name__ == "__main__":
    results = {
        "EspadaSolAndino": build_espada_sol_andino(),
        "EspadaIwia": build_espada_iwia(),
        "EscudoBronceAndino": build_escudo_bronce_andino(),
        "EgidaBasilica": build_egida_basilica(),
    }
    print("SACRED_GEAR_RESULT:", results)
