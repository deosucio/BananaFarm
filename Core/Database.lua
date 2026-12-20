local _, ns = ...

local DB = {}
ns.DB = DB

local SCHEMA_VERSION = 2

local function DeepCopy(value, seen)
    if type(value) ~= "table" then
        return value
    end
    seen = seen or {}
    if seen[value] then
        return seen[value]
    end
    local copy = {}
    seen[value] = copy
    for k, v in pairs(value) do
        copy[DeepCopy(k, seen)] = DeepCopy(v, seen)
    end
    return copy
end

local function MergeLegacyDailyProgress(dstDB, srcDB)
    if type(srcDB.dailyProgress) ~= "table" then
        return
    end
    dstDB.dailyProgress = dstDB.dailyProgress or {}
    local dstDP = dstDB.dailyProgress
    local srcDP = srcDB.dailyProgress

    if dstDP.metric == nil and srcDP.metric ~= nil then
        dstDP.metric = srcDP.metric
    end
    if dstDP.selectedChar == nil and srcDP.selectedChar ~= nil then
        dstDP.selectedChar = srcDP.selectedChar
    end
    if dstDP.range == nil and srcDP.range ~= nil then
        dstDP.range = srcDP.range
    end

    if type(srcDP.characters) ~= "table" then
        return
    end
    dstDP.characters = dstDP.characters or {}

    for charKey, srcChar in pairs(srcDP.characters) do
        if type(srcChar) == "table" then
            if type(dstDP.characters[charKey]) ~= "table" then
                dstDP.characters[charKey] = DeepCopy(srcChar)
            else
                local dstChar = dstDP.characters[charKey]
                for k, v in pairs(srcChar) do
                    if k ~= "days" and k ~= "pvpLog" and dstChar[k] == nil then
                        dstChar[k] = DeepCopy(v)
                    end
                end

                -- Merge daily records (fill missing dates; if same date exists, keep the richer/newer snapshot)
                if type(srcChar.days) == "table" then
                    dstChar.days = dstChar.days or {}
                    for dateKey, srcDay in pairs(srcChar.days) do
                        if type(srcDay) == "table" then
                            local dstDay = dstChar.days[dateKey]
                            if type(dstDay) ~= "table" then
                                dstChar.days[dateKey] = DeepCopy(srcDay)
                            else
                                local srcScore = (srcDay.xpGained or 0) + (srcDay.totalGoldEarned or 0) + (srcDay.kills or 0)
                                local dstScore = (dstDay.xpGained or 0) + (dstDay.totalGoldEarned or 0) + (dstDay.kills or 0)
                                if srcScore > dstScore and (srcDay.updatedAt or 0) >= (dstDay.updatedAt or 0) then
                                    dstChar.days[dateKey] = DeepCopy(srcDay)
                                end
                            end
                        end
                    end
                end

                -- Merge PvP log entries without duplicates
                if type(srcChar.pvpLog) == "table" and #srcChar.pvpLog > 0 then
                    dstChar.pvpLog = dstChar.pvpLog or {}
                    local seen = {}
                    for _, entry in ipairs(dstChar.pvpLog) do
                        if type(entry) == "table" then
                            local sig = tostring(entry.timestamp or 0) .. "|" .. tostring(entry.enemyName or "") .. "|" .. tostring(entry.type or "")
                            seen[sig] = true
                        end
                    end
                    local added = false
                    for _, entry in ipairs(srcChar.pvpLog) do
                        if type(entry) == "table" then
                            local sig = tostring(entry.timestamp or 0) .. "|" .. tostring(entry.enemyName or "") .. "|" .. tostring(entry.type or "")
                            if not seen[sig] then
                                seen[sig] = true
                                table.insert(dstChar.pvpLog, DeepCopy(entry))
                                added = true
                            end
                        end
                    end
                    if added then
                        table.sort(dstChar.pvpLog, function(a, b)
                            return (a.timestamp or 0) < (b.timestamp or 0)
                        end)
                    end
                end
            end
        end
    end
end

