local _, ns = ...

local Compat = ns.Compat
local Format = ns.Format

local function Readable(val)
    if Compat and Compat.Readable then
        return Compat.Readable(val)
    end
    if val == nil or (type(issecretvalue) == "function" and issecretvalue(val) == true) then
        return nil
    end
    return val
end

local function IsSecretTable(val)
    if Compat and Compat.IsSecretTable then
        return Compat.IsSecretTable(val)
    end
    return type(issecrettable) == "function" and issecrettable(val) == true
end

local LootLedger = {
    initialized = false,
    tooltipHooked = false,
    hooksInstalled = false,
    merchantOpen = false,
    callbacks = {},
}
ns.LootLedger = LootLedger

local function GetNowEpoch()
    if type(time) == "function" then
        return time()
    end
    return 0
end

local function GetCharKey()
    local name = (type(UnitName) == "function" and Readable(UnitName("player"))) or "Unknown"
    local realm = (type(GetRealmName) == "function" and Readable(GetRealmName())) or nil
    if (type(realm) ~= "string" or realm == "") and type(GetNormalizedRealmName) == "function" then
        realm = Readable(GetNormalizedRealmName())
    end
    return (type(realm) == "string" and realm ~= "") and (name .. "-" .. realm) or name
end

local function GetCurrentZoneName()
    local zone = (type(GetRealZoneText) == "function" and Readable(GetRealZoneText())) or nil
    if not zone or zone == "" then
        zone = (type(GetZoneText) == "function" and Readable(GetZoneText())) or nil
    end
    return (type(zone) == "string" and zone ~= "") and zone or (ns.L["FARM_UNKNOWN_ZONE"] or "Unknown")
end

-- Build localized self-loot patterns (same approach as Gold.lua / FarmSessions.lua)
local function BuildLootPattern(template, isMultiple)
    if type(template) ~= "string" or template == "" then
        return nil
    end
    local pat = template:gsub("([%(%)%.%%%+%-%*%?%[%]%^%$])", "%%%1")
    if isMultiple then
        pat = pat:gsub("%%%%s", "(.+)"):gsub("%%%%d", "(%%d+)")
    else
        pat = pat:gsub("%%%%s", "(.+)")
    end
    return "^" .. pat .. "$"
end

local multiLootPatterns = {}
local singleLootPatterns = {}
local function RegisterLootPattern(list, template, isMultiple)
    local p = BuildLootPattern(template, isMultiple)
    if p then
        table.insert(list, p)
    end
end

RegisterLootPattern(multiLootPatterns, LOOT_ITEM_SELF_MULTIPLE, true)
RegisterLootPattern(multiLootPatterns, LOOT_ITEM_PUSHED_SELF_MULTIPLE, true)
RegisterLootPattern(singleLootPatterns, LOOT_ITEM_SELF, false)
RegisterLootPattern(singleLootPatterns, LOOT_ITEM_PUSHED_SELF, false)

local function ParseSelfLootMessage(msg)
    msg = Readable(msg)
    if type(msg) ~= "string" or not msg:find("|Hitem:", 1, true) then
        return nil, nil
    end
    for _, pat in ipairs(multiLootPatterns) do
        local link, qtyStr = msg:match(pat)
        if link and link:find("|Hitem:", 1, true) then
            return link, tonumber(qtyStr) or 1
        end
    end
    for _, pat in ipairs(singleLootPatterns) do
        local link = msg:match(pat)
        if link and link:find("|Hitem:", 1, true) then
            return link, 1
        end
    end
    return nil, nil
end

local function ExtractItemID(itemLink)
    if type(itemLink) ~= "string" then
        return nil
    end
    return tonumber(itemLink:match("item:(%d+)"))
end

local function FormatTimeAgo(ts)
    if not ts or ts <= 0 then
        return "--"
    end
    local diff = math.max(0, GetNowEpoch() - ts)
    if diff < 60 then
        return ns.L["LOOT_LEDGER_JUST_NOW"] or "just now"
    elseif diff < 3600 then
        return string.format(ns.L["LOOT_LEDGER_MIN_AGO_FMT"] or "%dm ago", math.floor(diff / 60))
    elseif diff < 86400 then
        return string.format(ns.L["LOOT_LEDGER_HR_AGO_FMT"] or "%dh ago", math.floor(diff / 3600))
    else
        return string.format(ns.L["LOOT_LEDGER_DAY_AGO_FMT"] or "%dd ago", math.floor(diff / 86400))
    end
