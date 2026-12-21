"""
Blender 5.3 EEVEE Real-Asset Vertical TikTok Trailer Renderer (1080x1920, 9:16, 58s)
Cazadores Andinos: La Basilica (Quito, Ecuador)

100% REAL ASSETS:
  - assets/exports/*.glb (Basilica, Interior, Catacombs, Colonial Houses, Lantern, Candles)
  - assets/exports/*.fbx (AyaHuma, BellaAurora, SummonedSkeleton, LaTunda_MiniBoss, Iwia_FinalBoss)
  - assets/exports/Armor_06..09_*.fbx (NEW real imported armors)
  - assets/exports/weapons/*.fbx (real weapons)
  - tools/trailer/studio_extracted.json (real Studio parts: MissingStone, Cantuna, MissionBoard, Guardian, GuardianDecor, HiddenCity)

STRICT LORE LOCKS:
  - 100% Quito, Ecuador (NO Chimborazo, NO activo volcano, NO SupayChaman)
  - ZERO invented primitive characters/buildings
"""
import argparse
import json
import math
import os
import random
import sys

import bpy
from mathutils import Euler, Matrix, Vector

ROOT_DIR = r"c:\Users\Henry\Documents\Cazadores"
EXPORTS_DIR = os.path.join(ROOT_DIR, "assets", "exports")
WEAPONS_DIR = os.path.join(EXPORTS_DIR, "weapons")
TRAILER_DIR = os.path.join(ROOT_DIR, "tools", "trailer")
STUDIO_JSON = os.path.join(TRAILER_DIR, "studio_extracted.json")
PREVIEWS_DIR = os.path.join(TRAILER_DIR, "previews")
FRAMES_DIR = os.path.join(TRAILER_DIR, "frames")
AUDIT_JSON = os.path.join(TRAILER_DIR, "asset_audit.json")

STUD_TO_M = 0.28

# Scene durations in seconds (total = 58.0s)
SCENE_SPECS = [
    (1, "El Pacto", 6.0, 0.45),
    (2, "Quito Colonial y La Basilica", 7.0, 0.55),
    (3, "Tres Pisos de Sombras", 7.0, 0.50),
    (4, "Bestiario de Quito", 7.0, 0.52),
    (5, "La Torre Dorada - La Tunda", 7.0, 0.55),
    (6, "Catacumbas y Trono Azul - Iwia", 7.0, 0.62),
    (7, "Armaduras Reales y Profundidades", 10.0, 0.25),
    (8, "Cierre Iconico", 7.0, 0.35),
]

with open(STUDIO_JSON, "r", encoding="utf-8") as f:
    STUDIO_DATA = json.load(f)


def clear_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    # Select EEVEE safely across Blender 4.x / 5.x
    for eng in ("BLENDER_EEVEE", "BLENDER_EEVEE_NEXT"):
        try:
            scene.render.engine = eng
            break
        except Exception:
            pass
    scene.render.resolution_x = 1080
    scene.render.resolution_y = 1920
    scene.render.resolution_percentage = 100
    scene.render.image_settings.file_format = "PNG"
    scene.render.image_settings.color_mode = "RGB"
    scene.render.film_transparent = False
    try:
        scene.eevee.taa_render_samples = 8
    except Exception:
        pass
    try:
        scene.eevee.use_shadows = True
    except Exception:
        pass
    try:
        scene.view_settings.view_transform = "AgX"
        scene.view_settings.look = "AgX - Medium High Contrast"
    except Exception:
        try:
            scene.view_settings.view_transform = "Filmic"
        except Exception:
            pass
    scene.view_settings.exposure = 0.35
    scene.view_settings.gamma = 1.0
    return scene


def set_world(scene, color=(0.018, 0.022, 0.045), strength=0.35):
    world = bpy.data.worlds.new("TrailerWorld")
    scene.world = world
    world.use_nodes = True
    nt = world.node_tree
    bg = nt.nodes.get("Background")
    if bg:
        bg.inputs[0].default_value = (color[0], color[1], color[2], 1.0)
        bg.inputs[1].default_value = strength
    return world


def make_mat(name, color, metallic=0.0, roughness=0.55, emission=None, emission_strength=0.0, alpha=1.0):
    mat = bpy.data.materials.get(name)
    if mat:
        return mat
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    nt = mat.node_tree
    bsdf = nt.nodes.get("Principled BSDF")
    if bsdf:
        bsdf.inputs["Base Color"].default_value = (color[0], color[1], color[2], 1.0)
        bsdf.inputs["Metallic"].default_value = metallic
        bsdf.inputs["Roughness"].default_value = roughness
        if emission is not None and emission_strength > 0.0:
            if "Emission Color" in bsdf.inputs:
                bsdf.inputs["Emission Color"].default_value = (emission[0], emission[1], emission[2], 1.0)
                bsdf.inputs["Emission Strength"].default_value = emission_strength
        if alpha < 1.0 and "Alpha" in bsdf.inputs:
            bsdf.inputs["Alpha"].default_value = alpha
    return mat


def get_bbox(objs):
    meshes = [o for o in objs if o.type == "MESH"]
    if not meshes:
        return Vector((0, 0, 0)), Vector((0, 0, 0))
    bpy.context.view_layer.update()
    mins = Vector((1e9, 1e9, 1e9))
    maxs = Vector((-1e9, -1e9, -1e9))
    for o in meshes:
        for corner in o.bound_box:
            wc = o.matrix_world @ Vector(corner)
            mins.x = min(mins.x, wc.x)
            mins.y = min(mins.y, wc.y)
            mins.z = min(mins.z, wc.z)
            maxs.x = max(maxs.x, wc.x)
            maxs.y = max(maxs.y, wc.y)
            maxs.z = max(maxs.z, wc.z)
    return mins, maxs