local function MergeLegacyLevelSummaries(dstDB, srcDB)
    if type(srcDB.levelSummaries) ~= "table" then
        return
    end
    dstDB.levelSummaries = dstDB.levelSummaries or {}

    for charKey, srcSum in pairs(srcDB.levelSummaries) do
        if type(srcSum) == "table" then
            if type(dstDB.levelSummaries[charKey]) ~= "table" then
                dstDB.levelSummaries[charKey] = DeepCopy(srcSum)
            elseif type(srcSum.history) == "table" then
                local dstSum = dstDB.levelSummaries[charKey]
                dstSum.history = dstSum.history or {}
                local seen = {}
                for _, item in ipairs(dstSum.history) do
                    if type(item) == "table" then
                        local sig = tostring(item.completedLevel or 0) .. "|" .. tostring(item.completedAt or 0)
                        seen[sig] = true
                    end
                end
                local added = false
                for _, item in ipairs(srcSum.history) do
                    if type(item) == "table" then
                        local sig = tostring(item.completedLevel or 0) .. "|" .. tostring(item.completedAt or 0)
                        if not seen[sig] then
                            seen[sig] = true
                            table.insert(dstSum.history, DeepCopy(item))
                            added = true
                        end
                    end
                end
                if added then
                    table.sort(dstSum.history, function(a, b)
                        return (a.completedAt or 0) < (b.completedAt or 0)
                    end)
                end
            end
        end
    end
end

local function MergeLegacyFarmSessions(dstDB, srcDB)
    if type(srcDB.farmSessions) ~= "table" then
        return
    end
    dstDB.farmSessions = dstDB.farmSessions or {}
    local dstFS = dstDB.farmSessions
    local srcFS = srcDB.farmSessions

    if type(srcFS.runs) == "table" and #srcFS.runs > 0 then
        dstFS.runs = dstFS.runs or {}
        local seenSig = {}
        local usedIds = {}
        local maxId = 0
        for _, run in ipairs(dstFS.runs) do
            if type(run) == "table" then
                local sig = tostring(run.createdAt or 0) .. "|" .. tostring(run.name or "") .. "|" .. tostring(run.charKey or "")
                seenSig[sig] = true
                if type(run.id) == "number" then
                    usedIds[run.id] = true
                    if run.id > maxId then
                        maxId = run.id
                    end
                end
            end
        end

        for _, run in ipairs(srcFS.runs) do
            if type(run) == "table" then
                local sig = tostring(run.createdAt or 0) .. "|" .. tostring(run.name or "") .. "|" .. tostring(run.charKey or "")
                if not seenSig[sig] then
                    seenSig[sig] = true
                    local copy = DeepCopy(run)
                    if type(copy.id) ~= "number" or usedIds[copy.id] then
                        maxId = maxId + 1
                        copy.id = maxId
                    elseif copy.id > maxId then
                        maxId = copy.id
                    end
                    usedIds[copy.id] = true
                    table.insert(dstFS.runs, copy)
                end
            end
        end

        local nextId = math.max(tonumber(dstFS.nextId) or 1, tonumber(srcFS.nextId) or 1, maxId + 1)
        dstFS.nextId = nextId
    end
end

local function MigrateLegacySavedVariables()
    -- Automatic migration / lossless merge from XPTrackerForever SavedVariables
    if type(XPTrackerForeverDB) == "table" then
        if type(BananaFarmDB) ~= "table" then
            BananaFarmDB = DeepCopy(XPTrackerForeverDB)
            BananaFarmDB.legacyMergedXPTrackerForever = true
        elseif not BananaFarmDB.legacyMergedXPTrackerForever then
            MergeLegacyDailyProgress(BananaFarmDB, XPTrackerForeverDB)
            MergeLegacyLevelSummaries(BananaFarmDB, XPTrackerForeverDB)
            MergeLegacyFarmSessions(BananaFarmDB, XPTrackerForeverDB)
            BananaFarmDB.legacyMergedXPTrackerForever = true
        end
    end

    if type(XPTrackerForeverCharDB) == "table" then
        if type(BananaFarmCharDB) ~= "table" then
            BananaFarmCharDB = DeepCopy(XPTrackerForeverCharDB)
            BananaFarmCharDB.legacyMergedXPTrackerForever = true
        elseif not BananaFarmCharDB.legacyMergedXPTrackerForever then
            for k, v in pairs(XPTrackerForeverCharDB) do
                if BananaFarmCharDB[k] == nil then
                    BananaFarmCharDB[k] = DeepCopy(v)
                elseif type(v) == "table" and type(BananaFarmCharDB[k]) == "table" then
                    for subK, subV in pairs(v) do
                        if BananaFarmCharDB[k][subK] == nil then
                            BananaFarmCharDB[k][subK] = DeepCopy(subV)
                        end
                    end
                end
            end
            BananaFarmCharDB.legacyMergedXPTrackerForever = true
        end
    end
