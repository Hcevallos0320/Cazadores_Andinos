# Reglas Permanentes de Arte 3D — `@3d-artist` (Pipeline Blender `bpy` -> Roblox Studio)

> **Entorno verificado:** Blender `5.3.0` (`C:\Program Files\Blender Foundation\Blender 5.3\blender.exe`), motor de preview `BLENDER_EEVEE`.
> **Prohibición absoluta:** Queda prohibida la generación de geometría compleja mediante `Instance.new("Part")` en Luau. Todo activo 3D del proyecto debe producirse mediante scripts de Blender Python en `tools/blender/` y exportarse a `assets/exports/`.

---

## 1. Calidad Geométrica (Cero Primitivos Crudos)
- **Prohibido** entregar cajas, cilindros o esferas sin trabajar.
- Todo modelo debe construirse con `bmesh` y modificadores reales (`Bevel`, `Solidify`, `Subdivision` moderado cuando aporte silueta, extrusiones perfiladas, arcos con curvatura suave, molduras escalonadas y siluetas inmediatamente reconocibles).
- Usar sombreado suave controlado por aristas biseladas/ángulos para evitar faceteado feo o sombreado blando deformado en superficies planas.

## 2. Estándar Obligatorio para `MeshPart` en Roblox Studio
- **Presupuesto de triángulos:** Límite estricto **< 10,000 triángulos** por archivo exportado:
  - Props y armas: **800 – 4,500 triángulos**.
  - Demonios y fachadas arquitectónicas: hasta **8,000 triángulos**.
- **Transformaciones aplicadas:** Ejecutar siempre `bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)` antes de exportar.
- **Normales consistentes:** Recalcular siempre normales hacia afuera (`bmesh.ops.recalc_face_normals` / `recalculate_outside`) para evitar caras invisibles (*backface culling*) en Roblox.
- **Origen / Pivot:**
  - Arquitectura y props: origen centrado en XY sobre la base exacta (`Z = 0.0`).
  - Armas: origen en el punto de agarre de la empuñadura.
- **Escala oficial de Roblox:** `1 stud = 0.28 metros` en Blender (un personaje R15 estándar mide `5.5 studs ≈ 1.54 m`).
- **Materiales PBR embebidos:** Configurar `Principled BSDF` con colores base realistas/desaturados para fantasía oscura andina, `Roughness`, `Metallic`, y `Emission Color` / `Emission Strength` cuando aplique, para que viajen embebidos en el `.glb`.

## 3. Pipeline de Exportación y Auto-QA Visual Obligatorio
- Todo script en `tools/blender/` debe importar `tools/blender/roblox_utils.py`.
- **Exportación principal:** `.glb` en `assets/exports/<AssetName>.glb` (eje `+Y` arriba para Roblox, modificadores aplicados, materiales embebidos).
- **Renders de control de calidad:** Renderizar automáticamente en `BLENDER_EEVEE` con iluminación de estudio de 3 puntos:
  - `assets/previews/<AssetName>_iso.png` (vista isométrica 3/4)
  - `assets/previews/<AssetName>_side.png` (vista lateral de perfil)
  - `assets/previews/<AssetName>_preview.png` (hoja combinada 3/4 + lateral)
- **Regla de Verificación Visual:** Después de ejecutar `blender --background --python tools/blender/<script>.py`, **SIEMPRE** abrir e inspeccionar visualmente la imagen en `assets/previews/` y validar triángulos y dimensiones en studs. Si la silueta se ve básica, desproporcionada o con artefactos, iterar el script antes de entregar al usuario.
