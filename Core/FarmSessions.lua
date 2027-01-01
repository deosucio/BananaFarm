local _, ns = ...

local Price = ns.Price
local Compat = ns.Compat

local function Readable(val)
    if Compat and Compat.Readable then
        return Compat.Readable(val)
    end
    if val == nil or (type(issecretvalue) == "function" and issecretvalue(val) == true) then
        return nil
    end
    return val
end

local FarmSessions = {
    initialized = false,
    segmentStart = nil,
    lastXP = 0,
    lastMaxXP = 0,
    lastLevel = 0,
    lastMoney = 0,
    listeners = {},
    countedDeadGUIDs = {},
    lastDirectKillTime = 0,
    lastPromptedInstanceKey = nil,
}
ns.FarmSessions = FarmSessions

-- Loot message patterns (mirrors Gold module so FarmSessions stays independent)
local function BuildLootPattern(template, isMultiple)
    if not template then
        return nil
    end
    local p = template:gsub("([%(%)%.%%%+%-%*%?%[%]%^%$])", "%%%1")
    if isMultiple then
        p = p:gsub("%%%%1%%%$s", "(.+)"):gsub("%%%%s", "(.+)", 1)
        p = p:gsub("%%%%2%%%$d", "(%%d+)"):gsub("%%%%d", "(%%d+)", 1)
    else
        p = p:gsub("%%%%1%%%$s", "(.+)"):gsub("%%%%s", "(.+)", 1)
    end
    return "^" .. p .. "$"
end

local multiLootPatterns = {}
local singleLootPatterns = {}

local function RegisterLootPattern(list, template, isMultiple)
    local pat = BuildLootPattern(template, isMultiple)
    if pat then
        table.insert(list, pat)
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
        local itemText, qtyStr = msg:match(pat)
        local qty = tonumber(qtyStr)
        if itemText and qty and qty > 0 then
            local itemLink = itemText:match("(|c%x+|Hitem:.-|h%[.-%]|h|r)") or itemText:match("(|Hitem:.-|h%[.-%]|h)")
            if itemLink then
                return itemLink, qty
            end
        end
    end

    for _, pat in ipairs(singleLootPatterns) do
        local itemText = msg:match(pat)
        if itemText then
            local itemLink = itemText:match("(|c%x+|Hitem:.-|h%[.-%]|h|r)") or itemText:match("(|Hitem:.-|h%[.-%]|h)")
            if itemLink then
                return itemLink, 1
            end
        end
    end

    return nil, nil
end

local function Trim(str)
    if type(str) ~= "string" then
        return ""
    end
    return str:match("^%s*(.-)%s*$") or ""
end

local function GetNowEpoch()
    return (type(time) == "function" and time()) or 0
end

local function GetCharInfo()
    local name = (type(UnitName) == "function" and UnitName("player")) or "Player"
    local realm = (type(GetRealmName) == "function" and GetRealmName()) or "Realm"
    local level = (type(UnitLevel) == "function" and UnitLevel("player")) or 1
    return name, realm, name .. "-" .. realm, level
end

function FarmSessions:GetCurrentZoneInfo()
    local zone = (type(GetRealZoneText) == "function" and GetRealZoneText()) or ""
    if zone == "" and type(GetZoneText) == "function" then
        zone = GetZoneText() or ""
    end
    local subzone = (type(GetSubZoneText) == "function" and GetSubZoneText()) or ""
    return Trim(zone), Trim(subzone)
end

function FarmSessions:GetDB()
    if ns.DB and ns.DB.Init then
        ns.DB:Init()
    end
    BananaFarmDB = BananaFarmDB or {}
    if type(BananaFarmDB.farmSessions) ~= "table" then
        BananaFarmDB.farmSessions = {}
    end
    local fdb = BananaFarmDB.farmSessions
    if type(fdb.nextId) ~= "number" or fdb.nextId < 1 then
        fdb.nextId = 1
    end
    if type(fdb.runs) ~= "table" then
        fdb.runs = {}
    end
    if fdb.priceMode ~= "vendor" and fdb.priceMode ~= "auto" then
        fdb.priceMode = "auto"
    end
    if type(fdb.sortBy) ~= "string" then
        fdb.sortBy = "updatedAt"
    end
    if fdb.sortDesc == nil then
        fdb.sortDesc = true
    end
    if type(fdb.filterChar) ~= "string" or fdb.filterChar == "" then
        fdb.filterChar = "ALL"
    end
    if type(fdb.barMetric) ~= "string" then
        fdb.barMetric = "none"
    end
    return fdb
end

