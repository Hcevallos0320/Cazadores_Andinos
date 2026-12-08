"""
build_colonial_houses.py — 2 Módulos de Casas Coloniales Quiteñas (sin interiores) en Blender 5.3.0.
Regla Anti-Blanco aplicada vía roblox_utils.py (texturas PNG 256x256 empacadas + box UVs).
Dimensiones modulares exactas: 12.0 m ancho x 7.0 m fondo x 10.5 m alto (~42.8 x 25.0 x 37.5 studs),
pivote base en Z = 0, < 9.000 triángulos por sub-objeto:
  - assets/exports/ColonialHouse_A.glb (Portales de piedra + balcón corrido de madera tallada)
  - assets/exports/ColonialHouse_B.glb (Rejas coloniales + 2 balcones de hierro forjado y bronce)
Render Auto-QA:
  - assets/previews/colonial_houses_lineup.png (A y B pegadas lado a lado validando encaje sin huecos)
"""

from __future__ import annotations

import json
import math
import sys
from pathlib import Path
from typing import Sequence

import bmesh
import bpy
from mathutils import Matrix, Vector

SCRIPT_DIR = Path(__file__).resolve().parent
if str(SCRIPT_DIR) not in sys.path:
    sys.path.insert(0, str(SCRIPT_DIR))

import roblox_utils as ru

MOD_W = 12.0     # X: [-6.0, +6.0] exacto para encajar A-B-A-B sin huecos
MOD_D = 7.0      # Y: [-3.5, +3.5]; Fachada frontal en Y = -3.5
GROUND_H = 4.2   # Planta baja: 0.0 -> 4.2 m
UPPER_H = 4.2    # Planta alta: 4.2 -> 8.4 m
WALL_TOP = GROUND_H + UPPER_H  # 8.4 m
ROOF_PEAK = 10.5 # Altura total exacta: 10.5 m


class MultiMatMesh:
    def __init__(self, name: str) -> None:
        self.name = name
        self.bm = bmesh.new()
        self.materials: list[bpy.types.Material] = []
        self._idx: dict[str, int] = {}

    def mat_idx(self, mat: bpy.types.Material) -> int:
        if mat.name not in self._idx:
            self._idx[mat.name] = len(self.materials)
            self.materials.append(mat)
        return self._idx[mat.name]

    def _assign(self, faces: Sequence[bmesh.types.BMFace], mat: bpy.types.Material) -> None:
        idx = self.mat_idx(mat)
        for f in faces:
            f.material_index = idx

    def add_box(
        self,
        center: tuple[float, float, float],
        size: tuple[float, float, float],
        mat: bpy.types.Material,
        rot_euler: tuple[float, float, float] = (0.0, 0.0, 0.0),
    ) -> None:
        ms = Matrix.Diagonal((size[0], size[1], size[2], 1.0))
        mr = (
            Matrix.Rotation(rot_euler[2], 4, "Z")
            @ Matrix.Rotation(rot_euler[1], 4, "Y")
            @ Matrix.Rotation(rot_euler[0], 4, "X")
        )
        mt = Matrix.Translation(Vector(center))
        res = bmesh.ops.create_cube(self.bm, size=1.0, matrix=mt @ mr @ ms)
        verts = set(res["verts"])
        faces = [f for f in self.bm.faces if all(v in verts for v in f.verts)]
        self._assign(faces, mat)

    def add_cylinder(
        self,
        center: tuple[float, float, float],
        r_bot: float,
        r_top: float,
        h: float,
        seg: int,
        mat: bpy.types.Material,
        rot_euler: tuple[float, float, float] = (0.0, 0.0, 0.0),
    ) -> None:
        mr = (
            Matrix.Rotation(rot_euler[2], 4, "Z")
            @ Matrix.Rotation(rot_euler[1], 4, "Y")
            @ Matrix.Rotation(rot_euler[0], 4, "X")
        )
        mt = Matrix.Translation(Vector(center))
        res = bmesh.ops.create_cone(
            self.bm, cap_ends=True, cap_tris=False, segments=seg,
            radius1=r_bot, radius2=r_top, depth=h, matrix=mt @ mr,
        )
        verts = set(res["verts"])
        faces = [f for f in self.bm.faces if all(v in verts for v in f.verts)]
        self._assign(faces, mat)

    def add_arch_relief(
        self,
        x_center: float,
        y_front: float,
        z_base: float,
        span_w: float,
        jamb_h: float,
        arch_r: float,
        thick: float,
        depth: float,
        mat: bpy.types.Material,
    ) -> None:
        """Arco colonial de piedra en relieve con jambas y dovelas semicirculares."""
        hw = span_w * 0.5
        # Jambas verticales
        for side in (-1.0, 1.0):
            self.add_box((x_center + side * (hw + thick * 0.5), y_front - depth * 0.5, z_base + jamb_h * 0.5), (thick, depth, jamb_h), mat)
            self.add_box((x_center + side * (hw + thick * 0.5), y_front - depth * 0.5 - 0.04, z_base + jamb_h), (thick + 0.14, depth + 0.08, 0.20), mat)
        # Dovelas del arco semicircular (9 segmentos)
        segs = 9
        for i in range(segs):
            a0 = math.pi * (i / segs)
            a1 = math.pi * ((i + 1) / segs)
            am = (a0 + a1) * 0.5
            seg_len = (arch_r + thick * 0.5) * (a1 - a0) + 0.06
            ax = x_center - math.cos(am) * (arch_r + thick * 0.5)
            az = z_base + jamb_h + math.sin(am) * (arch_r + thick * 0.5)
            self.add_box(
                (ax, y_front - depth * 0.5, az),
                (thick, depth, seg_len),
                mat,
                rot_euler=(0.0, am - math.pi * 0.5, 0.0),
            )

    def finalize(self, col: bpy.types.Collection, uv_scale: float = 0.45) -> bpy.types.Object:
        bmesh.ops.recalc_face_normals(self.bm, faces=self.bm.faces)
        mesh = bpy.data.meshes.new(self.name)
        self.bm.to_mesh(mesh)
        self.bm.free()
        for m in self.materials:
            mesh.materials.append(m)
        obj = bpy.data.objects.new(self.name, mesh)
        ru.link_object(obj, col)
        ru.ensure_box_uvs(obj, uv_scale=uv_scale)
        ru.set_smooth_shading(obj, False)
        return obj