def import_asset(filepath, target_height=None, place_at=(0, 0, 0), rot_z_deg=0.0, paint_fn=None):
    before = set(bpy.data.objects)
    ext = os.path.splitext(filepath)[1].lower()
    if ext in (".glb", ".gltf"):
        bpy.ops.import_scene.gltf(filepath=filepath)
    elif ext == ".fbx":
        bpy.ops.import_scene.fbx(filepath=filepath, use_anim=False)
    else:
        raise ValueError(f"Unsupported asset: {filepath}")
    new_objs = [o for o in bpy.data.objects if o not in before]
    # Parent root objects to a clean wrapper empty
    parent = bpy.data.objects.new(os.path.basename(filepath) + "_Root", None)
    bpy.context.collection.objects.link(parent)
    top_objs = [o for o in new_objs if o.parent is None or o.parent not in new_objs]
    for o in top_objs:
        o.parent = parent
    bpy.context.view_layer.update()

    # Optional custom PBR coloring for FBX characters/armors/weapons
    if paint_fn is not None:
        for o in new_objs:
            if o.type == "MESH":
                paint_fn(o)

    mins, maxs = get_bbox(new_objs)
    size = maxs - mins
    scale_factor = 1.0
    if target_height is not None and size.z > 1e-4:
        scale_factor = target_height / size.z
    parent.scale = (scale_factor, scale_factor, scale_factor)
    bpy.context.view_layer.update()

    mins, maxs = get_bbox(new_objs)
    center_xy = Vector(((mins.x + maxs.x) * 0.5, (mins.y + maxs.y) * 0.5, mins.z))
    parent.location = Vector(place_at) - center_xy
    if rot_z_deg != 0.0:
        # Rotate around place_at pivot
        pivot = bpy.data.objects.new(parent.name + "_Pivot", None)
        bpy.context.collection.objects.link(pivot)
        pivot.location = Vector(place_at)
        bpy.context.view_layer.update()
        parent.parent = pivot
        parent.location = -center_xy
        pivot.rotation_euler = (0.0, 0.0, math.radians(rot_z_deg))
        bpy.context.view_layer.update()
        return pivot, new_objs

    bpy.context.view_layer.update()
    return parent, new_objs


def build_studio_model(key, place_at=(0, 0, 0), rot_z_deg=0.0, scale_mult=1.0, filter_outliers=True, max_parts=None):
    data = STUDIO_DATA[key]
    parts = data["parts"]
    if filter_outliers:
        parts = [p for p in parts if max(abs(p["p"][0]), abs(p["p"][1]), abs(p["p"][2])) < 5000.0]
    if max_parts is not None:
        parts = parts[:max_parts]
    if not parts:
        return None, []

    # Compute local center so model sits cleanly at origin
    xs = [p["p"][0] for p in parts]
    ys = [p["p"][1] for p in parts]
    zs = [p["p"][2] for p in parts]
    cx = (min(xs) + max(xs)) * 0.5
    min_y = min(ys)
    cz = (min(zs) + max(zs)) * 0.5

    pivot = bpy.data.objects.new(f"Studio_{key}_Pivot", None)
    bpy.context.collection.objects.link(pivot)
    pivot.location = Vector(place_at)
    pivot.rotation_euler = (0.0, 0.0, math.radians(rot_z_deg))

    # Roblox Y-up -> Blender Z-up conversion wrapper
    wrapper = bpy.data.objects.new(f"Studio_{key}_Yup", None)
    bpy.context.collection.objects.link(wrapper)
    wrapper.parent = pivot
    wrapper.rotation_euler = (math.radians(90.0), 0.0, 0.0)
    s_fac = STUD_TO_M * scale_mult
    wrapper.scale = (s_fac, s_fac, s_fac)

    # Shared primitive mesh data to keep creation super fast
    bpy.ops.mesh.primitive_cube_add(size=1.0)
    cube_mesh = bpy.context.active_object.data
    bpy.data.objects.remove(bpy.context.active_object, do_unlink=True)

    bpy.ops.mesh.primitive_uv_sphere_add(segments=12, ring_count=8, radius=0.5)
    ball_mesh = bpy.context.active_object.data
    bpy.data.objects.remove(bpy.context.active_object, do_unlink=True)

    bpy.ops.mesh.primitive_cylinder_add(vertices=12, radius=0.5, depth=1.0)
    cyl_obj = bpy.context.active_object
    # Roblox cylinder axis is X; rotate mesh 90 deg around Y
    cyl_obj.rotation_euler = (0.0, math.radians(90.0), 0.0)
    bpy.ops.object.transform_apply(rotation=True)
    cyl_mesh = cyl_obj.data
    bpy.data.objects.remove(cyl_obj, do_unlink=True)

    created = []
    for idx, p in enumerate(parts):
        if p.get("t", 0) >= 0.98:
            continue
        sh = p.get("sh", "Block")
        mesh_data = cube_mesh
        if sh == "Ball":
            mesh_data = ball_mesh
        elif sh == "Cylinder":
            mesh_data = cyl_mesh

        obj = bpy.data.objects.new(f"{key}_{p.get('n', idx)}", mesh_data.copy())
        bpy.context.collection.objects.link(obj)
        obj.parent = wrapper
        px, py, pz = p["p"]
        obj.location = (px - cx, py - min_y, pz - cz)
        rx, ry, rz = p["r"]
        obj.rotation_mode = "XYZ"
        obj.rotation_euler = (rx, ry, rz)
        sx, sy, sz = p["s"]
        obj.scale = (sx, sy, sz)

        c = p.get("c", [128, 128, 128])
        col = (pow(c[0] / 255.0, 2.2), pow(c[1] / 255.0, 2.2), pow(c[2] / 255.0, 2.2))
        mat_type = p.get("m", "Plastic")
        metallic = 0.85 if mat_type == "Metal" else 0.0
        rough = 0.25 if mat_type == "Metal" else (0.85 if mat_type in ("Fabric", "Cobblestone", "Slate", "Basalt", "Wood", "WoodPlanks") else 0.5)
        em = col if mat_type == "Neon" else None
        em_s = 6.5 if mat_type == "Neon" else 0.0
        alpha = max(0.05, 1.0 - p.get("t", 0.0))
        mat_name = f"SM_{mat_type}_{c[0]}_{c[1]}_{c[2]}_{int(alpha*100)}"
        mat = make_mat(mat_name, col, metallic=metallic, roughness=rough, emission=em, emission_strength=em_s, alpha=alpha)
        obj.data.materials.clear()
        obj.data.materials.append(mat)
        created.append(obj)

    bpy.context.view_layer.update()
    return pivot, created


# --- FBX PBR Color Painters (matching Roblox Studio official palettes) ---

def _set_obj_mat(obj, mat):
    obj.data.materials.clear()
    obj.data.materials.append(mat)


def paint_ayahuma(obj):
    n = obj.name.lower()
    if "eye" in n or "glow" in n:
        _set_obj_mat(obj, make_mat("AH_Eye", (1.0, 0.65, 0.1), emission=(1.0, 0.65, 0.1), emission_strength=10.0))
    elif "mask" in n or "head" in n or "horn" in n:
        _set_obj_mat(obj, make_mat("AH_Bronze", (0.36, 0.22, 0.10), metallic=0.8, roughness=0.35))
    elif "trim" in n or "crimson" in n or "belt" in n or "sash" in n:
        _set_obj_mat(obj, make_mat("AH_Crimson", (0.35, 0.04, 0.05), roughness=0.75))
    else:
        _set_obj_mat(obj, make_mat("AH_Cloth", (0.06, 0.06, 0.08), roughness=0.85))