function FarmSessions:GetBarMetric()
    return self:GetDB().barMetric or "none"
end

function FarmSessions:SetBarMetric(metric)
    local valid = { none = true, xph = true, xp = true, gph = true, gold = true, name = true }
    if not valid[metric] then
        metric = "none"
    end
    self:GetDB().barMetric = metric
    self:NotifyChange()
end

function FarmSessions:FinishAllOtherRuns(keepRunId)
    local fdb = self:GetDB()
    local nowEpoch = GetNowEpoch()
    for _, run in ipairs(fdb.runs) do
        if run.id ~= keepRunId and run.status ~= "finished" then
            if fdb.activeId == run.id and run.status == "running" then
                self:FlushActiveSegment()
                self.segmentStart = nil
            end
            run.status = "finished"
            run.updatedAt = nowEpoch
        end
    end
end

function FarmSessions:NotifyChange()
    if ns.FarmWindow and ns.FarmWindow.Refresh then
        ns.FarmWindow:Refresh()
    end
    if ns.FarmDetailWindow and ns.FarmDetailWindow.Refresh then
        ns.FarmDetailWindow:Refresh()
    end
    if ns.StackManager and ns.StackManager.RefreshFarmButtonState then
        ns.StackManager:RefreshFarmButtonState()
    end
    if ns.ProgressWindow and ns.ProgressWindow.IsShown and ns.ProgressWindow:IsShown() then
        ns.ProgressWindow:Refresh()
    end
end

function FarmSessions:HasActiveOrPausedRun()
    local state, run = self:GetActiveState()
    return (state == "running" or state == "paused") and run ~= nil, run
end

function FarmSessions:FindRunById(runId)
    if not runId then
        return nil, nil
    end
    local fdb = self:GetDB()
    for idx, run in ipairs(fdb.runs) do
        if run.id == runId then
            return run, idx
        end
    end
    return nil, nil
end

function FarmSessions:GetActiveRun()
    local fdb = self:GetDB()
    if not fdb.activeId then
        return nil
    end
    return self:FindRunById(fdb.activeId)
end

function FarmSessions:IsRunning()
    local run = self:GetActiveRun()
    return run ~= nil and run.status == "running" and self.segmentStart ~= nil
end

function FarmSessions:GetActiveState()
    local run = self:GetActiveRun()
    if not run then
        return "idle", nil
    end
    if run.status == "running" and self.segmentStart then
        return "running", run
    elseif run.status == "paused" then
        return "paused", run
    end
    return "idle", nil
end

function FarmSessions:CaptureBaselines()
    self.lastXP = (type(UnitXP) == "function" and UnitXP("player")) or 0
    self.lastMaxXP = (type(UnitXPMax) == "function" and UnitXPMax("player")) or 0
    self.lastLevel = (type(UnitLevel) == "function" and UnitLevel("player")) or 1
    self.lastMoney = (type(GetMoney) == "function" and GetMoney()) or 0
end

function FarmSessions:FlushActiveSegment()
    local run = self:GetActiveRun()
    if run and run.status == "running" and self.segmentStart then
        local now = GetTime()
        local dt = math.max(0, now - self.segmentStart)
        run.elapsedSeconds = (run.elapsedSeconds or 0) + dt
        self.segmentStart = now
        run.updatedAt = GetNowEpoch()
    end
end

function FarmSessions:GetRunElapsed(run)
    if not run then
        return 0
    end
    local elapsed = run.elapsedSeconds or 0
    local fdb = self:GetDB()
    if run.id == fdb.activeId and run.status == "running" and self.segmentStart then
        elapsed = elapsed + math.max(0, GetTime() - self.segmentStart)
    end
    return elapsed
end

function FarmSessions:GetPriceMode()
    return self:GetDB().priceMode
end

function FarmSessions:SetPriceMode(mode)
    if mode ~= "vendor" and mode ~= "auto" then
        return
    end
    self:GetDB().priceMode = mode
    self:NotifyChange()
end

function FarmSessions:TogglePriceMode()
    local cur = self:GetPriceMode()
    self:SetPriceMode(cur == "auto" and "vendor" or "auto")
end

function FarmSessions:GetSortConfig()
    local fdb = self:GetDB()
    return fdb.sortBy, fdb.sortDesc
end

function FarmSessions:SetSort(column)
    local fdb = self:GetDB()
    if fdb.sortBy == column then
        fdb.sortDesc = not fdb.sortDesc
    else
        fdb.sortBy = column
        -- Text columns default ascending, numeric/date columns default descending
        if column == "name" or column == "zone" or column == "character" then
            fdb.sortDesc = false
        else
            fdb.sortDesc = true
        end
    end
    self:NotifyChange()