end

function DB:Init()
    MigrateLegacySavedVariables()

    BananaFarmDB = BananaFarmDB or {}
    BananaFarmDB.version = BananaFarmDB.version or SCHEMA_VERSION
    BananaFarmDB.locale = BananaFarmDB.locale or "enUS"
    if BananaFarmDB.coinIconStyle ~= "custom" and BananaFarmDB.coinIconStyle ~= "wow" then
        BananaFarmDB.coinIconStyle = "custom"
    end
    if BananaFarmDB.autoPauseAFK == nil then
        BananaFarmDB.autoPauseAFK = true
    end

    BananaFarmDB.window = BananaFarmDB.window or {}
    local win = BananaFarmDB.window
    if win.point == nil then
        win.point = "CENTER"
        win.relativePoint = "CENTER"
        win.xOfs = 0
        win.yOfs = 140
    end
    if win.shown == nil then
        win.shown = true
    end
    if win.locked == nil then
        win.locked = false
    end
    if type(win.width) ~= "number" then
        win.width = (ns.Theme and ns.Theme.DEFAULT_WIDTH) or 225
    end

    BananaFarmDB.modules = BananaFarmDB.modules or {}
    BananaFarmDB.activities = BananaFarmDB.activities or {}
    BananaFarmCharDB = BananaFarmCharDB or {}
end

function DB:InitModule(mod)
    if not mod or not mod.id then
        return
    end
    self:Init()

    BananaFarmDB.modules[mod.id] = BananaFarmDB.modules[mod.id] or {}
    local modDB = BananaFarmDB.modules[mod.id]

    if modDB.enabled == nil then
        modDB.enabled = (mod.defaultEnabled ~= false)
    end
    if modDB.minimized == nil then
        modDB.minimized = false
    end
    modDB.visible = modDB.visible or {}

    if type(mod.metrics) == "table" then
        for _, metric in ipairs(mod.metrics) do
            if modDB.visible[metric.key] == nil then
                modDB.visible[metric.key] = metric.default and true or false
            end
        end
        if modDB.minimizedMetric == nil then
            modDB.minimizedMetric = mod.defaultMinimizedMetric or (mod.metrics[1] and mod.metrics[1].key) or nil
        end
    end

    BananaFarmCharDB[mod.id] = BananaFarmCharDB[mod.id] or {}
end

function DB:GetWindowConfig()
    self:Init()
    return BananaFarmDB.window
end

function DB:SaveWindowPosition(point, relativePoint, xOfs, yOfs)
    local win = self:GetWindowConfig()
    win.point = point
    win.relativePoint = relativePoint
    win.xOfs = xOfs
    win.yOfs = yOfs
end

function DB:ResetWindowPosition()
    local win = self:GetWindowConfig()
    win.point = "CENTER"
    win.relativePoint = "CENTER"
    win.xOfs = 0
    win.yOfs = 140
    win.shown = true
end

function DB:IsWindowShown()
    return self:GetWindowConfig().shown ~= false
end

function DB:SetWindowShown(shown)
    self:GetWindowConfig().shown = shown and true or false
end

function DB:IsWindowLocked()
    return self:GetWindowConfig().locked == true
end

function DB:SetWindowLocked(locked)
    self:GetWindowConfig().locked = locked and true or false
    if ns.StackManager and ns.StackManager.RefreshLockState then
        ns.StackManager:RefreshLockState()
    end
end

function DB:GetWindowWidth()
    local win = self:GetWindowConfig()
    local defaultW = (ns.Theme and ns.Theme.DEFAULT_WIDTH) or 225
    local minW = (ns.Theme and ns.Theme.MIN_WIDTH) or 175
    local maxW = (ns.Theme and ns.Theme.MAX_WIDTH) or 450
    local w = tonumber(win.width) or defaultW
    if w < minW then
        return minW
    elseif w > maxW then
        return maxW
    end
    return w
