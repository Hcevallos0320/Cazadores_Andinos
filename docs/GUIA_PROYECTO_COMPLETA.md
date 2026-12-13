# Guía Completa del Proyecto — **Cazadores Andinos: La Basílica**

> **Estado del Proyecto:** Vertical Slice jugable y en expansión (Objetivo de lanzamiento: **24 de diciembre**)  
> **Repositorio GitHub:** `https://github.com/Hcevallos0320/Cazadores_Andinos.git`  
> **Motor y Stack:** Roblox Studio + Luau (`--!strict`) + Rojo + Blender 5.3.0 + **Antigravity con Blender MCP y Roblox Studio MCP**

---

## 1. Visión del Proyecto y Ciclo de Juego

**Cazadores Andinos: La Basílica** es un **Action-RPG de fantasía oscura ecuatoriana** desarrollado en Roblox, ambientado en una versión sombría y mítica de la **Basílica del Voto Nacional de Quito** rodeada por la Cordillera de los Andes y un volcán activo.

En lugar de enemigos genéricos, el juego toma leyendas y figuras del folclore ecuatoriano (**Aya Huma**, **Cantuña**, **La Dama Tapada**, **La Tunda**, **El Chuzalongo**, **Bella Aurora** e **Iwia**) reinterpretadas en estética *stylized low-poly dark fantasy* con combate exigente tipo *Souls-like* (esquive con *i-frames*, bloqueo, *Parry* perfecto, gestión de *Stamina* y habilidades andinas).

```mermaid
flowchart LR
    A["Paseo Comercial\n(Zona Segura: Vendedores + Cantuña)"] --> B["Plaza de la Basílica\n(Combate exterior + Volcán activo)"]
    B -->|"Portón Central\n(SafeTeleport)"| C["Interior de la Basílica\n(3 Pisos + Sacristía + Reliquias)"]
    C -->|"Llave de la Linterna\n(Piso 4)"| D["Cámara del Minijefe\n(La Tunda)"]
    C -->|"Escalinata Subterránea"| E["Catacumbas 7x7\n(Laberinto + Riachuelo + Piedra de Cantuña)"]
    E --> F["Trono del Abismo\n(Jefe Final: Iwia)"]
```

---

## 2. Todo lo que YA Tenemos Construido (Inventario Real)

### 2.1 Escenarios y Mapas (100% Jugables y Conectados)
1. **Paseo Comercial (Zona Segura):**
   - Área segura junto al `SpawnLocation` donde los enemigos no entran ni atacan.
   - 3 tiendas transitables, 2 módulos de casas coloniales quiteñas (`ColonialHouse_A.glb` y `ColonialHouse_B.glb`), iluminación colonial cálida y los 4 NPCs principales (Cantuña y los 3 vendedores).
2. **Plaza de la Basílica y Entorno Andino Exterior:**
   - Fachada monumental de la Basílica (`01_Basilica`) con sus 3 portones de madera arqueados y herrajes de bronce.
   - **Volcán Andino Activo (`Workspace.AndeanVolcano`):** Erupciona automáticamente cada `75–110 s` durante `12 s` (`VolcanoService.luau` + `VolcanoClient.client.luau`) con lava emisiva, rugido 3D, lluvia de ceniza en la plaza y temblor de cámara **solo en exteriores**.
   - **Bosque Andino (`Workspace.AndeanForest`):** 155 modelos low-poly (pinos andinos, árboles retorcidos de páramo, arbustos y rocas con musgo), río serpenteante con escalinata lateral y cordillera 360° con atmósfera volcánica.
3. **Interior de la Basílica (`Workspace.BasilicaInteriorChamber` — 3 Pisos + Torre):**
   - **Piso 1:** Nave principal de mármol geométrico, columnas góticas esbeltas, Altar Mayor, **Sacristía** (Oeste), **Sala de Reliquias** (Este) y bajada real (sin pisos invisibles) a las Catacumbas.
   - **Piso 2:** Galerías ampliadas y 2 salas superiores conectadas con arcos ojivales reales y barandillas decorativas (`CanCollide = false` para cero trabas).
   - **Piso 3:** Puente metálico interior bajo techo 100% sellado (cero cielo visible).
   - **Piso 4 (Torre de la Linterna):** Cámara del Minijefe detrás de `MiniBoss_LockedGate` (requiere `HasLanternKey`).
