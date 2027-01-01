local addonName, ns = ...

ns.addonName = addonName
ns.VERSION = "2.0.0"

local function IsAddonInstalledAndEnabled(name)
    local playerName = type(UnitName) == "function" and UnitName("player") or nil
    if C_AddOns and type(C_AddOns.GetAddOnEnableState) == "function" then
        if type(C_AddOns.DoesAddOnExist) == "function" then
            local okExist, exists = pcall(C_AddOns.DoesAddOnExist, name)
            if not okExist or not exists then
                return false
            end
        end
        local ok, state = pcall(C_AddOns.GetAddOnEnableState, name, playerName)
        return ok and type(state) == "number" and state > 0
    end
    if type(GetAddOnEnableState) == "function" then
        if type(GetAddOnInfo) == "function" then
            local okInfo, infoName = pcall(GetAddOnInfo, name)
            if not okInfo or not infoName then
                return false
            end
        end
        local ok, state = pcall(GetAddOnEnableState, playerName, name)
        return ok and type(state) == "number" and state > 0
    end
    return false
end

-- If both XPTrackerForever and BananaFarm are installed and enabled, yield to BananaFarm.
ns.isDuplicateDisabled = (addonName == "XPTrackerForever")
    and (IsAddonInstalledAndEnabled("BananaFarm") or IsAddonInstalledAndEnabled("BananaFarmDev"))

ns.modules = {}
ns.moduleOrder = {}

local eventListeners = {}
local eventFrame = CreateFrame("Frame")
local isInitialized = false

function ns:Print(msg)
    if DEFAULT_CHAT_FRAME and msg then
        DEFAULT_CHAT_FRAME:AddMessage((ns.L["CHAT_PREFIX"] or "[Banana Farm] ") .. tostring(msg))
    end
end

function ns:RegisterEvent(event, handler)
    if ns.isDuplicateDisabled then
        return
    end
    if not event or type(handler) ~= "function" then
        return
    end
    if not eventListeners[event] then
        local ok = pcall(eventFrame.RegisterEvent, eventFrame, event)
        if not ok then
            return
        end
        eventListeners[event] = {}
    end
    table.insert(eventListeners[event], handler)
end