end

function DB:SetWindowWidth(width)
    local minW = (ns.Theme and ns.Theme.MIN_WIDTH) or 175
    local maxW = (ns.Theme and ns.Theme.MAX_WIDTH) or 450
    local clamped = math.max(minW, math.min(maxW, math.floor((width or 225) + 0.5)))
    self:GetWindowConfig().width = clamped
    return clamped
end

function DB:GetLocale()
    self:Init()
    return BananaFarmDB.locale or "enUS"
end

function DB:SetLocale(localeCode)
    self:Init()
    BananaFarmDB.locale = localeCode or "enUS"
    ns:ApplyLocale(BananaFarmDB.locale)
end

function DB:GetCoinIconStyle()
    self:Init()
    if BananaFarmDB.coinIconStyle == "wow" then
        return "wow"
    end
    return "custom"
end

function DB:SetCoinIconStyle(style)
    self:Init()
    BananaFarmDB.coinIconStyle = (style == "wow") and "wow" or "custom"
    if ns.StackManager then
        ns.StackManager:RefreshValues()
    end
    if ns.OptionsWindow and ns.OptionsWindow.Refresh then
        ns.OptionsWindow:Refresh()
    end
    if ns.FarmWindow and ns.FarmWindow.Refresh then
        ns.FarmWindow:Refresh()
    end
    if ns.ProgressWindow and ns.ProgressWindow.Refresh then
        ns.ProgressWindow:Refresh()
    end
    if ns.LootLogWindow and ns.LootLogWindow.Refresh then
        ns.LootLogWindow:Refresh()
    end
end

function DB:GetModuleDB(moduleId)
    self:Init()
    BananaFarmDB.modules[moduleId] = BananaFarmDB.modules[moduleId] or {
        enabled = true,
        minimized = false,
        visible = {},
    }
    return BananaFarmDB.modules[moduleId]
end

function DB:GetCharModuleDB(moduleId)
    self:Init()
    BananaFarmCharDB[moduleId] = BananaFarmCharDB[moduleId] or {}
    return BananaFarmCharDB[moduleId]
end

function DB:IsModuleEnabled(moduleId)
    return self:GetModuleDB(moduleId).enabled ~= false
end

function DB:SetModuleEnabled(moduleId, enabled)
    local modDB = self:GetModuleDB(moduleId)
    modDB.enabled = enabled and true or false
    if ns.StackManager then
        ns.StackManager:RelayoutAll()
        ns.StackManager:RefreshValues()
    end
end

function DB:ToggleModule(moduleId)
    self:SetModuleEnabled(moduleId, not self:IsModuleEnabled(moduleId))
end

function DB:IsModuleMinimized(moduleId)
    return self:GetModuleDB(moduleId).minimized == true
end

function DB:SetModuleMinimized(moduleId, minimized)
    local modDB = self:GetModuleDB(moduleId)
    modDB.minimized = minimized and true or false
    if ns.StackManager then
        ns.StackManager:RelayoutModule(moduleId)
        ns.StackManager:RefreshModuleValues(moduleId)
    end
end

function DB:ToggleModuleMinimized(moduleId)
    self:SetModuleMinimized(moduleId, not self:IsModuleMinimized(moduleId))
end

function DB:GetMinimizedMetric(moduleId)
    local modDB = self:GetModuleDB(moduleId)
    if modDB.minimizedMetric then
        return modDB.minimizedMetric
    end
    local mod = ns:GetModule(moduleId)
    if mod then
        return mod.defaultMinimizedMetric or (mod.metrics and mod.metrics[1] and mod.metrics[1].key) or nil
    end
    return nil
end

function DB:SetMinimizedMetric(moduleId, metricKey)
    local modDB = self:GetModuleDB(moduleId)
    modDB.minimizedMetric = metricKey
    if ns.StackManager then
        ns.StackManager:RefreshModuleValues(moduleId)
    end
end

function DB:IsMetricEnabled(moduleId, metricKey)
    local modDB = self:GetModuleDB(moduleId)
    if modDB.visible and modDB.visible[metricKey] ~= nil then
        return modDB.visible[metricKey]
    end
    local mod = ns:GetModule(moduleId)
    if mod and mod.metrics then
        for _, metric in ipairs(mod.metrics) do
            if metric.key == metricKey then
                return metric.default and true or false
            end
        end
    end
    return false
