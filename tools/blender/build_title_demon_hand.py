"""
TitleDemonHand — Mano Demoníaca sosteniendo el Ladrillo de Cantuña con Runas Incas/Españolas
Blender 5.3.0 | Para la Pantalla de Título de Cazadores Andinos: La Basílica

Specs:
- Stylized low-poly dark fantasy, centered around origin, facing camera (-Y).
- Articulated Demon Hand with knuckle/mid pivots for slow-motion crushing animation in Roblox:
  Palm, Wrist_Cuff_Gold, Thumb_1/2, Index_1/2, Middle_1/2, Ring_1/2, Pinky_1/2.
- Runic Cantuña Brick held in palm:
  CantunaBrick (carved colonial Quito stone), BrickRunes_Emissive (separate Neon sub-mesh
  with Inca Chakana + Spanish Colonial Cross + geometric runes — Regla 8).
- 8 pre-fractured shards (BrickShard_1..8) nested inside brick volume for slow-motion shatter.
- <= 6,000 triangles total. Exports assets/exports/TitleDemonHand.fbx + QA preview render.
"""

import math
import os
import random
import bpy
import bmesh
from mathutils import Vector, Matrix

WORKSPACE = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
EXPORT_FBX = os.path.join(WORKSPACE, "assets", "exports", "TitleDemonHand.fbx")
PREVIEW_DIR = os.path.join(WORKSPACE, "assets", "previews")
os.makedirs(os.path.dirname(EXPORT_FBX), exist_ok=True)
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


def make_packed_texture(name, base_rgb, variation=0.05, mode="stone", size=128, seed=1):
    rng = random.Random(seed)
    img = bpy.data.images.new(name=name, width=size, height=size, alpha=True)
    pixels = [0.0] * (size * size * 4)
    br, bg, bb = base_rgb
    for y in range(size):
        for x in range(size):
            n = rng.uniform(-variation, variation)
            if mode == "sinew":
                fiber = math.sin(x * 0.4 + math.sin(y * 0.25) * 1.8) * variation * 0.7
                d = n * 0.45 + fiber
                r, g, b = br + d * 1.1, bg + d * 0.7, bb + d * 0.7
            elif mode == "stone":
                grain = math.sin(x * 0.3 + y * 0.2) * variation * 0.5
                d = n * 0.55 + grain
                r, g, b = br + d, bg + d * 0.96, bb + d * 0.90
            else:
                d = n * 0.25
                r, g, b = br + d, bg + d, bb + d
            idx = (y * size + x) * 4
            pixels[idx] = max(0.0, min(1.0, r))
            pixels[idx + 1] = max(0.0, min(1.0, g))
            pixels[idx + 2] = max(0.0, min(1.0, b))
            pixels[idx + 3] = 1.0
    img.pixels.foreach_set(pixels)
    img.pack()
    return img


def make_material(name, base_rgb, roughness=0.65, metallic=0.05, emission_rgb=None, emission_strength=0.0, mode="stone", seed=1):
    mat = bpy.data.materials.new(name=name)
    mat.use_nodes = True
    nt = mat.node_tree
    nt.nodes.clear()
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
    bsdf.inputs["Roughness"].default_value = roughness
    bsdf.inputs["Metallic"].default_value = metallic
    tex = nt.nodes.new("ShaderNodeTexImage")
    tex.image = make_packed_texture(f"Tex_{name}", base_rgb, variation=0.05, mode=mode, size=128, seed=seed)
    nt.links.new(tex.outputs["Color"], bsdf.inputs["Base Color"])
    if emission_rgb is not None and emission_strength > 0.0:
        bsdf.inputs["Emission Color"].default_value = (emission_rgb[0], emission_rgb[1], emission_rgb[2], 1.0)
        bsdf.inputs["Emission Strength"].default_value = emission_strength
    nt.links.new(bsdf.outputs["BSDF"], out.inputs["Surface"])
    return mat


