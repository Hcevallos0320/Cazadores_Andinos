"""
roblox_utils.py — Utilidades reutilizables del pipeline Blender 5.3 (bpy) -> Roblox Studio.
INCLUYE REGLA ANTIBLANCO PARA ROBLOX:
  - Genera texturas de imagen reales 256x256 (.png empacadas en el .glb con bpy.data.images.new + img.pack())
    con variación sutil de tono/grano por píxel (CERO nodos procedurales conectados al shader final).
  - Aplica UV Unwrap automático (smart_project / box projection en bmesh) a cada malla.
  - Conecta ShaderNodeTexImage -> Principled BSDF Base Color para que Roblox importe SurfaceAppearance
    con color real y NUNCA blanco plano.
"""

from __future__ import annotations

import hashlib
import math
import random
from pathlib import Path
from typing import Iterable, Sequence

import bmesh
import bpy
from mathutils import Vector

# Constantes de escala y límites Roblox
STUD_TO_M: float = 0.28
M_TO_STUD: float = 1.0 / STUD_TO_M
MAX_ROBLOX_TRIS: int = 10000

REPO_ROOT: Path = Path(__file__).resolve().parents[2]
EXPORTS_DIR: Path = REPO_ROOT / "assets" / "exports"
PREVIEWS_DIR: Path = REPO_ROOT / "assets" / "previews"


def ensure_output_dirs() -> None:
    EXPORTS_DIR.mkdir(parents=True, exist_ok=True)
    PREVIEWS_DIR.mkdir(parents=True, exist_ok=True)


def clear_scene() -> None:
    """Limpia por completo la escena y bloques de datos huérfanos."""
    bpy.ops.wm.read_factory_settings(use_empty=True)


def hex_to_srgb(hex_str: str) -> tuple[float, float, float]:
    """Convierte '#RRGGBB' a tupla sRGB en rango [0.0, 1.0]."""
    h = hex_str.lstrip("#")
    return (
        int(h[0:2], 16) / 255.0,
        int(h[2:4], 16) / 255.0,
        int(h[4:6], 16) / 255.0,
    )


def create_packed_texture_image(
    name: str,
    base_srgb: tuple[float, float, float],
    size: int = 256,
    grain: float = 0.055,
    streak_y: float = 0.025,
) -> bpy.types.Image:
    """
    Genera una imagen PNG real de 256x256 en memoria con variación sutil de grano/tono
    en sRGB y la empaca (`img.pack()`) para que viaje embebida dentro del .glb hacia Roblox.
    """
    img_name = f"Tex_{name}"
    if img_name in bpy.data.images:
        return bpy.data.images[img_name]

    img = bpy.data.images.new(name=img_name, width=size, height=size, alpha=False)
    img.colorspace_settings.name = "sRGB"
    img.file_format = "PNG"

    seed = int(hashlib.md5(name.encode("utf-8")).hexdigest()[:8], 16)
    rng = random.Random(seed)

    br, bg, bb = base_srgb
    pixels = [0.0] * (size * size * 4)

    # Precalcular sutiles bandas horizontales/verticales para simular veta de piedra/tela/metal
    col_var = [rng.uniform(-streak_y, streak_y) for _ in range(size)]
    row_var = [rng.uniform(-streak_y * 0.7, streak_y * 0.7) for _ in range(size)]

    idx = 0
    for y in range(size):
        rv = row_var[y]
        for x in range(size):
            n = rng.uniform(-grain, grain) + col_var[x] + rv
            r = min(1.0, max(0.0, br + n))
            g = min(1.0, max(0.0, bg + n * 0.96))
            b = min(1.0, max(0.0, bb + n * 0.92))
            pixels[idx] = r
            pixels[idx + 1] = g
            pixels[idx + 2] = b
            pixels[idx + 3] = 1.0
            idx += 4

    img.pixels.foreach_set(pixels)
    img.pack()
    return img