end

function FarmSessions:GetFilterChar()
    return self:GetDB().filterChar
end

function FarmSessions:SetFilterChar(charKey)
    self:GetDB().filterChar = charKey or "ALL"
    self:NotifyChange()
end

function FarmSessions:GetRunGoldTotal(run, mode)
    if not run then
        return 0
    end
    mode = mode or self:GetPriceMode()
    local liquid = run.liquidEarned or 0
    local loot = (mode == "vendor") and (run.lootVendorCopper or 0) or (run.lootAhCopper or 0)
    return liquid + loot
end

function FarmSessions:GetRunRates(run, mode)
    if not run then
        return 0, 0
    end
    local elapsed = self:GetRunElapsed(run)
    if elapsed < 1 then
        return 0, 0
    end
    local hours = elapsed / 3600
    local xph = (run.xpGained or 0) / hours
    local gph = self:GetRunGoldTotal(run, mode) / hours
    return xph, gph
end

local function IsInBattleground()
    if type(IsInInstance) ~= "function" then
        return false
    end
    local inInstance, instanceType = IsInInstance()
    return Readable(inInstance) == true and Readable(instanceType) == "pvp"
end

local function ParseFarmHonorMessage(msg)
    msg = Readable(msg)
    if type(msg) ~= "string" or msg == "" then
        return 0
    end
    local amount = 0
    for numStr in msg:gmatch("(%d+)") do
        local n = tonumber(numStr)
        if n and n > 0 then
            amount = n
        end
    end
    return amount
end

function FarmSessions:CreateAndStart(name, zoneOverride, subzoneOverride, isDungeon, instanceID, isBattleground)
    local fdb = self:GetDB()

    -- Single active farm rule: finish any previous running/paused run before starting a new one
    self:FinishAllOtherRuns(nil)

    local curZone, curSubzone = self:GetCurrentZoneInfo()
    local zone = Trim(zoneOverride)
    if zone == "" then
        zone = curZone ~= "" and curZone or (ns.L["FARM_UNKNOWN_ZONE"] or "Unknown")
    end
    local subzone = Trim(subzoneOverride)
    if subzone == "" and zone == curZone then
        subzone = curSubzone
    end

    local cleanName = Trim(name)
    if cleanName == "" then
        cleanName = zone
    end

    local charName, realm, charKey, level = GetCharInfo()
    local nowEpoch = GetNowEpoch()

    local run = {
        id = fdb.nextId,
        name = cleanName,
        zone = zone,
        subzone = subzone,
        character = charName,
        realm = realm,
        charKey = charKey,
        levelStart = level,
        levelEnd = level,
        status = "running",
        isDungeon = isDungeon and true or false,
        isBattleground = (isBattleground == true) or (not isDungeon and IsInBattleground()),
        instanceID = instanceID,
        createdAt = nowEpoch,
        updatedAt = nowEpoch,
        segments = 1,
        elapsedSeconds = 0,
        xpGained = 0,
        honorGained = 0,
        liquidEarned = 0,
        lootVendorCopper = 0,
        lootAhCopper = 0,
        lootCount = 0,
        mobsKilled = 0,
        lootItems = {},
    }

    fdb.nextId = fdb.nextId + 1
    table.insert(fdb.runs, run)
    fdb.activeId = run.id
    self.segmentStart = GetTime()
    self:CaptureBaselines()

    ns:Print(string.format(ns.L["FARM_CHAT_STARTED_FMT"], run.name, run.zone))
    self:NotifyChange()
    return run
end

function FarmSessions:PauseActive(silent)
    local run = self:GetActiveRun()
    if not run or run.status ~= "running" then
        return false
    end

    self:FlushActiveSegment()
    run.status = "paused"
    run.updatedAt = GetNowEpoch()
    self.segmentStart = nil

    if not silent then
        ns:Print(string.format(ns.L["FARM_CHAT_PAUSED_FMT"], run.name))
    end
    self:NotifyChange()
    return true
end

function FarmSessions:ResumeRun(runId, silent)
    local fdb = self:GetDB()
    local run = self:FindRunById(runId or fdb.activeId)
    if not run then
        return false
    end

    -- Already running this exact run
    if fdb.activeId == run.id and run.status == "running" and self.segmentStart then
        return true
    end

    -- Single active farm rule: finish any other running/paused session first
    self:FinishAllOtherRuns(run.id)

    local _, _, charKey, level = GetCharInfo()
    if run.charKey == charKey then
        run.levelEnd = level
    end

    run.status = "running"
    run.segments = (run.segments or 1) + 1
    run.updatedAt = GetNowEpoch()
    fdb.activeId = run.id
    self.segmentStart = GetTime()
    self:CaptureBaselines()

    if not silent then
        ns:Print(string.format(ns.L["FARM_CHAT_RESUMED_FMT"], run.name))
    end
    self:NotifyChange()
    return true