def build_materials():
    return {
        "demon_skin": make_material("Mat_DemonHandSkin", (0.16, 0.11, 0.12), roughness=0.62, metallic=0.08, mode="sinew", seed=91),
        "demon_claw": make_material("Mat_DemonClaw", (0.07, 0.05, 0.06), roughness=0.35, metallic=0.22, mode="flat", seed=92),
        "inca_gold": make_material("Mat_HandGold", (0.82, 0.62, 0.18), roughness=0.28, metallic=0.88, mode="flat", seed=93),
        "inca_red": make_material("Mat_HandRedWrap", (0.52, 0.07, 0.08), roughness=0.78, metallic=0.02, mode="stone", seed=94),
        "brick_stone": make_material("Mat_CantunaBrick", (0.42, 0.36, 0.31), roughness=0.82, metallic=0.02, mode="stone", seed=95),
        "rune_glow": make_material("Mat_BrickRunesGlow", (1.0, 0.42, 0.10), roughness=0.18, metallic=0.0, emission_rgb=(1.0, 0.38, 0.08), emission_strength=6.5, mode="flat", seed=96),
    }


def add_loft(bm, rings, mat_idx=0, cap_start=True, cap_end=True):
    v_rings = [[bm.verts.new(v) for v in r] for r in rings]
    n = len(v_rings[0])
    for i in range(len(v_rings) - 1):
        r0, r1 = v_rings[i], v_rings[i + 1]
        for j in range(n):
            jn = (j + 1) % n
            try:
                f = bm.faces.new((r0[j], r0[jn], r1[jn], r1[j]))
                f.material_index = mat_idx
            except ValueError:
                pass
    if cap_start and n >= 3:
        try:
            f = bm.faces.new(list(reversed(v_rings[0])))
            f.material_index = mat_idx
        except ValueError:
            pass
    if cap_end and n >= 3:
        try:
            f = bm.faces.new(v_rings[-1])
            f.material_index = mat_idx
        except ValueError:
            pass


def add_tube_path(bm, points, radii, segs=8, mat_idx=0):
    rings = []
    for idx, (pt, rad) in enumerate(zip(points, radii)):
        p = Vector(pt)
        if idx == 0:
            tangent = (Vector(points[1]) - p).normalized()
        elif idx == len(points) - 1:
            tangent = (p - Vector(points[-2])).normalized()
        else:
            tangent = (Vector(points[idx + 1]) - Vector(points[idx - 1])).normalized()
        up = Vector((0, 0, 1)) if abs(tangent.z) < 0.92 else Vector((1, 0, 0))
        side = tangent.cross(up).normalized()
        ortho = side.cross(tangent).normalized()
        ring = []
        for s in range(segs):
            a = 2.0 * math.pi * s / segs
            rx, ry = (rad, rad) if isinstance(rad, (int, float)) else rad
            ring.append(p + side * (math.cos(a) * rx) + ortho * (math.sin(a) * ry))
        rings.append(ring)
    add_loft(bm, rings, mat_idx=mat_idx)


def add_box(bm, center, size, rot_euler=(0.0, 0.0, 0.0), mat_idx=0):
    mat = (
        Matrix.Translation(Vector(center))
        @ Matrix.Rotation(rot_euler[2], 4, "Z")
        @ Matrix.Rotation(rot_euler[1], 4, "Y")
        @ Matrix.Rotation(rot_euler[0], 4, "X")
        @ Matrix.Diagonal((size[0], size[1], size[2], 1.0))
    )
    ret = bmesh.ops.create_cube(bm, size=1.0, matrix=mat)
    verts = set(ret["verts"])
    for f in bm.faces:
        if all(v in verts for v in f.verts):
            f.material_index = mat_idx