4. **Catacumbas Laberínticas (`Workspace.CatacombsChamber`):**
   - Laberinto subterráneo de cuadrícula `7 × 7` con bóvedas curvas reales, osarios, símbolos rituales, 8 puntos de spawn de enemigos (`CatacombsEnemySpawns`), galería de riachuelo con audio 3D de agua corriendo y la **Arena del Trono** (`BossArena_Throne3`).
   - Todas las uniones están selladas con traslape sólido (cero rendijas al vacío).
5. **Sistema de Portales Blindado (`BasilicaPortalService.luau`):**
   - Función universal `SafeTeleport(player, targetCFrame)` en los 6 portales (Plaza ↔ Basílica, Basílica ↔ Catacumbas, Puente ↔ Cámara de La Tunda): congela al jugador, fuerza `RequestStreamAroundAsync`, hace Raycast al piso y estabiliza física para que sea imposible caer al vacío.

---

### 2.2 Enemigos y Jefes Implementados

Todos los enemigos están en `ReplicatedStorage.Assets.Enemies`, animados proceduralmente con `Motor6D` (`ProceduralAnimator.luau`) y conectados a VFX centralizados (`EnemyVFXController.luau`):

| Personaje | Tipo / Prefab | Vida (HP) | XP / Recompensa | Mecánicas y Ataques Principales |
| :--- | :--- | :---: | :---: | :--- |
| **Aya Huma** | Enemigo base (`AyaHuma.fbx`) | `210 HP` | `+45 XP` (`+90 XP` Catacumbas) | *Strafe* táctico a `14 studs`, combo de 2 golpes con revés (`0.35 s`), ataque pesado retrasado (`0.75 s` con destello ámbar), estocada de cierre (`16–26 studs`) y salto atrás defensivo tras recibir 3 golpes seguidos. |
| **El Chuzalongo** | Élite Tanque (`ElChuzalongo.fbx`) | `420 HP` | `+140 XP` | Caminata pesada (`WalkSpeed = 12`). **Tajo de Arrastre** con chispas, **Aplastamiento con Espinas** (onda expansiva en suelo) y **Embestida Blindada** con empuje. |
| **Bella Aurora** | Élite Nigromante (`BellaAurora.fbx`) | `260 HP` | `+160 XP` | Mantiene distancia (`18–28 studs`), dispara **Proyectiles Necróticos**, empuja con **Pulso de Repulsión** (`< 8 studs`) e invoca hasta **5 Esqueletos de Aurora** (`55 HP`, `+10 XP`, con cráneo esculpido low-poly; colapsan todos al morir ella). |
| **La Dama Tapada** | Élite Terror (`LaDamaTapada.fbx`) | `360 HP` | `+150 XP` | Flota con incensario humeante y **llanto 3D distante** (`RollOff 12–65`). Si mata al jugador, dispara una **cinemática de terror en primer plano (`1.8 s`)** con grito y restauración segura de cámara (`DeathCinematicController.luau`). |
| **La Tunda — Acechadora Carmesí** | Minijefe (`LaTunda_MiniBoss.fbx`) | `1,300 HP` | `+300 XP` + `350` monedas | Rápida (`WalkSpeed = 19`), 4 brazos con garras y cola articulada de 3 segmentos (`Tail_1/2/3`). **Ráfaga de Garras**, **3 Dardos Carmesí** a distancia y **Latigazo del Abismo** (barrido de `200°` y `18 studs` con aviso rojo en el suelo). |
| **Iwia — Señor del Abismo** | Jefe Final (`Iwia_FinalBoss.fbx`) | `3,000 HP` | `+800 XP` + `1,000` monedas | Colosal (`18.5 studs` / `5.4 m`), 6 brazos. Inicia sentado en el trono e invulnerable; despierta a `< 38 studs`. **2 Fases** (a `<= 1,500 HP` onda de choque y `-25%` cooldowns): Combo Colosal (barrido `180°` + golpe vertical *parryable*), 3 Orbes Oscuros y **Pilares del Abismo** encadenados. |