def create_pbr_material(
    name: str,
    base_color: tuple[float, float, float, float] | tuple[float, float, float] | str,
    metallic: float = 0.0,
    roughness: float = 0.5,
    emission_color: tuple[float, float, float, float] | tuple[float, float, float] | str | None = None,
    emission_strength: float = 0.0,
    alpha: float = 1.0,
    transmission: float = 0.0,
    coat_weight: float = 0.0,
    specular_ior_level: float = 0.5,
    grain: float = 0.05,
    use_packed_texture: bool = True,
) -> bpy.types.Material:
    """
    Crea un material Principled BSDF compatible con exportación .glb para Roblox Studio.
    Conecta siempre una textura PNG real empacada (256x256) al Base Color (y Emission si aplica)
    para evitar que los modelos aparezcan blancos en Roblox.
    """
    if name in bpy.data.materials:
        return bpy.data.materials[name]

    mat = bpy.data.materials.new(name=name)
    nt = mat.node_tree
    nt.nodes.clear()

    out_node = nt.nodes.new("ShaderNodeOutputMaterial")
    out_node.location = (400, 0)
    bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
    bsdf.location = (100, 0)
    nt.links.new(bsdf.outputs["BSDF"], out_node.inputs["Surface"])

    if isinstance(base_color, str):
        srgb = hex_to_srgb(base_color)
    else:
        srgb = (float(base_color[0]), float(base_color[1]), float(base_color[2]))

    if use_packed_texture:
        tex_img = create_packed_texture_image(name, srgb, size=256, grain=grain)
        tex_node = nt.nodes.new("ShaderNodeTexImage")
        tex_node.location = (-260, 120)
        tex_node.image = tex_img
        nt.links.new(tex_node.outputs["Color"], bsdf.inputs["Base Color"])
    else:
        bsdf.inputs["Base Color"].default_value = (srgb[0], srgb[1], srgb[2], 1.0)

    bsdf.inputs["Metallic"].default_value = float(metallic)
    bsdf.inputs["Roughness"].default_value = float(roughness)

    if "Specular IOR Level" in bsdf.inputs:
        bsdf.inputs["Specular IOR Level"].default_value = float(specular_ior_level)
    if "Alpha" in bsdf.inputs:
        bsdf.inputs["Alpha"].default_value = float(alpha)
    if "Transmission Weight" in bsdf.inputs and transmission > 0.0:
        bsdf.inputs["Transmission Weight"].default_value = float(transmission)
    if "Coat Weight" in bsdf.inputs and coat_weight > 0.0:
        bsdf.inputs["Coat Weight"].default_value = float(coat_weight)

    if emission_color is not None and emission_strength > 0.0:
        if isinstance(emission_color, str):
            em_srgb = hex_to_srgb(emission_color)
        else:
            em_srgb = (float(emission_color[0]), float(emission_color[1]), float(emission_color[2]))

        if "Emission Color" in bsdf.inputs:
            if use_packed_texture:
                em_img = create_packed_texture_image(f"{name}_Emissive", em_srgb, size=128, grain=grain * 0.4)
                em_node = nt.nodes.new("ShaderNodeTexImage")
                em_node.location = (-260, -180)
                em_node.image = em_img
                nt.links.new(em_node.outputs["Color"], bsdf.inputs["Emission Color"])
            else:
                bsdf.inputs["Emission Color"].default_value = (em_srgb[0], em_srgb[1], em_srgb[2], 1.0)
        if "Emission Strength" in bsdf.inputs:
            bsdf.inputs["Emission Strength"].default_value = float(emission_strength)

    return mat


def ensure_box_uvs(obj: bpy.types.Object, uv_scale: float = 0.5) -> None:
    """
    Aplica proyección UV cúbica limpia directamente en bmesh (sin depender de contexto de Viewport),
    garantizando que cada cara tenga UVs válidas para las texturas PNG empacadas en .glb.
    """
    if obj.type != "MESH" or obj.data is None:
        return
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    uv_layer = bm.loops.layers.uv.verify()

    for face in bm.faces:
        n = face.normal
        ax, ay, az = abs(n.x), abs(n.y), abs(n.z)
        for loop in face.loops:
            co = loop.vert.co
            if az >= ax and az >= ay:
                u, v = co.x * uv_scale, co.y * uv_scale
            elif ax >= ay and ax >= az:
                u, v = co.y * uv_scale, co.z * uv_scale
            else:
                u, v = co.x * uv_scale, co.z * uv_scale
            loop[uv_layer].uv = (u, v)

    bm.to_mesh(obj.data)
    bm.free()
    obj.data.update()


