"""
build_catacombs.py — Reconstrucción Realista de las Catacumbas (Blender 5.3.0)
Exporta assets/exports/Basilica_Catacombs.glb (< 9.000 tris por sub-objeto, 100% sellado, cero huecos):
  - Laberinto 7x7 (49 m x 49 m) con bóvedas ojivales curvas reales (cero techos planos + arcos flotando)
  - Textura de osario oscura, irregular y gritty + paneles con símbolos de sectas en rojo sangre seco (#5A1212)
  - Galería del Riachuelo (28 m x 14 m) con bóveda curva real y túneles oscuros sellados 6 m detrás de ambas rejas
  - Cámara del Jefe limpia (56 m x 42 m x 26 m), cero pared negra atravesada, cero muro de calaveras,
    piedra gótica #2B3036, vitrales cian, techo abovedado estrellado y Trono de Obsidiana.

Renders Auto-QA en assets/previews/:
  - qa_catacombs_vault_skulls.png
  - qa_catacombs_maze_top.png
  - qa_boss_chamber_clean.png
"""

from __future__ import annotations

import hashlib
import json
import math
import random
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

# ======================================================================================
# Geometría Maestra del Laberinto 7x7 y Conexión a Riachuelo + Cámara del Jefe
# ======================================================================================
GRID_N = 7
CELL_S = 7.0             # Cada celda mide 7.0 m x 7.0 m (pasillo libre 5.8 m, muro 1.2 m)
MAZE_W = GRID_N * CELL_S # 49.0 m
MAZE_X0 = -24.5          # X ∈ [-24.5, +24.5] -> celda c=3 centrada en X = 0.0, c=2 en X = -7.0!
MAZE_Y0 = 0.0            # Y ∈ [0.0, 49.0]
LAB_SPRING_Z = 2.6       # Altura de arranque de la bóveda curva en el laberinto
LAB_APEX_Z = 5.4         # Ápice ojival de la bóveda del laberinto

# Galería del Riachuelo: Y ∈ [50.0, 78.0] (28 m), X ∈ [-7.0, +7.0] (14 m)
# Túnel oscuro Sur detrás de reja: Y ∈ [44.0, 50.5], X ∈ [-2.0, +2.0] (dentro de celda cerrada (3,6)!)
# Túnel oscuro Norte detrás de reja: Y ∈ [77.5, 83.5], X ∈ [-2.0, +2.0] (100% fuera de la Cámara del Jefe!)
STREAM_Y0 = 50.0
STREAM_Y1 = 78.0
BOSS_Y0 = 84.0           # Cámara del Jefe: Y ∈ [84.0, 140.0] (56 m x 42 m x 26 m)
BOSS_Y1 = 140.0


# ======================================================================================
# Texturas PNG 256x256 empacadas (Gritty, irregulares y realistas — Regla Anti-Blanco)
# ======================================================================================
def _make_tex_mat(
    name: str,
    img: bpy.types.Image,
    roughness: float = 0.84,
    metallic: float = 0.0,
    emission_strength: float = 0.0,
) -> bpy.types.Material:
    img.pack()
    mat = bpy.data.materials.new(name=name)
    nt = mat.node_tree
    nt.nodes.clear()
    out_n = nt.nodes.new("ShaderNodeOutputMaterial")
    bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
    tex_n = nt.nodes.new("ShaderNodeTexImage")
    tex_n.image = img
    nt.links.new(tex_n.outputs["Color"], bsdf.inputs["Base Color"])
    if emission_strength > 0.0 and "Emission Color" in bsdf.inputs:
        nt.links.new(tex_n.outputs["Color"], bsdf.inputs["Emission Color"])
        bsdf.inputs["Emission Strength"].default_value = emission_strength
    nt.links.new(bsdf.outputs["BSDF"], out_n.inputs["Surface"])
    bsdf.inputs["Roughness"].default_value = roughness
    bsdf.inputs["Metallic"].default_value = metallic
    return mat