---

### 2.3 NPCs de la Zona Segura y Misiones

Los 4 NPCs de la Zona Segura fueron reconstruidos sobre **Avatares R15 nativos estilizados** (rostros expresivos, poses propias y accesorios soldados con `WeldConstraint`):

1. **Cantuña (`Cantuna_NPC`):** Ubicado en la Zona Segura mirando al spawn (`ProximityPrompt: "Hablar con Cantuña"`).
   - **Sistema de Misiones Crípticas (`QuestService.luau` + `QuestDialogClient.client.luau`):** Arquitectura modular sin flechas ni marcadores en pantalla.
   - **Misión 1 (*"La Piedra que Faltó"*):** Cantuña da una pista poética; el jugador debe explorar las Catacumbas y encontrar `Cantuña_MissingStone` (brillo ámbar tenue solo al acercarse a `< 14 studs`) para ganar `+250 XP` y `+250` monedas.
2. **El Chamán (`PotionVendor_Chaman`):** Vendedor de pociones de curación y consumibles.
3. **El Espadachín (`WeaponVendor_Espadachin`):** Vendedor de armas y de las **3 Habilidades Especiales (Q, E, R)** comprables y mejorables del nivel 1 al 5.
4. **La Monja (`ShieldVendor_Monja`):** Vendedora de escudos y mejoras defensivas.

---

### 2.4 Sistemas de Combate, Progresión RPG, Audio y VFX

- **Combate Fluido (`CombatController.luau` + `CombatClient.client.luau` + `CombatService.luau`):**
  - Combo de 3 golpes con animaciones `Motor6D` distintas y estela en la espada (sin paso forzado bloqueante).
  - **Dash / Esquive (`Shift Tap` o `Ctrl`):** Cancelación inmediata de ataque (*animation cancel*), cuesta `20` de Resistencia, otorga `0.28 s` de *i-frames*, estela de viento (`Trail`) y sonido de corte de aire (*whoosh*).
  - **Correr (`Shift` mantenido):** Sube `WalkSpeed` de `16` a `25` consumiendo Resistencia.
  - **Bloqueo (`F` o Clic Derecho) y Parry Perfecto:** Bloquea `70%` del daño; si se presiona justo antes del impacto (`0.28 s`), activa **Parry Perfecto** con destello metálico, aturdimiento del enemigo y ventana de *Riposte*.
  - **Modo Celestial (20 golpes seguidos):** Potencia el daño `×1.5`.
- **Progresión RPG (`ProgressionService.luau` + `ProgressionHUD.client.luau`):**
  - Curva de XP: `100 * (Nivel ^ 1.35)`. Al subir de nivel restaura Vida/Resistencia al `100%` y otorga **+3 Puntos de Mejora**.
  - Panel de Personaje (`TAB` o botón HUD) con 4 atributos: **Vitalidad (`+20 HP`)**, **Resistencia (`+15 Stamina`)**, **Defensa (`+2.5%` reducción, tope `55%`)** y **Maestría (`+8%` daño de habilidades y menor cooldown)**.
  - **3 Habilidades Especiales (barra inferior, niveles 1–5):**
    - **`Q` — Tajo del Cóndor:** Onda cortante frontal de viento.
    - **`E` — Golpe Sísmico Andino:** Impacto radial en el suelo con daño en área.
    - **`R` — Furia del Volcán:** Explosión volcánica de alto daño y empuje.
- **Audio Sombrío Dinámico (`SoundController.luau` + `AudioBoot.client.luau`):**
  - Transiciones suaves (*crossfade* de `1.8 s`) entre `Plaza`, `Basilica`, `Catacombs` y `BossIwia` con `ReverbSoundEffect` y `EqualizerSoundEffect` oscuros, botón de silencio/volumen en el HUD y todos los `SoundId` verificados en Studio.

---

## 3. Mapa de Carpetas del Repositorio