function ns:RegisterModule(id, definition)
    if not id or type(definition) ~= "table" then
        return nil
    end

    definition.id = id
    definition.order = definition.order or ((#ns.moduleOrder + 1) * 10)
    definition.metrics = definition.metrics or {}
    if definition.defaultEnabled == nil then
        definition.defaultEnabled = true
    end

    ns.modules[id] = definition
    table.insert(ns.moduleOrder, definition)
    table.sort(ns.moduleOrder, function(a, b)
        if a.order == b.order then
            return a.id < b.id
        end
        return a.order < b.order
    end)

    if type(definition.events) == "table" then
        for _, eventName in ipairs(definition.events) do
            ns:RegisterEvent(eventName, function(evt, ...)
                if type(definition[evt]) == "function" then
                    definition[evt](definition, ...)
                elseif type(definition.OnEvent) == "function" then
                    definition:OnEvent(evt, ...)
                end
            end)
        end
    end

    if isInitialized then
        ns.DB:InitModule(definition)
        if type(definition.OnInit) == "function" then
            definition:OnInit()
        end
        if ns.StackManager then
            ns.StackManager:EnsureModuleCard(definition)
            ns.StackManager:RelayoutAll()
        end
    end

    return definition
end

function ns:GetModule(id)
    return ns.modules[id]
end

function ns:IterateModules()
    return ipairs(ns.moduleOrder)
end

function ns:OnLocaleChanged()
    if ns.StackManager and isInitialized then
        ns.StackManager:RefreshLabels()
        ns.StackManager:RelayoutAll()
        ns.StackManager:RefreshValues()
    end
    if ns.OptionsWindow and isInitialized then
        ns.OptionsWindow:RefreshLabels()
    end
    if ns.FarmWindow and isInitialized then
        ns.FarmWindow:RefreshLabels()
    end
    if ns.ProgressWindow and isInitialized then
        ns.ProgressWindow:RefreshLabels()
    end
    if ns.FarmDetailWindow and isInitialized then
        ns.FarmDetailWindow:RefreshLabels()
    end
    if ns.XPBar and isInitialized then
        ns.XPBar:RefreshLabels()
    end
    if ns.SleepingBagTimer and isInitialized then
        ns.SleepingBagTimer:RefreshLabels()
    end
end

eventFrame:SetScript("OnEvent", function(_, event, ...)
    local handlers = eventListeners[event]
    if not handlers then
        return
    end
    for _, fn in ipairs(handlers) do
        fn(event, ...)
    end
end)

-- Central ticker: 1s display tick + 10s rate recalculation tick
local tickAccumulator = 0
local rateAccumulator = 0

eventFrame:SetScript("OnUpdate", function(_, elapsed)
    if not isInitialized or not ns.Session or not ns.Session:IsStarted() or ns.Session:IsPaused() then
        return
    end

    tickAccumulator = tickAccumulator + elapsed
    rateAccumulator = rateAccumulator + elapsed

    local didRateTick = false
    if rateAccumulator >= 10 then
        local dt = rateAccumulator
        rateAccumulator = 0
        didRateTick = true
        for _, mod in ns:IterateModules() do
            if ns.DB:IsModuleEnabled(mod.id) and type(mod.OnRateTick) == "function" then
                mod:OnRateTick(dt)
            end
        end
    end

    if tickAccumulator >= 1 or didRateTick then
        local dt = tickAccumulator
        tickAccumulator = 0
        for _, mod in ns:IterateModules() do
            if ns.DB:IsModuleEnabled(mod.id) and type(mod.OnTick) == "function" then
                mod:OnTick(dt)
            end
        end
        if ns.StackManager then
            ns.StackManager:RefreshValues()
        end
    end
end)

ns:RegisterEvent("ADDON_LOADED", function(_, loadedName)
    if loadedName ~= addonName or isInitialized or ns.isDuplicateDisabled then
        return
    end
    if _G.BANANAFARM_ACTIVE_ADDON and _G.BANANAFARM_ACTIVE_ADDON ~= addonName then
        ns.isDuplicateDisabled = true
        return
    end
    _G.BANANAFARM_ACTIVE_ADDON = addonName

    ns.DB:Init()
    ns:ApplyLocale(ns.DB:GetLocale())

    for _, mod in ns:IterateModules() do
        ns.DB:InitModule(mod)
        if type(mod.OnInit) == "function" then
            mod:OnInit()
        end
    end

    isInitialized = true

    if ns.StackManager then
        ns.StackManager:Init()
    end
    if ns.OptionsWindow then
        ns.OptionsWindow:Init()
    end
    if ns.FarmSessions then
        ns.FarmSessions:Init()
    end
    if ns.DailyProgress then
        ns.DailyProgress:Init()
    end
    if ns.Ledger then
        ns.Ledger:Init()
    end
    if ns.LootLedger then
        ns.LootLedger:Init()
    end
    if ns.QuestXP then
        ns.QuestXP:Init()
    end
    if ns.XPBar then
        ns.XPBar:Init()
    end
    if ns.SleepingBagTimer then
        ns.SleepingBagTimer:Init()
    end
    if ns.MinimapButton then
        ns.MinimapButton:Init()
    end
end)

ns:RegisterEvent("PLAYER_ENTERING_WORLD", function(_, isInitialLogin, isReloadingUi)
    if not isInitialized then
        return
    end

    if isInitialLogin or isReloadingUi or not ns.Session:IsStarted() then
        ns.Session:Start(true)
    end

    for _, mod in ns:IterateModules() do
        if type(mod.OnEnteringWorld) == "function" then
            mod:OnEnteringWorld(isInitialLogin, isReloadingUi)
        end
    end

    if ns.FarmSessions then
        ns.FarmSessions:OnEnteringWorld()
    end
    if ns.DailyProgress then
        ns.DailyProgress:OnEnteringWorld()
    end
    if ns.Ledger then
        ns.Ledger:OnEnteringWorld()
    end
    if ns.QuestXP then
        ns.QuestXP:OnEnteringWorld()
    end
    if ns.XPBar then
        ns.XPBar:OnEnteringWorld()
    end
    if ns.SleepingBagTimer then
        ns.SleepingBagTimer:OnEnteringWorld()
    end
    if ns.Session and ns.Session.SyncAFKState then
        ns.Session:SyncAFKState(true)
    end

    if ns.StackManager then
        ns.StackManager:RefreshValues()
    end
end)
