# Banana Farm — Roadmap & Ideas

Documento vivo para registrar, priorizar y evaluar futuras funcionalidades y mejoras del addon, así como ideas descartadas para no volver a proponerlas.

---

## Publicado (v2.0.0) — Banana Farm Hub (Estadísticas, Economía, Botín y Subasta)

- [x] **Fase 1 — Motor de Contabilidad de Oro + Ventas reales de AH** (`Core/Ledger.lua`)
  - Captura automática de transacciones por categoría (Reparaciones, Rutas de vuelo, Vendedor, Subasta, Correo, Misiones, Monedas loteadas, Comercio, Instructor, Banco), registro de ventas reales en AH por ítem e instantánea de oro por personaje/reino/facción.
- [x] **Fase 2 — Registro Persistente de Botín + Precios Propios / Excluidos + Tooltips** (`Core/LootLedger.lua`, `Core/Price.lua`)
  - Catálogo histórico global de todos los ítems loteados, overrides de precio manual / exclusión de valoración AH, y línea opcional en tooltips con historial de botín y ventas AH.
- [x] **Fase 3 — Rediseño de Estadísticas: "Banana Farm Hub"** (`UI/HubPages.lua`, `UI/ProgressWindow.lua`)
  - Portada **Resumen (Dashboard)** + pestañas **Economía** (Balance / Transacciones / Personajes), **Botín y Subasta**, y las vistas actuales de **Progreso Diario**.
- [x] **Fase 4 — Mejores Zonas en Farm Sessions** (`Core/FarmSessions.lua`, `UI/FarmWindow.lua`)
  - Sub-pestaña **Mejores zonas** agrupando runs guardadas por zona/mazmorra (runs, tiempo total, promedio Oro/h y XP/h, ranking `#1/#2/#3` y tooltip detallado).

---

## Publicado (v1.6.0)

- [x] **Módulo de Honor (PvP)** (`Modules/Honor.lua`, `Core/FarmSessions.lua`, `UI/FarmDetailWindow.lua`, `UI/OptionsWindow.lua`)
  - Tarjeta modular (visible por defecto, desactivable con clic derecho) con Honor/h, Honor de sesión, HKs, Honor actual (Monedas) y Meta de honor; seguimiento de honor en Farm Sessions exclusivamente dentro de Campos de Batalla.
- [x] **Módulo de Reputación** (`Modules/Reputation.lua`, `UI/OptionsWindow.lua`, `UI/Theme.lua`)
  - Tarjeta modular opcional (desactivada por defecto) con Rep/h, Rep de sesión, facción seguida, nivel/progreso, restante y tiempo estimado al siguiente rango, promedio por acción y Meta de reputación.

## Publicado (v1.5.0)

- [x] **Alertas de Botín Valioso (*Loot Drop Toast*)** (`UI/Toast.lua`, `Modules/Gold.lua`, `Core/Database.lua`, `UI/OptionsWindow.lua`)
  - Notificación visual arrastrable + sonido opcional al lotear un ítem por encima de un umbral de valor (por defecto `>= 10g`) o calidad (por defecto `Raro+`), configurable en *Opciones → Oro*.

## Publicado (v1.4.2)

- [x] **Pausa automática al quedar AFK** (`Core/Session.lua`, `Core/Database.lua`, `Core/Init.lua`, `UI/OptionsWindow.lua`)
  - Pausa automáticamente todos los cronómetros (Sesión principal + Farm activo) al quedar `AFK` y los reanuda al volver, respetando pausas manuales. Activado por defecto en *Opciones → General*.

---

## Prioridad Alta (Alto impacto, encaja directo con el núcleo del addon)

### Funcionalidades Nuevas
- [ ] **Tracker de Límite de Mazmorras (5 instancias / hora)**
  - Contador automático de instancias visitadas en los últimos 60 minutos (`3/5`) y temporizador de liberación del cupo más antiguo.
  - Badge compacto en Farm Sessions / Farm Detail HUD + aviso al acercarse al límite (`4/5` o `5/5`).

### Mejoras a Funcionalidades Actuales
- [ ] **Farm Detail HUD — Mejoras de Botín y Vista Minimizada** (`UI/FarmDetailWindow.lua`)
  - **Shift+Click** en filas de botín para linkear ítems en el chat.
  - **Filtro de calidad** en la lista de botín (ej. ocultar grises/blancos) y clic derecho para **ignorar un ítem** que distorsione el Gold/h (ej. BoP con precio inflado en AH).
  - **Métrica rápida en barra minimizada** (opcional): mostrar 1 dato clave al lado del reloj cuando el HUD está colapsado (ej. `Uldaman 40m 06s · 9g/h`).
- [ ] **Farm Sessions — Ranking de Mejores Zonas ("Top Spots") y Búsqueda** (`UI/FarmWindow.lua`)
  - Agrupar sesiones pasadas por zona para comparar promedio de Oro/h y XP/h por lugar de farmeo.
  - Filtro por zona / buscador de texto y opción para renombrar sesiones guardadas.

---

## Prioridad Media (Valor agregado y calidad de vida)

### Funcionalidades Nuevas
- [ ] **Objetivos de Farmeo (por ítem, oro o tiempo)** (`Core/FarmSessions.lua`, `UI/FarmDetailWindow.lua`)
  - Fijar una meta dentro de una sesión de farmeo (ej. `20x Paño rúnico`, `50g` o `30 min`) con barra de progreso y alerta al completarla.

### Mejoras a Funcionalidades Actuales
- [ ] **Compartir Resumen de Farmeo** (`UI/FarmWindow.lua`, `UI/FarmDetailWindow.lua`)
  - Botón para publicar un resumen limpio en chat de Grupo/Hermandad o abrir un cuadro de texto listo para copiar a Discord.
- [ ] **Cronómetro de Bolsa de Dormir — Recordatorio de Renovación** (`UI/SleepingBagTimer.lua`)
  - Aviso discreto cuando al buff *Bien descansado* (`429959`) le queden menos de 5 minutos (o expire) y la bolsa no esté en cooldown.

---

## Prioridad Baja (Nice-to-have / Exploración futura)

### Mejoras a Funcionalidades Actuales
- [ ] **Oro Neto vs. Gastos de Sesión** (`Modules/Gold.lua`, `Core/FarmSessions.lua`)
  - Separar ingresos de gastos (reparación, vuelos, consumibles) para mostrar ganancia neta real en sesiones de farmeo.

---

## Desechadas (No Implementar)

> Registrar aquí cualquier idea descartada junto con el motivo para no volver a considerarla en el futuro.

- **Auto-logout al aterrizar de un vuelo (grifo):** Descartada por restricción del motor de WoW. `Logout()` / `Quit()` son funciones protegidas por Blizzard que requieren un evento de hardware directo (clic o tecla del jugador en ese instante); un addon no puede desconectar al personaje automáticamente desde un evento o temporizador.