end

function LootLedger:GetDB()
    if ns.DB and ns.DB.Init then
        ns.DB:Init()
    end
    BananaFarmDB = BananaFarmDB or {}
    if type(BananaFarmDB.lootLedger) ~= "table" then
        BananaFarmDB.lootLedger = {}
    end
    local db = BananaFarmDB.lootLedger
    if type(db.items) ~= "table" then
        db.items = {}
    end
    if type(db.overrides) ~= "table" then
        db.overrides = {}
    end
    if db.tooltipEnabled == nil then
        db.tooltipEnabled = true
    end
    return db
end

function LootLedger:RegisterCallback(fn)
    if type(fn) == "function" then
        table.insert(self.callbacks, fn)
    end
end

function LootLedger:NotifyChange()
    for _, fn in ipairs(self.callbacks) do
        pcall(fn)
    end
end

function LootLedger:IsTooltipEnabled()
    return self:GetDB().tooltipEnabled ~= false
end

function LootLedger:SetTooltipEnabled(enabled)
    self:GetDB().tooltipEnabled = enabled and true or false
end

-- =============================================================================
-- Custom Price Overrides & AH Exclusions
-- =============================================================================

function LootLedger:GetItemOverride(itemID)
    itemID = tonumber(itemID)
    if not itemID then
        return nil
    end
    local db = self:GetDB()
    local ov = db.overrides[itemID]
    if type(ov) == "table" and type(ov.mode) == "string" then
        return ov
    end
    return nil
end

function LootLedger:SetItemOverride(itemID, mode, copper)
    itemID = tonumber(itemID)
    if not itemID then
        return
    end
    local db = self:GetDB()
    if mode ~= "custom" and mode ~= "vendor_only" and mode ~= "ignore" then
        db.overrides[itemID] = nil
    else
        db.overrides[itemID] = {
            mode = mode,
            copper = (mode == "custom") and math.max(0, math.floor(tonumber(copper) or 0)) or 0,
        }
    end
    self:NotifyChange()
end

function LootLedger:ClearItemOverride(itemID)
    itemID = tonumber(itemID)
    if not itemID then
        return
    end
    self:GetDB().overrides[itemID] = nil
    self:NotifyChange()
end

function LootLedger:GetOverrideCount()
    local count = 0
    for _ in pairs(self:GetDB().overrides) do
        count = count + 1
    end
    return count
end

-- =============================================================================
-- Persistent Loot Recording
-- =============================================================================

local function ReadItemMeta(itemLink)
    local getItemInfo = (C_Item and C_Item.GetItemInfo) or GetItemInfo
    if type(getItemInfo) ~= "function" then
        return nil, 1, nil, 0
    end
    local ok, name, _, quality, _, _, _, _, _, _, icon, vendorPrice = pcall(getItemInfo, itemLink)
    if not ok then
        return nil, 1, nil, 0
    end
    return Readable(name), tonumber(Readable(quality)) or 1, Readable(icon), tonumber(Readable(vendorPrice)) or 0
end

function LootLedger:RecordLoot(itemLink, qty)
    local itemID = ExtractItemID(itemLink)
    qty = tonumber(qty) or 1
    if not itemID or qty <= 0 then
        return
    end

    local db = self:GetDB()
    local charKey = GetCharKey()
    local nowEpoch = GetNowEpoch()
    local zone = GetCurrentZoneName()

    local function CommitRecord(ahCopper)
        local name, quality, icon, vendorCopper = ReadItemMeta(itemLink)
        if not name or name == "" then
            name = itemLink:match("%[(.-)%]") or ("Item #" .. tostring(itemID))
        end

        local rec = db.items[itemID]
        if type(rec) ~= "table" then
            rec = {
                itemID = itemID,
                itemLink = itemLink,
                name = name,
                quality = quality,
                icon = icon,
                count = 0,
                byChar = {},
                lastLootedAt = nowEpoch,
                lastZone = zone,
                vendorUnit = vendorCopper,
                ahUnit = 0,
            }
            db.items[itemID] = rec
        end

        rec.itemLink = itemLink
        rec.name = name
        rec.quality = quality
        if icon then
            rec.icon = icon
        end
        rec.count = (rec.count or 0) + qty
        rec.byChar = rec.byChar or {}
        rec.byChar[charKey] = (rec.byChar[charKey] or 0) + qty
        rec.lastLootedAt = nowEpoch
        rec.lastZone = zone
        rec.vendorUnit = vendorCopper
        if ahCopper and ahCopper > 0 then
            rec.ahUnit = ahCopper
        end

        self:NotifyChange()
    end

    if ns.Price and ns.Price.EvaluateItem then
        -- Query market value without override interference to store reference AH price
        ns.Price:EvaluateItem(itemLink, "auto", function(unitVal, usedSource)
            local ahVal = (usedSource and usedSource ~= "vendor" and usedSource ~= "ignored") and (tonumber(unitVal) or 0) or 0
            CommitRecord(ahVal)
        end)
    else
        CommitRecord(0)
    end