end

function FarmSessions:FinishRun(runId, silent)
    local fdb = self:GetDB()
    local run = self:FindRunById(runId or fdb.activeId)
    if not run then
        return false
    end

    if fdb.activeId == run.id then
        if run.status == "running" then
            self:FlushActiveSegment()
        end
        self.segmentStart = nil
        fdb.activeId = nil
    end

    run.status = "finished"
    run.updatedAt = GetNowEpoch()

    if not silent then
        ns:Print(string.format(ns.L["FARM_CHAT_FINISHED_FMT"], run.name))
    end
    self:NotifyChange()
    return true
end

function FarmSessions:DeleteRun(runId)
    local fdb = self:GetDB()
    local run, idx = self:FindRunById(runId)
    if not run or not idx then
        return false
    end

    if fdb.activeId == run.id then
        self.segmentStart = nil
        fdb.activeId = nil
    end

    table.remove(fdb.runs, idx)

    -- If current filter character no longer exists, fall back to ALL
    if fdb.filterChar ~= "ALL" then
        local stillExists = false
        for _, r in ipairs(fdb.runs) do
            if r.charKey == fdb.filterChar then
                stillExists = true
                break
            end
        end
        if not stillExists then
            fdb.filterChar = "ALL"
        end
    end

    ns:Print(string.format(ns.L["FARM_CHAT_DELETED_FMT"], run.name))
    self:NotifyChange()
    return true
end

function FarmSessions:GetCharacters()
    local fdb = self:GetDB()
    local seen = {}
    local list = {}
    for _, run in ipairs(fdb.runs) do
        local key = run.charKey or run.character
        if key and key ~= "" and not seen[key] then
            seen[key] = true
            table.insert(list, key)
        end
    end
    table.sort(list)
    return list
end

function FarmSessions:GetFilteredSortedRuns()
    local fdb = self:GetDB()
    local filterChar = fdb.filterChar or "ALL"
    local mode = fdb.priceMode or "auto"
    local sortBy = fdb.sortBy or "updatedAt"
    local sortDesc = fdb.sortDesc ~= false

    local result = {}
    for _, run in ipairs(fdb.runs) do
        if filterChar == "ALL" or run.charKey == filterChar then
            table.insert(result, run)
        end
    end

    table.sort(result, function(a, b)
        local va, vb
        if sortBy == "name" then
            va = (a.name or ""):lower()
            vb = (b.name or ""):lower()
        elseif sortBy == "zone" then
            va = (a.zone or ""):lower()
            vb = (b.zone or ""):lower()
        elseif sortBy == "character" then
            va = (a.charKey or a.character or ""):lower()
            vb = (b.charKey or b.character or ""):lower()
        elseif sortBy == "elapsed" then
            va = self:GetRunElapsed(a)
            vb = self:GetRunElapsed(b)
        elseif sortBy == "xph" then
            va = select(1, self:GetRunRates(a, mode))
            vb = select(1, self:GetRunRates(b, mode))
        elseif sortBy == "gph" then
            va = select(2, self:GetRunRates(a, mode))
            vb = select(2, self:GetRunRates(b, mode))
        elseif sortBy == "gold" then
            va = self:GetRunGoldTotal(a, mode)
            vb = self:GetRunGoldTotal(b, mode)
        else -- updatedAt
            va = a.updatedAt or a.createdAt or 0
            vb = b.updatedAt or b.createdAt or 0
        end

        if va == vb then
            return (a.id or 0) > (b.id or 0)
        end
        if sortDesc then
            return va > vb
        end
        return va < vb
    end)

    return result
end

