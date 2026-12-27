# Banana Farm — Gold, Loot, Honor, Reputation & XP Tracker

**Banana Farm** is a lightweight, modular World of Warcraft addon for tracking **Gold/hr (GPH), Real-Time Loot Value (TSM / Auctionator / Auctioneer), Valuable Loot Drop Alerts, Dedicated Farming Sessions (Dungeons & Battlegrounds), PvP Honor Tracking, Optional Reputation Tracking, Daily Progress Charts, and Experience (XP/hr, Quest XP, Custom Reputation Bars & Cozy Sleeping Bag Timer)** — compatible with **Retail (The War Within & Midnight), Classic Era, Anniversary, Cataclysm Classic, MoP Classic, and WoW Forever**.

![Banana Farm — Farm Sessions Overview](https://media.forgecdn.net/attachments/2339/233/11-farm-sessions-png.png)

---

## Why Banana Farm?

- **Dedicated Farming Sessions (`/bfarm farm`):** Run named dungeon, battleground, fishing, gathering, or open-world gold farms with a compact, resizable, and collapsible **Session Detail** HUD, customizable stats (choose up to 6 from 16 live metrics, including Battleground **Honor Gained** & **Honor/h**), instant **AH / Vendor** loot price toggle, pause/resume controls, and full item-by-item breakdowns.
- **PvP Honor Module (Default On, Hideable):** Tracks **Honor/hr**, **Session Honor**, **Session HKs**, **Honor/Kill**, **Today's HKs**, **Lifetime HKs**, **Current Honor Points** (from Currency tab, e.g., `79 / 25,000`), and **Honor Goals** — right-click to customize or hide anytime.
- **Optional Reputation Module (Default Off):** Enable whenever you're grinding a faction to track **Rep/hr**, **Session Rep**, **Watched Faction**, **Standing & Progress**, **Remaining & Time to Next Standing**, **Avg Rep/Gain**, and **Reputation Goals**.
- **Smart Loot Valuation, Valuable Loot Alerts & Mailbox Filtering:** Automatic real-time item pricing powered by **TradeSkillMaster (TSM)**, **Auctionator**, **Auctioneer (Auc-Advanced)**, or **Vendor** fallback — plus draggable **Valuable Loot Drop Toasts** (configurable gold & quality thresholds + optional sound), optional chat loot value tags, and 3-mode **Mailbox Gold** filtering.
- **Daily Progress Charts (`/bfarm progress`):** Interactive daily **Gold** and **Level / XP** graphs, Daily Summaries, and per-level breakdowns across all your characters.
- **Compact & Modular HUD:** Collapse each module to a single priority metric (e.g., `Gold/h`, `TTL`, `Honor/h`, or `Rep/h`) or expand for full stats, with **automatic AFK pause/resume** across all session and farm timers.
- **Complete XP, Quest XP, Reputation Bars & Sleeping Bag Timer:** Live XP/hr, Time-to-Level (TTL), estimated kills to level, custom **Banana Farm XP & Reputation Bars** with completed/in-progress Quest XP overlays, contextual **Cozy Sleeping Bag Rest Timer** (3-segment live countdown, 1-minute 2h buff refresh tracking & expiry alert), level-up toasts, optional Guild/Party chat announcements, and character history.
- **Bilingual & Seamless Migration:** Full **English (`enUS`)** and **Spanish (`esES`)** support, with automatic lossless migration from `XPTrackerForever`.

---

## Compact & Expandable HUD

Keep your screen clean by collapsing modules into a single-line summary, or expand any card whenever you want detailed live Gold, XP, Honor, and Reputation metrics.

![Compact Minimized HUD](https://media.forgecdn.net/attachments/2339/222/1-main-module-minimized-png.png)

---

## Honor (PvP) & Reputation Modules

- **Honor (PvP) Module:** Enabled by default beneath XP and Gold (right-click any time to customize indicators, minimize, or hide/disable). Tracks **Honor/h**, **Session Honor**, **Session HKs**, **Honor/Kill**, **Today's HKs**, **Lifetime HKs**, **Current Honor Points** (automatically reading from the Currency tab including server cap), and **Honor Goals** (presets or custom target). Battleground Farm Sessions automatically display **Honor Gained** and **Honor/h** (strictly scoped to Battlegrounds so PvE farms stay clean).
- **Reputation Module (Optional):** Disabled by default to keep your HUD minimal. Enable from the main dropdown menu or **Options -> Reputation** to track **Rep/h**, **Session Rep**, **Avg Rep/Gain**, **Tracked Faction**, **Standing & Progress**, **Remaining**, **Estimated Time to Next Standing**, and **Reputation Goals**.

---

## Dedicated Farming Sessions (`/bfarm farm`)

Ideal for **raw gold farming, dungeon runs, battlegrounds, fishing, herbalism/mining routes, transmog farms, and open-world grinding**:

- Start a named session with `/bfarm farm start <name>` or via the **Farm** button on the HUD — starting or resuming a session from the Farm Sessions window automatically opens its **Session Detail & Loot** HUD.
- **Customizable, Resizable & Collapsible Session Detail HUD:** Drag the bottom-right corner to adjust width and height (double-click to reset), minimize in place to a sleek title bar (and expand back anytime without moving), pick up to **6 preferred stats** from **16 live metrics** (`XP Gained`, `XP/h`, `Gold + Loot`, `Gold/h`, `Liquid Gold`, `Loot Value`, `Loot AH`, `Loot Vendor`, `Enemies Slain`, `Kills/h`, `Gold/Kill`, `XP/Kill`, `Items Looted`, `Unique Items`, plus Battleground `Honor Gained` & `Honor/h`), and toggle **AH / Vendor** pricing directly on the looted items list.
- **Auto-Pause on AFK:** Enabled by default in Options -> General; automatically pauses both your main session and active farm timers when you go AFK and resumes them when you return (respecting any manual pauses).
- Pause, resume, or stop sessions anytime, and inspect every looted item in real time.
- Compact active-farm status bar integrated right under the main HUD.

![Active Fishing Farm Session & Item Breakdown](https://media.forgecdn.net/attachments/2339/232/10-fishing-farm-session-png.png)

---

## Gold & Loot Valuation Module

- Tracks **Session Gold**, **Gold/hr (GPH)**, **Loot Value**, **Total Gold**, **Realm Gold**, and customizable **Gold Farming Goals** (`/bfarm goal <amount>`).
- **Valuable Loot Drop Alerts (Toast):** Dedicated, draggable popup alert with item icon, quality-colored border, price source badge, formatted gold value, hover tooltip, click-to-dismiss, and optional sound whenever you loot an item above your configured gold threshold (default `10g`) or minimum quality (default `Rare+`). Includes a **Test Alert** button in Options -> Gold.
- **Mailbox Gold Filter:** Choose between **Track All Mailbox Gold**, **Auction House Mail Only** (ignores gold sent to/from alts while still tracking AH sales), or **Ignore Mailbox Gold** so mail transfers never skew your session or active farm rates.
- Integrates seamlessly with **TradeSkillMaster (TSM)**, **Auctionator**, **Auc-Advanced (Auctioneer)**, and **Vendor** pricing sources.
- Temporary **Loot Log** window (`/bfarm loot`) listing everything you looted in the current session with individual and stacked valuations.
- Optional chat filter that appends item value and price-source badges directly to your loot messages.

![Gold Module Expanded](https://media.forgecdn.net/attachments/2339/224/3-main-module-gold-png.png)

![Gold Indicators & Options](https://media.forgecdn.net/attachments/2339/225/4-gold-indicators-png.png)

---

## Daily Progress Charts (`/bfarm progress`)

- Measure how much **Gold** and **XP / Levels** you earn day by day across your characters.
- Switch between interactive **Daily Gold**, **Daily XP / Level**, **Daily Summary**, and **Level Summary** views to track your long-term farming and leveling efficiency.

![Daily Progress — Gold Chart](https://media.forgecdn.net/attachments/2339/228/7-daily-progress-gold-png.png)

![Daily Progress — XP & Level Chart](https://media.forgecdn.net/attachments/2339/227/6-daily-progress-xp-png.png)

![Daily Summary Table](https://media.forgecdn.net/attachments/2339/229/8-daily-summary-png.png)

![Level Summary Breakdown](https://media.forgecdn.net/attachments/2339/230/9-level-summary-png.png)

---

## Experience (XP), Quest XP, Reputation Bars & Sleeping Bag Timer

- Live **XP/hr**, **Time-to-Level (TTL)**, **XP Remaining**, **Session XP**, **Level %**, and **Estimated Kills to Level**.
- **Custom XP & Reputation Bars:** Replaces the default Blizzard XP and Reputation bars with sleek Banana Farm bars featuring automatic width matching, lock/reset positioning, **Quest XP** segments (completed & in-progress), and rich standing/progress tooltips — or switch back to **Original Blizzard Bars** anytime in Options.
- **Cozy Sleeping Bag Rest Timer (WoW Forever / Classic):** Contextual draggable mini-bar that appears automatically while lying down in the Cozy Sleeping Bag, showing live **Well-Rested** stacks (`0/3` to `3/3`), a 3-segment progress bar, **1-minute refresh countdown** when renewing an existing `3/3` buff back to 2 hours, configurable **Expiry Alert** (`Off / 5 / 10 / 15 min` before expiration with amber countdown bar, sound & chat reminder), optional completion sound, and a **Preview / Move** mode in Options.
- Level-up celebration toast notification, per-level quest & mob kill summaries, toggleable **Guild** and **Party** level-up chat announcements, and persistent character history (`/bfarm history`).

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

## FAQ & Compatibility

- **Which WoW versions are supported?** Retail (The War Within & Midnight), Classic Era, Classic Anniversary / Hardcore, Cataclysm Classic, MoP Classic, and WoW Forever.
- **Do I need TSM or Auctionator?** No — they are completely optional. Banana Farm automatically detects **TradeSkillMaster**, **Auctionator**, or **Auctioneer** when installed, and falls back to **Vendor** value otherwise.
- **Upgrading from XPTrackerForever?** Banana Farm is the direct evolution of **XPTrackerForever**. Updating `XPTrackerForever` or installing `BananaFarm` automatically preserves and losslessly migrates your settings, farming sessions, daily progress, PvP logs, and character level history. If both are enabled at the same time, **Banana Farm** automatically takes priority to prevent duplicate frames or conflicts.

---

## Feedback & Support

Questions, feature requests, or bug reports? Leave a comment on CurseForge!