end

-- =============================================================================
-- Query APIs (for Phase 3 Loot & AH Tab)
-- =============================================================================

function LootLedger:GetItemStats(itemID)
    itemID = tonumber(itemID)
    if not itemID then
        return nil
    end
    return self:GetDB().items[itemID]
end

function LootLedger:GetItems(opts)
    opts = opts or {}
    local db = self:GetDB()
    local filterChar = opts.charKey
    local search = (type(opts.search) == "string" and opts.search ~= "") and opts.search:lower() or nil
    local minQuality = tonumber(opts.minQuality) or 0
    local onlyOverrides = opts.onlyOverrides == true
    local sortBy = opts.sortBy or "count"
    local sortAsc = opts.sortAsc == true

    local results = {}
    local totalQty = 0
    for itemID, rec in pairs(db.items) do
        if type(rec) == "table" then
            local charQty = rec.count or 0
            if filterChar and filterChar ~= "ALL" then
                charQty = (type(rec.byChar) == "table" and rec.byChar[filterChar]) or 0
            end
            if charQty > 0 then
                local ov = db.overrides[itemID]
                local okQual = (tonumber(rec.quality) or 1) >= minQuality
                local okOv = (not onlyOverrides) or (ov ~= nil)
                local okSearch = true
                if search then
                    local nm = (rec.name or ""):lower()
                    local zn = (rec.lastZone or ""):lower()
                    okSearch = (nm:find(search, 1, true) ~= nil) or (zn:find(search, 1, true) ~= nil)
                end
                if okQual and okOv and okSearch then
                    local ahSale = (ns.Ledger and ns.Ledger.GetItemAHSaleStats) and ns.Ledger:GetItemAHSaleStats(rec.name) or nil
                    totalQty = totalQty + charQty
                    table.insert(results, {
                        itemID = itemID,
                        itemLink = rec.itemLink,
                        name = rec.name or ("Item #" .. tostring(itemID)),
                        quality = rec.quality or 1,
                        icon = rec.icon,
                        count = charQty,
                        lastLootedAt = rec.lastLootedAt or 0,
                        lastZone = rec.lastZone or "",
                        vendorUnit = rec.vendorUnit or 0,
                        ahUnit = rec.ahUnit or 0,
                        override = ov,
                        ahSale = ahSale,
                    })
                end
            end
        end
    end

    table.sort(results, function(a, b)
        local va, vb
        if sortBy == "name" then
            va, vb = (a.name or ""):lower(), (b.name or ""):lower()
        elseif sortBy == "lastLootedAt" then
            va, vb = a.lastLootedAt or 0, b.lastLootedAt or 0
        elseif sortBy == "vendorUnit" then
            va, vb = a.vendorUnit or 0, b.vendorUnit or 0
        elseif sortBy == "ahUnit" then
            va, vb = a.ahUnit or 0, b.ahUnit or 0
        elseif sortBy == "mySale" then
            va = (a.ahSale and a.ahSale.avgUnit) or 0
            vb = (b.ahSale and b.ahSale.avgUnit) or 0
        else
            va, vb = a.count or 0, b.count or 0
        end
        if va == vb then
            return (a.name or "") < (b.name or "")
        end
        if sortAsc then
            return va < vb
        end
        return va > vb
    end)

    return results, totalQty