function FarmSessions:GetBestZonesSummary(priceMode, filterChar, sortBy)
    local fdb = self:GetDB()
    priceMode = priceMode or self:GetPriceMode()
    filterChar = filterChar or self:GetFilterChar()
    sortBy = sortBy or "avgGph"

    local byZone = {}
    for _, run in ipairs(fdb.runs) do
        local matchChar = (filterChar == "ALL" or run.charKey == filterChar)
        if matchChar then
            local zoneName = (type(run.zone) == "string" and run.zone ~= "") and run.zone or (ns.L["FARM_UNKNOWN_ZONE"] or "Unknown")
            local zKey = zoneName:lower()
            local z = byZone[zKey]
            if not z then
                z = {
                    zone = zoneName,
                    runs = 0,
                    totalElapsed = 0,
                    totalXP = 0,
                    totalGold = 0,
                    totalMobs = 0,
                    totalItems = 0,
                    bestGph = 0,
                    lastUpdated = 0,
                }
                byZone[zKey] = z
            end

            local elapsed = self:GetRunElapsed(run)
            local runGold = self:GetRunGoldTotal(run, priceMode)
            local _, runGph = self:GetRunRates(run, priceMode)

            z.runs = z.runs + 1
            z.totalElapsed = z.totalElapsed + elapsed
            z.totalXP = z.totalXP + (run.xpGained or 0)
            z.totalGold = z.totalGold + runGold
            z.totalMobs = z.totalMobs + (run.mobsKilled or 0)
            z.totalItems = z.totalItems + (run.lootCount or 0)
            if runGph > z.bestGph then
                z.bestGph = runGph
            end
            local ts = run.updatedAt or run.createdAt or 0
            if ts > z.lastUpdated then
                z.lastUpdated = ts
            end
        end
    end

    local results = {}
    for _, z in pairs(byZone) do
        local hours = (z.totalElapsed > 0) and (z.totalElapsed / 3600) or 0
        z.avgGph = (hours > 0) and math.floor((z.totalGold / hours) + 0.5) or 0
        z.avgXph = (hours > 0) and math.floor((z.totalXP / hours) + 0.5) or 0
        table.insert(results, z)
    end

    table.sort(results, function(a, b)
        if sortBy == "avgXph" then
            if a.avgXph ~= b.avgXph then return a.avgXph > b.avgXph end
        elseif sortBy == "totalGold" then
            if a.totalGold ~= b.totalGold then return a.totalGold > b.totalGold end
        elseif sortBy == "totalElapsed" then
            if a.totalElapsed ~= b.totalElapsed then return a.totalElapsed > b.totalElapsed end
        elseif sortBy == "runs" then
            if a.runs ~= b.runs then return a.runs > b.runs end
        elseif sortBy == "zone" then
            return (a.zone or ""):lower() < (b.zone or ""):lower()
        else
            if a.avgGph ~= b.avgGph then return a.avgGph > b.avgGph end
        end
        return (a.totalGold or 0) > (b.totalGold or 0)
    end)

    return results
end

-- Event handlers (only accumulate when a farm session is actively running)
function FarmSessions:OnXPUpdate()
    local curXP = (type(UnitXP) == "function" and UnitXP("player")) or 0
    local curMaxXP = (type(UnitXPMax) == "function" and UnitXPMax("player")) or 0
    local curLevel = (type(UnitLevel) == "function" and UnitLevel("player")) or 1

    local gained = 0
    if curLevel > self.lastLevel then
        gained = math.max(0, (self.lastMaxXP - self.lastXP) + curXP)
    elseif curXP > self.lastXP then
        gained = curXP - self.lastXP
    end

    self.lastXP = curXP
    self.lastMaxXP = curMaxXP
    self.lastLevel = curLevel

    if gained > 0 and self:IsRunning() then
        local run = self:GetActiveRun()
        if run then
            run.xpGained = (run.xpGained or 0) + gained
            run.levelEnd = curLevel
            run.updatedAt = GetNowEpoch()
            self:NotifyChange()
        end
    end
end

function FarmSessions:OnMoneyChanged()
    local curMoney = (type(GetMoney) == "function" and GetMoney()) or 0
    local delta = curMoney - (self.lastMoney or curMoney)
    self.lastMoney = curMoney

    local goldMod = ns.GetModule and ns:GetModule("gold")
    if goldMod and type(goldMod.FilterMailboxDelta) == "function" then
        delta = goldMod:FilterMailboxDelta(curMoney, delta)
    end

    -- Only count positive gold gained (ignore repairs/purchases)
    if delta > 0 and self:IsRunning() then
        local run = self:GetActiveRun()
        if run then
            run.liquidEarned = (run.liquidEarned or 0) + delta
            run.updatedAt = GetNowEpoch()
            self:NotifyChange()
        end
    end
end