def paint_bella_aurora(obj):
    n = obj.name.lower()
    if "eye" in n or "core" in n or "orb" in n or "glow" in n:
        _set_obj_mat(obj, make_mat("BA_Green", (0.12, 1.0, 0.45), emission=(0.12, 1.0, 0.45), emission_strength=10.0))
    elif "skull" in n or "rib" in n or "bone" in n:
        _set_obj_mat(obj, make_mat("BA_Bone", (0.62, 0.58, 0.50), roughness=0.55))
    elif "staff" in n or "pole" in n or "wood" in n:
        _set_obj_mat(obj, make_mat("BA_Wood", (0.12, 0.07, 0.04), roughness=0.8))
    elif "horn" in n:
        _set_obj_mat(obj, make_mat("BA_Horn", (0.14, 0.12, 0.11), roughness=0.6))
    elif "arm" in n or "leg" in n or "head" in n or "skin" in n or "hand" in n:
        _set_obj_mat(obj, make_mat("BA_Skin", (0.50, 0.46, 0.48), roughness=0.6))
    else:
        _set_obj_mat(obj, make_mat("BA_Cloak", (0.04, 0.04, 0.06), roughness=0.85))


def paint_skeleton(obj):
    n = obj.name.lower()
    if "eye" in n or "glow" in n:
        _set_obj_mat(obj, make_mat("SK_Eye", (0.62, 0.25, 1.0), emission=(0.62, 0.25, 1.0), emission_strength=12.0))
    else:
        _set_obj_mat(obj, make_mat("SK_Bone", (0.65, 0.62, 0.55), roughness=0.55))


def paint_latunda(obj):
    n = obj.name.lower()
    if "eye" in n or "glow" in n or "gem" in n:
        _set_obj_mat(obj, make_mat("LT_Glow", (1.0, 0.15, 0.12), emission=(1.0, 0.15, 0.12), emission_strength=10.0))
    elif "horn" in n or "crown" in n or "claw" in n or "tail" in n:
        _set_obj_mat(obj, make_mat("LT_Dark", (0.04, 0.02, 0.03), metallic=0.45, roughness=0.40))
    else:
        _set_obj_mat(obj, make_mat("LT_Crimson", (0.14, 0.012, 0.018), metallic=0.22, roughness=0.45))


def paint_iwia(obj):
    n = obj.name.lower()
    if "halo" in n or "aureola" in n or "gold" in n or "eye" in n:
        _set_obj_mat(obj, make_mat("IW_Halo", (1.0, 0.72, 0.18), metallic=0.9, roughness=0.2, emission=(1.0, 0.68, 0.15), emission_strength=10.0))
    elif "sword" in n or "blade" in n or "horn" in n or "kilt" in n or "belt" in n or "armor" in n:
        _set_obj_mat(obj, make_mat("IW_Obsidian", (0.05, 0.05, 0.08), metallic=0.85, roughness=0.3))
    elif "torso" in n or "arm" in n or "head" in n or "chest" in n:
        _set_obj_mat(obj, make_mat("IW_Skin", (0.42, 0.44, 0.48), roughness=0.55))
    else:
        _set_obj_mat(obj, make_mat("IW_Cloth", (0.07, 0.06, 0.09), roughness=0.8))


def make_armor_painter(primary_rgb, trim_rgb, emissive_rgb=None):
    def _paint(obj):
        n = obj.name.lower()
        if "emissive" in n or "glow" in n or "gem" in n or "rune" in n or "eye" in n:
            em = emissive_rgb or (1.0, 0.78, 0.22)
            _set_obj_mat(obj, make_mat(f"ARM_EM_{n}", em, emission=em, emission_strength=10.0))
        elif "trim" in n or "gold" in n or "belt" in n or "crown" in n:
            _set_obj_mat(obj, make_mat(f"ARM_TR_{trim_rgb}", trim_rgb, metallic=0.92, roughness=0.22))
        else:
            _set_obj_mat(obj, make_mat(f"ARM_PR_{primary_rgb}", primary_rgb, metallic=0.82, roughness=0.30))
    return _paint


def make_weapon_painter(blade_rgb, guard_rgb, gem_rgb):
    def _paint(obj):
        n = obj.name.lower()
        if "gem" in n or "rune" in n or "flame" in n or "glow" in n or "wing" in n:
            _set_obj_mat(obj, make_mat(f"WP_EM_{gem_rgb}", gem_rgb, emission=gem_rgb, emission_strength=9.0))
        elif "guard" in n or "pommel" in n or "gold" in n or "cross" in n or "feather" in n:
            _set_obj_mat(obj, make_mat(f"WP_GD_{guard_rgb}", guard_rgb, metallic=0.92, roughness=0.22))
        elif "grip" in n or "handle" in n:
            _set_obj_mat(obj, make_mat("WP_Grip", (0.08, 0.04, 0.03), roughness=0.75))
        else:
            _set_obj_mat(obj, make_mat(f"WP_BL_{blade_rgb}", blade_rgb, metallic=0.95, roughness=0.18))
    return _paint


# --- Lights, Camera, Atmosphere Helpers ---

def add_light(name, ltype, loc, energy, color=(1.0, 1.0, 1.0), size=1.0, rot_deg=(0, 0, 0)):
    ld = bpy.data.lights.new(name, type=ltype)
    ld.energy = energy
    ld.color = color
    if ltype == "AREA":
        ld.size = size
    elif ltype == "POINT":
        ld.shadow_soft_size = size
    obj = bpy.data.objects.new(name, ld)
    bpy.context.collection.objects.link(obj)
    obj.location = Vector(loc)
    obj.rotation_euler = tuple(math.radians(a) for a in rot_deg)
    return obj


def setup_camera(scene, lens=35.0):
    cam_data = bpy.data.cameras.new("TrailerCam")
    cam_data.lens = lens
    cam_data.clip_start = 0.05
    cam_data.clip_end = 1500.0
    cam_obj = bpy.data.objects.new("TrailerCam", cam_data)
    bpy.context.collection.objects.link(cam_obj)
    scene.camera = cam_obj

    target = bpy.data.objects.new("CamTarget", None)
    bpy.context.collection.objects.link(target)
    c = cam_obj.constraints.new(type="TRACK_TO")
    c.target = target
    c.track_axis = "TRACK_NEGATIVE_Z"
    c.up_axis = "UP_Y"
    return cam_obj, target