def finalize_mesh(name, bm, mat_list, pivot=None):
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    mesh = bpy.data.meshes.new(name)
    bm.to_mesh(mesh)
    bm.free()
    for m in mat_list:
        mesh.materials.append(m)
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.scene.collection.objects.link(obj)
    for p in mesh.polygons:
        p.use_smooth = False
    if pivot is not None:
        pv = Vector(pivot)
        for v in mesh.vertices:
            v.co -= pv
        obj.location = pv
    return obj


def build_palm_and_wrist(mats):
    bm = bmesh.new()
    # Forearm rising from bottom-back into an open upturned demonic palm cradling the brick
    add_tube_path(
        bm,
        [
            (0.0, 0.45, -1.35),
            (0.0, 0.36, -0.82),
            (0.0, 0.25, -0.35),
            (0.0, 0.14, 0.02),
        ],
        [
            (0.32, 0.26),
            (0.28, 0.23),
            (0.30, 0.21),
            (0.46, 0.20),
        ],
        segs=10,
        mat_idx=0,
    )
    # Broad muscular palm cupping underneath/behind the brick
    add_box(bm, (0.0, 0.16, 0.12), (0.98, 0.30, 0.72), (0.28, 0, 0), mat_idx=0)
    # Knuckle ridge bumps
    for kx in (-0.36, -0.12, 0.12, 0.36):
        add_box(bm, (kx, 0.08, 0.46), (0.19, 0.20, 0.18), (0.25, 0, 0), mat_idx=0)
    # Red shamanic cloth wrap around wrist
    add_tube_path(bm, [(0.0, 0.38, -0.92), (0.0, 0.31, -0.58)], [(0.31, 0.26), (0.31, 0.25)], segs=10, mat_idx=1)

    palm = finalize_mesh("Palm", bm, [mats["demon_skin"], mats["inca_red"]], pivot=(0.0, 0.15, 0.0))

    # Golden Inca engraved wrist cuff
    bm_c = bmesh.new()
    add_tube_path(bm_c, [(0.0, 0.33, -0.64), (0.0, 0.27, -0.44)], [(0.34, 0.27), (0.33, 0.26)], segs=10, mat_idx=0)
    for ang in range(0, 360, 60):
        a = math.radians(ang)
        add_box(bm_c, (math.cos(a) * 0.29, 0.30 + math.sin(a) * 0.24, -0.54), (0.065, 0.065, 0.14), (0, 0, a), mat_idx=0)
    cuff = finalize_mesh("Wrist_Cuff_Gold", bm_c, [mats["inca_gold"]], pivot=(0.0, 0.30, -0.54))
    return palm, cuff


def build_finger(name, base_pt, mid_pt, tip_pt, claw_pt, rad, mats):
    # Proximal phalanx
    bm1 = bmesh.new()
    add_tube_path(bm1, [base_pt, mid_pt], [rad, rad * 0.85], segs=8, mat_idx=0)
    seg1 = finalize_mesh(f"{name}_1", bm1, [mats["demon_skin"]], pivot=base_pt)

    # Distal phalanx + razor demonic claw
    bm2 = bmesh.new()
    add_tube_path(bm2, [mid_pt, tip_pt], [rad * 0.85, rad * 0.65], segs=8, mat_idx=0)
    add_tube_path(bm2, [tip_pt, claw_pt], [rad * 0.58, 0.014], segs=6, mat_idx=1)
    seg2 = finalize_mesh(f"{name}_2", bm2, [mats["demon_skin"], mats["demon_claw"]], pivot=mid_pt)
    return seg1, seg2