def link_object(obj: bpy.types.Object, collection: bpy.types.Collection | None = None) -> bpy.types.Object:
    target_col = collection or bpy.context.scene.collection
    if obj.name not in target_col.objects:
        target_col.objects.link(obj)
    return obj


def create_mesh_object(name: str, bm: bmesh.types.BMesh, material: bpy.types.Material | None = None) -> bpy.types.Object:
    """Convierte un BMesh en Object, recalcula normales hacia afuera, genera UVs y asigna material."""
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    mesh = bpy.data.meshes.new(name)
    bm.to_mesh(mesh)
    bm.free()

    obj = bpy.data.objects.new(name, mesh)
    link_object(obj)
    if material is not None:
        obj.data.materials.append(material)
    ensure_box_uvs(obj)
    return obj


def add_bevel_modifier(
    obj: bpy.types.Object,
    width: float = 0.008,
    segments: int = 2,
    angle_limit_deg: float = 30.0,
) -> bpy.types.Modifier:
    mod = obj.modifiers.new(name="Bevel", type="BEVEL")
    mod.width = width
    mod.segments = segments
    mod.limit_method = "ANGLE"
    mod.angle_limit = math.radians(angle_limit_deg)
    mod.harden_normals = False
    return mod


def add_solidify_modifier(obj: bpy.types.Object, thickness: float = 0.015, offset: float = 0.0) -> bpy.types.Modifier:
    mod = obj.modifiers.new(name="Solidify", type="SOLIDIFY")
    mod.thickness = thickness
    mod.offset = offset
    return mod


def add_subsurf_modifier(obj: bpy.types.Object, levels: int = 1) -> bpy.types.Modifier:
    mod = obj.modifiers.new(name="Subsurf", type="SUBSURF")
    mod.levels = levels
    mod.render_levels = levels
    return mod


def set_smooth_shading(obj: bpy.types.Object, smooth: bool = True) -> None:
    if obj.type != "MESH" or obj.data is None:
        return
    mesh = obj.data
    values = [smooth] * len(mesh.polygons)
    if values:
        mesh.polygons.foreach_set("use_smooth", values)
    mesh.update()


def apply_all_modifiers(obj: bpy.types.Object) -> None:
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj
    for mod in list(obj.modifiers):
        bpy.ops.object.modifier_apply(modifier=mod.name)


def recalculate_normals_outside(obj: bpy.types.Object) -> None:
    if obj.type != "MESH" or obj.data is None:
        return
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(obj.data)
    bm.free()
    obj.data.update()


def compute_world_bounds(objs: Sequence[bpy.types.Object]) -> tuple[Vector, Vector]:
    """Devuelve (min_corner, max_corner) en coordenadas globales."""
    depsgraph = bpy.context.evaluated_depsgraph_get()
    min_v = Vector((float("inf"), float("inf"), float("inf")))
    max_v = Vector((float("-inf"), float("-inf"), float("-inf")))

    for obj in objs:
        if obj.type != "MESH":
            continue
        eval_obj = obj.evaluated_get(depsgraph)
        for corner in eval_obj.bound_box:
            wc = eval_obj.matrix_world @ Vector(corner)
            min_v.x = min(min_v.x, wc.x)
            min_v.y = min(min_v.y, wc.y)
            min_v.z = min(min_v.z, wc.z)
            max_v.x = max(max_v.x, wc.x)
            max_v.y = max(max_v.y, wc.y)
            max_v.z = max(max_v.z, wc.z)

    return min_v, max_v