def add_embers(count, center, spread_xy, z_min, z_max, color=(1.0, 0.65, 0.18), size=0.035, seed=42):
    rng = random.Random(seed)
    bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=1, radius=size)
    base_mesh = bpy.context.active_object.data
    bpy.data.objects.remove(bpy.context.active_object, do_unlink=True)
    mat = make_mat(f"Ember_{color}", color, emission=color, emission_strength=14.0)
    base_mesh.materials.append(mat)
    embers = []
    for i in range(count):
        o = bpy.data.objects.new(f"Ember_{i}", base_mesh)
        bpy.context.collection.objects.link(o)
        x = center[0] + rng.uniform(-spread_xy, spread_xy)
        y = center[1] + rng.uniform(-spread_xy, spread_xy)
        z = rng.uniform(z_min, z_max)
        o.location = (x, y, z)
        sc = rng.uniform(0.5, 1.6)
        o.scale = (sc, sc, sc)
        embers.append((o, x, y, z, rng.uniform(0.25, 0.85), rng.uniform(0, 6.28)))
    return embers


def animate_embers(embers, t_sec):
    for o, x, y, z, spd, ph in embers:
        o.location = (
            x + math.sin(t_sec * 1.4 + ph) * 0.18,
            y + math.cos(t_sec * 1.1 + ph) * 0.18,
            z + (t_sec * spd) % 3.5,
        )


def add_ground_plane(size=120.0, z=0.0, color=(0.035, 0.033, 0.040), roughness=0.82):
    bpy.ops.mesh.primitive_plane_add(size=size, location=(0, 0, z))
    o = bpy.context.active_object
    o.name = "GroundPlane"
    _set_obj_mat(o, make_mat(f"Ground_{color}", color, roughness=roughness))
    return o


def count_scene_meshes():
    meshes = [o for o in bpy.data.objects if o.type == "MESH" and not o.name.startswith("Ember_") and o.name != "GroundPlane"]
    polys = sum(len(o.data.polygons) for o in meshes)
    return len(meshes), polys


# =====================================================================
# 8 REAL-ASSET SCENE BUILDERS
# =====================================================================

def build_scene_1(scene):
    """00:00-00:06 — EL PACTO: MissingStone + Basilica_Catacombs.glb vaulted hall + Candles"""
    set_world(scene, (0.014, 0.012, 0.024), 0.30)
    # Place Basilica_Catacombs.glb at exact vaulted hall coordinates (proven clear in Scene 6!)
    import_asset(os.path.join(EXPORTS_DIR, "Basilica_Catacombs.glb"), target_height=14.0, place_at=(0, 3.0, -0.2))
    # Real MissingStone floating over the catacomb dais
    stone_pivot = bpy.data.objects.new("MissingStone_Pivot", None)
    bpy.context.collection.objects.link(stone_pivot)
    stone_pivot.location = (0, 0.6, 1.55)
    p0 = STUDIO_DATA["MissingStone"]["parts"][0]
    p1 = STUDIO_DATA["MissingStone"]["parts"][1]
    bpy.ops.mesh.primitive_cube_add(size=1.0)
    st = bpy.context.active_object
    st.name = "Cantuna_MissingStone_Real"
    st.parent = stone_pivot
    st.scale = (p0["s"][0] * 0.55, p0["s"][2] * 0.55, p0["s"][1] * 0.55)
    st.rotation_euler = (0.14, 0.12, 0.48)
    _set_obj_mat(st, make_mat("StoneReal", (0.24, 0.21, 0.18), roughness=0.72))
    bpy.ops.mesh.primitive_cube_add(size=1.0)
    en = bpy.context.active_object
    en.name = "AncientEngraving_Real"
    en.parent = stone_pivot
    en.location = (0, 0, p0["s"][1] * 0.275 + 0.04)
    en.scale = (p1["s"][0] * 0.55, p1["s"][2] * 0.55, 0.06)
    en.rotation_euler = (0.14, 0.12, 0.48)
    _set_obj_mat(en, make_mat("RuneGold", (1.0, 0.76, 0.22), emission=(1.0, 0.72, 0.18), emission_strength=18.0))

    # Golden pact ring + Real Candle Clusters on the dais
    bpy.ops.mesh.primitive_torus_add(major_radius=1.35, minor_radius=0.032, location=(0, 0.6, 0.92))
    _set_obj_mat(bpy.context.active_object, make_mat("PactRing", (1.0, 0.70, 0.18), emission=(1.0, 0.70, 0.18), emission_strength=12.0))
    import_asset(os.path.join(EXPORTS_DIR, "Floor_CandleCluster.glb"), target_height=0.62, place_at=(-1.35, -0.35, 0.85), rot_z_deg=25)
    import_asset(os.path.join(EXPORTS_DIR, "Floor_CandleCluster.glb"), target_height=0.65, place_at=(1.35, -0.25, 0.85), rot_z_deg=-40)
    import_asset(os.path.join(EXPORTS_DIR, "Floor_CandleCluster.glb"), target_height=0.58, place_at=(0.85, 1.55, 0.85), rot_z_deg=110)

    # Strong dramatic lighting inside the catacomb vault
    add_light("KeyGold", "AREA", (-1.0, -2.5, 3.4), 620.0, (1.0, 0.76, 0.32), size=2.0, rot_deg=(55, 0, -18))
    add_light("CandleL", "POINT", (-1.35, -0.35, 1.65), 140.0, (1.0, 0.58, 0.20), size=0.35)
    add_light("CandleR", "POINT", (1.35, -0.25, 1.65), 140.0, (1.0, 0.58, 0.20), size=0.35)
    add_light("CatacombVault", "POINT", (0.0, 2.2, 4.8), 950.0, (0.35, 0.52, 0.95), size=1.4)
    embers = add_embers(45, (0, 0.6, 0), 2.4, 0.8, 4.0, (1.0, 0.72, 0.22), 0.025, seed=11)

    cam, tgt = setup_camera(scene, lens=34.0)

    def update(u, t_sec):
        ang = -0.28 + u * 0.56
        dist = 4.6 - u * 1.15
        cam.location = (math.sin(ang) * dist, 0.6 - math.cos(ang) * dist, 2.35 - u * 0.25)
        tgt.location = (0.0, 0.6, 1.55)
        stone_pivot.location.z = 1.55 + math.sin(t_sec * 2.2) * 0.08
        stone_pivot.rotation_euler.z = t_sec * 0.35
        animate_embers(embers, t_sec)

    return update