local function GetItemMeta(itemLink)
    local itemID = tonumber(itemLink:match("item:(%d+)"))
    local name, quality, icon = nil, 1, nil
    if C_Item and type(C_Item.GetItemInfo) == "function" then
        local n, _, q, _, _, _, _, _, _, tex = C_Item.GetItemInfo(itemLink)
        name, quality, icon = n, q or 1, tex
    elseif type(GetItemInfo) == "function" then
        local n, _, q, _, _, _, _, _, _, tex = GetItemInfo(itemLink)
        name, quality, icon = n, q or 1, tex
    end
    if not icon and C_Item and type(C_Item.GetItemIconByID) == "function" and itemID then
        icon = C_Item.GetItemIconByID(itemID)
    elseif not icon and type(GetItemIcon) == "function" and itemID then
        icon = GetItemIcon(itemID)
    end
    if not name then
        name = itemLink:match("%[(.-)%]") or itemLink
    end
    return itemID, name, quality or 1, icon
end

function FarmSessions:OnLootMessage(msg)
    if not self:IsRunning() then
        return
    end

    local run = self:GetActiveRun()
    if not run then
        return
    end

    local itemLink, qty = ParseSelfLootMessage(msg)
    if not itemLink or not qty or qty <= 0 then
        return
    end

    local targetRunId = run.id
    run.lootCount = (run.lootCount or 0) + qty
    run.updatedAt = GetNowEpoch()

    -- Persist detailed per-item loot record inside the farm run
    run.lootItems = run.lootItems or {}
    local itemID, itemName, quality, icon = GetItemMeta(itemLink)
    local itemKey = itemID and tostring(itemID) or itemLink
    local lootEntry = run.lootItems[itemKey]
    if not lootEntry then
        lootEntry = {
            itemID = itemID,
            itemLink = itemLink,
            name = itemName,
            icon = icon,
            quality = quality,
            qty = 0,
            totalVendor = 0,
            totalAh = 0,
            priceSource = "vendor",
        }
        run.lootItems[itemKey] = lootEntry
    end
    lootEntry.qty = (lootEntry.qty or 0) + qty
    if icon and not lootEntry.icon then
        lootEntry.icon = icon
    end
    if quality and (not lootEntry.quality or lootEntry.quality == 1) then
        lootEntry.quality = quality
    end

    -- Evaluate both Vendor and AH (Auto) values so user can switch view anytime
    Price:EvaluateItem(itemLink, "vendor", function(vendorUnit)
        local target = self:FindRunById(targetRunId)
        if target and vendorUnit and vendorUnit > 0 then
            local addCopper = vendorUnit * qty
            target.lootVendorCopper = (target.lootVendorCopper or 0) + addCopper
            if type(target.lootItems) == "table" and target.lootItems[itemKey] then
                target.lootItems[itemKey].totalVendor = (target.lootItems[itemKey].totalVendor or 0) + addCopper
            end
            target.updatedAt = GetNowEpoch()
            self:NotifyChange()
        end
    end)

    Price:EvaluateItem(itemLink, "auto", function(ahUnit, ahSrc)
        local target = self:FindRunById(targetRunId)
        if target and ahUnit and ahUnit > 0 then
            local addCopper = ahUnit * qty
            target.lootAhCopper = (target.lootAhCopper or 0) + addCopper
            if type(target.lootItems) == "table" and target.lootItems[itemKey] then
                target.lootItems[itemKey].totalAh = (target.lootItems[itemKey].totalAh or 0) + addCopper
                if ahSrc then
                    target.lootItems[itemKey].priceSource = ahSrc
                end
            end
            target.updatedAt = GetNowEpoch()
            self:NotifyChange()
        end
    end)

    self:NotifyChange()
end

function FarmSessions:RecordMobKill(destGUID)
    if not self:IsRunning() then
        return
    end
    local run = self:GetActiveRun()
    if not run then
        return
    end

    destGUID = Readable(destGUID)
    if type(destGUID) ~= "string" or destGUID == "" then
        return
    end
    -- Only count NPC / Creature deaths (skip players & pets)
    if not destGUID:match("^Creature%-") and not destGUID:match("^Vehicle%-") then
        return
    end

    local now = GetTime()
    if self.countedDeadGUIDs[destGUID] and (now - self.countedDeadGUIDs[destGUID]) <= 60 then
        return
    end
    self.countedDeadGUIDs[destGUID] = now
    for g, ts in pairs(self.countedDeadGUIDs) do
        if (now - ts) > 120 then
            self.countedDeadGUIDs[g] = nil
        end
    end

    self.lastDirectKillTime = now
    run.mobsKilled = (run.mobsKilled or 0) + 1
    run.updatedAt = GetNowEpoch()
    self:NotifyChange()
end