def count_triangles(objs: Iterable[bpy.types.Object]) -> int:
    depsgraph = bpy.context.evaluated_depsgraph_get()
    total = 0
    for obj in objs:
        if obj.type != "MESH":
            continue
        eval_obj = obj.evaluated_get(depsgraph)
        mesh = eval_obj.to_mesh()
        mesh.calc_loop_triangles()
        total += len(mesh.loop_triangles)
        eval_obj.to_mesh_clear()
    return total


def validate_roblox_mesh(objs: Sequence[bpy.types.Object], max_tris: int = MAX_ROBLOX_TRIS) -> dict:
    tris = count_triangles(objs)
    min_v, max_v = compute_world_bounds(objs)
    size_m = max_v - min_v
    size_studs = size_m * M_TO_STUD
    passed = 0 < tris < max_tris

    return {
        "triangles": tris,
        "max_triangles": max_tris,
        "dimensions_m": (round(size_m.x, 3), round(size_m.y, 3), round(size_m.z, 3)),
        "dimensions_studs": (round(size_studs.x, 2), round(size_studs.y, 2), round(size_studs.z, 2)),
        "min_z_m": round(min_v.z, 4),
        "passed": passed,
    }


def export_glb(objs: Sequence[bpy.types.Object], filename: str) -> Path:
    """Exporta los objetos seleccionados en formato .glb con UVs y texturas PNG embebidas."""
    ensure_output_dirs()
    for obj in objs:
        if obj.type == "MESH":
            ensure_box_uvs(obj)
            recalculate_normals_outside(obj)

    out_path = EXPORTS_DIR / (filename if filename.endswith(".glb") else f"{filename}.glb")

    bpy.ops.object.select_all(action="DESELECT")
    for obj in objs:
        obj.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]

    bpy.ops.export_scene.gltf(
        filepath=str(out_path),
        export_format="GLB",
        use_selection=True,
        export_apply=True,
        export_yup=True,
        export_materials="EXPORT",
        export_image_format="AUTO",
    )
    return out_path


def _point_camera_at(cam_obj: bpy.types.Object, target: Vector) -> None:
    direction = target - cam_obj.location
    rot_quat = direction.to_track_quat("-Z", "Y")
    cam_obj.rotation_euler = rot_quat.to_euler()


def _combine_side_by_side(img_left_path: Path, img_right_path: Path, out_path: Path) -> None:
    """Combina dos PNG de igual altura lado a lado usando bpy.data.images (sin Pillow)."""
    img_l = bpy.data.images.load(str(img_left_path))
    img_r = bpy.data.images.load(str(img_right_path))
    w, h = img_l.size[0], img_l.size[1]
    out_w = w * 2

    px_l = list(img_l.pixels[:])
    px_r = list(img_r.pixels[:])
    combined = [0.0] * (out_w * h * 4)

    row_floats = w * 4
    out_row_floats = out_w * 4
    for y in range(h):
        src_start = y * row_floats
        dst_start = y * out_row_floats
        combined[dst_start : dst_start + row_floats] = px_l[src_start : src_start + row_floats]
        combined[dst_start + row_floats : dst_start + out_row_floats] = px_r[src_start : src_start + row_floats]

    out_img = bpy.data.images.new("PreviewCombined", width=out_w, height=h, alpha=True)
    out_img.pixels.foreach_set(combined)
    out_img.filepath_raw = str(out_path)
    out_img.file_format = "PNG"
    out_img.save()

    bpy.data.images.remove(img_l)
    bpy.data.images.remove(img_r)
    bpy.data.images.remove(out_img)