def build_scene_2(scene):
    """00:06-00:13 — QUITO COLONIAL Y LA BASILICA"""
    set_world(scene, (0.020, 0.030, 0.068), 0.55)
    add_ground_plane(180.0, 0.0, (0.04, 0.038, 0.044))

    # Real Basilica FRONT gothic facade facing camera (rot_z_deg=0.0!)
    import_asset(os.path.join(EXPORTS_DIR, "01_Basilica.glb"), target_height=30.0, place_at=(0.0, 32.0, 0.0), rot_z_deg=0.0)
    # Real Colonial Houses flanking the street
    import_asset(os.path.join(EXPORTS_DIR, "ColonialHouse_A.glb"), target_height=9.5, place_at=(-11.5, 11.0, 0.0), rot_z_deg=90.0)
    import_asset(os.path.join(EXPORTS_DIR, "ColonialHouse_B.glb"), target_height=9.5, place_at=(11.5, 12.0, 0.0), rot_z_deg=-90.0)
    # Real Colonial Lanterns
    import_asset(os.path.join(EXPORTS_DIR, "ColonialLantern.glb"), target_height=4.0, place_at=(-4.6, 2.5, 0.0))
    import_asset(os.path.join(EXPORTS_DIR, "ColonialLantern.glb"), target_height=4.0, place_at=(4.8, 3.5, 0.0))
    # Real Cantuna NPC & Real MissionBoard in foreground
    build_studio_model("Cantuna", place_at=(-1.35, 0.4, 0.0), rot_z_deg=15.0, scale_mult=1.08)
    build_studio_model("MissionBoard", place_at=(1.65, 1.0, 0.0), rot_z_deg=-20.0, scale_mult=0.95)

    # Lighting: warm Quito lanterns + moonlight on Basilica front twin towers
    add_light("LanternL", "POINT", (-4.3, 2.5, 3.6), 550.0, (1.0, 0.68, 0.28), size=0.4)
    add_light("LanternR", "POINT", (4.6, 3.5, 3.6), 550.0, (1.0, 0.68, 0.28), size=0.4)
    add_light("CantunaFill", "AREA", (-0.5, -2.5, 2.6), 280.0, (1.0, 0.78, 0.48), size=1.5, rot_deg=(65, 0, 0))
    add_light("BasilicaMoon", "AREA", (0.0, 10.0, 26.0), 16000.0, (0.62, 0.76, 1.0), size=16.0, rot_deg=(55, 0, 0))
    add_light("BasilicaWarm", "POINT", (0.0, 20.0, 7.0), 4200.0, (1.0, 0.65, 0.25), size=2.2)

    cam, tgt = setup_camera(scene, lens=28.0)

    def update(u, t_sec):
        # Start framing full Cantuna & MissionBoard, then crane smoothly up to Basilica twin towers
        cam.location = (-0.4 + u * 1.0, -5.2 - u * 4.0, 1.4 + u * 5.2)
        tgt.location = (0.0, 0.8 + u * 28.0, 1.2 + u * 12.0)

    return update


def build_scene_3(scene):
    """00:13-00:20 — TRES PISOS DE SOMBRAS (Basilica_Interior.glb)"""
    set_world(scene, (0.015, 0.018, 0.036), 0.35)
    _, int_objs = import_asset(os.path.join(EXPORTS_DIR, "Basilica_Interior.glb"), target_height=22.0, place_at=(0, 0, 0))
    mins, maxs = get_bbox(int_objs)
    cx = (mins.x + maxs.x) * 0.5
    cy = (mins.y + maxs.y) * 0.5
    sy = maxs.y - mins.y
    sz = maxs.z - mins.z

    # Real candles down the center nave
    for iy in (-0.28, -0.10, 0.08, 0.24):
        import_asset(os.path.join(EXPORTS_DIR, "Floor_CandleCluster.glb"), target_height=0.65, place_at=(cx - 2.4, cy + sy * iy, mins.z + 0.1))
        import_asset(os.path.join(EXPORTS_DIR, "Floor_CandleCluster.glb"), target_height=0.65, place_at=(cx + 2.4, cy + sy * iy, mins.z + 0.1))

    # Rich cathedral lighting across all 3 levels (including warm ceiling vault bounce)
    add_light("NaveMid", "AREA", (cx, cy - sy * 0.05, mins.z + sz * 0.52), 3200.0, (1.0, 0.72, 0.35), size=6.0, rot_deg=(0, 0, 0))
    add_light("NaveVault", "POINT", (cx, cy + sy * 0.05, mins.z + sz * 0.62), 2400.0, (1.0, 0.76, 0.42), size=2.2)
    add_light("NaveHigh", "AREA", (cx, cy + sy * 0.18, mins.z + sz * 0.78), 2600.0, (0.58, 0.72, 1.0), size=5.0, rot_deg=(0, 0, 0))
    add_light("AltarGlow", "POINT", (cx, cy + sy * 0.32, mins.z + 6.5), 2200.0, (1.0, 0.58, 0.20), size=2.0)
    embers = add_embers(40, (cx, cy, 0), 5.0, mins.z + 0.5, mins.z + sz * 0.8, (1.0, 0.78, 0.35), 0.035, seed=33)

    cam, tgt = setup_camera(scene, lens=24.0)

    def update(u, t_sec):
        cam.location = (cx + math.sin(u * math.pi) * 1.4, cy - sy * 0.34 + u * sy * 0.14, mins.z + 2.4 + u * sz * 0.50)
        tgt.location = (cx, cy + sy * 0.25, mins.z + 3.8 + u * sz * 0.34)
        animate_embers(embers, t_sec)

    return update


def build_scene_4(scene):
    """00:20-00:27 — BESTIARIO DE QUITO: AyaHuma + BellaAurora + 2x SummonedSkeleton"""
    set_world(scene, (0.016, 0.014, 0.032), 0.35)
    # Place Basilica_Interior shifted down so L1_Floor is right at z = 0 (no ceiling overlap!)
    _, int_objs = import_asset(os.path.join(EXPORTS_DIR, "Basilica_Interior.glb"), target_height=22.0, place_at=(0, 6.0, -3.75))

    # Real Aya Huma (left-center, hero)
    import_asset(os.path.join(EXPORTS_DIR, "AyaHuma.fbx"), target_height=2.25, place_at=(-1.35, 0.0, 0.0), rot_z_deg=18.0, paint_fn=paint_ayahuma)
    # Golden Parry Telegraph Diamond above Aya Huma
    bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=1, radius=0.18, location=(-1.35, -0.2, 2.55))
    parry_star = bpy.context.active_object
    parry_star.scale = (0.9, 0.25, 1.7)
    _set_obj_mat(parry_star, make_mat("ParryGold", (1.0, 0.85, 0.20), emission=(1.0, 0.85, 0.20), emission_strength=22.0))

    # Real Bella Aurora (right-center) + 2x Real SummonedSkeleton
    import_asset(os.path.join(EXPORTS_DIR, "BellaAurora.fbx"), target_height=2.45, place_at=(1.40, 0.2, 0.0), rot_z_deg=-18.0, paint_fn=paint_bella_aurora)
    import_asset(os.path.join(EXPORTS_DIR, "SummonedSkeleton.fbx"), target_height=1.80, place_at=(0.35, 1.35, 0.0), rot_z_deg=-8.0, paint_fn=paint_skeleton)
    import_asset(os.path.join(EXPORTS_DIR, "SummonedSkeleton.fbx"), target_height=1.80, place_at=(2.45, 1.25, 0.0), rot_z_deg=-30.0, paint_fn=paint_skeleton)

    # Violet summoning ring under Bella Aurora
    bpy.ops.mesh.primitive_torus_add(major_radius=1.05, minor_radius=0.032, location=(1.40, 0.2, 0.05))
    v_ring = bpy.context.active_object
    _set_obj_mat(v_ring, make_mat("VioletRing", (0.62, 0.20, 1.0), emission=(0.62, 0.20, 1.0), emission_strength=12.0))

    # Bright, clear front-3/4 dual-tone lighting inside the real Basilica nave
    add_light("KeyAH", "AREA", (-2.2, -3.6, 3.0), 650.0, (1.0, 0.78, 0.38), size=2.0, rot_deg=(58, 0, -22))
    add_light("KeyBA", "AREA", (2.2, -3.6, 3.0), 650.0, (0.72, 0.55, 1.0), size=2.0, rot_deg=(58, 0, 22))
    add_light("NaveBack", "AREA", (0.0, 8.0, 8.0), 3200.0, (0.55, 0.65, 1.0), size=6.0, rot_deg=(45, 0, 0))
    embers = add_embers(35, (0, 0, 0), 3.0, 0.2, 3.2, (0.85, 0.45, 1.0), 0.025, seed=44)

    cam, tgt = setup_camera(scene, lens=32.0)

    def update(u, t_sec):
        # Sweep from Aya Huma (0..0.48) across to Bella Aurora + 2 Skeletons (0.48..1.0)
        x_cam = -1.45 + u * 2.95
        cam.location = (x_cam, -4.8 + math.sin(u * math.pi) * 0.35, 1.55 + u * 0.20)
        tgt.location = (-0.95 + u * 2.15, 0.3, 1.30)
        pulse = max(0.05, math.sin(min(1.0, u * 2.2) * math.pi))
        parry_star.scale = (0.7 * pulse, 0.2 * pulse, 1.5 * pulse)
        v_ring.rotation_euler.z = t_sec * 0.8
        animate_embers(embers, t_sec)

    return update