```text
Cazadores/
├── Cazadores_Andinos.rbxl          # Archivo principal de Roblox Studio (escenarios, prefabs y lighting)
├── default.project.json            # Mapeo de Rojo (src/ -> ReplicatedStorage, ServerScriptService, StarterPlayer)
├── .agent/rules/
│   └── project-constitution.md     # Las 8 reglas obligatorias que sigue Antigravity
├── docs/
│   └── GUIA_PROYECTO_COMPLETA.md   # Esta guía de onboarding
├── assets/
│   ├── exports/                    # Modelos .fbx y .glb activos (limpios, sin duplicados viejos)
│   ├── references/                 # Imágenes de referencia ÚNICAMENTE de personajes (17 imágenes)
│   └── previews/                   # Renders de control de calidad de Blender
├── tools/
│   ├── rojo.exe                    # Binario de Rojo listo para usar en Windows
│   ├── blender/                    # Scripts Python de modelado (Basílica, Catacumbas, Casas, etc.)
│   └── studio/                     # Scripts auxiliares de montaje para Studio
└── src/
    ├── shared/                     # Módulos compartidos (ProceduralAnimator, Config, Remotes, etc.)
    ├── server/                     # Servicios de servidor (Combat, Enemy, EliteEnemy, MiniBoss, Boss, Progression, Quest, Vendor, Volcano, BasilicaPortal)
    └── client/                     # Controladores y HUDs (CombatController, SoundController, EnemyVFXController, DeathCinematicController, BossHUD, ProgressionHUD, QuestDialog, VendorShop, VolcanoClient)
```

---

## 4. Guía Paso a Paso: Cómo Configurar tu PC y Conectar Antigravity + Blender MCP + Roblox Studio MCP

Sigue estos **6 pasos en orden** en Windows para quedar 100% listo para programar, modelar en Blender en vivo y editar Roblox Studio directamente desde Antigravity.

### Paso 1: Clonar el Repositorio y Abrir el Proyecto
Abre **PowerShell** en tu carpeta de documentos y ejecuta:

```powershell
git clone https://github.com/Hcevallos0320/Cazadores_Andinos.git Cazadores
cd Cazadores
```

1. Abre **Antigravity** y abre la carpeta `Cazadores` como tu workspace.
2. Verifica que tengas instalados:
   - **Blender 5.3.0** (o 4.x/5.x compatible).
   - **Roblox Studio** (con el plugin de **Rojo** instalado).

---

### Paso 2: Instalar `uv` y `uvx` (Necesario para Blender MCP)
En **PowerShell**, ejecuta:

```powershell
powershell -ExecutionPolicy Bypass -Command "irm https://astral.sh/uv/install.ps1 | iex"
```

Cierra y vuelve a abrir PowerShell, y comprueba que quedó instalado:

```powershell
uvx --version
```

> [!TIP]
> Toma nota de la ruta exacta de `uvx.exe` ejecutando `(Get-Command uvx).Source`. Normalmente es `C:\Users\<TU_USUARIO>\.local\bin\uvx.exe`.

---

### Paso 3: Configurar `mcp_config.json` en Antigravity
Busca tu versión actual de `StudioMCP.exe` de Roblox ejecutando en PowerShell:

```powershell
Get-ChildItem "$env:LOCALAPPDATA\Roblox\Versions" -Recurse -Filter "StudioMCP.exe" | Select-Object -ExpandProperty FullName
```

Luego abre (o crea) el archivo de configuración MCP de Antigravity en:
`C:\Users\<TU_USUARIO>\.gemini\config\mcp_config.json`

Pega esta configuración **reemplazando `<TU_USUARIO>` y la ruta exacta de `StudioMCP.exe`**:

```json
{
  "mcpServers": {
    "blender": {
      "command": "C:\\Users\\<TU_USUARIO>\\.local\\bin\\uvx.exe",
      "args": [
        "blender-mcp"
      ]
    },
    "roblox-studio": {
      "command": "C:\\Users\\<TU_USUARIO>\\AppData\\Local\\Roblox\\Versions\\<TU_VERSION_ROBLOX>\\StudioMCP.exe",
      "args": [
        "--stdio"
      ]
    }
  }
}
```

> [!IMPORTANT]
> Guarda el archivo sin errores de comas ni llaves y **reinicia Antigravity** para que cargue ambos servidores MCP.