def build_brick_and_runes(mats):
    # Colonial Quito Cantuña Stone Brick cradled at (0.0, -0.22, 0.36)
    center = Vector((0.0, -0.22, 0.36))
    bm = bmesh.new()
    add_box(bm, center, (1.18, 0.44, 0.58), (0.08, -0.05, 0.06), mat_idx=0)
    # Bevel/chisel corners slightly for ancient hand-hewn stone look
    bmesh.ops.bevel(bm, geom=list(bm.edges), offset=0.045, segments=1, affect="EDGES")
    brick = finalize_mesh("CantunaBrick", bm, [mats["brick_stone"]], pivot=center)

    # Separate Emissive Sub-Mesh: Inca Chakana (left) + Spanish Colonial Cross (right) + Runic Border
    # Built in brick-local space and transformed by the exact same brick rotation so every rune sits flush!
    bm_r = bmesh.new()
    brick_rot = (
        Matrix.Translation(center)
        @ Matrix.Rotation(0.06, 4, "Z")
        @ Matrix.Rotation(-0.05, 4, "Y")
        @ Matrix.Rotation(0.08, 4, "X")
    )

    def add_rune_local(lx, ly, lz, sx, sy, sz):
        mat = brick_rot @ Matrix.Translation(Vector((lx, ly, lz))) @ Matrix.Diagonal((sx, sy, sz, 1.0))
        ret = bmesh.ops.create_cube(bm_r, size=1.0, matrix=mat)
        verts = set(ret["verts"])
        for f in bm_r.faces:
            if all(v in verts for v in f.verts):
                f.material_index = 0

    fy = -0.228
    # Left side: Inca Chakana (Andean stepped cross)
    add_rune_local(-0.29, fy, 0.0, 0.26, 0.025, 0.075)
    add_rune_local(-0.29, fy, 0.0, 0.075, 0.025, 0.26)
    add_rune_local(-0.29, fy, 0.0, 0.17, 0.025, 0.17)

    # Right side: Spanish Colonial Cross (Cruz Colonial de Quito)
    add_rune_local(0.29, fy, 0.0, 0.055, 0.025, 0.28)
    add_rune_local(0.29, fy, 0.04, 0.21, 0.025, 0.05)
    add_rune_local(0.29, fy, 0.145, 0.10, 0.025, 0.03)
    add_rune_local(0.29, fy, -0.135, 0.10, 0.025, 0.03)

    # Center vertical binding rune + top/bottom Inca step-fret dashes
    add_rune_local(0.0, fy, 0.0, 0.032, 0.025, 0.25)
    for row_z in (0.21, -0.21):
        for dx in (-0.39, -0.15, 0.15, 0.39):
            add_rune_local(dx, fy, row_z, 0.14, 0.022, 0.026)

    runes = finalize_mesh("BrickRunes_Emissive", bm_r, [mats["rune_glow"]], pivot=center)

    # 8 pre-fractured jagged stone shards inside brick volume (for slow-mo shatter in Roblox)
    shards = []
    rng = random.Random(42)
    offsets = [
        (-0.36, -0.06, 0.14),
        (-0.12, -0.08, 0.16),
        (0.14, -0.06, 0.15),
        (0.38, -0.05, 0.12),
        (-0.34, 0.04, -0.12),
        (-0.08, -0.04, -0.14),
        (0.16, 0.02, -0.13),
        (0.36, -0.04, -0.11),
    ]
    for idx, off in enumerate(offsets, start=1):
        bm_s = bmesh.new()
        pos = center + Vector(off)
        sz = (rng.uniform(0.22, 0.34), rng.uniform(0.18, 0.28), rng.uniform(0.20, 0.30))
        rot = (rng.uniform(-0.4, 0.4), rng.uniform(-0.4, 0.4), rng.uniform(-0.4, 0.4))
        add_box(bm_s, pos, sz, rot, mat_idx=0)
        shards.append(finalize_mesh(f"BrickShard_{idx}", bm_s, [mats["brick_stone"]], pivot=pos))

    return brick, runes, shards


