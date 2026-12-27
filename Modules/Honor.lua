local _, ns = ...

local Format = ns.Format

local function Readable(val)
    if ns.Compat and ns.Compat.Readable then
        return ns.Compat.Readable(val)
    end
    if val == nil or (type(issecretvalue) == "function" and issecretvalue(val) == true) then
        return nil
    end
    return val
end

local function IsSecretTable(val)
    if ns.Compat and ns.Compat.IsSecretTable then
        return ns.Compat.IsSecretTable(val)
    end
    return type(issecrettable) == "function" and issecrettable(val) == true
end

local POPUP_KEY = "BANANAFARM_SET_HONOR_GOAL"

local function EscapePattern(text)
    return text:gsub("([%(%)%.%%%+%-%*%?%[%]%^%$])", "%%%1")
end

-- Build localized patterns from Blizzard's honor gain global strings when available
local honorPatterns = {}
local function RegisterHonorPattern(template)
    if type(template) ~= "string" or template == "" then
        return
    end
    local pat = EscapePattern(template)
    pat = pat:gsub("%%%d+%$s", ".+"):gsub("%%s", ".+")
    pat = pat:gsub("%%%d+%$d", "(%%d+)"):gsub("%%d", "(%%d+)")
    table.insert(honorPatterns, pat)
end

RegisterHonorPattern(COMBATLOG_HONORAWARD)
RegisterHonorPattern(COMBATLOG_HONORGAIN)
RegisterHonorPattern(COMBATLOG_HONORGAIN_NO_RANK)
RegisterHonorPattern(COMBATLOG_HONORGAIN_EXHAUSTION1)
RegisterHonorPattern(COMBATLOG_HONORGAIN_NO_RANK_EXHAUSTION1)

local function ParseHonorMessage(msg)
    msg = Readable(msg)
    if type(msg) ~= "string" or msg == "" then
        return 0
    end
    for _, pat in ipairs(honorPatterns) do
        local captures = { msg:match(pat) }
        if #captures > 0 then
            -- In COMBATLOG_HONORGAIN strings, the honor points number is the first numeric capture
            local n = tonumber(captures[1])
            if n and n > 0 then
                return n
            end
        end
    end
    -- Fallback: last positive integer in the message
    local amount = 0
    for numStr in msg:gmatch("(%d+)") do
        local n = tonumber(numStr)
        if n and n > 0 then
            amount = n
        end
    end
    return amount
end

local function ReadTodayHK()
    if type(GetPVPSessionStats) == "function" then
        local ok, hk = pcall(GetPVPSessionStats)
        if ok then
            return tonumber(Readable(hk)) or 0
        end
    end
    return 0
end

local function ReadLifetimeHK()
    if type(GetPVPLifetimeStats) == "function" then
        local ok, hk = pcall(GetPVPLifetimeStats)
        if ok then
            return tonumber(Readable(hk)) or 0
        end
    end
    return 0
end

local KNOWN_HONOR_CURRENCY_IDS = { 1901, 1792, 392 }

local function MatchesHonorCurrencyName(name)
    if type(name) ~= "string" or name == "" then
        return false
    end
    local lower = string.lower(name)
    if lower == "honor" or lower == "honor points" or lower == "puntos de honor" then
        return true
    end
    if type(HONOR_POINTS) == "string" and lower == string.lower(HONOR_POINTS) then
        return true
    end
    if type(HONOR) == "string" and lower == string.lower(HONOR) then
        return true
    end
    return false
end