end

-- =============================================================================
-- Item Tooltip Integration (Forever / Classic / Retail)
-- =============================================================================

local function ExtractTooltipItemLink(tooltip, data)
    if type(data) == "table" and not IsSecretTable(data) then
        local id = tonumber(Readable(data.id))
        if id and id > 0 then
            local getItemInfo = (C_Item and C_Item.GetItemInfo) or GetItemInfo
            if type(getItemInfo) == "function" then
                local ok, name, link = pcall(getItemInfo, id)
                if ok then
                    return id, Readable(name), Readable(link)
                end
            end
            return id, nil, nil
        end
    end
    if tooltip and type(tooltip.GetItem) == "function" then
        local ok, name, link = pcall(tooltip.GetItem, tooltip)
        if ok then
            name = Readable(name)
            link = Readable(link)
            local id = ExtractItemID(link)
            if id then
                return id, name, link
            end
        end
    end
    return nil, nil, nil
end

function LootLedger:RecordVendorSale(itemLink, qty, unitVendorCopper)
    local itemID = ExtractItemID(itemLink)
    qty = math.max(1, math.floor(tonumber(qty) or 1))
    if not itemID then
        return
    end

    local db = self:GetDB()
    local nowEpoch = GetNowEpoch()
    local name, quality, icon, metaVendor = ReadItemMeta(itemLink)
    local unitCopper = tonumber(unitVendorCopper)
    if not unitCopper or unitCopper <= 0 then
        unitCopper = tonumber(metaVendor) or 0
    end
    if unitCopper <= 0 then
        return
    end
    if not name or name == "" then
        name = itemLink:match("%[(.-)%]") or ("Item #" .. tostring(itemID))
    end

    local rec = db.items[itemID]
    if type(rec) ~= "table" then
        rec = {
            itemID = itemID,
            itemLink = itemLink,
            name = name,
            quality = quality,
            icon = icon,
            count = 0,
            byChar = {},
            lastLootedAt = 0,
            lastZone = GetCurrentZoneName(),
            vendorUnit = unitCopper,
            ahUnit = 0,
        }
        db.items[itemID] = rec
    end

    rec.vendorUnit = unitCopper
    rec.vendorSoldCount = (rec.vendorSoldCount or 0) + qty
    rec.vendorSoldCopper = (rec.vendorSoldCopper or 0) + (unitCopper * qty)
    rec.lastVendorSoldAt = nowEpoch
    self:NotifyChange()
end

function LootLedger:OnBagItemUsedForSale(bag, slot)
    if not self.merchantOpen then
        return
    end
    if type(InRepairMode) == "function" and Readable(InRepairMode()) == true then
        return
    end
    if type(bag) ~= "number" or type(slot) ~= "number" then
        return
    end

    local link, stackCount = nil, 1
    if C_Container and type(C_Container.GetContainerItemInfo) == "function" then
        local ok, info = pcall(C_Container.GetContainerItemInfo, bag, slot)
        if ok and type(info) == "table" and not IsSecretTable(info) then
            link = Readable(info.hyperlink)
            stackCount = tonumber(Readable(info.stackCount)) or 1
        end
    elseif type(GetContainerItemInfo) == "function" then
        local ok, _, cnt, _, _, _, _, l = pcall(GetContainerItemInfo, bag, slot)
        if ok then
            link = Readable(l)
            stackCount = tonumber(Readable(cnt)) or 1
        end
    end

    if link and stackCount and stackCount > 0 then
        self:RecordVendorSale(link, stackCount, nil)
    end
end

function LootLedger:InstallVendorHooks()
    if self.hooksInstalled or type(hooksecurefunc) ~= "function" then
        return
    end
    self.hooksInstalled = true

    if C_Container and type(C_Container.UseContainerItem) == "function" then
        hooksecurefunc(C_Container, "UseContainerItem", function(bag, slot)
            LootLedger:OnBagItemUsedForSale(bag, slot)
        end)
    elseif type(UseContainerItem) == "function" then
        hooksecurefunc("UseContainerItem", function(bag, slot)
            LootLedger:OnBagItemUsedForSale(bag, slot)
        end)
    end
end