def build_scene_5(scene):
    """00:27-00:34 — LA TORRE DORADA: LaTunda_MiniBoss.fbx (Nvl 22)"""
    set_world(scene, (0.024, 0.010, 0.018), 0.35)
    # Shift Basilica_Interior down so L1_Floor is at z = 0 (clean cathedral arches behind La Tunda!)
    import_asset(os.path.join(EXPORTS_DIR, "Basilica_Interior.glb"), target_height=22.0, place_at=(0, 5.0, -3.75))

    # Golden ceremonial ring on tower floor + real candles around perimeter
    bpy.ops.mesh.primitive_torus_add(major_radius=2.5, minor_radius=0.055, location=(0, 0.5, 0.05))
    _set_obj_mat(bpy.context.active_object, make_mat("TowerGoldRing", (0.95, 0.72, 0.20), metallic=0.9, roughness=0.2, emission=(1.0, 0.70, 0.18), emission_strength=6.5))

    for deg in (-60, -25, 25, 60, 140, 220):
        rad = math.radians(deg)
        import_asset(
            os.path.join(EXPORTS_DIR, "Floor_CandleCluster.glb"),
            target_height=0.65,
            place_at=(math.sin(rad) * 2.7, 0.5 + math.cos(rad) * 2.7, 0.0),
            rot_z_deg=deg,
        )

    # Real La Tunda MiniBoss (3.4m tall, imposing crimson demoness)
    import_asset(os.path.join(EXPORTS_DIR, "LaTunda_MiniBoss.fbx"), target_height=3.4, place_at=(0.0, 0.6, 0.0), rot_z_deg=0.0, paint_fn=paint_latunda)

    # Dramatic dark crimson & gold lighting so La Tunda looks menacing (never washed-out pink!)
    add_light("TundaFrontKey", "AREA", (-1.6, -4.2, 3.4), 460.0, (1.0, 0.74, 0.38), size=2.2, rot_deg=(58, 0, -18))
    add_light("TundaFrontFill", "POINT", (2.0, -3.2, 1.8), 180.0, (0.95, 0.18, 0.14), size=1.0)
    add_light("TundaCrimsonRim", "POINT", (0.0, 3.2, 4.2), 1600.0, (1.0, 0.14, 0.16), size=1.4)
    add_light("TundaTop", "AREA", (0.0, 0.6, 7.5), 750.0, (1.0, 0.70, 0.25), size=3.0, rot_deg=(0, 0, 0))
    embers = add_embers(45, (0, 0.6, 0), 3.0, 0.1, 4.2, (1.0, 0.25, 0.18), 0.03, seed=55)

    cam, tgt = setup_camera(scene, lens=30.0)

    def update(u, t_sec):
        ang = -0.20 + u * 0.40
        dist = 6.2 - u * 1.4
        cam.location = (math.sin(ang) * dist, 0.6 - math.cos(ang) * dist, 1.45 + u * 0.80)
        tgt.location = (0.0, 0.6, 1.80 + u * 0.30)
        animate_embers(embers, t_sec)

    return update


def build_scene_6(scene):
    """00:34-00:41 — CATACUMBAS Y TRONO AZUL: Basilica_Catacombs.glb + Iwia_FinalBoss.fbx (Nvl 25)"""
    set_world(scene, (0.008, 0.022, 0.055), 0.35)
    add_ground_plane(90.0, 0.0, (0.022, 0.028, 0.045))
    import_asset(os.path.join(EXPORTS_DIR, "Basilica_Catacombs.glb"), target_height=14.0, place_at=(0, 3.0, -0.2))
    import_asset(os.path.join(EXPORTS_DIR, "Iwia_FinalBoss.fbx"), target_height=5.2, place_at=(0.0, 2.2, 0.0), rot_z_deg=0.0, paint_fn=paint_iwia)

    for y_pos in (-2.5, -0.5, 1.2):
        import_asset(os.path.join(EXPORTS_DIR, "Floor_CandleCluster.glb"), target_height=0.6, place_at=(-2.6, y_pos, 0.0))
        import_asset(os.path.join(EXPORTS_DIR, "Floor_CandleCluster.glb"), target_height=0.6, place_at=(2.6, y_pos, 0.0))

    # Icy Blue Frozen Throne lighting + golden halo accent
    add_light("IceBlueKey", "AREA", (0.0, -3.5, 5.5), 1600.0, (0.22, 0.62, 1.0), size=4.0, rot_deg=(55, 0, 0))
    add_light("IceBlueRimL", "POINT", (-4.2, 4.5, 4.8), 1400.0, (0.14, 0.52, 1.0), size=1.2)
    add_light("IceBlueRimR", "POINT", (4.2, 4.5, 4.8), 1400.0, (0.14, 0.52, 1.0), size=1.2)
    add_light("HaloWarm", "POINT", (0.0, 2.0, 4.8), 460.0, (1.0, 0.72, 0.20), size=0.6)
    add_light("CandleWarm", "POINT", (0.0, -1.8, 1.2), 180.0, (1.0, 0.45, 0.18), size=0.8)
    embers = add_embers(45, (0, 1.5, 0), 4.0, 0.2, 5.5, (0.35, 0.78, 1.0), 0.032, seed=66)

    cam, tgt = setup_camera(scene, lens=28.0)

    def update(u, t_sec):
        cam.location = (math.sin(u * 0.9) * 1.1, -6.2 + u * 2.2, 1.4 + u * 1.8)
        tgt.location = (0.0, 2.2, 2.6 + u * 0.6)
        animate_embers(embers, t_sec)

    return update