function FarmSessions:OnUnitHealth(unit)
    unit = Readable(unit)
    if unit ~= "target" or not self:IsRunning() then
        return
    end
    if not Readable(UnitExists("target")) then
        return
    end
    if Readable(UnitIsPlayer("target")) then
        return
    end
    if not Readable(UnitCanAttack("player", "target")) or not Readable(UnitIsDead("target")) then
        return
    end
    if type(UnitIsTapDenied) == "function" and Readable(UnitIsTapDenied("target")) then
        return
    end
    local guid = Compat and Compat.SafeUnitGUID and Compat.SafeUnitGUID("target")
    if guid then
        self:RecordMobKill(guid)
    end
end

function FarmSessions:OnCombatXPGain(msg)
    if not self:IsRunning() then
        return
    end
    local run = self:GetActiveRun()
    if not run then
        return
    end
    msg = Readable(msg)
    if type(msg) ~= "string" or msg == "" then
        return
    end
    local now = GetTime()
    if (now - (self.lastDirectKillTime or 0)) > 1.0 then
        run.mobsKilled = (run.mobsKilled or 0) + 1
        run.updatedAt = GetNowEpoch()
        self:NotifyChange()
    end
end

function FarmSessions:OnHonorGain(msg)
    -- Farm Session honor tracking runs strictly inside Battlegrounds
    if not IsInBattleground() then
        return
    end
    local run = self:GetActiveRun()
    if not run or run.status ~= "running" then
        return
    end
    local amount = ParseFarmHonorMessage(msg)
    if amount > 0 then
        run.isBattleground = true
        run.honorGained = (run.honorGained or 0) + amount
        run.updatedAt = GetNowEpoch()
        self:NotifyChange()
    end
end

function FarmSessions:CheckDungeonAutoOpen()
    if type(IsInInstance) ~= "function" then
        return
    end
    local inInstance, instanceType = IsInInstance()
    inInstance = Readable(inInstance)
    instanceType = Readable(instanceType)

    local isPartyDungeon = (inInstance and instanceType == "party")
    local isBattleground = (inInstance and instanceType == "pvp")

    if not isPartyDungeon and not isBattleground then
        local isGhost = type(UnitIsDeadOrGhost) == "function" and Readable(UnitIsDeadOrGhost("player"))
        if not isGhost then
            self.lastPromptedInstanceKey = nil
        end
        return
    end

    if ns.DB and ns.DB.IsAutoOpenDungeonFarmEnabled and not ns.DB:IsAutoOpenDungeonFarmEnabled() then
        return
    end

    local instName, instID = nil, nil
    if type(GetInstanceInfo) == "function" then
        local name, _, _, _, _, _, _, id = GetInstanceInfo()
        instName = Readable(name)
        instID = Readable(id)
    end
    if type(instName) ~= "string" or instName == "" then
        instName = self:GetCurrentZoneInfo()
    end
    if type(instName) ~= "string" or instName == "" then
        instName = isBattleground and (ns.L["FARM_BG_DEFAULT_NAME"] or "Battleground") or (ns.L["FARM_DUNGEON_DEFAULT_NAME"] or "Dungeon")
    end

    local instKey = (isBattleground and "bg:" or "dg:") .. tostring(instID or instName)
    if self.lastPromptedInstanceKey == instKey then
        return
    end
    self.lastPromptedInstanceKey = instKey

    -- Respect active/paused farms: never interrupt a manual farm or a farm for this same instance.
    local state, activeRun = self:GetActiveState()
    if (state == "running" or state == "paused") and activeRun then
        if not activeRun.isDungeon and not activeRun.isBattleground then
            return
        end
        local sameByID = (activeRun.instanceID ~= nil and instID ~= nil and activeRun.instanceID == instID)
        local sameByName = (activeRun.zone == instName)
        if sameByID or sameByName then
            return
        end
    end

    if ns.FarmDetailWindow and ns.FarmDetailWindow.OpenPendingDungeon then
        ns.FarmDetailWindow:OpenPendingDungeon(instName, instID, isBattleground)
    end
end

function FarmSessions:OnLogout()
    -- Freeze active segment and auto-pause so offline time is never counted
    local fdb = self:GetDB()
    local run = self:GetActiveRun()
    if run and run.status == "running" then
        self:FlushActiveSegment()
        run.status = "paused"
        run.updatedAt = GetNowEpoch()
    end
    self.segmentStart = nil
end

