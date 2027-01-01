# Banana Farm — Gold Accounting, Auction House, Loot Ledger, Honor, Reputation & XP Tracker

**Banana Farm v2.0.0** is a modular World of Warcraft addon that combines a full **Statistics Hub (Dashboard, Economy Accounting, Persistent Loot & AH Catalog, Daily Progress & Level Summaries)** with live **Gold/hr (GPH), Auction House Sales Tracking, Custom Item Prices, Valuable Loot Alerts, Dedicated Farming Sessions (Dungeons, Battlegrounds & Best Zones), PvP Honor, Optional Reputation, and Experience (XP/hr, Quest XP, Custom Bars & Sleeping Bag Timer)** — compatible with **Retail (The War Within & Midnight), Classic Era, Anniversary, Cataclysm Classic, MoP Classic, and WoW Forever**.

![Banana Farm — Farm Sessions Overview](https://media.forgecdn.net/attachments/2339/233/11-farm-sessions-png.png)

---

## What's New in 2.0.0 — Banana Farm Statistics Hub

- **Executive Dashboard (`Overview`):** Current Gold, account-wide totals, `Today` / `7 Days` net trends, Gold Goal progress bar, live Active Farm controls, **Top Auction House Sales** (with selectable timeframe: `All Time / 30d / 7d / Today`), Top Income / Expenses (7d), and Today's Activity snapshot (XP, Mobs/PvP, Honor, Loot Catalog, Transactions).
- **Automatic Gold Accounting (`Economy`):** Classifies every gold gain and expense automatically into **Repairs, Flight Paths, Vendor, Auction House, Mailbox, Quests, Looted Coins, Trade, Trainer, Bank, and Other** — with **Balance** (by Category / Zone / Character), searchable **Transactions**, and multi-character **Gold Overview**.
- **Persistent Loot & Auction House Ledger (`Loot & AH`):** Tracks every item you loot (inside or outside farm sessions), **Vendor Sales**, and **real Auction House Sales** (automatically scanned from your mailbox — unread or read — without double-counting, including bulk "Open All").
- **Custom Item Prices & Exclusions:** Click any item in the Loot & AH catalog to set a **custom unit price**, force **Vendor only (exclude AH)**, or **Ignore (0c)** — automatically applied across Gold/hr, Farm Sessions, Loot Log, and Alerts.
- **Smart Item Tooltips:** Shows `Looted`, `Sold to Vendor`, `My AH Sales` (total by default; **hold Shift** for average unit price), and custom price overrides.
- **Best Zones Ranking (`/bfarm farm`):** Compare all saved runs grouped by zone/dungeon with `#1/#2/#3` ranks, total runs, total time, weighted **Avg Gold/h & XP/h**, best run highlight, and detailed tooltips.
- **Draggable Scrollbars & Unified Filter Pills:** Clean slim vertical scrollbars across scrollable lists and distinct filter pills for Character, Time Range, Quality, and Valuation mode.

---

## Compact & Expandable HUD

Keep your screen clean by collapsing modules into a single-line summary, or expand any card whenever you want detailed live Gold, XP, Honor, and Reputation metrics.

![Compact Minimized HUD](https://media.forgecdn.net/attachments/2339/222/1-main-module-minimized-png.png)

---

## Honor (PvP) & Reputation Modules

- **Honor (PvP) Module:** Enabled by default beneath XP and Gold (right-click any time to customize indicators, minimize, or hide/disable). Tracks **Honor/h**, **Session Honor**, **Session HKs**, **Honor/Kill**, **Today's HKs**, **Lifetime HKs**, **Current Honor Points** (automatically reading from the Currency tab including server cap), and **Honor Goals**. Battleground Farm Sessions automatically display **Honor Gained** and **Honor/h** (strictly scoped to Battlegrounds so PvE farms stay clean).
- **Reputation Module (Optional):** Disabled by default to keep your HUD minimal. Enable from the main dropdown menu or **Options -> Reputation** to track **Rep/h**, **Session Rep**, **Avg Rep/Gain**, **Tracked Faction**, **Standing & Progress**, **Remaining**, **Estimated Time to Next Standing**, and **Reputation Goals**.

---

## Dedicated Farming Sessions (`/bfarm farm`)

Ideal for **raw gold farming, dungeon runs, battlegrounds, fishing, herbalism/mining routes, transmog farms, and open-world grinding**:

- Start a named session with `/bfarm farm start <name>` or via the **Farm** button on the HUD — starting or resuming a session from the Farm Sessions window automatically opens its **Session Detail & Loot** HUD.
- **Sessions & Best Zones Views:** Switch between individual runs and a ranked **Best Zones** overview grouping your historical runs by zone/dungeon.
- **Customizable, Resizable & Collapsible Session Detail HUD:** Drag the bottom-right corner to adjust width and height (double-click to reset), minimize in place to a sleek title bar, pick up to **6 preferred stats** from **16 live metrics**, toggle **AH / Vendor** pricing, and scroll loot lists with the slim scrollbar.
- **Auto-Pause on AFK:** Enabled by default in Options -> General; automatically pauses both your main session and active farm timers when you go AFK and resumes them when you return (respecting any manual pauses).

![Active Fishing Farm Session & Item Breakdown](https://media.forgecdn.net/attachments/2339/232/10-fishing-farm-session-png.png)

---

## Gold, Loot Valuation & Valuable Loot Alerts

- Tracks **Session Gold**, **Gold/hr (GPH)**, **Loot Value**, **Total Gold**, **Realm Gold**, and customizable **Gold Farming Goals** (`/bfarm goal <amount>`).
- **Valuable Loot Drop Alerts (Toast):** Dedicated, draggable popup alert with item icon, quality-colored border, price source badge, formatted gold value, hover tooltip, click-to-dismiss, and optional sound whenever you loot an item above your configured gold threshold (default `10g`) or minimum quality (default `Rare+`).
- **Mailbox Gold Filter:** Choose between **Track All Mailbox Gold**, **Auction House Mail Only**, or **Ignore Mailbox Gold** so mail transfers never skew your session or active farm rates.
- Integrates seamlessly with **TradeSkillMaster (TSM)**, **Auctionator**, **Auc-Advanced (Auctioneer)**, and **Vendor** pricing sources, with optional chat loot value tags.

![Gold Module Expanded](https://media.forgecdn.net/attachments/2339/224/3-main-module-gold-png.png)

![Gold Indicators & Options](https://media.forgecdn.net/attachments/2339/225/4-gold-indicators-png.png)

---

## Daily Progress Charts & Summaries (`/bfarm progress`)

- Measure how much **Gold** (including **AH Sales**) and **XP / Levels** you earn day by day across your characters.
- Switch between **Overview**, **Economy**, **Loot & AH**, **Daily Progress**, **Daily Summary**, and **Level Summary** inside one unified window.

![Daily Progress — Gold Chart](https://media.forgecdn.net/attachments/2339/228/7-daily-progress-gold-png.png)

![Daily Progress — XP & Level Chart](https://media.forgecdn.net/attachments/2339/227/6-daily-progress-xp-png.png)

![Daily Summary Table](https://media.forgecdn.net/attachments/2339/229/8-daily-summary-png.png)

![Level Summary Breakdown](https://media.forgecdn.net/attachments/2339/230/9-level-summary-png.png)

---

## Experience (XP), Quest XP, Reputation Bars & Sleeping Bag Timer

- Live **XP/hr**, **Time-to-Level (TTL)**, **XP Remaining**, **Session XP**, **Level %**, and **Estimated Kills to Level**.
- **Custom XP & Reputation Bars:** Replaces the default Blizzard XP and Reputation bars with sleek Banana Farm bars featuring automatic width matching, lock/reset positioning, **Quest XP** segments (completed & in-progress), and rich standing/progress tooltips — or switch back to **Original Blizzard Bars** anytime in Options.
- **Cozy Sleeping Bag Rest Timer (WoW Forever / Classic):** Contextual draggable mini-bar that appears automatically while lying down in the Cozy Sleeping Bag, showing live **Well-Rested** stacks (`0/3` to `3/3`), a 3-segment progress bar, **1-minute refresh countdown** when renewing an existing `3/3` buff back to 2 hours, configurable **Expiry Alert** (`Off / 5 / 10 / 15 min`), optional completion sound, and a **Preview / Move** mode in Options.
- Level-up celebration toast notification, per-level quest & mob kill summaries, toggleable **Guild** and **Party** level-up chat announcements, and persistent character history (`/bfarm history`).

![XP Module Expanded](https://media.forgecdn.net/attachments/2339/223/2-main-module-xp-png.png)

![XP Indicators & Options](https://media.forgecdn.net/attachments/2339/226/5-xp-indicators-png.png)

---

## Quick Controls & Slash Commands

Use **`/bfarm`** (or **`/bananafarm`**):

| Command | Description |
| :--- | :--- |
| `/bfarm` | Show or hide the Banana Farm HUD |
| `/bfarm progress` | Open the Statistics Hub (Overview, Economy, Loot & AH, Charts) |
| `/bfarm farm [start <name>\|pause\|resume\|stop]` | Open or control Farm Sessions & Best Zones |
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