end

function DB:SetMetricEnabled(moduleId, metricKey, enabled)
    local modDB = self:GetModuleDB(moduleId)
    modDB.visible[metricKey] = enabled and true or false
    if ns.StackManager then
        ns.StackManager:RelayoutModule(moduleId)
        ns.StackManager:RefreshModuleValues(moduleId)
    end
end

function DB:ToggleMetric(moduleId, metricKey)
    self:SetMetricEnabled(moduleId, metricKey, not self:IsMetricEnabled(moduleId, metricKey))
end

function DB:ResetModuleMetrics(moduleId)
    local mod = ns:GetModule(moduleId)
    if not mod or not mod.metrics then
        return
    end
    local modDB = self:GetModuleDB(moduleId)
    for _, metric in ipairs(mod.metrics) do
        modDB.visible[metric.key] = metric.default and true or false
    end
    if ns.StackManager then
        ns.StackManager:RelayoutModule(moduleId)
        ns.StackManager:RefreshModuleValues(moduleId)
    end
end

function DB:SetAllModuleMetrics(moduleId, enabled)
    local mod = ns:GetModule(moduleId)
    if not mod or not mod.metrics then
        return
    end
    local modDB = self:GetModuleDB(moduleId)
    local state = enabled and true or false
    for _, metric in ipairs(mod.metrics) do
        modDB.visible[metric.key] = state
    end
    if ns.StackManager then
        ns.StackManager:RelayoutModule(moduleId)
        ns.StackManager:RefreshModuleValues(moduleId)
    end
end

-- =============================================================================
-- Farm Detail HUD & Dungeon Auto-Open Configuration
-- =============================================================================

function DB:GetFarmDetailConfig()
    self:Init()
    BananaFarmDB.farmSessions = BananaFarmDB.farmSessions or {}
    if type(BananaFarmDB.farmSessions.detailWindow) ~= "table" then
        BananaFarmDB.farmSessions.detailWindow = {}
    end
    local cfg = BananaFarmDB.farmSessions.detailWindow
    if cfg.autoOpenDungeon == nil then
        cfg.autoOpenDungeon = true
    end
    if cfg.point == nil then
        cfg.point = "CENTER"
        cfg.relativePoint = "CENTER"
        cfg.xOfs = 280
        cfg.yOfs = 80
    end
    if cfg.locked == nil then
        cfg.locked = false
    end
    if cfg.minimized == nil then
        cfg.minimized = false
    end
    if not cfg.userResized and cfg.width == 320 then
        cfg.width = 250
    end
    if type(cfg.width) ~= "number" or cfg.width < 220 or cfg.width > 440 then
        cfg.width = 250
    end
    if cfg.height ~= nil and (type(cfg.height) ~= "number" or cfg.height < 210 or cfg.height > 560) then
        cfg.height = nil
    end
    return cfg
end

function DB:SaveFarmDetailWindowSize(width, height)
    local cfg = self:GetFarmDetailConfig()
    if type(width) == "number" then
        cfg.width = math.max(220, math.min(440, math.floor(width + 0.5)))
    end
    if type(height) == "number" then
        cfg.height = math.max(210, math.min(560, math.floor(height + 0.5)))
    end
    cfg.userResized = true
end

function DB:ResetFarmDetailWindowSize()
    local cfg = self:GetFarmDetailConfig()
    cfg.width = 250
    cfg.height = nil
    cfg.userResized = false
end

local DEFAULT_FARM_DETAIL_METRICS = { "xp", "xph", "goldTotal", "gph", "mobs", "items" }
local MAX_FARM_DETAIL_METRICS = 6

function DB:GetFarmDetailMetrics()
    local cfg = self:GetFarmDetailConfig()
    if type(cfg.selectedMetrics) ~= "table" then
        cfg.selectedMetrics = {}
        for _, k in ipairs(DEFAULT_FARM_DETAIL_METRICS) do
            table.insert(cfg.selectedMetrics, k)
        end
    end
    return cfg.selectedMetrics
end