def make_materials() -> dict[str, bpy.types.Material]:
    return {
        "stone_dark": ru.create_pbr_material("CH_VolcanicStone", "#48464C", roughness=0.86, grain=0.06),
        "stone_sand": ru.create_pbr_material("CH_SandStone", "#635F5A", roughness=0.84, grain=0.055),
        "stone_trim": ru.create_pbr_material("CH_StoneTrim", "#8E877D", roughness=0.78, grain=0.045),
        "stucco_cream": ru.create_pbr_material("CH_StuccoCream", "#D1C8B8", roughness=0.86, grain=0.045),
        "stucco_bone": ru.create_pbr_material("CH_StuccoBone", "#DCD5C7", roughness=0.85, grain=0.04),
        "mahogany": ru.create_pbr_material("CH_Mahogany", "#4A2D1F", roughness=0.62, grain=0.045),
        "wood_dark": ru.create_pbr_material("CH_DarkWood", "#352016", roughness=0.72, grain=0.05),
        "iron": ru.create_pbr_material("CH_WroughtIron", "#25272B", metallic=0.80, roughness=0.40, grain=0.035),
        "bronze": ru.create_pbr_material("CH_AgedBronze", "#9B7D48", metallic=0.85, roughness=0.35, grain=0.035),
        "terracotta": ru.create_pbr_material("CH_Terracotta", "#7A3B2E", roughness=0.78, grain=0.06),
        "terracotta_dark": ru.create_pbr_material("CH_TerracottaDark", "#5D2A20", roughness=0.82, grain=0.055),
        "glass_warm_a": ru.create_pbr_material(
            "CH_WarmGlassA", "#F5B95B", roughness=0.20,
            emission_color="#F5B95B", emission_strength=1.2, grain=0.025,
        ),
        "glass_warm_b": ru.create_pbr_material(
            "CH_WarmGlassB", "#F5B95B", roughness=0.22,
            emission_color="#F5B95B", emission_strength=0.95, grain=0.025,
        ),
    }