---

### Paso 4: Conectar Blender en Vivo (`MCP for Blender`)
1. Descarga el archivo `addon.py` del repositorio oficial de `blender-mcp` (`ahujasid/blender-mcp`).
2. Abre **Blender**, ve a **`Edit → Preferences → Add-ons`** → haz clic en la flecha superior derecha **`Install from Disk...`** → selecciona `addon.py` y **activa la casilla** de **`Interface: Blender MCP` / `MCP for Blender`**.
3. En la pantalla principal de Blender, **coloca el cursor del mouse encima del Viewport 3D** (donde está el cubo) y presiona la tecla **`N`** para abrir el panel lateral derecho.
4. Haz clic en la pestaña **`MCP for Blender`** (o **`BlenderMCP`**) en el borde derecho.
5. Haz clic en el botón **`Connect to MCP server`** (o **`Start MCP Server`**). Debe mostrarte conectado en `localhost:9876`.

> [!WARNING]
> **Regla de oro de Blender MCP:** Cuando trabajes en vivo con Blender conectado por MCP, **nunca** pidas ni ejecutes `bpy.ops.wm.read_factory_settings()` porque eso reinicia Blender y desconecta el servidor MCP. Para limpiar la escena se borran los objetos/mallas manualmente en Python.

---

### Paso 5: Conectar Roblox Studio en Vivo (`Roblox Studio MCP`) y Rojo
1. Abre `Cazadores_Andinos.rbxl` en **Roblox Studio**.
2. En la barra superior derecha abre el **Asistente (Assistant)** → ícono de **`⋯` / Configuración del asistente → Servidores MCP**.
3. Activa la opción **`Habilitar Studio como servidor MCP`** (si aparece el botón de conexión rápida para Antigravity, actívalo). Verás el indicador verde **`1 cliente conectado`**.
4. **Sincronización de código con Rojo:** En una terminal dentro de la raíz del proyecto (`Cazadores`), ejecuta:

```powershell
.\tools\rojo.exe serve default.project.json
```

5. En Roblox Studio, abre el plugin de **Rojo** → **`Connect`** (`localhost:34872`) → **`Accept`**. A partir de ese momento, todo cambio en `src/` se sincroniza al instante en Studio.

---

### Paso 6: Probar que Todo Funciona desde Antigravity
Abre un chat nuevo en Antigravity y escribe una prueba rápida:
- *"Lee la escena activa de Blender con Blender MCP y dime qué objetos hay."*
- *"Inspecciona `Workspace` en Roblox Studio con Roblox Studio MCP y confírmame si ves `Cantuna_NPC`."*

Si ambos responden, ya puedes pedirle a Antigravity que modele personajes estilizados en Blender, los revise con capturas del viewport, los exporte a `assets/exports/` y los integre/pinte directamente en Roblox Studio.

---

## 5. Las 8 Reglas Sagradas del Proyecto y Flujo Git en Equipo

