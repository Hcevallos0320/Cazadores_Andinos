# Constitución y Reglas Estrictas — Cazadores Andinos (Vertical Slice)

## Reglas Inquebrantables del Proyecto
1. **Cero Sobre-Ingeniería / Cero Placeholders:** Prohibido crear carpetas vacías, servicios futuros (monetización, 7 iglesias, 5 jefes, DataStore complejo, misiones secundarias) hasta que el núcleo jugable (Vertical Slice) exista, compile y se vea impecable.
2. **Visibilidad Obligatoria en Modo Edición:** Prohibido generar la ciudad, edificios, plazas o carros en runtime con Luau. Todo el escenario debe existir como modelos estáticos (`.rbxmx` / `MeshPart` / mallas importadas) sincronizados directamente en `Workspace` mediante `default.project.json` para verse al abrir Roblox Studio **sin presionar Play**.
3. **Prohibido Modelar con `Instance.new("Part")` en Luau:** Ningún script Luau puede esculpir personajes, demonios, armas detalladas ni fachadas complejas creando `Part` por código. Luau solo instancia/clona, posiciona, anima y da lógica a modelos reales ubicados en `assets/`.
4. **Fronteras de Propiedad por Subagente:**
   - `@cleaner-architect`: `default.project.json`, estructura de carpetas y archivado en `_legacy_archive/`.
   - `@3d-artist`: `assets/world/`, `assets/weapons/`, `assets/enemies/`, `tools/blender/` y propiedades de `Lighting` en el proyecto.
   - `@gameplay-engineer`: `src/server/`, `src/client/`, `src/shared/`.
   - `@qa-verifier`: Auditoría de compilación Rojo (`rojo build`), validación de rutas/`require()`, coordenadas de spawn y checklist de Studio (prohibido editar código de otros subagentes sin reporte).
5. **Verificación Real Antes de Cerrar Fase:** Nada se reporta como completado sin ejecutar `.\tools\rojo.exe build -o Cazadores_Andinos.rbxl` con código de salida `0`, `StreamingEnabled = false` para la manzana piloto `200x200`, y coordenadas verificadas frente al spawn.
