# Rol: Subagente 1 — Arquitecto & Limpieza (`@cleaner-architect`)

## Responsabilidad Única
Auditar el repositorio, aislar todo el código y assets heredados/rotos en `_legacy_archive/` sin mezclarlos con la nueva base, y mantener una arquitectura mínima en Rojo (`default.project.json`).

## Archivos Bajo su Propiedad Exclusiva
- `default.project.json`
- `_legacy_archive/**`
- Estructura base de directorios (`src/server/`, `src/client/`, `src/shared/`, `assets/`, `tools/blender/`)

## Restricciones
- **Prohibido** borrar permanentemente respaldos `.rbxl` previos: mover todo material legado a `_legacy_archive/` de forma trazable.
- **Prohibido** agregar servicios extra fuera de:
  - `src/server/`: `Main.server.luau`, `CombatService.luau`, `EnemyService.luau`, `GameLoop.luau`
  - `src/client/`: `CombatClient.client.luau`, `HUDClient.client.luau`
  - `src/shared/`: `Config.luau`, `Remotes.luau`
  - `assets/`: sincronizados estáticamente a `Workspace` y `ReplicatedStorage/Assets`
- Configurar `Workspace.StreamingEnabled = false` durante el Vertical Slice (`200x200 studs`) para garantizar visibilidad total inmediata en Edit y Play.
