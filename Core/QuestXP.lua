local _, ns = ...

local QuestXP = {
    initialized = false,
    completedXP = 0,
    completedCount = 0,
    incompleteXP = 0,
    incompleteCount = 0,
    completedQuests = {},
    listeners = {},
    scanPending = false,
}
ns.QuestXP = QuestXP

function QuestXP:RegisterListener(fn)
    if type(fn) == "function" then
        table.insert(self.listeners, fn)
    end
end

function QuestXP:NotifyListeners()
    for _, fn in ipairs(self.listeners) do
        pcall(fn, self)
    end
    if ns.StackManager and ns.StackManager.RefreshModuleValues then
        ns.StackManager:RefreshModuleValues("xp")
    end
end

local function IsAtMaxLevel()
    if type(IsXPUserDisabled) == "function" and IsXPUserDisabled() then
        return true
    end
    local maxXP = (type(UnitXPMax) == "function" and UnitXPMax("player")) or 0
    if maxXP <= 0 then
        return true
    end
    if type(GetMaxPlayerLevel) == "function" and type(UnitLevel) == "function" then
        local lvl = UnitLevel("player") or 0
        local cap = GetMaxPlayerLevel() or 0
        if cap > 0 and lvl >= cap then
            return true
        end
    end
    return false
end

local function SafeGetQuestRewardXP(questID, logIndex, restoreSelection)
    if type(GetQuestLogRewardXP) ~= "function" then
        return 0
    end
    if questID and questID > 0 then
        local ok, xp = pcall(GetQuestLogRewardXP, questID)
        if ok and type(xp) == "number" and xp > 0 then
            return xp
        end
    end
    -- Legacy Classic fallback where GetQuestLogRewardXP() reads the currently selected quest
    if logIndex and type(SelectQuestLogEntry) == "function" and not (C_QuestLog and C_QuestLog.GetInfo) then
        pcall(SelectQuestLogEntry, logIndex)
        local ok2, xp2 = pcall(GetQuestLogRewardXP)
        if restoreSelection then
            pcall(SelectQuestLogEntry, restoreSelection)
        end
        if ok2 and type(xp2) == "number" and xp2 > 0 then
            return xp2
        end
    end
    return 0
end

function QuestXP:Scan()
    self.scanPending = false

    local completedXP = 0
    local completedCount = 0
    local incompleteXP = 0
    local incompleteCount = 0
    local completedQuests = {}

    if IsAtMaxLevel() then
        self.completedXP = 0
        self.completedCount = 0
        self.incompleteXP = 0
        self.incompleteCount = 0
        self.completedQuests = completedQuests
        self:NotifyListeners()
        return
    end

    local seenQuestIDs = {}

    if C_QuestLog and type(C_QuestLog.GetNumQuestLogEntries) == "function" and type(C_QuestLog.GetInfo) == "function" then
        local numEntries = C_QuestLog.GetNumQuestLogEntries() or 0
        for i = 1, numEntries do
            local info = C_QuestLog.GetInfo(i)
            if info and not info.isHeader and not info.isHidden then
                local qid = info.questID
                if qid and qid > 0 and not seenQuestIDs[qid] then
                    seenQuestIDs[qid] = true
                    local xp = SafeGetQuestRewardXP(qid, i, nil)
                    local isComplete = false
                    if type(C_QuestLog.IsComplete) == "function" then
                        isComplete = C_QuestLog.IsComplete(qid) == true
                    elseif info.isComplete ~= nil then
                        isComplete = (info.isComplete == true or info.isComplete == 1)
                    end

                    if isComplete then
                        completedCount = completedCount + 1
                        completedXP = completedXP + xp
                        if xp > 0 then
                            table.insert(completedQuests, {
                                questID = qid,
                                title = info.title or ("Quest #" .. tostring(qid)),
                                xp = xp,
                            })
                        end
                    else
                        incompleteCount = incompleteCount + 1
                        incompleteXP = incompleteXP + xp
                    end
                end
            end
        end
    elseif type(GetNumQuestLogEntries) == "function" and type(GetQuestLogTitle) == "function" then
        local prevSelection = (type(GetQuestLogSelection) == "function" and GetQuestLogSelection()) or nil
        local numEntries = GetNumQuestLogEntries() or 0
        for i = 1, numEntries do
            local title, _, _, isHeader, _, isComplete, _, questID = GetQuestLogTitle(i)
            if title and not isHeader then
                local key = (questID and questID > 0) and questID or ("idx_" .. tostring(i))
                if not seenQuestIDs[key] then
                    seenQuestIDs[key] = true
                    local xp = SafeGetQuestRewardXP(questID, i, prevSelection)
                    local done = (isComplete == 1 or isComplete == true)
                    if done then
                        completedCount = completedCount + 1
                        completedXP = completedXP + xp
                        if xp > 0 then
                            table.insert(completedQuests, {
                                questID = questID,
                                title = title,
                                xp = xp,
                            })
                        end
                    elseif isComplete ~= -1 then
                        incompleteCount = incompleteCount + 1
                        incompleteXP = incompleteXP + xp
                    end
                end
            end
        end
        if prevSelection and type(SelectQuestLogEntry) == "function" then
            pcall(SelectQuestLogEntry, prevSelection)
        end
    end

    table.sort(completedQuests, function(a, b)
        if a.xp == b.xp then
            return (a.title or "") < (b.title or "")
        end
        return a.xp > b.xp
    end)

    self.completedXP = completedXP
    self.completedCount = completedCount
    self.incompleteXP = incompleteXP
    self.incompleteCount = incompleteCount
    self.completedQuests = completedQuests

    self:NotifyListeners()
end

function QuestXP:ScheduleScan()
    if self.scanPending then
        return
    end
    self.scanPending = true
    if C_Timer and type(C_Timer.After) == "function" then
        C_Timer.After(0.15, function()
            self:Scan()
        end)
    else
        self:Scan()
    end
end

function QuestXP:GetCompletedXP()
    return self.completedXP or 0, self.completedCount or 0
end

function QuestXP:GetIncompleteXP()
    return self.incompleteXP or 0, self.incompleteCount or 0
end

function QuestXP:GetCompletedQuests()
    return self.completedQuests or {}
end

function QuestXP:Init()
    if self.initialized then
        return
    end
    self.initialized = true

    ns:RegisterEvent("QUEST_LOG_UPDATE", function()
        self:ScheduleScan()
    end)
    ns:RegisterEvent("QUEST_TURNED_IN", function()
        self:ScheduleScan()
    end)
    ns:RegisterEvent("QUEST_ACCEPTED", function()
        self:ScheduleScan()
    end)
    ns:RegisterEvent("QUEST_REMOVED", function()
        self:ScheduleScan()
    end)
    ns:RegisterEvent("PLAYER_LEVEL_UP", function()
        self:ScheduleScan()
    end)
    ns:RegisterEvent("UNIT_QUEST_LOG_CHANGED", function(_, unit)
        if unit == "player" then
            self:ScheduleScan()
        end
    end)
end

function QuestXP:OnEnteringWorld()
    if not self.initialized then
        return
    end
    self:ScheduleScan()
end
