---
name: wow-compat-check
description: >-
  Audits and enforces multi-version World of Warcraft compatibility for
  BananaFarm across Forever, Classic Era, TBC, Cataclysm, MoP Classic,
  and Retail (TWW & Midnight). Use this skill when checking whether features
  work across all WoW flavors, before a release, or after adding/modifying
  gameplay tracking, UI, tooltips, or WoW API calls. Always prioritizes WoW
  Forever and cleanly disables incompatible features on other flavors when a
  cross-version implementation is not possible.
---

# WoW Multi-Version Compatibility Check (`BananaFarm`)

Verify that every feature, API call, event, and UI component works cleanly across all WoW versions declared in `BananaFarm.toc` — not only WoW Forever.

For the full flavor matrix, API shim table, and Midnight 12.0+ rules, read [references/wow-flavor-matrix.md](./references/wow-flavor-matrix.md).

---

## Core Policy: Forever-First Priority

When evaluating any feature or API across WoW flavors, apply this strict 3-tier decision rule:

1. **Preserve Forever (`16001`) above all else:** Never remove, weaken, or complicate a feature on WoW Forever to satisfy another client version.
2. **Adapt when feasible:** If a feature *can* work on other flavors using a clean compatibility shim (e.g., `C_Container` fallback, `C_Item` fallback, `TooltipDataProcessor` vs `OnTooltipSetUnit`, `Settings` vs `InterfaceOptions_AddCategory`, `BackdropTemplate`), implement the cross-flavor shim.
3. **Disable cleanly on incompatible non-Forever flavors when NOT feasible:** If a feature relies on APIs, events, formulas, or combat/chat data that do not exist or are restricted (e.g., Retail 12.0+ Secret Values, Classic-only XP formulas, Forever-specific mechanics) and cannot be reliably implemented on those flavors:
   - Keep the feature **100% enabled and unchanged on Forever**.
   - **Disable only that feature/sub-feature** on the incompatible flavor(s) via explicit capability checks.
   - Skip registering unused/incompatible events and hooks on disabled flavors.
   - Hide or gracefully omit the disabled metric/UI control/tooltip section on those flavors so users never encounter Lua errors, dead buttons, or misleading `0` values.

---

## Workflow Steps

### 1. Run the Automated Static Compatibility Audit

Execute the scanner from the repository root:

```bash
python3 .agents/skills/wow-compat-check/scripts/audit_wow_compat.py
```

Review the report, which lists:
- All WoW flavors currently declared in `BananaFarm.toc` (`## Interface:`).
- Deprecated/removed global APIs without modern `C_*` fallbacks.
- Raw `:RegisterEvent(` calls bypassing `ns:RegisterEvent` (`pcall`-protected).
- UI/Tooltip/Backdrop/Sound compatibility risks.
- Retail 12.0+ (Midnight) Secret Value exposure points (`UnitHealth`, `CHAT_MSG_*` pattern matching, etc.).
- Gameplay formula or max-level assumptions (e.g., Classic XP formulas, hardcoded level caps).

### 2. Evaluate Every Feature Across All Declared Flavors

For each module and feature (`Modules/XP.lua`, `Modules/XPTooltip.lua`, `Modules/Gold.lua`, `Core/DailyProgress.lua`, `Core/FarmSessions.lua`, `Core/Price.lua`, `Core/Session.lua`, and `UI/*`), classify each finding into one of three verdicts:

| Verdict | Action |
| :--- | :--- |
| **Compatible** | Works on Forever and all other declared flavors (or already guarded with safe shims). |
| **Adaptable** | Fails on one or more flavors, but can be fixed cleanly with a shim without affecting Forever. |
| **Forever-Only / Flavor-Restricted** | Cannot be implemented reliably on specific flavor(s). Keep enabled on Forever (and any compatible flavors) and **disable cleanly** on incompatible flavor(s). |

### 3. Implement Shims or Flavor Feature Gates

When implementing fixes or disabling incompatible features on non-Forever clients:

1. **Centralize flavor & capability detection** (e.g., in `Core/Init.lua` as `ns.Compat` or `ns:IsFeatureSupported(featureKey)`):
   - Detect client flavor using `select(4, GetBuildInfo())` (`tocVersion`) and `WOW_PROJECT_ID` (`WOW_PROJECT_MAINLINE`, `WOW_PROJECT_CLASSIC`, `WOW_PROJECT_BURNING_CRUSADE_CLASSIC`, `WOW_PROJECT_CATACLYSM_CLASSIC`, `WOW_PROJECT_MISTS_CLASSIC`).
   - Identify **Forever** explicitly (`tocVersion == 16001` or `tocVersion >= 16000 and tocVersion < 20000`).
   - Identify **Retail Midnight (12.0+)** explicitly (`isRetail and tocVersion >= 120000`).
   - Define explicit boolean capability flags (e.g., `ns.Compat.features.enemyXPTooltip`, `ns.Compat.features.mobKillTracking`, `ns.Compat.features.chatLootParsing`) so Forever is always `true` and incompatible flavors evaluate to `false`.
2. **Guard all layers of a disabled feature:**
   - **Event registration / hooks:** Do not attach hooks or process events for disabled features.
   - **Metrics / Cards:** Exclude disabled metrics from module card definitions or mark them unsupported so they do not render broken rows.
   - **Options / Menus / Slash commands:** Hide or clearly indicate disabled toggles in `UI/OptionsWindow.lua`, `UI/Menu.lua`, and `Core/SlashCommands.lua` (e.g., printing a friendly localized message if a user invokes a slash command for a disabled feature on that flavor).
   - **Defensive runtime safety:** Use `issecretvalue` (when available on Retail 12.0+) before arithmetic/string operations on potentially secret combat/chat/unit values.

### 4. Re-Run Verification & Report

1. Re-run `python3 .agents/skills/wow-compat-check/scripts/audit_wow_compat.py` to confirm all actionable findings are resolved or explicitly acknowledged.
2. Check that `BananaFarm.toc` loads any newly added files (if a new `Core/Compat.lua` was created) in the right order (right after `Core\Init.lua`).
3. Present a clear compatibility matrix to the user showing:
   - Each feature and its status across **Forever**, **Classic Era/TBC/Cata/MoP**, **Retail (11.x)**, and **Retail Midnight (12.x)**.
   - What was **adapted** via shims.
   - What was **disabled on non-Forever flavors** (and why), confirming Forever remains 100% intact.
