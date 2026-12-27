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

local POPUP_KEY = "BANANAFARM_SET_REP_GOAL"

local STANDING_COLORS = {
    [1] = { 0.80, 0.13, 0.13 }, -- Hated
    [2] = { 1.00, 0.25, 0.25 }, -- Hostile
    [3] = { 0.93, 0.50, 0.15 }, -- Unfriendly
    [4] = { 0.95, 0.82, 0.25 }, -- Neutral
    [5] = { 0.35, 0.88, 0.35 }, -- Friendly
    [6] = { 0.20, 0.85, 0.65 }, -- Honored
    [7] = { 0.25, 0.72, 1.00 }, -- Revered
    [8] = { 0.74, 0.54, 1.00 }, -- Exalted
}

local function GetStandingLabel(standingID)
    local key = "FACTION_STANDING_LABEL" .. tostring(standingID or 4)
    local lbl = _G[key]
    if type(lbl) == "string" and lbl ~= "" then
        return lbl
    end
    return tostring(standingID or 4)
end

local function EscapePattern(text)
    return text:gsub("([%(%)%.%%%+%-%*%?%[%]%^%$])", "%%%1")
end

-- Build localized patterns for Blizzard reputation gain messages
local repGainPatterns = {}
local function RegisterRepPattern(template)
    if type(template) ~= "string" or template == "" then
        return
    end
    local pat = EscapePattern(template)
    pat = pat:gsub("%%%d+%$s", "(.+)"):gsub("%%s", "(.+)")
    pat = pat:gsub("%%%d+%$d", "(%%d+)"):gsub("%%d", "(%%d+)")
    table.insert(repGainPatterns, pat)
end

RegisterRepPattern(FACTION_STANDING_INCREASED)
RegisterRepPattern(FACTION_STANDING_INCREASED_ACH_BONUS)
RegisterRepPattern(FACTION_STANDING_INCREASED_BONUS)
RegisterRepPattern(FACTION_STANDING_INCREASED_DOUBLE_BONUS)
RegisterRepPattern(FACTION_STANDING_INCREASED_ACCOUNT_WIDE)

local function ParseRepGainMessage(msg)
    msg = Readable(msg)
    if type(msg) ~= "string" or msg == "" then
        return nil, 0
    end
    for _, pat in ipairs(repGainPatterns) do
        local a, b = msg:match(pat)
        if a and b then
            local num = tonumber(b) or tonumber(a)
            local faction = (tonumber(b) and a) or b
            if num and num > 0 and type(faction) == "string" then
                return faction, num
            end
        end
    end
    return nil, 0
end

local function ReadWatchedFaction()
    local name, standingID, barMin, barMax, barValue, factionID

    if C_Reputation and type(C_Reputation.GetWatchedFactionData) == "function" then
        local ok, data = pcall(C_Reputation.GetWatchedFactionData)
        if ok and type(data) == "table" and not IsSecretTable(data) then
            local n = Readable(data.name)
            if type(n) == "string" and n ~= "" then
                name = n
                standingID = tonumber(Readable(data.reaction)) or 4
                barMin = tonumber(Readable(data.currentReactionThreshold)) or 0
                barMax = tonumber(Readable(data.nextReactionThreshold)) or 0
                barValue = tonumber(Readable(data.currentStanding)) or 0
                factionID = Readable(data.factionID)
            end
        end
    elseif type(GetWatchedFactionInfo) == "function" then
        local ok, n, s, mn, mx, val, fid = pcall(GetWatchedFactionInfo)
        if ok then
            n = Readable(n)
            if type(n) == "string" and n ~= "" then
                name = n
                standingID = tonumber(Readable(s)) or 4
                barMin = tonumber(Readable(mn)) or 0
                barMax = tonumber(Readable(mx)) or 0
                barValue = tonumber(Readable(val)) or 0
                factionID = Readable(fid)
            end
        end
    end

    if not name then
        return nil
    end

    local isExalted = (standingID >= 8)
    local span = (barMax or 0) - (barMin or 0)
    local cur = (barValue or 0) - (barMin or 0)
    if span <= 0 then
        if isExalted then
            span = 1
            cur = 1
        else
            span = math.max(1, barMax or 1)
            cur = math.max(0, barValue or 0)
        end
    end
    cur = math.max(0, math.min(span, cur))
    local remaining = isExalted and 0 or math.max(0, span - cur)

    return {
        name = name,
        standingID = standingID,
        standingLabel = GetStandingLabel(standingID),
        cur = cur,
        max = span,
        remaining = remaining,
        barValue = barValue or 0,
        isExalted = isExalted,
        factionID = factionID,
    }