def _build_modular_roof(
    col: bpy.types.Collection,
    mats: dict[str, bpy.types.Material],
    with_rafters: bool,
    with_cornice: bool,
) -> bpy.types.Object:
    """Techo inclinado a dos aguas con ancho X EXACTO de 12.0 m para encajar sin solapamientos ni huecos."""
    b = MultiMatMesh("House_Roof")
    eave_front = -MOD_D * 0.5 - 1.05  # Alero generoso hacia la calle (-Y)
    eave_back = MOD_D * 0.5 + 0.45
    yc_front = (eave_front + 0.0) * 0.5
    yc_back = (0.0 + eave_back) * 0.5
    span_f = abs(eave_front)
    span_b = abs(eave_back)
    rise = ROOF_PEAK - WALL_TOP  # 2.1 m

    # Soporte interno bajo la cumbrera (profundidad reducida para no atravesar los faldones de teja)
    b.add_box((0.0, 0.0, WALL_TOP + rise * 0.25), (MOD_W - 0.04, MOD_D * 0.42, rise * 0.50), mats["stone_dark"])

    # Faldón delantero (mira hacia la plaza -Y)
    len_f = math.hypot(span_f, rise) + 0.18
    ang_f = math.atan2(rise, span_f)
    mid_zf = WALL_TOP + rise * 0.5
    b.add_box((0.0, yc_front, mid_zf), (MOD_W, len_f, 0.22), mats["terracotta"], rot_euler=(ang_f, 0.0, 0.0))

    # Faldón trasero
    len_b = math.hypot(span_b, rise) + 0.18
    ang_b = math.atan2(rise, span_b)
    b.add_box((0.0, yc_back, mid_zf), (MOD_W, len_b, 0.22), mats["terracotta"], rot_euler=(-ang_b, 0.0, 0.0))

    # Costillas de teja colonial (ancho exacto X ∈ [-5.85, +5.85])
    n_ribs = 15
    for i in range(n_ribs):
        rx = -5.75 + i * (11.5 / (n_ribs - 1))
        m_tile = mats["terracotta_dark"] if (i % 2 == 0) else mats["terracotta"]
        b.add_box((rx, yc_front, mid_zf + 0.13), (0.20, len_f - 0.05, 0.11), m_tile, rot_euler=(ang_f, 0.0, 0.0))
        b.add_box((rx, yc_back, mid_zf + 0.13), (0.20, len_b - 0.05, 0.11), m_tile, rot_euler=(-ang_b, 0.0, 0.0))

    # Cumbrera horizontal a lo largo de X = 12.0 m
    b.add_cylinder((0.0, 0.0, ROOF_PEAK + 0.08), 0.18, 0.18, MOD_W, 8, mats["terracotta_dark"], rot_euler=(0.0, math.radians(90), 0.0))

    # Vigas de madera visibles bajo el alero frontal (Modelo A)
    if with_rafters:
        for i in range(9):
            rx = -5.2 + i * (10.4 / 8)
            b.add_box((rx, -MOD_D * 0.5 - 0.52, WALL_TOP - 0.12), (0.16, 1.15, 0.18), mats["wood_dark"])
    # Cornisa moldurada de piedra (Modelo B)
    if with_cornice:
        b.add_box((0.0, -MOD_D * 0.5 - 0.16, WALL_TOP - 0.12), (MOD_W, 0.38, 0.28), mats["stone_trim"])
        b.add_box((0.0, -MOD_D * 0.5 - 0.28, WALL_TOP + 0.06), (MOD_W, 0.52, 0.16), mats["stone_trim"])

    return b.finalize(col)