Estas reglas viven en [project-constitution.md](file:///c:/Users/Henry/Documents/Cazadores/.agent/rules/project-constitution.md) y **Antigravity las obedece automáticamente**:

1. **Cero Sobre-Ingeniería / Cero Placeholders:** No crear carpetas vacías ni sistemas especulativos antes de terminar el núcleo jugable.
2. **Visibilidad Obligatoria en Modo Edición:** Todo el mundo debe verse en Studio sin presionar Play (no construir edificios en runtime con Luau).
3. **Prohibido Modelar con `Instance.new("Part")` en Luau:** Luau solo clona, posiciona, anima y da lógica; los modelos vienen de Blender (`assets/`).
4. **Fronteras de Propiedad por Rol:** `@cleaner-architect` (estructura/Rojo), `@3d-artist` (Blender/assets/iluminación), `@gameplay-engineer` (`src/`), `@qa-verifier` (builds y pruebas).
5. **Verificación Real con Rojo:** Antes de cerrar cambios grandes, validar con `.\tools\rojo.exe build default.project.json -o _qa_check.rbxl` (salida `0`) y **borrar `_qa_check.rbxl`** (nunca sobrescribir `Cazadores_Andinos.rbxl` con `rojo build`).
6. **Referencias de Personajes:** Toda imagen de referencia **solo de personajes** se archiva en `assets/references/`.
7. **Limpieza Automática de Exports Viejos:** Al reemplazar un personaje, borrar sus `.fbx`/`.glb` viejos en `assets/exports/` y prefabs obsoletos en Studio.
8. **Pintado Directo por `MeshPart` y Emisivos Separados:** Separar ojos/núcleos emisivos en su propia sub-malla al exportar desde Blender; si un modelo llega gris en Studio, limpiar `SurfaceAppearance`/`TextureID` y pintar directo con `Color3` + `Material` vía Roblox Studio MCP.

### Flujo Git Obligatorio para Trabajar en Equipo (¡Muy Importante!)

> [!CAUTION]
> **`Cazadores_Andinos.rbxl` es un archivo binario.** Git **no puede fusionar** cambios simultáneos en un `.rbxl`. Si ambos editan el `.rbxl` al mismo tiempo, uno sobrescribirá el trabajo del otro.

- **Regla 1:** Antes de empezar a trabajar cada día, ejecuta siempre:
  ```powershell
  git pull origin main
  ```
- **Regla 2:** Avisen por chat quién tiene el **"turno"** de editar y guardar `Cazadores_Andinos.rbxl` en Studio. Mientras uno edita el `.rbxl`, el otro puede trabajar sin problema en scripts Luau (`src/`), modelos en Blender (`assets/exports/`, `tools/blender/`) o documentación (`docs/`).
- **Regla 3:** Al terminar, presiona `Ctrl + S` en Roblox Studio y sube tus cambios:
  ```powershell
  git status
  git add -A
  git commit -m "feat: descripcion clara de lo que hiciste"
  git push origin main
  ```

---

## 6. Hoja de Ruta: ¿Qué Nos Falta por Hacer?

Ya tenemos el **núcleo jugable completo** (mapas, 6 tipos de enemigos/jefes, 4 NPCs, combate, progresión RPG, habilidades Q/E/R, misión críptica, volcán y audio). Esto es lo que queda pendiente para cerrar el lanzamiento del **24 de diciembre**:

### Prioridad Alta (Imprescindible para Lanzamiento)
1. **Persistencia de Datos (`DataStoreService`):** Guardar automáticamente Nivel, XP, Puntos de Atributo, Monedas, Habilidades desbloqueadas/niveles, Armas/Escudos comprados y Misiones completadas al salir del servidor.
2. **Armas Sagradas y Escudos 3D Definitivos (Blender MCP):** Modelar las espadas/armas y escudos reales que venden *El Espadachín* y *La Monja* (incluyendo la espada colosal definitiva de **Iwia**) y conectar sus stats reales al combate.
3. **Cadena de Obtención de la `HasLanternKey` (Llave de la Linterna):** Definir y conectar cómo obtiene el jugador la llave para abrir la cámara de **La Tunda** (ej. recompensa al completar la misión de Cantuña o drop de un guardián élite en el Piso 2 de la Basílica).
4. **Pantalla de Título / Menú Principal y Respawn Pulido:** Cámara cinemática inicial enfocando la Basílica con el volcán al fondo, botón **"Jugar"**, pantalla de muerte elegante ("Has Caído") y botón de reaparecer limpio en la Zona Segura.

### Prioridad Media (Contenido y Pulido)
5. **Más Misiones Crípticas de Cantuña y Lore:** Agregar 2–3 misiones adicionales usando la arquitectura modular que ya existe en `QuestService.luau` (ej. derrotar a La Tunda, purificar la Sala de Reliquias, enfrentar a Iwia).
6. **Pulido de Balance y QA Multijugador:** Probar con 2+ jugadores simultáneos en Studio (escalado de vida de jefes, recompensas compartidas, enfriamientos, consumo de Stamina y verificación de que no haya fugas de memoria).
7. **Pulido Visual y Audio Final:** Reemplazar cualquier audio placeholder si desean pistas musicales propias grabadas/subidas a Roblox Creator Hub, ajustar volumen final y hacer una pasada de optimización de FPS en gráficos bajos.
