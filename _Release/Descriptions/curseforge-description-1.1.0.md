# Banana Farm

**Banana Farm** is a clean, lightweight, modular World of Warcraft addon built for **Farming Sessions, Gold/h tracking, Real-Time Loot Valuation, Daily Progress Charts, and Experience (XP / Quest XP & Reputation Bars)** — engineered first for **WoW Forever** and compatible across Classic Era, TBC Classic, Cataclysm Classic, MoP Classic, and Retail.

![Banana Farm — Farm Sessions Overview](https://media.forgecdn.net/attachments/2339/233/11-farm-sessions-png.png)

---

## Why Banana Farm?

- **Dedicated Farming Sessions (`/bfarm farm`):** Start named farming runs with live liquid gold, loot valuation, Gold/h, pause/resume controls, and per-session item breakdowns.
- **Smart Loot Valuation:** Automatic item pricing via **TradeSkillMaster (TSM)**, **Auctionator**, **Auctioneer**, or **Vendor** fallback, plus optional chat loot value enrichment.
- **Daily Progress Charts (`/bfarm progress`):** Track your daily **Gold** and **Level / XP** progression with interactive charts and summary tables across characters.
- **Modular & Compact HUD:** Keep it ultra-minimal with a single metric per card or expand for full stats, drag/resize freely, or lock it in place.
- **Complete XP, Quest XP & Reputation Bars:** XP/hr, Time-to-Level (TTL), custom **Banana Farm XP & Reputation Bars** with Quest XP segments and standing tooltips, level-up toasts, and per-level summaries.
- **Bilingual & Seamless Migration:** Full **English (`enUS`)** and **Spanish (`esES`)** support, with automatic lossless migration & merge for players coming from `XPTrackerForever`.

---

## Compact & Expandable HUD

Collapse any module into a single-line summary when you want a minimal screen, or expand individual cards whenever you need detailed live stats.

![Compact Minimized HUD](https://media.forgecdn.net/attachments/2339/222/1-main-module-minimized-png.png)

---

## Dedicated Farming Sessions (`/bfarm farm`)

Run structured farming sessions for dungeons, fishing, open-world spots, herbs, ores, or raw gold:

- Name and start a run with `/bfarm farm start <name>` or directly from the **Farm** button on the HUD.
- Track **elapsed time**, **liquid gold**, **looted item value**, **total value**, and **Gold/h** in real time.
- Pause, resume, or stop runs at any time, and inspect full item-by-item loot breakdowns in the **Session Detail** window.
- Compact active-farm status bar integrated right under the main HUD.

![Active Fishing Farm Session & Item Breakdown](https://media.forgecdn.net/attachments/2339/232/10-fishing-farm-session-png.png)

---

## Gold & Loot Valuation Module

- Tracks **Session Gold**, **Gold/hr**, **Loot Value**, **Total Gold**, **Realm Gold**, and customizable **Gold Farming Goals** (`/bfarm goal <amount>`).
- Supports **TradeSkillMaster**, **Auctionator**, **Auc-Advanced (Auctioneer)**, and **Vendor** pricing sources.
- Temporary **Loot Log** window (`/bfarm loot`) showing everything you looted in the current session with individual and stacked valuations.
- Optional chat filter that appends item value and price-source badges to your loot messages.

![Gold Module Expanded](https://media.forgecdn.net/attachments/2339/224/3-main-module-gold-png.png)

![Gold Indicators & Options](https://media.forgecdn.net/attachments/2339/225/4-gold-indicators-png.png)

---

## Daily Progress Charts (`/bfarm progress`)

- Visualize how much **Gold** and **Level / XP** progress you earn day by day.
- Switch between interactive **Daily Gold**, **Daily XP / Level**, **Daily Summary**, and **Level Summary** views across characters to measure your long-term farming and leveling efficiency.

![Daily Progress — Gold Chart](https://media.forgecdn.net/attachments/2339/228/7-daily-progress-gold-png.png)

![Daily Progress — XP & Level Chart](https://media.forgecdn.net/attachments/2339/227/6-daily-progress-xp-png.png)

![Daily Summary Table](https://media.forgecdn.net/attachments/2339/229/8-daily-summary-png.png)

![Level Summary Breakdown](https://media.forgecdn.net/attachments/2339/230/9-level-summary-png.png)

---

## Experience (XP), Quest XP & Reputation Bars

- Live **XP/hr**, **Time-to-Level (TTL)**, **XP Remaining**, **Session XP**, **Level %**, and **Estimated Kills to Level**.
- **Custom XP & Reputation Bars:** Replaces the default Blizzard XP and Reputation bars with sleek Banana Farm bars featuring automatic width matching, lock/reset positioning, **Quest XP** segments (completed & in-progress), and rich standing/progress tooltips — or switch back to **Original Blizzard Bars** anytime in Options.
- Level-up celebration toast notification, per-level quest & mob kill summaries, clean guild/party level-up announcements, and persistent character history (`/bfarm history`).

![XP Module Expanded](https://media.forgecdn.net/attachments/2339/223/2-main-module-xp-png.png)

![XP Indicators & Options](https://media.forgecdn.net/attachments/2339/226/5-xp-indicators-png.png)

---

## Quick Controls & Slash Commands

Use **`/bfarm`** (or **`/bananafarm`**):

| Command | Description |
| :--- | :--- |
| `/bfarm` | Show or hide the Banana Farm HUD |
| `/bfarm farm [start <name>\|pause\|resume\|stop]` | Open or control Farm Sessions |
| `/bfarm progress` | Open Daily Progress charts (Gold & Level) |
| `/bfarm loot` | Open the temporary looted items window |
| `/bfarm goal <amount>` | Set a gold farming goal (`0` or `clear` to remove) |
| `/bfarm options` (or `config`) | Open the full Options window |
| `/bfarm pause` | Pause or resume all session timers |
| `/bfarm resetsession` | Reset all session counters |
| `/bfarm resetxp` | Reset only the XP session |
| `/bfarm reset` (or `center`) | Center the HUD on screen |
| `/bfarm lock` | Lock or unlock dragging and resizing |
| `/bfarm history` | Print character level-up history in chat |
| `/bfarm test` | Preview the level-up toast notification |
| `/bfarm help` | List all available commands in chat |

---

## Migrating from XPTrackerForever?

If you are upgrading from **XPTrackerForever**, simply log in **once** with both `XPTrackerForever` and `BananaFarm` enabled. Banana Farm will automatically copy and losslessly merge your settings, farming sessions, daily progress, PvP logs, and character level history into `BananaFarmDB` / `BananaFarmCharDB` without overwriting existing records. After `/reload` or relogging, you can safely disable or remove `XPTrackerForever`.

---

## Feedback & Support

Questions, feature requests, or bug reports? Leave a comment on CurseForge!