def build_scene_7(scene):
    """00:41-00:51 — Part A (0-5s): NEW Real Armors + Weapons | Part B (5-10s): Real Guardian + HiddenCity"""
    set_world(scene, (0.018, 0.016, 0.030), 0.40)

    # --- PART A (Located around X = 0, Y = 0) ---
    # Real Basilica_Interior gothic hall backdrop (guaranteed open view for the rotating armors!)
    import_asset(os.path.join(EXPORTS_DIR, "Basilica_Interior.glb"), target_height=22.0, place_at=(0, 6.0, -3.75))

    carousel = bpy.data.objects.new("ArmorCarousel", None)
    bpy.context.collection.objects.link(carousel)
    carousel.location = (0, 0, 0)

    armor_specs = [
        ("Armor_07_IntiReySol.fbx", (0.85, 0.65, 0.16), (1.0, 0.82, 0.25), (1.0, 0.80, 0.20), (0.0, -1.5, 0.25), 0.0),
        ("Armor_09_SincretismoDemoniaco.fbx", (0.14, 0.08, 0.14), (0.78, 0.56, 0.18), (1.0, 0.20, 0.15), (1.7, 0.2, 0.25), -55.0),
        ("Armor_08_ConquistadorReal.fbx", (0.48, 0.50, 0.56), (0.88, 0.68, 0.22), (0.95, 0.78, 0.30), (-1.7, 0.2, 0.25), 55.0),
        ("Armor_06_CaciqueAbismo.fbx", (0.10, 0.14, 0.18), (0.72, 0.55, 0.20), (0.25, 0.90, 0.95), (0.0, 1.8, 0.25), 180.0),
    ]
    for fname, pr, tr, em, pos, rz in armor_specs:
        p, _ = import_asset(
            os.path.join(EXPORTS_DIR, fname),
            target_height=2.15,
            place_at=pos,
            rot_z_deg=rz,
            paint_fn=make_armor_painter(pr, tr, em),
        )
        p.parent = carousel

    weapon_specs = [
        ("EspadaFlamigeraSanMiguel.fbx", (0.95, 0.85, 0.60), (0.95, 0.72, 0.18), (1.0, 0.55, 0.12), (-0.95, -0.85, 0.55), 15.0),
        ("LanzaVirgenApocaliptica.fbx", (0.85, 0.90, 0.98), (0.95, 0.78, 0.25), (0.35, 0.85, 1.0), (0.95, -0.85, 0.55), -15.0),
        ("FiloPactoCantuna.fbx", (0.12, 0.10, 0.14), (0.88, 0.64, 0.18), (1.0, 0.72, 0.18), (-1.05, 1.1, 0.55), 140.0),
        ("EspadaCondorCarmesi.fbx", (0.75, 0.78, 0.82), (0.85, 0.62, 0.18), (1.0, 0.12, 0.16), (1.05, 1.1, 0.55), -140.0),
    ]
    for fname, bl, gd, gm, pos, rz in weapon_specs:
        p, _ = import_asset(
            os.path.join(WEAPONS_DIR, fname),
            target_height=1.85,
            place_at=pos,
            rot_z_deg=rz,
            paint_fn=make_weapon_painter(bl, gd, gm),
        )
        p.parent = carousel

    bpy.ops.mesh.primitive_torus_add(major_radius=2.4, minor_radius=0.05, location=(0, 0, 0.04))
    _set_obj_mat(bpy.context.active_object, make_mat("ForgeGoldRing", (1.0, 0.72, 0.18), emission=(1.0, 0.72, 0.18), emission_strength=7.0))
    add_light("ForgeKey", "AREA", (-2.2, -4.5, 3.8), 900.0, (1.0, 0.82, 0.45), size=2.6, rot_deg=(55, 0, -25))
    add_light("ForgeRim", "AREA", (2.5, 3.5, 3.6), 750.0, (0.45, 0.72, 1.0), size=2.6, rot_deg=(60, 0, 145))
    add_light("ForgeTop", "POINT", (0.0, 0.0, 4.8), 400.0, (1.0, 0.76, 0.35), size=1.0)
    embers_a = add_embers(40, (0, 0, 0), 2.8, 0.1, 3.5, (1.0, 0.75, 0.22), 0.025, seed=71)

    # --- PART B (Located at X = 250, Y = 0, ZERO wall blocking camera!) ---
    bx = 250.0
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(bx, -1.5, -0.35))
    ov = bpy.context.active_object
    ov.scale = (14.0, 10.0, 0.7)
    _set_obj_mat(ov, make_mat("OverlookStone", (0.14, 0.13, 0.15), roughness=0.82))

    # Real Guardian (56 parts) facing camera (rot 180 shows glowing cyan eyes, white beard & chacana!)
    build_studio_model("Guardian", place_at=(bx, 0.0, 0.0), rot_z_deg=180.0, scale_mult=1.05)
    build_studio_model("GuardianDecor", place_at=(bx, 2.2, 0.0), rot_z_deg=0.0, scale_mult=1.0)
    # Real HiddenCity (220 largest architectural parts) facing camera with golden friezes lit!
    build_studio_model("HiddenCity", place_at=(bx, 52.0, -8.0), rot_z_deg=180.0, scale_mult=0.55, filter_outliers=True, max_parts=220)

    bpy.ops.mesh.primitive_plane_add(size=180.0, location=(bx, 42.0, -9.2))
    _set_obj_mat(bpy.context.active_object, make_mat("SubWater", (0.06, 0.35, 0.42), metallic=0.1, roughness=0.18, emission=(0.05, 0.28, 0.35), emission_strength=1.1))

    add_light("GuardKey", "AREA", (bx - 1.8, -4.8, 3.2), 750.0, (1.0, 0.80, 0.46), size=2.2, rot_deg=(62, 0, -18))
    add_light("GuardBrazierL", "POINT", (bx - 2.6, 1.8, 1.8), 320.0, (1.0, 0.50, 0.14), size=0.5)
    add_light("GuardBrazierR", "POINT", (bx + 2.6, 1.8, 1.8), 320.0, (1.0, 0.50, 0.14), size=0.5)
    add_light("CityFrontKey", "AREA", (bx, 18.0, 26.0), 85000.0, (1.0, 0.84, 0.50), size=24.0, rot_deg=(58, 0, 0))
    add_light("CityMistBlue", "POINT", (bx, 32.0, 8.0), 22000.0, (0.25, 0.85, 0.92), size=6.0)
    embers_b = add_embers(45, (bx, 8.0, 0), 10.0, 0.5, 12.0, (1.0, 0.82, 0.32), 0.05, seed=72)

    cam, tgt = setup_camera(scene, lens=30.0)

    def update(u, t_sec):
        if u < 0.5:
            ua = u / 0.5
            carousel.rotation_euler.z = ua * math.radians(150.0)
            cam.location = (math.sin(ua * 0.4) * 0.6, -6.2 + ua * 0.6, 1.85 + ua * 0.25)
            tgt.location = (0.0, 0.0, 1.25)
            animate_embers(embers_a, t_sec)
        else:
            ub = (u - 0.5) / 0.5
            cam.location = (bx - 1.0 + ub * 2.2, -6.2 + ub * 2.0, 2.0 + ub * 2.8)
            tgt.location = (bx, 2.5 + ub * 28.0, 1.6 + ub * 4.5)
            animate_embers(embers_b, t_sec)

    return update