local function ReadCurrentHonor()
    -- 1. Check known WoW Honor currency IDs (Forever/Classic 1901, Retail 1792, Cata/MoP 392)
    if C_CurrencyInfo and type(C_CurrencyInfo.GetCurrencyInfo) == "function" then
        local fallbackCur, fallbackMax = nil, nil
        for _, currencyId in ipairs(KNOWN_HONOR_CURRENCY_IDS) do
            local ok, info = pcall(C_CurrencyInfo.GetCurrencyInfo, currencyId)
            if ok and type(info) == "table" and not IsSecretTable(info) then
                local qty = tonumber(Readable(info.quantity))
                local maxQty = tonumber(Readable(info.maxQuantity))
                if maxQty and maxQty <= 0 then
                    maxQty = nil
                end
                if qty and qty > 0 then
                    return qty, maxQty
                end
                if qty and (maxQty or Readable(info.discovered) == true) and fallbackCur == nil then
                    fallbackCur, fallbackMax = qty, maxQty
                end
            end
        end

        -- 2. Scan the player's Currency list by name (handles custom server currency IDs on Forever)
        if type(C_CurrencyInfo.GetCurrencyListSize) == "function" and type(C_CurrencyInfo.GetCurrencyListInfo) == "function" then
            local okSize, listSize = pcall(C_CurrencyInfo.GetCurrencyListSize)
            listSize = okSize and tonumber(Readable(listSize)) or 0
            for i = 1, listSize do
                local okItem, info = pcall(C_CurrencyInfo.GetCurrencyListInfo, i)
                if okItem and type(info) == "table" and not IsSecretTable(info) and not Readable(info.isHeader) then
                    local name = Readable(info.name)
                    if MatchesHonorCurrencyName(name) then
                        local qty = tonumber(Readable(info.quantity)) or 0
                        local maxQty = tonumber(Readable(info.maxQuantity))
                        if maxQty and maxQty <= 0 then
                            maxQty = nil
                        end
                        return qty, maxQty
                    end
                end
            end
        end

        if fallbackCur ~= nil then
            return fallbackCur, fallbackMax
        end
    end

    -- 3. Fallback to UnitHonor("player")
    if type(UnitHonor) == "function" then
        local ok, val = pcall(UnitHonor, "player")
        if ok then
            local cur = tonumber(Readable(val)) or 0
            local maxVal = nil
            if type(UnitHonorMax) == "function" then
                local okMax, mv = pcall(UnitHonorMax, "player")
                if okMax then
                    maxVal = tonumber(Readable(mv))
                    if maxVal and maxVal <= 0 then
                        maxVal = nil
                    end
                end
            end
            return cur, maxVal
        end
    end
    return 0, nil
end

local HonorModule = {
    id = "honor",
    themeId = "honor",
    order = 30,
    defaultEnabled = true,
    defaultMinimizedMetric = "honor_per_hour",
    titleKey = "MODULE_HONOR_TITLE",
    shortTitleKey = "MODULE_HONOR_SHORT",
    events = {
        "CHAT_MSG_COMBAT_HONOR_GAIN",
        "PLAYER_PVP_KILLS_CHANGED",
        "HONOR_XP_UPDATE",
        "CURRENCY_DISPLAY_UPDATE",
    },

    sessionHonor = 0,
    sessionHK = 0,
    displayedHonorPerHour = 0,
    sessionAccumulated = 0,
    sessionSegmentStart = nil,
    lastLifetimeHK = nil,
    lastTodayHK = nil,
    lastUnitHonor = nil,
    lastChatHonorAt = 0,
    goalAnnounced = false,
}