function FarmSessions:OnEnteringWorld()
    self:CaptureBaselines()

    -- Enforce single active/paused run rule & auto-pause any run left as "running" after a crash
    local fdb = self:GetDB()
    for _, run in ipairs(fdb.runs) do
        if run.id ~= fdb.activeId and run.status ~= "finished" then
            run.status = "finished"
        elseif run.status == "running" and not self.segmentStart then
            run.status = "paused"
        end
    end

    self:NotifyChange()
    self:CheckDungeonAutoOpen()
end

-- Dedicated lightweight 1s ticker (independent of global session pause)
local tickerFrame = CreateFrame("Frame")
local tickAccum = 0

tickerFrame:SetScript("OnUpdate", function(_, elapsed)
    if not FarmSessions.initialized or not FarmSessions:IsRunning() then
        tickAccum = 0
        return
    end
    tickAccum = tickAccum + elapsed
    if tickAccum >= 1 then
        tickAccum = 0
        FarmSessions:FlushActiveSegment()
        if ns.FarmWindow and ns.FarmWindow.IsShown and ns.FarmWindow:IsShown() then
            ns.FarmWindow:RefreshLiveValues()
        end
        if ns.FarmDetailWindow and ns.FarmDetailWindow.IsShown and ns.FarmDetailWindow:IsShown() then
            ns.FarmDetailWindow:Refresh()
        end
        if ns.StackManager and ns.StackManager.RefreshFarmStatusBar then
            ns.StackManager:RefreshFarmStatusBar()
        end
    end
end)

function FarmSessions:ImportCompletedRun(payload)
    if type(payload) ~= "table" then
        return nil
    end
    local fdb = self:GetDB()
    local charName, realm, charKey, level = GetCharInfo()
    local nowEpoch = GetNowEpoch()
    local cleanName = Trim(payload.name)
    local cleanZone = Trim(payload.zone)
    if cleanZone == "" then
        cleanZone = (ns.L["FARM_UNKNOWN_ZONE"] or "Unknown")
    end
    if cleanName == "" then
        cleanName = cleanZone
    end

    local run = {
        id = fdb.nextId,
        name = cleanName,
        zone = cleanZone,
        subzone = Trim(payload.subzone or ""),
        character = charName,
        realm = realm,
        charKey = charKey,
        levelStart = tonumber(payload.levelStart) or level,
        levelEnd = tonumber(payload.levelEnd) or level,
        status = "finished",
        createdAt = tonumber(payload.createdAt) or nowEpoch,
        updatedAt = nowEpoch,
        segments = 1,
        elapsedSeconds = math.max(0, tonumber(payload.elapsedSeconds) or 0),
        xpGained = math.max(0, tonumber(payload.xpGained) or 0),
        liquidEarned = math.max(0, tonumber(payload.liquidEarned) or 0),
        lootVendorCopper = math.max(0, tonumber(payload.lootVendorCopper) or 0),
        lootAhCopper = math.max(0, tonumber(payload.lootAhCopper) or 0),
        lootCount = math.max(0, tonumber(payload.lootCount) or 0),
    }

    fdb.nextId = fdb.nextId + 1
    table.insert(fdb.runs, run)
    self:NotifyChange()
    return run
end

function FarmSessions:Init()
    if self.initialized then
        return
    end
    self:GetDB()
    self.initialized = true

    ns:RegisterEvent("PLAYER_XP_UPDATE", function()
        self:OnXPUpdate()
    end)
    ns:RegisterEvent("PLAYER_LEVEL_UP", function()
        self:OnXPUpdate()
    end)
    ns:RegisterEvent("PLAYER_MONEY", function()
        self:OnMoneyChanged()
    end)
    ns:RegisterEvent("CHAT_MSG_LOOT", function(_, msg)
        self:OnLootMessage(msg)
    end)
    ns:RegisterEvent("UNIT_DIED", function(_, guid)
        self:RecordMobKill(guid)
    end)
    ns:RegisterEvent("PARTY_KILL", function(_, _, targetGUID)
        self:RecordMobKill(targetGUID)
    end)
    ns:RegisterEvent("UNIT_HEALTH", function(_, unit)
        self:OnUnitHealth(unit)
    end)
    ns:RegisterEvent("CHAT_MSG_COMBAT_XP_GAIN", function(_, msg)
        self:OnCombatXPGain(msg)
    end)
    ns:RegisterEvent("CHAT_MSG_COMBAT_HONOR_GAIN", function(_, msg)
        self:OnHonorGain(msg)
    end)
    ns:RegisterEvent("ZONE_CHANGED_NEW_AREA", function()
        self:CheckDungeonAutoOpen()
    end)
    ns:RegisterEvent("PLAYER_LOGOUT", function()
        self:OnLogout()
    end)
end