function DB:IsFarmDetailMetricSelected(key)
    local list = self:GetFarmDetailMetrics()
    for _, k in ipairs(list) do
        if k == key then
            return true
        end
    end
    return false
end

function DB:ToggleFarmDetailMetric(key)
    local cfg = self:GetFarmDetailConfig()
    local list = self:GetFarmDetailMetrics()
    for i, k in ipairs(list) do
        if k == key then
            table.remove(list, i)
            cfg.metricsCustomized = true
            return true, true
        end
    end
    if #list >= MAX_FARM_DETAIL_METRICS then
        return false, false
    end
    table.insert(list, key)
    cfg.metricsCustomized = true
    return true, true
end

function DB:ResetFarmDetailMetrics()
    local cfg = self:GetFarmDetailConfig()
    cfg.selectedMetrics = {}
    for _, k in ipairs(DEFAULT_FARM_DETAIL_METRICS) do
        table.insert(cfg.selectedMetrics, k)
    end
    cfg.metricsCustomized = false
end

function DB:IsAutoOpenDungeonFarmEnabled()
    return self:GetFarmDetailConfig().autoOpenDungeon == true
end

function DB:SetAutoOpenDungeonFarmEnabled(enabled)
    self:GetFarmDetailConfig().autoOpenDungeon = enabled and true or false
end

function DB:IsAutoPauseAFKEnabled()
    self:Init()
    return BananaFarmDB.autoPauseAFK ~= false
end

function DB:SetAutoPauseAFKEnabled(enabled)
    self:Init()
    BananaFarmDB.autoPauseAFK = enabled and true or false
    if ns.Session and ns.Session.OnAutoPauseAFKSettingChanged then
        ns.Session:OnAutoPauseAFKSettingChanged()
    end
end

function DB:SaveFarmDetailWindowPosition(point, relativePoint, xOfs, yOfs)
    local cfg = self:GetFarmDetailConfig()
    cfg.point = point or "CENTER"
    cfg.relativePoint = relativePoint or point or "CENTER"
    cfg.xOfs = xOfs or 0
    cfg.yOfs = yOfs or 0
end

-- =============================================================================
-- Progress Window Table Column Visibility
-- =============================================================================

function DB:GetProgressTableHiddenColumns(tableKey)
    self:Init()
    BananaFarmDB.progressTables = BananaFarmDB.progressTables or {}
    if type(BananaFarmDB.progressTables[tableKey]) ~= "table" then
        BananaFarmDB.progressTables[tableKey] = {}
    end
    return BananaFarmDB.progressTables[tableKey]
end

function DB:IsProgressColumnVisible(tableKey, colKey)
    local hidden = self:GetProgressTableHiddenColumns(tableKey)
    return hidden[colKey] ~= true
end

function DB:SetProgressColumnVisible(tableKey, colKey, visible)
    local hidden = self:GetProgressTableHiddenColumns(tableKey)
    if visible then
        hidden[colKey] = nil
    else
        hidden[colKey] = true
    end
end

function DB:ResetProgressTableColumns(tableKey)
    self:Init()
    BananaFarmDB.progressTables = BananaFarmDB.progressTables or {}
    BananaFarmDB.progressTables[tableKey] = {}
end

-- =============================================================================
-- Experience & Reputation Bars Configuration ("custom" default, or "blizzard")
-- =============================================================================

function DB:GetXPBarConfig()
    self:Init()
    if type(BananaFarmDB.xpBar) ~= "table" then
        BananaFarmDB.xpBar = {}
    end
    local cfg = BananaFarmDB.xpBar
    -- One-time migration from v1 (which persisted default width=560 & mode="overlay")
    if (cfg.schemaVersion or 1) < 2 then
        cfg.schemaVersion = 2
        cfg.mode = (cfg.mode == "blizzard") and "blizzard" or "custom"
        cfg.width = nil
        cfg.customPos = false
    end
    if cfg.mode ~= "custom" and cfg.mode ~= "blizzard" then
        cfg.mode = "custom"
    end
    if cfg.showIncomplete == nil then
        cfg.showIncomplete = false
    end
    if cfg.locked == nil then
        cfg.locked = false
    end
    if cfg.customPos == nil then
        cfg.customPos = false
    end
    if cfg.width ~= nil and (type(cfg.width) ~= "number" or cfg.width < 220 or cfg.width > 2000) then
        cfg.width = nil
    end
    if type(cfg.height) ~= "number" or cfg.height < 12 or cfg.height > 32 then
        cfg.height = 16
    end
    if cfg.point == nil then
        cfg.point = "BOTTOM"
        cfg.relativePoint = "BOTTOM"
        cfg.xOfs = 0
        cfg.yOfs = 58
    end
    return cfg