HonorModule.metrics = {
    -- Group 1: Live Session Rates
    {
        key = "honor_per_hour",
        group = 1,
        labelKey = "HONOR_METRIC_HPH_LABEL",
        shortLabelKey = "HONOR_METRIC_HPH_SHORT",
        menuLabelKey = "HONOR_METRIC_HPH_MENU",
        default = true,
        valueColor = { 1.00, 0.58, 0.60 },
        getText = function(self)
            return Format.Number(math.floor((self.displayedHonorPerHour or 0) + 0.5)) .. "/h"
        end,
    },
    {
        key = "session_honor",
        group = 1,
        labelKey = "HONOR_METRIC_SESSION_LABEL",
        shortLabelKey = "HONOR_METRIC_SESSION_SHORT",
        menuLabelKey = "HONOR_METRIC_SESSION_MENU",
        default = true,
        valueColor = { 1.00, 0.78, 0.78 },
        getText = function(self)
            return Format.Number(self.sessionHonor or 0)
        end,
    },
    {
        key = "session_hk",
        group = 1,
        labelKey = "HONOR_METRIC_HK_SESSION_LABEL",
        shortLabelKey = "HONOR_METRIC_HK_SESSION_SHORT",
        menuLabelKey = "HONOR_METRIC_HK_SESSION_MENU",
        default = true,
        valueColor = { 0.96, 0.42, 0.45 },
        getText = function(self)
            return Format.Number(self.sessionHK or 0)
        end,
    },
    {
        key = "honor_per_kill",
        group = 1,
        labelKey = "HONOR_METRIC_AVG_KILL_LABEL",
        shortLabelKey = "HONOR_METRIC_AVG_KILL_SHORT",
        menuLabelKey = "HONOR_METRIC_AVG_KILL_MENU",
        default = false,
        valueColor = { 0.95, 0.72, 0.50 },
        getText = function(self)
            if (self.sessionHK or 0) <= 0 then
                return "0"
            end
            return Format.Number(math.floor((self.sessionHonor / self.sessionHK) + 0.5))
        end,
    },

    -- Group 2: Character Totals & Goal
    {
        key = "today_hk",
        group = 2,
        labelKey = "HONOR_METRIC_TODAY_HK_LABEL",
        shortLabelKey = "HONOR_METRIC_TODAY_HK_SHORT",
        menuLabelKey = "HONOR_METRIC_TODAY_HK_MENU",
        default = true,
        valueColor = { 0.92, 0.86, 0.86 },
        getText = function()
            return Format.Number(ReadTodayHK())
        end,
    },
    {
        key = "lifetime_hk",
        group = 2,
        labelKey = "HONOR_METRIC_LIFETIME_HK_LABEL",
        shortLabelKey = "HONOR_METRIC_LIFETIME_HK_SHORT",
        menuLabelKey = "HONOR_METRIC_LIFETIME_HK_MENU",
        default = false,
        valueColor = { 0.85, 0.82, 0.82 },
        getText = function()
            return Format.Number(ReadLifetimeHK())
        end,
    },
    {
        key = "current_honor",
        group = 2,
        labelKey = "HONOR_METRIC_CURRENT_LABEL",
        shortLabelKey = "HONOR_METRIC_CURRENT_SHORT",
        menuLabelKey = "HONOR_METRIC_CURRENT_MENU",
        default = true,
        valueColor = { 1.00, 0.84, 0.35 },
        getText = function()
            local cur, maxVal = ReadCurrentHonor()
            if maxVal and maxVal > 0 then
                return string.format("%s / %s", Format.Number(cur), Format.Number(maxVal))
            end
            return Format.Number(cur)
        end,
    },
    {
        key = "honor_goal",
        group = 2,
        labelKey = "HONOR_METRIC_GOAL_LABEL",
        shortLabelKey = "HONOR_METRIC_GOAL_SHORT",
        menuLabelKey = "HONOR_METRIC_GOAL_MENU",
        default = false,
        valueColor = { 0.42, 0.95, 0.55 },
        getText = function(self)
            local goal = self:GetGoalHonor()
            if goal <= 0 then
                return ns.L["HONOR_GOAL_NOT_SET"] or "Not set"
            end
            local gained = self.sessionHonor or 0
            local pct = math.min(100, (gained / goal) * 100)
            return string.format("%s / %s (%.0f%%)", Format.Number(gained), Format.Number(goal), pct)
        end,
    },
}

local function EnsureGoalPopup()
    if not StaticPopupDialogs or StaticPopupDialogs[POPUP_KEY] then
        return
    end
    StaticPopupDialogs[POPUP_KEY] = {
        text = "",
        button1 = OKAY or "OK",
        button2 = CANCEL or "Cancel",
        hasEditBox = true,
        maxLetters = 10,
        OnShow = function(self)
            local eb = self.editBox or self.EditBox
            if eb then
                local cur = HonorModule:GetGoalHonor()
                eb:SetText(cur > 0 and tostring(cur) or "")
                eb:SetFocus()
                eb:HighlightText()
            end
        end,
        OnAccept = function(self)
            local eb = self.editBox or self.EditBox
            local txt = eb and eb:GetText() or ""
            local num = tonumber(txt)
            if num and num >= 0 then
                HonorModule:SetGoalHonor(math.floor(num), true)
            end
        end,
        EditBoxOnEnterPressed = function(self)
            local parent = self:GetParent()
            local num = tonumber(self:GetText() or "")
            if num and num >= 0 then
                HonorModule:SetGoalHonor(math.floor(num), true)
            end
            if parent then
                parent:Hide()
            end
        end,
        EditBoxOnEscapePressed = function(self)
            local parent = self:GetParent()
            if parent then
                parent:Hide()
            end
        end,
        timeout = 0,
        whileDead = true,
        hideOnEscape = true,
        preferredIndex = 3,
    }
end

function HonorModule:GetCharDB()
    return ns.DB:GetCharModuleDB(self.id)
