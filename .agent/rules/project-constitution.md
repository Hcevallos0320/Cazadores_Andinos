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
6. **Archivado Automático de Referencias de Personajes:** De ahora en adelante, siempre que el usuario adjunte o entregue una imagen de referencia **únicamente de personajes** (enemigos, jefes, NPCs o vendedores — nunca capturas de Studio ni edificios), guardarla automáticamente en `assets/references/` con nombre descriptivo claro.
7. **Limpieza Obligatoria de Modelos Viejos (`.fbx` / `.glb` y Prefabs):** Cada vez que se genere e importe un personaje nuevo (`Aya Huma`, `Iwia`, vendedores u otros), eliminar automáticamente los archivos `.fbx`/`.glb` anteriores de ese personaje en `assets/exports/` y borrar sus prefabs obsoletos en `ReplicatedStorage` / `Workspace` para evitar duplicados o confusión en Studio.
8. **Pintado Directo por `MeshPart` y Emisivos Separados en Roblox Studio:** Al importar cualquier modelo desde Blender, separar siempre los elementos emisivos (ojos, núcleos mágicos) en su propia sub-malla independiente para que el `Material = Enum.Material.Neon` nunca tiña toda la pieza, y aplicar pintado directo (`Color` + `Material` de Roblox) a cada `MeshPart` mediante Roblox Studio MCP si alguna malla llega gris/sin color.