def build_house_a(col: bpy.types.Collection, mats: dict[str, bpy.types.Material]) -> list[bpy.types.Object]:
    """ColonialHouse_A — Casona de Portales de Piedra y Balcón Corrido de Madera."""
    y_f = -MOD_D * 0.5  # -3.5

    # 1. House_Body (Planta baja piedra volcánica #48464C + Planta alta estuco crema #D1C8B8)
    b_body = MultiMatMesh("House_Body")
    b_body.add_box((0.0, 0.0, GROUND_H * 0.5), (MOD_W, MOD_D, GROUND_H), mats["stone_dark"])
    b_body.add_box((0.0, 0.0, GROUND_H + UPPER_H * 0.5), (MOD_W, MOD_D, UPPER_H), mats["stucco_cream"])
    # Moldura entre plantas
    b_body.add_box((0.0, y_f - 0.09, GROUND_H), (MOD_W, 0.22, 0.24), mats["stone_trim"])
    # 2 arcos coloniales de piedra en relieve en planta baja (izquierda y centro)
    b_body.add_arch_relief(-3.55, y_f, 0.0, 2.35, 2.35, 1.18, 0.34, 0.36, mats["stone_trim"])
    b_body.add_arch_relief(0.05, y_f, 0.0, 2.35, 2.35, 1.18, 0.34, 0.36, mats["stone_trim"])
    # Marco de piedra del portón derecho
    b_body.add_box((3.75, y_f - 0.12, 3.25), (2.75, 0.28, 0.34), mats["stone_trim"])
    for side in (-1.0, 1.0):
        b_body.add_box((3.75 + side * 1.24, y_f - 0.12, 1.60), (0.30, 0.28, 3.20), mats["stone_trim"])
    body_obj = b_body.finalize(col)

    # 2. House_Roof
    roof_obj = _build_modular_roof(col, mats, with_rafters=True, with_cornice=False)

    # 3. House_BalconyAndTrim + 4. House_WindowsEmissive
    b_trim = MultiMatMesh("House_BalconyAndTrim")
    b_win = MultiMatMesh("House_WindowsEmissive")

    # Portón grande de madera caoba (#4A2D1F) en planta baja derecha
    b_trim.add_box((3.75, y_f - 0.05, 1.55), (2.18, 0.16, 3.10), mats["mahogany"])
    b_trim.add_box((3.75, y_f - 0.14, 1.55), (0.12, 0.08, 3.05), mats["wood_dark"])
    for hz in (0.75, 1.65, 2.55):
        b_trim.add_box((3.75, y_f - 0.14, hz), (2.10, 0.06, 0.09), mats["iron"])
    for side in (-1.0, 1.0):
        b_trim.add_cylinder((3.75 + side * 0.26, y_f - 0.18, 1.40), 0.09, 0.09, 0.06, 8, mats["bronze"], rot_euler=(math.radians(90), 0.0, 0.0))

    # Ventanas bajas dentro de los 2 arcos de piedra
    for ax in (-3.55, 0.05):
        b_trim.add_box((ax, y_f - 0.05, 1.85), (1.75, 0.14, 2.35), mats["wood_dark"])
        b_win.add_box((ax, y_f - 0.10, 1.85), (1.45, 0.08, 2.05), mats["glass_warm_a"])
        for gx in (-0.42, 0.0, 0.42):
            b_trim.add_cylinder((ax + gx, y_f - 0.17, 1.85), 0.025, 0.025, 2.10, 6, mats["iron"])

    # Balcón corrido de madera tallada en planta alta (ancho 10.6 m, sobresaliendo 1.15 m)
    bal_z = GROUND_H + 0.18
    bal_y = y_f - 0.58
    b_trim.add_box((0.0, bal_y, bal_z), (10.6, 1.18, 0.22), mats["mahogany"])
    # Ménsulas talladas sosteniendo el balcón
    for i in range(7):
        mx = -4.8 + i * (9.6 / 6)
        b_trim.add_box((mx, y_f - 0.48, bal_z - 0.34), (0.24, 0.96, 0.48), mats["wood_dark"])
    # Pasamanos y balaustres de madera
    rail_z = bal_z + 1.05
    b_trim.add_box((0.0, y_f - 1.12, rail_z), (10.6, 0.14, 0.12), mats["mahogany"])
    b_trim.add_box((0.0, y_f - 1.12, bal_z + 0.22), (10.6, 0.12, 0.10), mats["wood_dark"])
    for side in (-1.0, 1.0):
        b_trim.add_box((side * 5.24, bal_y, rail_z), (0.14, 1.18, 0.12), mats["mahogany"])
        b_trim.add_box((side * 5.24, y_f - 1.12, bal_z + 0.56), (0.18, 0.18, 1.12), mats["wood_dark"])
    for i in range(25):
        bx = -4.95 + i * (9.9 / 24)
        b_trim.add_box((bx, y_f - 1.12, bal_z + 0.62), (0.08, 0.08, 0.82), mats["mahogany"])

    # 2 ventanales altos en planta alta con contraventanas abiertas y vidrio cálido emisivo
    for wx in (-2.9, 2.9):
        wz = GROUND_H + 2.05
        b_trim.add_box((wx, y_f - 0.06, wz), (2.15, 0.18, 2.85), mats["wood_dark"])
        b_win.add_box((wx, y_f - 0.12, wz), (1.82, 0.08, 2.52), mats["glass_warm_a"])
        b_trim.add_box((wx, y_f - 0.16, wz), (0.08, 0.08, 2.52), mats["wood_dark"])
        b_trim.add_box((wx, y_f - 0.16, wz + 0.3), (1.82, 0.08, 0.08), mats["wood_dark"])
        for side in (-1.0, 1.0):
            b_trim.add_box((wx + side * 1.48, y_f - 0.12, wz), (0.78, 0.09, 2.75), mats["mahogany"])

    trim_obj = b_trim.finalize(col)
    win_obj = b_win.finalize(col)
    return [body_obj, roof_obj, trim_obj, win_obj]