end

function HonorModule:GetGoalHonor()
    local cdb = self:GetCharDB()
    return tonumber(cdb.goalHonor) or 0
end

function HonorModule:SetGoalHonor(amount, announce)
    local cdb = self:GetCharDB()
    local val = math.max(0, math.floor(tonumber(amount) or 0))
    cdb.goalHonor = val
    self.goalAnnounced = (val > 0 and (self.sessionHonor or 0) >= val)
    if val > 0 then
        ns.DB:SetMetricEnabled(self.id, "honor_goal", true)
        if announce then
            ns:Print(string.format(ns.L["HONOR_CHAT_GOAL_SET_FMT"] or "Honor goal set to %s.", Format.Number(val)))
        end
    else
        if announce then
            ns:Print(ns.L["HONOR_CHAT_GOAL_CLEARED"] or "Honor goal cleared.")
        end
    end
    if ns.StackManager then
        ns.StackManager:RefreshModuleValues(self.id)
    end
end

function HonorModule:OpenGoalPrompt()
    EnsureGoalPopup()
    if StaticPopupDialogs and StaticPopupDialogs[POPUP_KEY] then
        StaticPopupDialogs[POPUP_KEY].text = ns.L["HONOR_GOAL_PROMPT"] or "Enter your Honor farming goal (0 to clear):"
    end
    if StaticPopup_Show then
        StaticPopup_Show(POPUP_KEY)
    end
end

function HonorModule:GetSessionElapsed()
    if self.sessionSegmentStart then
        return (self.sessionAccumulated or 0) + math.max(0, GetTime() - self.sessionSegmentStart)
    end
    return self.sessionAccumulated or 0
end

function HonorModule:RecalculateRates()
    local elapsed = self:GetSessionElapsed()
    if elapsed >= 1 and (self.sessionHonor or 0) > 0 then
        self.displayedHonorPerHour = (self.sessionHonor / elapsed) * 3600
    else
        self.displayedHonorPerHour = 0
    end
end

function HonorModule:ResetSession(silent)
    self.sessionHonor = 0
    self.sessionHK = 0
    self.displayedHonorPerHour = 0
    self.sessionAccumulated = 0
    self.sessionSegmentStart = (ns.Session and ns.Session:IsPaused()) and nil or GetTime()
    self.goalAnnounced = false
    self.lastLifetimeHK = ReadLifetimeHK()
    self.lastTodayHK = ReadTodayHK()
    local curHonor = ReadCurrentHonor()
    self.lastUnitHonor = curHonor

    if ns.StackManager then
        ns.StackManager:RefreshModuleValues(self.id)
    end
    if not silent then
        ns:Print(ns.L["HONOR_CHAT_RESET"] or "Honor session reset.")
    end
end

function HonorModule:RecordHonorGain(amount)
    amount = tonumber(amount) or 0
    if amount <= 0 then
        return
    end
    if ns.Session and ns.Session:IsPaused() then
        return
    end

    self.sessionHonor = (self.sessionHonor or 0) + amount
    self:RecalculateRates()

    local goal = self:GetGoalHonor()
    if goal > 0 and not self.goalAnnounced and self.sessionHonor >= goal then
        self.goalAnnounced = true
        ns:Print(string.format(ns.L["HONOR_CHAT_GOAL_REACHED_FMT"] or "Honor goal reached! (%s)", Format.Number(goal)))
    end

    if ns.StackManager then
        ns.StackManager:RefreshModuleValues(self.id)
    end
end

function HonorModule:OnInit()
    local modDB = ns.DB and ns.DB.GetModuleDB and ns.DB:GetModuleDB(self.id)
    if modDB and not modDB.currentHonorDefaultMigrated then
        modDB.visible = modDB.visible or {}
        modDB.visible.current_honor = true
        modDB.currentHonorDefaultMigrated = true
    end
    self.lastLifetimeHK = ReadLifetimeHK()
    self.lastTodayHK = ReadTodayHK()
    local curHonor = ReadCurrentHonor()
    self.lastUnitHonor = curHonor
end

function HonorModule:OnEnteringWorld()
    if self.sessionSegmentStart == nil and (self.sessionAccumulated or 0) == 0 and not (ns.Session and ns.Session:IsPaused()) then
        self.sessionSegmentStart = GetTime()
    end
    self.lastLifetimeHK = ReadLifetimeHK()
    self.lastTodayHK = ReadTodayHK()
    local curHonor = ReadCurrentHonor()
    self.lastUnitHonor = curHonor