end

local ReputationModule = {
    id = "reputation",
    themeId = "reputation",
    order = 40,
    defaultEnabled = false, -- Optional module: disabled by default, enable from menu or Options
    defaultMinimizedMetric = "rep_per_hour",
    titleKey = "MODULE_REP_TITLE",
    shortTitleKey = "MODULE_REP_SHORT",
    events = {
        "CHAT_MSG_COMBAT_FACTION_CHANGE",
        "UPDATE_FACTION",
    },

    sessionRep = 0,
    gainCount = 0,
    displayedRepPerHour = 0,
    sessionAccumulated = 0,
    sessionSegmentStart = nil,
    lastFactionName = nil,
    lastWatchedName = nil,
    lastWatchedValue = nil,
    lastChatRepAt = 0,
    goalAnnounced = false,
}

ReputationModule.metrics = {
    -- Group 1: Live Session Rates
    {
        key = "rep_per_hour",
        group = 1,
        labelKey = "REP_METRIC_RPH_LABEL",
        shortLabelKey = "REP_METRIC_RPH_SHORT",
        menuLabelKey = "REP_METRIC_RPH_MENU",
        default = true,
        valueColor = { 0.84, 0.70, 1.00 },
        getText = function(self)
            return Format.Number(math.floor((self.displayedRepPerHour or 0) + 0.5)) .. "/h"
        end,
    },
    {
        key = "session_rep",
        group = 1,
        labelKey = "REP_METRIC_SESSION_LABEL",
        shortLabelKey = "REP_METRIC_SESSION_SHORT",
        menuLabelKey = "REP_METRIC_SESSION_MENU",
        default = true,
        valueColor = { 0.92, 0.85, 1.00 },
        getText = function(self)
            return Format.Number(self.sessionRep or 0)
        end,
    },
    {
        key = "avg_gain",
        group = 1,
        labelKey = "REP_METRIC_AVG_LABEL",
        shortLabelKey = "REP_METRIC_AVG_SHORT",
        menuLabelKey = "REP_METRIC_AVG_MENU",
        default = false,
        valueColor = { 0.78, 0.88, 1.00 },
        getText = function(self)
            if (self.gainCount or 0) <= 0 then
                return "0"
            end
            return Format.Number(math.floor((self.sessionRep / self.gainCount) + 0.5))
        end,
    },

    -- Group 2: Tracked Faction & Standing
    {
        key = "faction_name",
        group = 2,
        labelKey = "REP_METRIC_FACTION_LABEL",
        shortLabelKey = "REP_METRIC_FACTION_SHORT",
        menuLabelKey = "REP_METRIC_FACTION_MENU",
        default = true,
        valueColor = { 0.96, 0.92, 1.00 },
        getText = function(self)
            local info = ReadWatchedFaction()
            if info and info.name then
                return info.name
            end
            if self.lastFactionName and self.lastFactionName ~= "" then
                return self.lastFactionName
            end
            return ns.L["REP_NO_FACTION"] or "No faction watched"
        end,
    },
    {
        key = "standing",
        group = 2,
        labelKey = "REP_METRIC_STANDING_LABEL",
        shortLabelKey = "REP_METRIC_STANDING_SHORT",
        menuLabelKey = "REP_METRIC_STANDING_MENU",
        default = true,
        valueColor = { 0.42, 0.92, 0.68 },
        getColor = function()
            local info = ReadWatchedFaction()
            if info and STANDING_COLORS[info.standingID] then
                local c = STANDING_COLORS[info.standingID]
                return c[1], c[2], c[3]
            end
            return 0.78, 0.78, 0.82
        end,
        getText = function()
            local info = ReadWatchedFaction()
            if not info then
                return "-"
            end
            if info.isExalted then
                return info.standingLabel
            end
            return string.format("%s (%s/%s)", info.standingLabel, Format.Number(info.cur), Format.Number(info.max))
        end,
    },
    {
        key = "remaining",
        group = 2,
        labelKey = "REP_METRIC_REMAINING_LABEL",
        shortLabelKey = "REP_METRIC_REMAINING_SHORT",
        menuLabelKey = "REP_METRIC_REMAINING_MENU",
        default = true,
        valueColor = { 1.00, 0.86, 0.42 },
        getText = function()
            local info = ReadWatchedFaction()
            if not info then
                return "-"
            end
            if info.isExalted then
                return ns.L["REPBAR_TT_MAXED"] or "Maxed"
            end
            return Format.Number(info.remaining)
        end,
    },
    {
        key = "time_to_next",
        group = 2,
        labelKey = "REP_METRIC_TTN_LABEL",
        shortLabelKey = "REP_METRIC_TTN_SHORT",
        menuLabelKey = "REP_METRIC_TTN_MENU",
        default = false,
        valueColor = { 0.65, 0.92, 1.00 },
        getText = function(self)
            local info = ReadWatchedFaction()
            if not info then
                return "-"
            end
            if info.isExalted then
                return ns.L["REPBAR_TT_MAXED"] or "Maxed"
            end
            local rph = self.displayedRepPerHour or 0
            if rph <= 0 then
                return "--"
            end
            local secs = (info.remaining / rph) * 3600
            return Format.Duration(secs)
        end,
    },
    {
        key = "rep_goal",
        group = 2,
        labelKey = "REP_METRIC_GOAL_LABEL",
        shortLabelKey = "REP_METRIC_GOAL_SHORT",
        menuLabelKey = "REP_METRIC_GOAL_MENU",
        default = false,
        valueColor = { 0.42, 0.95, 0.55 },
        getText = function(self)
            local goal = self:GetGoalRep()
            if goal <= 0 then
                return ns.L["REP_GOAL_NOT_SET"] or "Not set"
            end
            local gained = self.sessionRep or 0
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
                local cur = ReputationModule:GetGoalRep()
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
                ReputationModule:SetGoalRep(math.floor(num), true)
            end
        end,
        EditBoxOnEnterPressed = function(self)
            local parent = self:GetParent()
            local num = tonumber(self:GetText() or "")
            if num and num >= 0 then
                ReputationModule:SetGoalRep(math.floor(num), true)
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

function ReputationModule:GetCharDB()
    return ns.DB:GetCharModuleDB(self.id)
end

function ReputationModule:GetGoalRep()
    local cdb = self:GetCharDB()
    return tonumber(cdb.goalRep) or 0
end

function ReputationModule:SetGoalRep(amount, announce)
    local cdb = self:GetCharDB()
    local val = math.max(0, math.floor(tonumber(amount) or 0))
    cdb.goalRep = val
    self.goalAnnounced = (val > 0 and (self.sessionRep or 0) >= val)
    if val > 0 then
        ns.DB:SetMetricEnabled(self.id, "rep_goal", true)
        if announce then
            ns:Print(string.format(ns.L["REP_CHAT_GOAL_SET_FMT"] or "Reputation goal set to %s.", Format.Number(val)))
        end
    else
        if announce then
            ns:Print(ns.L["REP_CHAT_GOAL_CLEARED"] or "Reputation goal cleared.")
        end
    end
    if ns.StackManager then
        ns.StackManager:RefreshModuleValues(self.id)
    end
end

function ReputationModule:OpenGoalPrompt()
    EnsureGoalPopup()
    if StaticPopupDialogs and StaticPopupDialogs[POPUP_KEY] then
        StaticPopupDialogs[POPUP_KEY].text = ns.L["REP_GOAL_PROMPT"] or "Enter your Reputation farming goal (0 to clear):"
    end
    if StaticPopup_Show then
        StaticPopup_Show(POPUP_KEY)
    end
end

function ReputationModule:GetSessionElapsed()
    if self.sessionSegmentStart then
        return (self.sessionAccumulated or 0) + math.max(0, GetTime() - self.sessionSegmentStart)
    end
    return self.sessionAccumulated or 0
end

function ReputationModule:RecalculateRates()
    local elapsed = self:GetSessionElapsed()
    if elapsed >= 1 and (self.sessionRep or 0) > 0 then
        self.displayedRepPerHour = (self.sessionRep / elapsed) * 3600
    else
        self.displayedRepPerHour = 0
    end
end

function ReputationModule:SyncWatchedBaseline()
    local info = ReadWatchedFaction()
    if info then
        self.lastWatchedName = info.name
        self.lastWatchedValue = info.barValue
    else
        self.lastWatchedName = nil
        self.lastWatchedValue = nil
    end
end

function ReputationModule:ResetSession(silent)
    self.sessionRep = 0
    self.gainCount = 0
    self.displayedRepPerHour = 0
    self.sessionAccumulated = 0
    self.sessionSegmentStart = (ns.Session and ns.Session:IsPaused()) and nil or GetTime()
    self.goalAnnounced = false
    self:SyncWatchedBaseline()

    if ns.StackManager then
        ns.StackManager:RefreshModuleValues(self.id)
    end
    if not silent then
        ns:Print(ns.L["REP_CHAT_RESET"] or "Reputation session reset.")
    end
end

function ReputationModule:RecordRepGain(amount, factionName)
    amount = tonumber(amount) or 0
    if amount <= 0 then
        return
    end
    if ns.Session and ns.Session:IsPaused() then
        return
    end

    if type(factionName) == "string" and factionName ~= "" then
        self.lastFactionName = factionName
    end

    self.sessionRep = (self.sessionRep or 0) + amount
    self.gainCount = (self.gainCount or 0) + 1
    self:RecalculateRates()

    local goal = self:GetGoalRep()
    if goal > 0 and not self.goalAnnounced and self.sessionRep >= goal then
        self.goalAnnounced = true
        ns:Print(string.format(ns.L["REP_CHAT_GOAL_REACHED_FMT"] or "Reputation goal reached! (%s)", Format.Number(goal)))
    end

    if ns.StackManager then
        ns.StackManager:RefreshModuleValues(self.id)
    end
end

function ReputationModule:OnInit()
    self:SyncWatchedBaseline()
end

function ReputationModule:OnEnteringWorld()
    if self.sessionSegmentStart == nil and (self.sessionAccumulated or 0) == 0 and not (ns.Session and ns.Session:IsPaused()) then
        self.sessionSegmentStart = GetTime()
    end
    self:SyncWatchedBaseline()
end

function ReputationModule:OnSessionReset()
    self:ResetSession(true)
end

function ReputationModule:OnSessionPaused()
    if self.sessionSegmentStart then
        self.sessionAccumulated = (self.sessionAccumulated or 0) + math.max(0, GetTime() - self.sessionSegmentStart)
        self.sessionSegmentStart = nil
    end
end

function ReputationModule:OnSessionResumed()
    if not self.sessionSegmentStart then
        self.sessionSegmentStart = GetTime()
    end
end

function ReputationModule:OnRateTick()
    self:RecalculateRates()
end

function ReputationModule:OnTick()
    if (self.sessionRep or 0) > 0 and (self.displayedRepPerHour or 0) == 0 then
        self:RecalculateRates()
    end
end

function ReputationModule:GetHeaderStatus()
    return Format.Number(math.floor((self.displayedRepPerHour or 0) + 0.5)) .. "/h"
end

function ReputationModule:GetMenuActions()
    local L = ns.L
    local goalItems = {
        {
            type = "button",
            text = L["REP_MENU_SET_CUSTOM_GOAL"] or "Set Custom Goal...",
            func = function()
                self:OpenGoalPrompt()
            end,
        },
        { type = "divider" },
    }
    for _, preset in ipairs({ 1000, 3000, 6000, 12000, 21000 }) do
        local pVal = preset
        table.insert(goalItems, {
            type = "radio",
            text = Format.Number(pVal),
            isChecked = function() return self:GetGoalRep() == pVal end,
            func = function() self:SetGoalRep(pVal, true) end,
        })
    end
    table.insert(goalItems, { type = "divider" })
    table.insert(goalItems, {
        type = "button",
        text = L["REP_MENU_CLEAR_GOAL"] or "Clear Reputation Goal",
        func = function() self:SetGoalRep(0, true) end,
    })

    return {
        {
            type = "button",
            text = L["REP_MENU_RESET_SESSION"] or "Reset Reputation Session",
            func = function()
                self:ResetSession(false)
            end,
        },
        {
            type = "submenu",
            text = L["REP_MENU_GOAL"] or "Reputation Goal",
            items = goalItems,
        },
    }
end

function ReputationModule:CHAT_MSG_COMBAT_FACTION_CHANGE(msg)
    local factionName, amount = ParseRepGainMessage(msg)
    if amount > 0 then
        self.lastChatRepAt = GetTime()
        self:RecordRepGain(amount, factionName)
    end
end

function ReputationModule:UPDATE_FACTION()
    local info = ReadWatchedFaction()
    if info then
        if self.lastWatchedName == info.name and self.lastWatchedValue ~= nil and info.barValue > self.lastWatchedValue then
            local delta = info.barValue - self.lastWatchedValue
            if (GetTime() - (self.lastChatRepAt or 0)) > 1.5 then
                self:RecordRepGain(delta, info.name)
            end
        end
        self.lastWatchedName = info.name
        self.lastWatchedValue = info.barValue
    else
        self.lastWatchedName = nil
        self.lastWatchedValue = nil
    end

    if ns.StackManager then
        ns.StackManager:RefreshModuleValues(self.id)
    end
end

ns:RegisterModule("reputation", ReputationModule)