def build_all():
    clear_scene()
    mats = build_materials()

    objs = []
    palm, cuff = build_palm_and_wrist(mats)
    objs.extend([palm, cuff])

    # 5 Demonic Clawed Fingers curving menacingly around the Cantuña brick
    finger_specs = [
        ("Index", (-0.36, 0.08, 0.48), (-0.42, -0.08, 0.84), (-0.36, -0.34, 0.82), (-0.32, -0.46, 0.66), 0.105),
        ("Middle", (-0.12, 0.09, 0.50), (-0.12, -0.08, 0.92), (-0.10, -0.38, 0.88), (-0.08, -0.50, 0.70), 0.112),
        ("Ring", (0.14, 0.08, 0.48), (0.18, -0.08, 0.86), (0.18, -0.36, 0.82), (0.18, -0.48, 0.66), 0.105),
        ("Pinky", (0.38, 0.06, 0.42), (0.48, -0.06, 0.72), (0.46, -0.30, 0.70), (0.42, -0.42, 0.56), 0.092),
        ("Thumb", (-0.46, 0.04, 0.05), (-0.72, -0.18, 0.18), (-0.64, -0.42, 0.32), (-0.50, -0.50, 0.38), 0.118),
    ]
    for name, b_pt, m_pt, t_pt, c_pt, rad in finger_specs:
        s1, s2 = build_finger(name, b_pt, m_pt, t_pt, c_pt, rad, mats)
        objs.extend([s1, s2])

    brick, runes, shards = build_brick_and_runes(mats)
    objs.extend([brick, runes])
    objs.extend(shards)

    bpy.context.view_layer.update()
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)

    total_tris = sum(sum(len(p.vertices) - 2 for p in o.data.polygons) for o in objs)

    bpy.ops.export_scene.fbx(
        filepath=EXPORT_FBX,
        use_selection=True,
        apply_scale_options="FBX_SCALE_ALL",
        path_mode="COPY",
        embed_textures=True,
        bake_space_transform=False,
    )
    return {
        "total_triangles": total_tris,
        "parts_count": len(objs),
        "fbx": EXPORT_FBX,
    }


def render_qa_view():
    # Hide internal shards for clean title-idle preview
    for o in bpy.data.objects:
        if o.name.startswith("BrickShard_"):
            o.hide_render = True

    scene = bpy.context.scene
    scene.render.engine = "BLENDER_EEVEE"
    scene.render.resolution_x = 720
    scene.render.resolution_y = 540

    world = bpy.data.worlds.new("TitleHandQAWorld")
    scene.world = world
    world.use_nodes = True
    bg = world.node_tree.nodes.get("Background")
    if bg:
        bg.inputs["Color"].default_value = (0.05, 0.04, 0.07, 1.0)
        bg.inputs["Strength"].default_value = 0.6

    def add_light(name, loc, energy, color=(1, 1, 1)):
        ld = bpy.data.lights.new(name, type="POINT")
        ld.energy = energy
        ld.color = color
        lo = bpy.data.objects.new(name, ld)
        lo.location = loc
        scene.collection.objects.link(lo)

    add_light("Key", (-1.5, -2.8, 1.4), 180, (1.0, 0.82, 0.68))
    add_light("RuneGlow", (0.0, -1.1, 0.4), 60, (1.0, 0.35, 0.08))
    add_light("Rim", (1.8, 1.6, 1.8), 220, (0.95, 0.22, 0.18))

    cam_data = bpy.data.cameras.new("TitleHandCam")
    cam_data.lens = 42
    cam_obj = bpy.data.objects.new("TitleHandCam", cam_data)
    scene.collection.objects.link(cam_obj)
    scene.camera = cam_obj

    target = Vector((0.0, -0.1, 0.22))
    loc = Vector((0.55, -2.85, 0.48))
    cam_obj.location = loc
    cam_obj.rotation_euler = (target - loc).normalized().to_track_quat("-Z", "Y").to_euler()

    out_path = os.path.join(PREVIEW_DIR, "qa_title_demon_hand.png")
    scene.render.filepath = out_path
    bpy.ops.render.render(write_still=True)
    return out_path


if __name__ == "__main__":
    res = build_all()
    res["qa_render"] = render_qa_view()
    print("TITLE_HAND_RESULT:", res)