end

function HonorModule:OnSessionReset()
    self:ResetSession(true)
end

function HonorModule:OnSessionPaused()
    if self.sessionSegmentStart then
        self.sessionAccumulated = (self.sessionAccumulated or 0) + math.max(0, GetTime() - self.sessionSegmentStart)
        self.sessionSegmentStart = nil
    end
end

function HonorModule:OnSessionResumed()
    if not self.sessionSegmentStart then
        self.sessionSegmentStart = GetTime()
    end
end

function HonorModule:OnRateTick()
    self:RecalculateRates()
end

function HonorModule:OnTick()
    if (self.sessionHonor or 0) > 0 and (self.displayedHonorPerHour or 0) == 0 then
        self:RecalculateRates()
    end
end

function HonorModule:GetHeaderStatus()
    return Format.Number(math.floor((self.displayedHonorPerHour or 0) + 0.5)) .. "/h"
end

function HonorModule:GetMenuActions()
    local L = ns.L
    local goalItems = {
        {
            type = "button",
            text = L["HONOR_MENU_SET_CUSTOM_GOAL"] or "Set Custom Goal...",
            func = function()
                self:OpenGoalPrompt()
            end,
        },
        { type = "divider" },
    }
    for _, preset in ipairs({ 1000, 2500, 5000, 10000, 15000, 25000 }) do
        local pVal = preset
        table.insert(goalItems, {
            type = "radio",
            text = Format.Number(pVal),
            isChecked = function() return self:GetGoalHonor() == pVal end,
            func = function() self:SetGoalHonor(pVal, true) end,
        })
    end
    table.insert(goalItems, { type = "divider" })
    table.insert(goalItems, {
        type = "button",
        text = L["HONOR_MENU_CLEAR_GOAL"] or "Clear Honor Goal",
        func = function() self:SetGoalHonor(0, true) end,
    })

    return {
        {
            type = "button",
            text = L["HONOR_MENU_RESET_SESSION"] or "Reset Honor Session",
            func = function()
                self:ResetSession(false)
            end,
        },
        {
            type = "submenu",
            text = L["HONOR_MENU_GOAL"] or "Honor Goal",
            items = goalItems,
        },
    }
end

function HonorModule:CHAT_MSG_COMBAT_HONOR_GAIN(msg)
    local amount = ParseHonorMessage(msg)
    if amount > 0 then
        self.lastChatHonorAt = GetTime()
        self:RecordHonorGain(amount)
    end
end

function HonorModule:PLAYER_PVP_KILLS_CHANGED()
    local curLifetime = ReadLifetimeHK()
    local curToday = ReadTodayHK()
    local delta = 0
    if self.lastLifetimeHK ~= nil and curLifetime > self.lastLifetimeHK then
        delta = curLifetime - self.lastLifetimeHK
    elseif self.lastTodayHK ~= nil and curToday > self.lastTodayHK then
        delta = curToday - self.lastTodayHK
    end
    self.lastLifetimeHK = curLifetime
    self.lastTodayHK = curToday

    if delta > 0 and not (ns.Session and ns.Session:IsPaused()) then
        self.sessionHK = (self.sessionHK or 0) + delta
        if ns.StackManager then
            ns.StackManager:RefreshModuleValues(self.id)
        end
    end
end

function HonorModule:SyncCurrentHonorDelta()
    local cur = ReadCurrentHonor()
    if self.lastUnitHonor ~= nil and cur > self.lastUnitHonor then
        local delta = cur - self.lastUnitHonor
        -- Only count delta if CHAT_MSG_COMBAT_HONOR_GAIN did not just record it
        if (GetTime() - (self.lastChatHonorAt or 0)) > 1.5 then
            self:RecordHonorGain(delta)
        end
    end
    self.lastUnitHonor = cur
    if ns.StackManager then
        ns.StackManager:RefreshModuleValues(self.id)
    end
end

function HonorModule:HONOR_XP_UPDATE()
    self:SyncCurrentHonorDelta()
end

function HonorModule:CURRENCY_DISPLAY_UPDATE()
    self:SyncCurrentHonorDelta()
end

ns:RegisterModule("honor", HonorModule)