def build_house_b(col: bpy.types.Collection, mats: dict[str, bpy.types.Material]) -> list[bpy.types.Object]:
    """ColonialHouse_B — Casona de Rejas Coloniales y 2 Balcones de Hierro Forjado + Bronce."""
    y_f = -MOD_D * 0.5  # -3.5

    # 1. House_Body (Planta baja piedra gris-arena #635F5A + Planta alta blanco-hueso #DCD5C7)
    b_body = MultiMatMesh("House_Body")
    b_body.add_box((0.0, 0.0, GROUND_H * 0.5), (MOD_W, MOD_D, GROUND_H), mats["stone_sand"])
    b_body.add_box((0.0, 0.0, GROUND_H + UPPER_H * 0.5), (MOD_W, MOD_D, UPPER_H), mats["stucco_bone"])
    b_body.add_box((0.0, y_f - 0.09, GROUND_H), (MOD_W, 0.22, 0.22), mats["stone_trim"])
    # Pilastras laterales y central en planta alta
    for px in (-5.78, 0.0, 5.78):
        b_body.add_box((px, y_f - 0.09, GROUND_H + UPPER_H * 0.5), (0.44, 0.20, UPPER_H), mats["stone_trim"])
    # Marco de piedra tallada en la puerta lateral izquierda
    b_body.add_box((-4.05, y_f - 0.13, 3.15), (2.25, 0.30, 0.32), mats["stone_trim"])
    for side in (-1.0, 1.0):
        b_body.add_box((-4.05 + side * 0.98, y_f - 0.13, 1.55), (0.28, 0.30, 3.10), mats["stone_trim"])
    body_obj = b_body.finalize(col)

    # 2. House_Roof
    roof_obj = _build_modular_roof(col, mats, with_rafters=False, with_cornice=True)

    # 3. House_BalconyAndTrim + 4. House_WindowsEmissive
    b_trim = MultiMatMesh("House_BalconyAndTrim")
    b_win = MultiMatMesh("House_WindowsEmissive")

    # Puerta lateral de madera caoba con aldaba de bronce
    b_trim.add_box((-4.05, y_f - 0.05, 1.50), (1.72, 0.16, 3.00), mats["mahogany"])
    b_trim.add_cylinder((-3.65, y_f - 0.18, 1.38), 0.09, 0.09, 0.06, 8, mats["bronze"], rot_euler=(math.radians(90), 0.0, 0.0))

    # 3 ventanas bajas con rejas coloniales de hierro forjado negro
    for wx in (-1.2, 1.65, 4.35):
        wz = 2.05
        b_trim.add_box((wx, y_f - 0.06, wz), (1.58, 0.16, 1.95), mats["stone_trim"])
        b_win.add_box((wx, y_f - 0.11, wz), (1.30, 0.08, 1.68), mats["glass_warm_b"])
        # Reja sobresaliente de hierro forjado negro
        b_trim.add_box((wx, y_f - 0.24, wz - 0.88), (1.64, 0.30, 0.10), mats["iron"])
        b_trim.add_box((wx, y_f - 0.24, wz + 0.88), (1.64, 0.30, 0.08), mats["iron"])
        for gx in (-0.58, -0.29, 0.0, 0.29, 0.58):
            b_trim.add_cylinder((wx + gx, y_f - 0.32, wz), 0.022, 0.022, 1.78, 6, mats["iron"])

    # 2 balcones individuales en planta alta con barandales de hierro forjado negro y detalles en bronce
    for bx in (-3.0, 3.0):
        bal_z = GROUND_H + 0.22
        b_trim.add_box((bx, y_f - 0.48, bal_z), (3.45, 0.96, 0.22), mats["stone_trim"])
        # Ménsulas de piedra
        for mx in (-1.35, 1.35):
            b_trim.add_box((bx + mx, y_f - 0.38, bal_z - 0.28), (0.28, 0.76, 0.40), mats["stone_trim"])
        # Pasamanos + barandilla de hierro forjado + esferas de bronce en las esquinas
        rz = bal_z + 1.02
        b_trim.add_box((bx, y_f - 0.92, rz), (3.45, 0.08, 0.08), mats["iron"])
        b_trim.add_box((bx, y_f - 0.92, bal_z + 0.24), (3.45, 0.08, 0.07), mats["iron"])
        for side in (-1.0, 1.0):
            b_trim.add_box((bx + side * 1.68, y_f - 0.48, rz), (0.08, 0.96, 0.08), mats["iron"])
            b_trim.add_cylinder((bx + side * 1.68, y_f - 0.92, bal_z + 0.62), 0.04, 0.04, 1.02, 6, mats["iron"])
            b_trim.add_cylinder((bx + side * 1.68, y_f - 0.92, rz + 0.12), 0.08, 0.08, 0.14, 8, mats["bronze"])
        # Medallón central de bronce en la reja
        b_trim.add_box((bx, y_f - 0.94, bal_z + 0.62), (0.42, 0.07, 0.42), mats["bronze"], rot_euler=(0.0, math.radians(45), 0.0))
        for i in range(11):
            px = bx - 1.45 + i * (2.9 / 10)
            b_trim.add_cylinder((px, y_f - 0.92, bal_z + 0.62), 0.022, 0.022, 0.78, 6, mats["iron"])

        # Ventanal alto detrás de cada balcón con contraventanas y vidrio cálido
        wz = GROUND_H + 2.08
        b_trim.add_box((bx, y_f - 0.06, wz), (2.05, 0.18, 2.85), mats["wood_dark"])
        b_win.add_box((bx, y_f - 0.12, wz), (1.72, 0.08, 2.52), mats["glass_warm_b"])
        b_trim.add_box((bx, y_f - 0.16, wz), (0.07, 0.08, 2.52), mats["wood_dark"])
        for side in (-1.0, 1.0):
            b_trim.add_box((bx + side * 1.32, y_f - 0.11, wz), (0.62, 0.08, 2.75), mats["wood_dark"])

    trim_obj = b_trim.finalize(col)
    win_obj = b_win.finalize(col)
    return [body_obj, roof_obj, trim_obj, win_obj]


