# WoW Multi-Version Compatibility Matrix (`BananaFarm`)

Reference for auditing and gating features across all WoW flavors declared in `BananaFarm.toc`.

---

## 1. Declared Interface Versions & Flavors

| Interface Range | WoW Flavor | Priority | Key Technical Characteristics |
| :--- | :--- | :--- | :--- |
| `16001` | **WoW Forever** | **PRIMARY** | Classic Era-derived client (`_forever_`). All features must work here at 100%. |
| `11503–11509` | **Classic Era / Anniversary** | High | Modern Classic client (`C_Container`, `C_Item`, `Settings` available alongside legacy APIs). |
| `20504–20505` | **TBC Classic / Anniversary** | High | Same modern Classic engine; max level 70, updated XP curve. |
| `40401–40402` | **Cataclysm Classic** | Medium | Modern engine (`Settings`, `BackdropTemplate`, `C_Container`); max level 85, new XP curve. |
| `50500` | **Mists of Pandaria Classic** | Medium | Modern engine; max level 90, new XP curve. |
| `110105–110200` | **Retail — The War Within (11.x)** | Medium | Legacy globals removed (`GetContainer*`, `InterfaceOptions_*`, `GetSpellInfo`, `OnTooltipSetUnit`). Requires `C_*` namespaces & `TooltipDataProcessor`. |
| `120100–120107` | **Retail — Midnight (12.x)** | Medium | Everything from 11.x **plus** Secret Values (`issecretvalue`) restricting combat/unit health/chat payload inspection in combat and certain instances. |

---

## 2. Standard Cross-Version Shims (Use These When Adaptable)

| Area | Legacy / Classic API | Modern / Retail API | Recommended Safe Shim |
| :--- | :--- | :--- | :--- |
| **Bags** | `GetContainerNumSlots`, `GetContainerItemInfo` | `C_Container.GetContainerNumSlots`, `C_Container.GetContainerItemInfo` | `local fn = (C_Container and C_Container.GetContainerNumSlots) or GetContainerNumSlots` |
| **Items** | `GetItemInfo`, `GetItemInfoInstant` | `C_Item.GetItemInfo`, `C_Item.GetItemInfoInstant` | `local fn = (C_Item and C_Item.GetItemInfo) or GetItemInfo` |
| **AddOn Metadata** | `GetAddOnMetadata`, `IsAddOnLoaded` | `C_AddOns.GetAddOnMetadata`, `C_AddOns.IsAddOnLoaded` | `local fn = (C_AddOns and C_AddOns.GetAddOnMetadata) or GetAddOnMetadata` |
| **Options Panel** | `InterfaceOptions_AddCategory` | `Settings.RegisterCanvasLayoutCategory` + `Settings.RegisterAddOnCategory` | Prefer `Settings.*` when present, fallback to `InterfaceOptions_AddCategory`. |
| **Tooltips** | `GameTooltip:HookScript("OnTooltipSetUnit", fn)` | `TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Unit, fn)` | Prefer `TooltipDataProcessor` when present, fallback to `HookScript`. |
| **Backdrops** | `CreateFrame("Frame", ...)` + `SetBackdrop` | Requires `"BackdropTemplate"` mixin | Pass `"BackdropTemplate"` when `BackdropTemplateMixin` exists. |
| **Events** | `frame:RegisterEvent(ev)` (throws if unknown) | Some events differ by flavor | Always register through `ns:RegisterEvent(ev, fn)` (`pcall`-protected). |
| **Chart Lines** | `frame:CreateLine()` | Available on modern clients | Guard with `type(frame.CreateLine) == "function"`. |
| **Max Level** | Classic `60` | `GetMaxLevelForPlayerExpansion()` / `MAX_PLAYER_LEVEL` | Never hardcode `60`; use `GetMaxLevelForPlayerExpansion and GetMaxLevelForPlayerExpansion() or MAX_PLAYER_LEVEL or 60`. |
| **Sound** | String sound name | `SOUNDKIT.*` numeric ID | Guard `PlaySound` and `SOUNDKIT` before calling. |

---

## 3. Retail Midnight (12.0+) Secret Values Considerations

In Retail 12.0+ (Midnight), Blizzard introduced **Secret Values** (`issecretvalue(val)`). Certain values returned by events or unit APIs cannot be compared, concatenated, formatted, or matched with Lua patterns while secret (doing so throws a Lua error).

High-risk areas in `BananaFarm`:
- **`UNIT_HEALTH` / `UnitHealth("player")` / `UnitHealthMax("player")`** (used in `Core/DailyProgress.lua` for close-call / combat tracking): Check `issecretvalue` before numeric comparisons, or disable combat-health-based metrics on Midnight (`toc >= 120000`).
- **`CHAT_MSG_*` payloads** (`CHAT_MSG_COMBAT_XP_GAIN`, `CHAT_MSG_LOOT`, `CHAT_MSG_MONEY`, `CHAT_MSG_COMBAT_HONOR_GAIN`): Guard `msg` with `if type(msg) ~= "string" or (issecretvalue and issecretvalue(msg)) then return end`.
- **Tooltip unit inspection** (`Modules/XPTooltip.lua`): `UnitLevel`, `UnitClassification`, `UnitCanAttack`, `UnitIsTapDenied` — wrap or disable on flavors where enemy XP estimation formulas do not apply (e.g., Retail level scaling makes Classic mob-XP formulas inaccurate).

---

## 4. Forever-First Feature Gating Pattern

When a feature cannot be cleanly adapted to a non-Forever flavor, use a centralized capability table (in `Core/Init.lua` or `Core/Compat.lua`):

```lua
local _, _, _, tocVersion = GetBuildInfo()
tocVersion = tonumber(tocVersion) or 0

local isForever = (tocVersion >= 16000 and tocVersion < 20000)
local isRetail = (WOW_PROJECT_ID and WOW_PROJECT_MAINLINE and WOW_PROJECT_ID == WOW_PROJECT_MAINLINE) or (tocVersion >= 100000)
local isMidnight = isRetail and tocVersion >= 120000

ns.Compat = {
    tocVersion = tocVersion,
    isForever = isForever,
    isRetail = isRetail,
    isMidnight = isMidnight,
    features = {
        -- Forever ALWAYS keeps features enabled.
        -- Disable specific features on non-Forever flavors only when incompatible.
        exampleFeature = isForever or (not isMidnight),
    },
}

function ns:IsFeatureSupported(key)
    if ns.Compat.isForever then
        return true
    end
    return ns.Compat.features[key] ~= false
end
```

### Checklist When Disabling a Feature on Non-Forever Flavors
- [ ] Forever (`isForever == true`) is completely unaffected.
- [ ] Event listeners and `GameTooltip` hooks for that feature are skipped on unsupported flavors.
- [ ] Options UI checkboxes/sections and context menu entries for that feature are hidden (or disabled with explanation) on unsupported flavors.
- [ ] Module cards do not display broken or permanently-zero rows for that feature.
- [ ] Slash commands for that feature handle unsupported flavors gracefully without Lua errors.