end

function DB:GetXPBarMode()
    return self:GetXPBarConfig().mode
end

function DB:SetXPBarMode(mode)
    if mode ~= "custom" and mode ~= "blizzard" then
        return
    end
    self:GetXPBarConfig().mode = mode
    if ns.XPBar and ns.XPBar.ApplyMode then
        ns.XPBar:ApplyMode()
    end
end

function DB:SaveXPBarPosition(point, relativePoint, xOfs, yOfs, isCustom)
    local cfg = self:GetXPBarConfig()
    cfg.point = point or "BOTTOM"
    cfg.relativePoint = relativePoint or point or "BOTTOM"
    cfg.xOfs = xOfs or 0
    cfg.yOfs = yOfs or 58
    if isCustom ~= nil then
        cfg.customPos = isCustom
    end
end

-- =============================================================================
-- Sleeping Bag Rest Timer Configuration
-- =============================================================================

function DB:GetSleepingBagConfig()
    self:Init()
    if type(BananaFarmDB.sleepingBag) ~= "table" then
        BananaFarmDB.sleepingBag = {}
    end
    local cfg = BananaFarmDB.sleepingBag
    if cfg.enabled == nil then
        cfg.enabled = true
    end
    if cfg.sound == nil then
        cfg.sound = true
    end
    if type(cfg.warnMinutes) ~= "number" then
        cfg.warnMinutes = 10
    end
    if cfg.point == nil then
        cfg.point = "BOTTOM"
        cfg.relativePoint = "BOTTOM"
        cfg.xOfs = 0
        cfg.yOfs = 145
    end
    return cfg
end

function DB:SaveSleepingBagPosition(point, relativePoint, xOfs, yOfs)
    local cfg = self:GetSleepingBagConfig()
    cfg.point = point or "BOTTOM"
    cfg.relativePoint = relativePoint or point or "BOTTOM"
    cfg.xOfs = xOfs or 0
    cfg.yOfs = yOfs or 145
end

function DB:ResetSleepingBagPosition()
    local cfg = self:GetSleepingBagConfig()
    cfg.point = "BOTTOM"
    cfg.relativePoint = "BOTTOM"
    cfg.xOfs = 0
    cfg.yOfs = 145
end

-- =============================================================================
-- Valuable Loot Alert (Toast) Configuration
-- =============================================================================

function DB:GetLootAlertConfig()
    self:Init()
    if type(BananaFarmDB.lootAlert) ~= "table" then
        BananaFarmDB.lootAlert = {}
    end
    local cfg = BananaFarmDB.lootAlert
    if cfg.enabled == nil then
        cfg.enabled = true
    end
    if cfg.sound == nil then
        cfg.sound = true
    end
    if type(cfg.minGold) ~= "number" or cfg.minGold < 0 then
        cfg.minGold = 10
    end
    if type(cfg.minQuality) ~= "number" or cfg.minQuality < 0 or cfg.minQuality > 5 then
        cfg.minQuality = 3
    end
    if cfg.point == nil then
        cfg.point = "TOP"
        cfg.relativePoint = "TOP"
        cfg.xOfs = 0
        cfg.yOfs = -110
    end
    return cfg
end

function DB:SaveLootAlertPosition(point, relativePoint, xOfs, yOfs)
    local cfg = self:GetLootAlertConfig()
    cfg.point = point or "TOP"
    cfg.relativePoint = relativePoint or point or "TOP"
    cfg.xOfs = xOfs or 0
    cfg.yOfs = yOfs or -110
end

function DB:ResetLootAlertPosition()
    local cfg = self:GetLootAlertConfig()
    cfg.point = "TOP"
    cfg.relativePoint = "TOP"
    cfg.xOfs = 0
    cfg.yOfs = -110
end