def render_lineup(objs_a: Sequence[bpy.types.Object], objs_b: Sequence[bpy.types.Object], out_path: Path) -> None:
    scene = bpy.context.scene
    avail = [e.identifier for e in bpy.types.RenderSettings.bl_rna.properties["engine"].enum_items]
    scene.render.engine = "BLENDER_EEVEE" if "BLENDER_EEVEE" in avail else avail[0]
    scene.render.resolution_x = 1440
    scene.render.resolution_y = 810
    scene.render.resolution_percentage = 100
    scene.render.image_settings.file_format = "PNG"
    vt = [i.identifier for i in scene.view_settings.bl_rna.properties["view_transform"].enum_items]
    scene.view_settings.view_transform = "AgX" if "AgX" in vt else "Filmic"
    scene.view_settings.exposure = 0.25

    world = bpy.data.worlds.new("ColonialHousesWorld")
    scene.world = world
    bg = world.node_tree.nodes.get("Background")
    if bg:
        bg.inputs["Color"].default_value = (0.10, 0.13, 0.20, 1.0)
        bg.inputs["Strength"].default_value = 0.9

    # A en X = -6.0 y B en X = +6.0 -> se tocan exactamente en X = 0.0 sin huecos
    for o in objs_a:
        o.location.x = -MOD_W * 0.5
    for o in objs_b:
        o.location.x = MOD_W * 0.5

    temp: list[bpy.types.Object] = []
    b_fl = MultiMatMesh("TempStreet")
    fl_m = ru.create_pbr_material("TempStreetMat", "#323036", roughness=0.86, use_packed_texture=False)
    b_fl.add_box((0.0, -3.0, -0.05), (42.0, 22.0, 0.10), fl_m)
    temp.append(b_fl.finalize(bpy.context.scene.collection))

    sun_d = bpy.data.lights.new("MoonKey", type="SUN")
    sun_d.energy = 3.2
    sun_d.color = (0.95, 0.94, 0.92)
    sun_o = bpy.data.objects.new("MoonKey", sun_d)
    sun_o.rotation_euler = (math.radians(46), math.radians(14), math.radians(-28))
    ru.link_object(sun_o)
    temp.append(sun_o)

    cam_d = bpy.data.cameras.new("LineupCam")
    cam_d.lens = 32.0
    cam_o = bpy.data.objects.new("LineupCam", cam_d)
    ru.link_object(cam_o)
    cam_o.location = Vector((-10.5, -26.0, 7.2))
    cam_o.rotation_euler = (Vector((0.0, -2.5, 4.8)) - cam_o.location).to_track_quat("-Z", "Y").to_euler()
    scene.camera = cam_o
    temp.append(cam_o)

    scene.render.filepath = str(out_path)
    bpy.ops.render.render(write_still=True)

    for o in temp:
        bpy.data.objects.remove(o, do_unlink=True)