local function OnTooltipSetItem(tooltip, data)
    if not tooltip or tooltip ~= GameTooltip then
        return
    end
    if not LootLedger:IsTooltipEnabled() then
        return
    end

    local itemID, itemName = ExtractTooltipItemLink(tooltip, data)
    if not itemID then
        return
    end

    local lootRec = LootLedger:GetItemStats(itemID)
    local ov = LootLedger:GetItemOverride(itemID)
    local lookupName = itemName or (lootRec and lootRec.name)
    local ahSale = (lookupName and ns.Ledger and ns.Ledger.GetItemAHSaleStats)
        and ns.Ledger:GetItemAHSaleStats(lookupName) or nil

    if not lootRec and not ahSale and not ov then
        return
    end

    local L = ns.L
    tooltip:AddLine(" ")
    tooltip:AddLine("|cffffd647Banana Farm|r")

    if lootRec and (lootRec.count or 0) > 0 then
        local agoStr = FormatTimeAgo(lootRec.lastLootedAt)
        tooltip:AddDoubleLine(
            L["LOOT_LEDGER_TT_LOOTED"] or "Looted:",
            string.format("%s (%s)", Format.Number(lootRec.count), agoStr),
            0.78, 0.84, 0.90,
            0.95, 0.95, 0.95
        )
    end

    if ahSale and (ahSale.count or 0) > 0 then
        tooltip:AddDoubleLine(
            L["LOOT_LEDGER_TT_MY_AH"] or "My AH Sales:",
            string.format("%dx · %s", ahSale.count, Format.Money(ahSale.totalCopper or 0)),
            0.78, 0.84, 0.90,
            1.00, 0.84, 0.30
        )
        if type(IsShiftKeyDown) == "function" and IsShiftKeyDown() then
            tooltip:AddDoubleLine(
                L["LOOT_LEDGER_TT_MY_AH_AVG"] or "Avg AH Sale:",
                Format.Money(ahSale.avgUnit or 0),
                0.68, 0.76, 0.84,
                0.95, 0.90, 0.58
            )
        end
    end

    if lootRec and (lootRec.vendorSoldCount or 0) > 0 then
        tooltip:AddDoubleLine(
            L["LOOT_LEDGER_TT_VENDOR_SOLD"] or "Sold to Vendor:",
            string.format("%dx · %s", lootRec.vendorSoldCount, Format.Money(lootRec.vendorSoldCopper or 0)),
            0.78, 0.84, 0.90,
            0.92, 0.82, 0.48
        )
    end

    if ov then
        local ovText
        if ov.mode == "custom" then
            ovText = Format.Money(ov.copper or 0)
        elseif ov.mode == "vendor_only" then
            ovText = L["LOOT_LEDGER_OV_VENDOR_ONLY"] or "Vendor only (AH excluded)"
        else
            ovText = L["LOOT_LEDGER_OV_IGNORED"] or "Ignored (0c)"
        end
        tooltip:AddDoubleLine(
            L["LOOT_LEDGER_TT_OVERRIDE"] or "Custom Price:",
            ovText,
            0.78, 0.84, 0.90,
            0.55, 0.92, 1.00
        )
    end
end

function LootLedger:AttachTooltipHook()
    if self.tooltipHooked then
        return
    end
    self.tooltipHooked = true

    if TooltipDataProcessor and Enum and Enum.TooltipDataType and Enum.TooltipDataType.Item then
        TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, OnTooltipSetItem)
    elseif GameTooltip and type(GameTooltip.HookScript) == "function" then
        GameTooltip:HookScript("OnTooltipSetItem", function(tt)
            OnTooltipSetItem(tt, nil)
        end)
    end
end

function LootLedger:Init()
    if self.initialized then
        return
    end
    self.initialized = true
    self:GetDB()
    self:AttachTooltipHook()
    self:InstallVendorHooks()

    ns:RegisterEvent("MERCHANT_SHOW", function()
        self.merchantOpen = true
    end)
    ns:RegisterEvent("MERCHANT_CLOSED", function()
        self.merchantOpen = false
    end)
    ns:RegisterEvent("CHAT_MSG_LOOT", function(_, msg)
        local itemLink, qty = ParseSelfLootMessage(msg)
        if itemLink and qty and qty > 0 then
            self:RecordLoot(itemLink, qty)
        end
    end)
end
