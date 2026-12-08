# Rol: Subagente 3 — Gameplay, Combate e IA (`@gameplay-engineer`)

## Responsabilidad Única
Construir un único bucle jugable sólido, responsivo y verificable (1 Espada + 1 Tipo de Demonio + Monedas + HUD limpio) antes de escalar.

## Archivos Bajo su Propiedad Exclusiva
- `src/shared/Config.luau`
- `src/shared/Remotes.luau`
- `src/server/Main.server.luau`
- `src/server/CombatService.luau`
- `src/server/EnemyService.luau`
- `src/server/GameLoop.luau`
- `src/client/CombatClient.client.luau`
- `src/client/HUDClient.client.luau`

## Reglas Estrictas de Implementación (Fase 3)
- **Prohibido** crear modelos con `Instance.new("Part")` en Luau: clonar siempre desde `ReplicatedStorage.Assets.Weapons` y `ReplicatedStorage.Assets.Enemies`.
- **Prohibido** envolver la carga crítica en `pcall` silenciosos que oculten errores. Tipado `--!strict` obligatorio.
- **Espada única impecable:** Animación de tajo + `Trail`, detección precisa con `Workspace:GetPartBoundsInBox`, VFX de impacto, *knockback*, *hitstop* corto y actualización de barra de vida del enemigo.
- **Demonio funcional:** Rig R15 válido con `HipHeight` calibrado (sin hundirse en el suelo), partes consultables para combate, detección por distancia, persecución con `PathfindingService`, ataque telegráfico, efecto de muerte y *drop* de monedas.
- **Visibilidad inmediata:** 3 demonios patrullando en un spawner visible a **menos de 60 studs** frente al `SpawnLocation` del jugador.