def main() -> None:
    ru.ensure_output_dirs()
    report: dict[str, dict] = {}

    for glb_name, builder in (("ColonialHouse_A.glb", build_house_a), ("ColonialHouse_B.glb", build_house_b)):
        ru.clear_scene()
        mats = make_materials()
        col = bpy.data.collections.new(glb_name.replace(".glb", ""))
        bpy.context.scene.collection.children.link(col)
        objs = builder(col, mats)

        bpy.ops.object.select_all(action="DESELECT")
        for o in objs:
            o.select_set(True)
        bpy.context.view_layer.objects.active = objs[0]
        bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)

        sub_stats = {o.name: ru.count_triangles([o]) for o in objs}
        max_sub = max(sub_stats.values())
        min_v, max_v = ru.compute_world_bounds(objs)
        size_m = max_v - min_v
        size_studs = size_m * ru.M_TO_STUD

        out_glb = ru.export_glb(objs, glb_name)
        report[glb_name] = {
            "path": str(out_glb),
            "total_triangles": sum(sub_stats.values()),
            "max_subobject_triangles": max_sub,
            "all_under_9000": max_sub < 9000,
            "subobjects": sub_stats,
            "dimensions_m": [round(size_m.x, 2), round(size_m.y, 2), round(size_m.z, 2)],
            "dimensions_studs": [round(size_studs.x, 1), round(size_studs.y, 1), round(size_studs.z, 1)],
            "min_z_m": round(min_v.z, 4),
        }

    # Render combinado A + B juntas lado a lado
    ru.clear_scene()
    mats_all = make_materials()
    col_a = bpy.data.collections.new("LineupA")
    col_b = bpy.data.collections.new("LineupB")
    bpy.context.scene.collection.children.link(col_a)
    bpy.context.scene.collection.children.link(col_b)
    objs_a = build_house_a(col_a, mats_all)
    objs_b = build_house_b(col_b, mats_all)
    render_lineup(objs_a, objs_b, ru.PREVIEWS_DIR / "colonial_houses_lineup.png")

    print("=== COLONIAL_HOUSES_QA_JSON_BEGIN ===")
    print(json.dumps(report, indent=2))
    print("=== COLONIAL_HOUSES_QA_JSON_END ===")


if __name__ == "__main__":
    main()