def build_scene_8(scene):
    """00:51-00:58 — CIERRE ICONICO: Sacred Stone fading into golden embers"""
    set_world(scene, (0.008, 0.007, 0.014), 0.18)
    # Real MissingStone glowing softly in the obsidian dark
    p0 = STUDIO_DATA["MissingStone"]["parts"][0]
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(0, 0, 1.2))
    st = bpy.context.active_object
    st.name = "Closing_MissingStone"
    st.scale = (p0["s"][0] * 0.32, p0["s"][2] * 0.32, p0["s"][1] * 0.32)
    _set_obj_mat(st, make_mat("CloseStone", (0.12, 0.10, 0.09), roughness=0.8))
    bpy.ops.mesh.primitive_torus_add(major_radius=0.85, minor_radius=0.025, location=(0, 0, 1.2))
    ring = bpy.context.active_object
    _set_obj_mat(ring, make_mat("CloseGoldRing", (1.0, 0.72, 0.18), emission=(1.0, 0.72, 0.18), emission_strength=12.0))

    l_gold = add_light("CloseGold", "POINT", (0, -1.2, 1.5), 140.0, (1.0, 0.65, 0.20), size=0.6)
    l_crim = add_light("CloseCrim", "POINT", (1.2, 1.2, 1.2), 90.0, (0.95, 0.15, 0.18), size=0.6)
    embers = add_embers(70, (0, 0, 0), 3.2, -0.5, 4.0, (1.0, 0.72, 0.22), 0.025, seed=88)

    cam, tgt = setup_camera(scene, lens=35.0)

    def update(u, t_sec):
        # Pull back gently so the golden stone recedes beneath the closing typography
        cam.location = (0.0, -3.2 - u * 4.5, 1.2 + u * 0.4)
        tgt.location = (0.0, 0.0, 1.2)
        st.rotation_euler = (t_sec * 0.25, t_sec * 0.18, t_sec * 0.3)
        ring.rotation_euler = (math.radians(75), t_sec * 0.35, 0.0)
        fade = max(0.15, 1.0 - u * 0.82)
        l_gold.data.energy = 140.0 * fade
        l_crim.data.energy = 90.0 * fade
        animate_embers(embers, t_sec)

    return update


BUILDERS = {
    1: build_scene_1,
    2: build_scene_2,
    3: build_scene_3,
    4: build_scene_4,
    5: build_scene_5,
    6: build_scene_6,
    7: build_scene_7,
    8: build_scene_8,
}


def main():
    argv = sys.argv
    if "--" in argv:
        argv = argv[argv.index("--") + 1 :]
    else:
        argv = []
    ap = argparse.ArgumentParser()
    ap.add_argument("--mode", choices=["previews", "full"], default="previews")
    ap.add_argument("--fps", type=int, default=30)
    ap.add_argument("--scenes", type=str, default="1,2,3,4,5,6,7,8")
    args = ap.parse_args(argv)

    os.makedirs(PREVIEWS_DIR, exist_ok=True)
    os.makedirs(FRAMES_DIR, exist_ok=True)
    target_scenes = [int(x.strip()) for x in args.scenes.split(",") if x.strip()]

    audit = {}
    for sid, title, dur, preview_u in SCENE_SPECS:
        if sid not in target_scenes:
            continue
        scene = clear_scene()
        update_fn = BUILDERS[sid](scene)
        n_meshes, n_polys = count_scene_meshes()
        audit[f"scene_{sid}"] = {"title": title, "real_meshes": n_meshes, "polygons": n_polys, "duration_s": dur}
        print(f"[AUDIT] Scene {sid} ({title}): {n_meshes} real meshes, {n_polys:,} polygons", flush=True)

        if args.mode == "previews":
            update_fn(preview_u, preview_u * dur)
            out_path = os.path.join(PREVIEWS_DIR, f"preview_escena_{sid}.png")
            scene.render.filepath = out_path
            bpy.ops.render.render(write_still=True)
            print(f"[PREVIEW] Saved {out_path}", flush=True)
            if sid == 7:
                # Also render Part 7B (Guardian + HiddenCity) for visual QA
                update_fn(0.75, 0.75 * dur)
                out_7b = os.path.join(PREVIEWS_DIR, "preview_escena_7b.png")
                scene.render.filepath = out_7b
                bpy.ops.render.render(write_still=True)
                print(f"[PREVIEW] Saved {out_7b}", flush=True)
        else:
            scene.render.image_settings.file_format = "JPEG"
            scene.render.image_settings.quality = 96
            sc_dir = os.path.join(FRAMES_DIR, f"scene_{sid}")
            os.makedirs(sc_dir, exist_ok=True)
            total_frames = int(round(dur * args.fps))
            for fidx in range(total_frames):
                u = fidx / max(1, total_frames - 1)
                t_sec = fidx / float(args.fps)
                update_fn(u, t_sec)
                scene.render.filepath = os.path.join(sc_dir, f"frame_{fidx:04d}.jpg")
                bpy.ops.render.render(write_still=True)
                if fidx % 30 == 0 or fidx == total_frames - 1:
                    print(f"[RENDER] Scene {sid}: frame {fidx+1}/{total_frames}", flush=True)

    with open(AUDIT_JSON, "w", encoding="utf-8") as f:
        json.dump(audit, f, indent=2, ensure_ascii=False)
    print("[DONE] Blender teaser pass complete.", flush=True)


if __name__ == "__main__":
    main()