def create_stone_material(
    name: str,
    base_hex: str,
    mortar_hex: str,
    roughness: float = 0.84,
    rows: int = 8,
    cols: int = 4,
    cracks: bool = False,
) -> bpy.types.Material:
    if name in bpy.data.materials:
        return bpy.data.materials[name]
    size = 256
    img = bpy.data.images.new(name=f"Tex_{name}", width=size, height=size, alpha=False)
    img.colorspace_settings.name = "sRGB"
    img.file_format = "PNG"

    br, bg, bb = ru.hex_to_srgb(base_hex)
    mr, mg, mb = ru.hex_to_srgb(mortar_hex)
    rng = random.Random(int(hashlib.md5(name.encode()).hexdigest()[:8], 16))

    row_h = size // rows
    col_w = size // cols
    tones = [[rng.uniform(-0.055, 0.045) for _ in range(cols + 1)] for _ in range(rows)]
    pixels = [0.0] * (size * size * 4)
    idx = 0
    for y in range(size):
        ri = min(rows - 1, y // row_h)
        ly = y % row_h
        shift = (col_w // 2) if (ri % 2 == 1) else 0
        for x in range(size):
            sx = (x + shift) % size
            ci = min(cols - 1, sx // col_w)
            lx = sx % col_w
            is_crack = cracks and (abs(((x * 3 + y * 5) % 97) - 48) < 1 and rng.random() < 0.35)
            grime = math.sin(x * 0.06) * math.cos(y * 0.05) * 0.025
            if ly < 2 or lx < 2 or is_crack:
                n = rng.uniform(-0.015, 0.015)
                r, g, b = mr + n, mg + n, mb + n
            else:
                bt = tones[ri][ci]
                damp = -0.035 if (y < 46 and not cracks) else 0.0
                n = rng.uniform(-0.026, 0.026) + bt + damp + grime
                r, g, b = br + n, bg + n * 0.98, bb + n * 0.95
            pixels[idx] = min(1.0, max(0.0, r))
            pixels[idx + 1] = min(1.0, max(0.0, g))
            pixels[idx + 2] = min(1.0, max(0.0, b))
            pixels[idx + 3] = 1.0
            idx += 4
    img.pixels.foreach_set(pixels)
    return _make_tex_mat(name, img, roughness=roughness)


def create_gritty_ossuary_material(name: str = "Tex_Catacombs_Ossuary") -> bpy.types.Material:
    """Textura gritty y realista de osario: piedra húmeda oscura + huesos irregulares apilados + cráneos envejecidos sin cuadrícula caricaturesca."""
    if name in bpy.data.materials:
        return bpy.data.materials[name]
    size = 256
    img = bpy.data.images.new(name=name, width=size, height=size, alpha=False)
    img.colorspace_settings.name = "sRGB"
    img.file_format = "PNG"

    c_deep = ru.hex_to_srgb("#110F0D")
    c_mud = ru.hex_to_srgb("#26211B")
    c_bone_dark = ru.hex_to_srgb("#594E40")
    c_bone_aged = ru.hex_to_srgb("#7D705C")
    rng = random.Random(9941)

    # Fondo base oscuro sucio con manchas de humedad
    buf = [[list(c_deep) for _ in range(size)] for _ in range(size)]
    for y in range(size):
        for x in range(size):
            m = 0.5 + 0.5 * math.sin(x * 0.055 + math.sin(y * 0.04)) * math.cos(y * 0.065)
            n = rng.uniform(-0.02, 0.02)
            for c in range(3):
                buf[y][x][c] = max(0.0, min(1.0, c_deep[c] * (1.0 - m * 0.55) + c_mud[c] * (m * 0.55) + n))

    # 1. Capas irregulares de fémures/huesos entrecruzados con distintos grosores y ángulos leves
    for _ in range(170):
        bx = rng.randint(0, size - 1)
        by = rng.randint(0, size - 1)
        blen = rng.randint(18, 42)
        bthick = rng.uniform(2.2, 4.2)
        ang = rng.uniform(-0.22, 0.22)
        tone = rng.uniform(0.55, 1.0)
        ca, sa = math.cos(ang), math.sin(ang)
        for t in range(-blen // 2, blen // 2):
            for w in range(-int(bthick) - 1, int(bthick) + 2):
                px = int(bx + t * ca - w * sa) % size
                py = int(by + t * sa + w * ca) % size
                # Ensanchamiento en los extremos (epífisis del hueso)
                end_bulge = 1.35 if abs(t) > blen * 0.36 else 1.0
                dist = abs(w) / (bthick * end_bulge)
                if dist <= 1.0:
                    shade = (1.0 - dist * 0.62) * tone
                    grain = rng.uniform(-0.03, 0.03)
                    for c in range(3):
                        val = c_bone_dark[c] * (1.0 - shade) + c_bone_aged[c] * shade + grain
                        buf[py][px][c] = max(0.0, min(1.0, val))

    # 2. 22 cráneos envejecidos colocados de forma ORGÁNICA (posiciones, tamaños y rotaciones irregulares)
    for _ in range(22):
        cx = rng.randint(14, size - 15)
        cy = rng.randint(14, size - 15)
        rx = rng.uniform(8.5, 13.0)
        ry = rx * rng.uniform(1.08, 1.22)
        tilt = rng.uniform(-0.28, 0.28)
        ct, st = math.cos(tilt), math.sin(tilt)
        tone = rng.uniform(0.68, 1.05)
        for dy in range(-int(ry) - 3, int(ry) + 4):
            for dx in range(-int(rx) - 3, int(rx) + 4):
                px = (cx + dx) % size
                py = (cy + dy) % size
                lx = dx * ct + dy * st
                ly = -dx * st + dy * ct
                # Silueta anatómica: cráneo superior ancho + mandíbula estrecha abajo
                jaw_narrow = 0.72 if ly < -ry * 0.22 else 1.0
                nx = lx / (rx * jaw_narrow)
                ny = ly / ry
                d = math.hypot(nx, ny)
                if d <= 1.05:
                    # Cuencas oculares profundas, fosa nasal triangular y pómulos
                    e_l = math.hypot((lx + rx * 0.34) / (rx * 0.24), (ly - ry * 0.02) / (ry * 0.20))
                    e_r = math.hypot((lx - rx * 0.34) / (rx * 0.24), (ly - ry * 0.02) / (ry * 0.20))
                    nose = math.hypot(lx / (rx * 0.14), (ly + ry * 0.28) / (ry * 0.17))
                    teeth = (ly < -ry * 0.52) and (abs(lx) < rx * 0.42) and (int(abs(lx) * 1.4) % 3 == 0)
                    if e_l < 1.0 or e_r < 1.0 or nose < 1.0 or teeth or d > 0.96:
                        for c in range(3):
                            buf[py][px][c] = c_deep[c] * rng.uniform(0.7, 1.1)
                    else:
                        # Sombreado esférico sucio con luz cenital tenue
                        ao = max(0.22, 1.0 - d * 0.65) * (0.78 + 0.22 * (ly / ry))
                        dirt = rng.uniform(-0.04, 0.03)
                        for c in range(3):
                            val = (c_bone_dark[c] * (1.0 - ao) + c_bone_aged[c] * ao) * tone + dirt
                            buf[py][px][c] = max(0.0, min(1.0, val))

    # 3. Vetas verticales de humedad/moho cayendo sobre los huesos
    for _ in range(30):
        sx = rng.randint(0, size - 1)
        sw = rng.randint(2, 7)
        for y in range(size):
            for dx in range(sw):
                px = (sx + dx) % size
                for c in range(3):
                    buf[y][px][c] *= 0.78

    pixels = [0.0] * (size * size * 4)
    idx = 0
    for y in range(size):
        for x in range(size):
            pixels[idx], pixels[idx + 1], pixels[idx + 2], pixels[idx + 3] = buf[y][x][0], buf[y][x][1], buf[y][x][2], 1.0
            idx += 4
    img.pixels.foreach_set(pixels)
    return _make_tex_mat(name, img, roughness=0.88)


def create_cult_symbol_material(name: str = "Tex_Catacombs_CultSymbols") -> bpy.types.Material:
    """Piedra húmeda con círculo ritual, runas arcanas y símbolos de secta en rojo sangre seco (#5A1212) y ocre."""
    if name in bpy.data.materials:
        return bpy.data.materials[name]
    size = 256
    img = bpy.data.images.new(name=name, width=size, height=size, alpha=False)
    img.colorspace_settings.name = "sRGB"
    img.file_format = "PNG"

    c_stone = ru.hex_to_srgb("#302C28")
    c_mortar = ru.hex_to_srgb("#181614")
    c_blood = ru.hex_to_srgb("#6E1414")
    c_ochre = ru.hex_to_srgb("#785525")
    rng = random.Random(6661)

    pixels = [0.0] * (size * size * 4)
    cx, cy = size * 0.5, size * 0.5
    idx = 0
    for y in range(size):
        for x in range(size):
            n = rng.uniform(-0.025, 0.025)
            is_joint = (y % 32 < 2) or (((x + (16 if (y // 32) % 2 else 0)) % 64) < 2)
            r, g, b = (c_mortar if is_joint else c_stone)
            r, g, b = r + n, g + n, b + n

            dx, dy = (x - cx) / 100.0, (y - cy) / 100.0
            rad = math.hypot(dx, dy)
            ang = math.atan2(dy, dx)

            # Doble círculo ritual + estrella/triángulo invertido + ojo central + chorreaduras de sangre
            in_ring1 = abs(rad - 0.84) < 0.045
            in_ring2 = abs(rad - 0.68) < 0.028
            # Triángulo invertido inscrito
            in_tri = False
            for k in range(3):
                a1 = math.radians(k * 120 - 90)
                a2 = math.radians((k + 1) * 120 - 90)
                x1, y1 = math.cos(a1) * 0.68, math.sin(a1) * 0.68
                x2, y2 = math.cos(a2) * 0.68, math.sin(a2) * 0.68
                vx, vy = x2 - x1, y2 - y1
                t = max(0.0, min(1.0, ((dx - x1) * vx + (dy - y1) * vy) / (vx * vx + vy * vy)))
                dist = math.hypot(dx - (x1 + t * vx), dy - (y1 + t * vy))
                if dist < 0.032:
                    in_tri = True
            # Runas radiales entre los dos anillos
            in_rune = (0.70 < rad < 0.82) and (abs(((ang + math.pi) * 12 / (2 * math.pi)) % 1.0 - 0.5) < 0.14)
            # Cruz / ojo abisal central
            in_center = (abs(dx) < 0.03 and abs(dy) < 0.34) or (abs(dy + 0.08) < 0.03 and abs(dx) < 0.24)
            # Gotas secas cayendo desde el círculo
            drip = (dy < -0.55) and (abs(dx) < 0.45) and (abs(math.sin(dx * 22.0)) > 0.94) and (rad < 1.12)

            if in_ring1 or in_tri or in_center or drip:
                blend = rng.uniform(0.75, 0.95)
                r = r * (1 - blend) + c_blood[0] * blend
                g = g * (1 - blend) + c_blood[1] * blend
                b = b * (1 - blend) + c_blood[2] * blend
            elif in_ring2 or in_rune:
                blend = rng.uniform(0.65, 0.85)
                r = r * (1 - blend) + c_ochre[0] * blend
                g = g * (1 - blend) + c_ochre[1] * blend
                b = b * (1 - blend) + c_ochre[2] * blend

            pixels[idx] = min(1.0, max(0.0, r))
            pixels[idx + 1] = min(1.0, max(0.0, g))
            pixels[idx + 2] = min(1.0, max(0.0, b))
            pixels[idx + 3] = 1.0
            idx += 4
    img.pixels.foreach_set(pixels)
    return _make_tex_mat(name, img, roughness=0.82)


def create_abyssal_window_material(name: str = "Cat_AbyssalCyanGlass") -> bpy.types.Material:
    if name in bpy.data.materials:
        return bpy.data.materials[name]
    size = 256
    img = bpy.data.images.new(name=f"Tex_{name}", width=size, height=size, alpha=False)
    img.colorspace_settings.name = "sRGB"
    img.file_format = "PNG"

    c_bright = ru.hex_to_srgb("#5BC0DE")
    c_mid = ru.hex_to_srgb("#3B8EA5")
    c_deep = ru.hex_to_srgb("#1B4965")
    c_lead = ru.hex_to_srgb("#11171F")
    pixels = [0.0] * (size * size * 4)
    idx = 0
    for y in range(size):
        for x in range(size):
            u = (x % 32) / 32.0
            v = (y % 48) / 48.0
            diag = abs((u - 0.5) * 2.0) + abs((v - 0.5) * 2.0)
            if abs(diag - 1.0) < 0.08 or (x % 64) < 3 or (y % 64) < 3:
                col = c_lead
            elif diag < 0.55:
                col = c_bright
            elif diag < 0.85:
                col = c_mid
            else:
                col = c_deep
            pixels[idx], pixels[idx + 1], pixels[idx + 2], pixels[idx + 3] = col[0], col[1], col[2], 1.0
            idx += 4
    img.pixels.foreach_set(pixels)
    return _make_tex_mat(name, img, roughness=0.16, emission_strength=1.45)


def create_starry_vault_material(name: str = "Cat_StarryVault") -> bpy.types.Material:
    if name in bpy.data.materials:
        return bpy.data.materials[name]
    size = 256
    img = bpy.data.images.new(name=f"Tex_{name}", width=size, height=size, alpha=False)
    img.colorspace_settings.name = "sRGB"
    img.file_format = "PNG"

    bg = ru.hex_to_srgb("#07090F")
    rng = random.Random(4242)
    pixels = [0.0] * (size * size * 4)
    for i in range(size * size):
        pixels[i * 4], pixels[i * 4 + 1], pixels[i * 4 + 2], pixels[i * 4 + 3] = bg[0], bg[1], bg[2], 1.0
    for _ in range(240):
        sx, sy = rng.randint(1, size - 2), rng.randint(1, size - 2)
        bright = rng.uniform(0.60, 1.0)
        is_blue = rng.random() < 0.45
        sr, sg, sb = bright * (0.72 if is_blue else 1.0), bright * (0.88 if is_blue else 0.98), bright
        for dx, dy, fall in ((0, 0, 1.0), (1, 0, 0.35), (-1, 0, 0.35), (0, 1, 0.35), (0, -1, 0.35)):
            idx = (((sy + dy) % size) * size + ((sx + dx) % size)) * 4
            pixels[idx] = min(1.0, max(pixels[idx], sr * fall))
            pixels[idx + 1] = min(1.0, max(pixels[idx + 1], sg * fall))
            pixels[idx + 2] = min(1.0, max(pixels[idx + 2], sb * fall))
    img.pixels.foreach_set(pixels)
    return _make_tex_mat(name, img, roughness=0.45, emission_strength=1.7)


# ======================================================================================
# Constructor BMesh con extrusión real de bóvedas ojivales curvas (CERO techos planos!)
# ======================================================================================
class MeshBuilder:
    def __init__(self, name: str) -> None:
        self.name = name
        self.bm = bmesh.new()
        self.materials: list[bpy.types.Material] = []
        self._mat_map: dict[str, int] = {}

    def mat_idx(self, mat: bpy.types.Material) -> int:
        if mat.name not in self._mat_map:
            self._mat_map[mat.name] = len(self.materials)
            self.materials.append(mat)
        return self._mat_map[mat.name]

    def _tag_faces(self, geom: list, mat: bpy.types.Material) -> None:
        mi = self.mat_idx(mat)
        for el in geom:
            if isinstance(el, bmesh.types.BMFace):
                el.material_index = mi

    def add_box(
        self, center: Sequence[float], size: Sequence[float], mat: bpy.types.Material, rot_euler: Sequence[float] = (0.0, 0.0, 0.0)
    ) -> None:
        sx, sy, sz = size
        m = (
            Matrix.Translation(Vector(center))
            @ Matrix.Rotation(rot_euler[2], 4, "Z")
            @ Matrix.Rotation(rot_euler[1], 4, "Y")
            @ Matrix.Rotation(rot_euler[0], 4, "X")
            @ Matrix.Diagonal((sx, sy, sz, 1.0))
        )
        res = bmesh.ops.create_cube(self.bm, size=1.0, matrix=m)
        verts = set(res["verts"])
        self._tag_faces([f for f in self.bm.faces if all(v in verts for v in f.verts)], mat)

    def add_cylinder(
        self, center: Sequence[float], r1: float, r2: float, depth: float, segs: int, mat: bpy.types.Material, rot_euler: Sequence[float] = (0.0, 0.0, 0.0)
    ) -> None:
        m = (
            Matrix.Translation(Vector(center))
            @ Matrix.Rotation(rot_euler[2], 4, "Z")
            @ Matrix.Rotation(rot_euler[1], 4, "Y")
            @ Matrix.Rotation(rot_euler[0], 4, "X")
        )
        res = bmesh.ops.create_cone(
            self.bm, cap_ends=True, cap_tris=False, segments=segs, radius1=r1, radius2=r2, depth=depth, matrix=m
        )
        verts = set(res["verts"])
        self._tag_faces([f for f in self.bm.faces if all(v in verts for v in f.verts)], mat)

    def add_quad_prism(self, p0: Vector, p1: Vector, p2: Vector, p3: Vector, normal_offset: Vector, mat: bpy.types.Material) -> None:
        half = normal_offset * 0.5
        a0, a1, a2, a3 = (self.bm.verts.new(p - half) for p in (p0, p1, p2, p3))
        b0, b1, b2, b3 = (self.bm.verts.new(p + half) for p in (p0, p1, p2, p3))
        mi = self.mat_idx(mat)
        for q in ((a0, a1, a2, a3), (b3, b2, b1, b0), (a0, b0, b1, a1), (a1, b1, b2, a2), (a2, b2, b3, a3), (a3, b3, b0, a0)):
            try:
                f = self.bm.faces.new(q)
                f.material_index = mi
            except ValueError:
                pass

    def add_vault_shell(
        self,
        center: Vector,
        axis: str,
        span_w: float,
        length: float,
        z_spring: float,
        z_apex: float,
        thickness: float,
        mat: bpy.types.Material,
        segs_per_side: int = 4,
    ) -> None:
        """Extiende una bóveda ojival curva REAL y continua (pared sube y se curva directo en arco, cero techo plano)."""
        hw = span_w * 0.5
        u_dir = Vector((1.0, 0.0, 0.0)) if axis == "Y" else Vector((0.0, 1.0, 0.0))
        l_dir = Vector((0.0, 1.0, 0.0)) if axis == "Y" else Vector((1.0, 0.0, 0.0))
        n_vec = l_dir * length

        for side in (-1.0, 1.0):
            in_pts: list[Vector] = []
            out_pts: list[Vector] = []
            for i in range(segs_per_side + 1):
                t = i / segs_per_side
                u = side * hw * (1.0 - t)
                z = z_spring + (z_apex - z_spring) * math.sin(t * math.pi * 0.5)
                du = -side * hw
                dz = (z_apex - z_spring) * (math.pi * 0.5) * math.cos(t * math.pi * 0.5)
                tang = (u_dir * du + Vector((0.0, 0.0, dz))).normalized()
                out_dir = Vector((-side * tang.z * u_dir.x, -side * tang.z * u_dir.y, abs(tang.x * u_dir.x + tang.y * u_dir.y))).normalized()
                if i == segs_per_side:
                    out_dir = Vector((0.0, 0.0, 1.0))
                pin = Vector((center.x, center.y, 0.0)) + u_dir * u + Vector((0.0, 0.0, z))
                in_pts.append(pin)
                out_pts.append(pin + out_dir * thickness)
            for i in range(segs_per_side):
                self.add_quad_prism(in_pts[i], in_pts[i + 1], out_pts[i + 1], out_pts[i], n_vec, mat)

    def add_beam(self, p0: Vector, p1: Vector, w: float, h: float, mat: bpy.types.Material) -> None:
        delta = p1 - p0
        length = delta.length
        if length < 1e-4:
            return
        mid = (p0 + p1) * 0.5
        quat = Vector((1.0, 0.0, 0.0)).rotation_difference(delta.normalized())
        m = Matrix.Translation(mid) @ quat.to_matrix().to_4x4() @ Matrix.Diagonal((length, w, h, 1.0))
        res = bmesh.ops.create_cube(self.bm, size=1.0, matrix=m)
        verts = set(res["verts"])
        self._tag_faces([f for f in self.bm.faces if all(v in verts for v in f.verts)], mat)

    def add_pointed_arch(
        self, p_start: Vector, p_end: Vector, apex_z: float, thickness: float, depth: float, mat: bpy.types.Material, segs: int = 5
    ) -> None:
        mid_xy = (p_start + p_end) * 0.5
        apex = Vector((mid_xy.x, mid_xy.y, apex_z))
        for base in (p_start, p_end):
            pts = [Vector((base.lerp(apex, i / segs).x, base.lerp(apex, i / segs).y, base.z + (apex_z - base.z) * math.sin((i / segs) * math.pi * 0.5))) for i in range(segs + 1)]
            for i in range(segs):
                self.add_beam(pts[i], pts[i + 1], thickness, depth, mat)

    def add_sphere(self, center: Sequence[float], radius: float, mat: bpy.types.Material, scale_xyz: Sequence[float] = (1.0, 1.0, 1.0)) -> None:
        m = Matrix.Translation(Vector(center)) @ Matrix.Diagonal((scale_xyz[0], scale_xyz[1], scale_xyz[2], 1.0))
        res = bmesh.ops.create_uvsphere(self.bm, u_segments=7, v_segments=5, radius=radius, matrix=m)
        verts = set(res["verts"])
        self._tag_faces([f for f in self.bm.faces if all(v in verts for v in f.verts)], mat)

    def finalize(self, col: bpy.types.Collection, uv_scale: float = 0.22, unit_quad_uv: bool = False) -> bpy.types.Object:
        bmesh.ops.recalc_face_normals(self.bm, faces=self.bm.faces)
        mesh = bpy.data.meshes.new(self.name)
        self.bm.to_mesh(mesh)
        self.bm.free()
        for m in self.materials:
            mesh.materials.append(m)
        obj = bpy.data.objects.new(self.name, mesh)
        ru.link_object(obj, col)
        if unit_quad_uv:
            uv_layer = mesh.uv_layers.active or mesh.uv_layers.new(name="UVMap")
            corners = ((0.0, 0.0), (1.0, 0.0), (1.0, 1.0), (0.0, 1.0))
            for poly in mesh.polygons:
                for k, li in enumerate(poly.loop_indices):
                    uv_layer.data[li].uv = corners[k % 4]
        else:
            ru.ensure_box_uvs(obj, uv_scale=uv_scale)
        ru.set_smooth_shading(obj, False)
        return obj


def make_materials() -> dict[str, bpy.types.Material]:
    return {
        "wet_stone": create_stone_material("Cat_WetVolcanicStone", "#383430", "#181614", roughness=0.84),
        "ossuary": create_gritty_ossuary_material(),
        "cult_symbol": create_cult_symbol_material(),
        "cracked_floor": create_stone_material("Cat_CrackedSlateFloor", "#3A4047", "#181B1F", roughness=0.78, rows=4, cols=4, cracks=True),
        "stream_stone": create_stone_material("Cat_StreamWetStone", "#2B3137", "#121519", roughness=0.68),
        "boss_stone": create_stone_material("Cat_BossDarkStone", "#2B3036", "#14171B", roughness=0.80),
        "abyssal_glass": create_abyssal_window_material(),
        "starry_vault": create_starry_vault_material(),
        "obsidian": ru.create_pbr_material("Cat_ObsidianThrone", "#15181F", metallic=0.35, roughness=0.26, grain=0.025),
        "pitch_black": ru.create_pbr_material("Cat_AbyssShadow", "#08090C", metallic=0.0, roughness=0.95, grain=0.01),
        "iron": ru.create_pbr_material("Cat_WroughtIron", "#22252A", metallic=0.85, roughness=0.40, grain=0.03),
        "bone": ru.create_pbr_material("Cat_SkullBone", "#8E806C", metallic=0.0, roughness=0.82, grain=0.045),
        "gold_trim": ru.create_pbr_material("Cat_CryptGold", "#9E7E3C", metallic=0.82, roughness=0.35, grain=0.03),
    }


def generate_maze_7x7() -> tuple[set[tuple[tuple[int, int], tuple[int, int]]], set[tuple[int, int]]]:
    """
    Laberinto determinista 7x7 con:
      - Entrada en (3, 0) [Sur centro, X = 0]
      - Única ruta real serpenteante hasta la salida en (2, 6) [Norte, X = -7 -> conecta al andén Oeste del Riachuelo]
      - 2 cámaras de osario intermedias: [(1,2)-(2,2)] y [(4,4)-(5,4)]
      - Múltiples intersecciones en T/cruz y callejones sin salida para emboscadas.
      - Celda (3, 6) queda cerrada al Norte para alojar el túnel oscuro de 6 m detrás de la reja Sur del Riachuelo!
    """
    open_edges: set[tuple[tuple[int, int], tuple[int, int]]] = set()

    def link(a: tuple[int, int], b: tuple[int, int]) -> None:
        open_edges.add((min(a, b), max(a, b)))

    # Ruta principal serpenteante: (3,0)->(3,1)->(4,1)->(5,1)->(5,2)->(5,3)->(4,3)->(3,3)->(3,4)->(2,4)->(1,4)->(1,5)->(2,5)->(2,6)
    main_path = [
        (3, 0), (3, 1), (4, 1), (5, 1), (5, 2), (5, 3), (4, 3),
        (3, 3), (3, 4), (2, 4), (1, 4), (1, 5), (2, 5), (2, 6),
    ]
    for i in range(len(main_path) - 1):
        link(main_path[i], main_path[i + 1])

    # Ramas falsas, intersecciones en T/cruz, callejones sin salida y 2 cámaras intermedias (c1=[1..2,2], c2=[4..5,4])
    branches = [
        # Rama Oeste Sur desde (3,1) -> cámara de osario 1 en (1,2)-(2,2) + callejón (0,0)-(0,3)
        [(3, 1), (2, 1), (1, 1), (1, 2), (2, 2), (2, 3)],
        [(1, 1), (0, 1), (0, 0)],
        [(0, 1), (0, 2), (0, 3), (1, 3)],
        # Rama Sureste callejón (5,1)->(6,1)->(6,0) y (6,1)->(6,2)->(6,3)->(6,4)
        [(5, 1), (6, 1), (6, 0)],
        [(6, 1), (6, 2), (6, 3), (6, 4)],
        # Cámara de osario 2 en (4,4)-(5,4) conectada desde (4,3) + callejón hacia (5,5)->(6,5)->(6,6)
        [(4, 3), (4, 4), (5, 4), (5, 5), (6, 5), (6, 6)],
        [(5, 5), (4, 5), (4, 6), (5, 6)],
        # Rama Noroeste callejón (1,4)->(0,4)->(0,5)->(0,6)->(1,6)
        [(1, 4), (0, 4), (0, 5), (0, 6), (1, 6)],
        # Rama central falsa hacia (3,2) y (3,5)->(3,6) [callejón trampa junto al riachuelo!]
        [(3, 3), (3, 2)],
        [(3, 4), (3, 5), (3, 6)],
        # Bucle secundario corto para intersección en cruz en (3,1)/(2,1)/(2,2)
        [(2, 1), (2, 2)],
        [(4, 4), (3, 4)],
    ]
    for br in branches:
        for i in range(len(br) - 1):
            link(br[i], br[i + 1])

    active_cells: set[tuple[int, int]] = set()
    for a, b in open_edges:
        active_cells.add(a)
        active_cells.add(b)
    return open_edges, active_cells


def cell_center(cx: int, cy: int) -> tuple[float, float]:
    return (MAZE_X0 + (cx + 0.5) * CELL_S, MAZE_Y0 + (cy + 0.5) * CELL_S)


def build_catacombs(col: bpy.types.Collection, mats: dict[str, bpy.types.Material]) -> list[bpy.types.Object]:
    objs: list[bpy.types.Object] = []
    ft = 0.45
    wt = 1.15

    b_decor = MeshBuilder("Catacombs_NoCollide_Decor")
    b_runes = MeshBuilder("Catacombs_NoCollide_Runes")

    # ==================================================================================
    # ZONA 1: LABERINTO GIGANTE 7x7 CON BÓVEDAS OJIVALES CURVAS REALES + OSARIO GRITTY + SÍMBOLOS DE SECTA
    # ==================================================================================
    open_edges, active_cells = generate_maze_7x7()

    def is_open(a: tuple[int, int], b: tuple[int, int]) -> bool:
        return (min(a, b), max(a, b)) in open_edges

    # Piso sólido único del Laberinto 7x7 (12 tris, cero huecos!) + puente de salida (2,6) -> Galería Riachuelo
    b_lf = MeshBuilder("Catacombs_Labyrinth_Floor")
    b_lf.add_box((0.0, MAZE_Y0 + MAZE_W * 0.5, -ft * 0.5), (MAZE_W + 1.4, MAZE_W + 1.4, ft), mats["cracked_floor"])
    # Umbral conectando celda salida (2, 6) [X = -7.0 -> ensanchado a X = -4.5] con el andén Oeste del Riachuelo (Y = 49..50.5)
    b_lf.add_box((-5.5, 49.6, -ft * 0.5), (7.6, 2.2, ft), mats["cracked_floor"])
    objs.append(b_lf.finalize(col, uv_scale=0.18))

    # Muros sólidos del Laberinto 7x7 (solo muros hasta LAB_SPRING_Z + 0.25 -> la bóveda curva nace directo encima!)
    b_lw = MeshBuilder("Catacombs_Labyrinth_Walls")
    wall_h = LAB_APEX_Z + 0.35

    # Portón sellado en la entrada Sur (celda (3,0), X=0, Y=0)
    b_lw.add_box((0.0, 0.22, 2.3), (3.8, 0.35, 4.6), mats["iron"])
    b_decor.add_cylinder((0.0, 0.44, 2.3), 0.34, 0.34, 0.12, 8, mats["gold_trim"], rot_euler=(math.radians(90), 0, 0))

    # Muros exteriores perimetrales del 7x7 (abiertos SOLO en la unión exacta con el andén Oeste del Riachuelo: X ∈ [-7.0, -2.2])
    b_lw.add_box((0.0, MAZE_Y0 - wt * 0.5, wall_h * 0.5), (MAZE_W + wt * 2, wt, wall_h), mats["wet_stone"])           # Sur
    b_lw.add_box((MAZE_X0 - wt * 0.5, MAZE_W * 0.5, wall_h * 0.5), (wt, MAZE_W + wt * 2, wall_h), mats["wet_stone"])  # Oeste
    b_lw.add_box((-MAZE_X0 + wt * 0.5, MAZE_W * 0.5, wall_h * 0.5), (wt, MAZE_W + wt * 2, wall_h), mats["wet_stone"]) # Este
    # Muro Norte sellado hasta X = -7.0 (traslapando con muro Oeste del Riachuelo en X = -7.2) y desde X = -2.2 hasta +24.5
    b_lw.add_box((-16.25, MAZE_W + wt * 0.5, wall_h * 0.5), (18.5, wt + 0.6, wall_h), mats["wet_stone"])
    b_lw.add_box((11.65, MAZE_W + wt * 0.5, wall_h * 0.5), (27.7, wt + 0.6, wall_h), mats["wet_stone"])
    # Contrafuertes/jambas macizas con >= 1.2 m de traslape sellando 100% la unión Laberinto <-> Galería del Riachuelo (Y = 48.2..51.2)
    b_lw.add_box((-7.8, 49.7, 4.2), (1.8, 3.2, 8.4), mats["wet_stone"])
    b_lw.add_box((-1.5, 49.7, 4.2), (1.6, 3.2, 8.4), mats["wet_stone"])
    b_lw.add_box((-4.6, 49.7, 7.2), (8.2, 3.2, 4.0), mats["wet_stone"])

    # Muros internos entre celdas adyacentes con traslape sólido de esquinas (+wt) para 0 rendijas
    cult_hint_cells = {(3, 1), (5, 1), (5, 3), (3, 3), (1, 4), (2, 5), (2, 2), (4, 4)}
    for cy in range(GRID_N):
        for cx in range(GRID_N):
            px, py = cell_center(cx, cy)
            # Muro Este entre (cx, cy) y (cx+1, cy)
            if cx < GRID_N - 1 and not is_open((cx, cy), (cx + 1, cy)):
                m = mats["ossuary"] if ((cx + cy) % 2 == 0) else mats["wet_stone"]
                wx = MAZE_X0 + (cx + 1) * CELL_S
                b_lw.add_box((wx, py, wall_h * 0.5), (wt, CELL_S + wt, wall_h), m)
                if (cx, cy) in cult_hint_cells:
                    b_runes.add_box((wx - wt * 0.5 - 0.04, py, 2.0), (0.08, 2.2, 2.2), mats["cult_symbol"])
            # Muro Norte entre (cx, cy) y (cx, cy+1)
            if cy < GRID_N - 1 and not is_open((cx, cy), (cx, cy + 1)):
                m = mats["ossuary"] if ((cx * 3 + cy) % 2 == 1) else mats["wet_stone"]
                wy = MAZE_Y0 + (cy + 1) * CELL_S
                b_lw.add_box((px, wy, wall_h * 0.5), (CELL_S + wt, wt, wall_h), m)
                if (cx, cy) in cult_hint_cells and (cx + cy) % 2 == 0:
                    b_runes.add_box((px, wy - wt * 0.5 - 0.04, 2.0), (2.2, 0.08, 2.2), mats["cult_symbol"])

    objs.append(b_lw.finalize(col, uv_scale=0.20))

    # BÓVEDAS OJIVALES CURVAS REALES sobre TODAS las celdas del laberinto (CERO techo plano!)
    b_lv = MeshBuilder("Catacombs_Labyrinth_Vaults")
    for cy in range(GRID_N):
        for cx in range(GRID_N):
            if (cx, cy) not in active_cells:
                continue
            px, py = cell_center(cx, cy)
            open_ns = is_open((cx, cy), (cx, cy + 1)) or is_open((cx, cy), (cx, cy - 1)) or (cx == 2 and cy == 6) or (cx == 3 and cy == 0)
            open_ew = is_open((cx, cy), (cx + 1, cy)) or is_open((cx, cy), (cx - 1, cy))
            # Bóveda curva continua orientada según el eje del pasillo (y bóveda de arista cruzada en intersecciones!)
            if open_ns or not open_ew:
                b_lv.add_vault_shell(Vector((px, py, 0.0)), "Y", CELL_S - 0.6, CELL_S + 0.4, LAB_SPRING_Z, LAB_APEX_Z, 0.45, mats["wet_stone"], segs_per_side=3)
            if open_ew:
                b_lv.add_vault_shell(Vector((px, py, 0.0)), "X", CELL_S - 0.6, CELL_S + 0.4, LAB_SPRING_Z, LAB_APEX_Z, 0.45, mats["wet_stone"], segs_per_side=3)
            # Arco fajón pegado directo a la curva real de la bóveda en cada corredor recto (nunca flotando!)
            if open_ns and not open_ew:
                b_decor.add_vault_shell(Vector((px, py, 0.0)), "Y", CELL_S - 0.9, 0.42, LAB_SPRING_Z, LAB_APEX_Z - 0.12, 0.24, mats["stream_stone"], segs_per_side=3)
            elif open_ew and not open_ns:
                b_decor.add_vault_shell(Vector((px, py, 0.0)), "X", CELL_S - 0.9, 0.42, LAB_SPRING_Z, LAB_APEX_Z - 0.12, 0.24, mats["stream_stone"], segs_per_side=3)
    # Bóveda curva del paso de transición (2,6) -> Riachuelo
    b_lv.add_vault_shell(Vector((-5.8, 49.5, 0.0)), "Y", 6.8, 2.2, LAB_SPRING_Z, LAB_APEX_Z, 0.45, mats["wet_stone"], segs_per_side=3)
    # Tapa exterior superior sobre el 7x7 para sellar cualquier junta microscópica entre bóvedas cruzadas
    b_lv.add_box((0.0, MAZE_W * 0.5, LAB_APEX_Z + 0.85), (MAZE_W + 2.4, MAZE_W + 2.4, 0.55), mats["pitch_black"])
    objs.append(b_lv.finalize(col, uv_scale=0.18))

    # Montones discretos de cráneos 3D en esquinas de las cámaras intermedias y callejones
    for cx, cy, sd in ((0, 0, 1), (6, 0, 2), (1, 2, 3), (2, 2, 4), (4, 4, 5), (5, 4, 6), (0, 6, 7), (6, 6, 8), (3, 6, 9)):
        px, py = cell_center(cx, cy)
        rng_s = random.Random(sd * 131)
        for i in range(4):
            ang = rng_s.uniform(0, math.pi * 2)
            rad = rng_s.uniform(0.0, 0.42)
            b_decor.add_sphere((px - 2.0 + math.cos(ang) * rad, py - 2.0 + math.sin(ang) * rad, 0.14 if i < 3 else 0.30), 0.15, mats["bone"], (0.95, 1.05, 0.88))

    # ==================================================================================
    # ZONA 2: GALERÍA DEL RIACHUELO (Y ∈ [50, 78], 28 m x 14 m) + TÚNELES OSCUROS 6 m DETRÁS DE AMBAS REJAS!
    # ==================================================================================
    st_cy = (STREAM_Y0 + STREAM_Y1) * 0.5  # 64.0
    st_spring_z = 4.4
    st_apex_z = 9.0

    b_sf = MeshBuilder("Catacombs_Stream_Floor")
    # Andenes laterales Oeste (X ∈ [-7.2, -2.0]) y Este (X ∈ [+2.0, +7.2]) + pasillo Este conectando a Boss Arena (Y = 78..84.5)
    b_sf.add_box((-4.6, st_cy, -ft * 0.5), (5.2, 28.4, ft), mats["stream_stone"])
    b_sf.add_box((4.6, st_cy + 3.2, -ft * 0.5), (5.2, 34.8, ft), mats["stream_stone"])
    # Puente bajo arqueado en el centro (Y = 61.5..66.5)
    for i in range(9):
        t = (i + 0.5) / 9.0
        bx = -2.7 + t * 5.4
        bz = math.sin(t * math.pi) * 0.55
        b_sf.add_box((bx, st_cy, bz - 0.22), (0.72, 5.0, 0.44), mats["cracked_floor"])
    for sy in (st_cy - 2.35, st_cy + 2.35):
        b_decor.add_box((0.0, sy, 0.72), (5.2, 0.28, 0.58), mats["stream_stone"])
    objs.append(b_sf.finalize(col, uv_scale=0.20))

    b_sc = MeshBuilder("Catacombs_Stream_Channel")
    # Cauce hundido extendido 6 m MÁS ALLÁ detrás de ambas rejas: Y ∈ [44.0, 83.6] (39.6 m totales, Z = -1.2 m!)
    b_sc.add_box((0.0, 63.8, -1.45), (5.2, 40.4, 0.50), mats["stream_stone"])
    b_sc.add_box((-2.25, 63.8, -0.60), (0.50, 40.0, 1.25), mats["wet_stone"])
    b_sc.add_box((2.25, 63.8, -0.60), (0.50, 40.0, 1.25), mats["wet_stone"])

    # Ambos extremos: túnel de piedra oscura de 6 m detrás de la reja + fondo negro sellado + reja gruesa de hierro (CanCollide = true!)
    for gy, tunnel_cy, back_y in ((50.35, 47.2, 44.0), (77.65, 80.6, 83.5)):
        # Túnel oscuro cerrado (paredes laterales + techo curvo + muro negro al fondo — CERO vacío visible!)
        b_sc.add_box((-2.35, tunnel_cy, 1.4), (0.70, 6.6, 5.4), mats["pitch_black"])
        b_sc.add_box((2.35, tunnel_cy, 1.4), (0.70, 6.6, 5.4), mats["pitch_black"])
        b_sc.add_box((0.0, tunnel_cy, 4.1), (5.4, 6.6, 0.65), mats["pitch_black"])
        b_sc.add_box((0.0, back_y, 1.4), (5.4, 0.75, 5.6), mats["pitch_black"])
        # Arco de piedra tallada + reja gruesa de hierro bajando hasta el lecho Z = -1.2 m
        b_sc.add_pointed_arch(Vector((-2.1, gy, 1.4)), Vector((2.1, gy, 1.4)), 3.7, 0.55, 0.75, mats["wet_stone"], 5)
        for rx in (-1.6, -1.07, -0.53, 0.0, 0.53, 1.07, 1.6):
            b_sc.add_cylinder((rx, gy, 1.15), 0.09, 0.09, 4.7, 6, mats["iron"])
        for rz in (-0.4, 0.8, 2.0):
            b_sc.add_box((0.0, gy, rz), (4.1, 0.16, 0.16), mats["iron"])
    objs.append(b_sc.finalize(col, uv_scale=0.22))

    b_sw = MeshBuilder("Catacombs_Stream_Walls")
    # Muros laterales de la galería hasta arranque de bóveda + bóveda ojival CURVA REAL (cero techo plano!)
    b_sw.add_box((-7.2 - wt * 0.5, st_cy, st_spring_z * 0.5 + 0.2), (wt, 28.8, st_spring_z + 0.4), mats["wet_stone"])
    b_sw.add_box((7.2 + wt * 0.5, st_cy + 3.0, st_spring_z * 0.5 + 0.2), (wt, 34.8, st_spring_z + 0.4), mats["wet_stone"])
    # Muro Sur (Y = 50.0): abierto en andén Oeste (X ∈ [-7.2, -2.0], Z = 0..5.4); cerrado en centro/Este
    b_sw.add_box((-4.6, STREAM_Y0 - wt * 0.5, 7.2), (5.4, wt, 3.8), mats["wet_stone"])
    b_sw.add_box((0.0, STREAM_Y0 - wt * 0.5, 6.4), (4.6, wt, 5.4), mats["wet_stone"])
    b_sw.add_box((4.6, STREAM_Y0 - wt * 0.5, st_apex_z * 0.5), (5.6, wt, st_apex_z), mats["wet_stone"])
    # Muro Norte (Y = 78.0): abierto en andén Este (X ∈ [+2.0, +7.2]); cerrado en Oeste/centro
    b_sw.add_box((-4.6, STREAM_Y1 + wt * 0.5, st_apex_z * 0.5), (5.6, wt, st_apex_z), mats["wet_stone"])
    b_sw.add_box((0.0, STREAM_Y1 + wt * 0.5, 6.4), (4.6, wt, 5.4), mats["wet_stone"])
    b_sw.add_box((4.6, STREAM_Y1 + wt * 0.5, 7.6), (5.4, wt, 2.8), mats["wet_stone"])
    # Pasillo conector Este desde la Galería del Riachuelo (Y = 78) hasta la Cámara del Jefe (Y = 84) con contrafuertes traslapados >= 1.0 m!
    b_sw.add_box((2.0 - wt * 0.5, 81.0, 3.6), (wt + 0.5, 8.0, 7.2), mats["boss_stone"])
    b_sw.add_box((7.2 + wt * 0.5, 81.0, 3.6), (wt + 0.5, 8.0, 7.2), mats["boss_stone"])
    b_sw.add_vault_shell(Vector((4.6, 81.0, 0.0)), "Y", 5.8, 8.2, 3.6, 6.2, 0.65, mats["boss_stone"], segs_per_side=4)
    b_sw.add_box((4.6, 81.0, 7.4), (7.6, 8.2, 1.8), mats["boss_stone"])
    # Bóveda ojival curva REAL sobre toda la Galería del Riachuelo (Y = 50..78) + arcos fajones fundidos a la curva
    b_sw.add_vault_shell(Vector((0.0, st_cy, 0.0)), "Y", 14.6, 29.2, st_spring_z, st_apex_z, 0.60, mats["stream_stone"], segs_per_side=5)
    for ay in (54.0, 60.0, 68.0, 74.0):
        b_decor.add_vault_shell(Vector((0.0, ay, 0.0)), "Y", 14.1, 0.55, st_spring_z, st_apex_z - 0.16, 0.32, mats["wet_stone"], segs_per_side=5)
    objs.append(b_sw.finalize(col, uv_scale=0.20))

    # ==================================================================================
    # ZONA 3: CÁMARA DEL JEFE — EL TRONO DEL ABISMO (Y ∈ [84, 140], 56 m x 42 m x 26 m)
    #   100% piedra gótica oscura #2B3036 (CERO pared negra, CERO textura de calaveras!)
    # ==================================================================================
    ba_cy = (BOSS_Y0 + BOSS_Y1) * 0.5  # 112.0
    ba_hw = 21.0
    ba_h = 26.0

    b_bf = MeshBuilder("BossArena_Floor")
    b_bf.add_box((0.0, ba_cy, -ft * 0.5), (42.8, 56.8, ft), mats["cracked_floor"])
    objs.append(b_bf.finalize(col, uv_scale=0.14))

    b_bw = MeshBuilder("BossArena_Walls")
    for side in (-1.0, 1.0):
        wx = side * (ba_hw + 0.55)
        b_bw.add_box((wx, ba_cy, ba_h * 0.5), (1.1, 57.6, ba_h), mats["boss_stone"])
        for wy in (90.0, 98.5, 107.0, 115.5, 124.0, 132.5):
            gx = side * (ba_hw - 0.12)
            b_bw.add_box((gx, wy, 11.2), (0.28, 3.4, 13.6), mats["abyssal_glass"])
            b_bw.add_box((gx - side * 0.18, wy, 11.2), (0.26, 0.28, 13.6), mats["boss_stone"])
            for mz in (7.5, 11.5, 15.5):
                b_bw.add_box((gx - side * 0.18, wy, mz), (0.24, 3.4, 0.24), mats["boss_stone"])

    # Muro Sur limpio (Y = 84.0) — 100% piedra gótica #2B3036, abierto únicamente en el pasillo Este (X ∈ [+2.0, +7.2], Z ∈ [0, 5.8])
    b_bw.add_box((-9.8, BOSS_Y0 - 0.55, ba_h * 0.5), (23.6, 1.1, ba_h), mats["boss_stone"])
    b_bw.add_box((14.4, BOSS_Y0 - 0.55, ba_h * 0.5), (14.4, 1.1, ba_h), mats["boss_stone"])
    b_bw.add_box((4.6, BOSS_Y0 - 0.55, 15.9), (5.4, 1.1, 20.2), mats["boss_stone"])

    # Muro Norte detrás del Trono (Y = 140.55) + 3 ventanales altos azul hielo
    b_bw.add_box((0.0, BOSS_Y1 + 0.55, ba_h * 0.5), (43.8, 1.1, ba_h), mats["boss_stone"])
    for ax in (-10.0, 0.0, 10.0):
        b_bw.add_box((ax, BOSS_Y1 - 0.12, 14.5), (3.4, 0.28, 15.0), mats["abyssal_glass"])
        b_bw.add_box((ax, BOSS_Y1 - 0.28, 14.5), (0.28, 0.26, 15.0), mats["boss_stone"])
    objs.append(b_bw.finalize(col, uv_scale=0.16))

    b_ba = MeshBuilder("BossArena_Arches")
    pier_ys = [86.0, 94.25, 102.75, 111.25, 119.75, 128.25, 136.75]
    for py in pier_ys:
        for side in (-1.0, 1.0):
            px = side * 18.8
            b_ba.add_cylinder((px, py, 10.2), 0.95, 0.82, 20.4, 8, mats["boss_stone"])
            b_ba.add_cylinder((px, py, 0.9), 1.35, 1.05, 1.8, 8, mats["obsidian"])
            b_ba.add_cylinder((px, py, 20.5), 0.90, 1.25, 0.9, 8, mats["boss_stone"])
        b_ba.add_pointed_arch(Vector((-18.8, py, 19.8)), Vector((18.8, py, 19.8)), ba_h - 0.6, 0.85, 0.95, mats["boss_stone"], 6)
    for i in range(len(pier_ys) - 1):
        y0, y1 = pier_ys[i], pier_ys[i + 1]
        for side in (-1.0, 1.0):
            px = side * 18.8
            b_ba.add_pointed_arch(Vector((px, y0, 13.5)), Vector((px, y1, 13.5)), 19.6, 0.75, 0.80, mats["boss_stone"], 4)

    # Bóveda estrellada 100% sellada + tapa exterior
    for side in (-1.0, 1.0):
        b_ba.add_box((side * 10.6, ba_cy, 23.8), (23.2, 57.6, 0.60), mats["starry_vault"], rot_euler=(0.0, side * math.radians(16), 0.0))
    b_ba.add_box((0.0, ba_cy, ba_h + 1.4), (44.0, 58.4, 0.80), mats["obsidian"])
    objs.append(b_ba.finalize(col, uv_scale=0.14))

    b_bt = MeshBuilder("BossArena_Throne")
    ty = 133.0
    b_bt.add_box((0.0, ty - 1.2, 0.175), (15.0, 9.6, 0.35), mats["boss_stone"])
    b_bt.add_box((0.0, ty - 0.4, 0.525), (12.8, 7.8, 0.35), mats["boss_stone"])
    b_bt.add_box((0.0, ty + 0.4, 0.875), (10.6, 6.0, 0.35), mats["boss_stone"])
    tz = 1.05
    b_bt.add_box((0.0, ty + 1.2, tz + 0.65), (4.0, 2.8, 1.30), mats["obsidian"])
    b_bt.add_box((0.0, ty + 2.35, tz + 2.75), (3.8, 0.65, 5.50), mats["obsidian"])
    for sx, sh_sp in ((-1.6, 1.4), (-0.8, 1.8), (0.0, 2.4), (0.8, 1.8), (1.6, 1.4)):
        b_bt.add_cylinder((sx, ty + 2.35, tz + 5.5 + sh_sp * 0.45), 0.24, 0.03, sh_sp, 6, mats["obsidian"])
    for s in (-1.0, 1.0):
        b_bt.add_box((s * 1.75, ty + 1.1, tz + 1.55), (0.55, 2.6, 1.10), mats["obsidian"])
        b_bt.add_box((s * 1.75, ty - 0.15, tz + 2.15), (0.65, 0.65, 0.35), mats["gold_trim"])
    b_bt.add_pointed_arch(Vector((-5.2, ty + 3.4, tz + 4.0)), Vector((5.2, ty + 3.4, tz + 4.0)), tz + 16.0, 0.85, 0.95, mats["obsidian"], 6)
    for s in (-1.0, 1.0):
        b_bt.add_cylinder((s * 5.2, ty + 3.4, tz + 3.5), 0.72, 0.62, 7.0, 8, mats["obsidian"])
    objs.append(b_bt.finalize(col, uv_scale=0.25))

    objs.append(b_decor.finalize(col, uv_scale=0.22))
    objs.append(b_runes.finalize(col, unit_quad_uv=True))
    return objs


def setup_eevee(res_x: int, res_y: int) -> None:
    scene = bpy.context.scene
    avail = [e.identifier for e in bpy.types.RenderSettings.bl_rna.properties["engine"].enum_items]
    scene.render.engine = "BLENDER_EEVEE" if "BLENDER_EEVEE" in avail else avail[0]
    scene.render.resolution_x = res_x
    scene.render.resolution_y = res_y
    scene.render.resolution_percentage = 100
    scene.render.image_settings.file_format = "PNG"
    vt = [i.identifier for i in scene.view_settings.bl_rna.properties["view_transform"].enum_items]
    scene.view_settings.view_transform = "AgX" if "AgX" in vt else "Filmic"
    scene.view_settings.exposure = 0.35

    world = bpy.data.worlds.new("CatacombsV2World")
    scene.world = world
    bg = world.node_tree.nodes.get("Background")
    if bg:
        bg.inputs["Color"].default_value = (0.03, 0.04, 0.06, 1.0)
        bg.inputs["Strength"].default_value = 0.35


def point_at(obj: bpy.types.Object, target: Vector) -> None:
    obj.rotation_euler = (target - obj.location).to_track_quat("-Z", "Y").to_euler()


def render_qa_views(vault_obj: bpy.types.Object) -> None:
    setup_eevee(1280, 720)
    temp: list[bpy.types.Object] = []

    def add_pt(name: str, loc: Vector, energy: float, color: tuple[float, float, float]) -> None:
        ld = bpy.data.lights.new(name, type="POINT")
        ld.energy = energy
        ld.color = color
        ld.use_shadow = False
        lo = bpy.data.objects.new(name, ld)
        lo.location = loc
        ru.link_object(lo)
        temp.append(lo)

    # Luces cálidas en el laberinto 7x7
    for cx, cy in ((3, 0), (3, 1), (5, 1), (5, 3), (3, 3), (1, 2), (4, 4), (1, 4), (2, 5)):
        px, py = cell_center(cx, cy)
        add_pt(f"Lab_{cx}_{cy}", Vector((px, py, 3.0)), 850.0, (1.0, 0.65, 0.30))

    # Luces cian + luz superior fría en Cámara del Jefe para que brillen arcos y techo estrellado
    for y in (94.0, 110.0, 126.0):
        add_pt(f"BossCyanL_{y}", Vector((-16.0, y, 11.0)), 4200.0, (0.35, 0.76, 0.96))
        add_pt(f"BossCyanR_{y}", Vector((16.0, y, 11.0)), 4200.0, (0.35, 0.76, 0.96))
        add_pt(f"BossVaultUp_{y}", Vector((0.0, y, 21.5)), 4800.0, (0.55, 0.80, 1.0))
    add_pt("BossThroneSpot", Vector((0.0, 127.0, 10.0)), 3600.0, (0.70, 0.88, 1.0))

    cam_d = bpy.data.cameras.new("QACam")
    cam_o = bpy.data.objects.new("QACam", cam_d)
    ru.link_object(cam_o)
    bpy.context.scene.camera = cam_o
    temp.append(cam_o)

    # 1. qa_catacombs_vault_skulls.png — Bóveda curva real + osario gritty + símbolo de secta en rojo sangre
    px0, py0 = cell_center(3, 1)
    cam_d.lens = 21.0
    cam_o.location = Vector((px0 - 1.2, py0 - 4.8, 2.1))
    point_at(cam_o, Vector((px0 + 1.8, py0 + 2.2, 2.7)))
    bpy.context.scene.render.filepath = str(ru.PREVIEWS_DIR / "qa_catacombs_vault_skulls.png")
    bpy.ops.render.render(write_still=True)

    # 2. qa_boss_chamber_clean.png — Cámara del Jefe limpia (cero pared negra, cero calaveras, arcos superiores bien visibles)
    cam_d.lens = 18.0
    cam_o.location = Vector((0.0, BOSS_Y0 + 3.5, 5.5))
    point_at(cam_o, Vector((0.0, 132.0, 11.0)))
    bpy.context.scene.render.filepath = str(ru.PREVIEWS_DIR / "qa_boss_chamber_clean.png")
    bpy.ops.render.render(write_still=True)

    # 3. qa_catacombs_maze_top.png — Vista cenital del laberinto 7x7 (ocultando temporalmente la bóveda solo para el render cenital)
    vault_obj.hide_render = True
    add_pt("MazeTopLight", Vector((0.0, 24.5, 42.0)), 45000.0, (1.0, 0.90, 0.78))
    cam_d.lens = 24.0
    cam_o.location = Vector((0.0, 24.5, 62.0))
    point_at(cam_o, Vector((0.0, 24.5, 0.0)))
    bpy.context.scene.render.filepath = str(ru.PREVIEWS_DIR / "qa_catacombs_maze_top.png")
    bpy.ops.render.render(write_still=True)
    vault_obj.hide_render = False

    # 4. qa_catacombs_junction_sealed.png — Verificación de la unión Laberinto <-> Galería del Riachuelo 100% sellada
    add_pt("JuncLight1", Vector((-5.5, 46.5, 3.2)), 1100.0, (1.0, 0.72, 0.38))
    add_pt("JuncLight2", Vector((-4.6, 53.5, 3.8)), 1400.0, (0.70, 0.85, 1.0))
    cam_d.lens = 19.0
    cam_o.location = Vector((-6.2, 44.5, 2.2))
    point_at(cam_o, Vector((-4.6, 56.0, 2.2)))
    bpy.context.scene.render.filepath = str(ru.PREVIEWS_DIR / "qa_catacombs_junction_sealed.png")
    bpy.ops.render.render(write_still=True)

    for o in temp:
        bpy.data.objects.remove(o, do_unlink=True)


def main() -> None:
    ru.ensure_output_dirs()
    ru.clear_scene()
    mats = make_materials()
    col = bpy.data.collections.new("Basilica_Catacombs_V2")
    bpy.context.scene.collection.children.link(col)
    objs = build_catacombs(col, mats)

    bpy.ops.object.select_all(action="DESELECT")
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)

    sub_stats = {o.name: ru.count_triangles([o]) for o in objs}
    max_sub = max(sub_stats.values())
    min_v, max_v = ru.compute_world_bounds(objs)
    sz_m = max_v - min_v
    sz_s = sz_m * ru.M_TO_STUD

    out_glb = ru.export_glb(objs, "Basilica_Catacombs.glb")
    vault_obj = next(o for o in objs if o.name == "Catacombs_Labyrinth_Vaults")
    render_qa_views(vault_obj)

    report = {
        "Basilica_Catacombs.glb": {
            "path": str(out_glb),
            "total_triangles": sum(sub_stats.values()),
            "max_subobject_triangles": max_sub,
            "all_under_9000": max_sub < 9000,
            "subobjects": sub_stats,
            "dimensions_m": [round(sz_m.x, 2), round(sz_m.y, 2), round(sz_m.z, 2)],
            "dimensions_studs": [round(sz_s.x, 1), round(sz_s.y, 1), round(sz_s.z, 1)],
            "min_z_m": round(min_v.z, 3),
            "max_z_m": round(max_v.z, 3),
        }
    }

    print("=== BASILICA_CATACOMBS_V2_QA_JSON_BEGIN ===")
    print(json.dumps(report, indent=2))
    print("=== BASILICA_CATACOMBS_V2_QA_JSON_END ===")


if __name__ == "__main__":
    main()
