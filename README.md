# Banana Farm

Addon modular para World of Warcraft enfocado en **Sesiones de Farmeo, Oro/h, Valoración de Loot, Progreso Diario y Experiencia (XP / Quest XP)**, compatible con **WoW Forever**, Classic Era, TBC, Cataclysm, MoP Classic y Retail.

## Características principales

### Sesiones de Farmeo (`/bfarm farm`)
- Registra sesiones de farmeo nombradas con cronómetro de inicio, pausa, reanudación y cierre.
- Calcula en tiempo real oro líquido, valor total del loot, **Gold/h** y desglose detallado por ítem.
- Historial persistente con ventana de detalle por sesión y barra de estado compacta integrada en el HUD.

### Oro y Valoración de Loot
- Seguimiento de oro por sesión, oro por hora, meta de farmeo (`/bfarm goal <cantidad>`) y totales por reino.
- Valoración automática de ítems loteados compatible con **TradeSkillMaster (TSM)**, **Auctionator**, **Auctioneer** y precio de vendedor.
- Registro temporal de ítems loteados (`/bfarm loot`) y enriquecimiento opcional de mensajes de loot en el chat con prefijo `BananaFarm`.

### Progreso Diario (`/bfarm progress`)
- Gráficos y tablas interactivas de progresión diaria de **Oro** y **Nivel / XP** por personaje y cuenta.

### Experiencia (XP) y Quest XP
- Módulo completo de XP por sesión, XP/hora, tiempo estimado para subir de nivel (TTL), porcentaje completado, kills estimados y resumen de misiones/enemigos por nivel.
- **Quest XP** integrado en la barra de experiencia (overlay sobre la barra nativa o barra personalizada de Banana Farm) con tooltip detallado.
- Notificación visual (toast) al subir de nivel e historial persistente por personaje.

### Interfaz modular y bilingüe
- HUD compacto y expandible, arrastrable, bloqueable y redimensionable, con botón en el minimapa.
- Ventana completa de opciones (`/bfarm options` y panel en Opciones de Blizzard → *Banana Farm*).
- Idiomas incluidos: **English (`enUS`)** y **Español (`esES`)**.

---

## Comandos Slash (`/bfarm` o `/bananafarm`)

| Comando | Acción |
| :--- | :--- |
| `/bfarm` | Muestra u oculta el HUD del rastreador |
| `/bfarm farm [start <nombre>\|pause\|resume\|stop]` | Abre o controla las Sesiones de Farmeo |
| `/bfarm progress` | Abre los gráficos de Progreso Diario (Nivel y Oro) |
| `/bfarm loot` | Abre el listado temporal de ítems loteados |
| `/bfarm goal <cantidad>` | Fija una meta de oro (`0` o `clear` para eliminarla) |
| `/bfarm options` (o `config`) | Abre o cierra la ventana completa de opciones |
| `/bfarm pause` | Pausa o reanuda todas las sesiones |
| `/bfarm resetsession` | Reinicia los contadores de sesión de todos los módulos |
| `/bfarm resetxp` | Reinicia únicamente la sesión de XP |
| `/bfarm reset` (o `center`) | Centra el HUD en pantalla |
| `/bfarm lock` | Bloquea o desbloquea el arrastre y redimensionado |
| `/bfarm history` | Imprime en el chat el historial de subidas de nivel del personaje |
| `/bfarm test` | Muestra una vista previa de la notificación de subida de nivel |
| `/bfarm help` | Lista todos los comandos disponibles en el chat |

---

## Estructura del proyecto

```text
BananaFarm/
├── BananaFarm.toc          # Manifiesto del addon y orden de carga
├── Core/
│   ├── Init.lua            # Inicialización, eventos y registro de módulos
│   ├── Compat.lua          # Capa de compatibilidad multi-versión WoW
│   ├── Database.lua        # SavedVariables (BananaFarmDB / BananaFarmCharDB) y migración
│   ├── Format.lua          # Formateo de monedas, tiempo y números
│   ├── Price.lua           # Integración con TSM, Auctionator, Auctioneer y vendor
│   ├── Session.lua         # Temporizador de sesión y pausas
│   ├── FarmSessions.lua    # Motor de sesiones de farmeo e historial
│   ├── DailyProgress.lua   # Registro y agregación de progreso diario
│   ├── QuestXP.lua         # Cálculo de XP de misiones completables
│   └── SlashCommands.lua   # Manejador de comandos /bfarm y /bananafarm
├── Locales/
│   ├── Locale.lua          # Sistema de localización
│   ├── enUS.lua            # Textos en inglés
│   └── esES.lua            # Textos en español
├── Media/                  # Icono del addon y texturas de monedas
├── Modules/                # Módulos Gold, XP y XPTooltip
└── UI/                     # HUD, ventanas de farmeo, progreso, loot, opciones, barra XP y minimapa
```

## SavedVariables

- **Por cuenta:** `BananaFarmDB` (configuración del HUD, módulos, sesiones de farmeo, progreso diario, minimapa, idioma y metas de oro).
- **Por personaje:** `BananaFarmCharDB` (historial de niveles completados y datos por personaje).
- **Migración automática:** si ya usabas `XPTrackerForever`, tus datos existentes se migran automáticamente a `BananaFarmDB` y `BananaFarmCharDB` en el primer inicio de sesión.