def render_studio_previews(
    target_objs: Sequence[bpy.types.Object],
    asset_name: str,
    resolution: tuple[int, int] = (768, 1024),
) -> dict[str, Path]:
    """Renderiza 2 vistas en EEVEE (isométrica 3/4 + lateral) y genera `<asset_name>_preview.png`."""
    ensure_output_dirs()
    scene = bpy.context.scene
    avail_engines = [e.identifier for e in bpy.types.RenderSettings.bl_rna.properties["engine"].enum_items]
    scene.render.engine = "BLENDER_EEVEE" if "BLENDER_EEVEE" in avail_engines else avail_engines[0]
    scene.render.resolution_x = resolution[0]
    scene.render.resolution_y = resolution[1]
    scene.render.resolution_percentage = 100
    scene.render.image_settings.file_format = "PNG"
    scene.view_settings.view_transform = "AgX" if "AgX" in [i.identifier for i in scene.view_settings.bl_rna.properties["view_transform"].enum_items] else "Filmic"
    scene.view_settings.exposure = 0.25

    world = bpy.data.worlds.new("StudioPreviewWorld")
    scene.world = world
    bg = world.node_tree.nodes.get("Background")
    if bg:
        bg.inputs["Color"].default_value = (0.055, 0.06, 0.075, 1.0)
        bg.inputs["Strength"].default_value = 0.7

    min_v, max_v = compute_world_bounds(target_objs)
    center = (min_v + max_v) * 0.5
    size = max_v - min_v
    radius = max(size.x, size.y, size.z) * 0.5
    dist = max(radius * 2.55, 1.2)

    temp_objs: list[bpy.types.Object] = []

    bm_floor = bmesh.new()
    bmesh.ops.create_circle(bm_floor, cap_ends=True, radius=max(radius * 3.5, 2.5), segments=48)
    floor_mat = create_pbr_material("StudioFloorMat", "#1C1D22", metallic=0.0, roughness=0.75, use_packed_texture=False)
    floor_obj = create_mesh_object("StudioFloor", bm_floor, floor_mat)
    floor_obj.location = (center.x, center.y, min_v.z - 0.002)
    temp_objs.append(floor_obj)

    def add_area_light(l_name: str, loc: Vector, energy: float, color: tuple[float, float, float], l_size: float) -> bpy.types.Object:
        ldata = bpy.data.lights.new(name=l_name, type="AREA")
        ldata.energy = energy
        ldata.color = color
        ldata.size = l_size
        lobj = bpy.data.objects.new(name=l_name, object_data=ldata)
        lobj.location = loc
        link_object(lobj)
        _point_camera_at(lobj, center)
        temp_objs.append(lobj)
        return lobj

    scale_e = max(dist * dist * 16.0, 80.0)
    add_area_light("StudioKey", center + Vector((dist * 0.85, -dist * 0.95, dist * 0.65)), scale_e * 1.4, (1.0, 0.94, 0.86), radius * 1.1)
    add_area_light("StudioFill", center + Vector((-dist * 1.0, -dist * 0.55, dist * 0.35)), scale_e * 0.6, (0.72, 0.84, 1.0), radius * 1.5)
    add_area_light("StudioRim", center + Vector((-dist * 0.4, dist * 1.05, dist * 0.75)), scale_e * 1.15, (0.95, 0.96, 1.0), radius * 0.9)

    cam_data = bpy.data.cameras.new("StudioCamera")
    cam_data.lens = 50.0
    cam_obj = bpy.data.objects.new("StudioCamera", cam_data)
    link_object(cam_obj)
    scene.camera = cam_obj
    temp_objs.append(cam_obj)

    iso_path = PREVIEWS_DIR / f"{asset_name}_iso.png"
    side_path = PREVIEWS_DIR / f"{asset_name}_side.png"
    combined_path = PREVIEWS_DIR / f"{asset_name}_preview.png"

    cam_obj.location = center + Vector((dist * 0.82, -dist * 0.88, dist * 0.32))
    _point_camera_at(cam_obj, center)
    scene.render.filepath = str(iso_path)
    bpy.ops.render.render(write_still=True)

    cam_obj.location = center + Vector((0.0, -dist * 1.18, size.z * 0.04))
    _point_camera_at(cam_obj, center)
    scene.render.filepath = str(side_path)
    bpy.ops.render.render(write_still=True)

    _combine_side_by_side(iso_path, side_path, combined_path)

    for obj in temp_objs:
        bpy.data.objects.remove(obj, do_unlink=True)

    return {
        "iso": iso_path,
        "side": side_path,
        "preview": combined_path,
    }
